import { NextResponse } from "next/server";
import { deleteAgent, listAgents, updateAgent } from "@/server/db/sqlite-store";
import type { AgentDefinition } from "@/lib/types";

export async function PATCH(
  req: Request,
  context: { params: Promise<{ id: string }> }
) {
  const { id } = await context.params;
  const body = (await req.json()) as Partial<AgentDefinition>;
  const updated = updateAgent(id, body);
  if (!updated) {
    return NextResponse.json({ error: "Agent not found" }, { status: 404 });
  }
  return NextResponse.json({ agent: updated, agents: listAgents() });
}

export async function DELETE(
  _req: Request,
  context: { params: Promise<{ id: string }> }
) {
  const { id } = await context.params;
  const ok = deleteAgent(id);
  if (!ok) {
    return NextResponse.json({ error: "Agent not found" }, { status: 404 });
  }
  return NextResponse.json({ ok: true, agents: listAgents() });
}
