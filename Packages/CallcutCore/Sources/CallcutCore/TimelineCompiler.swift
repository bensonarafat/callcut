import Foundation

// MARK: - Compiled Output Timeline

public struct CompiledSegment: Sendable, Equatable, Identifiable {
    public let id: Int
    public let sourceRangeMs: TimeRangeMs
    public let outputRangeMs: TimeRangeMs
    public let wordIds: [String]

    public init(id: Int, sourceRangeMs: TimeRangeMs, outputRangeMs: TimeRangeMs, wordIds: [String]) {
        self.id = id
        self.sourceRangeMs = sourceRangeMs
        self.outputRangeMs = outputRangeMs
        self.wordIds = wordIds
    }
}

public struct CompiledZoom: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let outputRangeMs: TimeRangeMs
    public let scale: Double
    public let easing: ZoomEasing

    public init(id: UUID, outputRangeMs: TimeRangeMs, scale: Double, easing: ZoomEasing) {
        self.id = id
        self.outputRangeMs = outputRangeMs
        self.scale = scale
        self.easing = easing
    }
}

public struct CompiledCallout: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let outputRangeMs: TimeRangeMs
    public let text: String
    public let style: CalloutStyle

    public init(id: UUID, outputRangeMs: TimeRangeMs, text: String, style: CalloutStyle) {
        self.id = id
        self.outputRangeMs = outputRangeMs
        self.text = text
        self.style = style
    }
}

public struct CompiledCaptionWord: Sendable, Equatable, Identifiable {
    public let id: String
    public let text: String
    public let outputRangeMs: TimeRangeMs

    public init(id: String, text: String, outputRangeMs: TimeRangeMs) {
        self.id = id
        self.text = text
        self.outputRangeMs = outputRangeMs
    }
}

public struct CompiledCaptionCue: Sendable, Equatable, Identifiable {
    public let id: String
    public let outputRangeMs: TimeRangeMs
    public let words: [CompiledCaptionWord]

    public init(id: String, outputRangeMs: TimeRangeMs, words: [CompiledCaptionWord]) {
        self.id = id
        self.outputRangeMs = outputRangeMs
        self.words = words
    }

    public var fullText: String {
        words.map(\.text).joined(separator: " ")
    }
}

public struct CompiledTimeline: Sendable, Equatable {
    public let segments: [CompiledSegment]
    public let zooms: [CompiledZoom]
    public let callouts: [CompiledCallout]
    public let captions: [CompiledCaptionCue]
    public let wordOutputRanges: [String: TimeRangeMs]
    public let totalSourceDurationMs: Int
    public let totalOutputDurationMs: Int

    public init(
        segments: [CompiledSegment],
        zooms: [CompiledZoom],
        callouts: [CompiledCallout],
        captions: [CompiledCaptionCue],
        wordOutputRanges: [String: TimeRangeMs],
        totalSourceDurationMs: Int,
        totalOutputDurationMs: Int
    ) {
        self.segments = segments
        self.zooms = zooms
        self.callouts = callouts
        self.captions = captions
        self.wordOutputRanges = wordOutputRanges
        self.totalSourceDurationMs = totalSourceDurationMs
        self.totalOutputDurationMs = totalOutputDurationMs
    }

    public var timeSavedMs: Int {
        max(0, totalSourceDurationMs - totalOutputDurationMs)
    }

    /// Maps an output playback position (ms) back to the original source media timestamp (ms).
    public func sourceTimeMs(forOutputTimeMs outputMs: Int) -> Int? {
        for segment in segments {
            if segment.outputRangeMs.contains(outputMs) {
                let offset = outputMs - segment.outputRangeMs.startMs
                return min(segment.sourceRangeMs.endMs, segment.sourceRangeMs.startMs + offset)
            }
        }
        return nil
    }

    /// Maps a source media timestamp (ms) onto the compiled output timeline, if kept.
    public func outputTimeMs(forSourceTimeMs sourceMs: Int) -> Int? {
        for segment in segments {
            if segment.sourceRangeMs.contains(sourceMs) {
                let offset = sourceMs - segment.sourceRangeMs.startMs
                return min(segment.outputRangeMs.endMs, segment.outputRangeMs.startMs + offset)
            }
        }
        return nil
    }

    /// Finds the active or nearest word ID at an output timeline position.
    public func activeWordId(atOutputTimeMs outputMs: Int) -> String? {
        var bestId: String?
        var bestDistance = Int.max
        for (wordId, range) in wordOutputRanges {
            if range.contains(outputMs) {
                return wordId
            }
            let dist = min(abs(outputMs - range.startMs), abs(outputMs - range.endMs))
            if dist < bestDistance {
                bestDistance = dist
                bestId = wordId
            }
        }
        return bestId
    }

