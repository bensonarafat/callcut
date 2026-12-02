import { NextResponse } from "next/server";
import {
  addBrandMemory,
  deleteBrandMemory,
  listBrandMemories,
  updateBrandProfile,
} from "@/server/db/sqlite-store";
import type { BrandMemory, BrandProfile } from "@/lib/types";

export async function PATCH(req: Request) {
  const body = (await req.json()) as Partial<BrandProfile>;
  const updated = updateBrandProfile(body);
  return NextResponse.json({ brand: updated });
}

export async function POST(req: Request) {
  const body = (await req.json()) as {
    action: "add_memory" | "delete_memory";
    rule?: string;
    category?: BrandMemory["category"];
    memoryId?: string;
  };

  if (body.action === "delete_memory" && body.memoryId) {
    deleteBrandMemory(body.memoryId);
    return NextResponse.json({ memories: listBrandMemories() });
  }

  if (body.action === "add_memory" && body.rule?.trim()) {
    addBrandMemory({
      rule: body.rule.trim(),
      category: body.category || "copy",
      source: "manual",
    });
    return NextResponse.json({ memories: listBrandMemories() });
  }

  return NextResponse.json({ error: "Invalid brand action" }, { status: 400 });
}
