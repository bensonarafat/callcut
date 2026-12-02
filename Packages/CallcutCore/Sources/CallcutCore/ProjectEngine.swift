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

            case let .cutTimeRange(startMs, endMs, _):
                let cut = TimeRangeMs(startMs: startMs, endMs: endMs)
                next.deletedTimeRanges = mergeRanges(next.deletedTimeRanges + [cut])
                for word in next.words {
                    let mid = (word.startMs + word.endMs) / 2
                    if cut.contains(mid) {
                        next.deletedWordIds.insert(word.id)
                    }
                }

            case let .trimToTimeRange(startMs, endMs, _):
                let mediaEnd = max(endMs, next.media.durationMs)
                var cuts = next.deletedTimeRanges
                if startMs > 0 {
                    cuts.append(TimeRangeMs(startMs: 0, endMs: startMs))
                }
                if endMs < mediaEnd {
                    cuts.append(TimeRangeMs(startMs: endMs, endMs: mediaEnd))
                }
                next.deletedTimeRanges = mergeRanges(cuts)
                for word in next.words {
                    let mid = (word.startMs + word.endMs) / 2
                    if mid < startMs || mid > endMs {
                        next.deletedWordIds.insert(word.id)
                    }
                }

            case let .restoreTimeRange(startMs, endMs):
                let restore = TimeRangeMs(startMs: startMs, endMs: endMs)
                next.deletedTimeRanges = subtractRange(restore, from: next.deletedTimeRanges)
                for word in next.words {
                    let mid = (word.startMs + word.endMs) / 2
                    if restore.contains(mid) {
                        next.deletedWordIds.remove(word.id)
                    }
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

            case let .addTimeZoom(startMs, endMs, scale, easing):
                let span = TimeRangeMs(startMs: startMs, endMs: endMs)
                next.timeZooms.removeAll { $0.sourceRangeMs.overlaps(span) }
                next.timeZooms.append(TimeZoomEffect(
                    sourceRangeMs: span,
                    scale: scale,
                    easing: easing ?? .springSmooth
                ))

            case let .removeZoom(id):
                next.zooms.removeAll { $0.id == id }
                next.timeZooms.removeAll { $0.id == id }

            case let .addCallout(atWordId, durationWords, text, style):
                next.callouts.removeAll { $0.atWordId == atWordId }
                next.callouts.append(CalloutOverlay(
                    atWordId: atWordId,
                    durationWords: durationWords,
                    text: text,
                    style: style ?? .statBadge
                ))

            case let .addTimeCallout(startMs, endMs, text, style):
                let span = TimeRangeMs(startMs: startMs, endMs: endMs)
                next.timeCallouts.removeAll { $0.sourceRangeMs.overlaps(span) }
                next.timeCallouts.append(TimeCalloutOverlay(
                    sourceRangeMs: span,
                    text: text,
                    style: style ?? .statBadge
                ))

            case let .removeCallout(id):
                next.callouts.removeAll { $0.id == id }
                next.timeCallouts.removeAll { $0.id == id }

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

            case let .addMediaAsset(asset):
                if !next.mediaAssets.contains(where: { $0.localPath == asset.localPath }) {
                    next.mediaAssets.append(asset)
                }

            case let .removeMediaAsset(id):
                next.mediaAssets.removeAll { $0.id == id }
                next.appendedVideos.removeAll { $0.assetId == id }
                next.imageOverlays.removeAll { $0.assetId == id }
                next.audioOverlays.removeAll { $0.assetId == id }

            case let .addTimelineOverlay(overlay):
                switch overlay.kind {
                case .video:
                    next.appendedVideos.append(overlay)
                case .image:
                    next.imageOverlays.append(overlay)
                    next.imageOverlays.sort { $0.outputStartMs < $1.outputStartMs }
                case .audio:
                    next.audioOverlays.append(overlay)
                    next.audioOverlays.sort { $0.outputStartMs < $1.outputStartMs }
                case .document:
                    break
                }

            case let .removeTimelineOverlay(id):
                next.appendedVideos.removeAll { $0.id == id }
                next.imageOverlays.removeAll { $0.id == id }
                next.audioOverlays.removeAll { $0.id == id }

            case let .updateTimelineOverlayVolume(id, volume):
                let clamped = min(1.5, max(0.0, volume))
                if let idx = next.audioOverlays.firstIndex(where: { $0.id == id }) {
                    next.audioOverlays[idx].volume = clamped
                }
                if let idx = next.appendedVideos.firstIndex(where: { $0.id == id }) {
                    next.appendedVideos[idx].volume = clamped
                }

            case let .moveTimelineOverlay(id, outputStartMs):
                let start = max(0, outputStartMs)
                if let idx = next.appendedVideos.firstIndex(where: { $0.id == id }) {
                    next.appendedVideos[idx].outputStartMs = start
                } else if let idx = next.imageOverlays.firstIndex(where: { $0.id == id }) {
                    next.imageOverlays[idx].outputStartMs = start
                } else if let idx = next.audioOverlays.firstIndex(where: { $0.id == id }) {
                    next.audioOverlays[idx].outputStartMs = start
                }

            case let .toggleTimelineOverlayHidden(id):
                if let idx = next.appendedVideos.firstIndex(where: { $0.id == id }) {
                    next.appendedVideos[idx].isHidden.toggle()
                } else if let idx = next.imageOverlays.firstIndex(where: { $0.id == id }) {
                    next.imageOverlays[idx].isHidden.toggle()
                } else if let idx = next.audioOverlays.firstIndex(where: { $0.id == id }) {
                    next.audioOverlays[idx].isHidden.toggle()
                }

            case let .toggleTimelineOverlayMuted(id):
                if let idx = next.appendedVideos.firstIndex(where: { $0.id == id }) {
                    next.appendedVideos[idx].isMuted.toggle()
                } else if let idx = next.audioOverlays.firstIndex(where: { $0.id == id }) {
                    next.audioOverlays[idx].isMuted.toggle()
                }

            case let .toggleTimelineOverlayLocked(id):
                if let idx = next.appendedVideos.firstIndex(where: { $0.id == id }) {
                    next.appendedVideos[idx].isLocked.toggle()
                } else if let idx = next.imageOverlays.firstIndex(where: { $0.id == id }) {
                    next.imageOverlays[idx].isLocked.toggle()
                } else if let idx = next.audioOverlays.firstIndex(where: { $0.id == id }) {
                    next.audioOverlays[idx].isLocked.toggle()
                }
            }
        }

        next.updatedAt = Date()
        return (next, validation)
    }

    /// Sorts and merges overlapping or adjacent `TimeRangeMs` intervals.
    public static func mergeRanges(_ ranges: [TimeRangeMs]) -> [TimeRangeMs] {
        let sorted = ranges.filter { $0.durationMs > 0 }.sorted { $0.startMs < $1.startMs }
        var merged: [TimeRangeMs] = []
        for range in sorted {
            if var last = merged.last, range.startMs <= last.endMs {
                last.endMs = max(last.endMs, range.endMs)
                merged[merged.count - 1] = last
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    /// Removes `cut` from `ranges`, splitting any interval that spans across it.
    public static func subtractRange(_ cut: TimeRangeMs, from ranges: [TimeRangeMs]) -> [TimeRangeMs] {
        guard cut.durationMs > 0 else { return ranges }
        var result: [TimeRangeMs] = []
        for range in ranges {
            if !range.overlaps(cut) {
                result.append(range)
                continue
            }
            if range.startMs < cut.startMs {
                result.append(TimeRangeMs(startMs: range.startMs, endMs: cut.startMs))
            }
            if range.endMs > cut.endMs {
                result.append(TimeRangeMs(startMs: cut.endMs, endMs: range.endMs))
            }
        }
        return result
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

    /// Commits a hand-built project state as a single undoable step (used for structural edits
    /// like removing or promoting the main track that are not expressible as a TimelinePatch).
    public mutating func commit(_ project: CallcutProject, summary: String) {
        guard project != current else { return }
        undoStack.append(TimelineSnapshot(project: current, summary: lastActionSummary))
        if undoStack.count > maxHistoryDepth {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
        current = project
        lastActionSummary = summary
    }
}
