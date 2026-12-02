import Foundation
@preconcurrency import AVFoundation
@preconcurrency import CoreImage
import CoreGraphics
import CoreText
import CallcutCore

// MARK: - Media Engine Errors & Built Composition

public enum MediaEngineError: Error, LocalizedError, Sendable {
    case missingVideoTrack
    case emptyTimeline
    case exportSessionCreationFailed
    case exportFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingVideoTrack: return "The selected media file does not contain a readable video track."
        case .emptyTimeline: return "Cannot build or export an empty timeline (all words were cut)."
        case .exportSessionCreationFailed: return "Failed to initialize hardware video export session."
        case .exportFailed(let reason): return "Video export failed: \(reason)"
        }
    }
}

public struct BuiltComposition: @unchecked Sendable {
    public let composition: AVMutableComposition
    public let audioMix: AVMutableAudioMix
    public let videoComposition: AVVideoComposition
    public let renderSize: CGSize
    public let compiledTimeline: CompiledTimeline

    @MainActor
    public func makePlayerItem() -> AVPlayerItem {
        let item = AVPlayerItem(asset: composition)
        item.audioMix = audioMix
        item.videoComposition = videoComposition
        return item
    }
}

// MARK: - Non-Destructive Composition & Metal/CoreImage Frame Compositor

public enum CompositionBuilder {
    /// Audio crossfade ramp duration applied at every cut boundary to eliminate pops/clicks.
    public static let audioCrossfadeMs: Int = 20

