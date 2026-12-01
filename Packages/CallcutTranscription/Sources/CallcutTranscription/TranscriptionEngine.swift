import Foundation
import AVFoundation
import Speech
import CallcutCore

// MARK: - Transcription Abstraction

public struct TranscriptionResult: Sendable, Equatable {
    public let words: [TranscriptWord]
    public let silences: [TimeRangeMs]
    public let engineName: String

    public init(words: [TranscriptWord], silences: [TimeRangeMs], engineName: String) {
        self.words = words
        self.silences = silences
        self.engineName = engineName
    }
}

public enum TranscriptionError: Error, LocalizedError, Sendable {
    case authorizationDenied
    case recognizerUnavailable
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .authorizationDenied:
            return "Speech recognition permission was denied. Enable Speech Recognition in System Settings."
        case .recognizerUnavailable:
            return "On-device speech recognizer is currently unavailable for the selected locale."
        case .failed(let message):
            return "Transcription failed: \(message)"
        }
    }
}

/// Shared protocol so Callcut can swap seamlessly between Apple Speech (zero-dependency built-in)
/// and WhisperKit CoreML models without touching UI or Core packages.
public protocol TranscriptionEngine: Sendable {
    var engineName: String { get }
    func transcribe(mediaURL: URL, locale: Locale) async throws -> TranscriptionResult
}

// MARK: - Built-in On-Device Apple Speech Engine (macOS + iOS)

public struct AppleSpeechTranscriptionEngine: TranscriptionEngine {
    public let engineName = "Apple On-Device Speech"
    public let preferOnDevice: Bool

    public init(preferOnDevice: Bool = true) {
        self.preferOnDevice = preferOnDevice
    }

    public func transcribe(mediaURL: URL, locale: Locale = Locale(identifier: "en-US")) async throws -> TranscriptionResult {
        #if os(macOS)
        guard Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil else {
            throw TranscriptionError.failed("App bundle Info.plist is missing NSSpeechRecognitionUsageDescription. Launch via ./scripts/run-mac.sh to enable on-device transcription.")
        }
        #endif

        let authStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard authStatus == .authorized else {
            throw TranscriptionError.authorizationDenied
        }

        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw TranscriptionError.recognizerUnavailable
        }

        async let silencesTask = (try? await VADSilenceDetector.detectSilences(in: mediaURL)) ?? []

        let request = SFSpeechURLRecognitionRequest(url: mediaURL)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        if preferOnDevice && recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let rawWords: [TranscriptWord] = try await withCheckedThrowingContinuation { continuation in
            var resumed = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !resumed else { return }
                if let error {
                    resumed = true
                    continuation.resume(throwing: TranscriptionError.failed(error.localizedDescription))
                    return
                }
                guard let result, result.isFinal else { return }
                resumed = true
                let words = result.bestTranscription.segments.enumerated().map { idx, seg in
                    let startMs = Int((seg.timestamp * 1000.0).rounded())
                    let durationMs = max(60, Int((seg.duration * 1000.0).rounded()))
                    return TranscriptWord(
                        id: String(format: "w_%04d", idx + 1),
                        text: seg.substring,
                        startMs: startMs,
                        endMs: startMs + durationMs,
                        confidence: Double(seg.confidence)
                    )
                }
                continuation.resume(returning: words)
            }
        }

        let annotated = TranscriptAnalyzer.annotate(rawWords)
        let silences = await silencesTask
        return TranscriptionResult(words: annotated, silences: silences, engineName: engineName)
    }
}
