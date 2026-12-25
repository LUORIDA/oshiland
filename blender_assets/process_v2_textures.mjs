// 《欧世兰德传奇 2.0》 Seamless 16-Bit HD-2D Texture Processor (Nano Banana 3 Decomposed Tiles)
// Features:
//   1. Loads raw 2K orthographic texture PNG/JPG decomposed from concept art via Nano Banana 3
//   2. Flattens low-frequency illumination vignette/gradients (kills checkerboard tile grid!)
//   3. Crisp pixel-art quantization downsample to native 256x256 (or 128x128) with subtle contrast sharpening
//   4. Efros-Freeman Minimum-Error Seam Cut (Dynamic Programming) across shifted X & Y boundaries:
//      produces 100% SEAMLESSLY TILEABLE textures with ZERO blurry crossfade ghosting!
//   5. Optional 24–40 color Median-Cut/K-Means pixel palette lock for authentic 16-bit HD-2D cohesion
//   6. Exports lossless PNG + Godot 4.7 lossless .import sidecar + 2x2 Tiled QA Preview Sheet!
//
// Usage:
//   node blender_assets/process_v2_textures.mjs --in <raw.jpg> --out assets/textures/pixel/v2_meadow_turf.png --size 256 --colors 36 --qa blender_assets/texture_review/qa_v2_meadow_turf_2x2.png

