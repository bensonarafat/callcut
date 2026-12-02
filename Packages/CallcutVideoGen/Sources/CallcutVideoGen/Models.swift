import Foundation
import CallcutCore

// MARK: - Seedance Model Tiers (ElevenLabs Backbone)

public enum SeedanceModelTier: String, Codable, Sendable, CaseIterable, Identifiable {
    case seedance2_0Free
    case seedance2_5Free
    case seedance2_5Pro

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .seedance2_0Free: return "Seedance 2.0 Free"
        case .seedance2_5Free: return "Seedance 2.5 Free"
        case .seedance2_5Pro: return "Seedance 2.5 Pro"
        }
    }

    public var shortLabel: String {
        switch self {
        case .seedance2_0Free: return "2.0 Free"
        case .seedance2_5Free: return "2.5 Free"
        case .seedance2_5Pro: return "2.5 Pro"
        }
    }

    public var tagline: String {
        switch self {
        case .seedance2_0Free:
            return "Fast drafts, quick B-roll, rapid prompt testing"
        case .seedance2_5Free:
            return "High-realism hero shots, Start→End morphs & tighter ref lock"
        case .seedance2_5Pro:
            return "Full 1080p, 5–30s continuous shots & up to 50 multimodal refs"
        }
    }

    /// Default ElevenLabs `/v1/flows/video` model identifier for each tier.
    public var defaultElevenLabsModelId: String {
        switch self {
        case .seedance2_0Free: return "bytedance-seedance-v2-fast"
        case .seedance2_5Free: return "bytedance-seedance-v2.5"
        case .seedance2_5Pro: return "bytedance-seedance-v2.5"
        }
    }

    public var maxDurationSeconds: Int {
        switch self {
        case .seedance2_0Free: return 5
        case .seedance2_5Free: return 5
        case .seedance2_5Pro: return 30
        }
    }

    public var allowedDurations: [Int] {
        switch self {
        case .seedance2_0Free: return [4, 5]
        case .seedance2_5Free: return [5]
        case .seedance2_5Pro: return [5, 10, 15, 20, 30]
        }
    }

    public var allowedResolutions: [VideoGenResolution] {
        switch self {
        case .seedance2_0Free: return [.p480, .p720]
        case .seedance2_5Free: return [.p480]
        case .seedance2_5Pro: return [.p480, .p720, .p1080]
        }
    }

    public var defaultResolution: VideoGenResolution {
        switch self {
        case .seedance2_0Free: return .p480
        case .seedance2_5Free: return .p480
        case .seedance2_5Pro: return .p1080
        }
    }

    /// Maximum total reference slots (including Start/End frames).
    public var maxReferences: Int {
        switch self {
        case .seedance2_0Free: return 3
        case .seedance2_5Free: return 4
        case .seedance2_5Pro: return 50
        }
    }

    public var supportsEndFrame: Bool {
        self != .seedance2_0Free
    }

    public var supportsVoiceLock: Bool {
        self != .seedance2_0Free
    }

    public var isFreeTier: Bool {
        self != .seedance2_5Pro
    }

    /// Base Callcut credit cost for a standard 5-second clip (0 when using BYOK).
    public var baseCreditsPer5Seconds: Int {
        switch self {
        case .seedance2_0Free: return 5
        case .seedance2_5Free: return 10
        case .seedance2_5Pro: return 20
        }
    }

    public func estimatedCredits(
        durationSeconds: Int,
        resolution: VideoGenResolution,
        isBYOK: Bool = false
    ) -> Int {
        if isBYOK { return 0 }
        let clampedDuration = max(1, min(maxDurationSeconds, durationSeconds))
        let durationFactor = max(1.0, Double(clampedDuration) / 5.0)
        let resFactor: Double = {
            switch resolution {
            case .p480: return 1.0
            case .p720: return self == .seedance2_0Free ? 1.2 : 1.5
            case .p1080: return 2.0
            }
        }()
        return max(1, Int((Double(baseCreditsPer5Seconds) * durationFactor * resFactor).rounded()))
    }
}

// MARK: - Resolution & References

public enum VideoGenResolution: String, Codable, Sendable, CaseIterable, Identifiable {
    case p480 = "480p"
    case p720 = "720p"
    case p1080 = "1080p"

    public var id: String { rawValue }

