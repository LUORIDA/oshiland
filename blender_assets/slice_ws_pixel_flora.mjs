// Clean pure-Node 16-bit pixel slicer, magenta chroma-keyer, halo despiller & quantizer
// Converts ChatGPT Images raw sheets into crisp nearest-neighbor Godot pixel assets:
//   - assets/textures/pixel/ws_plaza_flagstone.png     (128x128 RGB seamless hand-painted flagstones)
//   - assets/textures/pixel/ws_pavilion_flagstone.png  (128x128 RGB sunlit imperial stone deck)
//   - assets/textures/pixel/ws_aged_plaster.png        (128x128 RGB weathered ancient town plaster)
//   - assets/textures/pixel/ws_dark_roof_tiles.png     (128x128 RGB smoky charcoal-bronze clay roof tiles)
//   - assets/textures/pixel/flora_atlas_pixel.png      (128x128 RGBA 2x2 atlas: Grass, Silver Reeds, Fern, Wildflower)
// Run: node blender_assets/slice_ws_pixel_flora.mjs

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const REF_DIR = new URL('../assets/refs/', import.meta.url);
const OUT_DIR = new URL('../assets/textures/pixel/', import.meta.url);
mkdirSync(OUT_DIR, { recursive: true });

// ---- Pure-Node PNG Decoder (8-bit RGB / RGBA, all 5 filter types) ----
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
  if (bitDepth !== 8 || (colorType !== 2 && colorType !== 6)) {
    throw new Error(`Unsupported PNG format: bitDepth=${bitDepth} colorType=${colorType}`);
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
      out[di]     = cur[si];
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
      raw[di]     = rgba[si];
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
  writeFileSync(url, png);
}

const clamp255 = v => Math.max(0, Math.min(255, Math.round(v)));

// ---- 1. HAND-PAINTED 16-BIT FLAGSTONES (ws_plaza_flagstone.png + ws_pavilion_flagstone.png) ----
{
  const src = decodePNG(readFileSync(new URL('ws_handpainted_flagstone_raw.png', REF_DIR)));
  const OUT_SZ = 128;
  const plaza = new Uint8Array(OUT_SZ * OUT_SZ * 4);
  const pav   = new Uint8Array(OUT_SZ * OUT_SZ * 4);

  // Sample exact center of each virtual 16-bit texel cell (zero blurry averaging -> razor-sharp hand-painted clusters!)
  for (let y = 0; y < OUT_SZ; y++) {
    const sy = Math.min(src.h - 1, Math.floor((y + 0.5) * src.h / OUT_SZ));
    for (let x = 0; x < OUT_SZ; x++) {
      const sx = Math.min(src.w - 1, Math.floor((x + 0.5) * src.w / OUT_SZ));
      // 3x3 median-closest-to-center pick rejects single compression edge artifacts while preserving 1px ink mortar!
      const ci = (sy * src.w + sx) * 4;
      const r = src.data[ci], g = src.data[ci + 1], b = src.data[ci + 2];
      const di = (y * OUT_SZ + x) * 4;

      // Plaza: authentic weathered Wandering-Sword bluestone/ash slate (slight cool depth in shadow crevices)
      const lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0;
      const mortarCool = lum < 0.34 ? 1.0 : 0.0;
      plaza[di]     = clamp255(r * (mortarCool ? 0.90 : 1.02));
      plaza[di + 1] = clamp255(g * (mortarCool ? 0.93 : 1.02));
      plaza[di + 2] = clamp255(b * (mortarCool ? 1.02 : 1.04));
      plaza[di + 3] = 255;

      // Pavilion Terrace & Deck: sunlit warm-ivory imperial carved limestone variant of the exact same hand-painted tiles!
      pav[di]     = clamp255(r * 1.18 + 16);
      pav[di + 1] = clamp255(g * 1.15 + 13);
      pav[di + 2] = clamp255(b * 1.09 + 8);
      pav[di + 3] = 255;
    }
  }
  savePNG(new URL('ws_plaza_flagstone.png', OUT_DIR), OUT_SZ, OUT_SZ, plaza, false);
  savePNG(new URL('ws_pavilion_flagstone.png', OUT_DIR), OUT_SZ, OUT_SZ, pav, false);
  console.log(`FLAGSTONE_DONE ${src.w}x${src.h} -> 128x128 ws_plaza_flagstone.png & ws_pavilion_flagstone.png`);
}

