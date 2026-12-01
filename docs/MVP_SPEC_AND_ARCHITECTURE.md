# Callcut — MVP Product Spec & Technical Architecture (macOS + iOS)

> [!NOTE]
> **Brand Positioning:** **Callcut** pairs naturally with the app's flagship feature—**Live Voice Director** (literally calling *"Cut!"* and directing edits by voice while watching playback)—while steering clear of Apple's *Final Cut* trademark. Still run a standard USPTO/App Store clearance check before public launch.

---

## 1. Product Vision & Positioning

**One-liner:** Callcut is a local-first, voice- and text-directed AI video editor for **macOS and iOS** that turns raw talking-head creator footage into crisp, studio-paced videos in minutes—without sluggish cloud uploads, timeline drudgery, or CapCut bloat.

### Why Mac + iOS Native Together Wins
Most creators shoot on **iPhone** and edit on **Mac** (or quickly on their phone). Existing tools force painful trade-offs:
* **CapCut** locks basic features behind aggressive subscriptions, pushes spammy templates, and still demands hours of manual timeline dragging.
* **Web AI editors (Descript, ChatCut, Kapwing)** choke on 4GB 4K uploads and incur high cloud GPU rendering costs that erode margins.

**Callcut's unfair advantages:**
1. **Zero-Upload Local Processing:** Footage stays on Apple Silicon (iPhone / Mac). Local Whisper transcription + hardware `Metal`/`VideoToolbox` exports mean instant 4K playback, offline reliability, and ~85–90% gross margins.
2. **Live Voice Director Mode:** Instead of typing brittle timestamps into a chat box, creators watch playback at 1.5x–2x, hold a button, and speak edits like a human editor is sitting beside them.
3. **Seamless iPhone ↔ Mac Handoff:** Shoot or start a quick rough cut on iPhone, then open the tiny `.callcut` JSON project on Mac for long-form polish and `.fcpxml` export.
4. **Tasteful Default Aesthetics:** Curated, clean editorial/YouTube motion presets—never cheesy spam-captions.

### Target Customer (v1 ICP)
* Solo founders, YouTubers, educators, coaches, and short-form creators who record **1–30 minute talking-head videos** (often with multiple retakes and pauses) and publish weekly to YouTube, X, LinkedIn, Reels, TikTok, or Shorts.

### Explicit v1 Non-Goals (Scope Guardrails)
* No complex VFX, node compositing, green-screen keying, or 8-angle multicam sync.
* No generative AI raw video synthesis (Callcut edits *real footage* cleanly).
* No cloud video hosting platform, social feed, or public template marketplace.

---

## 2. Core User Journey & Feature Scope

### The 5-Minute Creator Loop
1. **Import:** Drag raw `.mov`/`.mp4` onto Callcut (Mac) or pick from Photos / record in-app (iOS).
2. **Auto-Analyze (Local):** Within seconds, Callcut transcribes every word with millisecond boundaries, flags silences/fillers (`um`, `uh`), and clusters repeated retakes.
3. **Magic Rough Cut (1 Click):** Removes dead air, filler words, and aborted takes—keeping the cleanest complete take of each line.
4. **Direct the Edit (Text or Live Voice):**
   * *Transcript Edit:* Delete text to cut video; reorder paragraphs to restructure the story.
   * *Text Prompt:* *"Tighten pacing, add subtle 112% punch-in zooms on key insights, pop up bold stat callouts, and apply Founder Minimal captions."*
   * *Live Voice Director:* Play video at 1.5x, hold Space (Mac) or the Thumb Mic (iOS), and say: *"Cut that last sentence"*, *"Zoom in 120% here"*, *"Pop up text '\$50k MRR'"*, or *"Save this 40-second part as a Short."*
5. **Export:** Instant hardware-accelerated 16:9 or smart-reframed 9:16 MP4—plus `.fcpxml` on Mac for pro editors finishing in Final Cut Pro or DaVinci Resolve.

### Feature Prioritization Matrix

