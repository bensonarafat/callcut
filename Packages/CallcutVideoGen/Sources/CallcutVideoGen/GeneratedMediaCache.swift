import Foundation
@preconcurrency import AVFoundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Persists generated takes (`takes.json`) and cached `.mp4`/`.mov`/`.mp3`/`.wav` assets
/// inside `<projectBundle>/generated/` (or `~/Library/Application Support/Callcut/Generated/`).
public enum GeneratedMediaCache {
    public static func defaultCacheDirectory(forProjectBundle bundleURL: URL?) -> URL {
        let base: URL
        if let bundleURL {
            base = bundleURL.appendingPathComponent("generated", isDirectory: true)
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            base = appSupport
                .appendingPathComponent("Callcut", isDirectory: true)
                .appendingPathComponent("Generated", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    public static func loadTakes(from cacheDirectory: URL) -> [GeneratedTake] {
        let indexURL = cacheDirectory.appendingPathComponent("takes.json")
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([GeneratedTake].self, from: data)) ?? []
    }

    public static func saveTakes(_ takes: [GeneratedTake], to cacheDirectory: URL) {
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let indexURL = cacheDirectory.appendingPathComponent("takes.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(takes) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    /// Extracts the last frame of a generated video clip as a PNG inside `cacheDirectory`
    /// so creators can click "Extend Shot" and seamlessly chain a continuation from `@frame1`.
    public static func extractLastFramePNG(from videoURL: URL, into cacheDirectory: URL) async -> URL? {
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let asset = AVURLAsset(url: videoURL)
        let duration = (try? await asset.load(.duration)) ?? CMTime(value: 1, timescale: 1)
        let seconds = CMTimeGetSeconds(duration)
        let targetSec = seconds.isFinite && seconds > 0.15 ? seconds - 0.08 : 0.0
        let targetTime = CMTime(seconds: targetSec, preferredTimescale: 600)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(value: 200, timescale: 1000)
        generator.requestedTimeToleranceAfter = CMTime(value: 200, timescale: 1000)

        guard let cgImage = try? await generator.image(at: targetTime).image else { return nil }
        let outURL = cacheDirectory.appendingPathComponent("extend_\(UUID().uuidString.prefix(8)).png")
        guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return outURL
    }

    /// Compresses a local reference image to JPEG bytes (<= 1280px max edge) for fast API / R2 upload.
    public static func compressedJPEGData(for imageURL: URL, maxDimension: Int = 1280) -> Data? {
        guard let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cgImage, [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutableData as Data
    }
}