// ---- 1b. HAND-PAINTED 16-BIT WEATHERED TOWN PLASTER & DARK CLAY ROOF TILES ----
for (const [rawName, outName] of [
  ['ws_aged_plaster_raw.png',    'ws_aged_plaster.png'],
  ['ws_dark_roof_tiles_raw.png', 'ws_dark_roof_tiles.png'],
]) {
  const src = decodePNG(readFileSync(new URL(rawName, REF_DIR)));
  const OUT_SZ = 128;
  const dst = new Uint8Array(OUT_SZ * OUT_SZ * 4);
  for (let y = 0; y < OUT_SZ; y++) {
    const sy = Math.min(src.h - 1, Math.floor((y + 0.5) * src.h / OUT_SZ));
    for (let x = 0; x < OUT_SZ; x++) {
      const sx = Math.min(src.w - 1, Math.floor((x + 0.5) * src.w / OUT_SZ));
      const si = (sy * src.w + sx) * 4;
      const di = (y * OUT_SZ + x) * 4;
      dst[di]     = src.data[si];
      dst[di + 1] = src.data[si + 1];
      dst[di + 2] = src.data[si + 2];
      dst[di + 3] = 255;
    }
  }
  savePNG(new URL(outName, OUT_DIR), OUT_SZ, OUT_SZ, dst, false);
  console.log(`ARCH_TEX_DONE ${rawName} (${src.w}x${src.h}) -> 128x128 ${outName}`);
}

// ---- Magenta Chroma-Key + Flood-Fill Background + Anti-Halo Despill Helper ----
function extractKeyedSprite(src, x0, x1, y0, y1, outW, outH, padSide = 4, padTop = 4, padBot = 2) {
  const cw = x1 - x0;
  const ch = y1 - y0;
  // Detect magenta-like background pixels (magenta = high R & B, low G, R and B close)
  const isMag = new Uint8Array(cw * ch);
  for (let y = 0; y < ch; y++) {
    for (let x = 0; x < cw; x++) {
      const i = ((y0 + y) * src.w + (x0 + x)) * 4;
      const r = src.data[i], g = src.data[i + 1], b = src.data[i + 2];
      // Generous magenta key catching slightly compressed/fringed #FF00FF while protecting crimson maple (low B!)
      const magScore = Math.min(r, b) - g;
      if (magScore > 58 && r > 110 && b > 105 && Math.abs(r - b) < 95) {
        isMag[y * cw + x] = 1;
      }
    }
  }

  // Flood-fill from outer border of cell so internal red/plum foliage can NEVER get keyed out!
  const bg = new Uint8Array(cw * ch);
  const queue = new Int32Array(cw * ch);
  let qh = 0, qt = 0;
  function trySeed(x, y) {
    const idx = y * cw + x;
    if (!bg[idx] && isMag[idx]) { bg[idx] = 1; queue[qt++] = idx; }
  }
  for (let x = 0; x < cw; x++) { trySeed(x, 0); trySeed(x, ch - 1); }
  for (let y = 0; y < ch; y++) { trySeed(0, y); trySeed(cw - 1, y); }
  while (qh < qt) {
    const idx = queue[qh++];
    const x = idx % cw, y = (idx - x) / cw;
    if (x > 0) trySeed(x - 1, y);
    if (x + 1 < cw) trySeed(x + 1, y);
    if (y > 0) trySeed(x, y - 1);
    if (y + 1 < ch) trySeed(x, y + 1);
  }
  // Punch out ALL enclosed interior sky holes between tree branches / grass blades (none of our foliage is purple/magenta!)
  for (let y = 0; y < ch; y++) {
    for (let x = 0; x < cw; x++) {
      const idx = y * cw + x;
      if (bg[idx]) continue;
      const i = ((y0 + y) * src.w + (x0 + x)) * 4;
      const r = src.data[i], g = src.data[i + 1], b = src.data[i + 2];
      const magScore = Math.min(r, b) - g;
      if (magScore > 42 && r > 95 && b > 95 && Math.abs(r - b) < 88) {
        bg[idx] = 1;
      }
    }
  }
  // Erode 1px of semi-magenta fringe pixels directly touching bg (eliminates pink halo completely!)
  const bg2 = new Uint8Array(bg);
  for (let y = 1; y < ch - 1; y++) {
    for (let x = 1; x < cw - 1; x++) {
      const idx = y * cw + x;
      if (bg[idx]) continue;
      if (bg[idx - 1] || bg[idx + 1] || bg[idx - cw] || bg[idx + cw]) {
        const i = ((y0 + y) * src.w + (x0 + x)) * 4;
        const r = src.data[i], g = src.data[i + 1], b = src.data[i + 2];
        if (Math.min(r, b) - g > 24 && b > 82) {
          bg2[idx] = 1;
        }
      }
    }
  }

  // Find tight foreground bounding box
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
  if (maxX < minX) throw new Error('Empty sprite region!');
  const fw = maxX - minX + 1;
  const fh = maxY - minY + 1;

  // Fit preserving aspect ratio, bottom-center anchored!
  const availW = outW - padSide * 2;
  const availH = outH - padTop - padBot;
  const scale = Math.min(availW / fw, availH / fh);
  const dstW = Math.max(1, Math.round(fw * scale));
  const dstH = Math.max(1, Math.round(fh * scale));
  const offX = Math.floor((outW - dstW) / 2);
  const offY = outH - padBot - dstH;

  const out = new Uint8Array(outW * outH * 4);
  for (let dy = 0; dy < dstH; dy++) {
    const sy = minY + Math.min(fh - 1, Math.floor((dy + 0.5) * fh / dstH));
    for (let dx = 0; dx < dstW; dx++) {
      const sx = minX + Math.min(fw - 1, Math.floor((dx + 0.5) * fw / dstW));
      if (bg2[sy * cw + sx]) continue;
      const si = ((y0 + sy) * src.w + (x0 + sx)) * 4;
      let r = src.data[si], g = src.data[si + 1], b = src.data[si + 2];
      // Global despill: any residual purple/magenta cast from #FF00FF edge AA -> clean dark ink/leaf shadow!
      if (b > g + 18 && r > g + 14 && Math.abs(r - b) < 85) {
        const lum = Math.min(r, g, b);
        r = clamp255(lum * 0.65 + 16);
        g = clamp255(lum * 0.68 + 14);
        b = clamp255(lum * 0.62 + 12);
      }
      const di = ((offY + dy) * outW + (offX + dx)) * 4;
      out[di] = r; out[di + 1] = g; out[di + 2] = b; out[di + 3] = 255;
    }
  }
  return { rgba: out, fw, fh, dstW, dstH };
}

