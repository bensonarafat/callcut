import Foundation
import CallcutCore

// MARK: - Quick Camera & Mood Presets

public struct ShotPromptPreset: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let icon: String
    public let cameraDirective: String
    public let lightingDirective: String
    public let sfxHint: String

    public static let allPresets: [ShotPromptPreset] = [
        ShotPromptPreset(
            id: "slow_dolly_in",
            title: "Slow Dolly In",
            icon: "video.badge.plus",
            cameraDirective: "slow cinematic dolly push-in, 35mm shallow depth of field, subtle parallax",
            lightingDirective: "dramatic directional key light with soft volumetric atmosphere",
            sfxHint: "subtle cinematic sub-bass riser with atmospheric room ambience"
        ),
        ShotPromptPreset(
            id: "product_hero_spin",
            title: "Product Hero Spin",
            icon: "cube.transparent",
            cameraDirective: "smooth 180-degree orbital turntable sweep around the hero subject, crisp macro focus",
            lightingDirective: "glossy studio rim lighting with specular reflections on dark slate surface",
            sfxHint: "sleek futuristic whoosh and crisp tactile studio ambience"
        ),
        ShotPromptPreset(
            id: "handheld_doc",
            title: "Handheld Documentary",
            icon: "hand.raised",
            cameraDirective: "natural handheld documentary camera motion, organic micro-shake, intimate 50mm framing",
            lightingDirective: "natural window light, realistic film grain and authentic skin tones",
            sfxHint: "realistic natural environmental room tone and gentle movement foley"
        ),
        ShotPromptPreset(
            id: "first_last_morph",
            title: "First → Last Morph",
            icon: "arrow.triangle.2.circlepath",
            cameraDirective: "seamless continuous camera transition bridging @frame1 into @end with fluid motion continuity",
            lightingDirective: "smooth progressive lighting shift matching start frame palette to end frame",
            sfxHint: "smooth cinematic transition sweep blending ambient textures"
        ),
    ]
}

// MARK: - Structured Shot Plan Output

public struct DirectedShotPlan: Sendable, Equatable {
    public let request: ShotGenerationRequest
    public let cameraMotion: String
    public let lightingMood: String
    public let sfxPrompt: String
    public let boundReferenceTags: [String]
    public let estimatedCredits: Int
    public let warnings: [String]
}

// MARK: - AI Shot Prompt Director

