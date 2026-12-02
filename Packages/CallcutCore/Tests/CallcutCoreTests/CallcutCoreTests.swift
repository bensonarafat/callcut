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

    @Test("Time-range cuts, trims, zooms, and callouts compile cleanly on clips without a transcript")
    func testTimeRangeEditsWithoutTranscript() throws {
        var project = CallcutProject(
            name: "Raw Clip",
            media: MediaReference(fileName: "raw.mp4", localPath: "", durationMs: 30_000),
            words: []
        )

        // Cut 5s..10s, add 120% zoom on 12s..16s, and add callout on 12s..15s
        let patch = TimelinePatch(
            summary: "Edit raw clip by timeframe",
            operations: [
                .cutTimeRange(startMs: 5_000, endMs: 10_000, reason: "Remove dead section"),
                .addTimeZoom(startMs: 12_000, endMs: 16_000, scale: 1.20, easing: .springSmooth),
                .addTimeCallout(startMs: 12_000, endMs: 15_000, text: "Wait for it", style: .statBadge),
            ]
        )
        let (updated, validation) = ProjectReducer.apply(patch: patch, to: project)
        #expect(validation.rejectedCount == 0)
        project = updated

        let compiled = TimelineCompiler.compile(project)
        #expect(compiled.segments.count == 2)
        #expect(compiled.totalOutputDurationMs == 25_000)
        #expect(compiled.zooms.count == 1)
        // 12s..16s in source maps to 7s..11s in output after removing 5s..10s
        #expect(compiled.zooms.first?.outputRangeMs == TimeRangeMs(startMs: 7_000, endMs: 11_000))
        #expect(compiled.callouts.count == 1)
        #expect(compiled.callouts.first?.text == "Wait for it")

        // Verify outputRange -> sourceRange round-trip across the post-cut segment
        let srcRange = compiled.sourceRange(forOutputRange: TimeRangeMs(startMs: 7_000, endMs: 11_000))
        #expect(srcRange == TimeRangeMs(startMs: 12_000, endMs: 16_000))

        // Trim to only 12s..16s source (keep only that 4-second highlight)
        let trimPatch = TimelinePatch(
            summary: "Keep only highlight",
            operations: [.trimToTimeRange(startMs: 12_000, endMs: 16_000, reason: "Trim to selection")]
        )
        let (trimmed, _) = ProjectReducer.apply(patch: trimPatch, to: project)
        let trimmedCompiled = TimelineCompiler.compile(trimmed)
        #expect(trimmedCompiled.totalOutputDurationMs == 4_000)

        // Ensure JSON & .callcut bundle persistence round-trip new time-range fields
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CallcutTimeRange_\(UUID().uuidString).callcut")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try ProjectStorage.save(project, to: tmpDir)
        let reloaded = try ProjectStorage.load(from: tmpDir)
        #expect(reloaded.deletedTimeRanges == project.deletedTimeRanges)
        #expect(reloaded.timeZooms == project.timeZooms)
        #expect(reloaded.timeCallouts == project.timeCallouts)
    }

    @Test("Multi-media assets and video/image/audio overlays add without replacing and persist cleanly")
    func testAdditiveMultiMediaAndOverlays() throws {
        var history = TimelineHistory(initialProject: CallcutProject(
            name: "Multi-Track Demo",
            media: MediaReference(fileName: "main.mp4", localPath: "/tmp/main.mp4", durationMs: 10_000)
        ))

        let broll = ProjectMediaAsset(fileName: "broll.mp4", localPath: "/tmp/broll.mp4", kind: .video, durationMs: 5_000)
        let img = ProjectMediaAsset(fileName: "chart.png", localPath: "/tmp/chart.png", kind: .image, durationMs: 3_000)
        let music = ProjectMediaAsset(fileName: "beat.mp3", localPath: "/tmp/beat.mp3", kind: .audio, durationMs: 15_000)

        history.apply(TimelinePatch(
            summary: "Add video, image, and audio",
            operations: [
                .addMediaAsset(asset: broll),
                .addMediaAsset(asset: img),
                .addMediaAsset(asset: music),
                .addTimelineOverlay(overlay: TimelineClipOverlay(assetId: broll.id, fileName: broll.fileName, localPath: broll.localPath, kind: .video, outputStartMs: 10_000, durationMs: 5_000)),
                .addTimelineOverlay(overlay: TimelineClipOverlay(assetId: img.id, fileName: img.fileName, localPath: img.localPath, kind: .image, outputStartMs: 2_000, durationMs: 3_000)),
                .addTimelineOverlay(overlay: TimelineClipOverlay(assetId: music.id, fileName: music.fileName, localPath: music.localPath, kind: .audio, outputStartMs: 0, durationMs: 15_000, volume: 0.4)),
            ]
        ))

        #expect(history.current.mediaAssets.count == 3)
        #expect(history.current.appendedVideos.count == 1)
        #expect(history.current.imageOverlays.count == 1)
        #expect(history.current.audioOverlays.count == 1)

        let compiled = TimelineCompiler.compile(history.current)
        #expect(compiled.primaryOutputDurationMs == 10_000)
        #expect(compiled.totalOutputDurationMs == 15_000)

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CallcutMultiMedia_\(UUID().uuidString).callcut")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try ProjectStorage.save(history.current, to: tmpDir)
        let loaded = try ProjectStorage.load(from: tmpDir)
        #expect(loaded.mediaAssets.count == 3)
        #expect(loaded.appendedVideos.count == 1)
        #expect(loaded.imageOverlays.count == 1)
        #expect(loaded.audioOverlays.count == 1)
    }

    @Test("Deleting timeline clips (overlay patch + main-clip commit) is undoable")
    func testDeleteClipsUndoable() {
        var project = DemoProjectFactory.makeSampleCreatorProject()
        let overlay = TimelineClipOverlay(
            assetId: UUID(),
            fileName: "broll.mov",
            localPath: "/tmp/broll.mov",
            kind: .video,
            outputStartMs: 0,
            durationMs: 3000
        )
        project.appendedVideos = [overlay]
        var history = TimelineHistory(initialProject: project)

        history.apply(TimelinePatch(summary: "Delete overlay", operations: [.removeTimelineOverlay(id: overlay.id)]))
        #expect(history.current.appendedVideos.isEmpty)
        let undidOverlay = history.undo()
        #expect(undidOverlay)
        #expect(history.current.appendedVideos.count == 1)

        var cleared = history.current
        cleared.media = MediaReference(fileName: "", localPath: "", durationMs: 0)
        cleared.words = []
        history.commit(cleared, summary: "Deleted main clip")
        #expect(history.current.media.localPath.isEmpty)
        #expect(history.canUndo)
        let undidMain = history.undo()
        #expect(undidMain)
        #expect(history.current.media.localPath == project.media.localPath)
        #expect(history.current.words.count == project.words.count)
    }
}
