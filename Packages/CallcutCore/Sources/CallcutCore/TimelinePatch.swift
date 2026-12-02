import Foundation

// MARK: - AI / User Structured Timeline Patch

/// Atomic, undoable patch applied to a `CallcutProject`.
/// All references use stable `wordId`s rather than raw floating-point timestamps.
public struct TimelinePatch: Codable, Sendable, Equatable {
    public var summary: String
    public var operations: [PatchOperation]

    public init(summary: String, operations: [PatchOperation]) {
        self.summary = summary
        self.operations = operations
    }
}

public enum PatchOperation: Codable, Sendable, Equatable {
    case deleteWordRange(startWordId: String, endWordId: String, reason: String? = nil)
    case restoreWordRange(startWordId: String, endWordId: String)
    case cutTimeRange(startMs: Int, endMs: Int, reason: String? = nil)
    case trimToTimeRange(startMs: Int, endMs: Int, reason: String? = nil)
    case restoreTimeRange(startMs: Int, endMs: Int)
    case addZoom(startWordId: String, endWordId: String, scale: Double, easing: ZoomEasing? = nil)
    case addTimeZoom(startMs: Int, endMs: Int, scale: Double, easing: ZoomEasing? = nil)
    case removeZoom(id: UUID)
    case addCallout(atWordId: String, durationWords: Int, text: String, style: CalloutStyle? = nil)
    case addTimeCallout(startMs: Int, endMs: Int, text: String, style: CalloutStyle? = nil)
    case removeCallout(id: UUID)
    case setStylePreset(preset: StylePreset)
    case setAspectRatio(aspectRatio: AspectRatio)
    case setCaptionsEnabled(enabled: Bool)
    case applyMagicCleanup(tightness: CleanupTightness, removeFillers: Bool, removeBadTakes: Bool)
    case addMediaAsset(asset: ProjectMediaAsset)
    case removeMediaAsset(id: UUID)
    case addTimelineOverlay(overlay: TimelineClipOverlay)
    case removeTimelineOverlay(id: UUID)
    case updateTimelineOverlayVolume(id: UUID, volume: Double)
    case moveTimelineOverlay(id: UUID, outputStartMs: Int)
    case toggleTimelineOverlayHidden(id: UUID)
    case toggleTimelineOverlayMuted(id: UUID)
    case toggleTimelineOverlayLocked(id: UUID)

