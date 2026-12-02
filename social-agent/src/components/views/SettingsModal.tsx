"use client";

import React, { useState } from "react";
import { X, KeyRound, CheckCircle2, Database, Cloud } from "lucide-react";
import type { ProviderSettings } from "@/lib/types";

export function SettingsModal({
  settings,
  onClose,
  onSaved,
}: {
  settings: ProviderSettings;
  onClose: () => void;
  onSaved: () => Promise<void>;
}) {
  const [elevenLabsMode, setElevenLabsMode] = useState(settings.elevenLabsMode);
  const [elevenLabsApiKey, setElevenLabsApiKey] = useState("");
  const [elevenLabsBaseUrl, setElevenLabsBaseUrl] = useState(settings.elevenLabsBaseUrl);
  const [callcutProxyUrl, setCallcutProxyUrl] = useState(settings.callcutProxyUrl);

  const [llmProvider, setLlmProvider] = useState(settings.llmProvider);
  const [llmApiKey, setLlmApiKey] = useState("");
  const [llmModel, setLlmModel] = useState(settings.llmModel);

  const [socialProvider, setSocialProvider] = useState(settings.socialProvider);
  const [socialApiKey, setSocialApiKey] = useState("");

  const [saving, setSaving] = useState(false);

  const handleSave = async () => {
    setSaving(true);
    try {
      const payload: Record<string, unknown> = {
        elevenLabsMode,
        elevenLabsBaseUrl,
        callcutProxyUrl,
        llmProvider,
        llmModel,
        socialProvider,
      };
      if (elevenLabsApiKey.trim()) payload.elevenLabsApiKey = elevenLabsApiKey.trim();
      if (llmApiKey.trim()) payload.llmApiKey = llmApiKey.trim();
      if (socialApiKey.trim()) payload.socialApiKey = socialApiKey.trim();

      await fetch("/api/settings", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      await onSaved();
      onClose();
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm">
      <div className="w-full max-w-2xl rounded-2xl border border-white/15 bg-[#14161A] shadow-2xl overflow-hidden">
        <div className="flex items-center justify-between border-b border-white/10 px-5 py-4">
          <div className="flex items-center gap-2">
            <KeyRound className="w-4 h-4 text-[#AEDB49]" />
            <h2 className="text-sm font-bold text-white">
              ElevenLabs Backbone, LLM Director & Social Provider Settings
            </h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-lg p-1 text-white/50 hover:bg-white/10 hover:text-white cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        <div className="max-h-[76vh] overflow-y-auto p-5 space-y-5 text-xs">
          {/* ElevenLabs Unified Engine */}
          <section className="space-y-3 rounded-xl border border-white/10 bg-[#0C0E10] p-4">
            <div className="flex items-center justify-between">
              <h3 className="font-bold text-[#AEDB49]">
                1. ElevenLabs Unified Engine (Seedance 2.5 / 2.0, Scribe, Voice, SFX)
              </h3>
              {settings.elevenLabsApiKeySet && (
                <span className="inline-flex items-center gap-1 text-[11px] text-emerald-300">
                  <CheckCircle2 className="w-3 h-3" /> Key Configured
                </span>
              )}
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
              {(
                [
                  ["local_preview", "Local Preview (FFmpeg)", "Zero credit spend · Real playable MP4s"],
                  ["elevenlabs_byok", "ElevenLabs BYOK", "Direct xi-api-key · 0 app credits"],
                  ["callcut_proxy", "Callcut Worker Proxy", "Routes via Backend/elevenlabs-proxy"],
                ] as const
              ).map(([mode, title, desc]) => (
                <button
                  key={mode}
                  type="button"
                  onClick={() => setElevenLabsMode(mode)}
                  className={`rounded-xl border p-2.5 text-left cursor-pointer ${
                    elevenLabsMode === mode
                      ? "border-[#AEDB49] bg-[#AEDB49]/12 text-white"
                      : "border-white/10 bg-[#14161A] text-white/70"
                  }`}
                >
                  <div className="font-bold">{title}</div>
                  <div className="text-[10px] text-white/50 mt-0.5">{desc}</div>
                </button>
              ))}
            </div>

            {elevenLabsMode === "elevenlabs_byok" && (
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                <div>
                  <label className="text-white/50">ElevenLabs API Key (xi-api-key)</label>
                  <input
                    type="password"
                    value={elevenLabsApiKey}
                    onChange={(e) => setElevenLabsApiKey(e.target.value)}
                    placeholder={settings.elevenLabsApiKeySet ? "•••••••• (leave blank to keep)" : "sk_..."}
                    className="mt-1 w-full rounded-lg border border-white/12 bg-[#14161A] px-3 py-2 text-white"
                  />
                </div>
                <div>
                  <label className="text-white/50">Base URL</label>
                  <input
                    value={elevenLabsBaseUrl}
                    onChange={(e) => setElevenLabsBaseUrl(e.target.value)}
                    className="mt-1 w-full rounded-lg border border-white/12 bg-[#14161A] px-3 py-2 text-white"
                  />
                </div>
              </div>
            )}

            {elevenLabsMode === "callcut_proxy" && (
              <div>
                <label className="text-white/50">Callcut Cloudflare Worker Proxy URL</label>
                <input
                  value={callcutProxyUrl}
                  onChange={(e) => setCallcutProxyUrl(e.target.value)}
                  placeholder="https://callcut-elevenlabs-proxy.your-subdomain.workers.dev"
                  className="mt-1 w-full rounded-lg border border-white/12 bg-[#14161A] px-3 py-2 text-white"
                />
              </div>
            )}
          </section>

          {/* Provider-Agnostic LLM Director */}
          <section className="space-y-3 rounded-xl border border-white/10 bg-[#0C0E10] p-4">
            <h3 className="font-bold text-cyan-300">2. Provider-Agnostic AI Director & Strategist</h3>
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
              <div>
                <label className="text-white/50">LLM Provider</label>
                <select
                  value={llmProvider}
                  onChange={(e) => setLlmProvider(e.target.value as ProviderSettings["llmProvider"])}
                  className="mt-1 w-full rounded-lg border border-white/12 bg-[#14161A] px-3 py-2 text-white"
                >
                  <option value="local">Local Deterministic Director ($0)</option>
                  <option value="gemini">Google Gemini</option>
                  <option value="anthropic">Anthropic Claude</option>
                  <option value="openai">OpenAI</option>
                </select>
              </div>
              <div>
                <label className="text-white/50">Model</label>
                <input
                  value={llmModel}
                  onChange={(e) => setLlmModel(e.target.value)}
                  placeholder="gemini-2.5-flash"
                  className="mt-1 w-full rounded-lg border border-white/12 bg-[#14161A] px-3 py-2 text-white"
                />
              </div>
              <div>
                <label className="text-white/50">API Key</label>
                <input
                  type="password"
                  value={llmApiKey}
                  onChange={(e) => setLlmApiKey(e.target.value)}
                  placeholder={settings.llmApiKeySet ? "•••••••• (saved)" : "Optional key"}
                  className="mt-1 w-full rounded-lg border border-white/12 bg-[#14161A] px-3 py-2 text-white"
                />
              </div>
            </div>
          </section>

          {/* Unified Social Publishing Layer */}
          <section className="space-y-3 rounded-xl border border-white/10 bg-[#0C0E10] p-4">
            <h3 className="font-bold text-pink-300">3. Unified Social Publishing Provider</h3>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
              <div>
                <label className="text-white/50">Provider</label>
                <select
                  value={socialProvider}
                  onChange={(e) =>
                    setSocialProvider(e.target.value as ProviderSettings["socialProvider"])
                  }
                  className="mt-1 w-full rounded-lg border border-white/12 bg-[#14161A] px-3 py-2 text-white"
                >
                  <option value="mock">Local Sandbox Publisher (Instant Test)</option>
                  <option value="late">Late API (IG, TikTok, YT, LI, X)</option>
                  <option value="ayrshare">Ayrshare Unified Social API</option>
                  <option value="postiz">Postiz Open-Source Social API</option>
                </select>
              </div>
              <div>
                <label className="text-white/50">Publisher API Key</label>
                <input
                  type="password"
                  value={socialApiKey}
                  onChange={(e) => setSocialApiKey(e.target.value)}
                  placeholder={settings.socialApiKeySet ? "•••••••• (saved)" : "Optional API key"}
                  className="mt-1 w-full rounded-lg border border-white/12 bg-[#14161A] px-3 py-2 text-white"
                />
              </div>
            </div>
          </section>

          {/* Infrastructure Status */}
          <div className="flex flex-wrap gap-3 text-[11px] text-white/60">
            <span className="inline-flex items-center gap-1.5 rounded-lg bg-white/5 px-3 py-1.5">
              <Database className="w-3.5 h-3.5 text-[#AEDB49]" />
              DB: {settings.postgresConfigured ? "PostgreSQL (Drizzle)" : "Local SQLite (Zero-Setup WAL)"}
            </span>
            <span className="inline-flex items-center gap-1.5 rounded-lg bg-white/5 px-3 py-1.5">
              <Cloud className="w-3.5 h-3.5 text-sky-300" />
              Storage: {settings.r2Configured ? "Cloudflare R2" : "Local Disk (.data/media)"}
            </span>
          </div>
        </div>

        <div className="flex items-center justify-end gap-2 border-t border-white/10 px-5 py-3.5">
          <button
            type="button"
            onClick={onClose}
            className="rounded-xl border border-white/12 px-4 py-2 text-xs font-semibold text-white/75 hover:text-white cursor-pointer"
          >
            Cancel
          </button>
          <button
            type="button"
            disabled={saving}
            onClick={() => void handleSave()}
            className="rounded-xl bg-[#AEDB49] px-5 py-2 text-xs font-bold text-[#0C0E10] hover:bg-[#C3EA64] cursor-pointer"
          >
            {saving ? "Saving..." : "Save Configuration"}
          </button>
        </div>
      </div>
    </div>
  );
}
