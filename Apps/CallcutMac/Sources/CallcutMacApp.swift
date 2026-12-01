import SwiftUI
import AppKit
import CallcutCore
import CallcutDesignSystem

@main
struct CallcutLauncher {
    @MainActor
    static func main() {
        #if DEBUG
        if let snapshotPath = ProcessInfo.processInfo.environment["CALLCUT_SNAPSHOT"] {
            SnapshotRenderer.renderHome(to: URL(fileURLWithPath: snapshotPath))
            return
        }
        if let editorSnapshotPath = ProcessInfo.processInfo.environment["CALLCUT_EDITOR_SNAPSHOT"] {
            SnapshotRenderer.renderEditor(to: URL(fileURLWithPath: editorSnapshotPath))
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
                    StudioContentView(vm: vm, onGoHome: { app.goHome() })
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
        let rootView = HomeView(app: model)
        render(view: rootView, size: NSSize(width: 1280, height: 820), to: url)
    }

    static func renderEditor(to url: URL) {
        let vm = StudioViewModel()
        let demo = DemoProjectFactory.makeSampleCreatorProject()
        vm.history.replaceProject(demo, summary: "Loaded Founder Launch Demo")
        vm.compiledTimeline = TimelineCompiler.compile(demo)
        vm.statusMessage = "Demo ready — click words or speak/type an edit"
        let rootView = StudioContentView(vm: vm, onGoHome: {})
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
