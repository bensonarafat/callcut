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
        var insertionTime = CMTime.zero

        for segment in timeline.segments {
            let start = CMTime(value: CMTimeValue(segment.sourceRangeMs.startMs), timescale: 1000)
            let rawEnd = CMTime(value: CMTimeValue(segment.sourceRangeMs.endMs), timescale: 1000)
            let clampedEnd = CMTimeMinimum(rawEnd, sourceDuration)
            let segDuration = CMTimeSubtract(clampedEnd, start)
            guard CMTimeCompare(segDuration, .zero) > 0 else { continue }

            let range = CMTimeRange(start: start, duration: segDuration)
            try compVideoTrack.insertTimeRange(range, of: sourceVideoTrack, at: insertionTime)
            if let sourceAudioTrack, let compAudioTrack {
                try? compAudioTrack.insertTimeRange(range, of: sourceAudioTrack, at: insertionTime)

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

        let audioMix = AVMutableAudioMix()
        if let audioParams {
            audioMix.inputParameters = [audioParams]
        }

        // Compute target output size respecting chosen aspect ratio while staying efficient.
        let targetDims = project.aspectRatio.renderSize(is4K: is4K)
        let sourceOrientedSize = naturalSize.applying(preferredTransform)
        let maxSourceSide = max(abs(sourceOrientedSize.width), abs(sourceOrientedSize.height))
        let scaleDown = maxSourceSide > 0 && maxSourceSide < Double(max(targetDims.width, targetDims.height))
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
                let outputMs = Int((CMTimeGetSeconds(request.compositionTime) * 1000.0).rounded())
                let sourceImage = request.sourceImage
                let composed = VideoFrameCompositor.renderFrame(
                    sourceImage: sourceImage,
                    outputMs: outputMs,
                    renderSize: renderSize,
                    timeline: timeline,
                    faceTrack: faceTrack,
                    preset: preset,
                    captionsEnabled: captionsEnabled
                )
                request.finish(with: composed, context: nil)
            }
        )

        if let mutable = videoComp.mutableCopy() as? AVMutableVideoComposition {
            mutable.renderSize = renderSize
            mutable.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(24, Int(project.media.fps.rounded()))))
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
}

// MARK: - CoreImage / CoreText Frame Renderer (Shared macOS + iOS)

public enum VideoFrameCompositor {
    public static func renderFrame(
        sourceImage: CIImage,
        outputMs: Int,
        renderSize: CGSize,
        timeline: CompiledTimeline,
        faceTrack: FaceTrackCurve,
        preset: StylePreset,
        captionsEnabled: Bool
    ) -> CIImage {
        let extent = sourceImage.extent
        guard extent.width > 0, extent.height > 0 else { return sourceImage }

        // 1. Normalize source origin to (0,0).
        var image = sourceImage.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))

        // 2. Compute aspect-fill scale + active smooth punch-in zoom scale.
        let baseScaleX = renderSize.width / extent.width
        let baseScaleY = renderSize.height / extent.height
        let fillScale = max(baseScaleX, baseScaleY)
        let zoomScale = timeline.zoomScale(atOutputTimeMs: outputMs)
        let totalScale = fillScale * zoomScale

        let scaledWidth = extent.width * totalScale
        let scaledHeight = extent.height * totalScale

        // 3. Anchor crop around smoothed speaker face center (critical for 16:9 -> 9:16).
        let sourceMs = timeline.sourceTimeMs(forOutputTimeMs: outputMs) ?? outputMs
        let faceAnchor = faceTrack.anchor(atSourceTimeMs: sourceMs)
        let idealOriginX = (renderSize.width / 2.0) - (faceAnchor.x * scaledWidth)
        let idealOriginY = (renderSize.height / 2.0) - (faceAnchor.y * scaledHeight)

        let minOriginX = renderSize.width - scaledWidth
        let minOriginY = renderSize.height - scaledHeight
        let clampedX = min(0.0, max(minOriginX, idealOriginX))
        let clampedY = min(0.0, max(minOriginY, idealOriginY))

        image = image
            .transformed(by: CGAffineTransform(scaleX: totalScale, y: totalScale))
            .transformed(by: CGAffineTransform(translationX: clampedX, y: clampedY))
            .cropped(to: CGRect(origin: .zero, size: renderSize))

        // 4. Composite active stat callout badge, if any.
        if let callout = timeline.activeCallout(atOutputTimeMs: outputMs),
           let badgeImage = renderCalloutOverlay(callout: callout, renderSize: renderSize, preset: preset) {
            image = badgeImage.composited(over: image)
        }

        // 5. Composite active caption cue with subtle word emphasis, if enabled.
        if captionsEnabled,
           let cue = timeline.activeCaptionCue(atOutputTimeMs: outputMs),
           let captionImage = renderCaptionOverlay(cue: cue, outputMs: outputMs, renderSize: renderSize, preset: preset) {
            image = captionImage.composited(over: image)
        }

        return image.cropped(to: CGRect(origin: .zero, size: renderSize))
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
        guard boxWidth > 4, boxHeight > 4 else { return nil }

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
        guard width > 4, height > 4 else { return nil }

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
