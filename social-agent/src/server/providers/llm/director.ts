import type {
  AspectRatio,
  BrandAsset,
  BrandMemory,
  BrandProfile,
  ContentType,
  SeedanceModelTier,
  ShotPlan,
  SocialPlatform,
  StrategyRetro,
  VideoResolution,
} from "@/lib/types";
import { estimateGenerationCredits, SEEDANCE_TIERS } from "@/lib/seedance";
import type { SecretProviderConfig } from "@/server/db/sqlite-store";

export interface PlannedPostDraft {
  title: string;
  platforms: SocialPlatform[];
  contentType: ContentType;
  hook: string;
  caption: string;
  hashtags: string[];
  ctaText: string;
  seedanceModelTier: SeedanceModelTier;
  aspectRatio: AspectRatio;
  durationSeconds: number;
  referenceTags: string[];
  prompt: string;
  dayOffset: number;
  publishHour: number;
}

/**
 * Provider-agnostic text completion helper supporting Gemini, Anthropic Claude,
 * OpenAI, and an instant deterministic local fallback when no LLM key is set.
 */
async function callConfiguredLLM(
  cfg: SecretProviderConfig,
  systemPrompt: string,
  userPrompt: string
): Promise<string | null> {
  if (cfg.llmProvider === "local" || !cfg.llmApiKey) return null;

  try {
    if (cfg.llmProvider === "gemini") {
      const model = cfg.llmModel || "gemini-2.5-flash";
      const resp = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
          model
        )}:generateContent?key=${encodeURIComponent(cfg.llmApiKey)}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            system_instruction: { parts: [{ text: systemPrompt }] },
            contents: [{ role: "user", parts: [{ text: userPrompt }] }],
            generationConfig: {
              temperature: 0.4,
              responseMimeType: "application/json",
            },
          }),
        }
      );
      if (!resp.ok) return null;
      const data = (await resp.json()) as {
        candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
      };
      return data.candidates?.[0]?.content?.parts?.[0]?.text ?? null;
    }

    if (cfg.llmProvider === "anthropic") {
      const model = cfg.llmModel || "claude-sonnet-4-20250514";
      const resp = await fetch("https://api.anthropic.com/v1/messages", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-api-key": cfg.llmApiKey,
          "anthropic-version": "2023-06-01",
        },
        body: JSON.stringify({
          model,
          max_tokens: 1400,
          system: systemPrompt,
          messages: [{ role: "user", content: userPrompt }],
        }),
      });
      if (!resp.ok) return null;
      const data = (await resp.json()) as {
        content?: Array<{ type: string; text?: string }>;
      };
      return data.content?.find((b) => b.type === "text")?.text ?? null;
    }

    if (cfg.llmProvider === "openai") {
      const model = cfg.llmModel || "gpt-4o-mini";
      const resp = await fetch("https://api.openai.com/v1/chat/completions", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${cfg.llmApiKey}`,
        },
        body: JSON.stringify({
          model,
          response_format: { type: "json_object" },
          messages: [
            { role: "system", content: systemPrompt },
            { role: "user", content: userPrompt },
          ],
        }),
      });
      if (!resp.ok) return null;
      const data = (await resp.json()) as {
        choices?: Array<{ message?: { content?: string } }>;
      };
      return data.choices?.[0]?.message?.content ?? null;
    }
  } catch {
    return null;
  }
  return null;
}

function extractJsonBlock<T>(raw: string | null): T | null {
  if (!raw) return null;
  try {
    const cleaned = raw
      .replace(/^```json\s*/i, "")
      .replace(/^```\s*/i, "")
      .replace(/```$/i, "")
      .trim();
    return JSON.parse(cleaned) as T;
  } catch {
    const start = raw.indexOf("{");
    const end = raw.lastIndexOf("}");
    if (start >= 0 && end > start) {
      try {
        return JSON.parse(raw.slice(start, end + 1)) as T;
      } catch {
        return null;
      }
    }
    return null;
  }
}

