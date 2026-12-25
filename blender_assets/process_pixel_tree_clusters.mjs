// Automated HD-2D Pixel Tree Foliage Cluster Processor (Wandering Sword / Octopath pipeline)
// Implements the full pixel-tree workflow:
//   1. Load raw AI art (PNG or JPG via .NET conversion)
//   2. Clean flood-fill background matting + white-halo despilling (zero edge fuzz)
//   3. Crisp pixel-grid alignment (coverage-thresholded median foreground sampling, zero mixels)
//   4. Perceptual color reduction (Median-Cut + K-Means refinement) from 50,000+ colors -> <= 24-32 colors
//   5. Slice 2x2 independent foliage clusters with color-bleed padding (zero mip/scissor dark fringes)
//   6. Synthesize tangent-space 2D normal map (macro cluster pillow dome + micro leaf-crease relief)
//   7. Save Godot-ready albedo atlas + normal atlas + 4x zoomed QA review sheet!
//
// Usage:
//   node blender_assets/process_pixel_tree_clusters.mjs --in assets/refs/maple_clusters_raw.png --name maple [--cellW 64] [--cellH 64] [--colors 22]

import { readFileSync, writeFileSync, existsSync, mkdirSync, unlinkSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { resolve, extname, dirname } from 'node:path';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const { floor, ceil, round, min, max, sqrt, abs, pow, hypot } = Math;

// ---- CLI args ----
function parseArgs(argv) {
  const args = {
    in: '',
    name: 'maple',
    cols: 2,
    rows: 2,
    cellW: 64,
    cellH: 64,
    colors: 22,
    bgTol: 36,
    despill: 1,
    normalStrength: 2.2,
    microWeight: 0.42,
    macroWeight: 0.58,
    outDir: 'assets/textures/pixel',
    reviewDir: 'blender_assets/tree_review',
    padPx: 2,
  };
  for (let i = 2; i < argv.length; i++) {
    const k = argv[i];
    if (k.startsWith('--')) {
      const key = k.slice(2);
      const val = argv[i + 1];
      if (val !== undefined && !val.startsWith('--')) {
        args[key] = isNaN(Number(val)) || key === 'in' || key === 'name' || key === 'outDir' || key === 'reviewDir'
          ? val : Number(val);
        i++;
      } else {
        args[key] = true;
      }
    }
  }
  return args;
}

// ---- Pure-Node PNG Decode/Encode (8-bit RGB/RGBA, all 5 filter modes) ----
function decodePNG(buf) {
  let pos = 8, w = 0, h = 0, bitDepth = 0, colorType = 0;
  const idatParts = [];
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos);
    const type = buf.subarray(pos + 4, pos + 8).toString('ascii');
    const data = buf.subarray(pos + 8, pos + 8 + len);
    pos += 12 + len;
    if (type === 'IHDR') {
      w = data.readUInt32BE(0);
      h = data.readUInt32BE(4);
      bitDepth = data[8];
      colorType = data[9];
    } else if (type === 'IDAT') {
      idatParts.push(data);
    } else if (type === 'IEND') break;
  }
  if (bitDepth !== 8 || (colorType !== 2 && colorType !== 6)) {
    throw new Error(`Unsupported PNG format: bitDepth=${bitDepth} colorType=${colorType}`);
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
      out[di] = cur[si];
      out[di + 1] = cur[si + 1];
      out[di + 2] = cur[si + 2];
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
function savePNG(filePath, w, h, rgba, hasAlpha = true) {
  const bpp = hasAlpha ? 4 : 3;
  const stride = w * bpp + 1;
  const raw = Buffer.alloc(stride * h);
  for (let y = 0; y < h; y++) {
    const row = y * stride;
    raw[row] = 0;
    for (let x = 0; x < w; x++) {
      const si = (y * w + x) * 4;
      const di = row + 1 + x * bpp;
      raw[di] = rgba[si];
      raw[di + 1] = rgba[si + 1];
      raw[di + 2] = rgba[si + 2];
      if (hasAlpha) raw[di + 3] = rgba[si + 3];
    }
  }
  const ihdr = Buffer.concat([uint32(w), uint32(h), Buffer.from([8, hasAlpha ? 6 : 2, 0, 0, 0])]);
  const png = Buffer.concat([
    Buffer.from('89504e470d0a1a0a', 'hex'),
    makeChunk('IHDR', ihdr),
    makeChunk('IDAT', deflateSync(raw, { level: 9 })),
    makeChunk('IEND', Buffer.alloc(0)),
  ]);
  mkdirSync(dirname(filePath), { recursive: true });
  writeFileSync(filePath, png);
}

function loadImage(filePath) {
  const absPath = resolve(filePath);
  const ext = extname(absPath).toLowerCase();
  if (ext === '.png') {
    return decodePNG(readFileSync(absPath));
  }
  // Convert JPG/WebP/BMP to 32-bit ARGB PNG via Windows .NET System.Drawing (zero npm deps!)
  const tmpPng = absPath + '.__tmp_decode.png';
  const ps = `
Add-Type -AssemblyName System.Drawing
$src = [System.Drawing.Image]::FromFile('${absPath.replace(/'/g, "''")}')
$bmp = New-Object System.Drawing.Bitmap($src.Width, $src.Height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.DrawImage($src, 0, 0, $src.Width, $src.Height)
$g.Dispose()
$src.Dispose()
$bmp.Save('${tmpPng.replace(/'/g, "''")}', [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
`;
  execFileSync('powershell', ['-NoProfile', '-Command', ps], { stdio: 'pipe' });
  try {
    return decodePNG(readFileSync(tmpPng));
  } finally {
    if (existsSync(tmpPng)) unlinkSync(tmpPng);
  }
}

function countUniqueColors(rgba) {
  const set = new Set();
  for (let i = 0; i < rgba.length; i += 4) {
    if (rgba[i + 3] > 127) {
      set.add((rgba[i] << 16) | (rgba[i + 1] << 8) | rgba[i + 2]);
    }
  }
  return set.size;
}

// ---- Flood-fill background matting for a single quadrant ----
function matteQuadrant(img, qx0, qy0, qw, qh, bgTol) {
  const data = new Uint8Array(qw * qh * 4);
  for (let y = 0; y < qh; y++) {
    for (let x = 0; x < qw; x++) {
      const si = ((qy0 + y) * img.w + (qx0 + x)) * 4;
      const di = (y * qw + x) * 4;
      data[di] = img.data[si];
      data[di + 1] = img.data[si + 1];
      data[di + 2] = img.data[si + 2];
      data[di + 3] = img.data[si + 3];
    }
  }

  // Estimate background color from the 4 quadrant corners (robust to off-white/pure-white)
  const samples = [];
  for (const [cx, cy] of [[2, 2], [qw - 3, 2], [2, qh - 3], [qw - 3, qh - 3], [qw >> 1, 2], [2, qh >> 1]]) {
    const idx = (cy * qw + cx) * 4;
    samples.push([data[idx], data[idx + 1], data[idx + 2]]);
  }
  const bg = [0, 1, 2].map(c => {
    const arr = samples.map(s => s[c]).sort((a, b) => a - b);
    return arr[arr.length >> 1];
  });

  const isBgLike = (r, g, b, a, tol) => {
    if (a < 64) return true;
    const dr = r - bg[0], dg = g - bg[1], db = b - bg[2];
    const dist = sqrt(dr * dr + dg * dg + db * db);
    if (dist <= tol) return true;
    // Also catch bright low-saturation anti-aliased fringe against white background
    const mx = max(r, g, b), mn = min(r, g, b);
    const sat = mx - mn;
    const lum = 0.299 * r + 0.587 * g + 0.114 * b;
    return bg[0] > 230 && bg[1] > 230 && bg[2] > 230 && lum > 224 && sat < 26;
  };

  // Flood fill from all 4 borders of the quadrant
  const bgMask = new Uint8Array(qw * qh);
  const stack = [];
  const push = (x, y) => {
    const p = y * qw + x;
    if (bgMask[p]) return;
    const i = p * 4;
    if (isBgLike(data[i], data[i + 1], data[i + 2], data[i + 3], bgTol)) {
      bgMask[p] = 1;
      stack.push(p);
    }
  };
  for (let x = 0; x < qw; x++) { push(x, 0); push(x, qh - 1); }
  for (let y = 0; y < qh; y++) { push(0, y); push(qw - 1, y); }

  while (stack.length > 0) {
    const p = stack.pop();
    const x = p % qw, y = (p / qw) | 0;
    if (x > 0) push(x - 1, y);
    if (x + 1 < qw) push(x + 1, y);
    if (y > 0) push(x, y - 1);
    if (y + 1 < qh) push(x, y + 1);
  }

  // Also punch clean internal sky-gap holes that are strictly near-white (leaves peek-through gaps!)
  for (let p = 0; p < qw * qh; p++) {
    if (bgMask[p]) continue;
    const i = p * 4;
    const r = data[i], g = data[i + 1], b = data[i + 2];
    const mx = max(r, g, b), mn = min(r, g, b);
    if (bg[0] > 235 && bg[1] > 235 && bg[2] > 235 && mn > 234 && (mx - mn) < 16) {
      bgMask[p] = 1;
    }
  }

  for (let p = 0; p < qw * qh; p++) {
    if (bgMask[p]) data[p * 4 + 3] = 0;
  }

  // Remove tiny disconnected dust islands (< 0.15% of quadrant area)
  const visited = new Uint8Array(qw * qh);
  const minIsland = max(12, floor(qw * qh * 0.0005));
  for (let p = 0; p < qw * qh; p++) {
    if (visited[p] || data[p * 4 + 3] === 0) continue;
    const comp = [p];
    visited[p] = 1;
    for (let idx = 0; idx < comp.length; idx++) {
      const cp = comp[idx];
      const cx = cp % qw, cy = (cp / qw) | 0;
      for (const [dx, dy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
        const nx = cx + dx, ny = cy + dy;
        if (nx < 0 || nx >= qw || ny < 0 || ny >= qh) continue;
        const np = ny * qw + nx;
        if (!visited[np] && data[np * 4 + 3] > 0) {
          visited[np] = 1;
          comp.push(np);
        }
      }
    }
    if (comp.length < minIsland) {
      for (const cp of comp) data[cp * 4 + 3] = 0;
    }
  }

  return { w: qw, h: qh, data, bg };
}

// ---- Crisp pixel-grid alignment & anti-white-fringe resampling into cellW x cellH ----
function alignToPixelGrid(quad, cellW, cellH, padPx, doDespill) {
  const { w, h, data, bg } = quad;
  let minX = w, minY = h, maxX = -1, maxY = -1;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      if (data[(y * w + x) * 4 + 3] > 127) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  const out = new Uint8Array(cellW * cellH * 4);
  if (maxX < minX || maxY < minY) return out;

  const bw = maxX - minX + 1;
  const bh = maxY - minY + 1;
  const availW = cellW - padPx * 2;
  const availH = cellH - padPx * 2;
  const scale = min(availW / bw, availH / bh);
  const dstW = max(1, round(bw * scale));
  const dstH = max(1, round(bh * scale));
  const offX = floor((cellW - dstW) / 2);
  const offY = floor((cellH - dstH) / 2);

  // For each target pixel cell, sample source box:
  // - Hard alpha if foreground coverage >= 44%
  // - Pick median/cleanest foreground pixel (rejecting white-fringe outliers) so colors stay crisp & rich!
  for (let dy = 0; dy < dstH; dy++) {
    const sy0 = minY + (dy / dstH) * bh;
    const sy1 = minY + ((dy + 1) / dstH) * bh;
    const iy0 = max(0, floor(sy0));
    const iy1 = min(h - 1, ceil(sy1) - 1);
    for (let dx = 0; dx < dstW; dx++) {
      const sx0 = minX + (dx / dstW) * bw;
      const sx1 = minX + ((dx + 1) / dstW) * bw;
      const ix0 = max(0, floor(sx0));
      const ix1 = min(w - 1, ceil(sx1) - 1);

      let total = 0;
      const fgPixels = [];
      for (let sy = iy0; sy <= iy1; sy++) {
        for (let sx = ix0; sx <= ix1; sx++) {
          total++;
          const si = (sy * w + sx) * 4;
          if (data[si + 3] > 127) {
            const r = data[si], g = data[si + 1], b = data[si + 2];
            const distBg = hypot(r - bg[0], g - bg[1], b - bg[2]);
            fgPixels.push([r, g, b, distBg]);
          }
        }
      }
      if (total === 0 || fgPixels.length / total < 0.44) continue;

      // Sort by distance from background descending -> ignore brightest white-halo fringe pixels in mixed border cells!
      fgPixels.sort((a, b) => b[3] - a[3]);
      const keepN = max(1, ceil(fgPixels.length * 0.65));
      const clean = fgPixels.slice(0, keepN);
      const rs = clean.map(p => p[0]).sort((a, b) => a - b);
      const gs = clean.map(p => p[1]).sort((a, b) => a - b);
      const bs = clean.map(p => p[2]).sort((a, b) => a - b);
      const mid = clean.length >> 1;
      const di = ((offY + dy) * cellW + (offX + dx)) * 4;
      out[di] = rs[mid];
      out[di + 1] = gs[mid];
      out[di + 2] = bs[mid];
      out[di + 3] = 255;
    }
  }

  // Optional 1-pass border halo despill against white background
  if (doDespill && bg[0] > 220 && bg[1] > 220 && bg[2] > 220) {
    const copy = new Uint8Array(out);
    for (let y = 0; y < cellH; y++) {
      for (let x = 0; x < cellW; x++) {
        const p = (y * cellW + x) * 4;
        if (copy[p + 3] === 0) continue;
        // Check if on alpha boundary
        let isEdge = false;
        const innerNeighbors = [];
        for (let oy = -1; oy <= 1; oy++) {
          for (let ox = -1; ox <= 1; ox++) {
            if (ox === 0 && oy === 0) continue;
            const nx = x + ox, ny = y + oy;
            if (nx < 0 || nx >= cellW || ny < 0 || ny >= cellH) { isEdge = true; continue; }
            const np = (ny * cellW + nx) * 4;
            if (copy[np + 3] === 0) isEdge = true;
            else innerNeighbors.push([copy[np], copy[np + 1], copy[np + 2]]);
          }
        }
        if (!isEdge || innerNeighbors.length === 0) continue;
        const r = copy[p], g = copy[p + 1], b = copy[p + 2];
        const lum = 0.299 * r + 0.587 * g + 0.114 * b;
        const sat = max(r, g, b) - min(r, g, b);
        // Compute average neighbor luminance
        let nLum = 0;
        for (const nb of innerNeighbors) nLum += 0.299 * nb[0] + 0.587 * nb[1] + 0.114 * nb[2];
        nLum /= innerNeighbors.length;
        // If edge pixel is noticeably washed out / whiter than inner foliage, pull it to darkest/richest neighbor!
        if ((lum > nLum + 26 && sat < 45) || (lum > 205 && sat < 32)) {
          innerNeighbors.sort((a, b) => (max(b[0], b[1], b[2]) - min(b[0], b[1], b[2])) - (max(a[0], a[1], a[2]) - min(a[0], a[1], a[2])));
          out[p] = innerNeighbors[0][0];
          out[p + 1] = innerNeighbors[0][1];
          out[p + 2] = innerNeighbors[0][2];
        }
      }
    }
  }

  return out;
}

// ---- Perceptual Median-Cut + K-Means Color Quantization (<= K colors) ----
function quantizePalette(rgba, maxColors) {
  const samples = [];
  for (let i = 0; i < rgba.length; i += 4) {
    if (rgba[i + 3] > 127) {
      samples.push([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  if (samples.length === 0) return [];

  // Median-cut initialization
  let buckets = [samples];
  while (buckets.length < maxColors) {
    let bestIdx = -1, bestScore = -1, bestCh = 0;
    for (let i = 0; i < buckets.length; i++) {
      const b = buckets[i];
      if (b.length < 2) continue;
      let rMin = 255, rMax = 0, gMin = 255, gMax = 0, bMin = 255, bMax = 0;
      for (const p of b) {
        if (p[0] < rMin) rMin = p[0]; if (p[0] > rMax) rMax = p[0];
        if (p[1] < gMin) gMin = p[1]; if (p[1] > gMax) gMax = p[1];
        if (p[2] < bMin) bMin = p[2]; if (p[2] > bMax) bMax = p[2];
      }
      // Perceptual channel weights (R=0.30, G=0.59, B=0.11 scaled)
      const wr = (rMax - rMin) * 1.0, wg = (gMax - gMin) * 1.25, wb = (bMax - bMin) * 0.75;
      const span = max(wr, wg, wb);
      const score = span * pow(b.length, 0.35);
      if (score > bestScore && span > 2) {
        bestScore = score;
        bestIdx = i;
        bestCh = wg >= wr && wg >= wb ? 1 : (wr >= wb ? 0 : 2);
      }
    }
    if (bestIdx < 0) break;
    const b = buckets[bestIdx];
    b.sort((a, c) => a[bestCh] - c[bestCh]);
    const mid = b.length >> 1;
    buckets.splice(bestIdx, 1, b.slice(0, mid), b.slice(mid));
  }

  let centroids = buckets.map(b => {
    let sr = 0, sg = 0, sb = 0;
    for (const p of b) { sr += p[0]; sg += p[1]; sb += p[2]; }
    return [sr / b.length, sg / b.length, sb / b.length];
  });

  // 8 iterations of perceptual K-Means refinement
  const distSq = (r, g, b, c) => {
    const dr = r - c[0], dg = g - c[1], db = b - c[2];
    return 2.0 * dr * dr + 4.0 * dg * dg + 1.5 * db * db;
  };
  for (let iter = 0; iter < 8; iter++) {
    const sums = centroids.map(() => [0, 0, 0, 0]);
    for (const p of samples) {
      let best = 0, bd = Infinity;
      for (let k = 0; k < centroids.length; k++) {
        const d = distSq(p[0], p[1], p[2], centroids[k]);
        if (d < bd) { bd = d; best = k; }
      }
      sums[best][0] += p[0];
      sums[best][1] += p[1];
      sums[best][2] += p[2];
      sums[best][3] += 1;
    }
    for (let k = 0; k < centroids.length; k++) {
      if (sums[k][3] > 0) {
        centroids[k] = [
          sums[k][0] / sums[k][3],
          sums[k][1] / sums[k][3],
          sums[k][2] / sums[k][3],
        ];
      }
    }
  }

  const palette = centroids.map(c => [round(c[0]), round(c[1]), round(c[2])]);

  // Apply palette to all opaque pixels
  for (let i = 0; i < rgba.length; i += 4) {
    if (rgba[i + 3] <= 127) {
      rgba[i + 3] = 0;
      continue;
    }
    let best = 0, bd = Infinity;
    for (let k = 0; k < palette.length; k++) {
      const d = distSq(rgba[i], rgba[i + 1], rgba[i + 2], palette[k]);
      if (d < bd) { bd = d; best = k; }
    }
    rgba[i] = palette[best][0];
    rgba[i + 1] = palette[best][1];
    rgba[i + 2] = palette[best][2];
    rgba[i + 3] = 255;
  }
  return palette;
}

// ---- Dilate opaque RGB into transparent border pixels (color-bleed padding, alpha remains 0) ----
function bleedEdges(rgba, w, h, passes = 4) {
  let valid = new Uint8Array(w * h);
  for (let p = 0; p < w * h; p++) if (rgba[p * 4 + 3] > 127) valid[p] = 1;

  for (let pass = 0; pass < passes; pass++) {
    const nextValid = new Uint8Array(valid);
    const snap = new Uint8Array(rgba);
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const p = y * w + x;
        if (valid[p]) continue;
        let sr = 0, sg = 0, sb = 0, cnt = 0;
        for (let oy = -1; oy <= 1; oy++) {
          for (let ox = -1; ox <= 1; ox++) {
            const nx = x + ox, ny = y + oy;
            if (nx < 0 || nx >= w || ny < 0 || ny >= h) continue;
            const np = ny * w + nx;
            if (valid[np]) {
              sr += snap[np * 4]; sg += snap[np * 4 + 1]; sb += snap[np * 4 + 2];
              cnt++;
            }
          }
        }
        if (cnt > 0) {
          rgba[p * 4] = round(sr / cnt);
          rgba[p * 4 + 1] = round(sg / cnt);
          rgba[p * 4 + 2] = round(sb / cnt);
          nextValid[p] = 1;
        }
      }
    }
    valid = nextValid;
  }
}

// ---- Synthesize 2D Tangent-Space Normal Map per cluster (Macro Pillow Dome + Micro Leaf Relief) ----
function buildClusterNormalMap(cellRgba, cellW, cellH, strength, macroW, microW) {
  const N = cellW * cellH;
  const alpha = new Float32Array(N);
  const luma = new Float32Array(N);

  for (let i = 0; i < N; i++) {
    alpha[i] = cellRgba[i * 4 + 3] > 127 ? 1.0 : 0.0;
    luma[i] = (0.299 * cellRgba[i * 4] + 0.587 * cellRgba[i * 4 + 1] + 0.114 * cellRgba[i * 4 + 2]) / 255.0;
  }

  // Exact squared-distance chamfer/two-pass Euclidean distance transform to transparent pixels
  const dist = new Float32Array(N);
  const INF = 1e6;
  for (let i = 0; i < N; i++) dist[i] = alpha[i] > 0.5 ? INF : 0.0;

  // Forward pass
  for (let y = 0; y < cellH; y++) {
    for (let x = 0; x < cellW; x++) {
      const i = y * cellW + x;
      let d = dist[i];
      if (x > 0) d = min(d, dist[i - 1] + 1.0);
      if (y > 0) d = min(d, dist[i - cellW] + 1.0);
      if (x > 0 && y > 0) d = min(d, dist[i - cellW - 1] + 1.414);
      if (x + 1 < cellW && y > 0) d = min(d, dist[i - cellW + 1] + 1.414);
      dist[i] = d;
    }
  }
  // Backward pass
  for (let y = cellH - 1; y >= 0; y--) {
    for (let x = cellW - 1; x >= 0; x--) {
      const i = y * cellW + x;
      let d = dist[i];
      if (x + 1 < cellW) d = min(d, dist[i + 1] + 1.0);
      if (y + 1 < cellH) d = min(d, dist[i + cellW] + 1.0);
      if (x + 1 < cellW && y + 1 < cellH) d = min(d, dist[i + cellW + 1] + 1.414);
      if (x > 0 && y + 1 < cellH) d = min(d, dist[i + cellW - 1] + 1.414);
      dist[i] = d;
    }
  }

  let maxD = 1.0;
  for (let i = 0; i < N; i++) if (dist[i] < INF * 0.5 && dist[i] > maxD) maxD = dist[i];

  // Smooth the distance field slightly (2 box passes) so cluster pillow dome curves organically
  let dome = new Float32Array(N);
  for (let i = 0; i < N; i++) {
    const t = clamp(dist[i] / maxD, 0, 1);
    // Soft pillow hemisphere profile
    dome[i] = sqrt(max(0, 1.0 - pow(1.0 - t, 2.0)));
  }
  for (let pass = 0; pass < 2; pass++) {
    const tmp = new Float32Array(N);
    for (let y = 0; y < cellH; y++) {
      for (let x = 0; x < cellW; x++) {
        let s = 0, c = 0;
        for (let oy = -1; oy <= 1; oy++) {
          for (let ox = -1; ox <= 1; ox++) {
            const nx = clamp(x + ox, 0, cellW - 1);
            const ny = clamp(y + oy, 0, cellH - 1);
            s += dome[ny * cellW + nx];
            c++;
          }
        }
        tmp[y * cellW + x] = s / c;
      }
    }
    dome = tmp;
  }

  // Normalize micro luma across foreground pixels so dark inner cluster still gets crisp leaf micro-normals
  let lMin = 1.0, lMax = 0.0;
  for (let i = 0; i < N; i++) {
    if (alpha[i] > 0.5) {
      if (luma[i] < lMin) lMin = luma[i];
      if (luma[i] > lMax) lMax = luma[i];
    }
  }
  const lSpan = max(0.08, lMax - lMin);

  // Combined heightfield: Macro pillow + Micro individual leaf-overlap relief
  const height = new Float32Array(N);
  for (let i = 0; i < N; i++) {
    const nl = alpha[i] > 0.5 ? clamp((luma[i] - lMin) / lSpan, 0, 1) : 0.0;
    height[i] = dome[i] * macroW + nl * microW * (0.35 + 0.65 * dome[i]);
  }

  // Sobel gradient -> OpenGL/Godot tangent-space normal (+X right, +Y up in UV-flipped space -> Godot +Y down in image)
  // Note: In Godot spatial shaders with standard UV (0,0 top-left), NORMAL_MAP green channel +G points toward +V (downward)
  // unless inverted; standard OpenGL normal map has +Y = UP, so ny = +dh/dy (since image y goes down, upward slope has higher height at smaller y -> h(y-1) - h(y+1) > 0!).
  const out = new Uint8Array(N * 4);
  const sampleH = (x, y) => height[clamp(y, 0, cellH - 1) * cellW + clamp(x, 0, cellW - 1)];

  for (let y = 0; y < cellH; y++) {
    for (let x = 0; x < cellW; x++) {
      const i = y * cellW + x;
      const tl = sampleH(x - 1, y - 1), t = sampleH(x, y - 1), tr = sampleH(x + 1, y - 1);
      const l = sampleH(x - 1, y), r = sampleH(x + 1, y);
      const bl = sampleH(x - 1, y + 1), b = sampleH(x, y + 1), br = sampleH(x + 1, y + 1);

      const gx = (tr + 2 * r + br) - (tl + 2 * l + bl);
      const gy = (bl + 2 * b + br) - (tl + 2 * t + tr);

      // Normal vector pointing away from slope
      let nx = -gx * strength;
      let ny =  gy * strength; // OpenGL convention: +Y is UP (towards y=0)
      let nz = 1.0;
      const len = sqrt(nx * nx + ny * ny + nz * nz);
      nx /= len; ny /= len; nz /= len;

      out[i * 4]     = clamp(round((nx * 0.5 + 0.5) * 255), 0, 255);
      out[i * 4 + 1] = clamp(round((ny * 0.5 + 0.5) * 255), 0, 255);
      out[i * 4 + 2] = clamp(round((nz * 0.5 + 0.5) * 255), 0, 255);
      out[i * 4 + 3] = 255;
    }
  }
  return out;
}

function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); }

// ---- Build 4x zoomed visual QA review strip (Albedo on dark checkerboard + Normal Map + Palette Swatch) ----
function saveQAReview(reviewPath, albedo, normal, w, h, palette) {
  const Z = 4;
  const pad = 12;
  const swH = 28;
  const rw = w * Z * 2 + pad * 3;
  const rh = h * Z + pad * 3 + swH;
  const buf = new Uint8Array(rw * rh * 4);
  // Dark slate studio background
  for (let i = 0; i < rw * rh; i++) {
    buf[i * 4] = 34; buf[i * 4 + 1] = 38; buf[i * 4 + 2] = 44; buf[i * 4 + 3] = 255;
  }

  // Left panel: 4x nearest albedo over crisp dark checkerboard
  for (let y = 0; y < h * Z; y++) {
    const sy = (y / Z) | 0;
    for (let x = 0; x < w * Z; x++) {
      const sx = (x / Z) | 0;
      const si = (sy * w + sx) * 4;
      const di = ((pad + y) * rw + (pad + x)) * 4;
      if (albedo[si + 3] > 127) {
        buf[di] = albedo[si]; buf[di + 1] = albedo[si + 1]; buf[di + 2] = albedo[si + 2];
      } else {
        const chk = (((x >> 3) + (y >> 3)) & 1) ? 58 : 48;
        buf[di] = chk; buf[di + 1] = chk + 2; buf[di + 2] = chk + 5;
      }
      buf[di + 3] = 255;
    }
  }

  // Right panel: 4x nearest synthesized tangent normal map
  const ox2 = pad * 2 + w * Z;
  for (let y = 0; y < h * Z; y++) {
    const sy = (y / Z) | 0;
    for (let x = 0; x < w * Z; x++) {
      const sx = (x / Z) | 0;
      const si = (sy * w + sx) * 4;
      const di = ((pad + y) * rw + (ox2 + x)) * 4;
      if (albedo[si + 3] > 127) {
        buf[di] = normal[si]; buf[di + 1] = normal[si + 1]; buf[di + 2] = normal[si + 2];
      } else {
        buf[di] = 128; buf[di + 1] = 128; buf[di + 2] = 255;
      }
      buf[di + 3] = 255;
    }
  }

  // Bottom palette bar (sorted dark -> light)
  const sorted = [...palette].sort((a, b) => (a[0] * 0.3 + a[1] * 0.59 + a[2] * 0.11) - (b[0] * 0.3 + b[1] * 0.59 + b[2] * 0.11));
  const swY = pad * 2 + h * Z;
  const totalBarW = rw - pad * 2;
  for (let k = 0; k < sorted.length; k++) {
    const x0 = pad + floor((k / sorted.length) * totalBarW);
    const x1 = pad + floor(((k + 1) / sorted.length) * totalBarW) - 1;
    const [r, g, b] = sorted[k];
    for (let y = swY; y < swY + swH; y++) {
      for (let x = x0; x < x1; x++) {
        const di = (y * rw + x) * 4;
        buf[di] = r; buf[di + 1] = g; buf[di + 2] = b; buf[di + 3] = 255;
      }
    }
  }

  savePNG(reviewPath, rw, rh, buf, false);
}

// ---- Main ----
function main() {
  const args = parseArgs(process.argv);
  if (!args.in) {
    console.error('Usage: node blender_assets/process_pixel_tree_clusters.mjs --in <raw_image> --name <species>');
    process.exit(1);
  }

  const rawImg = loadImage(args.in);
  const rawUnique = countUniqueColors(rawImg.data);
  const atlasW = args.cols * args.cellW;
  const atlasH = args.rows * args.cellH;
  const atlasAlbedo = new Uint8Array(atlasW * atlasH * 4);
  const atlasNormal = new Uint8Array(atlasW * atlasH * 4);

  const qw = floor(rawImg.w / args.cols);
  const qh = floor(rawImg.h / args.rows);

  const cells = [];
  for (let r = 0; r < args.rows; r++) {
    for (let c = 0; c < args.cols; c++) {
      const quad = matteQuadrant(rawImg, c * qw, r * qh, qw, qh, args.bgTol);
      const cell = alignToPixelGrid(quad, args.cellW, args.cellH, args.padPx, !!args.despill);
      cells.push({ r, c, cell });
    }
  }

  // Assemble albedo atlas first so color quantization is 100% shared across all 4 clusters!
  for (const { r, c, cell } of cells) {
    for (let y = 0; y < args.cellH; y++) {
      for (let x = 0; x < args.cellW; x++) {
        const si = (y * args.cellW + x) * 4;
        const di = ((r * args.cellH + y) * atlasW + (c * args.cellW + x)) * 4;
        atlasAlbedo[di] = cell[si];
        atlasAlbedo[di + 1] = cell[si + 1];
        atlasAlbedo[di + 2] = cell[si + 2];
        atlasAlbedo[di + 3] = cell[si + 3];
      }
    }
  }

  const palette = quantizePalette(atlasAlbedo, args.colors);
  const quantUnique = countUniqueColors(atlasAlbedo);

  // Extract back each quantized cell to synthesize crisp per-cluster normal map
  for (let r = 0; r < args.rows; r++) {
    for (let c = 0; c < args.cols; c++) {
      const cell = new Uint8Array(args.cellW * args.cellH * 4);
      for (let y = 0; y < args.cellH; y++) {
        for (let x = 0; x < args.cellW; x++) {
          const si = ((r * args.cellH + y) * atlasW + (c * args.cellW + x)) * 4;
          const di = (y * args.cellW + x) * 4;
          cell[di] = atlasAlbedo[si];
          cell[di + 1] = atlasAlbedo[si + 1];
          cell[di + 2] = atlasAlbedo[si + 2];
          cell[di + 3] = atlasAlbedo[si + 3];
        }
      }
      const nrm = buildClusterNormalMap(
        cell, args.cellW, args.cellH,
        args.normalStrength, args.macroWeight, args.microWeight
      );
      for (let y = 0; y < args.cellH; y++) {
        for (let x = 0; x < args.cellW; x++) {
          const si = (y * args.cellW + x) * 4;
          const di = ((r * args.cellH + y) * atlasW + (c * args.cellW + x)) * 4;
          atlasNormal[di] = nrm[si];
          atlasNormal[di + 1] = nrm[si + 1];
          atlasNormal[di + 2] = nrm[si + 2];
          atlasNormal[di + 3] = 255;
        }
      }
    }
  }

  // Dilate opaque leaf colors into transparent border pixels (keeps alpha=0, prevents dark halos)
  bleedEdges(atlasAlbedo, atlasW, atlasH, 4);

  const albedoPath = resolve(args.outDir, `ws_atlas_${args.name}.png`);
  const normalPath = resolve(args.outDir, `ws_atlas_${args.name}_normal.png`);
  const reviewPath = resolve(args.reviewDir, `qa_atlas_${args.name}.png`);

  savePNG(albedoPath, atlasW, atlasH, atlasAlbedo, true);
  savePNG(normalPath, atlasW, atlasH, atlasNormal, false);
  saveQAReview(reviewPath, atlasAlbedo, atlasNormal, atlasW, atlasH, palette);

  console.log(
    `PIXEL_CLUSTER_OK name=${args.name} raw=${rawImg.w}x${rawImg.h} (${rawUnique} colors) -> ` +
    `atlas=${atlasW}x${atlasH} (${quantUnique} colors, ${args.cols}x${args.rows} cells of ${args.cellW}x${args.cellH})\n` +
    `  albedo: ${albedoPath}\n` +
    `  normal: ${normalPath}\n` +
    `  review: ${reviewPath}`
  );
}

main();
