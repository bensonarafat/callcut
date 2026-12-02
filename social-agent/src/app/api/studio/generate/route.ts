import { NextResponse } from "next/server";
import type {
  AspectRatio,
  PublishMode,
  SeedanceModelTier,
  ShotPlan,
  SocialPlatform,
  VideoResolution,
} from "@/lib/types";
import { estimateGenerationCredits, SEEDANCE_TIERS } from "@/lib/seedance";
import {
  completeGenerationJob,
  createContentItem,
  DEFAULT_WORKSPACE_ID,
  failAndRefundGenerationJob,
  getBrandProfile,
  getSecretProviderConfig,
  getWorkspace,
  listBrandAssets,
  listBrandMemories,
  reserveCreditsAndCreateJob,
  updateContentItem,
} from "@/server/db/sqlite-store";
import { enhanceShotPlan } from "@/server/providers/llm/director";
import { generateMediaWithElevenLabs } from "@/server/providers/elevenlabs/client";
import { runDeterministicBrandPolish } from "@/server/polish/compositor";

export async function POST(req: Request) {
  const body = (await req.json()) as {
    instruction?: string;
    editedPrompt?: string;
    title?: string;
    tier?: SeedanceModelTier;
    durationSeconds?: number;
    resolution?: VideoResolution;
    aspectRatio?: AspectRatio;
    platforms?: SocialPlatform[];
    referenceAssetIds?: string[];
    voiceId?: string | null;
    publishMode?: PublishMode;
    cameraPreset?: string;
    shotPlan?: ShotPlan | null;
  };

  if (!body.instruction?.trim() && !body.editedPrompt?.trim()) {
    return NextResponse.json({ error: "A prompt is required to generate" }, { status: 400 });
  }

  const tier: SeedanceModelTier = body.tier || "seedance_2_5_free";
  const tierSpec = SEEDANCE_TIERS[tier];
  const cfg = getSecretProviderConfig();
  const brand = getBrandProfile();
  const ws = getWorkspace();
  const isByok = cfg.elevenLabsMode === "elevenlabs_byok" && Boolean(cfg.elevenLabsApiKey);

  if (tierSpec.requiresProOrByok && ws.plan === "free" && !isByok) {
    return NextResponse.json(
      {
        error:
          "Seedance 2.5 Pro requires Creator/Growth/Agency plan or your own ElevenLabs BYOK key in Settings.",
      },
      { status: 402 }
    );
  }

  const durationSeconds =
    tier === "ai_image"
      ? 0
      : Math.max(4, Math.min(tierSpec.maxDurationSeconds, body.durationSeconds ?? 5));
  const resolution: VideoResolution = tierSpec.allowedResolutions.includes(
    body.resolution || tierSpec.defaultResolution
  )
    ? body.resolution || tierSpec.defaultResolution
    : tierSpec.defaultResolution;
  const aspectRatio: AspectRatio = body.aspectRatio || "9:16";
  const platforms: SocialPlatform[] =
    body.platforms && body.platforms.length > 0 ? body.platforms : ["instagram", "tiktok"];

  const allAssets = listBrandAssets();
  const selectedAssets = body.referenceAssetIds?.length
    ? allAssets.filter((a) => body.referenceAssetIds!.includes(a.id)).slice(0, tierSpec.maxReferences)
    : allAssets.slice(0, 2);

  const shotPlan =
    body.shotPlan ||
    (await enhanceShotPlan({
      cfg,
      rawInstruction: body.instruction || body.editedPrompt || "",
      brand,
      selectedAssets,
      memories: listBrandMemories(),
      tier,
      durationSeconds,
      resolution,
      aspectRatio,
      cameraPreset: body.cameraPreset,
    }));

  const finalPrompt = body.editedPrompt?.trim() || shotPlan.cinematographicPrompt;
  const creditsNeeded = estimateGenerationCredits(tier, durationSeconds, resolution, isByok);

  const sched = new Date();
  sched.setDate(sched.getDate() + 1);
  sched.setHours(18, 0, 0, 0);

  const item = createContentItem({
    workspaceId: DEFAULT_WORKSPACE_ID,
    campaignId: null,
    title: body.title?.trim() || shotPlan.hookText.slice(0, 44) || "Studio Take",
    platforms,
    contentType: tier === "ai_image" ? "static_image" : "reel_video",
    state: "generating_media",
    hook: shotPlan.hookText,
    caption: `${shotPlan.hookText}\n\n${body.instruction?.trim() || ""}`.trim(),
    hashtags: [`#${brand.name.replace(/[^a-zA-Z0-9]/g, "")}`, "#Seedance", "#CallcutStudio"],
    ctaText: shotPlan.ctaText,
    seedanceModelTier: tier,
    resolution,
    aspectRatio,
    durationSeconds,
    referenceAssetIds: selectedAssets.map((a) => a.id),
    prompt: finalPrompt,
    shotPlan,
    rawMediaUrl: null,
    polishedMediaUrl: null,
    thumbnailUrl: selectedAssets[0]?.publicUrl || null,
    voiceId: body.voiceId ?? brand.defaultVoiceId,
    hasCaptions: true,
    hasLogoOverlay: true,
    loudnessNormalized: tier !== "ai_image",
    publishMode: body.publishMode || brand.defaultMode,
    scheduledAt: sched.toISOString(),
    publishedAt: null,
    publishedExternalUrl: null,
  });

  const providerTag =
    cfg.elevenLabsMode === "elevenlabs_byok" && cfg.elevenLabsApiKey
      ? "elevenlabs_direct"
      : cfg.elevenLabsMode === "callcut_proxy" && cfg.callcutProxyUrl
      ? "callcut_proxy"
      : "local_ffmpeg";

  const reservation = reserveCreditsAndCreateJob({
    contentItemId: item.id,
    provider: providerTag,
    tier,
    resolution,
    durationSeconds,
    credits: creditsNeeded,
    note: `Studio ${tierSpec.label} (${resolution}, ${durationSeconds}s)`,
  });

  if (!reservation.ok) {
    updateContentItem(item.id, { state: "failed" });
    return NextResponse.json({ error: reservation.error }, { status: 402 });
  }

  try {
    const generated = await generateMediaWithElevenLabs({
      cfg,
      brand,
      tier,
      prompt: finalPrompt,
      title: item.title,
      hookText: shotPlan.hookText,
      ctaText: shotPlan.ctaText,
      aspectRatio,
      resolution,
      durationSeconds,
      voiceId: item.voiceId,
      referenceAssets: selectedAssets,
      lightingMood: shotPlan.lightingMood,
    });

    completeGenerationJob(reservation.job.id, generated.mediaUrl, generated.externalJobId);

    const polished = await runDeterministicBrandPolish({
      rawMediaUrl: generated.mediaUrl,
      brand,
      hookText: shotPlan.hookText,
      ctaText: shotPlan.ctaText,
      modelBadge: tierSpec.shortLabel,
      aspectRatio,
      resolution,
    });

    const updated = updateContentItem(item.id, {
      rawMediaUrl: generated.mediaUrl,
      polishedMediaUrl: polished.polishedUrl,
      thumbnailUrl: generated.thumbnailUrl,
      loudnessNormalized: polished.loudnessNormalized,
      state: item.publishMode === "autopilot" ? "approved_scheduled" : "awaiting_approval",
    });

    return NextResponse.json({
      item: updated,
      job: reservation.job,
      providerNote: generated.note,
      creditsCharged: creditsNeeded,
      workspace: getWorkspace(),
    });
  } catch (err) {
    const msg = err instanceof Error ? err.message : "Generation failed";
    failAndRefundGenerationJob(reservation.job.id, msg);
    updateContentItem(item.id, { state: "failed" });
    return NextResponse.json(
      { error: `${msg} (Reserved ${creditsNeeded} credits automatically refunded)` },
      { status: 500 }
    );
  }
}
