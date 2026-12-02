import { NextResponse } from "next/server";
import {
  grantOrSwitchPlan,
  listCreditLedger,
} from "@/server/db/sqlite-store";
import type { PlanTier } from "@/lib/types";

export async function POST(req: Request) {
  const body = (await req.json()) as {
    plan?: PlanTier;
    topUpCredits?: number;
    note?: string;
  };

  const workspace = grantOrSwitchPlan(body);
  return NextResponse.json({
    workspace,
    ledger: listCreditLedger(),
  });
}
