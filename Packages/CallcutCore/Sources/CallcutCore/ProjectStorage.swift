import Foundation

// MARK: - .callcut Bundle Persistence

public enum ProjectStorageError: Error, LocalizedError, Sendable {
    case invalidBundle(String)
    case unsupportedSchemaVersion(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidBundle(let detail):
            return "Invalid .callcut bundle: \(detail)"
        case .unsupportedSchemaVersion(let version):
            return "Unsupported Callcut project schema version \(version)."
        }
    }
}

/// Reads and writes portable `.callcut` directory bundles shared between macOS and iOS.
public enum ProjectStorage {
    private struct ProjectManifest: Codable {
        let id: UUID
        let schemaVersion: Int
        let name: String
        let createdAt: Date
        let updatedAt: Date
        let deletedWordIds: [String]
        let zooms: [ZoomEffect]
        let callouts: [CalloutOverlay]
        let stylePreset: StylePreset
        let aspectRatio: AspectRatio
        let cleanupTightness: CleanupTightness
        let captionsEnabled: Bool
    }

    public static func save(_ project: CallcutProject, to bundleURL: URL) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: bundleURL.path) {
            try fm.createDirectory(at: bundleURL, withIntermediateDirectories: true)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let manifest = ProjectManifest(
            id: project.id,
            schemaVersion: project.schemaVersion,
            name: project.name,
            createdAt: project.createdAt,
            updatedAt: project.updatedAt,
            deletedWordIds: project.deletedWordIds.sorted(),
            zooms: project.zooms,
            callouts: project.callouts,
            stylePreset: project.stylePreset,
            aspectRatio: project.aspectRatio,
            cleanupTightness: project.cleanupTightness,
            captionsEnabled: project.captionsEnabled
        )

        try encoder.encode(manifest).write(
            to: bundleURL.appendingPathComponent("project.json"),
            options: .atomic
        )
        try encoder.encode(project.words).write(
            to: bundleURL.appendingPathComponent("transcript.json"),
            options: .atomic
        )
        try encoder.encode(project.media).write(
            to: bundleURL.appendingPathComponent("media_refs.json"),
            options: .atomic
        )
    }

    public static func load(from bundleURL: URL) throws -> CallcutProject {
        let projectFile = bundleURL.appendingPathComponent("project.json")
        let transcriptFile = bundleURL.appendingPathComponent("transcript.json")
        let mediaFile = bundleURL.appendingPathComponent("media_refs.json")

        let fm = FileManager.default
        guard fm.fileExists(atPath: projectFile.path),
              fm.fileExists(atPath: transcriptFile.path),
              fm.fileExists(atPath: mediaFile.path) else {
            throw ProjectStorageError.invalidBundle("Missing required project.json, transcript.json, or media_refs.json.")
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let manifest = try decoder.decode(ProjectManifest.self, from: Data(contentsOf: projectFile))
        guard manifest.schemaVersion <= CallcutProject.currentSchemaVersion else {
            throw ProjectStorageError.unsupportedSchemaVersion(manifest.schemaVersion)
        }

        let words = try decoder.decode([TranscriptWord].self, from: Data(contentsOf: transcriptFile))
        let media = try decoder.decode(MediaReference.self, from: Data(contentsOf: mediaFile))

        return CallcutProject(
            id: manifest.id,
            schemaVersion: manifest.schemaVersion,
            name: manifest.name,
            createdAt: manifest.createdAt,
            updatedAt: manifest.updatedAt,
            media: media,
            words: words,
            deletedWordIds: Set(manifest.deletedWordIds),
            zooms: manifest.zooms,
            callouts: manifest.callouts,
            stylePreset: manifest.stylePreset,
            aspectRatio: manifest.aspectRatio,
            cleanupTightness: manifest.cleanupTightness,
            captionsEnabled: manifest.captionsEnabled
        )
    }
}