/// Rewrites casual spoken or typed instructions into a structured, reference-bound
/// cinematographic ShotPlan before spending any ElevenLabs video credits.
public enum ShotPromptDirector {
    public static func plan(
        rawInstruction: String,
        model: SeedanceModelTier,
        references: [GenerationReference],
        aspectRatio: AspectRatio,
        durationSeconds: Int,
        resolution: VideoGenResolution,
        generateNativeAudio: Bool,
        elevenLabsVoiceId: String? = nil,
        preset: ShotPromptPreset? = nil,
        isBYOK: Bool = false
    ) -> DirectedShotPlan {
        let trimmed = rawInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        // Infer duration / aspect overrides casually mentioned in speech (e.g., "5 seconds vertical")
        var inferredDuration = durationSeconds
        if let secMatch = lower.range(of: #"\b([3-9]|[12][0-9]|30)\s*(?:s|sec|secs|second|seconds)\b"#, options: .regularExpression) {
            let digits = lower[secMatch].filter(\.isNumber)
            if let parsed = Int(digits) {
                inferredDuration = parsed
            }
        }

        var inferredAspect = aspectRatio
        if lower.contains("vertical") || lower.contains("9:16") || lower.contains("reel") || lower.contains("tiktok") || lower.contains("shorts") {
            inferredAspect = .vertical9x16
        } else if lower.contains("widescreen") || lower.contains("16:9") || lower.contains("landscape") || lower.contains("youtube") {
            inferredAspect = .landscape16x9
        } else if lower.contains("square") || lower.contains("1:1") {
            inferredAspect = .square1x1
        }

        let startRef = references.first(where: { $0.role == .startFrame })
        let endRef = references.first(where: { $0.role == .endFrame })
        let subjectRefs = references.filter { $0.role == .subjectCharacter }
        let styleRefs = references.filter { $0.role == .styleGuide }
        let motionRefs = references.filter { $0.role == .motionClip }
        let voiceRefs = references.filter { $0.role == .voiceOrAudio }

        let camera = detectCameraMotion(lower: lower, preset: preset, hasEndFrame: endRef != nil && model.supportsEndFrame)
        let lighting = detectLightingMood(lower: lower, preset: preset)
        let sfx = detectSFXPrompt(lower: lower, preset: preset)

        // Assemble clean, cinematographic prompt with explicit @reference handle bindings
        var clauses: [String] = []
        if !trimmed.isEmpty {
            clauses.append(trimmed)
        } else if let preset {
            clauses.append("Cinematic shot using \(preset.title.lowercased()) style")
        } else {
            clauses.append("Cinematic high-craft shot with natural physics and fluid motion")
        }

        var boundTags: [String] = []
        if let startRef {
            boundTags.append(startRef.tag)
            if !trimmed.contains(startRef.tag) {
                clauses.append("Begin anchored tightly on \(startRef.tag) (\(startRef.fileName))")
            }
        }
        if let endRef, model.supportsEndFrame {
            boundTags.append(endRef.tag)
            if !trimmed.contains(endRef.tag) {
                clauses.append("transition smoothly and arrive cleanly at \(endRef.tag) (\(endRef.fileName))")
            }
        }
        for ref in subjectRefs {
            boundTags.append(ref.tag)
            if !trimmed.contains(ref.tag) {
                clauses.append("preserve exact subject identity and textures from \(ref.tag)")
            }
        }
        for ref in styleRefs {
            boundTags.append(ref.tag)
            if !trimmed.contains(ref.tag) {
                clauses.append("match color palette, mood, and texture from \(ref.tag)")
            }
        }
        for ref in motionRefs {
            boundTags.append(ref.tag)
            if !trimmed.contains(ref.tag) {
                clauses.append("follow camera and subject motion rhythm of \(ref.tag)")
            }
        }
        for ref in voiceRefs where model.supportsVoiceLock {
            boundTags.append(ref.tag)
        }

        clauses.append("Camera: \(camera)")
        clauses.append("Lighting & look: \(lighting)")
        if generateNativeAudio {
            clauses.append("Synced audio & ambience: \(sfx)")
        }

        let enhanced = clauses.joined(separator: ". ") + "."

        let rawRequest = ShotGenerationRequest(
            model: model,
            rawUserInstruction: trimmed.isEmpty ? (preset?.title ?? "Cinematic AI shot") : trimmed,
            enhancedPrompt: enhanced,
            references: references,
            aspectRatio: inferredAspect,
            durationSeconds: inferredDuration,
            resolution: resolution,
            generateNativeAudio: generateNativeAudio,
            elevenLabsVoiceId: elevenLabsVoiceId?.isEmpty == true ? nil : elevenLabsVoiceId,
            sfxPrompt: sfx,
            cameraMotion: camera,
            lightingMood: lighting
        )

        let (clamped, warnings) = rawRequest.clampedToTier()
        let credits = clamped.model.estimatedCredits(
            durationSeconds: clamped.durationSeconds,
            resolution: clamped.resolution,
            isBYOK: isBYOK
        )

        return DirectedShotPlan(
            request: clamped,
            cameraMotion: camera,
            lightingMood: lighting,
            sfxPrompt: sfx,
            boundReferenceTags: boundTags,
            estimatedCredits: credits,
            warnings: warnings
        )
    }

    /// Merges a spoken or typed revision ("Slower camera, warmer light") onto a prior shot
    /// while keeping all reference frames, model settings, and original subject intact.
    public static func revise(
        previous: ShotGenerationRequest,
        revisionInstruction: String,
        isBYOK: Bool = false
    ) -> DirectedShotPlan {
        let cleanRev = revisionInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = cleanRev.isEmpty
            ? previous.rawUserInstruction
            : "\(previous.rawUserInstruction) — Revision: \(cleanRev)"

        return plan(
            rawInstruction: combined,
            model: previous.model,
            references: previous.references,
            aspectRatio: previous.aspectRatio,
            durationSeconds: previous.durationSeconds,
            resolution: previous.resolution,
            generateNativeAudio: previous.generateNativeAudio,
            elevenLabsVoiceId: previous.elevenLabsVoiceId,
            preset: nil,
            isBYOK: isBYOK
        )
    }

