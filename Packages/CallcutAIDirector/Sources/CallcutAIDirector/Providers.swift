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

        // 1. Magic cleanup / filler / bad takes / tight pacing
        if lower.contains("clean") || lower.contains("filler") || lower.contains("bad take") || lower.contains("tighten") || lower.contains("pause") || lower.contains("polish") {
            let tightness: CleanupTightness = lower.contains("tight") ? .tight : (lower.contains("relax") ? .relaxed : .snappy)
            ops.append(.applyMagicCleanup(tightness: tightness, removeFillers: true, removeBadTakes: true))
            actions.append("ran Magic Cleanup (\(tightness.displayName))")
        }

        // 2. Cut / delete sentence around playhead
        if (lower.contains("cut") || lower.contains("delete") || lower.contains("skip")) && !lower.contains("bad take") && !words.isEmpty {
            let sentenceRange = sentenceWordRange(around: anchorIndex, in: words, preferPrevious: lower.contains("last") || lower.contains("previous"))
            ops.append(.deleteWordRange(
                startWordId: words[sentenceRange.lowerBound].id,
                endWordId: words[sentenceRange.upperBound].id,
                reason: "Voice/text cut command"
            ))
            actions.append("cut \(sentenceRange.count) words")
        }

        // 3. Zoom / punch-in around playhead or highlighted metric
        if (lower.contains("zoom") || lower.contains("punch")) && !words.isEmpty {
            let scale = extractZoomScale(from: lower) ?? request.project.stylePreset.defaultZoomScale
            let startIdx = max(0, anchorIndex)
            let endIdx = min(words.count - 1, startIdx + 5)
            ops.append(.addZoom(
                startWordId: words[startIdx].id,
                endWordId: words[endIdx].id,
                scale: scale,
                easing: .springSmooth
            ))
            actions.append("added \(Int((scale * 100).rounded()))% zoom")
        }

        // 4. Pop-up callout text
        if (lower.contains("pop") || lower.contains("callout") || lower.contains("badge") || lower.contains("show text")) && !words.isEmpty {
            let text = extractQuotedText(from: request.instruction) ?? detectStatToken(around: anchorIndex, in: words) ?? "Key Takeaway"
            let targetIdx = max(0, min(words.count - 1, anchorIndex))
            ops.append(.addCallout(
                atWordId: words[targetIdx].id,
                durationWords: 4,
                text: text,
                style: .statBadge
            ))
            actions.append("added callout '\(text)'")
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
            ? "No changes required"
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
