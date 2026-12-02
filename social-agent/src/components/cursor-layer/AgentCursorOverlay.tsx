"use client";

import React, { useEffect, useRef, useState } from "react";
import type { AgentCursorEvent } from "@/lib/types";

interface RenderedCursor {
  agentId: string;
  agentName: string;
  agentHandle?: string;
  cursorColor: string;
  targetId: string;
  action: AgentCursorEvent["action"];
  statusBubble: string;
  dragLabel?: string;
  progress?: number;
  x: number;
  y: number;
  targetX: number;
  targetY: number;
  vx: number;
  vy: number;
  rippleKey: number;
  visible: boolean;
  highlightRect: { left: number; top: number; width: number; height: number } | null;
}

function resolveTargetAnchor(targetId: string, fallbackIdx: number): {
  x: number;
  y: number;
  rect: { left: number; top: number; width: number; height: number } | null;
} {
  if (typeof document === "undefined") {
    return { x: 240, y: 200, rect: null };
  }

  const exact = document.querySelector(
    `[data-agent-target="${CSS.escape(targetId)}"]`
  ) as HTMLElement | null;

  // Fallback to parent post card if caption sub-target isn't mounted yet
  const fallbackPostId = targetId.startsWith("post:")
    ? targetId.split(":").slice(0, 2).join(":")
    : null;
  const el =
    exact ||
    (fallbackPostId
      ? (document.querySelector(
          `[data-agent-target="${CSS.escape(fallbackPostId)}"]`
        ) as HTMLElement | null)
      : null);

  if (el) {
    const r = el.getBoundingClientRect();
    if (r.width > 0 && r.height > 0) {
      return {
        x: r.left + Math.min(r.width * 0.62, r.width - 28),
        y: r.top + Math.min(r.height * 0.42, 64),
        rect: { left: r.left, top: r.top, width: r.width, height: r.height },
      };
    }
  }

  // Graceful in-viewport fallback anchor if user switched tabs mid-run
  const vw = window.innerWidth;
  const vh = window.innerHeight;
  return {
    x: Math.min(vw - 260, 260 + (fallbackIdx % 4) * 170),
    y: Math.min(vh - 140, 170 + (fallbackIdx % 3) * 90),
    rect: null,
  };
}

/**
 * Real Event-Driven Multiplayer Agent Cursors Overlay:
 * Driven by typed SSE `AgentCursorEvent` frames, anchored to semantic `[data-agent-target]`
 * DOM rects, animated with spring-damper physics (`requestAnimationFrame`).
 */
