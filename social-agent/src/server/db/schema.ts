import {
  pgTable,
  text,
  integer,
  boolean,
  jsonb,
  doublePrecision,
  timestamp,
} from "drizzle-orm/pg-core";

/**
 * Production PostgreSQL schema (Neon / Supabase via Drizzle ORM).
 * Mirrored 1:1 by the zero-setup local SQLite store in `src/server/db/sqlite-store.ts`.
 */

export const workspaces = pgTable("workspaces", {
  id: text("id").primaryKey(),
  name: text("name").notNull(),
  plan: text("plan").notNull().default("free"),
  stripeCustomerId: text("stripe_customer_id"),
  creditBalance: integer("credit_balance").notNull().default(20),
  monthlyCredits: integer("monthly_credits").notNull().default(20),
  dailyFreeSpent: integer("daily_free_spent").notNull().default(0),
  dailyFreeCap: integer("daily_free_cap").notNull().default(5000),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

export const agents = pgTable("agents", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  parentAgentId: text("parent_agent_id"),
  name: text("name").notNull(),
  handle: text("handle").notNull(),
  role: text("role").notNull(),
  cursorColor: text("cursor_color").notNull(),
  avatarBadge: text("avatar_badge").notNull(),
  systemPrompt: text("system_prompt").notNull(),
  allowedTools: jsonb("allowed_tools").$type<string[]>().notNull(),
  defaultModelTier: text("default_model_tier").notNull().default("seedance_2_5_free"),
  scheduleCron: text("schedule_cron"),
  publishMode: text("publish_mode").notNull().default("approval"),
  enabled: boolean("enabled").notNull().default(true),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

export const agentRuns = pgTable("agent_runs", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  leadAgentId: text("lead_agent_id").notNull(),
  campaignId: text("campaign_id"),
  brief: text("brief").notNull(),
  status: text("status").notNull().default("running"),
  interruptNotes: jsonb("interrupt_notes").$type<string[]>().notNull(),
  startedAt: timestamp("started_at").defaultNow().notNull(),
  completedAt: timestamp("completed_at"),
});

export const agentEvents = pgTable("agent_events", {
  id: text("id").primaryKey(),
  runId: text("run_id").notNull(),
  agentId: text("agent_id").notNull(),
  parentAgentId: text("parent_agent_id"),
  agentName: text("agent_name").notNull(),
  agentHandle: text("agent_handle"),
  cursorColor: text("cursor_color").notNull(),
  targetId: text("target_id").notNull(),
  action: text("action").notNull(),
  statusBubble: text("status_bubble").notNull(),
  streamedTextDelta: text("streamed_text_delta"),
  dragLabel: text("drag_label"),
  progress: doublePrecision("progress"),
  timestampMs: integer("timestamp_ms").notNull(),
});

export const brandProfiles = pgTable("brand_profiles", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  name: text("name").notNull(),
  websiteUrl: text("website_url").notNull(),
  tagline: text("tagline").notNull(),
  audience: text("audience").notNull(),
  tone: text("tone").notNull(),
  contentPillars: jsonb("content_pillars").$type<string[]>().notNull(),
  primaryColor: text("primary_color").notNull(),
  accentColor: text("accent_color").notNull(),
  fontFamily: text("font_family").notNull(),
  logoAssetId: text("logo_asset_id"),
  defaultVoiceId: text("default_voice_id").notNull(),
  defaultVoiceName: text("default_voice_name").notNull(),
  defaultMode: text("default_mode").notNull().default("approval"),
  hybridAutoApproveHours: integer("hybrid_auto_approve_hours").notNull().default(12),
  weeklyCadence: jsonb("weekly_cadence").$type<Record<string, number>>().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().notNull(),
});

export const brandAssets = pgTable("brand_assets", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  tag: text("tag").notNull(),
  name: text("name").notNull(),
  role: text("role").notNull(),
  mimeType: text("mime_type").notNull(),
  storageKey: text("storage_key").notNull(),
  publicUrl: text("public_url").notNull(),
  width: integer("width").notNull(),
  height: integer("height").notNull(),
  visionSummary: text("vision_summary").notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

export const socialAccounts = pgTable("social_accounts", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  platform: text("platform").notNull(),
  handle: text("handle").notNull(),
  displayName: text("display_name").notNull(),
  connected: boolean("connected").notNull().default(false),
  provider: text("provider").notNull().default("mock"),
  externalAccountId: text("external_account_id"),
  publishMode: text("publish_mode").notNull().default("approval"),
  postingSlots: jsonb("posting_slots").$type<string[]>().notNull(),
  followers: integer("followers").notNull().default(0),
});

export const campaigns = pgTable("campaigns", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  title: text("title").notNull(),
  brief: text("brief").notNull(),
  source: text("source").notNull().default("manual"),
  status: text("status").notNull().default("planning"),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

export const contentItems = pgTable("content_items", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  campaignId: text("campaign_id"),
  title: text("title").notNull(),
  platforms: jsonb("platforms").$type<string[]>().notNull(),
  contentType: text("content_type").notNull(),
  state: text("state").notNull().default("planned"),
  hook: text("hook").notNull(),
  caption: text("caption").notNull(),
  hashtags: jsonb("hashtags").$type<string[]>().notNull(),
  ctaText: text("cta_text").notNull(),
  seedanceModelTier: text("seedance_model_tier").notNull(),
  resolution: text("resolution").notNull().default("480p"),
  aspectRatio: text("aspect_ratio").notNull().default("9:16"),
  durationSeconds: integer("duration_seconds").notNull().default(5),
  referenceAssetIds: jsonb("reference_asset_ids").$type<string[]>().notNull(),
  prompt: text("prompt").notNull(),
  shotPlan: jsonb("shot_plan"),
  rawMediaUrl: text("raw_media_url"),
  polishedMediaUrl: text("polished_media_url"),
  thumbnailUrl: text("thumbnail_url"),
  voiceId: text("voice_id"),
  hasCaptions: boolean("has_captions").notNull().default(true),
  hasLogoOverlay: boolean("has_logo_overlay").notNull().default(true),
  loudnessNormalized: boolean("loudness_normalized").notNull().default(true),
  publishMode: text("publish_mode").notNull().default("approval"),
  scheduledAt: text("scheduled_at"),
  publishedAt: text("published_at"),
  publishedExternalUrl: text("published_external_url"),
  approvalToken: text("approval_token").notNull(),
  clientApprovalStatus: text("client_approval_status").notNull().default("pending"),
  clientFeedback: text("client_feedback"),
  revisionCount: integer("revision_count").notNull().default(0),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().notNull(),
});

export const generationJobs = pgTable("generation_jobs", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  contentItemId: text("content_item_id"),
  provider: text("provider").notNull(),
  externalJobId: text("external_job_id"),
  tier: text("tier").notNull(),
  resolution: text("resolution").notNull(),
  durationSeconds: integer("duration_seconds").notNull(),
  creditsReserved: integer("credits_reserved").notNull(),
  creditsRefunded: integer("credits_refunded").notNull().default(0),
  status: text("status").notNull().default("queued"),
  outputUrl: text("output_url"),
  errorMessage: text("error_message"),
  createdAt: timestamp("created_at").defaultNow().notNull(),
  updatedAt: timestamp("updated_at").defaultNow().notNull(),
});

export const brandMemories = pgTable("brand_memories", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  rule: text("rule").notNull(),
  category: text("category").notNull(),
  source: text("source").notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});

export const postMetrics = pgTable("post_metrics", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  contentItemId: text("content_item_id").notNull(),
  platform: text("platform").notNull(),
  window: text("window").notNull(),
  views: integer("views").notNull(),
  likes: integer("likes").notNull(),
  comments: integer("comments").notNull(),
  shares: integer("shares").notNull(),
  saves: integer("saves").notNull(),
  engagementRate: doublePrecision("engagement_rate").notNull(),
  syncedAt: timestamp("synced_at").defaultNow().notNull(),
});

export const creditLedger = pgTable("credit_ledger", {
  id: text("id").primaryKey(),
  workspaceId: text("workspace_id").notNull(),
  delta: integer("delta").notNull(),
  reason: text("reason").notNull(),
  jobId: text("job_id"),
  note: text("note").notNull(),
  createdAt: timestamp("created_at").defaultNow().notNull(),
});
