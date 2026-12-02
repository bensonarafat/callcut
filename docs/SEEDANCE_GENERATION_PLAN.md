# Callcut Studio — Reference-Driven AI Video Generation Plan (Seedance 2.5 & 2.0 via ElevenLabs)

> [!IMPORTANT]
> **Unified ElevenLabs Backbone & "Free" Tier Economics:** Using **ElevenLabs** as Callcut's primary multimodal engine consolidates **Seedance 2.5 / 2.0 video generation**, **Scribe speech-to-text**, **Voice v3/v4 voice locking**, and **SFX generation** under **one API key and one unified credit pool**. Note that ElevenLabs' own Free tier (10k credits) is non-commercial—so offering **"Seedance 2.5 Free"** and **"Seedance 2.0 Free"** to Callcut users means backing your free tier with a commercial ElevenLabs API pool behind a thin Worker proxy (protected by 480p/5s caps, user credit limits, and App Attest anti-abuse) plus an optional **Bring-Your-Own ElevenLabs Key (BYOK)** mode.

---

## 1. Product Experience & Core Flow

**Core Promise:** Build your own team of **AI Agents & Sub-Agents**, drop in reference images or start/end frames, pick **Seedance 2.5 (Free)** or **Seedance 2.0 (Free)** via **ElevenLabs**, speak or type your brief—and **watch your agents' live cursors glide across the screen in real time** as they select references, generate shots, polish captions/branding, and queue posts for 1-tap approval.

### Custom Agents, Sub-Agents & Live On-Screen Cursors (Signature Differentiator)
Instead of hiding AI behind a loading spinner, Callcut turns generation and editing into a **live multiplayer creative studio where your AI team visibly works on the canvas**:

* **User-Created Agents & Sub-Agents:** Users create custom Lead Agents (e.g., *Launch Video Producer*, *Reels Growth Manager*) with custom instructions, brand kits, model defaults (`Seedance 2.5 Free` / `2.0 Free`), and publishing mode (`Approval` vs. `Autopilot`)—and attach specialized **Sub-Agents** that run in parallel:
  * `@Strategist` *(cyan cursor)* — breaks the voice/text brief into shots, hooks, and platform posts.
  * `@SeedanceProducer` *(violet cursor)* — clicks and drags uploaded `@frame1` / `@product` references into Seedance 2.5 / 2.0 jobs via ElevenLabs.
  * `@VoiceAndSFX` *(amber cursor)* — generates ElevenLabs Voice v3/v4 voiceover, Scribe word timestamps, and SFX layers.
  * `@BrandPolisher` *(emerald cursor)* — snaps captions, logo overlays, and CTA badges cleanly onto generated clips.
* **Real Event-Driven Agent Cursors (Not Fake Animations):** Every canvas element (reference frames, shot cards, caption boxes, timeline clips, approval queue slots) registers a semantic `targetId`. As agents call real tools, the engine streams typed `AgentCursorEvent` frames (`agentId`, `color`, `targetId`, `action`, `statusBubble`, `progress`) over SSE/WebSocket—driving smooth spring-animated cursors with name pills, click ripples, drag previews, and live typing.
* **Instant Human Interrupt / Takeover:** Click any card or speak into the Voice Orb mid-run (*"Hey `@SeedanceProducer`, slow the camera and make the lighting warmer"*)—the agent cursor pauses politely, updates its plan, and continues live.

### The 4-Step User Workflow
1. **Upload References / Frames (Drag, Drop, or Snap):**
   * **Frame Mode:** Set a **Start Frame** (Image-to-Video) and optional **End Frame** (First-to-Last Frame transition/interpolation).
   * **Reference Tray:** Attach product photos, character portraits, style frames, short clips, or an **ElevenLabs Voice / Audio reference** for consistent character voice across shots. Each asset gets a clean handle (`@frame1`, `@product`, `@style`, `@voice`).
2. **Pick Your Engine (`Seedance 2.5 Free` vs. `Seedance 2.0 Free`):**
   * Clean segmented toggle right beside the prompt bar so users choose faster/cheaper drafts (`Seedance 2.0` / `2.5 Flash`) vs. maximum realism & multi-reference fidelity (`Seedance 2.5`).
