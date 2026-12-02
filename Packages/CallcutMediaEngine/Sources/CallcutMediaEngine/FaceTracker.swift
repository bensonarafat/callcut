import Foundation
@preconcurrency import AVFoundation
@preconcurrency import Vision
import CoreGraphics

// MARK: - Smoothed Face Trajectory (for 9:16 Smart Auto-Reframe)

public struct FaceTrackSample: Codable, Sendable, Equatable {
    public let timeMs: Int
    /// Normalized [0, 1] horizontal center (0 = left edge, 0.5 = center, 1 = right edge).
    public let centerX: Double
    /// Normalized [0, 1] vertical center (0 = bottom, 1 = top in Vision coordinates).
    public let centerY: Double

    public init(timeMs: Int, centerX: Double, centerY: Double) {
        self.timeMs = timeMs
        self.centerX = min(1.0, max(0.0, centerX))
        self.centerY = min(1.0, max(0.0, centerY))
    }
}

public struct FaceTrackCurve: Codable, Sendable, Equatable {
    public let samples: [FaceTrackSample]

    public init(samples: [FaceTrackSample] = []) {
        self.samples = samples.sorted { $0.timeMs < $1.timeMs }
    }

    public static let centered = FaceTrackCurve(samples: [])

    /// Linearly interpolates smoothed face anchor at a given source timestamp (ms).
    public func anchor(atSourceTimeMs ms: Int) -> CGPoint {
        guard !samples.isEmpty else { return CGPoint(x: 0.5, y: 0.55) }
        if ms <= samples[0].timeMs {
            return CGPoint(x: samples[0].centerX, y: samples[0].centerY)
        }
        if let last = samples.last, ms >= last.timeMs {
            return CGPoint(x: last.centerX, y: last.centerY)
        }
        for i in 0..<(samples.count - 1) {
            let a = samples[i]
            let b = samples[i + 1]
            if ms >= a.timeMs && ms <= b.timeMs {
                let span = max(1, b.timeMs - a.timeMs)
                let t = Double(ms - a.timeMs) / Double(span)
                return CGPoint(
                    x: a.centerX + (b.centerX - a.centerX) * t,
                    y: a.centerY + (b.centerY - a.centerY) * t
                )
            }
        }
        return CGPoint(x: 0.5, y: 0.55)
    }
}

/// Samples video frames with Apple Vision to track speaker faces smoothly for vertical reframing.
public enum FaceTracker {
    public static func analyze(
        mediaURL: URL,
        sampleIntervalMs: Int = 500,
        smoothingAlpha: Double = 0.25
    ) async throws -> FaceTrackCurve {
        let asset = AVURLAsset(url: mediaURL)
        let duration = try await asset.load(.duration)
        let rawSec = CMTimeGetSeconds(duration)
        guard rawSec.isFinite && rawSec > 0 else { return .centered }
        let durationMs = Int((rawSec * 1000.0).rounded())
        guard durationMs > 0 else { return .centered }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        generator.requestedTimeToleranceBefore = CMTime(value: 100, timescale: 1000)
        generator.requestedTimeToleranceAfter = CMTime(value: 100, timescale: 1000)

        var smoothedX = 0.5
        var smoothedY = 0.55
        var samples: [FaceTrackSample] = []

        var t = 0
        while t <= durationMs {
            let cmTime = CMTime(value: CMTimeValue(t), timescale: 1000)
            if let cgImage = try? await generator.image(at: cmTime).image {
                if let facePoint = detectPrimaryFaceCenter(in: cgImage) {
                    smoothedX = smoothedX * (1.0 - smoothingAlpha) + Double(facePoint.x) * smoothingAlpha
                    smoothedY = smoothedY * (1.0 - smoothingAlpha) + Double(facePoint.y) * smoothingAlpha
                }
            }
            samples.append(FaceTrackSample(timeMs: t, centerX: smoothedX, centerY: smoothedY))
            t += max(100, sampleIntervalMs)
        }

        return FaceTrackCurve(samples: samples)
    }

    private static func detectPrimaryFaceCenter(in image: CGImage) -> CGPoint? {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
            guard let observations = request.results, !observations.isEmpty else { return nil }
            // Prefer largest prominent face in frame.
            let primary = observations.max {
                ($0.boundingBox.width * $0.boundingBox.height) < ($1.boundingBox.width * $1.boundingBox.height)
            }
            guard let box = primary?.boundingBox else { return nil }
            return CGPoint(x: box.midX, y: box.midY)
        } catch {
            return nil
        }
    }
}
