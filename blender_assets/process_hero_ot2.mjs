// Authentic HD-2D Character Sprite & Normal-Map Processor (Octopath Traveler 2 / Wandering Sword pipeline)
// Features:
//   1. Loads raw AI turnaround (5-view) or animation grid (4x2 walk / 4x1 action) PNG/JPG
//   2. Flood-fill white-background matting + edge white-halo despilling (protects ivory robes!)
//   3. Auto-detects 5 character islands OR slices exact cols x rows grid
//   4. Aligns onto crisp native 64x80 pixel grid (effective hero height ~60px -> ~36 px/m matching world!)
//   5. Locked <=24-color palette (Median-Cut + K-Means from turnaround, saved to JSON & reused on all anims!)
//   6. Mirrors right-facing views (d1,d2,d3) -> left-facing views (d7,d6,d5) with exact pixel symmetry
//   7. Synthesizes cylindrical + head-dome + cloth-fold 2D tangent-space Normal Maps (*_normal.png)
//   8. Outputs Godot-ready lossless .import sidecars (filter_nearest / mipmaps off) + 4x QA review sheet!
//
// Usage:
//   Turnaround (5 views -> idle_d0..d7 + palette.json + normal maps):
//     node blender_assets/process_hero_ot2.mjs --mode turnaround --in assets/refs/hero_v4_weaponless_ref.jpg --outDir assets/sprites/hero_ot2
//   Walk/Action Grid (4x2 or 4x1 -> walk_d{dir}_f0..7 + normal maps using locked palette):
//     node blender_assets/process_hero_ot2.mjs --mode grid --in <img.jpg> --outDir assets/sprites/hero_ot2 --prefix walk_d1_f --cols 4 --rows 2 --mirrorPrefix walk_d7_f

import { readFileSync, writeFileSync, existsSync, mkdirSync, unlinkSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { resolve, extname, dirname, join } from 'node:path';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const { floor, ceil, round, min, max, sqrt, abs, pow, hypot } = Math;

function parseArgs(argv) {
  const args = {
    mode: 'turnaround', // turnaround | grid | strip8
    in: '',
    outDir: 'assets/sprites/hero_ot2',
    reviewDir: 'blender_assets/hero_review',
    palettePath: '',
    prefix: 'idle_d',
    mirrorPrefix: '',
    mirrorHalfWalk: false, // for d0/d4 4x1 -> 8 frames mirrored
    order: '',             // optional comma-separated frame reorder indices e.g. "1,2,3,0"
    rowPrefixes: '',       // for 5x2 action sheets: e.g. "atk_d,cmd_d" -> exports 8 dirs per row!
    cols: 4,
    rows: 2,
    w: 64,
    h: 80,
    charH: 60,       // target visible pixel height (~36.4 px/m at 1.65m visual height)
    footY: 76,       // exact boot-sole bottom row (inclusive, leaves 3px bottom pad)
    colors: 24,
    bgTol: 26,       // conservative white-bg tolerance so warm ivory robes stay untouched!
    normalStrength: 1.65,
    reviewName: 'qa_hero_ot2_idle.png',
  };
  for (let i = 2; i < argv.length; i++) {
    const k = argv[i];
    if (k.startsWith('--')) {
      const key = k.slice(2);
      const val = argv[i + 1];
      if (val !== undefined && !val.startsWith('--')) {
        const strKeys = new Set(['mode', 'in', 'outDir', 'reviewDir', 'palettePath', 'prefix', 'mirrorPrefix', 'reviewName', 'order', 'rowPrefixes']);
        args[key] = strKeys.has(key) || isNaN(Number(val)) ? val : Number(val);
        i++;
      } else {
        args[key] = true;
      }
    }
  }
  if (!args.palettePath) {
    args.palettePath = join(args.outDir, 'palette.json');
  }
  return args;
}

// ---- Pure-Node PNG Decode/Encode ----
function decodePNG(buf) {
  let pos = 8, w = 0, h = 0, bitDepth = 0, colorType = 0;
  const idatParts = [];
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos);
    const type = buf.subarray(pos + 4, pos + 8).toString('ascii');
    const data = buf.subarray(pos + 8, pos + 8 + len);
    pos += 12 + len;
    if (type === 'IHDR') {
      w = data.readUInt32BE(0); h = data.readUInt32BE(4);
      bitDepth = data[8]; colorType = data[9];
    } else if (type === 'IDAT') idatParts.push(data);
    else if (type === 'IEND') break;
  }
  if (bitDepth !== 8 || (colorType !== 2 && colorType !== 6)) {
    throw new Error(`Unsupported PNG: bitDepth=${bitDepth} colorType=${colorType}`);
  }
  const bpp = colorType === 6 ? 4 : 3;
  const stride = w * bpp;
  const raw = inflateSync(Buffer.concat(idatParts));
  const out = new Uint8Array(w * h * 4);
  const prev = new Uint8Array(stride);
  const cur = new Uint8Array(stride);
  const paeth = (a, b, c) => {
    const p = a + b - c;
    const pa = abs(p - a), pb = abs(p - b), pc = abs(p - c);
    return pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
  };
  for (let y = 0; y < h; y++) {
    const rowOff = y * (stride + 1);
    const ftype = raw[rowOff];
    for (let i = 0; i < stride; i++) {
      const x = raw[rowOff + 1 + i];
      const a = i >= bpp ? cur[i - bpp] : 0;
      const b = prev[i];
      const c = i >= bpp ? prev[i - bpp] : 0;
      let val = x;
      if (ftype === 1) val = (x + a) & 0xff;
      else if (ftype === 2) val = (x + b) & 0xff;
      else if (ftype === 3) val = (x + ((a + b) >> 1)) & 0xff;
      else if (ftype === 4) val = (x + paeth(a, b, c)) & 0xff;
      cur[i] = val;
    }
    for (let x = 0; x < w; x++) {
      const si = x * bpp, di = (y * w + x) * 4;
      out[di] = cur[si]; out[di + 1] = cur[si + 1]; out[di + 2] = cur[si + 2];
      out[di + 3] = bpp === 4 ? cur[si + 3] : 255;
    }
    prev.set(cur);
  }
  return { w, h, data: out };
}

