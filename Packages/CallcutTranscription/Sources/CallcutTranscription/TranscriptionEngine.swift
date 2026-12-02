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

    /// Returns `true` only when `mediaURL` is readable and contains at least one enabled,
    /// positive-duration audio track. Prevents `SFSpeechURLRecognitionRequest` from raising an
    /// uncaught Objective-C `NSInvalidArgumentException` (`[audioTracks count] >= 1`) on muted clips.
    public static func hasReadableAudioTrack(in mediaURL: URL) async -> Bool {
        guard FileManager.default.fileExists(atPath: mediaURL.path) else { return false }
        let asset = AVURLAsset(url: mediaURL)
        guard let isReadable = try? await asset.load(.isReadable), isReadable else { return false }
        guard let audioTracks = try? await asset.loadTracks(withMediaType: .audio), !audioTracks.isEmpty else {
            return false
        }
        for track in audioTracks {
            let isEnabled = (try? await track.load(.isEnabled)) ?? true
            let timeRange = (try? await track.load(.timeRange)) ?? .zero
            if isEnabled && CMTimeCompare(timeRange.duration, .zero) > 0 {
                return true
            }
        }
        return false
    }

    public func transcribe(mediaURL: URL, locale: Locale = Locale(identifier: "en-US")) async throws -> TranscriptionResult {
        // Video clips without an enabled audio track (e.g. muted reels, screen captures, B-roll)
        // must never be handed to SFSpeechURLRecognitionRequest, which asserts `[audioTracks count] >= 1`.
        guard await Self.hasReadableAudioTrack(in: mediaURL) else {
            return TranscriptionResult(words: [], silences: [], engineName: engineName)
        }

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

        let rawWords: [TranscriptWord]
        if preferOnDevice && recognizer.supportsOnDeviceRecognition {
            do {
                rawWords = try await recognize(url: mediaURL, with: recognizer, requireOnDevice: true)
            } catch {
                // Fall back to standard Apple Speech if offline assets aren't downloaded yet.
                rawWords = try await recognize(url: mediaURL, with: recognizer, requireOnDevice: false)
            }
        } else {
            rawWords = try await recognize(url: mediaURL, with: recognizer, requireOnDevice: false)
        }

        let annotated = TranscriptAnalyzer.annotate(rawWords)
        let silences = await silencesTask
        return TranscriptionResult(words: annotated, silences: silences, engineName: engineName)
    }

    private func recognize(
        url mediaURL: URL,
        with recognizer: SFSpeechRecognizer,
        requireOnDevice: Bool
    ) async throws -> [TranscriptWord] {
        let request = SFSpeechURLRecognitionRequest(url: mediaURL)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = requireOnDevice

        return try await withCheckedThrowingContinuation { continuation in
            let gate = OnceGate()
            recognizer.recognitionTask(with: request) { result, error in
                if let error {
                    guard gate.claim() else { return }
                    continuation.resume(throwing: TranscriptionError.failed(error.localizedDescription))
                    return
                }
                guard let result, result.isFinal else { return }
                guard gate.claim() else { return }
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
    }
}

private final class OnceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed { return false }
        claimed = true
        return true
    }
}