3. **Direct by Voice or Text Prompt:**
   * **Voice:** Hold the mic button and talk naturally (*"Start on my sneaker photo, slow camera push-in through wet neon streets at night, rain reflections, moody soundscape, 5 seconds vertical"*). Transcribed locally via Apple Speech (instant, \$0) or **ElevenLabs Scribe** (high-accuracy noisy audio & multi-speaker timestamps).
   * **Text:** Type casually or click quick camera/mood chips (`Slow Dolly In`, `Product Hero Spin`, `Handheld Documentary`, `First → Last Morph`).
   * **AI Prompt Director (Automatic Polish):** Before spending ElevenLabs credits, Callcut's provider-agnostic `CallcutAIDirector` rewrites raw speech into a structured cinematographic prompt, binds `@reference` handles, and displays a clean editable **Shot Plan Card** with estimated credit cost.
4. **Generate, Voice-Revise & Edit:**
   * Async progress card with live status + local cached `.mp4` saved in `.callcut/generated/`.
   * One-click actions on every take: **Voice-Revise** (*"Slower camera, warmer light"*), **Add ElevenLabs SFX / Voiceover**, **Extend Shot**, **Re-render 1080p (Pro)**, or **Send to Callcut Timeline** (auto-captions, zooms, cuts, `.fcpxml` export).

---

## 2. Model Picker & Tier Guardrails (`Seedance 2.0` vs. `Seedance 2.5` on ElevenLabs)

| Capability | Seedance 2.0 (Free) | Seedance 2.5 (Free) | Seedance 2.5 (Pro / BYOK) |
| :--- | :--- | :--- | :--- |
| **Underlying Route** | ElevenLabs Seedance 2.0 / Fast | ElevenLabs Seedance 2.5 Flash / 480p draft | ElevenLabs Seedance 2.5 Full |
| **Best For** | Fast drafts, quick B-roll, rapid prompt testing | High-realism hero shots, Start→End frame transitions, tighter reference lock | Final client deliverables, long continuous shots, heavy brand consistency |
| **Resolution Cap** | 480p (or 720p fast) | 480p draft preview | 720p / 1080p |
| **Duration Options** | 4s / 5s | 5s | 5s – 30s continuous single-pass |
| **Reference Inputs** | Start Frame + up to 2 ref images | Start + End Frame, or up to 4 multimodal refs | Up to 50 multimodal refs (images, clips, audio/voice) |
| **Audio & Voice** | Optional native SFX / ElevenLabs SFX | Native synced audio + ElevenLabs Voice Lock | Full ElevenLabs v3/v4 Voice Lock + looping SFX + multilingual audio |
| **User Credit Cost** | 1x Callcut credits (e.g., 5 credits / 5s) | 2x Callcut credits (e.g., 10 credits / 5s) | Pro monthly credit pool or BYOK ElevenLabs key (0 app credits) |

> [!TIP]
> **Why ElevenLabs Supercharges Callcut:** Because ElevenLabs exposes **Seedance 2.5 / 2.0**, **Scribe STT**, **Voice v3/v4**, and **looping SFX** under one account, creators get studio-grade voice continuity across multi-shot Seedance clips plus custom sound design—without you maintaining 4 separate billing integrations.

---

## 3. Technical Architecture (Apple Native + ElevenLabs Unified Backbone)

Built directly onto our existing Swift 6 monorepo (`CallcutCore`, `CallcutAIDirector`, `CallcutMediaEngine`, `CallcutMac`) plus a thin Cloudflare Worker proxy that secures your commercial ElevenLabs API key and enforces per-user free credit limits.

### System Architecture