function uint32(n) { const b = Buffer.alloc(4); b.writeUInt32BE(n >>> 0); return b; }
function makeChunk(type, bytes) {
  const body = Buffer.concat([Buffer.from(type), bytes]);
  return Buffer.concat([uint32(bytes.length), body, uint32(crc32(body))]);
}
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc(h * (1 + w * 4));
  for (let y = 0; y < h; y++) {
    const rowOff = y * (1 + w * 4);
    raw[rowOff] = 0;
    for (let x = 0; x < w * 4; x++) raw[rowOff + 1 + x] = rgba[y * w * 4 + x];
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    makeChunk('IHDR', ihdr),
    makeChunk('IDAT', deflateSync(raw, { level: 9 })),
    makeChunk('IEND', Buffer.alloc(0)),
  ]);
}

function loadImage(filePath) {
  const absPath = resolve(filePath);
  const ext = extname(absPath).toLowerCase();
  if (ext === '.png') return decodePNG(readFileSync(absPath));
  const tmpPng = absPath + '.__tmp_hero.png';
  const ps = `Add-Type -AssemblyName System.Drawing; $img = [System.Drawing.Image]::FromFile('${absPath.replace(/'/g, "''")}'); $bmp = New-Object System.Drawing.Bitmap($img); $bmp.Save('${tmpPng.replace(/'/g, "''")}', [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose(); $img.Dispose();`;
  execFileSync('powershell', ['-NoProfile', '-Command', ps], { stdio: 'pipe' });
  try {
    return decodePNG(readFileSync(tmpPng));
  } finally {
    if (existsSync(tmpPng)) unlinkSync(tmpPng);
  }
}

