import Foundation
import Testing
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import CallcutVideoGen
import CallcutCore

@Suite("CallcutVideoGen Seedance & ElevenLabs Engine")
struct CallcutVideoGenTests {

    @Test("Tier guardrails clamp duration, resolution, End Frame, and Voice Lock per Seedance tier")
    func testTierGuardrails() {
        let refs: [GenerationReference] = [
            GenerationReference(tag: "@frame1", role: .startFrame, localURL: URL(fileURLWithPath: "/tmp/start.jpg")),
            GenerationReference(tag: "@end", role: .endFrame, localURL: URL(fileURLWithPath: "/tmp/end.jpg")),
            GenerationReference(tag: "@product", role: .subjectCharacter, localURL: URL(fileURLWithPath: "/tmp/shoe.jpg")),
            GenerationReference(tag: "@style", role: .styleGuide, localURL: URL(fileURLWithPath: "/tmp/mood.jpg")),
            GenerationReference(tag: "@voice", role: .voiceOrAudio, localURL: URL(fileURLWithPath: "/tmp/voice.wav")),
        ]

        let req20 = ShotGenerationRequest(
            model: .seedance2_0Free,
            rawUserInstruction: "Spin around sneaker for 12 seconds",
            references: refs,
            aspectRatio: .vertical9x16,
            durationSeconds: 12,
            resolution: .p1080,
            elevenLabsVoiceId: "voice_abc"
        )
        let (clamped20, warnings20) = req20.clampedToTier()
        #expect(clamped20.durationSeconds == 5)
        #expect(clamped20.resolution == .p480)
        #expect(!clamped20.references.contains(where: { $0.role == .endFrame }))
        #expect(clamped20.elevenLabsVoiceId == nil)
        #expect(clamped20.references.count <= 3)
        #expect(warnings20.count >= 3)

        let req25Free = ShotGenerationRequest(
            model: .seedance2_5Free,
            rawUserInstruction: "Morph start to end frame",
            references: refs,
            aspectRatio: .vertical9x16,
            durationSeconds: 15,
            resolution: .p1080,
            elevenLabsVoiceId: "voice_abc"
        )
        let (clamped25Free, _) = req25Free.clampedToTier()
        #expect(clamped25Free.durationSeconds == 5)
        #expect(clamped25Free.resolution == .p480)
        #expect(clamped25Free.references.contains(where: { $0.role == .endFrame }))
        #expect(clamped25Free.elevenLabsVoiceId == "voice_abc")
        #expect(clamped25Free.references.count == 4)

        let reqPro = ShotGenerationRequest(
            model: .seedance2_5Pro,
            rawUserInstruction: "20s continuous hero shot",
            references: refs,
            aspectRatio: .landscape16x9,
            durationSeconds: 20,
            resolution: .p1080,
            elevenLabsVoiceId: "voice_abc"
        )
        let (clampedPro, warningsPro) = reqPro.clampedToTier()
        #expect(clampedPro.durationSeconds == 20)
        #expect(clampedPro.resolution == .p1080)
        #expect(clampedPro.references.count == 5)
        #expect(warningsPro.isEmpty)
    }

    @Test("ShotPromptDirector binds reference handles, parses speech hints, and handles Voice-Revise")
    func testShotPromptDirectorAndRevision() {
        let refs = [
            GenerationReference(tag: "@frame1", role: .startFrame, localURL: URL(fileURLWithPath: "/tmp/sneaker.png")),
            GenerationReference(tag: "@end", role: .endFrame, localURL: URL(fileURLWithPath: "/tmp/neon.png")),
        ]
        let plan = ShotPromptDirector.plan(
            rawInstruction: "Start on my sneaker photo, slow camera push-in through wet neon streets at night, 5 seconds vertical",
            model: .seedance2_5Free,
            references: refs,
            aspectRatio: .landscape16x9,
            durationSeconds: 4,
            resolution: .p480,
            generateNativeAudio: true
        )
        #expect(plan.request.aspectRatio == .vertical9x16)
        #expect(plan.request.durationSeconds == 5)
        #expect(plan.boundReferenceTags.contains("@frame1"))
        #expect(plan.boundReferenceTags.contains("@end"))
        #expect(plan.request.enhancedPrompt.contains("@frame1"))
        #expect(plan.request.enhancedPrompt.contains("@end"))
        #expect(plan.estimatedCredits == 10)
        #expect(plan.sfxPrompt.lowercased().contains("rain"))

        let revised = ShotPromptDirector.revise(previous: plan.request, revisionInstruction: "Slower camera, warmer light", isBYOK: true)
        #expect(revised.estimatedCredits == 0)
        #expect(revised.request.enhancedPrompt.lowercased().contains("warmer"))
        #expect(revised.lightingMood.lowercased().contains("golden-hour"))
    }

