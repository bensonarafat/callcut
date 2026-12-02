import Foundation
import CallcutCore

// MARK: - 1. Local Offline Heuristic Director (Zero API Key / Instant Testing)

/// Deterministic offline director that handles common creator voice/text commands immediately
/// without network access or API keys.
public struct HeuristicLocalDirectorProvider: AIDirectorProvider {
    public let providerKind: AIProviderKind = .localOffline

    public init() {}

    public func generatePatch(for request: DirectorRequest) async throws -> TimelinePatch {
        let lower = request.instruction.lowercased()
        let words = request.project.words
        var ops: [PatchOperation] = []
        var actions: [String] = []

        let anchorIndex: Int = {
            let anchorId: String?
            switch request.mode {
            case .liveVoice(let id): anchorId = id
            case .textPrompt(let id): anchorId = id
            case .fullVideoPolish: anchorId = nil
            }
            if let anchorId, let idx = words.firstIndex(where: { $0.id == anchorId }) {
                return idx
            }
            return words.firstIndex(where: { !request.project.deletedWordIds.contains($0.id) }) ?? 0
        }()

        // Determine target timeframe (either timeline-selected range, or explicit timestamps in instruction)
        let explicitOutputRange = extractExplicitTimeRange(from: lower, maxMs: request.compiledTimeline.totalOutputDurationMs)
        let activeOutputRange = request.selectedOutputRangeMs ?? explicitOutputRange
        let targetSourceRange: TimeRangeMs? = activeOutputRange.flatMap {
            request.compiledTimeline.sourceRange(forOutputRange: $0)
        }
        let playheadFallbackRange: TimeRangeMs? = {
            let maxMs = request.project.media.durationMs
            guard maxMs > 0 else { return nil }
            let outMs = request.playheadOutputMs ?? 0
            let srcStart = request.compiledTimeline.sourceTimeMs(forOutputTimeMs: outMs) ?? min(outMs, max(0, maxMs - 500))
            let srcEnd = min(maxMs, srcStart + 3000)
            guard srcEnd > srcStart else { return nil }
            return TimeRangeMs(startMs: srcStart, endMs: srcEnd)
        }()

        // 1. Magic cleanup / filler / bad takes / tight pacing
        if lower.contains("clean") || lower.contains("filler") || lower.contains("bad take") || lower.contains("tighten") || lower.contains("pause") || lower.contains("polish") {
            let tightness: CleanupTightness = lower.contains("tight") ? .tight : (lower.contains("relax") ? .relaxed : .snappy)
            ops.append(.applyMagicCleanup(tightness: tightness, removeFillers: true, removeBadTakes: true))
            actions.append("ran Magic Cleanup (\(tightness.displayName))")
        }

        // 2. Keep only / trim to selected timeframe
        let wantsKeepOnly = lower.contains("keep only") || lower.contains("only keep") || lower.contains("trim to") || lower.contains("extract this") || lower.contains("isolate")
        if wantsKeepOnly, let range = targetSourceRange {
            ops.append(.trimToTimeRange(
                startMs: range.startMs,
                endMs: range.endMs,
                reason: "Trimmed to selected timeframe"
            ))
            actions.append("kept only \(formatRange(activeOutputRange ?? range))")
        }

        // 3. Restore / uncut timeframe
        if (lower.contains("restore") || lower.contains("uncut") || lower.contains("bring back")), let range = targetSourceRange {
            ops.append(.restoreTimeRange(startMs: range.startMs, endMs: range.endMs))
            actions.append("restored \(formatRange(activeOutputRange ?? range))")
        }

        // 4. Cut / remove / delete timeframe OR sentence around playhead
        let wantsCut = (lower.contains("cut") || lower.contains("delete") || lower.contains("remove") || lower.contains("skip") || lower.contains("drop"))
            && !lower.contains("bad take")
            && !lower.contains("caption")
            && !wantsKeepOnly
        if wantsCut {
            if let range = targetSourceRange {
                ops.append(.cutTimeRange(
                    startMs: range.startMs,
                    endMs: range.endMs,
                    reason: "Cut selected timeframe"
                ))
                actions.append("cut \(formatRange(activeOutputRange ?? range))")
            } else if !words.isEmpty {
                let sentenceRange = sentenceWordRange(around: anchorIndex, in: words, preferPrevious: lower.contains("last") || lower.contains("previous"))
                ops.append(.deleteWordRange(
                    startWordId: words[sentenceRange.lowerBound].id,
                    endWordId: words[sentenceRange.upperBound].id,
                    reason: "Voice/text cut command"
                ))
                actions.append("cut \(sentenceRange.count) words")
            } else if let fallback = playheadFallbackRange {
                ops.append(.cutTimeRange(
                    startMs: fallback.startMs,
                    endMs: fallback.endMs,
                    reason: "Cut segment at playhead"
                ))
                actions.append("cut \(formatRange(fallback))")
            }
        }

        // 5. Zoom / punch-in on selected timeframe, word range, or playhead
        if lower.contains("zoom") || lower.contains("punch") || lower.contains("close up") || lower.contains("close-up") || lower.contains("focus") || lower.contains("emphas") || lower.contains("dramatic") {
            let scale = extractZoomScale(from: lower) ?? request.project.stylePreset.defaultZoomScale
            let easing: ZoomEasing = lower.contains("snappy") ? .snappy : (lower.contains("ease") ? .easeInOut : .springSmooth)
            if let range = targetSourceRange {
                ops.append(.addTimeZoom(
                    startMs: range.startMs,
                    endMs: range.endMs,
                    scale: scale,
                    easing: easing
                ))
                actions.append("added \(Int((scale * 100).rounded()))% zoom on \(formatRange(activeOutputRange ?? range))")
            } else if !words.isEmpty {
                let startIdx = max(0, anchorIndex)
                let endIdx = min(words.count - 1, startIdx + 5)
                ops.append(.addZoom(
                    startWordId: words[startIdx].id,
                    endWordId: words[endIdx].id,
                    scale: scale,
                    easing: easing
                ))
                actions.append("added \(Int((scale * 100).rounded()))% zoom")
            } else if let fallback = playheadFallbackRange {
                ops.append(.addTimeZoom(
                    startMs: fallback.startMs,
                    endMs: fallback.endMs,
                    scale: scale,
                    easing: easing
                ))
                actions.append("added \(Int((scale * 100).rounded()))% zoom")
            }
        }

        // 6. Pop-up callout / text / title / badge on selected timeframe, word, or playhead
        let wantsCallout = lower.contains("pop") || lower.contains("callout") || lower.contains("badge")
            || lower.contains("show text") || lower.contains("add text") || lower.contains("title")
            || lower.contains("overlay") || lower.contains("label")
        if wantsCallout {
            let text = extractQuotedText(from: request.instruction)
                ?? extractUnquotedCalloutText(from: request.instruction)
                ?? (words.isEmpty ? nil : detectStatToken(around: anchorIndex, in: words))
                ?? "Key Takeaway"
            let style: CalloutStyle = lower.contains("chapter") || lower.contains("title")
                ? .chapterTitle
                : (lower.contains("note") || lower.contains("subtle") ? .subtleNote : .statBadge)

            if let range = targetSourceRange {
                ops.append(.addTimeCallout(
                    startMs: range.startMs,
                    endMs: range.endMs,
                    text: text,
                    style: style
                ))
                actions.append("added callout '\(text)' on \(formatRange(activeOutputRange ?? range))")
            } else if !words.isEmpty {
                let targetIdx = max(0, min(words.count - 1, anchorIndex))
                ops.append(.addCallout(
                    atWordId: words[targetIdx].id,
                    durationWords: 4,
                    text: text,
                    style: style
                ))
                actions.append("added callout '\(text)'")
            } else if let fallback = playheadFallbackRange {
                ops.append(.addTimeCallout(
                    startMs: fallback.startMs,
                    endMs: fallback.endMs,
                    text: text,
                    style: style
                ))
                actions.append("added callout '\(text)'")
            }
        }

        // 5. Aspect ratio switches
        if lower.contains("9:16") || lower.contains("vertical") || lower.contains("reel") || lower.contains("tiktok") || lower.contains("short") {
            ops.append(.setAspectRatio(aspectRatio: .vertical9x16))
            actions.append("switched to 9:16 vertical")
        } else if lower.contains("16:9") || lower.contains("youtube") || lower.contains("landscape") {
            ops.append(.setAspectRatio(aspectRatio: .landscape16x9))
            actions.append("switched to 16:9 landscape")
        } else if lower.contains("1:1") || lower.contains("square") {
            ops.append(.setAspectRatio(aspectRatio: .square1x1))
            actions.append("switched to 1:1 square")
        }

        // 6. Style presets
        if lower.contains("editorial") {
            ops.append(.setStylePreset(preset: .editorialClean))
            actions.append("set Editorial Clean preset")
        } else if lower.contains("minimal") || lower.contains("founder") {
            ops.append(.setStylePreset(preset: .founderMinimal))
            actions.append("set Founder Minimal preset")
        } else if lower.contains("keynote") || lower.contains("apple") {
            ops.append(.setStylePreset(preset: .keynote))
            actions.append("set Keynote preset")
        } else if lower.contains("bold") {
            ops.append(.setStylePreset(preset: .boldShort))
            actions.append("set Bold Short preset")
        }

        // 7. Captions toggle
        if lower.contains("hide caption") || lower.contains("no caption") || lower.contains("remove caption") {
            ops.append(.setCaptionsEnabled(enabled: false))
            actions.append("hid captions")
        } else if lower.contains("show caption") || lower.contains("add caption") || lower.contains("enable caption") {
            ops.append(.setCaptionsEnabled(enabled: true))
            actions.append("enabled captions")
        }

        // Fallback for general polish requests
        if ops.isEmpty && !words.isEmpty {
            ops.append(.applyMagicCleanup(tightness: .snappy, removeFillers: true, removeBadTakes: true))
            actions.append("applied smart cleanup pass")
        }

        let summary = actions.isEmpty
            ? "Local AI: try 'cut this', 'keep only', 'zoom 120%', 'pop up \"Text\"' — or add a cloud key in AI Settings"
            : actions.joined(separator: ", ").capitalizedPrefix()
        return TimelinePatch(summary: summary, operations: ops)
    }