    /// Evaluates active smooth zoom scale at a given output timestamp.
    public func zoomScale(atOutputTimeMs outputMs: Int) -> Double {
        for zoom in zooms where zoom.outputRangeMs.contains(outputMs) {
            let rampMs = min(220, zoom.outputRangeMs.durationMs / 3)
            guard rampMs > 0 else { return zoom.scale }
            let elapsed = outputMs - zoom.outputRangeMs.startMs
            let remaining = zoom.outputRangeMs.endMs - outputMs
            let t: Double
            if elapsed < rampMs {
                t = ease(Double(elapsed) / Double(rampMs), easing: zoom.easing)
            } else if remaining < rampMs {
                t = ease(Double(remaining) / Double(rampMs), easing: zoom.easing)
            } else {
                t = 1.0
            }
            return 1.0 + (zoom.scale - 1.0) * t
        }
        return 1.0
    }

    public func activeCaptionCue(atOutputTimeMs outputMs: Int) -> CompiledCaptionCue? {
        captions.first { $0.outputRangeMs.contains(outputMs) }
    }

    public func activeCallout(atOutputTimeMs outputMs: Int) -> CompiledCallout? {
        callouts.first { $0.outputRangeMs.contains(outputMs) }
    }

    private func ease(_ x: Double, easing: ZoomEasing) -> Double {
        let clamped = min(1.0, max(0.0, x))
        switch easing {
        case .springSmooth:
            // Smooth cubic ease-out with gentle arrival
            let inv = 1.0 - clamped
            return 1.0 - inv * inv * inv
        case .easeInOut:
            return clamped * clamped * (3.0 - 2.0 * clamped)
        case .snappy:
            let inv = 1.0 - clamped
            return 1.0 - inv * inv * inv * inv
        }
    }
}

// MARK: - Timeline Compiler

