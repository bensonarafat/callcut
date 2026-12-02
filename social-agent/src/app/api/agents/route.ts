import { NextResponse } from "next/server";
import {
  createAgent,
  DEFAULT_WORKSPACE_ID,
  listAgents,
} from "@/server/db/sqlite-store";
import type { AgentDefinition } from "@/lib/types";

export async function GET() {
  return NextResponse.json({ agents: listAgents() });
}

export async function POST(req: Request) {
  const body = (await req.json()) as Partial<AgentDefinition>;
  if (!body.name?.trim()) {
    return NextResponse.json({ error: "Agent name is required" }, { status: 400 });
  }

  const name = body.name.trim();
  const handle =
    body.handle?.trim() ||
    `@${name.replace(/[^a-zA-Z0-9]+/g, "").slice(0, 18) || "Agent"}`;
  const badge =
    body.avatarBadge?.trim().slice(0, 2).toUpperCase() ||
    name
      .split(/\s+/)
      .map((w) => w[0])
      .join("")
      .slice(0, 2)
      .toUpperCase();

  const agent = createAgent({
    workspaceId: DEFAULT_WORKSPACE_ID,
    parentAgentId: body.parentAgentId ?? null,
    name,
    handle: handle.startsWith("@") ? handle : `@${handle}`,
    role: body.role || (body.parentAgentId ? "seedance_producer" : "lead"),
    cursorColor: body.cursorColor || "#22D3EE",
    avatarBadge: badge || "AG",
    systemPrompt:
      body.systemPrompt?.trim() ||
      "Execute brand-grounded creative tasks cleanly using uploaded references and Brand Memory.",
    allowedTools: body.allowedTools || ["read_brand_brain", "seedance_generate", "ffmpeg_polish"],
    defaultModelTier: body.defaultModelTier || "seedance_2_5_free",
    scheduleCron: body.scheduleCron ?? null,
    publishMode: body.publishMode || "approval",
    enabled: body.enabled ?? true,
  });

  return NextResponse.json({ agent, agents: listAgents() }, { status: 201 });
}