    private func sentenceWordRange(around index: Int, in words: [TranscriptWord], preferPrevious: Bool) -> ClosedRange<Int> {
        let clamped = max(0, min(words.count - 1, index))
        var target = clamped
        if preferPrevious && target > 0 {
            target -= 1
            while target > 0 && !endsSentence(words[target].text) && target > clamped - 8 {
                target -= 1
            }
        }
        var lo = target
        while lo > 0 && !endsSentence(words[lo - 1].text) && (words[lo].startMs - words[lo - 1].endMs) < 600 {
            lo -= 1
        }
        var hi = target
        while hi < words.count - 1 && !endsSentence(words[hi].text) && (words[hi + 1].startMs - words[hi].endMs) < 600 {
            hi += 1
        }
        return lo...hi
    }

    private func endsSentence(_ token: String) -> Bool {
        token.hasSuffix(".") || token.hasSuffix("?") || token.hasSuffix("!")
    }

    private func extractZoomScale(from lower: String) -> Double? {
        let pattern = #"(\d{3})\s*%"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
              let range = Range(match.range(at: 1), in: lower),
              let pct = Double(lower[range]) else {
            return nil
        }
        return pct / 100.0
    }

    private func extractQuotedText(from text: String) -> String? {
        for quote in ["\"", "'"] {
            if let first = text.firstIndex(of: Character(quote)),
               let second = text[text.index(after: first)...].firstIndex(of: Character(quote)) {
                let candidate = String(text[text.index(after: first)..<second]).trimmingCharacters(in: .whitespaces)
                if !candidate.isEmpty { return candidate }
            }
        }
        return nil
    }

