import Foundation
import SwiftUI
@preconcurrency import AVFoundation
import UniformTypeIdentifiers
import CallcutCore
import CallcutTranscription
import CallcutMediaEngine
import CallcutAIDirector

@Observable
@MainActor
final class StudioViewModel {
    // MARK: - Core Project State
    var history: TimelineHistory
    var compiledTimeline: CompiledTimeline
    var mediaURL: URL?
    var faceTrack: FaceTrackCurve = .centered
    var faceTrackingEnabled: Bool = true
    var filmstripThumbnails: [NSImage] = []

    // MARK: - Playback State
    let player = AVPlayer()
    var isPlaying = false
    var playbackRate: Float = 1.0
    var playerVolume: Float = 1.0
    var currentTimeMs: Int = 0
    var activeWordId: String?

    // MARK: - AI Director & Voice State
    var aiConfig = AIDirectorConfiguration(provider: .localOffline)
    var promptText: String = ""
    var isListeningVoice = false
    var liveVoiceTranscript: String = ""
    var isDirecting = false
    var isAnalyzingMedia = false
    var isExporting = false
    var exportProgress: Double = 0

    // MARK: - Feedback
    var statusMessage: String = "Ready"
    var errorMessage: String?
    var showSettingsSheet = false

    /// Location of the saved `.callcut` bundle. When set, every edit is autosaved.
    private(set) var bundleURL: URL?

    private var timeObserverToken: Any?
    private var voiceAnchorWordId: String?
    private let voiceCapture = LiveVoiceCaptureService()
    private var builtComposition: BuiltComposition?

    var project: CallcutProject { history.current }

    init() {
        let placeholder = CallcutProject(
            name: "Untitled",
            media: MediaReference(fileName: "", localPath: "", durationMs: 1000)
        )
        self.history = TimelineHistory(initialProject: placeholder)
        self.compiledTimeline = TimelineCompiler.compile(placeholder)
        setupTimeObserver()
    }

    /// Stops playback and releases the player observer before the Studio is closed.
    func tearDown() {
        player.pause()
        isPlaying = false
        if isListeningVoice {
            _ = voiceCapture.stopAndFinalize()
            isListeningVoice = false
        }
        if let timeObserverToken {
            player.removeTimeObserver(timeObserverToken)
            self.timeObserverToken = nil
        }
        player.replaceCurrentItem(with: nil)
    }

    /// Links this Studio session to a library bundle and saves immediately.
    func attachBundle(_ url: URL) {
        bundleURL = url
        persist()
    }

    /// Opens a previously saved project from the library.
    func openProject(_ project: CallcutProject, bundleURL: URL) async {
        isAnalyzingMedia = true
        errorMessage = nil
        statusMessage = "Opening \(project.name)..."
        defer { isAnalyzingMedia = false }

        let url = URL(fileURLWithPath: project.media.localPath)
        self.bundleURL = bundleURL
        mediaURL = url
        history.replaceProject(project, summary: "Opened \(project.name)")
        faceTrack = (try? await FaceTracker.analyze(mediaURL: url)) ?? .centered
        await rebuildPlayback()
        loadFilmstrip(for: url, durationMs: project.media.durationMs)
        statusMessage = "Opened \(project.name) — \(project.keptWordCount)/\(project.words.count) words kept"
    }