export async function enhanceShotPlan(params: {
  cfg: SecretProviderConfig;
  rawInstruction: string;
  brand: BrandProfile;
  selectedAssets: BrandAsset[];
  memories: BrandMemory[];
  tier: SeedanceModelTier;
  durationSeconds: number;
  resolution: VideoResolution;
  aspectRatio: AspectRatio;
  cameraPreset?: string;
}): Promise<ShotPlan> {
  const isByok = params.cfg.elevenLabsMode === "elevenlabs_byok" && Boolean(params.cfg.elevenLabsApiKey);
  const estimatedCredits = estimateGenerationCredits(
    params.tier,
    params.durationSeconds,
    params.resolution,
    isByok
  );
  const boundTags = params.selectedAssets.map((a) => a.tag);
  const tierSpec = SEEDANCE_TIERS[params.tier];

  const systemPrompt = `You are Callcut's cinematographic AI Prompt Director for ElevenLabs Seedance 2.5 / 2.0 video generation.
Return STRICT JSON with keys: cinematographicPrompt, hookText, voiceoverScript, sfxPrompt, ctaText, cameraMove, lightingMood.`;

  const userPrompt = JSON.stringify({
    brand: { name: params.brand.name, tone: params.brand.tone, audience: params.brand.audience },
    model: tierSpec.label,
    aspectRatio: params.aspectRatio,
    durationSeconds: params.durationSeconds,
    cameraPreset: params.cameraPreset || "auto",
    references: params.selectedAssets.map((a) => ({ tag: a.tag, role: a.role, summary: a.visionSummary })),
    brandMemories: params.memories.map((m) => m.rule),
    rawInstruction: params.rawInstruction,
  });

  const llmText = await callConfiguredLLM(params.cfg, systemPrompt, userPrompt);
  const parsed = extractJsonBlock<Partial<ShotPlan>>(llmText);
  if (parsed?.cinematographicPrompt) {
    return {
      cinematographicPrompt: parsed.cinematographicPrompt,
      hookText: parsed.hookText || buildLocalHook(params.rawInstruction, params.brand),
      voiceoverScript: parsed.voiceoverScript || parsed.hookText || params.rawInstruction,
      sfxPrompt: parsed.sfxPrompt || "Atmospheric cinematic foley, crisp tactile sound design",
      ctaText: parsed.ctaText || `Explore ${params.brand.name}`,
      cameraMove: parsed.cameraMove || params.cameraPreset || "Slow Dolly In",
      lightingMood: parsed.lightingMood || "High-Contrast Studio Noir",
      boundTags,
      estimatedCredits,
    };
  }

  // Intelligent deterministic local cinematographic director
  const lower = params.rawInstruction.toLowerCase();
  const cameraMove =
    params.cameraPreset ||
    (lower.includes("spin") || lower.includes("orbit")
      ? "Product Hero Orbit"
      : lower.includes("handheld") || lower.includes("documentary")
      ? "Handheld Documentary"
      : lower.includes("morph") || lower.includes("transition")
      ? "First → Last Morph"
      : "Slow Dolly In");

  const lightingMood = lower.includes("warm") || lower.includes("golden")
    ? "Warm Amber Golden Hour"
    : lower.includes("neon") || lower.includes("night") || lower.includes("rain")
    ? "Wet Neon Midnight Noir"
    : lower.includes("clean") || lower.includes("studio")
    ? "Crisp Editorial Keylight"
    : "Cinematic High-Contrast Rim Light";

  const startRef = params.selectedAssets.find((a) => a.role === "start_frame");
  const endRef = params.selectedAssets.find((a) => a.role === "end_frame");
  const subjectRef = params.selectedAssets.find((a) => a.role === "product" || a.role === "founder");

  const refLead = [
    startRef ? `Opening locked to ${startRef.tag} (${startRef.visionSummary})` : null,
    subjectRef ? `anchoring hero subject identity to ${subjectRef.tag}` : null,
    endRef ? `smoothly interpolating into final pose ${endRef.tag}` : null,
  ]
    .filter(Boolean)
    .join(", ");

  const memoryCue = params.memories[0] ? ` Brand constraint applied: ${params.memories[0].rule}` : "";

  const cinematographicPrompt = [
    `${cameraMove} (${params.aspectRatio}, ${params.durationSeconds}s, ${tierSpec.shortLabel}).`,
    refLead ? `${refLead}.` : "",
    `${params.rawInstruction.trim()}.`,
    `Lighting: ${lightingMood} with ${params.brand.accentColor} subtle specular reflections, shallow depth-of-field, zero text distortion.${memoryCue}`,
  ]
    .filter(Boolean)
    .join(" ");

  const hookText = buildLocalHook(params.rawInstruction, params.brand);
  const sfxPrompt = lower.includes("rain") || lower.includes("night")
    ? "Wet asphalt rain ambience, crisp kinetic motion whoosh, warm sub-bass swell"
    : lower.includes("product") || lower.includes("sneaker")
    ? "Tactile studio product reveal click, subtle carbon resonance, clean bass pulse"
    : "Modern cinematic tension riser, tactile foley transition, clean -14 LUFS master";

  return {
    cinematographicPrompt,
    hookText,
    voiceoverScript: `${hookText} Built by ${params.brand.name}.`,
    sfxPrompt,
    ctaText: `Discover ${params.brand.name} →`,
    cameraMove,
    lightingMood,
    boundTags,
    estimatedCredits,
  };
}

