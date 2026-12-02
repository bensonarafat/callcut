# Callcut Social Agent — MVP Product Spec & Technical Architecture (Web SaaS + Cloud Agent)

> [!IMPORTANT]
> **Product Shift:** **Callcut Social Agent** is an always-on **Social Media Content Manager Agent** built as a **Web SaaS + Mobile-First PWA** (`Next.js` + `TypeScript` + `ElevenLabs` + `Unified Social Publisher`). Instead of giving users another blank video editor, the agent plans their weekly calendar, generates brand-grounded videos (`Seedance 2.5` / `2.0`) and images, applies clean deterministic captions/branding, and publishes across **Instagram, TikTok, YouTube Shorts, LinkedIn, and X**—either after **1-Tap Approval** or on **Autopilot**.

---

## 1. Product Vision, ICP & Differentiation

### The Core Problem
Founders, ecommerce brands, small businesses, and agencies know consistent social content drives growth—but scripting, filming/generating, editing, adding captions, resizing per platform, and scheduling 5–7 posts per week takes 10+ hours/week. Existing AI social tools (*Blaze, Ocoya, Predis*) output generic stock "AI slop" with garbled text that gets ignored.

### Why Callcut Social Agent Wins
1. **Custom Agents, Sub-Agents & Live On-Screen Agent Cursors (The Viral UX Hook):**
   * Users don't just get one rigid black-box bot—they **create their own Lead Agents and attach Sub-Agents** (starting from 1-click templates or custom voice/text prompts) with custom personas, colors, tool permissions, schedules, and `Approval` vs. `Autopilot` modes.
   * When agents run, users **watch colored Figma-style agent cursors glide across the workspace canvas in real time**—grabbing `@product1` from the Reference Vault, dropping frames into Seedance 2.5 / 2.0, streaming captions onto cards, applying logos, and dragging finished posts into the Approval Queue or Tuesday 9:00 AM calendar slot.
   * **Human-in-the-Loop Takeover:** Click any card or speak mid-run (*"`@SeedanceProducer`, switch that shot to warmer lighting"*) and the agent cursor adapts live.
2. **Reference-Grounded Generation (Zero Generic Stock):** Users upload real product photos, founder/character images, start/end frames, logos, and an ElevenLabs voice. Seedance 2.5 / 2.0 and Image models anchor every visual to real brand assets.
3. **Deterministic Brand Polish (No Garbled AI Text):** Diffusion models mangle text and logos. Every generated clip passes through a deterministic **Remotion + FFmpeg** compositor that burns crisp captions (from ElevenLabs Scribe word timestamps), clean vector logos, and branded CTA cards.
4. **Trust Ladder — Approval First, Autopilot When Ready:**
   * **Approval Mode (Default):** Agent prepares posts 24–72h ahead and pings the user's Approval Queue. Tap **Approve**, **Voice-Revise**, **Regenerate**, or **Skip**.
   * **Hybrid Mode:** *"Auto-post if I don't reject within 12 hours."*
   * **Autopilot Mode:** Per-channel autonomous planning, generation, quality check, and scheduled publishing while you sleep.
5. **Compounding Brand Memory:** Every user edit or rejection (*"make hooks punchier"*, *"bigger captions"*, *"never use upbeat corporate music"*) updates the workspace's persistent **Brand Style Memory** so future batches get better automatically.

### Target Customers (v1 ICP)
* **Solo Founders & Indie Brands:** Want consistent Reels, Shorts, LinkedIn, and X presence without hiring a \$3k/mo content team.
* **Ecommerce / Local Businesses:** Have product photos and store clips, want 5–10 promo Reels/TikToks & image posts every week.
* **Boutique Agencies:** Manage 5–20 client brands and love **1-click shareable Client Approval Links** (no client login required).

---

## 2. Core User Experience (5 Focused Screens)

### 1. Brand Brain & Reference Vault
* **Instant Onboarding:** Paste your website URL → agent extracts value propositions, audience, tone, brand colors, and initial content pillars automatically.
* **Reference Asset Library:** Drag-and-drop product shots, founder/character portraits, start/end frames, B-roll clips, and transparent logo PNGs. Each asset gets a clean handle (`@product1`, `@founder`, `@logo`, `@frame1`).
* **Voice & Audio Identity:** Pick an ElevenLabs stock narrator voice or attach your cloned ElevenLabs Voice ID.
* **Channel Rules:** Configure weekly cadence & publishing mode per connected platform (e.g., *Instagram Reels: 4×/wk Approval*, *TikTok: 4×/wk Autopilot*, *LinkedIn: 3×/wk Approval*, *X: Daily Autopilot*, *YouTube Shorts: 3×/wk Approval*).

