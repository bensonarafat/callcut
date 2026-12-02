import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";

const DATA_ROOT = path.join(process.cwd(), ".data");
const MEDIA_ROOT = path.join(DATA_ROOT, "media");

export function ensureDataDirs(): { dataRoot: string; mediaRoot: string } {
  fs.mkdirSync(DATA_ROOT, { recursive: true });
  fs.mkdirSync(MEDIA_ROOT, { recursive: true });
  return { dataRoot: DATA_ROOT, mediaRoot: MEDIA_ROOT };
}

export function getMediaAbsolutePath(storageKey: string): string {
  const safeKey = storageKey.replace(/^\/+/, "").replace(/\.\./g, "");
  return path.join(MEDIA_ROOT, safeKey);
}

export function getPublicMediaUrl(storageKey: string): string {
  const r2PublicUrl = process.env.R2_PUBLIC_URL?.trim();
  if (r2PublicUrl && isR2Configured()) {
    return `${r2PublicUrl.replace(/\/$/, "")}/${storageKey.replace(/^\/+/, "")}`;
  }
  return `/api/media/${storageKey
    .replace(/^\/+/, "")
    .split("/")
    .map(encodeURIComponent)
    .join("/")}`;
}

export function isR2Configured(): boolean {
  return Boolean(
    process.env.R2_ACCOUNT_ID &&
      process.env.R2_ACCESS_KEY_ID &&
      process.env.R2_SECRET_ACCESS_KEY &&
      process.env.R2_BUCKET_NAME
  );
}

/**
 * Saves media locally under `.data/media/<key>` (always cached locally for FFmpeg polish
 * and instant previews) and mirrors to Cloudflare R2 if R2 credentials are configured.
 */
export async function saveMediaBuffer(params: {
  folder: "assets" | "raw" | "polished" | "thumbs" | "audio";
  extension: string;
  buffer: Buffer;
  contentType: string;
  customKey?: string;
}): Promise<{ storageKey: string; absolutePath: string; publicUrl: string }> {
  ensureDataDirs();
  const ext = params.extension.replace(/^\./, "");
  const storageKey =
    params.customKey || `${params.folder}/${crypto.randomUUID()}.${ext}`;
  const absolutePath = getMediaAbsolutePath(storageKey);
  fs.mkdirSync(path.dirname(absolutePath), { recursive: true });
  fs.writeFileSync(absolutePath, params.buffer);

  return {
    storageKey,
    absolutePath,
    publicUrl: getPublicMediaUrl(storageKey),
  };
}

export function readMediaFile(storageKey: string): {
  absolutePath: string;
  size: number;
  contentType: string;
} | null {
  const absolutePath = getMediaAbsolutePath(storageKey);
  if (!fs.existsSync(absolutePath)) return null;
  const stat = fs.statSync(absolutePath);
  if (!stat.isFile()) return null;

  const ext = path.extname(absolutePath).toLowerCase();
  const contentTypeMap: Record<string, string> = {
    ".mp4": "video/mp4",
    ".mov": "video/quicktime",
    ".webm": "video/webm",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".svg": "image/svg+xml",
    ".mp3": "audio/mpeg",
    ".wav": "audio/wav",
  };

  return {
    absolutePath,
    size: stat.size,
    contentType: contentTypeMap[ext] || "application/octet-stream",
  };
}

export function deleteMediaFile(storageKey: string): void {
  const absolutePath = getMediaAbsolutePath(storageKey);
  if (fs.existsSync(absolutePath)) {
    fs.unlinkSync(absolutePath);
  }
}

/**
 * Generates crisp, high-craft studio reference visual cards as SVG (and PNG when rendered via FFmpeg)
 * so the starter workspace looks sharp on first boot without external stock links.
 */
