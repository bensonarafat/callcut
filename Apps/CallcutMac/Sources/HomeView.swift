import SwiftUI
import AppKit
import CallcutCore
import CallcutDesignSystem

// MARK: - Home Palette

enum HomePalette {
    static let sidebar = Color(red: 0.039, green: 0.044, blue: 0.052)
    static let window = Color(red: 0.048, green: 0.057, blue: 0.068)
    static let card = Color(red: 0.086, green: 0.098, blue: 0.112)
    static let cardHover = Color(red: 0.114, green: 0.129, blue: 0.147)
    static let cardBorder = Color.white.opacity(0.06)
    static let iconTile = Color(red: 0.145, green: 0.160, blue: 0.178)
    static let control = Color(red: 0.125, green: 0.138, blue: 0.155)
    static let selection = Color(red: 0.118, green: 0.132, blue: 0.149)
    static let divider = Color.white.opacity(0.065)
    static let cyan = Color(red: 0.22, green: 0.84, blue: 0.90)
    static let bannerLeft = Color(red: 0.48, green: 0.91, blue: 0.95)
    static let bannerMid = Color(red: 0.26, green: 0.83, blue: 0.91)
    static let bannerRight = Color(red: 0.09, green: 0.71, blue: 0.86)
    static let badgeOrange = Color(red: 0.98, green: 0.64, blue: 0.24)
}

// MARK: - Home Shell (Sidebar + Pages)

struct HomeView: View {
    @Bindable var app: AppModel