### 2. Weekly Strategy & Content Calendar
* Every week (or on demand via voice/text brief like *"We launch v2 Friday—plan 3 Reels, 2 TikToks, and 2 LinkedIn posts using `@product1`"*), the Strategy Agent builds a structured calendar covering hooks, visual format (Video vs. Image/Carousel), target platform, and optimal publish times.

### 3. On-Demand Creative Studio (Reference / Frame + Model Picker + Voice/Prompt)
* Lets users create or customize any single post on the fly:
  * Upload **Start Frame**, optional **End Frame**, or up to 4+ multimodal reference assets.
  * Pick generation engine: **`Seedance 2.5 (Free)`** (480p/5s draft), **`Seedance 2.0 (Free)`** (fast 480p/5s draft), **`Seedance 2.5 (Pro)`** (1080p, up to 30s, multi-ref), or **AI Image / Carousel**.
  * **Voice or Text Prompt:** Speak naturally or type what you want; the AI Prompt Director rewrites raw speech into a cinematographic prompt mapped to `@references` and displays estimated credit cost before generation.

### 4. 1-Tap Approval Queue (Hero Mobile-First Screen)
* Clean card queue accessible on desktop or mobile PWA (with email/push/WhatsApp alert when a batch is ready):
  * Live playable video/image preview (already polished with captions, logo, and CTA).
  * Platform-tailored post copy, hashtags, and scheduled date/time.
  * **4 Actions:** `[Approve & Schedule]` · `[Voice / Text Revise]` · `[Regenerate]` · `[Skip]`.
  * **Agency Bonus:** Shareable read-only/approve link per client campaign so clients can approve posts without creating an account.

### 5. Custom Agent & Sub-Agent Studio (Live Cursor Canvas)
* **Build Your Own AI Team:** Users create custom **Lead Agents** (name, cursor color, avatar badge, goal prompt, schedule, allowed tools, `Approval` vs. `Autopilot` mode) and attach specialized **Sub-Agents** (e.g., `@Strategist`, `@SeedanceProducer`, `@ImageDesigner`, `@VoiceAndSFX`, `@BrandPolisher`, `@Publisher`) that run in parallel.
* **Live Multiplayer-Style Agent Cursors:** Every workspace element (uploaded reference frames, shot cards, caption text boxes, logo badges, Approval Queue slots, calendar days) registers a semantic `data-agent-target="<targetId>"`. As agents execute real tool calls, the backend streams `AgentCursorEvent` frames over SSE/WebSocket—animating smooth spring-physics colored cursors with name pills, click ripples, active element focus rings, drag-and-drop card moves, and live streaming text!

```ts
export type AgentCursorEvent = {
  runId: string;
  agentId: string;
  parentAgentId?: string;          // Identifies sub-agents spawned by a Lead Agent
  agentName: string;               // e.g. "Seedance Producer"
  cursorColor: string;             // e.g. "#8B5CF6"
  targetId: string;                // Semantic DOM/Canvas anchor e.g. "asset:product1" or "post:reel-1:caption"
  action: "move" | "click" | "drag_start" | "drag_drop" | "type_stream" | "generating" | "idle";
  statusBubble: string;            // e.g. "Locking @product1 into Seedance 2.5 Free..."
  streamedTextDelta?: string;      // Live caption/copy typing right inside the card
  progress?: number;               // 0.0 -> 1.0 render/generation ring around cursor
  timestampMs: number;
};
```

### 6. Analytics & Autonomous Learning Loop
* Fetches 48h & 7d performance metrics (views, likes, comments, shares, saves) via the connected publishing layer.
* Weekly **Strategy Retro** automatically feeds top-performing hooks, visuals, and posting windows back into next week’s content plan.

---

## 3. Technical Architecture (Cloud-Native TypeScript + ElevenLabs)

### High-Level System Architecture

