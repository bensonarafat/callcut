"use client";

import React, { useState } from "react";
import { Bot, Plus, Power, Trash2, Sparkles } from "lucide-react";
import type {
  AgentRoleType,
  PublishMode,
  SeedanceModelTier,
  WorkspaceSnapshot,
} from "@/lib/types";
import { cn } from "@/lib/utils";
import { SeedanceTierPill } from "@/components/ui/shared";

const CURSOR_SWATCHES = [
  "#22D3EE",
  "#8B5CF6",
  "#FBBF24",
  "#34D399",
  "#F472B6",
  "#AEDB49",
  "#FB7185",
  "#60A5FA",
];

const AVAILABLE_TOOLS = [
  "read_brand_brain",
  "select_references",
  "seedance_generate",
  "image_generate",
  "elevenlabs_voice",
  "elevenlabs_sfx",
  "ffmpeg_polish",
  "route_approval_queue",
  "schedule_publish",
];

export function AgentTeamView({
  snapshot,
  onRefresh,
  onToast,
}: {
  snapshot: WorkspaceSnapshot;
  onRefresh: () => Promise<void>;
  onToast: (msg: string) => void;
}) {
  const leadAgents = snapshot.agents.filter((a) => !a.parentAgentId);
  const subAgents = snapshot.agents.filter((a) => Boolean(a.parentAgentId));

  const [name, setName] = useState("");
  const [handle, setHandle] = useState("");
  const [parentId, setParentId] = useState<string>(leadAgents[0]?.id || "");
  const [role, setRole] = useState<AgentRoleType>("seedance_producer");
  const [cursorColor, setCursorColor] = useState("#22D3EE");
  const [modelTier, setModelTier] = useState<SeedanceModelTier>("seedance_2_5_free");
  const [publishMode, setPublishMode] = useState<PublishMode>("approval");
  const [scheduleCron, setScheduleCron] = useState("0 9 * * 1");
  const [systemPrompt, setSystemPrompt] = useState("");
  const [tools, setTools] = useState<string[]>([
    "read_brand_brain",
    "select_references",
    "seedance_generate",
  ]);
  const [creating, setCreating] = useState(false);

  const toggleTool = (t: string) => {
    setTools((prev) => (prev.includes(t) ? prev.filter((x) => x !== t) : [...prev, t]));
  };

  const handleCreateAgent = async () => {
    if (!name.trim()) return;
    setCreating(true);
    try {
      const resp = await fetch("/api/agents", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          name,
          handle: handle || undefined,
          parentAgentId: parentId || null,
          role: parentId ? role : "lead",
          cursorColor,
          defaultModelTier: modelTier,
          publishMode,
          scheduleCron: parentId ? null : scheduleCron || null,
          systemPrompt:
            systemPrompt.trim() ||
            `Act as ${name} for ${snapshot.brand.name}. Use real brand assets and strict deterministic polish.`,
          allowedTools: tools,
        }),
      });
      if (resp.ok) {
        setName("");
        setHandle("");
        setSystemPrompt("");
        onToast(`Spawned custom ${parentId ? "Sub-Agent" : "Lead Agent"} "${name}" ✓`);
        await onRefresh();
      }
    } finally {
      setCreating(false);
    }
  };

  const handleToggleEnabled = async (id: string, enabled: boolean) => {
    await fetch(`/api/agents/${encodeURIComponent(id)}`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ enabled }),
    });
    await onRefresh();
  };

  const handleDeleteAgent = async (id: string) => {
    await fetch(`/api/agents/${encodeURIComponent(id)}`, { method: "DELETE" });
    onToast("Agent removed from studio roster");
    await onRefresh();
  };

  return (
    <div className="grid grid-cols-1 xl:grid-cols-12 gap-5">
      {/* Left 7 cols: Active Lead Agents & Sub-Agent Swarm Roster */}
      <div className="xl:col-span-7 space-y-4">
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4">
          <div className="flex items-center gap-2 mb-3">
            <Bot className="w-4 h-4 text-[#AEDB49]" />
            <div>
              <h2 className="text-sm font-bold text-white">Your Custom AI Agent & Sub-Agent Team</h2>
              <p className="text-xs text-white/50">
                Each enabled agent spawns its own colored multiplayer cursor on the Live Canvas.
              </p>
            </div>
          </div>

          <div className="space-y-3">
            {leadAgents.map((lead) => {
              const children = subAgents.filter((s) => s.parentAgentId === lead.id);
              return (
                <div
                  key={lead.id}
                  className="rounded-2xl border border-[#AEDB49]/25 bg-[#0C0E10] p-3.5 space-y-3"
                >
                  <div className="flex items-start justify-between gap-2">
                    <div className="flex items-center gap-2.5">
                      <div
                        className="flex h-9 w-9 items-center justify-center rounded-xl text-xs font-extrabold text-[#0C0E10]"
                        style={{ backgroundColor: lead.cursorColor }}
                      >
                        {lead.avatarBadge}
                      </div>
                      <div>
                        <div className="flex items-center gap-2">
                          <span className="text-sm font-bold text-white">{lead.name}</span>
                          <span className="font-mono text-xs" style={{ color: lead.cursorColor }}>
                            {lead.handle}
                          </span>
                          <span className="rounded bg-[#AEDB49]/15 px-1.5 py-0.5 text-[10px] font-bold uppercase text-[#C3EA64]">
                            Lead Agent
                          </span>
                        </div>
                        <p className="text-[11px] text-white/55 mt-0.5">{lead.systemPrompt}</p>
                      </div>
                    </div>
                    <div className="flex items-center gap-1.5">
                      <SeedanceTierPill tier={lead.defaultModelTier} />
                      <span className="rounded-md bg-white/6 px-2 py-0.5 text-[10px] uppercase text-white/65">
                        {lead.publishMode}
                      </span>
                    </div>
                  </div>

                  {/* Attached Sub-Agents */}
                  <div className="pl-4 border-l-2 border-white/10 space-y-2">
                    {children.map((sub) => (
                      <div
                        key={sub.id}
                        className={cn(
                          "flex items-start justify-between gap-2 rounded-xl border p-2.5 transition-opacity",
                          sub.enabled
                            ? "border-white/10 bg-[#14161A]"
                            : "border-white/5 bg-[#101215] opacity-55"
                        )}
                      >
                        <div className="flex items-start gap-2.5 min-w-0">
                          <span
                            className="mt-1 h-3 w-3 rounded-full shrink-0"
                            style={{ backgroundColor: sub.cursorColor }}
                          />
                          <div className="min-w-0">
                            <div className="flex flex-wrap items-center gap-1.5">
                              <span className="text-xs font-bold text-white">{sub.name}</span>
                              <span
                                className="font-mono text-[11px]"
                                style={{ color: sub.cursorColor }}
                              >
                                {sub.handle}
                              </span>
                              <span className="text-[10px] text-white/40 uppercase">
                                {sub.role.replace("_", " ")}
                              </span>
                            </div>
                            <p className="text-[11px] text-white/55 mt-0.5">{sub.systemPrompt}</p>
                            <div className="mt-1.5 flex flex-wrap gap-1">
                              {sub.allowedTools.map((t) => (
                                <span
                                  key={t}
                                  className="rounded bg-white/5 px-1.5 py-0.5 font-mono text-[10px] text-white/55"
                                >
                                  {t}
                                </span>
                              ))}
                            </div>
                          </div>
                        </div>

                        <div className="flex items-center gap-1 shrink-0">
                          <button
                            type="button"
                            onClick={() => void handleToggleEnabled(sub.id, !sub.enabled)}
                            title={sub.enabled ? "Disable sub-agent" : "Enable sub-agent"}
                            className={cn(
                              "rounded-lg p-1.5 cursor-pointer",
                              sub.enabled
                                ? "bg-emerald-500/15 text-emerald-300"
                                : "bg-white/5 text-white/35"
                            )}
                          >
                            <Power className="w-3.5 h-3.5" />
                          </button>
                          <button
                            type="button"
                            onClick={() => void handleDeleteAgent(sub.id)}
                            className="rounded-lg p-1.5 text-white/30 hover:text-rose-400 cursor-pointer"
                          >
                            <Trash2 className="w-3.5 h-3.5" />
                          </button>
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      </div>

      {/* Right 5 cols: Create Custom Lead Agent or Sub-Agent */}
      <div className="xl:col-span-5">
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3.5 sticky top-20">
          <div className="flex items-center gap-2">
            <Sparkles className="w-4 h-4 text-[#AEDB49]" />
            <h3 className="text-sm font-bold text-white">Create Custom Agent / Sub-Agent</h3>
          </div>

          <div className="grid grid-cols-2 gap-2.5">
            <div>
              <label className="text-[11px] text-white/50">Agent Name</label>
              <input
                value={name}
                onChange={(e) => setName(e.target.value)}
                placeholder="e.g. Reels Growth Manager"
                className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
              />
            </div>
            <div>
              <label className="text-[11px] text-white/50">Cursor Handle</label>
              <input
                value={handle}
                onChange={(e) => setHandle(e.target.value)}
                placeholder="@ReelsGrowth"
                className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs font-mono text-white"
              />
            </div>
          </div>

          <div className="grid grid-cols-2 gap-2.5">
            <div>
              <label className="text-[11px] text-white/50">Hierarchy</label>
              <select
                value={parentId}
                onChange={(e) => setParentId(e.target.value)}
                className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
              >
                <option value="">New Lead Agent (Top-level)</option>
                {leadAgents.map((l) => (
                  <option key={l.id} value={l.id}>
                    Sub-Agent under {l.name}
                  </option>
                ))}
              </select>
            </div>

            <div>
              <label className="text-[11px] text-white/50">Specialization Role</label>
              <select
                value={parentId ? role : "lead"}
                disabled={!parentId}
                onChange={(e) => setRole(e.target.value as AgentRoleType)}
                className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white disabled:opacity-45"
              >
                <option value="strategist">Strategist (Brief → Shots)</option>
                <option value="seedance_producer">Seedance Producer (Video)</option>
                <option value="image_designer">Image / Carousel Designer</option>
                <option value="voice_sfx">ElevenLabs Voice & SFX</option>
                <option value="brand_polisher">Brand Polisher (FFmpeg)</option>
                <option value="publisher">Social Publisher</option>
              </select>
            </div>
          </div>

          <div>
            <label className="text-[11px] text-white/50 block mb-1.5">
              Live On-Screen Cursor Color
            </label>
            <div className="flex flex-wrap gap-2">
              {CURSOR_SWATCHES.map((swatch) => (
                <button
                  key={swatch}
                  type="button"
                  onClick={() => setCursorColor(swatch)}
                  className={cn(
                    "h-7 w-7 rounded-full border-2 transition-transform cursor-pointer",
                    cursorColor === swatch
                      ? "border-white scale-110"
                      : "border-transparent opacity-75 hover:opacity-100"
                  )}
                  style={{ backgroundColor: swatch }}
                />
              ))}
            </div>
          </div>

          <div className="grid grid-cols-2 gap-2.5">
            <div>
              <label className="text-[11px] text-white/50">Default Engine</label>
              <select
                value={modelTier}
                onChange={(e) => setModelTier(e.target.value as SeedanceModelTier)}
                className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
              >
                <option value="seedance_2_5_free">Seedance 2.5 (Free)</option>
                <option value="seedance_2_0_free">Seedance 2.0 (Free)</option>
                <option value="seedance_2_5_pro">Seedance 2.5 (Pro)</option>
                <option value="ai_image">AI Image / Carousel</option>
              </select>
            </div>
            <div>
              <label className="text-[11px] text-white/50">Publishing Mode</label>
              <select
                value={publishMode}
                onChange={(e) => setPublishMode(e.target.value as PublishMode)}
                className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
              >
                <option value="approval">Approval Queue</option>
                <option value="hybrid">Hybrid (12h auto)</option>
                <option value="autopilot">Autopilot</option>
              </select>
            </div>
          </div>

          {!parentId && (
            <div>
              <label className="text-[11px] text-white/50">Weekly Schedule Cron</label>
              <input
                value={scheduleCron}
                onChange={(e) => setScheduleCron(e.target.value)}
                placeholder="0 9 * * 1 (Mondays 9AM)"
                className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs font-mono text-white"
              />
            </div>
          )}

          <div>
            <label className="text-[11px] text-white/50">Custom Agent Instructions</label>
            <textarea
              rows={3}
              value={systemPrompt}
              onChange={(e) => setSystemPrompt(e.target.value)}
              placeholder="Tell this agent how to craft hooks, pick camera angles, or enforce brand style..."
              className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] p-2.5 text-xs text-white"
            />
          </div>

          <div>
            <label className="text-[11px] text-white/50 block mb-1.5">Allowed Tool Permissions</label>
            <div className="flex flex-wrap gap-1.5">
              {AVAILABLE_TOOLS.map((tool) => {
                const active = tools.includes(tool);
                return (
                  <button
                    key={tool}
                    type="button"
                    onClick={() => toggleTool(tool)}
                    className={cn(
                      "rounded-lg border px-2 py-1 font-mono text-[10px] cursor-pointer",
                      active
                        ? "border-[#AEDB49] bg-[#AEDB49]/15 text-[#C3EA64]"
                        : "border-white/10 bg-[#0C0E10] text-white/45"
                    )}
                  >
                    {tool}
                  </button>
                );
              })}
            </div>
          </div>

          <button
            type="button"
            disabled={creating || !name.trim()}
            onClick={() => void handleCreateAgent()}
            className="w-full inline-flex items-center justify-center gap-2 rounded-xl bg-[#AEDB49] px-4 py-2.5 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] disabled:opacity-45 cursor-pointer"
          >
            <Plus className="w-4 h-4" />
            {creating ? "Spawning Agent..." : "Add Agent to Studio Team"}
          </button>
        </div>
      </div>
    </div>
  );
}
