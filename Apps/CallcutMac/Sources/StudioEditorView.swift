import SwiftUI
import AppKit
import AVKit
import UniformTypeIdentifiers
import CallcutCore
import CallcutAIDirector
import CallcutVideoGen
import CallcutDesignSystem

// MARK: - Editor Palette (CapCut macOS Studio Aesthetic)

private enum EditorPalette {
    static let gutter = Color(red: 0.032, green: 0.036, blue: 0.042)
    static let bar = Color(red: 0.055, green: 0.060, blue: 0.068)
    static let panel = Color(red: 0.086, green: 0.092, blue: 0.102)
    static let panelElevated = Color(red: 0.125, green: 0.133, blue: 0.147)
    static let field = Color(red: 0.060, green: 0.066, blue: 0.075)
    static let border = Color.white.opacity(0.065)
    static let primary = Color(red: 0.682, green: 0.859, blue: 0.286) // #AEDB49
    static let primaryBright = Color(red: 0.765, green: 0.918, blue: 0.392) // #C3EA64
    static let clipHeader = Color(red: 0.22, green: 0.31, blue: 0.08)
    static let purple = Color(red: 0.60, green: 0.48, blue: 0.98)
}

enum LeftToolTab: String, CaseIterable, Identifiable {
    case director = "Director"
    case transcript = "Transcript"
    case media = "Media"
    case text = "Text"
    case zooms = "Zooms"
    case captions = "Captions"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .director: return "sparkles"
        case .transcript: return "text.alignleft"
        case .media: return "film"
        case .text: return "textformat"
        case .zooms: return "plus.magnifyingglass"
        case .captions: return "captions.bubble"
        }
    }
}

private enum InspectorTab: String, CaseIterable, Identifiable {
    case video = "Video"
    case audio = "Audio"
    case speed = "Speed"
    case style = "Style"
    case ai = "AI"

    var id: String { rawValue }
}

private enum VideoSubTab: String, CaseIterable, Identifiable {
    case basic = "Basic"
    case reframe = "Reframe"
    case cleanup = "Cleanup"

    var id: String { rawValue }
}

enum MediaViewMode: String {
    case grid
    case filmstrip
}

private enum MediaSortField: String, CaseIterable, Identifiable {
    case timeImported = "Time imported"
    case timeCreated = "Time created"
    case name = "Name"
    case fileType = "File type"
    case duration = "Duration"

    var id: String { rawValue }
}

// MARK: - Studio Editor View

struct StudioContentView: View {
    @Bindable var vm: StudioViewModel
    var onGoHome: () -> Void = {}
    var initialLeftTab: LeftToolTab = .director

    @State private var leftTab: LeftToolTab
    @State private var inspectorTab: InspectorTab = .video
    @State private var videoSubTab: VideoSubTab = .basic
    @State private var draftZoomScale: Double = 1.15
    @State private var draftZoomEasing: ZoomEasing = .springSmooth
    @State private var draftCalloutText: String = "$50k MRR"
    @State private var draftCalloutStyle: CalloutStyle = .statBadge
    @State private var timelineZoom: Double = 1.0
    @State private var isDropTargeted: Bool = false
    @State private var isTimelineDropTargeted: Bool = false
    @State private var mediaFilter: MediaAssetKind? = nil
    @State private var mediaViewMode: MediaViewMode = .grid
    @State private var mediaSortField: MediaSortField = .timeImported
    @State private var mediaSortAscending: Bool = true
    @State private var showMediaSortMenu: Bool = false
    @State private var showMediaFilterMenu: Bool = false
    @State private var cleanupTightness: CleanupTightness = .snappy

    init(
        vm: StudioViewModel,
        onGoHome: @escaping () -> Void = {},
        initialLeftTab: LeftToolTab = .director,
        initialMediaViewMode: MediaViewMode = .grid
    ) {
        self.vm = vm
        self.onGoHome = onGoHome
        self.initialLeftTab = initialLeftTab
        _leftTab = State(initialValue: initialLeftTab)
        _mediaViewMode = State(initialValue: initialMediaViewMode)
    }