```mermaid
flowchart TD
    subgraph Client["Callcut Client (macOS + iOS)"]
        UI["Generate Studio UI (Reference Tray + Model Picker + Voice Orb)"]
        Voice["Voice Input (Apple Speech Local / ElevenLabs Scribe)"]
        PromptDir["CallcutAIDirector (Provider-Agnostic Speech -> ShotSpec)"]
        VideoGen["CallcutVideoGen Package (Provider-Agnostic Client + Local Cache)"]
        Editor["CallcutCore + CallcutMediaEngine (Timeline, Captions, Export)"]
    end

    subgraph Backend["Thin Serverless Proxy (Cloudflare Workers + R2 + D1)"]
        Auth["Auth + App Attest Anti-Abuse + Credit Ledger"]
        R2["R2 Temp Reference Bucket (Signed Upload URLs, 24h TTL)"]
        Router["ElevenLabs Unified Media Proxy"]
    end

    subgraph ElevenLabs["ElevenLabs Platform (Single Credit Pool)"]
        ELVideo["Image & Video API (Seedance 2.5 / 2.5 Flash / 2.0)"]
        ELScribe["Scribe STT (Word Timestamps + Diarization)"]
        ELVoice["Voice v3/v4 (Voice Locking + Narration)"]
        ELSFX["Sound Effects API (Foley + Seamless Loops)"]
    end

    UI --> Voice
    Voice --> PromptDir
    UI --> PromptDir
    PromptDir --> VideoGen
    VideoGen -->|"1. Reserve Credits & Get Upload URL"| Auth
    VideoGen -->|"2. Upload Compressed Reference Frames"| R2
    VideoGen -->|"3. Submit Seedance 2.0 / 2.5 Job"| Router
    Auth --> Router
    Router --> ELVideo
    Router --> ELScribe
    Router --> ELVoice
    Router --> ELSFX
    VideoGen -->|"4. Poll / Webhook -> Cache in .callcut/generated/"| Editor
```

### Voice-to-Seedance Sequence (via ElevenLabs)

```mermaid
sequenceDiagram
    participant User as Creator
    participant App as Callcut App (Mac/iOS)
    participant Dir as CallcutAIDirector
    participant Proxy as Callcut Worker Proxy
    participant EL as ElevenLabs API (Seedance + SFX)

    User->>App: Uploads Start/End Frames or Refs & selects "Seedance 2.5 Free"
    User->>App: Holds Voice Orb and describes desired video
    App->>Dir: Sends speech transcript + reference tags (@frame1, @product, @voice)
    Dir-->>App: Returns structured ShotSpec + estimated credit cost
    User->>App: Reviews ShotSpec (or Auto-Go) and clicks Generate
    App->>Proxy: Checks user credit balance & uploads resized refs to R2
    Proxy->>EL: Submits async Seedance 2.5 / 2.0 job with reference URLs
    EL-->>Proxy: Job status updates (queued -> processing -> completed)
    Proxy-->>App: Returns signed MP4 URL (finalizes credit deduction only on success)
    App->>App: Caches video locally & opens inline preview + "Send to Timeline"
```

---

## 4. Shared Swift Package Design (`Packages/CallcutVideoGen`)

Supports both **macOS 15+** and **iOS 18+**, cleanly separated so `CallcutMac` and `CallcutiOS` share 100% of generation, polling, and local caching logic:

### Core Models
```swift
public enum SeedanceModelTier: String, Codable, Sendable, CaseIterable {
    case seedance2_0Free   // Fast drafts (480p/720p, <=5s, <=2 refs)
    case seedance2_5Free   // High-realism drafts (480p, <=5s, Start/End or <=4 refs)
    case seedance2_5Pro    // Full 1080p, 5s–30s, up to 50 multimodal refs
}

public enum ReferenceRole: String, Codable, Sendable {
    case startFrame        // First-frame lock (Image-to-Video)
    case endFrame          // Last-frame target (First-to-Last interpolation)
    case subjectCharacter  // Product / character identity lock
    case styleGuide        // Visual mood / color / lighting reference
    case motionClip        // Reference video motion (Seedance 2.5)
    case voiceOrAudio      // ElevenLabs voice lock / audio reference
}

public struct GenerationReference: Codable, Sendable, Identifiable {
    public let id: UUID
    public var tag: String          // "@frame1", "@end", "@product", "@voice"
    public var role: ReferenceRole
    public var localURL: URL
    public var remoteURL: URL?
}

public struct ShotGenerationRequest: Codable, Sendable {
    public var model: SeedanceModelTier
    public var rawUserInstruction: String
    public var enhancedPrompt: String
    public var references: [GenerationReference]
    public var aspectRatio: AspectRatio
    public var durationSeconds: Int // Clamped by tier (Free <= 5s, Pro <= 30s)
    public var resolution: VideoGenResolution // .p480, .p720, .p1080
    public var generateNativeAudio: Bool
    public var elevenLabsVoiceId: String?
}
```

