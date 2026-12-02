"use client";

import React, { useState } from "react";
import {
  Check,
  ExternalLink,
  Link2,
  MessageSquareText,
  RefreshCw,
  Send,
  SkipForward,
  Sparkles,
  Wand2,
} from "lucide-react";
import type { ContentItem, WorkspaceSnapshot } from "@/lib/types";
import { cn, formatRelativeDate } from "@/lib/utils";
import {
  MediaPreviewPlayer,
  PlatformBadge,
  SeedanceTierPill,
  StateBadge,
  VoiceOrbButton,
} from "@/components/ui/shared";

const QUICK_REVISIONS = [
  "Shorter hook under 2 seconds, bigger captions",
  "Make lighting warmer and slower camera",
  "More founder-direct tone, remove hype words",
];

export function ApprovalQueueView({
  snapshot,
  onRefresh,
  onToast,
}: {
  snapshot: WorkspaceSnapshot;
  onRefresh: () => Promise<void>;
  onToast: (msg: string) => void;
}) {
  const [filter, setFilter] = useState<"awaiting_approval" | "approved_scheduled" | "published" | "all">(
    "awaiting_approval"
  );
  const [busyId, setBusyId] = useState<string | null>(null);
  const [reviseOpenId, setReviseOpenId] = useState<string | null>(null);
  const [reviseText, setReviseText] = useState("");
  const [copiedToken, setCopiedToken] = useState<string | null>(null);

  const filtered = snapshot.contentItems.filter((item) => {
    if (filter === "all") return true;
    return item.state === filter;
  });

  const runAction = async (
    item: ContentItem,
    action: "approve_schedule" | "publish_now" | "revise" | "regenerate" | "upgrade_1080p" | "skip",
    extra?: Record<string, unknown>
  ) => {
    setBusyId(item.id);
    try {
      const resp = await fetch(`/api/posts/${encodeURIComponent(item.id)}/action`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action, ...extra }),
      });
      const data = (await resp.json()) as { message?: string; error?: string };
      if (!resp.ok) {
        onToast(data.error || "Action failed");
      } else {
        onToast(data.message || "Updated ✓");
        if (action === "revise") {
          setReviseOpenId(null);
          setReviseText("");
        }
        await onRefresh();
      }
    } finally {
      setBusyId(null);
    }
  };

  const copyClientLink = async (token: string) => {
    const url = `${window.location.origin}/approve/${token}`;
    try {
      await navigator.clipboard.writeText(url);
    } catch {
      // fallback ignore
    }
    setCopiedToken(token);
    onToast(`Copied no-login Client Approval Link: /approve/${token}`);
    setTimeout(() => setCopiedToken(null), 2200);
  };

  const awaitingCount = snapshot.contentItems.filter((i) => i.state === "awaiting_approval").length;
  const scheduledCount = snapshot.contentItems.filter((i) => i.state === "approved_scheduled").length;
  const publishedCount = snapshot.contentItems.filter((i) => i.state === "published").length;

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-white/10 bg-[#14161A] p-4">
        <div>
          <h2 className="text-base font-bold text-white">1-Tap Approval Queue</h2>
          <p className="text-xs text-white/55">
            Every post is pre-polished with crisp captions, vector @logo, and -14 LUFS loudness. Revisions automatically train Brand Memory.
          </p>
        </div>

        <div className="flex flex-wrap gap-1.5">
          {(
            [
              ["awaiting_approval", `Awaiting (${awaitingCount})`],
              ["approved_scheduled", `Scheduled (${scheduledCount})`],
              ["published", `Published (${publishedCount})`],
              ["all", `All (${snapshot.contentItems.length})`],
            ] as const
          ).map(([key, label]) => (
            <button
              key={key}
              type="button"
              onClick={() => setFilter(key)}
              className={cn(
                "rounded-full px-3 py-1.5 text-xs font-semibold transition-colors cursor-pointer",
                filter === key
                  ? "bg-[#AEDB49] text-[#0C0E10]"
                  : "bg-white/5 text-white/70 hover:bg-white/10 hover:text-white"
              )}
            >
              {label}
            </button>
          ))}
        </div>
      </div>

      {filtered.length === 0 ? (
        <div className="rounded-2xl border border-dashed border-white/12 bg-[#14161A]/60 p-12 text-center">
          <p className="text-sm font-semibold text-white/80">Queue is clear for this filter.</p>
          <p className="text-xs text-white/45 mt-1">
            Launch an Agent Swarm from the Live Canvas or generate a shot in Creative Studio.
          </p>
        </div>
      ) : (
        <div className="grid grid-cols-1 xl:grid-cols-2 gap-4">
          {filtered.map((item) => {
            const isBusy = busyId === item.id;
            const isReviseOpen = reviseOpenId === item.id;
            const refs = snapshot.assets.filter((a) => item.referenceAssetIds.includes(a.id));

            return (
              <div
                key={item.id}
                className="flex flex-col rounded-2xl border border-white/10 bg-[#14161A] p-4 shadow-lg space-y-3.5"
              >
                {/* Header */}
                <div className="flex items-start justify-between gap-2">
                  <div>
                    <div className="flex flex-wrap items-center gap-1.5 mb-1">
                      {item.platforms.map((p) => (
                        <PlatformBadge key={p} platform={p} />
                      ))}
                      <SeedanceTierPill tier={item.seedanceModelTier} />
                      <span className="rounded-md border border-white/10 bg-white/5 px-2 py-0.5 text-[10px] uppercase font-mono text-white/60">
                        {item.publishMode}
                      </span>
                    </div>
                    <h3 className="text-sm font-bold text-white">{item.title}</h3>
                    <p className="text-[11px] text-white/45">
                      Slot: {formatRelativeDate(item.scheduledAt)}
                      {item.revisionCount > 0 && ` · Rev #${item.revisionCount}`}
                    </p>
                  </div>
                  <StateBadge state={item.state} />
                </div>

                {/* Playable polished preview */}
                <MediaPreviewPlayer item={item} />

                {/* Hook + Post copy + Hashtags + Reference tags */}
                <div className="rounded-xl border border-white/8 bg-[#0C0E10] p-3 space-y-2">
                  <div className="text-xs font-bold text-[#AEDB49]">{item.hook}</div>
                  <p className="text-xs text-white/80 whitespace-pre-line leading-relaxed">
                    {item.caption}
                  </p>
                  <div className="flex flex-wrap items-center justify-between gap-2 pt-1.5 border-t border-white/8">
                    <div className="flex flex-wrap gap-1">
                      {item.hashtags.map((h) => (
                        <span key={h} className="text-[11px] text-sky-300/85">
                          {h}
                        </span>
                      ))}
                    </div>
                    <div className="flex flex-wrap gap-1">
                      {refs.map((r) => (
                        <span
                          key={r.id}
                          className="rounded bg-white/6 px-1.5 py-0.5 font-mono text-[10px] text-white/70"
                        >
                          {r.tag}
                        </span>
                      ))}
                    </div>
                  </div>
                </div>

                {/* Agency Client Feedback banner if present */}
                {item.clientFeedback && (
                  <div className="rounded-lg border border-violet-400/25 bg-violet-500/10 px-3 py-2 text-xs text-violet-200">
                    Client Link ({item.clientApprovalStatus}): &ldquo;{item.clientFeedback}&rdquo;
                  </div>
                )}

                {/* Inline Voice / Text Revise Drawer */}
                {isReviseOpen && (
                  <div className="rounded-xl border border-[#AEDB49]/35 bg-[#0C0E10] p-3 space-y-2">
                    <div className="flex items-center gap-2">
                      <VoiceOrbButton
                        size="sm"
                        samplePhrase="Make hook under 2 seconds, bigger captions, and warmer lighting"
                        onTranscript={(t) => setReviseText(t)}
                      />
                      <input
                        value={reviseText}
                        onChange={(e) => setReviseText(e.target.value)}
                        placeholder='Speak or type revision (saved to Brand Memory)...'
                        className="flex-1 rounded-lg border border-white/12 bg-[#14161A] px-3 py-1.5 text-xs text-white focus:border-[#AEDB49] focus:outline-none"
                      />
                      <button
                        type="button"
                        disabled={isBusy || !reviseText.trim()}
                        onClick={() => void runAction(item, "revise", { feedback: reviseText })}
                        className="rounded-lg bg-[#AEDB49] px-3 py-1.5 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] disabled:opacity-40 cursor-pointer"
                      >
                        Apply
                      </button>
                    </div>
                    <div className="flex flex-wrap gap-1.5">
                      {QUICK_REVISIONS.map((q) => (
                        <button
                          key={q}
                          type="button"
                          onClick={() => setReviseText(q)}
                          className="rounded-full border border-white/10 bg-white/5 px-2.5 py-0.5 text-[10px] text-white/70 hover:text-[#AEDB49] cursor-pointer"
                        >
                          {q}
                        </button>
                      ))}
                    </div>
                  </div>
                )}

                {/* Primary 4 Approval Actions */}
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 pt-1">
                  <button
                    type="button"
                    disabled={isBusy || item.state === "published"}
                    onClick={() => void runAction(item, "approve_schedule")}
                    className="inline-flex items-center justify-center gap-1.5 rounded-xl bg-[#AEDB49] px-3 py-2 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] disabled:opacity-40 cursor-pointer"
                  >
                    <Check className="w-3.5 h-3.5" />
                    Approve
                  </button>

                  <button
                    type="button"
                    disabled={isBusy}
                    onClick={() =>
                      setReviseOpenId(isReviseOpen ? null : item.id)
                    }
                    className="inline-flex items-center justify-center gap-1.5 rounded-xl border border-white/12 bg-white/5 px-3 py-2 text-xs font-semibold text-white hover:border-[#AEDB49]/50 cursor-pointer"
                  >
                    <MessageSquareText className="w-3.5 h-3.5 text-sky-300" />
                    Voice Revise
                  </button>

                  <button
                    type="button"
                    disabled={isBusy}
                    onClick={() => void runAction(item, "regenerate")}
                    className="inline-flex items-center justify-center gap-1.5 rounded-xl border border-white/12 bg-white/5 px-3 py-2 text-xs font-semibold text-white hover:border-violet-400/50 cursor-pointer"
                  >
                    <RefreshCw className={cn("w-3.5 h-3.5 text-violet-300", isBusy && "animate-spin")} />
                    Regenerate
                  </button>

                  <button
                    type="button"
                    disabled={isBusy}
                    onClick={() => void runAction(item, "skip")}
                    className="inline-flex items-center justify-center gap-1.5 rounded-xl border border-white/12 bg-white/5 px-3 py-2 text-xs font-semibold text-white/70 hover:border-rose-400/40 hover:text-rose-300 cursor-pointer"
                  >
                    <SkipForward className="w-3.5 h-3.5" />
                    Skip
                  </button>
                </div>

                {/* Power Actions Row: Publish Now · 1080p Upgrade · No-Login Client Link */}
                <div className="flex flex-wrap items-center justify-between gap-2 pt-2 border-t border-white/8 text-[11px]">
                  <div className="flex flex-wrap items-center gap-2">
                    {item.state !== "published" && (
                      <button
                        type="button"
                        disabled={isBusy}
                        onClick={() => void runAction(item, "publish_now")}
                        className="inline-flex items-center gap-1 text-emerald-300 hover:underline font-semibold cursor-pointer"
                      >
                        <Send className="w-3 h-3" /> Publish Now
                      </button>
                    )}

                    {item.contentType === "reel_video" && item.resolution !== "1080p" && (
                      <button
                        type="button"
                        disabled={isBusy}
                        onClick={() => void runAction(item, "upgrade_1080p")}
                        className="inline-flex items-center gap-1 text-violet-300 hover:underline font-semibold cursor-pointer"
                      >
                        <Wand2 className="w-3 h-3" /> Render Final 1080p
                      </button>
                    )}

                    {item.publishedExternalUrl && (
                      <a
                        href={item.publishedExternalUrl}
                        target="_blank"
                        rel="noreferrer"
                        className="inline-flex items-center gap-1 text-[#AEDB49] hover:underline"
                      >
                        Live Post <ExternalLink className="w-3 h-3" />
                      </a>
                    )}
                  </div>

                  <div className="flex items-center gap-2">
                    <button
                      type="button"
                      onClick={() => void copyClientLink(item.approvalToken)}
                      className="inline-flex items-center gap-1 rounded-lg border border-white/10 bg-white/5 px-2.5 py-1 text-[11px] font-medium text-white/80 hover:border-[#AEDB49]/50 hover:text-[#AEDB49] cursor-pointer"
                    >
                      <Link2 className="w-3 h-3" />
                      {copiedToken === item.approvalToken ? "Copied Link ✓" : "Client Link"}
                    </button>
                    <a
                      href={`/approve/${item.approvalToken}`}
                      target="_blank"
                      rel="noreferrer"
                      title="Preview no-login Client Approval Page"
                      className="inline-flex items-center gap-1 text-white/55 hover:text-white"
                    >
                      <Sparkles className="w-3 h-3" />
                      Preview
                    </a>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
