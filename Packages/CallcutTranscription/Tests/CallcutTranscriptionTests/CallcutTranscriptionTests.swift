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

    @Test("AppleSpeechTranscriptionEngine and VADSilenceDetector safely handle video clips with no audio track")
    func testSilentVideoWithoutAudioTrackDoesNotCrash() async throws {
        let movURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("CallcutNoAudioTest_\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: movURL) }

        // Write a tiny 4-frame video-only .mov (zero audio tracks) in-process.
        var pixelBuffer: CVPixelBuffer?
        CVPixelBufferCreate(
            kCFAllocatorDefault,
            64,
            64,
            kCVPixelFormatType_32BGRA,
            nil,
            &pixelBuffer
        )
        let buffer = try #require(pixelBuffer)
        var formatDesc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: buffer,
            formatDescriptionOut: &formatDesc
        )
        let videoFormatDesc = try #require(formatDesc)

        let writer = try AVAssetWriter(outputURL: movURL, fileType: .mov)
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: videoFormatDesc)
        videoInput.expectsMediaDataInRealTime = false
        writer.add(videoInput)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        for frame in 0..<4 {
            while !videoInput.isReadyForMoreMediaData && writer.status == .writing {
                try await Task.sleep(for: .milliseconds(2))
            }
            var timing = CMSampleTimingInfo(
                duration: CMTime(value: 1, timescale: 24),
                presentationTimeStamp: CMTime(value: CMTimeValue(frame), timescale: 24),
                decodeTimeStamp: .invalid
            )
            var sampleBuffer: CMSampleBuffer?
            CMSampleBufferCreateReadyWithImageBuffer(
                allocator: kCFAllocatorDefault,
                imageBuffer: buffer,
                formatDescription: videoFormatDesc,
                sampleTiming: &timing,
                sampleBufferOut: &sampleBuffer
            )
            if let sampleBuffer {
                videoInput.append(sampleBuffer)
            }
        }
        videoInput.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)

        let hasAudio = await AppleSpeechTranscriptionEngine.hasReadableAudioTrack(in: movURL)
        #expect(hasAudio == false)

        let engine = AppleSpeechTranscriptionEngine()
        let transcription = try await engine.transcribe(mediaURL: movURL)
        #expect(transcription.words.isEmpty)
        #expect(transcription.silences.isEmpty)

        let silences = try await VADSilenceDetector.detectSilences(in: movURL)
        #expect(silences.isEmpty)
    }

    @Test("ElevenLabsScribeTranscriptionEngine parses word timestamps cleanly and skips spacing tokens")
    func testElevenLabsScribeJSONParsing() throws {
        let json = """
        {
          "language_code": "eng",
          "text": "Hey Callcut works.",
          "words": [
            { "text": "Hey", "start": 0.10, "end": 0.35, "type": "word", "speaker_id": "speaker_0" },
            { "text": " ", "start": 0.35, "end": 0.40, "type": "spacing" },
            { "text": "Callcut", "start": 0.40, "end": 0.85, "type": "word", "speaker_id": "speaker_0" },
            { "text": " ", "start": 0.85, "end": 0.90, "type": "spacing" },
            { "text": "works.", "start": 0.90, "end": 1.32, "type": "word", "speaker_id": "speaker_0" }
          ]
        }
        """
        let words = try ElevenLabsScribeTranscriptionEngine.parseScribeResponse(Data(json.utf8))
        #expect(words.count == 3)
        #expect(words[0].text == "Hey")
        #expect(words[0].startMs == 100)
        #expect(words[0].endMs == 350)
        #expect(words[1].text == "Callcut")
        #expect(words[2].text == "works.")
        #expect(words[2].endMs == 1320)
    }
}
