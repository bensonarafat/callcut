import SwiftUI
import CallcutCore

// MARK: - Shared Cinema Studio Theme (macOS + iOS)

public enum CallcutTheme {
    public static let canvasBackground = Color(red: 0.048, green: 0.055, blue: 0.064)
    public static let panelBackground = Color(red: 0.086, green: 0.092, blue: 0.102)
    public static let surfaceElevated = Color(red: 0.132, green: 0.140, blue: 0.155)
    public static let borderSubtle = Color.white.opacity(0.08)

    public static let accentPrimary = Color(red: 0.682, green: 0.859, blue: 0.286) // #AEDB49
    public static let accentVoice = Color(red: 0.98, green: 0.36, blue: 0.44)
    public static let accentZoom = Color(red: 0.64, green: 0.50, blue: 1.0)
    public static let accentCallout = Color(red: 0.99, green: 0.78, blue: 0.28)
    public static let accentSuccess = Color(red: 0.24, green: 0.82, blue: 0.56)

    public static let textPrimary = Color.white.opacity(0.94)
    public static let textSecondary = Color.white.opacity(0.62)
    public static let textMuted = Color.white.opacity(0.36)

    public static func formatTime(ms: Int) -> String {
        let clamped = max(0, ms)
        let totalSeconds = clamped / 1000
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        let tenths = (clamped % 1000) / 100
        return String(format: "%d:%02d.%d", minutes, seconds, tenths)
    }
}

// MARK: - Wrapping Flow Layout (Cross-Platform SwiftUI)

public struct WordFlowLayout: Layout {
    public var spacing: CGFloat
    public var lineSpacing: CGFloat

    public init(spacing: CGFloat = 5, lineSpacing: CGFloat = 7) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 420
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Interactive Word-Level Transcript View

public struct TranscriptEditorView: View {
    public let project: CallcutProject
    public let activeWordId: String?
    public let onSeekWord: (TranscriptWord) -> Void
    public let onToggleWordCut: (TranscriptWord) -> Void

    public init(
        project: CallcutProject,
        activeWordId: String?,
        onSeekWord: @escaping (TranscriptWord) -> Void,
        onToggleWordCut: @escaping (TranscriptWord) -> Void
    ) {
        self.project = project
        self.activeWordId = activeWordId
        self.onSeekWord = onSeekWord
        self.onToggleWordCut = onToggleWordCut
    }

    public var body: some View {
        let zoomWordIds = Set(project.zooms.map(\.startWordId))
        let calloutWordIds = Set(project.callouts.map(\.atWordId))

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WordFlowLayout(spacing: 5, lineSpacing: 8) {
                    ForEach(project.words) { word in
                        let isCut = project.deletedWordIds.contains(word.id)
                        let isActive = activeWordId == word.id
                        let hasZoom = zoomWordIds.contains(word.id)
                        let hasCallout = calloutWordIds.contains(word.id)

                        WordChipView(
                            word: word,
                            isCut: isCut,
                            isActive: isActive,
                            hasZoom: hasZoom,
                            hasCallout: hasCallout,
                            onTap: { onSeekWord(word) },
                            onToggleCut: { onToggleWordCut(word) }
                        )
                    }
                }
            }
            .padding(16)
        }
        .background(CallcutTheme.panelBackground)
    }
}

private struct WordChipView: View {
    let word: TranscriptWord
    let isCut: Bool
    let isActive: Bool
    let hasZoom: Bool
    let hasCallout: Bool
    let onTap: () -> Void
    let onToggleCut: () -> Void

    var body: some View {
        HStack(spacing: 3) {
            if hasZoom && !isCut {
                Circle()
                    .fill(CallcutTheme.accentZoom)
                    .frame(width: 5, height: 5)
            }
            if hasCallout && !isCut {
                Circle()
                    .fill(CallcutTheme.accentCallout)
                    .frame(width: 5, height: 5)
            }
            Text(word.text)
                .font(.system(size: 14.5, weight: isActive ? .semibold : .regular))
                .strikethrough(isCut, color: CallcutTheme.accentVoice.opacity(0.85))
                .foregroundStyle(foregroundColor)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(borderColor, lineWidth: isActive ? 1.2 : 0.7)
        )
        .onTapGesture(count: 2) {
            onToggleCut()
        }
        .onTapGesture(count: 1) {
            onTap()
        }
        .contextMenu {
            Button(isCut ? "Restore Word" : "Cut Word") {
                onToggleCut()
            }
            Button("Jump Playhead Here") {
                onTap()
            }
        }
        .help("Click to seek • Double-click to \(isCut ? "restore" : "cut") (\(word.id))")
    }

    private var foregroundColor: Color {
        if isCut { return CallcutTheme.textMuted }
        if isActive { return .white }
        if word.isBadTake { return Color.orange.opacity(0.92) }
        if word.isFiller { return Color.yellow.opacity(0.85) }
        return CallcutTheme.textPrimary
    }