    var body: some View {
        HStack(spacing: 0) {
            HomeSidebar(app: app)
                .frame(width: 218)
                .background(HomePalette.sidebar)

            Rectangle()
                .fill(HomePalette.divider)
                .frame(width: 1)

            VStack(spacing: 0) {
                HomeTopBar(app: app)

                Group {
                    switch app.sidebarPage {
                    case .home:
                        HomeDashboardPage(app: app)
                    case .library:
                        LibraryPage(app: app)
                    case .presets:
                        StylePresetsPage(app: app)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HomePalette.window)
        }
        .background(HomePalette.window)
        .ignoresSafeArea()
        .sheet(isPresented: $app.showProviderSettings) {
            ProviderSettingsView(config: $app.aiConfig)
        }
        .sheet(isPresented: $app.showProSheet) {
            ProUpgradeSheet()
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { app.homeErrorMessage != nil },
                set: { if !$0 { app.homeErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(app.homeErrorMessage ?? "")
        }
    }
}

// MARK: - Top Bar

private struct HomeTopBar: View {
    @Bindable var app: AppModel
    @State private var showShortcuts = false

    var body: some View {
        HStack(spacing: 10) {
            Spacer()

            TopBarIcon(systemName: "arrow.triangle.branch", help: "FCPXML & local project workflow") {
                app.library.revealInFinder()
            }

            HStack(spacing: 5) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 10, weight: .semibold))
                Text("100% on-device")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(HomePalette.cyan)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(HomePalette.cyan.opacity(0.11))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(HomePalette.cyan.opacity(0.22), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .help("Your footage stays local on Apple Silicon")

            TopBarIcon(systemName: "keyboard", help: "Keyboard shortcuts") {
                showShortcuts.toggle()
            }
            .popover(isPresented: $showShortcuts, arrowEdge: .bottom) {
                ShortcutsPopover()
            }

            TopBarIcon(systemName: "gearshape", help: "AI Director settings") {
                app.showProviderSettings = true
            }
        }
        .padding(.horizontal, 22)
        .frame(height: 38)
    }
}

private struct TopBarIcon: View {
    let systemName: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(hovering ? 0.95 : 0.72))
                .frame(width: 24, height: 24)
                .background(hovering ? HomePalette.control : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

private struct ShortcutsPopover: View {
    private let rows: [(String, String)] = [
        ("⌘N", "New project from video"),
        ("Space", "Play / pause in Studio"),
        ("⌘Z / ⇧⌘Z", "Undo / redo any edit"),
        ("Double-click word", "Cut or restore it"),
        ("⇧⌘H", "Back to Home"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Shortcuts")
                .font(.system(size: 12, weight: .semibold))
            ForEach(rows, id: \.0) { row in
                HStack {
                    Text(row.0)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .frame(width: 130, alignment: .leading)
                    Text(row.1)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
    }
}

// MARK: - Sidebar

private struct HomeSidebar: View {
    @Bindable var app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 36) // room for window traffic lights

            ProfileCard(app: app)
                .padding(.bottom, 16)

            SidebarRow(title: "Home", systemImage: "house.fill", isSelected: app.sidebarPage == .home) {
                app.sidebarPage = .home
            }

            sidebarDivider

            sectionTitle("Create with AI")
            SidebarRow(title: "Video Studio", systemImage: "film.stack", isSelected: false) {
                app.createProject()
            }
            SidebarRow(title: "Voice Director", systemImage: "waveform.badge.mic", isSelected: false) {
                app.createProject(intent: .voiceDirector)
            }

            sidebarDivider

            sectionTitle("Management")
            SidebarRow(title: "Library", systemImage: "folder", isSelected: app.sidebarPage == .library) {
                app.sidebarPage = .library
            }
            SidebarRow(
                title: "Style Presets",
                systemImage: "sparkles.rectangle.stack",
                isSelected: app.sidebarPage == .presets,
                showDisclosure: true
            ) {
                app.sidebarPage = .presets
            }

            Spacer(minLength: 16)

            AIProviderTile(app: app)
                .padding(.bottom, 10)

            ProPromoCard { app.showProSheet = true }
                .padding(.bottom, 16)
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity)
    }

    private var sidebarDivider: some View {
        Rectangle()
            .fill(HomePalette.divider)
            .frame(height: 1)
            .padding(.vertical, 14)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(CallcutTheme.textMuted)
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
    }
}

private struct ProfileCard: View {
    @Bindable var app: AppModel

    private var fullName: String {
        let name = NSFullUserName()
        return name.isEmpty ? "Creator" : name
    }

    private var initials: String {
        let parts = fullName.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [
                                Color(red: 0.78, green: 0.96, blue: 0.92),
                                HomePalette.bannerMid,
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                    Text(initials)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black.opacity(0.75))
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 1) {
                    Text(fullName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("Local Studio")
                        .font(.system(size: 10))
                        .foregroundStyle(CallcutTheme.textMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)

                Button {
                    app.showProviderSettings = true
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(HomePalette.iconTile))
                }
                .buttonStyle(.plain)
                .help("Switch AI provider")
            }

            Button {
                app.showProSheet = true
            } label: {
                Text("Join Pro")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.88))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        LinearGradient(
                            colors: [
                                Color(red: 0.96, green: 0.82, blue: 0.98),
                                Color(red: 0.56, green: 0.94, blue: 0.96),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(HomePalette.card)
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(HomePalette.cardBorder, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    var showDisclosure: Bool = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                Spacer()
                if showDisclosure {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(CallcutTheme.textMuted)
                }
            }
            .foregroundStyle(.white.opacity(isSelected ? 1 : 0.80))
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? HomePalette.selection : (hovering ? HomePalette.card : .clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(isSelected ? HomePalette.cardBorder : .clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct AIProviderTile: View {
    @Bindable var app: AppModel
    @State private var hovering = false

    var body: some View {
        Button {
            app.showProviderSettings = true
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "paperplane")
                    .font(.system(size: 12, weight: .medium))
                Text("AI providers")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hovering ? HomePalette.card : HomePalette.card.opacity(0.45))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(HomePalette.cardBorder, lineWidth: 1)
            )
            .overlay(alignment: .topTrailing) {
                Text(app.aiConfig.provider == .localOffline ? "Local" : "Cloud")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.black.opacity(0.85))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(HomePalette.badgeOrange))
                    .offset(x: -10, y: -6)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct ProPromoCard: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [
                        Color(red: 0.14, green: 0.42, blue: 0.56),
                        Color(red: 0.25, green: 0.34, blue: 0.54),
                        Color(red: 0.14, green: 0.20, blue: 0.32),
                    ],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                )

                // Soft decorative glow
                RadialGradient(
                    colors: [HomePalette.cyan.opacity(0.32), .clear],
                    center: .topTrailing,
                    startRadius: 4,
                    endRadius: 95
                )

                Image(systemName: "waveform.and.mic")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(.white.opacity(0.20))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, 12)

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Callcut Pro")
                        .font(.system(size: 13, weight: .bold))
                    Text("For Mac & iPhone")
                        .font(.system(size: 10))
                        .opacity(0.82)
                }
                .foregroundStyle(.white)
                .padding(10)
            }
            .frame(height: 68)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.white.opacity(hovering ? 0.22 : 0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Home Dashboard Page

private struct HomeDashboardPage: View {
    @Bindable var app: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                CreateProjectBanner { app.createProject() }
                    .padding(.top, 4)

                QuickActionsRow(app: app)
                    .padding(.top, 14)

                Text("AI-powered creative suite")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.top, 30)
                    .padding(.bottom, 12)

                CreativeSuiteCarousel(app: app)

                ProjectsSection(app: app, title: "Projects", includeStarterDemo: true)
                    .padding(.top, 30)
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.never)
    }
}

private struct CreateProjectBanner: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                LinearGradient(
                    colors: [HomePalette.bannerLeft, HomePalette.bannerMid, HomePalette.bannerRight],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Soft atmospheric light accents (smooth radial gradients, zero hard arcs)
                RadialGradient(
                    colors: [Color.white.opacity(0.28), Color.white.opacity(0.06), .clear],
                    center: UnitPoint(x: 0.22, y: 0.15),
                    startRadius: 10,
                    endRadius: 340
                )

                RadialGradient(
                    colors: [Color(red: 0.02, green: 0.50, blue: 0.74).opacity(0.40), .clear],
                    center: UnitPoint(x: 0.86, y: 0.88),
                    startRadius: 10,
                    endRadius: 360
                )

                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(HomePalette.bannerLeft)
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(red: 0.07, green: 0.10, blue: 0.12))
                        )
                    Text("Create project")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Color(red: 0.05, green: 0.08, blue: 0.10))
                }
                .scaleEffect(hovering ? 1.025 : 1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 114)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .brightness(hovering ? 0.03 : 0)
            .animation(.easeOut(duration: 0.15), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Import a video and start editing (⌘N)")
    }
}