function buildLocalHook(raw: string, brand: BrandProfile): string {
  const trimmed = raw.trim();
  if (!trimmed) return `${brand.name} — engineered to move differently.`;
  const firstClause = trimmed.split(/[.!?]/)[0]?.trim() || trimmed;
  if (firstClause.length <= 64) {
    return firstClause.charAt(0).toUpperCase() + firstClause.slice(1);
  }
  return `${firstClause.slice(0, 58).trim()}...`;
}

export async function planCampaignPosts(params: {
  cfg: SecretProviderConfig;
  brief: string;
  brand: BrandProfile;
  assets: BrandAsset[];
  memories: BrandMemory[];
  retro: StrategyRetro;
  defaultTier: SeedanceModelTier;
}): Promise<PlannedPostDraft[]> {
  const systemPrompt = `You are @Strategist inside Callcut Social Agent.
Break the user's campaign brief into 3 high-converting multi-platform social posts (a smart mix of Seedance vertical videos + 1 branded static/carousel post).
Return STRICT JSON: { "posts": [ { "title", "platforms", "contentType", "hook", "caption", "hashtags", "ctaText", "seedanceModelTier", "aspectRatio", "durationSeconds", "referenceTags", "prompt", "dayOffset", "publishHour" } ] }.
Allowed platforms: instagram, tiktok, youtube_shorts, linkedin, x.
Allowed contentType: reel_video, static_image, carousel.
Allowed seedanceModelTier: seedance_2_5_free, seedance_2_0_free, ai_image.`;

  const llmRaw = await callConfiguredLLM(
    params.cfg,
    systemPrompt,
    JSON.stringify({
      brief: params.brief,
      brand: params.brand,
      availableAssets: params.assets.map((a) => ({ tag: a.tag, role: a.role, summary: a.visionSummary })),
      memories: params.memories.map((m) => m.rule),
      retro: params.retro,
    })
  );

  const parsed = extractJsonBlock<{ posts?: PlannedPostDraft[] }>(llmRaw);
  if (parsed?.posts && parsed.posts.length > 0) {
    return parsed.posts.slice(0, 4);
  }

  // Smart deterministic Strategist fallback grounded in uploaded brand assets & memories
  const productTag = params.assets.find((a) => a.role === "product")?.tag || params.assets[0]?.tag || "@product1";
  const frameTag = params.assets.find((a) => a.role === "start_frame")?.tag || productTag;
  const founderTag = params.assets.find((a) => a.role === "founder")?.tag || productTag;
  const logoTag = params.assets.find((a) => a.role === "logo")?.tag;
  const shortBrief = params.brief.trim() || `${params.brand.name} weekly drop`;
  const cleanTopic = shortBrief.replace(/\s+/g, " ").slice(0, 54);
  const brandSlug = `#${params.brand.name.replace(/[^a-zA-Z0-9]/g, "")}`;

  return [
    {
      title: `Hero Launch Reel — ${cleanTopic.slice(0, 34)}`,
      platforms: ["instagram", "tiktok"],
      contentType: "reel_video",
      hook: `Stop scrolling: ${params.brand.name} just changed the game.`,
      caption: `${shortBrief}\n\nGrounded in our real ${productTag} studio frames, polished with crisp word-synced captions and native SFX.`,
      hashtags: [brandSlug, "#LaunchWeek", "#ShortForm", "#BuiltDifferent"],
      ctaText: `Link in bio · ${params.brand.name}`,
      seedanceModelTier: params.defaultTier === "ai_image" ? "seedance_2_5_free" : params.defaultTier,
      aspectRatio: "9:16",
      durationSeconds: 5,
      referenceTags: [frameTag, productTag, ...(logoTag ? [logoTag] : [])],
      prompt: `Start on ${frameTag}, slow cinematic dolly push-in into ${productTag} hero reveal inspired by: ${shortBrief}. Crisp rim lighting, wet reflections, dynamic motion in frame 1.`,
      dayOffset: 1,
      publishHour: 18,
    },
    {
      title: `Founder POV Short — Inside the Build`,
      platforms: ["tiktok", "youtube_shorts"],
      contentType: "reel_video",
      hook: `Here is the 15-second detail everyone missed about this drop.`,
      caption: `Direct from the studio: why we obsessed over every detail behind "${cleanTopic}". Voice-locked with ElevenLabs narration.`,
      hashtags: [brandSlug, "#FounderPOV", "#BehindTheScenes", "#Shorts"],
      ctaText: `Follow ${params.brand.name} for the drop`,
      seedanceModelTier: "seedance_2_0_free",
      aspectRatio: "9:16",
      durationSeconds: 5,
      referenceTags: [founderTag, productTag],
      prompt: `Handheld documentary push-in connecting ${founderTag} studio dispatch with tactile macro motion on ${productTag}. High-contrast moody key light.`,
      dayOffset: 2,
      publishHour: 19,
    },
    {
      title: `Editorial Breakdown — LinkedIn & X`,
      platforms: ["linkedin", "x"],
      contentType: "carousel",
      hook: `Most teams guess on launches. Here is the exact playbook behind ${params.brand.name}.`,
      caption: `${shortBrief}\n\nKey takeaways:\n• Real product grounding (${productTag}) beats generic stock every time\n• Deterministic caption & brand polish boosts 48h saves\n• Tight 2.5s visual hooks drive retention across every channel.`,
      hashtags: [brandSlug, "#Growth", "#ProductLaunch"],
      ctaText: `Read full breakdown at ${params.brand.websiteUrl.replace(/^https?:\/\//, "")}`,
      seedanceModelTier: "ai_image",
      aspectRatio: "4:5",
      durationSeconds: 0,
      referenceTags: [productTag, ...(logoTag ? [logoTag] : [])],
      prompt: `High-contrast dark obsidian editorial breakdown card featuring ${productTag} with sharp ${params.brand.accentColor} typography callouts and clean data metrics.`,
      dayOffset: 3,
      publishHour: 9,
    },
  ];
}

