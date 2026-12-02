export interface Env {
  DB: D1Database;
  REFS_BUCKET: R2Bucket;
  ELEVENLABS_API_KEY: string;
  ELEVENLABS_BASE_URL: string;
  STARTER_FREE_CREDITS: string;
  DAILY_FREE_SPEND_CAP_CREDITS: string;
  MODEL_SEEDANCE_2_0_FREE: string;
  MODEL_SEEDANCE_2_5_FREE: string;
  MODEL_SEEDANCE_2_5_PRO: string;
  REQUIRE_APP_ATTEST?: string;
}

type Tier = "seedance2_0Free" | "seedance2_5Free" | "seedance2_5Pro";

interface GenerateBody {
  tier: Tier;
  prompt: string;
  aspect_ratio?: string;
  duration_seconds?: number;
  resolution?: string;
  generate_audio?: boolean;
  voice_id?: string;
  references?: Array<{ tag: string; role: string; url: string }>;
}

const TIER_RULES: Record<
  Tier,
  { maxDuration: number; allowedRes: string[]; maxRefs: number; baseCredits: number; supportsEndFrame: boolean }
> = {
  seedance2_0Free: { maxDuration: 5, allowedRes: ["480p", "720p"], maxRefs: 3, baseCredits: 5, supportsEndFrame: false },
  seedance2_5Free: { maxDuration: 5, allowedRes: ["480p"], maxRefs: 4, baseCredits: 10, supportsEndFrame: true },
  seedance2_5Pro: { maxDuration: 30, allowedRes: ["480p", "720p", "1080p"], maxRefs: 50, baseCredits: 20, supportsEndFrame: true },
};

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Apple-App-Attest",
      "Access-Control-Allow-Methods": "GET, POST, PUT, OPTIONS",
    },
  });
}

function resolveUserId(req: Request): string {
  const auth = req.headers.get("Authorization") ?? "";
  if (auth.startsWith("Bearer ") && auth.length > 10) {
    return auth.slice(7).trim();
  }
  return "anon_local_dev";
}

function todayUTC(): string {
  return new Date().toISOString().slice(0, 10);
}

async function ensureUser(env: Env, userId: string): Promise<{ id: string; plan: string; credit_balance: number }> {
  const existing = await env.DB.prepare("SELECT id, plan, credit_balance FROM users WHERE id = ?")
    .bind(userId)
    .first<{ id: string; plan: string; credit_balance: number }>();
  if (existing) return existing;

  const starter = Math.max(0, parseInt(env.STARTER_FREE_CREDITS || "20", 10));
  await env.DB.batch([
    env.DB.prepare("INSERT INTO users (id, plan, credit_balance, starter_granted) VALUES (?, 'free', ?, ?)").bind(
      userId,
      starter,
      starter
    ),
    env.DB.prepare("INSERT INTO credit_ledger (id, user_id, delta, reason) VALUES (?, ?, ?, 'starter_grant')").bind(
      crypto.randomUUID(),
      userId,
      starter
    ),
  ]);
  return { id: userId, plan: "free", credit_balance: starter };
}

function estimateCredits(tier: Tier, durationSec: number, resolution: string): number {
  const rule = TIER_RULES[tier];
  const durationFactor = Math.max(1, durationSec / 5);
  const resFactor = resolution === "1080p" ? 2.0 : resolution === "720p" ? (tier === "seedance2_0Free" ? 1.2 : 1.5) : 1.0;
  return Math.max(1, Math.round(rule.baseCredits * durationFactor * resFactor));
}

function resolveModelId(env: Env, tier: Tier): string {
  switch (tier) {
    case "seedance2_0Free":
      return env.MODEL_SEEDANCE_2_0_FREE || "bytedance-seedance-v2-fast";
    case "seedance2_5Free":
      return env.MODEL_SEEDANCE_2_5_FREE || "bytedance-seedance-v2.5";
    case "seedance2_5Pro":
      return env.MODEL_SEEDANCE_2_5_PRO || "bytedance-seedance-v2.5";
  }
}

