import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { DatabaseSync } from "node:sqlite";
import type {
  AgentCursorEvent,
  AgentDefinition,
  AgentRun,
  BrandAsset,
  BrandMemory,
  BrandProfile,
  Campaign,
  ContentItem,
  ContentItemState,
  CreditLedgerEntry,
  GenerationJob,
  PlanTier,
  PostMetric,
  ProviderSettings,
  PublishMode,
  ReferenceRole,
  SeedanceModelTier,
  SocialAccount,
  SocialPlatform,
  StrategyRetro,
  Workspace,
  WorkspaceSnapshot,
} from "@/lib/types";
import { PLAN_PRICING } from "@/lib/seedance";
import {
  buildBrandReferenceSvg,
  ensureDataDirs,
  isR2Configured,
  saveMediaBuffer,
} from "@/server/storage/media-storage";

export const DEFAULT_WORKSPACE_ID = "ws_callcut_studio";

interface RawSettingsRow {
  workspace_id: string;
  elevenlabs_mode: string;
  elevenlabs_api_key: string;
  elevenlabs_base_url: string;
  callcut_proxy_url: string;
  default_voice_id: string;
  llm_provider: string;
  llm_api_key: string;
  llm_model: string;
  social_provider: string;
  social_api_key: string;
}

export interface SecretProviderConfig {
  elevenLabsMode: "local_preview" | "elevenlabs_byok" | "callcut_proxy";
  elevenLabsApiKey: string;
  elevenLabsBaseUrl: string;
  callcutProxyUrl: string;
  defaultVoiceId: string;
  llmProvider: "local" | "gemini" | "anthropic" | "openai";
  llmApiKey: string;
  llmModel: string;
  socialProvider: "mock" | "late" | "ayrshare" | "postiz";
  socialApiKey: string;
}

const globalForDb = globalThis as unknown as {
  __callcutSocialDb?: DatabaseSync;
  __callcutSocialSeeded?: boolean;
};

function getDb(): DatabaseSync {
  if (!globalForDb.__callcutSocialDb) {
    const { dataRoot } = ensureDataDirs();
    const dbPath = path.join(dataRoot, "callcut-social.db");
    const db = new DatabaseSync(dbPath);
    db.exec("PRAGMA journal_mode = WAL;");
    db.exec("PRAGMA foreign_keys = ON;");
    initTables(db);
    globalForDb.__callcutSocialDb = db;
  }
  if (!globalForDb.__callcutSocialSeeded) {
    seedWorkspaceIfEmpty(globalForDb.__callcutSocialDb);
    globalForDb.__callcutSocialSeeded = true;
  }
  return globalForDb.__callcutSocialDb;
}

function initTables(db: DatabaseSync): void {
  db.exec(`
    CREATE TABLE IF NOT EXISTS workspaces (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      plan TEXT NOT NULL DEFAULT 'free',
      credit_balance INTEGER NOT NULL DEFAULT 20,
      monthly_credits INTEGER NOT NULL DEFAULT 20,
      daily_free_spent INTEGER NOT NULL DEFAULT 0,
      daily_free_cap INTEGER NOT NULL DEFAULT 5000,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS provider_settings (
      workspace_id TEXT PRIMARY KEY,
      elevenlabs_mode TEXT NOT NULL DEFAULT 'local_preview',
      elevenlabs_api_key TEXT NOT NULL DEFAULT '',
      elevenlabs_base_url TEXT NOT NULL DEFAULT 'https://api.elevenlabs.io',
      callcut_proxy_url TEXT NOT NULL DEFAULT '',
      default_voice_id TEXT NOT NULL DEFAULT '21m00Tcm4TlvDq8ikWAM',
      llm_provider TEXT NOT NULL DEFAULT 'local',
      llm_api_key TEXT NOT NULL DEFAULT '',
      llm_model TEXT NOT NULL DEFAULT 'gemini-2.5-flash',
      social_provider TEXT NOT NULL DEFAULT 'mock',
      social_api_key TEXT NOT NULL DEFAULT ''
    );

    CREATE TABLE IF NOT EXISTS brand_profiles (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      name TEXT NOT NULL,
      website_url TEXT NOT NULL,
      tagline TEXT NOT NULL,
      audience TEXT NOT NULL,
      tone TEXT NOT NULL,
      content_pillars TEXT NOT NULL,
      primary_color TEXT NOT NULL,
      accent_color TEXT NOT NULL,
      font_family TEXT NOT NULL,
      logo_asset_id TEXT,
      default_voice_id TEXT NOT NULL,
      default_voice_name TEXT NOT NULL,
      default_mode TEXT NOT NULL DEFAULT 'approval',
      hybrid_auto_approve_hours INTEGER NOT NULL DEFAULT 12,
      weekly_cadence TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS brand_assets (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      tag TEXT NOT NULL,
      name TEXT NOT NULL,
      role TEXT NOT NULL,
      mime_type TEXT NOT NULL,
      storage_key TEXT NOT NULL,
      public_url TEXT NOT NULL,
      width INTEGER NOT NULL DEFAULT 800,
      height INTEGER NOT NULL DEFAULT 800,
      vision_summary TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS social_accounts (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      platform TEXT NOT NULL,
      handle TEXT NOT NULL,
      display_name TEXT NOT NULL,
      connected INTEGER NOT NULL DEFAULT 0,
      provider TEXT NOT NULL DEFAULT 'mock',
      external_account_id TEXT,
      publish_mode TEXT NOT NULL DEFAULT 'approval',
      posting_slots TEXT NOT NULL,
      followers INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS agents (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      parent_agent_id TEXT,
      name TEXT NOT NULL,
      handle TEXT NOT NULL,
      role TEXT NOT NULL,
      cursor_color TEXT NOT NULL,
      avatar_badge TEXT NOT NULL,
      system_prompt TEXT NOT NULL,
      allowed_tools TEXT NOT NULL,
      default_model_tier TEXT NOT NULL DEFAULT 'seedance_2_5_free',
      schedule_cron TEXT,
      publish_mode TEXT NOT NULL DEFAULT 'approval',
      enabled INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS agent_runs (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      lead_agent_id TEXT NOT NULL,
      campaign_id TEXT,
      brief TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'running',
      interrupt_notes TEXT NOT NULL DEFAULT '[]',
      started_at TEXT NOT NULL,
      completed_at TEXT
    );

    CREATE TABLE IF NOT EXISTS agent_events (
      id TEXT PRIMARY KEY,
      run_id TEXT NOT NULL,
      agent_id TEXT NOT NULL,
      parent_agent_id TEXT,
      agent_name TEXT NOT NULL,
      agent_handle TEXT,
      cursor_color TEXT NOT NULL,
      target_id TEXT NOT NULL,
      action TEXT NOT NULL,
      status_bubble TEXT NOT NULL,
      streamed_text_delta TEXT,
      drag_label TEXT,
      progress REAL,
      timestamp_ms INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS campaigns (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      title TEXT NOT NULL,
      brief TEXT NOT NULL,
      source TEXT NOT NULL DEFAULT 'manual',
      status TEXT NOT NULL DEFAULT 'planning',
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS content_items (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      campaign_id TEXT,
      title TEXT NOT NULL,
      platforms TEXT NOT NULL,
      content_type TEXT NOT NULL,
      state TEXT NOT NULL DEFAULT 'planned',
      hook TEXT NOT NULL,
      caption TEXT NOT NULL,
      hashtags TEXT NOT NULL,
      cta_text TEXT NOT NULL,
      seedance_model_tier TEXT NOT NULL,
      resolution TEXT NOT NULL DEFAULT '480p',
      aspect_ratio TEXT NOT NULL DEFAULT '9:16',
      duration_seconds INTEGER NOT NULL DEFAULT 5,
      reference_asset_ids TEXT NOT NULL,
      prompt TEXT NOT NULL,
      shot_plan TEXT,
      raw_media_url TEXT,
      polished_media_url TEXT,
      thumbnail_url TEXT,
      voice_id TEXT,
      has_captions INTEGER NOT NULL DEFAULT 1,
      has_logo_overlay INTEGER NOT NULL DEFAULT 1,
      loudness_normalized INTEGER NOT NULL DEFAULT 1,
      publish_mode TEXT NOT NULL DEFAULT 'approval',
      scheduled_at TEXT,
      published_at TEXT,
      published_external_url TEXT,
      approval_token TEXT NOT NULL,
      client_approval_status TEXT NOT NULL DEFAULT 'pending',
      client_feedback TEXT,
      revision_count INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS generation_jobs (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      content_item_id TEXT,
      provider TEXT NOT NULL,
      external_job_id TEXT,
      tier TEXT NOT NULL,
      resolution TEXT NOT NULL,
      duration_seconds INTEGER NOT NULL,
      credits_reserved INTEGER NOT NULL,
      credits_refunded INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'queued',
      output_url TEXT,
      error_message TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS brand_memories (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      rule TEXT NOT NULL,
      category TEXT NOT NULL,
      source TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS post_metrics (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      content_item_id TEXT NOT NULL,
      platform TEXT NOT NULL,
      window TEXT NOT NULL,
      views INTEGER NOT NULL,
      likes INTEGER NOT NULL,
      comments INTEGER NOT NULL,
      shares INTEGER NOT NULL,
      saves INTEGER NOT NULL,
      engagement_rate REAL NOT NULL,
      synced_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS credit_ledger (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      delta INTEGER NOT NULL,
      reason TEXT NOT NULL,
      job_id TEXT,
      note TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
  `);
}