import { readFileSync, writeFileSync, existsSync, mkdirSync, unlinkSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { resolve, extname, dirname, basename } from 'node:path';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const { floor, round, min, max, abs, sqrt } = Math;

function parseArgs(argv) {
  const args = {
    in: '',
    out: '',
    qa: '',
    size: 256,
    colors: 40,       // 0 = skip palette quantization
    flatten: 0.72,    // illumination gradient flattening strength (0..1)
    seamBand: 44,     // DP min-cut search band half-width in output pixels
    cropMargin: 0.03, // trim outer 3% border to remove any AI frame edge artifacts
    autoPeriod: false,// detect exact 2x2 sub-tile period inside a 2K AI tiled preview!
    seamCut: true,    // run Efros-Freeman DP seam cut after period/crop
  };
  for (let i = 2; i < argv.length; i++) {
    const k = argv[i];
    if (k === '--autoPeriod') { args.autoPeriod = true; continue; }
    if (k === '--noSeamCut') { args.seamCut = false; continue; }
    if (k.startsWith('--') && i + 1 < argv.length) {
      const name = k.slice(2);
      const val = argv[++i];
      if (['size', 'colors', 'seamBand'].includes(name)) args[name] = parseInt(val, 10);
      else if (['flatten', 'cropMargin'].includes(name)) args[name] = parseFloat(val);
      else args[name] = val;
    }
  }
  if (!args.in || !args.out) {
    throw new Error('Usage: node process_v2_textures.mjs --in <raw> --out <dest.png> [--qa <qa.png>]');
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
      out[di + 3] = 255;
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
  const tmpPng = absPath + '.__tmp_tex.png';
  const ps = `Add-Type -AssemblyName System.Drawing; $img = [System.Drawing.Image]::FromFile('${absPath.replace(/'/g, "''")}'); $bmp = New-Object System.Drawing.Bitmap($img); $bmp.Save('${tmpPng.replace(/'/g, "''")}', [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose(); $img.Dispose();`;
  execFileSync('powershell', ['-NoProfile', '-Command', ps], { stdio: 'pipe' });
  try {
    return decodePNG(readFileSync(tmpPng));
  } finally {
    if (existsSync(tmpPng)) unlinkSync(tmpPng);
  }
}

function clamp255(v) { return v < 0 ? 0 : v > 255 ? 255 : round(v); }

// Auto-detect exact 2x2 repeat period (px, py) near (w/2, h/2) via SAD error
function detectSubtilePeriod(img) {
  const { w, h, data } = img;
  const searchMinX = floor(w * 0.44), searchMaxX = floor(w * 0.56);
  const searchMinY = floor(h * 0.44), searchMaxY = floor(h * 0.56);
  let bestPx = floor(w / 2), bestErrX = Infinity;
  for (let dx = searchMinX; dx <= searchMaxX; dx++) {
    let err = 0, cnt = 0;
    for (let y = 32; y < h - 32; y += 16) {
      for (let x = 32; x < w - dx - 32; x += 16) {
        const i1 = (y * w + x) * 4, i2 = (y * w + (x + dx)) * 4;
        err += abs(data[i1] - data[i2]) + abs(data[i1 + 1] - data[i2 + 1]) + abs(data[i1 + 2] - data[i2 + 2]);
        cnt++;
      }
    }
    const mean = err / max(1, cnt);
    if (mean < bestErrX) { bestErrX = mean; bestPx = dx; }
  }
  let bestPy = floor(h / 2), bestErrY = Infinity;
  for (let dy = searchMinY; dy <= searchMaxY; dy++) {
    let err = 0, cnt = 0;
    for (let y = 32; y < h - dy - 32; y += 16) {
      for (let x = 32; x < w - 32; x += 16) {
        const i1 = (y * w + x) * 4, i2 = ((y + dy) * w + x) * 4;
        err += abs(data[i1] - data[i2]) + abs(data[i1 + 1] - data[i2 + 1]) + abs(data[i1 + 2] - data[i2 + 2]);
        cnt++;
      }
    }
    const mean = err / max(1, cnt);
    if (mean < bestErrY) { bestErrY = mean; bestPy = dy; }
  }
  console.log(`  Auto-period detected: px=${bestPx} (err=${bestErrX.toFixed(1)}), py=${bestPy} (err=${bestErrY.toFixed(1)})`);
  return { px: bestPx, py: bestPy, errX: bestErrX, errY: bestErrY };
}

// Crisp area-sampled square crop & resize (supports either full frame or exact detected period!)
function downsampleCrisp(img, outSize, cropMargin, periodBox = null) {
  let srcX0, srcY0, srcW, srcH;
  if (periodBox) {
    srcX0 = periodBox.x0;
    srcY0 = periodBox.y0;
    srcW = periodBox.pw;
    srcH = periodBox.ph;
  } else {
    const side = min(img.w, img.h);
    const mx = floor(side * cropMargin);
    srcX0 = floor((img.w - side) / 2) + mx;
    srcY0 = floor((img.h - side) / 2) + mx;
    srcW = side - 2 * mx;
    srcH = side - 2 * mx;
  }
  const out = new Float32Array(outSize * outSize * 3);
  const scaleX = srcW / outSize;
  const scaleY = srcH / outSize;

  for (let y = 0; y < outSize; y++) {
    const sy0 = srcY0 + (y + 0.22) * scaleY;
    const sy1 = srcY0 + (y + 0.78) * scaleY;
    const iy0 = max(0, floor(sy0));
    const iy1 = min(img.h - 1, floor(sy1));
    for (let x = 0; x < outSize; x++) {
      const sx0 = srcX0 + (x + 0.22) * scaleX;
      const sx1 = srcX0 + (x + 0.78) * scaleX;
      const ix0 = max(0, floor(sx0));
      const ix1 = min(img.w - 1, floor(sx1));
      let r = 0, g = 0, b = 0, cnt = 0;
      for (let yy = iy0; yy <= iy1; yy++) {
        for (let xx = ix0; xx <= ix1; xx++) {
          const i = (yy * img.w + xx) * 4;
          r += img.data[i]; g += img.data[i + 1]; b += img.data[i + 2];
          cnt++;
        }
      }
      const di = (y * outSize + x) * 3;
      out[di] = r / cnt; out[di + 1] = g / cnt; out[di + 2] = b / cnt;
    }
  }
  return out;
}

// Separable box blur (3 passes ~ Gaussian) for low-frequency lighting gradient removal
function blurRGB(src, w, h, radius) {
  let a = new Float32Array(src);
  let b = new Float32Array(src.length);
  for (let pass = 0; pass < 3; pass++) {
    // Horizontal
    for (let y = 0; y < h; y++) {
      for (let c = 0; c < 3; c++) {
        let sum = 0;
        const win = 2 * radius + 1;
        for (let k = -radius; k <= radius; k++) {
          const xx = min(w - 1, max(0, k));
          sum += a[(y * w + xx) * 3 + c];
        }
        for (let x = 0; x < w; x++) {
          b[(y * w + x) * 3 + c] = sum / win;
          const xOut = min(w - 1, max(0, x - radius));
          const xIn  = min(w - 1, max(0, x + radius + 1));
          sum += a[(y * w + xIn) * 3 + c] - a[(y * w + xOut) * 3 + c];
        }
      }
    }
    // Vertical
    for (let x = 0; x < w; x++) {
      for (let c = 0; c < 3; c++) {
        let sum = 0;
        const win = 2 * radius + 1;
        for (let k = -radius; k <= radius; k++) {
          const yy = min(h - 1, max(0, k));
          sum += b[(yy * w + x) * 3 + c];
        }
        for (let y = 0; y < h; y++) {
          a[(y * w + x) * 3 + c] = sum / win;
          const yOut = min(h - 1, max(0, y - radius));
          const yIn  = min(h - 1, max(0, y + radius + 1));
          sum += b[(yIn * w + x) * 3 + c] - b[(yOut * w + x) * 3 + c];
        }
      }
    }
  }
  return a;
}

function flattenLighting(rgb, size, strength) {
  if (strength <= 0.001) return rgb;
  const low = blurRGB(rgb, size, size, max(16, floor(size / 6)));
  let mr = 0, mg = 0, mb = 0;
  const n = size * size;
  for (let i = 0; i < n; i++) {
    mr += rgb[i * 3]; mg += rgb[i * 3 + 1]; mb += rgb[i * 3 + 2];
  }
  mr /= n; mg /= n; mb /= n;
  const out = new Float32Array(rgb.length);
  for (let i = 0; i < n; i++) {
    out[i * 3]     = min(255, max(0, rgb[i * 3]     - (low[i * 3]     - mr) * strength));
    out[i * 3 + 1] = min(255, max(0, rgb[i * 3 + 1] - (low[i * 3 + 1] - mg) * strength));
    out[i * 3 + 2] = min(255, max(0, rgb[i * 3 + 2] - (low[i * 3 + 2] - mb) * strength));
  }
  return out;
}

// Efros-Freeman Minimum-Error Seam Quilting across a single axis (periodically wrapped!)
// Replaces blurry alpha-blending with a razor-sharp pixel-aligned min-error seam cut.
function makeSeamlessHorizontal(src, w, h, band) {
  const half = w >> 1;
  // Shifted version places the old vertical seam right at x = half
  const shifted = new Float32Array(src.length);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const sx = (x + half) % w;
      const si = (y * w + sx) * 3;
      const di = (y * w + x) * 3;
      shifted[di] = src[si]; shifted[di + 1] = src[si + 1]; shifted[di + 2] = src[si + 2];
    }
  }
  // Stitch shifted (left/right intact!) with an unshifted patch across the center column x in [half-band, half+band]
  // Using two independent DP cuts: left cut xL in [half-band, half-4] (shifted -> src) and right cut xR in [half+4, half+band] (src -> shifted)
  const findVertCut = (xMin, xMax) => {
    const bw = xMax - xMin + 1;
    const cost = new Float32Array(h * bw);
    const parent = new Int16Array(h * bw);
    const pixErr = (x, y) => {
      const i = (y * w + x) * 3;
      const dr = shifted[i] - src[i];
      const dg = shifted[i + 1] - src[i + 1];
      const db = shifted[i + 2] - src[i + 2];
      // Slight penalty near outer edges of band so seam stays comfortably inside
      return dr * dr + dg * dg + db * db;
    };
    for (let k = 0; k < bw; k++) cost[k] = pixErr(xMin + k, 0);
    for (let y = 1; y < h; y++) {
      for (let k = 0; k < bw; k++) {
        let bestK = k, bestC = cost[(y - 1) * bw + k];
        if (k > 0 && cost[(y - 1) * bw + (k - 1)] < bestC) { bestC = cost[(y - 1) * bw + (k - 1)]; bestK = k - 1; }
        if (k + 1 < bw && cost[(y - 1) * bw + (k + 1)] < bestC) { bestC = cost[(y - 1) * bw + (k + 1)]; bestK = k + 1; }
        cost[y * bw + k] = pixErr(xMin + k, y) + bestC;
        parent[y * bw + k] = bestK;
      }
    }
    let bestK = 0, bestC = Infinity;
    for (let k = 0; k < bw; k++) {
      if (cost[(h - 1) * bw + k] < bestC) { bestC = cost[(h - 1) * bw + k]; bestK = k; }
    }
    const cut = new Int16Array(h);
    let cur = bestK;
    for (let y = h - 1; y >= 0; y--) {
      cut[y] = xMin + cur;
      cur = parent[y * bw + cur];
    }
    return cut;
  };

  const cutL = findVertCut(max(4, half - band), half - 6);
  const cutR = findVertCut(half + 6, min(w - 5, half + band));
  const out = new Float32Array(shifted);
  for (let y = 0; y < h; y++) {
    const xl = cutL[y], xr = cutR[y];
    for (let x = xl; x <= xr; x++) {
      const i = (y * w + x) * 3;
      // Razor-sharp 1px micro-feather strictly on the cut pixel itself -> 0 ghosting!
      let a = 1.0;
      if (x === xl || x === xr) a = 0.5;
      out[i]     = shifted[i]     * (1 - a) + src[i]     * a;
      out[i + 1] = shifted[i + 1] * (1 - a) + src[i + 1] * a;
      out[i + 2] = shifted[i + 2] * (1 - a) + src[i + 2] * a;
    }
  }
  return out;
}