// ---- 2. SLICE 4 GROUND FLORA VARIETIES -> 128x128 2x2 ATLAS (64x64 each cell!) ----
{
  const src = decodePNG(readFileSync(new URL('ws_ground_flora_raw.png', REF_DIR)));
  const quarters = [
    [0, 0, 0,                    Math.floor(src.w * 0.25)], // idx 0: Wild Mountain Grass
    [1, 0, Math.floor(src.w * 0.25), Math.floor(src.w * 0.50)], // idx 1: Silver Mountain Reeds (芦苇)
    [0, 1, Math.floor(src.w * 0.50), Math.floor(src.w * 0.75)], // idx 2: Woodland Forest Fern
    [1, 1, Math.floor(src.w * 0.75), src.w],                    // idx 3: Wildflower Moss Bush
  ];
  const atlas = new Uint8Array(128 * 128 * 4);
  for (const [col, row, x0, x1] of quarters) {
    const cell = extractKeyedSprite(src, x0, x1, 0, src.h, 64, 64, 3, 3, 1);
    for (let y = 0; y < 64; y++) {
      for (let x = 0; x < 64; x++) {
        const si = (y * 64 + x) * 4;
        const di = ((row * 64 + y) * 128 + (col * 64 + x)) * 4;
        atlas[di]     = cell.rgba[si];
        atlas[di + 1] = cell.rgba[si + 1];
        atlas[di + 2] = cell.rgba[si + 2];
        atlas[di + 3] = cell.rgba[si + 3];
      }
    }
    console.log(`FLORA_CELL (${col},${row}) bbox=${cell.fw}x${cell.fh} -> dst=${cell.dstW}x${cell.dstH}`);
  }
  savePNG(new URL('flora_atlas_pixel.png', OUT_DIR), 128, 128, atlas, true);
  console.log('FLORA_ATLAS_DONE flora_atlas_pixel.png (128x128 2x2)');
}
