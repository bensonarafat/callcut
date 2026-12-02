import Foundation
import CallcutCore

// MARK: - Context Packing & JSON Patch Extraction

public enum DirectorContextPacker {
    public static let systemPrompt = """
    You are Callcut AI Director, an expert, tasteful video editor for talking-head creators.
    You edit videos non-destructively by returning ONLY a valid JSON TimelinePatch object.
    When a transcript is present and no explicit timeframe is selected, reference ONLY exact word IDs shown in the transcript like "w_0014".
    When a Selected Source Timeframe (startMs..endMs) is provided — or when the clip has no transcript — use exact time-range operations (`cutTimeRange`, `trimToTimeRange`, `restoreTimeRange`, `addTimeZoom`, `addTimeCallout`) using source media milliseconds within the provided media bounds.
    Keep zooms tasteful (scale between 1.08 and 1.25). Keep callouts short (<= 5 words).

    Allowed JSON format:
    {
      "summary": "Short human-readable summary of edits made",
      "operations": [
        { "op": "deleteWordRange", "startWordId": "w_0001", "endWordId": "w_0008", "reason": "bad take" },
        { "op": "restoreWordRange", "startWordId": "w_0001", "endWordId": "w_0008" },
        { "op": "cutTimeRange", "startMs": 4000, "endMs": 9500, "reason": "remove selected timeframe" },
        { "op": "trimToTimeRange", "startMs": 4000, "endMs": 14000, "reason": "keep only selected clip" },
        { "op": "restoreTimeRange", "startMs": 4000, "endMs": 9500 },
        { "op": "addZoom", "startWordId": "w_0012", "endWordId": "w_0018", "scale": 1.15, "easing": "springSmooth" },
        { "op": "addTimeZoom", "startMs": 4000, "endMs": 8500, "scale": 1.18, "easing": "springSmooth" },
        { "op": "addCallout", "atWordId": "w_0015", "durationWords": 4, "text": "$50k MRR", "style": "statBadge" },
        { "op": "addTimeCallout", "startMs": 4000, "endMs": 7500, "text": "$50k MRR", "style": "statBadge" },
        { "op": "setStylePreset", "preset": "editorialClean|founderMinimal|keynote|boldShort" },
        { "op": "setAspectRatio", "aspectRatio": "16:9|9:16|1:1" },
        { "op": "setCaptionsEnabled", "enabled": true },
        { "op": "applyMagicCleanup", "tightness": "relaxed|snappy|tight", "removeFillers": true, "removeBadTakes": true }
      ]
    }
    Return ONLY raw JSON without markdown fences or commentary.
    """

    /// Packs a compact word-indexed transcript + optional selected timeframe tailored to the request mode.
    /// Live voice commands send only a +-30 second window around the playhead for <1s latency.
    public static func buildUserPrompt(for request: DirectorRequest) -> String {
        let words = visibleWords(for: request)
        let anchorId: String? = {
            switch request.mode {
            case .liveVoice(let id): return id
            case .textPrompt(let id): return id
            case .fullVideoPolish: return nil
            }
        }()

        let selectedWordIds: Set<String>
        let selectionContext: String
        if let outSel = request.selectedOutputRangeMs,
           let srcSel = request.compiledTimeline.sourceRange(forOutputRange: outSel) {
            selectedWordIds = Set(request.compiledTimeline.words(inOutputRange: outSel, from: request.project).map(\.id))
            selectionContext = """
            Selected Output Timeframe: \(formatMs(outSel.startMs)) - \(formatMs(outSel.endMs)) (outputMs: \(outSel.startMs)..\(outSel.endMs))
            Selected Source Timeframe: \(srcSel.startMs)..\(srcSel.endMs) ms (use these exact source ms bounds for time-range edits on the selection)
            """
        } else {
            selectedWordIds = []
            let playheadSrc = request.playheadOutputMs.flatMap { request.compiledTimeline.sourceTimeMs(forOutputTimeMs: $0) }
            selectionContext = "Selected Timeframe: none | Playhead Source Ms: \(playheadSrc.map(String.init) ?? "0")"
        }

        let serializedTranscript: String
        if words.isEmpty {
            serializedTranscript = "(No transcript available — use time-range operations with source media ms in 0..\(request.project.media.durationMs))"
        } else {
            serializedTranscript = words.map { word -> String in
                var flags: [String] = []
                if request.project.deletedWordIds.contains(word.id) { flags.append("CUT") }
                if word.isFiller { flags.append("FILLER") }
                if word.isBadTake { flags.append("BAD_TAKE") }
                if word.id == anchorId { flags.append("PLAYHEAD") }
                if selectedWordIds.contains(word.id) { flags.append("SELECTED") }
                let suffix = flags.isEmpty ? "" : "(\(flags.joined(separator: ",")))"
                return "[\(word.id)\(suffix)] \(word.text)"
            }.joined(separator: " ")
        }

        let attachmentBlock: String
        if let attachments = request.attachmentsContext, !attachments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            attachmentBlock = "\nAttached Creator Files / Notes:\n\(attachments)\n"
        } else {
            attachmentBlock = ""
        }

        return """
        Project: \(request.project.name) | Source Duration: \(request.project.media.durationMs) ms | Output Duration: \(request.compiledTimeline.totalOutputDurationMs) ms
        Current Style: \(request.project.stylePreset.rawValue) | Aspect Ratio: \(request.project.aspectRatio.rawValue) | Captions: \(request.project.captionsEnabled)
        Playhead Word ID: \(anchorId ?? "none")
        \(selectionContext)
        \(attachmentBlock)
        Transcript:
        \(serializedTranscript)

        Creator Instruction:
        \(request.instruction)
        """
    }

    private static func formatMs(_ ms: Int) -> String {
        let clamped = max(0, ms)
        let totalSec = clamped / 1000
        let tenths = (clamped % 1000) / 100
        return String(format: "%02d:%02d.%d", totalSec / 60, totalSec % 60, tenths)
    }

    public static func visibleWords(for request: DirectorRequest, voiceWindowMs: Int = 30_000) -> [TranscriptWord] {
        let allWords = request.project.words
        guard case .liveVoice(let playheadId) = request.mode,
              let playheadId,
              let anchorWord = allWords.first(where: { $0.id == playheadId }) else {
            return allWords
        }
        let minMs = max(0, anchorWord.startMs - voiceWindowMs)
        let maxMs = anchorWord.endMs + voiceWindowMs
        let windowed = allWords.filter { $0.endMs >= minMs && $0.startMs <= maxMs }
        return windowed.isEmpty ? allWords : windowed
    }
}

public enum PatchJSONExtractor {
    /// Decodes a `TimelinePatch` even if an LLM wraps JSON in markdown code fences or prose.
    public static func decode(from rawText: String) throws -> TimelinePatch {
        let cleaned = extractJSONObject(from: rawText)
        guard let data = cleaned.data(using: .utf8) else {
            throw AIDirectorError.malformedPatchJSON("Non-UTF8 response")
        }
        do {
            return try JSONDecoder().decode(TimelinePatch.self, from: data)
        } catch {
            throw AIDirectorError.malformedPatchJSON(error.localizedDescription)
        }
    }

    public static func extractJSONObject(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.first == "{", trimmed.last == "}" {
            return trimmed
        }
        if let firstBrace = trimmed.firstIndex(of: "{"),
           let lastBrace = trimmed.lastIndex(of: "}") {
            return String(trimmed[firstBrace...lastBrace])
        }
        return trimmed
    }
}
