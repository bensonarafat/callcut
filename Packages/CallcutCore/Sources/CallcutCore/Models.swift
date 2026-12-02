import Foundation

// MARK: - Time Utilities

/// Integer millisecond range for deterministic, drift-free timeline math.
public struct TimeRangeMs: Codable, Sendable, Equatable, Hashable {
    public var startMs: Int
    public var endMs: Int

    public init(startMs: Int, endMs: Int) {
        self.startMs = max(0, startMs)
        self.endMs = max(self.startMs, endMs)
    }

    public var durationMs: Int { max(0, endMs - startMs) }
    public var startSeconds: Double { Double(startMs) / 1000.0 }
    public var endSeconds: Double { Double(endMs) / 1000.0 }
    public var durationSeconds: Double { Double(durationMs) / 1000.0 }

    public func contains(_ ms: Int) -> Bool {
        ms >= startMs && ms <= endMs
    }

    public func overlaps(_ other: TimeRangeMs) -> Bool {
        startMs < other.endMs && other.startMs < endMs
    }
}

// MARK: - Media & Transcript

public struct MediaReference: Codable, Sendable, Equatable {
    public var fileName: String
    public var localPath: String
    public var durationMs: Int
    public var width: Int
    public var height: Int
    public var fps: Double
    public var sha256: String?

    public init(
        fileName: String,
        localPath: String,
        durationMs: Int,
        width: Int = 1920,
        height: Int = 1080,
        fps: Double = 30.0,
        sha256: String? = nil
    ) {
        self.fileName = fileName
        self.localPath = localPath
        self.durationMs = max(0, durationMs)
        self.width = max(1, width)
        self.height = max(1, height)
        self.fps = fps > 0 ? fps : 30.0
        self.sha256 = sha256
    }
}

public enum MediaAssetKind: String, Codable, Sendable, Equatable, CaseIterable, Identifiable {
    case video
    case audio
    case image
    case document

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .video: return "Video"
        case .audio: return "Audio"
        case .image: return "Image"
        case .document: return "File"
        }
    }

    public static func infer(fromPath path: String) -> MediaAssetKind {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        if ["mp4", "mov", "m4v", "mkv", "webm", "avi"].contains(ext) {
            return .video
        } else if ["mp3", "wav", "m4a", "aac", "flac", "aiff", "ogg"].contains(ext) {
            return .audio
        } else if ["png", "jpg", "jpeg", "heic", "webp", "gif", "tiff", "bmp"].contains(ext) {
            return .image
        }
        return .document
    }
}

/// An imported media item stored in the project's Media Bin (videos, audio, images, scripts).
public struct ProjectMediaAsset: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var fileName: String
    public var localPath: String
    public var kind: MediaAssetKind
    public var durationMs: Int
    public var width: Int
    public var height: Int
    public var fps: Double
    public var addedAt: Date

    public init(
        id: UUID = UUID(),
        fileName: String,
        localPath: String,
        kind: MediaAssetKind,
        durationMs: Int = 4000,
        width: Int = 1920,
        height: Int = 1080,
        fps: Double = 30.0,
        addedAt: Date = Date()
    ) {
        self.id = id
        self.fileName = fileName
        self.localPath = localPath
        self.kind = kind
        self.durationMs = max(200, durationMs)
        self.width = max(1, width)
        self.height = max(1, height)
        self.fps = fps > 0 ? fps : 30.0
        self.addedAt = addedAt
    }
}

/// A multi-track clip placed on the timeline (stacked video, image B-roll overlay, or audio track).
public struct TimelineClipOverlay: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var assetId: UUID
    public var fileName: String
    public var localPath: String
    public var kind: MediaAssetKind
    public var outputStartMs: Int
    public var durationMs: Int
    public var sourceStartMs: Int
    public var volume: Double
    public var opacity: Double
    public var scale: Double
    public var isHidden: Bool
    public var isMuted: Bool
    public var isLocked: Bool

    public init(
        id: UUID = UUID(),
        assetId: UUID,
        fileName: String,
        localPath: String,
        kind: MediaAssetKind,
        outputStartMs: Int = 0,
        durationMs: Int = 4000,
        sourceStartMs: Int = 0,
        volume: Double = 0.75,
        opacity: Double = 1.0,
        scale: Double = 1.0,
        isHidden: Bool = false,
        isMuted: Bool = false,
        isLocked: Bool = false
    ) {
        self.id = id
        self.assetId = assetId
        self.fileName = fileName
        self.localPath = localPath
        self.kind = kind
        self.outputStartMs = max(0, outputStartMs)
        self.durationMs = max(200, durationMs)
        self.sourceStartMs = max(0, sourceStartMs)
        self.volume = min(1.5, max(0.0, volume))
        self.opacity = min(1.0, max(0.0, opacity))
        self.scale = min(1.5, max(0.2, scale))
        self.isHidden = isHidden
        self.isMuted = isMuted
        self.isLocked = isLocked
    }

    private enum CodingKeys: String, CodingKey {
        case id, assetId, fileName, localPath, kind, outputStartMs, durationMs, sourceStartMs, volume, opacity, scale, isHidden, isMuted, isLocked
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.assetId = try c.decode(UUID.self, forKey: .assetId)
        self.fileName = try c.decode(String.self, forKey: .fileName)
        self.localPath = try c.decode(String.self, forKey: .localPath)
        self.kind = try c.decode(MediaAssetKind.self, forKey: .kind)
        self.outputStartMs = max(0, try c.decode(Int.self, forKey: .outputStartMs))
        self.durationMs = max(200, try c.decode(Int.self, forKey: .durationMs))
        self.sourceStartMs = max(0, try c.decodeIfPresent(Int.self, forKey: .sourceStartMs) ?? 0)
        self.volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? 0.75
        self.opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 1.0
        self.scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? 1.0
        self.isHidden = try c.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false
        self.isMuted = try c.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        self.isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
    }

    public var outputRangeMs: TimeRangeMs {
        TimeRangeMs(startMs: outputStartMs, endMs: outputStartMs + durationMs)
    }
}