| Priority | Feature | macOS | iOS | Notes |
| :--- | :--- | :---: | :---: | :--- |
| **P0 (MVP)** | Local media import (`H.264`, `HEVC`, `ProRes`) + waveform/proxies | Yes | Yes | Background 720p editing proxy for 4K ProRes |
| **P0 (MVP)** | On-device word-level transcription (`WhisperKit`) + silence/filler map | Yes | Yes | Runs locally on Apple Neural Engine |
| **P0 (MVP)** | Interactive transcript editor (click to seek, delete text = cut clip) | Yes | Yes | Non-destructive EDL with full Undo/Redo |
| **P0 (MVP)** | 1-click "Magic Cleanup" (silences, fillers, bad repeated takes) | Yes | Yes | Adjustable tightness (`Relaxed` / `Snappy` / `Tight`) |
| **P0 (MVP)** | AI Director — Text Prompt editing (full video or selected range) | Yes | Yes | Emits validated word-ID JSON patches |
| **P0 (MVP)** | AI Director — **Live Voice Director** (hold-to-speak during playback) | Yes | Yes | Captures exact playhead + surrounding word context |
| **P0 (MVP)** | 4 curated tasteful Style Presets (captions, zooms, callout cards) | Yes | Yes | *Editorial Clean*, *Founder Minimal*, *Keynote*, *Bold Short* |
| **P0 (MVP)** | Real-time `Metal` preview + smart 16:9 ↔ 9:16 face-tracked reframe | Yes | Yes | Uses Apple `Vision` face centroid smoothing |
| **P0 (MVP)** | Hardware `VideoToolbox` MP4 export + `.fcpxml` timeline export | Yes | MP4 only | `.fcpxml` on Mac builds immediate pro trust |
| **P1 (Fast Follow)** | iCloud Drive / CloudKit `.callcut` project sync (iPhone ↔ Mac) | Yes | Yes | Syncs lightweight JSON + optional proxy |
| **P1 (Fast Follow)** | Auto Short/Clip Extractor (*"Find 3 viral hooks from this video"*) | Yes | Yes | Creates child timelines from one master clip |
| **P1 (Fast Follow)** | Background music auto-ducking + local Voice Isolation | Yes | Yes | `AVAudioEngine` / Apple Voice Isolation |
| **P1 (Fast Follow)** | Smart B-Roll / Screenshot insertion via voice or prompt | Yes | Yes | Drop folder of assets or screenshots |

---

## 3. Technical Architecture (Shared-Core Apple Native)

Callcut is architected as a **Swift 6 multi-platform monorepo** where **~85–90% of the code lives in shared Swift Packages** used identically by macOS (15+) and iOS (18+). Only the outer UI chrome and OS-specific integrations diverge.

### High-Level System Architecture

```mermaid
flowchart TD
    subgraph UI["Platform UI Shells (SwiftUI)"]
        MacApp["CallcutMac (Multi-Pane Studio, Shortcuts, FCPXML)"]
        iOSApp["CallcutiOS (Vertical Player, Thumb Mic, Photos Import)"]
    end

    subgraph Shared["Shared Swift 6 Packages (macOS + iOS)"]
        Design["CallcutDesignSystem (Scrubber, Waveforms, Style Tokens)"]
        Core["CallcutCore (EDL Data Model, Word-ID Resolver, Undo Stack)"]
        Transcribe["CallcutTranscription (WhisperKit CoreML + VAD + Take Clusterer)"]
        Media["CallcutMediaEngine (AVFoundation + Metal Compositor + Vision Reframe)"]
        Director["CallcutAIDirector (Context Packer + JSON Patch Validator)"]
    end

    subgraph Cloud["Thin Stateless Backend (Cloudflare Workers / FastAPI)"]
        API["Auth + Entitlements (StoreKit 2 / Stripe) + LLM Proxy"]
        LLM["Frontier LLM (Fast Model for Voice / Deep Model for Full Cuts)"]
    end

    MacApp --> Design
    iOSApp --> Design
    MacApp --> Core
    iOSApp --> Core
    MacApp --> Media
    iOSApp --> Media
    MacApp --> Director
    iOSApp --> Director

    Transcribe --> Core
    Director --> Core
    Core --> Media
    Director -->|"Transcript Window + Prompt Only (No Video)"| API
    API --> LLM
```