public enum TimelineCompiler {
    /// Compiles a `CallcutProject` into contiguous kept source segments and mapped overlays.
    public static func compile(_ project: CallcutProject) -> CompiledTimeline {
        let mediaDuration = project.media.durationMs

        // If no transcript words exist yet, keep the entire raw media intact.
        if project.words.isEmpty {
            let fullRange = TimeRangeMs(startMs: 0, endMs: mediaDuration)
            let segment = CompiledSegment(
                id: 0,
                sourceRangeMs: fullRange,
                outputRangeMs: fullRange,
                wordIds: []
            )
            return CompiledTimeline(
                segments: mediaDuration > 0 ? [segment] : [],
                zooms: [],
                callouts: [],
                captions: [],
                wordOutputRanges: [:],
                totalSourceDurationMs: mediaDuration,
                totalOutputDurationMs: mediaDuration
            )
        }

        let breathPad = project.cleanupTightness.breathPadMs
        let maxGap = project.cleanupTightness.maxSilenceGapMs

        // Step 1: Group consecutive kept words into contiguous source segments.
        struct RawGroup {
            var startMs: Int
            var endMs: Int
            var wordIds: [String]
            var lastWordIndex: Int
        }

        var groups: [RawGroup] = []

        for (idx, word) in project.words.enumerated() {
            guard !project.deletedWordIds.contains(word.id) else { continue }

            // Compute safe breath bounds so padding never bleeds into deleted neighboring words.
            let prevDeletedEnd = (idx > 0 && project.deletedWordIds.contains(project.words[idx - 1].id))
                ? project.words[idx - 1].endMs : 0
            let nextDeletedStart = (idx + 1 < project.words.count && project.deletedWordIds.contains(project.words[idx + 1].id))
                ? project.words[idx + 1].startMs : mediaDuration

            let paddedStart = max(prevDeletedEnd, max(0, word.startMs - breathPad))
            let paddedEnd = min(nextDeletedStart, min(mediaDuration > 0 ? mediaDuration : word.endMs + breathPad, word.endMs + breathPad))

            if var last = groups.last {
                let noDeletedWordsBetween = (idx == last.lastWordIndex + 1)
                let gapMs = word.startMs - project.words[last.lastWordIndex].endMs
                if noDeletedWordsBetween && gapMs <= maxGap {
                    last.endMs = max(last.endMs, paddedEnd)
                    last.wordIds.append(word.id)
                    last.lastWordIndex = idx
                    groups[groups.count - 1] = last
                    continue
                }
            }

            groups.append(RawGroup(
                startMs: paddedStart,
                endMs: max(paddedStart + 1, paddedEnd),
                wordIds: [word.id],
                lastWordIndex: idx
            ))
        }

        // Step 2: Lay segments sequentially onto output timeline & map kept words.
        var segments: [CompiledSegment] = []
        var wordOutputRanges: [String: TimeRangeMs] = [:]
        let wordsById = Dictionary(uniqueKeysWithValues: project.words.map { ($0.id, $0) })

        var cursorMs = 0
        for (segIdx, group) in groups.enumerated() {
            let sourceRange = TimeRangeMs(startMs: group.startMs, endMs: group.endMs)
            let outputRange = TimeRangeMs(startMs: cursorMs, endMs: cursorMs + sourceRange.durationMs)
            segments.append(CompiledSegment(
                id: segIdx,
                sourceRangeMs: sourceRange,
                outputRangeMs: outputRange,
                wordIds: group.wordIds
            ))

            for wId in group.wordIds {
                guard let w = wordsById[wId] else { continue }
                let relStart = max(0, w.startMs - sourceRange.startMs)
                let relEnd = min(sourceRange.durationMs, max(relStart + 1, w.endMs - sourceRange.startMs))
                wordOutputRanges[wId] = TimeRangeMs(
                    startMs: outputRange.startMs + relStart,
                    endMs: outputRange.startMs + relEnd
                )
            }

            cursorMs = outputRange.endMs
        }

        // Step 3: Compile zooms onto output timeline (resolving surviving words in range).
        let indexById = Dictionary(uniqueKeysWithValues: project.words.enumerated().map { ($1.id, $0) })
        var compiledZooms: [CompiledZoom] = []
        for zoom in project.zooms {
            guard let sIdx = indexById[zoom.startWordId], let eIdx = indexById[zoom.endWordId] else { continue }
            let lo = min(sIdx, eIdx)
            let hi = max(sIdx, eIdx)
            let keptRanges = project.words[lo...hi].compactMap { wordOutputRanges[$0.id] }
            guard let first = keptRanges.first, let last = keptRanges.last else { continue }
            compiledZooms.append(CompiledZoom(
                id: zoom.id,
                outputRangeMs: TimeRangeMs(startMs: first.startMs, endMs: last.endMs),
                scale: zoom.scale,
                easing: zoom.easing
            ))
        }
        compiledZooms.sort { $0.outputRangeMs.startMs < $1.outputRangeMs.startMs }

        // Step 4: Compile callout overlays onto output timeline.
        var compiledCallouts: [CompiledCallout] = []
        for callout in project.callouts {
            guard let startIdx = indexById[callout.atWordId] else { continue }
            let endIdx = min(project.words.count - 1, startIdx + max(0, callout.durationWords - 1))
            let keptRanges = project.words[startIdx...endIdx].compactMap { wordOutputRanges[$0.id] }
            guard let first = keptRanges.first, let last = keptRanges.last else { continue }
            let minDurationEnd = max(last.endMs, first.startMs + 1200)
            compiledCallouts.append(CompiledCallout(
                id: callout.id,
                outputRangeMs: TimeRangeMs(startMs: first.startMs, endMs: min(cursorMs, minDurationEnd)),
                text: callout.text,
                style: callout.style
            ))
        }
        compiledCallouts.sort { $0.outputRangeMs.startMs < $1.outputRangeMs.startMs }

        // Step 5: Build tasteful caption cues grouped by preset word count.
        var compiledCaptions: [CompiledCaptionCue] = []
        if project.captionsEnabled {
            let maxWords = project.stylePreset.maxWordsPerCaptionLine
            var buffer: [CompiledCaptionWord] = []

            func flushBuffer() {
                guard let first = buffer.first, let last = buffer.last else { return }
                compiledCaptions.append(CompiledCaptionCue(
                    id: "cue_\(first.id)",
                    outputRangeMs: TimeRangeMs(startMs: first.outputRangeMs.startMs, endMs: last.outputRangeMs.endMs),
                    words: buffer
                ))
                buffer.removeAll(keepingCapacity: true)
            }

            for word in project.words {
                guard let outRange = wordOutputRanges[word.id] else {
                    flushBuffer()
                    continue
                }
                if let prev = buffer.last, outRange.startMs - prev.outputRangeMs.endMs > 450 {
                    flushBuffer()
                }
                buffer.append(CompiledCaptionWord(id: word.id, text: word.text, outputRangeMs: outRange))
                let endsSentence = word.text.hasSuffix(".") || word.text.hasSuffix("?") || word.text.hasSuffix("!")
                if buffer.count >= maxWords || endsSentence {
                    flushBuffer()
                }
            }
            flushBuffer()
        }

        return CompiledTimeline(
            segments: segments,
            zooms: compiledZooms,
            callouts: compiledCallouts,
            captions: compiledCaptions,
            wordOutputRanges: wordOutputRanges,
            totalSourceDurationMs: mediaDuration,
            totalOutputDurationMs: cursorMs
        )
    }
}
