import { NextResponse } from "next/server";
import { estimateGenerationCredits, SEEDANCE_TIERS } from "@/lib/seedance";
import {
  addBrandMemory,
  completeGenerationJob,
  DEFAULT_WORKSPACE_ID,
  failAndRefundGenerationJob,
  getBrandProfile,
  getContentItem,
  getSecretProviderConfig,
  getWorkspace,
  listBrandAssets,
  listBrandMemories,
  listSocialAccounts,
  reserveCreditsAndCreateJob,
  updateContentItem,
  upsertPostMetric,
} from "@/server/db/sqlite-store";
import { extractMemoryFromFeedback } from "@/server/providers/llm/director";
import { generateMediaWithElevenLabs } from "@/server/providers/elevenlabs/client";
import { runDeterministicBrandPolish } from "@/server/polish/compositor";
import {
  generateSyncedMetrics,
  publishToSocialPlatforms,
} from "@/server/providers/social/publisher";

export async function POST(
  req: Request,
  context: { params: Promise<{ id: string }> }
) {
  const { id } = await context.params;
  const item = getContentItem(id);
  if (!item) {
    return NextResponse.json({ error: "Content item not found" }, { status: 404 });
  }

  const body = (await req.json()) as {
    action:
      | "approve_schedule"
      | "publish_now"
      | "revise"
      | "regenerate"
      | "upgrade_1080p"
      | "skip"
      | "reschedule";
    feedback?: string;
    scheduledAt?: string;
    caption?: string;
    hook?: string;
  };

  const brand = getBrandProfile();
  const cfg = getSecretProviderConfig();
  const assets = listBrandAssets();
  const postAssets = assets.filter((a) => item.referenceAssetIds.includes(a.id));

  if (body.action === "approve_schedule") {
    const nextSched =
      body.scheduledAt ||
      item.scheduledAt ||
      new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
    const updated = updateContentItem(id, {
      state: "approved_scheduled",
      scheduledAt: nextSched,
      caption: body.caption ?? item.caption,
      hook: body.hook ?? item.hook,
      clientApprovalStatus: "approved",
    });
    return NextResponse.json({ item: updated, message: "Approved & scheduled ✓" });
  }

  if (body.action === "reschedule") {
    const updated = updateContentItem(id, {
      scheduledAt: body.scheduledAt || item.scheduledAt,
    });
    return NextResponse.json({ item: updated, message: "Rescheduled ✓" });
  }

  if (body.action === "publish_now") {
    const accounts = listSocialAccounts();
    const result = await publishToSocialPlatforms({
      cfg,
      item,
      accounts,
      scheduleAt: null,
    });
    const updated = updateContentItem(id, {
      state: "published",
      publishedAt: result.publishedAt,
      publishedExternalUrl: result.externalUrl,
      clientApprovalStatus: "approved",
    });
    // Seed initial metrics for immediate analytics feedback
    if (updated) {
      const snaps = generateSyncedMetrics(updated);
      for (const s of snaps) {
        upsertPostMetric({
          workspaceId: DEFAULT_WORKSPACE_ID,
          contentItemId: updated.id,
          ...s,
          syncedAt: new Date().toISOString(),
        });
      }
    }
    return NextResponse.json({
      item: updated,
      publishResult: result,
      message: result.note,
    });
  }

  if (body.action === "skip") {
    if (body.feedback?.trim()) {
      const mem = extractMemoryFromFeedback(body.feedback);
      addBrandMemory({
        rule: mem.rule,
        category: mem.category,
        source: "rejection",
      });
    }
    const updated = updateContentItem(id, { state: "rejected" });
    return NextResponse.json({
      item: updated,
      memories: listBrandMemories(),
      message: "Post skipped & preference learned.",
    });
  }

  if (body.action === "revise") {
    const feedback = (body.feedback || "").trim();
    if (!feedback) {
      return NextResponse.json({ error: "Please enter or speak your revision note" }, { status: 400 });
    }
    const extracted = extractMemoryFromFeedback(feedback);
    const savedMemory = addBrandMemory({
      rule: extracted.rule,
      category: extracted.category,
      source: "user_revision",
    });

    const revisedHook = extracted.hookTighter
      ? item.hook.split(/[.!?]/)[0].split(" ").slice(0, 7).join(" ") + "."
      : body.hook || item.hook;
    const revisedPrompt = `${item.prompt} Revision: ${feedback}`;

    let rawMediaUrl = item.rawMediaUrl;
    let polishedMediaUrl = item.polishedMediaUrl;
    let thumbUrl = item.thumbnailUrl;

    if (item.contentType === "reel_video") {
      if (extracted.lightingOverride || !rawMediaUrl) {
        const synth = await generateMediaWithElevenLabs({
          cfg,
          brand,
          tier: item.seedanceModelTier,
          prompt: revisedPrompt,
          title: item.title,
          hookText: revisedHook,
          ctaText: item.ctaText,
          aspectRatio: item.aspectRatio,
          resolution: item.resolution,
          durationSeconds: item.durationSeconds || 5,
          voiceId: item.voiceId,
          referenceAssets: postAssets,
          lightingMood: extracted.lightingOverride,
        });
        rawMediaUrl = synth.mediaUrl;
        thumbUrl = synth.thumbnailUrl;
      }

      if (rawMediaUrl) {
        const polished = await runDeterministicBrandPolish({
          rawMediaUrl,
          brand,
          hookText: revisedHook,
          ctaText: item.ctaText,
          modelBadge: SEEDANCE_TIERS[item.seedanceModelTier].shortLabel,
          aspectRatio: item.aspectRatio,
          resolution: item.resolution,
          biggerCaptions: extracted.biggerCaptions,
        });
        polishedMediaUrl = polished.polishedUrl;
      }
    }

    const updated = updateContentItem(id, {
      state: "awaiting_approval",
      hook: revisedHook,
      caption: body.caption ?? `${revisedHook}\n\n${item.caption.split("\n\n").slice(-1)[0] || item.caption}`,
      prompt: revisedPrompt,
      rawMediaUrl,
      polishedMediaUrl,
      thumbnailUrl: thumbUrl,
      revisionCount: item.revisionCount + 1,
    });

    return NextResponse.json({
      item: updated,
      savedMemory,
      memories: listBrandMemories(),
      message: "Revised clip & saved rule to Brand Memory ✓",
    });
  }

  if (body.action === "regenerate" || body.action === "upgrade_1080p") {
    const isUpgrade = body.action === "upgrade_1080p";
    const targetTier = isUpgrade ? "seedance_2_5_pro" : item.seedanceModelTier;
    const targetRes = isUpgrade ? "1080p" : item.resolution;
    const isByok = cfg.elevenLabsMode === "elevenlabs_byok" && Boolean(cfg.elevenLabsApiKey);
    const credits = estimateGenerationCredits(targetTier, item.durationSeconds || 5, targetRes, isByok);

    const reservation = reserveCreditsAndCreateJob({
      contentItemId: item.id,
      provider: isByok ? "elevenlabs_direct" : "local_ffmpeg",
      tier: targetTier,
      resolution: targetRes,
      durationSeconds: item.durationSeconds || 5,
      credits,
      note: isUpgrade ? `1080p Final Upgrade — ${item.title}` : `Regenerate — ${item.title}`,
    });

    if (!reservation.ok) {
      return NextResponse.json({ error: reservation.error }, { status: 402 });
    }

    try {
      const generated = await generateMediaWithElevenLabs({
        cfg,
        brand,
        tier: targetTier,
        prompt: item.prompt,
        title: item.title,
        hookText: item.hook,
        ctaText: item.ctaText,
        aspectRatio: item.aspectRatio,
        resolution: targetRes,
        durationSeconds: item.durationSeconds || 5,
        voiceId: item.voiceId,
        referenceAssets: postAssets,
      });
      completeGenerationJob(reservation.job.id, generated.mediaUrl, generated.externalJobId);

      const polished = await runDeterministicBrandPolish({
        rawMediaUrl: generated.mediaUrl,
        brand,
        hookText: item.hook,
        ctaText: item.ctaText,
        modelBadge: isUpgrade ? "1080p PRO" : SEEDANCE_TIERS[targetTier].shortLabel,
        aspectRatio: item.aspectRatio,
        resolution: targetRes,
      });

      const updated = updateContentItem(id, {
        seedanceModelTier: targetTier,
        resolution: targetRes,
        rawMediaUrl: generated.mediaUrl,
        polishedMediaUrl: polished.polishedUrl,
        thumbnailUrl: generated.thumbnailUrl,
        revisionCount: item.revisionCount + 1,
        state: "awaiting_approval",
      });

      return NextResponse.json({
        item: updated,
        workspace: getWorkspace(),
        message: isUpgrade
          ? `Upgraded to crisp 1080p final master (${credits} cr) ✓`
          : `Regenerated fresh take (${credits} cr) ✓`,
      });
    } catch (err) {
      const msg = err instanceof Error ? err.message : "Regeneration failed";
      failAndRefundGenerationJob(reservation.job.id, msg);
      return NextResponse.json({ error: `${msg} (credits refunded)` }, { status: 500 });
    }
  }

  return NextResponse.json({ error: "Unsupported post action" }, { status: 400 });
}