// MARK: Quick Actions

private struct QuickActionsRow: View {
    @Bindable var app: AppModel

    var body: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 12
            let totalWidth = geo.size.width
            let directorWidth = max(270, min(370, totalWidth * 0.34))
            let cardWidth = max(120, (totalWidth - directorWidth - spacing * 4) / 4)

            HStack(alignment: .top, spacing: spacing) {
                DirectorPromptCard(app: app)
                    .frame(width: directorWidth, height: 112)

                QuickToolCard(
                    systemImage: "wand.and.stars",
                    title: "Magic Cleanup",
                    subtitle: "Cut silences, fillers & retakes",
                    badge: nil
                ) { app.createProject(intent: .magicCleanup) }
                    .frame(width: cardWidth, height: 112)

                QuickToolCard(
                    systemImage: "waveform.badge.mic",
                    title: "Voice Director",
                    subtitle: "Direct cuts live by speaking",
                    badge: "On-device"
                ) { app.createProject(intent: .voiceDirector) }
                    .frame(width: cardWidth, height: 112)

                QuickToolCard(
                    systemImage: "rectangle.portrait.arrowtriangle.2.inward",
                    title: "Smart Reframe",
                    subtitle: "Face-tracked 16:9 to 9:16",
                    badge: nil
                ) { app.createProject(intent: .reframeVertical) }
                    .frame(width: cardWidth, height: 112)

                QuickToolCard(
                    systemImage: "captions.bubble",
                    title: "Auto Captions",
                    subtitle: "Tasteful studio subtitles",
                    badge: nil
                ) { app.createProject(intent: .stylePreset(.founderMinimal)) }
                    .frame(width: cardWidth, height: 112)
            }
        }
        .frame(height: 112)
    }
}

private struct DirectorPromptCard: View {
    @Bindable var app: AppModel
    @State private var prompt = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(HomePalette.cyan)
                Text("Callcut Director")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }

            Text("Create and edit in one flow")
                .font(.system(size: 15.5, weight: .bold))
                .italic()
                .foregroundStyle(.white)
                .padding(.top, 7)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                TextField("Describe your idea or edit task", text: $prompt)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .onSubmit(submit)
                Button(action: submit) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white.opacity(prompt.isEmpty ? 0.45 : 0.95))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(.white.opacity(prompt.isEmpty ? 0.14 : 0.28)))
                }
                .buttonStyle(.plain)
                .disabled(prompt.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.055, green: 0.255, blue: 0.300),
                    Color(red: 0.048, green: 0.165, blue: 0.200),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(HomePalette.cyan.opacity(0.24), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func submit() {
        let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        prompt = ""
        app.createProject(intent: .prompt(text))
    }
}

