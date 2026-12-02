export type PlanTier = "free" | "creator" | "growth" | "agency";

export type SeedanceModelTier =
  | "seedance_2_0_free"
  | "seedance_2_5_free"
  | "seedance_2_5_pro"
  | "ai_image";

export type VideoResolution = "480p" | "720p" | "1080p";
export type AspectRatio = "9:16" | "1:1" | "16:9" | "4:5";

export type ReferenceRole =
  | "start_frame"
  | "end_frame"
  | "product"
  | "founder"
  | "logo"
  | "style"
  | "broll"
  | "voice_audio";

export type SocialPlatform =
  | "instagram"
  | "tiktok"
  | "youtube_shorts"
  | "linkedin"
  | "x";

export type PublishMode = "approval" | "hybrid" | "autopilot";

export type ContentType = "reel_video" | "static_image" | "carousel";

export type ContentItemState =
  | "planned"
  | "generating_media"
  | "polishing"
  | "awaiting_approval"
  | "revising"
  | "approved_scheduled"
  | "rejected"
  | "publishing"
  | "published"
  | "failed";

export type AgentRoleType =
  | "lead"
  | "strategist"
  | "seedance_producer"
  | "image_designer"
  | "voice_sfx"
  | "brand_polisher"
  | "publisher";

export type AgentCursorAction =
  | "move"
  | "click"
  | "drag_start"
  | "drag_drop"
  | "type_stream"
  | "generating"
  | "paused"
  | "idle";

export interface AgentCursorEvent {
  id?: string;
  runId: string;
  agentId: string;
  parentAgentId?: string | null;
  agentName: string;
  agentHandle?: string;
  cursorColor: string;
  targetId: string;
  action: AgentCursorAction;
  statusBubble: string;
  streamedTextDelta?: string;
  dragLabel?: string;
  progress?: number;
  timestampMs: number;
}

export interface Workspace {
  id: string;
  name: string;
  plan: PlanTier;
  creditBalance: number;
  monthlyCredits: number;
  dailyFreeSpent: number;
  dailyFreeCap: number;
  createdAt: string;
}

export interface BrandProfile {
  id: string;
  workspaceId: string;
  name: string;
  websiteUrl: string;
  tagline: string;
  audience: string;
  tone: string;
  contentPillars: string[];
  primaryColor: string;
  accentColor: string;
  fontFamily: string;
  logoAssetId: string | null;
  defaultVoiceId: string;
  defaultVoiceName: string;
  defaultMode: PublishMode;
  hybridAutoApproveHours: number;
  weeklyCadence: Record<SocialPlatform, number>;
  updatedAt: string;
}

export interface BrandAsset {
  id: string;
  workspaceId: string;
  tag: string; // e.g. "@product1", "@frame1", "@logo"
  name: string;
  role: ReferenceRole;
  mimeType: string;
  storageKey: string;
  publicUrl: string;
  width: number;
  height: number;
  visionSummary: string;
  createdAt: string;
}

export interface SocialAccount {
  id: string;
  workspaceId: string;
  platform: SocialPlatform;
  handle: string;
  displayName: string;
  connected: boolean;
  provider: "mock" | "late" | "ayrshare" | "postiz";
  externalAccountId: string | null;
  publishMode: PublishMode;
  postingSlots: string[]; // e.g. ["Tue 09:00", "Thu 12:30"]
  followers: number;
}

export interface AgentDefinition {
  id: string;
  workspaceId: string;
  parentAgentId: string | null;
  name: string;
  handle: string; // e.g. "@Strategist"
  role: AgentRoleType;
  cursorColor: string;
  avatarBadge: string;
  systemPrompt: string;
  allowedTools: string[];
  defaultModelTier: SeedanceModelTier;
  scheduleCron: string | null;
  publishMode: PublishMode;
  enabled: boolean;
  createdAt: string;
}

export interface AgentRun {
  id: string;
  workspaceId: string;
  leadAgentId: string;
  campaignId: string | null;
  brief: string;
  status: "running" | "paused" | "completed" | "failed";
  interruptNotes: string[];
  startedAt: string;
  completedAt: string | null;
  eventCount: number;
}

