import type {
  AspectRatio,
  BrandAsset,
  BrandProfile,
  SeedanceModelTier,
  VideoResolution,
} from "@/lib/types";
import { SEEDANCE_TIERS } from "@/lib/seedance";
import type { SecretProviderConfig } from "@/server/db/sqlite-store";
import { saveMediaBuffer } from "@/server/storage/media-storage";
import {
  synthesizeBrandedImage,
  synthesizeLocalVideo,
} from "@/server/polish/compositor";

export interface ElevenLabsVideoGenInput {
  cfg: SecretProviderConfig;
  brand: BrandProfile;
  tier: SeedanceModelTier;
  prompt: string;
  title: string;
  hookText: string;
  ctaText: string;
  aspectRatio: AspectRatio;
  resolution: VideoResolution;
  durationSeconds: number;
  voiceId?: string | null;
  referenceAssets: BrandAsset[];
  lightingMood?: string;
}

export interface ElevenLabsMediaResult {
  provider: "elevenlabs_direct" | "callcut_proxy" | "local_ffmpeg";
  externalJobId: string;
  mediaUrl: string;
  thumbnailUrl: string;
  note: string;
}

/**
 * Unified ElevenLabs Media Adapter:
 * - Supports Direct BYOK ElevenLabs (`/v1/flows/video`, `/v1/sound-generation`, `/v1/speech-to-text`, `/v1/text-to-speech`)
 * - Supports Callcut Cloudflare Worker Proxy (`Backend/elevenlabs-proxy` `/v1/video/generate`)
 * - Automatically falls back to local real FFmpeg video synthesis in `local_preview` mode!
 */