export function extractMemoryFromFeedback(feedback: string): {
  rule: string;
  category: BrandMemory["category"];
  lightingOverride?: string;
  hookTighter?: boolean;
  biggerCaptions?: boolean;
} {
  const lower = feedback.toLowerCase();
  let category: BrandMemory["category"] = "copy";
  if (lower.includes("hook") || lower.includes("shorter") || lower.includes("punch")) {
    category = "hook";
  } else if (lower.includes("caption") || lower.includes("subtitle") || lower.includes("font")) {
    category = "captions";
  } else if (lower.includes("light") || lower.includes("warm") || lower.includes("camera") || lower.includes("slow")) {
    category = "visual";
  } else if (lower.includes("music") || lower.includes("audio") || lower.includes("voice") || lower.includes("sfx")) {
    category = "audio";
  } else if (lower.includes("linkedin") || lower.includes("tiktok") || lower.includes("emoji")) {
    category = "platform";
  }

  const normalized = feedback.trim();
  const rule =
    normalized.length > 6
      ? `Creator preference: ${normalized.charAt(0).toUpperCase()}${normalized.slice(1)}`
      : "Keep hooks punchy and visual pacing crisp.";

  return {
    rule,
    category,
    lightingOverride: lower.includes("warm") ? "Warm Golden Cinematic Lighting" : undefined,
    hookTighter: lower.includes("hook") || lower.includes("shorter") || lower.includes("punch"),
    biggerCaptions: lower.includes("bigger caption") || lower.includes("larger caption"),
  };
}