export interface Campaign {
  id: string;
  workspaceId: string;
  title: string;
  brief: string;
  source: "weekly_cron" | "voice_brief" | "manual";
  status: "planning" | "in_progress" | "awaiting_approval" | "scheduled" | "completed";
  createdAt: string;
}

export interface ShotPlan {
  cinematographicPrompt: string;
  hookText: string;
  voiceoverScript: string;
  sfxPrompt: string;
  ctaText: string;
  cameraMove: string;
  lightingMood: string;
  boundTags: string[];
  estimatedCredits: number;
}

export interface ContentItem {
  id: string;
  workspaceId: string;
  campaignId: string | null;
  title: string;
  platforms: SocialPlatform[];
  contentType: ContentType;
  state: ContentItemState;
  hook: string;
  caption: string;
  hashtags: string[];
  ctaText: string;
  seedanceModelTier: SeedanceModelTier;
  resolution: VideoResolution;
  aspectRatio: AspectRatio;
  durationSeconds: number;
  referenceAssetIds: string[];
  prompt: string;
  shotPlan: ShotPlan | null;
  rawMediaUrl: string | null;
  polishedMediaUrl: string | null;
  thumbnailUrl: string | null;
  voiceId: string | null;
  hasCaptions: boolean;
  hasLogoOverlay: boolean;
  loudnessNormalized: boolean;
  publishMode: PublishMode;
  scheduledAt: string | null;
  publishedAt: string | null;
  publishedExternalUrl: string | null;
  approvalToken: string;
  clientApprovalStatus: "pending" | "approved" | "changes_requested";
  clientFeedback: string | null;
  revisionCount: number;
  createdAt: string;
  updatedAt: string;
}

export interface GenerationJob {
  id: string;
  workspaceId: string;
  contentItemId: string | null;
  provider: "elevenlabs_direct" | "callcut_proxy" | "local_ffmpeg";
  externalJobId: string | null;
  tier: SeedanceModelTier;
  resolution: VideoResolution;
  durationSeconds: number;
  creditsReserved: number;
  creditsRefunded: number;
  status: "queued" | "running" | "completed" | "failed";
  outputUrl: string | null;
  errorMessage: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface BrandMemory {
  id: string;
  workspaceId: string;
  rule: string;
  category: "hook" | "captions" | "visual" | "audio" | "copy" | "platform";
  source: "user_revision" | "rejection" | "analytics_retro" | "manual";
  createdAt: string;
}

export interface PostMetric {
  id: string;
  workspaceId: string;
  contentItemId: string;
  platform: SocialPlatform;
  window: "48h" | "7d";
  views: number;
  likes: number;
  comments: number;
  shares: number;
  saves: number;
  engagementRate: number;
  syncedAt: string;
}

export interface CreditLedgerEntry {
  id: string;
  workspaceId: string;
  delta: number;
  reason: "grant" | "reserve" | "settle" | "refund" | "topup" | "upgrade";
  jobId: string | null;
  note: string;
  createdAt: string;
}

export interface ProviderSettings {
  elevenLabsMode: "local_preview" | "elevenlabs_byok" | "callcut_proxy";
  elevenLabsApiKeySet: boolean;
  elevenLabsBaseUrl: string;
  callcutProxyUrl: string;
  defaultVoiceId: string;
  llmProvider: "local" | "gemini" | "anthropic" | "openai";
  llmApiKeySet: boolean;
  llmModel: string;
  socialProvider: "mock" | "late" | "ayrshare" | "postiz";
  socialApiKeySet: boolean;
  r2Configured: boolean;
  postgresConfigured: boolean;
}

export interface StrategyRetro {
  generatedAt: string;
  topPlatform: SocialPlatform;
  bestHookPattern: string;
  avgEngagementRate: number;
  recommendations: string[];
}

export interface WorkspaceSnapshot {
  workspace: Workspace;
  brand: BrandProfile;
  assets: BrandAsset[];
  socialAccounts: SocialAccount[];
  agents: AgentDefinition[];
  runs: AgentRun[];
  campaigns: Campaign[];
  contentItems: ContentItem[];
  generationJobs: GenerationJob[];
  memories: BrandMemory[];
  metrics: PostMetric[];
  ledger: CreditLedgerEntry[];
  settings: ProviderSettings;
  retro: StrategyRetro;
}
