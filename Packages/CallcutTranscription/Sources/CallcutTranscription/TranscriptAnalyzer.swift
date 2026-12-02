import Foundation
import AVFoundation
import CallcutCore

// MARK: - Filler & Repeated-Take Analyzer

public enum TranscriptAnalyzer {
    public static let defaultFillers: Set<String> = [
        "um", "umm", "uh", "uhh", "er", "err", "ah", "ahh", "hmm", "hm",
    ]

    /// Normalizes a word token for linguistic comparisons.
    public static func normalizedToken(_ text: String) -> String {
        text.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }

    /// Annotates words with filler detection and false-start / repeated-take clustering.
    public static func annotate(_ rawWords: [TranscriptWord], pauseSplitMs: Int = 550) -> [TranscriptWord] {
        guard !rawWords.isEmpty else { return [] }
        var words = rawWords

        // 1. Mark filler tokens.
        for i in words.indices {
            let norm = normalizedToken(words[i].text)
            if defaultFillers.contains(norm) {
                words[i].isFiller = true
            }
        }

        // 2. Segment into utterances by terminal punctuation or pause > pauseSplitMs.
        var utterances: [Range<Int>] = []
        var startIdx = 0
        for i in words.indices {
            let isLast = (i == words.count - 1)
            let hasTerminal = words[i].text.hasSuffix(".") || words[i].text.hasSuffix("?") || words[i].text.hasSuffix("!")
            let longPauseAfter = !isLast && (words[i + 1].startMs - words[i].endMs >= pauseSplitMs)
            if isLast || hasTerminal || longPauseAfter {
                utterances.append(startIdx..<(i + 1))
                startIdx = i + 1
            }
        }

        // 3. Compare adjacent utterances for restarted / aborted takes.
        var groupCounter = 0
        if utterances.count >= 2 {
            for uIdx in 0..<(utterances.count - 1) {
                let firstRange = utterances[uIdx]
                let secondRange = utterances[uIdx + 1]

                let firstTokens = words[firstRange]
                    .filter { !$0.isFiller }
                    .map { normalizedToken($0.text) }
                    .filter { !$0.isEmpty }
                let secondTokens = words[secondRange]
                    .filter { !$0.isFiller }
                    .map { normalizedToken($0.text) }
                    .filter { !$0.isEmpty }

                guard firstTokens.count >= 2, secondTokens.count >= 2 else { continue }

                // Check prefix match (e.g., "Hey everyone today..." restarted as "Hey everyone today I'll show...")
                let prefixLen = min(3, min(firstTokens.count, secondTokens.count))
                let matchingPrefix = zip(firstTokens.prefix(prefixLen), secondTokens.prefix(prefixLen))
                    .filter { $0 == $1 }
                    .count

                let firstSet = Set(firstTokens)
                let secondSet = Set(secondTokens)
                let overlapRatio = Double(firstSet.intersection(secondSet).count) / Double(max(1, firstSet.count))

                let firstEndsIncomplete = words[firstRange.upperBound - 1].isFiller ||
                    words[firstRange.upperBound - 1].text.hasSuffix("...") ||
                    firstTokens.count <= secondTokens.count

                if (matchingPrefix >= 2 || overlapRatio >= 0.65) && firstEndsIncomplete {
                    let groupId: String
                    if let existing = words[firstRange.lowerBound].takeGroupId {
                        groupId = existing
                    } else {
                        groupCounter += 1
                        groupId = "take_\(groupCounter)"
                    }
                    for i in firstRange {
                        words[i].takeGroupId = groupId
                        words[i].isBadTake = true
                    }
                    for i in secondRange {
                        words[i].takeGroupId = groupId
                    }
                }
            }
        }

        return words
    }
}

// MARK: - Local Audio RMS Silence Detector (AVAssetReader)

public enum VADSilenceDetector {
    /// Scans an audio/video file locally using AVAssetReader and returns silence intervals (ms)
    /// where RMS volume stays below `thresholdDB` for at least `minSilenceMs`.
    public static func detectSilences(
        in mediaURL: URL,
        thresholdDB: Float = -38.0,
        minSilenceMs: Int = 350,
        windowMs: Int = 20
    ) async throws -> [TimeRangeMs] {
        let asset = AVURLAsset(url: mediaURL)
        let audioTracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        var validTrack: AVAssetTrack?
        for candidate in audioTracks {
            let isEnabled = (try? await candidate.load(.isEnabled)) ?? true
            let timeRange = (try? await candidate.load(.timeRange)) ?? .zero
            if isEnabled && CMTimeCompare(timeRange.duration, .zero) > 0 {
                validTrack = candidate
                break
            }
        }
        guard let track = validTrack else { return [] }

        let reader = try AVAssetReader(asset: asset)
        let sampleRate = 16_000
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return [] }
        reader.add(output)
        guard reader.startReading() else { return [] }

        let samplesPerWindow = max(1, (sampleRate * windowMs) / 1000)
        var pendingSamples: [Float] = []
        pendingSamples.reserveCapacity(samplesPerWindow * 4)

        var windowIndex = 0
        var silenceStartMs: Int?
        var silences: [TimeRangeMs] = []

        while reader.status == .reading, let sampleBuffer = output.copyNextSampleBuffer() {
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            var lengthAtOffset = 0
            var totalLength = 0
            var dataPointer: UnsafeMutablePointer<Int8>?
            let status = CMBlockBufferGetDataPointer(
                blockBuffer,
                atOffset: 0,
                lengthAtOffsetOut: &lengthAtOffset,
                totalLengthOut: &totalLength,
                dataPointerOut: &dataPointer
            )
            guard status == kCMBlockBufferNoErr, let ptr = dataPointer, totalLength > 0 else { continue }

            let floatCount = totalLength / MemoryLayout<Float>.size
            ptr.withMemoryRebound(to: Float.self, capacity: floatCount) { floatPtr in
                let buffer = UnsafeBufferPointer(start: floatPtr, count: floatCount)
                pendingSamples.append(contentsOf: buffer)
            }

            while pendingSamples.count >= samplesPerWindow {
                var sumSquares: Float = 0
                for i in 0..<samplesPerWindow {
                    let s = pendingSamples[i]
                    sumSquares += s * s
                }
                pendingSamples.removeFirst(samplesPerWindow)

                let rms = sqrt(sumSquares / Float(samplesPerWindow))
                let db: Float = rms > 1e-7 ? 20.0 * log10(rms) : -120.0
                let currentMs = windowIndex * windowMs
                windowIndex += 1

                if db < thresholdDB {
                    if silenceStartMs == nil {
                        silenceStartMs = currentMs
                    }
                } else if let start = silenceStartMs {
                    if currentMs - start >= minSilenceMs {
                        silences.append(TimeRangeMs(startMs: start, endMs: currentMs))
                    }
                    silenceStartMs = nil
                }
            }
        }

        if let start = silenceStartMs {
            let endMs = windowIndex * windowMs
            if endMs - start >= minSilenceMs {
                silences.append(TimeRangeMs(startMs: start, endMs: endMs))
            }
        }

        return silences
    }
}
