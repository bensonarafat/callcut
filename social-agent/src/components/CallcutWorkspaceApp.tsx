"use client";

import React, { useCallback, useEffect, useRef, useState } from "react";
import {
  BarChart3,
  Bot,
  Brain,
  CalendarDays,
  CheckCircle2,
  Coins,
  Radio,
  Settings,
  Sparkles,
} from "lucide-react";
import type { AgentCursorEvent, WorkspaceSnapshot } from "@/lib/types";
import { cn } from "@/lib/utils";
import { AgentCursorOverlay } from "@/components/cursor-layer/AgentCursorOverlay";
import { AgentInterruptBar } from "@/components/cursor-layer/AgentInterruptBar";
import { LiveCanvasView } from "@/components/views/LiveCanvasView";
import { ApprovalQueueView } from "@/components/views/ApprovalQueueView";
import { CreativeStudioView } from "@/components/views/CreativeStudioView";
import { CalendarView } from "@/components/views/CalendarView";
import { BrandBrainView } from "@/components/views/BrandBrainView";
import { AgentTeamView } from "@/components/views/AgentTeamView";
import { AnalyticsView } from "@/components/views/AnalyticsView";
import { SettingsModal } from "@/components/views/SettingsModal";

type NavTab =
  | "canvas"
  | "queue"
  | "studio"
  | "calendar"
  | "brand"
  | "agents"
  | "analytics";

