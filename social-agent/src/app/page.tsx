import React from "react";
import { getWorkspaceSnapshot } from "@/server/db/sqlite-store";
import { ensureStarterVideosHydrated } from "@/server/orchestrator/seed-media";
import { CallcutWorkspaceApp } from "@/components/CallcutWorkspaceApp";

export const dynamic = "force-dynamic";

export default async function HomePage() {
  void ensureStarterVideosHydrated();
  const snapshot = getWorkspaceSnapshot();
  return <CallcutWorkspaceApp initialSnapshot={snapshot} />;
}