    public static func build(
        project: CallcutProject,
        mediaURL: URL,
        faceTrack: FaceTrackCurve = .centered,
        is4K: Bool = false
    ) async throws -> BuiltComposition {
        let timeline = TimelineCompiler.compile(project)
        guard !timeline.segments.isEmpty else {
            throw MediaEngineError.emptyTimeline
        }

        let asset = AVURLAsset(url: mediaURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let sourceVideoTrack = videoTracks.first else {
            throw MediaEngineError.missingVideoTrack
        }
        let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        let sourceAudioTrack = audioTracks.first

        let naturalSize = try await sourceVideoTrack.load(.naturalSize)
        let preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
        let sourceDuration = try await asset.load(.duration)
        let videoTrackTimeRange = (try? await sourceVideoTrack.load(.timeRange))
            ?? CMTimeRange(start: .zero, duration: sourceDuration)
        let videoTrackStart = CMTimeMaximum(.zero, videoTrackTimeRange.start)
        let videoTrackEnd = CMTimeRangeGetEnd(videoTrackTimeRange)
        let effectiveVideoEnd = CMTimeCompare(videoTrackEnd, .zero) > 0
            ? CMTimeMinimum(sourceDuration, videoTrackEnd)
            : sourceDuration
        let audioTrackTimeRange: CMTimeRange? = if let sourceAudioTrack {
            try? await sourceAudioTrack.load(.timeRange)
        } else {
            nil
        }

        let composition = AVMutableComposition()
        guard let compVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw MediaEngineError.missingVideoTrack
        }
        compVideoTrack.preferredTransform = preferredTransform

        let compAudioTrack: AVMutableCompositionTrack? = sourceAudioTrack != nil
            ? composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            : nil

        let audioParams = compAudioTrack.map { AVMutableAudioMixInputParameters(track: $0) }
        var allAudioParams: [AVMutableAudioMixInputParameters] = []
        var insertionTime = CMTime.zero

        for segment in timeline.segments {
            let reqStart = CMTime(value: CMTimeValue(segment.sourceRangeMs.startMs), timescale: 1000)
            let rawEnd = CMTime(value: CMTimeValue(segment.sourceRangeMs.endMs), timescale: 1000)
            let start = CMTimeMaximum(reqStart, videoTrackStart)
            let clampedEnd = CMTimeMinimum(rawEnd, effectiveVideoEnd)
            let segDuration = CMTimeSubtract(clampedEnd, start)
            guard CMTimeCompare(segDuration, .zero) > 0 else { continue }

            let range = CMTimeRange(start: start, duration: segDuration)
            try compVideoTrack.insertTimeRange(range, of: sourceVideoTrack, at: insertionTime)
            if let sourceAudioTrack, let compAudioTrack {
                let audioRange = audioTrackTimeRange.map { CMTimeRangeGetIntersection(range, otherRange: $0) } ?? range
                if CMTimeCompare(audioRange.duration, .zero) > 0 {
                    let audioOffset = CMTimeMaximum(.zero, CMTimeSubtract(audioRange.start, range.start))
                    let audioInsertAt = CMTimeAdd(insertionTime, audioOffset)
                    try? compAudioTrack.insertTimeRange(audioRange, of: sourceAudioTrack, at: audioInsertAt)
                }

                // Apply 20ms smooth fade-in / fade-out at every cut boundary to prevent audible clicks.
                let rampDuration = CMTimeMinimum(
                    CMTime(value: CMTimeValue(audioCrossfadeMs), timescale: 1000),
                    CMTimeMultiplyByFloat64(segDuration, multiplier: 0.25)
                )
                if CMTimeCompare(rampDuration, .zero) > 0 {
                    audioParams?.setVolumeRamp(
                        fromStartVolume: 0.0,
                        toEndVolume: 1.0,
                        timeRange: CMTimeRange(start: insertionTime, duration: rampDuration)
                    )
                    let outStart = CMTimeSubtract(CMTimeAdd(insertionTime, segDuration), rampDuration)
                    audioParams?.setVolumeRamp(
                        fromStartVolume: 1.0,
                        toEndVolume: 0.0,
                        timeRange: CMTimeRange(start: outStart, duration: rampDuration)
                    )
                }
            }

            insertionTime = CMTimeAdd(insertionTime, segDuration)
        }

        guard CMTimeCompare(insertionTime, .zero) > 0 else {
            throw MediaEngineError.emptyTimeline
        }

        // Place stacked / appended secondary video tracks respecting outputStartMs, isHidden, and isMuted.
        for extraVideo in project.appendedVideos {
            let extraURL = URL(fileURLWithPath: extraVideo.localPath)
            guard FileManager.default.fileExists(atPath: extraURL.path) else { continue }
            let extraAsset = AVURLAsset(url: extraURL)
            let extraDur = (try? await extraAsset.load(.duration)) ?? .zero
            let srcStart = CMTime(value: CMTimeValue(extraVideo.sourceStartMs), timescale: 1000)
            let reqEnd = CMTime(value: CMTimeValue(extraVideo.sourceStartMs + extraVideo.durationMs), timescale: 1000)
            let clampedEnd = CMTimeMinimum(reqEnd, extraDur)
            let dur = CMTimeSubtract(clampedEnd, srcStart)
            guard CMTimeCompare(dur, .zero) > 0 else { continue }

            let requestedSrcRange = CMTimeRange(start: srcStart, duration: dur)
            let requestedAt = CMTime(value: CMTimeValue(extraVideo.outputStartMs), timescale: 1000)
            let atTime = CMTimeMaximum(.zero, CMTimeMinimum(requestedAt, insertionTime))

            if !extraVideo.isHidden, let extraVTrack = try? await extraAsset.loadTracks(withMediaType: .video).first {
                let extraVRange = (try? await extraVTrack.load(.timeRange))
                    ?? CMTimeRange(start: .zero, duration: extraDur)
                let videoSrcRange = CMTimeRangeGetIntersection(requestedSrcRange, otherRange: extraVRange)
                if CMTimeCompare(videoSrcRange.duration, .zero) > 0 {
                    let previousEnd = insertionTime
                    let clipEnd = CMTimeAdd(atTime, videoSrcRange.duration)
                    // Insert BEFORE removing the overlapped span so a failed insert never leaves a gap.
                    do {
                        try compVideoTrack.insertTimeRange(videoSrcRange, of: extraVTrack, at: atTime)
                        let overlapEnd = CMTimeMinimum(clipEnd, previousEnd)
                        let overlapDur = CMTimeSubtract(overlapEnd, atTime)
                        if CMTimeCompare(overlapDur, .zero) > 0 {
                            compVideoTrack.removeTimeRange(CMTimeRange(start: clipEnd, duration: overlapDur))
                        }
                        insertionTime = CMTimeMaximum(previousEnd, clipEnd)
                    } catch {
                        // Ignore incompatible overlay track without corrupting the main video track.
                    }
                }
            }

            if !extraVideo.isMuted,
               CMTimeCompare(atTime, insertionTime) < 0,
               let extraATrack = try? await extraAsset.loadTracks(withMediaType: .audio).first {
                let extraARange = (try? await extraATrack.load(.timeRange))
                    ?? CMTimeRange(start: .zero, duration: extraDur)
                var audioSrcRange = CMTimeRangeGetIntersection(requestedSrcRange, otherRange: extraARange)
                let maxRemaining = CMTimeSubtract(insertionTime, atTime)
                if CMTimeCompare(audioSrcRange.duration, maxRemaining) > 0 {
                    audioSrcRange = CMTimeRange(start: audioSrcRange.start, duration: maxRemaining)
                }
                if CMTimeCompare(audioSrcRange.duration, .zero) > 0,
                   let overlayAudioTrack = composition.addMutableTrack(
                       withMediaType: .audio,
                       preferredTrackID: kCMPersistentTrackID_Invalid
                   ) {
                    try? overlayAudioTrack.insertTimeRange(audioSrcRange, of: extraATrack, at: atTime)
                    let params = AVMutableAudioMixInputParameters(track: overlayAudioTrack)
                    params.setVolume(Float(extraVideo.volume), at: atTime)
                    allAudioParams.append(params)
                }
            }
        }

        if let audioParams {
            allAudioParams.append(audioParams)
        }

        // Mix any additional audio tracks (music, voiceovers, SFX) onto dedicated composition tracks.
        for extraAudio in project.audioOverlays where !extraAudio.isMuted && !extraAudio.isHidden {
            let extraURL = URL(fileURLWithPath: extraAudio.localPath)
            guard FileManager.default.fileExists(atPath: extraURL.path) else { continue }
            let extraAsset = AVURLAsset(url: extraURL)
            guard let srcATrack = try? await extraAsset.loadTracks(withMediaType: .audio).first else { continue }
            let extraDur = (try? await extraAsset.load(.duration)) ?? .zero
            let atTime = CMTime(value: CMTimeValue(extraAudio.outputStartMs), timescale: 1000)
            guard CMTimeCompare(atTime, insertionTime) < 0 else { continue }

            let remaining = CMTimeSubtract(insertionTime, atTime)
            let requested = CMTime(value: CMTimeValue(extraAudio.durationMs), timescale: 1000)
            let srcStart = CMTime(value: CMTimeValue(extraAudio.sourceStartMs), timescale: 1000)
            let available = CMTimeSubtract(extraDur, srcStart)
            let dur = CMTimeMinimum(CMTimeMinimum(requested, available), remaining)
            guard CMTimeCompare(dur, .zero) > 0 else { continue }

            if let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                try? track.insertTimeRange(CMTimeRange(start: srcStart, duration: dur), of: srcATrack, at: atTime)
                let params = AVMutableAudioMixInputParameters(track: track)
                params.setVolume(Float(extraAudio.volume), at: atTime)
                allAudioParams.append(params)
            }
        }