public struct TranscriptWord: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public var text: String
    public var startMs: Int
    public var endMs: Int
    public var confidence: Double
    public var isFiller: Bool
    public var takeGroupId: String?
    public var isBadTake: Bool

    public init(
        id: String,
        text: String,
        startMs: Int,
        endMs: Int,
        confidence: Double = 1.0,
        isFiller: Bool = false,
        takeGroupId: String? = nil,
        isBadTake: Bool = false
    ) {
        self.id = id
        self.text = text
        self.startMs = max(0, startMs)
        self.endMs = max(self.startMs + 1, endMs)
        self.confidence = min(1.0, max(0.0, confidence))
        self.isFiller = isFiller
        self.takeGroupId = takeGroupId
        self.isBadTake = isBadTake
    }

    public var rangeMs: TimeRangeMs {
        TimeRangeMs(startMs: startMs, endMs: endMs)
    }
}

// MARK: - Creative Controls & Effects

public enum AspectRatio: String, Codable, Sendable, CaseIterable, Identifiable {
    case landscape16x9 = "16:9"
    case vertical9x16 = "9:16"
    case square1x1 = "1:1"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .landscape16x9: return "16:9 YouTube"
        case .vertical9x16: return "9:16 Reels / Shorts"
        case .square1x1: return "1:1 Social"
        }
    }

    public var ratio: Double {
        switch self {
        case .landscape16x9: return 16.0 / 9.0
        case .vertical9x16: return 9.0 / 16.0
        case .square1x1: return 1.0
        }
    }

    public func renderSize(is4K: Bool = false) -> (width: Int, height: Int) {
        switch self {
        case .landscape16x9:
            return is4K ? (3840, 2160) : (1920, 1080)
        case .vertical9x16:
            return is4K ? (2160, 3840) : (1080, 1920)
        case .square1x1:
            return is4K ? (2160, 2160) : (1080, 1080)
        }
    }
}

public enum StylePreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case editorialClean
    case founderMinimal
    case keynote
    case boldShort

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .editorialClean: return "Editorial Clean"
        case .founderMinimal: return "Founder Minimal"
        case .keynote: return "Keynote"
        case .boldShort: return "Bold Short"
        }
    }

    public var subtitle: String {
        switch self {
        case .editorialClean: return "Crisp lower-third captions, subtle 1.10x punch-ins"
        case .founderMinimal: return "Ultra-clean translucent pill captions, tight pacing"
        case .keynote: return "Apple-grade typography with refined stat badges"
        case .boldShort: return "High-contrast kinetic word focus for vertical clips"
        }
    }

    public var defaultZoomScale: Double {
        switch self {
        case .editorialClean: return 1.10
        case .founderMinimal: return 1.12
        case .keynote: return 1.15
        case .boldShort: return 1.18
        }
    }

    public var maxWordsPerCaptionLine: Int {
        switch self {
        case .editorialClean: return 6
        case .founderMinimal: return 5
        case .keynote: return 5
        case .boldShort: return 3
        }
    }
}

public enum ZoomEasing: String, Codable, Sendable, CaseIterable {
    case springSmooth
    case easeInOut
    case snappy
}

public struct ZoomEffect: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var startWordId: String
    public var endWordId: String
    public var scale: Double
    public var easing: ZoomEasing

    public init(
        id: UUID = UUID(),
        startWordId: String,
        endWordId: String,
        scale: Double = 1.14,
        easing: ZoomEasing = .springSmooth
    ) {
        self.id = id
        self.startWordId = startWordId
        self.endWordId = endWordId
        self.scale = min(1.35, max(1.05, scale))
        self.easing = easing
    }
}

