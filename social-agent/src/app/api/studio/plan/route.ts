import { NextResponse } from "next/server";
import type { AspectRatio, SeedanceModelTier, VideoResolution } from "@/lib/types";
import {
  getBrandProfile,
  getSecretProviderConfig,
  listBrandAssets,
  listBrandMemories,
} from "@/server/db/sqlite-store";
import { enhanceShotPlan } from "@/server/providers/llm/director";

export async function POST(req: Request) {
  const body = (await req.json()) as {
    instruction?: string;
    tier?: SeedanceModelTier;
    durationSeconds?: number;
    resolution?: VideoResolution;
    aspectRatio?: AspectRatio;
    referenceAssetIds?: string[];
    cameraPreset?: string;
  };

  if (!body.instruction?.trim()) {
    return NextResponse.json({ error: "Please speak or type a prompt first" }, { status: 400 });
  }

  const cfg = getSecretProviderConfig();
  const brand = getBrandProfile();
  const allAssets = listBrandAssets();
  const selectedAssets = body.referenceAssetIds?.length
    ? allAssets.filter((a) => body.referenceAssetIds!.includes(a.id))
    : allAssets.slice(0, 2);
  const memories = listBrandMemories();

  const shotPlan = await enhanceShotPlan({
    cfg,
    rawInstruction: body.instruction,
    brand,
    selectedAssets,
    memories,
    tier: body.tier || "seedance_2_5_free",
    durationSeconds: body.durationSeconds ?? 5,
    resolution: body.resolution || "480p",
    aspectRatio: body.aspectRatio || "9:16",
    cameraPreset: body.cameraPreset,
  });

  return NextResponse.json({ shotPlan });
}