private struct QuickToolCard: View {
    let systemImage: String
    let title: String
    let subtitle: String
    let badge: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(HomePalette.iconTile)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.white.opacity(0.06), lineWidth: 1)
                    )

                Spacer(minLength: 8)

                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(CallcutTheme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(hovering ? HomePalette.cardHover : HomePalette.card)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(HomePalette.cardBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(HomePalette.badgeOrange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .overlay(Capsule().stroke(HomePalette.badgeOrange.opacity(0.75), lineWidth: 1))
                        .background(Capsule().fill(HomePalette.badgeOrange.opacity(0.08)))
                        .padding(9)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: Creative Suite Carousel

private enum SuiteArtwork {
    case demo, voice, shorts, cleanup, handoff
}

private struct SuiteItem: Identifiable {
    let id: Int
    let title: String
    let subtitle: String
    let artwork: SuiteArtwork
}

private struct CreativeSuiteCarousel: View {
    @Bindable var app: AppModel
    @State private var scrollTarget: Int?

    private let items: [SuiteItem] = [
        SuiteItem(id: 0, title: "Video Studio Demo", subtitle: "Try transcript cuts, zooms, and callouts live.", artwork: .demo),
        SuiteItem(id: 1, title: "Live Voice Director", subtitle: "Hold to speak edits while watching playback.", artwork: .voice),
        SuiteItem(id: 2, title: "Magic Cleanup", subtitle: "Cut pauses, filler words, and aborted takes.", artwork: .cleanup),
        SuiteItem(id: 3, title: "Long video to shorts", subtitle: "Turn long videos into polished 9:16 shorts.", artwork: .shorts),
        SuiteItem(id: 4, title: "Pro FCPXML handoff", subtitle: "Export clean timelines to Final Cut or DaVinci.", artwork: .handoff),
    ]

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                ScrollView(.horizontal) {
                    HStack(spacing: 14) {
                        ForEach(items) { item in
                            SuiteCard(item: item) { handle(item) }
                                .id(item.id)
                        }
                    }
                }
                .scrollIndicators(.never)

                Button {
                    let current = scrollTarget ?? 0
                    let next = current + 2 >= items.count ? 0 : current + 2
                    scrollTarget = next
                    withAnimation(.easeInOut(duration: 0.35)) {
                        proxy.scrollTo(next, anchor: .leading)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.black.opacity(0.62)))
                        .overlay(Circle().stroke(.white.opacity(0.14), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .offset(y: -22)
                .padding(.trailing, 8)
            }
        }
    }

    private func handle(_ item: SuiteItem) {
        switch item.artwork {
        case .demo: app.openDemo()
        case .voice: app.createProject(intent: .voiceDirector)
        case .shorts: app.createProject(intent: .reframeVertical)
        case .cleanup: app.createProject(intent: .magicCleanup)
        case .handoff: app.createProject()
        }
    }
}

private struct SuiteCard: View {
    let item: SuiteItem
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                SuiteArtworkView(artwork: item.artwork)
                    .frame(width: 228, height: 104)
                    .clipped()
                    .scaleEffect(hovering ? 1.035 : 1)
                    .clipped()

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(item.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(CallcutTheme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
            }
            .frame(width: 228)
            .background(hovering ? HomePalette.cardHover : HomePalette.card)
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(HomePalette.cardBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .animation(.easeOut(duration: 0.18), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct SuiteArtworkView: View {
    let artwork: SuiteArtwork

    var body: some View {
        ZStack {
            background
            foreground
        }
    }

    @ViewBuilder
    private var background: some View {
        switch artwork {
        case .demo:
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.44, blue: 0.94), Color(red: 0.24, green: 0.72, blue: 0.98)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .voice:
            LinearGradient(
                colors: [Color(red: 0.42, green: 0.80, blue: 0.94), Color(red: 0.62, green: 0.90, blue: 0.86)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .cleanup:
            LinearGradient(
                colors: [Color(red: 0.36, green: 0.33, blue: 0.96), Color(red: 0.56, green: 0.50, blue: 0.99)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .shorts:
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.56, blue: 0.94), Color(red: 0.10, green: 0.74, blue: 0.88)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .handoff:
            LinearGradient(
                colors: [Color(red: 0.90, green: 0.48, blue: 0.18), Color(red: 0.98, green: 0.76, blue: 0.30)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    @ViewBuilder
    private var foreground: some View {
        switch artwork {
        case .demo:
            ZStack {
                // Background tilted side cards
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.black.opacity(0.32))
                    .frame(width: 58, height: 68)
                    .rotationEffect(.degrees(-8))
                    .offset(x: -54, y: 6)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.black.opacity(0.32))
                    .frame(width: 58, height: 68)
                    .rotationEffect(.degrees(8))
                    .offset(x: 54, y: 6)

                // Center talking-head studio frame
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(red: 0.08, green: 0.12, blue: 0.18))
                    .frame(width: 96, height: 80)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(.white.opacity(0.86))
                            .offset(y: 6)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(.white.opacity(0.22), lineWidth: 1)
                    )
                    .overlay(alignment: .bottom) {
                        HStack(spacing: 4) {
                            Text("$50K MRR")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.black)
                                .lineLimit(1)
                            Image(systemName: "sparkles")
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundStyle(.black)
                        }
                        .fixedSize()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(.white))
                        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                        .offset(y: 6)
                    }

                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.white.opacity(0.24)))
                    .offset(x: -76, y: -12)
            }
        case .voice:
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { idx in
                    VStack(spacing: 6) {
                        Image(systemName: idx == 1 ? "waveform.circle.fill" : "mic.fill")
                            .font(.system(size: idx == 1 ? 26 : 16, weight: .bold))
                            .foregroundStyle(idx == 1 ? Color(red: 0.10, green: 0.20, blue: 0.46) : Color(red: 0.14, green: 0.24, blue: 0.50))
                        Text(idx == 0 ? "CUT!" : (idx == 1 ? "ZOOM 120%" : "CAPTION"))
                            .font(.system(size: 8.5, weight: .black))
                            .foregroundStyle(Color(red: 0.10, green: 0.18, blue: 0.42))
                    }
                    .frame(width: 60, height: 74)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.white.opacity(idx == 1 ? 0.94 : 0.78))
                    )
                    .rotationEffect(.degrees(idx == 0 ? -5 : (idx == 2 ? 5 : 0)))
                    .shadow(color: .black.opacity(0.14), radius: 6, y: 3)
                }
            }
        case .cleanup:
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("um, like...")
                        .font(.system(size: 9, weight: .bold))
                        .strikethrough(true, color: CallcutTheme.accentVoice)
                        .foregroundStyle(.black.opacity(0.45))
                    Text("01:14 gap")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(CallcutTheme.accentVoice)
                }
                .padding(8)
                .frame(width: 72, height: 64)
                .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.86)))

                VStack(spacing: 5) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Color(red: 0.25, green: 0.20, blue: 0.80))
                    Text("Snappy Cut")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.black.opacity(0.85))
                }
                .frame(width: 82, height: 74)
                .background(RoundedRectangle(cornerRadius: 9).fill(.white))
                .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
            }
        case .shorts:
            HStack(spacing: -6) {
                ForEach(0..<3, id: \.self) { idx in
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.12, green: 0.24, blue: 0.36), Color(red: 0.06, green: 0.12, blue: 0.20)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        Image(systemName: "person.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(.white.opacity(0.85))
                            .offset(y: -14)
                        Text("9:16")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(HomePalette.cyan))
                            .padding(.bottom, 5)
                    }
                    .frame(width: 48, height: 76)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(.white.opacity(0.25), lineWidth: 1)
                    )
                    .rotationEffect(.degrees(idx == 0 ? -10 : (idx == 2 ? 10 : 0)))
                    .offset(y: idx == 1 ? -4 : 5)
                    .zIndex(idx == 1 ? 2 : 1)
                }
            }
        case .handoff:
            VStack(alignment: .leading, spacing: 5) {
                timelineBar(widths: [46, 30, 62])
                timelineBar(widths: [28, 76, 32])
                timelineBar(widths: [60, 38, 22])
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(0.28)))
        }
    }

    private func timelineBar(widths: [CGFloat]) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(widths.enumerated()), id: \.offset) { index, width in
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(index == 1 ? Color.white : Color.white.opacity(0.55))
                    .frame(width: width, height: 10)
            }
        }
    }
}

