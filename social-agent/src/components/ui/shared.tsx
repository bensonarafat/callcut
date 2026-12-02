"use client";

import React, { useRef, useState } from "react";
import { Mic, MicOff, Sparkles, Volume2, CheckCircle2, Film, Image as ImageIcon } from "lucide-react";
import type { ContentItem, ContentItemState, SeedanceModelTier, SocialPlatform } from "@/lib/types";
import { cn, PLATFORM_META, STATE_META } from "@/lib/utils";
import { SEEDANCE_TIERS } from "@/lib/seedance";

interface SpeechRecognitionEventLike {
  results: {
    [index: number]: {
      [index: number]: { transcript: string };
      isFinal: boolean;
    };
    length: number;
  };
}

interface SpeechRecognitionLike {
  continuous: boolean;
  interimResults: boolean;
  lang: string;
  onresult: ((ev: SpeechRecognitionEventLike) => void) | null;
  onerror: (() => void) | null;
  onend: (() => void) | null;
  start: () => void;
  stop: () => void;
}

export function VoiceOrbButton({
  onTranscript,
  samplePhrase,
  size = "md",
  label,
}: {
  onTranscript: (text: string) => void;
  samplePhrase?: string;
  size?: "sm" | "md";
  label?: string;
}) {
  const [listening, setListening] = useState(false);
  const recognitionRef = useRef<SpeechRecognitionLike | null>(null);

  const toggleListening = () => {
    if (listening && recognitionRef.current) {
      recognitionRef.current.stop();
      setListening(false);
      return;
    }

    const win = window as unknown as {
      SpeechRecognition?: new () => SpeechRecognitionLike;
      webkitSpeechRecognition?: new () => SpeechRecognitionLike;
    };
    const SpeechRec = win.SpeechRecognition || win.webkitSpeechRecognition;

    if (!SpeechRec) {
      if (samplePhrase) {
        onTranscript(samplePhrase);
      }
      return;
    }

    try {
      const rec = new SpeechRec();
      rec.continuous = false;
      rec.interimResults = true;
      rec.lang = "en-US";
      rec.onresult = (ev) => {
        let finalTranscript = "";
        for (let i = 0; i < ev.results.length; i++) {
          finalTranscript += ev.results[i][0].transcript;
        }
        if (finalTranscript.trim()) {
          onTranscript(finalTranscript.trim());
        }
      };
      rec.onerror = () => {
        setListening(false);
        if (samplePhrase) onTranscript(samplePhrase);
      };
      rec.onend = () => setListening(false);
      recognitionRef.current = rec;
      setListening(true);
      rec.start();
    } catch {
      setListening(false);
      if (samplePhrase) onTranscript(samplePhrase);
    }
  };

  return (
    <button
      type="button"
      onClick={toggleListening}
      title={listening ? "Stop voice capture" : "Speak naturally (Web Speech / ElevenLabs Scribe)"}
      className={cn(
        "inline-flex items-center justify-center gap-1.5 rounded-full border font-medium transition-all cursor-pointer shrink-0",
        size === "sm" ? "h-8 px-2.5 text-xs" : "h-10 px-3.5 text-xs",
        listening
          ? "border-[#AEDB49] bg-[#AEDB49] text-[#0C0E10] animate-orb-pulse"
          : "border-white/15 bg-[#1C1F24] text-white/90 hover:border-[#AEDB49]/60 hover:text-[#AEDB49]"
      )}
    >
      {listening ? <MicOff className="w-3.5 h-3.5" /> : <Mic className="w-3.5 h-3.5" />}
      {label && <span>{listening ? "Listening..." : label}</span>}
    </button>
  );
}

export function PlatformBadge({ platform }: { platform: SocialPlatform }) {
  const meta = PLATFORM_META[platform];
  return (
    <span
      className="inline-flex items-center gap-1 px-2 py-0.5 rounded-md text-[11px] font-semibold tracking-wide"
      style={{ color: meta.color, backgroundColor: meta.bg }}
    >
      {meta.short}
    </span>
  );
}

export function StateBadge({ state }: { state: ContentItemState }) {
  const meta = STATE_META[state];
  return (
    <span
      className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-[11px] font-semibold"
      style={{ color: meta.color, backgroundColor: meta.bg }}
    >
      <span
        className="w-1.5 h-1.5 rounded-full"
        style={{ backgroundColor: meta.color }}
      />
      {meta.label}
    </span>
  );
}

export function SeedanceTierPill({ tier }: { tier: SeedanceModelTier }) {
  const spec = SEEDANCE_TIERS[tier];
  const isPro = tier === "seedance_2_5_pro";
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1 px-2 py-0.5 rounded-md text-[11px] font-medium border",
        isPro
          ? "border-violet-400/35 bg-violet-500/15 text-violet-200"
          : tier === "ai_image"
          ? "border-sky-400/30 bg-sky-500/10 text-sky-200"
          : "border-[#AEDB49]/35 bg-[#AEDB49]/12 text-[#C3EA64]"
      )}
    >
      <Sparkles className="w-3 h-3" />
      {spec.shortLabel}
    </span>
  );
}

export function MediaPreviewPlayer({
  item,
  compact = false,
}: {
  item: ContentItem;
  compact?: boolean;
}) {
  const mediaUrl = item.polishedMediaUrl || item.rawMediaUrl;
  const isVideo = Boolean(mediaUrl && mediaUrl.endsWith(".mp4"));

  return (
    <div
      className={cn(
        "relative overflow-hidden rounded-xl border border-white/10 bg-[#0A0C0F] flex items-center justify-center",
        compact ? "h-44" : "h-72 sm:h-80"
      )}
    >
      {isVideo && mediaUrl ? (
        <video
          key={mediaUrl}
          src={mediaUrl}
          poster={item.thumbnailUrl || undefined}
          controls
          playsInline
          loop
          muted
          className="w-full h-full object-contain bg-black"
        />
      ) : mediaUrl || item.thumbnailUrl ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          src={mediaUrl || item.thumbnailUrl || ""}
          alt={item.title}
          className="w-full h-full object-cover"
        />
      ) : (
        <div className="flex flex-col items-center gap-2 text-white/40 text-xs">
          {item.contentType === "reel_video" ? (
            <Film className="w-7 h-7 text-[#AEDB49]/60" />
          ) : (
            <ImageIcon className="w-7 h-7 text-sky-400/60" />
          )}
          <span>Ready to render</span>
        </div>
      )}

      {/* Deterministic Brand Polish telemetry overlay */}
      <div className="pointer-events-none absolute top-2 left-2 flex flex-wrap gap-1">
        <span className="px-1.5 py-0.5 rounded bg-black/75 backdrop-blur text-[10px] font-mono text-white/85 border border-white/10">
          {item.aspectRatio} · {item.resolution}
        </span>
        {item.hasCaptions && (
          <span className="inline-flex items-center gap-0.5 px-1.5 py-0.5 rounded bg-emerald-500/20 text-emerald-300 text-[10px] font-medium border border-emerald-400/25">
            <CheckCircle2 className="w-2.5 h-2.5" />
            Captions
          </span>
        )}
        {item.loudnessNormalized && isVideo && (
          <span className="inline-flex items-center gap-0.5 px-1.5 py-0.5 rounded bg-amber-500/20 text-amber-200 text-[10px] font-medium border border-amber-400/25">
            <Volume2 className="w-2.5 h-2.5" />
            -14 LUFS
          </span>
        )}
      </div>
    </div>
  );
}
