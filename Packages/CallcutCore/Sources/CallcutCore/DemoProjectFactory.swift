import Foundation

/// Generates a realistic creator talking-head sample project (with bad takes, fillers, and pauses)
/// for instant onboarding, testing, and SwiftUI previews.
public enum DemoProjectFactory {
    public static func makeSampleCreatorProject(mediaURL: URL? = nil) -> CallcutProject {
        let entries: [(text: String, startMs: Int, endMs: Int, filler: Bool, takeGroup: String?, badTake: Bool)] = [
            // Aborted Take 1
            ("Hey", 200, 420, false, "intro", true),
            ("everyone,", 430, 820, false, "intro", true),
            ("um,", 860, 1180, true, "intro", true),
            ("today", 1220, 1520, false, "intro", true),
            ("I", 1540, 1650, false, "intro", true),
            ("wanted", 1670, 2020, false, "intro", true),
            ("to", 2040, 2180, false, "intro", true),
            ("uh...", 2220, 2650, true, "intro", true),
            // Clean Take 2 (after 950ms pause)
            ("Hey", 3600, 3820, false, "intro", false),
            ("everyone,", 3840, 4240, false, "intro", false),
            ("today", 4260, 4580, false, "intro", false),
            ("I'll", 4600, 4800, false, "intro", false),
            ("show", 4820, 5060, false, "intro", false),
            ("you", 5080, 5240, false, "intro", false),
            ("how", 5260, 5480, false, "intro", false),
            ("we", 5500, 5660, false, "intro", false),
            ("grew", 5680, 5940, false, "intro", false),
            ("to", 5960, 6100, false, "intro", false),
            ("$50k", 6120, 6540, false, "intro", false),
            ("MRR", 6560, 6960, false, "intro", false),
            ("in", 6980, 7120, false, "intro", false),
            ("90", 7140, 7420, false, "intro", false),
            ("days.", 7440, 7880, false, "intro", false),
            // Second paragraph with filler + long silence
            ("Um,", 8850, 9150, true, nil, false),
            ("most", 9200, 9460, false, nil, false),
            ("creators", 9480, 9920, false, nil, false),
            ("waste", 9940, 10240, false, nil, false),
            ("four", 10260, 10520, false, nil, false),
            ("hours", 10540, 10880, false, nil, false),
            ("dragging", 10900, 11340, false, nil, false),
            ("clips", 11360, 11680, false, nil, false),
            ("on", 11700, 11840, false, nil, false),
            ("a", 11860, 11960, false, nil, false),
            ("timeline.", 11980, 12520, false, nil, false),
            // Third paragraph (strong closer)
            ("With", 13100, 13340, false, nil, false),
            ("Callcut,", 13360, 13840, false, nil, false),
            ("you", 13860, 14020, false, nil, false),
            ("just", 14040, 14280, false, nil, false),
            ("speak", 14300, 14640, false, nil, false),
            ("your", 14660, 14860, false, nil, false),
            ("edits", 14880, 15220, false, nil, false),
            ("and", 15240, 15400, false, nil, false),
            ("export", 15420, 15820, false, nil, false),
            ("in", 15840, 15980, false, nil, false),
            ("minutes.", 16000, 16560, false, nil, false),
        ]

        let words = entries.enumerated().map { index, item in
            TranscriptWord(
                id: String(format: "w_%04d", index + 1),
                text: item.text,
                startMs: item.startMs,
                endMs: item.endMs,
                confidence: 0.97,
                isFiller: item.filler,
                takeGroupId: item.takeGroup,
                isBadTake: item.badTake
            )
        }

        let media = MediaReference(
            fileName: mediaURL?.lastPathComponent ?? "founder_launch_raw.mov",
            localPath: mediaURL?.path ?? "",
            durationMs: 17_000,
            width: 1920,
            height: 1080,
            fps: 30.0
        )

        return CallcutProject(
            name: "Founder Launch Demo",
            media: media,
            words: words,
            stylePreset: .founderMinimal,
            aspectRatio: .landscape16x9,
            cleanupTightness: .snappy,
            captionsEnabled: true
        )
    }
}