        let audioMix = AVMutableAudioMix()
        if !allAudioParams.isEmpty {
            audioMix.inputParameters = allAudioParams
        }

        // Preload any visible image overlays for real-time CoreImage compositing (WYSIWYG preview + export).
        let loadedImages: [LoadedImageOverlay] = project.imageOverlays
            .filter { !$0.isHidden }
            .compactMap { overlay in
                let url = URL(fileURLWithPath: overlay.localPath)
                guard let ciImage = CIImage(contentsOf: url) else { return nil }
                let ext = ciImage.extent
                guard !ext.isEmpty, !ext.isNull, !ext.isInfinite, ext.width > 0, ext.height > 0 else { return nil }
                return LoadedImageOverlay(overlay: overlay, image: ciImage)
            }

        // Compute target output size respecting chosen aspect ratio while staying efficient.
        let targetDims = project.aspectRatio.renderSize(is4K: is4K)
        let sourceOrientedSize = naturalSize.applying(preferredTransform)
        let maxSourceSide = max(abs(sourceOrientedSize.width), abs(sourceOrientedSize.height))
        let scaleDown = maxSourceSide.isFinite && maxSourceSide > 0 && maxSourceSide < Double(max(targetDims.width, targetDims.height))
            ? maxSourceSide / Double(max(targetDims.width, targetDims.height))
            : 1.0
        let finalWidth = max(2, Int((Double(targetDims.width) * scaleDown).rounded()) & ~1)
        let finalHeight = max(2, Int((Double(targetDims.height) * scaleDown).rounded()) & ~1)
        let renderSize = CGSize(width: finalWidth, height: finalHeight)

        let preset = project.stylePreset
        let captionsEnabled = project.captionsEnabled

