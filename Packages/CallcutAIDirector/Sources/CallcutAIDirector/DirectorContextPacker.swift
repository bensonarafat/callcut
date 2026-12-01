import Foundation
import CallcutCore

// MARK: - Context Packing & JSON Patch Extraction

public enum DirectorContextPacker {
    public static let systemPrompt = """
    You are Callcut AI Director, an expert, tasteful video editor for talking-head creators.
    You edit videos non-destructively by returning ONLY a valid JSON TimelinePatch object.
    Never invent timestamps or word IDs. Reference ONLY exact word IDs shown in the transcript like "w_0014".
    Keep zooms tasteful (scale between 1.08 and 1.25). Keep callouts short (<= 5 words).

    Allowed JSON format:
    {
      "summary": "Short human-readable summary of edits made",
      "operations": [
        { "op": "deleteWordRange", "startWordId": "w_0001", "endWordId": "w_0008", "reason": "bad take" },
        { "op": "restoreWordRange", "startWordId": "w_0001", "endWordId": "w_0008" },
        { "op": "addZoom", "startWordId": "w_0012", "endWordId": "w_0018", "scale": 1.15, "easing": "springSmooth" },
        { "op": "addCallout", "atWordId": "w_0015", "durationWords": 4, "text": "$50k MRR", "style": "statBadge" },
        { "op": "setStylePreset", "preset": "editorialClean|founderMinimal|keynote|boldShort" },
        { "op": "setAspectRatio", "aspectRatio": "16:9|9:16|1:1" },
        { "op": "setCaptionsEnabled", "enabled": true },
        { "op": "applyMagicCleanup", "tightness": "relaxed|snappy|tight", "removeFillers": true, "removeBadTakes": true }
      ]
    }
    Return ONLY raw JSON without markdown fences or commentary.
    """

    /// Packs a compact word-indexed transcript tailored to the request mode.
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

        let serializedTranscript = words.map { word -> String in
            var flags: [String] = []
            if request.project.deletedWordIds.contains(word.id) { flags.append("CUT") }
            if word.isFiller { flags.append("FILLER") }
            if word.isBadTake { flags.append("BAD_TAKE") }
            if word.id == anchorId { flags.append("PLAYHEAD") }
            let suffix = flags.isEmpty ? "" : "(\(flags.joined(separator: ",")))"
            return "[\(word.id)\(suffix)] \(word.text)"
        }.joined(separator: " ")

        return """
        Project: \(request.project.name)
        Current Style: \(request.project.stylePreset.rawValue) | Aspect Ratio: \(request.project.aspectRatio.rawValue) | Captions: \(request.project.captionsEnabled)
        Playhead Word ID: \(anchorId ?? "none")

        Transcript:
        \(serializedTranscript)

        Creator Instruction:
        \(request.instruction)
        """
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
