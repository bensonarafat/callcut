import { NextResponse } from "next/server";
import { getSecretProviderConfig } from "@/server/db/sqlite-store";
import { transcribeWithElevenLabsScribe } from "@/server/providers/elevenlabs/client";

export async function POST(req: Request) {
  const form = await req.formData();
  const audio = form.get("file");
  if (!(audio instanceof Blob)) {
    return NextResponse.json({ error: "Missing audio file" }, { status: 400 });
  }
  const cfg = getSecretProviderConfig();
  try {
    const result = await transcribeWithElevenLabsScribe(cfg, audio);
    return NextResponse.json(result);
  } catch (err) {
    return NextResponse.json(
      { error: err instanceof Error ? err.message : "Transcription failed" },
      { status: 500 }
    );
  }
}