    @Test("ElevenLabsVideoGenProvider builds valid Flows API payload with Seedance model ID and references")
    func testElevenLabsPayloadBuilder() {
        let config = VideoGenConfiguration(
            backend: .elevenLabsBYOK,
            elevenLabsApiKey: "xi_test_key",
            defaultElevenLabsVoiceId: "voice_123"
        )
        let ref = GenerationReference(
            tag: "@frame1",
            role: .startFrame,
            localURL: URL(fileURLWithPath: "/tmp/nonexistent.jpg"),
            remoteURL: URL(string: "https://cdn.callcut.app/refs/start.jpg")
        )
        let req = ShotGenerationRequest(
            model: .seedance2_5Pro,
            rawUserInstruction: "Hero reveal",
            enhancedPrompt: "Hero reveal anchored on @frame1.",
            references: [ref],
            aspectRatio: .vertical9x16,
            durationSeconds: 10,
            resolution: .p1080,
            generateNativeAudio: true
        )

        let payload = ElevenLabsVideoGenProvider.buildCreatePayload(request: req, configuration: config)
        #expect(payload["model_id"] as? String == "bytedance-seedance-v2.5")
        #expect(payload["aspect_ratio"] as? String == "9:16")
        #expect(payload["duration_seconds"] as? Int == 10)
        #expect(payload["resolution"] as? String == "1080p")
        #expect(payload["start_frame"] as? String == "https://cdn.callcut.app/refs/start.jpg")
        #expect(payload["voice_id"] as? String == "voice_123")
    }

    @Test("MockLocalVideoGenProvider renders real playable preview video, SFX, deducts credits, and persists cache")
    func testMockLocalProviderEndToEnd() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CallcutVideoGenTest_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        // Create a tiny real PNG reference image for Start Frame
        let refURL = tmpDir.appendingPathComponent("start_frame.png")
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(red: 0.68, green: 0.86, blue: 0.29, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        let cg = try #require(ctx.makeImage())
        let dest = try #require(CGImageDestinationCreateWithURL(refURL as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cg, nil)
        #expect(CGImageDestinationFinalize(dest))

        let provider = MockLocalVideoGenProvider(initialCredits: 20)
        let ref = GenerationReference(tag: "@frame1", role: .startFrame, localURL: refURL)
        let plan = ShotPromptDirector.plan(
            rawInstruction: "Slow dolly in on @frame1",
            model: .seedance2_5Free,
            references: [ref],
            aspectRatio: .landscape16x9,
            durationSeconds: 5,
            resolution: .p480,
            generateNativeAudio: true
        )

        let take = try await provider.generateVideo(
            request: plan.request,
            cacheDirectory: tmpDir,
            revisionOfTakeId: nil,
            onStatus: { _ in }
        )

        #expect(take.status == .completed)
        #expect(take.creditsCharged == 10)
        let videoURL = try #require(take.localVideoURL)
        #expect(FileManager.default.fileExists(atPath: videoURL.path))

        let balanceAfter = await provider.fetchCreditBalance()
        #expect(balanceAfter.balance == 10)

        let sfxURL = try await provider.generateSFX(prompt: "rain night ambience", durationSeconds: 2.0, cacheDirectory: tmpDir)
        #expect(FileManager.default.fileExists(atPath: sfxURL.path))

        GeneratedMediaCache.saveTakes([take], to: tmpDir)
        let reloaded = GeneratedMediaCache.loadTakes(from: tmpDir)
        #expect(reloaded.count == 1)
        #expect(reloaded.first?.id == take.id)
    }
}
