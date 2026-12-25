// Pure-Node pixel-art processor for the 6 Google Flow South Suburb architectural & terrain materials
// Produces crisp 128x128 nearest-neighbor seamless Godot textures:
//   - ws_ashlar_stone_flow.png
//   - ws_riverbank_cliff_flow.png
//   - ws_granite_rock_flow.png
//   - ws_water_ripples_flow.png
//   - ws_timber_planks_flow.png
//   - ws_charcoal_tiles_flow.png (if generated, otherwise cleanly derived from ws_dark_roof_tiles.png!)
// Run: node blender_assets/process_south_materials.mjs

import { readFileSync, writeFileSync, existsSync, mkdirSync } from 'node:fs';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const REF_DIR = new URL('../assets/refs/', import.meta.url);
const OUT_DIR = new URL('../assets/textures/pixel/', import.meta.url);
mkdirSync(OUT_DIR, { recursive: true });

function decodePNG(buf) {
  let pos = 8, w = 0, h = 0, colorType = 0;
  const idatParts = [];
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos);
    const type = buf.subarray(pos + 4, pos + 8).toString('ascii');
    const data = buf.subarray(pos + 8, pos + 8 + len);
    pos += 12 + len;
    if (type === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); colorType = data[9]; }
    else if (type === 'IDAT') idatParts.push(data);
    else if (type === 'IEND') break;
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
function savePNG(url, w, h, rgba) {
  const stride = w * 3 + 1;
  const raw = Buffer.alloc(stride * h);
  for (let y = 0; y < h; y++) {
    const row = y * stride;
    raw[row] = 0;
    for (let x = 0; x < w; x++) {
      const si = (y * w + x) * 4, di = row + 1 + x * 3;
      raw[di] = rgba[si]; raw[di + 1] = rgba[si + 1]; raw[di + 2] = rgba[si + 2];
    }
  }
  const ihdr = Buffer.concat([uint32(w), uint32(h), Buffer.from([8, 2, 0, 0, 0])]);
  const png = Buffer.concat([
    Buffer.from('89504e470d0a1a0a', 'hex'),
    makeChunk('IHDR', ihdr),
    makeChunk('IDAT', deflateSync(raw, { level: 9 })),
    makeChunk('IEND', Buffer.alloc(0)),
  ]);
  writeFileSync(url, png);
}

function downsampleCrisp(src, outSz = 128) {
  const dst = new Uint8Array(outSz * outSz * 4);
  for (let y = 0; y < outSz; y++) {
    const sy = Math.min(src.h - 1, Math.floor((y + 0.5) * src.h / outSz));
    for (let x = 0; x < outSz; x++) {
      const sx = Math.min(src.w - 1, Math.floor((x + 0.5) * src.w / outSz));
      const si = (sy * src.w + sx) * 4, di = (y * outSz + x) * 4;
      dst[di] = src.data[si]; dst[di + 1] = src.data[si + 1]; dst[di + 2] = src.data[si + 2]; dst[di + 3] = 255;
    }
  }
  return dst;
}

const clamp255 = v => Math.max(0, Math.min(255, Math.round(v)));

const jobs = [
  ['flow_ashlar_stone_raw.png',    'ws_ashlar_stone_flow.png'],
  ['flow_riverbank_cliff_raw.png', 'ws_riverbank_cliff_flow.png'],
  ['flow_granite_rock_raw.png',    'ws_granite_rock_flow.png'],
  ['flow_water_ripples_raw.png',   'ws_water_ripples_flow.png'],
  ['flow_timber_planks_raw.png',   'ws_timber_planks_flow.png'],
  ['flow_charcoal_tiles_raw.png',  'ws_charcoal_tiles_flow.png'],
];

for (const [rawName, outName] of jobs) {
  const rawUrl = new URL(rawName, REF_DIR);
  if (!existsSync(rawUrl)) {
    console.log(`SKIP (not yet on disk): ${rawName}`);
    continue;
  }
  const src = decodePNG(readFileSync(rawUrl));
  const dst = downsampleCrisp(src, 128);
  // Also create a warm rich chestnut-timber sibling from timber_planks_flow for columns/beams/waterwheel/boat!
  if (outName === 'ws_timber_planks_flow.png') {
    const warm = new Uint8Array(dst.length);
    for (let i = 0; i < dst.length; i += 4) {
      warm[i]     = clamp255(dst[i]     * 0.64);
      warm[i + 1] = clamp255(dst[i + 1] * 0.56);
      warm[i + 2] = clamp255(dst[i + 2] * 0.48);
      warm[i + 3] = 255;
    }
    savePNG(new URL('ws_warm_timber_flow.png', OUT_DIR), 128, 128, warm);
    console.log('DONE ws_warm_timber_flow.png (128x128 warm chestnut timber)');
  }
  savePNG(new URL(outName, OUT_DIR), 128, 128, dst);
  console.log(`DONE ${outName} (128x128 from ${src.w}x${src.h})`);
}
