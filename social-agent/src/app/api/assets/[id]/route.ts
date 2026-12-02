import { NextResponse } from "next/server";
import {
  deleteBrandAsset,
  listBrandAssets,
  updateBrandAssetRole,
} from "@/server/db/sqlite-store";
import { slugifyTag } from "@/lib/utils";
import type { ReferenceRole } from "@/lib/types";

export async function PATCH(
  req: Request,
  context: { params: Promise<{ id: string }> }
) {
  const { id } = await context.params;
  const body = (await req.json()) as { role?: ReferenceRole; tag?: string };
  const updated = updateBrandAssetRole(
    id,
    body.role || "product",
    body.tag ? slugifyTag(body.tag) : undefined
  );
  if (!updated) {
    return NextResponse.json({ error: "Asset not found" }, { status: 404 });
  }
  return NextResponse.json({ asset: updated, assets: listBrandAssets() });
}

export async function DELETE(
  _req: Request,
  context: { params: Promise<{ id: string }> }
) {
  const { id } = await context.params;
  const ok = deleteBrandAsset(id);
  if (!ok) {
    return NextResponse.json({ error: "Asset not found" }, { status: 404 });
  }
  return NextResponse.json({ ok: true, assets: listBrandAssets() });
}
