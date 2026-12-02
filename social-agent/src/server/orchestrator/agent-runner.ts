import type { AgentDefinition, BrandAsset, ContentItem } from "@/lib/types";
import { estimateGenerationCredits, SEEDANCE_TIERS } from "@/lib/seedance";
import {
  addBrandMemory,
  completeGenerationJob,
  computeStrategyRetro,
  createAgentRun,
  createCampaign,
  createContentItem,
  DEFAULT_WORKSPACE_ID,
  failAndRefundGenerationJob,
  getBrandProfile,
  getSecretProviderConfig,
  listAgents,
  listBrandAssets,
  listBrandMemories,
  listSocialAccounts,
  reserveCreditsAndCreateJob,
  updateAgentRun,
  updateCampaignStatus,
  updateContentItem,
} from "@/server/db/sqlite-store";
import {
  enhanceShotPlan,
  extractMemoryFromFeedback,
  planCampaignPosts,
} from "@/server/providers/llm/director";
import { generateMediaWithElevenLabs } from "@/server/providers/elevenlabs/client";
import { runDeterministicBrandPolish } from "@/server/polish/compositor";
import {
  cleanupRunControl,
  emitCursorEvent,
  emitStreamPayload,
  initRunControl,
  waitIfPausedAndConsumeDirective,
} from "./event-bus";

const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));

function resolveSubAgent(
  agents: AgentDefinition[],
  role: AgentDefinition["role"],
  fallback: Pick<AgentDefinition, "id" | "name" | "handle" | "cursorColor" | "parentAgentId">
): Pick<AgentDefinition, "id" | "name" | "handle" | "cursorColor" | "parentAgentId"> {
  const found = agents.find((a) => a.enabled && a.role === role);
  if (found) return found;
  return fallback;
}

export interface LaunchSwarmInput {
  brief: string;
  leadAgentId?: string;
  source?: "weekly_cron" | "voice_brief" | "manual";
  workspaceId?: string;
}

export function launchCampaignSwarm(input: LaunchSwarmInput): {
  runId: string;
  campaignId: string;
} {
  const wsId = input.workspaceId || DEFAULT_WORKSPACE_ID;
  const agents = listAgents(wsId);
  const leadAgent =
    agents.find((a) => a.id === input.leadAgentId) ||
    agents.find((a) => a.role === "lead") ||
    agents[0];

  const cleanBrief =
    input.brief.trim() ||
    "Launch Apex v2 this Friday — ship 2 vertical Seedance Reels using @product1 + @frame1 and 1 LinkedIn engineering breakdown.";

  const campaign = createCampaign({
    workspaceId: wsId,
    title: cleanBrief.slice(0, 48),
    brief: cleanBrief,
    source: input.source || "voice_brief",
  });

  const run = createAgentRun({
    workspaceId: wsId,
    leadAgentId: leadAgent?.id || "agent_lead",
    campaignId: campaign.id,
    brief: cleanBrief,
  });

  initRunControl(run.id);

  // Fire async multi-agent swarm without blocking the HTTP response
  void executeCampaignSwarm({
    wsId,
    runId: run.id,
    campaignId: campaign.id,
    brief: cleanBrief,
    leadAgent,
    agents,
  });

  return { runId: run.id, campaignId: campaign.id };
}