/// Source-time-anchored zoom effect that works with or without a transcript.
public struct TimeZoomEffect: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var sourceRangeMs: TimeRangeMs
    public var scale: Double
    public var easing: ZoomEasing

    public init(
        id: UUID = UUID(),
        sourceRangeMs: TimeRangeMs,
        scale: Double = 1.14,
        easing: ZoomEasing = .springSmooth
    ) {
        self.id = id
        self.sourceRangeMs = sourceRangeMs
        self.scale = min(1.35, max(1.05, scale))
        self.easing = easing
    }
}

public enum CalloutStyle: String, Codable, Sendable, CaseIterable {
    case statBadge
    case chapterTitle
    case subtleNote
}

public struct CalloutOverlay: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var atWordId: String
    public var durationWords: Int
    public var text: String
    public var style: CalloutStyle

    public init(
        id: UUID = UUID(),
        atWordId: String,
        durationWords: Int = 4,
        text: String,
        style: CalloutStyle = .statBadge
    ) {
        self.id = id
        self.atWordId = atWordId
        self.durationWords = min(20, max(1, durationWords))
        self.text = text
        self.style = style
    }
}

/// Source-time-anchored callout overlay that works with or without a transcript.
public struct TimeCalloutOverlay: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public var sourceRangeMs: TimeRangeMs
    public var text: String
    public var style: CalloutStyle

    public init(
        id: UUID = UUID(),
        sourceRangeMs: TimeRangeMs,
        text: String,
        style: CalloutStyle = .statBadge
    ) {
        self.id = id
        self.sourceRangeMs = sourceRangeMs
        self.text = text
        self.style = style
    }
}

public enum CleanupTightness: String, Codable, Sendable, CaseIterable, Identifiable {
    case relaxed
    case snappy
    case tight

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .relaxed: return "Relaxed"
        case .snappy: return "Snappy"
        case .tight: return "Tight"
        }
    }

    /// Maximum continuous silence between kept words before slicing out the gap.
    public var maxSilenceGapMs: Int {
        switch self {
        case .relaxed: return 550
        case .snappy: return 300
        case .tight: return 160
        }
    }

    /// Breath margin preserved around each kept segment edge.
    public var breathPadMs: Int {
        switch self {
        case .relaxed: return 65
        case .snappy: return 40
        case .tight: return 25
        }
    }
}

// MARK: - Canonical Project (EDL)

public struct CallcutProject: Codable, Sendable, Equatable, Identifiable {
    public static let currentSchemaVersion = 1

    public let id: UUID
    public var schemaVersion: Int
    public var name: String
    public var createdAt: Date
    public var updatedAt: Date
    public var media: MediaReference
    public var mediaAssets: [ProjectMediaAsset]
    public var appendedVideos: [TimelineClipOverlay]
    public var imageOverlays: [TimelineClipOverlay]
    public var audioOverlays: [TimelineClipOverlay]
    public var words: [TranscriptWord]
    public var deletedWordIds: Set<String>
    public var deletedTimeRanges: [TimeRangeMs]
    public var zooms: [ZoomEffect]
    public var timeZooms: [TimeZoomEffect]
    public var callouts: [CalloutOverlay]
    public var timeCallouts: [TimeCalloutOverlay]
    public var stylePreset: StylePreset
    public var aspectRatio: AspectRatio
    public var cleanupTightness: CleanupTightness
    public var captionsEnabled: Bool

    public init(
        id: UUID = UUID(),
        schemaVersion: Int = CallcutProject.currentSchemaVersion,
        name: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        media: MediaReference,
        mediaAssets: [ProjectMediaAsset] = [],
        appendedVideos: [TimelineClipOverlay] = [],
        imageOverlays: [TimelineClipOverlay] = [],
        audioOverlays: [TimelineClipOverlay] = [],
        words: [TranscriptWord] = [],
        deletedWordIds: Set<String> = [],
        deletedTimeRanges: [TimeRangeMs] = [],
        zooms: [ZoomEffect] = [],
        timeZooms: [TimeZoomEffect] = [],
        callouts: [CalloutOverlay] = [],
        timeCallouts: [TimeCalloutOverlay] = [],
        stylePreset: StylePreset = .editorialClean,
        aspectRatio: AspectRatio = .landscape16x9,
        cleanupTightness: CleanupTightness = .snappy,
        captionsEnabled: Bool = true
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.media = media
        self.mediaAssets = mediaAssets
        self.appendedVideos = appendedVideos
        self.imageOverlays = imageOverlays
        self.audioOverlays = audioOverlays
        self.words = words
        self.deletedWordIds = deletedWordIds
        self.deletedTimeRanges = deletedTimeRanges
        self.zooms = zooms
        self.timeZooms = timeZooms
        self.callouts = callouts
        self.timeCallouts = timeCallouts
        self.stylePreset = stylePreset
        self.aspectRatio = aspectRatio
        self.cleanupTightness = cleanupTightness
        self.captionsEnabled = captionsEnabled
    }

    public func wordIndex(for id: String) -> Int? {
        words.firstIndex { $0.id == id }
    }

    public var keptWordCount: Int {
        words.count - words.filter { deletedWordIds.contains($0.id) }.count
    }
}