    private enum CodingKeys: String, CodingKey {
        case op
        case startWordId
        case endWordId
        case startMs
        case endMs
        case reason
        case scale
        case easing
        case id
        case atWordId
        case durationWords
        case text
        case style
        case preset
        case aspectRatio
        case enabled
        case tightness
        case removeFillers
        case removeBadTakes
        case asset
        case overlay
        case volume
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let op = try container.decode(String.self, forKey: .op)
        switch op {
        case "deleteWordRange":
            self = .deleteWordRange(
                startWordId: try container.decode(String.self, forKey: .startWordId),
                endWordId: try container.decode(String.self, forKey: .endWordId),
                reason: try container.decodeIfPresent(String.self, forKey: .reason)
            )
        case "restoreWordRange":
            self = .restoreWordRange(
                startWordId: try container.decode(String.self, forKey: .startWordId),
                endWordId: try container.decode(String.self, forKey: .endWordId)
            )
        case "cutTimeRange":
            self = .cutTimeRange(
                startMs: try container.decode(Int.self, forKey: .startMs),
                endMs: try container.decode(Int.self, forKey: .endMs),
                reason: try container.decodeIfPresent(String.self, forKey: .reason)
            )
        case "trimToTimeRange":
            self = .trimToTimeRange(
                startMs: try container.decode(Int.self, forKey: .startMs),
                endMs: try container.decode(Int.self, forKey: .endMs),
                reason: try container.decodeIfPresent(String.self, forKey: .reason)
            )
        case "restoreTimeRange":
            self = .restoreTimeRange(
                startMs: try container.decode(Int.self, forKey: .startMs),
                endMs: try container.decode(Int.self, forKey: .endMs)
            )
        case "addZoom":
            self = .addZoom(
                startWordId: try container.decode(String.self, forKey: .startWordId),
                endWordId: try container.decode(String.self, forKey: .endWordId),
                scale: try container.decodeIfPresent(Double.self, forKey: .scale) ?? 1.14,
                easing: try container.decodeIfPresent(ZoomEasing.self, forKey: .easing)
            )
        case "addTimeZoom":
            self = .addTimeZoom(
                startMs: try container.decode(Int.self, forKey: .startMs),
                endMs: try container.decode(Int.self, forKey: .endMs),
                scale: try container.decodeIfPresent(Double.self, forKey: .scale) ?? 1.14,
                easing: try container.decodeIfPresent(ZoomEasing.self, forKey: .easing)
            )
        case "removeZoom":
            self = .removeZoom(id: try container.decode(UUID.self, forKey: .id))
        case "addCallout":
            self = .addCallout(
                atWordId: try container.decode(String.self, forKey: .atWordId),
                durationWords: try container.decodeIfPresent(Int.self, forKey: .durationWords) ?? 4,
                text: try container.decode(String.self, forKey: .text),
                style: try container.decodeIfPresent(CalloutStyle.self, forKey: .style)
            )
        case "addTimeCallout":
            self = .addTimeCallout(
                startMs: try container.decode(Int.self, forKey: .startMs),
                endMs: try container.decode(Int.self, forKey: .endMs),
                text: try container.decode(String.self, forKey: .text),
                style: try container.decodeIfPresent(CalloutStyle.self, forKey: .style)
            )
        case "removeCallout":
            self = .removeCallout(id: try container.decode(UUID.self, forKey: .id))
        case "setStylePreset":
            self = .setStylePreset(preset: try container.decode(StylePreset.self, forKey: .preset))
        case "setAspectRatio":
            self = .setAspectRatio(aspectRatio: try container.decode(AspectRatio.self, forKey: .aspectRatio))
        case "setCaptionsEnabled":
            self = .setCaptionsEnabled(enabled: try container.decode(Bool.self, forKey: .enabled))
        case "applyMagicCleanup":
            self = .applyMagicCleanup(
                tightness: try container.decodeIfPresent(CleanupTightness.self, forKey: .tightness) ?? .snappy,
                removeFillers: try container.decodeIfPresent(Bool.self, forKey: .removeFillers) ?? true,
                removeBadTakes: try container.decodeIfPresent(Bool.self, forKey: .removeBadTakes) ?? true
            )
        case "addMediaAsset":
            self = .addMediaAsset(asset: try container.decode(ProjectMediaAsset.self, forKey: .asset))
        case "removeMediaAsset":
            self = .removeMediaAsset(id: try container.decode(UUID.self, forKey: .id))
        case "addTimelineOverlay":
            self = .addTimelineOverlay(overlay: try container.decode(TimelineClipOverlay.self, forKey: .overlay))
        case "removeTimelineOverlay":
            self = .removeTimelineOverlay(id: try container.decode(UUID.self, forKey: .id))
        case "updateTimelineOverlayVolume":
            self = .updateTimelineOverlayVolume(
                id: try container.decode(UUID.self, forKey: .id),
                volume: try container.decode(Double.self, forKey: .volume)
            )
        case "moveTimelineOverlay":
            self = .moveTimelineOverlay(
                id: try container.decode(UUID.self, forKey: .id),
                outputStartMs: try container.decode(Int.self, forKey: .startMs)
            )
        case "toggleTimelineOverlayHidden":
            self = .toggleTimelineOverlayHidden(id: try container.decode(UUID.self, forKey: .id))
        case "toggleTimelineOverlayMuted":
            self = .toggleTimelineOverlayMuted(id: try container.decode(UUID.self, forKey: .id))
        case "toggleTimelineOverlayLocked":
            self = .toggleTimelineOverlayLocked(id: try container.decode(UUID.self, forKey: .id))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .op,
                in: container,
                debugDescription: "Unknown TimelinePatch operation '\(op)'"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .deleteWordRange(startWordId, endWordId, reason):
            try container.encode("deleteWordRange", forKey: .op)
            try container.encode(startWordId, forKey: .startWordId)
            try container.encode(endWordId, forKey: .endWordId)
            try container.encodeIfPresent(reason, forKey: .reason)
        case let .restoreWordRange(startWordId, endWordId):
            try container.encode("restoreWordRange", forKey: .op)
            try container.encode(startWordId, forKey: .startWordId)
            try container.encode(endWordId, forKey: .endWordId)
        case let .cutTimeRange(startMs, endMs, reason):
            try container.encode("cutTimeRange", forKey: .op)
            try container.encode(startMs, forKey: .startMs)
            try container.encode(endMs, forKey: .endMs)
            try container.encodeIfPresent(reason, forKey: .reason)
        case let .trimToTimeRange(startMs, endMs, reason):
            try container.encode("trimToTimeRange", forKey: .op)
            try container.encode(startMs, forKey: .startMs)
            try container.encode(endMs, forKey: .endMs)
            try container.encodeIfPresent(reason, forKey: .reason)
        case let .restoreTimeRange(startMs, endMs):
            try container.encode("restoreTimeRange", forKey: .op)
            try container.encode(startMs, forKey: .startMs)
            try container.encode(endMs, forKey: .endMs)
        case let .addZoom(startWordId, endWordId, scale, easing):
            try container.encode("addZoom", forKey: .op)
            try container.encode(startWordId, forKey: .startWordId)
            try container.encode(endWordId, forKey: .endWordId)
            try container.encode(scale, forKey: .scale)
            try container.encodeIfPresent(easing, forKey: .easing)
        case let .addTimeZoom(startMs, endMs, scale, easing):
            try container.encode("addTimeZoom", forKey: .op)
            try container.encode(startMs, forKey: .startMs)
            try container.encode(endMs, forKey: .endMs)
            try container.encode(scale, forKey: .scale)
            try container.encodeIfPresent(easing, forKey: .easing)
        case let .removeZoom(id):
            try container.encode("removeZoom", forKey: .op)
            try container.encode(id, forKey: .id)
        case let .addCallout(atWordId, durationWords, text, style):
            try container.encode("addCallout", forKey: .op)
            try container.encode(atWordId, forKey: .atWordId)
            try container.encode(durationWords, forKey: .durationWords)
            try container.encode(text, forKey: .text)
            try container.encodeIfPresent(style, forKey: .style)
        case let .addTimeCallout(startMs, endMs, text, style):
            try container.encode("addTimeCallout", forKey: .op)
            try container.encode(startMs, forKey: .startMs)
            try container.encode(endMs, forKey: .endMs)
            try container.encode(text, forKey: .text)
            try container.encodeIfPresent(style, forKey: .style)
        case let .removeCallout(id):
            try container.encode("removeCallout", forKey: .op)
            try container.encode(id, forKey: .id)
        case let .setStylePreset(preset):
            try container.encode("setStylePreset", forKey: .op)
            try container.encode(preset, forKey: .preset)
        case let .setAspectRatio(aspectRatio):
            try container.encode("setAspectRatio", forKey: .op)
            try container.encode(aspectRatio, forKey: .aspectRatio)
        case let .setCaptionsEnabled(enabled):
            try container.encode("setCaptionsEnabled", forKey: .op)
            try container.encode(enabled, forKey: .enabled)
        case let .applyMagicCleanup(tightness, removeFillers, removeBadTakes):
            try container.encode("applyMagicCleanup", forKey: .op)
            try container.encode(tightness, forKey: .tightness)
            try container.encode(removeFillers, forKey: .removeFillers)
            try container.encode(removeBadTakes, forKey: .removeBadTakes)
        case let .addMediaAsset(asset):
            try container.encode("addMediaAsset", forKey: .op)
            try container.encode(asset, forKey: .asset)
        case let .removeMediaAsset(id):
            try container.encode("removeMediaAsset", forKey: .op)
            try container.encode(id, forKey: .id)
        case let .addTimelineOverlay(overlay):
            try container.encode("addTimelineOverlay", forKey: .op)
            try container.encode(overlay, forKey: .overlay)
        case let .removeTimelineOverlay(id):
            try container.encode("removeTimelineOverlay", forKey: .op)
            try container.encode(id, forKey: .id)
        case let .updateTimelineOverlayVolume(id, volume):
            try container.encode("updateTimelineOverlayVolume", forKey: .op)
            try container.encode(id, forKey: .id)
            try container.encode(volume, forKey: .volume)
        case let .moveTimelineOverlay(id, outputStartMs):
            try container.encode("moveTimelineOverlay", forKey: .op)
            try container.encode(id, forKey: .id)
            try container.encode(outputStartMs, forKey: .startMs)
        case let .toggleTimelineOverlayHidden(id):
            try container.encode("toggleTimelineOverlayHidden", forKey: .op)
            try container.encode(id, forKey: .id)
        case let .toggleTimelineOverlayMuted(id):
            try container.encode("toggleTimelineOverlayMuted", forKey: .op)
            try container.encode(id, forKey: .id)
        case let .toggleTimelineOverlayLocked(id):
            try container.encode("toggleTimelineOverlayLocked", forKey: .op)
            try container.encode(id, forKey: .id)
        }
    }
}

