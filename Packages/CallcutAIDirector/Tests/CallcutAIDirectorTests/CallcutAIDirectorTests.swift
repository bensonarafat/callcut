import Foundation
import Testing
@testable import CallcutAIDirector
import CallcutCore

@Suite("CallcutAIDirector Provider-Agnostic Engine")
struct CallcutAIDirectorTests {

    @Test("PatchJSONExtractor unwraps markdown-fenced LLM responses cleanly")
    func testMarkdownWrappedJSONExtraction() throws {
        let llmOutput = """
        Sure! Here is your edit patch:
        ```json
        {
          "summary": "Zoom on revenue stat and pop up badge",
          "operations": [
            { "op": "addZoom", "startWordId": "w_0018", "endWordId": "w_0021", "scale": 1.18, "easing": "springSmooth" },
            { "op": "addCallout", "atWordId": "w_0019", "durationWords": 3, "text": "$50k MRR", "style": "statBadge" }
          ]
        }
        ```
        """
        let patch = try PatchJSONExtractor.decode(from: llmOutput)
        #expect(patch.operations.count == 2)
        #expect(patch.summary.contains("Zoom"))
    }

    @Test("DirectorContextPacker restricts live voice commands to a tight +-30s playhead window")
    func testLiveVoiceContextWindow() {
        var words: [TranscriptWord] = []
        for i in 0..<200 {
            let start = i * 1000
            words.append(TranscriptWord(
                id: String(format: "w_%04d", i + 1),
                text: "word\(i)",
                startMs: start,
                endMs: start + 800
            ))
        }
        let project = CallcutProject(
            name: "Long Talk",
            media: MediaReference(fileName: "talk.mov", localPath: "", durationMs: 200_000),
            words: words
        )
        let compiled = TimelineCompiler.compile(project)
        let req = DirectorRequest(
            instruction: "Zoom in here",
            mode: .liveVoice(playheadWordId: "w_0100"),
            project: project,
            compiledTimeline: compiled
        )

        let windowed = DirectorContextPacker.visibleWords(for: req, voiceWindowMs: 10_000)
        #expect(windowed.count < words.count)
        #expect(windowed.contains(where: { $0.id == "w_0100" }))
        #expect(!windowed.contains(where: { $0.id == "w_0001" }))
    }

    @Test("HeuristicLocalDirector handles voice & text edits offline with guardrails")
    func testLocalOfflineDirectorVoiceCommands() async throws {
        let project = DemoProjectFactory.makeSampleCreatorProject()
        let compiled = TimelineCompiler.compile(project)
        let service = AIDirectorService(configuration: AIDirectorConfiguration(provider: .localOffline))

        let req = DirectorRequest(
            instruction: "Clean up bad takes, zoom in 120% here, pop up text '$50k MRR', and switch to 9:16",
            mode: .liveVoice(playheadWordId: "w_0019"),
            project: project,
            compiledTimeline: compiled
        )

        let validation = try await service.direct(req)
        #expect(validation.rejectedCount == 0)
        #expect(validation.sanitizedPatch.operations.count == 4)

        let (updated, _) = ProjectReducer.apply(patch: validation.sanitizedPatch, to: project)
        #expect(updated.aspectRatio == .vertical9x16)
        #expect(updated.deletedWordIds.contains("w_0001"))
        #expect(updated.zooms.count == 1)
        #expect(updated.callouts.first?.text == "$50k MRR")
    }

    @Test("Cloud provider adapters construct valid requests for Gemini, OpenAI, and Anthropic")
    func testProviderRequestBuilders() throws {
        let project = DemoProjectFactory.makeSampleCreatorProject()
        let compiled = TimelineCompiler.compile(project)
        let req = DirectorRequest(
            instruction: "Tighten pacing",
            mode: .liveVoice(playheadWordId: "w_0010"),
            project: project,
            compiledTimeline: compiled
        )

        let gemini = GeminiDirectorProvider(config: AIDirectorConfiguration(provider: .gemini, apiKey: "test-key"))
        let gReq = try gemini.buildURLRequest(for: req)
        #expect(gReq.url?.absoluteString.contains("gemini-2.5-flash:generateContent") == true)

        let openai = OpenAICompatibleDirectorProvider(config: AIDirectorConfiguration(provider: .openAICompatible, apiKey: "test-key"))
        let oReq = try openai.buildURLRequest(for: req)
        #expect(oReq.url?.absoluteString.hasSuffix("/chat/completions") == true)
        #expect(oReq.value(forHTTPHeaderField: "Authorization") == "Bearer test-key")

        let anthropic = AnthropicDirectorProvider(config: AIDirectorConfiguration(provider: .anthropic, apiKey: "test-key"))
        let aReq = try anthropic.buildURLRequest(for: req)
        #expect(aReq.url?.absoluteString.hasSuffix("/messages") == true)
        #expect(aReq.value(forHTTPHeaderField: "x-api-key") == "test-key")
    }
}
