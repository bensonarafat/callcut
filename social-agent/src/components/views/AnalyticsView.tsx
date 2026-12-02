"use client";

import React, { useState } from "react";
import {
  BarChart3,
  Coins,
  RefreshCw,
  Sparkles,
  TrendingUp,
  Check,
} from "lucide-react";
import type { PlanTier, WorkspaceSnapshot } from "@/lib/types";
import { PLAN_PRICING } from "@/lib/seedance";
import { cn, formatNumber, formatRelativeDate, PLATFORM_META } from "@/lib/utils";
import { PlatformBadge } from "@/components/ui/shared";

export function AnalyticsView({
  snapshot,
  onRefresh,
  onToast,
}: {
  snapshot: WorkspaceSnapshot;
  onRefresh: () => Promise<void>;
  onToast: (msg: string) => void;
}) {
  const [syncing, setSyncing] = useState(false);
  const [billingBusy, setBillingBusy] = useState(false);

  const totalViews = snapshot.metrics.reduce((sum, m) => sum + m.views, 0);
  const totalEngagements = snapshot.metrics.reduce(
    (sum, m) => sum + m.likes + m.comments + m.shares + m.saves,
    0
  );

  const handleSyncMetrics = async () => {
    setSyncing(true);
    try {
      const resp = await fetch("/api/analytics/sync", { method: "POST" });
      if (resp.ok) {
        onToast("Synced 48h metrics & saved Weekly Strategy Retro to Brand Memory ✓");
        await onRefresh();
      }
    } finally {
      setSyncing(false);
    }
  };

  const handlePlanOrTopup = async (payload: { plan?: PlanTier; topUpCredits?: number }) => {
    setBillingBusy(true);
    try {
      const resp = await fetch("/api/credits", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      if (resp.ok) {
        onToast(
          payload.plan
            ? `Switched workspace to ${payload.plan.toUpperCase()} plan ✓`
            : `Added +${payload.topUpCredits} credits to ledger ✓`
        );
        await onRefresh();
      }
    } finally {
      setBillingBusy(false);
    }
  };

  return (
    <div className="space-y-5">
      {/* KPI Header */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4">
          <div className="text-[11px] text-white/50">Total 48h / 7d Views</div>
          <div className="mt-1 text-2xl font-extrabold text-white">{formatNumber(totalViews)}</div>
          <div className="text-[11px] text-emerald-300 mt-1 flex items-center gap-1">
            <TrendingUp className="w-3 h-3" /> Top: {PLATFORM_META[snapshot.retro.topPlatform].label}
          </div>
        </div>

        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4">
          <div className="text-[11px] text-white/50">Avg Engagement Rate</div>
          <div className="mt-1 text-2xl font-extrabold text-[#AEDB49]">
            {snapshot.retro.avgEngagementRate}%
          </div>
          <div className="text-[11px] text-white/45 mt-1">
            {formatNumber(totalEngagements)} likes, saves & shares
          </div>
        </div>

        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4">
          <div className="text-[11px] text-white/50">Credit Balance</div>
          <div className="mt-1 text-2xl font-extrabold text-white flex items-baseline gap-1.5">
            {snapshot.workspace.creditBalance}
            <span className="text-xs font-normal text-white/45">
              / {snapshot.workspace.monthlyCredits} mo
            </span>
          </div>
          <div className="text-[11px] text-white/45 mt-1 capitalize">
            Plan: {snapshot.workspace.plan} · Auto-refund enabled
          </div>
        </div>

        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 flex flex-col justify-between">
          <div className="text-[11px] text-white/50">Learning Loop Sync</div>
          <button
            type="button"
            disabled={syncing}
            onClick={() => void handleSyncMetrics()}
            className="mt-2 inline-flex items-center justify-center gap-1.5 rounded-xl bg-[#AEDB49] px-3 py-2 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] cursor-pointer"
          >
            <RefreshCw className={cn("w-3.5 h-3.5", syncing && "animate-spin")} />
            {syncing ? "Syncing..." : "Sync 48h & Run Retro"}
          </button>
        </div>
      </div>

      {/* Strategy Retro + Metrics Table */}
      <div className="grid grid-cols-1 xl:grid-cols-12 gap-5">
        <div className="xl:col-span-5 rounded-2xl border border-[#AEDB49]/25 bg-[#14161A] p-4 space-y-3">
          <div className="flex items-center gap-2">
            <Sparkles className="w-4 h-4 text-[#AEDB49]" />
            <h3 className="text-sm font-bold text-white">Weekly Strategy Retro</h3>
          </div>
          <div className="rounded-xl bg-[#0C0E10] border border-white/8 p-3 text-xs">
            <div className="text-[10px] uppercase tracking-wider text-white/45">
              Winning Hook Pattern
            </div>
            <div className="text-white font-semibold mt-1">{snapshot.retro.bestHookPattern}</div>
          </div>
          <ul className="space-y-2 text-xs text-white/80">
            {snapshot.retro.recommendations.map((rec, i) => (
              <li
                key={i}
                className="flex items-start gap-2 rounded-xl bg-[#0C0E10] border border-white/8 p-2.5"
              >
                <span className="mt-0.5 h-4 w-4 rounded-full bg-[#AEDB49]/20 text-[#AEDB49] flex items-center justify-center text-[10px] font-bold shrink-0">
                  {i + 1}
                </span>
                <span>{rec}</span>
              </li>
            ))}
          </ul>
        </div>

        <div className="xl:col-span-7 rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
          <div className="flex items-center gap-2">
            <BarChart3 className="w-4 h-4 text-sky-300" />
            <h3 className="text-sm font-bold text-white">Published Post Performance (48h & 7d)</h3>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-white/10 text-[10px] uppercase text-white/45">
                  <th className="py-2 pr-3">Platform</th>
                  <th className="py-2 pr-3">Window</th>
                  <th className="py-2 pr-3">Views</th>
                  <th className="py-2 pr-3">Likes</th>
                  <th className="py-2 pr-3">Shares</th>
                  <th className="py-2 pr-3">Saves</th>
                  <th className="py-2">Eng. Rate</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-white/8">
                {snapshot.metrics.map((m) => (
                  <tr key={m.id} className="text-white/85">
                    <td className="py-2.5 pr-3">
                      <PlatformBadge platform={m.platform} />
                    </td>
                    <td className="py-2.5 pr-3 font-mono text-white/55">{m.window}</td>
                    <td className="py-2.5 pr-3 font-semibold">{formatNumber(m.views)}</td>
                    <td className="py-2.5 pr-3">{formatNumber(m.likes)}</td>
                    <td className="py-2.5 pr-3">{formatNumber(m.shares)}</td>
                    <td className="py-2.5 pr-3">{formatNumber(m.saves)}</td>
                    <td className="py-2.5 font-bold text-[#AEDB49]">{m.engagementRate}%</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      </div>

      {/* Pricing Tiers & Double-Entry Credit Ledger */}
      <div className="grid grid-cols-1 xl:grid-cols-12 gap-5">
        <div className="xl:col-span-7 rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <h3 className="text-sm font-bold text-white">Plan Tiers & Free-Tier Guardrails</h3>
              <p className="text-[11px] text-white/50">
                Draft-at-480p, publish-at-1080p protects 70–80% gross margin. Daily free cap:{" "}
                {snapshot.workspace.dailyFreeSpent}/{snapshot.workspace.dailyFreeCap} cr.
              </p>
            </div>
            <button
              type="button"
              disabled={billingBusy}
              onClick={() => void handlePlanOrTopup({ topUpCredits: 100 })}
              className="inline-flex items-center gap-1.5 rounded-xl border border-[#AEDB49]/40 bg-[#AEDB49]/15 px-3 py-1.5 text-xs font-bold text-[#C3EA64] hover:bg-[#AEDB49] hover:text-[#0C0E10] cursor-pointer"
            >
              <Coins className="w-3.5 h-3.5" /> +100 Credits Pack
            </button>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            {PLAN_PRICING.map((plan) => {
              const current = snapshot.workspace.plan === plan.id;
              return (
                <div
                  key={plan.id}
                  className={cn(
                    "rounded-xl border p-3.5 flex flex-col justify-between gap-3",
                    current
                      ? "border-[#AEDB49] bg-[#AEDB49]/10"
                      : "border-white/10 bg-[#0C0E10]"
                  )}
                >
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-bold text-white">{plan.name}</span>
                      <span className="text-sm font-extrabold text-[#AEDB49]">
                        ${plan.priceMonthly}/mo
                      </span>
                    </div>
                    <div className="text-[11px] text-white/50 mt-0.5">
                      {plan.creditsMonthly} cr/mo · {plan.brandsLimit} · {plan.channelsLimit}
                    </div>
                    <ul className="mt-2.5 space-y-1 text-[11px] text-white/75">
                      {plan.highlights.map((h) => (
                        <li key={h} className="flex items-start gap-1.5">
                          <Check className="w-3 h-3 text-[#AEDB49] shrink-0 mt-0.5" />
                          <span>{h}</span>
                        </li>
                      ))}
                    </ul>
                  </div>

                  <button
                    type="button"
                    disabled={billingBusy || current}
                    onClick={() => void handlePlanOrTopup({ plan: plan.id })}
                    className={cn(
                      "w-full rounded-lg py-1.5 text-xs font-bold cursor-pointer",
                      current
                        ? "bg-white/10 text-white/50 cursor-default"
                        : "bg-white/10 text-white hover:bg-[#AEDB49] hover:text-[#0C0E10]"
                    )}
                  >
                    {current ? "Current Plan" : `Switch to ${plan.name}`}
                  </button>
                </div>
              );
            })}
          </div>
        </div>

        <div className="xl:col-span-5 rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
          <div className="flex items-center gap-2">
            <Coins className="w-4 h-4 text-[#AEDB49]" />
            <h3 className="text-sm font-bold text-white">Immutable Double-Entry Credit Ledger</h3>
          </div>
          <div className="space-y-1.5 max-h-96 overflow-y-auto pr-1">
            {snapshot.ledger.map((entry) => (
              <div
                key={entry.id}
                className="flex items-center justify-between gap-2 rounded-xl border border-white/8 bg-[#0C0E10] px-3 py-2 text-xs"
              >
                <div className="min-w-0">
                  <div className="text-white/85 truncate">{entry.note}</div>
                  <div className="text-[10px] text-white/40">
                    {entry.reason.toUpperCase()} · {formatRelativeDate(entry.createdAt)}
                  </div>
                </div>
                <span
                  className={cn(
                    "font-mono font-bold shrink-0",
                    entry.delta >= 0 ? "text-emerald-300" : "text-amber-300"
                  )}
                >
                  {entry.delta >= 0 ? `+${entry.delta}` : entry.delta} cr
                </span>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
