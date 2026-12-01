# Callcut

Local-first, voice- and text-directed AI video editor for **macOS** and **iOS**.

## Architecture

Callcut is structured as a **Swift 6 multi-platform monorepo** where all core editing, transcription, media compositing, and AI direction logic lives in shared Swift Packages targeting both **macOS 15+** and **iOS 18+**.

- `Packages/CallcutCore` — Non-destructive Edit Decision List (EDL), word-ID timeline compiler, validated `TimelinePatch` engine, Undo/Redo stack, and `.callcut` project bundle persistence.
- `Packages/CallcutTranscription` — Local `Speech` / WhisperKit-ready transcription protocol, audio RMS silence detector (`AVAssetReader`), filler-word detector, and repeated-take clusterer.
- `Packages/CallcutMediaEngine` — `AVFoundation` non-destructive composition builder (with 20ms equal-power audio crossfades), CoreImage/Metal real-time frame compositor (smooth spring zooms, 16:9 ↔ 9:16 face-tracked reframing, captions, callouts), `Vision` face tracker, hardware MP4 exporter, and Final Cut Pro XML (`.fcpxml`) exporter.
- `Packages/CallcutAIDirector` — **Provider-agnostic** AI Director (`Gemini`, `OpenAI`-compatible, `Anthropic Claude`, and an offline `HeuristicLocalDirector` for zero-key local testing), word-ID context packer, and strict JSON patch guardrails.
- `Packages/CallcutDesignSystem` — Shared SwiftUI theme tokens, style presets, interactive word transcript view, minimalist timeline strip, and Voice Director orb.
- `Apps/CallcutMac` — macOS SwiftUI studio app (Phase 1 & 2). iOS app (`Apps/CallcutiOS`) plugs into the same 5 packages in Phase 3.

## Quick Start

```bash
# Run all unit & integration tests
swift test

# Build & launch the macOS app
swift run CallcutMac
```

You can also open `Package.swift` directly in Xcode to build and run `CallcutMac` with full SwiftUI previews and debugging.

## Documentation

See [docs/MVP_SPEC_AND_ARCHITECTURE.md](docs/MVP_SPEC_AND_ARCHITECTURE.md) for the full product spec, UX flows, pricing, and 12-week roadmap.
