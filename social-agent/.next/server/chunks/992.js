"use strict";exports.id=992,exports.ids=[992],exports.modules={745:(e,t,r)=>{r.d(t,{$B:()=>T,RJ:()=>u,XH:()=>E,_D:()=>g,hn:()=>p,j1:()=>m,ng:()=>_});var a=r(3024),i=r.n(a),n=r(6760),o=r.n(n),s=r(7598),l=r.n(s);let d=o().join(process.cwd(),".data"),c=o().join(d,"media");function p(){return i().mkdirSync(d,{recursive:!0}),i().mkdirSync(c,{recursive:!0}),{dataRoot:d,mediaRoot:c}}function u(e){let t=e.replace(/^\/+/,"").replace(/\.\./g,"");return o().join(c,t)}function _(e){let t=process.env.R2_PUBLIC_URL?.trim();return t&&T()?`${t.replace(/\/$/,"")}/${e.replace(/^\/+/,"")}`:`/api/media/${e.replace(/^\/+/,"").split("/").map(encodeURIComponent).join("/")}`}function T(){return!!(process.env.R2_ACCOUNT_ID&&process.env.R2_ACCESS_KEY_ID&&process.env.R2_SECRET_ACCESS_KEY&&process.env.R2_BUCKET_NAME)}async function g(e){p();let t=e.extension.replace(/^\./,""),r=e.customKey||`${e.folder}/${l().randomUUID()}.${t}`,a=u(r);return i().mkdirSync(o().dirname(a),{recursive:!0}),i().writeFileSync(a,e.buffer),{storageKey:r,absolutePath:a,publicUrl:_(r)}}function m(e){let t=u(e);if(!i().existsSync(t))return null;let r=i().statSync(t);if(!r.isFile())return null;let a=o().extname(t).toLowerCase();return{absolutePath:t,size:r.size,contentType:({".mp4":"video/mp4",".mov":"video/quicktime",".webm":"video/webm",".png":"image/png",".jpg":"image/jpeg",".jpeg":"image/jpeg",".webp":"image/webp",".svg":"image/svg+xml",".mp3":"audio/mpeg",".wav":"audio/wav"})[a]||"application/octet-stream"}}function E(e){let{title:t,subtitle:r,tag:a,bgStart:i,bgEnd:n,accent:o,shape:s}=e,l="sneaker"===s?`<g transform="translate(150 250)">
          <ellipse cx="260" cy="340" rx="220" ry="34" fill="rgba(0,0,0,0.45)"/>
          <path d="M40 270 C90 210, 170 155, 250 150 C310 146, 360 190, 445 215 C490 228, 515 262, 505 292 C495 316, 440 326, 360 326 L85 326 C40 326, 22 296, 40 270 Z" fill="#181B20" stroke="${o}" stroke-width="5"/>
          <path d="M88 286 L472 286 C485 286, 495 298, 488 310 C480 322, 445 326, 360 326 L88 326 C64 326, 62 286, 88 286 Z" fill="${o}"/>
          <path d="M165 210 L295 246 L230 264 L132 238 Z" fill="${o}" opacity="0.9"/>
          <circle cx="385" cy="256" r="14" fill="#0C0E10" stroke="${o}" stroke-width="3"/>
          <path d="M210 152 L255 112 L310 142" fill="none" stroke="#E2E8F0" stroke-width="7" stroke-linecap="round"/>
        </g>`:"frame"===s?`<g transform="translate(120 200)">
          <rect x="0" y="0" width="560" height="390" rx="28" fill="#0F1217" stroke="${o}" stroke-width="3"/>
          <line x1="0" y1="265" x2="560" y2="265" stroke="${o}" stroke-width="2" opacity="0.6"/>
          <circle cx="420" cy="125" r="56" fill="${o}" opacity="0.22"/>
          <circle cx="420" cy="125" r="28" fill="${o}"/>
          <path d="M40 265 L140 165 L230 225 L340 135 L460 265 Z" fill="#1E2530"/>
          <rect x="34" y="294" width="170" height="14" rx="7" fill="${o}" opacity="0.8"/>
          <rect x="34" y="324" width="320" height="10" rx="5" fill="#475569"/>
        </g>`:"founder"===s?`<g transform="translate(200 180)">
          <circle cx="200" cy="200" r="195" fill="rgba(255,255,255,0.04)" stroke="${o}" stroke-width="3"/>
          <circle cx="200" cy="146" r="68" fill="#1F242D" stroke="${o}" stroke-width="4"/>
          <path d="M90 328 C108 250, 292 250, 310 328" fill="#1F242D" stroke="${o}" stroke-width="4" stroke-linecap="round"/>
          <rect x="135" y="346" width="130" height="28" rx="14" fill="${o}"/>
          <text x="200" y="365" text-anchor="middle" font-family="system-ui, sans-serif" font-size="13" font-weight="700" fill="#0C0E10">VOICE LOCKED</text>
        </g>`:"logo"===s?`<g transform="translate(220 220)">
          <rect x="40" y="40" width="280" height="280" rx="64" fill="#12151B" stroke="${o}" stroke-width="6"/>
          <path d="M125 110 L255 180 L125 250 Z" fill="${o}"/>
          <circle cx="258" cy="112" r="22" fill="#22D3EE"/>
        </g>`:`<g transform="translate(110 210)">
          <rect x="0" y="0" width="580" height="360" rx="28" fill="#12151B" stroke="${o}" stroke-width="3"/>
          <rect x="38" y="42" width="220" height="22" rx="11" fill="${o}"/>
          <rect x="38" y="92" width="490" height="18" rx="9" fill="#CBD5E1" opacity="0.85"/>
          <rect x="38" y="128" width="420" height="18" rx="9" fill="#94A3B8" opacity="0.65"/>
          <rect x="38" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="${o}" stroke-width="2"/>
          <rect x="212" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="#22D3EE" stroke-width="2"/>
          <rect x="386" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="#A78BFA" stroke-width="2"/>
        </g>`,d=`<svg xmlns="http://www.w3.org/2000/svg" width="800" height="800" viewBox="0 0 800 800">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="${i}"/>
      <stop offset="100%" stop-color="${n}"/>
    </linearGradient>
    <radialGradient id="glow" cx="50%" cy="42%" r="52%">
      <stop offset="0%" stop-color="${o}" stop-opacity="0.24"/>
      <stop offset="100%" stop-color="${o}" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="800" height="800" fill="url(#bg)"/>
  <rect width="800" height="800" fill="url(#glow)"/>
  <g opacity="0.12" stroke="#FFFFFF" stroke-width="1">
    <line x1="0" y1="200" x2="800" y2="200"/>
    <line x1="0" y1="400" x2="800" y2="400"/>
    <line x1="0" y1="600" x2="800" y2="600"/>
    <line x1="200" y1="0" x2="200" y2="800"/>
    <line x1="400" y1="0" x2="400" y2="800"/>
    <line x1="600" y1="0" x2="600" y2="800"/>
  </g>
  <rect x="44" y="44" width="180" height="44" rx="22" fill="rgba(12,14,16,0.82)" stroke="${o}" stroke-width="2"/>
  <text x="134" y="72" text-anchor="middle" font-family="ui-monospace, SFMono-Regular, monospace" font-size="20" font-weight="700" fill="${o}">${a}</text>
  ${l}
  <text x="48" y="698" font-family="system-ui, -apple-system, sans-serif" font-size="38" font-weight="800" fill="#F8FAFC">${L(t)}</text>
  <text x="48" y="742" font-family="system-ui, -apple-system, sans-serif" font-size="22" font-weight="500" fill="#94A3B8">${L(r)}</text>
</svg>`;return Buffer.from(d,"utf8")}function L(e){return e.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;")}},1992:(e,t,r)=>{r.d(t,{$F:()=>v,A2:()=>V,AX:()=>u,CI:()=>en,CY:()=>f,Cx:()=>w,D2:()=>K,Fl:()=>z,Gb:()=>S,K4:()=>N,Ns:()=>Y,O9:()=>M,RB:()=>X,RY:()=>J,SL:()=>H,Sn:()=>R,TQ:()=>U,US:()=>ee,Uy:()=>y,Vb:()=>F,ZG:()=>O,_Q:()=>ea,a7:()=>B,bE:()=>k,bi:()=>C,eE:()=>P,gw:()=>$,h7:()=>j,lW:()=>Z,mp:()=>W,oE:()=>A,qW:()=>et,sV:()=>er,st:()=>b,t0:()=>Q,tz:()=>eo,vc:()=>I,x4:()=>x,xO:()=>ei,yi:()=>D,zo:()=>G});var a=r(3024),i=r.n(a),n=r(6760),o=r.n(n),s=r(7598),l=r.n(s),d=r(9868),c=r(6113),p=r(745);let u="ws_callcut_studio",_=globalThis;function T(){if(!_.__callcutSocialDb){let{dataRoot:e}=(0,p.hn)(),t=o().join(e,"callcut-social.db"),r=new d.DatabaseSync(t);r.exec("PRAGMA journal_mode = WAL;"),r.exec("PRAGMA foreign_keys = ON;"),r.exec(`
    CREATE TABLE IF NOT EXISTS workspaces (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      plan TEXT NOT NULL DEFAULT 'free',
      credit_balance INTEGER NOT NULL DEFAULT 20,
      monthly_credits INTEGER NOT NULL DEFAULT 20,
      daily_free_spent INTEGER NOT NULL DEFAULT 0,
      daily_free_cap INTEGER NOT NULL DEFAULT 5000,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS provider_settings (
      workspace_id TEXT PRIMARY KEY,
      elevenlabs_mode TEXT NOT NULL DEFAULT 'local_preview',
      elevenlabs_api_key TEXT NOT NULL DEFAULT '',
      elevenlabs_base_url TEXT NOT NULL DEFAULT 'https://api.elevenlabs.io',
      callcut_proxy_url TEXT NOT NULL DEFAULT '',
      default_voice_id TEXT NOT NULL DEFAULT '21m00Tcm4TlvDq8ikWAM',
      llm_provider TEXT NOT NULL DEFAULT 'local',
      llm_api_key TEXT NOT NULL DEFAULT '',
      llm_model TEXT NOT NULL DEFAULT 'gemini-2.5-flash',
      social_provider TEXT NOT NULL DEFAULT 'mock',
      social_api_key TEXT NOT NULL DEFAULT ''
    );

    CREATE TABLE IF NOT EXISTS brand_profiles (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      name TEXT NOT NULL,
      website_url TEXT NOT NULL,
      tagline TEXT NOT NULL,
      audience TEXT NOT NULL,
      tone TEXT NOT NULL,
      content_pillars TEXT NOT NULL,
      primary_color TEXT NOT NULL,
      accent_color TEXT NOT NULL,
      font_family TEXT NOT NULL,
      logo_asset_id TEXT,
      default_voice_id TEXT NOT NULL,
      default_voice_name TEXT NOT NULL,
      default_mode TEXT NOT NULL DEFAULT 'approval',
      hybrid_auto_approve_hours INTEGER NOT NULL DEFAULT 12,
      weekly_cadence TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS brand_assets (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      tag TEXT NOT NULL,
      name TEXT NOT NULL,
      role TEXT NOT NULL,
      mime_type TEXT NOT NULL,
      storage_key TEXT NOT NULL,
      public_url TEXT NOT NULL,
      width INTEGER NOT NULL DEFAULT 800,
      height INTEGER NOT NULL DEFAULT 800,
      vision_summary TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS social_accounts (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      platform TEXT NOT NULL,
      handle TEXT NOT NULL,
      display_name TEXT NOT NULL,
      connected INTEGER NOT NULL DEFAULT 0,
      provider TEXT NOT NULL DEFAULT 'mock',
      external_account_id TEXT,
      publish_mode TEXT NOT NULL DEFAULT 'approval',
      posting_slots TEXT NOT NULL,
      followers INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE IF NOT EXISTS agents (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      parent_agent_id TEXT,
      name TEXT NOT NULL,
      handle TEXT NOT NULL,
      role TEXT NOT NULL,
      cursor_color TEXT NOT NULL,
      avatar_badge TEXT NOT NULL,
      system_prompt TEXT NOT NULL,
      allowed_tools TEXT NOT NULL,
      default_model_tier TEXT NOT NULL DEFAULT 'seedance_2_5_free',
      schedule_cron TEXT,
      publish_mode TEXT NOT NULL DEFAULT 'approval',
      enabled INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS agent_runs (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      lead_agent_id TEXT NOT NULL,
      campaign_id TEXT,
      brief TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'running',
      interrupt_notes TEXT NOT NULL DEFAULT '[]',
      started_at TEXT NOT NULL,
      completed_at TEXT
    );

    CREATE TABLE IF NOT EXISTS agent_events (
      id TEXT PRIMARY KEY,
      run_id TEXT NOT NULL,
      agent_id TEXT NOT NULL,
      parent_agent_id TEXT,
      agent_name TEXT NOT NULL,
      agent_handle TEXT,
      cursor_color TEXT NOT NULL,
      target_id TEXT NOT NULL,
      action TEXT NOT NULL,
      status_bubble TEXT NOT NULL,
      streamed_text_delta TEXT,
      drag_label TEXT,
      progress REAL,
      timestamp_ms INTEGER NOT NULL
    );

    CREATE TABLE IF NOT EXISTS campaigns (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      title TEXT NOT NULL,
      brief TEXT NOT NULL,
      source TEXT NOT NULL DEFAULT 'manual',
      status TEXT NOT NULL DEFAULT 'planning',
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS content_items (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      campaign_id TEXT,
      title TEXT NOT NULL,
      platforms TEXT NOT NULL,
      content_type TEXT NOT NULL,
      state TEXT NOT NULL DEFAULT 'planned',
      hook TEXT NOT NULL,
      caption TEXT NOT NULL,
      hashtags TEXT NOT NULL,
      cta_text TEXT NOT NULL,
      seedance_model_tier TEXT NOT NULL,
      resolution TEXT NOT NULL DEFAULT '480p',
      aspect_ratio TEXT NOT NULL DEFAULT '9:16',
      duration_seconds INTEGER NOT NULL DEFAULT 5,
      reference_asset_ids TEXT NOT NULL,
      prompt TEXT NOT NULL,
      shot_plan TEXT,
      raw_media_url TEXT,
      polished_media_url TEXT,
      thumbnail_url TEXT,
      voice_id TEXT,
      has_captions INTEGER NOT NULL DEFAULT 1,
      has_logo_overlay INTEGER NOT NULL DEFAULT 1,
      loudness_normalized INTEGER NOT NULL DEFAULT 1,
      publish_mode TEXT NOT NULL DEFAULT 'approval',
      scheduled_at TEXT,
      published_at TEXT,
      published_external_url TEXT,
      approval_token TEXT NOT NULL,
      client_approval_status TEXT NOT NULL DEFAULT 'pending',
      client_feedback TEXT,
      revision_count INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS generation_jobs (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      content_item_id TEXT,
      provider TEXT NOT NULL,
      external_job_id TEXT,
      tier TEXT NOT NULL,
      resolution TEXT NOT NULL,
      duration_seconds INTEGER NOT NULL,
      credits_reserved INTEGER NOT NULL,
      credits_refunded INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'queued',
      output_url TEXT,
      error_message TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS brand_memories (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      rule TEXT NOT NULL,
      category TEXT NOT NULL,
      source TEXT NOT NULL,
      created_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS post_metrics (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      content_item_id TEXT NOT NULL,
      platform TEXT NOT NULL,
      window TEXT NOT NULL,
      views INTEGER NOT NULL,
      likes INTEGER NOT NULL,
      comments INTEGER NOT NULL,
      shares INTEGER NOT NULL,
      saves INTEGER NOT NULL,
      engagement_rate REAL NOT NULL,
      synced_at TEXT NOT NULL
    );

    CREATE TABLE IF NOT EXISTS credit_ledger (
      id TEXT PRIMARY KEY,
      workspace_id TEXT NOT NULL,
      delta INTEGER NOT NULL,
      reason TEXT NOT NULL,
      job_id TEXT,
      note TEXT NOT NULL,
      created_at TEXT NOT NULL
    );
  `),_.__callcutSocialDb=r}return _.__callcutSocialSeeded||(function(e){if(e.prepare("SELECT id FROM workspaces WHERE id = ?").get(u))return;let t=new Date().toISOString(),{mediaRoot:r}=(0,p.hn)();i().mkdirSync(o().join(r,"assets"),{recursive:!0});let a=[{id:"asset_product1",tag:"@product1",name:"Apex Carbon Runner v2",role:"product",key:"assets/product1-sneaker.svg",visionSummary:"Matte obsidian running shoe with acid-lime carbon soleplate on studio dark slate surface.",svg:(0,p.XH)({title:"Apex Carbon Runner v2",subtitle:"Product Reference \xb7 Matte Obsidian & Lime Sole",tag:"@product1",bgStart:"#0E1116",bgEnd:"#171D12",accent:"#AEDB49",shape:"sneaker"})},{id:"asset_frame1",tag:"@frame1",name:"Wet Neon Street Start Frame",role:"start_frame",key:"assets/frame1-neon-street.svg",visionSummary:"Rain-slicked midnight Tokyo-inspired asphalt reflection with lime and cyan bokeh highlights.",svg:(0,p.XH)({title:"Midnight Neon Asphalt",subtitle:"Start Frame \xb7 Wet Street Reflections (9:16)",tag:"@frame1",bgStart:"#0A0E17",bgEnd:"#171127",accent:"#22D3EE",shape:"frame"})},{id:"asset_founder",tag:"@founder",name:"Maya Chen — Founder Portrait",role:"founder",key:"assets/founder-portrait.svg",visionSummary:"Founder portrait in moody key lighting, linked with ElevenLabs voice lock for creator hooks.",svg:(0,p.XH)({title:"Maya Chen \xb7 Founder",subtitle:"Character & ElevenLabs Voice Lock Reference",tag:"@founder",bgStart:"#101219",bgEnd:"#1F162B",accent:"#A78BFA",shape:"founder"})},{id:"asset_logo",tag:"@logo",name:"Kinetix Vector Mark",role:"logo",key:"assets/brand-logo.svg",visionSummary:"High-contrast vector brand mark in acid lime (#AEDB49) for deterministic watermark overlay.",svg:(0,p.XH)({title:"Kinetix Lab Mark",subtitle:"Brand Logo \xb7 Deterministic Compositor Overlay",tag:"@logo",bgStart:"#0B0D10",bgEnd:"#13171D",accent:"#AEDB49",shape:"logo"})}];for(let e of a)i().writeFileSync(o().join(r,e.key),e.svg);i().writeFileSync(o().join(r,"assets/linkedin-carousel-v2.svg"),(0,p.XH)({title:"Why v2 Drops 34g Off Your 10K",subtitle:"Kinetix Engineering Breakdown \xb7 4-Slide Carousel",tag:"LINKEDIN",bgStart:"#0E131E",bgEnd:"#141926",accent:"#60A5FA",shape:"carousel"})),e.prepare(`INSERT INTO workspaces (id, name, plan, credit_balance, monthly_credits, daily_free_spent, daily_free_cap, created_at)
     VALUES (?, ?, 'creator', 120, 150, 25, 5000, ?)`).run(u,"Kinetix Lab Studio",t);let n=process.env.ELEVENLABS_API_KEY||"",s=process.env.CALLCUT_PROXY_URL||"",l=process.env.LLM_PROVIDER||(process.env.GEMINI_API_KEY?"gemini":process.env.ANTHROPIC_API_KEY?"anthropic":process.env.OPENAI_API_KEY?"openai":"local"),d=process.env.GEMINI_API_KEY||process.env.ANTHROPIC_API_KEY||process.env.OPENAI_API_KEY||"",c=process.env.SOCIAL_PUBLISHER_PROVIDER||"mock",_=process.env.LATE_API_KEY||process.env.AYRSHARE_API_KEY||process.env.POSTIZ_API_KEY||"";e.prepare(`INSERT INTO provider_settings (
      workspace_id, elevenlabs_mode, elevenlabs_api_key, elevenlabs_base_url, callcut_proxy_url,
      default_voice_id, llm_provider, llm_api_key, llm_model, social_provider, social_api_key
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(u,n?"elevenlabs_byok":s?"callcut_proxy":"local_preview",n,process.env.ELEVENLABS_BASE_URL||"https://api.elevenlabs.io",s,"21m00Tcm4TlvDq8ikWAM",l,d,process.env.GEMINI_MODEL||"gemini-2.5-flash",c,_),e.prepare(`INSERT INTO brand_profiles (
      id, workspace_id, name, website_url, tagline, audience, tone, content_pillars,
      primary_color, accent_color, font_family, logo_asset_id, default_voice_id,
      default_voice_name, default_mode, hybrid_auto_approve_hours, weekly_cadence, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run("brand_kinetix",u,"Kinetix Lab","https://kinetixlab.run","Featherweight carbon running gear built for midnight city miles.","Urban runners, indie athletes, design-obsessed fitness founders (22–40)","Kinetic, sharp, anti-fluff, cinematic documentary with punchy 2-second hooks",JSON.stringify(["Product Craft & Carbon Tech","Night Run Cinematics","Founder Lab Dispatches","Athlete Proof & Benchmarks"]),"#0C0E10","#AEDB49","Inter","asset_logo","21m00Tcm4TlvDq8ikWAM","Rachel — Warm Brand Narrator","approval",12,JSON.stringify({instagram:4,tiktok:4,youtube_shorts:3,linkedin:3,x:5}),t);let T=e.prepare(`INSERT INTO brand_assets (id, workspace_id, tag, name, role, mime_type, storage_key, public_url, width, height, vision_summary, created_at)
     VALUES (?, ?, ?, ?, ?, 'image/svg+xml', ?, ?, 800, 800, ?, ?)`);for(let e of a)T.run(e.id,u,e.tag,e.name,e.role,e.key,`/api/media/${e.key}`,e.visionSummary,t);let g=e.prepare(`INSERT INTO social_accounts (id, workspace_id, platform, handle, display_name, connected, provider, external_account_id, publish_mode, posting_slots, followers)
     VALUES (?, ?, ?, ?, ?, ?, 'mock', ?, ?, ?, ?)`);for(let[e,t,r,a,i,n,o,s]of[["acct_ig","instagram","@kinetixlab","Kinetix Lab Reels",1,"approval",["Tue 09:00","Thu 18:00","Sat 10:30"],28400],["acct_tt","tiktok","@kinetix.run","Kinetix Run TikTok",1,"autopilot",["Mon 19:00","Wed 19:00","Fri 17:30"],41900],["acct_yt","youtube_shorts","@KinetixLab","Kinetix Shorts",1,"approval",["Tue 16:00","Fri 16:00"],12600],["acct_li","linkedin","kinetix-lab","Kinetix Lab Company",1,"hybrid",["Tue 08:30","Thu 08:30"],9400],["acct_x","x","@kinetixlab","Kinetix Lab",1,"autopilot",["Mon 12:00","Wed 12:00","Fri 12:00"],16200]])g.run(e,u,t,r,a,i,`ext_${t}_01`,n,JSON.stringify(o),s);let m=e.prepare(`INSERT INTO agents (
      id, workspace_id, parent_agent_id, name, handle, role, cursor_color, avatar_badge,
      system_prompt, allowed_tools, default_model_tier, schedule_cron, publish_mode, enabled, created_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?)`);for(let e of[["agent_lead",null,"Launch Video Producer","@LeadProducer","lead","#AEDB49","LP","Coordinate weekly launch campaigns across Reels, TikTok, Shorts, LinkedIn, and X. Anchor every clip in real @product1 and @frame1 assets.",["plan_calendar","delegate_subagents","quality_critic","schedule_posts"],"seedance_2_5_free","0 9 * * 1","approval"],["agent_strategist","agent_lead","Strategist","@Strategist","strategist","#22D3EE","ST","Break voice/text briefs into platform-native hooks, shot plans, and posting cadence informed by 48h analytics and Brand Memory.",["read_brand_brain","read_metrics","plan_shots","write_copy"],"seedance_2_5_free",null,"approval"],["agent_seedance","agent_lead","Seedance Producer","@SeedanceProducer","seedance_producer","#8B5CF6","SP","Select @frame1 / @product1 references and submit Seedance 2.5 Free or 2.0 Free video jobs via ElevenLabs with strict credit guardrails.",["select_references","seedance_generate","image_generate"],"seedance_2_5_free",null,"approval"],["agent_voice","agent_lead","Voice & SFX","@VoiceAndSFX","voice_sfx","#FBBF24","VX","Generate ElevenLabs Voice v3/v4 narration, Scribe word timestamps for caption sync, and atmospheric looping SFX beds.",["elevenlabs_voice","elevenlabs_scribe","elevenlabs_sfx"],"seedance_2_5_free",null,"approval"],["agent_polisher","agent_lead","Brand Polisher","@BrandPolisher","brand_polisher","#34D399","BP","Run deterministic FFmpeg/Remotion compositing: burn crisp word-synced captions, vector @logo mark, CTA end-card, and -14 LUFS loudness.",["ffmpeg_polish","caption_burn","logo_overlay","loudness_normalize"],"seedance_2_5_free",null,"approval"],["agent_publisher","agent_lead","Social Publisher","@Publisher","publisher","#F472B6","PB","Queue posts for 1-Tap Approval or dispatch directly on Autopilot across Instagram, TikTok, Shorts, LinkedIn, and X.",["route_approval_queue","schedule_publish","sync_48h_metrics"],"seedance_2_0_free",null,"approval"]])m.run(e[0],u,e[1],e[2],e[3],e[4],e[5],e[6],e[7],JSON.stringify(e[8]),e[9],e[10],e[11],t);let E=e.prepare("INSERT INTO brand_memories (id, workspace_id, rule, category, source, created_at) VALUES (?, ?, ?, ?, ?, ?)");for(let[e,r,a,i]of[["mem_1","Keep opening visual & spoken hooks under 2.5 seconds — lead with product motion before logo.","hook","analytics_retro"],["mem_2","Burn high-contrast lime-accented captions centered in lower-third safe zone for 9:16 Reels/TikTok.","captions","user_revision"],["mem_3","Avoid upbeat corporate stock music; pair night runs with rain foley + sub-bass pulse.","audio","rejection"],["mem_4","Avoid excessive emojis on LinkedIn posts; lead with concrete engineering numbers.","platform","manual"]])E.run(e,u,r,a,i,t);let L="camp_v2_drop";e.prepare(`INSERT INTO campaigns (id, workspace_id, title, brief, source, status, created_at)
     VALUES (?, ?, ?, ?, 'weekly_cron', 'awaiting_approval', ?)`).run(L,u,"Apex v2 Midnight Launch Week","We launch Apex Carbon Runner v2 Friday — ship 2 hero Reels/TikToks anchored in @product1 + @frame1, 1 LinkedIn engineering carousel, and 1 founder voice-locked Short.",t);let h=(e,t)=>{let r=new Date;return r.setDate(r.getDate()+e),r.setHours(t,0,0,0),r.toISOString()},N=e.prepare(`INSERT INTO content_items (
      id, workspace_id, campaign_id, title, platforms, content_type, state,
      hook, caption, hashtags, cta_text, seedance_model_tier, resolution, aspect_ratio,
      duration_seconds, reference_asset_ids, prompt, shot_plan, raw_media_url, polished_media_url,
      thumbnail_url, voice_id, has_captions, has_logo_overlay, loudness_normalized, publish_mode,
      scheduled_at, published_at, published_external_url, approval_token, client_approval_status,
      client_feedback, revision_count, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`);N.run("post_hero_reel",u,L,"Wet Neon Push-In — Apex v2 Reveal",JSON.stringify(["instagram","tiktok"]),"reel_video","awaiting_approval","34 grams lighter. Built for midnight pavement.","We stripped every unnecessary gram out of Apex v2 so your 10K feels effortless after dark. Carbon plate locked in, zero heel slip on wet asphalt.",JSON.stringify(["#KinetixLab","#ApexV2","#NightRunners","#CarbonPlate"]),"Drop Friday 9AM \xb7 Link in bio","seedance_2_5_free","480p","9:16",5,JSON.stringify(["asset_frame1","asset_product1","asset_logo"]),"Start on @frame1 rain-slicked neon street, slow cinematic dolly push-in revealing @product1 matte obsidian carbon sneaker hitting wet asphalt with crisp lime reflections, moody rain soundscape.",JSON.stringify({cinematographicPrompt:"Low-angle anamorphic dolly push-in from rain-slicked neon asphalt (@frame1) into razor-sharp product hero of @product1 obsidian runner, water micro-droplets refracting #AEDB49 rim light, 24fps shutter.",hookText:"34 grams lighter. Built for midnight pavement.",voiceoverScript:"Thirty-four grams lighter. Zero slip on wet neon streets. Apex v2 drops Friday.",sfxPrompt:"Midnight rain on wet asphalt, subtle carbon footstrike thump, warm sub-bass swell",ctaText:"Drop Friday 9AM \xb7 Link in bio",cameraMove:"Slow Dolly In",lightingMood:"Wet Neon Noir",boundTags:["@frame1","@product1","@logo"],estimatedCredits:10}),null,null,"/api/media/assets/product1-sneaker.svg","21m00Tcm4TlvDq8ikWAM",1,1,1,"approval",h(1,9),null,null,"kinetix-hero-v2","pending",null,0,t,t),N.run("post_li_carousel",u,L,"How We Cut 34g Without Losing Stability",JSON.stringify(["linkedin","x"]),"carousel","awaiting_approval","Most carbon racers trade durability for weight. Here is the weave geometry that fixed it.","Over 14 months of midsole testing with 60 urban distance runners, we redesigned our dual-density foam carrier around @product1.\n\n• 34g weight reduction vs v1\n• +11% wet-surface traction\n• 500km structural plate retention\n\nFull lab notes drop Friday.",JSON.stringify(["#ProductDesign","#RunningTech","#KinetixLab"]),"Read the v2 Engineering Teardown →","ai_image","1080p","4:5",0,JSON.stringify(["asset_product1","asset_logo"]),"Clean editorial technical breakdown graphic showcasing @product1 exploded carbon weave metrics on dark obsidian grid with acid lime callouts.",null,"/api/media/assets/linkedin-carousel-v2.svg","/api/media/assets/linkedin-carousel-v2.svg","/api/media/assets/linkedin-carousel-v2.svg",null,1,1,0,"hybrid",h(1,13),null,null,"kinetix-li-teardown","pending",null,0,t,t),N.run("post_tt_founder",u,L,"Founder Lab Dispatch — Why Midnight?",JSON.stringify(["tiktok","youtube_shorts"]),"reel_video","approved_scheduled","Everyone tests running shoes in bright labs. We tested v2 at 11PM in pouring rain.","Founder Maya Chen breaks down why midnight wet-pavement traction became the obsession behind Apex v2.",JSON.stringify(["#FounderStory","#RunTok","#KinetixLab"]),"Follow for Friday's Drop","seedance_2_0_free","480p","9:16",5,JSON.stringify(["asset_founder","asset_product1"]),"Handheld documentary cut between @founder speaking in dark studio workshop and close-up b-roll of @product1 flexing under studio key light.",null,null,null,"/api/media/assets/founder-portrait.svg","21m00Tcm4TlvDq8ikWAM",1,1,1,"autopilot",h(2,19),null,null,"kinetix-founder-dispatch","approved",null,1,t,t),N.run("post_published_teaser",u,L,"Prototype #07 Rain Test Teaser",JSON.stringify(["instagram","tiktok"]),"reel_video","published","Watch the outsole grip on pure glass-wet asphalt.","Prototype #07 survived 400 midnight miles before we locked the final Apex v2 mold.",JSON.stringify(["#KinetixLab","#BehindTheBuild","#NightRun"]),"Reserve your size Friday","seedance_2_5_free","720p","9:16",5,JSON.stringify(["asset_frame1","asset_product1"]),"Macro tracking shot of @product1 sprinting across rain-drenched urban intersection from @frame1.",null,null,null,"/api/media/assets/frame1-neon-street.svg","21m00Tcm4TlvDq8ikWAM",1,1,1,"approval",h(-3,18),h(-3,18),"https://instagram.com/reel/kinetix-proto-07","kinetix-proto-07","approved",null,0,t,t);let f=e.prepare(`INSERT INTO post_metrics (id, workspace_id, content_item_id, platform, window, views, likes, comments, shares, saves, engagement_rate, synced_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`);f.run("met_1",u,"post_published_teaser","instagram","48h",18420,1620,94,310,485,13.6,t),f.run("met_2",u,"post_published_teaser","tiktok","48h",34900,3240,168,720,910,14.4,t),f.run("met_3",u,"post_published_teaser","instagram","7d",29850,2590,142,480,770,13.3,t);let S=e.prepare("INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)");S.run("led_1",u,150,"grant",null,"Creator monthly credit grant",t),S.run("led_2",u,-10,"reserve","job_seed_1","Seedance 2.5 Free (5s 480p) — Wet Neon Push-In",t),S.run("led_3",u,-5,"reserve","job_seed_2","Seedance 2.0 Free (5s 480p) — Founder Dispatch",t),S.run("led_4",u,-15,"reserve","job_seed_3","Seedance 2.5 Free (5s 720p) — Prototype #07 Teaser",t),e.prepare(`INSERT INTO generation_jobs (id, workspace_id, content_item_id, provider, external_job_id, tier, resolution, duration_seconds, credits_reserved, credits_refunded, status, output_url, error_message, created_at, updated_at)
     VALUES ('job_seed_1', ?, 'post_hero_reel', 'local_ffmpeg', 'local_seed_1', 'seedance_2_5_free', '480p', 5, 10, 0, 'completed', NULL, NULL, ?, ?)`).run(u,t,t)}(_.__callcutSocialDb),_.__callcutSocialSeeded=!0),_.__callcutSocialDb}function g(e,t){if("string"!=typeof e||!e)return t;try{return JSON.parse(e)}catch{return t}}function m(e){return{id:String(e.id),workspaceId:String(e.workspace_id),tag:String(e.tag),name:String(e.name),role:String(e.role),mimeType:String(e.mime_type),storageKey:String(e.storage_key),publicUrl:String(e.public_url),width:Number(e.width),height:Number(e.height),visionSummary:String(e.vision_summary),createdAt:String(e.created_at)}}function E(e){return{id:String(e.id),workspaceId:String(e.workspace_id),platform:String(e.platform),handle:String(e.handle),displayName:String(e.display_name),connected:!!e.connected,provider:String(e.provider),externalAccountId:e.external_account_id?String(e.external_account_id):null,publishMode:String(e.publish_mode),postingSlots:g(e.posting_slots,[]),followers:Number(e.followers)}}function L(e){return{id:String(e.id),workspaceId:String(e.workspace_id),parentAgentId:e.parent_agent_id?String(e.parent_agent_id):null,name:String(e.name),handle:String(e.handle),role:String(e.role),cursorColor:String(e.cursor_color),avatarBadge:String(e.avatar_badge),systemPrompt:String(e.system_prompt),allowedTools:g(e.allowed_tools,[]),defaultModelTier:String(e.default_model_tier),scheduleCron:e.schedule_cron?String(e.schedule_cron):null,publishMode:String(e.publish_mode),enabled:!!e.enabled,createdAt:String(e.created_at)}}function h(e){return{id:String(e.id),workspaceId:String(e.workspace_id),campaignId:e.campaign_id?String(e.campaign_id):null,title:String(e.title),platforms:g(e.platforms,["instagram"]),contentType:String(e.content_type),state:String(e.state),hook:String(e.hook),caption:String(e.caption),hashtags:g(e.hashtags,[]),ctaText:String(e.cta_text),seedanceModelTier:String(e.seedance_model_tier),resolution:String(e.resolution),aspectRatio:String(e.aspect_ratio),durationSeconds:Number(e.duration_seconds),referenceAssetIds:g(e.reference_asset_ids,[]),prompt:String(e.prompt),shotPlan:g(e.shot_plan,null),rawMediaUrl:e.raw_media_url?String(e.raw_media_url):null,polishedMediaUrl:e.polished_media_url?String(e.polished_media_url):null,thumbnailUrl:e.thumbnail_url?String(e.thumbnail_url):null,voiceId:e.voice_id?String(e.voice_id):null,hasCaptions:!!e.has_captions,hasLogoOverlay:!!e.has_logo_overlay,loudnessNormalized:!!e.loudness_normalized,publishMode:String(e.publish_mode),scheduledAt:e.scheduled_at?String(e.scheduled_at):null,publishedAt:e.published_at?String(e.published_at):null,publishedExternalUrl:e.published_external_url?String(e.published_external_url):null,approvalToken:String(e.approval_token),clientApprovalStatus:String(e.client_approval_status),clientFeedback:e.client_feedback?String(e.client_feedback):null,revisionCount:Number(e.revision_count),createdAt:String(e.created_at),updatedAt:String(e.updated_at)}}function N(e=u){var t;return{id:String((t=T().prepare("SELECT * FROM workspaces WHERE id = ?").get(e)).id),name:String(t.name),plan:String(t.plan),creditBalance:Number(t.credit_balance),monthlyCredits:Number(t.monthly_credits),dailyFreeSpent:Number(t.daily_free_spent),dailyFreeCap:Number(t.daily_free_cap),createdAt:String(t.created_at)}}function f(e=u){let t=T().prepare("SELECT * FROM provider_settings WHERE workspace_id = ?").get(e);return{elevenLabsMode:t.elevenlabs_mode||"local_preview",elevenLabsApiKey:t.elevenlabs_api_key||process.env.ELEVENLABS_API_KEY||"",elevenLabsBaseUrl:t.elevenlabs_base_url||"https://api.elevenlabs.io",callcutProxyUrl:t.callcut_proxy_url||process.env.CALLCUT_PROXY_URL||"",defaultVoiceId:t.default_voice_id||"21m00Tcm4TlvDq8ikWAM",llmProvider:t.llm_provider||"local",llmApiKey:t.llm_api_key||"",llmModel:t.llm_model||"gemini-2.5-flash",socialProvider:t.social_provider||"mock",socialApiKey:t.social_api_key||""}}function S(e=u){let t=f(e);return{elevenLabsMode:t.elevenLabsMode,elevenLabsApiKeySet:!!t.elevenLabsApiKey,elevenLabsBaseUrl:t.elevenLabsBaseUrl,callcutProxyUrl:t.callcutProxyUrl,defaultVoiceId:t.defaultVoiceId,llmProvider:t.llmProvider,llmApiKeySet:!!t.llmApiKey,llmModel:t.llmModel,socialProvider:t.socialProvider,socialApiKeySet:!!t.socialApiKey,r2Configured:(0,p.$B)(),postgresConfigured:!!process.env.DATABASE_URL}}function b(e,t=u){let r=T(),a=f(t);return r.prepare(`UPDATE provider_settings SET
      elevenlabs_mode = ?,
      elevenlabs_api_key = ?,
      elevenlabs_base_url = ?,
      callcut_proxy_url = ?,
      default_voice_id = ?,
      llm_provider = ?,
      llm_api_key = ?,
      llm_model = ?,
      social_provider = ?,
      social_api_key = ?
     WHERE workspace_id = ?`).run(e.elevenLabsMode??a.elevenLabsMode,void 0!==e.elevenLabsApiKey?e.elevenLabsApiKey:a.elevenLabsApiKey,e.elevenLabsBaseUrl??a.elevenLabsBaseUrl,e.callcutProxyUrl??a.callcutProxyUrl,e.defaultVoiceId??a.defaultVoiceId,e.llmProvider??a.llmProvider,void 0!==e.llmApiKey?e.llmApiKey:a.llmApiKey,e.llmModel??a.llmModel,e.socialProvider??a.socialProvider,void 0!==e.socialApiKey?e.socialApiKey:a.socialApiKey,t),S(t)}function v(e=u){var t;return{id:String((t=T().prepare("SELECT * FROM brand_profiles WHERE workspace_id = ? LIMIT 1").get(e)).id),workspaceId:String(t.workspace_id),name:String(t.name),websiteUrl:String(t.website_url),tagline:String(t.tagline),audience:String(t.audience),tone:String(t.tone),contentPillars:g(t.content_pillars,[]),primaryColor:String(t.primary_color),accentColor:String(t.accent_color),fontFamily:String(t.font_family),logoAssetId:t.logo_asset_id?String(t.logo_asset_id):null,defaultVoiceId:String(t.default_voice_id),defaultVoiceName:String(t.default_voice_name),defaultMode:String(t.default_mode),hybridAutoApproveHours:Number(t.hybrid_auto_approve_hours),weeklyCadence:g(t.weekly_cadence,{instagram:4,tiktok:4,youtube_shorts:3,linkedin:3,x:5}),updatedAt:String(t.updated_at)}}function y(e,t=u){let r=T(),a=v(t),i=new Date().toISOString();return r.prepare(`UPDATE brand_profiles SET
      name = ?, website_url = ?, tagline = ?, audience = ?, tone = ?,
      content_pillars = ?, primary_color = ?, accent_color = ?, font_family = ?,
      logo_asset_id = ?, default_voice_id = ?, default_voice_name = ?,
      default_mode = ?, hybrid_auto_approve_hours = ?, weekly_cadence = ?, updated_at = ?
     WHERE id = ?`).run(e.name??a.name,e.websiteUrl??a.websiteUrl,e.tagline??a.tagline,e.audience??a.audience,e.tone??a.tone,JSON.stringify(e.contentPillars??a.contentPillars),e.primaryColor??a.primaryColor,e.accentColor??a.accentColor,e.fontFamily??a.fontFamily,void 0!==e.logoAssetId?e.logoAssetId:a.logoAssetId,e.defaultVoiceId??a.defaultVoiceId,e.defaultVoiceName??a.defaultVoiceName,e.defaultMode??a.defaultMode,e.hybridAutoApproveHours??a.hybridAutoApproveHours,JSON.stringify(e.weeklyCadence??a.weeklyCadence),i,a.id),v(t)}function k(e=u){return T().prepare("SELECT * FROM brand_assets WHERE workspace_id = ? ORDER BY created_at DESC").all(e).map(m)}function U(e,t,r){let a=T(),i=a.prepare("SELECT * FROM brand_assets WHERE id = ?").get(e);return i?(a.prepare("UPDATE brand_assets SET role = ?, tag = ? WHERE id = ?").run(t,r||String(i.tag),e),m(a.prepare("SELECT * FROM brand_assets WHERE id = ?").get(e))):null}function O(e){return Number(T().prepare("DELETE FROM brand_assets WHERE id = ?").run(e).changes)>0}function A(e=u){return T().prepare("SELECT * FROM social_accounts WHERE workspace_id = ? ORDER BY id ASC").all(e).map(E)}function w(e,t){let r=T(),a=r.prepare("SELECT * FROM social_accounts WHERE id = ?").get(e);if(!a)return null;let i=E(a);return r.prepare("UPDATE social_accounts SET connected = ?, handle = ?, publish_mode = ?, posting_slots = ?, provider = ? WHERE id = ?").run(void 0!==t.connected?+!!t.connected:+!!i.connected,t.handle??i.handle,t.publishMode??i.publishMode,JSON.stringify(t.postingSlots??i.postingSlots),t.provider??i.provider,e),E(r.prepare("SELECT * FROM social_accounts WHERE id = ?").get(e))}function I(e=u){return T().prepare("SELECT * FROM agents WHERE workspace_id = ? ORDER BY parent_agent_id IS NOT NULL, created_at ASC").all(e).map(L)}function R(e){let t=T(),r=`agent_${l().randomUUID().slice(0,8)}`,a=new Date().toISOString();return t.prepare(`INSERT INTO agents (
      id, workspace_id, parent_agent_id, name, handle, role, cursor_color, avatar_badge,
      system_prompt, allowed_tools, default_model_tier, schedule_cron, publish_mode, enabled, created_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(r,e.workspaceId,e.parentAgentId,e.name,e.handle,e.role,e.cursorColor,e.avatarBadge,e.systemPrompt,JSON.stringify(e.allowedTools),e.defaultModelTier,e.scheduleCron,e.publishMode,+!!e.enabled,a),L(t.prepare("SELECT * FROM agents WHERE id = ?").get(r))}function x(e,t){let r=T(),a=r.prepare("SELECT * FROM agents WHERE id = ?").get(e);if(!a)return null;let i=L(a);return r.prepare(`UPDATE agents SET
      name = ?, handle = ?, role = ?, cursor_color = ?, avatar_badge = ?,
      system_prompt = ?, allowed_tools = ?, default_model_tier = ?,
      schedule_cron = ?, publish_mode = ?, enabled = ?
     WHERE id = ?`).run(t.name??i.name,t.handle??i.handle,t.role??i.role,t.cursorColor??i.cursorColor,t.avatarBadge??i.avatarBadge,t.systemPrompt??i.systemPrompt,JSON.stringify(t.allowedTools??i.allowedTools),t.defaultModelTier??i.defaultModelTier,void 0!==t.scheduleCron?t.scheduleCron:i.scheduleCron,t.publishMode??i.publishMode,void 0!==t.enabled?+!!t.enabled:+!!i.enabled,e),L(r.prepare("SELECT * FROM agents WHERE id = ?").get(e))}function X(e){return Number(T().prepare("DELETE FROM agents WHERE id = ?").run(e).changes)>0}function C(e){let t=T(),r=`camp_${l().randomUUID().slice(0,8)}`,a=new Date().toISOString(),i=e.workspaceId||u;return t.prepare("INSERT INTO campaigns (id, workspace_id, title, brief, source, status, created_at) VALUES (?, ?, ?, ?, ?, 'in_progress', ?)").run(r,i,e.title,e.brief,e.source,a),{id:r,workspaceId:i,title:e.title,brief:e.brief,source:e.source,status:"in_progress",createdAt:a}}function D(e,t){T().prepare("UPDATE campaigns SET status = ? WHERE id = ?").run(t,e)}function F(e){let t=T(),r=`run_${l().randomUUID().slice(0,8)}`,a=new Date().toISOString(),i=e.workspaceId||u;return t.prepare(`INSERT INTO agent_runs (id, workspace_id, lead_agent_id, campaign_id, brief, status, interrupt_notes, started_at)
     VALUES (?, ?, ?, ?, ?, 'running', '[]', ?)`).run(r,i,e.leadAgentId,e.campaignId,e.brief,a),{id:r,workspaceId:i,leadAgentId:e.leadAgentId,campaignId:e.campaignId,brief:e.brief,status:"running",interruptNotes:[],startedAt:a,completedAt:null,eventCount:0}}function M(e,t){let r=T(),a=r.prepare("SELECT * FROM agent_runs WHERE id = ?").get(e);if(!a)return;let i=g(a.interrupt_notes,[]);t.interruptNote&&i.push(t.interruptNote),r.prepare("UPDATE agent_runs SET status = ?, interrupt_notes = ?, completed_at = ? WHERE id = ?").run(t.status??String(a.status),JSON.stringify(i),void 0!==t.completedAt?t.completedAt:a.completed_at?String(a.completed_at):null,e)}function P(e=u){return T().prepare(`SELECT r.*, (SELECT COUNT(*) FROM agent_events e WHERE e.run_id = r.id) AS event_count
       FROM agent_runs r WHERE r.workspace_id = ? ORDER BY r.started_at DESC LIMIT 20`).all(e).map(e=>({id:String(e.id),workspaceId:String(e.workspace_id),leadAgentId:String(e.lead_agent_id),campaignId:e.campaign_id?String(e.campaign_id):null,brief:String(e.brief),status:String(e.status),interruptNotes:g(e.interrupt_notes,[]),startedAt:String(e.started_at),completedAt:e.completed_at?String(e.completed_at):null,eventCount:Number(e.event_count||0)}))}function B(e){let t=T(),r=e.id||`evt_${l().randomUUID().slice(0,10)}`;return t.prepare(`INSERT INTO agent_events (
      id, run_id, agent_id, parent_agent_id, agent_name, agent_handle, cursor_color,
      target_id, action, status_bubble, streamed_text_delta, drag_label, progress, timestamp_ms
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(r,e.runId,e.agentId,e.parentAgentId??null,e.agentName,e.agentHandle??null,e.cursorColor,e.targetId,e.action,e.statusBubble,e.streamedTextDelta??null,e.dragLabel??null,e.progress??null,e.timestampMs),{...e,id:r}}function K(e){return T().prepare("SELECT * FROM agent_events WHERE run_id = ? ORDER BY timestamp_ms ASC").all(e).map(e=>({id:String(e.id),runId:String(e.run_id),agentId:String(e.agent_id),parentAgentId:e.parent_agent_id?String(e.parent_agent_id):null,agentName:String(e.agent_name),agentHandle:e.agent_handle?String(e.agent_handle):void 0,cursorColor:String(e.cursor_color),targetId:String(e.target_id),action:String(e.action),statusBubble:String(e.status_bubble),streamedTextDelta:e.streamed_text_delta?String(e.streamed_text_delta):void 0,dragLabel:e.drag_label?String(e.drag_label):void 0,progress:null!==e.progress&&void 0!==e.progress?Number(e.progress):void 0,timestampMs:Number(e.timestamp_ms)}))}function W(e=u){return T().prepare("SELECT * FROM content_items WHERE workspace_id = ? ORDER BY created_at DESC").all(e).map(h)}function H(e){let t=T().prepare("SELECT * FROM content_items WHERE id = ?").get(e);return t?h(t):null}function $(e){let t=T().prepare("SELECT * FROM content_items WHERE approval_token = ?").get(e);return t?h(t):null}function Y(e){let t=T(),r=`post_${l().randomUUID().slice(0,8)}`,a=`approve_${l().randomUUID().slice(0,10)}`,i=new Date().toISOString();return t.prepare(`INSERT INTO content_items (
      id, workspace_id, campaign_id, title, platforms, content_type, state,
      hook, caption, hashtags, cta_text, seedance_model_tier, resolution, aspect_ratio,
      duration_seconds, reference_asset_ids, prompt, shot_plan, raw_media_url, polished_media_url,
      thumbnail_url, voice_id, has_captions, has_logo_overlay, loudness_normalized, publish_mode,
      scheduled_at, published_at, published_external_url, approval_token, client_approval_status,
      client_feedback, revision_count, created_at, updated_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', NULL, 0, ?, ?)`).run(r,e.workspaceId,e.campaignId,e.title,JSON.stringify(e.platforms),e.contentType,e.state,e.hook,e.caption,JSON.stringify(e.hashtags),e.ctaText,e.seedanceModelTier,e.resolution,e.aspectRatio,e.durationSeconds,JSON.stringify(e.referenceAssetIds),e.prompt,e.shotPlan?JSON.stringify(e.shotPlan):null,e.rawMediaUrl,e.polishedMediaUrl,e.thumbnailUrl,e.voiceId,+!!e.hasCaptions,+!!e.hasLogoOverlay,+!!e.loudnessNormalized,e.publishMode,e.scheduledAt,e.publishedAt,e.publishedExternalUrl,a,i,i),H(r)}function V(e,t){let r=T(),a=H(e);if(!a)return null;let i=new Date().toISOString();return r.prepare(`UPDATE content_items SET
      title = ?, platforms = ?, content_type = ?, state = ?, hook = ?, caption = ?,
      hashtags = ?, cta_text = ?, seedance_model_tier = ?, resolution = ?, aspect_ratio = ?,
      duration_seconds = ?, reference_asset_ids = ?, prompt = ?, shot_plan = ?,
      raw_media_url = ?, polished_media_url = ?, thumbnail_url = ?, voice_id = ?,
      has_captions = ?, has_logo_overlay = ?, loudness_normalized = ?, publish_mode = ?,
      scheduled_at = ?, published_at = ?, published_external_url = ?,
      client_approval_status = ?, client_feedback = ?, revision_count = ?, updated_at = ?
     WHERE id = ?`).run(t.title??a.title,JSON.stringify(t.platforms??a.platforms),t.contentType??a.contentType,t.state??a.state,t.hook??a.hook,t.caption??a.caption,JSON.stringify(t.hashtags??a.hashtags),t.ctaText??a.ctaText,t.seedanceModelTier??a.seedanceModelTier,t.resolution??a.resolution,t.aspectRatio??a.aspectRatio,t.durationSeconds??a.durationSeconds,JSON.stringify(t.referenceAssetIds??a.referenceAssetIds),t.prompt??a.prompt,void 0!==t.shotPlan?t.shotPlan?JSON.stringify(t.shotPlan):null:a.shotPlan?JSON.stringify(a.shotPlan):null,void 0!==t.rawMediaUrl?t.rawMediaUrl:a.rawMediaUrl,void 0!==t.polishedMediaUrl?t.polishedMediaUrl:a.polishedMediaUrl,void 0!==t.thumbnailUrl?t.thumbnailUrl:a.thumbnailUrl,void 0!==t.voiceId?t.voiceId:a.voiceId,void 0!==t.hasCaptions?+!!t.hasCaptions:+!!a.hasCaptions,void 0!==t.hasLogoOverlay?+!!t.hasLogoOverlay:+!!a.hasLogoOverlay,void 0!==t.loudnessNormalized?+!!t.loudnessNormalized:+!!a.loudnessNormalized,t.publishMode??a.publishMode,void 0!==t.scheduledAt?t.scheduledAt:a.scheduledAt,void 0!==t.publishedAt?t.publishedAt:a.publishedAt,void 0!==t.publishedExternalUrl?t.publishedExternalUrl:a.publishedExternalUrl,t.clientApprovalStatus??a.clientApprovalStatus,void 0!==t.clientFeedback?t.clientFeedback:a.clientFeedback,t.revisionCount??a.revisionCount,i,e),H(e)}function j(e){let t=T(),r=e.workspaceId||u,a=N(r),i="seedance_2_0_free"===e.tier||"seedance_2_5_free"===e.tier;if(i&&e.credits>0&&a.dailyFreeSpent+e.credits>a.dailyFreeCap)return{ok:!1,error:"Global daily free-tier spend cap reached. Switch to Pro or enter an ElevenLabs BYOK key in Settings."};if(e.credits>0&&a.creditBalance<e.credits)return{ok:!1,error:`Insufficient credits (${e.credits} required, ${a.creditBalance} available). Top up credits or add your ElevenLabs BYOK key.`};let n=`job_${l().randomUUID().slice(0,8)}`,o=new Date().toISOString();t.exec("BEGIN IMMEDIATE");try{e.credits>0&&(t.prepare("UPDATE workspaces SET credit_balance = credit_balance - ?, daily_free_spent = daily_free_spent + ? WHERE id = ?").run(e.credits,i?e.credits:0,r),t.prepare("INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, 'reserve', ?, ?, ?)").run(`led_${l().randomUUID().slice(0,8)}`,r,-e.credits,n,e.note,o)),t.prepare(`INSERT INTO generation_jobs (
        id, workspace_id, content_item_id, provider, external_job_id, tier, resolution,
        duration_seconds, credits_reserved, credits_refunded, status, output_url, error_message, created_at, updated_at
      ) VALUES (?, ?, ?, ?, NULL, ?, ?, ?, ?, 0, 'running', NULL, NULL, ?, ?)`).run(n,r,e.contentItemId,e.provider,e.tier,e.resolution,e.durationSeconds,e.credits,o,o),t.exec("COMMIT")}catch(e){throw t.exec("ROLLBACK"),e}return{ok:!0,job:q(t.prepare("SELECT * FROM generation_jobs WHERE id = ?").get(n))}}function G(e,t,r){let a=T(),i=new Date().toISOString();a.prepare("UPDATE generation_jobs SET status = 'completed', output_url = ?, external_job_id = COALESCE(?, external_job_id), updated_at = ? WHERE id = ?").run(t,r??null,i,e)}function J(e,t){let r=T(),a=new Date().toISOString(),i=r.prepare("SELECT * FROM generation_jobs WHERE id = ?").get(e);if(!i)return;let n=Number(i.credits_reserved),o=Number(i.credits_refunded),s=String(i.workspace_id);r.exec("BEGIN IMMEDIATE");try{r.prepare("UPDATE generation_jobs SET status = 'failed', error_message = ?, credits_refunded = ?, updated_at = ? WHERE id = ?").run(t,n,a,e),n>0&&0===o&&(r.prepare("UPDATE workspaces SET credit_balance = credit_balance + ? WHERE id = ?").run(n,s),r.prepare("INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, 'refund', ?, ?, ?)").run(`led_${l().randomUUID().slice(0,8)}`,s,n,e,`Automatic refund on failure: ${t.slice(0,80)}`,a)),r.exec("COMMIT")}catch(e){throw r.exec("ROLLBACK"),e}}function z(e){let t=T(),r=e.workspaceId||u,a=new Date().toISOString();t.exec("BEGIN IMMEDIATE");try{if(e.plan){let i=c.ZL.find(t=>t.id===e.plan)||c.ZL[0];t.prepare("UPDATE workspaces SET plan = ?, monthly_credits = ?, credit_balance = credit_balance + ? WHERE id = ?").run(i.id,i.creditsMonthly,i.creditsMonthly,r),t.prepare("INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, 'upgrade', NULL, ?, ?)").run(`led_${l().randomUUID().slice(0,8)}`,r,i.creditsMonthly,e.note||`Switched to ${i.name} plan (+${i.creditsMonthly} credits)`,a)}else e.topUpCredits&&e.topUpCredits>0&&(t.prepare("UPDATE workspaces SET credit_balance = credit_balance + ? WHERE id = ?").run(e.topUpCredits,r),t.prepare("INSERT INTO credit_ledger (id, workspace_id, delta, reason, job_id, note, created_at) VALUES (?, ?, ?, 'topup', NULL, ?, ?)").run(`led_${l().randomUUID().slice(0,8)}`,r,e.topUpCredits,e.note||`Credit pack top-up (+${e.topUpCredits} credits)`,a));t.exec("COMMIT")}catch(e){throw t.exec("ROLLBACK"),e}return N(r)}function q(e){return{id:String(e.id),workspaceId:String(e.workspace_id),contentItemId:e.content_item_id?String(e.content_item_id):null,provider:String(e.provider),externalJobId:e.external_job_id?String(e.external_job_id):null,tier:String(e.tier),resolution:String(e.resolution),durationSeconds:Number(e.duration_seconds),creditsReserved:Number(e.credits_reserved),creditsRefunded:Number(e.credits_refunded),status:String(e.status),outputUrl:e.output_url?String(e.output_url):null,errorMessage:e.error_message?String(e.error_message):null,createdAt:String(e.created_at),updatedAt:String(e.updated_at)}}function Z(e=u){return T().prepare("SELECT * FROM credit_ledger WHERE workspace_id = ? ORDER BY created_at DESC LIMIT 40").all(e).map(e=>({id:String(e.id),workspaceId:String(e.workspace_id),delta:Number(e.delta),reason:String(e.reason),jobId:e.job_id?String(e.job_id):null,note:String(e.note),createdAt:String(e.created_at)}))}function Q(e=u){return T().prepare("SELECT * FROM brand_memories WHERE workspace_id = ? ORDER BY created_at DESC").all(e).map(e=>({id:String(e.id),workspaceId:String(e.workspace_id),rule:String(e.rule),category:String(e.category),source:String(e.source),createdAt:String(e.created_at)}))}function ee(e){let t=T(),r=`mem_${l().randomUUID().slice(0,8)}`,a=new Date().toISOString(),i=e.workspaceId||u;return t.prepare("INSERT INTO brand_memories (id, workspace_id, rule, category, source, created_at) VALUES (?, ?, ?, ?, ?, ?)").run(r,i,e.rule,e.category,e.source,a),{id:r,workspaceId:i,rule:e.rule,category:e.category,source:e.source,createdAt:a}}function et(e){T().prepare("DELETE FROM brand_memories WHERE id = ?").run(e)}function er(e=u){return T().prepare("SELECT * FROM post_metrics WHERE workspace_id = ? ORDER BY synced_at DESC").all(e).map(e=>({id:String(e.id),workspaceId:String(e.workspace_id),contentItemId:String(e.content_item_id),platform:String(e.platform),window:String(e.window),views:Number(e.views),likes:Number(e.likes),comments:Number(e.comments),shares:Number(e.shares),saves:Number(e.saves),engagementRate:Number(e.engagement_rate),syncedAt:String(e.synced_at)}))}function ea(e){let t=T(),r=`met_${l().randomUUID().slice(0,8)}`;return t.prepare(`INSERT INTO post_metrics (id, workspace_id, content_item_id, platform, window, views, likes, comments, shares, saves, engagement_rate, synced_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(r,e.workspaceId,e.contentItemId,e.platform,e.window,e.views,e.likes,e.comments,e.shares,e.saves,e.engagementRate,e.syncedAt),{...e,id:r}}function ei(e=u){let t=er(e),r=new Map;for(let e of t){let t=r.get(e.platform)||{sum:0,count:0};t.sum+=e.engagementRate,t.count+=1,r.set(e.platform,t)}let a="tiktok",i=0;for(let[e,t]of r.entries()){let r=t.sum/Math.max(1,t.count);r>i&&(i=r,a=e)}let n=t.length>0?Number((t.reduce((e,t)=>e+t.engagementRate,0)/t.length).toFixed(1)):12.4;return{generatedAt:new Date().toISOString(),topPlatform:a,bestHookPattern:"Under-2.5s visual motion reveal anchored to @product1 + wet asphalt reflections",avgEngagementRate:n,recommendations:[`Double down on ${"tiktok"===a?"TikTok":a} vertical Seedance 2.5 hooks with product close-ups in frame 1.`,"Keep LinkedIn carousels data-led (specific gram/percentage benchmarks) with zero fluff.","Schedule hero Reels between 18:00–19:30 local time where 48h save rates peak (+28%)."]}}function en(e=u){return{workspace:N(e),brand:v(e),assets:k(e),socialAccounts:A(e),agents:I(e),runs:P(e),campaigns:function(e=u){return T().prepare("SELECT * FROM campaigns WHERE workspace_id = ? ORDER BY created_at DESC LIMIT 20").all(e).map(e=>({id:String(e.id),workspaceId:String(e.workspace_id),title:String(e.title),brief:String(e.brief),source:String(e.source),status:String(e.status),createdAt:String(e.created_at)}))}(e),contentItems:W(e),generationJobs:function(e=u){return T().prepare("SELECT * FROM generation_jobs WHERE workspace_id = ? ORDER BY created_at DESC LIMIT 30").all(e).map(q)}(e),memories:Q(e),metrics:er(e),ledger:Z(e),settings:S(e),retro:ei(e)}}async function eo(e){let t=o().extname(e.filename)||(e.mimeType.includes("png")?".png":".jpg"),r=await (0,p._D)({folder:"assets",extension:t,buffer:e.buffer,contentType:e.mimeType}),a=e.filename.replace(/\.[^/.]+$/,"").replace(/[-_]+/g," "),i=e.visionSummary||`Uploaded ${e.role.replace("_"," ")} reference (${a}) indexed for Seedance 2.5 / 2.0 grounding.`;return function(e){let t=T(),r=`asset_${l().randomUUID().slice(0,8)}`,a=new Date().toISOString();return t.prepare(`INSERT INTO brand_assets (id, workspace_id, tag, name, role, mime_type, storage_key, public_url, width, height, vision_summary, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`).run(r,e.workspaceId,e.tag,e.name,e.role,e.mimeType,e.storageKey,e.publicUrl,e.width,e.height,e.visionSummary,a),m(t.prepare("SELECT * FROM brand_assets WHERE id = ?").get(r))}({workspaceId:e.workspaceId||u,tag:e.tag,name:a||e.tag,role:e.role,mimeType:e.mimeType,storageKey:r.storageKey,publicUrl:r.publicUrl,width:1080,height:1080,visionSummary:i})}},6113:(e,t,r)=>{r.d(t,{Th:()=>a,Tx:()=>i,ZL:()=>n});let a={seedance_2_0_free:{id:"seedance_2_0_free",label:"Seedance 2.0 (Free)",shortLabel:"2.0 Free",badge:"5 cr",routeLabel:"ElevenLabs Seedance 2.0 Fast",description:"Fast 480p/720p drafts, quick B-roll, and rapid prompt iteration.",maxDurationSeconds:5,allowedResolutions:["480p","720p"],defaultResolution:"480p",maxReferences:3,supportsEndFrame:!1,supportsVoiceLock:!1,baseCredits5s:5,elevenLabsModelId:process.env.MODEL_SEEDANCE_2_0_FREE||"bytedance-seedance-v2-fast",requiresProOrByok:!1},seedance_2_5_free:{id:"seedance_2_5_free",label:"Seedance 2.5 (Free)",shortLabel:"2.5 Free",badge:"10 cr",routeLabel:"ElevenLabs Seedance 2.5 Flash / 480p",description:"High-realism hero shots, Start→End frame transitions, and tighter reference lock.",maxDurationSeconds:5,allowedResolutions:["480p"],defaultResolution:"480p",maxReferences:4,supportsEndFrame:!0,supportsVoiceLock:!0,baseCredits5s:10,elevenLabsModelId:process.env.MODEL_SEEDANCE_2_5_FREE||"bytedance-seedance-v2.5",requiresProOrByok:!1},seedance_2_5_pro:{id:"seedance_2_5_pro",label:"Seedance 2.5 (Pro / BYOK)",shortLabel:"2.5 Pro",badge:"1080p",routeLabel:"ElevenLabs Seedance 2.5 Full",description:"Client deliverables in 1080p, 5–30s continuous shots, up to 50 multimodal refs.",maxDurationSeconds:30,allowedResolutions:["480p","720p","1080p"],defaultResolution:"1080p",maxReferences:50,supportsEndFrame:!0,supportsVoiceLock:!0,baseCredits5s:20,elevenLabsModelId:process.env.MODEL_SEEDANCE_2_5_PRO||"bytedance-seedance-v2.5",requiresProOrByok:!0},ai_image:{id:"ai_image",label:"AI Image / Carousel",shortLabel:"AI Image",badge:"2 cr",routeLabel:"ElevenLabs Brand Visuals",description:"High-craft branded static graphics & carousels for LinkedIn, IG & X.",maxDurationSeconds:0,allowedResolutions:["720p","1080p"],defaultResolution:"1080p",maxReferences:6,supportsEndFrame:!1,supportsVoiceLock:!1,baseCredits5s:2,elevenLabsModelId:"elevenlabs-image-v1",requiresProOrByok:!1}};function i(e,t,r,n=!1){if(n)return 0;let o=a[e];if("ai_image"===e)return o.baseCredits5s;let s=Math.max(1,Math.max(4,Math.min(o.maxDurationSeconds,t||5))/5);return Math.max(1,Math.round(o.baseCredits5s*s*("1080p"===r?2:"720p"===r?"seedance_2_0_free"===e?1.2:1.5:1)))}let n=[{id:"free",name:"Free",priceMonthly:0,creditsMonthly:20,brandsLimit:"1 Brand",channelsLimit:"1 Channel",highlights:["20 starter credits (4\xd7 Seedance 2.0 or 2\xd7 2.5)","Approval Mode + Seedance 2.0 & 2.5 Free (480p/5s)","Deterministic Brand Polish (captions + logo)"]},{id:"creator",name:"Creator",priceMonthly:39,creditsMonthly:150,brandsLimit:"1 Brand",channelsLimit:"5 Channels",highlights:["Approval + Hybrid + Autopilot modes","720p/1080p upgrade on approved posts","Weekly Strategy Agent + Brand Memory"]},{id:"growth",name:"Growth",priceMonthly:99,creditsMonthly:500,brandsLimit:"3 Brands",channelsLimit:"Unlimited",highlights:["Full Seedance 2.5 Pro (1080p, up to 30s, multi-ref)","ElevenLabs Voice Lock + looping SFX","48h Analytics Autonomous Learning Loop"]},{id:"agency",name:"Agency",priceMonthly:249,creditsMonthly:1500,brandsLimit:"10 Client Brands",channelsLimit:"Unlimited",highlights:["No-login shareable Client Approval Links","Custom Agent & Sub-Agent Swarm teams","White-label weekly retro + priority queue"]}]}};