"use client";

import React, { useEffect, useState } from "react";
import { useParams } from "next/navigation";
import { Check, MessageSquareWarning, Sparkles } from "lucide-react";
import type { ContentItem } from "@/lib/types";
import { formatRelativeDate } from "@/lib/utils";
import {
  MediaPreviewPlayer,
  PlatformBadge,
  SeedanceTierPill,
  StateBadge,
} from "@/components/ui/shared";

interface ClientApprovalPayload {
  item: ContentItem;
  brand: {
    name: string;
    tagline: string;
    accentColor: string;
    websiteUrl: string;
  };
}

export default function ClientApprovalPage() {
  const params = useParams<{ token: string }>();
  const token = params?.token || "";
  const [data, setData] = useState<ClientApprovalPayload | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [feedback, setFeedback] = useState("");
  const [submitting, setSubmitting] = useState(false);
  const [statusMessage, setStatusMessage] = useState<string | null>(null);

  useEffect(() => {
    if (!token) return;
    void (async () => {
      const resp = await fetch(`/api/approve/${encodeURIComponent(token)}`);
      if (!resp.ok) {
        setError("This client approval link is invalid or has expired.");
        return;
      }
      const json = (await resp.json()) as ClientApprovalPayload;
      setData(json);
    })();
  }, [token]);

  const submitDecision = async (decision: "approve" | "request_changes") => {
    setSubmitting(true);
    try {
      const resp = await fetch(`/api/approve/${encodeURIComponent(token)}`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ decision, feedback }),
      });
      const json = (await resp.json()) as { item?: ContentItem; message?: string; error?: string };
      if (resp.ok && json.item) {
        setData((prev) => (prev ? { ...prev, item: json.item! } : prev));
        setStatusMessage(json.message || "Submitted ✓");
      } else {
        setStatusMessage(json.error || "Could not submit decision");
      }
    } finally {
      setSubmitting(false);
    }
  };

  if (error) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#0C0E10] p-6 text-center">
        <div className="max-w-md rounded-2xl border border-white/10 bg-[#14161A] p-8">
          <h1 className="text-lg font-bold text-white">Link Unavailable</h1>
          <p className="text-xs text-white/60 mt-2">{error}</p>
        </div>
      </div>
    );
  }

  if (!data) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[#0C0E10] text-xs text-white/50">
        Loading client preview...
      </div>
    );
  }

  return (
    <div className="min-h-screen bg-[#0C0E10] py-8 px-4 flex justify-center">
      <div className="w-full max-w-xl space-y-5">
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <div
              className="flex h-9 w-9 items-center justify-center rounded-xl font-black text-[#0C0E10]"
              style={{ backgroundColor: data.brand.accentColor || "#AEDB49" }}
            >
              {data.brand.name.slice(0, 1).toUpperCase()}
            </div>
            <div>
              <div className="text-sm font-bold text-white">{data.brand.name}</div>
              <div className="text-[11px] text-white/50">No-Login Client Post Approval</div>
            </div>
          </div>
          <span className="inline-flex items-center gap-1 rounded-full border border-white/10 bg-[#14161A] px-3 py-1 text-[11px] text-white/65">
            <Sparkles className="w-3 h-3 text-[#AEDB49]" /> Callcut Social Agent
          </span>
        </div>

        <div className="rounded-2xl border border-white/10 bg-[#14161A] p-5 space-y-4 shadow-2xl">
          <div className="flex items-start justify-between gap-2">
            <div>
              <div className="flex flex-wrap items-center gap-1.5 mb-1.5">
                {data.item.platforms.map((p) => (
                  <PlatformBadge key={p} platform={p} />
                ))}
                <SeedanceTierPill tier={data.item.seedanceModelTier} />
              </div>
              <h1 className="text-base font-bold text-white">{data.item.title}</h1>
              <p className="text-xs text-white/50 mt-0.5">
                Target Publish Slot: {formatRelativeDate(data.item.scheduledAt)}
              </p>
            </div>
            <StateBadge state={data.item.state} />
          </div>

          <MediaPreviewPlayer item={data.item} />

          <div className="rounded-xl border border-white/8 bg-[#0C0E10] p-3.5 space-y-2">
            <div className="text-xs font-bold text-[#AEDB49]">{data.item.hook}</div>
            <p className="text-xs text-white/85 whitespace-pre-line leading-relaxed">
              {data.item.caption}
            </p>
            <div className="flex flex-wrap gap-1.5 pt-1">
              {data.item.hashtags.map((h) => (
                <span key={h} className="text-[11px] text-sky-300">
                  {h}
                </span>
              ))}
            </div>
          </div>

          {statusMessage && (
            <div className="rounded-xl border border-[#AEDB49]/40 bg-[#AEDB49]/15 px-3.5 py-2.5 text-xs font-semibold text-[#C3EA64]">
              {statusMessage}
            </div>
          )}

          <div className="space-y-2.5 pt-1">
            <textarea
              rows={2}
              value={feedback}
              onChange={(e) => setFeedback(e.target.value)}
              placeholder="Optional approval note or edit request (e.g., make captions slightly larger)..."
              className="w-full rounded-xl border border-white/12 bg-[#0C0E10] p-3 text-xs text-white focus:border-[#AEDB49] focus:outline-none"
            />
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
              <button
                type="button"
                disabled={submitting}
                onClick={() => void submitDecision("approve")}
                className="inline-flex items-center justify-center gap-2 rounded-xl bg-[#AEDB49] px-4 py-3 text-xs font-extrabold text-[#0C0E10] hover:bg-[#C3EA64] cursor-pointer"
              >
                <Check className="w-4 h-4" />
                Approve & Schedule Post
              </button>
              <button
                type="button"
                disabled={submitting}
                onClick={() => void submitDecision("request_changes")}
                className="inline-flex items-center justify-center gap-2 rounded-xl border border-white/15 bg-white/5 px-4 py-3 text-xs font-bold text-white hover:border-amber-400/50 cursor-pointer"
              >
                <MessageSquareWarning className="w-4 h-4 text-amber-300" />
                Request Changes
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