    private var backgroundColor: Color {
        if isActive { return CallcutTheme.accentPrimary.opacity(0.32) }
        if isCut { return Color.white.opacity(0.03) }
        if word.isBadTake { return Color.orange.opacity(0.11) }
        if word.isFiller { return Color.yellow.opacity(0.09) }
        return Color.white.opacity(0.04)
    }

    private var borderColor: Color {
        if isActive { return CallcutTheme.accentPrimary }
        if word.isBadTake && !isCut { return Color.orange.opacity(0.28) }
        return Color.clear
    }
}

// MARK: - Minimal Single-Lane Timeline Strip

public struct MinimalTimelineStripView: View {
    public let compiled: CompiledTimeline
    public let currentTimeMs: Int
    public let onSeek: (Int) -> Void

    public init(compiled: CompiledTimeline, currentTimeMs: Int, onSeek: @escaping (Int) -> Void) {
        self.compiled = compiled
        self.currentTimeMs = currentTimeMs
        self.onSeek = onSeek
    }

    public var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(CallcutTheme.formatTime(ms: currentTimeMs))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(CallcutTheme.textPrimary)

                Text("/ \(CallcutTheme.formatTime(ms: compiled.totalOutputDurationMs))")
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(CallcutTheme.textSecondary)

                Spacer()

                if compiled.timeSavedMs > 200 {
                    Label("Saved \(CallcutTheme.formatTime(ms: compiled.timeSavedMs))", systemImage: "scissors")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(CallcutTheme.accentSuccess)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(CallcutTheme.accentSuccess.opacity(0.14))
                        .clipShape(Capsule())
                }

                Text("\(compiled.segments.count) clip\(compiled.segments.count == 1 ? "" : "s") • \(compiled.zooms.count) zoom • \(compiled.callouts.count) callout")
                    .font(.system(size: 11))
                    .foregroundStyle(CallcutTheme.textSecondary)
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let total = max(1, compiled.totalOutputDurationMs)

                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(CallcutTheme.surfaceElevated)

                    // Kept segments strip
                    ForEach(compiled.segments) { seg in
                        let x = CGFloat(seg.outputRangeMs.startMs) / CGFloat(total) * width
                        let w = max(3, CGFloat(seg.outputRangeMs.durationMs) / CGFloat(total) * width - 2)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(CallcutTheme.accentPrimary.opacity(0.24))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .stroke(CallcutTheme.accentPrimary.opacity(0.45), lineWidth: 0.8)
                            )
                            .frame(width: w, height: 28)
                            .offset(x: x + 1)
                    }

                    // Zoom bars
                    ForEach(compiled.zooms) { zoom in
                        let x = CGFloat(zoom.outputRangeMs.startMs) / CGFloat(total) * width
                        let w = max(6, CGFloat(zoom.outputRangeMs.durationMs) / CGFloat(total) * width)
                        Capsule()
                            .fill(CallcutTheme.accentZoom)
                            .frame(width: w, height: 5)
                            .offset(x: x, y: -12)
                    }

                    // Callout pins
                    ForEach(compiled.callouts) { callout in
                        let x = CGFloat(callout.outputRangeMs.startMs) / CGFloat(total) * width
                        Circle()
                            .fill(CallcutTheme.accentCallout)
                            .frame(width: 8, height: 8)
                            .offset(x: max(0, x - 4), y: 12)
                    }

                    // Playhead needle
                    let playX = CGFloat(min(currentTimeMs, total)) / CGFloat(total) * width
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2, height: 38)
                        .shadow(color: .black.opacity(0.6), radius: 2)
                        .offset(x: playX)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let ratio = min(1.0, max(0.0, value.location.x / width))
                            onSeek(Int((ratio * Double(total)).rounded()))
                        }
                )
            }
            .frame(height: 40)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(CallcutTheme.panelBackground)
    }
}

// MARK: - Live Voice Director Orb Button

public struct VoiceDirectorButtonView: View {
    public let isListening: Bool
    public let isThinking: Bool
    public let action: () -> Void

    public init(isListening: Bool, isThinking: Bool, action: @escaping () -> Void) {
        self.isListening = isListening
        self.isThinking = isThinking
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isThinking {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                } else {
                    Image(systemName: isListening ? "waveform.circle.fill" : "mic.fill")
                        .font(.system(size: 14, weight: .semibold))
                }
                Text(labelText)
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                LinearGradient(
                    colors: isListening
                        ? [CallcutTheme.accentVoice, Color.orange]
                        : [CallcutTheme.accentPrimary, CallcutTheme.accentZoom],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(Capsule())
            .shadow(color: (isListening ? CallcutTheme.accentVoice : CallcutTheme.accentPrimary).opacity(0.35), radius: isListening ? 10 : 5)
        }
        .buttonStyle(.plain)
        .disabled(isThinking)
    }

    private var labelText: String {
        if isThinking { return "Directing..." }
        if isListening { return "Listening... Click to Apply" }
        return "Voice Director"
    }
}
