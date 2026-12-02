import Foundation
import SwiftUI
import AppKit
@preconcurrency import AVFoundation
import UniformTypeIdentifiers
import CallcutCore
import CallcutTranscription
import CallcutMediaEngine
import CallcutAIDirector
import CallcutVideoGen

// MARK: - Director Chat Models

enum ChatAttachmentKind: String, Sendable, Equatable {
    case video
    case image
    case audio
    case text
    case file

    var icon: String {
        switch self {
        case .video: return "film"
        case .image: return "photo"
        case .audio: return "waveform"
        case .text: return "doc.text"
        case .file: return "doc"
        }
    }
}

struct ChatAttachment: Identifiable, Equatable, Sendable {
    let id: UUID
    let url: URL
    let fileName: String
    let kind: ChatAttachmentKind
    let textPreview: String?
    let fileSizeBytes: Int64

    init(url: URL) {
        self.id = UUID()
        self.url = url
        self.fileName = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        if ["mp4", "mov", "m4v", "mkv", "webm"].contains(ext) {
            self.kind = .video
        } else if ["png", "jpg", "jpeg", "heic", "webp", "gif"].contains(ext) {
            self.kind = .image
        } else if ["mp3", "wav", "m4a", "aac", "flac", "aiff"].contains(ext) {
            self.kind = .audio
        } else if ["txt", "md", "srt", "vtt", "json", "csv"].contains(ext) {
            self.kind = .text
        } else {
            self.kind = .file
        }

        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        self.fileSizeBytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0

        if self.kind == .text, let content = try? String(contentsOf: url, encoding: .utf8) {
            self.textPreview = String(content.prefix(4000))
        } else {
            self.textPreview = nil
        }
    }

    var formattedSize: String {
        guard fileSizeBytes > 0 else { return "" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: fileSizeBytes)
    }
}

// MARK: - Unified Chat Model Selector

enum ChatModelSelection: Equatable, Sendable, Hashable {
    case seedance(SeedanceModelTier)
    case director(AIProviderKind)

    var displayName: String {
        switch self {
        case .seedance(let tier): return tier.displayName
        case .director(let kind):
            switch kind {
            case .localOffline: return "Local Director"
            case .gemini: return "Gemini"
            case .openAICompatible: return "OpenAI"
            case .anthropic: return "Claude"
            }
        }
    }

    var shortName: String {
        switch self {
        case .seedance(let tier): return "Seedance \(tier.shortLabel)"
        case .director(let kind):
            switch kind {
            case .localOffline: return "Local Director"
            case .gemini: return "Gemini"
            case .openAICompatible: return "OpenAI"
            case .anthropic: return "Claude"
            }
        }
    }

    var isVideoGenerator: Bool {
        if case .seedance = self { return true }
        return false
    }

    var icon: String {
        switch self {
        case .seedance: return "wand.and.rays"
        case .director: return "sparkles"
        }
    }
}

struct DirectorChatMessage: Identifiable, Equatable, Sendable {
    enum Role: Sendable, Equatable {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    let text: String
    let timestamp: Date
    let timeframeLabel: String?
    let modelLabel: String?
    let attachments: [ChatAttachment]
    let appliedTags: [String]
    let generatedTake: GeneratedTake?
    let isVoice: Bool
    let isError: Bool
    let canUndo: Bool

    init(
        id: UUID = UUID(),
        role: Role,
        text: String,
        timestamp: Date = Date(),
        timeframeLabel: String? = nil,
        modelLabel: String? = nil,
        attachments: [ChatAttachment] = [],
        appliedTags: [String] = [],
        generatedTake: GeneratedTake? = nil,
        isVoice: Bool = false,
        isError: Bool = false,
        canUndo: Bool = false
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
        self.timeframeLabel = timeframeLabel
        self.modelLabel = modelLabel
        self.attachments = attachments
        self.appliedTags = appliedTags
        self.generatedTake = generatedTake
        self.isVoice = isVoice
        self.isError = isError
        self.canUndo = canUndo
    }
}

// MARK: - Timeline Clip Selection

/// Which clip is currently selected on the timeline (for Delete / ⌫, context menu, and toolbar trash).
enum TimelineClipSelection: Equatable, Sendable {
    case main
    case overlay(UUID)
}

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
    var assetThumbnails: [UUID: NSImage] = [:]
    var assetFilmstrips: [UUID: [NSImage]] = [:]

    // MARK: - Playback & Selection State
    let player = AVPlayer()
    var isPlaying = false
    var playbackRate: Float = 1.0
    var playerVolume: Float = 1.0
    var currentTimeMs: Int = 0
    var activeWordId: String?
    /// Creator-selected output timeline timeframe (dragged on the clip or marked with In/Out).
    var selectedRangeMs: TimeRangeMs?
    var isMainTrackMuted: Bool = false
    var isMainTrackHidden: Bool = false
    var isMainTrackLocked: Bool = false
    /// Clip currently selected on the timeline (click a clip to select, ⌫ / Delete to remove).
    var selectedClip: TimelineClipSelection?

    var hasTimelineMedia: Bool {
        mediaURL != nil
            || !project.appendedVideos.isEmpty
            || !project.imageOverlays.isEmpty
            || !project.audioOverlays.isEmpty
    }

    // MARK: - AI Director, Chat & Voice State
    var aiConfig = AIDirectorConfiguration(provider: .localOffline)
    var promptText: String = ""
    var chatMessages: [DirectorChatMessage] = []
    var pendingAttachments: [ChatAttachment] = []
    var isListeningVoice = false
    var liveVoiceTranscript: String = ""
    var isDirecting = false
    var isAnalyzingMedia = false
    var isExporting = false
    var exportProgress: Double = 0

    // MARK: - Seedance AI Video Generation (ElevenLabs Backbone — Unified in Chat)
    var selectedChatModel: ChatModelSelection = .seedance(.seedance2_5Free)
    var videoGenConfig = VideoGenConfiguration()
    var selectedSeedanceModel: SeedanceModelTier = .seedance2_5Free
    var genRawInstruction: String = ""
    var genCustomEnhancedPrompt: String = ""
    var genSelectedPreset: ShotPromptPreset? = nil
    var genReferences: [GenerationReference] = []
    var genReferenceThumbnails: [UUID: NSImage] = [:]
    var genAspectRatio: AspectRatio = .vertical9x16
    var genDurationSeconds: Int = 5
    var genResolution: VideoGenResolution = .p480
    var genNativeAudio: Bool = true
    var genVoiceId: String = ""
    var genRevisingTake: GeneratedTake? = nil
    var generatedTakes: [GeneratedTake] = []
    var generatedTakeThumbnails: [UUID: NSImage] = [:]
    var isGeneratingVideo: Bool = false
    var activeGenerationStatus: GenerationJobStatus? = nil
    var isGeneratingSFXForTakeId: UUID? = nil
    var isListeningGenVoice: Bool = false
    var liveGenVoiceTranscript: String = ""
    var creditLedger = CreditLedgerSnapshot()

    var activeShotPlan: DirectedShotPlan {
        let basePlan: DirectedShotPlan
        if let revising = genRevisingTake {
            basePlan = ShotPromptDirector.revise(
                previous: revising.request,
                revisionInstruction: genRawInstruction,
                isBYOK: videoGenConfig.isBYOK
            )
        } else {
            basePlan = ShotPromptDirector.plan(
                rawInstruction: genRawInstruction,
                model: selectedSeedanceModel,
                references: genReferences,
                aspectRatio: genAspectRatio,
                durationSeconds: genDurationSeconds,
                resolution: genResolution,
                generateNativeAudio: genNativeAudio,
                elevenLabsVoiceId: genVoiceId.isEmpty ? nil : genVoiceId,
                preset: genSelectedPreset,
                isBYOK: videoGenConfig.isBYOK
            )
        }
        return basePlan
    }

    // MARK: - Feedback
    var statusMessage: String = "Ready"
    var errorMessage: String?
    var showSettingsSheet = false

    /// Location of the saved `.callcut` bundle. When set, every edit is autosaved.
    private(set) var bundleURL: URL?

    private var timeObserverToken: Any?
    private var keyMonitor: Any?
    private var voiceAnchorWordId: String?
    private let voiceCapture = LiveVoiceCaptureService()
    private var builtComposition: BuiltComposition?
    private var rebuildGeneration: Int = 0

