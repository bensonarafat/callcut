"use client";

import React, { useState } from "react";
import { CalendarDays, Play, Sparkles } from "lucide-react";
import type { ContentItem, WorkspaceSnapshot } from "@/lib/types";
import { cn, formatRelativeDate, PLATFORM_META } from "@/lib/utils";
import { PlatformBadge, SeedanceTierPill, StateBadge } from "@/components/ui/shared";

export function CalendarView({
  snapshot,
  onLaunchWeeklyPlan,
  onRefresh,
  onToast,
}: {
  snapshot: WorkspaceSnapshot;
  onLaunchWeeklyPlan: (brief: string) => Promise<void>;
  onRefresh: () => Promise<void>;
  onToast: (msg: string) => void;
}) {
  const [reschedulingId, setReschedulingId] = useState<string | null>(null);

  // Build 7-day rolling calendar window starting yesterday
  const days = Array.from({ length: 7 }, (_, i) => {
    const d = new Date();
    d.setDate(d.getDate() - 1 + i);
    const key = d.toISOString().slice(0, 10);
    return {
      key,
      label: d.toLocaleDateString("en-US", { weekday: "short" }),
      dateNum: d.getDate(),
      month: d.toLocaleDateString("en-US", { month: "short" }),
      isToday: i === 1,
    };
  });

  const handleShiftDay = async (item: ContentItem, deltaDays: number) => {
    setReschedulingId(item.id);
    try {
      const base = item.scheduledAt ? new Date(item.scheduledAt) : new Date();
      base.setDate(base.getDate() + deltaDays);
      const resp = await fetch(`/api/posts/${encodeURIComponent(item.id)}/action`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "reschedule", scheduledAt: base.toISOString() }),
      });
      if (resp.ok) {
        onToast(`Moved "${item.title.slice(0, 26)}" to ${formatRelativeDate(base.toISOString())}`);
        await onRefresh();
      }
    } finally {
      setReschedulingId(null);
    }
  };

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-white/10 bg-[#14161A] p-4">
        <div className="flex items-center gap-2.5">
          <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-cyan-500/15 border border-cyan-400/30">
            <CalendarDays className="w-4 h-4 text-cyan-300" />
          </div>
          <div>
            <h2 className="text-base font-bold text-white">Weekly Strategy & Content Calendar</h2>
            <p className="text-xs text-white/55">
              Smart format mix (Seedance Reels + Branded LinkedIn/X Carousels) tuned by your channel publish rules.
            </p>
          </div>
        </div>

        <button
          type="button"
          onClick={() =>
            void onLaunchWeeklyPlan(
              `Weekly autonomous strategy for ${snapshot.brand.name}: plan 2 vertical Seedance Reels using @product1 + @frame1 and 1 LinkedIn editorial breakdown based on our 48h retro.`
            )
          }
          className="inline-flex items-center gap-2 rounded-xl bg-[#AEDB49] px-4 py-2 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] cursor-pointer"
        >
          <Play className="w-3.5 h-3.5 fill-current" />
          Plan Weekly Batch with @Strategist
        </button>
      </div>

      {/* Connected Channel Cadence Strip */}
      <div className="grid grid-cols-2 sm:grid-cols-5 gap-2.5">
        {snapshot.socialAccounts.map((acct) => {
          const meta = PLATFORM_META[acct.platform];
          return (
            <div
              key={acct.id}
              className="rounded-xl border border-white/10 bg-[#14161A] p-3 flex flex-col gap-1"
            >
              <div className="flex items-center justify-between">
                <span className="text-xs font-bold" style={{ color: meta.color }}>
                  {meta.label}
                </span>
                <span
                  className={cn(
                    "rounded-full px-2 py-0.5 text-[10px] font-bold uppercase",
                    acct.publishMode === "autopilot"
                      ? "bg-[#AEDB49]/20 text-[#C3EA64]"
                      : acct.publishMode === "hybrid"
                      ? "bg-sky-500/20 text-sky-300"
                      : "bg-amber-500/20 text-amber-300"
                  )}
                >
                  {acct.publishMode}
                </span>
              </div>
              <div className="text-[11px] text-white/60 truncate">{acct.handle}</div>
              <div className="text-[10px] text-white/40 truncate">
                Slots: {acct.postingSlots.join(" · ")}
              </div>
            </div>
          );
        })}
      </div>

      {/* 7-Day Rolling Calendar Grid */}
      <div className="grid grid-cols-1 md:grid-cols-7 gap-2.5">
        {days.map((day) => {
          const dayPosts = snapshot.contentItems.filter(
            (p) => p.scheduledAt && p.scheduledAt.slice(0, 10) === day.key && p.state !== "rejected"
          );
          return (
            <div
              key={day.key}
              data-agent-target={`calendar:${day.key}`}
              className={cn(
                "rounded-2xl border p-3 min-h-[260px] flex flex-col gap-2.5",
                day.isToday
                  ? "border-[#AEDB49]/45 bg-[#141812]"
                  : "border-white/10 bg-[#14161A]"
              )}
            >
              <div className="flex items-center justify-between border-b border-white/8 pb-2">
                <div>
                  <div className="text-[10px] uppercase tracking-wider text-white/45">
                    {day.label}
                  </div>
                  <div className="text-sm font-bold text-white">
                    {day.month} {day.dateNum}
                  </div>
                </div>
                {day.isToday && (
                  <span className="rounded-full bg-[#AEDB49] px-2 py-0.5 text-[9px] font-extrabold text-[#0C0E10]">
                    TODAY
                  </span>
                )}
              </div>

              {dayPosts.length === 0 ? (
                <div className="flex-1 flex items-center justify-center text-center text-[11px] text-white/25">
                  Open slot
                </div>
              ) : (
                <div className="space-y-2">
                  {dayPosts.map((post) => (
                    <div
                      key={post.id}
                      className="rounded-xl border border-white/10 bg-[#0C0E10] p-2.5 space-y-1.5"
                    >
                      <div className="flex flex-wrap gap-1">
                        {post.platforms.map((p) => (
                          <PlatformBadge key={p} platform={p} />
                        ))}
                      </div>
                      <div className="text-[11px] font-semibold text-white leading-snug line-clamp-2">
                        {post.title}
                      </div>
                      <div className="flex items-center justify-between gap-1">
                        <SeedanceTierPill tier={post.seedanceModelTier} />
                      </div>
                      <StateBadge state={post.state} />
                      <div className="flex items-center justify-between pt-1 text-[10px] text-white/45">
                        <button
                          type="button"
                          disabled={reschedulingId === post.id}
                          onClick={() => void handleShiftDay(post, -1)}
                          className="hover:text-white cursor-pointer"
                        >
                          ← -1d
                        </button>
                        <button
                          type="button"
                          disabled={reschedulingId === post.id}
                          onClick={() => void handleShiftDay(post, 1)}
                          className="hover:text-[#AEDB49] cursor-pointer"
                        >
                          +1d →
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          );
        })}
      </div>

      {/* Strategy Retro Hint */}
      <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 flex items-start gap-3">
        <Sparkles className="w-4 h-4 text-[#AEDB49] shrink-0 mt-0.5" />
        <div className="text-xs text-white/75 space-y-1">
          <div className="font-bold text-white">Autonomous Learning Loop Active</div>
          <p>{snapshot.retro.bestHookPattern}</p>
        </div>
      </div>
    </div>
  );
}
