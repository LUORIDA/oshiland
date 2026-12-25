// Node pixel-art processor for Qinglan South Suburb ground & flora assets.
// Ground tiles are procedurally drawn to the south_suburb_concept.png palette;
// the 3D grass and shrub sprite atlases are keyed from Google Flow (Nano Banana 3) raws.
// Produces razor-sharp nearest-neighbor Godot textures:
//   - assets/textures/pixel/ws_meadow_turf_flow.png    (256x256 RGB procedural seamless golden-olive pixel meadow)
//   - assets/textures/pixel/ws_country_earth_flow.png  (256x256 RGB procedural seamless warm ochre pixel dirt)
//   - assets/textures/pixel/ws_grass_blades_flow.png   (256x64 RGBA 4x1 sunlit grass & tiny wildflower tufts, zero magenta halo)
//   - assets/textures/pixel/ws_shrub_sprigs_flow.png   (128x128 RGBA 2x2 broadleaf & white-blossom shrub atlas, zero magenta halo)
// Run: node blender_assets/process_south_grass_flora.mjs

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const REF_DIR = new URL('../assets/refs/', import.meta.url);
const OUT_DIR = new URL('../assets/textures/pixel/', import.meta.url);
mkdirSync(OUT_DIR, { recursive: true });

function decodePNG(buf) {
  let pos = 8;
  let w = 0, h = 0, bitDepth = 0, colorType = 0;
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
  const bpp = colorType === 6 ? 4 : 3;
  const stride = w * bpp;
  const raw = inflateSync(Buffer.concat(idatParts));
  const out = new Uint8Array(w * h * 4);
  const prev = new Uint8Array(stride);
  const cur = new Uint8Array(stride);
  function paeth(a, b, c) {
    const p = a + b - c;
    const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
    return pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
  }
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
function savePNG(url, w, h, rgba, hasAlpha = true) {
  const bpp = hasAlpha ? 4 : 3;
  const stride = w * bpp + 1;
  const raw = Buffer.alloc(stride * h);
  for (let y = 0; y < h; y++) {
    const row = y * stride;
    raw[row] = 0;
    for (let x = 0; x < w; x++) {
      const si = (y * w + x) * 4;
      const di = row + 1 + x * bpp;
      raw[di] = rgba[si]; raw[di + 1] = rgba[si + 1]; raw[di + 2] = rgba[si + 2];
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
  writeFileSync(url, png);
}

function hash2(x, y) {
  let n = Math.imul(x, 374761393) ^ Math.imul(y, 668265263);
  n = Math.imul(n ^ (n >>> 13), 1274126177);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}
const clamp255 = v => Math.max(0, Math.min(255, Math.round(v)));

// Crisp nearest-cell sampling (center of each native 8x8 pixel block -> zero blurry averaging!)
function downsampleCrisp(src, sx0, sy0, sw, sh, outW, outH) {
  const dst = new Uint8Array(outW * outH * 4);
  for (let y = 0; y < outH; y++) {
    const sy = sy0 + Math.min(sh - 1, Math.floor((y + 0.5) * sh / outH));
    for (let x = 0; x < outW; x++) {
      const sx = sx0 + Math.min(sw - 1, Math.floor((x + 0.5) * sw / outW));
      const si = (sy * src.w + sx) * 4;
      const di = (y * outW + x) * 4;
      dst[di] = src.data[si];
      dst[di + 1] = src.data[si + 1];
      dst[di + 2] = src.data[si + 2];
      dst[di + 3] = 255;
    }
  }
  return dst;
}

// Pixel-crisp toroidal seam stitcher (dither-picks pixels across a narrow margin so edges wrap seamlessly with ZERO blur!)
function makeSeamlessCrisp(rgba, sz, margin = 12) {
  const out = new Uint8Array(rgba.length);
  const half = sz >> 1;
  // First offset by half so original border moves to center, then crisp-dither patch the seam cross using original interior!
  for (let y = 0; y < sz; y++) {
    for (let x = 0; x < sz; x++) {
      const ox = (x + half) % sz;
      const oy = (y + half) % sz;
      const distX = Math.abs(x - half);
      const distY = Math.abs(y - half);
      const wx = distX < margin ? 1.0 - distX / margin : 0.0;
      const wy = distY < margin ? 1.0 - distY / margin : 0.0;
      const w = Math.max(wx, wy);
      const useOrig = w > 0.0 && hash2(x * 3 + 17, y * 5 + 31) < w * 0.92;
      const sx = useOrig ? x : ox;
      const sy = useOrig ? y : oy;
      const si = (sy * sz + sx) * 4;
      const di = (y * sz + x) * 4;
      out[di] = rgba[si];
      out[di + 1] = rgba[si + 1];
      out[di + 2] = rgba[si + 2];
      out[di + 3] = 255;
    }
  }
  return out;
}

// ---- Shared deterministic procedural helpers (seamless 256x256 pixel ground tiles) ----
function makeRng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6D2B79F5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const wrapPx = (v, n) => ((v % n) + n) % n;
function bufSet(buf, w, h, x, y, col) {
  const xx = wrapPx(x, w), yy = wrapPx(y, h);
  const i = (yy * w + xx) * 3;
  buf[i] = col[0]; buf[i + 1] = col[1]; buf[i + 2] = col[2];
}
function bufMix(buf, w, h, x, y, col, t) {
  const xx = wrapPx(x, w), yy = wrapPx(y, h);
  const i = (yy * w + xx) * 3;
  buf[i] += (col[0] - buf[i]) * t;
  buf[i + 1] += (col[1] - buf[i + 1]) * t;
  buf[i + 2] += (col[2] - buf[i + 2]) * t;
}
function tileNoise(xn, yn, period, seed) {
  const fx = xn * period, fy = yn * period;
  const ix = Math.floor(fx), iy = Math.floor(fy);
  const tx = fx - ix, ty = fy - iy;
  const sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty);
  const H = (i, j) => hash2(wrapPx(i, period) + seed * 197, wrapPx(j, period) + seed * 311);
  const a = H(ix, iy), b = H(ix + 1, iy), c = H(ix, iy + 1), d = H(ix + 1, iy + 1);
  return a + (b - a) * sx + (c - a) * sy + (a - b - c + d) * sx * sy;
}
const mixCol = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
function nearestPal(pal, r, g, b) {
  let best = 0, bd = 1e18;
  for (let i = 0; i < pal.length; i++) {
    const dr = pal[i][0] - r, dg = pal[i][1] - g, db = pal[i][2] - b;
    const d = dr * dr * 1.12 + dg * dg + db * db * 0.75;
    if (d < bd) { bd = d; best = i; }
  }
  return pal[best];
}
function saveRGB(url, w, h, rgb) {
  const rgba = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    rgba[i * 4] = rgb[i * 3]; rgba[i * 4 + 1] = rgb[i * 3 + 1]; rgba[i * 4 + 2] = rgb[i * 3 + 2]; rgba[i * 4 + 3] = 255;
  }
  savePNG(url, w, h, rgba, false);
}
function quantizeToPalette(buf, w, h, pal) {
  const out = new Uint8Array(w * h * 3);
  for (let i = 0; i < w * h; i++) {
    const c = nearestPal(pal, buf[i * 3], buf[i * 3 + 1], buf[i * 3 + 2]);
    out[i * 3] = c[0]; out[i * 3 + 1] = c[1]; out[i * 3 + 2] = c[2];
  }
  return out;
}

// ---- 1. SEAMLESS GOLDEN-OLIVE PIXEL MEADOW (256x256 RGB) ----
// Palette sampled from south_suburb_concept.png grass (sunlit yellow-olive, cool moss shade, cream wildflowers).
// Tileable by construction: every stroke wraps, every noise octave is periodic.
{
  const W = 256, H = 256;
  const pal = [
    [34, 46, 20], [48, 62, 24], [64, 78, 28], [82, 92, 34],
    [103, 106, 42], [124, 122, 52], [146, 140, 68], [168, 158, 86],
    [50, 68, 34], [72, 86, 42], [142, 122, 68],
    [202, 196, 162], [224, 214, 176], [180, 158, 82],
  ];
  const buf = new Float32Array(W * H * 3);
  const rng = makeRng(2026121501);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const nx = x / W, ny = y / H;
    const m1 = tileNoise(nx, ny, 3, 11), m2 = tileNoise(nx, ny, 7, 12), m3 = tileNoise(nx, ny, 17, 13);
    let macro = 0.5 + (m1 - 0.5) * 0.62 + (m2 - 0.5) * 0.46 + (m3 - 0.5) * 0.20;
    macro = Math.max(0, Math.min(1, macro));
    let c = mixCol(pal[3], pal[5], macro);
    const moss = tileNoise(nx, ny, 5, 21);
    c = mixCol(c, pal[9], Math.max(0, Math.min(1, (moss - 0.58) * 1.5)));
    const dry = tileNoise(nx, ny, 9, 22);
    c = mixCol(c, pal[10], Math.max(0, Math.min(1, (dry - 0.64) * 1.2)));
    const fine = hash2(x, y);
    const jitter = (fine - 0.5) * 20;
    bufSet(buf, W, H, x, y, [c[0] + jitter, c[1] + jitter, c[2] + jitter * 0.72]);
  }
  // fine thatch strokes (1-3 px vertical flecks)
  for (let i = 0; i < 5200; i++) {
    const x = Math.floor(rng() * W), y = Math.floor(rng() * H);
    const r = rng();
    const len = 1 + Math.floor(rng() * 3);
    const col = r < 0.50 ? pal[1] : r < 0.78 ? pal[0] : r < 0.93 ? pal[5] : pal[6];
    for (let k = 0; k < len; k++) bufMix(buf, W, H, x + (k >> 1), y - k, col, 0.55);
  }
  // clumps of curved pixel blades
  const drawBlade = (x0, y0, height, lean, ramp) => {
    for (let t = 0; t < height; t++) {
      const k = height <= 1 ? 0 : t / (height - 1);
      const xx = x0 + Math.round(lean * Math.pow(k, 1.55));
      const yy = y0 - t;
      const ci = Math.min(ramp.length - 1, Math.floor(k * ramp.length));
      bufSet(buf, W, H, xx, yy, ramp[ci]);
      if (k < 0.34) bufSet(buf, W, H, xx + 1, yy, ramp[Math.max(0, ci - 1)]);
      else if (k > 0.7) bufMix(buf, W, H, xx - 1, yy, ramp[ramp.length - 1], 0.30);
    }
    bufSet(buf, W, H, x0 - 1, y0, pal[0]);
    bufSet(buf, W, H, x0 + 1, y0, pal[0]);
    bufSet(buf, W, H, x0, y0 + 1, pal[0]);
  };
  for (let c = 0; c < 260; c++) {
    const x = Math.floor(rng() * W), y = Math.floor(rng() * H);
    const dens = tileNoise(x / W, y / H, 4, 33);
    if (rng() > 0.30 + dens * 0.82) continue;
    const bright = rng();
    const ramp = bright < 0.20
      ? [pal[0], pal[1], pal[2], pal[3], pal[4]]
      : bright < 0.78
        ? [pal[1], pal[2], pal[3], pal[4], pal[5], pal[6]]
        : [pal[2], pal[3], pal[4], pal[5], pal[6], pal[7]];
    const blades = 3 + Math.floor(rng() * 5);
    for (let b = 0; b < blades; b++) {
      drawBlade(
        x + Math.round((rng() - 0.5) * 13),
        y + Math.round((rng() - 0.5) * 5),
        6 + Math.floor(rng() * 13),
        (rng() - 0.5) * 7,
        ramp
      );
    }
  }
  // tiny cream wildflower colonies
  for (let f = 0; f < 12; f++) {
    const x = Math.floor(rng() * W), y = Math.floor(rng() * H);
    if (tileNoise(x / W, y / H, 5, 44) < 0.60) continue;
    const px = 3 + Math.floor(rng() * 4);
    for (let k = 0; k < px; k++) {
      bufSet(buf, W, H, x + Math.round((rng() - 0.5) * 5), y + Math.round((rng() - 0.5) * 4), rng() < 0.70 ? pal[11] : pal[12]);
    }
    bufSet(buf, W, H, x, y + 3, pal[1]);
  }
  saveRGB(new URL('ws_meadow_turf_flow.png', OUT_DIR), W, H, quantizeToPalette(buf, W, H, pal));
  console.log('DONE ws_meadow_turf_flow.png (256x256 procedural golden-olive pixel meadow)');
}

