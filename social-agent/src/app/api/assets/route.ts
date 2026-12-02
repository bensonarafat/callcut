import { NextResponse } from "next/server";
import { listBrandAssets, saveUploadedBrandAsset } from "@/server/db/sqlite-store";
import { slugifyTag } from "@/lib/utils";
import type { ReferenceRole } from "@/lib/types";

export async function GET() {
  return NextResponse.json({ assets: listBrandAssets() });
}

export async function POST(req: Request) {
  const contentType = req.headers.get("content-type") || "";
  if (!contentType.includes("multipart/form-data")) {
    return NextResponse.json({ error: "Expected multipart/form-data upload" }, { status: 400 });
  }

  const form = await req.formData();
  const file = form.get("file");
  if (!(file instanceof File)) {
    return NextResponse.json({ error: "Missing file field" }, { status: 400 });
  }

  const role = (String(form.get("role") || "product") as ReferenceRole);
  const customTag = String(form.get("tag") || "").trim();
  const existing = listBrandAssets();
  let tag = customTag ? slugifyTag(customTag) : slugifyTag(file.name.replace(/\.[^/.]+$/, ""));
  if (existing.some((a) => a.tag.toLowerCase() === tag.toLowerCase())) {
    tag = `${tag}${existing.length + 1}`;
  }

  const arrayBuffer = await file.arrayBuffer();
  const buffer = Buffer.from(arrayBuffer);

  const asset = await saveUploadedBrandAsset({
    filename: file.name,
    mimeType: file.type || "image/png",
    buffer,
    role,
    tag,
  });

  return NextResponse.json({ asset, assets: listBrandAssets() }, { status: 201 });
}
