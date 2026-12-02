import Foundation
@preconcurrency import AVFoundation
import CoreGraphics
import CoreVideo
import ImageIO
import CallcutCore

// MARK: - Provider-Agnostic Video Generation Protocol

public protocol VideoGenerationProvider: Sendable {
    var providerName: String { get }

    func fetchCreditBalance() async -> CreditLedgerSnapshot

    func generateVideo(
        request: ShotGenerationRequest,
        cacheDirectory: URL,
        revisionOfTakeId: UUID?,
        onStatus: @escaping @Sendable (GenerationJobStatus) -> Void
    ) async throws -> GeneratedTake

    func generateSFX(
        prompt: String,
        durationSeconds: Double,
        cacheDirectory: URL
    ) async throws -> URL
}

// MARK: - Unified Video Generation Service

public struct VideoGenerationService: Sendable {
    public let configuration: VideoGenConfiguration
    private let mockProvider: MockLocalVideoGenProvider

    public init(
        configuration: VideoGenConfiguration,
        mockProvider: MockLocalVideoGenProvider = .shared
    ) {
        self.configuration = configuration
        self.mockProvider = mockProvider
    }

    public func activeProvider() -> any VideoGenerationProvider {
        switch configuration.backend {
        case .mockLocal:
            return mockProvider
        case .elevenLabsBYOK:
            return ElevenLabsVideoGenProvider(configuration: configuration)
        case .callcutProxy:
            return CallcutProxyVideoGenProvider(configuration: configuration)
        }
    }

    public func fetchCreditBalance() async -> CreditLedgerSnapshot {
        await activeProvider().fetchCreditBalance()
    }

    public func generateVideo(
        request: ShotGenerationRequest,
        cacheDirectory: URL,
        revisionOfTakeId: UUID? = nil,
        onStatus: @escaping @Sendable (GenerationJobStatus) -> Void = { _ in }
    ) async throws -> GeneratedTake {
        let (clamped, _) = request.clampedToTier()
        return try await activeProvider().generateVideo(
            request: clamped,
            cacheDirectory: cacheDirectory,
            revisionOfTakeId: revisionOfTakeId,
            onStatus: onStatus
        )
    }

    public func generateSFX(
        prompt: String,
        durationSeconds: Double = 5.0,
        cacheDirectory: URL
    ) async throws -> URL {
        try await activeProvider().generateSFX(
            prompt: prompt,
            durationSeconds: durationSeconds,
            cacheDirectory: cacheDirectory
        )
    }
}

// MARK: - 1. ElevenLabs Direct / BYOK Provider (Image & Video Flows + SFX)

public struct ElevenLabsVideoGenProvider: VideoGenerationProvider {
    public let providerName = "ElevenLabs (Seedance BYOK)"
    public let configuration: VideoGenConfiguration

    public init(configuration: VideoGenConfiguration) {
        self.configuration = configuration
    }

    public func fetchCreditBalance() async -> CreditLedgerSnapshot {
        CreditLedgerSnapshot(
            balance: 0,
            starterGrant: 0,
            dailyCap: 0,
            isBYOK: true,
            note: "Billed directly to your ElevenLabs credit pool"
        )
    }

    public func generateVideo(
        request: ShotGenerationRequest,
        cacheDirectory: URL,
        revisionOfTakeId: UUID? = nil,
        onStatus: @escaping @Sendable (GenerationJobStatus) -> Void
    ) async throws -> GeneratedTake {
        let apiKey = configuration.elevenLabsApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            throw VideoGenError.missingAPIKey
        }
        guard let baseURL = URL(string: configuration.elevenLabsBaseURLString) else {
            throw VideoGenError.invalidResponse("Invalid ElevenLabs base URL.")
        }

        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let takeId = UUID()
        onStatus(.uploadingReferences)

        let payload = Self.buildCreatePayload(request: request, configuration: configuration)
        let bodyData = try JSONSerialization.data(withJSONObject: payload, options: [])