export async function scrapeBrandFromWebsite(
  rawUrl: string,
  cfg: SecretProviderConfig
): Promise<Partial<BrandProfile>> {
  const normalizedUrl = rawUrl.startsWith("http") ? rawUrl : `https://${rawUrl}`;
  let pageTitle = "";
  let metaDescription = "";
  let bodySnippet = "";

  try {
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 4500);
    const resp = await fetch(normalizedUrl, {
      signal: controller.signal,
      headers: { "User-Agent": "CallcutSocialAgent/1.0" },
    });
    clearTimeout(timeout);
    if (resp.ok) {
      const html = await resp.text();
      pageTitle = html.match(/<title[^>]*>([^<]+)<\/title>/i)?.[1]?.trim() || "";
      metaDescription =
        html.match(/<meta[^>]+name=["']description["'][^>]+content=["']([^"']+)["']/i)?.[1]?.trim() ||
        html.match(/<meta[^>]+content=["']([^"']+)["'][^>]+name=["']description["']/i)?.[1]?.trim() ||
        "";
      bodySnippet = html
        .replace(/<script[\s\S]*?<\/script>/gi, " ")
        .replace(/<style[\s\S]*?<\/style>/gi, " ")
        .replace(/<[^>]+>/g, " ")
        .replace(/\s+/g, " ")
        .trim()
        .slice(0, 900);
    }
  } catch {
    // Offline/sandboxed fallback extracts intelligent profile from domain name
  }

  const hostname = (() => {
    try {
      return new URL(normalizedUrl).hostname.replace(/^www\./, "");
    } catch {
      return rawUrl.replace(/^https?:\/\//, "").split("/")[0] || "brand";
    }
  })();

  const inferredName =
    pageTitle.split(/[|\-–—]/)[0]?.trim() ||
    hostname
      .split(".")[0]
      .replace(/[-_]+/g, " ")
      .replace(/\b\w/g, (c) => c.toUpperCase());

  const llmRaw = await callConfiguredLLM(
    cfg,
    `Extract brand profile JSON from website metadata. Keys: name, tagline, audience, tone, contentPillars (array of 4 short strings), accentColor (hex).`,
    JSON.stringify({ url: normalizedUrl, pageTitle, metaDescription, bodySnippet })
  );
  const parsed = extractJsonBlock<Partial<BrandProfile>>(llmRaw);
  if (parsed?.name) {
    return {
      websiteUrl: normalizedUrl,
      name: parsed.name,
      tagline: parsed.tagline || metaDescription || `Modern category leader built at ${hostname}.`,
      audience: parsed.audience || "Founders, modern buyers, and social-first early adopters",
      tone: parsed.tone || "Crisp, high-conviction, visually driven, zero generic filler",
      contentPillars:
        parsed.contentPillars && parsed.contentPillars.length > 0
          ? parsed.contentPillars
          : ["Product Demos", "Customer Proof", "Founder Insights", "Behind the Scenes"],
      accentColor: parsed.accentColor || "#AEDB49",
    };
  }

  return {
    websiteUrl: normalizedUrl,
    name: inferredName,
    tagline:
      metaDescription ||
      `${inferredName} — high-craft products & stories built for modern social discovery.`,
    audience: `Design-conscious customers and followers discovering ${inferredName} via Reels, TikTok & LinkedIn`,
    tone: "Direct, kinetic, modern editorial with strong visual proof in the first 2 seconds",
    contentPillars: [
      `${inferredName} Product Craft`,
      "Customer Proof & Results",
      "Founder Build-in-Public",
      "Fast Visual How-Tos",
    ],
  };
}