function transposeRGB(src, size) {
  const out = new Float32Array(src.length);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const si = (y * size + x) * 3;
      const di = (x * size + y) * 3;
      out[di] = src[si]; out[di + 1] = src[si + 1]; out[di + 2] = src[si + 2];
    }
  }
  return out;
}

function makeSeamless2D(rgb, size, band) {
  const hDone = makeSeamlessHorizontal(rgb, size, size, band);
  const t1 = transposeRGB(hDone, size);
  const vDone = makeSeamlessHorizontal(t1, size, size, band);
  return transposeRGB(vDone, size);
}

// Crisp unsharp mask to restore punchy 16-bit HD-2D micro-contrast after downsampling
function sharpenCrisp(rgb, size, amount = 0.30) {
  const out = new Float32Array(rgb.length);
  for (let y = 0; y < size; y++) {
    const ym = (y + size - 1) % size, yp = (y + 1) % size;
    for (let x = 0; x < size; x++) {
      const xm = (x + size - 1) % size, xp = (x + 1) % size;
      const i = (y * size + x) * 3;
      for (let c = 0; c < 3; c++) {
        const avg = (
          rgb[(ym * size + x) * 3 + c] + rgb[(yp * size + x) * 3 + c] +
          rgb[(y * size + xm) * 3 + c] + rgb[(y * size + xp) * 3 + c]
        ) * 0.25;
        out[i + c] = min(255, max(0, rgb[i + c] + (rgb[i + c] - avg) * amount));
      }
    }
  }
  return out;
}