        var postReq = URLRequest(url: baseURL.appendingPathComponent("v1/flows/video"))
        postReq.httpMethod = "POST"
        postReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        postReq.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        postReq.httpBody = bodyData
        postReq.timeoutInterval = 90

        let (createData, createResp) = try await URLSession.shared.data(for: postReq)
        try Self.validateHTTP(response: createResp, data: createData)

        let created = try JSONDecoder().decode(ElevenLabsJobResponse.self, from: createData)
        guard !created.id.isEmpty else {
            throw VideoGenError.invalidResponse("Missing generation id in ElevenLabs response.")
        }

        onStatus(.processing(progress: 0.1))

        // Poll GET /v1/flows/video/:generation_id until completed/failed (up to ~4 minutes)
        let pollURL = baseURL.appendingPathComponent("v1/flows/video/\(created.id)")
        var contentURLString: String?
        for attempt in 0..<72 {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(attempt < 8 ? 2000 : 3500))

            var pollReq = URLRequest(url: pollURL)
            pollReq.httpMethod = "GET"
            pollReq.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
            pollReq.timeoutInterval = 45

            let (pollData, pollResp) = try await URLSession.shared.data(for: pollReq)
            try Self.validateHTTP(response: pollResp, data: pollData)

            let statusObj = try JSONDecoder().decode(ElevenLabsJobResponse.self, from: pollData)
            let normalizedStatus = (statusObj.status ?? "").lowercased()
            if normalizedStatus == "completed" || normalizedStatus == "succeeded" || normalizedStatus == "done" {
                contentURLString = statusObj.content_url ?? statusObj.video_url ?? statusObj.output_url
                break
            } else if normalizedStatus == "failed" || normalizedStatus == "error" || normalizedStatus == "cancelled" {
                throw VideoGenError.jobFailed(statusObj.error ?? statusObj.message ?? "ElevenLabs reported job failure.")
            } else {
                let pct = statusObj.progress ?? min(0.92, 0.12 + Double(attempt) * 0.03)
                onStatus(.processing(progress: pct))
            }
        }

        guard let urlString = contentURLString, let mediaURL = URL(string: urlString) else {
            throw VideoGenError.timedOut
        }

        onStatus(.downloading)
        let (videoBytes, downloadResp) = try await URLSession.shared.data(from: mediaURL)
        if let http = downloadResp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw VideoGenError.httpError(http.statusCode, "Failed to download generated MP4.")
        }

        let localURL = cacheDirectory.appendingPathComponent("seedance_\(takeId.uuidString.prefix(8)).mp4")
        try videoBytes.write(to: localURL, options: .atomic)
        onStatus(.completed)

        return GeneratedTake(
            id: takeId,
            request: request,
            remoteJobId: created.id,
            status: .completed,
            localVideoPath: localURL.path,
            creditsCharged: 0,
            providerName: providerName,
            revisionOfTakeId: revisionOfTakeId
        )
    }

    public func generateSFX(
        prompt: String,
        durationSeconds: Double,
        cacheDirectory: URL
    ) async throws -> URL {
        let apiKey = configuration.elevenLabsApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            throw VideoGenError.missingAPIKey
        }
        guard let baseURL = URL(string: configuration.elevenLabsBaseURLString) else {
            throw VideoGenError.invalidResponse("Invalid ElevenLabs base URL.")
        }

        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)

        var req = URLRequest(url: baseURL.appendingPathComponent("v1/sound-generation"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        req.timeoutInterval = 90

        let clampedDuration = min(30.0, max(0.5, durationSeconds))
        let body: [String: Any] = [
            "text": prompt,
            "duration_seconds": clampedDuration,
            "prompt_influence": 0.35,
            "model_id": "eleven_text_to_sound_v2",
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        let (data, resp) = try await URLSession.shared.data(for: req)
        try Self.validateHTTP(response: resp, data: data)

        let outURL = cacheDirectory.appendingPathComponent("sfx_\(UUID().uuidString.prefix(8)).mp3")
        try data.write(to: outURL, options: .atomic)
        return outURL
    }

    /// Constructs the JSON request body for `POST /v1/flows/video` with Seedance model ID & references.
    public static func buildCreatePayload(
        request: ShotGenerationRequest,
        configuration: VideoGenConfiguration
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "model_id": configuration.resolvedModelId(for: request.model),
            "prompt": request.enhancedPrompt,
            "aspect_ratio": request.aspectRatio.rawValue,
            "duration_seconds": request.durationSeconds,
            "resolution": request.resolution.rawValue,
            "generate_audio": request.generateNativeAudio,
        ]

        if let voiceId = request.elevenLabsVoiceId ?? (configuration.defaultElevenLabsVoiceId.isEmpty ? nil : configuration.defaultElevenLabsVoiceId),
           request.model.supportsVoiceLock {
            payload["voice_id"] = voiceId
        }

        func encodedReferenceString(_ ref: GenerationReference) -> String? {
            if let remote = ref.remoteURL {
                return remote.absoluteString
            }
            if let jpeg = GeneratedMediaCache.compressedJPEGData(for: ref.localURL) {
                return "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
            }
            return nil
        }

        if let startRef = request.references.first(where: { $0.role == .startFrame }),
           let encoded = encodedReferenceString(startRef) {
            payload["start_frame"] = encoded
        }
        if request.model.supportsEndFrame,
           let endRef = request.references.first(where: { $0.role == .endFrame }),
           let encoded = encodedReferenceString(endRef) {
            payload["end_frame"] = encoded
        }

        let extraRefs: [[String: Any]] = request.references
            .filter { $0.role != .startFrame && $0.role != .endFrame }
            .compactMap { ref in
                guard let encoded = encodedReferenceString(ref) else { return nil }
                return [
                    "tag": ref.tag,
                    "role": ref.role.rawValue,
                    "media": encoded,
                ]
            }
        if !extraRefs.isEmpty {
            payload["references"] = extraRefs
        }

        return payload
    }

    private static func validateHTTP(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw VideoGenError.invalidResponse("Non-HTTP response.")
        }
        guard (200...299).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            if http.statusCode == 402 || text.contains("paid_plan_required") {
                throw VideoGenError.paidPlanRequired(text)
            }
            if http.statusCode == 403 && text.lowercased().contains("seedance") {
                throw VideoGenError.modelAccessRequired(text)
            }
            throw VideoGenError.httpError(http.statusCode, text)
        }
    }
}

