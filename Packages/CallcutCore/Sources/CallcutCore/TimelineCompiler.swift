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
    /// Output duration of the primary video clip (after cuts).
    public let primaryOutputDurationMs: Int
    /// Total output duration including any appended secondary video clips.
    public let totalOutputDurationMs: Int

    public init(
        segments: [CompiledSegment],
        zooms: [CompiledZoom],
        callouts: [CompiledCallout],
        captions: [CompiledCaptionCue],
        wordOutputRanges: [String: TimeRangeMs],
        totalSourceDurationMs: Int,
        primaryOutputDurationMs: Int? = nil,
        totalOutputDurationMs: Int
    ) {
        self.segments = segments
        self.zooms = zooms
        self.callouts = callouts
        self.captions = captions
        self.wordOutputRanges = wordOutputRanges
        self.totalSourceDurationMs = totalSourceDurationMs
        self.primaryOutputDurationMs = primaryOutputDurationMs ?? totalOutputDurationMs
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

    /// Maps an output timeline selection range (`startMs..<endMs`) back to its bounding source media range.
    public func sourceRange(forOutputRange outputRange: TimeRangeMs) -> TimeRangeMs? {
        guard outputRange.durationMs > 0 else { return nil }
        var minSource: Int?
        var maxSource: Int?
        for segment in segments {
            let overlapStart = max(outputRange.startMs, segment.outputRangeMs.startMs)
            let overlapEnd = min(outputRange.endMs, segment.outputRangeMs.endMs)
            guard overlapEnd > overlapStart else { continue }
            let sStart = segment.sourceRangeMs.startMs + (overlapStart - segment.outputRangeMs.startMs)
            let sEnd = segment.sourceRangeMs.startMs + (overlapEnd - segment.outputRangeMs.startMs)
            minSource = minSource.map { min($0, sStart) } ?? sStart
            maxSource = maxSource.map { max($0, sEnd) } ?? sEnd
        }
        guard let lo = minSource, let hi = maxSource, hi > lo else { return nil }
        return TimeRangeMs(startMs: lo, endMs: hi)
    }

    /// Returns all kept transcript words whose output ranges overlap the selected output timeframe.
    public func words(inOutputRange outputRange: TimeRangeMs, from project: CallcutProject) -> [TranscriptWord] {
        project.words.filter { word in
            guard let out = wordOutputRanges[word.id] else { return false }
            return out.overlaps(outputRange)
        }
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

        // If no transcript words exist yet, compile directly from source media minus deletedTimeRanges.
        if project.words.isEmpty {
            let fullRange = TimeRangeMs(startMs: 0, endMs: mediaDuration)
            var keptSourceRanges: [TimeRangeMs] = mediaDuration > 0 ? [fullRange] : []
            for cut in ProjectReducer.mergeRanges(project.deletedTimeRanges) {
                keptSourceRanges = ProjectReducer.subtractRange(cut, from: keptSourceRanges)
            }
            keptSourceRanges = keptSourceRanges.filter { $0.durationMs >= 60 }

            var segments: [CompiledSegment] = []
            var cursorMs = 0
            for (segIdx, src) in keptSourceRanges.enumerated() {
                let out = TimeRangeMs(startMs: cursorMs, endMs: cursorMs + src.durationMs)
                segments.append(CompiledSegment(
                    id: segIdx,
                    sourceRangeMs: src,
                    outputRangeMs: out,
                    wordIds: []
                ))
                cursorMs = out.endMs
            }

            let compiledZooms = mapTimeZooms(project.timeZooms, onto: segments)
            let compiledCallouts = mapTimeCallouts(project.timeCallouts, onto: segments, totalOutputMs: cursorMs)

            let overlayEndMs = (project.appendedVideos + project.imageOverlays + project.audioOverlays)
                .map { $0.outputRangeMs.endMs }
                .max() ?? 0
            let totalOutMs = max(cursorMs, overlayEndMs)

            return CompiledTimeline(
                segments: segments,
                zooms: compiledZooms,
                callouts: compiledCallouts,
                captions: [],
                wordOutputRanges: [:],
                totalSourceDurationMs: max(mediaDuration, totalOutMs),
                primaryOutputDurationMs: cursorMs,
                totalOutputDurationMs: totalOutMs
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

        // Step 2: Subtract any explicit deletedTimeRanges and lay segments sequentially onto output timeline.
        let normalizedTimeCuts = ProjectReducer.mergeRanges(project.deletedTimeRanges)
        var segments: [CompiledSegment] = []
        var wordOutputRanges: [String: TimeRangeMs] = [:]
        let wordsById = Dictionary(uniqueKeysWithValues: project.words.map { ($0.id, $0) })

        var cursorMs = 0
        for group in groups {
            var pieces = [TimeRangeMs(startMs: group.startMs, endMs: group.endMs)]
            for cut in normalizedTimeCuts {
                pieces = ProjectReducer.subtractRange(cut, from: pieces)
            }
            for sourceRange in pieces where sourceRange.durationMs >= 40 {
                let survivingWordIds = group.wordIds.filter { wId in
                    guard let w = wordsById[wId] else { return false }
                    let mid = (w.startMs + w.endMs) / 2
                    return sourceRange.contains(mid)
                }
                let outputRange = TimeRangeMs(startMs: cursorMs, endMs: cursorMs + sourceRange.durationMs)
                segments.append(CompiledSegment(
                    id: segments.count,
                    sourceRangeMs: sourceRange,
                    outputRangeMs: outputRange,
                    wordIds: survivingWordIds
                ))

                for wId in survivingWordIds {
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
        }

        // Step 3: Compile word-anchored & time-anchored zooms onto output timeline.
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
        compiledZooms.append(contentsOf: mapTimeZooms(project.timeZooms, onto: segments))
        compiledZooms.sort { $0.outputRangeMs.startMs < $1.outputRangeMs.startMs }

        // Step 4: Compile word-anchored & time-anchored callout overlays onto output timeline.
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
        compiledCallouts.append(contentsOf: mapTimeCallouts(project.timeCallouts, onto: segments, totalOutputMs: cursorMs))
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

        let overlayEndMs = (project.appendedVideos + project.imageOverlays + project.audioOverlays)
            .map { $0.outputRangeMs.endMs }
            .max() ?? 0
        let totalOutMs = max(cursorMs, overlayEndMs)

        return CompiledTimeline(
            segments: segments,
            zooms: compiledZooms,
            callouts: compiledCallouts,
            captions: compiledCaptions,
            wordOutputRanges: wordOutputRanges,
            totalSourceDurationMs: max(mediaDuration, totalOutMs),
            primaryOutputDurationMs: cursorMs,
            totalOutputDurationMs: totalOutMs
        )
    }

    private static func mapSourceRange(_ sourceRange: TimeRangeMs, onto segments: [CompiledSegment]) -> TimeRangeMs? {
        var minOut: Int?
        var maxOut: Int?
        for seg in segments {
            let overlapStart = max(sourceRange.startMs, seg.sourceRangeMs.startMs)
            let overlapEnd = min(sourceRange.endMs, seg.sourceRangeMs.endMs)
            guard overlapEnd > overlapStart else { continue }
            let outStart = seg.outputRangeMs.startMs + (overlapStart - seg.sourceRangeMs.startMs)
            let outEnd = seg.outputRangeMs.startMs + (overlapEnd - seg.sourceRangeMs.startMs)
            minOut = minOut.map { min($0, outStart) } ?? outStart
            maxOut = maxOut.map { max($0, outEnd) } ?? outEnd
        }
        guard let lo = minOut, let hi = maxOut, hi > lo else { return nil }
        return TimeRangeMs(startMs: lo, endMs: hi)
    }

    private static func mapTimeZooms(_ timeZooms: [TimeZoomEffect], onto segments: [CompiledSegment]) -> [CompiledZoom] {
        timeZooms.compactMap { zoom in
            guard let outRange = mapSourceRange(zoom.sourceRangeMs, onto: segments) else { return nil }
            return CompiledZoom(
                id: zoom.id,
                outputRangeMs: outRange,
                scale: zoom.scale,
                easing: zoom.easing
            )
        }.sorted { $0.outputRangeMs.startMs < $1.outputRangeMs.startMs }
    }

    private static func mapTimeCallouts(
        _ timeCallouts: [TimeCalloutOverlay],
        onto segments: [CompiledSegment],
        totalOutputMs: Int
    ) -> [CompiledCallout] {
        timeCallouts.compactMap { callout in
            guard let outRange = mapSourceRange(callout.sourceRangeMs, onto: segments) else { return nil }
            let endMs = min(totalOutputMs, max(outRange.endMs, outRange.startMs + 800))
            return CompiledCallout(
                id: callout.id,
                outputRangeMs: TimeRangeMs(startMs: outRange.startMs, endMs: endMs),
                text: callout.text,
                style: callout.style
            )
        }.sorted { $0.outputRangeMs.startMs < $1.outputRangeMs.startMs }
    }
}