// Fast Median-Cut + K-Means palette lock (authentic 16-bit color discipline!)
function quantizePalette(rgb, size, k) {
  if (!k || k <= 0) return rgb;
  const n = size * size;
  const pts = [];
  const stride = max(1, floor(n / 16384));
  for (let i = 0; i < n; i += stride) {
    pts.push([rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]]);
  }
  let buckets = [pts];
  while (buckets.length < k) {
    let bestIdx = -1, bestSpan = -1, bestCh = 0;
    for (let b = 0; b < buckets.length; b++) {
      const arr = buckets[b];
      if (arr.length < 2) continue;
      for (let c = 0; c < 3; c++) {
        let lo = 255, hi = 0;
        for (const p of arr) { if (p[c] < lo) lo = p[c]; if (p[c] > hi) hi = p[c]; }
        if (hi - lo > bestSpan) { bestSpan = hi - lo; bestIdx = b; bestCh = c; }
      }
    }
    if (bestIdx < 0) break;
    const arr = buckets.splice(bestIdx, 1)[0];
    arr.sort((a, b) => a[bestCh] - b[bestCh]);
    const mid = arr.length >> 1;
    buckets.push(arr.slice(0, mid), arr.slice(mid));
  }
  let pal = buckets.map(arr => {
    let r = 0, g = 0, b = 0;
    for (const p of arr) { r += p[0]; g += p[1]; b += p[2]; }
    return [r / arr.length, g / arr.length, b / arr.length];
  });
  // 4 K-Means refinement passes
  for (let it = 0; it < 4; it++) {
    const sums = pal.map(() => [0, 0, 0, 0]);
    for (const p of pts) {
      let bi = 0, bd = Infinity;
      for (let j = 0; j < pal.length; j++) {
        const dr = p[0] - pal[j][0], dg = p[1] - pal[j][1], db = p[2] - pal[j][2];
        const d = dr * dr * 0.30 + dg * dg * 0.59 + db * db * 0.11;
        if (d < bd) { bd = d; bi = j; }
      }
      sums[bi][0] += p[0]; sums[bi][1] += p[1]; sums[bi][2] += p[2]; sums[bi][3]++;
    }
    for (let j = 0; j < pal.length; j++) {
      if (sums[j][3] > 0) {
        pal[j] = [sums[j][0] / sums[j][3], sums[j][1] / sums[j][3], sums[j][2] / sums[j][3]];
      }
    }
  }
  const out = new Float32Array(rgb.length);
  for (let i = 0; i < n; i++) {
    const r = rgb[i * 3], g = rgb[i * 3 + 1], b = rgb[i * 3 + 2];
    let bi = 0, bd = Infinity;
    for (let j = 0; j < pal.length; j++) {
      const dr = r - pal[j][0], dg = g - pal[j][1], db = b - pal[j][2];
      const d = dr * dr * 0.30 + dg * dg * 0.59 + db * db * 0.11;
      if (d < bd) { bd = d; bi = j; }
    }
    out[i * 3] = pal[bi][0]; out[i * 3 + 1] = pal[bi][1]; out[i * 3 + 2] = pal[bi][2];
  }
  return out;
}