// MARK: - Projects Section (shared by Home + Library)

private enum ProjectViewMode: String {
    case grid, list
}

private struct ProjectsSection: View {
    @Bindable var app: AppModel
    let title: String
    var includeStarterDemo: Bool = false
    @State private var showSearch = false
    @State private var searchText = ""
    @AppStorage("callcut.projectViewMode") private var viewModeRaw = ProjectViewMode.grid.rawValue

    private var viewMode: ProjectViewMode { ProjectViewMode(rawValue: viewModeRaw) ?? .grid }

    private var filtered: [LibraryProject] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return app.library.projects }
        return app.library.projects.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if app.library.projects.isEmpty {
                if includeStarterDemo {
                    HStack(alignment: .top, spacing: 16) {
                        StarterDemoCard { app.openDemo() }
                        ImportFirstVideoCard { app.createProject() }
                    }
                } else {
                    EmptyProjectsView(app: app)
                }
            } else if filtered.isEmpty {
                Text("No projects match “\(searchText)”.")
                    .font(.system(size: 12))
                    .foregroundStyle(CallcutTheme.textMuted)
                    .padding(.vertical, 20)
            } else if viewMode == .grid {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 118, maximum: 136), spacing: 16, alignment: .top)],
                    alignment: .leading,
                    spacing: 18
                ) {
                    ForEach(filtered) { entry in
                        ProjectGridCard(entry: entry, thumbnail: app.library.thumbnails[entry.id], app: app)
                    }
                }
            } else {
                VStack(spacing: 2) {
                    ForEach(filtered) { entry in
                        ProjectListRow(entry: entry, thumbnail: app.library.thumbnails[entry.id], app: app)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(.white)

            Spacer()

            if showSearch {
                TextField("Search projects", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(width: 170)
                    .background(HomePalette.control)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            HeaderControl(systemImage: "magnifyingglass", help: "Search projects") {
                showSearch.toggle()
                if !showSearch { searchText = "" }
            }

            Menu {
                Button { viewModeRaw = ProjectViewMode.grid.rawValue } label: {
                    Label("Grid", systemImage: "square.grid.2x2")
                }
                Button { viewModeRaw = ProjectViewMode.list.rawValue } label: {
                    Label("List", systemImage: "list.bullet")
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: viewMode == .grid ? "square.grid.2x2" : "list.bullet")
                        .font(.system(size: 10.5, weight: .semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7.5, weight: .bold))
                }
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(HomePalette.control)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            HeaderControl(systemImage: "folder", title: "Finder", help: "Open the local projects folder") {
                app.library.revealInFinder()
            }

            HeaderControl(systemImage: "icloud", title: "Project sync", help: "iCloud sync between iPhone and Mac is coming soon") {}
                .disabled(true)
                .opacity(0.6)
        }
    }
}

private struct StarterDemoCard: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    LinearGradient(
                        colors: [
                            Color(red: 0.11, green: 0.18, blue: 0.28),
                            Color(red: 0.08, green: 0.34, blue: 0.42),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "person.fill")
                        .font(.system(size: 46))
                        .foregroundStyle(.white.opacity(0.75))
                        .offset(y: 12)
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.55)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                }
                .frame(width: 122, height: 122)
                .overlay(alignment: .topLeading) {
                    Text("Demo")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.black.opacity(0.88))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(HomePalette.cyan))
                        .padding(7)
                }
                .overlay(alignment: .bottomLeading) {
                    Text("$50k MRR")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.black.opacity(0.55)))
                        .padding(7)
                }
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(hovering ? HomePalette.cyan : HomePalette.cardBorder, lineWidth: hovering ? 1.5 : 1)
                )

                Text("Founder Demo")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .padding(.top, 7)
                Text("Sample | 00:17")
                    .font(.system(size: 10))
                    .foregroundStyle(CallcutTheme.textMuted)
                    .padding(.top, 2)
            }
            .frame(width: 122, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct ImportFirstVideoCard: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(hovering ? HomePalette.cyan : .white.opacity(0.65))
                    Text("Import video")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(hovering ? .white : CallcutTheme.textSecondary)
                }
                .frame(width: 122, height: 122)
                .background(hovering ? HomePalette.cardHover : HomePalette.card.opacity(0.6))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        .foregroundStyle(hovering ? HomePalette.cyan.opacity(0.7) : .white.opacity(0.14))
                )
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text("New project")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(CallcutTheme.textSecondary)
                    .lineLimit(1)
                    .padding(.top, 7)
                Text(".mov · .mp4")
                    .font(.system(size: 10))
                    .foregroundStyle(CallcutTheme.textMuted)
                    .padding(.top, 2)
            }
            .frame(width: 122, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct HeaderControl: View {
    let systemImage: String
    var title: String? = nil
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                if let title {
                    Text(title)
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .foregroundStyle(.white.opacity(0.88))
            .padding(.horizontal, title == nil ? 0 : 9)
            .frame(minWidth: 24, minHeight: 24)
            .background(hovering ? HomePalette.cardHover : HomePalette.control)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

private struct ProjectThumbnail: View {
    let entry: LibraryProject
    let thumbnail: NSImage?

    var body: some View {
        ZStack {
            Rectangle().fill(HomePalette.card)
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: entry.mediaMissing ? "exclamationmark.triangle" : "film")
                    .font(.system(size: 20))
                    .foregroundStyle(CallcutTheme.textMuted)
            }
        }
        .clipped()
    }
}

private struct ProjectGridCard: View {
    let entry: LibraryProject
    let thumbnail: NSImage?
    @Bindable var app: AppModel
    @State private var hovering = false

    var body: some View {
        Button {
            app.open(entry)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ProjectThumbnail(entry: entry, thumbnail: thumbnail)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(hovering ? HomePalette.cyan : HomePalette.cardBorder, lineWidth: hovering ? 1.5 : 1)
                    )
                    .overlay(alignment: .topLeading) {
                        Text(entry.aspectRatio.rawValue)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.55)))
                            .padding(6)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if entry.mediaMissing {
                            Text("Media missing")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(HomePalette.badgeOrange))
                                .padding(6)
                        }
                    }

                Text(entry.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .padding(.top, 7)
                Text("\(entry.formattedSize) | \(entry.formattedDuration)")
                    .font(.system(size: 10))
                    .foregroundStyle(CallcutTheme.textMuted)
                    .padding(.top, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .contextMenu { ProjectContextMenu(entry: entry, app: app) }
    }
}

