import type { SocialPlatform, ContentItemState } from "./types";

export function cn(...parts: Array<string | false | null | undefined>): string {
  return parts.filter(Boolean).join(" ");
}

export function slugifyTag(raw: string): string {
  const cleaned = raw
    .toLowerCase()
    .replace(/^@+/, "")
    .replace(/[^a-z0-9]+/g, "")
    .slice(0, 18);
  return `@${cleaned || "ref"}`;
}

export function formatRelativeDate(iso: string | null): string {
  if (!iso) return "Unscheduled";
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return iso;
  return d.toLocaleString("en-US", {
    weekday: "short",
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
  });
}

export function formatNumber(n: number): string {
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)}M`;
  if (n >= 1_000) return `${(n / 1_000).toFixed(1)}k`;
  return String(n);
}

export const PLATFORM_META: Record<
  SocialPlatform,
  { label: string; short: string; color: string; bg: string; idealAspect: "9:16" | "1:1" | "16:9" | "4:5" }
> = {
  instagram: {
    label: "Instagram Reels",
    short: "IG",
    color: "#F472B6",
    bg: "rgba(244, 114, 182, 0.14)",
    idealAspect: "9:16",
  },
  tiktok: {
    label: "TikTok",
    short: "TT",
    color: "#22D3EE",
    bg: "rgba(34, 211, 238, 0.14)",
    idealAspect: "9:16",
  },
  youtube_shorts: {
    label: "YouTube Shorts",
    short: "YT",
    color: "#F87171",
    bg: "rgba(248, 113, 113, 0.14)",
    idealAspect: "9:16",
  },
  linkedin: {
    label: "LinkedIn",
    short: "LI",
    color: "#60A5FA",
    bg: "rgba(96, 165, 250, 0.14)",
    idealAspect: "4:5",
  },
  x: {
    label: "X (Twitter)",
    short: "X",
    color: "#E5E7EB",
    bg: "rgba(229, 231, 235, 0.12)",
    idealAspect: "16:9",
  },
};

export const STATE_META: Record<
  ContentItemState,
  { label: string; color: string; bg: string }
> = {
  planned: { label: "Planned", color: "#94A3B8", bg: "rgba(148,163,184,0.14)" },
  generating_media: { label: "Generating", color: "#A78BFA", bg: "rgba(167,139,250,0.16)" },
  polishing: { label: "Polishing", color: "#34D399", bg: "rgba(52,211,153,0.16)" },
  awaiting_approval: { label: "Awaiting Approval", color: "#FBBF24", bg: "rgba(251,191,36,0.16)" },
  revising: { label: "Revising", color: "#38BDF8", bg: "rgba(56,189,248,0.16)" },
  approved_scheduled: { label: "Scheduled", color: "#AEDB49", bg: "rgba(174,219,73,0.18)" },
  rejected: { label: "Skipped", color: "#9CA3AF", bg: "rgba(156,163,175,0.14)" },
  publishing: { label: "Publishing", color: "#C084FC", bg: "rgba(192,132,252,0.16)" },
  published: { label: "Published", color: "#4ADE80", bg: "rgba(74,222,128,0.18)" },
  failed: { label: "Failed", color: "#F87171", bg: "rgba(248,113,113,0.16)" },
};