function rgbToRGBA(rgb, size) {
  const rgba = new Uint8Array(size * size * 4);
  for (let i = 0; i < size * size; i++) {
    rgba[i * 4]     = clamp255(rgb[i * 3]);
    rgba[i * 4 + 1] = clamp255(rgb[i * 3 + 1]);
    rgba[i * 4 + 2] = clamp255(rgb[i * 3 + 2]);
    rgba[i * 4 + 3] = 255;
  }
  return rgba;
}

function tile2x2(rgba, size) {
  const s2 = size * 2;
  const out = new Uint8Array(s2 * s2 * 4);
  for (let y = 0; y < s2; y++) {
    const sy = y % size;
    for (let x = 0; x < s2; x++) {
      const sx = x % size;
      const si = (sy * size + sx) * 4;
      const di = (y * s2 + x) * 4;
      out[di] = rgba[si]; out[di + 1] = rgba[si + 1]; out[di + 2] = rgba[si + 2]; out[di + 3] = 255;
    }
  }
  return out;
}

function writeGodotLosslessImport(pngPath) {
  const impPath = pngPath + '.import';
  const rel = pngPath.replace(/\\/g, '/');
  const idx = rel.indexOf('assets/');
  const resPath = idx >= 0 ? 'res://' + rel.slice(idx) : 'res://assets/textures/pixel/' + basename(pngPath);
  const body = `[remap]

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
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
`;
  writeFileSync(impPath, body, 'utf8');
}