function seedWorkspaceIfEmpty(db: DatabaseSync): void {
  const existing = db
    .prepare("SELECT id FROM workspaces WHERE id = ?")
    .get(DEFAULT_WORKSPACE_ID) as { id: string } | undefined;
  if (existing) return;

  const now = new Date().toISOString();
  const wsId = DEFAULT_WORKSPACE_ID;

  // 1. Seed starter visual reference SVGs directly into .data/media/assets
  const { mediaRoot } = ensureDataDirs();
  fs.mkdirSync(path.join(mediaRoot, "assets"), { recursive: true });

  const seedVisuals: Array<{
    id: string;
    tag: string;
    name: string;
    role: ReferenceRole;
    key: string;
    visionSummary: string;
    svg: Buffer;
  }> = [
    {
      id: "asset_product1",
      tag: "@product1",
      name: "Apex Carbon Runner v2",
      role: "product",
      key: "assets/product1-sneaker.svg",
      visionSummary:
        "Matte obsidian running shoe with acid-lime carbon soleplate on studio dark slate surface.",
      svg: buildBrandReferenceSvg({
        title: "Apex Carbon Runner v2",
        subtitle: "Product Reference · Matte Obsidian & Lime Sole",
        tag: "@product1",
        bgStart: "#0E1116",
        bgEnd: "#171D12",
        accent: "#AEDB49",
        shape: "sneaker",
      }),
    },
    {
      id: "asset_frame1",
      tag: "@frame1",
      name: "Wet Neon Street Start Frame",
      role: "start_frame",
      key: "assets/frame1-neon-street.svg",
      visionSummary:
        "Rain-slicked midnight Tokyo-inspired asphalt reflection with lime and cyan bokeh highlights.",
      svg: buildBrandReferenceSvg({
        title: "Midnight Neon Asphalt",
        subtitle: "Start Frame · Wet Street Reflections (9:16)",
        tag: "@frame1",
        bgStart: "#0A0E17",
        bgEnd: "#171127",
        accent: "#22D3EE",
        shape: "frame",
      }),
    },
    {
      id: "asset_founder",
      tag: "@founder",
      name: "Maya Chen — Founder Portrait",
      role: "founder",
      key: "assets/founder-portrait.svg",
      visionSummary:
        "Founder portrait in moody key lighting, linked with ElevenLabs voice lock for creator hooks.",
      svg: buildBrandReferenceSvg({
        title: "Maya Chen · Founder",
        subtitle: "Character & ElevenLabs Voice Lock Reference",
        tag: "@founder",
        bgStart: "#101219",
        bgEnd: "#1F162B",
        accent: "#A78BFA",
        shape: "founder",
      }),
    },
    {
      id: "asset_logo",
      tag: "@logo",
      name: "Kinetix Vector Mark",
      role: "logo",
      key: "assets/brand-logo.svg",
      visionSummary:
        "High-contrast vector brand mark in acid lime (#AEDB49) for deterministic watermark overlay.",
      svg: buildBrandReferenceSvg({
        title: "Kinetix Lab Mark",
        subtitle: "Brand Logo · Deterministic Compositor Overlay",
        tag: "@logo",
        bgStart: "#0B0D10",
        bgEnd: "#13171D",
        accent: "#AEDB49",
        shape: "logo",
      }),
    },
  ];

  for (const vis of seedVisuals) {
    fs.writeFileSync(path.join(mediaRoot, vis.key), vis.svg);
  }

  // Also seed a starter static carousel graphic for LinkedIn post
  const carouselKey = "assets/linkedin-carousel-v2.svg";
  fs.writeFileSync(
    path.join(mediaRoot, carouselKey),
    buildBrandReferenceSvg({
      title: "Why v2 Drops 34g Off Your 10K",
      subtitle: "Kinetix Engineering Breakdown · 4-Slide Carousel",
      tag: "LINKEDIN",
      bgStart: "#0E131E",
      bgEnd: "#141926",
      accent: "#60A5FA",
      shape: "carousel",
    })
  );

  // 2. Workspace (start with Creator-level preview credits: 120 so user can run campaigns + studio immediately!)
  db.prepare(
    `INSERT INTO workspaces (id, name, plan, credit_balance, monthly_credits, daily_free_spent, daily_free_cap, created_at)
     VALUES (?, ?, 'creator', 120, 150, 25, 5000, ?)`
  ).run(wsId, "Kinetix Lab Studio", now);

  // 3. Provider Settings (respects .env defaults if set)
  const envElKey = process.env.ELEVENLABS_API_KEY || "";
  const envProxy = process.env.CALLCUT_PROXY_URL || "";
  const elMode = envElKey
    ? "elevenlabs_byok"
    : envProxy
    ? "callcut_proxy"
    : "local_preview";
  const llmProvider =
    (process.env.LLM_PROVIDER as "local" | "gemini" | "anthropic" | "openai") ||
    (process.env.GEMINI_API_KEY
      ? "gemini"
      : process.env.ANTHROPIC_API_KEY
      ? "anthropic"
      : process.env.OPENAI_API_KEY
      ? "openai"
      : "local");
  const llmKey =
    process.env.GEMINI_API_KEY ||
    process.env.ANTHROPIC_API_KEY ||
    process.env.OPENAI_API_KEY ||
    "";
  const socialProvider =
    (process.env.SOCIAL_PUBLISHER_PROVIDER as "mock" | "late" | "ayrshare" | "postiz") ||
    "mock";
  const socialKey =
    process.env.LATE_API_KEY ||
    process.env.AYRSHARE_API_KEY ||
    process.env.POSTIZ_API_KEY ||
    "";

  db.prepare(
    `INSERT INTO provider_settings (
      workspace_id, elevenlabs_mode, elevenlabs_api_key, elevenlabs_base_url, callcut_proxy_url,
      default_voice_id, llm_provider, llm_api_key, llm_model, social_provider, social_api_key
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  ).run(
    wsId,
    elMode,
    envElKey,
    process.env.ELEVENLABS_BASE_URL || "https://api.elevenlabs.io",
    envProxy,
    "21m00Tcm4TlvDq8ikWAM",
    llmProvider,
    llmKey,
    process.env.GEMINI_MODEL || "gemini-2.5-flash",
    socialProvider,
    socialKey
  );

  // 4. Brand Profile
  db.prepare(
    `INSERT INTO brand_profiles (
      id, workspace_id, name, website_url, tagline, audience, tone, content_pillars,
      primary_color, accent_color, font_family, logo_asset_id, default_voice_id,
      default_voice_name, default_mode, hybrid_auto_approve_hours, weekly_cadence, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  ).run(
    "brand_kinetix",
    wsId,
    "Kinetix Lab",
    "https://kinetixlab.run",
    "Featherweight carbon running gear built for midnight city miles.",
    "Urban runners, indie athletes, design-obsessed fitness founders (22–40)",
    "Kinetic, sharp, anti-fluff, cinematic documentary with punchy 2-second hooks",
    JSON.stringify([
      "Product Craft & Carbon Tech",
      "Night Run Cinematics",
      "Founder Lab Dispatches",
      "Athlete Proof & Benchmarks",
    ]),
    "#0C0E10",
    "#AEDB49",
    "Inter",
    "asset_logo",
    "21m00Tcm4TlvDq8ikWAM",
    "Rachel — Warm Brand Narrator",
    "approval",
    12,
    JSON.stringify({
      instagram: 4,
      tiktok: 4,
      youtube_shorts: 3,
      linkedin: 3,
      x: 5,
    }),
    now
  );

  // 5. Brand Assets
  const insertAsset = db.prepare(
    `INSERT INTO brand_assets (id, workspace_id, tag, name, role, mime_type, storage_key, public_url, width, height, vision_summary, created_at)
     VALUES (?, ?, ?, ?, ?, 'image/svg+xml', ?, ?, 800, 800, ?, ?)`
  );
  for (const vis of seedVisuals) {
    insertAsset.run(
      vis.id,
      wsId,
      vis.tag,
      vis.name,
      vis.role,
      vis.key,
      `/api/media/${vis.key}`,
      vis.visionSummary,
      now
    );
  }

  // 6. Social Accounts
  const accounts: Array<[string, SocialPlatform, string, string, number, PublishMode, string[], number]> = [
    ["acct_ig", "instagram", "@kinetixlab", "Kinetix Lab Reels", 1, "approval", ["Tue 09:00", "Thu 18:00", "Sat 10:30"], 28400],
    ["acct_tt", "tiktok", "@kinetix.run", "Kinetix Run TikTok", 1, "autopilot", ["Mon 19:00", "Wed 19:00", "Fri 17:30"], 41900],
    ["acct_yt", "youtube_shorts", "@KinetixLab", "Kinetix Shorts", 1, "approval", ["Tue 16:00", "Fri 16:00"], 12600],
    ["acct_li", "linkedin", "kinetix-lab", "Kinetix Lab Company", 1, "hybrid", ["Tue 08:30", "Thu 08:30"], 9400],
    ["acct_x", "x", "@kinetixlab", "Kinetix Lab", 1, "autopilot", ["Mon 12:00", "Wed 12:00", "Fri 12:00"], 16200],
  ];
  const insertAcct = db.prepare(
    `INSERT INTO social_accounts (id, workspace_id, platform, handle, display_name, connected, provider, external_account_id, publish_mode, posting_slots, followers)
     VALUES (?, ?, ?, ?, ?, ?, 'mock', ?, ?, ?, ?)`
  );
  for (const [id, platform, handle, displayName, connected, mode, slots, followers] of accounts) {
    insertAcct.run(
      id,
      wsId,
      platform,
      handle,
      displayName,
      connected,
      `ext_${platform}_01`,
      mode,
      JSON.stringify(slots),
      followers
    );
  }

  // 7. Lead Agent + 5 Sub-Agents (signature cursor colors from spec!)
  const seedAgents: Array<[string, string | null, string, string, string, string, string, string, string[], SeedanceModelTier, string | null, PublishMode]> = [
    [
      "agent_lead",
      null,
      "Launch Video Producer",
      "@LeadProducer",
      "lead",
      "#AEDB49",
      "LP",
      "Coordinate weekly launch campaigns across Reels, TikTok, Shorts, LinkedIn, and X. Anchor every clip in real @product1 and @frame1 assets.",
      ["plan_calendar", "delegate_subagents", "quality_critic", "schedule_posts"],
      "seedance_2_5_free",
      "0 9 * * 1",
      "approval",
    ],
    [
      "agent_strategist",
      "agent_lead",
      "Strategist",
      "@Strategist",
      "strategist",
      "#22D3EE",
      "ST",
      "Break voice/text briefs into platform-native hooks, shot plans, and posting cadence informed by 48h analytics and Brand Memory.",
      ["read_brand_brain", "read_metrics", "plan_shots", "write_copy"],
      "seedance_2_5_free",
      null,
      "approval",
    ],
    [
      "agent_seedance",
      "agent_lead",
      "Seedance Producer",
      "@SeedanceProducer",
      "seedance_producer",
      "#8B5CF6",
      "SP",
      "Select @frame1 / @product1 references and submit Seedance 2.5 Free or 2.0 Free video jobs via ElevenLabs with strict credit guardrails.",
      ["select_references", "seedance_generate", "image_generate"],
      "seedance_2_5_free",
      null,
      "approval",
    ],
    [
      "agent_voice",
      "agent_lead",
      "Voice & SFX",
      "@VoiceAndSFX",
      "voice_sfx",
      "#FBBF24",
      "VX",
      "Generate ElevenLabs Voice v3/v4 narration, Scribe word timestamps for caption sync, and atmospheric looping SFX beds.",
      ["elevenlabs_voice", "elevenlabs_scribe", "elevenlabs_sfx"],
      "seedance_2_5_free",
      null,
      "approval",
    ],
    [
      "agent_polisher",
      "agent_lead",
      "Brand Polisher",
      "@BrandPolisher",
      "brand_polisher",
      "#34D399",
      "BP",
      "Run deterministic FFmpeg/Remotion compositing: burn crisp word-synced captions, vector @logo mark, CTA end-card, and -14 LUFS loudness.",
      ["ffmpeg_polish", "caption_burn", "logo_overlay", "loudness_normalize"],
      "seedance_2_5_free",
      null,
      "approval",
    ],
    [
      "agent_publisher",
      "agent_lead",
      "Social Publisher",
      "@Publisher",
      "publisher",
      "#F472B6",
      "PB",
      "Queue posts for 1-Tap Approval or dispatch directly on Autopilot across Instagram, TikTok, Shorts, LinkedIn, and X.",
      ["route_approval_queue", "schedule_publish", "sync_48h_metrics"],
      "seedance_2_0_free",
      null,
      "approval",
    ],
  ];

  const insertAgent = db.prepare(
    `INSERT INTO agents (
      id, workspace_id, parent_agent_id, name, handle, role, cursor_color, avatar_badge,
      system_prompt, allowed_tools, default_model_tier, schedule_cron, publish_mode, enabled, created_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?)`
  );
  for (const row of seedAgents) {
    insertAgent.run(
      row[0],
      wsId,
      row[1],
      row[2],
      row[3],
      row[4],
      row[5],
      row[6],
      row[7],
      JSON.stringify(row[8]),
      row[9],
      row[10],
      row[11],
      now
    );
  }

  // 8. Brand Memories (compounding style rules)
  const memories: Array<[string, string, string, string]> = [
    ["mem_1", "Keep opening visual & spoken hooks under 2.5 seconds — lead with product motion before logo.", "hook", "analytics_retro"],
    ["mem_2", "Burn high-contrast lime-accented captions centered in lower-third safe zone for 9:16 Reels/TikTok.", "captions", "user_revision"],
    ["mem_3", "Avoid upbeat corporate stock music; pair night runs with rain foley + sub-bass pulse.", "audio", "rejection"],
    ["mem_4", "Avoid excessive emojis on LinkedIn posts; lead with concrete engineering numbers.", "platform", "manual"],
  ];
  const insertMem = db.prepare(
    `INSERT INTO brand_memories (id, workspace_id, rule, category, source, created_at) VALUES (?, ?, ?, ?, ?, ?)`
  );
  for (const [id, rule, category, source] of memories) {
    insertMem.run(id, wsId, rule, category, source, now);
  }

  // 9. Starter Campaign + 4 Starter Content Items across the lifecycle
  const campId = "camp_v2_drop";
  db.prepare(
    `INSERT INTO campaigns (id, workspace_id, title, brief, source, status, created_at)
     VALUES (?, ?, ?, ?, 'weekly_cron', 'awaiting_approval', ?)`
  ).run(
    campId,
    wsId,
    "Apex v2 Midnight Launch Week",
    "We launch Apex Carbon Runner v2 Friday — ship 2 hero Reels/TikToks anchored in @product1 + @frame1, 1 LinkedIn engineering carousel, and 1 founder voice-locked Short.",
    now
  );

  const dayOffset = (days: number, hour: number) => {
    const d = new Date();
    d.setDate(d.getDate() + days);
    d.setHours(hour, 0, 0, 0);
    return d.toISOString();
  };

  const insertPost = db.prepare(
    `INSERT INTO content_items (
      id, workspace_id, campaign_id, title, platforms, content_type, state,
      hook, caption, hashtags, cta_text, seedance_model_tier, resolution, aspect_ratio,
      duration_seconds, reference_asset_ids, prompt, shot_plan, raw_media_url, polished_media_url,
      thumbnail_url, voice_id, has_captions, has_logo_overlay, loudness_normalized, publish_mode,
      scheduled_at, published_at, published_external_url, approval_token, client_approval_status,
      client_feedback, revision_count, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  );

  // Post 1: Awaiting Approval (Seedance 2.5 Free Hero Reel)
  insertPost.run(
    "post_hero_reel",
    wsId,
    campId,
    "Wet Neon Push-In — Apex v2 Reveal",
    JSON.stringify(["instagram", "tiktok"]),
    "reel_video",
    "awaiting_approval",
    "34 grams lighter. Built for midnight pavement.",
    "We stripped every unnecessary gram out of Apex v2 so your 10K feels effortless after dark. Carbon plate locked in, zero heel slip on wet asphalt.",
    JSON.stringify(["#KinetixLab", "#ApexV2", "#NightRunners", "#CarbonPlate"]),
    "Drop Friday 9AM · Link in bio",
    "seedance_2_5_free",
    "480p",
    "9:16",
    5,
    JSON.stringify(["asset_frame1", "asset_product1", "asset_logo"]),
    "Start on @frame1 rain-slicked neon street, slow cinematic dolly push-in revealing @product1 matte obsidian carbon sneaker hitting wet asphalt with crisp lime reflections, moody rain soundscape.",
    JSON.stringify({
      cinematographicPrompt:
        "Low-angle anamorphic dolly push-in from rain-slicked neon asphalt (@frame1) into razor-sharp product hero of @product1 obsidian runner, water micro-droplets refracting #AEDB49 rim light, 24fps shutter.",
      hookText: "34 grams lighter. Built for midnight pavement.",
      voiceoverScript: "Thirty-four grams lighter. Zero slip on wet neon streets. Apex v2 drops Friday.",
      sfxPrompt: "Midnight rain on wet asphalt, subtle carbon footstrike thump, warm sub-bass swell",
      ctaText: "Drop Friday 9AM · Link in bio",
      cameraMove: "Slow Dolly In",
      lightingMood: "Wet Neon Noir",
      boundTags: ["@frame1", "@product1", "@logo"],
      estimatedCredits: 10,
    }),
    null,
    null,
    "/api/media/assets/product1-sneaker.svg",
    "21m00Tcm4TlvDq8ikWAM",
    1,
    1,
    1,
    "approval",
    dayOffset(1, 9),
    null,
    null,
    "kinetix-hero-v2",
    "pending",
    null,
    0,
    now,
    now
  );

  // Post 2: Awaiting Approval (LinkedIn Branded Carousel)
  insertPost.run(
    "post_li_carousel",
    wsId,
    campId,
    "How We Cut 34g Without Losing Stability",
    JSON.stringify(["linkedin", "x"]),
    "carousel",
    "awaiting_approval",
    "Most carbon racers trade durability for weight. Here is the weave geometry that fixed it.",
    "Over 14 months of midsole testing with 60 urban distance runners, we redesigned our dual-density foam carrier around @product1.\n\n• 34g weight reduction vs v1\n• +11% wet-surface traction\n• 500km structural plate retention\n\nFull lab notes drop Friday.",
    JSON.stringify(["#ProductDesign", "#RunningTech", "#KinetixLab"]),
    "Read the v2 Engineering Teardown →",
    "ai_image",
    "1080p",
    "4:5",
    0,
    JSON.stringify(["asset_product1", "asset_logo"]),
    "Clean editorial technical breakdown graphic showcasing @product1 exploded carbon weave metrics on dark obsidian grid with acid lime callouts.",
    null,
    "/api/media/assets/linkedin-carousel-v2.svg",
    "/api/media/assets/linkedin-carousel-v2.svg",
    "/api/media/assets/linkedin-carousel-v2.svg",
    null,
    1,
    1,
    0,
    "hybrid",
    dayOffset(1, 13),
    null,
    null,
    "kinetix-li-teardown",
    "pending",
    null,
    0,
    now,
    now
  );

  // Post 3: Approved & Scheduled (TikTok Autopilot)
  insertPost.run(
    "post_tt_founder",
    wsId,
    campId,
    "Founder Lab Dispatch — Why Midnight?",
    JSON.stringify(["tiktok", "youtube_shorts"]),
    "reel_video",
    "approved_scheduled",
    "Everyone tests running shoes in bright labs. We tested v2 at 11PM in pouring rain.",
    "Founder Maya Chen breaks down why midnight wet-pavement traction became the obsession behind Apex v2.",
    JSON.stringify(["#FounderStory", "#RunTok", "#KinetixLab"]),
    "Follow for Friday's Drop",
    "seedance_2_0_free",
    "480p",
    "9:16",
    5,
    JSON.stringify(["asset_founder", "asset_product1"]),
    "Handheld documentary cut between @founder speaking in dark studio workshop and close-up b-roll of @product1 flexing under studio key light.",
    null,
    null,
    null,
    "/api/media/assets/founder-portrait.svg",
    "21m00Tcm4TlvDq8ikWAM",
    1,
    1,
    1,
    "autopilot",
    dayOffset(2, 19),
    null,
    null,
    "kinetix-founder-dispatch",
    "approved",
    null,
    1,
    now,
    now
  );

  // Post 4: Published (with 48h & 7d analytics!)
  insertPost.run(
    "post_published_teaser",
    wsId,
    campId,
    "Prototype #07 Rain Test Teaser",
    JSON.stringify(["instagram", "tiktok"]),
    "reel_video",
    "published",
    "Watch the outsole grip on pure glass-wet asphalt.",
    "Prototype #07 survived 400 midnight miles before we locked the final Apex v2 mold.",
    JSON.stringify(["#KinetixLab", "#BehindTheBuild", "#NightRun"]),
    "Reserve your size Friday",
    "seedance_2_5_free",
    "720p",
    "9:16",
    5,
    JSON.stringify(["asset_frame1", "asset_product1"]),
    "Macro tracking shot of @product1 sprinting across rain-drenched urban intersection from @frame1.",
    null,
    null,
    null,
    "/api/media/assets/frame1-neon-street.svg",
    "21m00Tcm4TlvDq8ikWAM",
    1,
    1,
    1,
    "approval",
    dayOffset(-3, 18),
    dayOffset(-3, 18),
    "https://instagram.com/reel/kinetix-proto-07",
    "kinetix-proto-07",
    "approved",
    null,
    0,
    now,
    now
  );

  // 10. Starter Metrics (48h & 7d)
  const insertMetric = db.prepare(
    `INSERT INTO post_metrics (id, workspace_id, content_item_id, platform, window, views, likes, comments, shares, saves, engagement_rate, synced_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  );
  insertMetric.run("met_1", wsId, "post_published_teaser", "instagram", "48h", 18420, 1620, 94, 310, 485, 13.6, now);
  insertMetric.run("met_2", wsId, "post_published_teaser", "tiktok", "48h", 34900, 3240, 168, 720, 910, 14.4, now);
  insertMetric.run("met_3", wsId, "post_published_teaser", "instagram", "7d", 29850, 2590, 142, 480, 770, 13.3, now);

  // 11. Starter Credit Ledger
  const insertLedger = db.prepare(
    `INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)`
  );
  insertLedger.run("led_1", wsId, 150, "grant", null, "Creator monthly credit grant", now);
  insertLedger.run("led_2", wsId, -10, "reserve", "job_seed_1", "Seedance 2.5 Free (5s 480p) — Wet Neon Push-In", now);
  insertLedger.run("led_3", wsId, -5, "reserve", "job_seed_2", "Seedance 2.0 Free (5s 480p) — Founder Dispatch", now);
  insertLedger.run("led_4", wsId, -15, "reserve", "job_seed_3", "Seedance 2.5 Free (5s 720p) — Prototype #07 Teaser", now);

  // 12. Starter Generation Job history
  db.prepare(
    `INSERT INTO generation_jobs (id, workspace_id, content_item_id, provider, external_job_id, tier, resolution, duration_seconds, credits_reserved, credits_refunded, status, output_url, error_message, created_at, updated_at)
     VALUES ('job_seed_1', ?, 'post_hero_reel', 'local_ffmpeg', 'local_seed_1', 'seedance_2_5_free', '480p', 5, 10, 0, 'completed', NULL, NULL, ?, ?)`
  ).run(wsId, now, now);
}

// ============================================================================
// Mapping helpers
// ============================================================================

function parseJson<T>(raw: unknown, fallback: T): T {
  if (typeof raw !== "string" || !raw) return fallback;
  try {
    return JSON.parse(raw) as T;
  } catch {
    return fallback;
  }
}

function mapWorkspace(row: Record<string, unknown>): Workspace {
  return {
    id: String(row.id),
    name: String(row.name),
    plan: String(row.plan) as PlanTier,
    creditBalance: Number(row.credit_balance),
    monthlyCredits: Number(row.monthly_credits),
    dailyFreeSpent: Number(row.daily_free_spent),
    dailyFreeCap: Number(row.daily_free_cap),
    createdAt: String(row.created_at),
  };
}

function mapBrand(row: Record<string, unknown>): BrandProfile {
  return {
    id: String(row.id),
    workspaceId: String(row.workspace_id),
    name: String(row.name),
    websiteUrl: String(row.website_url),
    tagline: String(row.tagline),
    audience: String(row.audience),
    tone: String(row.tone),
    contentPillars: parseJson<string[]>(row.content_pillars, []),
    primaryColor: String(row.primary_color),
    accentColor: String(row.accent_color),
    fontFamily: String(row.font_family),
    logoAssetId: row.logo_asset_id ? String(row.logo_asset_id) : null,
    defaultVoiceId: String(row.default_voice_id),
    defaultVoiceName: String(row.default_voice_name),
    defaultMode: String(row.default_mode) as PublishMode,
    hybridAutoApproveHours: Number(row.hybrid_auto_approve_hours),
    weeklyCadence: parseJson<Record<SocialPlatform, number>>(row.weekly_cadence, {
      instagram: 4,
      tiktok: 4,
      youtube_shorts: 3,
      linkedin: 3,
      x: 5,
    }),
    updatedAt: String(row.updated_at),
  };
}

function mapAsset(row: Record<string, unknown>): BrandAsset {
  return {
    id: String(row.id),
    workspaceId: String(row.workspace_id),
    tag: String(row.tag),
    name: String(row.name),
    role: String(row.role) as ReferenceRole,
    mimeType: String(row.mime_type),
    storageKey: String(row.storage_key),
    publicUrl: String(row.public_url),
    width: Number(row.width),
    height: Number(row.height),
    visionSummary: String(row.vision_summary),
    createdAt: String(row.created_at),
  };
}

function mapSocialAccount(row: Record<string, unknown>): SocialAccount {
  return {
    id: String(row.id),
    workspaceId: String(row.workspace_id),
    platform: String(row.platform) as SocialPlatform,
    handle: String(row.handle),
    displayName: String(row.display_name),
    connected: Boolean(row.connected),
    provider: String(row.provider) as SocialAccount["provider"],
    externalAccountId: row.external_account_id ? String(row.external_account_id) : null,
    publishMode: String(row.publish_mode) as PublishMode,
    postingSlots: parseJson<string[]>(row.posting_slots, []),
    followers: Number(row.followers),
  };
}

function mapAgent(row: Record<string, unknown>): AgentDefinition {
  return {
    id: String(row.id),
    workspaceId: String(row.workspace_id),
    parentAgentId: row.parent_agent_id ? String(row.parent_agent_id) : null,
    name: String(row.name),
    handle: String(row.handle),
    role: String(row.role) as AgentDefinition["role"],
    cursorColor: String(row.cursor_color),
    avatarBadge: String(row.avatar_badge),
    systemPrompt: String(row.system_prompt),
    allowedTools: parseJson<string[]>(row.allowed_tools, []),
    defaultModelTier: String(row.default_model_tier) as SeedanceModelTier,
    scheduleCron: row.schedule_cron ? String(row.schedule_cron) : null,
    publishMode: String(row.publish_mode) as PublishMode,
    enabled: Boolean(row.enabled),
    createdAt: String(row.created_at),
  };
}

function mapContentItem(row: Record<string, unknown>): ContentItem {
  return {
    id: String(row.id),
    workspaceId: String(row.workspace_id),
    campaignId: row.campaign_id ? String(row.campaign_id) : null,
    title: String(row.title),
    platforms: parseJson<SocialPlatform[]>(row.platforms, ["instagram"]),
    contentType: String(row.content_type) as ContentItem["contentType"],
    state: String(row.state) as ContentItemState,
    hook: String(row.hook),
    caption: String(row.caption),
    hashtags: parseJson<string[]>(row.hashtags, []),
    ctaText: String(row.cta_text),
    seedanceModelTier: String(row.seedance_model_tier) as SeedanceModelTier,
    resolution: String(row.resolution) as ContentItem["resolution"],
    aspectRatio: String(row.aspect_ratio) as ContentItem["aspectRatio"],
    durationSeconds: Number(row.duration_seconds),
    referenceAssetIds: parseJson<string[]>(row.reference_asset_ids, []),
    prompt: String(row.prompt),
    shotPlan: parseJson(row.shot_plan, null),
    rawMediaUrl: row.raw_media_url ? String(row.raw_media_url) : null,
    polishedMediaUrl: row.polished_media_url ? String(row.polished_media_url) : null,
    thumbnailUrl: row.thumbnail_url ? String(row.thumbnail_url) : null,
    voiceId: row.voice_id ? String(row.voice_id) : null,
    hasCaptions: Boolean(row.has_captions),
    hasLogoOverlay: Boolean(row.has_logo_overlay),
    loudnessNormalized: Boolean(row.loudness_normalized),
    publishMode: String(row.publish_mode) as PublishMode,
    scheduledAt: row.scheduled_at ? String(row.scheduled_at) : null,
    publishedAt: row.published_at ? String(row.published_at) : null,
    publishedExternalUrl: row.published_external_url ? String(row.published_external_url) : null,
    approvalToken: String(row.approval_token),
    clientApprovalStatus: String(row.client_approval_status) as ContentItem["clientApprovalStatus"],
    clientFeedback: row.client_feedback ? String(row.client_feedback) : null,
    revisionCount: Number(row.revision_count),
    createdAt: String(row.created_at),
    updatedAt: String(row.updated_at),
  };
}

// ============================================================================
// Public Repository Operations
// ============================================================================

export function getWorkspace(workspaceId = DEFAULT_WORKSPACE_ID): Workspace {
  const db = getDb();
  const row = db
    .prepare("SELECT * FROM workspaces WHERE id = ?")
    .get(workspaceId) as Record<string, unknown>;
  return mapWorkspace(row);
}

export function getSecretProviderConfig(
  workspaceId = DEFAULT_WORKSPACE_ID
): SecretProviderConfig {
  const db = getDb();
  const row = db
    .prepare("SELECT * FROM provider_settings WHERE workspace_id = ?")
    .get(workspaceId) as unknown as RawSettingsRow;
  return {
    elevenLabsMode: (row.elevenlabs_mode || "local_preview") as SecretProviderConfig["elevenLabsMode"],
    elevenLabsApiKey: row.elevenlabs_api_key || process.env.ELEVENLABS_API_KEY || "",
    elevenLabsBaseUrl: row.elevenlabs_base_url || "https://api.elevenlabs.io",
    callcutProxyUrl: row.callcut_proxy_url || process.env.CALLCUT_PROXY_URL || "",
    defaultVoiceId: row.default_voice_id || "21m00Tcm4TlvDq8ikWAM",
    llmProvider: (row.llm_provider || "local") as SecretProviderConfig["llmProvider"],
    llmApiKey: row.llm_api_key || "",
    llmModel: row.llm_model || "gemini-2.5-flash",
    socialProvider: (row.social_provider || "mock") as SecretProviderConfig["socialProvider"],
    socialApiKey: row.social_api_key || "",
  };
}

export function getPublicProviderSettings(
  workspaceId = DEFAULT_WORKSPACE_ID
): ProviderSettings {
  const cfg = getSecretProviderConfig(workspaceId);
  return {
    elevenLabsMode: cfg.elevenLabsMode,
    elevenLabsApiKeySet: Boolean(cfg.elevenLabsApiKey),
    elevenLabsBaseUrl: cfg.elevenLabsBaseUrl,
    callcutProxyUrl: cfg.callcutProxyUrl,
    defaultVoiceId: cfg.defaultVoiceId,
    llmProvider: cfg.llmProvider,
    llmApiKeySet: Boolean(cfg.llmApiKey),
    llmModel: cfg.llmModel,
    socialProvider: cfg.socialProvider,
    socialApiKeySet: Boolean(cfg.socialApiKey),
    r2Configured: isR2Configured(),
    postgresConfigured: Boolean(process.env.DATABASE_URL),
  };
}

export function updateProviderSettings(
  patch: Partial<{
    elevenLabsMode: "local_preview" | "elevenlabs_byok" | "callcut_proxy";
    elevenLabsApiKey: string;
    elevenLabsBaseUrl: string;
    callcutProxyUrl: string;
    defaultVoiceId: string;
    llmProvider: "local" | "gemini" | "anthropic" | "openai";
    llmApiKey: string;
    llmModel: string;
    socialProvider: "mock" | "late" | "ayrshare" | "postiz";
    socialApiKey: string;
  }>,
  workspaceId = DEFAULT_WORKSPACE_ID
): ProviderSettings {
  const db = getDb();
  const cur = getSecretProviderConfig(workspaceId);
  db.prepare(
    `UPDATE provider_settings SET
      elevenlabs_mode = ?,
      elevenlabs_api_key = ?,
      elevenlabs_base_url = ?,
      callcut_proxy_url = ?,
      default_voice_id = ?,
      llm_provider = ?,
      llm_api_key = ?,
      llm_model = ?,
      social_provider = ?,
      social_api_key = ?
     WHERE workspace_id = ?`
  ).run(
    patch.elevenLabsMode ?? cur.elevenLabsMode,
    patch.elevenLabsApiKey !== undefined ? patch.elevenLabsApiKey : cur.elevenLabsApiKey,
    patch.elevenLabsBaseUrl ?? cur.elevenLabsBaseUrl,
    patch.callcutProxyUrl ?? cur.callcutProxyUrl,
    patch.defaultVoiceId ?? cur.defaultVoiceId,
    patch.llmProvider ?? cur.llmProvider,
    patch.llmApiKey !== undefined ? patch.llmApiKey : cur.llmApiKey,
    patch.llmModel ?? cur.llmModel,
    patch.socialProvider ?? cur.socialProvider,
    patch.socialApiKey !== undefined ? patch.socialApiKey : cur.socialApiKey,
    workspaceId
  );
  return getPublicProviderSettings(workspaceId);
}

export function getBrandProfile(workspaceId = DEFAULT_WORKSPACE_ID): BrandProfile {
  const db = getDb();
  const row = db
    .prepare("SELECT * FROM brand_profiles WHERE workspace_id = ? LIMIT 1")
    .get(workspaceId) as Record<string, unknown>;
  return mapBrand(row);
}

export function updateBrandProfile(
  patch: Partial<BrandProfile>,
  workspaceId = DEFAULT_WORKSPACE_ID
): BrandProfile {
  const db = getDb();
  const cur = getBrandProfile(workspaceId);
  const now = new Date().toISOString();
  db.prepare(
    `UPDATE brand_profiles SET
      name = ?, website_url = ?, tagline = ?, audience = ?, tone = ?,
      content_pillars = ?, primary_color = ?, accent_color = ?, font_family = ?,
      logo_asset_id = ?, default_voice_id = ?, default_voice_name = ?,
      default_mode = ?, hybrid_auto_approve_hours = ?, weekly_cadence = ?, updated_at = ?
     WHERE id = ?`
  ).run(
    patch.name ?? cur.name,
    patch.websiteUrl ?? cur.websiteUrl,
    patch.tagline ?? cur.tagline,
    patch.audience ?? cur.audience,
    patch.tone ?? cur.tone,
    JSON.stringify(patch.contentPillars ?? cur.contentPillars),
    patch.primaryColor ?? cur.primaryColor,
    patch.accentColor ?? cur.accentColor,
    patch.fontFamily ?? cur.fontFamily,
    patch.logoAssetId !== undefined ? patch.logoAssetId : cur.logoAssetId,
    patch.defaultVoiceId ?? cur.defaultVoiceId,
    patch.defaultVoiceName ?? cur.defaultVoiceName,
    patch.defaultMode ?? cur.defaultMode,
    patch.hybridAutoApproveHours ?? cur.hybridAutoApproveHours,
    JSON.stringify(patch.weeklyCadence ?? cur.weeklyCadence),
    now,
    cur.id
  );
  return getBrandProfile(workspaceId);
}

export function listBrandAssets(workspaceId = DEFAULT_WORKSPACE_ID): BrandAsset[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM brand_assets WHERE workspace_id = ? ORDER BY created_at DESC")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map(mapAsset);
}

export function createBrandAsset(
  input: Omit<BrandAsset, "id" | "createdAt">
): BrandAsset {
  const db = getDb();
  const id = `asset_${crypto.randomUUID().slice(0, 8)}`;
  const now = new Date().toISOString();
  db.prepare(
    `INSERT INTO brand_assets (id, workspace_id, tag, name, role, mime_type, storage_key, public_url, width, height, vision_summary, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  ).run(
    id,
    input.workspaceId,
    input.tag,
    input.name,
    input.role,
    input.mimeType,
    input.storageKey,
    input.publicUrl,
    input.width,
    input.height,
    input.visionSummary,
    now
  );
  const row = db.prepare("SELECT * FROM brand_assets WHERE id = ?").get(id) as Record<string, unknown>;
  return mapAsset(row);
}

export function updateBrandAssetRole(
  id: string,
  role: ReferenceRole,
  tag?: string
): BrandAsset | null {
  const db = getDb();
  const cur = db.prepare("SELECT * FROM brand_assets WHERE id = ?").get(id) as Record<string, unknown> | undefined;
  if (!cur) return null;
  db.prepare("UPDATE brand_assets SET role = ?, tag = ? WHERE id = ?").run(
    role,
    tag || String(cur.tag),
    id
  );
  const updated = db.prepare("SELECT * FROM brand_assets WHERE id = ?").get(id) as Record<string, unknown>;
  return mapAsset(updated);
}

export function deleteBrandAsset(id: string): boolean {
  const db = getDb();
  const res = db.prepare("DELETE FROM brand_assets WHERE id = ?").run(id);
  return Number(res.changes) > 0;
}

export function listSocialAccounts(workspaceId = DEFAULT_WORKSPACE_ID): SocialAccount[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM social_accounts WHERE workspace_id = ? ORDER BY id ASC")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map(mapSocialAccount);
}

export function updateSocialAccount(
  id: string,
  patch: Partial<Pick<SocialAccount, "connected" | "handle" | "publishMode" | "postingSlots" | "provider">>
): SocialAccount | null {
  const db = getDb();
  const row = db.prepare("SELECT * FROM social_accounts WHERE id = ?").get(id) as Record<string, unknown> | undefined;
  if (!row) return null;
  const cur = mapSocialAccount(row);
  db.prepare(
    `UPDATE social_accounts SET connected = ?, handle = ?, publish_mode = ?, posting_slots = ?, provider = ? WHERE id = ?`
  ).run(
    patch.connected !== undefined ? (patch.connected ? 1 : 0) : cur.connected ? 1 : 0,
    patch.handle ?? cur.handle,
    patch.publishMode ?? cur.publishMode,
    JSON.stringify(patch.postingSlots ?? cur.postingSlots),
    patch.provider ?? cur.provider,
    id
  );
  const updated = db.prepare("SELECT * FROM social_accounts WHERE id = ?").get(id) as Record<string, unknown>;
  return mapSocialAccount(updated);
}

export function listAgents(workspaceId = DEFAULT_WORKSPACE_ID): AgentDefinition[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM agents WHERE workspace_id = ? ORDER BY parent_agent_id IS NOT NULL, created_at ASC")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map(mapAgent);
}

export function createAgent(
  input: Omit<AgentDefinition, "id" | "createdAt">
): AgentDefinition {
  const db = getDb();
  const id = `agent_${crypto.randomUUID().slice(0, 8)}`;
  const now = new Date().toISOString();
  db.prepare(
    `INSERT INTO agents (
      id, workspace_id, parent_agent_id, name, handle, role, cursor_color, avatar_badge,
      system_prompt, allowed_tools, default_model_tier, schedule_cron, publish_mode, enabled, created_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  ).run(
    id,
    input.workspaceId,
    input.parentAgentId,
    input.name,
    input.handle,
    input.role,
    input.cursorColor,
    input.avatarBadge,
    input.systemPrompt,
    JSON.stringify(input.allowedTools),
    input.defaultModelTier,
    input.scheduleCron,
    input.publishMode,
    input.enabled ? 1 : 0,
    now
  );
  const row = db.prepare("SELECT * FROM agents WHERE id = ?").get(id) as Record<string, unknown>;
  return mapAgent(row);
}

export function updateAgent(
  id: string,
  patch: Partial<AgentDefinition>
): AgentDefinition | null {
  const db = getDb();
  const existing = db.prepare("SELECT * FROM agents WHERE id = ?").get(id) as Record<string, unknown> | undefined;
  if (!existing) return null;
  const cur = mapAgent(existing);
  db.prepare(
    `UPDATE agents SET
      name = ?, handle = ?, role = ?, cursor_color = ?, avatar_badge = ?,
      system_prompt = ?, allowed_tools = ?, default_model_tier = ?,
      schedule_cron = ?, publish_mode = ?, enabled = ?
     WHERE id = ?`
  ).run(
    patch.name ?? cur.name,
    patch.handle ?? cur.handle,
    patch.role ?? cur.role,
    patch.cursorColor ?? cur.cursorColor,
    patch.avatarBadge ?? cur.avatarBadge,
    patch.systemPrompt ?? cur.systemPrompt,
    JSON.stringify(patch.allowedTools ?? cur.allowedTools),
    patch.defaultModelTier ?? cur.defaultModelTier,
    patch.scheduleCron !== undefined ? patch.scheduleCron : cur.scheduleCron,
    patch.publishMode ?? cur.publishMode,
    patch.enabled !== undefined ? (patch.enabled ? 1 : 0) : cur.enabled ? 1 : 0,
    id
  );
  const row = db.prepare("SELECT * FROM agents WHERE id = ?").get(id) as Record<string, unknown>;
  return mapAgent(row);
}

export function deleteAgent(id: string): boolean {
  const db = getDb();
  const res = db.prepare("DELETE FROM agents WHERE id = ?").run(id);
  return Number(res.changes) > 0;
}

// Campaigns & Runs
export function createCampaign(input: {
  workspaceId?: string;
  title: string;
  brief: string;
  source: Campaign["source"];
}): Campaign {
  const db = getDb();
  const id = `camp_${crypto.randomUUID().slice(0, 8)}`;
  const now = new Date().toISOString();
  const wsId = input.workspaceId || DEFAULT_WORKSPACE_ID;
  db.prepare(
    `INSERT INTO campaigns (id, workspace_id, title, brief, source, status, created_at) VALUES (?, ?, ?, ?, ?, 'in_progress', ?)`
  ).run(id, wsId, input.title, input.brief, input.source, now);
  return {
    id,
    workspaceId: wsId,
    title: input.title,
    brief: input.brief,
    source: input.source,
    status: "in_progress",
    createdAt: now,
  };
}

export function updateCampaignStatus(id: string, status: Campaign["status"]): void {
  const db = getDb();
  db.prepare("UPDATE campaigns SET status = ? WHERE id = ?").run(status, id);
}

export function listCampaigns(workspaceId = DEFAULT_WORKSPACE_ID): Campaign[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM campaigns WHERE workspace_id = ? ORDER BY created_at DESC LIMIT 20")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map((r) => ({
    id: String(r.id),
    workspaceId: String(r.workspace_id),
    title: String(r.title),
    brief: String(r.brief),
    source: String(r.source) as Campaign["source"],
    status: String(r.status) as Campaign["status"],
    createdAt: String(r.created_at),
  }));
}

