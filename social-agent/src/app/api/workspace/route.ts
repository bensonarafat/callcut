import { NextResponse } from "next/server";
import { getWorkspaceSnapshot } from "@/server/db/sqlite-store";
import { ensureStarterVideosHydrated } from "@/server/orchestrator/seed-media";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  const url = new URL(req.url);
  if (url.searchParams.get("hydrate") === "1") {
    await ensureStarterVideosHydrated();
  } else {
    void ensureStarterVideosHydrated();
  }
  const snapshot = getWorkspaceSnapshot();
  return NextResponse.json(snapshot);
}