private struct ElevenLabsJobResponse: Decodable {
    let id: String
    let status: String?
    let progress: Double?
    let content_url: String?
    let video_url: String?
    let output_url: String?
    let error: String?
    let message: String?
}

// MARK: - 2. Callcut Thin Serverless Proxy Provider (Cloudflare Workers + R2 + D1)

public struct CallcutProxyVideoGenProvider: VideoGenerationProvider {
    public let providerName = "Callcut Cloud (ElevenLabs Seedance)"
    public let configuration: VideoGenConfiguration

    public init(configuration: VideoGenConfiguration) {
        self.configuration = configuration
    }

    private func authorizedRequest(url: URL, method: String = "GET") -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let token = configuration.proxyAuthToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return req
    }

    public func fetchCreditBalance() async -> CreditLedgerSnapshot {
        guard let baseURL = URL(string: configuration.proxyBaseURLString) else {
            return CreditLedgerSnapshot(balance: 0, note: "Configure Callcut Proxy URL in Settings")
        }
        do {
            let req = authorizedRequest(url: baseURL.appendingPathComponent("v1/credits"))
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return CreditLedgerSnapshot(balance: 20, note: "Proxy offline")
            }
            return try JSONDecoder().decode(CreditLedgerSnapshot.self, from: data)
        } catch {
            return CreditLedgerSnapshot(balance: 20, note: "Proxy unreachable")
        }
    }

    public func generateVideo(
        request: ShotGenerationRequest,
        cacheDirectory: URL,
        revisionOfTakeId: UUID? = nil,
        onStatus: @escaping @Sendable (GenerationJobStatus) -> Void
    ) async throws -> GeneratedTake {
        guard let baseURL = URL(string: configuration.proxyBaseURLString) else {
            throw VideoGenError.missingProxyURL
        }
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let takeId = UUID()

        // Step 1: Upload local reference frames to R2 via presigned proxy URLs
        var uploadedRefs = request.references
        if !uploadedRefs.isEmpty {
            onStatus(.uploadingReferences)
            for idx in uploadedRefs.indices {
                if uploadedRefs[idx].remoteURL != nil { continue }
                guard let jpegData = GeneratedMediaCache.compressedJPEGData(for: uploadedRefs[idx].localURL) else {
                    continue
                }
                if let remoteURL = try await uploadReference(
                    data: jpegData,
                    fileName: uploadedRefs[idx].fileName,
                    baseURL: baseURL
                ) {
                    uploadedRefs[idx].remoteURL = remoteURL
                }
            }
        }

        // Step 2: Submit Seedance job to Worker (reserves credits atomically)
        var submitReq = authorizedRequest(url: baseURL.appendingPathComponent("v1/video/generate"), method: "POST")
        var bodyObj: [String: Any] = [
            "tier": request.model.rawValue,
            "prompt": request.enhancedPrompt,
            "aspect_ratio": request.aspectRatio.rawValue,
            "duration_seconds": request.durationSeconds,
            "resolution": request.resolution.rawValue,
            "generate_audio": request.generateNativeAudio,
            "references": uploadedRefs.compactMap { ref -> [String: Any]? in
                guard let url = ref.remoteURL?.absoluteString else { return nil }
                return ["tag": ref.tag, "role": ref.role.rawValue, "url": url]
            },
        ]
        if let voiceId = request.elevenLabsVoiceId {
            bodyObj["voice_id"] = voiceId
        }
        submitReq.httpBody = try JSONSerialization.data(withJSONObject: bodyObj, options: [])

        let (submitData, submitResp) = try await URLSession.shared.data(for: submitReq)
        guard let http = submitResp as? HTTPURLResponse else {
            throw VideoGenError.invalidResponse("Non-HTTP response from Callcut Proxy.")
        }
        if http.statusCode == 402 {
            let msg = String(data: submitData, encoding: .utf8) ?? "Insufficient credits"
            throw VideoGenError.jobFailed(msg)
        }
        guard (200...299).contains(http.statusCode) else {
            let text = String(data: submitData, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw VideoGenError.httpError(http.statusCode, text)
        }

        struct ProxySubmitResp: Decodable {
            let jobId: String
            let creditsReserved: Int?
        }
        let submitted = try JSONDecoder().decode(ProxySubmitResp.self, from: submitData)
        onStatus(.processing(progress: 0.1))

        // Step 3: Poll job status until completed (Worker automatically refunds credits on failure)
        struct ProxyPollResp: Decodable {
            let status: String
            let progress: Double?
            let contentUrl: String?
            let error: String?
            let creditsCharged: Int?
        }

        let pollURL = baseURL.appendingPathComponent("v1/video/jobs/\(submitted.jobId)")
        var downloadURL: URL?
        var chargedCredits = submitted.creditsReserved ?? request.model.estimatedCredits(
            durationSeconds: request.durationSeconds,
            resolution: request.resolution
        )

        for attempt in 0..<72 {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(attempt < 8 ? 2000 : 3500))
            let pollReq = authorizedRequest(url: pollURL)
            let (pollData, pollResp) = try await URLSession.shared.data(for: pollReq)
            guard let pHttp = pollResp as? HTTPURLResponse, (200...299).contains(pHttp.statusCode) else { continue }
            let polled = try JSONDecoder().decode(ProxyPollResp.self, from: pollData)
            switch polled.status.lowercased() {
            case "completed", "succeeded":
                if let urlStr = polled.contentUrl, let u = URL(string: urlStr) {
                    downloadURL = u
                }
                if let c = polled.creditsCharged { chargedCredits = c }
            case "failed", "error", "cancelled":
                throw VideoGenError.jobFailed(polled.error ?? "Job failed on proxy.")
            default:
                onStatus(.processing(progress: polled.progress ?? min(0.92, 0.15 + Double(attempt) * 0.03)))
            }
            if downloadURL != nil { break }
        }

        guard let downloadURL else {
            throw VideoGenError.timedOut
        }

        onStatus(.downloading)
        let (videoBytes, _) = try await URLSession.shared.data(from: downloadURL)
        let localURL = cacheDirectory.appendingPathComponent("seedance_\(takeId.uuidString.prefix(8)).mp4")
        try videoBytes.write(to: localURL, options: .atomic)
        onStatus(.completed)

        var updatedRequest = request
        updatedRequest.references = uploadedRefs
        return GeneratedTake(
            id: takeId,
            request: updatedRequest,
            remoteJobId: submitted.jobId,
            status: .completed,
            localVideoPath: localURL.path,
            creditsCharged: chargedCredits,
            providerName: providerName,
            revisionOfTakeId: revisionOfTakeId
        )
    }

    public func generateSFX(prompt: String, durationSeconds: Double, cacheDirectory: URL) async throws -> URL {
        guard let baseURL = URL(string: configuration.proxyBaseURLString) else {
            throw VideoGenError.missingProxyURL
        }
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        var req = authorizedRequest(url: baseURL.appendingPathComponent("v1/audio/sfx"), method: "POST")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "text": prompt,
            "duration_seconds": min(30.0, max(0.5, durationSeconds)),
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw VideoGenError.httpError((resp as? HTTPURLResponse)?.statusCode ?? 500, "SFX generation failed")
        }
        let outURL = cacheDirectory.appendingPathComponent("sfx_\(UUID().uuidString.prefix(8)).mp3")
        try data.write(to: outURL, options: .atomic)
        return outURL
    }

    private func uploadReference(data: Data, fileName: String, baseURL: URL) async throws -> URL? {
        var presignReq = authorizedRequest(url: baseURL.appendingPathComponent("v1/uploads/presign"), method: "POST")
        presignReq.httpBody = try JSONSerialization.data(withJSONObject: [
            "fileName": fileName,
            "contentType": "image/jpeg",
        ])
        let (pData, pResp) = try await URLSession.shared.data(for: presignReq)
        guard let http = pResp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return nil
        }
        struct PresignResp: Decodable {
            let uploadUrl: String
            let publicUrl: String
        }
        let presigned = try JSONDecoder().decode(PresignResp.self, from: pData)
        guard let putURL = URL(string: presigned.uploadUrl), let pubURL = URL(string: presigned.publicUrl) else {
            return nil
        }
        var putReq = authorizedRequest(url: putURL, method: "PUT")
        putReq.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        putReq.httpBody = data
        let (_, putResp) = try await URLSession.shared.data(for: putReq)
        guard let putHttp = putResp as? HTTPURLResponse, (200...299).contains(putHttp.statusCode) else {
            return nil
        }
        return pubURL
    }
}