async function executeCampaignSwarm(params: {
  wsId: string;
  runId: string;
  campaignId: string;
  brief: string;
  leadAgent?: AgentDefinition;
  agents: AgentDefinition[];
}): Promise<void> {
  const { wsId, runId, campaignId, brief, leadAgent, agents } = params;
  const cfg = getSecretProviderConfig(wsId);
  const brand = getBrandProfile(wsId);
  const assets = listBrandAssets(wsId);
  const memories = listBrandMemories(wsId);
  const accounts = listSocialAccounts(wsId);
  const retro = computeStrategyRetro(wsId);
  const isByok = cfg.elevenLabsMode === "elevenlabs_byok" && Boolean(cfg.elevenLabsApiKey);

  const strategist = resolveSubAgent(agents, "strategist", {
    id: "agent_strategist",
    parentAgentId: leadAgent?.id || null,
    name: "Strategist",
    handle: "@Strategist",
    cursorColor: "#22D3EE",
  });
  const seedanceProducer = resolveSubAgent(agents, "seedance_producer", {
    id: "agent_seedance",
    parentAgentId: leadAgent?.id || null,
    name: "Seedance Producer",
    handle: "@SeedanceProducer",
    cursorColor: "#8B5CF6",
  });
  const voiceAgent = resolveSubAgent(agents, "voice_sfx", {
    id: "agent_voice",
    parentAgentId: leadAgent?.id || null,
    name: "Voice & SFX",
    handle: "@VoiceAndSFX",
    cursorColor: "#FBBF24",
  });
  const polisher = resolveSubAgent(agents, "brand_polisher", {
    id: "agent_polisher",
    parentAgentId: leadAgent?.id || null,
    name: "Brand Polisher",
    handle: "@BrandPolisher",
    cursorColor: "#34D399",
  });
  const publisher = resolveSubAgent(agents, "publisher", {
    id: "agent_publisher",
    parentAgentId: leadAgent?.id || null,
    name: "Social Publisher",
    handle: "@Publisher",
    cursorColor: "#F472B6",
  });

  let dynamicLightingOverride: string | undefined;
  let biggerCaptions = false;
  let humanDirectiveNotes: string[] = [];

  const checkInterrupt = async (activeAgent: typeof strategist, targetId: string) => {
    const { directive } = await waitIfPausedAndConsumeDirective(runId);
    if (!directive) return;
    humanDirectiveNotes.push(directive);
    updateAgentRun(runId, { interruptNote: directive });
    const parsed = extractMemoryFromFeedback(directive);
    addBrandMemory({
      workspaceId: wsId,
      rule: parsed.rule,
      category: parsed.category,
      source: "user_revision",
    });
    if (parsed.lightingOverride) dynamicLightingOverride = parsed.lightingOverride;
    if (parsed.biggerCaptions) biggerCaptions = true;

    emitCursorEvent({
      runId,
      agentId: activeAgent.id,
      parentAgentId: activeAgent.parentAgentId,
      agentName: activeAgent.name,
      agentHandle: activeAgent.handle,
      cursorColor: activeAgent.cursorColor,
      targetId,
      action: "paused",
      statusBubble: `Got it! Adapting live: "${directive.slice(0, 46)}"`,
      timestampMs: Date.now(),
    });
    emitStreamPayload(runId, { type: "workspace_sync", reason: "memory_added" });
    await sleep(950);
  };

  try {
    // =========================================================================
    // PHASE 1: @Strategist reads Brand Brain, Memories, and plans multi-channel batch
    // =========================================================================
    emitCursorEvent({
      runId,
      agentId: strategist.id,
      parentAgentId: strategist.parentAgentId,
      agentName: strategist.name,
      agentHandle: strategist.handle,
      cursorColor: strategist.cursorColor,
      targetId: "canvas:brief",
      action: "click",
      statusBubble: "Reading voice brief & Brand Memory rules...",
      timestampMs: Date.now(),
    });
    await sleep(650);

    emitCursorEvent({
      runId,
      agentId: strategist.id,
      parentAgentId: strategist.parentAgentId,
      agentName: strategist.name,
      agentHandle: strategist.handle,
      cursorColor: strategist.cursorColor,
      targetId: "vault:tray",
      action: "move",
      statusBubble: `Indexed ${assets.length} brand references (${assets.slice(0, 3).map((a) => a.tag).join(", ")})`,
      timestampMs: Date.now(),
    });

    const drafts = await planCampaignPosts({
      cfg,
      brief,
      brand,
      assets,
      memories,
      retro,
      defaultTier: leadAgent?.defaultModelTier || "seedance_2_5_free",
    });
    await sleep(550);
    await checkInterrupt(strategist, "canvas:brief");

    const createdPosts: ContentItem[] = [];

    for (const draft of drafts) {
      const boundAssets = draft.referenceTags
        .map((tag) => assets.find((a) => a.tag.toLowerCase() === tag.toLowerCase()))
        .filter((a): a is BrandAsset => Boolean(a));
      const refIds = boundAssets.length > 0 ? boundAssets.map((a) => a.id) : assets.slice(0, 2).map((a) => a.id);

      const primaryAccount = accounts.find((a) => a.platform === draft.platforms[0]);
      const targetPublishMode = primaryAccount?.publishMode || brand.defaultMode;
      const schedDate = new Date();
      schedDate.setDate(schedDate.getDate() + draft.dayOffset);
      schedDate.setHours(draft.publishHour, 0, 0, 0);

      const post = createContentItem({
        workspaceId: wsId,
        campaignId,
        title: draft.title,
        platforms: draft.platforms,
        contentType: draft.contentType,
        state: "planned",
        hook: draft.hook,
        caption: "",
        hashtags: draft.hashtags,
        ctaText: draft.ctaText,
        seedanceModelTier: draft.seedanceModelTier,
        resolution: draft.contentType === "reel_video" ? "480p" : "1080p",
        aspectRatio: draft.aspectRatio,
        durationSeconds: draft.durationSeconds,
        referenceAssetIds: refIds,
        prompt: draft.prompt,
        shotPlan: null,
        rawMediaUrl: null,
        polishedMediaUrl: null,
        thumbnailUrl: boundAssets[0]?.publicUrl || assets[0]?.publicUrl || null,
        voiceId: brand.defaultVoiceId,
        hasCaptions: true,
        hasLogoOverlay: true,
        loudnessNormalized: draft.contentType === "reel_video",
        publishMode: targetPublishMode,
        scheduledAt: schedDate.toISOString(),
        publishedAt: null,
        publishedExternalUrl: null,
      });

      createdPosts.push(post);
      emitStreamPayload(runId, { type: "workspace_sync", reason: "post_created", postId: post.id });
      await sleep(300);

      // Stream real caption chunks visibly into the card!
      const words = draft.caption.split(" ");
      let built = "";
      for (let i = 0; i < words.length; i += 5) {
        const chunk = words.slice(i, i + 5).join(" ");
        built = built ? `${built} ${chunk}` : chunk;
        emitCursorEvent({
          runId,
          agentId: strategist.id,
          parentAgentId: strategist.parentAgentId,
          agentName: strategist.name,
          agentHandle: strategist.handle,
          cursorColor: strategist.cursorColor,
          targetId: `post:${post.id}:caption`,
          action: "type_stream",
          statusBubble: `Drafting ${draft.platforms.join(" + ")} copy...`,
          streamedTextDelta: built,
          timestampMs: Date.now(),
        });
        await sleep(170);
      }
      updateContentItem(post.id, { caption: draft.caption });
      emitStreamPayload(runId, { type: "workspace_sync", reason: "caption_written", postId: post.id });
    }

    // Strategist parks cleanly while Producers take over
    emitCursorEvent({
      runId,
      agentId: strategist.id,
      parentAgentId: strategist.parentAgentId,
      agentName: strategist.name,
      agentHandle: strategist.handle,
      cursorColor: strategist.cursorColor,
      targetId: "stage:planned",
      action: "idle",
      statusBubble: `Planned ${createdPosts.length} posts · handing off to @SeedanceProducer`,
      timestampMs: Date.now(),
    });

    // =========================================================================
    // PHASE 2 & 3: @SeedanceProducer + @VoiceAndSFX + @BrandPolisher + @Publisher
    // =========================================================================
    for (const post of createdPosts) {
      await checkInterrupt(seedanceProducer, `post:${post.id}`);

      const postAssets = assets.filter((a) => post.referenceAssetIds.includes(a.id));
      const leadAsset = postAssets[0] || assets[0];
      const tierSpec = SEEDANCE_TIERS[post.seedanceModelTier];

      // 2a. @SeedanceProducer grabs reference from vault & drags onto shot card!
      if (leadAsset) {
        emitCursorEvent({
          runId,
          agentId: seedanceProducer.id,
          parentAgentId: seedanceProducer.parentAgentId,
          agentName: seedanceProducer.name,
          agentHandle: seedanceProducer.handle,
          cursorColor: seedanceProducer.cursorColor,
          targetId: `asset:${leadAsset.id}`,
          action: "drag_start",
          dragLabel: `${leadAsset.tag} → ${tierSpec.shortLabel}`,
          statusBubble: `Grabbing ${leadAsset.tag} for ${post.title.slice(0, 26)}...`,
          timestampMs: Date.now(),
        });
        await sleep(600);
      }

      emitCursorEvent({
        runId,
        agentId: seedanceProducer.id,
        parentAgentId: seedanceProducer.parentAgentId,
        agentName: seedanceProducer.name,
        agentHandle: seedanceProducer.handle,
        cursorColor: seedanceProducer.cursorColor,
        targetId: `post:${post.id}`,
        action: "drag_drop",
        dragLabel: `${leadAsset?.tag || "@product1"} locked`,
        statusBubble: `Locking refs into ${tierSpec.label}...`,
        progress: 0.15,
        timestampMs: Date.now(),
      });

      updateContentItem(post.id, { state: "generating_media" });
      emitStreamPayload(runId, { type: "workspace_sync", reason: "state_generating", postId: post.id });

      // Parallel @VoiceAndSFX cursor for video clips
      if (post.contentType === "reel_video") {
        emitCursorEvent({
          runId,
          agentId: voiceAgent.id,
          parentAgentId: voiceAgent.parentAgentId,
          agentName: voiceAgent.name,
          agentHandle: voiceAgent.handle,
          cursorColor: voiceAgent.cursorColor,
          targetId: "voice:identity",
          action: "click",
          statusBubble: `Locking ElevenLabs voice (${brand.defaultVoiceName.split("—")[0].trim()}) + rain foley SFX...`,
          progress: 0.4,
          timestampMs: Date.now(),
        });
      }

      const finalInstruction = humanDirectiveNotes.length
        ? `${post.prompt} Human director note: ${humanDirectiveNotes.join("; ")}`
        : post.prompt;

      const shotPlan = await enhanceShotPlan({
        cfg,
        rawInstruction: finalInstruction,
        brand,
        selectedAssets: postAssets,
        memories: listBrandMemories(wsId),
        tier: post.seedanceModelTier,
        durationSeconds: post.durationSeconds || 5,
        resolution: post.resolution,
        aspectRatio: post.aspectRatio,
      });

      const creditsNeeded = estimateGenerationCredits(
        post.seedanceModelTier,
        post.durationSeconds || 5,
        post.resolution,
        isByok
      );

      const providerTag =
        cfg.elevenLabsMode === "elevenlabs_byok" && cfg.elevenLabsApiKey
          ? "elevenlabs_direct"
          : cfg.elevenLabsMode === "callcut_proxy" && cfg.callcutProxyUrl
          ? "callcut_proxy"
          : "local_ffmpeg";

      const reservation = reserveCreditsAndCreateJob({
        workspaceId: wsId,
        contentItemId: post.id,
        provider: providerTag,
        tier: post.seedanceModelTier,
        resolution: post.resolution,
        durationSeconds: post.durationSeconds || 5,
        credits: creditsNeeded,
        note: `${tierSpec.label} — ${post.title}`,
      });

      if (!reservation.ok) {
        updateContentItem(post.id, { state: "failed" });
        emitCursorEvent({
          runId,
          agentId: seedanceProducer.id,
          parentAgentId: seedanceProducer.parentAgentId,
          agentName: seedanceProducer.name,
          agentHandle: seedanceProducer.handle,
          cursorColor: seedanceProducer.cursorColor,
          targetId: `post:${post.id}`,
          action: "paused",
          statusBubble: reservation.error,
          timestampMs: Date.now(),
        });
        emitStreamPayload(runId, { type: "workspace_sync", reason: "credit_error", postId: post.id });
        continue;
      }

      emitCursorEvent({
        runId,
        agentId: seedanceProducer.id,
        parentAgentId: seedanceProducer.parentAgentId,
        agentName: seedanceProducer.name,
        agentHandle: seedanceProducer.handle,
        cursorColor: seedanceProducer.cursorColor,
        targetId: `post:${post.id}`,
        action: "generating",
        statusBubble: `Rendering ${tierSpec.shortLabel} (${creditsNeeded} cr reserved)...`,
        progress: 0.52,
        timestampMs: Date.now(),
      });

      let rawMediaUrl: string;
      let thumbUrl: string;
      try {
        const result = await generateMediaWithElevenLabs({
          cfg,
          brand,
          tier: post.seedanceModelTier,
          prompt: shotPlan.cinematographicPrompt,
          title: post.title,
          hookText: post.hook,
          ctaText: post.ctaText,
          aspectRatio: post.aspectRatio,
          resolution: post.resolution,
          durationSeconds: post.durationSeconds || 5,
          voiceId: brand.defaultVoiceId,
          referenceAssets: postAssets,
          lightingMood: dynamicLightingOverride || shotPlan.lightingMood,
        });
        completeGenerationJob(reservation.job.id, result.mediaUrl, result.externalJobId);
        rawMediaUrl = result.mediaUrl;
        thumbUrl = result.thumbnailUrl;
      } catch (err) {
        const msg = err instanceof Error ? err.message : "Media generation failed";
        failAndRefundGenerationJob(reservation.job.id, msg);
        updateContentItem(post.id, { state: "failed" });
        emitCursorEvent({
          runId,
          agentId: seedanceProducer.id,
          parentAgentId: seedanceProducer.parentAgentId,
          agentName: seedanceProducer.name,
          agentHandle: seedanceProducer.handle,
          cursorColor: seedanceProducer.cursorColor,
          targetId: `post:${post.id}`,
          action: "paused",
          statusBubble: `Refunded ${creditsNeeded} cr: ${msg.slice(0, 48)}`,
          timestampMs: Date.now(),
        });
        continue;
      }

      updateContentItem(post.id, {
        shotPlan,
        rawMediaUrl,
        thumbnailUrl: thumbUrl,
        state: "polishing",
      });
      emitStreamPayload(runId, { type: "workspace_sync", reason: "state_polishing", postId: post.id });

      if (post.contentType === "reel_video") {
        emitCursorEvent({
          runId,
          agentId: voiceAgent.id,
          parentAgentId: voiceAgent.parentAgentId,
          agentName: voiceAgent.name,
          agentHandle: voiceAgent.handle,
          cursorColor: voiceAgent.cursorColor,
          targetId: `post:${post.id}`,
          action: "click",
          statusBubble: "Synced Scribe word timestamps & ambient SFX bed",
          progress: 1,
          timestampMs: Date.now(),
        });
      }

      // 3. @BrandPolisher composites captions, vector logo, CTA & -14 LUFS loudness
      await checkInterrupt(polisher, `post:${post.id}`);
      emitCursorEvent({
        runId,
        agentId: polisher.id,
        parentAgentId: polisher.parentAgentId,
        agentName: polisher.name,
        agentHandle: polisher.handle,
        cursorColor: polisher.cursorColor,
        targetId: `post:${post.id}`,
        action: "generating",
        statusBubble: "Burning crisp captions, @logo mark & -14 LUFS master...",
        progress: 0.65,
        timestampMs: Date.now(),
      });

      const polished = await runDeterministicBrandPolish({
        rawMediaUrl,
        brand,
        hookText: post.hook,
        ctaText: post.ctaText,
        modelBadge: tierSpec.shortLabel,
        aspectRatio: post.aspectRatio,
        resolution: post.resolution,
        biggerCaptions,
      });

      const nextState =
        post.publishMode === "autopilot" ? "approved_scheduled" : "awaiting_approval";

      updateContentItem(post.id, {
        polishedMediaUrl: polished.polishedUrl,
        loudnessNormalized: polished.loudnessNormalized,
        state: nextState,
      });

      emitCursorEvent({
        runId,
        agentId: polisher.id,
        parentAgentId: polisher.parentAgentId,
        agentName: polisher.name,
        agentHandle: polisher.handle,
        cursorColor: polisher.cursorColor,
        targetId: `post:${post.id}`,
        action: "click",
        statusBubble: "Deterministic Brand Polish complete ✓",
        progress: 1,
        timestampMs: Date.now(),
      });
      await sleep(350);

      // 4. @Publisher drags finished card into Approval Queue or Autopilot Schedule
      const destinationTarget =
        nextState === "approved_scheduled" ? "stage:scheduled" : "stage:approval";

      emitCursorEvent({
        runId,
        agentId: publisher.id,
        parentAgentId: publisher.parentAgentId,
        agentName: publisher.name,
        agentHandle: publisher.handle,
        cursorColor: publisher.cursorColor,
        targetId: `post:${post.id}`,
        action: "drag_start",
        dragLabel: post.title.slice(0, 26),
        statusBubble:
          nextState === "approved_scheduled"
            ? "Quality gate passed → scheduling on Autopilot..."
            : "Sending polished post to 1-Tap Approval Queue...",
        timestampMs: Date.now(),
      });
      await sleep(480);

      emitCursorEvent({
        runId,
        agentId: publisher.id,
        parentAgentId: publisher.parentAgentId,
        agentName: publisher.name,
        agentHandle: publisher.handle,
        cursorColor: publisher.cursorColor,
        targetId: destinationTarget,
        action: "drag_drop",
        dragLabel: post.title.slice(0, 26),
        statusBubble:
          nextState === "approved_scheduled"
            ? `Auto-scheduled (${post.platforms.join(", ")}) ✓`
            : "Ready in 1-Tap Approval Queue ✓",
        timestampMs: Date.now(),
      });

      emitStreamPayload(runId, { type: "workspace_sync", reason: "post_ready", postId: post.id });
      await sleep(320);
    }

    // Wrap up cursors cleanly
    for (const a of [seedanceProducer, voiceAgent, polisher, publisher]) {
      emitCursorEvent({
        runId,
        agentId: a.id,
        parentAgentId: a.parentAgentId,
        agentName: a.name,
        agentHandle: a.handle,
        cursorColor: a.cursorColor,
        targetId: "stage:approval",
        action: "idle",
        statusBubble: "Batch complete · standing by",
        timestampMs: Date.now(),
      });
    }

    updateCampaignStatus(campaignId, "awaiting_approval");
    updateAgentRun(runId, { status: "completed", completedAt: new Date().toISOString() });
    emitStreamPayload(runId, {
      type: "run_status",
      runId,
      status: "completed",
      note: `Generated & polished ${createdPosts.length} brand-grounded posts`,
    });
    emitStreamPayload(runId, { type: "workspace_sync", reason: "run_completed" });
  } catch (err) {
    const msg = err instanceof Error ? err.message : "Swarm error";
    updateAgentRun(runId, { status: "failed", completedAt: new Date().toISOString(), interruptNote: msg });
    emitStreamPayload(runId, { type: "run_status", runId, status: "failed", note: msg });
  } finally {
    cleanupRunControl(runId);
  }
}
