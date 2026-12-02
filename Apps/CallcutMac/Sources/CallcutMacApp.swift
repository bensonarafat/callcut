import SwiftUI
import AppKit
import CallcutCore
import CallcutVideoGen
import CallcutDesignSystem

@main
struct CallcutLauncher {
    @MainActor
    static func main() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["CALLCUT_VERIFY_PLIST"] != nil {
            let speech = Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil
            let mic = Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil
            let bundleId = Bundle.main.bundleIdentifier ?? "nil"
            print("bundleId=\(bundleId) speech=\(speech) mic=\(mic)")
            return
        }
        if let snapshotPath = ProcessInfo.processInfo.environment["CALLCUT_SNAPSHOT"] {
            SnapshotRenderer.renderHome(to: URL(fileURLWithPath: snapshotPath))
            return
        }
        if let editorSnapshotPath = ProcessInfo.processInfo.environment["CALLCUT_EDITOR_SNAPSHOT"] {
            SnapshotRenderer.renderEditor(to: URL(fileURLWithPath: editorSnapshotPath))
            return
        }
        if let blankSnapshotPath = ProcessInfo.processInfo.environment["CALLCUT_BLANK_SNAPSHOT"] {
            SnapshotRenderer.renderBlankProject(to: URL(fileURLWithPath: blankSnapshotPath))
            return
        }
        if let mediaSnapshotPath = ProcessInfo.processInfo.environment["CALLCUT_MEDIA_SNAPSHOT"] {
            let isStrip = ProcessInfo.processInfo.environment["CALLCUT_MEDIA_MODE"] == "filmstrip"
            SnapshotRenderer.renderMediaBin(to: URL(fileURLWithPath: mediaSnapshotPath), mode: isStrip ? .filmstrip : .grid)
            return
        }
        if let genSnapshotPath = ProcessInfo.processInfo.environment["CALLCUT_GENERATE_SNAPSHOT"] {
            SnapshotRenderer.renderGenerateStudio(to: URL(fileURLWithPath: genSnapshotPath))
            return
        }
        #endif
        CallcutMacApp.main()
    }
}

final class CallcutAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare SwiftPM executable so the window comes to the
        // front, shows in the Dock and accepts keyboard focus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

struct CallcutMacApp: App {
    @NSApplicationDelegateAdaptor(CallcutAppDelegate.self) private var appDelegate
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup("Callcut") {
            CallcutRootView(app: app)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Project from Video…") { app.createProject() }
                    .keyboardShortcut("n", modifiers: .command)
                Button("Open Demo Project") { app.openDemo() }
                Divider()
                Button("Back to Home") { app.goHome() }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
                    .disabled(app.route == .home)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { app.studio?.undo() }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(!(app.studio?.history.canUndo ?? false))
                Button("Redo") { app.studio?.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!(app.studio?.history.canRedo ?? false))
            }
        }
    }
}

struct CallcutRootView: View {
    @Bindable var app: AppModel

    var body: some View {
        Group {
            switch app.route {
            case .home:
                HomeView(app: app)
            case .studio:
                if let vm = app.studio {
                    StudioContentView(vm: vm, onGoHome: { app.goHome() }, initialLeftTab: app.preferredLeftTab)
                } else {
                    HomeView(app: app)
                }
            }
        }
        .frame(minWidth: 1120, minHeight: 720)
        .preferredColorScheme(.dark)
    }
}

#if DEBUG
@MainActor
enum SnapshotRenderer {
    static func renderHome(to url: URL) {
        let model = AppModel()
        if ProcessInfo.processInfo.environment["CALLCUT_DEMO_UPLOADS"] != nil {
            let demoFiles = makeDemoUploadFiles()
            let rootView = HomeView(
                app: model,
                initialPrompt: "Tell me how I can create a first cut using my media",
                initialAttachedFiles: demoFiles
            )
            render(view: rootView, size: NSSize(width: 1280, height: 820), to: url)
            return
        }
        let rootView = HomeView(app: model)
        render(view: rootView, size: NSSize(width: 1280, height: 820), to: url)
    }