// MARK: - Guardrails & Validator

public struct PatchValidationResult: Sendable, Equatable {
    public let sanitizedPatch: TimelinePatch
    public let warnings: [String]
    public let rejectedCount: Int

    public init(sanitizedPatch: TimelinePatch, warnings: [String], rejectedCount: Int) {
        self.sanitizedPatch = sanitizedPatch
        self.warnings = warnings
        self.rejectedCount = rejectedCount
    }
}

public enum PatchValidator {
    public static let minZoomScale = 1.05
    public static let maxZoomScale = 1.35

    /// Validates and sanitizes an incoming patch against the current project transcript.
    /// Rejects hallucinated word IDs and clamps visual effects to tasteful studio bounds.
    public static func validate(_ patch: TimelinePatch, against project: CallcutProject) -> PatchValidationResult {
        var indexById: [String: Int] = [:]
        for (idx, word) in project.words.enumerated() {
            indexById[word.id] = idx
        }

        var sanitizedOps: [PatchOperation] = []
        var warnings: [String] = []
        var rejected = 0

        let maxMs = max(1, project.media.durationMs)
        func clampedTimeSpan(_ startMs: Int, _ endMs: Int) -> (Int, Int)? {
            let lo = max(0, min(maxMs, min(startMs, endMs)))
            let hi = max(0, min(maxMs, max(startMs, endMs)))
            guard hi > lo else { return nil }
            return (lo, hi)
        }

        for op in patch.operations {
            switch op {
            case let .deleteWordRange(startId, endId, reason):
                guard let s = indexById[startId], let e = indexById[endId] else {
                    rejected += 1
                    warnings.append("Ignored deleteWordRange(\(startId)..\(endId)): unknown word ID.")
                    continue
                }
                let lo = min(s, e)
                let hi = max(s, e)
                sanitizedOps.append(.deleteWordRange(
                    startWordId: project.words[lo].id,
                    endWordId: project.words[hi].id,
                    reason: reason
                ))

            case let .restoreWordRange(startId, endId):
                guard let s = indexById[startId], let e = indexById[endId] else {
                    rejected += 1
                    warnings.append("Ignored restoreWordRange(\(startId)..\(endId)): unknown word ID.")
                    continue
                }
                let lo = min(s, e)
                let hi = max(s, e)
                sanitizedOps.append(.restoreWordRange(
                    startWordId: project.words[lo].id,
                    endWordId: project.words[hi].id
                ))

            case let .cutTimeRange(startMs, endMs, reason):
                guard let (lo, hi) = clampedTimeSpan(startMs, endMs) else {
                    rejected += 1
                    warnings.append("Ignored cutTimeRange(\(startMs)..\(endMs)): empty or out-of-bounds range.")
                    continue
                }
                sanitizedOps.append(.cutTimeRange(startMs: lo, endMs: hi, reason: reason))

            case let .trimToTimeRange(startMs, endMs, reason):
                guard let (lo, hi) = clampedTimeSpan(startMs, endMs) else {
                    rejected += 1
                    warnings.append("Ignored trimToTimeRange(\(startMs)..\(endMs)): empty or out-of-bounds range.")
                    continue
                }
                sanitizedOps.append(.trimToTimeRange(startMs: lo, endMs: hi, reason: reason))

            case let .restoreTimeRange(startMs, endMs):
                guard let (lo, hi) = clampedTimeSpan(startMs, endMs) else {
                    rejected += 1
                    warnings.append("Ignored restoreTimeRange(\(startMs)..\(endMs)): empty or out-of-bounds range.")
                    continue
                }
                sanitizedOps.append(.restoreTimeRange(startMs: lo, endMs: hi))

            case let .addZoom(startId, endId, scale, easing):
                guard let s = indexById[startId], let e = indexById[endId] else {
                    rejected += 1
                    warnings.append("Ignored addZoom(\(startId)..\(endId)): unknown word ID.")
                    continue
                }
                let lo = min(s, e)
                let hi = max(s, e)
                let clamped = min(maxZoomScale, max(minZoomScale, scale))
                if clamped != scale {
                    warnings.append("Clamped zoom scale \(scale) to tasteful bound \(clamped).")
                }
                sanitizedOps.append(.addZoom(
                    startWordId: project.words[lo].id,
                    endWordId: project.words[hi].id,
                    scale: clamped,
                    easing: easing ?? .springSmooth
                ))

            case let .addTimeZoom(startMs, endMs, scale, easing):
                guard let (lo, hi) = clampedTimeSpan(startMs, endMs) else {
                    rejected += 1
                    warnings.append("Ignored addTimeZoom(\(startMs)..\(endMs)): empty or out-of-bounds range.")
                    continue
                }
                let clamped = min(maxZoomScale, max(minZoomScale, scale))
                if clamped != scale {
                    warnings.append("Clamped zoom scale \(scale) to tasteful bound \(clamped).")
                }
                sanitizedOps.append(.addTimeZoom(
                    startMs: lo,
                    endMs: hi,
                    scale: clamped,
                    easing: easing ?? .springSmooth
                ))

            case let .addCallout(atWordId, durationWords, text, style):
                guard indexById[atWordId] != nil else {
                    rejected += 1
                    warnings.append("Ignored addCallout(\(atWordId)): unknown word ID.")
                    continue
                }
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    rejected += 1
                    warnings.append("Ignored addCallout: empty callout text.")
                    continue
                }
                let clampedDuration = min(20, max(1, durationWords))
                let clampedText = String(trimmed.prefix(48))
                sanitizedOps.append(.addCallout(
                    atWordId: atWordId,
                    durationWords: clampedDuration,
                    text: clampedText,
                    style: style ?? .statBadge
                ))

            case let .addTimeCallout(startMs, endMs, text, style):
                guard let (lo, hi) = clampedTimeSpan(startMs, endMs) else {
                    rejected += 1
                    warnings.append("Ignored addTimeCallout(\(startMs)..\(endMs)): empty or out-of-bounds range.")
                    continue
                }
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    rejected += 1
                    warnings.append("Ignored addTimeCallout: empty callout text.")
                    continue
                }
                let clampedText = String(trimmed.prefix(48))
                sanitizedOps.append(.addTimeCallout(
                    startMs: lo,
                    endMs: hi,
                    text: clampedText,
                    style: style ?? .statBadge
                ))

            case .removeZoom, .removeCallout, .setStylePreset, .setAspectRatio, .setCaptionsEnabled, .applyMagicCleanup,
                 .addMediaAsset, .removeMediaAsset, .addTimelineOverlay, .removeTimelineOverlay, .updateTimelineOverlayVolume,
                 .moveTimelineOverlay, .toggleTimelineOverlayHidden, .toggleTimelineOverlayMuted, .toggleTimelineOverlayLocked:
                sanitizedOps.append(op)
            }
        }

        let summary = patch.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPatch = TimelinePatch(
            summary: summary.isEmpty ? "Applied \(sanitizedOps.count) edit(s)" : summary,
            operations: sanitizedOps
        )
        return PatchValidationResult(
            sanitizedPatch: cleanPatch,
            warnings: warnings,
            rejectedCount: rejected
        )
    }
}
