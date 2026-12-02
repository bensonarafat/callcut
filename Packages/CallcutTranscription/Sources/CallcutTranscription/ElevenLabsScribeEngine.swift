import Foundation
import AVFoundation
import CallcutCore

/// Cloud speech-to-text transcription engine backed by ElevenLabs Scribe (`POST /v1/speech-to-text`),
/// providing high-accuracy word-level timestamps and speaker diarization on noisy or multi-speaker clips.
public struct ElevenLabsScribeTranscriptionEngine: TranscriptionEngine {
    public let engineName = "ElevenLabs Scribe"
    public let apiKey: String
    public let baseURL: URL
    public let modelId: String
    public let diarize: Bool

    public init(
        apiKey: String,
        baseURL: URL = URL(string: "https://api.elevenlabs.io")!,
        modelId: String = "scribe_v2",
        diarize: Bool = true
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.modelId = modelId
        self.diarize = diarize
    }

    public func transcribe(mediaURL: URL, locale: Locale = Locale(identifier: "en-US")) async throws -> TranscriptionResult {
        guard await AppleSpeechTranscriptionEngine.hasReadableAudioTrack(in: mediaURL) else {
            return TranscriptionResult(words: [], silences: [], engineName: engineName)
        }
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw TranscriptionError.failed("ElevenLabs API key is required for Scribe transcription.")
        }

        async let silencesTask = (try? await VADSilenceDetector.detectSilences(in: mediaURL)) ?? []
        let fileData = try Data(contentsOf: mediaURL)
        let boundary = "CallcutBoundary-\(UUID().uuidString)"

        var request = URLRequest(url: baseURL.appendingPathComponent("v1/speech-to-text"))
        request.httpMethod = "POST"
        request.setValue(trimmedKey, forHTTPHeaderField: "xi-api-key")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 180

        var body = Data()
        func appendField(name: String, value: String) {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }

        appendField(name: "model_id", value: modelId)
        appendField(name: "timestamps_granularity", value: "word")
        appendField(name: "diarize", value: diarize ? "true" : "false")
        if let lang = locale.language.languageCode?.identifier {
            appendField(name: "language_code", value: lang)
        }

        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(mediaURL.lastPathComponent)\"\r\n".utf8))
        body.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(fileData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TranscriptionError.failed("Invalid HTTP response from ElevenLabs Scribe.")
        }
        guard (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw TranscriptionError.failed("Scribe error (\(http.statusCode)): \(errText)")
        }

        let rawWords = try Self.parseScribeResponse(data)
        let annotated = TranscriptAnalyzer.annotate(rawWords)
        let silences = await silencesTask
        return TranscriptionResult(words: annotated, silences: silences, engineName: "\(engineName) (\(modelId))")
    }

    /// Parses ElevenLabs Scribe JSON (`{ "words": [{ "text": ..., "start": ..., "end": ..., "type": "word", "speaker_id": ... }] }`).
    public static func parseScribeResponse(_ data: Data) throws -> [TranscriptWord] {
        struct ScribeWord: Decodable {
            let text: String
            let start: Double?
            let end: Double?
            let type: String?
            let speaker_id: String?
        }
        struct ScribeResponse: Decodable {
            let words: [ScribeWord]?
        }

        let decoded = try JSONDecoder().decode(ScribeResponse.self, from: data)
        guard let items = decoded.words else { return [] }

        var result: [TranscriptWord] = []
        var counter = 0
        for item in items {
            // Skip spacing / audio_event tokens unless they are spoken words.
            if let type = item.type, type != "word" { continue }
            let trimmed = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            counter += 1
            let startMs = max(0, Int(((item.start ?? 0) * 1000.0).rounded()))
            let endRaw = Int(((item.end ?? ((item.start ?? 0) + 0.12)) * 1000.0).rounded())
            let endMs = max(startMs + 60, endRaw)
            result.append(TranscriptWord(
                id: String(format: "w_%04d", counter),
                text: trimmed,
                startMs: startMs,
                endMs: endMs,
                confidence: 0.98
            ))
        }
        return result
    }
}