    var body: some View {
        VStack(spacing: 4) {
            topTitleBar

            // Full-height left sidebar (AI Director chat / Transcript / Media / Text / Zooms / Captions)
            // alongside right workspace (Player + Inspector above clean Timeline)
            HStack(spacing: 4) {
                leftToolPanel
                    .frame(width: 336)
                    .frame(maxHeight: .infinity)

                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        centerPlayerPanel
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        rightInspectorPanel
                            .frame(width: 288)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    bottomTimelinePanel
                        .frame(height: 248)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 4)
        .background(EditorPalette.gutter)
        .ignoresSafeArea()
        .sheet(isPresented: $vm.showSettingsSheet) {
            ProviderSettingsView(config: $vm.aiConfig, videoGenConfig: $vm.videoGenConfig)
        }
        .onAppear { vm.installKeyboardMonitor() }
        .onDisappear { vm.removeKeyboardMonitor() }
    }

    // MARK: - 1. Top Title Bar

    private var topTitleBar: some View {
        ZStack {
            // Centered project title
            Text(vm.project.name)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .frame(maxWidth: 320)

            HStack(spacing: 8) {
                Button(action: onGoHome) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .bold))
                        Text("Home")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(EditorPalette.panelElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Back to Home (⇧⌘H)")

                Spacer()

                // AI Provider pill (CapCut "Unlock" pill position)
                Button {
                    vm.showSettingsSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(EditorPalette.purple)
                        Text(vm.aiConfig.provider == .localOffline ? "Local AI" : vm.aiConfig.provider.displayName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(EditorPalette.panelElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(EditorPalette.purple.opacity(0.35), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Configure AI Director provider (Gemini, OpenAI, Claude, Local)")

                // Share / FCPXML menu
                Menu {
                    Button("Export Final Cut / DaVinci (.fcpxml)...") { openFCPXMLExportPanel() }
                    Button("Save .callcut Project Bundle...") { openSaveBundlePanel() }
                    Divider()
                    Button("Add Media Files (Video, Audio, Image)...") { openVideoPicker() }
                    Button("Load Founder Demo") { Task { await vm.loadInteractiveDemo() } }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Share")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(EditorPalette.panelElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                // Vibrant cyan Export button
                Button {
                    openMP4ExportPanel()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.to.line")
                            .font(.system(size: 10.5, weight: .bold))
                        Text(vm.isExporting ? "\(Int(vm.exportProgress * 100))%" : "Export")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundStyle(Color.black.opacity(0.88))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(EditorPalette.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(vm.isExporting)
                .help("Export hardware-accelerated MP4")
            }
            .padding(.leading, 76) // clearance for macOS traffic lights
            .padding(.trailing, 10)
        }
        .frame(height: 36)
        .background(EditorPalette.bar)
    }

    // MARK: - 2. Left Tool Panel

    private var leftToolPanel: some View {
        VStack(spacing: 0) {
            // Horizontal icon+label tab bar
            HStack(spacing: 2) {
                ForEach(LeftToolTab.allCases) { tab in
                    let selected = leftTab == tab
                    Button {
                        leftTab = tab
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                            Text(tab.rawValue)
                                .font(.system(size: 9, weight: selected ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                        }
                        .foregroundStyle(selected ? EditorPalette.primaryBright : .white.opacity(0.62))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selected ? EditorPalette.primary.opacity(0.08) : .clear)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(selected ? EditorPalette.primary : .clear)
                                .frame(height: 2)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(EditorPalette.panel)

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            // Active drawer content (fills full sidebar height)
            Group {
                switch leftTab {
                case .director:
                    directorChatDrawer
                case .transcript:
                    transcriptDrawer
                case .media:
                    mediaDrawer
                case .text:
                    textCalloutsDrawer
                case .zooms:
                    zoomsDrawer
                case .captions:
                    captionsDrawer
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(EditorPalette.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(isDropTargeted ? EditorPalette.primaryBright : EditorPalette.border, lineWidth: isDropTargeted ? 2 : 1)
        )
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDroppedFiles(providers)
        }
    }

    // MARK: Director Chat Drawer (Full-Height Left Sidebar Default Tab)

    private var directorChatDrawer: some View {
        VStack(spacing: 0) {
            // Compact chat header
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(EditorPalette.primaryBright)
                    Text("Callcut Director")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                Spacer()

                if vm.selectedChatModel.isVideoGenerator {
                    Button {
                        vm.showSettingsSheet = true
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: vm.creditLedger.isBYOK ? "key.fill" : "bolt.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(EditorPalette.primaryBright)
                            Text(vm.creditLedger.isBYOK ? "BYOK" : "\(vm.creditLedger.balance) cr")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.86))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(EditorPalette.primary.opacity(0.14))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(vm.creditLedger.note)
                }

                if !vm.chatMessages.isEmpty {
                    Button {
                        vm.clearChat()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .buttonStyle(.plain)
                    .help("Clear chat history")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(EditorPalette.panelElevated.opacity(0.45))

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            // Scrollable Chat Conversation Area
            ScrollViewReader { proxy in
                ScrollView {
                    if vm.chatMessages.isEmpty && !vm.isGeneratingVideo {
                        directorWelcomeView
                    } else {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(vm.chatMessages) { msg in
                                directorMessageBubble(msg)
                                    .id(msg.id)
                            }
                            if vm.isDirecting || vm.isGeneratingVideo {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text(vm.isGeneratingVideo
                                         ? (vm.activeGenerationStatus?.displayLabel ?? "Generating video...")
                                         : "Directing edit...")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(CallcutTheme.textSecondary)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(EditorPalette.panelElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .id("thinking")
                            }
                        }
                        .padding(12)
                    }
                }
                .scrollIndicators(.never)
                .onChange(of: vm.chatMessages.count) { _, _ in
                    if let lastId = vm.chatMessages.last?.id {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task { await vm.refreshCredits() }

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            // Docked Chat Composer (File Upload + Unified Model Picker + Voice + Send)
            directorChatComposer
        }
    }

    private var directorWelcomeView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Spacer(minLength: 36)

            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(EditorPalette.primary.opacity(0.14))
                    .frame(width: 34, height: 34)
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(EditorPalette.primaryBright)
            }

            Text("What would you like to create?")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)

            Text("Upload any image, video, or audio, pick your model below, and describe what you want.")
                .font(.system(size: 11.5))
                .foregroundStyle(CallcutTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if isDropTargeted {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.doc.fill")
                        .foregroundStyle(EditorPalette.primaryBright)
                    Text("Drop files here to attach")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(EditorPalette.primaryBright)
                }
                .padding(10)
                .frame(maxWidth: .infinity)
                .background(EditorPalette.primary.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func starterPromptRow(_ prompt: String, icon: String) -> some View {
        Button {
            Task { await vm.submitTextPrompt(prompt) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(EditorPalette.primaryBright)
                    .frame(width: 18)
                Text(prompt)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(EditorPalette.panelElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(EditorPalette.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func directorMessageBubble(_ msg: DirectorChatMessage) -> some View {
        let isUser = msg.role == .user
        return VStack(alignment: isUser ? .trailing : .leading, spacing: 5) {
            HStack(spacing: 5) {
                if !isUser {
                    Image(systemName: msg.generatedTake != nil ? "wand.and.rays" : "sparkles")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(msg.isError ? CallcutTheme.accentVoice : EditorPalette.primaryBright)
                    Text(msg.modelLabel ?? "Director")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(CallcutTheme.textSecondary)
                } else if msg.isVoice {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(CallcutTheme.accentVoice)
                    Text("Voice")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(CallcutTheme.textSecondary)
                }

                if let tf = msg.timeframeLabel {
                    Text(tf)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black.opacity(0.85))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(EditorPalette.primary))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                if !msg.attachments.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(msg.attachments) { att in
                                AttachmentThumbnailTile(url: att.url, size: 58)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }

                Text(msg.text)
                    .font(.system(size: 12))
                    .foregroundStyle(msg.isError ? CallcutTheme.accentVoice : .white.opacity(0.94))
                    .fixedSize(horizontal: false, vertical: true)

                // Inline generated video card directly inside the chat bubble
                if let take = msg.generatedTake {
                    VStack(alignment: .leading, spacing: 7) {
                        ZStack(alignment: .bottomTrailing) {
                            if let thumb = vm.generatedTakeThumbnails[take.id] {
                                Image(nsImage: thumb)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 118)
                                    .clipped()
                            } else {
                                Rectangle()
                                    .fill(EditorPalette.field)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 118)
                                    .overlay(
                                        Image(systemName: "play.circle.fill")
                                            .font(.system(size: 26))
                                            .foregroundStyle(EditorPalette.primaryBright.opacity(0.8))
                                    )
                            }
                            Text("\(take.request.durationSeconds)s · \(take.request.resolution.rawValue)")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Color.black.opacity(0.72))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .padding(6)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                        HStack(spacing: 6) {
                            Button {
                                Task { await vm.sendTakeToTimeline(take) }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 9, weight: .bold))
                                    Text("Timeline")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                .foregroundStyle(.black.opacity(0.9))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4.5)
                                .background(EditorPalette.primaryBright)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            Button {
                                Task { await vm.generateSFXForTake(take) }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "speaker.wave.3")
                                        .font(.system(size: 9))
                                    Text(vm.isGeneratingSFXForTakeId == take.id ? "..." : "SFX")
                                        .font(.system(size: 9.5, weight: .semibold))
                                }
                                .foregroundStyle(.white.opacity(0.84))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4.5)
                                .background(EditorPalette.field)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            Button {
                                Task { await vm.extendTake(take) }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "arrow.right.to.line")
                                        .font(.system(size: 9))
                                    Text("Extend")
                                        .font(.system(size: 9.5, weight: .semibold))
                                }
                                .foregroundStyle(.white.opacity(0.84))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4.5)
                                .background(EditorPalette.field)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 2)
                }

                if !msg.appliedTags.isEmpty || (msg.canUndo && vm.history.canUndo) {
                    HStack(spacing: 5) {
                        ForEach(msg.appliedTags.prefix(3), id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(EditorPalette.primaryBright)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(EditorPalette.primary.opacity(0.14))
                                .clipShape(Capsule())
                        }
                        Spacer(minLength: 0)
                        if msg.canUndo && vm.history.canUndo && msg.id == vm.chatMessages.last?.id {
                            Button {
                                vm.undo()
                            } label: {
                                Label("Undo", systemImage: "arrow.uturn.backward")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(EditorPalette.field)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isUser ? EditorPalette.primary.opacity(0.15) : EditorPalette.panelElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isUser ? EditorPalette.primary.opacity(0.32) : EditorPalette.border, lineWidth: 1)
            )
            .frame(maxWidth: 280, alignment: isUser ? .trailing : .leading)
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }

    private var directorChatComposer: some View {
        let sel = vm.selectedRangeMs
        let placeholder: String = {
            if let sel {
                return "Ask AI to edit \(formatClock(sel.startMs))–\(formatClock(sel.endMs))..."
            }
            return vm.selectedChatModel.isVideoGenerator
                ? "Describe your video or attach files..."
                : "Describe your edit or attach files..."
        }()
        let isBusy = vm.isDirecting || vm.isGeneratingVideo
        let canSend = (!vm.promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !vm.pendingAttachments.isEmpty) && !isBusy

        return VStack(alignment: .leading, spacing: 8) {
            // Only show timeframe chip + quick edit actions when a timeframe is actually selected on the timeline
            if let sel {
                HStack(spacing: 5) {
                    Image(systemName: "selection.pin.in.out")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.black.opacity(0.85))
                    Text("\(formatClock(sel.startMs)) – \(formatClock(sel.endMs))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black.opacity(0.88))
                    Button {
                        vm.clearSelection()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.black.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                    .help("Clear selected timeframe")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(EditorPalette.primaryBright)
                .clipShape(Capsule())

                HStack(spacing: 5) {
                    directorActionChip("Cut", icon: "scissors") {
                        Task { await vm.submitTextPrompt("Cut this section") }
                    }
                    directorActionChip("Keep only", icon: "crop") {
                        Task { await vm.submitTextPrompt("Keep only this part") }
                    }
                    directorActionChip("Zoom", icon: "plus.magnifyingglass") {
                        Task { await vm.submitTextPrompt("Zoom 120% here") }
                    }
                    directorActionChip("Text", icon: "text.bubble") {
                        Task { await vm.submitTextPrompt("Pop up 'Key Insight'") }
                    }
                }
            }

            // Input container: [ Visual Upload Thumbnails ] -> Text -> [ + File Upload ] [ Model Picker ▾ ]  [ 🎙 ] [ ↑ ]
            VStack(alignment: .leading, spacing: 8) {
                if !vm.pendingAttachments.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(vm.pendingAttachments) { att in
                                AttachmentThumbnailTile(url: att.url, size: 62) {
                                    vm.removePendingAttachment(att.id)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }

                if vm.isListeningVoice {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(CallcutTheme.accentVoice)
                            .frame(width: 7, height: 7)
                        Text(vm.liveVoiceTranscript.isEmpty ? "Listening..." : "\"\(vm.liveVoiceTranscript)\"")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(CallcutTheme.accentVoice)
                            .lineLimit(3)
                    }
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)
                } else {
                    TextField(placeholder, text: $vm.promptText, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .lineLimit(1...5)
                        .frame(minHeight: 34, alignment: .topLeading)
                        .onSubmit {
                            Task { await vm.submitTextPrompt() }
                        }
                }

                HStack(spacing: 6) {
                    // File Upload button (+)
                    Button {
                        openAttachmentPicker()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 26, height: 26)
                            .background(EditorPalette.panelElevated)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Upload image, video, audio, or text files")

                    // Unified Model Picker dropdown (Seedance video models + Timeline edit models)
                    Menu {
                        Section("Generate Video (ElevenLabs)") {
                            ForEach(SeedanceModelTier.allCases) { tier in
                                Button {
                                    vm.selectChatModel(.seedance(tier))
                                } label: {
                                    HStack {
                                        Text(tier.displayName)
                                        if vm.selectedChatModel == .seedance(tier) {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }

                        Section("Edit Timeline") {
                            ForEach(AIProviderKind.allCases) { kind in
                                Button {
                                    vm.selectChatModel(.director(kind))
                                } label: {
                                    HStack {
                                        Text(ChatModelSelection.director(kind).displayName)
                                        if vm.selectedChatModel == .director(kind) {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }

                        Divider()

                        Button {
                            vm.showSettingsSheet = true
                        } label: {
                            Label("API Keys & ElevenLabs Settings...", systemImage: "gearshape")
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: vm.selectedChatModel.icon)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(EditorPalette.primaryBright)
                            Text("\(vm.selectedChatModel.shortName) ▾")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5.5)
                        .background(EditorPalette.panelElevated)
                        .overlay(Capsule().stroke(EditorPalette.border, lineWidth: 1))
                        .clipShape(Capsule())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Choose AI model (Seedance 2.5/2.0 or Timeline Director)")

                    Spacer(minLength: 2)

                    Button {
                        Task { await vm.toggleVoiceDirector() }
                    } label: {
                        Image(systemName: vm.isListeningVoice ? "stop.fill" : "mic.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(vm.isListeningVoice ? .white : .white.opacity(0.85))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(vm.isListeningVoice ? CallcutTheme.accentVoice : EditorPalette.panelElevated))
                    }
                    .buttonStyle(.plain)
                    .help("Voice input")

                    Button {
                        Task { await vm.submitTextPrompt() }
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.black.opacity(0.88))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(EditorPalette.primary))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .opacity(canSend ? 1 : 0.4)
                    .help("Send")
                }
            }
            .padding(10)
            .background(EditorPalette.field)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(sel == nil ? Color.white.opacity(0.10) : EditorPalette.primary.opacity(0.55), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(10)
        .background(EditorPalette.panel)
    }

    private var transcriptDrawer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("\(vm.project.keptWordCount)/\(vm.project.words.count) words")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(CallcutTheme.textSecondary)
                Spacer()
                Button {
                    vm.runMagicCleanup(tightness: cleanupTightness)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Magic Cleanup")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(.black.opacity(0.88))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(EditorPalette.primary)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(EditorPalette.panelElevated.opacity(0.45))

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            if vm.project.words.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "text.quote")
                        .font(.system(size: 24))
                        .foregroundStyle(CallcutTheme.textMuted)
                    Text("No transcript yet")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(vm.mediaURL == nil
                         ? "Import a clip or open the Founder Demo to edit by transcript."
                         : "Drag any timeframe on the timeline below to edit with AI, or retry transcription.")
                        .font(.system(size: 11))
                        .foregroundStyle(CallcutTheme.textMuted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                    HStack(spacing: 8) {
                        if vm.mediaURL != nil {
                            Button("Retry Transcribe") {
                                Task { await vm.retryTranscription() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(EditorPalette.primary)
                        }
                        Button("Load Demo") {
                            Task { await vm.loadInteractiveDemo() }
                        }
                        .buttonStyle(.bordered)
                    }
                    Spacer()
                }
            } else {
                TranscriptEditorView(
                    project: vm.project,
                    activeWordId: vm.activeWordId,
                    onSeekWord: { vm.seek(toWord: $0) },
                    onToggleWordCut: { vm.toggleWordCut($0) }
                )
            }

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            HStack {
                Text("Click word to seek · Double-click to cut")
                    .font(.system(size: 10))
                    .foregroundStyle(CallcutTheme.textMuted)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    private var sortedFilteredMediaAssets: [ProjectMediaAsset] {
        let filtered = vm.project.mediaAssets.filter { asset in
            mediaFilter == nil || asset.kind == mediaFilter
        }
        return filtered.sorted { a, b in
            let ascending: Bool
            switch mediaSortField {
            case .timeImported:
                ascending = a.addedAt < b.addedAt
            case .timeCreated:
                let da = fileCreationDate(for: a.localPath) ?? a.addedAt
                let db = fileCreationDate(for: b.localPath) ?? b.addedAt
                ascending = da < db
            case .name:
                ascending = a.fileName.localizedCaseInsensitiveCompare(b.fileName) == .orderedAscending
            case .fileType:
                ascending = a.kind.rawValue < b.kind.rawValue
            case .duration:
                ascending = a.durationMs < b.durationMs
            }
            return mediaSortAscending ? ascending : !ascending
        }
    }

    private func fileCreationDate(for path: String) -> Date? {
        guard !path.isEmpty else { return nil }
        return (try? FileManager.default.attributesOfItem(atPath: path)[.creationDate]) as? Date
    }

    private var mediaDrawer: some View {
        let items = sortedFilteredMediaAssets
        let sectionTitle = mediaFilter?.displayName ?? "All"

        return ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                // Top Import Toolbar (matches CapCut screenshots: dashed Import pill | View toggle | Sort ▾ | Filter ▾)
                HStack(spacing: 8) {
                    Button {
                        openVideoPicker()
                    } label: {
                        HStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .fill(EditorPalette.primary)
                                    .frame(width: 16, height: 16)
                                Image(systemName: "plus")
                                    .font(.system(size: 9.5, weight: .black))
                                    .foregroundStyle(Color(red: 0.12, green: 0.15, blue: 0.08))
                            }
                            Text("Import")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.95))
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Color(red: 0.185, green: 0.195, blue: 0.205))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                                .foregroundStyle(.white.opacity(0.18))
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Import multiple video, audio, image, or text files")

                    Spacer()

                    // Hairline divider
                    Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 12)

                    // Grid / Filmstrip View Toggle
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) {
                            mediaViewMode = mediaViewMode == .grid ? .filmstrip : .grid
                        }
                    } label: {
                        Image(systemName: mediaViewMode == .grid ? "square.grid.2x2" : "rectangle.grid.1x2")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(mediaViewMode == .grid ? "Switch to filmstrip list view" : "Switch to grid view")

                    Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 12)

                    // Sort Popover Trigger
                    Button {
                        showMediaFilterMenu = false
                        showMediaSortMenu.toggle()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 12, weight: .medium))
                            Image(systemName: showMediaSortMenu ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 6)
                        .frame(height: 26)
                        .background(showMediaSortMenu ? Color.white.opacity(0.12) : .clear)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Sort media")

                    Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 12)

                    // Filter Popover Trigger
                    Button {
                        showMediaSortMenu = false
                        showMediaFilterMenu.toggle()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "line.3.horizontal.decrease")
                                .font(.system(size: 12, weight: .medium))
                            Image(systemName: showMediaFilterMenu ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        .foregroundStyle(mediaFilter == nil ? .white.opacity(0.88) : EditorPalette.primaryBright)
                        .padding(.horizontal, 6)
                        .frame(height: 26)
                        .background(showMediaFilterMenu ? Color.white.opacity(0.12) : .clear)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Filter media by type")
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 10)

                // Active category header ("All", "Video", "Audio", "Image")
                Text(sectionTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)

                // Scrollable Grid or Filmstrip List
                ScrollView {
                    if items.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 24))
                                .foregroundStyle(CallcutTheme.textMuted)
                            Text(vm.project.mediaAssets.isEmpty ? "No media imported yet" : "No \(sectionTitle.lowercased()) files")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.85))
                            Text("Click Import or drop multiple videos, audio files, and images here.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(CallcutTheme.textMuted)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 36)
                        .padding(.horizontal, 16)
                    } else if mediaViewMode == .grid {
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                            alignment: .leading,
                            spacing: 14
                        ) {
                            ForEach(items) { asset in
                                MediaGridTile(
                                    asset: asset,
                                    thumbnail: vm.assetThumbnails[asset.id],
                                    isMain: !vm.project.media.localPath.isEmpty && vm.project.media.localPath == asset.localPath,
                                    durationLabel: (asset.kind == .video || asset.kind == .audio) ? formatClock(asset.durationMs) : nil,
                                    onAddToTimeline: { vm.addAssetToTimeline(asset) },
                                    onAttachToChat: {
                                        vm.addAttachments(from: [URL(fileURLWithPath: asset.localPath)])
                                        leftTab = .director
                                    },
                                    onSetAsMain: {
                                        Task { _ = await vm.importVideo(from: URL(fileURLWithPath: asset.localPath)) }
                                    },
                                    onRemove: { vm.removeMediaAsset(asset) }
                                )
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 16)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(items) { asset in
                                MediaFilmstripRow(
                                    asset: asset,
                                    thumbnail: vm.assetThumbnails[asset.id],
                                    filmstrip: vm.assetFilmstrips[asset.id] ?? [],
                                    isMain: !vm.project.media.localPath.isEmpty && vm.project.media.localPath == asset.localPath,
                                    durationLabel: (asset.kind == .video || asset.kind == .audio) ? formatClock(asset.durationMs) : nil,
                                    onAddToTimeline: { vm.addAssetToTimeline(asset) },
                                    onAttachToChat: {
                                        vm.addAttachments(from: [URL(fileURLWithPath: asset.localPath)])
                                        leftTab = .director
                                    },
                                    onSetAsMain: {
                                        Task { _ = await vm.importVideo(from: URL(fileURLWithPath: asset.localPath)) }
                                    },
                                    onRemove: { vm.removeMediaAsset(asset) }
                                )
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 16)
                    }
                }
                .scrollIndicators(.never)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            // Tap-outside backdrop when Sort or Filter dropdown is open
            if showMediaSortMenu || showMediaFilterMenu {
                Color.black.opacity(0.001)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        showMediaSortMenu = false
                        showMediaFilterMenu = false
                    }
            }

            // Floating Sort Popover (matches Screenshot 3)
            if showMediaSortMenu {
                mediaSortDropdownCard
                    .padding(.top, 44)
                    .padding(.trailing, 10)
            }

            // Floating Filter Popover (matches Screenshot 4)
            if showMediaFilterMenu {
                mediaFilterDropdownCard
                    .padding(.top, 44)
                    .padding(.trailing, 10)
            }
        }
    }

    private var mediaSortDropdownCard: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(MediaSortField.allCases) { field in
                dropdownCheckItem(title: field.rawValue, selected: mediaSortField == field) {
                    mediaSortField = field
                    showMediaSortMenu = false
                }
            }
            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(height: 1)
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
            dropdownCheckItem(title: "Latest to earliest", selected: !mediaSortAscending) {
                mediaSortAscending = false
                showMediaSortMenu = false
            }
            dropdownCheckItem(title: "Earliest to latest", selected: mediaSortAscending) {
                mediaSortAscending = true
                showMediaSortMenu = false
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(width: 196)
        .background(Color(red: 0.145, green: 0.152, blue: 0.162))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.11), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.55), radius: 18, y: 8)
    }

    private var mediaFilterDropdownCard: some View {
        VStack(alignment: .leading, spacing: 2) {
            dropdownCheckItem(title: "All", selected: mediaFilter == nil) {
                mediaFilter = nil
                showMediaFilterMenu = false
            }
            dropdownCheckItem(title: "Video", selected: mediaFilter == .video) {
                mediaFilter = .video
                showMediaFilterMenu = false
            }
            dropdownCheckItem(title: "Audio", selected: mediaFilter == .audio) {
                mediaFilter = .audio
                showMediaFilterMenu = false
            }
            dropdownCheckItem(title: "Image", selected: mediaFilter == .image) {
                mediaFilter = .image
                showMediaFilterMenu = false
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(width: 146)
        .background(Color(red: 0.145, green: 0.152, blue: 0.162))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.11), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.55), radius: 18, y: 8)
    }

    private func dropdownCheckItem(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(EditorPalette.primaryBright)
                    .opacity(selected ? 1 : 0)
                    .frame(width: 14)
                Text(title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var textCalloutsDrawer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("ADD CALLOUT AT PLAYHEAD")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(CallcutTheme.textMuted)

                HStack(spacing: 6) {
                    TextField("Callout text (e.g. $50k MRR)", text: $draftCalloutText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(EditorPalette.field)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Button("Add") {
                        vm.addCalloutAtPlayhead(text: draftCalloutText, style: draftCalloutStyle)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(EditorPalette.primary)
                }

                Picker("Style", selection: $draftCalloutStyle) {
                    Text("Stat Badge").tag(CalloutStyle.statBadge)
                    Text("Chapter").tag(CalloutStyle.chapterTitle)
                    Text("Note").tag(CalloutStyle.subtleNote)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text("QUICK TEMPLATES")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(CallcutTheme.textMuted)
                    .padding(.top, 4)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    calloutTemplateTile("$50k MRR", style: .statBadge)
                    calloutTemplateTile("3× Faster", style: .statBadge)
                    calloutTemplateTile("Key Takeaway", style: .chapterTitle)
                    calloutTemplateTile("100% Local", style: .subtleNote)
                }

                let totalCallouts = vm.project.callouts.count + vm.project.timeCallouts.count
                if totalCallouts > 0 {
                    Text("ACTIVE CALLOUTS (\(totalCallouts))")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CallcutTheme.textMuted)
                        .padding(.top, 6)

                    ForEach(vm.project.callouts) { callout in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(callout.text)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("At \(callout.atWordId) · \(callout.durationWords) words")
                                    .font(.system(size: 10))
                                    .foregroundStyle(CallcutTheme.textMuted)
                            }
                            Spacer()
                            Button {
                                vm.removeCallout(callout.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(EditorPalette.panelElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }

                    ForEach(vm.project.timeCallouts) { callout in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(callout.text)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("\(formatClock(callout.sourceRangeMs.startMs)) – \(formatClock(callout.sourceRangeMs.endMs))")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(CallcutTheme.textMuted)
                            }
                            Spacer()
                            Button {
                                vm.removeCallout(callout.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(EditorPalette.panelElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
            .padding(12)
        }
    }

    private func calloutTemplateTile(_ text: String, style: CalloutStyle) -> some View {
        Button {
            vm.addCalloutAtPlayhead(text: text, style: style)
        } label: {
            VStack(spacing: 4) {
                Text(text)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(style == .statBadge ? "Badge" : (style == .chapterTitle ? "Chapter" : "Note"))
                    .font(.system(size: 9.5))
                    .foregroundStyle(CallcutTheme.textMuted)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(EditorPalette.panelElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(EditorPalette.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var zoomsDrawer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("PUNCH-IN ZOOM PRESETS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(CallcutTheme.textMuted)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    zoomPresetTile("110%", label: "Subtle", scale: 1.10)
                    zoomPresetTile("115%", label: "Emphasis", scale: 1.15)
                    zoomPresetTile("122%", label: "Punch-in", scale: 1.22)
                    zoomPresetTile("130%", label: "Close-up", scale: 1.30)
                }

                let totalZooms = vm.project.zooms.count + vm.project.timeZooms.count
                if totalZooms > 0 {
                    Text("ACTIVE ZOOMS (\(totalZooms))")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CallcutTheme.textMuted)
                        .padding(.top, 6)

                    ForEach(vm.project.zooms) { zoom in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(Int((zoom.scale * 100).rounded()))% · \(zoom.easing.rawValue)")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("\(zoom.startWordId) → \(zoom.endWordId)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(CallcutTheme.textMuted)
                            }
                            Spacer()
                            Button {
                                vm.removeZoom(zoom.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(EditorPalette.panelElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }

                    ForEach(vm.project.timeZooms) { zoom in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(Int((zoom.scale * 100).rounded()))% · \(zoom.easing.rawValue)")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("\(formatClock(zoom.sourceRangeMs.startMs)) – \(formatClock(zoom.sourceRangeMs.endMs))")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(CallcutTheme.textMuted)
                            }
                            Spacer()
                            Button {
                                vm.removeZoom(zoom.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(EditorPalette.panelElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
            .padding(12)
        }
    }

    private func zoomPresetTile(_ pct: String, label: String, scale: Double) -> some View {
        Button {
            vm.addZoomAtPlayhead(scale: scale, easing: draftZoomEasing)
        } label: {
            VStack(spacing: 3) {
                Text(pct)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(EditorPalette.primaryBright)
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(CallcutTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(EditorPalette.panelElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(EditorPalette.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var captionsDrawer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: Binding(
                    get: { vm.project.captionsEnabled },
                    set: { enabled in
                        if enabled != vm.project.captionsEnabled { vm.toggleCaptions() }
                    }
                )) {
                    Text("Auto Captions")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .toggleStyle(.switch)
                .tint(EditorPalette.primary)

                Text("STYLE PRESETS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(CallcutTheme.textMuted)

                ForEach(StylePreset.allCases) { preset in
                    let active = vm.project.stylePreset == preset
                    Button {
                        vm.setStylePreset(preset)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(preset.displayName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                if active {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(EditorPalette.primary)
                                }
                            }
                            Text(preset.subtitle)
                                .font(.system(size: 10.5))
                                .foregroundStyle(CallcutTheme.textSecondary)
                                .lineLimit(2)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EditorPalette.panelElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(active ? EditorPalette.primary : EditorPalette.border, lineWidth: active ? 1.5 : 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
        }
    }

    // MARK: - 3. Center Player Panel

    private var centerPlayerPanel: some View {
        VStack(spacing: 0) {
            // Player sub-header
            HStack {
                Text("Player · Timeline 01")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                if vm.isDirecting || vm.isListeningVoice || vm.errorMessage != nil {
                    Text(vm.errorMessage ?? (vm.isListeningVoice ? "Listening..." : vm.statusMessage))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(vm.errorMessage != nil ? CallcutTheme.accentVoice : EditorPalette.primaryBright)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(EditorPalette.panelElevated)
                        .clipShape(Capsule())
                }
                Menu {
                    Button("Import Video...") { openVideoPicker() }
                    Button("Load Demo") { Task { await vm.loadInteractiveDemo() } }
                    Divider()
                    Button("Export FCPXML...") { openFCPXMLExportPanel() }
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(height: 32)

            // Video canvas stage
            ZStack {
                Color.black.opacity(0.45)

                ZStack {
                    if vm.mediaURL != nil {
                        MacVideoPlayerView(player: vm.player)
                    } else {
                        playerPlaceholderCanvas
                    }

                    if vm.isAnalyzingMedia {
                        VStack(spacing: 10) {
                            ProgressView()
                            Text(vm.statusMessage)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.62))
                    }
                }
                .aspectRatio(vm.project.aspectRatio.ratio, contentMode: .fit)
                .overlay(selectionFrameOverlay)
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Player transport footer
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Text(formatSMPTE(vm.currentTimeMs))
                        .foregroundStyle(EditorPalette.primaryBright)
                    Text("/")
                        .foregroundStyle(.white.opacity(0.35))
                    Text(formatSMPTE(vm.compiledTimeline.totalOutputDurationMs))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .font(.system(size: 11, weight: .medium, design: .monospaced))

                Spacer()

                Button {
                    vm.togglePlayPause()
                } label: {
                    Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])

                Spacer()

                HStack(spacing: 8) {
                    Menu {
                        ForEach(AspectRatio.allCases) { ratio in
                            Button {
                                vm.setAspectRatio(ratio)
                            } label: {
                                Text(ratio.displayName)
                            }
                        }
                    } label: {
                        Text(vm.project.aspectRatio.rawValue)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(EditorPalette.panelElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()

                    Menu {
                        Button("1.0x") { vm.setPlaybackRate(1.0) }
                        Button("1.5x") { vm.setPlaybackRate(1.5) }
                        Button("2.0x") { vm.setPlaybackRate(2.0) }
                    } label: {
                        Text("\(String(format: vm.playbackRate == 1.5 ? "%.1f" : "%.0f", vm.playbackRate))x")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(EditorPalette.panelElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()

                    Button {
                        vm.toggleCaptions()
                    } label: {
                        Image(systemName: vm.project.captionsEnabled ? "captions.bubble.fill" : "captions.bubble")
                            .font(.system(size: 12))
                            .foregroundStyle(vm.project.captionsEnabled ? EditorPalette.primaryBright : .white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .help(vm.project.captionsEnabled ? "Captions On" : "Captions Off")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
        }
        .background(EditorPalette.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(EditorPalette.border, lineWidth: 1)
        )
    }

    private var playerPlaceholderCanvas: some View {
        ZStack {
            Color(red: 0.04, green: 0.045, blue: 0.052)
            if !vm.hasTimelineMedia {
                VStack(spacing: 8) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(.white.opacity(0.22))
                    Text("Drag media onto the timeline to start")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.42))
                }
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.11, green: 0.15, blue: 0.21),
                        Color(red: 0.07, green: 0.10, blue: 0.14),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(spacing: 8) {
                    Image(systemName: "person.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.white.opacity(0.22))
                    if vm.project.captionsEnabled && !vm.project.words.isEmpty {
                        Text(vm.project.words.prefix(5).map(\.text).joined(separator: " "))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(.black.opacity(0.55)))
                    }
                }
            }
        }
    }

    /// Crisp subtle white viewport transform outline with corner handles, matching CapCut's player.
    private var selectionFrameOverlay: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Rectangle()
                    .stroke(Color.white.opacity(0.55), lineWidth: 1)
                ForEach(0..<4, id: \.self) { corner in
                    Circle()
                        .fill(Color.white)
                        .frame(width: 6, height: 6)
                        .position(
                            x: corner % 2 == 0 ? 0 : w,
                            y: corner < 2 ? 0 : h
                        )
                }
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - 4. Right Inspector Panel

    private var rightInspectorPanel: some View {
        VStack(spacing: 0) {
            // Top Inspector Tabs (Video | Audio | Speed | Style | AI)
            HStack(spacing: 0) {
                ForEach(InspectorTab.allCases) { tab in
                    let selected = inspectorTab == tab
                    Button {
                        inspectorTab = tab
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? EditorPalette.primaryBright : .white.opacity(0.65))
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .overlay(alignment: .bottom) {
                                Rectangle()
                                    .fill(selected ? EditorPalette.primary : .clear)
                                    .frame(height: 2)
                            }
                    }
                    .buttonStyle(.plain)
                }
            }

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            ScrollView {
                Group {
                    switch inspectorTab {
                    case .video:
                        videoInspector
                    case .audio:
                        audioInspector
                    case .speed:
                        speedInspector
                    case .style:
                        styleInspector
                    case .ai:
                        aiInspector
                    }
                }
                .padding(12)
            }
            .scrollIndicators(.never)
        }
        .background(EditorPalette.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(EditorPalette.border, lineWidth: 1)
        )
    }

    private var videoInspector: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Sub-tab bar (Basic | Reframe | Cleanup)
            HStack(spacing: 4) {
                ForEach(VideoSubTab.allCases) { sub in
                    let active = videoSubTab == sub
                    Button {
                        videoSubTab = sub
                    } label: {
                        Text(sub.rawValue)
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? .white : .white.opacity(0.58))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(active ? EditorPalette.panelElevated : .clear)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(EditorPalette.field)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            switch videoSubTab {
            case .basic:
                videoBasicInspectorSection
            case .reframe:
                videoReframeInspectorSection
            case .cleanup:
                videoCleanupInspectorSection
            }
        }
    }

    private var videoBasicInspectorSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Transform / Zoom section
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Transform")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        draftZoomScale = 1.15
                        vm.setAspectRatio(.landscape16x9)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .help("Reset transform defaults")
                }

                // Scale slider + readout box
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Punch-in Scale")
                            .font(.system(size: 11))
                            .foregroundStyle(CallcutTheme.textSecondary)
                        Spacer()
                        Text("\(Int((draftZoomScale * 100).rounded()))%")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(EditorPalette.field)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    Slider(value: $draftZoomScale, in: 1.05...1.35)
                        .tint(EditorPalette.primary)

                    Button {
                        vm.addZoomAtPlayhead(scale: draftZoomScale, easing: draftZoomEasing)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus.magnifyingglass")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("Add \(Int((draftZoomScale * 100).rounded()))% Zoom at Playhead")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(EditorPalette.panelElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                // Face-tracked reframe toggle (matches CapCut's cyan "Uniform scale" toggle)
                HStack {
                    Text("Face-tracked reframe")
                        .font(.system(size: 11))
                        .foregroundStyle(CallcutTheme.textSecondary)
                    Spacer()
                    CyanPillToggle(isOn: Binding(
                        get: { vm.faceTrackingEnabled },
                        set: { vm.setFaceTrackingEnabled($0) }
                    ))
                }

                // Aspect Ratio & Output Size
                HStack {
                    Text("Aspect")
                        .font(.system(size: 11))
                        .foregroundStyle(CallcutTheme.textSecondary)
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(AspectRatio.allCases) { ratio in
                            let selected = vm.project.aspectRatio == ratio
                            Button {
                                vm.setAspectRatio(ratio)
                            } label: {
                                Text(ratio.rawValue)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(selected ? .black.opacity(0.88) : .white.opacity(0.75))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(selected ? EditorPalette.primary : EditorPalette.field)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                let renderDims = vm.project.aspectRatio.renderSize(is4K: false)
                HStack {
                    Text("Output")
                        .font(.system(size: 11))
                        .foregroundStyle(CallcutTheme.textSecondary)
                    Spacer()
                    Text("W \(String(renderDims.width))")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.82))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(EditorPalette.field)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Text("H \(String(renderDims.height))")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.82))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(EditorPalette.field)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
            }

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            // Studio feature toggles (styled like Blend / Stabilize / Enhance quality)
            VStack(alignment: .leading, spacing: 11) {
                inspectorCheckRow(
                    title: "Auto Captions",
                    isOn: vm.project.captionsEnabled,
                    badge: vm.project.stylePreset.displayName
                ) { vm.toggleCaptions() }

                inspectorActionRow(
                    title: "Magic Cleanup",
                    detail: cleanupTightness.displayName,
                    accentPurple: true
                ) { vm.runMagicCleanup(tightness: cleanupTightness) }

                inspectorStaticRow(
                    title: "Audio Crossfades",
                    detail: "20ms equal-power"
                )
            }
        }
    }

    private var videoReframeInspectorSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Smart Reframe")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Text("Apple Vision tracks the primary speaker and smoothly centers them when cropping 16:9 to 9:16.")
                .font(.system(size: 11))
                .foregroundStyle(CallcutTheme.textSecondary)

            HStack {
                Text("Vision face tracking")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                CyanPillToggle(isOn: Binding(
                    get: { vm.faceTrackingEnabled },
                    set: { vm.setFaceTrackingEnabled($0) }
                ))
            }

            VStack(spacing: 8) {
                ForEach(AspectRatio.allCases) { ratio in
                    let active = vm.project.aspectRatio == ratio
                    Button {
                        vm.setAspectRatio(ratio)
                    } label: {
                        HStack {
                            Text(ratio.displayName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            if active {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(EditorPalette.primary)
                            }
                        }
                        .padding(9)
                        .background(EditorPalette.panelElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(active ? EditorPalette.primary : EditorPalette.border, lineWidth: active ? 1.5 : 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var videoCleanupInspectorSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Magic Cleanup")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Text("Removes dead air, filler words (um/uh), and aborted repeated takes while keeping natural breath margins.")
                .font(.system(size: 11))
                .foregroundStyle(CallcutTheme.textSecondary)

            VStack(spacing: 8) {
                ForEach(CleanupTightness.allCases) { mode in
                    let active = cleanupTightness == mode
                    Button {
                        cleanupTightness = mode
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.displayName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("Max gap \(mode.maxSilenceGapMs)ms · breath pad \(mode.breathPadMs)ms")
                                    .font(.system(size: 10))
                                    .foregroundStyle(CallcutTheme.textMuted)
                            }
                            Spacer()
                            if active {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(EditorPalette.primary)
                            }
                        }
                        .padding(9)
                        .background(EditorPalette.panelElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(active ? EditorPalette.primary : EditorPalette.border, lineWidth: active ? 1.5 : 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            Button {
                vm.runMagicCleanup(tightness: cleanupTightness)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                    Text("Run Magic Cleanup (\(cleanupTightness.displayName))")
                        .font(.system(size: 11.5, weight: .bold))
                }
                .foregroundStyle(.black.opacity(0.88))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(EditorPalette.primary)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func inspectorCheckRow(title: String, isOn: Bool, badge: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(isOn ? EditorPalette.primary : .white.opacity(0.35))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text(badge)
                    .font(.system(size: 10))
                    .foregroundStyle(CallcutTheme.textMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func inspectorActionRow(title: String, detail: String, accentPurple: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 12))
                    .foregroundStyle(accentPurple ? EditorPalette.purple : EditorPalette.primary)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("Run (\(detail))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(EditorPalette.primaryBright)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(EditorPalette.primary.opacity(0.12))
                    .clipShape(Capsule())
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func inspectorStaticRow(title: String, detail: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(EditorPalette.primary.opacity(0.8))
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.82))
            Spacer()
            Text(detail)
                .font(.system(size: 10))
                .foregroundStyle(CallcutTheme.textMuted)
        }
    }

    private var audioInspector: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Audio Mix")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Preview Volume")
                        .font(.system(size: 11))
                        .foregroundStyle(CallcutTheme.textSecondary)
                    Spacer()
                    Text("\(Int((vm.playerVolume * 100).rounded()))%")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white)
                }
                Slider(
                    value: Binding(
                        get: { Double(vm.playerVolume) },
                        set: { vm.setPlayerVolume(Float($0)) }
                    ),
                    in: 0...1
                )
                .tint(EditorPalette.primary)
            }

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            let fillerCount = vm.project.words.filter(\.isFiller).count
            let badTakeCount = vm.project.words.filter(\.isBadTake).count
            VStack(alignment: .leading, spacing: 8) {
                Text("Speech Diagnostics")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                inspectorStaticRow(title: "Detected filler words", detail: "\(fillerCount)")
                inspectorStaticRow(title: "Aborted take words", detail: "\(badTakeCount)")
                inspectorStaticRow(title: "Splice crossfades", detail: "20ms active")
            }
        }
    }

    private var speedInspector: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Review Playback Speed")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            Text("Watch faster while directing edits with Live Voice Director.")
                .font(.system(size: 11))
                .foregroundStyle(CallcutTheme.textSecondary)

            HStack(spacing: 8) {
                ForEach([Float(1.0), Float(1.5), Float(2.0)], id: \.self) { rate in
                    let active = vm.playbackRate == rate
                    Button {
                        vm.setPlaybackRate(rate)
                    } label: {
                        Text("\(String(format: rate == 1.5 ? "%.1f" : "%.0f", rate))x")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(active ? .black.opacity(0.88) : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(active ? EditorPalette.primary : EditorPalette.panelElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var styleInspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Editorial Look")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)

            ForEach(StylePreset.allCases) { preset in
                let active = vm.project.stylePreset == preset
                Button {
                    vm.setStylePreset(preset)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.displayName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("Default zoom \(String(format: "%.2f", preset.defaultZoomScale))×")
                                .font(.system(size: 10))
                                .foregroundStyle(CallcutTheme.textMuted)
                        }
                        Spacer()
                        if active {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(EditorPalette.primary)
                        }
                    }
                    .padding(9)
                    .background(EditorPalette.panelElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(active ? EditorPalette.primary : EditorPalette.border, lineWidth: active ? 1.5 : 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var aiInspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI Director")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button("Configure") {
                    vm.showSettingsSheet = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Text(vm.aiConfig.provider.displayName)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(EditorPalette.primaryBright)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(EditorPalette.field)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

            Text("QUICK COMMANDS")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(CallcutTheme.textMuted)
                .padding(.top, 4)

            ForEach([
                "Clean pauses, fillers, and bad takes",
                "Zoom 118% here",
                "Pop up '$50k MRR'",
                "Switch to 9:16 vertical",
            ], id: \.self) { prompt in
                Button {
                    Task { await vm.submitTextPrompt(prompt) }
                } label: {
                    HStack {
                        Text(prompt)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10))
                            .foregroundStyle(EditorPalette.primary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(EditorPalette.panelElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 5. Bottom Timeline Dock

    private var bottomTimelinePanel: some View {
        VStack(spacing: 0) {
            timelineToolbar
            Rectangle().fill(EditorPalette.border).frame(height: 1)

            ZStack(alignment: .bottomTrailing) {
                timelineTracksArea

                // Bottom-right quick [Voice | Director] pill
                floatingDirectorPill
                    .padding(.trailing, 12)
                    .padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(EditorPalette.panel)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(isTimelineDropTargeted ? EditorPalette.primaryBright : EditorPalette.border, lineWidth: isTimelineDropTargeted ? 2 : 1)
        )
        .onDrop(of: [.plainText, .fileURL], isTargeted: $isTimelineDropTargeted) { providers in
            handleTimelineDrop(providers)
        }
    }

    private var timelineToolbar: some View {
        HStack(spacing: 10) {
            timelineIconButton("plus", help: "Add media files (video, audio, images)") { openVideoPicker() }

            Rectangle().fill(EditorPalette.border).frame(width: 1, height: 16)

            timelineIconButton("arrow.uturn.backward", help: "Undo (⌘Z)", disabled: !vm.history.canUndo) { vm.undo() }
            timelineIconButton("arrow.uturn.forward", help: "Redo (⇧⌘Z)", disabled: !vm.history.canRedo) { vm.redo() }

            Rectangle().fill(EditorPalette.border).frame(width: 1, height: 16)

            timelineIconButton(
                "scissors",
                help: vm.selectedRangeMs == nil ? "Cut word at playhead" : "Cut selected timeframe",
                accent: vm.selectedRangeMs == nil ? nil : EditorPalette.primaryBright
            ) { vm.cutWordAtPlayhead() }
            timelineIconButton(
                "trash",
                help: vm.selectedClip != nil
                    ? "Delete selected clip (⌫)"
                    : (vm.selectedRangeMs != nil ? "Delete selected timeframe (⌫)" : "Select a clip to delete it (⌫)"),
                disabled: !vm.canDeleteSelection,
                accent: vm.canDeleteSelection ? CallcutTheme.accentVoice : nil
            ) { vm.deleteSelection() }
            timelineIconButton("wand.and.stars", help: "Magic Cleanup", accent: EditorPalette.primaryBright) {
                vm.runMagicCleanup(tightness: cleanupTightness)
            }
            timelineIconButton("plus.magnifyingglass", help: vm.selectedRangeMs == nil ? "Add zoom at playhead" : "Add zoom on selected timeframe") {
                vm.addZoomAtPlayhead(scale: draftZoomScale, easing: draftZoomEasing)
            }
            timelineIconButton("text.bubble", help: vm.selectedRangeMs == nil ? "Add callout at playhead" : "Add callout on selected timeframe") {
                vm.addCalloutAtPlayhead(text: draftCalloutText, style: draftCalloutStyle)
            }

            Rectangle().fill(EditorPalette.border).frame(width: 1, height: 16)

            // Mark In / Out & Range selection controls
            Button {
                vm.setInPointAtPlayhead()
                leftTab = .director
            } label: {
                Text("[ In")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(EditorPalette.panelElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("[", modifiers: .command)
            .help("Mark timeframe start at playhead (⌘[)")

            Button {
                vm.setOutPointAtPlayhead()
                leftTab = .director
            } label: {
                Text("Out ]")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(EditorPalette.panelElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("]", modifiers: .command)
            .help("Mark timeframe end at playhead (⌘])")

            if let sel = vm.selectedRangeMs {
                HStack(spacing: 4) {
                    Text("\(formatClock(sel.startMs))–\(formatClock(sel.endMs))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    Button {
                        vm.clearSelection()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.black.opacity(0.88))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(EditorPalette.primaryBright)
                .clipShape(Capsule())
                .help("Selected timeframe — drag edges on the clip to resize or click × to clear")
            } else {
                Button {
                    vm.selectRangeAroundPlayhead()
                    leftTab = .director
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "selection.pin.in.out")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Select Range")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(EditorPalette.primaryBright)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(EditorPalette.primary.opacity(0.12))
                    .overlay(Capsule().stroke(EditorPalette.primary.opacity(0.32), lineWidth: 1))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Select a timeframe (or drag directly across the video clip)")
            }

            Spacer()

            Text(vm.statusMessage)
                .font(.system(size: 10.5))
                .foregroundStyle(CallcutTheme.textMuted)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 320, alignment: .trailing)

            Spacer()

            // Live Voice mic quick toggle
            Button {
                Task { await vm.toggleVoiceDirector() }
            } label: {
                Image(systemName: vm.isListeningVoice ? "mic.fill" : "mic")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(vm.isListeningVoice ? CallcutTheme.accentVoice : .white.opacity(0.75))
                    .frame(width: 24, height: 24)
                    .background(vm.isListeningVoice ? CallcutTheme.accentVoice.opacity(0.18) : .clear)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Toggle Live Voice Director")

            Rectangle().fill(EditorPalette.border).frame(width: 1, height: 16)

            // Timeline zoom slider
            HStack(spacing: 5) {
                Button { timelineZoom = max(0.6, timelineZoom - 0.25) } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(.plain)

                Slider(value: $timelineZoom, in: 0.6...2.6)
                    .frame(width: 78)
                    .tint(.white.opacity(0.65))

                Button { timelineZoom = min(2.6, timelineZoom + 0.25) } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(EditorPalette.panel)
    }

    private func timelineIconButton(
        _ systemName: String,
        help: String,
        disabled: Bool = false,
        accent: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(disabled ? .white.opacity(0.25) : (accent ?? .white.opacity(0.78)))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    private var timelineTracksArea: some View {
        Group {
            if !vm.hasTimelineMedia {
                blankTimelineDropZone
            } else {
                stackedMultiTrackTimeline
            }
        }
    }

    // Blank timeline state (matches Screenshot 1: dashed "Drag material here and start to create" zone)
    private var blankTimelineDropZone: some View {
        ZStack(alignment: .topLeading) {
            // Subtle empty playhead guide on the left
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 2)
                    .stroke(Color.white.opacity(0.35), lineWidth: 1.2)
                    .frame(width: 8, height: 11)
                    .padding(.top, 2)
                Rectangle()
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 1)
            }
            .padding(.leading, 44)
            .allowsHitTesting(false)

            // Full-width dashed drop zone
            VStack {
                Spacer()
                HStack(spacing: 10) {
                    Image(systemName: "film")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isTimelineDropTargeted ? EditorPalette.primaryBright : .white.opacity(0.65))
                    Text(isTimelineDropTargeted
                         ? "Drop to add to timeline"
                         : "Drag material here and start to create")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isTimelineDropTargeted ? EditorPalette.primaryBright : .white.opacity(0.75))
                    Spacer()
                }
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isTimelineDropTargeted ? EditorPalette.primary.opacity(0.12) : Color.white.opacity(0.015))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(isTimelineDropTargeted ? EditorPalette.primaryBright : Color.white.opacity(0.14))
                )
                .padding(.leading, 48)
                .padding(.trailing, 18)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // Stacked multi-track timeline (matches Screenshot 2: vertical track rows + left control icons, NO Cover badge)
    private var stackedMultiTrackTimeline: some View {
        GeometryReader { geo in
            let gutterWidth: CGFloat = 114
            let viewportWidth = max(400, geo.size.width - gutterWidth)
            let totalDurationMs = max(1000, vm.compiledTimeline.totalOutputDurationMs)
            let primaryDurationMs = max(0, vm.compiledTimeline.primaryOutputDurationMs)
            let totalSeconds = max(10.0, Double(totalDurationMs) / 1000.0)
            let pixelsPerSecond = CGFloat(36.0 * timelineZoom)
            let totalClipWidth = max(240, CGFloat(Double(totalDurationMs) / 1000.0) * pixelsPerSecond)
            let primaryWidth = primaryDurationMs > 0
                ? max(120, CGFloat(Double(primaryDurationMs) / 1000.0) * pixelsPerSecond)
                : 0
            let rulerWidth = max(viewportWidth, totalClipWidth + 280)
            let playheadFraction = CGFloat(vm.currentTimeMs) / CGFloat(totalDurationMs)
            let playheadX = min(totalClipWidth, max(0, playheadFraction * totalClipWidth))

            let stackedVideos = Array(vm.project.appendedVideos.reversed())
            let stackedImages = Array(vm.project.imageOverlays.reversed())
            let stackedAudios = vm.project.audioOverlays
            let hasFX = !vm.compiledTimeline.zooms.isEmpty || !vm.compiledTimeline.callouts.isEmpty
            let hasMain = vm.mediaURL != nil

            VStack(spacing: 0) {
                // Ruler row (aligned with tracks below)
                HStack(spacing: 0) {
                    Color.clear
                        .frame(width: gutterWidth, height: 22)
                        .background(EditorPalette.bar.opacity(0.65))

                    ScrollView(.horizontal) {
                        ZStack(alignment: .topLeading) {
                            TimelineRulerView(
                                totalSeconds: max(totalSeconds + 15, Double(rulerWidth / pixelsPerSecond)),
                                pixelsPerSecond: pixelsPerSecond
                            )
                            .frame(width: rulerWidth, height: 22)
                            .padding(.leading, 14)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        let x = max(0, value.location.x - 14)
                                        let fraction = max(0, min(1, x / max(1, totalClipWidth)))
                                        vm.seek(toMs: Int((Double(totalDurationMs) * fraction).rounded()))
                                    }
                            )

                            // Playhead cap on ruler
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(Color.white, lineWidth: 1.5)
                                .background(RoundedRectangle(cornerRadius: 2).fill(EditorPalette.panel))
                                .frame(width: 9, height: 12)
                                .offset(x: 14 + playheadX - 4.5, y: 2)
                                .allowsHitTesting(false)
                        }
                        .frame(width: rulerWidth + 28, height: 22, alignment: .topLeading)
                    }
                    .scrollIndicators(.never)
                }

                Rectangle().fill(EditorPalette.border).frame(height: 1)

                // Vertically scrollable stacked tracks (Gutter + Track Lanes synchronized)
                ScrollView(.vertical) {
                    HStack(alignment: .top, spacing: 0) {
                        // Left per-track icon controls (NO Cover button!)
                        VStack(spacing: 6) {
                            if hasFX {
                                trackGutterRow(
                                    icon: "sparkles",
                                    isLocked: false,
                                    isHidden: false,
                                    isMuted: false,
                                    showAudioControl: false,
                                    height: 22,
                                    onToggleLock: {},
                                    onToggleHide: {},
                                    onToggleMute: {},
                                    onRemove: nil
                                )
                            }

                            ForEach(stackedVideos) { clip in
                                trackGutterRow(
                                    icon: "play.rectangle",
                                    isLocked: clip.isLocked,
                                    isHidden: clip.isHidden,
                                    isMuted: clip.isMuted,
                                    showAudioControl: true,
                                    height: 58,
                                    onToggleLock: { vm.toggleOverlayLocked(clip.id) },
                                    onToggleHide: { vm.toggleOverlayHidden(clip.id) },
                                    onToggleMute: { vm.toggleOverlayMuted(clip.id) },
                                    onRemove: { vm.removeTimelineOverlay(clip.id) }
                                )
                            }

                            ForEach(stackedImages) { clip in
                                trackGutterRow(
                                    icon: "photo",
                                    isLocked: clip.isLocked,
                                    isHidden: clip.isHidden,
                                    isMuted: false,
                                    showAudioControl: false,
                                    height: 46,
                                    onToggleLock: { vm.toggleOverlayLocked(clip.id) },
                                    onToggleHide: { vm.toggleOverlayHidden(clip.id) },
                                    onToggleMute: {},
                                    onRemove: { vm.removeTimelineOverlay(clip.id) }
                                )
                            }

                            if hasMain {
                                trackGutterRow(
                                    icon: "play.rectangle",
                                    isLocked: vm.isMainTrackLocked,
                                    isHidden: vm.isMainTrackHidden,
                                    isMuted: vm.isMainTrackMuted,
                                    showAudioControl: true,
                                    height: 62,
                                    onToggleLock: { vm.isMainTrackLocked.toggle() },
                                    onToggleHide: { vm.isMainTrackHidden.toggle() },
                                    onToggleMute: {
                                        vm.isMainTrackMuted.toggle()
                                        vm.player.isMuted = vm.isMainTrackMuted
                                    },
                                    onRemove: { vm.clearMainTrack() }
                                )
                            }

                            ForEach(stackedAudios) { clip in
                                trackGutterRow(
                                    icon: "waveform",
                                    isLocked: clip.isLocked,
                                    isHidden: clip.isHidden,
                                    isMuted: clip.isMuted,
                                    showAudioControl: true,
                                    height: 34,
                                    onToggleLock: { vm.toggleOverlayLocked(clip.id) },
                                    onToggleHide: { vm.toggleOverlayHidden(clip.id) },
                                    onToggleMute: { vm.toggleOverlayMuted(clip.id) },
                                    onRemove: { vm.removeTimelineOverlay(clip.id) }
                                )
                            }
                        }
                        .padding(.vertical, 6)
                        .frame(width: gutterWidth)
                        .background(EditorPalette.bar.opacity(0.65))

                        // Right horizontally scrollable stacked track canvas + continuous playhead
                        ScrollView(.horizontal) {
                            ZStack(alignment: .topLeading) {
                                VStack(alignment: .leading, spacing: 6) {
                                    if hasFX {
                                        timelineOverlayLane(
                                            rulerWidth: rulerWidth,
                                            clipWidth: totalClipWidth,
                                            totalDurationMs: totalDurationMs
                                        )
                                    }

                                    ForEach(stackedVideos) { clip in
                                        stackedVideoTrackRow(
                                            clip: clip,
                                            rulerWidth: rulerWidth,
                                            pixelsPerSecond: pixelsPerSecond
                                        )
                                    }

                                    ForEach(stackedImages) { clip in
                                        stackedImageTrackRow(
                                            clip: clip,
                                            rulerWidth: rulerWidth,
                                            pixelsPerSecond: pixelsPerSecond
                                        )
                                    }

                                    if hasMain {
                                        ZStack(alignment: .topLeading) {
                                            Color.clear
                                                .frame(width: rulerWidth, height: 62)
                                                .contentShape(Rectangle())
                                                .onTapGesture { vm.selectClip(nil) }

                                            filmstripClipTrack(
                                                clipWidth: primaryWidth,
                                                totalDurationMs: primaryDurationMs > 0 ? primaryDurationMs : totalDurationMs
                                            )
                                            .contentShape(Rectangle())
                                            .contextMenu { clipContextMenu(.main) }
                                            .gesture(
                                                DragGesture(minimumDistance: 0, coordinateSpace: .named("filmstripClip"))
                                                    .onChanged { value in
                                                        let clampedWidth = max(1, primaryWidth)
                                                        let currentFrac = max(0, min(1, value.location.x / clampedWidth))
                                                        let currentMs = Int((Double(max(1, primaryDurationMs)) * currentFrac).rounded())
                                                        if abs(value.location.x - value.startLocation.x) >= 6 {
                                                            let startFrac = max(0, min(1, value.startLocation.x / clampedWidth))
                                                            let startMs = Int((Double(max(1, primaryDurationMs)) * startFrac).rounded())
                                                            vm.setSelection(startMs: startMs, endMs: currentMs)
                                                        }
                                                        vm.seek(toMs: currentMs)
                                                    }
                                                    .onEnded { value in
                                                        if abs(value.location.x - value.startLocation.x) >= 6 {
                                                            leftTab = .director
                                                        } else {
                                                            // Plain click selects the whole clip (⌫ deletes it).
                                                            vm.selectClip(.main)
                                                        }
                                                    }
                                            )

                                            if let selection = vm.selectedRangeMs {
                                                timelineSelectionOverlay(
                                                    selection: selection,
                                                    clipWidth: primaryWidth,
                                                    totalDurationMs: max(1, primaryDurationMs)
                                                )
                                            }
                                        }
                                        .coordinateSpace(name: "filmstripClip")
                                    }

                                    ForEach(stackedAudios) { clip in
                                        stackedAudioTrackRow(
                                            clip: clip,
                                            rulerWidth: rulerWidth,
                                            pixelsPerSecond: pixelsPerSecond
                                        )
                                    }
                                }
                                .padding(.leading, 14)
                                .padding(.vertical, 6)

                                // Continuous white vertical playhead line across all stacked tracks
                                Rectangle()
                                    .fill(Color.white)
                                    .frame(width: 1.5)
                                    .frame(maxHeight: .infinity)
                                    .offset(x: 14 + playheadX - 0.75)
                                    .allowsHitTesting(false)
                            }
                            .frame(width: rulerWidth + 28, alignment: .topLeading)
                        }
                        .scrollIndicators(.never)
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func trackGutterRow(
        icon: String,
        isLocked: Bool,
        isHidden: Bool,
        isMuted: Bool,
        showAudioControl: Bool,
        height: CGFloat,
        onToggleLock: @escaping () -> Void,
        onToggleHide: @escaping () -> Void,
        onToggleMute: @escaping () -> Void,
        onRemove: (() -> Void)?
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
                .frame(width: 14)

            Button(action: onToggleLock) {
                Image(systemName: isLocked ? "lock.fill" : "lock")
                    .font(.system(size: 9.5))
                    .foregroundStyle(isLocked ? EditorPalette.primaryBright : .white.opacity(0.55))
            }
            .buttonStyle(.plain)
            .help(isLocked ? "Unlock track" : "Lock track")

            Button(action: onToggleHide) {
                Image(systemName: isHidden ? "eye.slash" : "eye")
                    .font(.system(size: 9.5))
                    .foregroundStyle(isHidden ? CallcutTheme.accentVoice : .white.opacity(0.6))
            }
            .buttonStyle(.plain)
            .help(isHidden ? "Show track" : "Hide track")

            if showAudioControl {
                Button(action: onToggleMute) {
                    Image(systemName: isMuted ? "speaker.slash" : "speaker.wave.2")
                        .font(.system(size: 9.5))
                        .foregroundStyle(isMuted ? CallcutTheme.accentVoice : .white.opacity(0.6))
                }
                .buttonStyle(.plain)
                .help(isMuted ? "Unmute track" : "Mute track")
            } else {
                Color.clear.frame(width: 12, height: 12)
            }

            if let onRemove {
                Menu {
                    Button(isLocked ? "Unlock Track" : "Lock Track", action: onToggleLock)
                    Button(isHidden ? "Show Track" : "Hide Track", action: onToggleHide)
                    Divider()
                    Button("Delete Clip", role: .destructive, action: onRemove)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            } else {
                Color.clear.frame(width: 14, height: 14)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(Color.white.opacity(0.015))
    }

    private func stackedVideoTrackRow(clip: TimelineClipOverlay, rulerWidth: CGFloat, pixelsPerSecond: CGFloat) -> some View {
        let startX = CGFloat(Double(clip.outputStartMs) / 1000.0) * pixelsPerSecond
        let w = max(90, CGFloat(Double(clip.durationMs) / 1000.0) * pixelsPerSecond)
        let frames = vm.assetFilmstrips[clip.assetId] ?? []
        let fallbackThumb = vm.assetThumbnails[clip.assetId]

        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(Color.white.opacity(0.018))
                .frame(width: rulerWidth, height: 58)
                .contentShape(Rectangle())
                .onTapGesture { vm.selectClip(nil) }

            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Text(clip.fileName)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(formatSMPTE(clip.durationMs))
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.72))
                    if vm.isClipSelected(.overlay(clip.id)) && !clip.isLocked {
                        Button {
                            vm.deleteOverlayClip(clip.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.9))
                                .frame(width: 13, height: 13)
                                .background(Color.black.opacity(0.35))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Remove from timeline (⌫)")
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 16)
                .background(EditorPalette.clipHeader)

                // Filmstrip row
                ZStack {
                    if !frames.isEmpty {
                        let tileCount = max(1, Int((w / 48).rounded(.up)))
                        let tileW = w / CGFloat(tileCount)
                        let tiles: [NSImage] = (0..<tileCount).map { idx in
                            frames[min(frames.count - 1, (idx * frames.count) / tileCount)]
                        }
                        HStack(spacing: 0) {
                            ForEach(Array(tiles.enumerated()), id: \.offset) { _, img in
                                Image(nsImage: img)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: tileW, height: 30)
                                    .clipped()
                            }
                        }
                    } else if let fallbackThumb {
                        Image(nsImage: fallbackThumb)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: w, height: 30)
                            .clipped()
                    } else {
                        Color(red: 0.12, green: 0.16, blue: 0.11)
                        Image(systemName: "film")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.3))
                    }
                }
                .frame(width: w, height: 30)
                .clipped()

                // Mini embedded audio waveform bar along bottom (matches Screenshot 2)
                miniWaveformStrip(width: w, muted: clip.isMuted)
                    .frame(width: w, height: 12)
            }
            .frame(width: w, height: 58)
            .opacity(clip.isHidden ? 0.35 : 1)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(EditorPalette.primary.opacity(0.85), lineWidth: 1.2)
            )
            .modifier(TimelineClipSelectionChrome(isSelected: vm.isClipSelected(.overlay(clip.id))))
            .contentShape(Rectangle())
            .onTapGesture { vm.selectClip(.overlay(clip.id)) }
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onEnded { value in
                        vm.selectClip(.overlay(clip.id))
                        guard !clip.isLocked else { return }
                        let deltaMs = Int((Double(value.translation.width / max(1, pixelsPerSecond)) * 1000.0).rounded())
                        vm.moveTimelineOverlay(clip.id, toStartMs: max(0, clip.outputStartMs + deltaMs))
                    }
            )
            .contextMenu { clipContextMenu(.overlay(clip.id)) }
            .offset(x: startX)
        }
        .frame(height: 58)
    }

    private func stackedImageTrackRow(clip: TimelineClipOverlay, rulerWidth: CGFloat, pixelsPerSecond: CGFloat) -> some View {
        let startX = CGFloat(Double(clip.outputStartMs) / 1000.0) * pixelsPerSecond
        let w = max(76, CGFloat(Double(clip.durationMs) / 1000.0) * pixelsPerSecond)
        let thumb = vm.assetThumbnails[clip.assetId]

        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(Color.white.opacity(0.018))
                .frame(width: rulerWidth, height: 46)
                .contentShape(Rectangle())
                .onTapGesture { vm.selectClip(nil) }

            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Text(clip.fileName)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if vm.isClipSelected(.overlay(clip.id)) && !clip.isLocked {
                        Button {
                            vm.deleteOverlayClip(clip.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.9))
                                .frame(width: 12, height: 12)
                                .background(Color.black.opacity(0.35))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Remove from timeline (⌫)")
                    }
                }
                .padding(.horizontal, 5)
                .frame(height: 15)
                .background(EditorPalette.clipHeader)

                ZStack {
                    if let thumb {
                        let tileCount = max(1, Int((w / 46).rounded(.up)))
                        let tileW = w / CGFloat(tileCount)
                        HStack(spacing: 0) {
                            ForEach(0..<tileCount, id: \.self) { _ in
                                Image(nsImage: thumb)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: tileW, height: 31)
                                    .clipped()
                            }
                        }
                    } else {
                        Color(red: 0.14, green: 0.17, blue: 0.13)
                        Image(systemName: "photo")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                .frame(width: w, height: 31)
                .clipped()
            }
            .frame(width: w, height: 46)
            .opacity(clip.isHidden ? 0.35 : 1)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Color.white.opacity(0.35), lineWidth: 1.2)
            )
            .modifier(TimelineClipSelectionChrome(isSelected: vm.isClipSelected(.overlay(clip.id))))
            .contentShape(Rectangle())
            .onTapGesture { vm.selectClip(.overlay(clip.id)) }
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onEnded { value in
                        vm.selectClip(.overlay(clip.id))
                        guard !clip.isLocked else { return }
                        let deltaMs = Int((Double(value.translation.width / max(1, pixelsPerSecond)) * 1000.0).rounded())
                        vm.moveTimelineOverlay(clip.id, toStartMs: max(0, clip.outputStartMs + deltaMs))
                    }
            )
            .contextMenu { clipContextMenu(.overlay(clip.id)) }
            .offset(x: startX)
        }
        .frame(height: 46)
    }

    private func stackedAudioTrackRow(clip: TimelineClipOverlay, rulerWidth: CGFloat, pixelsPerSecond: CGFloat) -> some View {
        let startX = CGFloat(Double(clip.outputStartMs) / 1000.0) * pixelsPerSecond
        let w = max(90, CGFloat(Double(clip.durationMs) / 1000.0) * pixelsPerSecond)

        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(Color.white.opacity(0.018))
                .frame(width: rulerWidth, height: 34)
                .contentShape(Rectangle())
                .onTapGesture { vm.selectClip(nil) }

            VStack(spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: "waveform")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(CallcutTheme.accentSuccess)
                    Text(clip.fileName)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(formatClock(clip.durationMs))
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.65))
                    if vm.isClipSelected(.overlay(clip.id)) && !clip.isLocked {
                        Button {
                            vm.deleteOverlayClip(clip.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white.opacity(0.9))
                                .frame(width: 13, height: 13)
                                .background(Color.black.opacity(0.35))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Remove from timeline (⌫)")
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 18)

                miniWaveformStrip(width: w, muted: clip.isMuted)
                    .frame(width: w, height: 14)
            }
            .frame(width: w, height: 32)
            .opacity(clip.isMuted || clip.isHidden ? 0.35 : 1)
            .background(Color(red: 0.08, green: 0.25, blue: 0.18))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(CallcutTheme.accentSuccess.opacity(0.75), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .modifier(TimelineClipSelectionChrome(isSelected: vm.isClipSelected(.overlay(clip.id))))
            .contentShape(Rectangle())
            .onTapGesture { vm.selectClip(.overlay(clip.id)) }
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onEnded { value in
                        vm.selectClip(.overlay(clip.id))
                        guard !clip.isLocked else { return }
                        let deltaMs = Int((Double(value.translation.width / max(1, pixelsPerSecond)) * 1000.0).rounded())
                        vm.moveTimelineOverlay(clip.id, toStartMs: max(0, clip.outputStartMs + deltaMs))
                    }
            )
            .contextMenu { clipContextMenu(.overlay(clip.id)) }
            .offset(x: startX)
        }
        .frame(height: 34)
    }

    private func miniWaveformStrip(width: CGFloat, muted: Bool) -> some View {
        Canvas { context, size in
            let bg = Color(red: 0.09, green: 0.16, blue: 0.07)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(bg))
            let barStep: CGFloat = 3.5
            let count = Int(size.width / barStep)
            let barColor = muted ? Color.white.opacity(0.16) : EditorPalette.primary.opacity(0.72)
            for i in 0..<count {
                let norm = CGFloat(((i * 37 + 13) % 10)) / 10.0
                let h = max(2, size.height * (0.25 + 0.70 * norm))
                let rect = CGRect(x: CGFloat(i) * barStep, y: size.height - h, width: 2, height: h)
                context.fill(Path(rect), with: .color(barColor))
            }
        }
    }

    private func timelineOverlayLane(rulerWidth: CGFloat, clipWidth: CGFloat, totalDurationMs: Int) -> some View {
        let total = CGFloat(max(1, totalDurationMs))
        return ZStack(alignment: .leading) {
            Color.clear.frame(width: rulerWidth, height: 22)

            ForEach(vm.compiledTimeline.zooms) { zoom in
                let x = CGFloat(zoom.outputRangeMs.startMs) / total * clipWidth
                let w = max(28, CGFloat(zoom.outputRangeMs.durationMs) / total * clipWidth)
                Text("\(Int((zoom.scale * 100).rounded()))%")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: w, height: 15)
                    .background(EditorPalette.purple.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    .contextMenu {
                        Button("Delete Zoom", role: .destructive) { vm.removeZoom(zoom.id) }
                    }
                    .offset(x: x)
            }

            ForEach(vm.compiledTimeline.callouts) { callout in
                let x = CGFloat(callout.outputRangeMs.startMs) / total * clipWidth
                let w = max(44, CGFloat(callout.outputRangeMs.durationMs) / total * clipWidth)
                Text(callout.text)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.black.opacity(0.85))
                    .lineLimit(1)
                    .padding(.horizontal, 4)
                    .frame(width: w, height: 15)
                    .background(CallcutTheme.accentCallout)
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    .contextMenu {
                        Button("Delete Callout", role: .destructive) { vm.removeCallout(callout.id) }
                    }
                    .offset(x: x)
            }
        }
    }

    private func filmstripClipTrack(clipWidth: CGFloat, totalDurationMs: Int) -> some View {
        VStack(spacing: 0) {
            // Teal clip title header
            HStack(spacing: 6) {
                Text(vm.project.media.fileName.isEmpty ? vm.project.name : vm.project.media.fileName)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
                Text(formatSMPTE(totalDurationMs))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                if vm.isClipSelected(.main) && !vm.isMainTrackLocked {
                    Button {
                        vm.deleteMainClip()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 13, height: 13)
                            .background(Color.black.opacity(0.35))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Remove from timeline (⌫)")
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 16)
            .background(EditorPalette.clipHeader)

            // Filmstrip frame tiles + cut splice ticks
            let thumbnails = vm.filmstripThumbnails
            ZStack(alignment: .leading) {
                if !thumbnails.isEmpty {
                    let count = max(1, Int((clipWidth / 52).rounded(.up)))
                    let tileWidth = clipWidth / CGFloat(count)
                    let tiles: [NSImage] = (0..<count).map { idx in
                        let thumbIndex = min(thumbnails.count - 1, (idx * thumbnails.count) / count)
                        return thumbnails[thumbIndex]
                    }
                    HStack(spacing: 0) {
                        ForEach(Array(tiles.enumerated()), id: \.offset) { _, thumb in
                            Image(nsImage: thumb)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: tileWidth, height: 38)
                                .clipped()
                        }
                    }
                } else {
                    // Clean filmstrip placeholder tiles
                    HStack(spacing: 1) {
                        let count = max(4, Int((clipWidth / 54).rounded(.up)))
                        ForEach(0..<count, id: \.self) { idx in
                            ZStack {
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.14, green: 0.22, blue: 0.28),
                                        Color(red: 0.09, green: 0.14, blue: 0.18),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                Image(systemName: "person.fill")
                                    .font(.system(size: 16))
                                    .foregroundStyle(.white.opacity(idx % 2 == 0 ? 0.25 : 0.18))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }

                // Splice marks where non-destructive cuts join
                ForEach(vm.compiledTimeline.segments.dropFirst()) { seg in
                    let x = CGFloat(seg.outputRangeMs.startMs) / CGFloat(max(1, totalDurationMs)) * clipWidth
                    Rectangle()
                        .fill(EditorPalette.primaryBright.opacity(0.85))
                        .frame(width: 1.5, height: 38)
                        .offset(x: x)
                }
            }
            .frame(height: 34)

            // Embedded mini audio waveform strip along bottom of Main video clip (matches Screenshot 2)
            miniWaveformStrip(width: clipWidth, muted: vm.isMainTrackMuted)
                .frame(width: clipWidth, height: 12)
        }
        .frame(width: clipWidth, height: 62)
        .opacity(vm.isMainTrackHidden ? 0.35 : 1)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(EditorPalette.primary, lineWidth: 1.5)
        )
        .modifier(TimelineClipSelectionChrome(isSelected: vm.isClipSelected(.main)))
    }

    // MARK: Clip Right-Click Menu

    @ViewBuilder
    private func clipContextMenu(_ selection: TimelineClipSelection) -> some View {
        switch selection {
        case .main:
            Button(vm.isMainTrackLocked ? "Unlock Track" : "Lock Track") { vm.isMainTrackLocked.toggle() }
            Button(vm.isMainTrackHidden ? "Show Track" : "Hide Track") { vm.isMainTrackHidden.toggle() }
            Button(vm.isMainTrackMuted ? "Unmute" : "Mute") {
                vm.isMainTrackMuted.toggle()
                vm.player.isMuted = vm.isMainTrackMuted
            }
            Divider()
            Button("Delete Clip", role: .destructive) {
                vm.selectClip(.main)
                vm.deleteMainClip()
            }
            .disabled(vm.isMainTrackLocked)
        case .overlay(let id):
            let clip = (vm.project.appendedVideos + vm.project.imageOverlays + vm.project.audioOverlays)
                .first(where: { $0.id == id })
            if let clip {
                Button(clip.isLocked ? "Unlock Track" : "Lock Track") { vm.toggleOverlayLocked(id) }
                Button(clip.isHidden ? "Show Track" : "Hide Track") { vm.toggleOverlayHidden(id) }
                if clip.kind != .image {
                    Button(clip.isMuted ? "Unmute" : "Mute") { vm.toggleOverlayMuted(id) }
                }
                Divider()
                Button("Delete Clip", role: .destructive) {
                    vm.selectClip(.overlay(id))
                    vm.deleteOverlayClip(id)
                }
                .disabled(clip.isLocked)
            }
        }
    }

    // MARK: Interactive Timeframe Selection Overlay (with Draggable Trim Handles)

    private func timelineSelectionOverlay(
        selection: TimeRangeMs,
        clipWidth: CGFloat,
        totalDurationMs: Int
    ) -> some View {
        let total = CGFloat(max(1, totalDurationMs))
        let startX = max(0, min(clipWidth, CGFloat(selection.startMs) / total * clipWidth))
        let endX = max(startX + 18, min(clipWidth, CGFloat(selection.endMs) / total * clipWidth))
        let selWidth = max(18, endX - startX)
        let handleW: CGFloat = 11
        let durationSec = String(format: "%.1fs", Double(selection.durationMs) / 1000.0)

        return ZStack(alignment: .topLeading) {
            // Dim regions outside the selected timeframe
            if startX > 0 {
                Rectangle()
                    .fill(Color.black.opacity(0.48))
                    .frame(width: startX, height: 62)
                    .allowsHitTesting(false)
            }
            if endX < clipWidth {
                Rectangle()
                    .fill(Color.black.opacity(0.48))
                    .frame(width: clipWidth - endX, height: 62)
                    .offset(x: endX)
                    .allowsHitTesting(false)
            }

            // Glowing selection highlight body
            Rectangle()
                .fill(EditorPalette.primaryBright.opacity(0.16))
                .frame(width: selWidth, height: 62)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(EditorPalette.primaryBright, lineWidth: 2)
                )
                .offset(x: startX)
                .allowsHitTesting(false)

            // Floating timeframe badge directly above selection
            HStack(spacing: 5) {
                Button {
                    vm.playSelectedRange()
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 7.5, weight: .bold))
                }
                .buttonStyle(.plain)
                .help("Play selected timeframe")

                Text("\(formatClock(selection.startMs)) – \(formatClock(selection.endMs)) (\(durationSec))")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .fixedSize()

                Button {
                    vm.clearSelection()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 7.5, weight: .bold))
                }
                .buttonStyle(.plain)
                .help("Clear timeframe selection")
            }
            .foregroundStyle(.black.opacity(0.88))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(EditorPalette.primaryBright))
            .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
            .offset(x: max(0, min(clipWidth - 138, startX)), y: -22)

            // Left trim handle
            selectionTrimHandle(isLeading: true)
                .frame(width: handleW, height: 62)
                .offset(x: max(0, startX - handleW / 2))
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .named("filmstripClip"))
                        .onChanged { value in
                            let frac = max(0, min(1, value.location.x / max(1, clipWidth)))
                            let newStart = Int((Double(totalDurationMs) * frac).rounded())
                            let clampedStart = min(newStart, max(0, selection.endMs - 200))
                            vm.setSelection(startMs: clampedStart, endMs: selection.endMs)
                            vm.seek(toMs: clampedStart)
                        }
                )

            // Right trim handle
            selectionTrimHandle(isLeading: false)
                .frame(width: handleW, height: 62)
                .offset(x: min(clipWidth - handleW, endX - handleW / 2))
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .named("filmstripClip"))
                        .onChanged { value in
                            let frac = max(0, min(1, value.location.x / max(1, clipWidth)))
                            let newEnd = Int((Double(totalDurationMs) * frac).rounded())
                            let clampedEnd = max(newEnd, min(totalDurationMs, selection.startMs + 200))
                            vm.setSelection(startMs: selection.startMs, endMs: clampedEnd)
                            vm.seek(toMs: clampedEnd)
                        }
                )
        }
        .frame(width: clipWidth, height: 62, alignment: .topLeading)
    }

    private func selectionTrimHandle(isLeading: Bool) -> some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: isLeading ? 4 : 1,
                bottomLeadingRadius: isLeading ? 4 : 1,
                bottomTrailingRadius: isLeading ? 1 : 4,
                topTrailingRadius: isLeading ? 1 : 4
            )
            .fill(EditorPalette.primaryBright)
            RoundedRectangle(cornerRadius: 1)
                .fill(Color.black.opacity(0.65))
                .frame(width: 2, height: 18)
        }
        .contentShape(Rectangle().inset(by: -4))
    }

    private func directorActionChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(EditorPalette.primaryBright)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(EditorPalette.field)
            .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // Bottom-right quick pill (switches left sidebar straight to Director or triggers Live Voice)
    private var floatingDirectorPill: some View {
        HStack(spacing: 0) {
            Button {
                leftTab = .director
                Task { await vm.toggleVoiceDirector() }
            } label: {
                Image(systemName: vm.isListeningVoice ? "waveform" : "mic.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(vm.isListeningVoice ? CallcutTheme.accentVoice : .white.opacity(0.85))
                    .frame(width: 32, height: 30)
            }
            .buttonStyle(.plain)
            .help("Live Voice Director")

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 1, height: 16)

            Button {
                leftTab = .director
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(EditorPalette.primaryBright)
                    Text("Callcut Director")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
            }
            .buttonStyle(.plain)
            .help("Focus AI Director Chat")
        }
        .background(EditorPalette.panelElevated.opacity(0.96))
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
    }

    // MARK: - Formatting & File Panels

    private func formatSMPTE(_ ms: Int) -> String {
        let clamped = max(0, ms)
        let totalSeconds = clamped / 1000
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        let frames = ((clamped % 1000) * 30) / 1000
        return String(format: "%02d:%02d:%02d:%02d", hours, minutes, seconds, frames)
    }

    private func formatClock(_ ms: Int) -> String {
        let totalSeconds = max(0, ms / 1000)
        return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    private func openVideoPicker() {
        let panel = NSOpenPanel()
        panel.title = "Import Media (Video, Audio, Images, Files)"
        panel.prompt = "Add to Project"
        panel.allowedContentTypes = [
            .movie, .mpeg4Movie, .quickTimeMovie,
            .audio, .mp3, .wav, .mpeg4Audio,
            .image, .png, .jpeg, .heic,
            .plainText, .text
        ]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            let urls = panel.urls
            // Import into Media Bin only so the timeline stays blank until you drag items into it!
            Task { await vm.importMediaFiles(urls, addToTimeline: false) }
        }
    }

    private func handleTimelineDrop(_ providers: [NSItemProvider]) -> Bool {
        let viewModel = vm
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                Self.loadDroppedURL(from: provider) { url in
                    Task { @MainActor in
                        await viewModel.importMediaFiles([url], addToTimeline: true)
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                accepted = true
                Self.loadDroppedText(from: provider) { idString in
                    Task { @MainActor in
                        viewModel.placeAssetById(idString)
                    }
                }
            }
        }
        return accepted
    }

    private func openAttachmentPicker() {
        let panel = NSOpenPanel()
        panel.title = "Attach files to Callcut Director"
        panel.prompt = "Attach"
        panel.allowedContentTypes = [
            .movie, .mpeg4Movie, .quickTimeMovie,
            .image, .png, .jpeg, .heic,
            .audio, .mp3, .wav, .mpeg4Audio,
            .plainText, .text, .utf8PlainText
        ]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            vm.addAttachments(from: panel.urls)
        }
    }

    private func handleDroppedFiles(_ providers: [NSItemProvider], importDirectlyToMedia: Bool = false) -> Bool {
        let viewModel = vm
        let targetMedia = importDirectlyToMedia || leftTab == .media
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                if !targetMedia {
                    leftTab = .director
                }
                Self.loadDroppedURL(from: provider) { url in
                    Task { @MainActor in
                        if targetMedia {
                            await viewModel.importMediaFiles([url], addToTimeline: importDirectlyToMedia)
                        } else {
                            viewModel.addAttachments(from: [url])
                        }
                    }
                }
            }
        }
        return accepted
    }

    nonisolated private static func loadDroppedURL(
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
            if let url {
                onURL(url)
            }
        }
    }

    nonisolated private static func loadDroppedText(
        from provider: NSItemProvider,
        onText: @escaping @Sendable (String) -> Void
    ) {
        provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
            let text: String?
            if let str = item as? String {
                text = str
            } else if let data = item as? Data {
                text = String(data: data, encoding: .utf8)
            } else {
                text = nil
            }
            if let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                onText(trimmed)
            }
        }
    }

    private func openMP4ExportPanel() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = "\(vm.project.name)_callcut.mp4"
        if panel.runModal() == .OK, let url = panel.url {
            Task { await vm.exportMP4(to: url) }
        }
    }

    private func openFCPXMLExportPanel() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "fcpxml") ?? .xml]
        panel.nameFieldStringValue = "\(vm.project.name).fcpxml"
        if panel.runModal() == .OK, let url = panel.url {
            vm.exportFCPXML(to: url)
        }
    }

    private func openSaveBundlePanel() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(vm.project.name).callcut"
        if panel.runModal() == .OK, let url = panel.url {
            vm.saveProjectBundle(to: url)
        }
    }
}

// MARK: - Timeline Clip Selection Chrome

/// CapCut-style white outline drawn around the selected timeline clip.
private struct TimelineClipSelectionChrome: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Color.white, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
                    .allowsHitTesting(false)
            )
            .shadow(color: isSelected ? Color.white.opacity(0.25) : .clear, radius: 4)
    }
}

// MARK: - Timeline Time Ruler

private struct TimelineRulerView: View {
    let totalSeconds: Double
    let pixelsPerSecond: CGFloat

    var body: some View {
        Canvas { context, size in
            let maxSec = Int(ceil(totalSeconds))
            let majorStep = pixelsPerSecond < 28 ? 10 : 5

            for sec in 0...maxSec {
                let x = CGFloat(sec) * pixelsPerSecond
                guard x <= size.width else { break }

                let isMajor = sec % majorStep == 0
                let tickHeight: CGFloat = isMajor ? 8 : 4
                let tickRect = CGRect(x: x, y: size.height - tickHeight, width: 1, height: tickHeight)
                context.fill(Path(tickRect), with: .color(.white.opacity(isMajor ? 0.28 : 0.14)))

                if isMajor {
                    let label = String(format: "%02d:%02d", sec / 60, sec % 60)
                    let text = Text(label)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                    context.draw(text, at: CGPoint(x: x + 4, y: 8), anchor: .leading)
                }
            }
        }
    }
}

// MARK: - Cyan Pill Toggle (matches CapCut Inspector switch)

private struct CyanPillToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                isOn.toggle()
            }
        } label: {
            Capsule()
                .fill(isOn ? EditorPalette.primary : EditorPalette.field)
                .frame(width: 32, height: 17)
                .overlay(
                    Circle()
                        .fill(Color.white)
                        .frame(width: 13, height: 13)
                        .offset(x: isOn ? 7 : -7)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Media Bin Tiles (Grid View + Filmstrip List View matching CapCut screenshots)

private struct MediaGridTile: View {
    let asset: ProjectMediaAsset
    let thumbnail: NSImage?
    let isMain: Bool
    let durationLabel: String?
    let onAddToTimeline: () -> Void
    let onAttachToChat: () -> Void
    let onSetAsMain: () -> Void
    let onRemove: () -> Void

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Color(red: 0.165, green: 0.172, blue: 0.182)

                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    LinearGradient(
                        colors: asset.kind == .audio
                            ? [Color(red: 0.08, green: 0.24, blue: 0.17), Color(red: 0.05, green: 0.13, blue: 0.09)]
                            : [Color(red: 0.16, green: 0.17, blue: 0.18), Color(red: 0.12, green: 0.13, blue: 0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: asset.kind == .audio ? "waveform" : (asset.kind == .image ? "photo" : (asset.kind == .video ? "film" : "doc.text")))
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(asset.kind == .audio ? CallcutTheme.accentSuccess : .white.opacity(0.42))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 88)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if let durationLabel {
                    Text(durationLabel)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.85), radius: 3, y: 1)
                        .padding(.top, 5)
                        .padding(.trailing, 6)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if hovering {
                    Button(action: onAddToTimeline) {
                        ZStack {
                            Circle()
                                .fill(EditorPalette.primary)
                                .frame(width: 22, height: 22)
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .black))
                                .foregroundStyle(.black.opacity(0.88))
                        }
                        .shadow(color: .black.opacity(0.45), radius: 4, y: 1)
                    }
                    .buttonStyle(.plain)
                    .padding(6)
                    .help("Add to timeline")
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(hovering ? EditorPalette.primary.opacity(0.85) : Color.white.opacity(0.06), lineWidth: hovering ? 1.5 : 1)
            )

            Text(asset.fileName)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .contentShape(Rectangle())
        .draggable(asset.id.uuidString) {
            HStack(spacing: 6) {
                Image(systemName: asset.kind == .audio ? "waveform" : (asset.kind == .image ? "photo" : "film"))
                    .foregroundStyle(EditorPalette.primaryBright)
                Text(asset.fileName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(EditorPalette.panelElevated)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(EditorPalette.primary, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { onAddToTimeline() }
        .contextMenu {
            Button("Add to Timeline") { onAddToTimeline() }
            Button("Attach to Director Chat") { onAttachToChat() }
            if asset.kind == .video && !isMain {
                Button("Set as Main Transcript Video") { onSetAsMain() }
            }
            if !isMain {
                Divider()
                Button("Remove", role: .destructive) { onRemove() }
            }
        }
    }
}

private struct MediaFilmstripRow: View {
    let asset: ProjectMediaAsset
    let thumbnail: NSImage?
    let filmstrip: [NSImage]
    let isMain: Bool
    let durationLabel: String?
    let onAddToTimeline: () -> Void
    let onAttachToChat: () -> Void
    let onSetAsMain: () -> Void
    let onRemove: () -> Void

    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let w = max(60, geo.size.width)
                let tileCount = max(5, Int((w / 50).rounded(.up)))
                let tileW = w / CGFloat(tileCount)

                ZStack {
                    Color(red: 0.14, green: 0.15, blue: 0.16)

                    if !filmstrip.isEmpty {
                        let frames: [NSImage] = (0..<tileCount).map { idx in
                            filmstrip[min(filmstrip.count - 1, (idx * filmstrip.count) / tileCount)]
                        }
                        HStack(spacing: 0) {
                            ForEach(Array(frames.enumerated()), id: \.offset) { _, frame in
                                Image(nsImage: frame)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: tileW, height: 48)
                                    .clipped()
                            }
                        }
                    } else if let thumbnail {
                        HStack(spacing: 0) {
                            ForEach(0..<tileCount, id: \.self) { _ in
                                Image(nsImage: thumbnail)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: tileW, height: 48)
                                    .clipped()
                            }
                        }
                    } else if asset.kind == .audio {
                        ZStack {
                            LinearGradient(
                                colors: [Color(red: 0.08, green: 0.25, blue: 0.18), Color(red: 0.05, green: 0.15, blue: 0.11)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            HStack(spacing: 4) {
                                ForEach(0..<28, id: \.self) { i in
                                    let barH = CGFloat(8 + ((i * 17) % 24))
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(CallcutTheme.accentSuccess.opacity(0.7))
                                        .frame(width: 3, height: barH)
                                }
                            }
                        }
                    } else {
                        HStack(spacing: 1) {
                            ForEach(0..<tileCount, id: \.self) { _ in
                                ZStack {
                                    Color(red: 0.16, green: 0.17, blue: 0.18)
                                    Image(systemName: asset.kind == .video ? "film" : "photo")
                                        .font(.system(size: 14))
                                        .foregroundStyle(.white.opacity(0.28))
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                }
            }
            .frame(height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if let durationLabel {
                    Text(durationLabel)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.9), radius: 3, y: 1)
                        .padding(.top, 4)
                        .padding(.trailing, 6)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if hovering {
                    Button(action: onAddToTimeline) {
                        ZStack {
                            Circle()
                                .fill(EditorPalette.primary)
                                .frame(width: 20, height: 20)
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(.black.opacity(0.88))
                        }
                        .shadow(color: .black.opacity(0.45), radius: 3, y: 1)
                    }
                    .buttonStyle(.plain)
                    .padding(5)
                    .help("Add to timeline")
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(hovering ? EditorPalette.primary.opacity(0.85) : Color.white.opacity(0.06), lineWidth: hovering ? 1.5 : 1)
            )

            Text(asset.fileName)
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(.white.opacity(0.58))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .contentShape(Rectangle())
        .draggable(asset.id.uuidString) {
            HStack(spacing: 6) {
                Image(systemName: asset.kind == .audio ? "waveform" : (asset.kind == .image ? "photo" : "film"))
                    .foregroundStyle(EditorPalette.primaryBright)
                Text(asset.fileName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(EditorPalette.panelElevated)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(EditorPalette.primary, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { onAddToTimeline() }
        .contextMenu {
            Button("Add to Timeline") { onAddToTimeline() }
            Button("Attach to Director Chat") { onAttachToChat() }
            if asset.kind == .video && !isMain {
                Button("Set as Main Transcript Video") { onSetAsMain() }
            }
            if !isMain {
                Divider()
                Button("Remove", role: .destructive) { onRemove() }
            }
        }
    }
}

// MARK: - Native AVPlayerView Bridge

struct MacVideoPlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}