    public func pixelSize(for aspectRatio: AspectRatio) -> (width: Int, height: Int) {
        switch (self, aspectRatio) {
        case (.p480, .landscape16x9): return (854, 480)
        case (.p480, .vertical9x16): return (480, 854)
        case (.p480, .square1x1): return (480, 480)
        case (.p720, .landscape16x9): return (1280, 720)
        case (.p720, .vertical9x16): return (720, 1280)
        case (.p720, .square1x1): return (720, 720)
        case (.p1080, .landscape16x9): return (1920, 1080)
        case (.p1080, .vertical9x16): return (1080, 1920)
        case (.p1080, .square1x1): return (1080, 1080)
        }
    }
}

public enum ReferenceRole: String, Codable, Sendable, CaseIterable, Identifiable {
    case startFrame
    case endFrame
    case subjectCharacter
    case styleGuide
    case motionClip
    case voiceOrAudio

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .startFrame: return "Start Frame"
        case .endFrame: return "End Frame"
        case .subjectCharacter: return "Subject / Product"
        case .styleGuide: return "Style Guide"
        case .motionClip: return "Motion Ref"
        case .voiceOrAudio: return "Voice / Audio"
        }
    }

    public var systemIcon: String {
        switch self {
        case .startFrame: return "photo.badge.arrow.down"
        case .endFrame: return "photo.badge.checkmark"
        case .subjectCharacter: return "cube"
        case .styleGuide: return "paintpalette"
        case .motionClip: return "figure.run"
        case .voiceOrAudio: return "waveform.badge.mic"
        }
    }

    public var defaultTagPrefix: String {
        switch self {
        case .startFrame: return "@frame1"
        case .endFrame: return "@end"
        case .subjectCharacter: return "@product"
        case .styleGuide: return "@style"
        case .motionClip: return "@motion"
        case .voiceOrAudio: return "@voice"
        }
    }
}

public struct GenerationReference: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var tag: String
    public var role: ReferenceRole
    public var fileName: String
    public var localPath: String
    public var remoteURL: URL?

    public var localURL: URL {
        URL(fileURLWithPath: localPath)
    }

    public init(
        id: UUID = UUID(),
        tag: String? = nil,
        role: ReferenceRole,
        localURL: URL,
        remoteURL: URL? = nil
    ) {
        self.id = id
        self.tag = tag ?? role.defaultTagPrefix
        self.role = role
        self.fileName = localURL.lastPathComponent
        self.localPath = localURL.path
        self.remoteURL = remoteURL
    }
}

// MARK: - Shot Spec & Request

public struct ShotGenerationRequest: Codable, Sendable, Equatable {
    public var model: SeedanceModelTier
    public var rawUserInstruction: String
    public var enhancedPrompt: String
    public var references: [GenerationReference]
    public var aspectRatio: AspectRatio
    public var durationSeconds: Int
    public var resolution: VideoGenResolution
    public var generateNativeAudio: Bool
    public var elevenLabsVoiceId: String?
    public var sfxPrompt: String?
    public var cameraMotion: String?
    public var lightingMood: String?

    public init(
        model: SeedanceModelTier = .seedance2_5Free,
        rawUserInstruction: String,
        enhancedPrompt: String = "",
        references: [GenerationReference] = [],
        aspectRatio: AspectRatio = .vertical9x16,
        durationSeconds: Int = 5,
        resolution: VideoGenResolution? = nil,
        generateNativeAudio: Bool = true,
        elevenLabsVoiceId: String? = nil,
        sfxPrompt: String? = nil,
        cameraMotion: String? = nil,
        lightingMood: String? = nil
    ) {
        self.model = model
        self.rawUserInstruction = rawUserInstruction
        self.enhancedPrompt = enhancedPrompt.isEmpty ? rawUserInstruction : enhancedPrompt
        self.references = references
        self.aspectRatio = aspectRatio
        self.durationSeconds = durationSeconds
        self.resolution = resolution ?? model.defaultResolution
        self.generateNativeAudio = generateNativeAudio
        self.elevenLabsVoiceId = elevenLabsVoiceId
        self.sfxPrompt = sfxPrompt
        self.cameraMotion = cameraMotion
        self.lightingMood = lightingMood
    }