        // GPU/Metal-backed CoreImage compositor guaranteeing preview == export WYSIWYG parity.
        let videoComp = try await AVVideoComposition.videoComposition(
            with: composition,
            applyingCIFiltersWithHandler: { request in
                let seconds = CMTimeGetSeconds(request.compositionTime)
                let outputMs = seconds.isFinite && seconds >= 0 ? Int((seconds * 1000.0).rounded()) : 0
                let sourceImage = Self.safeSourceImage(from: request)
                let composed = VideoFrameCompositor.renderFrame(
                    sourceImage: sourceImage,
                    outputMs: outputMs,
                    renderSize: renderSize,
                    timeline: timeline,
                    faceTrack: faceTrack,
                    preset: preset,
                    captionsEnabled: captionsEnabled,
                    imageOverlays: loadedImages
                )
                request.finish(with: composed, context: nil)
            }
        )

        if let mutable = videoComp.mutableCopy() as? AVMutableVideoComposition {
            mutable.renderSize = renderSize
            let safeFps = project.media.fps.isFinite && project.media.fps >= 1
                ? min(120.0, project.media.fps)
                : 30.0
            mutable.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(24, Int(safeFps.rounded()))))
            return BuiltComposition(
                composition: composition,
                audioMix: audioMix,
                videoComposition: mutable,
                renderSize: renderSize,
                compiledTimeline: timeline
            )
        }

        return BuiltComposition(
            composition: composition,
            audioMix: audioMix,
            videoComposition: videoComp,
            renderSize: renderSize,
            compiledTimeline: timeline
        )
    }

    /// Safely reads `AVAsynchronousCIImageFilteringRequest.sourceImage` as an Optional.
    /// Although declared nonnull in ObjC headers, AVFoundation can yield `nil` at track boundaries,
    /// B-frame lead-ins, or gaps; returning `nil` safely avoids passing a null CIImage back to
    /// `finish(with:context:)`, which otherwise throws `NSInvalidArgumentException`.
    private static func safeSourceImage(from request: AVAsynchronousCIImageFilteringRequest) -> CIImage? {
        let selector = #selector(getter: AVAsynchronousCIImageFilteringRequest.sourceImage)
        guard let unmanaged = request.perform(selector) else { return nil }
        return unmanaged.takeUnretainedValue() as? CIImage
    }
}

// MARK: - CoreImage / CoreText Frame Renderer (Shared macOS + iOS)

public struct LoadedImageOverlay: @unchecked Sendable {
    public let overlay: TimelineClipOverlay
    public let image: CIImage

    public init(overlay: TimelineClipOverlay, image: CIImage) {
        self.overlay = overlay
        self.image = image
    }
}

public enum VideoFrameCompositor {
    public static func renderFrame(
        sourceImage: CIImage?,
        outputMs: Int,
        renderSize: CGSize,
        timeline: CompiledTimeline,
        faceTrack: FaceTrackCurve,
        preset: StylePreset,
        captionsEnabled: Bool,
        imageOverlays: [LoadedImageOverlay] = []
    ) -> CIImage {
        let safeWidth = renderSize.width.isFinite && renderSize.width >= 2 ? renderSize.width : 2
        let safeHeight = renderSize.height.isFinite && renderSize.height >= 2 ? renderSize.height : 2
        let canvasRect = CGRect(x: 0, y: 0, width: safeWidth, height: safeHeight)

        // Guaranteed non-nil, finite-extent opaque canvas so finish(with:context:) can never receive nil/empty.
        var image = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: canvasRect)

        if let sourceImage {
            let extent = sourceImage.extent
            if !extent.isEmpty,
               !extent.isNull,
               !extent.isInfinite,
               extent.origin.x.isFinite,
               extent.origin.y.isFinite,
               extent.width.isFinite,
               extent.height.isFinite,
               extent.width > 0,
               extent.height > 0 {
                // 1. Normalize source origin to (0,0).
                var videoFrame = sourceImage.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))

                // 2. Compute aspect-fill scale + active smooth punch-in zoom scale.
                let baseScaleX = canvasRect.width / extent.width
                let baseScaleY = canvasRect.height / extent.height
                let fillScale = max(baseScaleX, baseScaleY)
                let rawZoom = timeline.zoomScale(atOutputTimeMs: outputMs)
                let zoomScale = rawZoom.isFinite && rawZoom > 0 ? rawZoom : 1.0
                let totalScale = fillScale * zoomScale