// ---- 2. WARM OCHRE COUNTRY EARTH (256x256 RGB) ----
// Palette sampled from south_suburb_concept.png path dirt: dusty tan, deep clods, grey pebbles, moss specks.
{
  const W = 256, H = 256;
  const pal = [
    [70, 58, 42], [88, 74, 54], [108, 90, 65], [128, 108, 79],
    [147, 126, 93], [166, 145, 109], [184, 165, 130], [203, 188, 158],
    [124, 121, 110], [145, 141, 127], [166, 160, 142],
    [82, 89, 47], [98, 105, 55], [57, 48, 34],
  ];
  const buf = new Float32Array(W * H * 3);
  const rng = makeRng(2026121502);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const nx = x / W, ny = y / H;
    const m1 = tileNoise(nx, ny, 3, 71), m2 = tileNoise(nx, ny, 6, 72), m3 = tileNoise(nx, ny, 14, 73);
    let t = 0.5 + (m1 - 0.5) * 0.44 + (m2 - 0.5) * 0.32 + (m3 - 0.5) * 0.16;
    t = Math.max(0, Math.min(1, t));
    let c = mixCol(pal[2], pal[5], t);
    const darkPatch = tileNoise(nx, ny, 4, 74);
    c = mixCol(c, pal[1], Math.max(0, Math.min(1, (darkPatch - 0.58) * 1.10)));
    const palePatch = tileNoise(nx, ny, 8, 75);
    c = mixCol(c, pal[6], Math.max(0, Math.min(1, (palePatch - 0.62) * 1.0)));
    const fine = hash2(x, y);
    const jitter = (fine - 0.5) * 24;
    bufSet(buf, W, H, x, y, [c[0] + jitter, c[1] + jitter * 0.9, c[2] + jitter * 0.72]);
  }
  // fine stipple
  for (let i = 0; i < 6200; i++) {
    const x = Math.floor(rng() * W), y = Math.floor(rng() * H);
    const r = rng();
    const col = r < 0.46 ? pal[1] : r < 0.74 ? pal[0] : r < 0.92 ? pal[5] : pal[6];
    bufMix(buf, W, H, x, y, col, 0.6);
    if (rng() < 0.35) bufMix(buf, W, H, x + 1, y + (rng() < 0.5 ? 1 : -1), col, 0.38);
  }
  // short dry crack / root marks
  for (let i = 0; i < 70; i++) {
    let px = Math.floor(rng() * W), py = Math.floor(rng() * H);
    const len = 2 + Math.floor(rng() * 6);
    const col = rng() < 0.7 ? pal[1] : pal[0];
    for (let k = 0; k < len; k++) {
      bufSet(buf, W, H, px, py, col);
      if (rng() < 0.78) px += 1;
      py += Math.round((rng() - 0.5) * 1.4);
    }
  }
  // pebbles: grey/tan body, sunlit crown, dark lower-right edge
  for (let i = 0; i < 110; i++) {
    const x = Math.floor(rng() * W), y = Math.floor(rng() * H);
    const size = 1 + Math.floor(rng() * 3);
    const grey = rng() < 0.55;
    const body = grey
      ? (rng() < 0.5 ? pal[8] : (rng() < 0.6 ? pal[9] : pal[10]))
      : (rng() < 0.55 ? pal[5] : pal[6]);
    for (let dy = -size; dy <= size; dy++) for (let dx = -size; dx <= size; dx++) {
      if (dx * dx + dy * dy * 1.25 <= size * size) {
        const lit = dx + dy < 0;
        bufSet(buf, W, H, x + dx, y + dy, lit ? body : mixCol(body, pal[1], 0.38));
      }
    }
    bufMix(buf, W, H, x + size, y + size + 1, pal[0], 0.8);
    bufMix(buf, W, H, x, y + size + 1, pal[0], 0.7);
  }
  // sparse tiny green moss / grass sprigs in sheltered dirt
  for (let i = 0; i < 46; i++) {
    const x = Math.floor(rng() * W), y = Math.floor(rng() * H);
    if (tileNoise(x / W, y / H, 4, 89) < 0.48) continue;
    const n = 1 + Math.floor(rng() * 3);
    for (let k = 0; k < n; k++) {
      const bx = x + Math.round((rng() - 0.5) * 5), by = y + Math.round((rng() - 0.5) * 3);
      const h = 2 + Math.floor(rng() * 3);
      for (let t = 0; t < h; t++) bufSet(buf, W, H, bx + (t > 1 ? 1 : 0), by - t, t === h - 1 ? pal[11] : pal[12]);
      bufSet(buf, W, H, bx, by + 1, pal[1]);
    }
  }
  saveRGB(new URL('ws_country_earth_flow.png', OUT_DIR), W, H, quantizeToPalette(buf, W, H, pal));
  console.log('DONE ws_country_earth_flow.png (256x256 procedural warm ochre country earth)');
}

