import Foundation
import CallcutCore

// MARK: - Provider-Agnostic Configuration

public enum AIProviderKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case localOffline
    case gemini
    case openAICompatible
    case anthropic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .localOffline: return "Local Offline (No API Key)"
        case .gemini: return "Google Gemini"
        case .openAICompatible: return "OpenAI / Compatible Proxy"
        case .anthropic: return "Anthropic Claude"
        }
    }

    public var defaultFastModel: String {
        switch self {
        case .localOffline: return "heuristic-v1"
        case .gemini: return "gemini-2.5-flash"
        case .openAICompatible: return "gpt-4o-mini"
        case .anthropic: return "claude-3-5-haiku-latest"
        }
    }

    public var defaultDeepModel: String {
        switch self {
        case .localOffline: return "heuristic-v1"
        case .gemini: return "gemini-2.5-pro"
        case .openAICompatible: return "gpt-4o"
        case .anthropic: return "claude-sonnet-4-20250514"
        }
    }
}

public struct AIDirectorConfiguration: Codable, Sendable, Equatable {
    public var provider: AIProviderKind
    public var apiKey: String
    public var baseURLString: String?
    public var fastModel: String
    public var deepModel: String

    public init(
        provider: AIProviderKind = .localOffline,
        apiKey: String = "",
        baseURLString: String? = nil,
        fastModel: String? = nil,
        deepModel: String? = nil
    ) {
        self.provider = provider
        self.apiKey = apiKey
        self.baseURLString = baseURLString
        self.fastModel = fastModel ?? provider.defaultFastModel
        self.deepModel = deepModel ?? provider.defaultDeepModel
    }
}

// MARK: - Director Request & Provider Protocol

public enum DirectorRequestMode: Sendable, Equatable {
    /// Low-latency voice command anchored to the live playhead (±30s context window).
    case liveVoice(playheadWordId: String?)
    /// General text prompt over the video or current context.
    case textPrompt(anchorWordId: String?)
    /// Deep full-video structural cleanup & pacing pass.
    case fullVideoPolish

    public var usesFastTier: Bool {
        switch self {
        case .liveVoice: return true
        case .textPrompt, .fullVideoPolish: return false
        }
    }
}

public struct DirectorRequest: Sendable {
    public let instruction: String
    public let mode: DirectorRequestMode
    public let project: CallcutProject
    public let compiledTimeline: CompiledTimeline
    /// Optional creator-selected output timeline timeframe (e.g. dragged on the timeline).
    public let selectedOutputRangeMs: TimeRangeMs?
    /// Current playhead position on the output timeline (ms), used when a clip has no transcript.
    public let playheadOutputMs: Int?
    /// Optional serialized summary/content of user-attached files (scripts, notes, B-roll filenames).
    public let attachmentsContext: String?

    public init(
        instruction: String,
        mode: DirectorRequestMode,
        project: CallcutProject,
        compiledTimeline: CompiledTimeline,
        selectedOutputRangeMs: TimeRangeMs? = nil,
        playheadOutputMs: Int? = nil,
        attachmentsContext: String? = nil
    ) {
        self.instruction = instruction
        self.mode = mode
        self.project = project
        self.compiledTimeline = compiledTimeline
        self.selectedOutputRangeMs = selectedOutputRangeMs
        self.playheadOutputMs = playheadOutputMs
        self.attachmentsContext = attachmentsContext
    }
}

public enum AIDirectorError: Error, LocalizedError, Sendable {
    case missingAPIKey(AIProviderKind)
    case invalidEndpoint(String)
    case httpError(Int, String)
    case malformedPatchJSON(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey(let kind):
            return "Missing API key for \(kind.displayName). Add a key in AI Director Settings or use Local Offline mode."
        case .invalidEndpoint(let url):
            return "Invalid AI provider endpoint URL: \(url)"
        case .httpError(let code, let body):
            return "AI provider returned HTTP \(code): \(body.prefix(240))"
        case .malformedPatchJSON(let detail):
            return "Could not decode TimelinePatch from AI response: \(detail)"
        }
    }
}

/// Provider-agnostic contract for turning creator voice/text instructions into deterministic `TimelinePatch` edits.
public protocol AIDirectorProvider: Sendable {
    var providerKind: AIProviderKind { get }
    func generatePatch(for request: DirectorRequest) async throws -> TimelinePatch
}
