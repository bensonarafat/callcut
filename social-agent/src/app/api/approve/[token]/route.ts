import { NextResponse } from "next/server";
import {
  addBrandMemory,
  getBrandProfile,
  getContentItemByApprovalToken,
  updateContentItem,
} from "@/server/db/sqlite-store";
import { extractMemoryFromFeedback } from "@/server/providers/llm/director";
import { ensureStarterVideosHydrated } from "@/server/orchestrator/seed-media";

export const dynamic = "force-dynamic";

export async function GET(
  _req: Request,
  context: { params: Promise<{ token: string }> }
) {
  await ensureStarterVideosHydrated();
  const { token } = await context.params;
  const item = getContentItemByApprovalToken(token);
  if (!item) {
    return NextResponse.json({ error: "Approval link expired or invalid" }, { status: 404 });
  }
  const brand = getBrandProfile(item.workspaceId);
  return NextResponse.json({
    item,
    brand: {
      name: brand.name,
      tagline: brand.tagline,
      accentColor: brand.accentColor,
      websiteUrl: brand.websiteUrl,
    },
  });
}

export async function POST(
  req: Request,
  context: { params: Promise<{ token: string }> }
) {
  const { token } = await context.params;
  const item = getContentItemByApprovalToken(token);
  if (!item) {
    return NextResponse.json({ error: "Approval link expired or invalid" }, { status: 404 });
  }

  const body = (await req.json()) as {
    decision: "approve" | "request_changes";
    feedback?: string;
  };

  if (body.decision === "approve") {
    const updated = updateContentItem(item.id, {
      clientApprovalStatus: "approved",
      clientFeedback: body.feedback?.trim() || "Approved via Client Link",
      state: item.state === "awaiting_approval" ? "approved_scheduled" : item.state,
    });
    return NextResponse.json({ item: updated, message: "Thank you! Post approved & scheduled." });
  }

  if (body.decision === "request_changes") {
    const fb = body.feedback?.trim() || "Client requested edits";
    const mem = extractMemoryFromFeedback(fb);
    addBrandMemory({
      workspaceId: item.workspaceId,
      rule: `Client note: ${mem.rule}`,
      category: mem.category,
      source: "user_revision",
    });
    const updated = updateContentItem(item.id, {
      clientApprovalStatus: "changes_requested",
      clientFeedback: fb,
      state: "revising",
    });
    return NextResponse.json({
      item: updated,
      message: "Feedback sent to the studio team & saved to Brand Memory.",
    });
  }

  return NextResponse.json({ error: "Invalid decision" }, { status: 400 });
}