```mermaid
flowchart TD
    subgraph Client["Web SaaS & Mobile-First PWA (Next.js 15 + React 19 + Tailwind)"]
        Vault["Brand Brain & Reference Vault"]
        Studio["Voice/Text Studio (Seedance 2.5/2.0 Picker + Frame Upload)"]
        Queue["1-Tap Approval Queue & Calendar"]
    end

    subgraph Core["Application Backend (Next.js API + Postgres + Cloudflare R2)"]
        Auth["Auth + Stripe Billing + Atomic Credit Ledger"]
        DB["PostgreSQL (Drizzle ORM — Brands, Posts, Memory, Metrics)"]
        R2["Cloudflare R2 (Brand Assets, Generated Clips, Final Renders)"]
    end

    subgraph Orchestrator["Always-On Agent & Durable Workflows (Trigger.dev / Inngest)"]
        Planner["Weekly Strategy & Calendar Agent (Cron / Brief Trigger)"]
        Director["Prompt Director & Revision Agent (Provider-Agnostic AI SDK)"]
        Critic["Brand Safety & Quality Gate"]
        Scheduler["Publish Scheduler & 48h Metrics Sync"]
    end

    subgraph Media["ElevenLabs Unified Engine + Deterministic Polish"]
        EL["ElevenLabs API (Seedance 2.5/2.0, Image Gen, Scribe STT, Voice, SFX)"]
        Polish["Deterministic Polish Worker (Remotion + FFmpeg: Captions, Logo, CTA, -14 LUFS)"]
    end

    subgraph Social["Unified Social Publishing Layer (Provider-Agnostic)"]
        Pub["SocialPublishingProvider (Late / Ayrshare / Postiz v1 -> Direct APIs v2)"]
        Platforms["Instagram, TikTok, YouTube Shorts, LinkedIn, X"]
    end

    Client --> Auth
    Auth --> DB
    Client -->|"Presigned Upload"| R2
    Client --> Orchestrator
    Planner --> Director
    Director --> EL
    EL --> Polish
    Polish --> R2
    Polish --> Critic
    Critic -->|"Approval Mode"| Queue
    Critic -->|"Autopilot Mode"| Scheduler
    Queue -->|"1-Tap Approve"| Scheduler
    Queue -->|"Voice/Text Revise -> Save Brand Memory"| Director
    Scheduler --> Pub
    Pub --> Platforms
    Platforms -->|"48h Metrics Sync"| DB
    DB -->|"Performance Context"| Planner
```

### End-to-End Autonomous Generation, Approval & Publishing Lifecycle

```mermaid
sequenceDiagram
    participant Cron as Weekly Cron / User Brief
    participant Agent as Strategy & Prompt Agent
    participant EL as ElevenLabs (Seedance / Image / Scribe / Voice)
    participant Render as Deterministic Polish (Remotion + FFmpeg)
    participant User as Brand Owner (Approval Queue)
    participant Pub as Unified Social Publisher

    Cron->>Agent: Trigger batch (Brand Profile + Refs + Past Metrics + Brand Memory)
    Agent->>Agent: Plans posts (Video vs Image, hooks, platform copy, @ref mappings)
    Agent->>EL: Reserves credits & submits Seedance 2.5/2.0 or Image jobs (+ Voice/SFX)
    EL-->>Agent: Webhook / poll completes -> raw media stored in R2
    Agent->>Render: Composites crisp Scribe captions + Logo + CTA + 9:16/1:1 framing
    Render-->>User: Final preview ready -> pushes notification to Approval Queue
    alt Approval Mode
        User->>Agent: Taps "Voice Revise: shorter hook, bigger captions"
        Agent->>Agent: Saves preference to Brand Memory & patches post
        User->>Pub: Taps "Approve & Schedule"
    else Autopilot Mode
        Agent->>Pub: Quality Critic passes -> auto-schedules at optimal slot
    end
    Pub->>Pub: Publishes to IG / TikTok / Shorts / LinkedIn / X at exact slot
    Pub-->>Agent: 48h metrics synced -> informs next week's strategy
```

---

## 4. Recommended Tech Stack (Fast Solo/Small-Team Execution)

