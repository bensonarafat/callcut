import SwiftUI
import AppKit
import AVKit
import UniformTypeIdentifiers
import CallcutCore
import CallcutDesignSystem

// MARK: - Editor Palette (CapCut macOS Studio Aesthetic)

private enum EditorPalette {
    static let gutter = Color(red: 0.032, green: 0.036, blue: 0.042)
    static let bar = Color(red: 0.055, green: 0.060, blue: 0.068)
    static let panel = Color(red: 0.086, green: 0.092, blue: 0.102)
    static let panelElevated = Color(red: 0.125, green: 0.133, blue: 0.147)
    static let field = Color(red: 0.060, green: 0.066, blue: 0.075)
    static let border = Color.white.opacity(0.065)
    static let cyan = Color(red: 0.12, green: 0.78, blue: 0.86)
    static let cyanBright = Color(red: 0.22, green: 0.86, blue: 0.92)
    static let clipHeader = Color(red: 0.07, green: 0.44, blue: 0.50)
    static let purple = Color(red: 0.60, green: 0.48, blue: 0.98)
}

private enum LeftToolTab: String, CaseIterable, Identifiable {
    case transcript = "Transcript"
    case media = "Media"
    case text = "Text"
    case zooms = "Zooms"
    case captions = "Captions"

    var id: String { rawValue }

