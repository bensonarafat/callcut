import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CallcutCore
import CallcutAIDirector
import CallcutVideoGen
import CallcutDesignSystem

// MARK: - Minimal Dark Studio Palette (Refined Obsidian + #AEDB49 Primary)

private enum HomePalette {
    static let canvas = Color(red: 0.082, green: 0.082, blue: 0.086)          // #151516
    static let sidebar = Color(red: 0.070, green: 0.070, blue: 0.074)         // #121213
    static let surface = Color(red: 0.141, green: 0.141, blue: 0.149)         // #242426
    static let composerTop = Color(red: 0.172, green: 0.172, blue: 0.180)     // #2C2C2E
    static let composerBottom = Color(red: 0.110, green: 0.110, blue: 0.118)  // #1C1C1E
    static let pill = Color(red: 0.149, green: 0.149, blue: 0.157)            // #262628
    static let pillActive = Color(red: 0.220, green: 0.220, blue: 0.231)      // #38383B
    static let hairline = Color.white.opacity(0.07)
    static let primary = Color(red: 0.682, green: 0.859, blue: 0.286)         // #AEDB49
    static let primaryBright = Color(red: 0.765, green: 0.918, blue: 0.392)   // #C3EA64
    static let textPrimary = Color.white.opacity(0.94)
    static let textSecondary = Color.white.opacity(0.58)
    static let textMuted = Color.white.opacity(0.38)
}

private enum ComposerMode: String, CaseIterable {
    case agent = "Agent"
    case editor = "Editor"
}

private enum HomeBottomTab: String, CaseIterable, Identifiable {
    case store = "Store"
    case models = "Models"
    case projects = "Projects"
    case workflows = "Workflows"

    var id: String { rawValue }
}

// MARK: - Home Screen

struct HomeView: View {
    @Bindable var app: AppModel

    @State private var isSidebarVisible: Bool = true
    @State private var promptText: String
    @State private var attachedFiles: [URL]
    @State private var composerMode: ComposerMode = .agent

    init(
        app: AppModel,
        initialPrompt: String = "",
        initialAttachedFiles: [URL] = []
    ) {
        self.app = app
        _promptText = State(initialValue: initialPrompt)
        _attachedFiles = State(initialValue: initialAttachedFiles)
    }
    @State private var selectedProject: LibraryProject? = nil
    @State private var bottomTab: HomeBottomTab = .store
    @State private var isSearchingBottom: Bool = false
    @State private var searchQuery: String = ""
    @State private var isPromptDropTargeted: Bool = false

    @State private var renamingEntry: LibraryProject?
    @State private var renameText: String = ""
    @State private var confirmingDelete: LibraryProject?

