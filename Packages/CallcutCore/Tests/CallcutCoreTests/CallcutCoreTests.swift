import Foundation
import Testing
@testable import CallcutCore

@Suite("CallcutCore EDL & Compiler")
struct CallcutCoreTests {

    @Test("TimelineCompiler compiles kept words, cuts deleted ranges, and preserves breath padding")
    func testTimelineCompilationAndBreathPadding() {
        var project = DemoProjectFactory.makeSampleCreatorProject()
        let rawCompiled = TimelineCompiler.compile(project)
        #expect(rawCompiled.totalOutputDurationMs > 0)
        #expect(rawCompiled.wordOutputRanges.count == project.words.count)

        // Delete the aborted first take (w_0001...w_0008)
        let patch = TimelinePatch(
            summary: "Remove bad first take",
            operations: [
                .deleteWordRange(startWordId: "w_0001", endWordId: "w_0008", reason: "Aborted take")
            ]
        )
        let (updated, validation) = ProjectReducer.apply(patch: patch, to: project)
        project = updated

        #expect(validation.rejectedCount == 0)
        #expect(project.deletedWordIds.count == 8)

        let compiled = TimelineCompiler.compile(project)
        #expect(compiled.wordOutputRanges["w_0001"] == nil)
        #expect(compiled.wordOutputRanges["w_0009"] != nil)
        #expect(compiled.totalOutputDurationMs < rawCompiled.totalOutputDurationMs)
        #expect(compiled.timeSavedMs > 2500)

        // Check source/output round-trip mapping
        let outTime = compiled.wordOutputRanges["w_0009"]!.startMs
        let mappedSource = compiled.sourceTimeMs(forOutputTimeMs: outTime)
        #expect(mappedSource != nil)
        #expect(abs((mappedSource ?? 0) - 3600) <= 50)
    }

    @Test("PatchValidator rejects hallucinated word IDs and clamps excessive zoom scales")
    func testPatchValidatorGuardrails() {
        let project = DemoProjectFactory.makeSampleCreatorProject()
        let riskyPatch = TimelinePatch(
            summary: "AI patch with hallucinations",
            operations: [
                .deleteWordRange(startWordId: "w_9999", endWordId: "w_9998", reason: "Hallucinated"),
                .addZoom(startWordId: "w_0019", endWordId: "w_0020", scale: 3.5, easing: .snappy),
                .addCallout(atWordId: "w_0019", durationWords: 3, text: "   $50k MRR   ", style: .statBadge),
                .addCallout(atWordId: "w_0019", durationWords: 2, text: "   ", style: .statBadge),
            ]
        )

        let result = PatchValidator.validate(riskyPatch, against: project)
        #expect(result.rejectedCount == 2)
        #expect(result.sanitizedPatch.operations.count == 2)

        if case let .addZoom(_, _, scale, _) = result.sanitizedPatch.operations[0] {
            #expect(scale == PatchValidator.maxZoomScale)
        } else {
            Issue.record("Expected sanitized addZoom operation")
        }

        if case let .addCallout(_, _, text, _) = result.sanitizedPatch.operations[1] {
            #expect(text == "$50k MRR")
        } else {
            Issue.record("Expected sanitized addCallout operation")
        }
    }

    @Test("TimelineHistory supports atomic apply, undo, and redo")
    func testUndoRedoHistory() {
        let initial = DemoProjectFactory.makeSampleCreatorProject()
        var history = TimelineHistory(initialProject: initial)

        #expect(!history.canUndo)
        #expect(!history.canRedo)

        history.apply(TimelinePatch(
            summary: "Magic cleanup",
            operations: [.applyMagicCleanup(tightness: .tight, removeFillers: true, removeBadTakes: true)]
        ))

        #expect(history.canUndo)
        #expect(history.current.cleanupTightness == .tight)
        #expect(history.current.deletedWordIds.contains("w_0001")) // bad take
        #expect(history.current.deletedWordIds.contains("w_0024")) // filler "Um,"

        let didUndo = history.undo()
        #expect(didUndo)
        #expect(history.canRedo)
        #expect(history.current.deletedWordIds.isEmpty)
        #expect(history.current.cleanupTightness == .snappy)

        let didRedo = history.redo()
        #expect(didRedo)
        #expect(history.current.deletedWordIds.contains("w_0024"))
    }

    @Test("TimelinePatch round-trips cleanly through JSON")
    func testPatchJSONCodable() throws {
        let rawJSON = """
        {
          "summary": "Cut bad take and add stat callout",
          "operations": [
            { "op": "deleteWordRange", "startWordId": "w_0001", "endWordId": "w_0008", "reason": "false start" },
            { "op": "addZoom", "startWordId": "w_0018", "endWordId": "w_0022", "scale": 1.15, "easing": "springSmooth" },
            { "op": "addCallout", "atWordId": "w_0019", "durationWords": 3, "text": "$50k MRR", "style": "statBadge" },
            { "op": "setAspectRatio", "aspectRatio": "9:16" }
          ]
        }
        """
        let data = try #require(rawJSON.data(using: .utf8))
        let decoded = try JSONDecoder().decode(TimelinePatch.self, from: data)
        #expect(decoded.operations.count == 4)

        let encoded = try JSONEncoder().encode(decoded)
        let redecoded = try JSONDecoder().decode(TimelinePatch.self, from: encoded)
        #expect(redecoded == decoded)
    }

    @Test("ProjectStorage saves and reloads .callcut bundles cleanly")
    func testProjectStorageRoundTrip() throws {
        var project = DemoProjectFactory.makeSampleCreatorProject()
        project.deletedWordIds.insert("w_0001")
        project.zooms.append(ZoomEffect(startWordId: "w_0018", endWordId: "w_0022", scale: 1.16))
        project.callouts.append(CalloutOverlay(atWordId: "w_0019", durationWords: 3, text: "$50k MRR"))

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CallcutTest_\(UUID().uuidString).callcut")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        try ProjectStorage.save(project, to: tmpDir)
        let loaded = try ProjectStorage.load(from: tmpDir)

        #expect(loaded.id == project.id)
        #expect(loaded.name == project.name)
        #expect(loaded.words.count == project.words.count)
        #expect(loaded.deletedWordIds == project.deletedWordIds)
        #expect(loaded.zooms == project.zooms)
        #expect(loaded.callouts == project.callouts)
    }
}