    var project: CallcutProject { history.current }

    init() {
        let placeholder = CallcutProject(
            name: "Untitled",
            media: MediaReference(fileName: "", localPath: "", durationMs: 0)
        )
        self.history = TimelineHistory(initialProject: placeholder)
        self.compiledTimeline = TimelineCompiler.compile(placeholder)
        setupTimeObserver()
    }

    /// Stops playback and releases the player observer before the Studio is closed.
    func tearDown() {
        removeKeyboardMonitor()
        player.pause()
        isPlaying = false
        if isListeningVoice || isListeningGenVoice {
            _ = voiceCapture.stopAndFinalize()
            isListeningVoice = false
            isListeningGenVoice = false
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
        loadGeneratedTakesFromCache()
    }

    /// Opens a previously saved project from the library.
    func openProject(_ project: CallcutProject, bundleURL: URL) async {
        isAnalyzingMedia = true
        errorMessage = nil
        statusMessage = "Opening \(project.name)..."
        defer { isAnalyzingMedia = false }

        let url = URL(fileURLWithPath: project.media.localPath)
        self.bundleURL = bundleURL
        mediaURL = project.media.localPath.isEmpty ? nil : url
        var loaded = project
        if !loaded.media.localPath.isEmpty && !loaded.mediaAssets.contains(where: { $0.localPath == loaded.media.localPath }) {
            loaded.mediaAssets.insert(ProjectMediaAsset(
                fileName: loaded.media.fileName,
                localPath: loaded.media.localPath,
                kind: .video,
                durationMs: loaded.media.durationMs,
                width: loaded.media.width,
                height: loaded.media.height,
                fps: loaded.media.fps
            ), at: 0)
        }
        history.replaceProject(loaded, summary: "Opened \(loaded.name)")
        if let mediaURL {
            faceTrack = (try? await FaceTracker.analyze(mediaURL: mediaURL)) ?? .centered
            loadFilmstrip(for: mediaURL, durationMs: loaded.media.durationMs)
        }
        loadMissingAssetThumbnails()
        loadGeneratedTakesFromCache()
        await rebuildPlayback()
        statusMessage = "Opened \(loaded.name) — \(loaded.mediaAssets.count) media file(s)"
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
            var demoProject = DemoProjectFactory.makeSampleCreatorProject(mediaURL: demoURL)
            demoProject.mediaAssets = [
                ProjectMediaAsset(
                    fileName: demoProject.media.fileName,
                    localPath: demoProject.media.localPath,
                    kind: .video,
                    durationMs: demoProject.media.durationMs,
                    width: demoProject.media.width,
                    height: demoProject.media.height,
                    fps: demoProject.media.fps
                )
            ]
            mediaURL = demoURL
            faceTrack = .centered
            selectedRangeMs = nil
            history.replaceProject(demoProject, summary: "Loaded Founder Launch Demo")
            await rebuildPlayback()
            loadFilmstrip(for: demoURL, durationMs: demoProject.media.durationMs)
            loadMissingAssetThumbnails()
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
            let rawSec = CMTimeGetSeconds(duration)
            let durationMs = rawSec.isFinite && rawSec > 0 ? max(1000, Int((rawSec * 1000.0).rounded())) : 1000
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            let rawNaturalSize = try await videoTracks.first?.load(.naturalSize) ?? CGSize(width: 1920, height: 1080)
            let preferredTransform = try await videoTracks.first?.load(.preferredTransform) ?? .identity
            let orientedSize = rawNaturalSize.applying(preferredTransform)
            let naturalWidth = max(2, Int(abs(orientedSize.width).rounded()))
            let naturalHeight = max(2, Int(abs(orientedSize.height).rounded()))
            let rawFps = Double(try await videoTracks.first?.load(.nominalFrameRate) ?? 30.0)
            let fps = rawFps.isFinite && rawFps > 0 ? rawFps : 30.0

            let mediaRef = MediaReference(
                fileName: url.lastPathComponent,
                localPath: url.path,
                durationMs: durationMs,
                width: naturalWidth,
                height: naturalHeight,
                fps: fps
            )

            // Transcribe locally via Apple Speech only when the clip actually contains an audio track;
            // gracefully fall back to raw clip if silent or permission denied.
            let hasAudioTrack = await AppleSpeechTranscriptionEngine.hasReadableAudioTrack(in: url)
            var transcribedWords: [TranscriptWord] = []
            var transcriptionSkipReason: String?
            if hasAudioTrack {
                do {
                    let engine = makeActiveTranscriptionEngine()
                    let result = try await engine.transcribe(mediaURL: url, locale: Locale(identifier: "en-US"))
                    transcribedWords = result.words
                } catch {
                    transcriptionSkipReason = error.localizedDescription
                }
            }

            // Preserve any existing bin assets & overlays if replacing main track explicitly
            var existingAssets = project.mediaAssets
            let mainAsset = ProjectMediaAsset(
                fileName: mediaRef.fileName,
                localPath: mediaRef.localPath,
                kind: .video,
                durationMs: mediaRef.durationMs,
                width: mediaRef.width,
                height: mediaRef.height,
                fps: mediaRef.fps
            )
            if !existingAssets.contains(where: { $0.localPath == mainAsset.localPath }) {
                existingAssets.insert(mainAsset, at: 0)
            }

            let newProject = CallcutProject(
                name: project.name == "Untitled" ? url.deletingPathExtension().lastPathComponent : project.name,
                media: mediaRef,
                mediaAssets: existingAssets,
                appendedVideos: project.appendedVideos,
                imageOverlays: project.imageOverlays,
                audioOverlays: project.audioOverlays,
                words: transcribedWords,
                stylePreset: project.stylePreset == .editorialClean ? .founderMinimal : project.stylePreset,
                aspectRatio: naturalHeight > naturalWidth ? .vertical9x16 : .landscape16x9
            )

            mediaURL = url
            selectedRangeMs = nil
            faceTrack = (try? await FaceTracker.analyze(mediaURL: url)) ?? .centered
            history.replaceProject(newProject, summary: "Imported \(url.lastPathComponent)")
            persist()
            await rebuildPlayback()
            loadFilmstrip(for: url, durationMs: durationMs)
            loadMissingAssetThumbnails()

            if !transcribedWords.isEmpty {
                statusMessage = "Transcribed \(transcribedWords.count) words locally. Ready to direct!"
            } else if !hasAudioTrack {
                statusMessage = "Imported \(url.lastPathComponent) (no audio track) — drag any timeframe to edit with AI"
            } else if let transcriptionSkipReason {
                statusMessage = "Imported raw clip (transcription skipped: \(transcriptionSkipReason))"
            } else {
                statusMessage = "Imported \(url.lastPathComponent) — no speech detected; drag any timeframe to edit with AI"
            }
            return true
        } catch {
            errorMessage = "Import failed: \(error.localizedDescription)"
            return false
        }
    }