// ---- Clean Magenta Chroma-Key + Flood-Fill + Despill Sprite Extractor (ZERO pink halo!) ----
function extractKeyedCell(src, x0, x1, y0, y1, outW, outH, anchorMode = 'bottom', pad = 2) {
  const cw = x1 - x0, ch = y1 - y0;
  const isMag = new Uint8Array(cw * ch);
  for (let y = 0; y < ch; y++) {
    for (let x = 0; x < cw; x++) {
      const i = ((y0 + y) * src.w + (x0 + x)) * 4;
      const r = src.data[i], g = src.data[i + 1], b = src.data[i + 2];
      const magScore = Math.min(r, b) - g;
      if (magScore > 42 && r > 100 && b > 100 && Math.abs(r - b) < 95) {
        isMag[y * cw + x] = 1;
      }
    }
  }
  // Also punch all interior magenta holes (between grass blades & outer shrub leaves!)
  const bg = new Uint8Array(isMag);
  // Erode 1px semi-magenta AA fringe touching bg (white flowers have high G too so magScore <= 15 -> 100% protected!)
  const bg2 = new Uint8Array(bg);
  for (let y = 1; y < ch - 1; y++) {
    for (let x = 1; x < cw - 1; x++) {
      const idx = y * cw + x;
      if (bg[idx]) continue;
      if (bg[idx - 1] || bg[idx + 1] || bg[idx - cw] || bg[idx + cw]) {
        const i = ((y0 + y) * src.w + (x0 + x)) * 4;
        const r = src.data[i], g = src.data[i + 1], b = src.data[i + 2];
        if (Math.min(r, b) - g > 18 && b > 82 && g < 165) {
          bg2[idx] = 1;
        }
      }
    }
  }

  let minX = cw, maxX = -1, minY = ch, maxY = -1;
  for (let y = 0; y < ch; y++) {
    for (let x = 0; x < cw; x++) {
      if (!bg2[y * cw + x]) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < minX) throw new Error('Empty sprite cell!');
  const fw = maxX - minX + 1;
  const fh = maxY - minY + 1;

  const availW = outW - pad * 2;
  const availH = outH - pad * 2;
  const scale = Math.min(availW / fw, availH / fh);
  const dstW = Math.max(1, Math.round(fw * scale));
  const dstH = Math.max(1, Math.round(fh * scale));
  const offX = Math.floor((outW - dstW) / 2);
  const offY = anchorMode === 'bottom' ? (outH - 1 - dstH) : Math.floor((outH - dstH) / 2);

  const out = new Uint8Array(outW * outH * 4);
  for (let dy = 0; dy < dstH; dy++) {
    const sy = minY + Math.min(fh - 1, Math.floor((dy + 0.5) * fh / dstH));
    for (let dx = 0; dx < dstW; dx++) {
      const sx = minX + Math.min(fw - 1, Math.floor((dx + 0.5) * fw / dstW));
      if (bg2[sy * cw + sx]) continue;
      const si = ((y0 + sy) * src.w + (x0 + sx)) * 4;
      let r = src.data[si], g = src.data[si + 1], b = src.data[si + 2];
      // Despill any faint purple/magenta-red AA fringe on foliage edges without touching crisp white/cream blossoms!
      const isWhiteFlower = (r > 185 && g > 180 && b > 145);
      if (!isWhiteFlower && (Math.min(r, b) - g > 6 || (r > g + 16 && b > 52))) {
        b = Math.min(b, Math.round(g * 0.54));
        r = Math.min(r, Math.round(g * 1.06));
      }
      const di = ((offY + dy) * outW + (offX + dx)) * 4;
      out[di] = r; out[di + 1] = g; out[di + 2] = b; out[di + 3] = 255;
    }
  }
  return { rgba: out, fw, fh, dstW, dstH };
}

// ---- 3. SUNLIT GOLDEN-OLIVE WILD GRASS & WILDFLOWER 4x1 SHEET (256x64 RGBA) ----
{
  const src = decodePNG(readFileSync(new URL('flow_grass_blades_raw.png', REF_DIR)));
  const hw = src.w >> 1, hh = src.h >> 1;
  const cells = [
    [0, 0,  0, hw,  0, hh], // idx 0: Compact meadow sunlit grass tuft
    [1, 0, hw, src.w, 0, hh], // idx 1: Medium lush riverbank swaying grass tuft
    [2, 0,  0, hw, hh, src.h], // idx 2: Sunlit meadow grass with tiny cream-white wildflowers
    [3, 0, hw, src.w, hh, src.h], // idx 3: Richer mossy shaded grass & woodland herb tuft
  ];
  const strip = new Uint8Array(256 * 64 * 4);
  for (const [idx, _r, x0, x1, y0, y1] of cells) {
    const c = extractKeyedCell(src, x0, x1, y0, y1, 64, 64, 'bottom', 3);
    for (let y = 0; y < 64; y++) {
      for (let x = 0; x < 64; x++) {
        const si = (y * 64 + x) * 4;
        const di = (y * 256 + idx * 64 + x) * 4;
        strip[di] = c.rgba[si]; strip[di + 1] = c.rgba[si + 1]; strip[di + 2] = c.rgba[si + 2]; strip[di + 3] = c.rgba[si + 3];
      }
    }
    console.log(`GRASS_CELL[${idx}] bbox=${c.fw}x${c.fh} -> dst=${c.dstW}x${c.dstH}`);
  }
  savePNG(new URL('ws_grass_blades_flow.png', OUT_DIR), 256, 64, strip, true);
  console.log('DONE ws_grass_blades_flow.png (256x64 4x1 RGBA)');
}

// ---- 4. VOLUMETRIC 3D SHRUB & WHITE-BLOSSOM 2x2 ATLAS (128x128 RGBA) ----
{
  const src = decodePNG(readFileSync(new URL('flow_shrub_sprigs_raw.png', REF_DIR)));
  const hw = src.w >> 1, hh = src.h >> 1;
  const quads = [
    [0, 0,  0, hw,  0, hh], // (0,0) Top-Left:     Plump green broadleaf shrub cluster
    [1, 0, hw, src.w, 0, hh], // (1,0) Top-Right:    White-blossom flowering shrub cluster
    [0, 1,  0, hw, hh, src.h], // (0,1) Bottom-Left:  Sunlit golden-olive crown cluster
    [1, 1, hw, src.w, hh, src.h], // (1,1) Bottom-Right: Deep shaded woodland shrub cluster
  ];
  const atlas = new Uint8Array(128 * 128 * 4);
  for (const [col, row, x0, x1, y0, y1] of quads) {
    const c = extractKeyedCell(src, x0, x1, y0, y1, 64, 64, 'center', 2);
    for (let y = 0; y < 64; y++) {
      for (let x = 0; x < 64; x++) {
        const si = (y * 64 + x) * 4;
        const di = ((row * 64 + y) * 128 + (col * 64 + x)) * 4;
        atlas[di] = c.rgba[si]; atlas[di + 1] = c.rgba[si + 1]; atlas[di + 2] = c.rgba[si + 2]; atlas[di + 3] = c.rgba[si + 3];
      }
    }
    console.log(`SHRUB_CELL(${col},${row}) bbox=${c.fw}x${c.fh} -> dst=${c.dstW}x${c.dstH}`);
  }
  savePNG(new URL('ws_shrub_sprigs_flow.png', OUT_DIR), 128, 128, atlas, true);
  console.log('DONE ws_shrub_sprigs_flow.png (128x128 2x2 RGBA)');
}