    var body: some View {
        HStack(spacing: 0) {
            if isSidebarVisible {
                HomeSidebar(
                    app: app,
                    onToggleSidebar: { withAnimation(.easeInOut(duration: 0.18)) { isSidebarVisible = false } }
                )
                .frame(width: 208)
                .background(HomePalette.sidebar)

                Rectangle()
                    .fill(HomePalette.hairline)
                    .frame(width: 1)
            }

            // Main Dark Canvas
            ZStack(alignment: .top) {
                HomePalette.canvas.ignoresSafeArea()

                Group {
                    switch app.sidebarPage {
                    case .home:
                        homeCanvasContent
                    case .projects:
                        fullProjectsPage
                    case .library:
                        fullLibraryPage
                    case .you:
                        fullYouPage
                    case .store:
                        fullStorePage
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Floating Top Bar (Sidebar reopen button on left + Upgrade & Avatar on right)
                topUtilityHeader
            }
        }
        .background(HomePalette.canvas)
        .ignoresSafeArea()
        .onAppear { app.library.reload() }
        .sheet(isPresented: $app.showProviderSettings) {
            ProviderSettingsView(config: $app.aiConfig, videoGenConfig: $app.videoGenConfig)
        }
        .sheet(isPresented: $app.showProSheet) {
            CallcutProSheet()
        }
        .alert(
            "Couldn’t Open Project",
            isPresented: Binding(
                get: { app.homeErrorMessage != nil },
                set: { if !$0 { app.homeErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { app.homeErrorMessage = nil }
        } message: {
            Text(app.homeErrorMessage ?? "")
        }
        .alert(
            "Rename Project",
            isPresented: Binding(
                get: { renamingEntry != nil },
                set: { if !$0 { renamingEntry = nil } }
            )
        ) {
            TextField("Project name", text: $renameText)
            Button("Cancel", role: .cancel) { renamingEntry = nil }
            Button("Rename") {
                if let entry = renamingEntry {
                    try? app.library.rename(entry, to: renameText)
                }
                renamingEntry = nil
            }
        }
        .confirmationDialog(
            "Move “\(confirmingDelete?.name ?? "")” to Trash?",
            isPresented: Binding(
                get: { confirmingDelete != nil },
                set: { if !$0 { confirmingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) {
                if let entry = confirmingDelete {
                    app.library.moveToTrash(entry)
                    if selectedProject?.id == entry.id { selectedProject = nil }
                }
                confirmingDelete = nil
            }
            Button("Cancel", role: .cancel) { confirmingDelete = nil }
        } message: {
            Text("Your original source media files stay untouched.")
        }
    }

    // MARK: - Top Floating Header

    private var topUtilityHeader: some View {
        HStack(spacing: 10) {
            if !isSidebarVisible {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { isSidebarVisible = true }
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .frame(width: 30, height: 30)
                        .background(HomePalette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.leading, 72) // clearance for macOS traffic lights
                .help("Show sidebar")
            }

            Spacer()

            // Upgrade pill with sub-badge (matching reference screenshot)
            Button {
                app.showProSheet = true
            } label: {
                ZStack(alignment: .bottom) {
                    HStack(spacing: 5) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(HomePalette.primaryBright)
                        Text("Upgrade")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 7)
                    .padding(.bottom, 10)
                    .background(HomePalette.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(HomePalette.hairline, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                    Text("PRO")
                        .font(.system(size: 8.5, weight: .heavy))
                        .tracking(0.4)
                        .foregroundStyle(.black.opacity(0.9))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1.5)
                        .background(HomePalette.primaryBright)
                        .clipShape(Capsule())
                        .offset(y: 6)
                }
            }
            .buttonStyle(.plain)
            .padding(.bottom, 4)

            // User / Settings avatar button
            Button {
                app.showProviderSettings = true
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [HomePalette.primaryBright, HomePalette.primary],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 30, height: 30)
                    Text(userInitials)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black.opacity(0.88))
                }
                .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("AI & ElevenLabs Settings")
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    // MARK: - Main Home Canvas (Hero Prompt + Quick Pills + Bottom Tabs)

    private var homeCanvasContent: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    // Above-the-fold Hero section sized cleanly to viewport height
                    VStack(spacing: 0) {
                        Spacer(minLength: 88)

                        // Editorial serif headline (matches "Introducing Agent Two" look)
                        Text("Callcut Director")
                            .font(.system(size: 31, weight: .regular, design: .serif))
                            .foregroundStyle(HomePalette.textPrimary)
                            .padding(.bottom, 26)

                        // Two-tone Hero Prompt Composer Card
                        heroComposerCard
                            .frame(maxWidth: 680)
                            .padding(.horizontal, 24)

                        // 5 Sleek Quick Action Pills Row
                        quickActionPillsRow
                            .padding(.top, 20)
                            .padding(.horizontal, 24)

                        Spacer(minLength: 72)

                        // Bottom Discovery Tab Bar (pinned at bottom of initial fold, just like screenshot!)
                        bottomDiscoveryBar
                            .padding(.horizontal, 24)
                            .padding(.bottom, 16)
                    }
                    .frame(minHeight: max(680, geo.size.height))

                    // Scrollable Content below the Discovery Bar
                    bottomDiscoveryContent
                        .padding(.horizontal, 24)
                        .padding(.bottom, 44)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: - Hero Two-Tone Prompt Composer Card

    private var heroComposerCard: some View {
        let canSubmit = !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachedFiles.isEmpty || composerMode == .editor

        return VStack(spacing: 0) {
            // Upper Card Surface (#2C2C2E)
            VStack(alignment: .leading, spacing: 12) {
                // Visual square thumbnail row ABOVE the prompt input (matches reference upload layout)
                if !attachedFiles.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(attachedFiles, id: \.self) { url in
                                AttachmentThumbnailTile(url: url, size: 88) {
                                    attachedFiles.removeAll { $0 == url }
                                }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }

                TextField("Plan a script, storyboard or video", text: $promptText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14.5))
                    .foregroundStyle(.white.opacity(0.94))
                    .lineLimit(3...6)
                    .frame(minHeight: attachedFiles.isEmpty ? 74 : 56, alignment: .topLeading)
                    .onSubmit {
                        submitHomeComposer()
                    }

                // Composer Bottom Control Row: [ + ] [ Agent | Editor ]        [ ↑ ]
                HStack(spacing: 8) {
                    // + File Upload button
                    Button {
                        pickFilesForComposer()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.82))
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.06))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(Color.white.opacity(0.09), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Upload reference image, video, audio, or script")

                    // Agent | Editor segmented switcher
                    HStack(spacing: 2) {
                        ForEach(ComposerMode.allCases, id: \.self) { mode in
                            let active = composerMode == mode
                            Button {
                                composerMode = mode
                                if mode == .editor && promptText.isEmpty && attachedFiles.isEmpty {
                                    app.createProject()
                                }
                            } label: {
                                Text(mode.rawValue)
                                    .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                                    .foregroundStyle(active ? .white : .white.opacity(0.55))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(active ? HomePalette.pillActive : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(Color.black.opacity(0.24))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    Spacer()

                    // Send arrow button (#AEDB49 primary when ready)
                    Button {
                        submitHomeComposer()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.black.opacity(0.9))
                            .frame(width: 34, height: 34)
                            .background(canSubmit ? HomePalette.primaryBright : Color.white.opacity(0.88))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(composerMode == .editor ? "Open Timeline Editor" : "Launch with Callcut Director")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 14)
            .background(HomePalette.composerTop)

            // Attached Lower Footer Bar (#1C1C1E): [ Select project ] ... [ Model Picker ▾ ]
            HStack(spacing: 12) {
                Menu {
                    Button {
                        selectedProject = nil
                    } label: {
                        HStack {
                            Text("New blank project")
                            if selectedProject == nil { Image(systemName: "checkmark") }
                        }
                    }

                    if !app.library.projects.isEmpty {
                        Divider()
                        ForEach(app.library.projects) { entry in
                            Button {
                                selectedProject = entry
                            } label: {
                                HStack {
                                    Text(entry.name)
                                    if selectedProject?.id == entry.id { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "tray")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                        Text(selectedProject?.name ?? "Select project")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(selectedProject == nil ? 0.55 : 0.88))
                            .lineLimit(1)
                    }
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                Spacer()

                // Unified Model Picker (Seedance 2.5 / 2.0 + Director Models)
                Menu {
                    Section("Generate Video (ElevenLabs)") {
                        ForEach(SeedanceModelTier.allCases) { tier in
                            Button {
                                app.selectedChatModel = .seedance(tier)
                            } label: {
                                HStack {
                                    Text(tier.displayName)
                                    if app.selectedChatModel == .seedance(tier) {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    Section("Edit Timeline") {
                        ForEach(AIProviderKind.allCases) { kind in
                            Button {
                                app.selectedChatModel = .director(kind)
                            } label: {
                                HStack {
                                    Text(ChatModelSelection.director(kind).displayName)
                                    if app.selectedChatModel == .director(kind) {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }

                    Divider()

                    Button {
                        app.showProviderSettings = true
                    } label: {
                        Label("API Keys & ElevenLabs Settings...", systemImage: "gearshape")
                    }
                } label: {
                    Text("\(app.selectedChatModel.shortName) ▾")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.76))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(HomePalette.composerBottom)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    isPromptDropTargeted ? HomePalette.primaryBright : Color.white.opacity(0.08),
                    lineWidth: isPromptDropTargeted ? 1.5 : 1
                )
        )
        .shadow(color: .black.opacity(0.32), radius: 22, y: 10)
        .onDrop(of: [.fileURL], isTargeted: $isPromptDropTargeted) { providers in
            handleHomeDrop(providers)
        }
    }

    // MARK: - 5 Quick-Action Pills (Directly Below Hero Box)

    private var quickActionPillsRow: some View {
        HStack(spacing: 8) {
            quickPill(icon: "wand.and.rays", title: "Seedance 2.5", badge: "Free", accentIcon: true) {
                app.selectedChatModel = .seedance(.seedance2_5Free)
                composerMode = .agent
                if promptText.isEmpty {
                    promptText = "Cinematic 5s vertical shot with smooth dolly push-in and moody lighting"
                }
            }

            quickPill(icon: "film.stack", title: "Timeline Editor", badge: "Free") {
                app.createProject()
            }

            quickPill(icon: "cube", title: "Product Ads", badge: nil) {
                app.selectedChatModel = .seedance(.seedance2_5Free)
                composerMode = .agent
                promptText = "Product hero commercial, smooth 180-degree studio orbit with crisp rim lighting, 5s vertical"
            }

            quickPill(icon: "sparkles.rectangle.stack", title: "Create AI shots", badge: nil) {
                app.selectedChatModel = .seedance(.seedance2_5Free)
                composerMode = .agent
                pickFilesForComposer()
            }

            quickPill(icon: "doc.text", title: "Use my script", badge: nil) {
                app.selectedChatModel = .director(app.aiConfig.provider)
                composerMode = .agent
                pickFilesForComposer()
            }
        }
    }

    private func quickPill(
        icon: String,
        title: String,
        badge: String?,
        accentIcon: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(accentIcon ? HomePalette.primaryBright : .white.opacity(0.7))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                if let badge {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8.5)
            .background(HomePalette.pill)
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(HomePalette.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Discovery Bar (`Store | Models | Projects | Workflows` + Search)

    private var bottomDiscoveryBar: some View {
        HStack(spacing: 6) {
            ForEach(HomeBottomTab.allCases) { tab in
                let selected = bottomTab == tab
                Button {
                    bottomTab = tab
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? .white : .white.opacity(0.5))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selected ? HomePalette.pill : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }

            Spacer()

            if isSearchingBottom {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                    TextField("Search...", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .frame(width: 150)
                    Button {
                        searchQuery = ""
                        isSearchingBottom = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(HomePalette.pill)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                Button {
                    isSearchingBottom = true
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 32, height: 32)
                        .background(HomePalette.pill)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Search")
            }
        }
    }

    @ViewBuilder
    private var bottomDiscoveryContent: some View {
        switch bottomTab {
        case .store, .models:
            modelsGrid
        case .projects:
            projectsGrid
        case .workflows:
            workflowsGrid
        }
    }

    private var modelsGrid: some View {
        let items: [(title: String, badge: String, subtitle: String, selection: ChatModelSelection)] = [
            ("Seedance 2.5 Free", "Free · 10 cr", "High-realism hero shots, Start→End frame morphs & voice lock via ElevenLabs.", .seedance(.seedance2_5Free)),
            ("Seedance 2.0 Free", "Free · 5 cr", "Fast 480p/720p drafts, quick B-roll, and rapid prompt iteration.", .seedance(.seedance2_0Free)),
            ("Seedance 2.5 Pro", "1080p · BYOK", "Full 1080p, 5–30s continuous shots, up to 50 multimodal references.", .seedance(.seedance2_5Pro)),
            ("Local Director", "On-Device", "Zero-cost voice & text timeline editor for cuts, zooms, callouts & captions.", .director(.localOffline)),
        ].filter { searchQuery.isEmpty || $0.title.localizedCaseInsensitiveContains(searchQuery) || $0.subtitle.localizedCaseInsensitiveContains(searchQuery) }

        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: 12)], spacing: 12) {
            ForEach(items, id: \.title) { item in
                let isSelected = app.selectedChatModel == item.selection
                Button {
                    app.selectedChatModel = item.selection
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: item.selection.icon)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(HomePalette.primaryBright)
                            Spacer()
                            Text(item.badge)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(isSelected ? .black.opacity(0.9) : .white.opacity(0.75))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(isSelected ? HomePalette.primaryBright : Color.white.opacity(0.08))
                                .clipShape(Capsule())
                        }
                        Text(item.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(item.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(HomePalette.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HomePalette.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isSelected ? HomePalette.primary.opacity(0.7) : HomePalette.hairline, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var projectsGrid: some View {
        let filtered = app.library.projects.filter {
            searchQuery.isEmpty || $0.name.localizedCaseInsensitiveContains(searchQuery)
        }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    app.createProject()
                } label: {
                    Label("New Blank Project", systemImage: "plus")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.black.opacity(0.9))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background(HomePalette.primaryBright)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    app.openDemo()
                } label: {
                    Label("Load Sample Demo", systemImage: "play.rectangle")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background(HomePalette.pill)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                Spacer()
            }

            if filtered.isEmpty {
                Text("No saved projects yet — start above or create a blank project.")
                    .font(.system(size: 12))
                    .foregroundStyle(HomePalette.textMuted)
                    .padding(.vertical, 16)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 280), spacing: 12)], spacing: 12) {
                    ForEach(filtered) { entry in
                        projectCard(entry)
                    }
                }
            }
        }
    }

    private func projectCard(_ entry: LibraryProject) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .bottomTrailing) {
                if let thumb = app.library.thumbnails[entry.id] {
                    Image(nsImage: thumb)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(height: 112)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(HomePalette.composerBottom)
                        .frame(height: 112)
                        .overlay(
                            Image(systemName: "film")
                                .font(.system(size: 20))
                                .foregroundStyle(.white.opacity(0.22))
                        )
                }

                Text(entry.formattedDuration)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.72))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .padding(6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(entry.aspectRatio.rawValue)
                        .font(.system(size: 10.5))
                        .foregroundStyle(HomePalette.textMuted)
                }
                Spacer()
                Menu {
                    Button("Open") { app.open(entry) }
                    Button("Rename") {
                        renameText = entry.name
                        renamingEntry = entry
                    }
                    Button("Reveal in Finder") { app.library.revealInFinder(entry) }
                    Divider()
                    Button("Move to Trash", role: .destructive) { confirmingDelete = entry }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .padding(9)
        .background(HomePalette.surface)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(HomePalette.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { app.open(entry) }
    }

    private var workflowsGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 300), spacing: 12)], spacing: 12) {
            workflowCard(icon: "waveform.badge.mic", title: "Live Voice Director", subtitle: "Speak cuts, zooms & callouts during playback.") {
                app.createProject(intent: .voiceDirector)
            }
            workflowCard(icon: "wand.and.stars", title: "Magic Cleanup", subtitle: "Auto-cut silences, fillers, and bad takes.") {
                app.createProject(intent: .magicCleanup)
            }
            workflowCard(icon: "rectangle.portrait.arrowtriangle.2.inward", title: "Smart 9:16 Reframe", subtitle: "Face-tracked vertical framing for Reels & Shorts.") {
                app.createProject(intent: .reframeVertical)
            }
            workflowCard(icon: "captions.bubble", title: "Studio Captions", subtitle: "Word-synced minimal & bold editorial captions.") {
                app.createProject(intent: .stylePreset(.founderMinimal))
            }
        }
    }

    private func workflowCard(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(HomePalette.primaryBright)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(HomePalette.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomePalette.surface)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(HomePalette.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Secondary Sidebar Pages

    private var fullProjectsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Projects")
                    .font(.system(size: 24, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                projectsGrid
            }
            .padding(.horizontal, 32)
            .padding(.top, 64)
            .padding(.bottom, 36)
        }
    }

    private var fullLibraryPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Library")
                    .font(.system(size: 24, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                projectsGrid
            }
            .padding(.horizontal, 32)
            .padding(.top, 64)
            .padding(.bottom, 36)
        }
    }

    private var fullYouPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Workspace & Settings")
                    .font(.system(size: 24, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Active Video & AI Model: \(app.selectedChatModel.displayName)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Video Backend: \(app.videoGenConfig.backend.displayName)")
                        .font(.system(size: 12))
                        .foregroundStyle(HomePalette.textSecondary)
                    Text("Speech-to-Text: \(app.videoGenConfig.transcriptionBackend.displayName)")
                        .font(.system(size: 12))
                        .foregroundStyle(HomePalette.textSecondary)
                    Button("Open AI & ElevenLabs Settings") {
                        app.showProviderSettings = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(HomePalette.primary)
                    .foregroundStyle(.black)
                    .padding(.top, 4)
                }
                .padding(18)
                .background(HomePalette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(.horizontal, 32)
            .padding(.top, 64)
            .padding(.bottom, 36)
        }
    }

    private var fullStorePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Models & Workflows")
                    .font(.system(size: 24, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                modelsGrid
                Text("Workflows")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.top, 8)
                workflowsGrid
            }
            .padding(.horizontal, 32)
            .padding(.top, 64)
            .padding(.bottom, 36)
        }
    }

    // MARK: - Actions & Non-Isolated Drop Helper

    private func submitHomeComposer() {
        let trimmed = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        let files = attachedFiles
        promptText = ""
        attachedFiles = []

        if composerMode == .editor && trimmed.isEmpty && files.isEmpty && selectedProject == nil {
            app.createProject()
            return
        }

        app.launchFromHomeComposer(
            prompt: trimmed,
            attachments: files,
            model: app.selectedChatModel,
            targetProject: selectedProject,
            autoSubmit: composerMode == .agent
        )
    }

    private func pickFilesForComposer() {
        let panel = NSOpenPanel()
        panel.title = "Attach Reference Media or Script"
        panel.prompt = "Attach"
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [
            .image, .png, .jpeg, .heic,
            .movie, .mpeg4Movie, .quickTimeMovie,
            .audio, .mp3, .wav, .mpeg4Audio,
            .plainText, .text
        ]
        if panel.runModal() == .OK {
            for url in panel.urls where !attachedFiles.contains(url) {
                attachedFiles.append(url)
            }
        }
    }

    private func handleHomeDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                Self.loadDroppedFileURL(from: provider) { url in
                    Task { @MainActor in
                        if !attachedFiles.contains(url) {
                            attachedFiles.append(url)
                        }
                    }
                }
            }
        }
        return accepted
    }

    nonisolated private static func loadDroppedFileURL(
        from provider: NSItemProvider,
        onURL: @escaping @Sendable (URL) -> Void
    ) {
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else if let direct = item as? URL {
                url = direct
            } else {
                url = nil
            }
            if let url { onURL(url) }
        }
    }

    private func iconForFile(_ url: URL) -> String {
        switch MediaAssetKind.infer(fromPath: url.path) {
        case .video: return "film"
        case .image: return "photo"
        case .audio: return "waveform"
        case .document: return "doc.text"
        }
    }

    private var userInitials: String {
        let full = NSFullUserName()
        let parts = full.split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first.map(String.init) }.joined()
        return letters.isEmpty ? "C" : letters.uppercased()
    }
}

// MARK: - Minimal Collapsible Left Sidebar

private struct HomeSidebar: View {
    @Bindable var app: AppModel
    let onToggleSidebar: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Clearance for macOS traffic lights
            Color.clear.frame(height: 28)

            // Brand header + sidebar collapse button
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(HomePalette.primary)
                        .frame(width: 22, height: 22)
                    Image(systemName: "scissors")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(.black.opacity(0.9))
                }
                Text("callcut")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Button(action: onToggleSidebar) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help("Hide sidebar")
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)

            sidebarNavRow(title: "Home", icon: "house", page: .home)
            sidebarNavRow(title: "Projects", icon: "square.grid.2x2", page: .projects)
            sidebarNavRow(title: "Library", icon: "play.square.stack", page: .library)
            sidebarNavRow(title: "You", icon: "person.circle", page: .you)
            sidebarNavRow(title: "Store", icon: "bag", page: .store)

            Spacer()
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
    }

    private func sidebarNavRow(title: String, icon: String, page: SidebarPage) -> some View {
        let isSelected = app.sidebarPage == page
        return Button {
            app.sidebarPage = page
        } label: {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.6))
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.65))
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? HomePalette.pill : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pro Upgrade Sheet

private struct CallcutProSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let features: [(String, String)] = [
        ("wand.and.rays", "Seedance 2.5 Pro 1080p up to 30s continuous shots"),
        ("waveform.badge.mic", "ElevenLabs Scribe v2 & Voice Lock continuity"),
        ("speaker.wave.3", "Unlimited ElevenLabs cinematic SFX generation"),
        ("film", "Hardware 4K ProRes / H.264 & Final Cut FCPXML export"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                HStack(spacing: 7) {
                    Image(systemName: "crown.fill")
                        .foregroundStyle(HomePalette.primaryBright)
                    Text("Callcut Pro")
                        .font(.title3.bold())
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            Text("Unlock 1080p Seedance 2.5 Pro, 30s shots, and monthly ElevenLabs cloud credits—or plug in your own ElevenLabs key anytime in Settings.")
                .font(.callout)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(features, id: \.1) { icon, label in
                    HStack(spacing: 10) {
                        Image(systemName: icon)
                            .foregroundStyle(HomePalette.primaryBright)
                            .frame(width: 18)
                        Text(label)
                            .font(.subheadline)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack {
                Spacer()
                Button("Got it") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .tint(HomePalette.primary)
                    .foregroundStyle(.black)
            }
        }
        .padding(22)
        .frame(width: 440)
    }
}