> [!TIP]
> **Why This Architecture Scales Cheaply:** Raw video **never touches your servers**. Only compact JSON word transcripts (a 15-minute video is ~15KB of text) and optional tiny JPEG keyframes go to the LLM proxy. Your marginal cost per edited video stays under a few cents.

---

### Core Engineering Insight: Word-ID Timeline Patching

Never ask an LLM to output floating-point timestamps like `cut(14.382, 18.910)`—LLMs are poor at time arithmetic and frequently chop mid-syllable.

Instead, `CallcutCore` assigns every transcribed word a stable ID (`w_0001`, `w_0002`, ...) mapped to exact local millisecond boundaries. The AI Director only outputs **deterministic, schema-validated `TimelinePatch` operations referencing word IDs**:

```json
{
  "summary": "Removed repeated take, added 115% emphasis zoom, and popped up metric callout",
  "operations": [
    {
      "op": "deleteWordRange",
      "startWordId": "w_0142",
      "endWordId": "w_0158",
      "reason": "Aborted repeated take"
    },
    {
      "op": "addZoom",
      "startWordId": "w_0162",
      "endWordId": "w_0174",
      "scale": 1.15,
      "easing": "springSmooth"
    },
    {
      "op": "addCallout",
      "atWordId": "w_0166",
      "durationWords": 4,
      "text": "$50k MRR",
      "style": "statBadge"
    }
  ]
}
```

`CallcutCore` resolves word IDs to millisecond spans, adds smart padding (e.g., 35–60ms breath preservation), inserts automatic **20ms equal-power audio crossfades** at every splice to prevent audio clicks, and pushes the patch onto an atomic Undo/Redo stack.

---

### Live Voice Director Real-Time Loop

Target end-to-end latency: **under 1.5 seconds** from releasing the mic button to seeing the edit live in the preview.

```mermaid
sequenceDiagram
    participant User as Creator
    participant UI as SwiftUI Player
    participant STT as Local Fast STT
    participant Dir as CallcutAIDirector
    participant Core as CallcutCore (EDL)
    participant Metal as Metal Preview Engine

    User->>UI: Holds Space / Thumb Mic during playback
    UI->>UI: Captures playheadWordId & ducks preview audio
    User->>STT: Speaks "Cut that last sentence and zoom in here"
    User->>UI: Releases button
    STT-->>Dir: Command text (~250ms on-device)
    Dir->>Dir: Packs command + playheadWordId + +-30s transcript window
    Dir-->>Core: Validated TimelinePatch (~700ms via fast LLM)
    Core->>Core: Resolves word IDs -> ms spans + records Undo checkpoint
    Core->>Metal: Rebuilds lightweight AVComposition + Metal uniforms
    Metal-->>User: Plays updated cut + shows Undo toast
```

---

### Detailed Package & Engine Design

#### 1. `CallcutCore` (Project & EDL Engine)
* **Bundle format (`.callcut` package directory):**
  * `project.json` — Versioned EDL schema (clips, cuts, zooms, captions, callouts, style preset, aspect ratio).
  * `transcript.json` — Word-level timings, speaker labels, pause spans, take clusters.
  * `media_refs.json` — Security-scoped bookmarks (macOS) / Photos `localIdentifier` (iOS) + SHA-256 fingerprint for relinking across devices.
* **Pure functional state transitions:** Every edit (manual click, transcript delete, text prompt, or voice command) flows through a single `TimelineCommand` reducer so Undo/Redo (`Cmd+Z` / shake-or-button on iOS) is 100% consistent.

#### 2. `CallcutMediaEngine` (Playback, Compositing & Export)
* **Playback:** `AVPlayer` driving an `AVMutableComposition` (for frame-accurate non-destructive cuts + `AVMutableAudioMix` 20ms crossfades) paired with a custom `AVVideoCompositing` class backed by **Metal**.
* **Metal Compositor Pipeline (60fps real-time on Mac & iPhone):**
  1. Source frame texture (`CVMetalTextureCache` zero-copy GPU path from `CVPixelBuffer`).
  2. Transform pass: smooth spring-interpolated camera zoom + face-centered 9:16 crop pan (`VNDetectFaceRectanglesRequest` pre-pass smoothed with a Kalman/low-pass filter so framing never jitters).
  3. Overlay pass: crisp CoreText/Metal-rendered kinetic captions, stat callout badges, and subtle background/frame styles.
