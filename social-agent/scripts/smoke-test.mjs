const BASE = "http://localhost:3000";

function assert(cond, msg) {
  if (!cond) throw new Error(`Assertion failed: ${msg}`);
}

async function run() {
  console.log("1. GET / (SSR HTML) & /approve/kinetix-hero-v2...");
  const homeResp = await fetch(`${BASE}/`);
  assert(homeResp.ok, `GET / returned ${homeResp.status}`);
  const homeHtml = await homeResp.text();
  assert(homeHtml.includes("Callcut Social Agent"), "SSR missing app title");

  const clientResp = await fetch(`${BASE}/approve/kinetix-hero-v2`);
  assert(clientResp.ok, `GET /approve/kinetix-hero-v2 returned ${clientResp.status}`);

  console.log("2. GET /api/workspace?hydrate=1 (hydrates real FFmpeg polished MP4s)...");
  const wsResp = await fetch(`${BASE}/api/workspace?hydrate=1`);
  assert(wsResp.ok, `/api/workspace failed: ${wsResp.status}`);
  const ws = await wsResp.json();
  assert(ws.assets.length >= 4, "Expected >=4 starter assets");
  assert(ws.agents.length >= 6, "Expected Lead + 5 sub-agents");
  const heroPost = ws.contentItems.find((i) => i.id === "post_hero_reel");
  assert(heroPost?.polishedMediaUrl?.endsWith(".mp4"), `Expected polished MP4 on hero post, got: ${heroPost?.polishedMediaUrl}`);

  console.log(`   ✓ Hero reel polished MP4 ready: ${heroPost.polishedMediaUrl}`);
  const mediaHead = await fetch(`${BASE}${heroPost.polishedMediaUrl}`, {
    headers: { Range: "bytes=0-1023" },
  });
  assert(mediaHead.status === 206, `Expected 206 Range video response, got ${mediaHead.status}`);
  assert(mediaHead.headers.get("content-type") === "video/mp4", "Expected video/mp4 content-type");
  console.log("   ✓ HTTP 206 video Range streaming verified");

  console.log("3. POST /api/studio/plan (Pre-flight AI Shot Plan Card)...");
  const planResp = await fetch(`${BASE}/api/studio/plan`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      instruction: "Start on @frame1 neon street, slow push-in onto @product1 sneaker, 5s vertical",
      tier: "seedance_2_5_free",
      durationSeconds: 5,
      resolution: "480p",
      aspectRatio: "9:16",
      referenceAssetIds: ["asset_frame1", "asset_product1"],
    }),
  });
  assert(planResp.ok, `/api/studio/plan failed: ${planResp.status}`);
  const { shotPlan } = await planResp.json();
  assert(shotPlan.estimatedCredits === 10, `Expected 10 cr estimate, got ${shotPlan.estimatedCredits}`);
  assert(shotPlan.boundTags.includes("@product1"), "Expected @product1 bound");
  console.log(`   ✓ Shot Plan directed (${shotPlan.estimatedCredits} cr, mood: ${shotPlan.lightingMood})`);

  console.log("4. POST /api/runs + SSE /api/runs/[id]/stream + Mid-Run Human Interrupt...");
  const launchResp = await fetch(`${BASE}/api/runs`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      brief: "Launch Apex v2 Friday — 2 vertical Seedance Reels using @product1 + @frame1 and 1 LinkedIn breakdown",
    }),
  });
  assert(launchResp.status === 201, `POST /api/runs failed: ${launchResp.status}`);
  const { runId } = await launchResp.json();

  // Trigger a live human takeover directive mid-run!
  setTimeout(() => {
    void fetch(`${BASE}/api/runs/${runId}/interrupt`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        action: "interrupt",
        directive: "@SeedanceProducer slow the camera and make the lighting warmer",
      }),
    });
  }, 1400);

  const sseResp = await fetch(`${BASE}/api/runs/${runId}/stream`);
  assert(sseResp.ok, `SSE stream failed: ${sseResp.status}`);
  const reader = sseResp.body.getReader();
  const decoder = new TextDecoder();
  let buffer = "";
  let cursorEvents = 0;
  let agentsSeen = new Set();
  let sawInterruptAck = false;
  let completed = false;

  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    buffer += decoder.decode(value, { stream: true });
    const parts = buffer.split("\n\n");
    buffer = parts.pop() || "";
    for (const part of parts) {
      if (!part.startsWith("data: ")) continue;
      const payload = JSON.parse(part.slice(6));
      if (payload.type === "cursor") {
        cursorEvents++;
        agentsSeen.add(payload.event.agentHandle || payload.event.agentName);
        if (payload.event.action === "paused") sawInterruptAck = true;
      }
      if (payload.type === "run_status" && payload.status === "completed") {
        completed = true;
      }
    }
  }
  assert(completed, "Swarm run did not complete");
  assert(cursorEvents >= 15, `Expected >=15 cursor events, got ${cursorEvents}`);
  assert(agentsSeen.size >= 4, `Expected >=4 distinct agent cursors, saw: ${[...agentsSeen].join(", ")}`);
  console.log(`   ✓ Swarm completed with ${cursorEvents} real SSE cursor events across [${[...agentsSeen].join(", ")}] (interrupt acknowledged: ${sawInterruptAck})`);

  console.log("5. Voice Revise + Brand Memory + Client Approval Link API...");
  const revResp = await fetch(`${BASE}/api/posts/post_hero_reel/action`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      action: "revise",
      feedback: "Shorter hook under 2 seconds and bigger captions",
    }),
  });
  assert(revResp.ok, `Revise failed: ${revResp.status}`);
  const revData = await revResp.json();
  assert(revData.savedMemory?.category === "hook", "Expected hook memory saved");

  const clientApiResp = await fetch(`${BASE}/api/approve/kinetix-hero-v2`);
  assert(clientApiResp.ok, `Client approval API failed: ${clientApiResp.status}`);
  const clientData = await clientApiResp.json();
  assert(clientData.item.id === "post_hero_reel", "Expected hero post from client token");

  console.log("6. Custom Sub-Agent Creation & Analytics Retro Sync...");
  const agentResp = await fetch(`${BASE}/api/agents`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      name: "Reels Hook Tester",
      handle: "@HookTester",
      parentAgentId: "agent_lead",
      role: "strategist",
      cursorColor: "#FB7185",
      systemPrompt: "A/B test first 2 seconds of every vertical video hook.",
    }),
  });
  assert(agentResp.status === 201, `Create agent failed: ${agentResp.status}`);
  const createdAgent = (await agentResp.json()).agent;
  // Clean up test agent so starter roster stays tidy
  await fetch(`${BASE}/api/agents/${createdAgent.id}`, { method: "DELETE" });

  const syncResp = await fetch(`${BASE}/api/analytics/sync`, { method: "POST" });
  assert(syncResp.ok, `Analytics sync failed: ${syncResp.status}`);

  console.log("\nALL 6 END-TO-END SMOKE TESTS PASSED ✓");
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
