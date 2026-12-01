import Foundation
@preconcurrency import AVFoundation
import CoreVideo
import CoreGraphics
import CallcutCore

// MARK: - Hardware-Accelerated MP4 Exporter

public enum VideoExporter {
    public static func exportMP4(
        built: BuiltComposition,
        to outputURL: URL,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> URL {
        let fm = FileManager.default
        if fm.fileExists(atPath: outputURL.path) {
            try fm.removeItem(at: outputURL)
        }

        guard let session = AVAssetExportSession(
            asset: built.composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw MediaEngineError.exportSessionCreationFailed
        }

        session.outputURL = outputURL
        session.outputFileType = .mp4
        session.videoComposition = built.videoComposition
        session.audioMix = built.audioMix
        session.shouldOptimizeForNetworkUse = true

        let sessionBox = SendableExportSession(session: session)
        let progressTask = Task {
            for await state in sessionBox.session.states(updateInterval: 0.1) {
                if case let .exporting(exportProgress) = state {
                    progress?(exportProgress.fractionCompleted)
                }
            }
        }
        defer { progressTask.cancel() }

        try await sessionBox.session.export(to: outputURL, as: .mp4)
        progress?(1.0)
        return outputURL
    }
}

private final class SendableExportSession: @unchecked Sendable {
    let session: AVAssetExportSession
    init(session: AVAssetExportSession) { self.session = session }
}

// MARK: - Synthetic Test Media Generator (Zero External Assets Required)

/// Generates a real `.mp4`/`.mov` clip on disk for automated integration tests
/// and instant first-launch demos inside `CallcutMac`.
public enum SyntheticTestMediaGenerator {
    public static func generateSampleVideo(
        at outputURL: URL,
        durationSeconds: Double = 17.0,
        size: CGSize = CGSize(width: 1280, height: 720),
        fps: Int = 30,
        codec: AVVideoCodecType = .h264
    ) async throws -> URL {
        let fm = FileManager.default
        if fm.fileExists(atPath: outputURL.path) {
            try fm.removeItem(at: outputURL)
        }

        let fileType: AVFileType = outputURL.pathExtension.lowercased() == "mov" ? .mov : .mp4
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: fileType)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: codec,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
        ]
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = false