* **Export:** Same Metal compositor plugged into `AVAssetReader` + `AVAssetWriter` (`VideoToolbox` hardware HEVC/H.264) guaranteeing **100% WYSIWYG parity** between preview and exported MP4.
* **Pro Interop (macOS):** Clean `FCPXMLExporter` mapping cuts, clip boundaries, and markers to FCPXML v1.11 for Final Cut Pro / DaVinci Resolve.

#### 3. `CallcutTranscription` (On-Device Intelligence)
* **`WhisperKit` (CoreML)** running `distil-whisper` / `large-v3-turbo` quantized models on Apple Neural Engine (macOS & iPhone 15 Pro+ / iPhone 16+) with an automatic smaller model fallback (`base.en` / `small`) on older iPhones.
* **VAD + Take Detection:** Computes RMS energy envelopes locally to identify dead air accurately down to 10ms, plus local embedding/Levenshtein similarity across consecutive sentences to detect false starts (*"Hey guys, today I want to... [pause] Hey guys, today we're breaking down..."*).

#### 4. `CallcutAIDirector` (Dual-Tier Model Routing)
* **Tier 1 (Ultra-Fast / Live Voice Director):** Low-latency frontier model (e.g., Gemini Flash / Claude Haiku class) given only the local ±30s transcript window + playhead word ID → responds in <1s.
* **Tier 2 (Deep / Full-Video Polish):** Stronger reasoning model (e.g., Gemini Pro / Claude Sonnet class) for whole-video passes (*"Find all bad takes across this 20-minute talk, cut fluff, structure the best 8-minute narrative, and suggest 3 viral vertical clips"*).
* **Deterministic Guardrails:** Strict JSON Schema output + post-validation (verifies all referenced `wordId`s exist, prevents overlapping invalid zooms, clamps zoom scales to tasteful bounds like `1.05x–1.35x`).

#### 5. Repository Folder Structure

```text
callcut/
├── Package.swift                      # Shared Swift Packages workspace
├── Packages/
│   ├── CallcutCore/                   # EDL models, reducer, Undo stack, .callcut storage
│   ├── CallcutTranscription/          # WhisperKit wrapper, VAD, filler & take detector
│   ├── CallcutMediaEngine/            # AVFoundation, Metal compositor, Vision face-track, FCPXML
│   ├── CallcutAIDirector/             # Prompt templates, JSON patch schema, API client
│   └── CallcutDesignSystem/           # Shared SwiftUI views, StylePresets, waveforms
├── Apps/
│   ├── CallcutMac/                    # macOS 15+ SwiftUI app target
│   └── CallcutiOS/                    # iOS 18+ SwiftUI app target
├── Backend/                           # Cloudflare Workers (Auth, Billing sync, LLM proxy)
└── docs/
    └── MVP_SPEC_AND_ARCHITECTURE.md
```

---

## 4. Platform-Specific UX Design

### macOS Studio (`CallcutMac`)
* **3-Zone Layout (Zero Clutter):**
  * **Left (Transcript & AI Director):** Clean editable script (like Notion) at the top + Text Prompt bar & Voice Director button docked at the bottom.
  * **Center-Right (Live Metal Preview):** Crisp 16:9 / 9:16 toggleable player, style preset switcher pills, and Export button.
  * **Bottom (Minimal Visual Strip):** Clean single-lane clip + audio waveform + colored markers for zooms/callouts (no intimidating 12-track Premiere maze).
* **Power Shortcuts:** `Space` play/pause, `Hold V` (or `Option+Space`) Live Voice Director, `Delete` cut selected words, `Cmd+Z` undo any AI pass, `Cmd+E` export.

### iOS Companion & Mobile Editor (`CallcutiOS`)
* **Thumb-First Vertical Flow:**
  * Top 55%: Real-time 9:16 Metal preview player.
  * Middle 30%: Scrollable auto-synced transcript strip (tap word to seek, swipe phrase to cut).
  * Bottom 15%: **Big centered Hold-to-Direct Voice Orb** flanked by Style Preset picker and 1-Tap Export / Share to Reels & TikTok.
