"use client";

import React, { useRef, useState } from "react";
import {
  Play,
  RotateCcw,
  Sparkles,
  Upload,
  Volume2,
  Activity,
  ArrowRight,
  Radio,
  Bot,
} from "lucide-react";
import type { AgentCursorEvent, ContentItem, WorkspaceSnapshot } from "@/lib/types";
import { cn, formatRelativeDate } from "@/lib/utils";
import {
  MediaPreviewPlayer,
  PlatformBadge,
  SeedanceTierPill,
  StateBadge,
  VoiceOrbButton,
} from "@/components/ui/shared";

const SAMPLE_BRIEFS = [
  "We launch Apex v2 Friday — plan 2 vertical Seedance Reels using @product1 + @frame1 and 1 LinkedIn engineering breakdown.",
  "Drop a midnight rain teaser with @frame1 and @founder voice lock for TikTok & Instagram Reels.",
  "Highlight our 34g carbon weight reduction across Reels, Shorts, and X using @product1.",
];

export function LiveCanvasView({
  snapshot,
  isRunning,
  liveEvents,
  streamedCaptions,
  onLaunchSwarm,
  onReplayRun,
  onOpenApprovalQueue,
  onRefresh,
  onOpenStudio,
}: {
  snapshot: WorkspaceSnapshot;
  isRunning: boolean;
  liveEvents: AgentCursorEvent[];
  streamedCaptions: Record<string, string>;
  onLaunchSwarm: (brief: string, leadAgentId?: string) => Promise<void>;
  onReplayRun: (runId: string) => void;
  onOpenApprovalQueue: () => void;
  onRefresh: () => Promise<void>;
  onOpenStudio: () => void;
}) {
  const [brief, setBrief] = useState(SAMPLE_BRIEFS[0]);
  const [leadAgentId, setLeadAgentId] = useState(
    snapshot.agents.find((a) => a.role === "lead")?.id || snapshot.agents[0]?.id || ""
  );
  const [uploading, setUploading] = useState(false);
  const fileRef = useRef<HTMLInputElement | null>(null);

  const leadAgents = snapshot.agents.filter((a) => !a.parentAgentId);
  const subAgents = snapshot.agents.filter((a) => a.parentAgentId && a.enabled);
  const lastCompletedRun = snapshot.runs.find((r) => r.eventCount > 0);

  const handleQuickUpload = async (file: File) => {
    setUploading(true);
    try {
      const form = new FormData();
      form.append("file", file);
      form.append("role", "start_frame");
      await fetch("/api/assets", { method: "POST", body: form });
      await onRefresh();
    } finally {
      setUploading(false);
    }
  };

  const plannedPosts = snapshot.contentItems.filter((p) => p.state === "planned");
  const activePosts = snapshot.contentItems.filter(
    (p) => p.state === "generating_media" || p.state === "polishing" || p.state === "revising"
  );
  const approvalPosts = snapshot.contentItems.filter((p) => p.state === "awaiting_approval");
  const scheduledPosts = snapshot.contentItems.filter(
    (p) => p.state === "approved_scheduled" || p.state === "published"
  );

  const renderCanvasCard = (item: ContentItem) => {
    const liveCaption = streamedCaptions[item.id] ?? item.caption;
    const refAssets = snapshot.assets.filter((a) => item.referenceAssetIds.includes(a.id));
    return (
      <div
        key={item.id}
        data-agent-target={`post:${item.id}`}
        className="group rounded-xl border border-white/10 bg-[#14161A] p-3 transition-all hover:border-white/20 space-y-2.5"
      >
        <div className="flex items-start justify-between gap-2">
          <div className="min-w-0">
            <h4 className="text-xs font-semibold text-white truncate">{item.title}</h4>
            <div className="mt-1 flex flex-wrap items-center gap-1">
              {item.platforms.map((p) => (
                <PlatformBadge key={p} platform={p} />
              ))}
              <SeedanceTierPill tier={item.seedanceModelTier} />
            </div>
          </div>
          <StateBadge state={item.state} />
        </div>

        <MediaPreviewPlayer item={item} compact />

        <div
          data-agent-target={`post:${item.id}:caption`}
          className="rounded-lg border border-white/8 bg-[#0C0E10] p-2 text-[11px] leading-relaxed text-white/80 min-h-[48px]"
        >
          <span className="font-semibold text-[#AEDB49] block mb-0.5">{item.hook}</span>
          <span className="line-clamp-3">
            {liveCaption || (
              <span className="text-white/35 italic">Waiting for @Strategist copy...</span>
            )}
          </span>
        </div>

        <div className="flex items-center justify-between text-[10px] text-white/45 pt-0.5">
          <div className="flex flex-wrap gap-1">
            {refAssets.slice(0, 3).map((a) => (
              <span
                key={a.id}
                className="rounded bg-white/5 px-1.5 py-0.5 font-mono text-white/65"
              >
                {a.tag}
              </span>
            ))}
          </div>
          <span>{formatRelativeDate(item.scheduledAt)}</span>
        </div>
      </div>
    );
  };

  return (
    <div className="space-y-4">
      {/* Command Bar — Voice/Text Brief + Launch Multiplayer Agent Swarm */}
      <div
        data-agent-target="canvas:brief"
        className="rounded-2xl border border-white/10 bg-[#14161A]/95 p-4 shadow-xl"
      >
        <div className="flex flex-wrap items-center justify-between gap-3 mb-3">
          <div className="flex items-center gap-2.5">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-[#AEDB49]/15 border border-[#AEDB49]/35">
              <Radio className="w-4 h-4 text-[#AEDB49]" />
            </div>
            <div>
              <h2 className="text-sm font-bold text-white flex items-center gap-2">
                Live Multiplayer Agent Studio
                {isRunning && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-[#AEDB49]/20 px-2 py-0.5 text-[10px] font-bold text-[#C3EA64]">
                    <span className="h-1.5 w-1.5 rounded-full bg-[#AEDB49] animate-pulse" />
                    AGENTS WORKING LIVE
                  </span>
                )}
              </h2>
              <p className="text-xs text-white/55">
                Speak or drop a brief — watch your Lead Agent & Sub-Agents glide across the canvas in real time.
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2">
            {lastCompletedRun && !isRunning && (
              <button
                type="button"
                onClick={() => onReplayRun(lastCompletedRun.id)}
                className="inline-flex items-center gap-1.5 rounded-xl border border-white/12 bg-white/5 px-3 py-1.5 text-xs font-medium text-white/85 hover:border-[#AEDB49]/50 hover:text-[#AEDB49] cursor-pointer"
              >
                <RotateCcw className="w-3.5 h-3.5" />
                Replay Last Run
              </button>
            )}
            <button
              type="button"
              onClick={onOpenStudio}
              className="inline-flex items-center gap-1.5 rounded-xl border border-white/12 bg-white/5 px-3 py-1.5 text-xs font-medium text-white/85 hover:border-white/25 cursor-pointer"
            >
              <Sparkles className="w-3.5 h-3.5 text-violet-400" />
              Single Shot Studio
            </button>
          </div>
        </div>

        <div className="flex flex-col md:flex-row gap-2.5">
          <div className="flex items-center gap-2 flex-1">
            <VoiceOrbButton
              samplePhrase={SAMPLE_BRIEFS[0]}
              onTranscript={(t) => setBrief(t)}
              label="Voice"
            />
            <input
              value={brief}
              onChange={(e) => setBrief(e.target.value)}
              placeholder='Describe your campaign (e.g., "Launch v2 Friday — 2 Reels + 1 LinkedIn post using @product1")...'
              className="flex-1 rounded-xl border border-white/12 bg-[#0C0E10] px-3.5 py-2.5 text-sm text-white placeholder:text-white/35 focus:border-[#AEDB49] focus:outline-none"
            />
          </div>

          <div className="flex items-center gap-2">
            <select
              value={leadAgentId}
              onChange={(e) => setLeadAgentId(e.target.value)}
              className="rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2.5 text-xs font-medium text-white focus:border-[#AEDB49] focus:outline-none"
            >
              {leadAgents.map((a) => (
                <option key={a.id} value={a.id}>
                  {a.name} ({a.publishMode})
                </option>
              ))}
            </select>

            <button
              type="button"
              disabled={isRunning || !brief.trim()}
              onClick={() => void onLaunchSwarm(brief, leadAgentId)}
              className="inline-flex items-center gap-2 rounded-xl bg-[#AEDB49] px-4 py-2.5 text-xs font-bold text-[#0C0E10] shadow-lg shadow-[#AEDB49]/15 hover:bg-[#C3EA64] disabled:opacity-45 cursor-pointer whitespace-nowrap"
            >
              <Play className="w-3.5 h-3.5 fill-current" />
              {isRunning ? "Swarm Running..." : "Run Agent Swarm"}
            </button>
          </div>
        </div>

        {/* Active Sub-Agent Team Strip */}
        <div className="mt-3 flex flex-wrap items-center justify-between gap-2 pt-3 border-t border-white/8">
          <div className="flex flex-wrap items-center gap-1.5">
            <span className="text-[11px] font-medium text-white/45 mr-1 inline-flex items-center gap-1">
              <Bot className="w-3.5 h-3.5" /> Active Team:
            </span>
            {subAgents.map((agent) => (
              <span
                key={agent.id}
                className="inline-flex items-center gap-1.5 rounded-full border border-white/10 bg-[#0C0E10] px-2.5 py-1 text-[11px] font-semibold text-white/85"
              >
                <span
                  className="h-2 w-2 rounded-full"
                  style={{ backgroundColor: agent.cursorColor }}
                />
                {agent.handle}
              </span>
            ))}
          </div>

          <div
            data-agent-target="voice:identity"
            className="inline-flex items-center gap-2 rounded-full border border-amber-400/25 bg-amber-500/10 px-3 py-1 text-[11px] text-amber-200"
          >
            <Volume2 className="w-3.5 h-3.5 text-amber-300" />
            <span>Voice Lock: {snapshot.brand.defaultVoiceName.split("—")[0].trim()}</span>
          </div>
        </div>
      </div>

      {/* Reference Vault Dock (Targets for @SeedanceProducer drag-and-drop cursors!) */}
      <div
        data-agent-target="vault:tray"
        className="rounded-2xl border border-white/10 bg-[#14161A]/85 p-3.5"
      >
        <div className="flex items-center justify-between mb-2.5">
          <div className="flex items-center gap-2">
            <span className="text-xs font-bold text-white">Reference Vault</span>
            <span className="text-[11px] text-white/45">
              Agents grab these real brand assets directly into Seedance 2.5 / 2.0 jobs
            </span>
          </div>
          <div>
            <input
              ref={fileRef}
              type="file"
              accept="image/*,video/*"
              className="hidden"
              onChange={(e) => {
                const f = e.target.files?.[0];
                if (f) void handleQuickUpload(f);
              }}
            />
            <button
              type="button"
              disabled={uploading}
              onClick={() => fileRef.current?.click()}
              className="inline-flex items-center gap-1.5 rounded-lg border border-white/12 bg-white/5 px-2.5 py-1 text-[11px] font-medium text-white/80 hover:border-[#AEDB49]/50 hover:text-[#AEDB49] cursor-pointer"
            >
              <Upload className="w-3 h-3" />
              {uploading ? "Uploading..." : "Drop / Add Ref"}
            </button>
          </div>
        </div>

        <div className="grid grid-cols-2 sm:grid-cols-4 lg:grid-cols-6 gap-2.5">
          {snapshot.assets.map((asset) => (
            <div
              key={asset.id}
              data-agent-target={`asset:${asset.id}`}
              className="group relative flex items-center gap-2.5 rounded-xl border border-white/10 bg-[#0C0E10] p-2 hover:border-[#AEDB49]/40 transition-colors"
            >
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src={asset.publicUrl}
                alt={asset.name}
                className="h-11 w-11 rounded-lg object-cover border border-white/10 shrink-0"
              />
              <div className="min-w-0">
                <div className="text-[11px] font-mono font-bold text-[#AEDB49] truncate">
                  {asset.tag}
                </div>
                <div className="text-[10px] text-white/60 truncate">{asset.name}</div>
                <div className="text-[9px] uppercase tracking-wider text-white/35">
                  {asset.role.replace("_", " ")}
                </div>
              </div>
            </div>
          ))}
        </div>
      </div>

      {/* Live 4-Column Pipeline Canvas */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-4 studio-grid rounded-2xl border border-white/8 p-3.5 bg-[#0A0C0F]/65">
        {/* Stage 1: Planned & Generating / Polishing */}
        <div
          data-agent-target="stage:planned"
          className="flex flex-col gap-3 rounded-xl border border-white/8 bg-[#101216]/90 p-3 min-h-[340px]"
        >
          <div className="flex items-center justify-between">
            <span className="text-xs font-bold text-cyan-300 flex items-center gap-1.5">
              <span className="h-2 w-2 rounded-full bg-cyan-400" />
              1. Strategy & Active Render
            </span>
            <span className="text-[11px] font-mono text-white/45">
              {plannedPosts.length + activePosts.length}
            </span>
          </div>
          {plannedPosts.length + activePosts.length === 0 ? (
            <div className="flex-1 flex flex-col items-center justify-center text-center p-6 text-xs text-white/40 border border-dashed border-white/10 rounded-xl">
              <Sparkles className="w-5 h-5 text-cyan-400/50 mb-2" />
              Click <strong className="text-white/75 mx-1">Run Agent Swarm</strong> above to watch
              @Strategist, @SeedanceProducer & @BrandPolisher build live posts here.
            </div>
          ) : (
            <div className="space-y-3">
              {[...activePosts, ...plannedPosts].map(renderCanvasCard)}
            </div>
          )}
        </div>

        {/* Stage 2: 1-Tap Approval Queue */}
        <div
          data-agent-target="stage:approval"
          className="flex flex-col gap-3 rounded-xl border border-amber-400/20 bg-[#101216]/90 p-3 min-h-[340px]"
        >
          <div className="flex items-center justify-between">
            <span className="text-xs font-bold text-amber-300 flex items-center gap-1.5">
              <span className="h-2 w-2 rounded-full bg-amber-400" />
              2. 1-Tap Approval Queue
            </span>
            <button
              type="button"
              onClick={onOpenApprovalQueue}
              className="inline-flex items-center gap-1 text-[11px] font-semibold text-[#AEDB49] hover:underline cursor-pointer"
            >
              Review ({approvalPosts.length}) <ArrowRight className="w-3 h-3" />
            </button>
          </div>
          <div className="space-y-3">
            {approvalPosts.slice(0, 4).map(renderCanvasCard)}
          </div>
        </div>

        {/* Stage 3: Scheduled (Autopilot) & Published */}
        <div
          data-agent-target="stage:scheduled"
          className="flex flex-col gap-3 rounded-xl border border-[#AEDB49]/20 bg-[#101216]/90 p-3 min-h-[340px]"
        >
          <div className="flex items-center justify-between">
            <span className="text-xs font-bold text-[#AEDB49] flex items-center gap-1.5">
              <span className="h-2 w-2 rounded-full bg-[#AEDB49]" />
              3. Scheduled & Published
            </span>
            <span className="text-[11px] font-mono text-white/45">
              {scheduledPosts.length}
            </span>
          </div>
          <div className="space-y-3">
            {scheduledPosts.slice(0, 4).map(renderCanvasCard)}
          </div>
        </div>
      </div>

      {/* Live Typed AgentCursorEvent Stream Log */}
      {liveEvents.length > 0 && (
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-3.5">
          <div className="flex items-center justify-between mb-2">
            <span className="text-xs font-bold text-white flex items-center gap-1.5">
              <Activity className="w-3.5 h-3.5 text-[#AEDB49]" />
              Live AgentCursorEvent Telemetry ({liveEvents.length} events)
            </span>
            <span className="text-[10px] font-mono text-white/45">SSE /api/runs/[id]/stream</span>
          </div>
          <div className="max-h-36 overflow-y-auto space-y-1 font-mono text-[11px]">
            {liveEvents.slice(-14).reverse().map((evt, idx) => (
              <div
                key={evt.id || `${evt.timestampMs}-${idx}`}
                className="flex items-center gap-2 rounded-lg bg-[#0C0E10] px-2.5 py-1 text-white/75"
              >
                <span
                  className="h-2 w-2 rounded-full shrink-0"
                  style={{ backgroundColor: evt.cursorColor }}
                />
                <span className="font-bold shrink-0" style={{ color: evt.cursorColor }}>
                  {evt.agentHandle || evt.agentName}
                </span>
                <span className="text-white/40 shrink-0">[{evt.action}]</span>
                <span className="text-white/50 shrink-0">→ {evt.targetId}</span>
                <span className="truncate text-white/85">{evt.statusBubble}</span>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}
