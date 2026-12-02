import { NextResponse } from "next/server";
import { listAgentRuns, listRunEvents } from "@/server/db/sqlite-store";
import { launchCampaignSwarm } from "@/server/orchestrator/agent-runner";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  const url = new URL(req.url);
  const runId = url.searchParams.get("runId");
  if (runId) {
    return NextResponse.json({ events: listRunEvents(runId) });
  }
  return NextResponse.json({ runs: listAgentRuns() });
}

export async function POST(req: Request) {
  const body = (await req.json()) as {
    brief?: string;
    leadAgentId?: string;
    source?: "weekly_cron" | "voice_brief" | "manual";
  };

  const launched = launchCampaignSwarm({
    brief: body.brief || "",
    leadAgentId: body.leadAgentId,
    source: body.source || "voice_brief",
  });

  return NextResponse.json(launched, { status: 201 });
}