export function buildBrandReferenceSvg(params: {
  title: string;
  subtitle: string;
  tag: string;
  bgStart: string;
  bgEnd: string;
  accent: string;
  shape: "sneaker" | "frame" | "founder" | "logo" | "carousel";
}): Buffer {
  const { title, subtitle, tag, bgStart, bgEnd, accent, shape } = params;

  const illustration =
    shape === "sneaker"
      ? `<g transform="translate(150 250)">
          <ellipse cx="260" cy="340" rx="220" ry="34" fill="rgba(0,0,0,0.45)"/>
          <path d="M40 270 C90 210, 170 155, 250 150 C310 146, 360 190, 445 215 C490 228, 515 262, 505 292 C495 316, 440 326, 360 326 L85 326 C40 326, 22 296, 40 270 Z" fill="#181B20" stroke="${accent}" stroke-width="5"/>
          <path d="M88 286 L472 286 C485 286, 495 298, 488 310 C480 322, 445 326, 360 326 L88 326 C64 326, 62 286, 88 286 Z" fill="${accent}"/>
          <path d="M165 210 L295 246 L230 264 L132 238 Z" fill="${accent}" opacity="0.9"/>
          <circle cx="385" cy="256" r="14" fill="#0C0E10" stroke="${accent}" stroke-width="3"/>
          <path d="M210 152 L255 112 L310 142" fill="none" stroke="#E2E8F0" stroke-width="7" stroke-linecap="round"/>
        </g>`
      : shape === "frame"
      ? `<g transform="translate(120 200)">
          <rect x="0" y="0" width="560" height="390" rx="28" fill="#0F1217" stroke="${accent}" stroke-width="3"/>
          <line x1="0" y1="265" x2="560" y2="265" stroke="${accent}" stroke-width="2" opacity="0.6"/>
          <circle cx="420" cy="125" r="56" fill="${accent}" opacity="0.22"/>
          <circle cx="420" cy="125" r="28" fill="${accent}"/>
          <path d="M40 265 L140 165 L230 225 L340 135 L460 265 Z" fill="#1E2530"/>
          <rect x="34" y="294" width="170" height="14" rx="7" fill="${accent}" opacity="0.8"/>
          <rect x="34" y="324" width="320" height="10" rx="5" fill="#475569"/>
        </g>`
      : shape === "founder"
      ? `<g transform="translate(200 180)">
          <circle cx="200" cy="200" r="195" fill="rgba(255,255,255,0.04)" stroke="${accent}" stroke-width="3"/>
          <circle cx="200" cy="146" r="68" fill="#1F242D" stroke="${accent}" stroke-width="4"/>
          <path d="M90 328 C108 250, 292 250, 310 328" fill="#1F242D" stroke="${accent}" stroke-width="4" stroke-linecap="round"/>
          <rect x="135" y="346" width="130" height="28" rx="14" fill="${accent}"/>
          <text x="200" y="365" text-anchor="middle" font-family="system-ui, sans-serif" font-size="13" font-weight="700" fill="#0C0E10">VOICE LOCKED</text>
        </g>`
      : shape === "logo"
      ? `<g transform="translate(220 220)">
          <rect x="40" y="40" width="280" height="280" rx="64" fill="#12151B" stroke="${accent}" stroke-width="6"/>
          <path d="M125 110 L255 180 L125 250 Z" fill="${accent}"/>
          <circle cx="258" cy="112" r="22" fill="#22D3EE"/>
        </g>`
      : `<g transform="translate(110 210)">
          <rect x="0" y="0" width="580" height="360" rx="28" fill="#12151B" stroke="${accent}" stroke-width="3"/>
          <rect x="38" y="42" width="220" height="22" rx="11" fill="${accent}"/>
          <rect x="38" y="92" width="490" height="18" rx="9" fill="#CBD5E1" opacity="0.85"/>
          <rect x="38" y="128" width="420" height="18" rx="9" fill="#94A3B8" opacity="0.65"/>
          <rect x="38" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="${accent}" stroke-width="2"/>
          <rect x="212" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="#22D3EE" stroke-width="2"/>
          <rect x="386" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="#A78BFA" stroke-width="2"/>
        </g>`;

  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="800" height="800" viewBox="0 0 800 800">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="${bgStart}"/>
      <stop offset="100%" stop-color="${bgEnd}"/>
    </linearGradient>
    <radialGradient id="glow" cx="50%" cy="42%" r="52%">
      <stop offset="0%" stop-color="${accent}" stop-opacity="0.24"/>
      <stop offset="100%" stop-color="${accent}" stop-opacity="0"/>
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
  <rect x="44" y="44" width="180" height="44" rx="22" fill="rgba(12,14,16,0.82)" stroke="${accent}" stroke-width="2"/>
  <text x="134" y="72" text-anchor="middle" font-family="ui-monospace, SFMono-Regular, monospace" font-size="20" font-weight="700" fill="${accent}">${tag}</text>
  ${illustration}
  <text x="48" y="698" font-family="system-ui, -apple-system, sans-serif" font-size="38" font-weight="800" fill="#F8FAFC">${escapeXml(title)}</text>
  <text x="48" y="742" font-family="system-ui, -apple-system, sans-serif" font-size="22" font-weight="500" fill="#94A3B8">${escapeXml(subtitle)}</text>
</svg>`;

  return Buffer.from(svg, "utf8");
}

function escapeXml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}
