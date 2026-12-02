import SwiftUI
import AppKit
@preconcurrency import AVFoundation
import CallcutCore

/// Square rounded media preview tile used inside both the Home and Studio Chat prompt boxes:
/// - Images render full-bleed with rounded corners.
/// - Videos render an extracted frame + bottom-left format pill (e.g. `MOV`, `MP4`).
/// - Audio / docs render a clean dark tile with icon, short name, and format pill.
/// - Hovering reveals a subtle circular `×` remove button in the top-right corner.
struct AttachmentThumbnailTile: View {
    let url: URL
    var size: CGFloat = 86
    var onRemove: (() -> Void)? = nil

    @State private var thumbnail: NSImage?
    @State private var isHovering: Bool = false

    init(url: URL, size: CGFloat = 86, onRemove: (() -> Void)? = nil) {
        self.url = url
        self.size = size
        self.onRemove = onRemove
        if MediaAssetKind.infer(fromPath: url.path) == .image,
           FileManager.default.fileExists(atPath: url.path),
           let img = NSImage(contentsOf: url) {
            _thumbnail = State(initialValue: img)
        } else {
            _thumbnail = State(initialValue: nil)
        }
    }

    private var kind: MediaAssetKind {
        MediaAssetKind.infer(fromPath: url.path)
    }

    private var extBadge: String? {
        let ext = url.pathExtension.uppercased()
        guard !ext.isEmpty else { return nil }
        switch kind {
        case .video, .audio, .document:
            return ext
        case .image:
            return nil
        }
    }

    var body: some View {
        let radius: CGFloat = size >= 80 ? 12 : 9

        ZStack {
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipped()
            } else {
                fallbackSurface
            }

            // Bottom-left extension badge (e.g. "MOV", "MP4", "MP3")
            if let extBadge {
                VStack {
                    Spacer()
                    HStack {
                        Text(extBadge)
                            .font(.system(size: size >= 80 ? 9.5 : 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.95))
                            .padding(.horizontal, size >= 80 ? 6 : 5)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.68))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        Spacer()
                    }
                }
                .padding(size >= 80 ? 6 : 4)
            }

            // Top-right hover remove button
            if isHovering, let onRemove {
                VStack {
                    HStack {
                        Spacer()
                        Button(action: onRemove) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 18, height: 18)
                                .background(Color.black.opacity(0.75))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Remove \(url.lastPathComponent)")
                    }
                    Spacer()
                }
                .padding(5)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.white.opacity(isHovering ? 0.28 : 0.08), lineWidth: 1)
        )
        .onHover { isHovering = $0 }
        .help(url.lastPathComponent)
        .task(id: url) {
            await loadThumbnail()
        }
    }

    private var fallbackSurface: some View {
        ZStack {
            Color(red: 0.11, green: 0.11, blue: 0.12)
            VStack(spacing: 4) {
                Image(systemName: fallbackIcon)
                    .font(.system(size: size >= 80 ? 20 : 15, weight: .medium))
                    .foregroundStyle(Color(red: 0.765, green: 0.918, blue: 0.392).opacity(0.85))
                if kind == .audio || kind == .document {
                    Text(url.deletingPathExtension().lastPathComponent)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                }
            }
        }
        .frame(width: size, height: size)
    }

    private var fallbackIcon: String {
        switch kind {
        case .image: return "photo"
        case .video: return "film"
        case .audio: return "waveform"
        case .document: return "doc.text"
        }
    }

    @MainActor
    private func loadThumbnail() async {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        switch kind {
        case .image:
            if let img = NSImage(contentsOf: url) {
                thumbnail = img
            }
        case .video:
            if let img = await Self.extractVideoFrame(from: url) {
                thumbnail = img
            }
        case .audio, .document:
            thumbnail = nil
        }
    }

    nonisolated private static func extractVideoFrame(from url: URL) async -> NSImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 240, height: 240)
        generator.requestedTimeToleranceBefore = CMTime(value: 200, timescale: 1000)
        generator.requestedTimeToleranceAfter = CMTime(value: 200, timescale: 1000)
        let time = CMTime(value: 200, timescale: 1000)
        if let cg = try? await generator.image(at: time).image {
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
        if let cg = try? await generator.image(at: .zero).image {
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
        return nil
    }
}
