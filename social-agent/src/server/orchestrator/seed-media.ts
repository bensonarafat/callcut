import {
  DEFAULT_WORKSPACE_ID,
  getBrandProfile,
  listBrandAssets,
  listContentItems,
  updateContentItem,
} from "@/server/db/sqlite-store";
import { SEEDANCE_TIERS } from "@/lib/seedance";
import {
  runDeterministicBrandPolish,
  synthesizeLocalVideo,
} from "@/server/polish/compositor";

const globalSeedMedia = globalThis as unknown as {
  __callcutSeedMediaPromise?: Promise<void>;
};

/**
 * Ensures the 3 pre-seeded starter video posts have genuine, playable,
 * FFmpeg-polished `.mp4` videos ready immediately on first load (runs once, cached on disk!).
 */
export function ensureStarterVideosHydrated(workspaceId = DEFAULT_WORKSPACE_ID): Promise<void> {
  if (globalSeedMedia.__callcutSeedMediaPromise) {
    return globalSeedMedia.__callcutSeedMediaPromise;
  }

  globalSeedMedia.__callcutSeedMediaPromise = (async () => {
    const items = listContentItems(workspaceId);
    const missingVideos = items.filter(
      (i) => i.contentType === "reel_video" && !i.polishedMediaUrl
    );
    if (missingVideos.length === 0) return;

    const brand = getBrandProfile(workspaceId);
    const assets = listBrandAssets(workspaceId);

    for (const item of missingVideos) {
      const refs = assets.filter((a) => item.referenceAssetIds.includes(a.id));
      const tierSpec = SEEDANCE_TIERS[item.seedanceModelTier];
      const synth = await synthesizeLocalVideo({
        brand,
        referenceAssets: refs,
        title: item.title,
        prompt: item.prompt,
        hookText: item.hook,
        ctaText: item.ctaText,
        modelLabel: tierSpec.shortLabel,
        aspectRatio: item.aspectRatio,
        resolution: item.resolution,
        durationSeconds: 4,
      });
      if (!synth) continue;
      const polished = await runDeterministicBrandPolish({
        rawMediaUrl: synth.publicUrl,
        brand,
        hookText: item.hook,
        ctaText: item.ctaText,
        modelBadge: tierSpec.shortLabel,
        aspectRatio: item.aspectRatio,
        resolution: item.resolution,
      });
      updateContentItem(item.id, {
        rawMediaUrl: synth.publicUrl,
        polishedMediaUrl: polished.polishedUrl,
        thumbnailUrl: synth.thumbnailUrl,
        loudnessNormalized: polished.loudnessNormalized,
      });
    }
  })().catch(() => {
    globalSeedMedia.__callcutSeedMediaPromise = undefined;
  });

  return globalSeedMedia.__callcutSeedMediaPromise;
}
