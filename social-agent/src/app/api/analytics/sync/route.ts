import { NextResponse } from "next/server";
import {
  addBrandMemory,
  computeStrategyRetro,
  DEFAULT_WORKSPACE_ID,
  listContentItems,
  listPostMetrics,
  upsertPostMetric,
} from "@/server/db/sqlite-store";
import { generateSyncedMetrics } from "@/server/providers/social/publisher";

export async function POST() {
  const items = listContentItems();
  const candidates = items.filter((i) => i.state === "published" || i.state === "approved_scheduled");
  const targets = candidates.length > 0 ? candidates.slice(0, 3) : items.slice(0, 2);

  for (const item of targets) {
    const snaps = generateSyncedMetrics(item);
    for (const s of snaps) {
      upsertPostMetric({
        workspaceId: DEFAULT_WORKSPACE_ID,
        contentItemId: item.id,
        ...s,
        syncedAt: new Date().toISOString(),
      });
    }
  }

  const retro = computeStrategyRetro();
  addBrandMemory({
    rule: `48h Retro insight: ${retro.recommendations[0]}`,
    category: "platform",
    source: "analytics_retro",
  });

  return NextResponse.json({
    metrics: listPostMetrics(),
    retro,
    syncedCount: targets.length,
  });
}