| Layer | Recommended Choice | Why It Fits v1 Best |
| :--- | :--- | :--- |
| **Frontend + API** | **Next.js 15 (App Router) + TypeScript + Tailwind + shadcn/ui** | One cohesive TypeScript codebase; responsive mobile PWA works great as a 1-tap Approval Queue on iOS/Android without App Store review delays. |
| **Database & ORM** | **PostgreSQL (Neon / Supabase) + Drizzle ORM** | Type-safe schemas, JSONB for flexible platform settings & style memory, transactional credit ledger. |
| **Media Storage** | **Cloudflare R2** | S3-compatible with **\$0 egress fees**—critical when serving video previews and passing media URLs to ElevenLabs and social publishers! |
| **Durable Agent Jobs & Cron** | **Trigger.dev v3** (or **Inngest**) | Native long-running background workflows, retries, webhook waits (`wait.forToken` for ElevenLabs async video jobs), and exact scheduled publishing without self-managing Redis/BullMQ clusters. |
| **LLM Orchestration** | **Vercel AI SDK (Provider-Agnostic)** | Swap seamlessly between **Gemini** (Flash/Pro), **Claude**, and **OpenAI** with unified structured JSON (`generateObject`) & tool calling. |
| **Media Generation & Voice** | **ElevenLabs Unified API** | Single credit pool covering **Seedance 2.5 / 2.0 video**, **AI Images**, **Scribe STT** (voice prompts + word-level caption sync), **Voice v3/v4**, and **looping SFX**. |
| **Deterministic Video Polish** | **Remotion + FFmpeg** (Trigger.dev worker / Lambda) | Renders crisp React/CSS animated captions, brand logos, CTA end-cards, and `-14 LUFS` audio normalization—solving AI video text garbling cleanly. |
| **Social Posting Layer** | **`SocialPublishingProvider` interface → Late / Ayrshare / Postiz (v1)** | Ships **Instagram, TikTok, YouTube Shorts, LinkedIn, and X** in days instead of waiting 3–4 months for 5 separate platform App Reviews. Clean interface lets you migrate top channels to direct APIs later. |
| **Auth & Billing** | **Better Auth (or Clerk) + Stripe** | Fast org/workspace support, webhooks for monthly credit refills, top-up packs, and agency multi-brand seats. |

---

## 5. Core Database Schema & State Machine

### Content Item State Machine
Every post moves deterministically through an auditable lifecycle:

```text
planned -> generating_media -> polishing -> awaiting_approval
                                               │
                     ┌─────────────────────────┼─────────────────────────┐
                     ▼                         ▼                         ▼
                 revising             approved_scheduled              rejected
             (back to generating       (or auto-scheduled          (saves reason to
               or polishing)             in Autopilot)              brand_memories)
                                               │
                                               ▼
                                    publishing -> published (or failed -> retry)
```

### Core PostgreSQL Tables
* `workspaces` — Organization account, plan tier, Stripe customer ID, monthly credit balance.
* `agents` — User-created Lead Agents & Sub-Agents (`parentAgentId`, `name`, `role`, `cursorColor`, `systemPrompt`, `allowedTools`, `defaultModelTier`, `scheduleCron`, `publishMode`).
* `agent_runs` & `agent_events` — Live execution sessions and persisted `AgentCursorEvent` logs (enables real-time SSE streaming + instant replay of how your agents built a campaign!).
* `brand_profiles` — Brand voice, audience, content pillars, logo R2 URL, hex colors, fonts, default ElevenLabs Voice ID, default mode (`approval` vs `autopilot`), daily/weekly schedule JSON.
* `brand_assets` — Uploaded references (`product`, `founder`, `start_frame`, `end_frame`, `style`, `broll`), `@tag` handle, R2 key, dimensions, AI vision description (auto-tagged on upload!).
* `social_accounts` — Connected IG/TikTok/Shorts/LinkedIn/X profiles, external aggregator account ID, publishing mode override, posting slots.
* `campaigns` — Weekly automated batch or ad-hoc user brief (*"v2 Product Launch"*).
* `content_items` — Target platforms, content type (`reel_video`, `static_image`, `carousel`), state, generated caption/hashtags, `seedanceModelTier` (`seedance_2_0_free`, `seedance_2_5_free`, `seedance_2_5_pro`), attached reference asset IDs, raw media URL, polished final URL, `scheduledAt`, `publishedExternalUrl`, shareable client approval token.
* `generation_jobs` — Idempotent ElevenLabs job ID, model tier, resolution, duration, reserved credits, status (`queued`, `running`, `completed`, `failed`), automatic credit refund flag.
* `brand_memories` — Persistent rules extracted from user edits/rejections (*"Keep hooks under 3 seconds"*, *"Avoid emojis on LinkedIn"*), injected into future Strategist & Director prompts.
* `post_metrics` — 48h & 7d views, likes, comments, shares, saves per published post.
* `credit_ledger` — Immutable double-entry ledger (`grant`, `reserve`, `settle`, `refund`, `topup`).

---

## 6. Pricing, Free-Tier Credits & Unit Economics