private struct ProjectListRow: View {
    let entry: LibraryProject
    let thumbnail: NSImage?
    @Bindable var app: AppModel
    @State private var hovering = false

    var body: some View {
        Button {
            app.open(entry)
        } label: {
            HStack(spacing: 12) {
                ProjectThumbnail(entry: entry, thumbnail: thumbnail)
                    .frame(width: 54, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                Text(entry.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
                Text(entry.aspectRatio.rawValue)
                    .frame(width: 50, alignment: .leading)
                Text(entry.formattedDuration)
                    .frame(width: 60, alignment: .leading)
                Text(entry.formattedSize)
                    .frame(width: 70, alignment: .leading)
                Text(entry.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    .frame(width: 150, alignment: .leading)
            }
            .font(.system(size: 11))
            .foregroundStyle(CallcutTheme.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? HomePalette.card : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .contextMenu { ProjectContextMenu(entry: entry, app: app) }
    }
}

private struct ProjectContextMenu: View {
    let entry: LibraryProject
    @Bindable var app: AppModel

    var body: some View {
        Button("Open") { app.open(entry) }
        Button("Show in Finder") { app.library.revealInFinder(entry) }
        Divider()
        Button("Move to Trash", role: .destructive) { app.library.moveToTrash(entry) }
    }
}

private struct EmptyProjectsView: View {
    @Bindable var app: AppModel

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "film.stack")
                .font(.system(size: 26))
                .foregroundStyle(CallcutTheme.textMuted)
            VStack(alignment: .leading, spacing: 4) {
                Text("No saved projects yet")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Import a talking-head video to start, or explore the sample project.")
                    .font(.system(size: 11))
                    .foregroundStyle(CallcutTheme.textSecondary)
            }
            Spacer()
            Button("Try the demo") { app.openDemo() }
                .buttonStyle(.bordered)
            Button("Create project") { app.createProject() }
                .buttonStyle(.borderedProminent)
                .tint(HomePalette.bannerRight)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .foregroundStyle(.white.opacity(0.14))
        )
    }
}

// MARK: - Library Page

private struct LibraryPage: View {
    @Bindable var app: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("Library")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(app.library.projects.count) project(s) · stored locally in \(app.library.rootURL.path)")
                    .font(.system(size: 11))
                    .foregroundStyle(CallcutTheme.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.bottom, 18)

                ProjectsSection(app: app, title: "All projects", includeStarterDemo: false)
            }
            .padding(.horizontal, 26)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.never)
    }
}