    private static func makeDemoUploadFiles() -> [URL] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("callcut_demo_uploads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        func writeTilePNG(name: String, bg: (CGFloat, CGFloat, CGFloat), accent: (CGFloat, CGFloat, CGFloat)) -> URL {
            let fileURL = dir.appendingPathComponent(name)
            let img = NSImage(size: NSSize(width: 180, height: 180))
            img.lockFocus()
            NSColor(red: bg.0, green: bg.1, blue: bg.2, alpha: 1).setFill()
            NSBezierPath(rect: NSRect(x: 0, y: 0, width: 180, height: 180)).fill()
            NSColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 34, y: 34, width: 112, height: 112)).fill()
            img.unlockFocus()
            if let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: fileURL)
            }
            return fileURL
        }

        let img1 = writeTilePNG(name: "logo_dark.png", bg: (0.04, 0.04, 0.05), accent: (0.682, 0.859, 0.286))
        let img2 = writeTilePNG(name: "logo_cream.png", bg: (0.96, 0.92, 0.82), accent: (0.95, 0.56, 0.14))
        let mov = dir.appendingPathComponent("clip_01.mov")
        if !FileManager.default.fileExists(atPath: mov.path) {
            FileManager.default.createFile(atPath: mov.path, contents: Data())
        }
        return [img1, img2, mov]
    }

    static func renderEditor(to url: URL) {
        let vm = StudioViewModel()
        var demo = DemoProjectFactory.makeSampleCreatorProject()
        let v2 = ProjectMediaAsset(fileName: "MUSE DRESS SET ✨ SOLD — WHATSAPP.mp4", localPath: "/tmp/v2.mp4", kind: .video, durationMs: 24_000)
        let img = ProjectMediaAsset(fileName: "HYT_3JRakAAFXUU.jpeg", localPath: "/tmp/chart.jpeg", kind: .image, durationMs: 5_500)
        demo.media.fileName = "If-Life-Is-SnapYT.App.mp4"
        demo.media.durationMs = 22_700
        demo.words = []
        demo.mediaAssets = [
            ProjectMediaAsset(fileName: demo.media.fileName, localPath: "/tmp/v1.mp4", kind: .video, durationMs: 22_700),
            v2, img
        ]
        demo.appendedVideos = [
            TimelineClipOverlay(assetId: v2.id, fileName: v2.fileName, localPath: v2.localPath, kind: .video, outputStartMs: 0, durationMs: 24_000)
        ]
        demo.imageOverlays = [
            TimelineClipOverlay(assetId: img.id, fileName: img.fileName, localPath: img.localPath, kind: .image, outputStartMs: 0, durationMs: 5_500)
        ]
        vm.mediaURL = URL(fileURLWithPath: "/tmp/v1.mp4")
        vm.history.replaceProject(demo, summary: "Stacked Multi-Track Timeline")
        vm.compiledTimeline = TimelineCompiler.compile(demo)
        vm.currentTimeMs = 0
        vm.statusMessage = "3 stacked tracks ready"
        let rootView = StudioContentView(vm: vm, onGoHome: {}, initialLeftTab: .media)
        render(view: rootView, size: NSSize(width: 1280, height: 820), to: url)
    }

    static func renderBlankProject(to url: URL) {
        let vm = StudioViewModel()
        let blank = CallcutProject(
            name: "1202",
            media: MediaReference(fileName: "", localPath: "", durationMs: 0),
            mediaAssets: [
                ProjectMediaAsset(fileName: "If-Life-Is-SnapYT.App.mp4", localPath: "/tmp/v1.mp4", kind: .video, durationMs: 23_000),
                ProjectMediaAsset(fileName: "MUSE_DRESS_SET.mp4", localPath: "/tmp/v2.mp4", kind: .video, durationMs: 24_000),
                ProjectMediaAsset(fileName: "HYT_3JRakAAFXUU.jpeg", localPath: "/tmp/img.jpeg", kind: .image, durationMs: 4_000),
            ]
        )
        vm.history.replaceProject(blank, summary: "Created blank project")
        vm.compiledTimeline = TimelineCompiler.compile(blank)
        vm.statusMessage = "Drag material onto the timeline to start"
        let rootView = StudioContentView(vm: vm, onGoHome: {}, initialLeftTab: .media)
        render(view: rootView, size: NSSize(width: 1280, height: 820), to: url)
    }

    static func renderMediaBin(to url: URL, mode: MediaViewMode) {
        let vm = StudioViewModel()
        var demo = DemoProjectFactory.makeSampleCreatorProject()
        let v1 = ProjectMediaAsset(fileName: "If-Life-Is-SnapYT.App.mp4", localPath: "/tmp/v1.mp4", kind: .video, durationMs: 23_000)
        let v2 = ProjectMediaAsset(fileName: "MUSE_DRESS_SET_WHATSAPP.mp4", localPath: "/tmp/v2.mp4", kind: .video, durationMs: 24_000)
        let img = ProjectMediaAsset(fileName: "HYT_3JRakAAFXUU.jpeg", localPath: "/tmp/img.jpeg", kind: .image, durationMs: 4_000)
        let aud = ProjectMediaAsset(fileName: "ambient_lofi_beat.mp3", localPath: "/tmp/aud.mp3", kind: .audio, durationMs: 42_000)
        demo.mediaAssets = [v1, v2, img, aud]
        vm.history.replaceProject(demo, summary: "Loaded Media Bin Demo")
        vm.compiledTimeline = TimelineCompiler.compile(demo)
        let rootView = StudioContentView(vm: vm, onGoHome: {}, initialLeftTab: .media, initialMediaViewMode: mode)
        render(view: rootView, size: NSSize(width: 1280, height: 820), to: url)
    }

    static func renderGenerateStudio(to url: URL) {
        let vm = StudioViewModel()
        let demo = DemoProjectFactory.makeSampleCreatorProject()
        vm.history.replaceProject(demo, summary: "Unified Director Chat Demo")
        vm.compiledTimeline = TimelineCompiler.compile(demo)
        vm.selectChatModel(.seedance(.seedance2_5Free))
        let att = ChatAttachment(url: URL(fileURLWithPath: "/tmp/sneaker_hero.png"))
        vm.pendingAttachments = [att]
        let plan = ShotPromptDirector.plan(
            rawInstruction: "Slow camera push-in through wet neon streets at night, moody soundscape, 5s vertical",
            model: .seedance2_5Free,
            references: [GenerationReference(tag: "@frame1", role: .startFrame, localURL: att.url)],
            aspectRatio: .vertical9x16,
            durationSeconds: 5,
            resolution: .p480,
            generateNativeAudio: true
        )
        let take = GeneratedTake(
            request: plan.request,
            remoteJobId: "el_demo_01",
            status: .completed,
            localVideoPath: "/tmp/demo_take.mov",
            creditsCharged: 10,
            providerName: "Seedance 2.5 Free"
        )
        vm.chatMessages = [
            DirectorChatMessage(
                role: .user,
                text: "Start on my sneaker photo, slow camera push-in through wet neon streets at night, 5s vertical",
                modelLabel: "Seedance 2.5 Free",
                attachments: [att]
            ),
            DirectorChatMessage(
                role: .assistant,
                text: "Generated your 5s video with Seedance 2.5 Free.",
                modelLabel: "Seedance 2.5 Free",
                appliedTags: ["2.5 Free", "5s · 480p", "10 cr"],
                generatedTake: take
            ),
        ]
        vm.creditLedger = CreditLedgerSnapshot(balance: 10, starterGrant: 20, dailyCap: 10, isBYOK: false)
        let rootView = StudioContentView(vm: vm, onGoHome: {}, initialLeftTab: .director)
        render(view: rootView, size: NSSize(width: 1280, height: 820), to: url)
    }

    private static func render<V: View>(view: V, size: NSSize, to url: URL) {
        let appInstance = NSApplication.shared
        appInstance.setActivationPolicy(.prohibited)

        let wrapped = view
            .frame(width: size.width, height: size.height)
            .preferredColorScheme(.dark)

        let hostingView = NSHostingView(rootView: wrapped)
        hostingView.frame = NSRect(origin: .zero, size: size)
        hostingView.appearance = NSAppearance(named: .darkAqua)

        let window = NSWindow(
            contentRect: NSRect(origin: CGPoint(x: -4000, y: -4000), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hostingView
        window.layoutIfNeeded()
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        hostingView.layoutSubtreeIfNeeded()

        guard let rep = hostingView.bitmapImageRepForCachingDisplay(in: hostingView.bounds) else {
            FileHandle.standardError.write(Data("Snapshot failed: no bitmap rep\n".utf8))
            return
        }
        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: url)
            print("Wrote snapshot to \(url.path)")
        }
    }
}
#endif
