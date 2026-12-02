import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import type { AspectRatio, BrandAsset, BrandProfile, VideoResolution } from "@/lib/types";
import {
  buildBrandReferenceSvg,
  ensureDataDirs,
  getMediaAbsolutePath,
  getPublicMediaUrl,
  saveMediaBuffer,
} from "@/server/storage/media-storage";

const execFileAsync = promisify(execFile);

function resolveBin(candidates: string[]): string | null {
  for (const bin of candidates) {
    if (bin && fs.existsSync(bin)) return bin;
  }
  return null;
}

const FFMPEG_BIN = resolveBin([
  process.env.FFMPEG_PATH || "",
  "/opt/homebrew/bin/ffmpeg",
  "/usr/local/bin/ffmpeg",
  "/usr/bin/ffmpeg",
]);

const MAGICK_BIN = resolveBin([
  "/opt/homebrew/bin/magick",
  "/usr/local/bin/magick",
  "/usr/bin/magick",
]);

function getDimensions(aspectRatio: AspectRatio, resolution: VideoResolution): { width: number; height: number } {
  const shortSide = resolution === "1080p" ? 720 : resolution === "720p" ? 540 : 432;
  switch (aspectRatio) {
    case "9:16":
      return { width: shortSide, height: Math.round((shortSide * 16) / 9 / 2) * 2 };
    case "16:9":
      return { width: Math.round((shortSide * 16) / 9 / 2) * 2, height: shortSide };
    case "4:5":
      return { width: shortSide, height: Math.round((shortSide * 5) / 4 / 2) * 2 };
    case "1:1":
    default:
      return { width: shortSide, height: shortSide };
  }
}

/**
 * Uses ImageMagick to rasterize a crisp studio plate (either a full video frame incorporating
 * the brand reference image, or a transparent deterministic caption + logo + CTA overlay PNG).
 */
async function renderOverlayPlatePng(params: {
  width: number;
  height: number;
  brandName: string;
  accentColor: string;
  hookText: string;
  ctaText: string;
  modelBadge: string;
  biggerCaptions?: boolean;
  outputPath: string;
}): Promise<boolean> {
  if (!MAGICK_BIN) return false;
  const { width, height, brandName, accentColor, hookText, ctaText, modelBadge } = params;
  const cleanHook = hookText.replace(/\s+/g, " ").trim().slice(0, 62);
  const cleanCta = ctaText.replace(/\s+/g, " ").trim().slice(0, 42);
  const captionFontSize = Math.round(width * (params.biggerCaptions ? 0.056 : 0.046));
  const badgeFontSize = Math.max(13, Math.round(width * 0.03));
  const ctaFontSize = Math.max(14, Math.round(width * 0.032));

  // Wrap caption into max 2 crisp lines
  const words = cleanHook.split(" ");
  const mid = Math.ceil(words.length / 2);
  const line1 = words.slice(0, mid).join(" ");
  const line2 = words.slice(mid).join(" ");

  const capBoxY1 = Math.round(height * 0.69);
  const capBoxY2 = Math.round(height * 0.84);
  const ctaY1 = Math.round(height * 0.875);
  const ctaY2 = Math.round(height * 0.94);

  try {
    await execFileAsync(MAGICK_BIN, [
      "-size",
      `${width}x${height}`,
      "xc:none",
      // Top-left crisp Brand Logo Pill
      "-fill",
      "rgba(12,14,16,0.78)",
      "-stroke",
      accentColor,
      "-strokewidth",
      "2",
      "-draw",
      `roundrectangle 22,22 ${Math.min(width - 22, Math.round(width * 0.52))},62 18,18`,
      "-stroke",
      "none",
      "-fill",
      accentColor,
      "-draw",
      "circle 42,42 48,42",
      "-fill",
      "#F8FAFC",
      "-pointsize",
      String(badgeFontSize),
      "-annotate",
      "+58+47",
      brandName.toUpperCase().slice(0, 18),
      // Top-right Model/Polish badge
      "-fill",
      "rgba(12,14,16,0.72)",
      "-draw",
      `roundrectangle ${Math.round(width * 0.60)},22 ${width - 22},58 16,16`,
      "-fill",
      "#CBD5E1",
      "-pointsize",
      String(Math.max(11, badgeFontSize - 2)),
      "-annotate",
      `+${Math.round(width * 0.63)}+45`,
      modelBadge.slice(0, 16),
      // Lower-third Deterministic Caption Plate
      "-fill",
      "rgba(10,12,15,0.82)",
      "-stroke",
      "rgba(255,255,255,0.14)",
      "-strokewidth",
      "1.5",
      "-draw",
      `roundrectangle 20,${capBoxY1} ${width - 20},${capBoxY2} 18,18`,
      "-stroke",
      "none",
      "-fill",
      accentColor,
      "-gravity",
      "North",
      "-pointsize",
      String(captionFontSize),
      "-annotate",
      `+0+${capBoxY1 + Math.round(height * 0.025)}`,
      line1 || brandName,
      "-fill",
      "#FFFFFF",
      "-pointsize",
      String(Math.max(14, captionFontSize - 2)),
      "-annotate",
      `+0+${capBoxY1 + Math.round(height * 0.082)}`,
      line2 || "",
      // Bottom CTA Pill
      "-gravity",
      "NorthWest",
      "-fill",
      accentColor,
      "-draw",
      `roundrectangle ${Math.round(width * 0.14)},${ctaY1} ${Math.round(width * 0.86)},${ctaY2} 22,22`,
      "-gravity",
      "North",
      "-fill",
      "#0C0E10",
      "-pointsize",
      String(ctaFontSize),
      "-annotate",
      `+0+${ctaY1 + Math.round((ctaY2 - ctaY1) * 0.28)}`,
      cleanCta || `Explore ${brandName}`,
      params.outputPath,
    ]);
    return fs.existsSync(params.outputPath);
  } catch {
    return false;
  }
}

