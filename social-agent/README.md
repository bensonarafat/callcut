# Callcut Social Agent — Web SaaS & Mobile-First PWA

Always-on **AI Social Media Content Manager** built with **Next.js 15**, **React 19**, **TypeScript**, **Tailwind CSS**, **ElevenLabs Unified Backbone** (`Seedance 2.5 / 2.0`, `Scribe STT`, `Voice v3/v4`, `SFX`), **Deterministic FFmpeg + ImageMagick Brand Polish**, and **Live Multiplayer On-Screen Agent Cursors**.

## Quick Start (Zero-Setup Local-First Mode)

Runs completely out of the box with zero external API keys required (local SQLite WAL database in `.data/callcut-social.db`, local FFmpeg real `.mp4` video synthesis + deterministic caption/logo/`-14 LUFS` polish, and sandbox social publisher):

```bash
cd social-agent
npm install
npm run dev
```

Open `http://localhost:3000`.

## Plugging in Live Cloud Providers

Open the **Settings** modal (gear icon in top-right) or copy `.env.example` to `.env.local`:

- **ElevenLabs Unified Engine**: Choose `ElevenLabs BYOK` (enter `xi-api-key`) or `Callcut Worker Proxy` (point to `../Backend/elevenlabs-proxy`).
- **Provider-Agnostic LLM Director**: Switch between `Local Director`, `Gemini`, `Anthropic Claude`, or `OpenAI`.
- **Unified Social Publishing Layer**: Connect `Late`, `Ayrshare`, or `Postiz` for Instagram, TikTok, YouTube Shorts, LinkedIn, and X.
- **Database & Storage**: Production PostgreSQL Drizzle schema is in `src/server/db/schema.ts` (`drizzle.config.ts`), mirrored 1:1 by the local SQLite store in `src/server/db/sqlite-store.ts`.

## Core Capabilities Included

1. **Live Multiplayer Agent Cursor Studio** — Real SSE-driven `AgentCursorEvent` spring-animated cursors (`@Strategist`, `@SeedanceProducer`, `@VoiceAndSFX`, `@BrandPolisher`, `@Publisher`), live word-streamed captions, drag-and-drop reference grabs, **Human-in-the-Loop Takeover** (`Pause`/`Redirect`), and **Replay Last Run**.
2. **1-Tap Approval Queue & No-Login Client Links** — Playable polished `.mp4` previews, Approve & Schedule, Voice/Text Revise (compounding into Brand Memory), Regenerate, Upgrade 480p → 1080p Final, Publish Now, and shareable `/approve/[token]` agency links.
3. **On-Demand Creative Studio** — Start/End Frame + Multi-Ref Tray, `Seedance 2.5 Free` / `2.0 Free` / `2.5 Pro` / `AI Image` switcher, Voice Orb, editable AI Shot Plan Card with pre-flight credit estimation.
4. **Weekly Strategy & Calendar** — 7-day interactive grid with per-channel `Approval` / `Hybrid` / `Autopilot` rules.
5. **Brand Brain & Reference Vault** — Instant website URL auto-extraction, Reference Asset uploads (`@tags`), Compounding Brand Memory, and Social Channel controls.
6. **Custom Agent & Sub-Agent Studio** — Create custom Lead Agents & Sub-Agents with cursor colors, tools, prompts, model defaults, and schedules.
7. **Analytics Learning Loop & Double-Entry Credit Ledger** — 48h/7d metrics sync, Weekly Strategy Retro feeding back into Brand Memory, atomic credit reserve/refund-on-failure ledger, and plan pricing tiers.