    /// Assigns a unique readable `@handle` for a new reference added to the tray.
    public static func nextReferenceTag(for role: ReferenceRole, existing: [GenerationReference]) -> String {
        let base = role.defaultTagPrefix
        let used = Set(existing.map(\.tag))
        if !used.contains(base) { return base }
        for idx in 2...60 {
            let candidate = "\(base)\(idx)"
            if !used.contains(candidate) { return candidate }
        }
        return "\(base)_\(existing.count + 1)"
    }

    // MARK: - Cinematography Heuristics

    private static func detectCameraMotion(lower: String, preset: ShotPromptPreset?, hasEndFrame: Bool) -> String {
        if lower.contains("slower") || lower.contains("slow motion") {
            return "ultra-smooth slow-motion push-in, gentle stabilization, 35mm cinema lens"
        }
        if lower.contains("dolly") || lower.contains("push in") || lower.contains("push-in") || lower.contains("zoom in") {
            return "slow cinematic dolly push-in, shallow depth of field, subtle parallax"
        }
        if lower.contains("orbit") || lower.contains("spin") || lower.contains("360") || lower.contains("around") {
            return "smooth 180-degree orbital tracking sweep around hero subject"
        }
        if lower.contains("handheld") || lower.contains("documentary") || lower.contains("raw") {
            return "organic handheld documentary framing with subtle natural motion"
        }
        if lower.contains("drone") || lower.contains("aerial") || lower.contains("fly") {
            return "sweeping cinematic aerial glide with steady horizon"
        }
        if lower.contains("pan") || lower.contains("track") || lower.contains("follow") {
            return "fluid lateral tracking pan following main subject motion"
        }
        if let preset { return preset.cameraDirective }
        if hasEndFrame {
            return "continuous morphing camera glide smoothly bridging @frame1 to @end"
        }
        return "controlled cinematic push-in, 35mm cinema lens, natural motion blur"
    }

    private static func detectLightingMood(lower: String, preset: ShotPromptPreset?) -> String {
        if lower.contains("warmer") || lower.contains("golden") || lower.contains("sunset") || lower.contains("amber") {
            return "warm golden-hour tungsten rim light, rich cinematic contrast"
        }
        if lower.contains("neon") || lower.contains("night") || lower.contains("rain") || lower.contains("cyber") {
            return "moody wet-street neon reflections, deep obsidian shadows, cool cyan and lime specular highlights"
        }
        if lower.contains("studio") || lower.contains("clean") || lower.contains("minimal") || lower.contains("product") {
            return "crisp editorial studio softbox lighting with clean specular highlights"
        }
        if lower.contains("moody") || lower.contains("dark") || lower.contains("dramatic") {
            return "high-contrast moody chiaroscuro lighting, soft atmospheric haze"
        }
        if let preset { return preset.lightingDirective }
        return "cinematic natural contrast, rich shadow detail, subtle filmic color grade"
    }

    private static func detectSFXPrompt(lower: String, preset: ShotPromptPreset?) -> String {
        if lower.contains("rain") || lower.contains("wet") || lower.contains("neon") || lower.contains("street") {
            return "night city rain patter on wet asphalt with distant moody ambient synth swell"
        }
        if lower.contains("sneaker") || lower.contains("shoe") || lower.contains("product") || lower.contains("bottle") {
            return "clean tactile product reveal whoosh with warm low-end cinematic boom"
        }
        if lower.contains("ocean") || lower.contains("beach") || lower.contains("water") {
            return "gentle rolling ocean waves and airy coastal breeze ambience"
        }
        if lower.contains("city") || lower.contains("traffic") || lower.contains("urban") {
            return "subtle distant city street atmosphere with clean cinematic transition whoosh"
        }
        if let preset { return preset.sfxHint }
        return "subtle cinematic atmosphere with soft spatial foley matching camera movement"
    }
}