// ---- Flood-fill white background matting (border-seeded + interior white holes like arm-torso gaps!) ----
function matteWhiteBackground(img, bgTol) {
  const { w, h, data } = img;
  // Estimate pure border background color (usually ~255,255,255)
  let br = 0, bg = 0, bb = 0, bc = 0;
  for (let x = 0; x < w; x += 4) {
    for (const y of [0, 1, h - 2, h - 1]) {
      const i = (y * w + x) * 4;
      br += data[i]; bg += data[i + 1]; bb += data[i + 2]; bc++;
    }
  }
  br /= bc; bg /= bc; bb /= bc;
  const isBg = (i) => {
    const r = data[i], g = data[i + 1], b = data[i + 2], a = data[i + 3];
    if (a < 128) return true;
    // Pure white / near-neutral high-luminance background (distinguishes from warm cream/ivory robe!)
    const maxC = max(r, g, b), minC = min(r, g, b);
    const chroma = maxC - minC;
    const d = hypot(r - br, g - bg, b - bb);
    return d <= bgTol && chroma <= 12 && minC >= 232;
  };

  const bgMask = new Uint8Array(w * h);
  const queue = new Int32Array(w * h);
  let qh = 0, qt = 0;
  const push = (idx) => {
    if (bgMask[idx]) return;
    if (isBg(idx * 4)) { bgMask[idx] = 1; queue[qt++] = idx; }
  };
  for (let x = 0; x < w; x++) { push(x); push((h - 1) * w + x); }
  for (let y = 0; y < h; y++) { push(y * w); push(y * w + (w - 1)); }
  while (qh < qt) {
    const idx = queue[qh++];
    const x = idx % w, y = (idx - x) / w;
    if (x > 0) push(idx - 1);
    if (x + 1 < w) push(idx + 1);
    if (y > 0) push(idx - w);
    if (y + 1 < h) push(idx + w);
  }

  // Also clear pure-white enclosed gaps (e.g., negative space between arms & torso, or between legs/ribbons!)
  // Safe because ivory outer robe has warm hue (#f0ece1, minC < 236 or chroma >= 8), whereas background is pure #FFFFFF (>=247)!
  const visitedHole = new Uint8Array(w * h);
  for (let y = 1; y < h - 1; y++) {
    for (let x = 1; x < w - 1; x++) {
      const idx = y * w + x;
      if (bgMask[idx] || visitedHole[idx]) continue;
      const i = idx * 4;
      const r = data[i], g = data[i + 1], b = data[i + 2];
      if (r >= 246 && g >= 246 && b >= 246 && (max(r, g, b) - min(r, g, b)) <= 5) {
        // BFS connected pure-white pocket
        let hq = [idx];
        visitedHole[idx] = 1;
        let ptr = 0;
        let touchesDarkOutline = 0, borderCount = 0;
        while (ptr < hq.length) {
          const c = hq[ptr++];
          const cx = c % w, cy = (c - cx) / w;
          for (const [dx, dy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
            const nx = cx + dx, ny = cy + dy;
            if (nx < 0 || nx >= w || ny < 0 || ny >= h) continue;
            const ni = ny * w + nx;
            if (bgMask[ni] || visitedHole[ni]) continue;
            const pi = ni * 4;
            const nr = data[pi], ng = data[pi + 1], nb = data[pi + 2];
            if (nr >= 244 && ng >= 244 && nb >= 244 && (max(nr, ng, nb) - min(nr, ng, nb)) <= 7) {
              visitedHole[ni] = 1;
              hq.push(ni);
            } else {
              borderCount++;
              const luma = 0.299 * nr + 0.587 * ng + 0.114 * nb;
              if (luma < 135) touchesDarkOutline++;
            }
          }
        }
        // Cut interior pure-white pockets (either dark-outlined arm/leg gaps OR pure #FFFFFF pockets trapped between ivory ribbons)
        if (hq.length >= 4 && borderCount > 0 && ((touchesDarkOutline / borderCount) >= 0.45 || hq.every((c) => {
          const p = c * 4;
          return data[p] >= 250 && data[p + 1] >= 250 && data[p + 2] >= 250;
        }))) {
          for (const c of hq) bgMask[c] = 1;
        }
      }
    }
  }

  // Peel 1px bright/neutral JPEG compression halo touching background
  const haloPeel = new Uint8Array(w * h);
  for (let y = 1; y < h - 1; y++) {
    for (let x = 1; x < w - 1; x++) {
      const idx = y * w + x;
      if (bgMask[idx]) continue;
      if (!(bgMask[idx - 1] || bgMask[idx + 1] || bgMask[idx - w] || bgMask[idx + w])) continue;
      const i = idx * 4;
      const r = data[i], g = data[i + 1], b = data[i + 2];
      const luma = 0.299 * r + 0.587 * g + 0.114 * b;
      if (luma > 188 && (max(r, g, b) - min(r, g, b)) < 18) {
        haloPeel[idx] = 1;
      }
    }
  }
  const out = new Uint8Array(data);
  for (let idx = 0; idx < w * h; idx++) {
    if (bgMask[idx] || haloPeel[idx]) {
      out[idx * 4 + 3] = 0;
    } else {
      out[idx * 4 + 3] = 255;
    }
  }
  return { w, h, data: out };
}

// ---- Find 5 horizontal character islands from turnaround sheet ----
function detectTurnaroundIslands(img, expected = 5) {
  const { w, h, data } = img;
  const colCounts = new Int32Array(w);
  for (let x = 0; x < w; x++) {
    let c = 0;
    for (let y = 0; y < h; y++) {
      if (data[(y * w + x) * 4 + 3] > 128) c++;
    }
    colCounts[x] = c;
  }
  const spans = [];
  let inSpan = false, s0 = 0;
  for (let x = 0; x < w; x++) {
    if (colCounts[x] >= 3 && !inSpan) { inSpan = true; s0 = x; }
    else if ((colCounts[x] < 3 || x === w - 1) && inSpan) {
      const s1 = colCounts[x] >= 3 ? x : x - 1;
      inSpan = false;
      if (s1 - s0 >= 12) spans.push({ x0: s0, x1: s1 });
    }
  }
  // Merge tiny horizontal gaps (e.g. a floating ribbon tip) if > expected islands
  while (spans.length > expected) {
    let bestGap = 1e9, bestIdx = 0;
    for (let i = 0; i < spans.length - 1; i++) {
      const gap = spans[i + 1].x0 - spans[i].x1;
      if (gap < bestGap) { bestGap = gap; bestIdx = i; }
    }
    spans[bestIdx].x1 = spans[bestIdx + 1].x1;
    spans.splice(bestIdx + 1, 1);
  }
  if (spans.length !== expected) {
    throw new Error(`Expected ${expected} character islands, detected ${spans.length}: ${JSON.stringify(spans)}`);
  }
  return spans.map((sp) => {
    let y0 = h, y1 = -1;
    for (let y = 0; y < h; y++) {
      for (let x = sp.x0; x <= sp.x1; x++) {
        if (data[(y * w + x) * 4 + 3] > 128) {
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
    }
    return { x0: sp.x0, x1: sp.x1, y0, y1 };
  });
}

// ---- Crisp pixel-grid resampling (median foreground color + coverage threshold, ZERO mixels) ----
function resampleCharacterBox(img, box, dstW, dstH, targetCharH, footY, scaleOverride = null) {
  const { w, h, data } = img;
  const bw = box.x1 - box.x0 + 1;
  const bh = box.y1 - box.y0 + 1;
  // Use shared vertical scale across all views so head/height stays 100% locked!
  const scale = scaleOverride !== null ? scaleOverride : (targetCharH / bh);
  const outW = bw * scale;
  const outH = bh * scale;
  // Anchor bottom of character (boot sole) strictly at footY, horizontally centered!
  const offX = (dstW - outW) * 0.5;
  const offY = (footY + 1) - outH;

  const out = new Uint8Array(dstW * dstH * 4);
  for (let dy = 0; dy < dstH; dy++) {
    const sy0 = box.y0 + (dy - offY) / scale;
    const sy1 = box.y0 + (dy + 1 - offY) / scale;
    const iy0 = max(box.y0, floor(sy0));
    const iy1 = min(box.y1, ceil(sy1) - 1);
    if (iy0 > iy1) continue;
    for (let dx = 0; dx < dstW; dx++) {
      const sx0 = box.x0 + (dx - offX) / scale;
      const sx1 = box.x0 + (dx + 1 - offX) / scale;
      const ix0 = max(box.x0, floor(sx0));
      const ix1 = min(box.x1, ceil(sx1) - 1);
      if (ix0 > ix1) continue;

      let total = 0, opaque = 0;
      const rs = [], gs = [], bs = [];
      let darkCount = 0;
      let darkR = 0, darkG = 0, darkB = 0;
      for (let sy = iy0; sy <= iy1; sy++) {
        for (let sx = ix0; sx <= ix1; sx++) {
          total++;
          const pi = (sy * w + sx) * 4;
          if (data[pi + 3] > 128) {
            opaque++;
            const r = data[pi], g = data[pi + 1], b = data[pi + 2];
            rs.push(r); gs.push(g); bs.push(b);
            const lum = 0.299 * r + 0.587 * g + 0.114 * b;
            if (lum < 72) { darkCount++; darkR += r; darkG += g; darkB += b; }
          }
        }
      }
      if (total > 0 && opaque / total >= 0.44) {
        const di = (dy * dstW + dx) * 4;
        // Preserve crisp 1px dark outlines & sharp eye pixels (prevent thin eyes/outlines from washing out!)
        if (darkCount >= max(1, ceil(opaque * 0.36))) {
          out[di] = round(darkR / darkCount);
          out[di + 1] = round(darkG / darkCount);
          out[di + 2] = round(darkB / darkCount);
        } else {
          rs.sort((a, b) => a - b);
          gs.sort((a, b) => a - b);
          bs.sort((a, b) => a - b);
          const mid = rs.length >> 1;
          out[di] = rs[mid];
          out[di + 1] = gs[mid];
          out[di + 2] = bs[mid];
        }
        out[di + 3] = 255;
      }
    }
  }
  return out;
}

// ---- Perceptual Median-Cut + K-Means Palette Builder ----
function buildPalette(framesRgba, k) {
  const samples = [];
  for (const rgba of framesRgba) {
    for (let i = 0; i < rgba.length; i += 4) {
      if (rgba[i + 3] > 128) samples.push([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  if (samples.length === 0) throw new Error('No opaque pixels for palette');
  let boxes = [samples];
  while (boxes.length < k) {
    let bestIdx = -1, bestRange = -1, bestCh = 0;
    for (let b = 0; b < boxes.length; b++) {
      const arr = boxes[b];
      if (arr.length < 4) continue;
      for (let c = 0; c < 3; c++) {
        let mn = 255, mx = 0;
        for (let i = 0; i < arr.length; i++) {
          const v = arr[i][c];
          if (v < mn) mn = v;
          if (v > mx) mx = v;
        }
        const weight = c === 1 ? 1.15 : (c === 0 ? 1.0 : 0.85);
        const range = (mx - mn) * weight;
        if (range > bestRange) { bestRange = range; bestIdx = b; bestCh = c; }
      }
    }
    if (bestIdx < 0 || bestRange < 4) break;
    const arr = boxes[bestIdx].slice().sort((a, b) => a[bestCh] - b[bestCh]);
    const mid = arr.length >> 1;
    boxes.splice(bestIdx, 1, arr.slice(0, mid), arr.slice(mid));
  }
  const centroids = boxes.map((arr) => {
    let r = 0, g = 0, b = 0;
    for (const p of arr) { r += p[0]; g += p[1]; b += p[2]; }
    return [r / arr.length, g / arr.length, b / arr.length];
  });
  // K-Means perceptual refinement
  const dist2 = (p, c) => {
    const dr = p[0] - c[0], dg = p[1] - c[1], db = p[2] - c[2];
    return dr * dr * 0.30 + dg * dg * 0.59 + db * db * 0.11;
  };
  for (let iter = 0; iter < 12; iter++) {
    const sums = centroids.map(() => [0, 0, 0, 0]);
    for (const p of samples) {
      let bi = 0, bd = 1e18;
      for (let j = 0; j < centroids.length; j++) {
        const d = dist2(p, centroids[j]);
        if (d < bd) { bd = d; bi = j; }
      }
      sums[bi][0] += p[0]; sums[bi][1] += p[1]; sums[bi][2] += p[2]; sums[bi][3]++;
    }
    for (let j = 0; j < centroids.length; j++) {
      if (sums[j][3] > 0) {
        centroids[j][0] = sums[j][0] / sums[j][3];
        centroids[j][1] = sums[j][1] / sums[j][3];
        centroids[j][2] = sums[j][2] / sums[j][3];
      }
    }
  }
  return centroids.map((c) => [round(c[0]), round(c[1]), round(c[2])]);
}

function quantizeFrame(rgba, palette) {
  const out = new Uint8Array(rgba.length);
  for (let i = 0; i < rgba.length; i += 4) {
    if (rgba[i + 3] <= 128) continue;
    const r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    let bi = 0, bd = 1e18;
    for (let j = 0; j < palette.length; j++) {
      const dr = r - palette[j][0], dg = g - palette[j][1], db = b - palette[j][2];
      const d = dr * dr * 0.30 + dg * dg * 0.59 + db * db * 0.11;
      if (d < bd) { bd = d; bi = j; }
    }
    out[i] = palette[bi][0];
    out[i + 1] = palette[bi][1];
    out[i + 2] = palette[bi][2];
    out[i + 3] = 255;
  }
  return out;
}

// Remove isolated 1px orphan specks outside main silhouette
function cleanOrphans(rgba, w, h) {
  const out = new Uint8Array(rgba);
  for (let y = 1; y < h - 1; y++) {
    for (let x = 1; x < w - 1; x++) {
      const i = (y * w + x) * 4;
      if (rgba[i + 3] <= 128) continue;
      let n = 0;
      if (rgba[((y - 1) * w + x) * 4 + 3] > 128) n++;
      if (rgba[((y + 1) * w + x) * 4 + 3] > 128) n++;
      if (rgba[(y * w + x - 1) * 4 + 3] > 128) n++;
      if (rgba[(y * w + x + 1) * 4 + 3] > 128) n++;
      if (n === 0) out[i + 3] = 0;
    }
  }
  return out;
}

function flipHorizontal(rgba, w, h) {
  const out = new Uint8Array(rgba.length);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const si = (y * w + x) * 4;
      const di = (y * w + (w - 1 - x)) * 4;
      out[di] = rgba[si]; out[di + 1] = rgba[si + 1];
      out[di + 2] = rgba[si + 2]; out[di + 3] = rgba[si + 3];
    }
  }
  return out;
}

// ---- Synthesize Humanoid 2D Tangent-Space Normal Map (OpenGL +X right, +Y up, +Z out) ----
// Combines:
//   1) Row-by-row cylindrical span curvature (left side -> -X, right side -> +X)
//   2) Head spherical dome + upper-shoulder sun-catch curvature (+Y on top crown/shoulders)
//   3) Micro-luma cloth-fold Sobel relief (masked off dark 1px silhouette outline)
function synthesizeCharacterNormalMap(rgba, w, h, strength = 1.65) {
  const out = new Uint8Array(w * h * 4);
  const alpha = new Uint8Array(w * h);
  const luma = new Float32Array(w * h);
  let minY = h, maxY = -1;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const idx = y * w + x;
      const pi = idx * 4;
      if (rgba[pi + 3] > 128) {
        alpha[idx] = 1;
        luma[idx] = (0.299 * rgba[pi] + 0.587 * rgba[pi + 1] + 0.114 * rgba[pi + 2]) / 255.0;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  const charH = max(1, maxY - minY + 1);

  // Per-row connected horizontal spans (handles arms separated by negative space as their own mini-cylinders!)
  const spanNx = new Float32Array(w * h);
  const spanNy = new Float32Array(w * h);
  for (let y = minY; y <= maxY; y++) {
    let x = 0;
    const vNorm = (y - minY) / charH; // 0 = topknot, ~0.26 = chin, ~0.34 = shoulders, 1.0 = boot sole
    while (x < w) {
      if (!alpha[y * w + x]) { x++; continue; }
      let x0 = x;
      while (x < w && alpha[y * w + x]) x++;
      const x1 = x - 1;
      const spanW = max(1, x1 - x0);
      const mid = (x0 + x1) * 0.5;
      for (let cx = x0; cx <= x1; cx++) {
        // Horizontal cylindrical curve: -1 on left edge, +1 on right edge
        const t = spanW > 0 ? ((cx - mid) / (spanW * 0.5)) : 0;
        // Soften curvature slightly on narrow 1-2px ribbons, stronger on head/torso
        const cylW = spanW >= 5 ? 0.62 : 0.38;
        spanNx[y * w + cx] = t * cylW;

        // Vertical dome: head sphere (0.04..0.30) + subtle shoulder slope (0.30..0.44)
        let ny = 0.08;
        if (vNorm < 0.30) {
          const ht = (vNorm - 0.17) / 0.14; // -1 at crown, +1 at chin
          ny = -ht * 0.44;
        } else if (vNorm < 0.44) {
          const st = (vNorm - 0.30) / 0.14;
          ny = (1.0 - st) * 0.28;
        } else {
          ny = 0.06;
        }
        spanNy[y * w + cx] = ny;
      }
    }
  }

  // Combine macro humanoid cylinder/dome with micro cloth-fold luma gradient
  const sampleLuma = (x, y, fb) => {
    if (x < 0 || x >= w || y < 0 || y >= h) return fb;
    const idx = y * w + x;
    return alpha[idx] ? luma[idx] : fb;
  };

  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const idx = y * w + x;
      const pi = idx * 4;
      if (!alpha[idx]) {
        out[pi] = 128; out[pi + 1] = 128; out[pi + 2] = 255; out[pi + 3] = 255;
        continue;
      }
      const isOutline = (x === 0 || x === w - 1 || y === 0 || y === h - 1 ||
        !alpha[idx - 1] || !alpha[idx + 1] || !alpha[idx - w] || !alpha[idx + w]);
      const c = luma[idx];
      // Sobel height gradient on cloth/hair luma (masked out on very dark outline pixels)
      let gx = 0, gy = 0;
      if (!isOutline && c > 0.18) {
        const tl = sampleLuma(x - 1, y - 1, c), t = sampleLuma(x, y - 1, c), tr = sampleLuma(x + 1, y - 1, c);
        const l = sampleLuma(x - 1, y, c), r = sampleLuma(x + 1, y, c);
        const bl = sampleLuma(x - 1, y + 1, c), b = sampleLuma(x, y + 1, c), br = sampleLuma(x + 1, y + 1, c);
        gx = (tr + 2 * r + br - tl - 2 * l - bl) * 0.22;
        gy = (tl + 2 * t + tr - bl - 2 * b - br) * 0.22; // +Y is UP in OpenGL normal map
      }
      let nx = (spanNx[idx] - gx * 0.55) * (strength * 0.58);
      let ny = (spanNy[idx] - gy * 0.55) * (strength * 0.58);
      const nz = 1.0;
      const len = hypot(nx, ny, nz);
      nx /= len; ny /= len;
      const nzz = nz / len;
      out[pi] = max(0, min(255, round((nx * 0.5 + 0.5) * 255)));
      out[pi + 1] = max(0, min(255, round((ny * 0.5 + 0.5) * 255)));
      out[pi + 2] = max(0, min(255, round((nzz * 0.5 + 0.5) * 255)));
      out[pi + 3] = 255;
    }
  }
  return out;
}

// ---- Write lossless Godot .import sidecar (crisp pixel art, zero compression artifacts, zero mipmaps) ----
function writeGodotImport(pngPath, isNormal = false) {
  const impPath = pngPath + '.import';
  const resPath = 'res://' + resolve(pngPath).replace(/\\/g, '/').split('/XianxiaHD2D/')[1];
  const content = `[remap]

importer="texture"
type="CompressedTexture2D"
metadata={
"vram_texture": false
}

[deps]

source_file="${resPath}"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=${isNormal ? 1 : 0}
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=${isNormal ? 'false' : 'true'}
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
`;
  writeFileSync(impPath, content, 'utf8');
}

// ---- 4x Zoomed QA Sheet: Row 1 Albedo, Row 2 Normal Map, Row 3 Simulated Warm-Left vs Cool-Right 3D Lighting ----
function saveQASheet(frames, normals, w, h, outPath) {
  const n = frames.length;
  const zoom = 3;
  const pad = 8;
  const cellW = w * zoom;
  const cellH = h * zoom;
  const qaW = n * (cellW + pad) + pad;
  const qaH = 3 * (cellH + pad) + pad;
  const qa = new Uint8Array(qaW * qaH * 4);
  // Subtle dark-slate studio background with crisp checker inside cells
  for (let y = 0; y < qaH; y++) {
    for (let x = 0; x < qaW; x++) {
      const i = (y * qaW + x) * 4;
      qa[i] = 32; qa[i + 1] = 36; qa[i + 2] = 44; qa[i + 3] = 255;
    }
  }
  const lightDir = [-0.62, 0.42, 0.66]; // warm sunlit top-left
  const lanternDir = [0.74, 0.12, 0.66]; // warm lantern right

  for (let idx = 0; idx < n; idx++) {
    const ox = pad + idx * (cellW + pad);
    const fr = frames[idx];
    const nm = normals[idx];
    for (let row = 0; row < 3; row++) {
      const oy = pad + row * (cellH + pad);
      for (let py = 0; py < h; py++) {
        for (let px = 0; px < w; px++) {
          const si = (py * w + px) * 4;
          const a = fr[si + 3];
          let r, g, b;
          const chk = ((px >> 2) + (py >> 2)) & 1;
          if (row === 0) {
            if (a > 128) { r = fr[si]; g = fr[si + 1]; b = fr[si + 2]; }
            else { r = chk ? 54 : 46; g = chk ? 62 : 54; b = chk ? 70 : 62; }
          } else if (row === 1) {
            if (a > 128) { r = nm[si]; g = nm[si + 1]; b = nm[si + 2]; }
            else { r = 128; g = 128; b = 255; }
          } else {
            if (a > 128) {
              const nx = (nm[si] / 255) * 2 - 1;
              const ny = (nm[si + 1] / 255) * 2 - 1;
              const nz = (nm[si + 2] / 255) * 2 - 1;
              const ndl = max(0, nx * lightDir[0] + ny * lightDir[1] + nz * lightDir[2]);
              const ndlan = max(0, nx * lanternDir[0] + ny * lanternDir[1] + nz * lanternDir[2]);
              const lr = 0.34 + ndl * 0.85 + ndlan * 0.48;
              const lg = 0.38 + ndl * 0.80 + ndlan * 0.28;
              const lb = 0.48 + ndl * 0.68 + ndlan * 0.08;
              r = min(255, round(fr[si] * lr));
              g = min(255, round(fr[si + 1] * lg));
              b = min(255, round(fr[si + 2] * lb));
            } else {
              r = 26; g = 30; b = 38;
            }
          }
          for (let zy = 0; zy < zoom; zy++) {
            for (let zx = 0; zx < zoom; zx++) {
              const di = ((oy + py * zoom + zy) * qaW + (ox + px * zoom + zx)) * 4;
              qa[di] = r; qa[di + 1] = g; qa[di + 2] = b; qa[di + 3] = 255;
            }
          }
        }
      }
    }
  }
  mkdirSync(dirname(outPath), { recursive: true });
  writeFileSync(outPath, encodePNG(qaW, qaH, qa));
}

function main() {
  const args = parseArgs(process.argv);
  if (!args.in) {
    console.error('Missing --in <path>');
    process.exit(1);
  }
  mkdirSync(args.outDir, { recursive: true });
  mkdirSync(args.reviewDir, { recursive: true });

  const rawImg = loadImage(args.in);
  const matted = matteWhiteBackground(rawImg, args.bgTol);

  if (args.mode === 'turnaround') {
    const boxes = detectTurnaroundIslands(matted, 5);
    // Lock identical vertical scale across all 5 views using median height!
    const heights = boxes.map((b) => b.y1 - b.y0 + 1).sort((a, b) => a - b);
    const refH = heights[2];
    const sharedScale = args.charH / refH;
    console.log('Detected 5 turnaround boxes:', boxes.map((b) => `${b.x1 - b.x0 + 1}x${b.y1 - b.y0 + 1}`).join(', '), 'refH=', refH, 'scale=', sharedScale.toFixed(4));

    const resampled5 = boxes.map((b) => resampleCharacterBox(matted, b, args.w, args.h, args.charH, args.footY, sharedScale));
    const palette = buildPalette(resampled5, args.colors);
    writeFileSync(args.palettePath, JSON.stringify({ w: args.w, h: args.h, charH: args.charH, footY: args.footY, worldHeight: args.worldHeight || 1.48, colors: palette }, null, 2), 'utf8');
    console.log(`Locked ${palette.length}-color palette -> ${args.palettePath}`);

    const q5 = resampled5.map((f) => cleanOrphans(quantizeFrame(f, palette), args.w, args.h));
    // Map 5 views (0=Front, 1=Front-Right, 2=Right, 3=Back-Right, 4=Back) -> 8 directions:
    // Godot player_controller.gd direction convention:
    //   d0=Front, d1=Front-Right, d2=Right, d3=Back-Right, d4=Back, d5=Back-Left, d6=Left, d7=Front-Left
    const dirs8 = [
      q5[0],
      q5[1],
      q5[2],
      q5[3],
      q5[4],
      flipHorizontal(q5[3], args.w, args.h),
      flipHorizontal(q5[2], args.w, args.h),
      flipHorizontal(q5[1], args.w, args.h),
    ];
    const normals8 = dirs8.map((fr) => synthesizeCharacterNormalMap(fr, args.w, args.h, args.normalStrength));
    for (let d = 0; d < 8; d++) {
      const albPath = join(args.outDir, `${args.prefix}${d}.png`);
      const nrmPath = join(args.outDir, `${args.prefix}${d}_normal.png`);
      writeFileSync(albPath, encodePNG(args.w, args.h, dirs8[d]));
      writeFileSync(nrmPath, encodePNG(args.w, args.h, normals8[d]));
      writeGodotImport(albPath, false);
      writeGodotImport(nrmPath, true);
    }
    const qaPath = join(args.reviewDir, args.reviewName);
    saveQASheet(dirs8, normals8, args.w, args.h, qaPath);
    console.log(`Exported 8 idle sprites + 8 normal maps -> ${args.outDir} | QA: ${qaPath}`);
  } else if (args.mode === 'grid') {
    const palJson = JSON.parse(readFileSync(args.palettePath, 'utf8'));
    const palette = palJson.colors;
    const cellW = floor(matted.w / args.cols);
    const cellH = floor(matted.h / args.rows);
    const rawBoxes = [];
    for (let r = 0; r < args.rows; r++) {
      for (let c = 0; c < args.cols; c++) {
        const cx0 = c * cellW + 4, cx1 = (c + 1) * cellW - 5;
        const cy0 = r * cellH + 4, cy1 = (r + 1) * cellH - 5;
        let x0 = cx1, x1 = cx0, y0 = cy1, y1 = cy0, found = false;
        for (let y = cy0; y <= cy1; y++) {
          for (let x = cx0; x <= cx1; x++) {
            if (matted.data[(y * matted.w + x) * 4 + 3] > 128) {
              if (x < x0) x0 = x; if (x > x1) x1 = x;
              if (y < y0) y0 = y; if (y > y1) y1 = y;
              found = true;
            }
          }
        }
        if (!found) throw new Error(`Empty grid cell (${r},${c})`);
        rawBoxes.push({ x0, x1, y0, y1 });
      }
    }
    const heights = rawBoxes.map((b) => b.y1 - b.y0 + 1).sort((a, b) => a - b);
    const refH = heights[heights.length >> 1];
    const sharedScale = args.charH / refH;
    let frames = rawBoxes.map((b) => cleanOrphans(quantizeFrame(
      resampleCharacterBox(matted, b, args.w, args.h, args.charH, args.footY, sharedScale), palette
    ), args.w, args.h));
    if (args.order) {
      const idxs = String(args.order).split(',').map((s) => Number(s.trim()));
      frames = idxs.map((idx) => frames[idx]);
    }
    const normals = frames.map((fr) => synthesizeCharacterNormalMap(fr, args.w, args.h, args.normalStrength));

    if (args.rowPrefixes) {
      // 5-column multi-row action sheet (cols=5, rows=R): maps each row's 5 poses (Front..Back) -> 8 directions!
      const rPrefs = String(args.rowPrefixes).split(',').map((s) => s.trim());
      const allOutF = [], allOutN = [];
      for (let r = 0; r < args.rows; r++) {
        const pref = rPrefs[r];
        if (!pref) continue;
        const row5 = frames.slice(r * 5, r * 5 + 5);
        const dirs8 = [
          row5[0], row5[1], row5[2], row5[3], row5[4],
          flipHorizontal(row5[3], args.w, args.h),
          flipHorizontal(row5[2], args.w, args.h),
          flipHorizontal(row5[1], args.w, args.h),
        ];
        const n8 = dirs8.map((fr) => synthesizeCharacterNormalMap(fr, args.w, args.h, args.normalStrength));
        for (let d = 0; d < 8; d++) {
          const fname = pref.includes('{d}') ? pref.replace('{d}', String(d)) : `${pref}${d}`;
          const albPath = join(args.outDir, `${fname}.png`);
          const nrmPath = join(args.outDir, `${fname}_normal.png`);
          writeFileSync(albPath, encodePNG(args.w, args.h, dirs8[d]));
          writeFileSync(nrmPath, encodePNG(args.w, args.h, n8[d]));
          writeGodotImport(albPath, false);
          writeGodotImport(nrmPath, true);
        }
        allOutF.push(...dirs8);
        allOutN.push(...n8);
      }
      const qaPath = join(args.reviewDir, args.reviewName);
      saveQASheet(allOutF.slice(0, 8), allOutN.slice(0, 8), args.w, args.h, qaPath);
      console.log(`Exported ${args.rows}x8 directional action sprites (${args.rowPrefixes}) | QA: ${qaPath}`);
      return;
    }

    for (let f = 0; f < frames.length; f++) {
      const albPath = join(args.outDir, `${args.prefix}${f}.png`);
      const nrmPath = join(args.outDir, `${args.prefix}${f}_normal.png`);
      writeFileSync(albPath, encodePNG(args.w, args.h, frames[f]));
      writeFileSync(nrmPath, encodePNG(args.w, args.h, normals[f]));
      writeGodotImport(albPath, false);
      writeGodotImport(nrmPath, true);
      if (args.mirrorPrefix) {
        const mf = flipHorizontal(frames[f], args.w, args.h);
        const mn = synthesizeCharacterNormalMap(mf, args.w, args.h, args.normalStrength);
        const mAlb = join(args.outDir, `${args.mirrorPrefix}${f}.png`);
        const mNrm = join(args.outDir, `${args.mirrorPrefix}${f}_normal.png`);
        writeFileSync(mAlb, encodePNG(args.w, args.h, mf));
        writeFileSync(mNrm, encodePNG(args.w, args.h, mn));
        writeGodotImport(mAlb, false);
        writeGodotImport(mNrm, true);
      }
    }
    if (args.mirrorHalfWalk) {
      // Exact half-cycle mirror for symmetrical Front (d0) / Back (d4): 4 frames -> 8 frames!
      const nHalf = frames.length;
      for (let f = 0; f < nHalf; f++) {
        const mf = flipHorizontal(frames[f], args.w, args.h);
        const mn = synthesizeCharacterNormalMap(mf, args.w, args.h, args.normalStrength);
        const mAlb = join(args.outDir, `${args.prefix}${nHalf + f}.png`);
        const mNrm = join(args.outDir, `${args.prefix}${nHalf + f}_normal.png`);
        writeFileSync(mAlb, encodePNG(args.w, args.h, mf));
        writeFileSync(mNrm, encodePNG(args.w, args.h, mn));
        writeGodotImport(mAlb, false);
        writeGodotImport(mNrm, true);
      }
    }
    const qaPath = join(args.reviewDir, args.reviewName);
    saveQASheet(frames, normals, args.w, args.h, qaPath);
    console.log(`Exported ${frames.length} grid frames (${args.prefix}*) + normal maps | QA: ${qaPath}`);
  }
}

main();
