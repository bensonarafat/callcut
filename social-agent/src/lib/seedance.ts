import type { PlanTier, SeedanceModelTier, VideoResolution } from "./types";

export interface SeedanceTierSpec {
  id: SeedanceModelTier;
  label: string;
  shortLabel: string;
  badge: string;
  routeLabel: string;
  description: string;
  maxDurationSeconds: number;
  allowedResolutions: VideoResolution[];
  defaultResolution: VideoResolution;
  maxReferences: number;
  supportsEndFrame: boolean;
  supportsVoiceLock: boolean;
  baseCredits5s: number;
  elevenLabsModelId: string;
  requiresProOrByok: boolean;
}

export const SEEDANCE_TIERS: Record<SeedanceModelTier, SeedanceTierSpec> = {
  seedance_2_0_free: {
    id: "seedance_2_0_free",
    label: "Seedance 2.0 (Free)",
    shortLabel: "2.0 Free",
    badge: "5 cr",
    routeLabel: "ElevenLabs Seedance 2.0 Fast",
    description: "Fast 480p/720p drafts, quick B-roll, and rapid prompt iteration.",
    maxDurationSeconds: 5,
    allowedResolutions: ["480p", "720p"],
    defaultResolution: "480p",
    maxReferences: 3,
    supportsEndFrame: false,
    supportsVoiceLock: false,
    baseCredits5s: 5,
    elevenLabsModelId: process.env.MODEL_SEEDANCE_2_0_FREE || "bytedance-seedance-v2-fast",
    requiresProOrByok: false,
  },
  seedance_2_5_free: {
    id: "seedance_2_5_free",
    label: "Seedance 2.5 (Free)",
    shortLabel: "2.5 Free",
    badge: "10 cr",
    routeLabel: "ElevenLabs Seedance 2.5 Flash / 480p",
    description: "High-realism hero shots, Start→End frame transitions, and tighter reference lock.",
    maxDurationSeconds: 5,
    allowedResolutions: ["480p"],
    defaultResolution: "480p",
    maxReferences: 4,
    supportsEndFrame: true,
    supportsVoiceLock: true,
    baseCredits5s: 10,
    elevenLabsModelId: process.env.MODEL_SEEDANCE_2_5_FREE || "bytedance-seedance-v2.5",
    requiresProOrByok: false,
  },
  seedance_2_5_pro: {
    id: "seedance_2_5_pro",
    label: "Seedance 2.5 (Pro / BYOK)",
    shortLabel: "2.5 Pro",
    badge: "1080p",
    routeLabel: "ElevenLabs Seedance 2.5 Full",
    description: "Client deliverables in 1080p, 5–30s continuous shots, up to 50 multimodal refs.",
    maxDurationSeconds: 30,
    allowedResolutions: ["480p", "720p", "1080p"],
    defaultResolution: "1080p",
    maxReferences: 50,
    supportsEndFrame: true,
    supportsVoiceLock: true,
    baseCredits5s: 20,
    elevenLabsModelId: process.env.MODEL_SEEDANCE_2_5_PRO || "bytedance-seedance-v2.5",
    requiresProOrByok: true,
  },
  ai_image: {
    id: "ai_image",
    label: "AI Image / Carousel",
    shortLabel: "AI Image",
    badge: "2 cr",
    routeLabel: "ElevenLabs Brand Visuals",
    description: "High-craft branded static graphics & carousels for LinkedIn, IG & X.",
    maxDurationSeconds: 0,
    allowedResolutions: ["720p", "1080p"],
    defaultResolution: "1080p",
    maxReferences: 6,
    supportsEndFrame: false,
    supportsVoiceLock: false,
    baseCredits5s: 2,
    elevenLabsModelId: "elevenlabs-image-v1",
    requiresProOrByok: false,
  },
};

export function estimateGenerationCredits(
  tier: SeedanceModelTier,
  durationSeconds: number,
  resolution: VideoResolution,
  isByok = false
): number {
  if (isByok) return 0;
  const spec = SEEDANCE_TIERS[tier];
  if (tier === "ai_image") return spec.baseCredits5s;
  const clampedDuration = Math.max(4, Math.min(spec.maxDurationSeconds, durationSeconds || 5));
  const durationFactor = Math.max(1, clampedDuration / 5);
  const resFactor =
    resolution === "1080p" ? 2.0 : resolution === "720p" ? (tier === "seedance_2_0_free" ? 1.2 : 1.5) : 1.0;
  return Math.max(1, Math.round(spec.baseCredits5s * durationFactor * resFactor));
}

export interface PlanPricingSpec {
  id: PlanTier;
  name: string;
  priceMonthly: number;
  creditsMonthly: number;
  brandsLimit: string;
  channelsLimit: string;
  highlights: string[];
}

export const PLAN_PRICING: PlanPricingSpec[] = [
  {
    id: "free",
    name: "Free",
    priceMonthly: 0,
    creditsMonthly: 20,
    brandsLimit: "1 Brand",
    channelsLimit: "1 Channel",
    highlights: [
      "20 starter credits (4× Seedance 2.0 or 2× 2.5)",
      "Approval Mode + Seedance 2.0 & 2.5 Free (480p/5s)",
      "Deterministic Brand Polish (captions + logo)",
    ],
  },
  {
    id: "creator",
    name: "Creator",
    priceMonthly: 39,
    creditsMonthly: 150,
    brandsLimit: "1 Brand",
    channelsLimit: "5 Channels",
    highlights: [
      "Approval + Hybrid + Autopilot modes",
      "720p/1080p upgrade on approved posts",
      "Weekly Strategy Agent + Brand Memory",
    ],
  },
  {
    id: "growth",
    name: "Growth",
    priceMonthly: 99,
    creditsMonthly: 500,
    brandsLimit: "3 Brands",
    channelsLimit: "Unlimited",
    highlights: [
      "Full Seedance 2.5 Pro (1080p, up to 30s, multi-ref)",
      "ElevenLabs Voice Lock + looping SFX",
      "48h Analytics Autonomous Learning Loop",
    ],
  },
  {
    id: "agency",
    name: "Agency",
    priceMonthly: 249,
    creditsMonthly: 1500,
    brandsLimit: "10 Client Brands",
    channelsLimit: "Unlimited",
    highlights: [
      "No-login shareable Client Approval Links",
      "Custom Agent & Sub-Agent Swarm teams",
      "White-label weekly retro + priority queue",
    ],
  },
];

export const ELEVENLABS_STOCK_VOICES = [
  { id: "21m00Tcm4TlvDq8ikWAM", name: "Rachel — Warm Brand Narrator" },
  { id: "pNInz6obpgDQGcFmaJgB", name: "Adam — Crisp Founder Direct" },
  { id: "EXAVITQu4vr4xnSDxMaL", name: "Bella — Modern Social Hook" },
  { id: "ErXwobaYiN019PkySvjV", name: "Antoni — Documentary Calm" },
  { id: "VR6AewLTigWG4xSOukaG", name: "Arnold — High-Energy Promo" },
];