// MARK: - 3. Offline Mock / Local Preview Provider (Zero Credits, Real Playable Video + SFX)

/// Synthesizes a real playable `.mov` locally using the creator's actual uploaded Start/End/Reference
/// frames with smooth Ken Burns camera push-in or Start→End morph crossfade, plus a real `.wav` SFX clip.
/// Simulates the 20-credit free starter wallet with reserve/deduct/refund semantics for offline testing.
public actor MockLocalVideoGenProvider: VideoGenerationProvider {
    public static let shared = MockLocalVideoGenProvider()

    public nonisolated let providerName = "Seedance Local Preview"
    private var balance: Int

    public init(initialCredits: Int = 20) {
        self.balance = initialCredits
    }

    public func resetCredits(to amount: Int = 20) {
        balance = amount
    }

    public func fetchCreditBalance() async -> CreditLedgerSnapshot {
        CreditLedgerSnapshot(
            balance: balance,
            starterGrant: 20,
            dailyCap: 10,
            isBYOK: false,
            note: "Local Preview Wallet (Switch to ElevenLabs BYOK or Callcut Proxy in Settings for live cloud rendering)"
        )
    }

    public func generateVideo(
        request: ShotGenerationRequest,
        cacheDirectory: URL,
        revisionOfTakeId: UUID? = nil,
        onStatus: @escaping @Sendable (GenerationJobStatus) -> Void
    ) async throws -> GeneratedTake {
        let cost = request.model.estimatedCredits(
            durationSeconds: request.durationSeconds,
            resolution: request.resolution,
            isBYOK: false
        )
        guard balance >= cost else {
            throw VideoGenError.insufficientCredits(required: cost, available: balance)
        }

        // Reserve credits upfront; refund automatically if anything fails or is cancelled.
        balance -= cost
        var succeeded = false
        defer {
            if !succeeded {
                balance += cost
            }
        }

        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let takeId = UUID()
        onStatus(.uploadingReferences)
        try await Task.sleep(for: .milliseconds(120))

        onStatus(.processing(progress: 0.25))
        let outURL = cacheDirectory.appendingPathComponent("seedance_preview_\(takeId.uuidString.prefix(8)).mov")

        let startCG = request.references.first(where: { $0.role == .startFrame }).flatMap { Self.loadCGImage(from: $0.localURL) }
            ?? request.references.first.flatMap { Self.loadCGImage(from: $0.localURL) }
        let endCG = request.model.supportsEndFrame
            ? request.references.first(where: { $0.role == .endFrame }).flatMap { Self.loadCGImage(from: $0.localURL) }
            : nil

        let size: CGSize = {
            switch request.aspectRatio {
            case .vertical9x16: return CGSize(width: 270, height: 480)
            case .landscape16x9: return CGSize(width: 480, height: 270)
            case .square1x1: return CGSize(width: 360, height: 360)
            }
        }()

        try await Self.renderPreviewMovie(
            to: outURL,
            durationSeconds: Double(max(2, min(8, request.durationSeconds))),
            size: size,
            fps: 18,
            startImage: startCG,
            endImage: endCG,
            includeAudio: request.generateNativeAudio,
            onProgress: { frac in
                onStatus(.processing(progress: 0.25 + frac * 0.65))
            }
        )

        onStatus(.downloading)
        try await Task.sleep(for: .milliseconds(80))
        succeeded = true
        onStatus(.completed)

        return GeneratedTake(
            id: takeId,
            request: request,
            remoteJobId: "local_\(takeId.uuidString.prefix(8))",
            status: .completed,
            localVideoPath: outURL.path,
            creditsCharged: cost,
            providerName: "\(providerName) (\(request.model.shortLabel))",
            revisionOfTakeId: revisionOfTakeId
        )
    }

    public func generateSFX(prompt: String, durationSeconds: Double, cacheDirectory: URL) async throws -> URL {
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let outURL = cacheDirectory.appendingPathComponent("sfx_preview_\(UUID().uuidString.prefix(8)).wav")

        let sampleRate: Double = 24_000
        let clampedSec = min(15.0, max(1.0, durationSeconds))
        let totalSamples = Int(sampleRate * clampedSec)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalSamples)) else {
            throw VideoGenError.invalidResponse("Failed to allocate local SFX audio buffer.")
        }
        buffer.frameLength = AVAudioFrameCount(totalSamples)
        let lower = prompt.lowercased()
        let baseFreq: Double = lower.contains("neon") || lower.contains("rain") ? 110.0 : (lower.contains("whoosh") ? 180.0 : 145.0)
        let channel = buffer.floatChannelData![0]

        var seed: UInt64 = 0x5EED_AACE
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            let env = sin(.pi * min(1.0, t / clampedSec))
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let noise = Double(Int64(bitPattern: seed) >> 33) / Double(Int32.max)
            let tone = sin(2.0 * .pi * (baseFreq + 25.0 * t / clampedSec) * t)
            let mix = lower.contains("rain") ? (0.04 * noise + 0.05 * tone) : (0.02 * noise + 0.08 * tone)
            channel[i] = Float(env * mix)
        }

        let audioFile = try AVAudioFile(forWriting: outURL, settings: format.settings)
        try audioFile.write(from: buffer)
        return outURL
    }

    // MARK: - In-Process Frame & Audio Synthesis (Zero External VideoToolbox XPC Required)

    private static func loadCGImage(from url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 640,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    private static func renderPreviewMovie(
        to outputURL: URL,
        durationSeconds: Double,
        size: CGSize,
        fps: Int,
        startImage: CGImage?,
        endImage: CGImage?,
        includeAudio: Bool,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let width = max(64, Int(size.width) & ~1)
        let height = max(64, Int(size.height) & ~1)
        let renderSize = CGSize(width: width, height: height)

        let pixelAttrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        ]
        var templatePB: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, pixelAttrs as CFDictionary, &templatePB)
        guard let templatePB else { throw VideoGenError.invalidResponse("Could not allocate pixel buffer.") }

        var videoDesc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: templatePB, formatDescriptionOut: &videoDesc)
        guard let videoDesc else { throw VideoGenError.invalidResponse("Could not create video format description.") }

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: videoDesc)
        videoInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(videoInput) else { throw VideoGenError.invalidResponse("Could not add video writer input.") }
        writer.add(videoInput)

        let sampleRate = 36_000 // evenly divisible by 18 fps -> 2000 samples/frame
        let samplesPerFrame = sampleRate / fps
        var asbd = AudioStreamBasicDescription(
            mSampleRate: Float64(sampleRate),
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4,
            mFramesPerPacket: 1,
            mBytesPerFrame: 4,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 32,
            mReserved: 0
        )
        var audioDesc: CMAudioFormatDescription?
        if includeAudio {
            CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &audioDesc)
        }
        var audioInput: AVAssetWriterInput?
        if includeAudio, let audioDesc {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: audioDesc)
            input.expectsMediaDataInRealTime = false
            if writer.canAdd(input) {
                writer.add(input)
                audioInput = input
            }
        }

        guard writer.startWriting() else {
            throw VideoGenError.jobFailed(writer.error?.localizedDescription ?? "Writer start failed")
        }
        writer.startSession(atSourceTime: .zero)

        let totalFrames = max(12, Int((durationSeconds * Double(fps)).rounded()))
        for frameIdx in 0..<totalFrames {
            try Task.checkCancellation()
            var waitCount = 0
            while !videoInput.isReadyForMoreMediaData && writer.status == .writing && waitCount < 250 {
                waitCount += 1
                try await Task.sleep(for: .milliseconds(4))
            }
            guard writer.status == .writing, videoInput.isReadyForMoreMediaData else { break }

            let progress = CGFloat(frameIdx) / CGFloat(max(1, totalFrames - 1))
            var pb: CVPixelBuffer?
            CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, pixelAttrs as CFDictionary, &pb)
            if let pb {
                drawPreviewFrame(into: pb, size: renderSize, progress: progress, startImage: startImage, endImage: endImage)
                var timing = CMSampleTimingInfo(
                    duration: CMTime(value: 1, timescale: CMTimeScale(fps)),
                    presentationTimeStamp: CMTime(value: CMTimeValue(frameIdx), timescale: CMTimeScale(fps)),
                    decodeTimeStamp: .invalid
                )
                var sb: CMSampleBuffer?
                if CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: pb, formatDescription: videoDesc, sampleTiming: &timing, sampleBufferOut: &sb) == noErr,
                   let sb {
                    videoInput.append(sb)
                }
            }

            if let audioInput, let audioDesc {
                var aWait = 0
                while !audioInput.isReadyForMoreMediaData && writer.status == .writing && aWait < 250 {
                    aWait += 1
                    try await Task.sleep(for: .milliseconds(4))
                }
                guard writer.status == .writing, audioInput.isReadyForMoreMediaData else { continue }
                let startSample = frameIdx * samplesPerFrame
                var samples = [Float](repeating: 0, count: samplesPerFrame)
                let env = Float(sin(.pi * Double(progress)))
                for i in 0..<samplesPerFrame {
                    let t = Double(startSample + i) / Double(sampleRate)
                    samples[i] = env * 0.06 * Float(sin(2.0 * .pi * 130.0 * t) + 0.5 * sin(2.0 * .pi * 195.0 * t))
                }
                let byteCount = samplesPerFrame * MemoryLayout<Float>.size
                var blockBuffer: CMBlockBuffer?
                if CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: byteCount, blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0, dataLength: byteCount, flags: 0, blockBufferOut: &blockBuffer) == kCMBlockBufferNoErr,
                   let blockBuffer {
                    samples.withUnsafeBytes { raw in
                        if let base = raw.baseAddress {
                            CMBlockBufferReplaceDataBytes(with: base, blockBuffer: blockBuffer, offsetIntoDestination: 0, dataLength: byteCount)
                        }
                    }
                    var sb: CMSampleBuffer?
                    let pts = CMTime(value: CMTimeValue(startSample), timescale: CMTimeScale(sampleRate))
                    if CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: blockBuffer, formatDescription: audioDesc, sampleCount: samplesPerFrame, presentationTimeStamp: pts, packetDescriptions: nil, sampleBufferOut: &sb) == noErr,
                       let sb {
                        audioInput.append(sb)
                    }
                }
            }

            if frameIdx % 6 == 0 {
                onProgress(Double(progress))
            }
        }

        videoInput.markAsFinished()
        audioInput?.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw VideoGenError.jobFailed(writer.error?.localizedDescription ?? "Writer failed to finish")
        }
    }

    private static func drawPreviewFrame(
        into pixelBuffer: CVPixelBuffer,
        size: CGSize,
        progress: CGFloat,
        startImage: CGImage?,
        endImage: CGImage?
    ) {
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        let bpr = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: base,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: bpr,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else { return }

        ctx.setFillColor(red: 0.05, green: 0.06, blue: 0.07, alpha: 1.0)
        ctx.fill(CGRect(origin: .zero, size: size))

        func drawAspectFill(_ image: CGImage, zoom: CGFloat, alpha: CGFloat) {
            ctx.saveGState()
            ctx.setAlpha(alpha)
            let iw = CGFloat(image.width)
            let ih = CGFloat(image.height)
            let fill = max(size.width / max(1, iw), size.height / max(1, ih)) * zoom
            let dw = iw * fill
            let dh = ih * fill
            let rect = CGRect(x: (size.width - dw) / 2, y: (size.height - dh) / 2, width: dw, height: dh)
            ctx.draw(image, in: rect)
            ctx.restoreGState()
        }

        if let startImage {
            let zoom = 1.0 + 0.14 * progress
            drawAspectFill(startImage, zoom: zoom, alpha: 1.0)
            if let endImage {
                let smoothBlend = progress * progress * (3.0 - 2.0 * progress)
                drawAspectFill(endImage, zoom: 1.12 - 0.12 * progress, alpha: smoothBlend)
            }
        } else {
            // Cinematic acid-lime & obsidian studio light sweep when text-only prompt
            let glowX = size.width * (0.2 + 0.6 * progress)
            let glowY = size.height * (0.35 + 0.25 * sin(progress * .pi))
            ctx.setFillColor(red: 0.682, green: 0.859, blue: 0.286, alpha: 0.22)
            ctx.fillEllipse(in: CGRect(x: glowX - 160, y: glowY - 160, width: 320, height: 320))
            ctx.setFillColor(red: 0.45, green: 0.35, blue: 0.92, alpha: 0.16)
            ctx.fillEllipse(in: CGRect(x: size.width - glowX - 130, y: size.height - glowY - 130, width: 260, height: 260))
        }

        // Subtle cinematic vignette border
        ctx.setStrokeColor(red: 0.682, green: 0.859, blue: 0.286, alpha: 0.25)
        ctx.setLineWidth(2)
        ctx.stroke(CGRect(x: 10, y: 10, width: size.width - 20, height: size.height - 20))
    }
}
