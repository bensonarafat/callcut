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

        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { auth in
                continuation.resume(returning: auth)
            }
        }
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
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        audioEngine.prepare()
        try audioEngine.start()

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, _ in
            guard let result else { return }
            let text = result.bestTranscription.formattedString
            Task { @MainActor [weak self] in
                self?.latestTranscript = text
                onPartial(text)
            }
        }
    }

    func stopAndFinalize() -> String {
        let final = latestTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        stopAudioGraph()
        return final
    }

    private func stopAudioGraph() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }
}