| Plan | Price | Included Credits / Mo | Brands & Channels | Modes & Features |
| :--- | :--- | :--- | :--- | :--- |
| **Free** | **\$0/mo** | **20 starter credits** | 1 Brand · 1 Channel | **Approval Mode only**, `Seedance 2.0 Free` & `Seedance 2.5 Free` (480p/5s drafts), AI images, Brand Polish |
| **Creator** | **\$39/mo** | **150 credits** | 1 Brand · 5 Channels | Approval + **Autopilot**, 720p/1080p renders, weekly Strategy Agent, Brand Memory |
| **Growth** | **\$99/mo** | **500 credits** | 3 Brands · Unlimited | Full **Seedance 2.5 Pro** (1080p, up to 15–30s, multi-ref), ElevenLabs Voice Clone, 48h Analytics Learning Loop |
| **Agency** | **\$249/mo** | **1,500 credits** | 10 Client Brands | **No-login Client Approval Links**, team seats, white-label weekly reports, priority queue |

> [!TIP]
> **Margin Protection Built In:**
> * **Draft-at-480p, Publish-at-1080p:** Generate approval-queue video drafts at low-cost 480p (`Seedance 2.0` / `2.5 Flash`); only upgrade approved videos to 1080p right before publishing if the user approves!
> * **Smart Format Mix:** A weekly calendar of 5 posts naturally blends **2–3 Seedance videos + 2–3 high-craft Branded Image/Carousel posts**—which both performs better on LinkedIn/Instagram *and* keeps your blended COGS low (~20–30% of subscription price = **70–80% gross margin**).
> * **Anti-Abuse on Free Tier:** Verified email + Cloudflare Turnstile + hard daily global free-tier spend cap + atomic credit refund only on vendor failure.

---

## 7. Phased 8-Week MVP Build Roadmap

### Repository Layout (`web-social-agent/` or root Next.js app)
```text
social-agent/
├── apps/web/                         # Next.js 15 App Router + PWA + API routes
│   ├── src/app/                      # Dashboard, Brand Vault, Studio, Approval Queue, Calendar
│   ├── src/server/
│   │   ├── db/                       # Drizzle schema & migrations (Postgres)
│   │   ├── providers/
│   │   │   ├── llm/                  # Provider-agnostic Vercel AI SDK (Gemini/Claude/OpenAI)
│   │   │   ├── elevenlabs/           # Seedance 2.5/2.0, Images, Scribe STT, Voice, SFX
│   │   │   └── social/               # SocialPublishingProvider (Late / Ayrshare / Postiz + Mock)
│   │   ├── polish/                   # Remotion / FFmpeg captions, logo, CTA, loudness normalizer
│   │   └── workflows/                # Trigger.dev durable agent jobs (plan, generate, revise, publish, sync)
└── docs/
    └── SOCIAL_AGENT_SAAS_ARCHITECTURE.md
```

### 4 Execution Milestones

| Phase | Timeline | Deliverables & Exit Criteria |
| :--- | :--- | :--- |
| **Phase 1: Foundation, Brand Vault & Reference Upload** | Weeks 1–2 | Next.js 15 + Drizzle/Postgres + Auth + Cloudflare R2 presigned uploads; Brand Onboarding (URL scrape + brand kit + `@tag` reference/frame vault); double-entry credit ledger. **Exit:** User creates a Brand Profile and uploads product/start/end frames cleanly. |
| **Phase 2: Voice/Prompt Studio + ElevenLabs Engine** | Weeks 3–4 | Provider-agnostic LLM Prompt Director; **ElevenLabs adapter** (`Seedance 2.5 Free`, `Seedance 2.0 Free`, `Seedance 2.5 Pro`, AI Images, Scribe voice transcription, Voice/SFX) + Mock local provider; Trigger.dev async generation jobs with credit reserve/refund. **Exit:** Speak or type a brief with uploaded frames → get generated video/image back reliably. |
| **Phase 3: Brand Polish, 1-Tap Approval Queue & Multi-Platform Publishing** | Weeks 5–6 | Deterministic **Remotion/FFmpeg Polish** (word-synced captions + logo + CTA); **Mobile-First 1-Tap Approval Queue** with Voice/Text Revise & Brand Style Memory; `SocialPublishingProvider` connected to **Instagram, TikTok, YouTube Shorts, LinkedIn, and X**; Approval + Autopilot scheduler. **Exit:** Agent plans a week, generates 5 polished posts, user approves 3 & revises 1, posts auto-publish on time. |
| **Phase 4: Performance Loop, Client Links & Launch** | Weeks 7–8 | 48h post-metrics sync feeding back into weekly Strategy Agent; shareable no-login Client Approval Links; Stripe subscriptions + credit top-ups; global free-tier spend circuit breaker; launch beta with 15 founders/brands. |