// MARK: - Style Presets Page

private struct StylePresetsPage: View {
    @Bindable var app: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("Style Presets")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                Text("Curated, tasteful looks for captions, zooms and callouts. Pick one to start a new project with it.")
                    .font(.system(size: 11))
                    .foregroundStyle(CallcutTheme.textMuted)
                    .padding(.bottom, 18)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
                    ForEach(StylePreset.allCases) { preset in
                        PresetCard(preset: preset) {
                            app.createProject(intent: .stylePreset(preset))
                        }
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.never)
    }
}

private struct PresetCard: View {
    let preset: StylePreset
    let action: () -> Void
    @State private var hovering = false

    private var gradient: [Color] {
        switch preset {
        case .editorialClean: return [Color(red: 0.20, green: 0.24, blue: 0.30), Color(red: 0.40, green: 0.46, blue: 0.55)]
        case .founderMinimal: return [Color(red: 0.10, green: 0.42, blue: 0.48), Color(red: 0.30, green: 0.78, blue: 0.82)]
        case .keynote: return [Color(red: 0.08, green: 0.08, blue: 0.10), Color(red: 0.26, green: 0.26, blue: 0.32)]
        case .boldShort: return [Color(red: 0.92, green: 0.28, blue: 0.40), Color(red: 0.98, green: 0.70, blue: 0.28)]
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "person.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(.white.opacity(0.25))
                        .offset(y: 18)
                    VStack {
                        Spacer()
                        captionSample
                            .padding(.bottom, 12)
                    }
                }
                .frame(height: 130)
                .clipped()

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(preset.displayName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("Zoom \(String(format: "%.2f", preset.defaultZoomScale))×")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(CallcutTheme.textMuted)
                    }
                    Text(preset.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(CallcutTheme.textSecondary)
                        .lineLimit(2)
                }
                .padding(12)
            }
            .background(hovering ? HomePalette.cardHover : HomePalette.card)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(hovering ? HomePalette.cyan.opacity(0.6) : HomePalette.cardBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var captionSample: some View {
        switch preset {
        case .editorialClean:
            Text("Today we're launching Callcut")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.45))
        case .founderMinimal:
            Text("Today we're launching")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(.white.opacity(0.18)))
        case .keynote:
            Text("$50k MRR")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
        case .boldShort:
            Text("LAUNCHING")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(.yellow)
                .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
        }
    }
}

// MARK: - Pro Sheet

struct ProUpgradeSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let perks = [
        ("4k.tv", "Unlimited 4K exports"),
        ("waveform.badge.mic", "Unlimited Live Voice & Text Director passes"),
        ("sparkles", "All Style Presets"),
        ("rectangle.portrait.arrowtriangle.2.inward", "16:9 ↔ 9:16 auto-reframe"),
        ("film.stack", ".fcpxml export to Final Cut & DaVinci"),
        ("iphone.and.arrow.forward", "Mac + iPhone apps under one account"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Callcut Pro")
                        .font(.title2.bold())
                    Text("$19/month or $149/year")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(perks, id: \.1) { perk in
                    Label(perk.1, systemImage: perk.0)
                        .font(.system(size: 13))
                }
            }

            Text("Billing isn't wired up yet — Pro is coming with the creator beta.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(22)
        .frame(width: 420)
    }
}
