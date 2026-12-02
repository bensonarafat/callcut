import { NextResponse } from "next/server";
import { interruptRun, resumeRun } from "@/server/orchestrator/event-bus";
import { updateAgentRun } from "@/server/db/sqlite-store";

export async function POST(
  req: Request,
  context: { params: Promise<{ id: string }> }
) {
  const { id: runId } = await context.params;
  const body = (await req.json()) as {
    action?: "interrupt" | "pause" | "resume";
    directive?: string;
    targetAgentHandle?: string | null;
  };

  const action = body.action || "interrupt";

  if (action === "resume") {
    updateAgentRun(runId, { status: "running" });
    resumeRun(runId);
    return NextResponse.json({ ok: true, status: "running" });
  }

  if (action === "pause") {
    updateAgentRun(runId, { status: "paused" });
    interruptRun(runId, body.directive || "Paused by human director", body.targetAgentHandle, true);
    return NextResponse.json({ ok: true, status: "paused" });
  }

  const directive = (body.directive || "").trim();
  if (!directive) {
    return NextResponse.json({ error: "Please provide a voice or text directive" }, { status: 400 });
  }

  interruptRun(runId, directive, body.targetAgentHandle, false);
  return NextResponse.json({ ok: true, status: "running", directive });
}