function main() {
  const args = parseArgs(process.argv);
  const src = loadImage(args.in);
  console.log(`Loaded ${basename(args.in)} (${src.w}x${src.h})`);

  let periodBox = null;
  if (args.autoPeriod) {
    const p = detectSubtilePeriod(src);
    // Offset slightly inward from image edge (e.g. +64px) so we sample the crispest inner single period!
    const x0 = min(src.w - p.px, 64);
    const y0 = min(src.h - p.py, 64);
    periodBox = { x0, y0, pw: p.px, ph: p.py };
  }
  let rgb = downsampleCrisp(src, args.size, args.cropMargin, periodBox);
  rgb = flattenLighting(rgb, args.size, args.flatten);
  if (args.seamCut) {
    rgb = makeSeamless2D(rgb, args.size, min(args.seamBand, floor(args.size * 0.22)));
  }
  rgb = sharpenCrisp(rgb, args.size, 0.24);
  rgb = quantizePalette(rgb, args.size, args.colors);

  const rgba = rgbToRGBA(rgb, args.size);
  mkdirSync(dirname(resolve(args.out)), { recursive: true });
  writeFileSync(resolve(args.out), encodePNG(args.size, args.size, rgba));
  writeGodotLosslessImport(resolve(args.out));
  console.log(`  -> Wrote lossless ${args.size}x${args.size} tile: ${args.out}`);

  if (args.qa) {
    mkdirSync(dirname(resolve(args.qa)), { recursive: true });
    writeFileSync(resolve(args.qa), encodePNG(args.size * 2, args.size * 2, tile2x2(rgba, args.size)));
    console.log(`  -> Wrote 2x2 seamless QA sheet: ${args.qa}`);
  }
}

// node blender_assets/process_v2_textures.mjs --architecture
function architecture() {
  const src = loadImage('blender_assets/market_review/v2_architecture/source.png');
  if (src.w !== 1536 || src.h !== 1024) throw Error('Expected the original 3x2 swatch sheet');
  // Crop to the last full tile / plank. Narrow periodic joins preserve the
  // straight courses. Plaster wraps horizontally only, from soot down to moss.
  const tiles = [
    ['roof_dark_tiles', 0, 0, 511, 508],
    ['aged_walnut_wood', 514, 2, 507, 496],
    ['aged_lime_plaster', 1027, 1, 508, 510],
    ['warm_lattice_window', 1, 513, 510, 510],
    ['hemp_awning', 516, 518, 503, 500],
    ['carved_bridge_stone', 1025, 513, 510, 510],
  ];
  const n = 256;
  for (const [name,x0,y0,pw,ph] of tiles) {
    let rgb = downsampleCrisp(src, n, 0, {x0,y0,pw,ph});
    // At 58 px/m fit 18 narrow ribs per repeat. Splice on the edge
    // of rib six and the overlap at the end of the fifth course.
    if (name === 'roof_dark_tiles') {
      const repeated = {w:pw+255,h:ph+249,data:new Uint8Array((pw+255)*(ph+249)*4)};
      for (let j=0;j<repeated.h;j++) for (let i=0;i<repeated.w;i++) {
        const off = ((y0+j%ph)*src.w+x0+i%pw)*4;
        repeated.data.set(src.data.subarray(off,off+4),(j*repeated.w+i)*4);
      }
      rgb = downsampleCrisp(repeated,n,0,{x0:0,y0:0,pw:repeated.w,ph:repeated.h});
    }
    if (name === 'carved_bridge_stone') {
      for (let j=0; j<rgb.length; j+=3) {
        rgb[j] *= .91;
        rgb[j+2] = min(255, rgb[j+2]*1.13);
      }
    }
    rgb = sharpenCrisp(rgb,n,.16);
    for (const step of name === 'aged_lime_plaster' ? [1] : [1,n]) {
      for (let i=0; i<n; i++) for (let d=0; d<5; d++) for (let c=0; c<3; c++) {
        const a = 3*(i*n/step+d*step)+c;
        const b = a+3*(n-1-2*d)*step;
        const delta = (rgb[b]-rgb[a]) * .5 * (1-d/5)**2;
        rgb[a] += delta;
        rgb[b] -= delta;
      }
    }
    const rgba = rgbToRGBA(quantizePalette(rgb,n,38),n);
    const count = new Set(new Uint32Array(rgba.buffer)).size;
    if (count < 32 || count > 40) throw Error(name + ' palette ' + count);
    const out = resolve('assets/textures/pixel/v2_'+name+'.png');
    writeFileSync(out,encodePNG(n,n,rgba));
    if (!existsSync(out+'.import')) writeGodotLosslessImport(out);
    console.log(name, count);
  }
}

if (process.argv.includes('--architecture')) architecture();
else main();
