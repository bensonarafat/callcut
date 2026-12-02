# Callcut ElevenLabs Unified Proxy (Cloudflare Workers + R2 + D1)

Thin serverless gateway that keeps your commercial ElevenLabs API key off client devices while powering **Seedance 2.0 Free**, **Seedance 2.5 Free**, **Seedance 2.5 Pro**, **ElevenLabs Scribe**, and **Sound Effects (SFX)** from one unified credit pool.

## Quick Setup

```bash
cd Backend/elevenlabs-proxy
npm install

# 1. Create D1 database & apply credit ledger schema
npx wrangler d1 create callcut-credits
# Paste the returned database_id into wrangler.toml, then:
npx wrangler d1 execute callcut-credits --remote --file=./schema.sql

# 2. Create 24h temporary reference R2 bucket
npx wrangler r2 bucket create callcut-temp-refs

# 3. Store your commercial ElevenLabs API key as a Worker secret
npx wrangler secret put ELEVENLABS_API_KEY

# 4. Deploy
npx wrangler deploy
```

Then in **Callcut Studio → Settings → Video & ElevenLabs**, choose **Callcut Proxy (Free / Pro Credits)** and paste your deployed Worker URL.