export async function generateMediaWithElevenLabs(
  input: ElevenLabsVideoGenInput
): Promise<ElevenLabsMediaResult> {
  const tierSpec = SEEDANCE_TIERS[input.tier];

  // Static image / carousel path
  if (input.tier === "ai_image") {
    const img = await synthesizeBrandedImage({
      brand: input.brand,
      title: input.title,
      hookText: input.hookText,
      platformTag: "BRAND GRAPHIC",
    });
    return {
      provider: "local_ffmpeg",
      externalJobId: `img_${Date.now()}`,
      mediaUrl: img.publicUrl,
      thumbnailUrl: img.publicUrl,
      note: "Rendered deterministic brand visual",
    };
  }

  // 1. Direct ElevenLabs BYOK mode
  if (input.cfg.elevenLabsMode === "elevenlabs_byok" && input.cfg.elevenLabsApiKey) {
    const base = input.cfg.elevenLabsBaseUrl.replace(/\/$/, "");
    const startRef = input.referenceAssets.find((a) => a.role === "start_frame");
    const endRef = tierSpec.supportsEndFrame
      ? input.referenceAssets.find((a) => a.role === "end_frame")
      : undefined;

    const payload: Record<string, unknown> = {
      model_id: tierSpec.elevenLabsModelId,
      prompt: input.prompt,
      aspect_ratio: input.aspectRatio,
      duration_seconds: Math.min(tierSpec.maxDurationSeconds, Math.max(4, input.durationSeconds)),
      resolution: tierSpec.allowedResolutions.includes(input.resolution)
        ? input.resolution
        : tierSpec.defaultResolution,
      generate_audio: true,
    };
    if (startRef?.publicUrl.startsWith("http")) payload.start_frame = startRef.publicUrl;
    if (endRef?.publicUrl.startsWith("http")) payload.end_frame = endRef.publicUrl;
    if (input.voiceId && tierSpec.supportsVoiceLock) payload.voice_id = input.voiceId;

    const submitResp = await fetch(`${base}/v1/flows/video`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "xi-api-key": input.cfg.elevenLabsApiKey,
      },
      body: JSON.stringify(payload),
    });

    if (!submitResp.ok) {
      const errText = await submitResp.text();
      throw new Error(`ElevenLabs Seedance error (${submitResp.status}): ${errText.slice(0, 180)}`);
    }

    const submitJson = (await submitResp.json()) as { id: string; content_url?: string; video_url?: string };
    let contentUrl = submitJson.content_url || submitJson.video_url || null;

    // Poll up to 90s for async completion
    if (!contentUrl && submitJson.id) {
      for (let attempt = 0; attempt < 30; attempt++) {
        await new Promise((r) => setTimeout(r, 3000));
        const pollResp = await fetch(`${base}/v1/flows/video/${encodeURIComponent(submitJson.id)}`, {
          headers: { "xi-api-key": input.cfg.elevenLabsApiKey },
        });
        if (!pollResp.ok) continue;
        const pollData = (await pollResp.json()) as {
          status?: string;
          content_url?: string;
          video_url?: string;
          error?: string;
        };
        const st = (pollData.status || "").toLowerCase();
        if (st === "completed" || st === "succeeded") {
          contentUrl = pollData.content_url || pollData.video_url || null;
          break;
        }
        if (st === "failed" || st === "error" || st === "cancelled") {
          throw new Error(pollData.error || "ElevenLabs video generation failed");
        }
      }
    }

    if (!contentUrl) {
      throw new Error("ElevenLabs Seedance job timed out waiting for MP4 output");
    }

    // Download to local media cache so FFmpeg Deterministic Polish can composite captions/logo!
    const videoResp = await fetch(contentUrl);
    if (videoResp.ok) {
      const buf = Buffer.from(await videoResp.arrayBuffer());
      const saved = await saveMediaBuffer({
        folder: "raw",
        extension: "mp4",
        buffer: buf,
        contentType: "video/mp4",
      });
      return {
        provider: "elevenlabs_direct",
        externalJobId: submitJson.id,
        mediaUrl: saved.publicUrl,
        thumbnailUrl: input.referenceAssets[0]?.publicUrl || "/api/media/assets/product1-sneaker.svg",
        note: `Generated live via ElevenLabs (${tierSpec.label})`,
      };
    }

    return {
      provider: "elevenlabs_direct",
      externalJobId: submitJson.id,
      mediaUrl: contentUrl,
      thumbnailUrl: input.referenceAssets[0]?.publicUrl || "/api/media/assets/product1-sneaker.svg",
      note: `Generated live via ElevenLabs (${tierSpec.label})`,
    };
  }

  // 2. Callcut Cloudflare Worker Proxy mode (`Backend/elevenlabs-proxy`)
  if (input.cfg.elevenLabsMode === "callcut_proxy" && input.cfg.callcutProxyUrl) {
    const proxyBase = input.cfg.callcutProxyUrl.replace(/\/$/, "");
    const proxyTier =
      input.tier === "seedance_2_0_free"
        ? "seedance2_0Free"
        : input.tier === "seedance_2_5_pro"
        ? "seedance2_5Pro"
        : "seedance2_5Free";

    const submitResp = await fetch(`${proxyBase}/v1/video/generate`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        tier: proxyTier,
        prompt: input.prompt,
        aspect_ratio: input.aspectRatio,
        duration_seconds: input.durationSeconds,
        resolution: input.resolution,
        generate_audio: true,
        voice_id: input.voiceId || undefined,
      }),
    });

    if (!submitResp.ok) {
      const errText = await submitResp.text();
      throw new Error(`Callcut Proxy rejected job (${submitResp.status}): ${errText.slice(0, 180)}`);
    }

    const submitJson = (await submitResp.json()) as { jobId: string };
    for (let attempt = 0; attempt < 30; attempt++) {
      await new Promise((r) => setTimeout(r, 3000));
      const pollResp = await fetch(`${proxyBase}/v1/video/jobs/${encodeURIComponent(submitJson.jobId)}`);
      if (!pollResp.ok) continue;
      const pollData = (await pollResp.json()) as { status?: string; contentUrl?: string; error?: string };
      if (pollData.status === "completed" && pollData.contentUrl) {
        return {
          provider: "callcut_proxy",
          externalJobId: submitJson.jobId,
          mediaUrl: pollData.contentUrl,
          thumbnailUrl: input.referenceAssets[0]?.publicUrl || "/api/media/assets/product1-sneaker.svg",
          note: `Generated via Callcut ElevenLabs Proxy (${tierSpec.label})`,
        };
      }
      if (pollData.status === "failed") {
        throw new Error(pollData.error || "Proxy job failed");
      }
    }
    throw new Error("Callcut Proxy job timed out");
  }

  // 3. Local-first real FFmpeg MP4 synthesis fallback (zero ElevenLabs spend!)
  const localVideo = await synthesizeLocalVideo({
    brand: input.brand,
    referenceAssets: input.referenceAssets,
    title: input.title,
    prompt: input.prompt,
    hookText: input.hookText,
    ctaText: input.ctaText,
    modelLabel: tierSpec.shortLabel,
    aspectRatio: input.aspectRatio,
    resolution: input.resolution,
    durationSeconds: input.durationSeconds,
    lightingMood: input.lightingMood,
  });

  if (localVideo) {
    return {
      provider: "local_ffmpeg",
      externalJobId: `local_${Date.now()}`,
      mediaUrl: localVideo.publicUrl,
      thumbnailUrl: localVideo.thumbnailUrl,
      note: `Synthesized real playable local MP4 (${tierSpec.label} preview)`,
    };
  }

  // Ultimate fallback if ffmpeg binary unavailable on host
  const fallbackImg = await synthesizeBrandedImage({
    brand: input.brand,
    title: input.title,
    hookText: input.hookText,
    platformTag: tierSpec.shortLabel,
  });
  return {
    provider: "local_ffmpeg",
    externalJobId: `local_svg_${Date.now()}`,
    mediaUrl: fallbackImg.publicUrl,
    thumbnailUrl: fallbackImg.publicUrl,
    note: "Generated local storyboard preview",
  };
}

/**
 * ElevenLabs Scribe STT adapter (for uploaded voice clips in Studio).
 */
export async function transcribeWithElevenLabsScribe(
  cfg: SecretProviderConfig,
  audioBlob: Blob,
  filename = "voice-brief.webm"
): Promise<{ text: string; provider: "elevenlabs_scribe" | "browser_fallback" }> {
  if (!cfg.elevenLabsApiKey) {
    return {
      text: "",
      provider: "browser_fallback",
    };
  }

  const form = new FormData();
  form.append("file", audioBlob, filename);
  form.append("model_id", "scribe_v1");

  const base = cfg.elevenLabsBaseUrl.replace(/\/$/, "");
  const resp = await fetch(`${base}/v1/speech-to-text`, {
    method: "POST",
    headers: { "xi-api-key": cfg.elevenLabsApiKey },
    body: form,
  });

  if (!resp.ok) {
    throw new Error(`ElevenLabs Scribe failed (${resp.status})`);
  }

  const data = (await resp.json()) as { text?: string };
  return {
    text: data.text?.trim() || "",
    provider: "elevenlabs_scribe",
  };
}