    private func detectStatToken(around index: Int, in words: [TranscriptWord]) -> String? {
        let lo = max(0, index - 4)
        let hi = min(words.count - 1, index + 6)
        for i in lo...hi {
            if words[i].text.contains("$") || words[i].text.contains("%") || words[i].text.rangeOfCharacter(from: .decimalDigits) != nil {
                let end = min(hi, i + 1)
                return words[i...end].map(\.text).joined(separator: " ")
            }
        }
        return nil
    }

    /// Parses explicit timestamps like "0:05 to 0:12", "00:04-00:10", or "5s to 12s" from text instructions.
    private func extractExplicitTimeRange(from lower: String, maxMs: Int) -> TimeRangeMs? {
        // Pattern 1: MM:SS (optional .d) to/- MM:SS (optional .d)
        let colonPattern = #"(\d{1,2}):(\d{2})(?:\.(\d))?\s*(?:to|-|–|through|until)\s*(\d{1,2}):(\d{2})(?:\.(\d))?"#
        if let regex = try? NSRegularExpression(pattern: colonPattern),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)) {
            func intAt(_ group: Int) -> Int? {
                guard let r = Range(match.range(at: group), in: lower) else { return nil }
                return Int(lower[r])
            }
            if let m1 = intAt(1), let s1 = intAt(2), let m2 = intAt(4), let s2 = intAt(5) {
                let t1 = (m1 * 60 + s1) * 1000 + (intAt(3) ?? 0) * 100
                let t2 = (m2 * 60 + s2) * 1000 + (intAt(6) ?? 0) * 100
                let lo = max(0, min(maxMs, min(t1, t2)))
                let hi = max(0, min(maxMs, max(t1, t2)))
                if hi > lo { return TimeRangeMs(startMs: lo, endMs: hi) }
            }
        }
        // Pattern 2: "5s to 12s" or "5 to 12 seconds"
        let secPattern = #"(\d+(?:\.\d+)?)\s*(?:s|sec|secs|seconds?)?\s*(?:to|-|–)\s*(\d+(?:\.\d+)?)\s*(?:s|sec|secs|seconds?)"#
        if let regex = try? NSRegularExpression(pattern: secPattern),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let r1 = Range(match.range(at: 1), in: lower),
           let r2 = Range(match.range(at: 2), in: lower),
           let v1 = Double(lower[r1]),
           let v2 = Double(lower[r2]) {
            let t1 = Int((v1 * 1000.0).rounded())
            let t2 = Int((v2 * 1000.0).rounded())
            let lo = max(0, min(maxMs, min(t1, t2)))
            let hi = max(0, min(maxMs, max(t1, t2)))
            if hi > lo { return TimeRangeMs(startMs: lo, endMs: hi) }
        }
        return nil
    }

    private func extractUnquotedCalloutText(from text: String) -> String? {
        let triggers = ["add text ", "show text ", "pop up ", "callout ", "title ", "label "]
        let lower = text.lowercased()
        for trigger in triggers {
            if let range = lower.range(of: trigger) {
                let startOffset = lower.distance(from: lower.startIndex, to: range.upperBound)
                let startIdx = text.index(text.startIndex, offsetBy: startOffset)
                let remainder = String(text[startIdx...])
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'.,")))
                if !remainder.isEmpty && remainder.count <= 48 {
                    return remainder
                }
            }
        }
        return nil
    }

    private func formatRange(_ range: TimeRangeMs) -> String {
        func fmt(_ ms: Int) -> String {
            let s = max(0, ms) / 1000
            return String(format: "%02d:%02d", s / 60, s % 60)
        }
        return "\(fmt(range.startMs))–\(fmt(range.endMs))"
    }
}

