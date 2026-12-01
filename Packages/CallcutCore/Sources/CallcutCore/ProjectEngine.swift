import Foundation

// MARK: - Pure Reducer

public enum ProjectReducer {
    /// Applies a `TimelinePatch` cleanly to a `CallcutProject`, returning the next state and validation metadata.
    public static func apply(
        patch: TimelinePatch,
        to project: CallcutProject
    ) -> (project: CallcutProject, validation: PatchValidationResult) {
        let validation = PatchValidator.validate(patch, against: project)
        var next = project

        let indexById = Dictionary(uniqueKeysWithValues: next.words.enumerated().map { ($1.id, $0) })

        for op in validation.sanitizedPatch.operations {
            switch op {
            case let .deleteWordRange(startWordId, endWordId, _):
                guard let s = indexById[startWordId], let e = indexById[endWordId] else { continue }
                for word in next.words[min(s, e)...max(s, e)] {
                    next.deletedWordIds.insert(word.id)
                }

            case let .restoreWordRange(startWordId, endWordId):
                guard let s = indexById[startWordId], let e = indexById[endWordId] else { continue }
                for word in next.words[min(s, e)...max(s, e)] {
                    next.deletedWordIds.remove(word.id)
                }

            case let .addZoom(startWordId, endWordId, scale, easing):
                guard let s = indexById[startWordId], let e = indexById[endWordId] else { continue }
                let lo = min(s, e)
                let hi = max(s, e)
                // Remove existing zooms overlapping this word index span to keep camera motion clean.
                next.zooms.removeAll { existing in
                    guard let es = indexById[existing.startWordId], let ee = indexById[existing.endWordId] else {
                        return false
                    }
                    return lo <= max(es, ee) && min(es, ee) <= hi
                }
                next.zooms.append(ZoomEffect(
                    startWordId: next.words[lo].id,
                    endWordId: next.words[hi].id,
                    scale: scale,
                    easing: easing ?? .springSmooth
                ))

            case let .removeZoom(id):
                next.zooms.removeAll { $0.id == id }

            case let .addCallout(atWordId, durationWords, text, style):
                next.callouts.removeAll { $0.atWordId == atWordId }
                next.callouts.append(CalloutOverlay(
                    atWordId: atWordId,
                    durationWords: durationWords,
                    text: text,
                    style: style ?? .statBadge
                ))

            case let .removeCallout(id):
                next.callouts.removeAll { $0.id == id }

            case let .setStylePreset(preset):
                next.stylePreset = preset

            case let .setAspectRatio(aspectRatio):
                next.aspectRatio = aspectRatio

            case let .setCaptionsEnabled(enabled):
                next.captionsEnabled = enabled

            case let .applyMagicCleanup(tightness, removeFillers, removeBadTakes):
                next.cleanupTightness = tightness
                for word in next.words {
                    if (removeFillers && word.isFiller) || (removeBadTakes && word.isBadTake) {
                        next.deletedWordIds.insert(word.id)
                    }
                }
            }
        }

        next.updatedAt = Date()
        return (next, validation)
    }
}

// MARK: - Undo/Redo History Engine

public struct TimelineSnapshot: Sendable, Equatable {
    public let project: CallcutProject
    public let summary: String

    public init(project: CallcutProject, summary: String) {
        self.project = project
        self.summary = summary
    }
}

/// Deterministic, value-typed Undo/Redo timeline manager shared across macOS and iOS.
public struct TimelineHistory: Sendable, Equatable {
    private var undoStack: [TimelineSnapshot] = []
    private var redoStack: [TimelineSnapshot] = []
    public private(set) var current: CallcutProject
    public private(set) var lastActionSummary: String = "Loaded project"
    public let maxHistoryDepth: Int

    public init(initialProject: CallcutProject, maxHistoryDepth: Int = 60) {
        self.current = initialProject
        self.maxHistoryDepth = max(1, maxHistoryDepth)
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }
    public var undoCount: Int { undoStack.count }
    public var redoCount: Int { redoStack.count }

    @discardableResult
    public mutating func apply(_ patch: TimelinePatch) -> PatchValidationResult {
        let (next, validation) = ProjectReducer.apply(patch: patch, to: current)
        guard next != current else {
            return validation
        }
        undoStack.append(TimelineSnapshot(project: current, summary: lastActionSummary))
        if undoStack.count > maxHistoryDepth {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
        current = next
        lastActionSummary = validation.sanitizedPatch.summary
        return validation
    }

    @discardableResult
    public mutating func undo() -> Bool {
        guard let previous = undoStack.popLast() else { return false }
        redoStack.append(TimelineSnapshot(project: current, summary: lastActionSummary))
        current = previous.project
        lastActionSummary = "Undid: \(redoStack.last?.summary ?? "edit")"
        return true
    }

    @discardableResult
    public mutating func redo() -> Bool {
        guard let restored = redoStack.popLast() else { return false }
        undoStack.append(TimelineSnapshot(project: current, summary: lastActionSummary))
        current = restored.project
        lastActionSummary = restored.summary
        return true
    }

    public mutating func replaceProject(_ project: CallcutProject, summary: String = "Loaded project") {
        undoStack.removeAll()
        redoStack.removeAll()
        current = project
        lastActionSummary = summary
    }
}