    /// Returns a sanitized copy that strictly obeys the selected tier's guardrails
    /// (duration cap, resolution cap, reference cap, End Frame & Voice Lock rules).
    public func clampedToTier() -> (request: ShotGenerationRequest, warnings: [String]) {
        var copy = self
        var warnings: [String] = []

        if copy.durationSeconds > model.maxDurationSeconds {
            warnings.append("\(model.shortLabel) caps shots at \(model.maxDurationSeconds)s (clamped from \(copy.durationSeconds)s).")
            copy.durationSeconds = model.maxDurationSeconds
        }
        if !model.allowedDurations.contains(copy.durationSeconds),
           let nearest = model.allowedDurations.min(by: { abs($0 - copy.durationSeconds) < abs($1 - copy.durationSeconds) }) {
            copy.durationSeconds = nearest
        }

        if !model.allowedResolutions.contains(copy.resolution) {
            warnings.append("\(model.shortLabel) caps resolution at \(model.defaultResolution.rawValue) (upgrade to 2.5 Pro or BYOK for 1080p).")
            copy.resolution = model.defaultResolution
        }

        if !model.supportsEndFrame && copy.references.contains(where: { $0.role == .endFrame }) {
            warnings.append("End Frame morphing requires Seedance 2.5 — End Frame omitted for 2.0 Free.")
            copy.references.removeAll { $0.role == .endFrame }
        }

        if !model.supportsVoiceLock && (copy.elevenLabsVoiceId != nil || copy.references.contains(where: { $0.role == .voiceOrAudio })) {
            warnings.append("ElevenLabs Voice Lock requires Seedance 2.5 — voice reference omitted for 2.0 Free.")
            copy.elevenLabsVoiceId = nil
            copy.references.removeAll { $0.role == .voiceOrAudio }
        }

        if copy.references.count > model.maxReferences {
            warnings.append("\(model.shortLabel) allows up to \(model.maxReferences) references (trimmed extras).")
            copy.references = Array(copy.references.prefix(model.maxReferences))
        }

        return (copy, warnings)
    }
}

// MARK: - Provider Backend Configuration & Credits

public enum VideoGenBackendMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case mockLocal = "mock_local"
    case callcutProxy = "callcut_proxy"
    case elevenLabsBYOK = "elevenlabs_byok"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mockLocal: return "Local Preview (Offline Free)"
        case .callcutProxy: return "Callcut Proxy (Free / Pro Credits)"
        case .elevenLabsBYOK: return "ElevenLabs BYOK (Your API Key)"
        }
    }

    public var shortName: String {
        switch self {
        case .mockLocal: return "Local Preview"
        case .callcutProxy: return "Callcut Cloud"
        case .elevenLabsBYOK: return "ElevenLabs BYOK"
        }
    }
}

public enum TranscriptionBackendPreference: String, Codable, Sendable, CaseIterable, Identifiable {
    case appleOnDevice
    case elevenLabsScribe

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appleOnDevice: return "Apple On-Device Speech ($0, instant)"
        case .elevenLabsScribe: return "ElevenLabs Scribe v2 (noisy audio + diarization)"
        }
    }
}

public struct VideoGenConfiguration: Codable, Sendable, Equatable {
    public var backend: VideoGenBackendMode
    public var elevenLabsApiKey: String
    public var elevenLabsBaseURLString: String
    public var proxyBaseURLString: String
    public var proxyAuthToken: String
    public var defaultElevenLabsVoiceId: String
    public var transcriptionBackend: TranscriptionBackendPreference
    public var modelOverrides: [String: String]

    public init(
        backend: VideoGenBackendMode = .mockLocal,
        elevenLabsApiKey: String = "",
        elevenLabsBaseURLString: String = "https://api.elevenlabs.io",
        proxyBaseURLString: String = "https://api.callcut.app",
        proxyAuthToken: String = "",
        defaultElevenLabsVoiceId: String = "",
        transcriptionBackend: TranscriptionBackendPreference = .appleOnDevice,
        modelOverrides: [String: String] = [:]
    ) {
        self.backend = backend
        self.elevenLabsApiKey = elevenLabsApiKey
        self.elevenLabsBaseURLString = elevenLabsBaseURLString
        self.proxyBaseURLString = proxyBaseURLString
        self.proxyAuthToken = proxyAuthToken
        self.defaultElevenLabsVoiceId = defaultElevenLabsVoiceId
        self.transcriptionBackend = transcriptionBackend
        self.modelOverrides = modelOverrides
    }