async function refundJobIfNeeded(env: Env, jobId: string, userId: string, amount: number, reason: string): Promise<void> {
  const updated = await env.DB.prepare(
    "UPDATE generation_jobs SET status = 'failed', credits_refunded = ?, error_message = ?, updated_at = datetime('now') WHERE id = ? AND credits_refunded = 0"
  )
    .bind(amount, reason, jobId)
    .run();

  if ((updated.meta?.changes ?? 0) > 0) {
    await env.DB.batch([
      env.DB.prepare("UPDATE users SET credit_balance = credit_balance + ?, updated_at = datetime('now') WHERE id = ?").bind(
        amount,
        userId
      ),
      env.DB.prepare(
        "INSERT INTO credit_ledger (id, user_id, delta, reason, job_id) VALUES (?, ?, ?, 'refund_on_failure', ?)"
      ).bind(crypto.randomUUID(), userId, amount, jobId),
    ]);
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === "OPTIONS") return json({ ok: true });

    const url = new URL(request.url);
    const path = url.pathname;
    const userId = resolveUserId(request);

    // 1. Credit Balance
    if (request.method === "GET" && path === "/v1/credits") {
      const user = await ensureUser(env, userId);
      return json({
        balance: user.credit_balance,
        starterGrant: parseInt(env.STARTER_FREE_CREDITS || "20", 10),
        dailyCap: 10,
        isBYOK: false,
        note: user.plan === "pro" ? "Callcut Pro Credits" : "Callcut Free Tier Credits",
      });
    }

    // 2. Presign & Upload Reference Frame to R2 (24h TTL)
    if (request.method === "POST" && path === "/v1/uploads/presign") {
      const key = `refs/${userId}/${crypto.randomUUID()}.jpg`;
      return json({
        key,
        uploadUrl: `${url.origin}/v1/uploads/${encodeURIComponent(key)}`,
        publicUrl: `${url.origin}/v1/uploads/${encodeURIComponent(key)}`,
      });
    }

    if (path.startsWith("/v1/uploads/")) {
      const key = decodeURIComponent(path.slice("/v1/uploads/".length));
      if (request.method === "PUT") {
        const bytes = await request.arrayBuffer();
        if (bytes.byteLength > 10 * 1024 * 1024) {
          return json({ error: "Reference exceeds 10MB limit" }, 413);
        }
        await env.REFS_BUCKET.put(key, bytes, {
          httpMetadata: { contentType: request.headers.get("Content-Type") || "image/jpeg" },
          customMetadata: { uploadedAt: String(Date.now()) },
        });
        return json({ ok: true, key });
      }
      if (request.method === "GET") {
        const obj = await env.REFS_BUCKET.get(key);
        if (!obj) return new Response("Not found", { status: 404 });
        return new Response(obj.body, {
          headers: { "Content-Type": obj.httpMetadata?.contentType || "image/jpeg", "Cache-Control": "public, max-age=3600" },
        });
      }
    }

    // 3. Submit Seedance 2.0 / 2.5 Video Generation Job (Reserve Credits + Circuit Breaker)
    if (request.method === "POST" && path === "/v1/video/generate") {
      if (env.REQUIRE_APP_ATTEST === "true" && !request.headers.get("X-Apple-App-Attest")) {
        return json({ error: "Missing Apple App Attest assertion" }, 403);
      }

      const body = (await request.json()) as GenerateBody;
      const tier: Tier = body.tier in TIER_RULES ? body.tier : "seedance2_5Free";
      const rule = TIER_RULES[tier];
      const user = await ensureUser(env, userId);

      if (tier === "seedance2_5Pro" && user.plan !== "pro") {
        return json({ error: "Seedance 2.5 Pro requires an active Pro plan or ElevenLabs BYOK key." }, 402);
      }

      // Daily free-tier spend circuit breaker
      const isFreeTier = tier !== "seedance2_5Pro";
      const durationSec = Math.max(4, Math.min(rule.maxDuration, body.duration_seconds ?? 5));
      const resolution = rule.allowedRes.includes(body.resolution ?? "") ? (body.resolution as string) : rule.allowedRes[0];
      const cost = estimateCredits(tier, durationSec, resolution);

      if (isFreeTier) {
        const cap = parseInt(env.DAILY_FREE_SPEND_CAP_CREDITS || "5000", 10);
        const dayRow = await env.DB.prepare("SELECT free_credits_spent FROM daily_spend WHERE spend_date = ?")
          .bind(todayUTC())
          .first<{ free_credits_spent: number }>();
        if ((dayRow?.free_credits_spent ?? 0) + cost > cap) {
          return json({ error: "Free-tier daily queue capacity reached. Try again tomorrow or add your ElevenLabs BYOK key." }, 429);
        }
      }

      // Atomic credit reservation
      const debit = await env.DB.prepare(
        "UPDATE users SET credit_balance = credit_balance - ?, updated_at = datetime('now') WHERE id = ? AND credit_balance >= ?"
      )
        .bind(cost, userId, cost)
        .run();

      if ((debit.meta?.changes ?? 0) === 0) {
        return json({ error: `Insufficient credits (${cost} required, ${user.credit_balance} available).` }, 402);
      }

      const jobId = crypto.randomUUID();
      await env.DB.prepare("INSERT INTO credit_ledger (id, user_id, delta, reason, job_id) VALUES (?, ?, ?, 'reserve', ?)")
        .bind(crypto.randomUUID(), userId, -cost, jobId)
        .run();

      const refs = (body.references ?? []).slice(0, rule.maxRefs);
      const startRef = refs.find((r) => r.role === "startFrame");
      const endRef = rule.supportsEndFrame ? refs.find((r) => r.role === "endFrame") : undefined;
      const otherRefs = refs.filter((r) => r.role !== "startFrame" && r.role !== "endFrame");

      const elPayload: Record<string, unknown> = {
        model_id: resolveModelId(env, tier),
        prompt: body.prompt,
        aspect_ratio: body.aspect_ratio ?? "9:16",
        duration_seconds: durationSec,
        resolution,
        generate_audio: body.generate_audio ?? true,
      };
      if (startRef) elPayload.start_frame = startRef.url;
      if (endRef) elPayload.end_frame = endRef.url;
      if (otherRefs.length > 0) elPayload.references = otherRefs;
      if (body.voice_id && tier !== "seedance2_0Free") elPayload.voice_id = body.voice_id;

      const elResp = await fetch(`${env.ELEVENLABS_BASE_URL}/v1/flows/video`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "xi-api-key": env.ELEVENLABS_API_KEY,
        },
        body: JSON.stringify(elPayload),
      });

      if (!elResp.ok) {
        const errText = await elResp.text();
        await env.DB.prepare(
          "INSERT INTO generation_jobs (id, user_id, elevenlabs_job_id, tier, credits_reserved, status) VALUES (?, ?, '', ?, ?, 'pending')"
        )
          .bind(jobId, userId, tier, cost)
          .run();
        await refundJobIfNeeded(env, jobId, userId, cost, errText);
        return json({ error: `ElevenLabs rejected job (credits refunded): ${errText}` }, elResp.status);
      }

      const elData = (await elResp.json()) as { id: string; status?: string };
      await env.DB.prepare(
        "INSERT INTO generation_jobs (id, user_id, elevenlabs_job_id, tier, credits_reserved, status) VALUES (?, ?, ?, ?, ?, 'pending')"
      )
        .bind(jobId, userId, elData.id, tier, cost)
        .run();

      if (isFreeTier) {
        await env.DB.prepare(
          "INSERT INTO daily_spend (spend_date, free_credits_spent) VALUES (?, ?) ON CONFLICT(spend_date) DO UPDATE SET free_credits_spent = free_credits_spent + excluded.free_credits_spent"
        )
          .bind(todayUTC(), cost)
          .run();
      }

      return json({ jobId, status: elData.status ?? "pending", creditsReserved: cost });
    }

    // 4. Poll Seedance Job Status (Refund Automatically on Failure)
    if (request.method === "GET" && path.startsWith("/v1/video/jobs/")) {
      const jobId = path.slice("/v1/video/jobs/".length);
      const job = await env.DB.prepare(
        "SELECT id, user_id, elevenlabs_job_id, credits_reserved, status, content_url, error_message FROM generation_jobs WHERE id = ? AND user_id = ?"
      )
        .bind(jobId, userId)
        .first<{
          id: string;
          user_id: string;
          elevenlabs_job_id: string;
          credits_reserved: number;
          status: string;
          content_url: string | null;
          error_message: string | null;
        }>();

      if (!job) return json({ error: "Job not found" }, 404);
      if (job.status === "completed") {
        return json({ status: "completed", contentUrl: job.content_url, creditsCharged: job.credits_reserved });
      }
      if (job.status === "failed") {
        return json({ status: "failed", error: job.error_message, creditsCharged: 0 });
      }

      const elResp = await fetch(`${env.ELEVENLABS_BASE_URL}/v1/flows/video/${job.elevenlabs_job_id}`, {
        headers: { "xi-api-key": env.ELEVENLABS_API_KEY },
      });
      if (!elResp.ok) {
        return json({ status: "processing", progress: 0.3 });
      }

      const elData = (await elResp.json()) as {
        status?: string;
        progress?: number;
        content_url?: string;
        video_url?: string;
        error?: string;
      };
      const st = (elData.status ?? "processing").toLowerCase();

      if (st === "completed" || st === "succeeded") {
        const contentUrl = elData.content_url ?? elData.video_url ?? null;
        await env.DB.prepare(
          "UPDATE generation_jobs SET status = 'completed', content_url = ?, updated_at = datetime('now') WHERE id = ?"
        )
          .bind(contentUrl, job.id)
          .run();
        return json({ status: "completed", contentUrl, creditsCharged: job.credits_reserved });
      }

      if (st === "failed" || st === "error" || st === "cancelled") {
        await refundJobIfNeeded(env, job.id, job.user_id, job.credits_reserved, elData.error ?? "ElevenLabs job failed");
        return json({ status: "failed", error: elData.error ?? "Job failed (credits refunded)", creditsCharged: 0 });
      }

      return json({ status: st, progress: elData.progress ?? 0.45 });
    }

    // 5. ElevenLabs SFX Proxy
    if (request.method === "POST" && path === "/v1/audio/sfx") {
      const body = (await request.json()) as { text: string; duration_seconds?: number };
      const elResp = await fetch(`${env.ELEVENLABS_BASE_URL}/v1/sound-generation`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "xi-api-key": env.ELEVENLABS_API_KEY,
        },
        body: JSON.stringify({
          text: body.text,
          duration_seconds: Math.min(30, Math.max(0.5, body.duration_seconds ?? 5)),
          prompt_influence: 0.35,
          model_id: "eleven_text_to_sound_v2",
        }),
      });
      return new Response(elResp.body, {
        status: elResp.status,
        headers: { "Content-Type": elResp.headers.get("Content-Type") || "audio/mpeg" },
      });
    }

    // 6. ElevenLabs Scribe STT Proxy
    if (request.method === "POST" && path === "/v1/audio/scribe") {
      const elResp = await fetch(`${env.ELEVENLABS_BASE_URL}/v1/speech-to-text`, {
        method: "POST",
        headers: {
          "xi-api-key": env.ELEVENLABS_API_KEY,
          "Content-Type": request.headers.get("Content-Type") || "multipart/form-data",
        },
        body: request.body,
      });
      return new Response(elResp.body, {
        status: elResp.status,
        headers: { "Content-Type": "application/json" },
      });
    }

    return json({ error: "Not found" }, 404);
  },

  // Hourly cron job: purge temporary uploaded references older than 24 hours from R2.
  async scheduled(_event: ScheduledEvent, env: Env): Promise<void> {
    const cutoffMs = Date.now() - 24 * 60 * 60 * 1000;
    const listed = await env.REFS_BUCKET.list({ prefix: "refs/" });
    const expiredKeys = listed.objects
      .filter((obj) => obj.uploaded.getTime() < cutoffMs)
      .map((obj) => obj.key);
    if (expiredKeys.length > 0) {
      await env.REFS_BUCKET.delete(expiredKeys);
    }
  },
};