### Provider Implementations (`VideoGenerationProvider` Protocol)
1. **`ElevenLabsVideoGenProvider` (Primary — Direct / BYOK):** Calls ElevenLabs' Image & Video endpoints (`xi-api-key` header) for Seedance 2.0, Seedance 2.5 Flash, and Seedance 2.5 Full, plus optional ElevenLabs SFX/Voice helpers.
2. **`CallcutProxyVideoGenProvider` (Production Free/Pro Users):** Routes through your Cloudflare Worker so your commercial ElevenLabs API key never ships inside the app binary.
3. **`MockLocalVideoGenProvider` (Offline Dev & Automated Tests):** Generates instant synthetic `.mp4`/`.mov` previews locally with zero ElevenLabs credit spend.

*(Bonus integration in `CallcutTranscription`: add `ElevenLabsScribeTranscriptionEngine` conforming to our existing `TranscriptionEngine` protocol so users can switch between local Apple Speech and ElevenLabs Scribe for studio-grade diarization + word timestamps!)*

---

## 5. Free-Tier Sustainability & Anti-Abuse Controls

1. **Pre-Flight Credit Estimate + Refund-on-Failure:** Show exact credit cost before clicking Generate, reserve credits on submit, and automatically refund if a job fails or times out.
2. **Sign-in + Apple App Attest:** Gate `Seedance 2.0 Free` / `Seedance 2.5 Free` behind authenticated accounts + Apple `App Attest` to prevent scripted abuse.
3. **Smart Free Allowance:** e.g., **20 starter credits** on signup (4× `Seedance 2.0 Free` 5s drafts or 2× `Seedance 2.5 Free` 5s drafts) + optional small daily trickle capped at 10 banked credits.
4. **Daily Spend Circuit Breaker:** Hard daily credit cap in your Cloudflare Worker (e.g., pause free-tier queue cleanly if a viral launch spikes spend beyond your daily ceiling).
5. **1080p Upsell & BYOK Escape Hatch:** Free tier renders crisp 480p/5s previews; clicking **"Render Final in 1080p"** or **">5s Shot"** prompts Pro upgrade—or lets power users paste their own **ElevenLabs API key** directly in Settings.

---

## 6. Phased Implementation Roadmap (4 Milestones)

| Phase | Scope | Deliverables |
| :--- | :--- | :--- |
| **Phase 1: `CallcutVideoGen` (ElevenLabs Primary) + Prompt Director** | Shared Swift package (macOS + iOS) | `SeedanceModelTier` (`2.0 Free`, `2.5 Free`, `2.5 Pro`), `GenerationReference` roles (`startFrame`, `endFrame`, `subject`, `style`, `voiceOrAudio`), Voice/Text → `ShotSpec` prompt enhancer, `ElevenLabsVideoGenProvider`, `CallcutProxyVideoGenProvider`, `MockLocalVideoGenProvider`, `ElevenLabsScribeTranscriptionEngine`, local cache, and full unit tests. |
| **Phase 2: Generate Studio UI in `CallcutMac`** | Native SwiftUI Studio tab | Drag-and-drop **Reference & Frame Tray** (Start Frame, End Frame, Multi-Ref slots with thumbnails & `@tags`), **`Seedance 2.5 Free` / `Seedance 2.0 Free` segmented switcher**, **Voice Orb + Text Prompt bar**, editable Shot Plan card, ElevenLabs Settings (Proxy vs. BYOK API key), live job queue, local Take Gallery, and 1-click **"Send to Editor Timeline"**. |
| **Phase 3: Thin ElevenLabs Free-Tier Proxy (`Backend/`)** | Cloudflare Workers + R2 + D1 | Presigned 24h R2 reference uploads, auth + free credit ledger, refund-on-failure, daily spend circuit breaker, and secure ElevenLabs Seedance/Scribe/SFX routing. |
| **Phase 4: `CallcutiOS` Mobile Voice-to-Seedance Studio** | Native iOS 18+ app | Snap photo or pick from Photos as Start Frame → hold Thumb Voice Orb → pick `Seedance 2.5 Free` / `2.0 Free` → generate, share to Reels/TikTok, or hand off `.callcut` project to Mac. |