export function createAgentRun(input: {
  workspaceId?: string;
  leadAgentId: string;
  campaignId: string | null;
  brief: string;
}): AgentRun {
  const db = getDb();
  const id = `run_${crypto.randomUUID().slice(0, 8)}`;
  const now = new Date().toISOString();
  const wsId = input.workspaceId || DEFAULT_WORKSPACE_ID;
  db.prepare(
    `INSERT INTO agent_runs (id, workspace_id, lead_agent_id, campaign_id, brief, status, interrupt_notes, started_at)
     VALUES (?, ?, ?, ?, ?, 'running', '[]', ?)`
  ).run(id, wsId, input.leadAgentId, input.campaignId, input.brief, now);
  return {
    id,
    workspaceId: wsId,
    leadAgentId: input.leadAgentId,
    campaignId: input.campaignId,
    brief: input.brief,
    status: "running",
    interruptNotes: [],
    startedAt: now,
    completedAt: null,
    eventCount: 0,
  };
}

export function updateAgentRun(
  id: string,
  patch: Partial<{ status: AgentRun["status"]; interruptNote: string; completedAt: string | null }>
): void {
  const db = getDb();
  const existing = db.prepare("SELECT * FROM agent_runs WHERE id = ?").get(id) as Record<string, unknown> | undefined;
  if (!existing) return;
  const notes = parseJson<string[]>(existing.interrupt_notes, []);
  if (patch.interruptNote) notes.push(patch.interruptNote);
  db.prepare(
    `UPDATE agent_runs SET status = ?, interrupt_notes = ?, completed_at = ? WHERE id = ?`
  ).run(
    patch.status ?? String(existing.status),
    JSON.stringify(notes),
    patch.completedAt !== undefined ? patch.completedAt : (existing.completed_at ? String(existing.completed_at) : null),
    id
  );
}