    var icon: String {
        switch self {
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

// MARK: - Studio Editor View

struct StudioContentView: View {
    @Bindable var vm: StudioViewModel
    var onGoHome: () -> Void = {}

    @State private var leftTab: LeftToolTab = .transcript
    @State private var inspectorTab: InspectorTab = .video
    @State private var videoSubTab: VideoSubTab = .basic
    @State private var draftZoomScale: Double = 1.15
    @State private var draftZoomEasing: ZoomEasing = .springSmooth
    @State private var draftCalloutText: String = "$50k MRR"
    @State private var draftCalloutStyle: CalloutStyle = .statBadge
    @State private var timelineZoom: Double = 1.0
    @State private var showFloatingDirector: Bool = true
    @State private var cleanupTightness: CleanupTightness = .snappy

    var body: some View {
        VStack(spacing: 4) {
            topTitleBar

            // Upper 3-column workspace
            HStack(spacing: 4) {
                leftToolPanel
                    .frame(width: 288)

                centerPlayerPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                rightInspectorPanel
                    .frame(width: 296)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Bottom timeline dock
            bottomTimelinePanel
                .frame(height: 256)
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 4)
        .background(EditorPalette.gutter)
        .ignoresSafeArea()
        .sheet(isPresented: $vm.showSettingsSheet) {
            ProviderSettingsView(config: $vm.aiConfig)
        }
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
                    Button("Import / Replace Video...") { openVideoPicker() }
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
                    .background(EditorPalette.cyan)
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
                                .font(.system(size: 9.5, weight: selected ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? EditorPalette.cyanBright : .white.opacity(0.62))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selected ? EditorPalette.cyan.opacity(0.08) : .clear)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(selected ? EditorPalette.cyan : .clear)
                                .frame(height: 2)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(EditorPalette.panel)

            Rectangle().fill(EditorPalette.border).frame(height: 1)

            // Active drawer content
            Group {
                switch leftTab {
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
                .stroke(EditorPalette.border, lineWidth: 1)
        )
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
                    .background(EditorPalette.cyan)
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
                    Text("Import a clip or open the Founder Demo to edit by transcript.")
                        .font(.system(size: 11))
                        .foregroundStyle(CallcutTheme.textMuted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                    Button("Load Demo") {
                        Task { await vm.loadInteractiveDemo() }
                    }
                    .buttonStyle(.bordered)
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

    private var mediaDrawer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    openVideoPicker()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.rectangle.on.folder")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Import Video")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(.black.opacity(0.88))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(EditorPalette.cyan)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)

                if !vm.project.media.fileName.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("SOURCE CLIP")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(CallcutTheme.textMuted)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(vm.project.media.fileName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("\(vm.project.media.width)×\(vm.project.media.height) · \(Int(vm.project.media.fps.rounded())) fps · \(formatClock(vm.project.media.durationMs))")
                                .font(.system(size: 10.5))
                                .foregroundStyle(CallcutTheme.textSecondary)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EditorPalette.panelElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("MAGIC CLEANUP TIGHTNESS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CallcutTheme.textMuted)
                    Picker("Tightness", selection: $cleanupTightness) {
                        ForEach(CleanupTightness.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    Button {
                        vm.runMagicCleanup(tightness: cleanupTightness)
                    } label: {
                        Label("Run Magic Cleanup", systemImage: "wand.and.stars")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(12)
        }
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
                    .tint(EditorPalette.cyan)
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

                if !vm.project.callouts.isEmpty {
                    Text("ACTIVE CALLOUTS (\(vm.project.callouts.count))")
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

                if !vm.project.zooms.isEmpty {
                    Text("ACTIVE ZOOMS (\(vm.project.zooms.count))")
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
                    .foregroundStyle(EditorPalette.cyanBright)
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
                .tint(EditorPalette.cyan)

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
                                        .foregroundStyle(EditorPalette.cyan)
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
                                .stroke(active ? EditorPalette.cyan : EditorPalette.border, lineWidth: active ? 1.5 : 1)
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
                        .foregroundStyle(vm.errorMessage != nil ? CallcutTheme.accentVoice : EditorPalette.cyanBright)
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
                        .foregroundStyle(EditorPalette.cyanBright)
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
                            .foregroundStyle(vm.project.captionsEnabled ? EditorPalette.cyanBright : .white.opacity(0.55))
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
                if vm.project.captionsEnabled {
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
                            .foregroundStyle(selected ? EditorPalette.cyanBright : .white.opacity(0.65))
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .overlay(alignment: .bottom) {
                                Rectangle()
                                    .fill(selected ? EditorPalette.cyan : .clear)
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
                        .tint(EditorPalette.cyan)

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
                                    .background(selected ? EditorPalette.cyan : EditorPalette.field)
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
                                    .foregroundStyle(EditorPalette.cyan)
                            }
                        }
                        .padding(9)
                        .background(EditorPalette.panelElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(active ? EditorPalette.cyan : EditorPalette.border, lineWidth: active ? 1.5 : 1)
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
                                    .foregroundStyle(EditorPalette.cyan)
                            }
                        }
                        .padding(9)
                        .background(EditorPalette.panelElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(active ? EditorPalette.cyan : EditorPalette.border, lineWidth: active ? 1.5 : 1)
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
                .background(EditorPalette.cyan)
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
                    .foregroundStyle(isOn ? EditorPalette.cyan : .white.opacity(0.35))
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
                    .foregroundStyle(accentPurple ? EditorPalette.purple : EditorPalette.cyan)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("Run (\(detail))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(EditorPalette.cyanBright)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(EditorPalette.cyan.opacity(0.12))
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
                .foregroundStyle(EditorPalette.cyan.opacity(0.8))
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
                .tint(EditorPalette.cyan)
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
                            .background(active ? EditorPalette.cyan : EditorPalette.panelElevated)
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
                                .foregroundStyle(EditorPalette.cyan)
                        }
                    }
                    .padding(9)
                    .background(EditorPalette.panelElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(active ? EditorPalette.cyan : EditorPalette.border, lineWidth: active ? 1.5 : 1)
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
                .foregroundStyle(EditorPalette.cyanBright)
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
                            .foregroundStyle(EditorPalette.cyan)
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

                // Floating inline AI Director prompt card (matches CapCut's bottom floating prompt card)
                if showFloatingDirector {
                    floatingDirectorCard
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.leading, 180)
                        .padding(.bottom, 12)
                }

                // Bottom-right floating [Voice | Callcut Director] pill (matches EditPilot pill)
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
                .stroke(EditorPalette.border, lineWidth: 1)
        )
    }

    private var timelineToolbar: some View {
        HStack(spacing: 10) {
            timelineIconButton("plus", help: "Import video") { openVideoPicker() }

            Rectangle().fill(EditorPalette.border).frame(width: 1, height: 16)

            timelineIconButton("arrow.uturn.backward", help: "Undo (⌘Z)", disabled: !vm.history.canUndo) { vm.undo() }
            timelineIconButton("arrow.uturn.forward", help: "Redo (⇧⌘Z)", disabled: !vm.history.canRedo) { vm.redo() }

            Rectangle().fill(EditorPalette.border).frame(width: 1, height: 16)

            timelineIconButton("scissors", help: "Cut word at playhead") { vm.cutWordAtPlayhead() }
            timelineIconButton("wand.and.stars", help: "Magic Cleanup", accent: EditorPalette.cyanBright) {
                vm.runMagicCleanup(tightness: cleanupTightness)
            }
            timelineIconButton("plus.magnifyingglass", help: "Add zoom at playhead") {
                vm.addZoomAtPlayhead(scale: draftZoomScale, easing: draftZoomEasing)
            }
            timelineIconButton("text.bubble", help: "Add callout at playhead") {
                vm.addCalloutAtPlayhead(text: draftCalloutText, style: draftCalloutStyle)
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
        GeometryReader { geo in
            let gutterWidth: CGFloat = 82
            let viewportWidth = max(400, geo.size.width - gutterWidth)
            let totalDurationMs = max(1000, vm.compiledTimeline.totalOutputDurationMs)
            let totalSeconds = max(10.0, Double(totalDurationMs) / 1000.0)
            let pixelsPerSecond = CGFloat(38.0 * timelineZoom)
            let clipWidth = max(220, CGFloat(Double(totalDurationMs) / 1000.0) * pixelsPerSecond)
            let rulerWidth = max(viewportWidth, clipWidth + 260)
            let playheadFraction = CGFloat(vm.currentTimeMs) / CGFloat(totalDurationMs)
            let playheadX = min(clipWidth, max(0, playheadFraction * clipWidth))

            HStack(spacing: 0) {
                // Left track controls gutter (matching CapCut's left track badges)
                VStack(spacing: 0) {
                    Color.clear.frame(height: 22)
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "eye")
                            .font(.system(size: 9.5))
                        Image(systemName: "speaker.wave.2")
                            .font(.system(size: 9.5))
                        Text("Main")
                            .font(.system(size: 9, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(EditorPalette.panelElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(height: 54)
                    Spacer(minLength: 74)
                }
                .frame(width: gutterWidth)
                .background(EditorPalette.bar.opacity(0.65))

                // Scrollable ruler + tracks + continuous playhead
                ScrollView(.horizontal) {
                    ZStack(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 0) {
                            // Time ruler
                            TimelineRulerView(totalSeconds: max(totalSeconds + 15, Double(rulerWidth / pixelsPerSecond)), pixelsPerSecond: pixelsPerSecond)
                                .frame(width: rulerWidth, height: 22)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { value in
                                            let fraction = max(0, min(1, value.location.x / max(1, clipWidth)))
                                            vm.seek(toMs: Int((Double(totalDurationMs) * fraction).rounded()))
                                        }
                                )

                            // Overlay indicators lane (zooms & callouts)
                            timelineOverlayLane(
                                rulerWidth: rulerWidth,
                                clipWidth: clipWidth,
                                totalDurationMs: totalDurationMs
                            )
                            .padding(.top, 12)

                            // Main teal-bordered filmstrip video clip
                            filmstripClipTrack(clipWidth: clipWidth, totalDurationMs: totalDurationMs)
                                .padding(.top, 4)
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { value in
                                            let fraction = max(0, min(1, value.location.x / max(1, clipWidth)))
                                            vm.seek(toMs: Int((Double(totalDurationMs) * fraction).rounded()))
                                        }
                                )

                            Spacer(minLength: 74)
                        }
                        .padding(.leading, 18)

                        // White vertical playhead line + cap handle
                        VStack(spacing: 0) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.white)
                                .frame(width: 9, height: 11)
                            Rectangle()
                                .fill(Color.white)
                                .frame(width: 1.5)
                        }
                        .frame(maxHeight: .infinity)
                        .offset(x: 18 + playheadX - 4.5)
                        .allowsHitTesting(false)
                    }
                    .frame(width: rulerWidth + 36, height: geo.size.height, alignment: .topLeading)
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func timelineOverlayLane(rulerWidth: CGFloat, clipWidth: CGFloat, totalDurationMs: Int) -> some View {
        let total = CGFloat(max(1, totalDurationMs))
        return ZStack(alignment: .leading) {
            Color.clear.frame(width: rulerWidth, height: 24)

            ForEach(vm.compiledTimeline.zooms) { zoom in
                let x = CGFloat(zoom.outputRangeMs.startMs) / total * clipWidth
                let w = max(28, CGFloat(zoom.outputRangeMs.durationMs) / total * clipWidth)
                Text("\(Int((zoom.scale * 100).rounded()))%")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: w, height: 15)
                    .background(EditorPalette.purple.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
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
            }
            .padding(.horizontal, 6)
            .frame(height: 16)
            .background(EditorPalette.clipHeader)

            // Filmstrip frame tiles + cut splice ticks
            ZStack(alignment: .leading) {
                if !vm.filmstripThumbnails.isEmpty {
                    HStack(spacing: 0) {
                        let count = max(1, Int((clipWidth / 52).rounded(.up)))
                        ForEach(0..<count, id: \.self) { idx in
                            let thumb = vm.filmstripThumbnails[idx % vm.filmstripThumbnails.count]
                            Image(nsImage: thumb)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: clipWidth / CGFloat(count), height: 38)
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
                        .fill(EditorPalette.cyanBright.opacity(0.85))
                        .frame(width: 1.5, height: 38)
                        .offset(x: x)
                }
            }
            .frame(height: 38)
        }
        .frame(width: clipWidth, height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(EditorPalette.cyan, lineWidth: 1.5)
        )
    }

    // MARK: Floating Inline AI Director Card (CapCut bottom prompt bar)

    private var floatingDirectorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(EditorPalette.clipHeader)
                    .frame(width: 18, height: 18)
                    .overlay(
                        Image(systemName: "film")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                    )

                Text("00:00 - \(formatClock(vm.compiledTimeline.totalOutputDurationMs))")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(CallcutTheme.textSecondary)

                Rectangle()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 1, height: 12)

                if vm.isListeningVoice {
                    Text(vm.liveVoiceTranscript.isEmpty ? "Listening — speak your edit..." : "\"\(vm.liveVoiceTranscript)\"")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(CallcutTheme.accentVoice)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField("Describe your edit...", text: $vm.promptText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .onSubmit {
                            Task { await vm.submitTextPrompt() }
                        }
                }

                Button {
                    showFloatingDirector = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Menu {
                    Button("Zoom 118% here") { Task { await vm.submitTextPrompt("Zoom 118% here") } }
                    Button("Pop up '$50k MRR'") { Task { await vm.submitTextPrompt("Pop up '$50k MRR'") } }
                    Button("Cut that last sentence") { Task { await vm.submitTextPrompt("Cut that last sentence") } }
                    Button("Switch to 9:16") { Task { await vm.submitTextPrompt("Switch to 9:16") } }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 22, height: 22)
                        .background(EditorPalette.field)
                        .clipShape(Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()

                Button {
                    vm.showSettingsSheet = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(EditorPalette.cyanBright)
                        Text(vm.aiConfig.provider == .localOffline ? "Local Director" : vm.aiConfig.provider.displayName)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.88))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(EditorPalette.field)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    Task { await vm.toggleVoiceDirector() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: vm.isListeningVoice ? "stop.fill" : "mic.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text(vm.isListeningVoice ? "Stop" : "Voice")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(vm.isListeningVoice ? .white : .white.opacity(0.82))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(vm.isListeningVoice ? CallcutTheme.accentVoice : EditorPalette.field)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    Task { await vm.submitTextPrompt() }
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black.opacity(0.88))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(EditorPalette.cyan))
                }
                .buttonStyle(.plain)
                .disabled(vm.promptText.trimmingCharacters(in: .whitespaces).isEmpty || vm.isDirecting)
                .opacity(vm.promptText.trimmingCharacters(in: .whitespaces).isEmpty ? 0.45 : 1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 368)
        .background(EditorPalette.panelElevated.opacity(0.96))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.11), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
    }

    // Bottom-right floating pill (CapCut "EditPilot" pill)
    private var floatingDirectorPill: some View {
        HStack(spacing: 0) {
            Button {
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
                withAnimation(.easeOut(duration: 0.16)) {
                    showFloatingDirector.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(EditorPalette.cyanBright)
                    Text("Callcut Director")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
            }
            .buttonStyle(.plain)
            .help("Toggle AI Director bar")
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
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            Task { await vm.importVideo(from: url) }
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
                .fill(isOn ? EditorPalette.cyan : EditorPalette.field)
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
