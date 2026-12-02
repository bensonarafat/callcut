import Foundation
import AppKit
@preconcurrency import AVFoundation
import CallcutCore

/// Lightweight summary of a saved `.callcut` bundle, shown on the Home screen.
struct LibraryProject: Identifiable, Equatable, Sendable {
    let id: UUID
    let bundleURL: URL
    var name: String
    var updatedAt: Date
    var durationMs: Int
    var mediaPath: String
    var mediaBytes: Int64
    var aspectRatio: AspectRatio
    var keptWords: Int
    var totalWords: Int
    var mediaMissing: Bool

    var formattedSize: String {
        guard mediaBytes > 0 else { return "—" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: mediaBytes)
    }

    var formattedDuration: String {
        let totalSeconds = max(0, durationMs / 1000)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

/// Local project library stored in `~/Library/Application Support/Callcut/Projects`.
@Observable
@MainActor
final class ProjectLibrary {
    private(set) var projects: [LibraryProject] = []
    private(set) var thumbnails: [UUID: NSImage] = [:]
    let rootURL: URL

    init(rootURL: URL? = nil) {
        let fm = FileManager.default
        if let rootURL {
            self.rootURL = rootURL
        } else {
            let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fm.temporaryDirectory
            self.rootURL = base.appendingPathComponent("Callcut/Projects", isDirectory: true)
        }
        try? fm.createDirectory(at: self.rootURL, withIntermediateDirectories: true)
        reload()
    }

    func reload() {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []

        var loaded: [LibraryProject] = []
        for url in urls where url.pathExtension == "callcut" {
            guard let project = try? ProjectStorage.load(from: url) else { continue }
            let path = project.media.localPath
            let attributes = path.isEmpty ? nil : try? fm.attributesOfItem(atPath: path)
            let bytes = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
            loaded.append(LibraryProject(
                id: project.id,
                bundleURL: url,
                name: project.name,
                updatedAt: project.updatedAt,
                durationMs: project.media.durationMs,
                mediaPath: path,
                mediaBytes: bytes,
                aspectRatio: project.aspectRatio,
                keptWords: project.keptWordCount,
                totalWords: project.words.count,
                mediaMissing: path.isEmpty || !fm.fileExists(atPath: path)
            ))
        }

        projects = loaded.sorted { $0.updatedAt > $1.updatedAt }
        for entry in projects where thumbnails[entry.id] == nil {
            loadThumbnail(for: entry)
        }
    }

    /// Returns a unique, not-yet-existing bundle URL for a new project.
    func newBundleURL(for name: String) -> URL {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        var safe = name.components(separatedBy: invalid).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if safe.isEmpty { safe = "Untitled" }

        var candidate = rootURL.appendingPathComponent("\(safe).callcut", isDirectory: true)
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = rootURL.appendingPathComponent("\(safe) (\(counter)).callcut", isDirectory: true)
            counter += 1
        }
        return candidate
    }

    func loadProject(_ entry: LibraryProject) throws -> CallcutProject {
        try ProjectStorage.load(from: entry.bundleURL)
    }

    func moveToTrash(_ entry: LibraryProject) {
        try? FileManager.default.trashItem(at: entry.bundleURL, resultingItemURL: nil)
        thumbnails[entry.id] = nil
        reload()
    }

    func rename(_ entry: LibraryProject, to newName: String) throws {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var project = try ProjectStorage.load(from: entry.bundleURL)
        project.name = trimmed
        try ProjectStorage.save(project, to: entry.bundleURL)
        reload()
    }

    func revealInFinder(_ entry: LibraryProject? = nil) {
        if let entry {
            NSWorkspace.shared.activateFileViewerSelecting([entry.bundleURL])
        } else {
            NSWorkspace.shared.open(rootURL)
        }
    }

    // MARK: - Thumbnails

    private func loadThumbnail(for entry: LibraryProject) {
        let cacheURL = entry.bundleURL.appendingPathComponent("thumbnail.jpg")
        if let cached = NSImage(contentsOf: cacheURL) {
            thumbnails[entry.id] = cached
            return
        }
        guard !entry.mediaMissing else { return }

        let mediaURL = URL(fileURLWithPath: entry.mediaPath)
        let id = entry.id
        let durationMs = entry.durationMs
        Task {
            guard let jpegData = await Self.generateThumbnailJPEG(mediaURL: mediaURL, durationMs: durationMs),
                  let image = NSImage(data: jpegData) else { return }
            try? jpegData.write(to: cacheURL, options: .atomic)
            self.thumbnails[id] = image
        }
    }

    nonisolated private static func generateThumbnailJPEG(mediaURL: URL, durationMs: Int) async -> Data? {
        let asset = AVURLAsset(url: mediaURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        let atMs = min(1000, max(0, durationMs / 3))
        let time = CMTime(value: CMTimeValue(atMs), timescale: 1000)
        guard let cgImage = try? await generator.image(at: time).image else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82])
    }
}