export function listAgentRuns(workspaceId = DEFAULT_WORKSPACE_ID): AgentRun[] {
  const db = getDb();
  const rows = db
    .prepare(
      `SELECT r.*, (SELECT COUNT(*) FROM agent_events e WHERE e.run_id = r.id) AS event_count
       FROM agent_runs r WHERE r.workspace_id = ? ORDER BY r.started_at DESC LIMIT 20`
    )
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map((r) => ({
    id: String(r.id),
    workspaceId: String(r.workspace_id),
    leadAgentId: String(r.lead_agent_id),
    campaignId: r.campaign_id ? String(r.campaign_id) : null,
    brief: String(r.brief),
    status: String(r.status) as AgentRun["status"],
    interruptNotes: parseJson<string[]>(r.interrupt_notes, []),
    startedAt: String(r.started_at),
    completedAt: r.completed_at ? String(r.completed_at) : null,
    eventCount: Number(r.event_count || 0),
  }));
}

export function appendAgentEvent(event: AgentCursorEvent): AgentCursorEvent {
  const db = getDb();
  const id = event.id || `evt_${crypto.randomUUID().slice(0, 10)}`;
  db.prepare(
    `INSERT INTO agent_events (
      id, run_id, agent_id, parent_agent_id, agent_name, agent_handle, cursor_color,
      target_id, action, status_bubble, streamed_text_delta, drag_label, progress, timestamp_ms
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  ).run(
    id,
    event.runId,
    event.agentId,
    event.parentAgentId ?? null,
    event.agentName,
    event.agentHandle ?? null,
    event.cursorColor,
    event.targetId,
    event.action,
    event.statusBubble,
    event.streamedTextDelta ?? null,
    event.dragLabel ?? null,
    event.progress ?? null,
    event.timestampMs
  );
  return { ...event, id };
}

export function listRunEvents(runId: string): AgentCursorEvent[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM agent_events WHERE run_id = ? ORDER BY timestamp_ms ASC")
    .all(runId) as Array<Record<string, unknown>>;
  return rows.map((r) => ({
    id: String(r.id),
    runId: String(r.run_id),
    agentId: String(r.agent_id),
    parentAgentId: r.parent_agent_id ? String(r.parent_agent_id) : null,
    agentName: String(r.agent_name),
    agentHandle: r.agent_handle ? String(r.agent_handle) : undefined,
    cursorColor: String(r.cursor_color),
    targetId: String(r.target_id),
    action: String(r.action) as AgentCursorEvent["action"],
    statusBubble: String(r.status_bubble),
    streamedTextDelta: r.streamed_text_delta ? String(r.streamed_text_delta) : undefined,
    dragLabel: r.drag_label ? String(r.drag_label) : undefined,
    progress: r.progress !== null && r.progress !== undefined ? Number(r.progress) : undefined,
    timestampMs: Number(r.timestamp_ms),
  }));
}

// Content Items
export function listContentItems(workspaceId = DEFAULT_WORKSPACE_ID): ContentItem[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM content_items WHERE workspace_id = ? ORDER BY created_at DESC")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map(mapContentItem);
}

export function getContentItem(id: string): ContentItem | null {
  const db = getDb();
  const row = db.prepare("SELECT * FROM content_items WHERE id = ?").get(id) as Record<string, unknown> | undefined;
  return row ? mapContentItem(row) : null;
}

export function getContentItemByApprovalToken(token: string): ContentItem | null {
  const db = getDb();
  const row = db
    .prepare("SELECT * FROM content_items WHERE approval_token = ?")
    .get(token) as Record<string, unknown> | undefined;
  return row ? mapContentItem(row) : null;
}

export function createContentItem(
  input: Omit<
    ContentItem,
    "id" | "approvalToken" | "clientApprovalStatus" | "clientFeedback" | "revisionCount" | "createdAt" | "updatedAt"
  >
): ContentItem {
  const db = getDb();
  const id = `post_${crypto.randomUUID().slice(0, 8)}`;
  const token = `approve_${crypto.randomUUID().slice(0, 10)}`;
  const now = new Date().toISOString();
  db.prepare(
    `INSERT INTO content_items (
      id, workspace_id, campaign_id, title, platforms, content_type, state,
      hook, caption, hashtags, cta_text, seedance_model_tier, resolution, aspect_ratio,
      duration_seconds, reference_asset_ids, prompt, shot_plan, raw_media_url, polished_media_url,
      thumbnail_url, voice_id, has_captions, has_logo_overlay, loudness_normalized, publish_mode,
      scheduled_at, published_at, published_external_url, approval_token, client_approval_status,
      client_feedback, revision_count, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', NULL, 0, ?, ?)`
  ).run(
    id,
    input.workspaceId,
    input.campaignId,
    input.title,
    JSON.stringify(input.platforms),
    input.contentType,
    input.state,
    input.hook,
    input.caption,
    JSON.stringify(input.hashtags),
    input.ctaText,
    input.seedanceModelTier,
    input.resolution,
    input.aspectRatio,
    input.durationSeconds,
    JSON.stringify(input.referenceAssetIds),
    input.prompt,
    input.shotPlan ? JSON.stringify(input.shotPlan) : null,
    input.rawMediaUrl,
    input.polishedMediaUrl,
    input.thumbnailUrl,
    input.voiceId,
    input.hasCaptions ? 1 : 0,
    input.hasLogoOverlay ? 1 : 0,
    input.loudnessNormalized ? 1 : 0,
    input.publishMode,
    input.scheduledAt,
    input.publishedAt,
    input.publishedExternalUrl,
    token,
    now,
    now
  );
  return getContentItem(id)!;
}

export function updateContentItem(
  id: string,
  patch: Partial<ContentItem>
): ContentItem | null {
  const db = getDb();
  const cur = getContentItem(id);
  if (!cur) return null;
  const now = new Date().toISOString();
  db.prepare(
    `UPDATE content_items SET
      title = ?, platforms = ?, content_type = ?, state = ?, hook = ?, caption = ?,
      hashtags = ?, cta_text = ?, seedance_model_tier = ?, resolution = ?, aspect_ratio = ?,
      duration_seconds = ?, reference_asset_ids = ?, prompt = ?, shot_plan = ?,
      raw_media_url = ?, polished_media_url = ?, thumbnail_url = ?, voice_id = ?,
      has_captions = ?, has_logo_overlay = ?, loudness_normalized = ?, publish_mode = ?,
      scheduled_at = ?, published_at = ?, published_external_url = ?,
      client_approval_status = ?, client_feedback = ?, revision_count = ?, updated_at = ?
     WHERE id = ?`
  ).run(
    patch.title ?? cur.title,
    JSON.stringify(patch.platforms ?? cur.platforms),
    patch.contentType ?? cur.contentType,
    patch.state ?? cur.state,
    patch.hook ?? cur.hook,
    patch.caption ?? cur.caption,
    JSON.stringify(patch.hashtags ?? cur.hashtags),
    patch.ctaText ?? cur.ctaText,
    patch.seedanceModelTier ?? cur.seedanceModelTier,
    patch.resolution ?? cur.resolution,
    patch.aspectRatio ?? cur.aspectRatio,
    patch.durationSeconds ?? cur.durationSeconds,
    JSON.stringify(patch.referenceAssetIds ?? cur.referenceAssetIds),
    patch.prompt ?? cur.prompt,
    patch.shotPlan !== undefined
      ? patch.shotPlan
        ? JSON.stringify(patch.shotPlan)
        : null
      : cur.shotPlan
      ? JSON.stringify(cur.shotPlan)
      : null,
    patch.rawMediaUrl !== undefined ? patch.rawMediaUrl : cur.rawMediaUrl,
    patch.polishedMediaUrl !== undefined ? patch.polishedMediaUrl : cur.polishedMediaUrl,
    patch.thumbnailUrl !== undefined ? patch.thumbnailUrl : cur.thumbnailUrl,
    patch.voiceId !== undefined ? patch.voiceId : cur.voiceId,
    patch.hasCaptions !== undefined ? (patch.hasCaptions ? 1 : 0) : cur.hasCaptions ? 1 : 0,
    patch.hasLogoOverlay !== undefined ? (patch.hasLogoOverlay ? 1 : 0) : cur.hasLogoOverlay ? 1 : 0,
    patch.loudnessNormalized !== undefined ? (patch.loudnessNormalized ? 1 : 0) : cur.loudnessNormalized ? 1 : 0,
    patch.publishMode ?? cur.publishMode,
    patch.scheduledAt !== undefined ? patch.scheduledAt : cur.scheduledAt,
    patch.publishedAt !== undefined ? patch.publishedAt : cur.publishedAt,
    patch.publishedExternalUrl !== undefined ? patch.publishedExternalUrl : cur.publishedExternalUrl,
    patch.clientApprovalStatus ?? cur.clientApprovalStatus,
    patch.clientFeedback !== undefined ? patch.clientFeedback : cur.clientFeedback,
    patch.revisionCount ?? cur.revisionCount,
    now,
    id
  );
  return getContentItem(id);
}

// ============================================================================
// Atomic Double-Entry Credit Ledger & Generation Jobs
// ============================================================================

export function reserveCreditsAndCreateJob(params: {
  workspaceId?: string;
  contentItemId: string | null;
  provider: GenerationJob["provider"];
  tier: SeedanceModelTier;
  resolution: GenerationJob["resolution"];
  durationSeconds: number;
  credits: number;
  note: string;
}): { ok: true; job: GenerationJob } | { ok: false; error: string } {
  const db = getDb();
  const wsId = params.workspaceId || DEFAULT_WORKSPACE_ID;
  const ws = getWorkspace(wsId);
  const isFreeTier = params.tier === "seedance_2_0_free" || params.tier === "seedance_2_5_free";

  if (isFreeTier && params.credits > 0 && ws.dailyFreeSpent + params.credits > ws.dailyFreeCap) {
    return {
      ok: false,
      error: "Global daily free-tier spend cap reached. Switch to Pro or enter an ElevenLabs BYOK key in Settings.",
    };
  }

  if (params.credits > 0 && ws.creditBalance < params.credits) {
    return {
      ok: false,
      error: `Insufficient credits (${params.credits} required, ${ws.creditBalance} available). Top up credits or add your ElevenLabs BYOK key.`,
    };
  }

  const jobId = `job_${crypto.randomUUID().slice(0, 8)}`;
  const now = new Date().toISOString();

  db.exec("BEGIN IMMEDIATE");
  try {
    if (params.credits > 0) {
      db.prepare(
        "UPDATE workspaces SET credit_balance = credit_balance - ?, daily_free_spent = daily_free_spent + ? WHERE id = ?"
      ).run(params.credits, isFreeTier ? params.credits : 0, wsId);

      db.prepare(
        "INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, 'reserve', ?, ?, ?)"
      ).run(`led_${crypto.randomUUID().slice(0, 8)}`, wsId, -params.credits, jobId, params.note, now);
    }

    db.prepare(
      `INSERT INTO generation_jobs (
        id, workspace_id, content_item_id, provider, external_job_id, tier, resolution,
        duration_seconds, credits_reserved, credits_refunded, status, output_url, error_message, created_at, updated_at
      ) VALUES (?, ?, ?, ?, NULL, ?, ?, ?, ?, 0, 'running', NULL, NULL, ?, ?)`
    ).run(
      jobId,
      wsId,
      params.contentItemId,
      params.provider,
      params.tier,
      params.resolution,
      params.durationSeconds,
      params.credits,
      now,
      now
    );

    db.exec("COMMIT");
  } catch (err) {
    db.exec("ROLLBACK");
    throw err;
  }

  const row = db.prepare("SELECT * FROM generation_jobs WHERE id = ?").get(jobId) as Record<string, unknown>;
  return {
    ok: true,
    job: mapGenerationJob(row),
  };
}

export function completeGenerationJob(
  jobId: string,
  outputUrl: string,
  externalJobId?: string
): void {
  const db = getDb();
  const now = new Date().toISOString();
  db.prepare(
    `UPDATE generation_jobs SET status = 'completed', output_url = ?, external_job_id = COALESCE(?, external_job_id), updated_at = ? WHERE id = ?`
  ).run(outputUrl, externalJobId ?? null, now, jobId);
}

export function failAndRefundGenerationJob(jobId: string, errorMessage: string): void {
  const db = getDb();
  const now = new Date().toISOString();
  const row = db
    .prepare("SELECT * FROM generation_jobs WHERE id = ?")
    .get(jobId) as Record<string, unknown> | undefined;
  if (!row) return;
  const reserved = Number(row.credits_reserved);
  const alreadyRefunded = Number(row.credits_refunded);
  const wsId = String(row.workspace_id);

  db.exec("BEGIN IMMEDIATE");
  try {
    db.prepare(
      `UPDATE generation_jobs SET status = 'failed', error_message = ?, credits_refunded = ?, updated_at = ? WHERE id = ?`
    ).run(errorMessage, reserved, now, jobId);

    if (reserved > 0 && alreadyRefunded === 0) {
      db.prepare("UPDATE workspaces SET credit_balance = credit_balance + ? WHERE id = ?").run(
        reserved,
        wsId
      );
      db.prepare(
        "INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, 'refund', ?, ?, ?)"
      ).run(
        `led_${crypto.randomUUID().slice(0, 8)}`,
        wsId,
        reserved,
        jobId,
        `Automatic refund on failure: ${errorMessage.slice(0, 80)}`,
        now
      );
    }
    db.exec("COMMIT");
  } catch (err) {
    db.exec("ROLLBACK");
    throw err;
  }
}

export function grantOrSwitchPlan(params: {
  workspaceId?: string;
  plan?: PlanTier;
  topUpCredits?: number;
  note?: string;
}): Workspace {
  const db = getDb();
  const wsId = params.workspaceId || DEFAULT_WORKSPACE_ID;
  const now = new Date().toISOString();

  db.exec("BEGIN IMMEDIATE");
  try {
    if (params.plan) {
      const planSpec = PLAN_PRICING.find((p) => p.id === params.plan) || PLAN_PRICING[0];
      db.prepare(
        "UPDATE workspaces SET plan = ?, monthly_credits = ?, credit_balance = credit_balance + ? WHERE id = ?"
      ).run(planSpec.id, planSpec.creditsMonthly, planSpec.creditsMonthly, wsId);
      db.prepare(
        "INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, 'upgrade', NULL, ?, ?)"
      ).run(
        `led_${crypto.randomUUID().slice(0, 8)}`,
        wsId,
        planSpec.creditsMonthly,
        params.note || `Switched to ${planSpec.name} plan (+${planSpec.creditsMonthly} credits)`,
        now
      );
    } else if (params.topUpCredits && params.topUpCredits > 0) {
      db.prepare("UPDATE workspaces SET credit_balance = credit_balance + ? WHERE id = ?").run(
        params.topUpCredits,
        wsId
      );
      db.prepare(
        "INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, 'topup', NULL, ?, ?)"
      ).run(
        `led_${crypto.randomUUID().slice(0, 8)}`,
        wsId,
        params.topUpCredits,
        params.note || `Credit pack top-up (+${params.topUpCredits} credits)`,
        now
      );
    }
    db.exec("COMMIT");
  } catch (err) {
    db.exec("ROLLBACK");
    throw err;
  }
  return getWorkspace(wsId);
}

function mapGenerationJob(row: Record<string, unknown>): GenerationJob {
  return {
    id: String(row.id),
    workspaceId: String(row.workspace_id),
    contentItemId: row.content_item_id ? String(row.content_item_id) : null,
    provider: String(row.provider) as GenerationJob["provider"],
    externalJobId: row.external_job_id ? String(row.external_job_id) : null,
    tier: String(row.tier) as SeedanceModelTier,
    resolution: String(row.resolution) as GenerationJob["resolution"],
    durationSeconds: Number(row.duration_seconds),
    creditsReserved: Number(row.credits_reserved),
    creditsRefunded: Number(row.credits_refunded),
    status: String(row.status) as GenerationJob["status"],
    outputUrl: row.output_url ? String(row.output_url) : null,
    errorMessage: row.error_message ? String(row.error_message) : null,
    createdAt: String(row.created_at),
    updatedAt: String(row.updated_at),
  };
}

export function listGenerationJobs(workspaceId = DEFAULT_WORKSPACE_ID): GenerationJob[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM generation_jobs WHERE workspace_id = ? ORDER BY created_at DESC LIMIT 30")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map(mapGenerationJob);
}

export function listCreditLedger(workspaceId = DEFAULT_WORKSPACE_ID): CreditLedgerEntry[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM credit_ledger WHERE workspace_id = ? ORDER BY created_at DESC LIMIT 40")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map((r) => ({
    id: String(r.id),
    workspaceId: String(r.workspace_id),
    delta: Number(r.delta),
    reason: String(r.reason) as CreditLedgerEntry["reason"],
    jobId: r.job_id ? String(r.job_id) : null,
    note: String(r.note),
    createdAt: String(r.created_at),
  }));
}