private extension String {
    func capitalizedPrefix() -> String {
        guard let first else { return self }
        return String(first).uppercased() + dropFirst()
    }
}

// MARK: - 2. OpenAI-Compatible Provider (OpenAI, OpenRouter, Groq, Ollama, Custom Proxy)

public struct OpenAICompatibleDirectorProvider: AIDirectorProvider {
    public let providerKind: AIProviderKind = .openAICompatible
    public let config: AIDirectorConfiguration

    public init(config: AIDirectorConfiguration) {
        self.config = config
    }

    public func buildURLRequest(for request: DirectorRequest) throws -> URLRequest {
        let base = (config.baseURLString?.isEmpty == false ? config.baseURLString! : "https://api.openai.com/v1")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/chat/completions") else {
            throw AIDirectorError.invalidEndpoint(base)
        }

        // Allow empty API keys for local OpenAI-compatible servers (e.g., localhost Ollama/LM Studio)
        let isLocalhost = url.host == "localhost" || url.host == "127.0.0.1"
        if !isLocalhost && config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AIDirectorError.missingAPIKey(.openAICompatible)
        }

        let model = request.mode.usesFastTier ? config.fastModel : config.deepModel
        let payload: [String: Any] = [
            "model": model,
            "temperature": 0.15,
            "response_format": ["type": "json_object"],
            "messages": [
                ["role": "system", "content": DirectorContextPacker.systemPrompt],
                ["role": "user", "content": DirectorContextPacker.buildUserPrompt(for: request)],
            ],
        ]

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.isEmpty {
            urlRequest.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return urlRequest
    }

    public func generatePatch(for request: DirectorRequest) async throws -> TimelinePatch {
        let urlRequest = try buildURLRequest(for: request)
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AIDirectorError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        struct OpenAIResponse: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String }
                let message: Message
            }
            let choices: [Choice]
        }
        let decoded = try JSONDecoder().decode(OpenAIResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content else {
            throw AIDirectorError.malformedPatchJSON("Empty choices array from OpenAI-compatible provider.")
        }
        return try PatchJSONExtractor.decode(from: content)
    }
}

// MARK: - 3. Google Gemini Provider

public struct GeminiDirectorProvider: AIDirectorProvider {
    public let providerKind: AIProviderKind = .gemini
    public let config: AIDirectorConfiguration