    public var isBYOK: Bool {
        backend == .elevenLabsBYOK && !elevenLabsApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func resolvedModelId(for tier: SeedanceModelTier) -> String {
        if let custom = modelOverrides[tier.rawValue], !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return custom
        }
        return tier.defaultElevenLabsModelId
    }
}

public struct CreditLedgerSnapshot: Codable, Sendable, Equatable {
    public var balance: Int
    public var starterGrant: Int
    public var dailyCap: Int
    public var isBYOK: Bool
    public var note: String

    public init(
        balance: Int = 20,
        starterGrant: Int = 20,
        dailyCap: Int = 10,
        isBYOK: Bool = false,
        note: String = "Starter Free Credits"
    ) {
        self.balance = balance
        self.starterGrant = starterGrant
        self.dailyCap = dailyCap
        self.isBYOK = isBYOK
        self.note = note
    }
}

// MARK: - Job State & Generated Takes

public enum GenerationJobStatus: Codable, Sendable, Equatable {
    case queued
    case uploadingReferences
    case processing(progress: Double)
    case downloading
    case completed
    case failed(String)
    case cancelled

    public var isTerminal: Bool {
        switch self {
        case .completed, .failed, .cancelled: return true
        default: return false
        }
    }

    public var displayLabel: String {
        switch self {
        case .queued: return "Queued"
        case .uploadingReferences: return "Uploading references..."
        case .processing(let pct):
            let p = Int((min(1, max(0, pct)) * 100).rounded())
            return p > 0 ? "Generating (\(p)%)..." : "Generating on Seedance..."
        case .downloading: return "Caching MP4 locally..."
        case .completed: return "Ready"
        case .failed(let msg): return "Failed: \(msg)"
        case .cancelled: return "Cancelled"
        }
    }
}

public struct GeneratedTake: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let createdAt: Date
    public var request: ShotGenerationRequest
    public var remoteJobId: String
    public var status: GenerationJobStatus
    public var localVideoPath: String?
    public var localSFXPath: String?
    public var creditsCharged: Int
    public var providerName: String
    public var revisionOfTakeId: UUID?

    public var localVideoURL: URL? {
        localVideoPath.map { URL(fileURLWithPath: $0) }
    }

    public var localSFXURL: URL? {
        localSFXPath.map { URL(fileURLWithPath: $0) }
    }

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        request: ShotGenerationRequest,
        remoteJobId: String,
        status: GenerationJobStatus,
        localVideoPath: String? = nil,
        localSFXPath: String? = nil,
        creditsCharged: Int = 0,
        providerName: String,
        revisionOfTakeId: UUID? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.request = request
        self.remoteJobId = remoteJobId
        self.status = status
        self.localVideoPath = localVideoPath
        self.localSFXPath = localSFXPath
        self.creditsCharged = creditsCharged
        self.providerName = providerName
        self.revisionOfTakeId = revisionOfTakeId
    }
}

public enum VideoGenError: Error, LocalizedError, Sendable {
    case missingAPIKey
    case missingProxyURL
    case insufficientCredits(required: Int, available: Int)
    case paidPlanRequired(String)
    case modelAccessRequired(String)
    case httpError(Int, String)
    case invalidResponse(String)
    case jobFailed(String)
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Add your ElevenLabs API key in Settings (or switch to Local Preview / Callcut Proxy)."
        case .missingProxyURL:
            return "Set a valid Callcut Proxy Worker URL in Settings."
        case let .insufficientCredits(required, available):
            return "Not enough Callcut credits (\(available) available, \(required) needed). Switch to Seedance 2.0 Free, upgrade to Pro, or add your own ElevenLabs key."
        case .paidPlanRequired(let detail):
            return "ElevenLabs Image & Video API requires a Pro plan or higher (\(detail))."
        case .modelAccessRequired(let detail):
            return "Seedance access is not enabled on this ElevenLabs key yet (\(detail)). Enable Seedance in ElevenLabs or use Callcut Proxy."
        case let .httpError(code, body):
            return "Video generation request failed (HTTP \(code)): \(body)"
        case .invalidResponse(let detail):
            return "Unexpected video generation response: \(detail)"
        case .jobFailed(let reason):
            return "Generation failed (credits refunded): \(reason)"
        case .timedOut:
            return "Video generation timed out before completing (credits refunded)."
        }
    }
}