    /// Additive multi-file importer: supports videos, audio, images, and documents simultaneously
    /// WITHOUT replacing existing media in the project.
    /// By default (`addToTimeline: false`), adds imported files cleanly into the Media Bin so the
    /// timeline stays blank until you drag items into it.
    func importMediaFiles(_ urls: [URL], addToTimeline: Bool = false) async {
        guard !urls.isEmpty else { return }
        isAnalyzingMedia = true
        errorMessage = nil
        statusMessage = "Importing \(urls.count) media file(s)..."
        defer { isAnalyzingMedia = false }

        var remaining = urls

        // Only auto-populate the main track if caller explicitly asked to add straight to timeline.
        if addToTimeline, mediaURL == nil,
           let firstVideoIdx = remaining.firstIndex(where: { MediaAssetKind.infer(fromPath: $0.path) == .video }) {
            let primaryURL = remaining.remove(at: firstVideoIdx)
            _ = await importVideo(from: primaryURL)
        }

        var ops: [PatchOperation] = []
        var importedCount = 0
        var imageCursorMs = selectedRangeMs?.startMs ?? currentTimeMs
        var audioCursorMs = selectedRangeMs?.startMs ?? currentTimeMs

        for url in remaining {
            let kind = MediaAssetKind.infer(fromPath: url.path)
            let asset = await inspectMediaAsset(url: url, kind: kind)
            ops.append(.addMediaAsset(asset: asset))
            importedCount += 1

            guard addToTimeline else { continue }
            switch kind {
            case .video:
                let startMs = selectedRangeMs?.startMs ?? 0
                let overlay = TimelineClipOverlay(
                    assetId: asset.id,
                    fileName: asset.fileName,
                    localPath: asset.localPath,
                    kind: .video,
                    outputStartMs: startMs,
                    durationMs: asset.durationMs,
                    volume: 1.0
                )
                ops.append(.addTimelineOverlay(overlay: overlay))
            case .image:
                let dur = selectedRangeMs?.durationMs ?? 4000
                let overlay = TimelineClipOverlay(
                    assetId: asset.id,
                    fileName: asset.fileName,
                    localPath: asset.localPath,
                    kind: .image,
                    outputStartMs: imageCursorMs,
                    durationMs: dur,
                    opacity: 1.0,
                    scale: 1.0
                )
                ops.append(.addTimelineOverlay(overlay: overlay))
                imageCursorMs += dur
            case .audio:
                let overlay = TimelineClipOverlay(
                    assetId: asset.id,
                    fileName: asset.fileName,
                    localPath: asset.localPath,
                    kind: .audio,
                    outputStartMs: audioCursorMs,
                    durationMs: asset.durationMs,
                    volume: 0.7
                )
                ops.append(.addTimelineOverlay(overlay: overlay))
                audioCursorMs += min(asset.durationMs, 10_000)
            case .document:
                break
            }
        }

        if !ops.isEmpty {
            let label = importedCount == 1
                ? "Imported \(remaining.first?.lastPathComponent ?? "media")"
                : "Imported \(importedCount) media files"
            applyPatchAndRefresh(TimelinePatch(summary: label, operations: ops))
            loadMissingAssetThumbnails()
        }
    }

    /// Places a Media Bin asset onto the timeline (called when dragging from Media Bin, double-clicking, or clicking +).
    /// First video initializes the Main track; every subsequent video/image/audio stacks cleanly as its own track!
    func addAssetToTimeline(_ asset: ProjectMediaAsset, atMs: Int? = nil) {
        switch asset.kind {
        case .video:
            if mediaURL == nil {
                Task { _ = await importVideo(from: URL(fileURLWithPath: asset.localPath)) }
                return
            }
            let start = atMs ?? selectedRangeMs?.startMs ?? 0
            let overlay = TimelineClipOverlay(
                assetId: asset.id,
                fileName: asset.fileName,
                localPath: asset.localPath,
                kind: .video,
                outputStartMs: start,
                durationMs: asset.durationMs,
                volume: 1.0
            )
            applyPatchAndRefresh(TimelinePatch(
                summary: "Stacked \(asset.fileName) on timeline",
                operations: [.addTimelineOverlay(overlay: overlay)]
            ))
            selectClip(.overlay(overlay.id))
        case .image:
            let start = atMs ?? selectedRangeMs?.startMs ?? currentTimeMs
            let dur = selectedRangeMs?.durationMs ?? 4000
            let overlay = TimelineClipOverlay(
                assetId: asset.id,
                fileName: asset.fileName,
                localPath: asset.localPath,
                kind: .image,
                outputStartMs: start,
                durationMs: dur,
                opacity: 1.0,
                scale: 1.0
            )
            applyPatchAndRefresh(TimelinePatch(
                summary: "Added image \(asset.fileName) to timeline",
                operations: [.addTimelineOverlay(overlay: overlay)]
            ))
            selectClip(.overlay(overlay.id))
        case .audio:
            let start = atMs ?? selectedRangeMs?.startMs ?? currentTimeMs
            let overlay = TimelineClipOverlay(
                assetId: asset.id,
                fileName: asset.fileName,
                localPath: asset.localPath,
                kind: .audio,
                outputStartMs: start,
                durationMs: asset.durationMs,
                volume: 0.7
            )
            applyPatchAndRefresh(TimelinePatch(
                summary: "Added audio \(asset.fileName) to timeline",
                operations: [.addTimelineOverlay(overlay: overlay)]
            ))
            selectClip(.overlay(overlay.id))
        case .document:
            addAttachments(from: [URL(fileURLWithPath: asset.localPath)])
            statusMessage = "Attached \(asset.fileName) to Director chat"
        }
    }

    func placeAssetById(_ idString: String, atMs: Int? = nil) {
        guard let uuid = UUID(uuidString: idString),
              let asset = project.mediaAssets.first(where: { $0.id == uuid }) else { return }
        addAssetToTimeline(asset, atMs: atMs)
    }