    private func persist() {
        guard let bundleURL else { return }
        do {
            try ProjectStorage.save(project, to: bundleURL)
        } catch {
            errorMessage = "Autosave failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Sample Demo & Media Import

    func loadInteractiveDemo() async {
        isAnalyzingMedia = true
        errorMessage = nil
        statusMessage = "Generating sample creator video locally..."
        defer { isAnalyzingMedia = false }

        do {
            let mp4URL = FileManager.default.temporaryDirectory
                .appendingPathComponent("callcut_founder_demo.mp4")
            let demoURL: URL
            if FileManager.default.fileExists(atPath: mp4URL.path) {
                demoURL = mp4URL
            } else {
                do {
                    demoURL = try await SyntheticTestMediaGenerator.generateSampleVideo(at: mp4URL, durationSeconds: 17.0)
                } catch {
                    let movURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent("callcut_founder_demo.mov")
                    demoURL = try await SyntheticTestMediaGenerator.generateUncompressedMovie(
                        at: movURL,
                        durationSeconds: 17.0,
                        size: CGSize(width: 640, height: 360),
                        fps: 24
                    )
                }
            }
            let demoProject = DemoProjectFactory.makeSampleCreatorProject(mediaURL: demoURL)
            mediaURL = demoURL
            faceTrack = .centered
            history.replaceProject(demoProject, summary: "Loaded Founder Launch Demo")
            await rebuildPlayback()
            loadFilmstrip(for: demoURL, durationMs: demoProject.media.durationMs)
            statusMessage = "Demo ready — try Magic Cleanup or speak/type an edit!"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func importVideo(from url: URL) async -> Bool {
        isAnalyzingMedia = true
        errorMessage = nil
        statusMessage = "Inspecting media & transcribing on-device..."
        defer { isAnalyzingMedia = false }

        do {
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration)
            let durationMs = max(1000, Int((CMTimeGetSeconds(duration) * 1000.0).rounded()))
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            let naturalSize = try await videoTracks.first?.load(.naturalSize) ?? CGSize(width: 1920, height: 1080)
            let fps = Double(try await videoTracks.first?.load(.nominalFrameRate) ?? 30.0)

            let mediaRef = MediaReference(
                fileName: url.lastPathComponent,
                localPath: url.path,
                durationMs: durationMs,
                width: Int(abs(naturalSize.width)),
                height: Int(abs(naturalSize.height)),
                fps: fps > 0 ? fps : 30.0
            )

            // Transcribe locally via Apple Speech; gracefully fall back to raw clip if permission denied.
            var transcribedWords: [TranscriptWord] = []
            do {
                let engine = AppleSpeechTranscriptionEngine()
                let result = try await engine.transcribe(mediaURL: url)
                transcribedWords = result.words
            } catch {
                statusMessage = "Imported raw clip (transcription skipped: \(error.localizedDescription))"
            }

            let newProject = CallcutProject(
                name: url.deletingPathExtension().lastPathComponent,
                media: mediaRef,
                words: transcribedWords,
                stylePreset: .founderMinimal,
                aspectRatio: naturalSize.height > naturalSize.width ? .vertical9x16 : .landscape16x9
            )

            mediaURL = url
            faceTrack = (try? await FaceTracker.analyze(mediaURL: url)) ?? .centered
            history.replaceProject(newProject, summary: "Imported \(url.lastPathComponent)")
            await rebuildPlayback()
            loadFilmstrip(for: url, durationMs: durationMs)

            if !transcribedWords.isEmpty {
                statusMessage = "Transcribed \(transcribedWords.count) words locally. Ready to direct!"
            }
            return true
        } catch {
            errorMessage = "Import failed: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Direct Edits & Undo/Redo

    func toggleWordCut(_ word: TranscriptWord) {
        let isDeleted = project.deletedWordIds.contains(word.id)
        let patch: TimelinePatch
        if isDeleted {
            patch = TimelinePatch(
                summary: "Restored '\(word.text)'",
                operations: [.restoreWordRange(startWordId: word.id, endWordId: word.id)]
            )
        } else {
            patch = TimelinePatch(
                summary: "Cut '\(word.text)'",
                operations: [.deleteWordRange(startWordId: word.id, endWordId: word.id, reason: "Manual transcript cut")]
            )
        }
        applyPatchAndRefresh(patch)
    }

    func runMagicCleanup(tightness: CleanupTightness = .snappy) {
        let patch = TimelinePatch(
            summary: "Magic Cleanup (\(tightness.displayName))",
            operations: [.applyMagicCleanup(tightness: tightness, removeFillers: true, removeBadTakes: true)]
        )
        applyPatchAndRefresh(patch)
    }

    func setStylePreset(_ preset: StylePreset) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Preset: \(preset.displayName)",
            operations: [.setStylePreset(preset: preset)]
        ))
    }

    func setAspectRatio(_ ratio: AspectRatio) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Aspect ratio: \(ratio.rawValue)",
            operations: [.setAspectRatio(aspectRatio: ratio)]
        ))
    }

    func toggleCaptions() {
        applyPatchAndRefresh(TimelinePatch(
            summary: project.captionsEnabled ? "Hid captions" : "Enabled captions",
            operations: [.setCaptionsEnabled(enabled: !project.captionsEnabled)]
        ))
    }

    func cutWordAtPlayhead() {
        let targetId = activeWordId ?? compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs)
        guard let targetId, let word = project.words.first(where: { $0.id == targetId }) else {
            statusMessage = "Move playhead onto a spoken word to cut it."
            return
        }
        toggleWordCut(word)
    }

    func addZoomAtPlayhead(scale: Double, easing: ZoomEasing = .springSmooth) {
        let kept = project.words.filter { !project.deletedWordIds.contains($0.id) }
        guard !kept.isEmpty else {
            statusMessage = "Import or transcribe a video before adding word-anchored zooms."
            return
        }
        let anchorId = activeWordId ?? compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs) ?? kept[0].id
        let startIdx = kept.firstIndex(where: { $0.id == anchorId }) ?? 0
        let endIdx = min(kept.count - 1, startIdx + 5)
        let pct = Int((scale * 100).rounded())
        applyPatchAndRefresh(TimelinePatch(
            summary: "Added \(pct)% zoom at '\(kept[startIdx].text)'",
            operations: [.addZoom(startWordId: kept[startIdx].id, endWordId: kept[endIdx].id, scale: scale, easing: easing)]
        ))
    }

    func removeZoom(_ id: UUID) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Removed zoom effect",
            operations: [.removeZoom(id: id)]
        ))
    }

    func addCalloutAtPlayhead(text: String, style: CalloutStyle = .statBadge, durationWords: Int = 4) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let kept = project.words.filter { !project.deletedWordIds.contains($0.id) }
        guard !kept.isEmpty else {
            statusMessage = "Import or transcribe a video before adding callouts."
            return
        }
        let anchorId = activeWordId ?? compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs) ?? kept[0].id
        applyPatchAndRefresh(TimelinePatch(
            summary: "Added callout '\(trimmed)'",
            operations: [.addCallout(atWordId: anchorId, durationWords: durationWords, text: trimmed, style: style)]
        ))
    }

    func removeCallout(_ id: UUID) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Removed callout",
            operations: [.removeCallout(id: id)]
        ))
    }

    func setPlayerVolume(_ volume: Float) {
        playerVolume = max(0, min(1, volume))
        if !isListeningVoice {
            player.volume = playerVolume
        }
    }

    func setFaceTrackingEnabled(_ enabled: Bool) {
        faceTrackingEnabled = enabled
        Task { await rebuildPlayback() }
    }

    private var effectiveFaceTrack: FaceTrackCurve {
        faceTrackingEnabled ? faceTrack : .centered
    }

    func undo() {
        guard history.undo() else { return }
        statusMessage = history.lastActionSummary
        persist()
        Task { await rebuildPlayback() }
    }

    func redo() {
        guard history.redo() else { return }
        statusMessage = history.lastActionSummary
        persist()
        Task { await rebuildPlayback() }
    }

    // MARK: - AI Director (Text + Live Voice)

    func submitTextPrompt(_ customPrompt: String? = nil) async {
        let instruction = (customPrompt ?? promptText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty else { return }
        if customPrompt == nil {
            promptText = ""
        }
        await executeDirector(instruction: instruction, mode: .textPrompt(anchorWordId: activeWordId))
    }

    func toggleVoiceDirector() async {
        if isListeningVoice {
            isListeningVoice = false
            let spoken = voiceCapture.stopAndFinalize()
            liveVoiceTranscript = ""
            player.volume = playerVolume
            guard !spoken.isEmpty else {
                statusMessage = "No voice command detected."
                return
            }
            await executeDirector(instruction: spoken, mode: .liveVoice(playheadWordId: voiceAnchorWordId ?? activeWordId))
        } else {
            errorMessage = nil
            voiceAnchorWordId = activeWordId ?? compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs)
            liveVoiceTranscript = ""
            player.volume = 0.15 // Duck preview audio while creator speaks
            do {
                try await voiceCapture.startListening { [weak self] partial in
                    self?.liveVoiceTranscript = partial
                }
                isListeningVoice = true
                statusMessage = "Listening at \(voiceAnchorWordId ?? "playhead")..."
            } catch {
                player.volume = playerVolume
                errorMessage = error.localizedDescription
            }
        }
    }

    private func executeDirector(instruction: String, mode: DirectorRequestMode) async {
        isDirecting = true
        errorMessage = nil
        statusMessage = "AI Director (\(aiConfig.provider.displayName)) processing..."
        defer { isDirecting = false }

        do {
            let service = AIDirectorService(configuration: aiConfig)
            let req = DirectorRequest(
                instruction: instruction,
                mode: mode,
                project: project,
                compiledTimeline: compiledTimeline
            )
            let validation = try await service.direct(req)
            applyPatchAndRefresh(validation.sanitizedPatch)
            if !validation.warnings.isEmpty {
                statusMessage = "\(history.lastActionSummary) (\(validation.warnings.count) guardrail note)"
            }
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "AI Director failed"
        }
    }

    // MARK: - Playback Controls

    func togglePlayPause() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if currentTimeMs >= max(0, compiledTimeline.totalOutputDurationMs - 80) {
                seek(toMs: 0)
            }
            player.playImmediately(atRate: playbackRate)
            isPlaying = true
        }
    }

    func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        if isPlaying {
            player.rate = rate
        }
    }

    func seek(toMs ms: Int) {
        let clamped = max(0, min(compiledTimeline.totalOutputDurationMs, ms))
        currentTimeMs = clamped
        activeWordId = compiledTimeline.activeWordId(atOutputTimeMs: clamped)
        let cmTime = CMTime(value: CMTimeValue(clamped), timescale: 1000)
        player.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func seek(toWord word: TranscriptWord) {
        if let outRange = compiledTimeline.wordOutputRanges[word.id] {
            seek(toMs: outRange.startMs)
        }
    }

    // MARK: - Export & Bundle Persistence

    func exportMP4(to outputURL: URL) async {
        guard let mediaURL else {
            errorMessage = "Load the Demo or import a video before exporting."
            return
        }
        isExporting = true
        exportProgress = 0
        errorMessage = nil
        statusMessage = "Exporting hardware MP4..."
        defer { isExporting = false }

        do {
            let built = try await CompositionBuilder.build(
                project: project,
                mediaURL: mediaURL,
                faceTrack: effectiveFaceTrack
            )
            _ = try await VideoExporter.exportMP4(built: built, to: outputURL) { [weak self] pct in
                Task { @MainActor in
                    self?.exportProgress = pct
                }
            }
            statusMessage = "Exported \(outputURL.lastPathComponent)"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func exportFCPXML(to outputURL: URL) {
        guard let mediaURL else {
            errorMessage = "Load the Demo or import a video before exporting FCPXML."
            return
        }
        do {
            try FCPXMLExporter.write(for: project, mediaURL: mediaURL, to: outputURL)
            statusMessage = "Exported \(outputURL.lastPathComponent) for Final Cut / DaVinci"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveProjectBundle(to url: URL) {
        do {
            try ProjectStorage.save(project, to: url)
            statusMessage = "Saved \(url.lastPathComponent)"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Internal Pipeline Sync

    private func applyPatchAndRefresh(_ patch: TimelinePatch) {
        history.apply(patch)
        statusMessage = history.lastActionSummary
        persist()
        Task { await rebuildPlayback() }
    }

    private func rebuildPlayback() async {
        let wasPlaying = isPlaying
        let previousMs = currentTimeMs
        compiledTimeline = TimelineCompiler.compile(project)

        guard let mediaURL else {
            activeWordId = compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs)
            return
        }

        do {
            let built = try await CompositionBuilder.build(
                project: project,
                mediaURL: mediaURL,
                faceTrack: effectiveFaceTrack
            )
            builtComposition = built
            player.replaceCurrentItem(with: built.makePlayerItem())
            player.volume = isListeningVoice ? 0.15 : playerVolume
            let restoredMs = min(previousMs, max(0, compiledTimeline.totalOutputDurationMs - 50))
            seek(toMs: restoredMs)
            if wasPlaying {
                player.playImmediately(atRate: playbackRate)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadFilmstrip(for url: URL, durationMs: Int, count: Int = 14) {
        filmstripThumbnails = []
        let targetURL = url
        let totalMs = max(500, durationMs)
        Task {
            let images = await Self.extractFilmstrip(url: targetURL, durationMs: totalMs, count: count)
            guard self.mediaURL == targetURL else { return }
            self.filmstripThumbnails = images
        }
    }

    nonisolated private static func extractFilmstrip(url: URL, durationMs: Int, count: Int) async -> [NSImage] {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 160, height: 100)
        generator.requestedTimeToleranceBefore = CMTime(value: 150, timescale: 1000)
        generator.requestedTimeToleranceAfter = CMTime(value: 150, timescale: 1000)

        var frames: [NSImage] = []
        let step = max(1, durationMs / max(1, count))
        for idx in 0..<count {
            let ms = min(durationMs - 50, idx * step + step / 2)
            let time = CMTime(value: CMTimeValue(max(0, ms)), timescale: 1000)
            if let cg = try? await generator.image(at: time).image {
                frames.append(NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
            }
        }
        return frames
    }

    private func setupTimeObserver() {
        let interval = CMTime(value: 1, timescale: 30)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let ms = Int((CMTimeGetSeconds(time) * 1000.0).rounded())
                guard ms >= 0 else { return }
                self.currentTimeMs = ms
                self.activeWordId = self.compiledTimeline.activeWordId(atOutputTimeMs: ms)
                if self.isPlaying && ms >= max(0, self.compiledTimeline.totalOutputDurationMs - 40) {
                    self.isPlaying = false
                }
            }
        }
    }
}
