import Foundation
import AppKit
import UniformTypeIdentifiers
import CallcutCore
import CallcutAIDirector
import CallcutVideoGen

enum AppRoute: Equatable {
    case home
    case studio
}

enum SidebarPage: Hashable {
    case home
    case projects
    case library
    case you
    case store
}

/// What the creator asked for when starting a new project from the Home screen.
enum StartIntent: Equatable {
    case plain
    case generateVideo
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
    var preferredLeftTab: LeftToolTab = .director
    let library: ProjectLibrary
    private(set) var studio: StudioViewModel?

    var aiConfig = AIDirectorConfiguration(provider: .localOffline)
    var videoGenConfig = VideoGenConfiguration()
    var selectedChatModel: ChatModelSelection = .seedance(.seedance2_5Free)
    var showProviderSettings = false
    var showProSheet = false
    var homeErrorMessage: String?

    init(library: ProjectLibrary = ProjectLibrary()) {
        self.library = library
    }

    // MARK: - Starting Work

    /// Launches straight from the Home hero prompt composer (Agent or Editor mode) with optional
    /// uploaded reference files, target project, and selected model (Seedance 2.5 / 2.0 or Director).
    func launchFromHomeComposer(
        prompt: String,
        attachments: [URL],
        model: ChatModelSelection,
        targetProject: LibraryProject?,
        autoSubmit: Bool
    ) {
        selectedChatModel = model

        if let entry = targetProject, !entry.mediaMissing {
            do {
                let project = try library.loadProject(entry)
                let vm = makeStudio()
                vm.selectChatModel(model)
                route = .studio
                Task {
                    await vm.openProject(project, bundleURL: entry.bundleURL)
                    if !attachments.isEmpty {
                        vm.addAttachments(from: attachments)
                    }
                    let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                    if autoSubmit && (!trimmed.isEmpty || !attachments.isEmpty) {
                        vm.promptText = trimmed
                        await vm.submitTextPrompt()
                    } else if !trimmed.isEmpty {
                        vm.promptText = trimmed
                    }
                }
                return
            } catch {
                homeErrorMessage = "Couldn't open “\(entry.name)”: \(error.localizedDescription)"
            }
        }

        let vm = makeStudio()
        vm.selectChatModel(model)
        let formatter = DateFormatter()
        formatter.dateFormat = "MMdd"
        let defaultName = formatter.string(from: Date())
        let blankProject = CallcutProject(
            name: defaultName,
            media: MediaReference(fileName: "", localPath: "", durationMs: 0),
            stylePreset: .founderMinimal,
            aspectRatio: .landscape16x9
        )
        vm.history.replaceProject(blankProject, summary: "Created blank project")
        vm.compiledTimeline = TimelineCompiler.compile(blankProject)
        vm.attachBundle(library.newBundleURL(for: defaultName))
        library.reload()
        preferredLeftTab = .director
        route = .studio

        if !attachments.isEmpty {
            vm.addAttachments(from: attachments)
        }
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if autoSubmit && (!trimmed.isEmpty || !attachments.isEmpty) {
            vm.promptText = trimmed
            Task { await vm.submitTextPrompt() }
        } else if !trimmed.isEmpty {
            vm.promptText = trimmed
        }
    }

    /// Opens a blank Studio project immediately (so the timeline starts empty and ready to drag media in),
    /// or applies a quick intent when launched from a Home AI card.
    func createProject(intent: StartIntent = .plain) {
        let vm = makeStudio()
        let formatter = DateFormatter()
        formatter.dateFormat = "MMdd"
        let defaultName = formatter.string(from: Date())
        let blankProject = CallcutProject(
            name: defaultName,
            media: MediaReference(fileName: "", localPath: "", durationMs: 0),
            stylePreset: .founderMinimal,
            aspectRatio: .landscape16x9
        )
        vm.history.replaceProject(blankProject, summary: "Created blank project")
        vm.compiledTimeline = TimelineCompiler.compile(blankProject)
        vm.statusMessage = "Import media or drag files onto the timeline to start"
        vm.attachBundle(library.newBundleURL(for: defaultName))
        library.reload()
        preferredLeftTab = .director
        route = .studio

        switch intent {
        case .plain:
            break
        case .generateVideo:
            vm.selectChatModel(.seedance(.seedance2_5Free))
            vm.statusMessage = "Attach files and describe your video in chat!"
        case .prompt(let text):
            vm.promptText = text
        case .magicCleanup:
            vm.statusMessage = "Drag a video onto the timeline, then click Magic Cleanup."
        case .voiceDirector:
            vm.statusMessage = "Drag a video onto the timeline, press play, and hit Voice."
        case .reframeVertical:
            vm.setAspectRatio(.vertical9x16)
        case .stylePreset(let preset):
            vm.setStylePreset(preset)
        }
    }

    func startProject(from urls: [URL], intent: StartIntent) async {
        guard !urls.isEmpty else { return }
        let vm = makeStudio()
        route = .studio

        await vm.importMediaFiles(urls, addToTimeline: true)
        guard vm.mediaURL != nil || !vm.project.mediaAssets.isEmpty else { return }

        vm.attachBundle(library.newBundleURL(for: vm.project.name))
        library.reload()

        switch intent {
        case .plain:
            break
        case .generateVideo:
            vm.selectChatModel(.seedance(.seedance2_5Free))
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

    func startProject(from url: URL, intent: StartIntent) async {
        await startProject(from: [url], intent: intent)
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
            videoGenConfig = studio.videoGenConfig
            selectedChatModel = studio.selectedChatModel
            studio.tearDown()
        }
        studio = nil
        preferredLeftTab = .director
        route = .home
        library.reload()
    }

    private func makeStudio() -> StudioViewModel {
        studio?.tearDown()
        let vm = StudioViewModel()
        vm.aiConfig = aiConfig
        vm.videoGenConfig = videoGenConfig
        vm.selectChatModel(selectedChatModel)
        studio = vm
        return vm
    }
}