// Brand Memories
export function listBrandMemories(workspaceId = DEFAULT_WORKSPACE_ID): BrandMemory[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM brand_memories WHERE workspace_id = ? ORDER BY created_at DESC")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map((r) => ({
    id: String(r.id),
    workspaceId: String(r.workspace_id),
    rule: String(r.rule),
    category: String(r.category) as BrandMemory["category"],
    source: String(r.source) as BrandMemory["source"],
    createdAt: String(r.created_at),
  }));
}

export function addBrandMemory(input: {
  workspaceId?: string;
  rule: string;
  category: BrandMemory["category"];
  source: BrandMemory["source"];
}): BrandMemory {
  const db = getDb();
  const id = `mem_${crypto.randomUUID().slice(0, 8)}`;
  const now = new Date().toISOString();
  const wsId = input.workspaceId || DEFAULT_WORKSPACE_ID;
  db.prepare(
    "INSERT INTO brand_memories (id, workspace_id, rule, category, source, created_at) VALUES (?, ?, ?, ?, ?, ?)"
  ).run(id, wsId, input.rule, input.category, input.source, now);
  return {
    id,
    workspaceId: wsId,
    rule: input.rule,
    category: input.category,
    source: input.source,
    createdAt: now,
  };
}

export function deleteBrandMemory(id: string): void {
  const db = getDb();
  db.prepare("DELETE FROM brand_memories WHERE id = ?").run(id);
}

