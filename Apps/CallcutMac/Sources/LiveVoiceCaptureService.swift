import Foundation
@preconcurrency import AVFoundation
@preconcurrency import Speech

/// Captures live spoken creator commands during playback using macOS `AVAudioEngine` + `SFSpeechRecognizer`.
@MainActor
final class LiveVoiceCaptureService {
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var latestTranscript: String = ""

    func startListening(onPartial: @escaping @MainActor (String) -> Void) async throws {
        stopAudioGraph()
        latestTranscript = ""

        let hasSpeechDesc = Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil
        let hasMicDesc = Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil
        guard hasSpeechDesc && hasMicDesc else {
            throw NSError(
                domain: "Callcut.VoiceDirector",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Live Voice Director needs Callcut.app's Info.plist permissions. Launch with ./scripts/run-mac.sh (or type commands in the Director bar)."]
            )
        }

        let status = await Self.requestSpeechAuthorization()
        guard status == .authorized else {
            throw NSError(
                domain: "Callcut.VoiceDirector",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Speech Recognition permission is required for Live Voice Director. You can still type commands in the Director bar."]
            )
        }

        let micGranted = await AVCaptureDevice.requestAccess(for: .audio)
        guard micGranted else {
            throw NSError(
                domain: "Callcut.VoiceDirector",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: "Microphone permission is required for Live Voice Director. Enable Callcut in System Settings → Privacy & Security → Microphone."]
            )
        }

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else {
            throw NSError(
                domain: "Callcut.VoiceDirector",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Speech recognizer is unavailable."]
            )
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Let Apple Speech use on-device recognition when installed without failing if offline assets aren't downloaded yet.
        request.requiresOnDeviceRecognition = false
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(
                domain: "Callcut.VoiceDirector",
                code: 5,
                userInfo: [NSLocalizedDescriptionKey: "No active audio input device was found. Check your microphone in System Settings → Sound."]
            )
        }
        inputNode.removeTap(onBus: 0)
        Self.attachAudioTap(on: inputNode, format: format, request: request)

        audioEngine.prepare()
        try audioEngine.start()

        recognitionTask = Self.startRecognitionTask(recognizer: recognizer, request: request) { [weak self] text in
            Task { @MainActor [weak self] in
                self?.latestTranscript = text
                onPartial(text)
            }
        }
    }

    // MARK: - Non-Isolated Objective-C Callback Bridges
    // These MUST be `nonisolated` so Swift 6 does not insert MainActor queue assertions
    // (`dispatch_assert_queue`) into callbacks invoked on GCD worker or CoreAudio IO threads.

    nonisolated private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { auth in
                continuation.resume(returning: auth)
            }
        }
    }

    nonisolated private static func attachAudioTap(
        on inputNode: AVAudioInputNode,
        format: AVAudioFormat,
        request: SFSpeechAudioBufferRecognitionRequest
    ) {
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    nonisolated private static func startRecognitionTask(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        onTranscript: @escaping @Sendable (String) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, _ in
            guard let result else { return }
            onTranscript(result.bestTranscription.formattedString)
        }
    }

    func stopAndFinalize() -> String {
        let final = latestTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        stopAudioGraph()
        return final
    }

    private func stopAudioGraph() {
        let hadActiveGraph = audioEngine.isRunning || recognitionRequest != nil || recognitionTask != nil
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if hadActiveGraph {
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }
}