export function CallcutWorkspaceApp({
  initialSnapshot,
}: {
  initialSnapshot: WorkspaceSnapshot;
}) {
  const [snapshot, setSnapshot] = useState<WorkspaceSnapshot>(initialSnapshot);
  const [tab, setTab] = useState<NavTab>("canvas");
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [toast, setToast] = useState<string | null>(null);

  // Live Multiplayer Agent Cursor & SSE state
  const [activeRunId, setActiveRunId] = useState<string | null>(null);
  const [runStatus, setRunStatus] = useState<"idle" | "running" | "paused" | "completed" | "failed">("idle");
  const [cursors, setCursors] = useState<Record<string, AgentCursorEvent>>({});
  const [liveEvents, setLiveEvents] = useState<AgentCursorEvent[]>([]);
  const [streamedCaptions, setStreamedCaptions] = useState<Record<string, string>>({});
  const esRef = useRef<EventSource | null>(null);

  const showToast = useCallback((msg: string) => {
    setToast(msg);
    setTimeout(() => {
      setToast((prev) => (prev === msg ? null : prev));
    }, 4200);
  }, []);

  const refreshWorkspace = useCallback(async (hydrate = false) => {
    const resp = await fetch(`/api/workspace${hydrate ? "?hydrate=1" : ""}`, {
      cache: "no-store",
    });
    if (resp.ok) {
      const data = (await resp.json()) as WorkspaceSnapshot;
      setSnapshot(data);
    }
  }, []);

  // Hydrate starter FFmpeg playable MP4s smoothly right after initial mount
  useEffect(() => {
    const hasUnrenderedSeed = initialSnapshot.contentItems.some(
      (i) => i.contentType === "reel_video" && !i.polishedMediaUrl
    );
    if (hasUnrenderedSeed) {
      void refreshWorkspace(true);
    }
  }, [initialSnapshot.contentItems, refreshWorkspace]);

  // Cleanup SSE stream on unmount
  useEffect(() => {
    return () => {
      esRef.current?.close();
    };
  }, []);

  const connectRunStream = useCallback(
    (runId: string, replay = false) => {
      esRef.current?.close();
      setActiveRunId(runId);
      setRunStatus("running");
      setCursors({});
      setLiveEvents([]);
      setStreamedCaptions({});

      const es = new EventSource(
        `/api/runs/${encodeURIComponent(runId)}/stream${replay ? "?replay=1" : ""}`
      );
      esRef.current = es;

      es.onmessage = (msg) => {
        try {
          const payload = JSON.parse(msg.data) as
            | { type: "cursor"; event: AgentCursorEvent }
            | { type: "workspace_sync"; reason: string }
            | { type: "run_status"; status: "running" | "paused" | "completed" | "failed"; note?: string }
            | { type: "ping" };

          if (payload.type === "cursor") {
            const evt = payload.event;
            setCursors((prev) => ({ ...prev, [evt.agentId]: evt }));
            setLiveEvents((prev) => [...prev.slice(-120), evt]);
            if (evt.action === "type_stream" && evt.streamedTextDelta && evt.targetId.startsWith("post:")) {
              const postId = evt.targetId.split(":")[1];
              if (postId) {
                setStreamedCaptions((prev) => ({
                  ...prev,
                  [postId]: evt.streamedTextDelta!,
                }));
              }
            }
          } else if (payload.type === "workspace_sync") {
            void refreshWorkspace(false);
          } else if (payload.type === "run_status") {
            setRunStatus(payload.status);
            if (payload.status === "completed") {
              showToast(payload.note || "Agent Swarm finished batch ✓");
              void refreshWorkspace(false);
              setTimeout(() => {
                setCursors({});
              }, 2400);
              es.close();
            } else if (payload.status === "failed") {
              showToast(payload.note || "Agent Swarm encountered an error");
              es.close();
            }
          }
        } catch {
          // ignore malformed event
        }
      };

      es.onerror = () => {
        es.close();
        setRunStatus((prev) => (prev === "running" ? "completed" : prev));
      };
    },
    [refreshWorkspace, showToast]
  );

  const handleLaunchSwarm = useCallback(
    async (brief: string, leadAgentId?: string) => {
      setTab("canvas");
      const resp = await fetch("/api/runs", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ brief, leadAgentId, source: "voice_brief" }),
      });
      if (!resp.ok) {
        showToast("Could not start Agent Swarm");
        return;
      }
      const data = (await resp.json()) as { runId: string };
      showToast("Live Agent Swarm launched — watch your team cursors on canvas!");
      connectRunStream(data.runId, false);
    },
    [connectRunStream, showToast]
  );

  const awaitingCount = snapshot.contentItems.filter(
    (i) => i.state === "awaiting_approval"
  ).length;

  const navItems: Array<{
    id: NavTab;
    label: string;
    icon: React.ComponentType<{ className?: string }>;
    badge?: number;
  }> = [
    { id: "canvas", label: "Live Canvas", icon: Radio },
    { id: "queue", label: "Approval Queue", icon: CheckCircle2, badge: awaitingCount },
    { id: "studio", label: "Creative Studio", icon: Sparkles },
    { id: "calendar", label: "Calendar", icon: CalendarDays },
    { id: "brand", label: "Brand Brain", icon: Brain },
    { id: "agents", label: "Agent Team", icon: Bot },
    { id: "analytics", label: "Analytics & Credits", icon: BarChart3 },
  ];

  const engineBadge =
    snapshot.settings.elevenLabsMode === "elevenlabs_byok" && snapshot.settings.elevenLabsApiKeySet
      ? "ElevenLabs BYOK"
      : snapshot.settings.elevenLabsMode === "callcut_proxy"
      ? "ElevenLabs Proxy"
      : "Local FFmpeg Preview";

  return (
    <div className="min-h-screen bg-[#0C0E10] text-white flex flex-col">
      {/* Live Multiplayer Figma-style Agent Cursors Overlay */}
      <AgentCursorOverlay
        cursors={cursors}
        active={runStatus === "running" || runStatus === "paused"}
      />

      {/* Top Studio Bar */}
      <header className="sticky top-0 z-30 border-b border-white/10 bg-[#0C0E10]/90 backdrop-blur-xl">
        <div className="mx-auto flex h-14 max-w-[1480px] items-center justify-between gap-3 px-4">
          <div className="flex items-center gap-3 min-w-0">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-[#AEDB49] text-[#0C0E10] font-black text-sm shadow-md shadow-[#AEDB49]/20 shrink-0">
              C
            </div>
            <div className="min-w-0">
              <div className="flex items-center gap-2">
                <span className="text-sm font-extrabold tracking-tight text-white">
                  Callcut Social Agent
                </span>
                <span className="hidden sm:inline-flex rounded-full border border-white/10 bg-white/5 px-2 py-0.5 text-[10px] font-mono text-white/65">
                  {snapshot.brand.name}
                </span>
              </div>
            </div>
          </div>

          {/* Desktop Navigation Tabs */}
          <nav className="hidden lg:flex items-center gap-1 rounded-full border border-white/10 bg-[#14161A] p-1">
            {navItems.map((item) => {
              const Icon = item.icon;
              const active = tab === item.id;
              return (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => setTab(item.id)}
                  className={cn(
                    "inline-flex items-center gap-1.5 rounded-full px-3 py-1.5 text-xs font-semibold transition-all cursor-pointer",
                    active
                      ? "bg-[#AEDB49] text-[#0C0E10] shadow"
                      : "text-white/65 hover:text-white hover:bg-white/5"
                  )}
                >
                  <Icon className="w-3.5 h-3.5" />
                  <span>{item.label}</span>
                  {item.badge !== undefined && item.badge > 0 && (
                    <span
                      className={cn(
                        "rounded-full px-1.5 py-0.2 text-[10px] font-extrabold",
                        active ? "bg-[#0C0E10] text-[#AEDB49]" : "bg-amber-400/20 text-amber-300"
                      )}
                    >
                      {item.badge}
                    </span>
                  )}
                </button>
              );
            })}
          </nav>

          {/* Right Utility Strip */}
          <div className="flex items-center gap-2 shrink-0">
            <button
              type="button"
              onClick={() => setSettingsOpen(true)}
              className="hidden sm:inline-flex items-center gap-1.5 rounded-full border border-white/10 bg-[#14161A] px-2.5 py-1 text-[11px] font-medium text-white/75 hover:border-[#AEDB49]/50 hover:text-white cursor-pointer"
            >
              <span className="h-1.5 w-1.5 rounded-full bg-emerald-400" />
              {engineBadge}
            </button>

            <button
              type="button"
              onClick={() => setTab("analytics")}
              className="inline-flex items-center gap-1.5 rounded-full border border-[#AEDB49]/35 bg-[#AEDB49]/12 px-3 py-1 text-xs font-bold text-[#C3EA64] cursor-pointer"
            >
              <Coins className="w-3.5 h-3.5" />
              <span>{snapshot.workspace.creditBalance} cr</span>
            </button>

            <button
              type="button"
              onClick={() => setSettingsOpen(true)}
              title="ElevenLabs, LLM & Social Provider Settings"
              className="rounded-full border border-white/12 bg-[#14161A] p-2 text-white/75 hover:border-[#AEDB49]/60 hover:text-[#AEDB49] cursor-pointer"
            >
              <Settings className="w-4 h-4" />
            </button>
          </div>
        </div>

        {/* Mobile / Tablet Scrollable Nav */}
        <div className="flex lg:hidden overflow-x-auto gap-1.5 px-4 pb-2.5">
          {navItems.map((item) => {
            const Icon = item.icon;
            const active = tab === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => setTab(item.id)}
                className={cn(
                  "inline-flex items-center gap-1.5 rounded-full px-3 py-1.5 text-xs font-semibold whitespace-nowrap cursor-pointer",
                  active
                    ? "bg-[#AEDB49] text-[#0C0E10]"
                    : "bg-[#14161A] text-white/65 border border-white/10"
                )}
              >
                <Icon className="w-3.5 h-3.5" />
                {item.label}
                {item.badge !== undefined && item.badge > 0 && (
                  <span className="rounded-full bg-black/25 px-1.5 text-[10px]">
                    {item.badge}
                  </span>
                )}
              </button>
            );
          })}
        </div>
      </header>

      {/* Main Workspace Stage */}
      <main className="mx-auto w-full max-w-[1480px] flex-1 px-4 py-5 pb-24">
        {tab === "canvas" && (
          <LiveCanvasView
            snapshot={snapshot}
            isRunning={runStatus === "running" || runStatus === "paused"}
            liveEvents={liveEvents}
            streamedCaptions={streamedCaptions}
            onLaunchSwarm={handleLaunchSwarm}
            onReplayRun={(runId) => connectRunStream(runId, true)}
            onOpenApprovalQueue={() => setTab("queue")}
            onRefresh={() => refreshWorkspace(false)}
            onOpenStudio={() => setTab("studio")}
          />
        )}

        {tab === "queue" && (
          <ApprovalQueueView
            snapshot={snapshot}
            onRefresh={() => refreshWorkspace(false)}
            onToast={showToast}
          />
        )}

        {tab === "studio" && (
          <CreativeStudioView
            snapshot={snapshot}
            onRefresh={() => refreshWorkspace(false)}
            onToast={showToast}
            onOpenQueue={() => setTab("queue")}
          />
        )}

        {tab === "calendar" && (
          <CalendarView
            snapshot={snapshot}
            onLaunchWeeklyPlan={(brief) => handleLaunchSwarm(brief)}
            onRefresh={() => refreshWorkspace(false)}
            onToast={showToast}
          />
        )}

        {tab === "brand" && (
          <BrandBrainView
            snapshot={snapshot}
            onRefresh={() => refreshWorkspace(false)}
            onToast={showToast}
          />
        )}

        {tab === "agents" && (
          <AgentTeamView
            snapshot={snapshot}
            onRefresh={() => refreshWorkspace(false)}
            onToast={showToast}
          />
        )}

        {tab === "analytics" && (
          <AnalyticsView
            snapshot={snapshot}
            onRefresh={() => refreshWorkspace(false)}
            onToast={showToast}
          />
        )}
      </main>

      {/* Human-in-the-Loop Live Takeover Dock */}
      {activeRunId && (runStatus === "running" || runStatus === "paused") && (
        <AgentInterruptBar
          runId={activeRunId}
          status={runStatus}
          onStatusChange={(s) => setRunStatus(s)}
        />
      )}

      {/* Provider Settings Modal */}
      {settingsOpen && (
        <SettingsModal
          settings={snapshot.settings}
          onClose={() => setSettingsOpen(false)}
          onSaved={async () => {
            await refreshWorkspace(false);
            showToast("Provider configuration saved ✓");
          }}
        />
      )}

      {/* Subtle Toast Banner */}
      {toast && (
        <div className="fixed top-16 right-4 z-50 max-w-sm rounded-xl border border-[#AEDB49]/40 bg-[#14161A]/95 px-4 py-2.5 text-xs font-medium text-white shadow-2xl backdrop-blur-md">
          {toast}
        </div>
      )}
    </div>
  );
}