// Metrics & Strategy Retro
export function listPostMetrics(workspaceId = DEFAULT_WORKSPACE_ID): PostMetric[] {
  const db = getDb();
  const rows = db
    .prepare("SELECT * FROM post_metrics WHERE workspace_id = ? ORDER BY synced_at DESC")
    .all(workspaceId) as Array<Record<string, unknown>>;
  return rows.map((r) => ({
    id: String(r.id),
    workspaceId: String(r.workspace_id),
    contentItemId: String(r.content_item_id),
    platform: String(r.platform) as SocialPlatform,
    window: String(r.window) as "48h" | "7d",
    views: Number(r.views),
    likes: Number(r.likes),
    comments: Number(r.comments),
    shares: Number(r.shares),
    saves: Number(r.saves),
    engagementRate: Number(r.engagement_rate),
    syncedAt: String(r.synced_at),
  }));
}

export function upsertPostMetric(metric: Omit<PostMetric, "id">): PostMetric {
  const db = getDb();
  const id = `met_${crypto.randomUUID().slice(0, 8)}`;
  db.prepare(
    `INSERT INTO post_metrics (id, workspace_id, content_item_id, platform, window, views, likes, comments, shares, saves, engagement_rate, synced_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`
  ).run(
    id,
    metric.workspaceId,
    metric.contentItemId,
    metric.platform,
    metric.window,
    metric.views,
    metric.likes,
    metric.comments,
    metric.shares,
    metric.saves,
    metric.engagementRate,
    metric.syncedAt
  );
  return { ...metric, id };
}

