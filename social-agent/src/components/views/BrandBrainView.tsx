"use client";

import React, { useRef, useState } from "react";
import {
  Brain,
  Globe,
  Plus,
  Save,
  Trash2,
  Upload,
  Volume2,
  Share2,
} from "lucide-react";
import type {
  BrandMemory,
  PublishMode,
  ReferenceRole,
  WorkspaceSnapshot,
} from "@/lib/types";
import { ELEVENLABS_STOCK_VOICES } from "@/lib/seedance";
import { cn, formatNumber, PLATFORM_META } from "@/lib/utils";

export function BrandBrainView({
  snapshot,
  onRefresh,
  onToast,
}: {
  snapshot: WorkspaceSnapshot;
  onRefresh: () => Promise<void>;
  onToast: (msg: string) => void;
}) {
  const [urlInput, setUrlInput] = useState(snapshot.brand.websiteUrl);
  const [scraping, setScraping] = useState(false);

  const [name, setName] = useState(snapshot.brand.name);
  const [tagline, setTagline] = useState(snapshot.brand.tagline);
  const [audience, setAudience] = useState(snapshot.brand.audience);
  const [tone, setTone] = useState(snapshot.brand.tone);
  const [accentColor, setAccentColor] = useState(snapshot.brand.accentColor);
  const [voiceId, setVoiceId] = useState(snapshot.brand.defaultVoiceId);
  const [defaultMode, setDefaultMode] = useState<PublishMode>(snapshot.brand.defaultMode);
  const [savingBrand, setSavingBrand] = useState(false);

  const [uploadRole, setUploadRole] = useState<ReferenceRole>("product");
  const [uploadTag, setUploadTag] = useState("");
  const [uploading, setUploading] = useState(false);
  const fileRef = useRef<HTMLInputElement | null>(null);

  const [newRule, setNewRule] = useState("");
  const [newRuleCat, setNewRuleCat] = useState<BrandMemory["category"]>("hook");

  const handleScrapeWebsite = async () => {
    if (!urlInput.trim()) return;
    setScraping(true);
    try {
      const resp = await fetch("/api/brand/scrape", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ websiteUrl: urlInput }),
      });
      const data = (await resp.json()) as {
        brand?: WorkspaceSnapshot["brand"];
        error?: string;
      };
      if (resp.ok && data.brand) {
        setName(data.brand.name);
        setTagline(data.brand.tagline);
        setAudience(data.brand.audience);
        setTone(data.brand.tone);
        setAccentColor(data.brand.accentColor);
        onToast(`Extracted Brand Brain from ${urlInput} ✓`);
        await onRefresh();
      } else {
        onToast(data.error || "Scrape failed");
      }
    } finally {
      setScraping(false);
    }
  };

  const handleSaveBrand = async () => {
    setSavingBrand(true);
    try {
      const voice = ELEVENLABS_STOCK_VOICES.find((v) => v.id === voiceId);
      await fetch("/api/brand", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          name,
          websiteUrl: urlInput,
          tagline,
          audience,
          tone,
          accentColor,
          defaultVoiceId: voiceId,
          defaultVoiceName: voice?.name || snapshot.brand.defaultVoiceName,
          defaultMode,
        }),
      });
      onToast("Brand Brain saved ✓");
      await onRefresh();
    } finally {
      setSavingBrand(false);
    }
  };

  const handleUploadAsset = async (file: File) => {
    setUploading(true);
    try {
      const form = new FormData();
      form.append("file", file);
      form.append("role", uploadRole);
      if (uploadTag.trim()) form.append("tag", uploadTag.trim());
      const resp = await fetch("/api/assets", { method: "POST", body: form });
      if (resp.ok) {
        setUploadTag("");
        onToast("Reference uploaded & indexed ✓");
        await onRefresh();
      }
    } finally {
      setUploading(false);
    }
  };

  const handleDeleteAsset = async (id: string) => {
    await fetch(`/api/assets/${encodeURIComponent(id)}`, { method: "DELETE" });
    onToast("Reference removed");
    await onRefresh();
  };

  const handleAddMemory = async () => {
    if (!newRule.trim()) return;
    await fetch("/api/brand", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ action: "add_memory", rule: newRule, category: newRuleCat }),
    });
    setNewRule("");
    onToast("Added rule to Brand Memory ✓");
    await onRefresh();
  };

  const handleDeleteMemory = async (memoryId: string) => {
    await fetch("/api/brand", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ action: "delete_memory", memoryId }),
    });
    await onRefresh();
  };

  const handleAccountUpdate = async (
    id: string,
    patch: { connected?: boolean; publishMode?: PublishMode }
  ) => {
    await fetch("/api/social-accounts", {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ id, ...patch }),
    });
    onToast("Channel rule updated ✓");
    await onRefresh();
  };

  return (
    <div className="space-y-5">
      {/* Instant Website URL Onboarding */}
      <div className="rounded-2xl border border-[#AEDB49]/25 bg-[#14161A] p-4">
        <div className="flex items-center gap-2 mb-2.5">
          <Globe className="w-4 h-4 text-[#AEDB49]" />
          <h2 className="text-sm font-bold text-white">Instant Website Brand Onboarding</h2>
        </div>
        <div className="flex flex-col sm:flex-row gap-2">
          <input
            value={urlInput}
            onChange={(e) => setUrlInput(e.target.value)}
            placeholder="https://yourbrand.com"
            className="flex-1 rounded-xl border border-white/12 bg-[#0C0E10] px-3.5 py-2 text-sm text-white focus:border-[#AEDB49] focus:outline-none"
          />
          <button
            type="button"
            disabled={scraping}
            onClick={() => void handleScrapeWebsite()}
            className="rounded-xl bg-[#AEDB49] px-4 py-2 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] disabled:opacity-45 cursor-pointer"
          >
            {scraping ? "Extracting Brand Brain..." : "Auto-Extract Brand Profile"}
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 xl:grid-cols-12 gap-5">
        {/* Left 7 cols: Brand Kit + Reference Asset Vault */}
        <div className="xl:col-span-7 space-y-5">
          <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
            <div className="flex items-center justify-between">
              <h3 className="text-xs font-bold uppercase tracking-wider text-[#AEDB49]">
                Brand Identity & ElevenLabs Voice Lock
              </h3>
              <button
                type="button"
                disabled={savingBrand}
                onClick={() => void handleSaveBrand()}
                className="inline-flex items-center gap-1.5 rounded-xl bg-white/10 px-3 py-1.5 text-xs font-semibold text-white hover:bg-[#AEDB49] hover:text-[#0C0E10] transition-colors cursor-pointer"
              >
                <Save className="w-3.5 h-3.5" />
                {savingBrand ? "Saving..." : "Save Brand Kit"}
              </button>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="text-[11px] text-white/50">Brand Name</label>
                <input
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
                />
              </div>
              <div>
                <label className="text-[11px] text-white/50">Accent Color (Captions & CTA)</label>
                <div className="mt-1 flex items-center gap-2">
                  <input
                    type="color"
                    value={accentColor}
                    onChange={(e) => setAccentColor(e.target.value)}
                    className="h-9 w-12 rounded-lg border border-white/12 bg-transparent cursor-pointer"
                  />
                  <input
                    value={accentColor}
                    onChange={(e) => setAccentColor(e.target.value)}
                    className="flex-1 rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs font-mono text-white"
                  />
                </div>
              </div>
            </div>

            <div>
              <label className="text-[11px] text-white/50">Tagline / Value Proposition</label>
              <input
                value={tagline}
                onChange={(e) => setTagline(e.target.value)}
                className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
              />
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="text-[11px] text-white/50">Target Audience</label>
                <textarea
                  rows={2}
                  value={audience}
                  onChange={(e) => setAudience(e.target.value)}
                  className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
                />
              </div>
              <div>
                <label className="text-[11px] text-white/50">Tone & Visual Direction</label>
                <textarea
                  rows={2}
                  value={tone}
                  onChange={(e) => setTone(e.target.value)}
                  className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
                />
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="text-[11px] text-white/50 flex items-center gap-1">
                  <Volume2 className="w-3 h-3 text-amber-300" /> Default ElevenLabs Voice
                </label>
                <select
                  value={voiceId}
                  onChange={(e) => setVoiceId(e.target.value)}
                  className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
                >
                  {ELEVENLABS_STOCK_VOICES.map((v) => (
                    <option key={v.id} value={v.id}>
                      {v.name}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="text-[11px] text-white/50">Default Trust Ladder Mode</label>
                <select
                  value={defaultMode}
                  onChange={(e) => setDefaultMode(e.target.value as PublishMode)}
                  className="mt-1 w-full rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
                >
                  <option value="approval">Approval Mode (1-Tap Queue First)</option>
                  <option value="hybrid">Hybrid (Auto-post if not rejected in 12h)</option>
                  <option value="autopilot">Autopilot (Autonomous Publish)</option>
                </select>
              </div>
            </div>
          </div>

          {/* Reference Vault */}
          <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <h3 className="text-xs font-bold uppercase tracking-wider text-[#AEDB49]">
                Reference Asset Vault ({snapshot.assets.length})
              </h3>
              <div className="flex flex-wrap items-center gap-2">
                <select
                  value={uploadRole}
                  onChange={(e) => setUploadRole(e.target.value as ReferenceRole)}
                  className="rounded-lg border border-white/12 bg-[#0C0E10] px-2.5 py-1.5 text-xs text-white"
                >
                  <option value="product">Product Photo</option>
                  <option value="start_frame">Start Frame</option>
                  <option value="end_frame">End Frame</option>
                  <option value="founder">Founder / Character</option>
                  <option value="logo">Brand Logo</option>
                  <option value="style">Style Guide</option>
                </select>
                <input
                  value={uploadTag}
                  onChange={(e) => setUploadTag(e.target.value)}
                  placeholder="@tag (optional)"
                  className="w-28 rounded-lg border border-white/12 bg-[#0C0E10] px-2.5 py-1.5 text-xs font-mono text-white"
                />
                <input
                  ref={fileRef}
                  type="file"
                  accept="image/*,video/*"
                  className="hidden"
                  onChange={(e) => {
                    const f = e.target.files?.[0];
                    if (f) void handleUploadAsset(f);
                  }}
                />
                <button
                  type="button"
                  disabled={uploading}
                  onClick={() => fileRef.current?.click()}
                  className="inline-flex items-center gap-1.5 rounded-xl bg-[#AEDB49] px-3 py-1.5 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] cursor-pointer"
                >
                  <Upload className="w-3.5 h-3.5" />
                  {uploading ? "Uploading..." : "Upload Asset"}
                </button>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              {snapshot.assets.map((asset) => (
                <div
                  key={asset.id}
                  className="flex gap-3 rounded-xl border border-white/10 bg-[#0C0E10] p-2.5"
                >
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={asset.publicUrl}
                    alt={asset.name}
                    className="h-16 w-16 rounded-lg object-cover border border-white/10 shrink-0"
                  />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center justify-between gap-2">
                      <span className="font-mono text-xs font-bold text-[#AEDB49]">{asset.tag}</span>
                      <button
                        type="button"
                        onClick={() => void handleDeleteAsset(asset.id)}
                        className="text-white/35 hover:text-rose-400 cursor-pointer"
                      >
                        <Trash2 className="w-3.5 h-3.5" />
                      </button>
                    </div>
                    <div className="text-xs font-semibold text-white truncate">{asset.name}</div>
                    <p className="text-[11px] text-white/50 line-clamp-2 mt-0.5">
                      {asset.visionSummary}
                    </p>
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>

        {/* Right 5 cols: Compounding Brand Memory + Connected Channels */}
        <div className="xl:col-span-5 space-y-5">
          {/* Compounding Brand Memory */}
          <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
            <div className="flex items-center gap-2">
              <Brain className="w-4 h-4 text-violet-300" />
              <div>
                <h3 className="text-xs font-bold uppercase tracking-wider text-violet-300">
                  Compounding Brand Style Memory ({snapshot.memories.length})
                </h3>
                <p className="text-[11px] text-white/45">
                  Auto-updated from your voice revisions, skips, and 48h analytics retros.
                </p>
              </div>
            </div>

            <div className="flex gap-2">
              <select
                value={newRuleCat}
                onChange={(e) => setNewRuleCat(e.target.value as BrandMemory["category"])}
                className="rounded-xl border border-white/12 bg-[#0C0E10] px-2.5 py-2 text-xs text-white"
              >
                <option value="hook">Hook</option>
                <option value="captions">Captions</option>
                <option value="visual">Visual</option>
                <option value="audio">Audio</option>
                <option value="platform">Platform</option>
              </select>
              <input
                value={newRule}
                onChange={(e) => setNewRule(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === "Enter") void handleAddMemory();
                }}
                placeholder="Add brand rule (e.g., never use corporate music)..."
                className="flex-1 rounded-xl border border-white/12 bg-[#0C0E10] px-3 py-2 text-xs text-white"
              />
              <button
                type="button"
                onClick={() => void handleAddMemory()}
                className="rounded-xl bg-violet-500 px-3 py-2 text-xs font-bold text-white hover:bg-violet-400 cursor-pointer"
              >
                <Plus className="w-4 h-4" />
              </button>
            </div>

            <div className="space-y-2 max-h-72 overflow-y-auto pr-1">
              {snapshot.memories.map((m) => (
                <div
                  key={m.id}
                  className="flex items-start justify-between gap-2 rounded-xl border border-white/8 bg-[#0C0E10] p-2.5 text-xs"
                >
                  <div>
                    <div className="flex items-center gap-1.5 mb-1">
                      <span className="rounded bg-violet-500/20 px-1.5 py-0.5 text-[10px] font-semibold uppercase text-violet-200">
                        {m.category}
                      </span>
                      <span className="text-[10px] text-white/35">{m.source.replace("_", " ")}</span>
                    </div>
                    <p className="text-white/85 leading-snug">{m.rule}</p>
                  </div>
                  <button
                    type="button"
                    onClick={() => void handleDeleteMemory(m.id)}
                    className="text-white/30 hover:text-rose-400 cursor-pointer"
                  >
                    <Trash2 className="w-3.5 h-3.5" />
                  </button>
                </div>
              ))}
            </div>
          </div>

          {/* Connected Social Accounts & Per-Channel Trust Ladder */}
          <div className="rounded-2xl border border-white/10 bg-[#14161A] p-4 space-y-3">
            <div className="flex items-center gap-2">
              <Share2 className="w-4 h-4 text-[#AEDB49]" />
              <h3 className="text-xs font-bold uppercase tracking-wider text-[#AEDB49]">
                Connected Social Channels ({snapshot.socialAccounts.filter((a) => a.connected).length}/5)
              </h3>
            </div>

            <div className="space-y-2">
              {snapshot.socialAccounts.map((acct) => {
                const meta = PLATFORM_META[acct.platform];
                return (
                  <div
                    key={acct.id}
                    className="flex items-center justify-between gap-2 rounded-xl border border-white/10 bg-[#0C0E10] px-3 py-2.5"
                  >
                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <span className="text-xs font-bold" style={{ color: meta.color }}>
                          {meta.label}
                        </span>
                        <span className="text-[11px] text-white/50 truncate">{acct.handle}</span>
                      </div>
                      <div className="text-[10px] text-white/35">
                        {formatNumber(acct.followers)} followers · Provider: {acct.provider}
                      </div>
                    </div>

                    <div className="flex items-center gap-2 shrink-0">
                      <select
                        value={acct.publishMode}
                        onChange={(e) =>
                          void handleAccountUpdate(acct.id, {
                            publishMode: e.target.value as PublishMode,
                          })
                        }
                        className="rounded-lg border border-white/12 bg-[#14161A] px-2 py-1 text-[11px] text-white"
                      >
                        <option value="approval">Approval</option>
                        <option value="hybrid">Hybrid 12h</option>
                        <option value="autopilot">Autopilot</option>
                      </select>

                      <button
                        type="button"
                        onClick={() =>
                          void handleAccountUpdate(acct.id, { connected: !acct.connected })
                        }
                        className={cn(
                          "rounded-lg px-2.5 py-1 text-[11px] font-bold cursor-pointer",
                          acct.connected
                            ? "bg-emerald-500/20 text-emerald-300 border border-emerald-400/30"
                            : "bg-white/5 text-white/45 border border-white/10"
                        )}
                      >
                        {acct.connected ? "Connected" : "Connect"}
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
