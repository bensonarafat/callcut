import { NextResponse } from "next/server";
import { listSocialAccounts, updateSocialAccount } from "@/server/db/sqlite-store";
import type { SocialAccount } from "@/lib/types";

export async function GET() {
  return NextResponse.json({ socialAccounts: listSocialAccounts() });
}

export async function PATCH(req: Request) {
  const body = (await req.json()) as {
    id: string;
    connected?: boolean;
    handle?: string;
    publishMode?: SocialAccount["publishMode"];
    postingSlots?: string[];
  };
  if (!body.id) {
    return NextResponse.json({ error: "Missing account id" }, { status: 400 });
  }
  const updated = updateSocialAccount(body.id, body);
  if (!updated) {
    return NextResponse.json({ error: "Social account not found" }, { status: 404 });
  }
  return NextResponse.json({ account: updated, socialAccounts: listSocialAccounts() });
}
