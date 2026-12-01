import Foundation
import AppKit
import UniformTypeIdentifiers
import CallcutCore
import CallcutAIDirector

enum AppRoute: Equatable {
    case home
    case studio
}

enum SidebarPage: Hashable {
    case home
    case library
    case presets
}

/// What the creator asked for when starting a new project from the Home screen.
enum StartIntent: Equatable {
    case plain
    case prompt(String)
    case magicCleanup
    case voiceDirector
    case reframeVertical
    case stylePreset(StylePreset)
}

/// Top-level app state: routes between the Home launcher and the editing Studio.
@Observable
@MainActor
final class AppModel {
    var route: AppRoute = .home
    var sidebarPage: SidebarPage = .home
    let library: ProjectLibrary
    private(set) var studio: StudioViewModel?

    var aiConfig = AIDirectorConfiguration(provider: .localOffline)
    var showProviderSettings = false
    var showProSheet = false
    var homeErrorMessage: String?

    init(library: ProjectLibrary = ProjectLibrary()) {
        self.library = library
    }

    // MARK: - Starting Work

    /// Shows the video picker, then imports the chosen clip into a new saved project.
    func createProject(intent: StartIntent = .plain) {
        let panel = NSOpenPanel()
        panel.title = "Choose a video to edit"
        panel.prompt = "Create Project"
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await startProject(from: url, intent: intent) }
    }

    func startProject(from url: URL, intent: StartIntent) async {
        let vm = makeStudio()
        route = .studio

        let imported = await vm.importVideo(from: url)
        guard imported else { return }

        vm.attachBundle(library.newBundleURL(for: vm.project.name))
        library.reload()

        switch intent {
        case .plain:
            break
        case .prompt(let text):
            await vm.submitTextPrompt(text)
        case .magicCleanup:
            vm.runMagicCleanup(tightness: .snappy)
        case .voiceDirector:
            vm.statusMessage = "Press play, then hit Voice Director and speak your edit."
        case .reframeVertical:
            vm.setAspectRatio(.vertical9x16)
        case .stylePreset(let preset):
            vm.setStylePreset(preset)
        }
    }

    func open(_ entry: LibraryProject) {
        guard !entry.mediaMissing else {
            homeErrorMessage = "The source video for “\(entry.name)” can't be found at \(entry.mediaPath). Move it back or re-import it."
            return
        }
        do {
            let project = try library.loadProject(entry)
            let vm = makeStudio()
            route = .studio
            Task { await vm.openProject(project, bundleURL: entry.bundleURL) }
        } catch {
            homeErrorMessage = "Couldn't open “\(entry.name)”: \(error.localizedDescription)"
        }
    }

    func openDemo() {
        let vm = makeStudio()
        route = .studio
        Task { await vm.loadInteractiveDemo() }
    }

    func goHome() {
        if let studio {
            aiConfig = studio.aiConfig
            studio.tearDown()
        }
        studio = nil
        route = .home
        library.reload()
    }

    private func makeStudio() -> StudioViewModel {
        studio?.tearDown()
        let vm = StudioViewModel()
        vm.aiConfig = aiConfig
        studio = vm
        return vm
    }
}