* **Handoff:** "Continue on Mac" saves the `.callcut` bundle to iCloud Drive so it appears immediately on desktop.

---

## 5. Monetization, Pricing & Unit Economics

### Pricing Model (Universal Mac + iOS Subscription)
* **Free Tier:** Full local editing + 3 exports/month at 1080p (clean, **no giant CapCut watermark** so organic exports showcase Callcut's taste).
* **Callcut Pro — \$19/month or \$149/year:** Unlimited 4K exports, unlimited Live Voice & Text Director passes, all Style Presets, 16:9 ↔ 9:16 auto-reframe, `.fcpxml` export, and **both Mac & iOS apps included** under one account.
* **Optional Early-Bird Launch Pass — \$149–\$199 one-time (first 200 founders/creators):** Includes lifetime app updates + generous monthly AI token cap (or Bring-Your-Own-API-Key) to fund initial momentum.

### Billing & Distribution Strategy
* **iOS:** Apple App Store (`StoreKit 2` + RevenueCat for unified cross-platform entitlements).
* **macOS:** Distribute **direct notarized DMG** (with Sparkle auto-updates + Stripe/Paddle checkout to avoid the 30% App Store fee on desktop) *and* optionally Mac App Store for discoverability.

### Unit Economics Check (Per Active Pro User / Month)
* Assume 20 edited videos/month × (1 full-video deep pass + 15 voice commands) ≈ ~\$0.40–\$1.20/month in LLM API cost.
* Video storage & rendering cost: **\$0.00** (100% local on user's Mac/iPhone).
* Estimated gross margin: **85–92%** (after Stripe/Apple fees).

---

## 6. Phased MVP Build Roadmap (10–12 Weeks)

| Phase | Timeline | Milestone & Exit Criteria |
| :--- | :--- | :--- |
| **Phase 1: Core Engine + Mac Prototype** | Weeks 1–3 | Swift Package monorepo set up; `CallcutCore` EDL + Undo; `WhisperKit` local transcription; `AVFoundation` non-destructive cutting with 20ms audio crossfades; basic Metal preview & MP4 export on Mac. **Exit:** Delete words in transcript → export clean MP4 cleanly with zero audio pops. |
| **Phase 2: AI Director + Taste Presets** | Weeks 4–6 | Thin LLM proxy backend; word-ID JSON patch validator; Magic Cleanup (silences, fillers, bad takes); Text Prompt bar + **Live Voice Director**; 4 curated Metal caption/zoom/callout presets; `.fcpxml` exporter. **Exit:** Edit a messy 5-minute raw clip into a publish-ready video in <2 minutes using voice + text. |
| **Phase 3: iOS App + Ecosystem Magic** | Weeks 7–9 | `CallcutiOS` reusing shared packages; Photos/Camera import; Thumb-First Voice Director UI; Vision face-tracked 9:16 reframe; iCloud `.callcut` handoff between iPhone and Mac. **Exit:** Record on iPhone → voice-edit → export 9:16 Reel or open on Mac seamlessly. |
| **Phase 4: Polish, Billing & Creator Beta** | Weeks 10–12 | StoreKit 2 + Stripe/RevenueCat licensing; Sparkle auto-updater + DMG notarization (Mac); TestFlight beta with 20 creators; launch demo video filmed and edited 100% inside Callcut. |

---

## 7. Key Risks & Mitigations

| Risk | Severity | Mitigation |
| :--- | :---: | :--- |
| **AI edits feel robotic or over-edited** | High | Enforce strict conservative bounds in `CallcutAIDirector` (subtle `1.08x–1.20x` zooms, clean typography, breath padding) and make every AI pass 1-click undoable. |
| **Memory pressure on older iPhones with 4K video** | Medium | Auto-generate lightweight 720p HEVC proxies for live editing; stream full 4K frames through zero-copy `CVMetalTextureCache` only during final export. |
| **Voice Director latency feels sluggish (>2.5s)** | Medium | Run command transcription locally on-device + send minimal ±30s word window to a fast streaming model + show immediate optimistic status feedback. |
| **Domain / App Store name clearance** | Low | Verify `callcut.app` / `callcut.ai` / `getcallcut.com` and App Store Connect bundle name availability before publishing. |
