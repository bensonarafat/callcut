import { NextResponse } from "next/server";
import { getSecretProviderConfig, updateBrandProfile } from "@/server/db/sqlite-store";
import { scrapeBrandFromWebsite } from "@/server/providers/llm/director";

export async function POST(req: Request) {
  const body = (await req.json()) as { websiteUrl?: string };
  if (!body.websiteUrl?.trim()) {
    return NextResponse.json({ error: "Please provide a website URL" }, { status: 400 });
  }

  const cfg = getSecretProviderConfig();
  const extracted = await scrapeBrandFromWebsite(body.websiteUrl.trim(), cfg);
  const brand = updateBrandProfile(extracted);
  return NextResponse.json({ brand, extracted });
}