export function AgentCursorOverlay({
  cursors,
  active,
}: {
  cursors: Record<string, AgentCursorEvent>;
  active: boolean;
}) {
  const simRef = useRef<Map<string, RenderedCursor>>(new Map());
  const [frameCursors, setFrameCursors] = useState<RenderedCursor[]>([]);

  // Update simulation targets whenever new SSE cursor events arrive
  useEffect(() => {
    const entries = Object.values(cursors);
    const map = simRef.current;
    const activeIds = new Set(entries.map((e) => e.agentId));

    entries.forEach((evt, idx) => {
      const anchor = resolveTargetAnchor(evt.targetId, idx);
      const prev = map.get(evt.agentId);
      const isClickLike =
        evt.action === "click" || evt.action === "drag_drop" || evt.action === "drag_start";

      if (!prev) {
        map.set(evt.agentId, {
          agentId: evt.agentId,
          agentName: evt.agentName,
          agentHandle: evt.agentHandle,
          cursorColor: evt.cursorColor,
          targetId: evt.targetId,
          action: evt.action,
          statusBubble: evt.statusBubble,
          dragLabel: evt.dragLabel,
          progress: evt.progress,
          x: anchor.x - 60,
          y: anchor.y - 40,
          targetX: anchor.x,
          targetY: anchor.y,
          vx: 0,
          vy: 0,
          rippleKey: isClickLike ? evt.timestampMs : 0,
          visible: true,
          highlightRect: anchor.rect,
        });
      } else {
        prev.targetX = anchor.x;
        prev.targetY = anchor.y;
        prev.targetId = evt.targetId;
        prev.action = evt.action;
        prev.statusBubble = evt.statusBubble;
        prev.dragLabel = evt.dragLabel;
        prev.progress = evt.progress;
        prev.cursorColor = evt.cursorColor;
        prev.agentName = evt.agentName;
        prev.agentHandle = evt.agentHandle;
        prev.highlightRect = anchor.rect;
        prev.visible = true;
        if (isClickLike) prev.rippleKey = evt.timestampMs;
      }
    });

    for (const id of map.keys()) {
      if (!activeIds.has(id)) {
        map.delete(id);
      }
    }
  }, [cursors]);

  // Spring physics loop (60fps smooth glide across scrolling/layout shifts)
  useEffect(() => {
    if (!active && Object.keys(cursors).length === 0) {
      setFrameCursors([]);
      return;
    }

    let rafId = 0;
    const stiffness = 0.14;
    const damping = 0.72;

    const tick = () => {
      const nextList: RenderedCursor[] = [];
      let idx = 0;
      for (const cur of simRef.current.values()) {
        // Re-sample DOM target rect so cursors track smoothly during scroll/layout updates
        const anchor = resolveTargetAnchor(cur.targetId, idx++);
        cur.targetX = anchor.x;
        cur.targetY = anchor.y;
        cur.highlightRect = anchor.rect;

        const dx = cur.targetX - cur.x;
        const dy = cur.targetY - cur.y;
        cur.vx = (cur.vx + dx * stiffness) * damping;
        cur.vy = (cur.vy + dy * stiffness) * damping;
        cur.x += cur.vx;
        cur.y += cur.vy;

        nextList.push({ ...cur });
      }
      setFrameCursors(nextList);
      rafId = requestAnimationFrame(tick);
    };

    rafId = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(rafId);
  }, [active, cursors]);

  if (frameCursors.length === 0) return null;

  return (
    <div className="pointer-events-none fixed inset-0 z-50 overflow-hidden">
      {/* Live element target focus halos */}
      {frameCursors.map(
        (c) =>
          c.highlightRect &&
          c.action !== "idle" && (
            <div
              key={`halo-${c.agentId}`}
              className="fixed rounded-xl transition-all duration-200"
              style={{
                left: c.highlightRect.left - 3,
                top: c.highlightRect.top - 3,
                width: c.highlightRect.width + 6,
                height: c.highlightRect.height + 6,
                border: `2px solid ${c.cursorColor}`,
                boxShadow: `0 0 24px ${c.cursorColor}33`,
              }}
            />
          )
      )}

      {/* Spring-animated multiplayer cursors */}
      {frameCursors.map((c) => {
        const radius = 10;
        const circumference = 2 * Math.PI * radius;
        const pct = typeof c.progress === "number" ? Math.max(0, Math.min(1, c.progress)) : null;

        return (
          <div
            key={c.agentId}
            className="fixed top-0 left-0 will-change-transform"
            style={{
              transform: `translate3d(${c.x.toFixed(1)}px, ${c.y.toFixed(1)}px, 0)`,
              opacity: c.action === "idle" ? 0.65 : 1,
            }}
          >
            {/* Click / drop ripple */}
            {c.rippleKey > 0 && (c.action === "click" || c.action === "drag_drop") && (
              <span
                key={c.rippleKey}
                className="animate-cursor-ripple absolute left-1 top-1 h-7 w-7 rounded-full border-2"
                style={{ borderColor: c.cursorColor }}
              />
            )}

            {/* Figma-style crisp vector pointer */}
            <svg
              width="22"
              height="24"
              viewBox="0 0 22 24"
              fill="none"
              className="drop-shadow-[0_3px_10px_rgba(0,0,0,0.75)]"
            >
              <path
                d="M2.2 1.8L20.1 10.6L11.7 13.1L8.4 21.4L2.2 1.8Z"
                fill={c.cursorColor}
                stroke="#0C0E10"
                strokeWidth="1.8"
                strokeLinejoin="round"
              />
            </svg>

            {/* Name pill + progress ring + live status bubble */}
            <div className="ml-4 -mt-1 flex flex-col items-start gap-1">
              <div
                className="inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-[11px] font-bold text-[#0C0E10] shadow-lg"
                style={{ backgroundColor: c.cursorColor }}
              >
                <span>{c.agentHandle || c.agentName}</span>
                {c.action === "generating" && pct !== null && (
                  <svg width="16" height="16" viewBox="0 0 24 24" className="-rotate-90">
                    <circle
                      cx="12"
                      cy="12"
                      r={radius}
                      fill="none"
                      stroke="rgba(12,14,16,0.28)"
                      strokeWidth="3"
                    />
                    <circle
                      cx="12"
                      cy="12"
                      r={radius}
                      fill="none"
                      stroke="#0C0E10"
                      strokeWidth="3"
                      strokeDasharray={circumference}
                      strokeDashoffset={circumference * (1 - pct)}
                    />
                  </svg>
                )}
              </div>

              {c.dragLabel && c.action === "drag_start" && (
                <div
                  className="rounded-lg border px-2 py-1 text-[11px] font-mono font-semibold bg-[#0C0E10]/95 text-white shadow-xl backdrop-blur"
                  style={{ borderColor: c.cursorColor }}
                >
                  ↗ {c.dragLabel}
                </div>
              )}

              {c.statusBubble && (
                <div className="max-w-[260px] rounded-lg border border-white/15 bg-[#101318]/95 px-2.5 py-1 text-[11px] leading-snug text-white/92 shadow-2xl backdrop-blur-md">
                  {c.statusBubble}
                </div>
              )}
            </div>
          </div>
        );
      })}
    </div>
  );
}
