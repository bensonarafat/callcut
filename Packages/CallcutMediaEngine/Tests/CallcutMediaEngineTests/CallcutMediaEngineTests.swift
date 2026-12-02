import Foundation
import Testing
@preconcurrency import AVFoundation
@preconcurrency import CoreImage
@testable import CallcutMediaEngine
import CallcutCore

@Suite("CallcutMediaEngine Integration")
struct CallcutMediaEngineTests {

    @Test("FaceTrackCurve smoothly interpolates speaker horizontal anchor across timestamps")
    func testFaceTrackCurveInterpolation() {
        let curve = FaceTrackCurve(samples: [
            FaceTrackSample(timeMs: 0, centerX: 0.30, centerY: 0.50),
            FaceTrackSample(timeMs: 1000, centerX: 0.70, centerY: 0.60),
        ])

        let mid = curve.anchor(atSourceTimeMs: 500)
        #expect(abs(mid.x - 0.50) < 0.001)
        #expect(abs(mid.y - 0.55) < 0.001)
    }

    @Test("VideoFrameCompositor reframes 16:9 to 9:16 with active zoom, callout, and caption overlays")
    func testCoreImageFrameCompositing() {
        var project = DemoProjectFactory.makeSampleCreatorProject()
        project.aspectRatio = .vertical9x16
        project.zooms.append(ZoomEffect(startWordId: "w_0018", endWordId: "w_0022", scale: 1.16))
        project.callouts.append(CalloutOverlay(atWordId: "w_0019", durationWords: 3, text: "$50k MRR"))
        let compiled = TimelineCompiler.compile(project)

        let sourceImage = CIImage(color: CIColor(red: 0.12, green: 0.16, blue: 0.24))
            .cropped(to: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        let renderSize = CGSize(width: 540, height: 960)

        let outputMs = compiled.wordOutputRanges["w_0019"]!.startMs + 50
        let rendered = VideoFrameCompositor.renderFrame(
            sourceImage: sourceImage,
            outputMs: outputMs,
            renderSize: renderSize,
            timeline: compiled,
            faceTrack: .centered,
            preset: .founderMinimal,
            captionsEnabled: true
        )

        #expect(Int(rendered.extent.width) == 540)
        #expect(Int(rendered.extent.height) == 960)
        #expect(compiled.zoomScale(atOutputTimeMs: outputMs) > 1.0)
        #expect(compiled.activeCallout(atOutputTimeMs: outputMs)?.text == "$50k MRR")
        #expect(compiled.activeCaptionCue(atOutputTimeMs: outputMs) != nil)
    }

    @Test("VideoFrameCompositor always returns a valid finite CIImage for nil, empty, or infinite source frames")
    func testCoreImageFrameCompositorHandlesNilEmptyAndInfiniteSources() {
        var project = DemoProjectFactory.makeSampleCreatorProject()
        project.aspectRatio = .vertical9x16
        project.callouts.append(CalloutOverlay(atWordId: "w_0019", durationWords: 3, text: "Safe Frame"))
        let compiled = TimelineCompiler.compile(project)
        let renderSize = CGSize(width: 540, height: 960)
        let outputMs = compiled.wordOutputRanges["w_0019"]!.startMs + 20

        let overlayImage = CIImage(color: CIColor(red: 0.68, green: 0.86, blue: 0.29))
            .cropped(to: CGRect(x: 0, y: 0, width: 400, height: 400))
        let overlay = LoadedImageOverlay(
            overlay: TimelineClipOverlay(
                assetId: UUID(),
                fileName: "slide.png",
                localPath: "/tmp/slide.png",
                kind: .image,
                outputStartMs: 0,
                durationMs: 30_000
            ),
            image: overlayImage
        )

        let inputs: [CIImage?] = [nil, CIImage.empty(), CIImage(color: .clear)]
        for candidate in inputs {
            let rendered = VideoFrameCompositor.renderFrame(
                sourceImage: candidate,
                outputMs: outputMs,
                renderSize: renderSize,
                timeline: compiled,
                faceTrack: .centered,
                preset: .founderMinimal,
                captionsEnabled: true,
                imageOverlays: [overlay]
            )
            #expect(!rendered.extent.isEmpty)
            #expect(!rendered.extent.isInfinite)
            #expect(Int(rendered.extent.width) == 540)
            #expect(Int(rendered.extent.height) == 960)
        }
    }

    @Test("CompositionBuilder safely builds stacked video-only clips without gaps or audio track crashes")
    func testCompositionBuilderStackedVideoOnlyClips() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CallcutCIFilterTest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        func writeTinyVideoOnlyMov(to url: URL, width: Int, height: Int, frames: Int) async throws {
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, nil, &pb)
            let buffer = try #require(pb)
            var desc: CMVideoFormatDescription?
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescriptionOut: &desc)
            let formatDesc = try #require(desc)

            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: formatDesc)
            input.expectsMediaDataInRealTime = false
            writer.add(input)
            #expect(writer.startWriting())
            writer.startSession(atSourceTime: .zero)

            for i in 0..<frames {
                while !input.isReadyForMoreMediaData && writer.status == .writing {
                    try await Task.sleep(for: .milliseconds(2))
                }
                var timing = CMSampleTimingInfo(
                    duration: CMTime(value: 1, timescale: 24),
                    presentationTimeStamp: CMTime(value: CMTimeValue(i), timescale: 24),
                    decodeTimeStamp: .invalid
                )
                var sb: CMSampleBuffer?
                CMSampleBufferCreateReadyWithImageBuffer(
                    allocator: kCFAllocatorDefault,
                    imageBuffer: buffer,
                    formatDescription: formatDesc,
                    sampleTiming: &timing,
                    sampleBufferOut: &sb
                )
                if let sb { input.append(sb) }
            }
            input.markAsFinished()
            await writer.finishWriting()
            #expect(writer.status == .completed)
        }

        let clipA = tmpDir.appendingPathComponent("clipA.mov")
        let clipB = tmpDir.appendingPathComponent("clipB.mov")
        try await writeTinyVideoOnlyMov(to: clipA, width: 128, height: 128, frames: 12)
        try await writeTinyVideoOnlyMov(to: clipB, width: 128, height: 128, frames: 16)

        let stackedOverlay = TimelineClipOverlay(
            assetId: UUID(),
            fileName: "clipB.mov",
            localPath: clipB.path,
            kind: .video,
            outputStartMs: 0,
            durationMs: 700
        )
        let project = CallcutProject(
            name: "Stacked Silent Clips",
            media: MediaReference(fileName: "clipA.mov", localPath: clipA.path, durationMs: 500, width: 128, height: 128, fps: 24),
            appendedVideos: [stackedOverlay],
            aspectRatio: .landscape16x9
        )

        let built = try await CompositionBuilder.build(project: project, mediaURL: clipA)
        let videoTracks = try await built.composition.loadTracks(withMediaType: .video)
        let track = try #require(videoTracks.first)
        let segments = try await track.load(.segments)
        #expect(!segments.isEmpty)
        #expect(segments.allSatisfy { !$0.isEmpty })
        #expect(CMTimeGetSeconds(built.composition.duration) > 0.5)
        #expect(built.renderSize.width >= 2 && built.renderSize.height >= 2)
    }

    @Test("FCPXMLExporter generates valid FCPXML v1.11 with spine clips, zoom markers, and callouts")
    func testFCPXMLGeneration() {
        var project = DemoProjectFactory.makeSampleCreatorProject()
        project.deletedWordIds.formUnion(["w_0001", "w_0002", "w_0003", "w_0004", "w_0005", "w_0006", "w_0007", "w_0008"])
        project.zooms.append(ZoomEffect(startWordId: "w_0018", endWordId: "w_0022", scale: 1.15))
        project.callouts.append(CalloutOverlay(atWordId: "w_0019", durationWords: 3, text: "$50k MRR"))

        let mediaURL = URL(fileURLWithPath: "/tmp/founder_launch_raw.mov")
        let xml = FCPXMLExporter.generateXML(for: project, mediaURL: mediaURL)

        #expect(xml.contains("<fcpxml version=\"1.11\">"))
        #expect(xml.contains("Callcut Zoom 115%"))
        #expect(xml.contains("Callout: $50k MRR"))
        #expect(xml.contains("<asset-clip"))
        #expect(xml.contains("file:///tmp/founder_launch_raw.mov"))
    }

    @Test("Builds non-destructive AVComposition with cuts and audio crossfade ramps from real media")
    func testAVCompositionBuildWithCuts() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CallcutMediaTest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // Use in-process uncompressed .mov so test runs reliably even in headless/sandboxed CI without VideoToolbox XPC.
        let sourceURL = tmpDir.appendingPathComponent("raw_clip.mov")
        _ = try await SyntheticTestMediaGenerator.generateUncompressedMovie(
            at: sourceURL,
            durationSeconds: 4.0,
            size: CGSize(width: 320, height: 180),
            fps: 24
        )

        let words: [TranscriptWord] = [
            TranscriptWord(id: "w_0001", text: "Hello", startMs: 100, endMs: 500),
            TranscriptWord(id: "w_0002", text: "um", startMs: 700, endMs: 1200, isFiller: true),
            TranscriptWord(id: "w_0003", text: "bad", startMs: 1300, endMs: 1900, isBadTake: true),
            TranscriptWord(id: "w_0004", text: "Callcut", startMs: 2400, endMs: 3100),
            TranscriptWord(id: "w_0005", text: "works.", startMs: 3150, endMs: 3750),
        ]
        let project = CallcutProject(
            name: "Integration Clip",
            media: MediaReference(
                fileName: "raw_clip.mov",
                localPath: sourceURL.path,
                durationMs: 4000,
                width: 640,
                height: 360,
                fps: 24
            ),
            words: words,
            deletedWordIds: ["w_0002", "w_0003"],
            zooms: [ZoomEffect(startWordId: "w_0004", endWordId: "w_0005", scale: 1.15)],
            callouts: [CalloutOverlay(atWordId: "w_0004", durationWords: 2, text: "Shipped!")],
            stylePreset: .founderMinimal,
            aspectRatio: .landscape16x9
        )

        let built = try await CompositionBuilder.build(project: project, mediaURL: sourceURL)
        #expect(built.compiledTimeline.segments.count == 2)
        #expect(!built.audioMix.inputParameters.isEmpty)
        let compDurationSec = CMTimeGetSeconds(built.composition.duration)
        #expect(compDurationSec > 1.4 && compDurationSec < 2.6)
    }
}