                if totalScale.isFinite && totalScale > 0 {
                    let scaledWidth = extent.width * totalScale
                    let scaledHeight = extent.height * totalScale

                    // 3. Anchor crop around smoothed speaker face center (critical for 16:9 -> 9:16).
                    let sourceMs = timeline.sourceTimeMs(forOutputTimeMs: outputMs) ?? outputMs
                    let faceAnchor = faceTrack.anchor(atSourceTimeMs: sourceMs)
                    let idealOriginX = (canvasRect.width / 2.0) - (faceAnchor.x * scaledWidth)
                    let idealOriginY = (canvasRect.height / 2.0) - (faceAnchor.y * scaledHeight)

                    let minOriginX = canvasRect.width - scaledWidth
                    let minOriginY = canvasRect.height - scaledHeight
                    let clampedX = min(0.0, max(minOriginX, idealOriginX))
                    let clampedY = min(0.0, max(minOriginY, idealOriginY))

                    videoFrame = videoFrame
                        .transformed(by: CGAffineTransform(scaleX: totalScale, y: totalScale))
                        .transformed(by: CGAffineTransform(translationX: clampedX, y: clampedY))
                        .cropped(to: canvasRect)
                    image = videoFrame.composited(over: image)
                }
            }
        }

        // 3b. Composite any active image B-roll / picture-in-picture overlays.
        for loaded in imageOverlays where loaded.overlay.outputRangeMs.contains(outputMs) {
            let ext = loaded.image.extent
            guard !ext.isEmpty, !ext.isNull, !ext.isInfinite, ext.width > 0, ext.height > 0 else { continue }
            var overlayImg = loaded.image.transformed(by: CGAffineTransform(translationX: -ext.origin.x, y: -ext.origin.y))
            let fitScale: CGFloat
            if loaded.overlay.scale >= 0.99 {
                fitScale = max(canvasRect.width / ext.width, canvasRect.height / ext.height)
            } else {
                fitScale = min(canvasRect.width / ext.width, canvasRect.height / ext.height) * CGFloat(max(0.05, loaded.overlay.scale))
            }
            guard fitScale.isFinite && fitScale > 0 else { continue }
            let targetW = ext.width * fitScale
            let targetH = ext.height * fitScale
            let tx = (canvasRect.width - targetW) / 2.0
            let ty = (canvasRect.height - targetH) / 2.0
            overlayImg = overlayImg
                .transformed(by: CGAffineTransform(scaleX: fitScale, y: fitScale))
                .transformed(by: CGAffineTransform(translationX: tx, y: ty))
                .cropped(to: canvasRect)
            image = overlayImg.composited(over: image)
        }

        // 4. Composite active stat callout badge, if any.
        if let callout = timeline.activeCallout(atOutputTimeMs: outputMs),
           let badgeImage = renderCalloutOverlay(callout: callout, renderSize: canvasRect.size, preset: preset) {
            image = badgeImage.composited(over: image)
        }

        // 5. Composite active caption cue with subtle word emphasis, if enabled.
        if captionsEnabled,
           let cue = timeline.activeCaptionCue(atOutputTimeMs: outputMs),
           let captionImage = renderCaptionOverlay(cue: cue, outputMs: outputMs, renderSize: canvasRect.size, preset: preset) {
            image = captionImage.composited(over: image)
        }

        return image.cropped(to: canvasRect)
    }

    private static func renderCaptionOverlay(
        cue: CompiledCaptionCue,
        outputMs: Int,
        renderSize: CGSize,
        preset: StylePreset
    ) -> CIImage? {
        let text = cue.fullText
        guard !text.isEmpty else { return nil }

        let fontSize = max(20.0, renderSize.height * (preset == .boldShort ? 0.048 : 0.036))
        let padX = fontSize * 0.75
        let padY = fontSize * 0.38
        let maxTextWidth = renderSize.width * 0.84

        let attrString = makeAttributedCaption(cue: cue, outputMs: outputMs, fontSize: fontSize, preset: preset)
        let framesetter = CTFramesetterCreateWithAttributedString(attrString)
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: attrString.length),
            nil,
            CGSize(width: maxTextWidth, height: renderSize.height * 0.25),
            nil
        )

        let boxWidth = ceil(suggested.width + padX * 2)
        let boxHeight = ceil(suggested.height + padY * 2)
        guard boxWidth.isFinite, boxHeight.isFinite, boxWidth > 4, boxHeight > 4, boxWidth <= 8192, boxHeight <= 8192 else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: Int(boxWidth),
            height: Int(boxHeight),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Tasteful translucent pill backdrop
        let bgAlpha: CGFloat = (preset == .founderMinimal || preset == .editorialClean) ? 0.68 : 0.80
        ctx.setFillColor(red: 0.07, green: 0.07, blue: 0.09, alpha: bgAlpha)
        let pillRect = CGRect(x: 0, y: 0, width: boxWidth, height: boxHeight)
        let cornerRadius = min(boxHeight * 0.35, 18.0)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        ctx.addPath(pillPath)
        ctx.fillPath()

        let textRect = CGRect(x: padX, y: padY * 0.8, width: suggested.width + 2, height: suggested.height + 2)
        let framePath = CGPath(rect: textRect, transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: attrString.length), framePath, nil)
        CTFrameDraw(frame, ctx)

        guard let cgImage = ctx.makeImage() else { return nil }
        let xPos = (renderSize.width - boxWidth) / 2.0
        let yPos = renderSize.height * (preset == .boldShort ? 0.16 : 0.08)
        return CIImage(cgImage: cgImage).transformed(by: CGAffineTransform(translationX: xPos, y: yPos))
    }

    private static func makeAttributedCaption(
        cue: CompiledCaptionCue,
        outputMs: Int,
        fontSize: CGFloat,
        preset: StylePreset
    ) -> NSAttributedString {
        let baseFontName: CFString = (preset == .boldShort || preset == .keynote)
            ? "HelveticaNeue-Bold" as CFString
            : "HelveticaNeue-Medium" as CFString
        let font = CTFontCreateWithName(baseFontName, fontSize, nil)

        let white = CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 0.95)
        let accent: CGColor = {
            switch preset {
            case .editorialClean: return CGColor(red: 0.99, green: 0.85, blue: 0.42, alpha: 1.0)
            case .founderMinimal: return CGColor(red: 0.48, green: 0.82, blue: 1.0, alpha: 1.0)
            case .keynote: return CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
            case .boldShort: return CGColor(red: 0.99, green: 0.80, blue: 0.25, alpha: 1.0)
            }
        }()

        let mutable = NSMutableAttributedString()
        for (idx, word) in cue.words.enumerated() {
            let token = idx == 0 ? word.text : " \(word.text)"
            let isActive = word.outputRangeMs.contains(outputMs)
            let attrs: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): isActive ? accent : white,
            ]
            mutable.append(NSAttributedString(string: token, attributes: attrs))
        }
        return mutable
    }

    private static func renderCalloutOverlay(
        callout: CompiledCallout,
        renderSize: CGSize,
        preset: StylePreset
    ) -> CIImage? {
        let fontSize = max(24.0, renderSize.height * 0.044)
        let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, fontSize, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1.0),
        ]
        let attrStr = NSAttributedString(string: callout.text, attributes: attrs)
        let framesetter = CTFramesetterCreateWithAttributedString(attrStr)
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: attrStr.length),
            nil,
            CGSize(width: renderSize.width * 0.6, height: renderSize.height * 0.2),
            nil
        )

        let padX = fontSize * 0.85
        let padY = fontSize * 0.42
        let width = ceil(suggested.width + padX * 2)
        let height = ceil(suggested.height + padY * 2)
        guard width.isFinite, height.isFinite, width > 4, height > 4, width <= 8192, height <= 8192 else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: Int(width),
            height: Int(height),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Crisp high-craft badge surface
        ctx.setFillColor(red: 0.98, green: 0.98, blue: 0.99, alpha: 0.95)
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        let path = CGPath(roundedRect: rect, cornerWidth: 16, cornerHeight: 16, transform: nil)
        ctx.addPath(path)
        ctx.fillPath()

        let textRect = CGRect(x: padX, y: padY * 0.78, width: suggested.width + 2, height: suggested.height + 2)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: attrStr.length), CGPath(rect: textRect, transform: nil), nil)
        CTFrameDraw(frame, ctx)

        guard let cgImage = ctx.makeImage() else { return nil }
        let xPos = renderSize.width * (preset == .keynote ? 0.5 : 0.08) - (preset == .keynote ? width / 2.0 : 0)
        let yPos = renderSize.height * 0.76
        return CIImage(cgImage: cgImage).transformed(by: CGAffineTransform(translationX: xPos, y: yPos))
    }
}