        let pixelAttrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: pixelAttrs
        )

        guard writer.canAdd(videoInput) else {
            throw MediaEngineError.exportFailed("Cannot add synthetic video input")
        }
        writer.add(videoInput)

        // Add subtle audio track (AAC for mp4, PCM for mov) so audio crossfades & silence analysis run end-to-end.
        let audioSettings: [String: Any] = fileType == .mov
            ? [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ]
            : [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000,
            ]
        let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        audioInput.expectsMediaDataInRealTime = false
        if writer.canAdd(audioInput) {
            writer.add(audioInput)
        }

        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let totalFrames = max(1, Int((durationSeconds * Double(fps)).rounded()))
        let hasAudio = writer.inputs.contains(audioInput)
        let sampleRate = 44_100
        let samplesPerVideoFrame = max(1, sampleRate / fps)

        var asbd = AudioStreamBasicDescription(
            mSampleRate: Float64(sampleRate),
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 32,
            mReserved: 0
        )
        var formatDesc: CMAudioFormatDescription?
        if hasAudio {
            CMAudioFormatDescriptionCreate(
                allocator: kCFAllocatorDefault,
                asbd: &asbd,
                layoutSize: 0,
                layout: nil,
                magicCookieSize: 0,
                magicCookie: nil,
                extensions: nil,
                formatDescriptionOut: &formatDesc
            )
        }

        // Interleave video frames and matching PCM audio blocks in presentation-time order.
        for frameIdx in 0..<totalFrames {
            while !videoInput.isReadyForMoreMediaData && writer.status == .writing {
                try await Task.sleep(for: .milliseconds(2))
            }
            guard writer.status == .writing else { break }

            if let pool = adaptor.pixelBufferPool {
                var pixelBuffer: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
                if let buffer = pixelBuffer {
                    drawDemoFrame(into: buffer, frameIndex: frameIdx, totalFrames: totalFrames, size: size)
                    let pts = CMTime(value: CMTimeValue(frameIdx), timescale: CMTimeScale(fps))
                    adaptor.append(buffer, withPresentationTime: pts)
                }
            }

            if hasAudio, let formatDesc {
                while !audioInput.isReadyForMoreMediaData && writer.status == .writing {
                    try await Task.sleep(for: .milliseconds(2))
                }
                guard writer.status == .writing else { break }

                let sec = Double(frameIdx) / Double(fps)
                let isSilent = (sec >= 2.6 && sec <= 3.5) || (sec >= 7.9 && sec <= 8.8)
                let amplitude: Float = isSilent ? 0.0001 : 0.08
                let startSample = frameIdx * samplesPerVideoFrame

                var samples = [Float](repeating: 0, count: samplesPerVideoFrame)
                for i in 0..<samplesPerVideoFrame {
                    let t = Float(startSample + i) / Float(sampleRate)
                    samples[i] = amplitude * sin(2.0 * .pi * 220.0 * t)
                }

                let dataSize = samplesPerVideoFrame * MemoryLayout<Float>.size
                var blockBuffer: CMBlockBuffer?
                let blockStatus = CMBlockBufferCreateWithMemoryBlock(
                    allocator: kCFAllocatorDefault,
                    memoryBlock: nil,
                    blockLength: dataSize,
                    blockAllocator: kCFAllocatorDefault,
                    customBlockSource: nil,
                    offsetToData: 0,
                    dataLength: dataSize,
                    flags: 0,
                    blockBufferOut: &blockBuffer
                )
                if blockStatus == kCMBlockBufferNoErr, let blockBuffer {
                    samples.withUnsafeBytes { rawBytes in
                        if let base = rawBytes.baseAddress {
                            CMBlockBufferReplaceDataBytes(
                                with: base,
                                blockBuffer: blockBuffer,
                                offsetIntoDestination: 0,
                                dataLength: dataSize
                            )
                        }
                    }
                    var sampleBuffer: CMSampleBuffer?
                    let pts = CMTime(value: CMTimeValue(startSample), timescale: CMTimeScale(sampleRate))
                    let createStatus = CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                        allocator: kCFAllocatorDefault,
                        dataBuffer: blockBuffer,
                        formatDescription: formatDesc,
                        sampleCount: samplesPerVideoFrame,
                        presentationTimeStamp: pts,
                        packetDescriptions: nil,
                        sampleBufferOut: &sampleBuffer
                    )
                    if createStatus == noErr, let sampleBuffer {
                        audioInput.append(sampleBuffer)
                    }
                }
            }
        }

        videoInput.markAsFinished()
        if hasAudio {
            audioInput.markAsFinished()
        }

        await writer.finishWriting()
        guard writer.status == .completed else {
            let errDetail = writer.error.map { "\($0)" } ?? "Unknown writer error"
            throw MediaEngineError.exportFailed(errDetail)
        }
        return outputURL
    }

    /// Generates an uncompressed 32BGRA + Float32 PCM `.mov` entirely in-process without
    /// requiring external VideoToolbox XPC encoders (ideal for headless/sandboxed CI tests
    /// and resilient fallback).
    public static func generateUncompressedMovie(
        at outputURL: URL,
        durationSeconds: Double = 4.0,
        size: CGSize = CGSize(width: 320, height: 180),
        fps: Int = 24
    ) async throws -> URL {
        let fm = FileManager.default
        if fm.fileExists(atPath: outputURL.path) {
            try fm.removeItem(at: outputURL)
        }

        let pixelAttrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        ]
        var templateBuffer: CVPixelBuffer?
        CVPixelBufferCreate(
            kCFAllocatorDefault,
            Int(size.width),
            Int(size.height),
            kCVPixelFormatType_32BGRA,
            pixelAttrs as CFDictionary,
            &templateBuffer
        )
        guard let templateBuffer else {
            throw MediaEngineError.exportFailed("Could not allocate template CVPixelBuffer")
        }
        var videoFormatDesc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: templateBuffer,
            formatDescriptionOut: &videoFormatDesc
        )
        guard let videoFormatDesc else {
            throw MediaEngineError.exportFailed("Could not create CMVideoFormatDescription")
        }

        let sampleRate = 48_000 // Divides evenly by 24, 25, 30, 60 fps!
        let samplesPerFrame = max(1, sampleRate / fps)
        var asbd = AudioStreamBasicDescription(
            mSampleRate: Float64(sampleRate),
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 32,
            mReserved: 0
        )
        var audioFormatDesc: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            asbd: &asbd,
            layoutSize: 0,
            layout: nil,
            magicCookieSize: 0,
            magicCookie: nil,
            extensions: nil,
            formatDescriptionOut: &audioFormatDesc
        )

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: videoFormatDesc)
        videoInput.expectsMediaDataInRealTime = false
        let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: audioFormatDesc)
        audioInput.expectsMediaDataInRealTime = false

        guard writer.canAdd(videoInput) else {
            throw MediaEngineError.exportFailed("Cannot add passthrough video input")
        }
        writer.add(videoInput)
        let hasAudio = audioFormatDesc != nil && writer.canAdd(audioInput)
        if hasAudio { writer.add(audioInput) }

        guard writer.startWriting() else {
            throw MediaEngineError.exportFailed(writer.error.map { "\($0)" } ?? "startWriting failed")
        }
        writer.startSession(atSourceTime: .zero)

        let totalFrames = max(1, Int((durationSeconds * Double(fps)).rounded()))

        func waitUntilReady(_ input: AVAssetWriterInput, label: String, frame: Int) async throws {
            var attempts = 0
            while !input.isReadyForMoreMediaData && writer.status == .writing {
                attempts += 1
                if attempts > 1500 {
                    throw MediaEngineError.exportFailed("Timed out waiting for \(label) readiness at frame \(frame) (status=\(writer.status.rawValue), error=\(String(describing: writer.error)))")
                }
                try await Task.sleep(for: .milliseconds(2))
            }
        }

        for frameIdx in 0..<totalFrames {
            try await waitUntilReady(videoInput, label: "videoInput", frame: frameIdx)
            guard writer.status == .writing else { break }

            var pixelBuffer: CVPixelBuffer?
            CVPixelBufferCreate(
                kCFAllocatorDefault,
                Int(size.width),
                Int(size.height),
                kCVPixelFormatType_32BGRA,
                pixelAttrs as CFDictionary,
                &pixelBuffer
            )
            if let buffer = pixelBuffer {
                drawDemoFrame(into: buffer, frameIndex: frameIdx, totalFrames: totalFrames, size: size)
                var timing = CMSampleTimingInfo(
                    duration: CMTime(value: 1, timescale: CMTimeScale(fps)),
                    presentationTimeStamp: CMTime(value: CMTimeValue(frameIdx), timescale: CMTimeScale(fps)),
                    decodeTimeStamp: .invalid
                )
                var sampleBuffer: CMSampleBuffer?
                let status = CMSampleBufferCreateReadyWithImageBuffer(
                    allocator: kCFAllocatorDefault,
                    imageBuffer: buffer,
                    formatDescription: videoFormatDesc,
                    sampleTiming: &timing,
                    sampleBufferOut: &sampleBuffer
                )
                if status == noErr, let sampleBuffer {
                    if !videoInput.append(sampleBuffer) {
                        throw MediaEngineError.exportFailed("Video append failed: \(writer.error.map { "\($0)" } ?? "unknown")")
                    }
                }
            }

            if hasAudio, let audioFormatDesc {
                try await waitUntilReady(audioInput, label: "audioInput", frame: frameIdx)
                guard writer.status == .writing else { break }

                let sec = Double(frameIdx) / Double(fps)
                let isSilent = (sec >= 1.2 && sec <= 2.2)
                let amplitude: Float = isSilent ? 0.0001 : 0.08
                let startSample = frameIdx * samplesPerFrame
                var samples = [Float](repeating: 0, count: samplesPerFrame)
                for i in 0..<samplesPerFrame {
                    let t = Float(startSample + i) / Float(sampleRate)
                    samples[i] = amplitude * sin(2.0 * .pi * 220.0 * t)
                }

                let dataSize = samplesPerFrame * MemoryLayout<Float>.size
                var blockBuffer: CMBlockBuffer?
                if CMBlockBufferCreateWithMemoryBlock(
                    allocator: kCFAllocatorDefault,
                    memoryBlock: nil,
                    blockLength: dataSize,
                    blockAllocator: kCFAllocatorDefault,
                    customBlockSource: nil,
                    offsetToData: 0,
                    dataLength: dataSize,
                    flags: 0,
                    blockBufferOut: &blockBuffer
                ) == kCMBlockBufferNoErr, let blockBuffer {
                    samples.withUnsafeBytes { rawBytes in
                        if let base = rawBytes.baseAddress {
                            CMBlockBufferReplaceDataBytes(
                                with: base,
                                blockBuffer: blockBuffer,
                                offsetIntoDestination: 0,
                                dataLength: dataSize
                            )
                        }
                    }
                    var sampleBuffer: CMSampleBuffer?
                    let pts = CMTime(value: CMTimeValue(startSample), timescale: CMTimeScale(sampleRate))
                    if CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                        allocator: kCFAllocatorDefault,
                        dataBuffer: blockBuffer,
                        formatDescription: audioFormatDesc,
                        sampleCount: samplesPerFrame,
                        presentationTimeStamp: pts,
                        packetDescriptions: nil,
                        sampleBufferOut: &sampleBuffer
                    ) == noErr, let sampleBuffer {
                        if !audioInput.append(sampleBuffer) {
                            throw MediaEngineError.exportFailed("Audio append failed: \(writer.error.map { "\($0)" } ?? "unknown")")
                        }
                    }
                }
            }
        }

        videoInput.markAsFinished()
        if hasAudio { audioInput.markAsFinished() }
        await writer.finishWriting()
        guard writer.status == .completed else {
            let errDetail = writer.error.map { "\($0)" } ?? "Unknown writer error"
            throw MediaEngineError.exportFailed(errDetail)
        }
        return outputURL
    }

    private static func drawDemoFrame(into pixelBuffer: CVPixelBuffer, frameIndex: Int, totalFrames: Int, size: CGSize) {
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: baseAddress,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else { return }

        let progress = CGFloat(frameIndex) / CGFloat(max(1, totalFrames))
        // Clean studio slate backdrop with gently drifting ambient glow
        ctx.setFillColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 1.0)
        ctx.fill(CGRect(origin: .zero, size: size))

        let orbX = size.width * (0.28 + 0.44 * progress)
        let orbY = size.height * 0.56
        ctx.setFillColor(red: 0.24, green: 0.44, blue: 0.88, alpha: 0.28)
        ctx.fillEllipse(in: CGRect(x: orbX - 240, y: orbY - 240, width: 480, height: 480))

        // Stylized speaker silhouette center-frame so zoom & 9:16 reframing are visibly clear
        let centerX = size.width * 0.5
        ctx.setFillColor(red: 0.22, green: 0.25, blue: 0.34, alpha: 0.92)
        ctx.fillEllipse(in: CGRect(x: centerX - 165, y: size.height * 0.04, width: 330, height: 280))
        ctx.setFillColor(red: 0.31, green: 0.35, blue: 0.46, alpha: 0.96)
        ctx.fillEllipse(in: CGRect(x: centerX - 88, y: size.height * 0.46, width: 176, height: 204))

        // Subtle studio desk frame border
        ctx.setStrokeColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.08)
        ctx.setLineWidth(2)
        ctx.stroke(CGRect(x: 28, y: 28, width: size.width - 56, height: size.height - 56))
    }
}