    public init(config: AIDirectorConfiguration) {
        self.config = config
    }

    public func buildURLRequest(for request: DirectorRequest) throws -> URLRequest {
        guard !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIDirectorError.missingAPIKey(.gemini)
        }
        let model = request.mode.usesFastTier ? config.fastModel : config.deepModel
        let base = (config.baseURLString?.isEmpty == false ? config.baseURLString! : "https://generativelanguage.googleapis.com/v1beta")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let urlStr = "\(base)/models/\(model):generateContent?key=\(config.apiKey)"
        guard let url = URL(string: urlStr) else {
            throw AIDirectorError.invalidEndpoint(urlStr)
        }

        let payload: [String: Any] = [
            "systemInstruction": [
                "parts": [["text": DirectorContextPacker.systemPrompt]]
            ],
            "contents": [
                [
                    "role": "user",
                    "parts": [["text": DirectorContextPacker.buildUserPrompt(for: request)]],
                ]
            ],
            "generationConfig": [
                "temperature": 0.15,
                "responseMimeType": "application/json",
            ],
        ]

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return urlRequest
    }

    public func generatePatch(for request: DirectorRequest) async throws -> TimelinePatch {
        let urlRequest = try buildURLRequest(for: request)
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AIDirectorError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        struct GeminiResponse: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable { let text: String? }
                    let parts: [Part]
                }
                let content: Content
            }
            let candidates: [Candidate]
        }
        let decoded = try JSONDecoder().decode(GeminiResponse.self, from: data)
        guard let text = decoded.candidates.first?.content.parts.compactMap(\.text).first else {
            throw AIDirectorError.malformedPatchJSON("Empty candidates from Gemini provider.")
        }
        return try PatchJSONExtractor.decode(from: text)
    }
}

// MARK: - 4. Anthropic Claude Provider

public struct AnthropicDirectorProvider: AIDirectorProvider {
    public let providerKind: AIProviderKind = .anthropic
    public let config: AIDirectorConfiguration

    public init(config: AIDirectorConfiguration) {
        self.config = config
    }

    public func buildURLRequest(for request: DirectorRequest) throws -> URLRequest {
        guard !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIDirectorError.missingAPIKey(.anthropic)
        }
        let base = (config.baseURLString?.isEmpty == false ? config.baseURLString! : "https://api.anthropic.com/v1")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/messages") else {
            throw AIDirectorError.invalidEndpoint(base)
        }
        let model = request.mode.usesFastTier ? config.fastModel : config.deepModel

        let payload: [String: Any] = [
            "model": model,
            "max_tokens": 2048,
            "temperature": 0.15,
            "system": DirectorContextPacker.systemPrompt,
            "messages": [
                ["role": "user", "content": DirectorContextPacker.buildUserPrompt(for: request)],
            ],
        ]

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(config.apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return urlRequest
    }

    public func generatePatch(for request: DirectorRequest) async throws -> TimelinePatch {
        let urlRequest = try buildURLRequest(for: request)
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AIDirectorError.httpError(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        struct AnthropicResponse: Decodable {
            struct Block: Decodable { let type: String; let text: String? }
            let content: [Block]
        }
        let decoded = try JSONDecoder().decode(AnthropicResponse.self, from: data)
        guard let text = decoded.content.compactMap(\.text).first else {
            throw AIDirectorError.malformedPatchJSON("Empty content blocks from Anthropic provider.")
        }
        return try PatchJSONExtractor.decode(from: text)
    }
}

// MARK: - Provider Factory & Validated Service

public struct AIDirectorService: Sendable {
    public let configuration: AIDirectorConfiguration

    public init(configuration: AIDirectorConfiguration = AIDirectorConfiguration()) {
        self.configuration = configuration
    }

    public func makeProvider() -> any AIDirectorProvider {
        switch configuration.provider {
        case .localOffline:
            return HeuristicLocalDirectorProvider()
        case .gemini:
            return GeminiDirectorProvider(config: configuration)
        case .openAICompatible:
            return OpenAICompatibleDirectorProvider(config: configuration)
        case .anthropic:
            return AnthropicDirectorProvider(config: configuration)
        }
    }

    /// Generates and strictly validates a `TimelinePatch` before it can touch `CallcutCore`.
    public func direct(_ request: DirectorRequest) async throws -> PatchValidationResult {
        let provider = makeProvider()
        let rawPatch = try await provider.generatePatch(for: request)
        return PatchValidator.validate(rawPatch, against: request.project)
    }
}
