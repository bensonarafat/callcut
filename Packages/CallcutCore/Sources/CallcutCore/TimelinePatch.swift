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
    case addZoom(startWordId: String, endWordId: String, scale: Double, easing: ZoomEasing? = nil)
    case removeZoom(id: UUID)
    case addCallout(atWordId: String, durationWords: Int, text: String, style: CalloutStyle? = nil)
    case removeCallout(id: UUID)
    case setStylePreset(preset: StylePreset)
    case setAspectRatio(aspectRatio: AspectRatio)
    case setCaptionsEnabled(enabled: Bool)
    case applyMagicCleanup(tightness: CleanupTightness, removeFillers: Bool, removeBadTakes: Bool)

    private enum CodingKeys: String, CodingKey {
        case op
        case startWordId
        case endWordId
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
        case "addZoom":
            self = .addZoom(
                startWordId: try container.decode(String.self, forKey: .startWordId),
                endWordId: try container.decode(String.self, forKey: .endWordId),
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
        case let .addZoom(startWordId, endWordId, scale, easing):
            try container.encode("addZoom", forKey: .op)
            try container.encode(startWordId, forKey: .startWordId)
            try container.encode(endWordId, forKey: .endWordId)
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

            case .removeZoom, .removeCallout, .setStylePreset, .setAspectRatio, .setCaptionsEnabled, .applyMagicCleanup:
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