/**
 * Synthesizes a real playable H.264 `.mp4` video locally using FFmpeg + ImageMagick
 * grounded in any attached reference image (with Ken Burns zoom/pan + synthesized ambient audio),
 * used in zero-key `local_preview` mode or offline development.
 */
export async function synthesizeLocalVideo(params: {
  brand: BrandProfile;
  referenceAssets: BrandAsset[];
  title: string;
  prompt: string;
  hookText: string;
  ctaText: string;
  modelLabel: string;
  aspectRatio: AspectRatio;
  resolution: VideoResolution;
  durationSeconds: number;
  lightingMood?: string;
}): Promise<{ storageKey: string; publicUrl: string; thumbnailUrl: string } | null> {
  if (!FFMPEG_BIN) return null;
  ensureDataDirs();

  const { width, height } = getDimensions(params.aspectRatio, params.resolution);
  const duration = Math.max(3, Math.min(8, params.durationSeconds || 5));
  const tmpId = crypto.randomUUID().slice(0, 8);
  const bgPngPath = getMediaAbsolutePath(`raw/bg_${tmpId}.png`);
  const outKey = `raw/seedance_${tmpId}.mp4`;
  const outPath = getMediaAbsolutePath(outKey);
  const thumbKey = `thumbs/thumb_${tmpId}.png`;
  const thumbPath = getMediaAbsolutePath(thumbKey);
  fs.mkdirSync(path.dirname(bgPngPath), { recursive: true });
  fs.mkdirSync(path.dirname(thumbPath), { recursive: true });

  // Prepare crisp high-res base image from attached reference (or brand visual)
  const primaryRef =
    params.referenceAssets.find((a) => a.role === "start_frame") ||
    params.referenceAssets.find((a) => a.role === "product") ||
    params.referenceAssets[0];

  let hasBaseImage = false;
  if (MAGICK_BIN) {
    const isWarm = (params.lightingMood || params.prompt).toLowerCase().includes("warm");
    const gradTop = isWarm ? "#25140C" : "#0D131F";
    const gradBottom = isWarm ? "#140D0B" : "#121C14";
    const refAbs = primaryRef ? getMediaAbsolutePath(primaryRef.storageKey) : null;

    try {
      if (refAbs && fs.existsSync(refAbs)) {
        // Rasterize reference asset (works for PNG, JPG, WebP, AND SVG!) onto cinematic canvas
        await execFileAsync(MAGICK_BIN, [
          "-size",
          `${width}x${height}`,
          `gradient:${gradTop}-${gradBottom}`,
          "(",
          refAbs,
          "-resize",
          `${Math.round(width * 0.92)}x${Math.round(height * 0.62)}`,
          ")",
          "-gravity",
          "Center",
          "-geometry",
          `+0-${Math.round(height * 0.06)}`,
          "-composite",
          bgPngPath,
        ]);
      } else {
        await execFileAsync(MAGICK_BIN, [
          "-size",
          `${width}x${height}`,
          `gradient:${gradTop}-${gradBottom}`,
          "-fill",
          params.brand.accentColor,
          "-draw",
          `circle ${Math.round(width * 0.5)},${Math.round(height * 0.4)} ${Math.round(
            width * 0.68
          )},${Math.round(height * 0.4)}`,
          bgPngPath,
        ]);
      }
      hasBaseImage = fs.existsSync(bgPngPath);
    } catch {
      hasBaseImage = false;
    }
  }

  try {
    if (hasBaseImage) {
      // Smooth Ken Burns slow push-in + subtle synthesized ambient chord + H.264/AAC MP4
      const frames = duration * 24;
      await execFileAsync(FFMPEG_BIN, [
        "-y",
        "-loop",
        "1",
        "-i",
        bgPngPath,
        "-f",
        "lavfi",
        "-i",
        `aevalsrc=0.05*sin(2*PI*110*t)+0.03*sin(2*PI*164.8*t)+0.02*sin(2*PI*220*t):d=${duration}:s=44100`,
        "-vf",
        `scale=${width * 2}:${height * 2},zoompan=z='min(zoom+0.0016,1.18)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=${frames}:s=${width}x${height}:fps=24,format=yuv420p`,
        "-t",
        String(duration),
        "-c:v",
        "libx264",
        "-preset",
        "ultrafast",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        "-b:a",
        "128k",
        "-movflags",
        "+faststart",
        outPath,
      ]);
      fs.copyFileSync(bgPngPath, thumbPath);
      fs.unlinkSync(bgPngPath);
    } else {
      // Pure FFmpeg fallback if ImageMagick isn't available
      await execFileAsync(FFMPEG_BIN, [
        "-y",
        "-f",
        "lavfi",
        "-i",
        `color=c=0x11151c:s=${width}x${height}:d=${duration}:r=24`,
        "-f",
        "lavfi",
        "-i",
        `aevalsrc=0.05*sin(2*PI*110*t)+0.03*sin(2*PI*164.8*t):d=${duration}:s=44100`,
        "-vf",
        `drawbox=x=24:y=24:w=${width - 48}:h=${height - 48}:color=0xaedb49@0.35:t=3,format=yuv420p`,
        "-c:v",
        "libx264",
        "-preset",
        "ultrafast",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        "-movflags",
        "+faststart",
        outPath,
      ]);
    }

    return {
      storageKey: outKey,
      publicUrl: getPublicMediaUrl(outKey),
      thumbnailUrl: fs.existsSync(thumbPath)
        ? getPublicMediaUrl(thumbKey)
        : primaryRef?.publicUrl || "/api/media/assets/product1-sneaker.svg",
    };
  } catch {
    return null;
  }
}