export function computeStrategyRetro(workspaceId = DEFAULT_WORKSPACE_ID): StrategyRetro {
  const metrics = listPostMetrics(workspaceId);
  const byPlatform = new Map<SocialPlatform, { sum: number; count: number }>();
  for (const m of metrics) {
    const cur = byPlatform.get(m.platform) || { sum: 0, count: 0 };
    cur.sum += m.engagementRate;
    cur.count += 1;
    byPlatform.set(m.platform, cur);
  }

  let topPlatform: SocialPlatform = "tiktok";
  let bestRate = 0;
  for (const [plat, agg] of byPlatform.entries()) {
    const avg = agg.sum / Math.max(1, agg.count);
    if (avg > bestRate) {
      bestRate = avg;
      topPlatform = plat;
    }
  }

  const avgEngagementRate =
    metrics.length > 0
      ? Number(
          (metrics.reduce((acc, m) => acc + m.engagementRate, 0) / metrics.length).toFixed(1)
        )
      : 12.4;

  return {
    generatedAt: new Date().toISOString(),
    topPlatform,
    bestHookPattern: "Under-2.5s visual motion reveal anchored to @product1 + wet asphalt reflections",
    avgEngagementRate,
    recommendations: [
      `Double down on ${topPlatform === "tiktok" ? "TikTok" : topPlatform} vertical Seedance 2.5 hooks with product close-ups in frame 1.`,
      "Keep LinkedIn carousels data-led (specific gram/percentage benchmarks) with zero fluff.",
      "Schedule hero Reels between 18:00–19:30 local time where 48h save rates peak (+28%).",
    ],
  };
}

