import { NextResponse } from "next/server";
import {
  getPublicProviderSettings,
  updateProviderSettings,
} from "@/server/db/sqlite-store";

export async function GET() {
  return NextResponse.json({ settings: getPublicProviderSettings() });
}

export async function PATCH(req: Request) {
  const body = (await req.json()) as Parameters<typeof updateProviderSettings>[0];
  const settings = updateProviderSettings(body);
  return NextResponse.json({ settings });
}
