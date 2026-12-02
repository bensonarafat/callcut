"use client";

import React, { useState } from "react";
import { Hand, Pause, Play, Send } from "lucide-react";
import { VoiceOrbButton } from "@/components/ui/shared";

const QUICK_DIRECTIVES = [
  "@SeedanceProducer slow the camera and make the lighting warmer",
  "@BrandPolisher make captions bigger & punchier",
  "@Strategist keep opening hook under 2 seconds",
];

export function AgentInterruptBar({
  runId,
  status,
  onStatusChange,
}: {
  runId: string;
  status: "running" | "paused" | "completed" | "failed";
  onStatusChange: (s: "running" | "paused") => void;
}) {
  const [directive, setDirective] = useState("");
  const [sending, setSending] = useState(false);

  if (status !== "running" && status !== "paused") return null;

  const sendInterrupt = async (
    action: "interrupt" | "pause" | "resume",
    customText?: string
  ) => {
    setSending(true);
    try {
      const text = (customText ?? directive).trim();
      const resp = await fetch(`/api/runs/${encodeURIComponent(runId)}/interrupt`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          action,
          directive: text || undefined,
        }),
      });
      if (resp.ok) {
        if (action === "pause") onStatusChange("paused");
        else onStatusChange("running");
        if (action === "interrupt") setDirective("");
      }
    } finally {
      setSending(false);
    }
  };

  return (
    <div className="fixed bottom-4 left-1/2 -translate-x-1/2 z-40 w-[94vw] max-w-2xl rounded-2xl border border-[#AEDB49]/40 bg-[#12151B]/95 p-3 shadow-[0_12px_48px_rgba(0,0,0,0.75)] backdrop-blur-xl">
      <div className="flex items-center justify-between gap-2 mb-2">
        <div className="flex items-center gap-2 text-xs">
          <span className="inline-flex h-2 w-2 rounded-full bg-[#AEDB49] animate-pulse" />
          <Hand className="w-3.5 h-3.5 text-[#AEDB49]" />
          <span className="font-semibold text-white">
            Human Takeover Live
          </span>
          <span className="text-white/50 hidden sm:inline">
            Speak or type mid-run — agents pause politely & adapt live
          </span>
        </div>

        <button
          type="button"
          disabled={sending}
          onClick={() => sendInterrupt(status === "paused" ? "resume" : "pause")}
          className="inline-flex items-center gap-1 rounded-full border border-white/15 bg-white/5 px-2.5 py-1 text-[11px] font-semibold text-white hover:border-[#AEDB49]/60 cursor-pointer"
        >
          {status === "paused" ? (
            <>
              <Play className="w-3 h-3 text-[#AEDB49]" /> Resume
            </>
          ) : (
            <>
              <Pause className="w-3 h-3 text-amber-300" /> Pause
            </>
          )}
        </button>
      </div>

      <div className="flex items-center gap-2">
        <VoiceOrbButton
          size="sm"
          samplePhrase="@SeedanceProducer slow the camera and make the lighting warmer"
          onTranscript={(text) => setDirective(text)}
        />
        <input
          value={directive}
          onChange={(e) => setDirective(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === "Enter" && directive.trim()) {
              void sendInterrupt("interrupt");
            }
          }}
          placeholder='Interrupt live: "@SeedanceProducer slow the camera and warm the lighting"...'
          className="flex-1 rounded-xl border border-white/10 bg-[#0C0E10] px-3 py-2 text-xs text-white placeholder:text-white/35 focus:border-[#AEDB49] focus:outline-none"
        />
        <button
          type="button"
          disabled={sending || !directive.trim()}
          onClick={() => void sendInterrupt("interrupt")}
          className="inline-flex items-center gap-1 rounded-xl bg-[#AEDB49] px-3 py-2 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] disabled:opacity-40 cursor-pointer"
        >
          <Send className="w-3.5 h-3.5" />
          Redirect
        </button>
      </div>

      <div className="mt-2 flex flex-wrap gap-1.5">
        {QUICK_DIRECTIVES.map((q) => (
          <button
            key={q}
            type="button"
            onClick={() => void sendInterrupt("interrupt", q)}
            className="rounded-full border border-white/10 bg-white/5 px-2.5 py-0.5 text-[10px] text-white/70 hover:border-[#AEDB49]/50 hover:text-[#AEDB49] cursor-pointer"
          >
            {q}
          </button>
        ))}
      </div>
    </div>
  );
}