export function getWorkspaceSnapshot(
  workspaceId = DEFAULT_WORKSPACE_ID
): WorkspaceSnapshot {
  return {
    workspace: getWorkspace(workspaceId),
    brand: getBrandProfile(workspaceId),
    assets: listBrandAssets(workspaceId),
    socialAccounts: listSocialAccounts(workspaceId),
    agents: listAgents(workspaceId),
    runs: listAgentRuns(workspaceId),
    campaigns: listCampaigns(workspaceId),
    contentItems: listContentItems(workspaceId),
    generationJobs: listGenerationJobs(workspaceId),
    memories: listBrandMemories(workspaceId),
    metrics: listPostMetrics(workspaceId),
    ledger: listCreditLedger(workspaceId),
    settings: getPublicProviderSettings(workspaceId),
    retro: computeStrategyRetro(workspaceId),
  };
}

export async function saveUploadedBrandAsset(params: {
  workspaceId?: string;
  filename: string;
  mimeType: string;
  buffer: Buffer;
  role: ReferenceRole;
  tag: string;
  visionSummary?: string;
}): Promise<BrandAsset> {
  const ext = path.extname(params.filename) || (params.mimeType.includes("png") ? ".png" : ".jpg");
  const saved = await saveMediaBuffer({
    folder: "assets",
    extension: ext,
    buffer: params.buffer,
    contentType: params.mimeType,
  });

  const cleanName = params.filename.replace(/\.[^/.]+$/, "").replace(/[-_]+/g, " ");
  const autoVision =
    params.visionSummary ||
    `Uploaded ${params.role.replace("_", " ")} reference (${cleanName}) indexed for Seedance 2.5 / 2.0 grounding.`;

  return createBrandAsset({
    workspaceId: params.workspaceId || DEFAULT_WORKSPACE_ID,
    tag: params.tag,
    name: cleanName || params.tag,
    role: params.role,
    mimeType: params.mimeType,
    storageKey: saved.storageKey,
    publicUrl: saved.publicUrl,
    width: 1080,
    height: 1080,
    visionSummary: autoVision,
  });
}