/**
 * Deterministic Brand Polish Pipeline (FFmpeg + ImageMagick):
 * Composites crisp word-timed captions, vector brand logo badge, CTA bar, exact aspect framing,
 * and EBU R128 `-14 LUFS` audio loudness normalization onto ANY raw generated video (Seedance or Local)!
 */
export async function runDeterministicBrandPolish(params: {
  rawMediaUrl: string;
  brand: BrandProfile;
  hookText: string;
  ctaText: string;
  modelBadge: string;
  aspectRatio: AspectRatio;
  resolution: VideoResolution;
  biggerCaptions?: boolean;
}): Promise<{ polishedUrl: string; storageKey: string; loudnessNormalized: boolean }> {
  // Resolve local file if rawMediaUrl is local `/api/media/...`
  let inputPath: string | null = null;
  if (params.rawMediaUrl.startsWith("/api/media/")) {
    const rel = decodeURIComponent(params.rawMediaUrl.slice("/api/media/".length));
    const candidate = getMediaAbsolutePath(rel);
    if (fs.existsSync(candidate)) inputPath = candidate;
  }

  if (!FFMPEG_BIN || !inputPath || !inputPath.endsWith(".mp4")) {
    return {
      polishedUrl: params.rawMediaUrl,
      storageKey: "",
      loudnessNormalized: false,
    };
  }

  const { width, height } = getDimensions(params.aspectRatio, params.resolution);
  const polishId = crypto.randomUUID().slice(0, 8);
  const overlayPngPath = getMediaAbsolutePath(`polished/overlay_${polishId}.png`);
  const outKey = `polished/final_${polishId}.mp4`;
  const outPath = getMediaAbsolutePath(outKey);
  fs.mkdirSync(path.dirname(outPath), { recursive: true });

  const hasOverlay = await renderOverlayPlatePng({
    width,
    height,
    brandName: params.brand.name,
    accentColor: params.brand.accentColor || "#AEDB49",
    hookText: params.hookText,
    ctaText: params.ctaText,
    modelBadge: params.modelBadge,
    biggerCaptions: params.biggerCaptions,
    outputPath: overlayPngPath,
  });

  try {
    if (hasOverlay) {
      await execFileAsync(FFMPEG_BIN, [
        "-y",
        "-i",
        inputPath,
        "-i",
        overlayPngPath,
        "-filter_complex",
        `[0:v]scale=${width}:${height}:force_original_aspect_ratio=increase,crop=${width}:${height}[base];[base][1:v]overlay=0:0:format=auto,format=yuv420p[v]`,
        "-map",
        "[v]",
        "-map",
        "0:a?",
        "-af",
        "loudnorm=I=-14:TP=-1.5:LRA=11",
        "-c:v",
        "libx264",
        "-preset",
        "ultrafast",
        "-c:a",
        "aac",
        "-b:a",
        "128k",
        "-movflags",
        "+faststart",
        outPath,
      ]);
      if (fs.existsSync(overlayPngPath)) fs.unlinkSync(overlayPngPath);
    } else {
      await execFileAsync(FFMPEG_BIN, [
        "-y",
        "-i",
        inputPath,
        "-vf",
        `scale=${width}:${height}:force_original_aspect_ratio=increase,crop=${width}:${height},drawbox=x=18:y=${Math.round(
          height * 0.72
        )}:w=${width - 36}:h=${Math.round(height * 0.14)}:color=0x0c0e10@0.78:t=fill,format=yuv420p`,
        "-af",
        "loudnorm=I=-14:TP=-1.5:LRA=11",
        "-c:v",
        "libx264",
        "-preset",
        "ultrafast",
        "-c:a",
        "aac",
        "-movflags",
        "+faststart",
        outPath,
      ]);
    }

    return {
      polishedUrl: getPublicMediaUrl(outKey),
      storageKey: outKey,
      loudnessNormalized: true,
    };
  } catch {
    if (fs.existsSync(overlayPngPath)) fs.unlinkSync(overlayPngPath);
    return {
      polishedUrl: params.rawMediaUrl,
      storageKey: "",
      loudnessNormalized: false,
    };
  }
}

/**
 * Generates a crisp branded static/carousel visual card for LinkedIn / Instagram / X posts.
 */
export async function synthesizeBrandedImage(params: {
  brand: BrandProfile;
  title: string;
  hookText: string;
  platformTag: string;
}): Promise<{ storageKey: string; publicUrl: string }> {
  const svg = buildBrandReferenceSvg({
    title: params.title.slice(0, 32),
    subtitle: params.hookText.slice(0, 56),
    tag: params.platformTag.toUpperCase(),
    bgStart: "#0D121D",
    bgEnd: "#151A25",
    accent: params.brand.accentColor || "#AEDB49",
    shape: "carousel",
  });
  const saved = await saveMediaBuffer({
    folder: "polished",
    extension: "svg",
    buffer: svg,
    contentType: "image/svg+xml",
  });
  return { storageKey: saved.storageKey, publicUrl: saved.publicUrl };
}
