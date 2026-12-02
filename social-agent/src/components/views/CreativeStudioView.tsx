"use client";

import React, { useMemo, useRef, useState } from "react";
import {
  Check,
  Film,
  Sparkles,
  Upload,
  Wand2,
  ArrowRight,
  Coins,
  Volume2,
} from "lucide-react";
import type {
  AspectRatio,
  ContentItem,
  SeedanceModelTier,
  ShotPlan,
  SocialPlatform,
  VideoResolution,
  WorkspaceSnapshot,
} from "@/lib/types";
import {
  ELEVENLABS_STOCK_VOICES,
  estimateGenerationCredits,
  SEEDANCE_TIERS,
} from "@/lib/seedance";
import { cn, PLATFORM_META } from "@/lib/utils";
import { MediaPreviewPlayer, VoiceOrbButton } from "@/components/ui/shared";

const CAMERA_CHIPS = [
  "Slow Dolly In",
  "Product Hero Orbit",
  "Handheld Documentary",
  "First → Last Morph",
];

export function CreativeStudioView({
  snapshot,
  onRefresh,
  onToast,
  onOpenQueue,
}: {
  snapshot: WorkspaceSnapshot;
  onRefresh: () => Promise<void>;
  onToast: (msg: string) => void;
  onOpenQueue: () => void;
}) {
  const [tier, setTier] = useState<SeedanceModelTier>("seedance_2_5_free");
  const [selectedRefIds, setSelectedRefIds] = useState<string[]>(
    snapshot.assets.slice(0, 2).map((a) => a.id)
  );
  const [instruction, setInstruction] = useState(
    "Start on @frame1 neon street, slow camera push-in onto @product1 sneaker hitting wet asphalt with lime reflections, moody rain soundscape, 5 seconds vertical."
  );
  const [cameraPreset, setCameraPreset] = useState<string>("Slow Dolly In");
  const [aspectRatio, setAspectRatio] = useState<AspectRatio>("9:16");
  const [durationSeconds, setDurationSeconds] = useState<number>(5);
  const [resolution, setResolution] = useState<VideoResolution>("480p");
  const [voiceId, setVoiceId] = useState<string>(snapshot.brand.defaultVoiceId);
  const [platforms, setPlatforms] = useState<SocialPlatform[]>(["instagram", "tiktok"]);
  const [shotPlan, setShotPlan] = useState<ShotPlan | null>(null);
  const [editedPrompt, setEditedPrompt] = useState("");
  const [planning, setPlanning] = useState(false);
  const [generating, setGenerating] = useState(false);
  const [latestTake, setLatestTake] = useState<ContentItem | null>(null);
  const fileRef = useRef<HTMLInputElement | null>(null);

  const tierSpec = SEEDANCE_TIERS[tier];
  const isByok =
    snapshot.settings.elevenLabsMode === "elevenlabs_byok" &&
    snapshot.settings.elevenLabsApiKeySet;

  const estimatedCredits = useMemo(
    () => estimateGenerationCredits(tier, durationSeconds, resolution, isByok),
    [tier, durationSeconds, resolution, isByok]
  );

  const handleTierSwitch = (nextTier: SeedanceModelTier) => {
    setTier(nextTier);
    const spec = SEEDANCE_TIERS[nextTier];
    setResolution(spec.defaultResolution);
    if (nextTier !== "ai_image") {
      setDurationSeconds((prev) => Math.min(spec.maxDurationSeconds, Math.max(4, prev || 5)));
    }
    setShotPlan(null);
  };

  const toggleRef = (id: string) => {
    setSelectedRefIds((prev) =>
      prev.includes(id)
        ? prev.filter((x) => x !== id)
        : [...prev, id].slice(0, tierSpec.maxReferences)
    );
  };

  const togglePlatform = (p: SocialPlatform) => {
    setPlatforms((prev) =>
      prev.includes(p)
        ? prev.length > 1
          ? prev.filter((x) => x !== p)
          : prev
        : [...prev, p]
    );
  };

  const handleUploadFrame = async (file: File, role: "start_frame" | "end_frame" | "product") => {
    const form = new FormData();
    form.append("file", file);
    form.append("role", role);
    const resp = await fetch("/api/assets", { method: "POST", body: form });
    if (resp.ok) {
      const data = (await resp.json()) as { asset: { id: string; tag: string } };
      setSelectedRefIds((prev) => [data.asset.id, ...prev]);
      onToast(`Uploaded ${data.asset.tag} to Reference Vault ✓`);
      await onRefresh();
    }
  };

  const handleBuildShotPlan = async () => {
    if (!instruction.trim()) return;
    setPlanning(true);
    try {
      const resp = await fetch("/api/studio/plan", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          instruction,
          tier,
          durationSeconds,
          resolution,
          aspectRatio,
          referenceAssetIds: selectedRefIds,
          cameraPreset,
        }),
      });
      const data = (await resp.json()) as { shotPlan?: ShotPlan; error?: string };
      if (resp.ok && data.shotPlan) {
        setShotPlan(data.shotPlan);
        setEditedPrompt(data.shotPlan.cinematographicPrompt);
        onToast("AI Shot Plan ready — inspect & edit before spending credits");
      } else {
        onToast(data.error || "Could not build shot plan");
      }
    } finally {
      setPlanning(false);
    }
  };

  const handleGenerate = async () => {
    setGenerating(true);
    try {
      const resp = await fetch("/api/studio/generate", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          instruction,
          editedPrompt: editedPrompt || undefined,
          tier,
          durationSeconds,
          resolution,
          aspectRatio,
          platforms,
          referenceAssetIds: selectedRefIds,
          voiceId,
          cameraPreset,
          shotPlan,
        }),
      });
      const data = (await resp.json()) as {
        item?: ContentItem;
        providerNote?: string;
        creditsCharged?: number;
        error?: string;
      };
      if (!resp.ok) {
        onToast(data.error || "Generation failed");
      } else if (data.item) {
        setLatestTake(data.item);
        onToast(`${data.providerNote || "Generated & polished"} (${data.creditsCharged ?? 0} cr) ✓`);
        await onRefresh();
      }
    } finally {
      setGenerating(false);
    }
  };

  return (
    <div className="grid grid-cols-1 xl:grid-cols-12 gap-5">
      {/* Left 7 cols: 4-Step Reference-Driven Studio Controls */}
      <div className="xl:col-span-7 space-y-4">
        {/* Step 1: Reference & Frame Tray */}
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
          <div className="flex items-center justify-between">
            <div>
              <h3 className="text-xs font-bold uppercase tracking-wider text-[#AEDB49]">
                1. Reference & Start/End Frame Tray
              </h3>
              <p className="text-xs text-white/50">
                Select up to {tierSpec.maxReferences} assets ({tierSpec.supportsEndFrame ? "Start → End Frame supported" : "Start Frame + Refs"})
              </p>
            </div>
            <div>
              <input
                ref={fileRef}
                type="file"
                accept="image/*,video/*"
                className="hidden"
                onChange={(e) => {
                  const f = e.target.files?.[0];
                  if (f) void handleUploadFrame(f, "start_frame");
                }}
              />
              <button
                type="button"
                onClick={() => fileRef.current?.click()}
                className="inline-flex items-center gap-1.5 rounded-xl border border-white/12 bg-white/5 px-3 py-1.5 text-xs font-medium text-white hover:border-[#AEDB49]/50 cursor-pointer"
              >
                <Upload className="w-3.5 h-3.5" />
                Upload Frame
              </button>
            </div>
          </div>

          <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
            {snapshot.assets.map((asset) => {
              const selected = selectedRefIds.includes(asset.id);
              return (
                <button
                  key={asset.id}
                  type="button"
                  onClick={() => toggleRef(asset.id)}
                  className={cn(
                    "relative flex flex-col rounded-xl border p-2 text-left transition-all cursor-pointer",
                    selected
                      ? "border-[#AEDB49] bg-[#AEDB49]/10 shadow-md shadow-[#AEDB49]/10"
                      : "border-white/10 bg-[#0C0E10] hover:border-white/25"
                  )}
                >
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={asset.publicUrl}
                    alt={asset.name}
                    className="h-20 w-full rounded-lg object-cover mb-2 border border-white/8"
                  />
                  <div className="flex items-center justify-between gap-1">
                    <span className="font-mono text-[11px] font-bold text-[#AEDB49] truncate">
                      {asset.tag}
                    </span>
                    {selected && (
                      <span className="flex h-4 w-4 items-center justify-center rounded-full bg-[#AEDB49] text-[#0C0E10]">
                        <Check className="w-2.5 h-2.5 stroke-[3]" />
                      </span>
                    )}
                  </div>
                  <span className="text-[10px] text-white/50 truncate">
                    {asset.role.replace("_", " ")}
                  </span>
                </button>
              );
            })}
          </div>
        </div>

        {/* Step 2: Engine Picker (Seedance 2.5 Free vs 2.0 Free vs 2.5 Pro vs AI Image) */}
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
          <div className="flex items-center justify-between">
            <h3 className="text-xs font-bold uppercase tracking-wider text-[#AEDB49]">
              2. Pick Generation Engine (ElevenLabs Unified Backbone)
            </h3>
            <span className="text-[11px] text-white/50 font-mono">
              {isByok ? "BYOK Mode (0 app cr)" : `Est. ${estimatedCredits} credits`}
            </span>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
            {(Object.keys(SEEDANCE_TIERS) as SeedanceModelTier[]).map((key) => {
              const spec = SEEDANCE_TIERS[key];
              const active = tier === key;
              return (
                <button
                  key={key}
                  type="button"
                  onClick={() => handleTierSwitch(key)}
                  className={cn(
                    "rounded-xl border p-3 text-left transition-all cursor-pointer",
                    active
                      ? "border-[#AEDB49] bg-[#AEDB49]/12"
                      : "border-white/10 bg-[#0C0E10] hover:border-white/25"
                  )}
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-bold text-white">{spec.label}</span>
                    <span className="rounded-full bg-white/10 px-2 py-0.5 text-[10px] font-mono text-[#C3EA64]">
                      {spec.badge}
                    </span>
                  </div>
                  <p className="mt-1 text-[11px] text-white/55 leading-snug">{spec.description}</p>
                </button>
              );
            })}
          </div>

          {/* Aspect Ratio, Duration, Resolution & Voice Lock */}
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5 pt-1">
            <div>
              <label className="block text-[10px] uppercase tracking-wider text-white/45 mb-1">
                Aspect Ratio
              </label>
              <select
                value={aspectRatio}
                onChange={(e) => setAspectRatio(e.target.value as AspectRatio)}
                className="w-full rounded-lg border border-white/12 bg-[#0C0E10] px-2.5 py-2 text-xs text-white"
              >
                <option value="9:16">9:16 Vertical (Reels/TT)</option>
                <option value="4:5">4:5 Editorial (IG/LI)</option>
                <option value="1:1">1:1 Square</option>
                <option value="16:9">16:9 Widescreen (X/YT)</option>
              </select>
            </div>

            <div>
              <label className="block text-[10px] uppercase tracking-wider text-white/45 mb-1">
                Resolution
              </label>
              <select
                value={resolution}
                onChange={(e) => setResolution(e.target.value as VideoResolution)}
                className="w-full rounded-lg border border-white/12 bg-[#0C0E10] px-2.5 py-2 text-xs text-white"
              >
                {tierSpec.allowedResolutions.map((r) => (
                  <option key={r} value={r}>
                    {r}
                  </option>
                ))}
              </select>
            </div>

            <div>
              <label className="block text-[10px] uppercase tracking-wider text-white/45 mb-1">
                Duration
              </label>
              {tier === "ai_image" ? (
                <div className="rounded-lg border border-white/10 bg-[#0C0E10] px-2.5 py-2 text-xs text-white/50">
                  Static Graphic
                </div>
              ) : (
                <select
                  value={durationSeconds}
                  onChange={(e) => setDurationSeconds(Number(e.target.value))}
                  className="w-full rounded-lg border border-white/12 bg-[#0C0E10] px-2.5 py-2 text-xs text-white"
                >
                  {[4, 5, 10, 15, 30]
                    .filter((s) => s <= tierSpec.maxDurationSeconds)
                    .map((s) => (
                      <option key={s} value={s}>
                        {s}s
                      </option>
                    ))}
                </select>
              )}
            </div>

            <div>
              <label className="block text-[10px] uppercase tracking-wider text-white/45 mb-1">
                ElevenLabs Voice
              </label>
              <select
                value={voiceId}
                onChange={(e) => setVoiceId(e.target.value)}
                disabled={!tierSpec.supportsVoiceLock}
                className="w-full rounded-lg border border-white/12 bg-[#0C0E10] px-2.5 py-2 text-xs text-white disabled:opacity-45"
              >
                {ELEVENLABS_STOCK_VOICES.map((v) => (
                  <option key={v.id} value={v.id}>
                    {v.name.split("—")[0].trim()}
                  </option>
                ))}
              </select>
            </div>
          </div>
        </div>

        {/* Step 3: Direct by Voice or Text Prompt */}
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
          <div className="flex items-center justify-between">
            <h3 className="text-xs font-bold uppercase tracking-wider text-[#AEDB49]">
              3. Direct by Voice or Text
            </h3>
            <VoiceOrbButton
              size="sm"
              label="Hold / Tap to Speak"
              samplePhrase="Start on @frame1 rain street, slow push-in to @product1 sneaker with warm neon reflections and deep rain soundscape, 5 seconds vertical"
              onTranscript={(t) => setInstruction(t)}
            />
          </div>

          <textarea
            rows={3}
            value={instruction}
            onChange={(e) => setInstruction(e.target.value)}
            placeholder="Describe your shot naturally and reference @product1, @frame1, or @founder..."
            className="w-full rounded-xl border border-white/12 bg-[#0C0E10] p-3 text-sm text-white placeholder:text-white/35 focus:border-[#AEDB49] focus:outline-none"
          />

          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="flex flex-wrap gap-1.5">
              {CAMERA_CHIPS.map((chip) => (
                <button
                  key={chip}
                  type="button"
                  onClick={() => setCameraPreset(chip)}
                  className={cn(
                    "rounded-full border px-2.5 py-1 text-[11px] font-medium transition-colors cursor-pointer",
                    cameraPreset === chip
                      ? "border-[#AEDB49] bg-[#AEDB49]/15 text-[#C3EA64]"
                      : "border-white/10 bg-white/5 text-white/65 hover:text-white"
                  )}
                >
                  {chip}
                </button>
              ))}
            </div>

            <div className="flex items-center gap-1">
              {(Object.keys(PLATFORM_META) as SocialPlatform[]).map((p) => {
                const active = platforms.includes(p);
                return (
                  <button
                    key={p}
                    type="button"
                    onClick={() => togglePlatform(p)}
                    className={cn(
                      "rounded-md px-2 py-1 text-[10px] font-bold border transition-colors cursor-pointer",
                      active
                        ? "border-[#AEDB49] bg-[#AEDB49]/15 text-[#AEDB49]"
                        : "border-white/10 bg-white/5 text-white/45"
                    )}
                  >
                    {PLATFORM_META[p].short}
                  </button>
                );
              })}
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2.5 pt-1">
            <button
              type="button"
              disabled={planning || !instruction.trim()}
              onClick={() => void handleBuildShotPlan()}
              className="inline-flex items-center gap-1.5 rounded-xl border border-white/15 bg-white/5 px-4 py-2.5 text-xs font-semibold text-white hover:border-[#AEDB49]/60 cursor-pointer"
            >
              <Sparkles className="w-3.5 h-3.5 text-[#AEDB49]" />
              {planning ? "Directing Shot Plan..." : "Preview AI Shot Plan ($0)"}
            </button>

            <button
              type="button"
              disabled={generating || !instruction.trim()}
              onClick={() => void handleGenerate()}
              className="inline-flex items-center gap-2 rounded-xl bg-[#AEDB49] px-5 py-2.5 text-xs font-bold text-[#0C0E10] shadow-lg shadow-[#AEDB49]/20 hover:bg-[#C3EA64] disabled:opacity-45 cursor-pointer"
            >
              <Wand2 className="w-3.5 h-3.5" />
              {generating
                ? "Generating & Brand Polishing..."
                : `Generate & Polish (${estimatedCredits} cr)`}
            </button>
          </div>
        </div>
      </div>

      {/* Right 5 cols: Editable Shot Plan Card + Live Polished Take Preview */}
      <div className="xl:col-span-5 space-y-4">
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
          <div className="flex items-center justify-between">
            <h3 className="text-xs font-bold uppercase tracking-wider text-violet-300">
              AI Prompt Director · Shot Plan Card
            </h3>
            <span className="inline-flex items-center gap-1 rounded-full bg-white/5 px-2.5 py-0.5 text-[11px] font-mono text-[#AEDB49]">
              <Coins className="w-3 h-3" /> {estimatedCredits} cr
            </span>
          </div>

          {shotPlan ? (
            <div className="space-y-3">
              <div>
                <label className="text-[10px] uppercase tracking-wider text-white/45">
                  Cinematographic Seedance Prompt (Editable)
                </label>
                <textarea
                  rows={4}
                  value={editedPrompt}
                  onChange={(e) => setEditedPrompt(e.target.value)}
                  className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] p-2.5 text-xs text-white/90 focus:border-[#AEDB49] focus:outline-none"
                />
              </div>

              <div className="grid grid-cols-2 gap-2 text-xs">
                <div className="rounded-lg bg-[#0C0E10] p-2.5 border border-white/8">
                  <div className="text-[10px] text-white/45">Camera & Mood</div>
                  <div className="font-semibold text-white mt-0.5">
                    {shotPlan.cameraMove} · {shotPlan.lightingMood}
                  </div>
                </div>
                <div className="rounded-lg bg-[#0C0E10] p-2.5 border border-white/8">
                  <div className="text-[10px] text-white/45">Bound References</div>
                  <div className="font-mono text-[#AEDB49] mt-0.5 truncate">
                    {shotPlan.boundTags.join(" ") || "Auto brand kit"}
                  </div>
                </div>
              </div>

              <div className="rounded-lg bg-[#0C0E10] p-2.5 border border-white/8 text-xs space-y-1">
                <div className="text-[10px] text-white/45 flex items-center gap-1">
                  <Volume2 className="w-3 h-3 text-amber-300" /> ElevenLabs SFX & Voiceover
                </div>
                <div className="text-white/85">&ldquo;{shotPlan.voiceoverScript}&rdquo;</div>
                <div className="text-[11px] text-amber-200/80">SFX: {shotPlan.sfxPrompt}</div>
              </div>
            </div>
          ) : (
            <div className="rounded-xl border border-dashed border-white/10 bg-[#0C0E10]/70 p-6 text-center text-xs text-white/45">
              Click <strong className="text-white/80">Preview AI Shot Plan</strong> to inspect the
              cinematographic prompt, @reference bindings, SFX direction, and exact credit cost before spending credits.
            </div>
          )}
        </div>

        {/* Rendered Take Preview */}
        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
          <div className="flex items-center justify-between">
            <h3 className="text-xs font-bold uppercase tracking-wider text-emerald-300 flex items-center gap-1.5">
              <Film className="w-3.5 h-3.5" />
              Latest Studio Take (Polished Master)
            </h3>
            {latestTake && (
              <button
                type="button"
                onClick={onOpenQueue}
                className="inline-flex items-center gap-1 text-xs font-semibold text-[#AEDB49] hover:underline cursor-pointer"
              >
                Open in Queue <ArrowRight className="w-3 h-3" />
              </button>
            )}
          </div>

          {latestTake ? (
            <div className="space-y-2.5">
              <MediaPreviewPlayer item={latestTake} />
              <div className="text-xs font-semibold text-white">{latestTake.title}</div>
              <p className="text-[11px] text-white/60">{latestTake.hook}</p>
            </div>
          ) : (
            <div className="rounded-xl border border-dashed border-white/10 bg-[#0C0E10]/70 p-8 text-center text-xs text-white/40">
              Your generated Seedance 2.5 / 2.0 clip (composited with captions, @logo & -14 LUFS loudness) will play right here.
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
