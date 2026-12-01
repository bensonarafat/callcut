import Foundation
import Testing
@preconcurrency import AVFoundation
@testable import CallcutTranscription
import CallcutCore

@Suite("CallcutTranscription Analysis")
struct CallcutTranscriptionTests {

    @Test("TranscriptAnalyzer flags filler words and aborted repeated takes")
    func testFillerAndRepeatedTakeDetection() {
        let raw: [TranscriptWord] = [
            // Aborted take 1
            TranscriptWord(id: "w_0001", text: "Hey", startMs: 100, endMs: 250),
            TranscriptWord(id: "w_0002", text: "everyone", startMs: 260, endMs: 520),
            TranscriptWord(id: "w_0003", text: "today", startMs: 530, endMs: 760),
            TranscriptWord(id: "w_0004", text: "um", startMs: 800, endMs: 1050),
            // 800ms pause -> clean take 2
            TranscriptWord(id: "w_0005", text: "Hey", startMs: 1850, endMs: 2000),
            TranscriptWord(id: "w_0006", text: "everyone", startMs: 2020, endMs: 2300),
            TranscriptWord(id: "w_0007", text: "today", startMs: 2320, endMs: 2550),
            TranscriptWord(id: "w_0008", text: "we", startMs: 2570, endMs: 2700),
            TranscriptWord(id: "w_0009", text: "shipped", startMs: 2720, endMs: 3050),
            TranscriptWord(id: "w_0010", text: "Callcut.", startMs: 3070, endMs: 3500),
        ]

        let analyzed = TranscriptAnalyzer.annotate(raw)
        #expect(analyzed[3].isFiller == true)
        #expect(analyzed[0].isBadTake == true)
        #expect(analyzed[3].isBadTake == true)
        #expect(analyzed[4].isBadTake == false)
        #expect(analyzed[0].takeGroupId != nil)
        #expect(analyzed[0].takeGroupId == analyzed[4].takeGroupId)
    }

    @Test("VADSilenceDetector accurately finds silent gaps in a real audio file")
    func testVADSilenceDetectionOnRealWAV() async throws {
        let wavURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CallcutVADTest_\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: wavURL) }

        let sampleRate: Double = 16_000
        let totalSamples = Int(sampleRate * 3.0) // 3 seconds: [0..1s tone, 1..2s silence, 2..3s tone]
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalSamples)) else {
            Issue.record("Could not allocate AVAudioPCMBuffer")
            return
        }
        buffer.frameLength = AVAudioFrameCount(totalSamples)
        let channel = buffer.floatChannelData![0]
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            let isSilent = (t >= 1.0 && t <= 2.0)
            channel[i] = isSilent ? 0.0 : Float(0.25 * sin(2.0 * .pi * 300.0 * t))
        }

        do {
            let audioFile = try AVAudioFile(forWriting: wavURL, settings: format.settings)
            try audioFile.write(from: buffer)
        }

        let silences = try await VADSilenceDetector.detectSilences(in: wavURL, thresholdDB: -35.0, minSilenceMs: 400)
        #expect(silences.count == 1)
        let gap = try #require(silences.first)
        #expect(abs(gap.startMs - 1000) <= 60)
        #expect(abs(gap.endMs - 2000) <= 60)
    }
}