    func moveTimelineOverlay(_ id: UUID, toStartMs ms: Int) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Moved clip to \(formatRange(TimeRangeMs(startMs: ms, endMs: ms + 1000)))",
            operations: [.moveTimelineOverlay(id: id, outputStartMs: max(0, ms))]
        ))
    }

    func toggleOverlayHidden(_ id: UUID) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Toggled track visibility",
            operations: [.toggleTimelineOverlayHidden(id: id)]
        ))
    }

    func toggleOverlayMuted(_ id: UUID) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Toggled track audio",
            operations: [.toggleTimelineOverlayMuted(id: id)]
        ))
    }

    func toggleOverlayLocked(_ id: UUID) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Toggled track lock",
            operations: [.toggleTimelineOverlayLocked(id: id)]
        ))
    }

    // MARK: - Timeline Clip Selection & Deletion

    func selectClip(_ selection: TimelineClipSelection?) {
        selectedClip = selection
        if selection != nil {
            selectedRangeMs = nil
            // Release keyboard focus from any sidebar TextField so pressing Delete (⌫) removes this clip.
            resignTextFieldFocus()
        }
    }

    private func resignTextFieldFocus() {
        if let window = NSApp.keyWindow, window.firstResponder is NSText {
            window.makeFirstResponder(nil)
        }
    }

    func isClipSelected(_ selection: TimelineClipSelection) -> Bool {
        selectedClip == selection
    }

    var canDeleteSelection: Bool {
        selectedClip != nil || selectedRangeMs != nil
    }

    /// Deletes the selected clip (or cuts the selected timeframe). Returns `true` if anything was handled.
    @discardableResult
    func deleteSelection() -> Bool {
        if let clip = selectedClip {
            switch clip {
            case .main:
                deleteMainClip()
            case .overlay(let id):
                deleteOverlayClip(id)
            }
            return true
        }
        if selectedRangeMs != nil {
            cutWordAtPlayhead()
            return true
        }
        return false
    }

    func deleteOverlayClip(_ id: UUID) {
        let all = project.appendedVideos + project.imageOverlays + project.audioOverlays
        guard let clip = all.first(where: { $0.id == id }) else {
            if selectedClip == .overlay(id) { selectedClip = nil }
            return
        }
        guard !clip.isLocked else {
            statusMessage = "\(clip.fileName) is locked — unlock the track to delete it"
            return
        }
        if selectedClip == .overlay(id) { selectedClip = nil }
        applyPatchAndRefresh(TimelinePatch(
            summary: "Deleted \(clip.fileName) from timeline",
            operations: [.removeTimelineOverlay(id: id)]
        ))
    }

    /// Removes the main (primary) clip. If other videos are stacked on the timeline, the earliest one
    /// is promoted to become the new main clip so playback keeps working. Fully undoable (⌘Z).
    func deleteMainClip() {
        guard mediaURL != nil || !project.media.localPath.isEmpty else { return }
        guard !isMainTrackLocked else {
            statusMessage = "Main track is locked — unlock it to delete the clip"
            return
        }
        let removedName = project.media.fileName
        player.pause()
        isPlaying = false
        selectedClip = nil
        selectedRangeMs = nil

        var next = project
        next.words = []
        next.deletedWordIds = []
        next.deletedTimeRanges = []
        next.zooms = []
        next.timeZooms = []
        next.callouts = []
        next.timeCallouts = []

        let promotable = next.appendedVideos
            .filter { FileManager.default.fileExists(atPath: $0.localPath) }
            .min(by: { $0.outputStartMs < $1.outputStartMs })

        let summary: String
        if let promoted = promotable {
            next.appendedVideos.removeAll { $0.id == promoted.id }
            let asset = next.mediaAssets.first(where: { $0.id == promoted.assetId || $0.localPath == promoted.localPath })
            next.media = MediaReference(
                fileName: promoted.fileName,
                localPath: promoted.localPath,
                durationMs: max(500, asset?.durationMs ?? promoted.durationMs),
                width: asset?.width ?? 1920,
                height: asset?.height ?? 1080,
                fps: asset?.fps ?? 30.0
            )
            summary = "Deleted \(removedName) — \(promoted.fileName) is now the main clip"
        } else {
            next.media = MediaReference(fileName: "", localPath: "", durationMs: 0)
            summary = removedName.isEmpty ? "Deleted main clip" : "Deleted \(removedName) from timeline"
        }

        history.commit(next, summary: summary)
        statusMessage = summary
        persist()
        Task { await rebuildPlayback() }
    }

    /// Kept for the track "•••" menu.
    func clearMainTrack() {
        deleteMainClip()
    }

    // MARK: - Keyboard (Delete / ⌫)

    func installKeyboardMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = Self.makeLocalKeyMonitor { [weak self] keyCode, flags, isEditingText in
            guard let self else { return false }
            return self.handleDeleteKey(keyCode: keyCode, flags: flags, isEditingText: isEditingText)
        }
    }

    nonisolated private static func makeLocalKeyMonitor(
        handler: @escaping @MainActor (UInt16, NSEvent.ModifierFlags, Bool) -> Bool
    ) -> Any? {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard Thread.isMainThread else { return event }
            let keyCode = event.keyCode
            let flags = event.modifierFlags
                .intersection(.deviceIndependentFlagsMask)
                .subtracting([.function, .numericPad, .capsLock])
            let handled = MainActor.assumeIsolated { () -> Bool in
                let window = NSApp.keyWindow
                let isEditingText = window?.firstResponder is NSText
                let isSheet = window?.isSheet ?? false
                return handler(keyCode, flags, isEditingText || isSheet)
            }
            return handled ? nil : event
        }
    }

    func removeKeyboardMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func handleDeleteKey(keyCode: UInt16, flags: NSEvent.ModifierFlags, isEditingText: Bool) -> Bool {
        // 51 = Delete (⌫), 117 = Forward Delete (⌦)
        guard keyCode == 51 || keyCode == 117 else { return false }
        guard flags.isEmpty, !isEditingText else { return false }
        return deleteSelection()
    }

    func removeMediaAsset(_ asset: ProjectMediaAsset) {
        assetThumbnails[asset.id] = nil
        assetFilmstrips[asset.id] = nil
        applyPatchAndRefresh(TimelinePatch(
            summary: "Removed \(asset.fileName) from Media Bin",
            operations: [.removeMediaAsset(id: asset.id)]
        ))
    }

    func removeTimelineOverlay(_ id: UUID) {
        deleteOverlayClip(id)
    }

    func updateOverlayVolume(_ id: UUID, volume: Double) {
        applyPatchAndRefresh(TimelinePatch(
            summary: "Updated audio track volume (\(Int((volume * 100).rounded()))%)",
            operations: [.updateTimelineOverlayVolume(id: id, volume: volume)]
        ))
    }

    private func inspectMediaAsset(url: URL, kind: MediaAssetKind) async -> ProjectMediaAsset {
        switch kind {
        case .video:
            let avAsset = AVURLAsset(url: url)
            let duration = (try? await avAsset.load(.duration)) ?? CMTime(value: 4, timescale: 1)
            let rawSec = CMTimeGetSeconds(duration)
            let durationMs = rawSec.isFinite && rawSec > 0 ? max(500, Int((rawSec * 1000.0).rounded())) : 4000
            let vTrack = try? await avAsset.loadTracks(withMediaType: .video).first
            let rawSize = (try? await vTrack?.load(.naturalSize)) ?? CGSize(width: 1920, height: 1080)
            let transform = (try? await vTrack?.load(.preferredTransform)) ?? .identity
            let oriented = rawSize.applying(transform)
            let rawFps = Double((try? await vTrack?.load(.nominalFrameRate)) ?? 30.0)
            let fps = rawFps.isFinite && rawFps > 0 ? rawFps : 30.0
            return ProjectMediaAsset(
                fileName: url.lastPathComponent,
                localPath: url.path,
                kind: .video,
                durationMs: durationMs,
                width: max(2, Int(abs(oriented.width).rounded())),
                height: max(2, Int(abs(oriented.height).rounded())),
                fps: fps
            )
        case .audio:
            let avAsset = AVURLAsset(url: url)
            let duration = (try? await avAsset.load(.duration)) ?? CMTime(value: 5, timescale: 1)
            let rawSec = CMTimeGetSeconds(duration)
            let durationMs = rawSec.isFinite && rawSec > 0 ? max(500, Int((rawSec * 1000.0).rounded())) : 5000
            return ProjectMediaAsset(
                fileName: url.lastPathComponent,
                localPath: url.path,
                kind: .audio,
                durationMs: durationMs,
                width: 1,
                height: 1,
                fps: 30.0
            )
        case .image:
            let size = NSImage(contentsOf: url)?.size ?? CGSize(width: 1920, height: 1080)
            return ProjectMediaAsset(
                fileName: url.lastPathComponent,
                localPath: url.path,
                kind: .image,
                durationMs: 4000,
                width: max(1, Int(size.width)),
                height: max(1, Int(size.height)),
                fps: 30.0
            )
        case .document:
            return ProjectMediaAsset(
                fileName: url.lastPathComponent,
                localPath: url.path,
                kind: .document,
                durationMs: 1000
            )
        }
    }

    private func loadMissingAssetThumbnails() {
        for asset in project.mediaAssets {
            let id = asset.id
            let url = URL(fileURLWithPath: asset.localPath)
            let kind = asset.kind
            let dur = asset.durationMs
            guard FileManager.default.fileExists(atPath: url.path) else { continue }

            if kind == .image {
                if assetThumbnails[id] == nil, let img = NSImage(contentsOf: url) {
                    assetThumbnails[id] = img
                }
            } else if kind == .video {
                if assetThumbnails[id] == nil || assetFilmstrips[id] == nil {
                    Task {
                        let frames = await Self.extractFilmstrip(url: url, durationMs: max(500, dur), count: 6)
                        guard !frames.isEmpty else { return }
                        self.assetFilmstrips[id] = frames
                        if self.assetThumbnails[id] == nil {
                            self.assetThumbnails[id] = frames[min(1, frames.count - 1)]
                        }
                    }
                }
            }
        }
    }

    func retryTranscription() async {
        guard let mediaURL else { return }
        isAnalyzingMedia = true
        errorMessage = nil
        statusMessage = "Transcribing clip..."
        defer { isAnalyzingMedia = false }
        guard await AppleSpeechTranscriptionEngine.hasReadableAudioTrack(in: mediaURL) else {
            statusMessage = "This clip has no audio track — drag any timeframe on the timeline to edit with AI!"
            return
        }
        do {
            let engine = makeActiveTranscriptionEngine()
            let result = try await engine.transcribe(mediaURL: mediaURL, locale: Locale(identifier: "en-US"))
            var updated = project
            updated.words = result.words
            history.replaceProject(updated, summary: "Transcribed \(result.words.count) words")
            persist()
            await rebuildPlayback()
            if result.words.isEmpty {
                statusMessage = "No speech detected — drag any timeframe on the timeline to edit with AI!"
            } else {
                statusMessage = "Transcribed \(result.words.count) words. Ready to edit!"
            }
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "Transcription unavailable — drag any timeframe on the timeline to edit with AI!"
        }
    }

    // MARK: - Timeline Timeframe Selection

    func setSelection(startMs: Int, endMs: Int) {
        let maxMs = max(0, compiledTimeline.totalOutputDurationMs)
        guard maxMs > 0 else {
            selectedRangeMs = nil
            return
        }
        let lo = max(0, min(maxMs, min(startMs, endMs)))
        let hi = max(0, min(maxMs, max(startMs, endMs)))
        guard hi - lo >= 150 else { return }
        selectedClip = nil
        selectedRangeMs = TimeRangeMs(startMs: lo, endMs: hi)
        resignTextFieldFocus()
    }

    func clearSelection() {
        selectedRangeMs = nil
    }

    func setInPointAtPlayhead() {
        let maxMs = max(0, compiledTimeline.totalOutputDurationMs)
        guard maxMs > 200 else { return }
        let start = max(0, min(maxMs - 200, currentTimeMs))
        let end: Int
        if let existing = selectedRangeMs, existing.endMs >= start + 250 {
            end = min(maxMs, existing.endMs)
        } else {
            end = min(maxMs, start + 4000)
        }
        selectedRangeMs = TimeRangeMs(startMs: start, endMs: end)
        statusMessage = "Selected \(formatRange(selectedRangeMs!)) — ask AI to edit it!"
    }

    func setOutPointAtPlayhead() {
        let maxMs = max(0, compiledTimeline.totalOutputDurationMs)
        guard maxMs > 200 else { return }
        let end = max(200, min(maxMs, currentTimeMs))
        let start: Int
        if let existing = selectedRangeMs, existing.startMs <= end - 250 {
            start = max(0, existing.startMs)
        } else {
            start = max(0, end - 4000)
        }
        selectedRangeMs = TimeRangeMs(startMs: start, endMs: end)
        statusMessage = "Selected \(formatRange(selectedRangeMs!)) — ask AI to edit it!"
    }

    func selectRangeAroundPlayhead(durationMs: Int = 4000) {
        let maxMs = max(0, compiledTimeline.totalOutputDurationMs)
        guard maxMs > 200 else { return }
        let span = min(durationMs, maxMs)
        let start = min(max(0, currentTimeMs), max(0, maxMs - span))
        let end = min(maxMs, start + span)
        selectedRangeMs = TimeRangeMs(startMs: start, endMs: end)
        statusMessage = "Selected \(formatRange(selectedRangeMs!)) — ask AI to edit it!"
    }

    func playSelectedRange() {
        guard let sel = selectedRangeMs else {
            togglePlayPause()
            return
        }
        seek(toMs: sel.startMs)
        player.playImmediately(atRate: playbackRate)
        isPlaying = true
    }

    private func selectedSourceRangeOrPlayheadFallback(fallbackDurationMs: Int = 3000) -> TimeRangeMs? {
        if let outSel = selectedRangeMs,
           let src = compiledTimeline.sourceRange(forOutputRange: outSel) {
            return src
        }
        let maxSrc = project.media.durationMs
        guard maxSrc > 0 else { return nil }
        let startSrc = compiledTimeline.sourceTimeMs(forOutputTimeMs: currentTimeMs)
            ?? min(currentTimeMs, max(0, maxSrc - 500))
        let endSrc = min(maxSrc, startSrc + fallbackDurationMs)
        guard endSrc > startSrc else { return nil }
        return TimeRangeMs(startMs: startSrc, endMs: endSrc)
    }

    private func formatRange(_ r: TimeRangeMs) -> String {
        func fmt(_ ms: Int) -> String {
            let s = max(0, ms) / 1000
            return String(format: "%02d:%02d", s / 60, s % 60)
        }
        return "\(fmt(r.startMs))–\(fmt(r.endMs))"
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
        if let outSel = selectedRangeMs,
           let srcRange = compiledTimeline.sourceRange(forOutputRange: outSel) {
            let label = formatRange(outSel)
            selectedRangeMs = nil
            applyPatchAndRefresh(TimelinePatch(
                summary: "Cut \(label)",
                operations: [.cutTimeRange(startMs: srcRange.startMs, endMs: srcRange.endMs, reason: "Timeline range cut")]
            ))
            return
        }
        let targetId = activeWordId ?? compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs)
        guard let targetId, let word = project.words.first(where: { $0.id == targetId }) else {
            statusMessage = "Drag a timeframe on the timeline (or press I / O) to cut a section."
            return
        }
        toggleWordCut(word)
    }

    func trimToSelectedRange() {
        guard let outSel = selectedRangeMs,
              let srcRange = compiledTimeline.sourceRange(forOutputRange: outSel) else {
            statusMessage = "Select a timeframe on the timeline first."
            return
        }
        let label = formatRange(outSel)
        selectedRangeMs = nil
        applyPatchAndRefresh(TimelinePatch(
            summary: "Kept only \(label)",
            operations: [.trimToTimeRange(startMs: srcRange.startMs, endMs: srcRange.endMs, reason: "Trim to selection")]
        ))
    }

    func addZoomAtPlayhead(scale: Double, easing: ZoomEasing = .springSmooth) {
        let pct = Int((scale * 100).rounded())
        if let outSel = selectedRangeMs,
           let srcRange = compiledTimeline.sourceRange(forOutputRange: outSel) {
            applyPatchAndRefresh(TimelinePatch(
                summary: "Added \(pct)% zoom on \(formatRange(outSel))",
                operations: [.addTimeZoom(startMs: srcRange.startMs, endMs: srcRange.endMs, scale: scale, easing: easing)]
            ))
            return
        }
        let kept = project.words.filter { !project.deletedWordIds.contains($0.id) }
        if !kept.isEmpty {
            let anchorId = activeWordId ?? compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs) ?? kept[0].id
            let startIdx = kept.firstIndex(where: { $0.id == anchorId }) ?? 0
            let endIdx = min(kept.count - 1, startIdx + 5)
            applyPatchAndRefresh(TimelinePatch(
                summary: "Added \(pct)% zoom at '\(kept[startIdx].text)'",
                operations: [.addZoom(startWordId: kept[startIdx].id, endWordId: kept[endIdx].id, scale: scale, easing: easing)]
            ))
            return
        }
        guard let srcRange = selectedSourceRangeOrPlayheadFallback() else {
            statusMessage = "Import a video before adding zooms."
            return
        }
        applyPatchAndRefresh(TimelinePatch(
            summary: "Added \(pct)% zoom at playhead",
            operations: [.addTimeZoom(startMs: srcRange.startMs, endMs: srcRange.endMs, scale: scale, easing: easing)]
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
        if let outSel = selectedRangeMs,
           let srcRange = compiledTimeline.sourceRange(forOutputRange: outSel) {
            applyPatchAndRefresh(TimelinePatch(
                summary: "Added callout '\(trimmed)' on \(formatRange(outSel))",
                operations: [.addTimeCallout(startMs: srcRange.startMs, endMs: srcRange.endMs, text: trimmed, style: style)]
            ))
            return
        }
        let kept = project.words.filter { !project.deletedWordIds.contains($0.id) }
        if !kept.isEmpty {
            let anchorId = activeWordId ?? compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs) ?? kept[0].id
            applyPatchAndRefresh(TimelinePatch(
                summary: "Added callout '\(trimmed)'",
                operations: [.addCallout(atWordId: anchorId, durationWords: durationWords, text: trimmed, style: style)]
            ))
            return
        }
        guard let srcRange = selectedSourceRangeOrPlayheadFallback() else {
            statusMessage = "Import a video before adding callouts."
            return
        }
        applyPatchAndRefresh(TimelinePatch(
            summary: "Added callout '\(trimmed)'",
            operations: [.addTimeCallout(startMs: srcRange.startMs, endMs: srcRange.endMs, text: trimmed, style: style)]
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

    // MARK: - AI Director Chat, Attachments & Live Voice

    func addAttachments(from urls: [URL]) {
        for url in urls {
            guard !pendingAttachments.contains(where: { $0.url == url }) else { continue }
            pendingAttachments.append(ChatAttachment(url: url))
        }
    }

    func removePendingAttachment(_ id: UUID) {
        pendingAttachments.removeAll { $0.id == id }
    }

    func clearChat() {
        chatMessages.removeAll()
    }

    func selectChatModel(_ selection: ChatModelSelection) {
        selectedChatModel = selection
        switch selection {
        case .seedance(let tier):
            selectSeedanceModel(tier)
            Task { await refreshCredits() }
        case .director(let kind):
            aiConfig.provider = kind
            aiConfig.fastModel = kind.defaultFastModel
            aiConfig.deepModel = kind.defaultDeepModel
        }
    }

    func submitTextPrompt(_ customPrompt: String? = nil) async {
        let instruction = (customPrompt ?? promptText).trimmingCharacters(in: .whitespacesAndNewlines)
        let attachmentsToSend = customPrompt == nil ? pendingAttachments : []
        guard !instruction.isEmpty || !attachmentsToSend.isEmpty else { return }

        if customPrompt == nil {
            promptText = ""
            pendingAttachments = []
        }

        // If a Seedance video model is selected (and not triggered by an explicit timeframe edit chip),
        // generate video directly inside the chat using any uploaded reference files!
        if case let .seedance(tier) = selectedChatModel, selectedRangeMs == nil {
            await generateVideoInChat(
                instruction: instruction,
                tier: tier,
                attachments: attachmentsToSend,
                isVoice: false
            )
            return
        }

        // If user uploaded media files (video, audio, image) in Director edit mode, add them to Media Bin & timeline.
        let mediaAttachments = attachmentsToSend.filter { $0.kind == .video || $0.kind == .audio || $0.kind == .image }
        if !mediaAttachments.isEmpty && (mediaURL == nil || instruction.isEmpty || instruction.lowercased().contains("import") || instruction.lowercased().contains("add") || instruction.lowercased().contains("load")) {
            let rangeLabel = selectedRangeMs.map { formatRange($0) }
            let names = mediaAttachments.map(\.fileName).joined(separator: ", ")
            chatMessages.append(DirectorChatMessage(
                role: .user,
                text: instruction.isEmpty ? "Imported \(names)" : instruction,
                timeframeLabel: rangeLabel,
                attachments: attachmentsToSend
            ))
            await importMediaFiles(mediaAttachments.map(\.url), addToTimeline: true)
            chatMessages.append(DirectorChatMessage(
                role: .assistant,
                text: "Added \(mediaAttachments.count) file(s) (\(names)) to your Media Bin and timeline without replacing existing clips.",
                modelLabel: selectedChatModel.shortName,
                appliedTags: ["Added \(mediaAttachments.count) media"]
            ))
            if !instruction.isEmpty && !instruction.lowercased().contains("import") && !instruction.lowercased().contains("load") {
                await executeDirector(
                    instruction: instruction,
                    mode: .textPrompt(anchorWordId: activeWordId),
                    attachments: attachmentsToSend,
                    skipUserMessage: true
                )
            }
            return
        }

        let effectiveInstruction = instruction.isEmpty
            ? "Use the attached file(s) as context for the current edit."
            : instruction
        await executeDirector(
            instruction: effectiveInstruction,
            mode: .textPrompt(anchorWordId: activeWordId),
            attachments: attachmentsToSend
        )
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
            let attachmentsToSend = pendingAttachments
            pendingAttachments = []
            if case let .seedance(tier) = selectedChatModel, selectedRangeMs == nil {
                await generateVideoInChat(
                    instruction: spoken,
                    tier: tier,
                    attachments: attachmentsToSend,
                    isVoice: true
                )
            } else {
                await executeDirector(
                    instruction: spoken,
                    mode: .liveVoice(playheadWordId: voiceAnchorWordId ?? activeWordId),
                    attachments: attachmentsToSend
                )
            }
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

    private func executeDirector(
        instruction: String,
        mode: DirectorRequestMode,
        attachments: [ChatAttachment] = [],
        skipUserMessage: Bool = false
    ) async {
        let isVoice: Bool = {
            if case .liveVoice = mode { return true }
            return false
        }()
        let rangeLabel = selectedRangeMs.map { formatRange($0) }

        if !skipUserMessage {
            chatMessages.append(DirectorChatMessage(
                role: .user,
                text: instruction,
                timeframeLabel: rangeLabel,
                attachments: attachments,
                isVoice: isVoice
            ))
        }

        isDirecting = true
        errorMessage = nil
        statusMessage = "AI Director (\(aiConfig.provider.displayName)) processing..."
        defer { isDirecting = false }

        let attachmentContext: String? = attachments.isEmpty ? nil : attachments.map { att in
            if let preview = att.textPreview, !preview.isEmpty {
                return "- [\(att.kind.rawValue)] \(att.fileName):\n\(preview)"
            }
            return "- [\(att.kind.rawValue)] \(att.fileName) (\(att.formattedSize))"
        }.joined(separator: "\n")

        do {
            let service = AIDirectorService(configuration: aiConfig)
            let req = DirectorRequest(
                instruction: instruction,
                mode: mode,
                project: project,
                compiledTimeline: compiledTimeline,
                selectedOutputRangeMs: selectedRangeMs,
                playheadOutputMs: currentTimeMs,
                attachmentsContext: attachmentContext
            )
            let validation = try await service.direct(req)
            if validation.sanitizedPatch.operations.isEmpty {
                statusMessage = validation.sanitizedPatch.summary
                chatMessages.append(DirectorChatMessage(
                    role: .assistant,
                    text: validation.sanitizedPatch.summary,
                    timeframeLabel: rangeLabel
                ))
                return
            }
            let mutatedTimelineLength = validation.sanitizedPatch.operations.contains { op in
                switch op {
                case .cutTimeRange, .trimToTimeRange, .deleteWordRange: return true
                default: return false
                }
            }
            if mutatedTimelineLength {
                selectedRangeMs = nil
            }
            applyPatchAndRefresh(validation.sanitizedPatch)

            let opTags = validation.sanitizedPatch.operations.map(describeOperation)
            var replyText = validation.sanitizedPatch.summary
            if !validation.warnings.isEmpty {
                statusMessage = "\(history.lastActionSummary) (\(validation.warnings.count) guardrail note)"
                replyText += " (\(validation.warnings.count) guardrail adjustment)"
            }
            chatMessages.append(DirectorChatMessage(
                role: .assistant,
                text: replyText,
                timeframeLabel: rangeLabel,
                appliedTags: opTags,
                canUndo: true
            ))
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "AI Director failed"
            chatMessages.append(DirectorChatMessage(
                role: .assistant,
                text: error.localizedDescription,
                isError: true
            ))
        }
    }

    private func describeOperation(_ op: PatchOperation) -> String {
        switch op {
        case .deleteWordRange: return "Cut words"
        case .restoreWordRange: return "Restored words"
        case .cutTimeRange: return "Cut timeframe"
        case .trimToTimeRange: return "Kept selection"
        case .restoreTimeRange: return "Restored range"
        case let .addZoom(_, _, scale, _): return "Zoom \(Int((scale * 100).rounded()))%"
        case let .addTimeZoom(_, _, scale, _): return "Zoom \(Int((scale * 100).rounded()))%"
        case .removeZoom: return "Removed zoom"
        case let .addCallout(_, _, text, _): return "Callout \"\(text)\""
        case let .addTimeCallout(_, _, text, _): return "Callout \"\(text)\""
        case .removeCallout: return "Removed callout"
        case let .setStylePreset(preset): return preset.displayName
        case let .setAspectRatio(ratio): return ratio.rawValue
        case let .setCaptionsEnabled(enabled): return enabled ? "Captions On" : "Captions Off"
        case let .applyMagicCleanup(tightness, _, _): return "Magic Cleanup (\(tightness.displayName))"
        case let .addMediaAsset(asset): return "Added \(asset.fileName)"
        case .removeMediaAsset: return "Removed media"
        case let .addTimelineOverlay(overlay): return "Placed \(overlay.fileName)"
        case .removeTimelineOverlay: return "Removed clip"
        case let .updateTimelineOverlayVolume(_, volume): return "Volume \(Int((volume * 100).rounded()))%"
        case .moveTimelineOverlay: return "Moved clip"
        case .toggleTimelineOverlayHidden: return "Toggled visibility"
        case .toggleTimelineOverlayMuted: return "Toggled mute"
        case .toggleTimelineOverlayLocked: return "Toggled lock"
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
        rebuildGeneration += 1
        let generation = rebuildGeneration
        let wasPlaying = isPlaying
        let previousMs = currentTimeMs
        compiledTimeline = TimelineCompiler.compile(project)

        // Keep the main media URL in sync with the project (main clip deleted/promoted, undo/redo).
        let projectMediaURL: URL? = project.media.localPath.isEmpty
            ? nil
            : URL(fileURLWithPath: project.media.localPath)
        if projectMediaURL?.standardizedFileURL.path != mediaURL?.standardizedFileURL.path {
            mediaURL = projectMediaURL
            filmstripThumbnails = []
            faceTrack = .centered
            if let projectMediaURL {
                loadFilmstrip(for: projectMediaURL, durationMs: project.media.durationMs)
                let targetURL = projectMediaURL
                Task {
                    let curve = (try? await FaceTracker.analyze(mediaURL: targetURL)) ?? .centered
                    guard self.mediaURL == targetURL else { return }
                    self.faceTrack = curve
                }
            }
        }

        // Drop a stale clip selection (e.g. after delete or undo).
        switch selectedClip {
        case .main:
            if mediaURL == nil { selectedClip = nil }
        case .overlay(let id):
            let exists = project.appendedVideos.contains { $0.id == id }
                || project.imageOverlays.contains { $0.id == id }
                || project.audioOverlays.contains { $0.id == id }
            if !exists { selectedClip = nil }
        case nil:
            break
        }

        if let sel = selectedRangeMs {
            let maxMs = compiledTimeline.totalOutputDurationMs
            if sel.startMs >= maxMs || maxMs < 200 {
                selectedRangeMs = nil
            } else if sel.endMs > maxMs {
                selectedRangeMs = TimeRangeMs(startMs: sel.startMs, endMs: maxMs)
            }
        }

        guard let mediaURL else {
            builtComposition = nil
            player.pause()
            isPlaying = false
            player.replaceCurrentItem(with: nil)
            currentTimeMs = min(currentTimeMs, max(0, compiledTimeline.totalOutputDurationMs))
            activeWordId = compiledTimeline.activeWordId(atOutputTimeMs: currentTimeMs)
            return
        }

        do {
            let built = try await CompositionBuilder.build(
                project: project,
                mediaURL: mediaURL,
                faceTrack: effectiveFaceTrack
            )
            guard generation == rebuildGeneration else { return }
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
                let seconds = CMTimeGetSeconds(time)
                guard seconds.isFinite && seconds >= 0 else { return }
                let ms = Int((seconds * 1000.0).rounded())
                self.currentTimeMs = ms
                self.activeWordId = self.compiledTimeline.activeWordId(atOutputTimeMs: ms)
                if self.isPlaying && ms >= max(0, self.compiledTimeline.totalOutputDurationMs - 40) {
                    self.isPlaying = false
                }
            }
        }
    }

    // MARK: - Seedance AI Video Generation (ElevenLabs Backbone)

    private func makeActiveTranscriptionEngine() -> any TranscriptionEngine {
        let key = videoGenConfig.elevenLabsApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if videoGenConfig.transcriptionBackend == .elevenLabsScribe,
           !key.isEmpty,
           let base = URL(string: videoGenConfig.elevenLabsBaseURLString) {
            return ElevenLabsScribeTranscriptionEngine(apiKey: key, baseURL: base)
        }
        return AppleSpeechTranscriptionEngine()
    }

    var generatedCacheDirectory: URL {
        GeneratedMediaCache.defaultCacheDirectory(forProjectBundle: bundleURL)
    }

    func refreshCredits() async {
        let service = VideoGenerationService(configuration: videoGenConfig)
        creditLedger = await service.fetchCreditBalance()
    }

    func loadGeneratedTakesFromCache() {
        let loaded = GeneratedMediaCache.loadTakes(from: generatedCacheDirectory)
        generatedTakes = loaded
        for take in loaded {
            loadTakeThumbnailIfNeeded(take)
        }
        Task { await refreshCredits() }
    }

    func selectSeedanceModel(_ tier: SeedanceModelTier) {
        selectedSeedanceModel = tier
        if !tier.allowedDurations.contains(genDurationSeconds) {
            genDurationSeconds = tier.allowedDurations.last ?? tier.maxDurationSeconds
        }
        if !tier.allowedResolutions.contains(genResolution) {
            genResolution = tier.defaultResolution
        }
    }

    func addGenerationReference(url: URL, role: ReferenceRole) {
        var next = genReferences
        if role == .startFrame || role == .endFrame {
            if let existing = next.first(where: { $0.role == role }) {
                genReferenceThumbnails[existing.id] = nil
                next.removeAll { $0.id == existing.id }
            }
        }
        if role == .endFrame && !selectedSeedanceModel.supportsEndFrame {
            // Auto-upgrade selection to Seedance 2.5 Free when attaching an End Frame!
            selectSeedanceModel(.seedance2_5Free)
        }
        if next.count >= selectedSeedanceModel.maxReferences {
            statusMessage = "\(selectedSeedanceModel.shortLabel) allows up to \(selectedSeedanceModel.maxReferences) references."
            return
        }
        let tag = ShotPromptDirector.nextReferenceTag(for: role, existing: next)
        let ref = GenerationReference(tag: tag, role: role, localURL: url)
        next.append(ref)
        genReferences = next
        loadReferenceThumbnail(ref)
        statusMessage = "Attached \(ref.fileName) as \(ref.tag) (\(role.displayName))"
    }

    func removeGenerationReference(_ id: UUID) {
        genReferences.removeAll { $0.id == id }
        genReferenceThumbnails[id] = nil
    }

    func applyShotPreset(_ preset: ShotPromptPreset) {
        if genSelectedPreset?.id == preset.id {
            genSelectedPreset = nil
        } else {
            genSelectedPreset = preset
            if preset.id == "first_last_morph" && !selectedSeedanceModel.supportsEndFrame {
                selectSeedanceModel(.seedance2_5Free)
            }
        }
        genCustomEnhancedPrompt = ""
    }

    func toggleGenerateVoicePrompt() async {
        if isListeningGenVoice {
            isListeningGenVoice = false
            let spoken = voiceCapture.stopAndFinalize()
            liveGenVoiceTranscript = ""
            player.volume = playerVolume
            guard !spoken.isEmpty else {
                statusMessage = "No voice prompt detected."
                return
            }
            if genRawInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                genRawInstruction = spoken
            } else {
                genRawInstruction += " " + spoken
            }
            genCustomEnhancedPrompt = ""
            statusMessage = "Shot Plan updated from voice — review and click Generate!"
        } else {
            if isListeningVoice {
                _ = voiceCapture.stopAndFinalize()
                isListeningVoice = false
            }
            errorMessage = nil
            liveGenVoiceTranscript = ""
            player.volume = 0.15
            do {
                try await voiceCapture.startListening { [weak self] partial in
                    self?.liveGenVoiceTranscript = partial
                }
                isListeningGenVoice = true
                statusMessage = "Listening for your video direction..."
            } catch {
                player.volume = playerVolume
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Runs Seedance video generation directly from the unified chat screen, mapping uploaded files
    /// automatically into Start Frame / End Frame / Reference / Voice roles and posting the result bubble.
    func generateVideoInChat(
        instruction: String,
        tier: SeedanceModelTier,
        attachments: [ChatAttachment],
        isVoice: Bool
    ) async {
        guard !isGeneratingVideo else { return }
        let userText = instruction.isEmpty ? "Generate video from attached files" : instruction

        chatMessages.append(DirectorChatMessage(
            role: .user,
            text: userText,
            modelLabel: "Seedance \(tier.shortLabel)",
            attachments: attachments,
            isVoice: isVoice
        ))

        // Map uploaded chat attachments cleanly into Seedance reference roles automatically.
        var refs: [GenerationReference] = []
        var imageVideoCount = 0
        for att in attachments {
            switch att.kind {
            case .image, .video:
                imageVideoCount += 1
                let role: ReferenceRole
                if imageVideoCount == 1 {
                    role = .startFrame
                } else if imageVideoCount == 2 && tier.supportsEndFrame && att.kind == .image {
                    role = .endFrame
                } else if att.kind == .video {
                    role = .motionClip
                } else {
                    role = .subjectCharacter
                }
                let tag = ShotPromptDirector.nextReferenceTag(for: role, existing: refs)
                refs.append(GenerationReference(tag: tag, role: role, localURL: att.url))
            case .audio:
                let tag = ShotPromptDirector.nextReferenceTag(for: .voiceOrAudio, existing: refs)
                refs.append(GenerationReference(tag: tag, role: .voiceOrAudio, localURL: att.url))
            case .text, .file:
                break
            }
        }

        let plan = ShotPromptDirector.plan(
            rawInstruction: userText,
            model: tier,
            references: refs,
            aspectRatio: project.aspectRatio,
            durationSeconds: tier.allowedDurations.last ?? 5,
            resolution: tier.defaultResolution,
            generateNativeAudio: true,
            elevenLabsVoiceId: videoGenConfig.defaultElevenLabsVoiceId.isEmpty ? nil : videoGenConfig.defaultElevenLabsVoiceId,
            preset: nil,
            isBYOK: videoGenConfig.isBYOK
        )

        isGeneratingVideo = true
        errorMessage = nil
        activeGenerationStatus = .queued
        statusMessage = "Generating with \(tier.displayName)..."
        defer {
            isGeneratingVideo = false
        }

        do {
            let service = VideoGenerationService(configuration: videoGenConfig)
            let take = try await service.generateVideo(
                request: plan.request,
                cacheDirectory: generatedCacheDirectory,
                revisionOfTakeId: nil,
                onStatus: { [weak self] newStatus in
                    Task { @MainActor [weak self] in
                        self?.activeGenerationStatus = newStatus
                        self?.statusMessage = newStatus.displayLabel
                    }
                }
            )
            generatedTakes.insert(take, at: 0)
            GeneratedMediaCache.saveTakes(generatedTakes, to: generatedCacheDirectory)
            loadTakeThumbnailIfNeeded(take)
            await refreshCredits()
            activeGenerationStatus = .completed
            statusMessage = "Generated \(tier.shortLabel) video — ready to add to timeline!"

            var tags: [String] = [tier.shortLabel, "\(take.request.durationSeconds)s · \(take.request.resolution.rawValue)"]
            if take.creditsCharged > 0 {
                tags.append("\(take.creditsCharged) cr")
            }
            chatMessages.append(DirectorChatMessage(
                role: .assistant,
                text: "Generated your \(take.request.durationSeconds)s video with \(tier.displayName).",
                modelLabel: "Seedance \(tier.shortLabel)",
                appliedTags: tags,
                generatedTake: take
            ))
        } catch {
            activeGenerationStatus = .failed(error.localizedDescription)
            errorMessage = error.localizedDescription
            statusMessage = "Generation failed"
            await refreshCredits()
            chatMessages.append(DirectorChatMessage(
                role: .assistant,
                text: error.localizedDescription,
                modelLabel: "Seedance \(tier.shortLabel)",
                isError: true
            ))
        }
    }

    func generateSeedanceVideo() async {
        guard !isGeneratingVideo else { return }
        let plan = activeShotPlan
        var finalRequest = plan.request
        let customTrimmed = genCustomEnhancedPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if !customTrimmed.isEmpty {
            finalRequest.enhancedPrompt = customTrimmed
        }

        isGeneratingVideo = true
        errorMessage = nil
        activeGenerationStatus = .queued
        statusMessage = "Starting \(finalRequest.model.displayName)..."
        let revisingId = genRevisingTake?.id
        defer {
            isGeneratingVideo = false
        }

        do {
            let service = VideoGenerationService(configuration: videoGenConfig)
            let take = try await service.generateVideo(
                request: finalRequest,
                cacheDirectory: generatedCacheDirectory,
                revisionOfTakeId: revisingId,
                onStatus: { [weak self] newStatus in
                    Task { @MainActor [weak self] in
                        self?.activeGenerationStatus = newStatus
                        self?.statusMessage = newStatus.displayLabel
                    }
                }
            )
            generatedTakes.insert(take, at: 0)
            GeneratedMediaCache.saveTakes(generatedTakes, to: generatedCacheDirectory)
            loadTakeThumbnailIfNeeded(take)
            genRevisingTake = nil
            genCustomEnhancedPrompt = ""
            await refreshCredits()
            activeGenerationStatus = .completed
            statusMessage = "Generated \(take.request.model.shortLabel) clip — click Send to Timeline!"
        } catch {
            activeGenerationStatus = .failed(error.localizedDescription)
            errorMessage = error.localizedDescription
            statusMessage = "Generation failed (credits refunded)"
            await refreshCredits()
        }
    }

    func sendTakeToTimeline(_ take: GeneratedTake) async {
        guard let videoURL = take.localVideoURL,
              FileManager.default.fileExists(atPath: videoURL.path) else {
            errorMessage = "Generated clip file is missing from local cache."
            return
        }
        await importMediaFiles([videoURL], addToTimeline: true)
        if let sfxURL = take.localSFXURL, FileManager.default.fileExists(atPath: sfxURL.path) {
            await importMediaFiles([sfxURL], addToTimeline: true)
        }
        statusMessage = "Sent \(take.request.model.shortLabel) take to timeline!"
    }

    func beginVoiceRevise(for take: GeneratedTake) {
        genRevisingTake = take
        selectedSeedanceModel = take.request.model
        genReferences = take.request.references
        genAspectRatio = take.request.aspectRatio
        genDurationSeconds = take.request.durationSeconds
        genResolution = take.request.resolution
        genNativeAudio = take.request.generateNativeAudio
        genRawInstruction = ""
        genCustomEnhancedPrompt = ""
        for ref in genReferences {
            loadReferenceThumbnail(ref)
        }
        statusMessage = "Revising take — speak or type adjustments (e.g. 'Slower camera, warmer light')"
    }

    func cancelRevisionMode() {
        genRevisingTake = nil
        genCustomEnhancedPrompt = ""
    }

    func generateSFXForTake(_ take: GeneratedTake) async {
        guard isGeneratingSFXForTakeId == nil else { return }
        isGeneratingSFXForTakeId = take.id
        errorMessage = nil
        statusMessage = "Generating ElevenLabs SFX..."
        defer { isGeneratingSFXForTakeId = nil }

        let prompt = take.request.sfxPrompt ?? "cinematic atmosphere matching \(take.request.rawUserInstruction)"
        do {
            let service = VideoGenerationService(configuration: videoGenConfig)
            let sfxURL = try await service.generateSFX(
                prompt: prompt,
                durationSeconds: Double(take.request.durationSeconds),
                cacheDirectory: generatedCacheDirectory
            )
            if let idx = generatedTakes.firstIndex(where: { $0.id == take.id }) {
                generatedTakes[idx].localSFXPath = sfxURL.path
                GeneratedMediaCache.saveTakes(generatedTakes, to: generatedCacheDirectory)
            }
            await importMediaFiles([sfxURL], addToTimeline: true)
            statusMessage = "Generated SFX and added to timeline audio track!"
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "SFX generation failed"
        }
    }

    func extendTake(_ take: GeneratedTake) async {
        guard let videoURL = take.localVideoURL else { return }
        statusMessage = "Extracting last frame to continue shot..."
        guard let frameURL = await GeneratedMediaCache.extractLastFramePNG(from: videoURL, into: generatedCacheDirectory) else {
            errorMessage = "Could not extract last frame from take."
            return
        }
        addAttachments(from: [frameURL])
        selectedChatModel = .seedance(take.request.model)
        if promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            promptText = "Continue seamlessly from this frame: \(take.request.rawUserInstruction)"
        }
        statusMessage = "Last frame attached — edit prompt and send to extend!"
    }

    func rerenderTake1080p(_ take: GeneratedTake) async {
        selectSeedanceModel(.seedance2_5Pro)
        genResolution = .p1080
        genDurationSeconds = max(5, take.request.durationSeconds)
        genAspectRatio = take.request.aspectRatio
        genReferences = take.request.references
        genRawInstruction = take.request.rawUserInstruction
        genCustomEnhancedPrompt = take.request.enhancedPrompt
        genRevisingTake = nil
        if videoGenConfig.backend == .callcutProxy && creditLedger.balance < SeedanceModelTier.seedance2_5Pro.estimatedCredits(durationSeconds: genDurationSeconds, resolution: .p1080) {
            showSettingsSheet = true
            statusMessage = "1080p Pro render requires Pro credits or your ElevenLabs BYOK key."
            return
        }
        await generateSeedanceVideo()
    }

    func removeGeneratedTake(_ id: UUID) {
        generatedTakes.removeAll { $0.id == id }
        generatedTakeThumbnails[id] = nil
        GeneratedMediaCache.saveTakes(generatedTakes, to: generatedCacheDirectory)
    }

    private func loadReferenceThumbnail(_ ref: GenerationReference) {
        let url = ref.localURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        if let img = NSImage(contentsOf: url) {
            genReferenceThumbnails[ref.id] = img
        } else if MediaAssetKind.infer(fromPath: url.path) == .video {
            let id = ref.id
            Task {
                let frames = await Self.extractFilmstrip(url: url, durationMs: 2000, count: 1)
                if let first = frames.first {
                    self.genReferenceThumbnails[id] = first
                }
            }
        }
    }

    private func loadTakeThumbnailIfNeeded(_ take: GeneratedTake) {
        guard generatedTakeThumbnails[take.id] == nil,
              let url = take.localVideoURL,
              FileManager.default.fileExists(atPath: url.path) else { return }
        let id = take.id
        Task {
            let frames = await Self.extractFilmstrip(url: url, durationMs: max(1000, take.request.durationSeconds * 1000), count: 2)
            if let thumb = frames.last ?? frames.first {
                self.generatedTakeThumbnails[id] = thumb
            }
        }
    }
}
