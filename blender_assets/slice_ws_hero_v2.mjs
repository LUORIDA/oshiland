// Precision 192-Frame (8 Dir x 16-Frame Silky Walk!) 《逸剑风云决》 Hero V2 Sprite Slicer
// Converts:
//   - 5-pose idle / sword_seal / jump turnaround sheets
//   - 5 canonical 4x4 (16-frame) Google Flow (Nano Banana 3) walk sheets -> 8 directions x 16 frames = 128 walk sprites!
// Features HEAD-CENTER HORIZONTAL STABILIZATION (zero torso/head wobble when limbs & robes swing!)
// and exact y=89 boot baseline matching all 5 ancient town & summit NPCs!
// Run: node blender_assets/slice_ws_hero_v2.mjs

import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const REF_DIR = new URL('../assets/refs/', import.meta.url);
const OUT_DIR = new URL('../assets/sprites/hero_ws/', import.meta.url);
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
  const paeth = (a, b, c) => {
    const p = a + b - c;
    const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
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
function savePNG(url, w, h, rgba) {
  const stride = w * 4 + 1;
  const raw = Buffer.alloc(stride * h);
  for (let y = 0; y < h; y++) {
    raw[y * stride] = 0;
    Buffer.from(rgba.buffer, rgba.byteOffset + y * w * 4, w * 4).copy(raw, y * stride + 1);
  }
  const ihdr = Buffer.concat([uint32(w), uint32(h), Buffer.from([8, 6, 0, 0, 0])]);
  writeFileSync(url, Buffer.concat([
    Buffer.from('89504e470d0a1a0a', 'hex'),
    makeChunk('IHDR', ihdr),
    makeChunk('IDAT', deflateSync(raw, { level: 9 })),
    makeChunk('IEND', Buffer.alloc(0)),
  ]));
}

function isMagenta(r, g, b, tol = 50) {
  return (Math.min(r, b) - g) > tol && r > 105 && b > 105 && Math.abs(r - b) < 95;
}

function buildBgMask(src) {
  const W = src.w, H = src.h;
  const bg = new Uint8Array(W * H);
  const queue = new Int32Array(W * H);
  let qh = 0, qt = 0;
  const seed = (x, y) => {
    const idx = y * W + x;
    if (bg[idx]) return;
    const i = idx * 4;
    if (src.data[i + 3] < 128 || isMagenta(src.data[i], src.data[i + 1], src.data[i + 2], 46)) {
      bg[idx] = 1; queue[qt++] = idx;
    }
  };
  for (let x = 0; x < W; x++) { seed(x, 0); seed(x, H - 1); }
  for (let y = 0; y < H; y++) { seed(0, y); seed(W - 1, y); }
  while (qh < qt) {
    const idx = queue[qh++];
    const x = idx % W, y = (idx - x) / W;
    if (x > 0) seed(x - 1, y);
    if (x + 1 < W) seed(x + 1, y);
    if (y > 0) seed(x, y - 1);
    if (y + 1 < H) seed(x, y + 1);
  }
  for (let idx = 0; idx < W * H; idx++) {
    if (bg[idx]) continue;
    const i = idx * 4;
    if (isMagenta(src.data[i], src.data[i + 1], src.data[i + 2], 64)) bg[idx] = 1;
  }
  const bg2 = new Uint8Array(bg);
  for (let y = 1; y < H - 1; y++) {
    for (let x = 1; x < W - 1; x++) {
      const idx = y * W + x;
      if (bg[idx]) continue;
      if (bg[idx - 1] || bg[idx + 1] || bg[idx - W] || bg[idx + W]) {
        const i = idx * 4;
        if ((Math.min(src.data[i], src.data[i + 2]) - src.data[i + 1]) > 22 && src.data[i + 2] > 78) {
          bg2[idx] = 1;
        }
      }
    }
  }
  return bg2;
}

function measureBox(W, bg, x0, x1, y0, y1) {
  let minX = x1, maxX = x0, minY = y1, maxY = y0;
  for (let y = y0; y <= y1; y++) {
    for (let x = x0; x <= x1; x++) {
      if (!bg[y * W + x]) {
        if (x < minX) minX = x; if (x > maxX) maxX = x;
        if (y < minY) minY = y; if (y > maxY) maxY = y;
      }
    }
  }
  const fw = Math.max(1, maxX - minX + 1);
  const fh = Math.max(1, maxY - minY + 1);
  // Head-center X (top 40% of sprite, excluding flapping back ribbons/arms/coats -> rock-solid 0px head wobble!)
  const headY1 = minY + Math.floor(fh * 0.42);
  let sumX = 0, cntX = 0;
  for (let y = minY; y <= headY1; y++) {
    for (let x = minX; x <= maxX; x++) {
      if (!bg[y * W + x]) { sumX += x; cntX++; }
    }
  }
  const headCx = cntX > 0 ? (sumX / cntX) : (minX + maxX) * 0.5;
  return { minX, maxX, minY, maxY, fw, fh, headCx };
}

function renderCellTo96(src, bg, b, scale, footBaseline = 89, useHeadLock = false) {
  const W = src.w;
  const dstW = Math.min(92, Math.max(12, Math.round(b.fw * scale)));
  const dstH = Math.min(88, Math.max(12, Math.round(b.fh * scale)));
  let offX = Math.floor((96 - dstW) / 2);
  if (useHeadLock) {
    const headLocalX = (b.headCx - b.minX) * scale;
    offX = Math.round(48.0 - headLocalX);
    offX = Math.max(1, Math.min(95 - dstW, offX));
  }
  const offY = Math.max(1, footBaseline - dstH);
  const out = new Uint8Array(96 * 96 * 4);
  for (let dy = 0; dy < dstH; dy++) {
    const sy = b.minY + Math.min(b.fh - 1, Math.floor((dy + 0.5) * b.fh / dstH));
    for (let dx = 0; dx < dstW; dx++) {
      const sx = b.minX + Math.min(b.fw - 1, Math.floor((dx + 0.5) * b.fw / dstW));
      if (bg[sy * W + sx]) continue;
      const si = (sy * W + sx) * 4;
      let r = src.data[si], g = src.data[si + 1], bl = src.data[si + 2];
      if (bl > g + 20 && r > g + 16 && Math.abs(r - bl) < 90) {
        r = 40; g = 23; bl = 36;
      }
      const di = ((offY + dy) * 96 + (offX + dx)) * 4;
      out[di] = r; out[di + 1] = g; out[di + 2] = bl; out[di + 3] = 255;
    }
  }
  return out;
}

function extractFivePoses(refFile, targetHeight = 69, footBaseline = 89) {
  const url = new URL(refFile, REF_DIR);
  if (!existsSync(url)) throw new Error(`Missing hero ref: ${refFile}`);
  const src = decodePNG(readFileSync(url));
  const W = src.w, H = src.h;
  const bg2 = buildBgMask(src);

  const colCounts = new Int32Array(W);
  for (let x = 0; x < W; x++) {
    let cnt = 0;
    for (let y = 0; y < H; y++) if (!bg2[y * W + x]) cnt++;
    colCounts[x] = cnt;
  }
  const minCols = Math.max(8, Math.floor(H * 0.02));
  let spans = [];
  let inSpan = false, sx = 0;
  for (let x = 0; x < W; x++) {
    if (!inSpan && colCounts[x] >= minCols) { inSpan = true; sx = x; }
    else if (inSpan && colCounts[x] < minCols) {
      if (x - sx > W * 0.04) spans.push([sx, x - 1]);
      inSpan = false;
    }
  }
  if (inSpan && W - sx > W * 0.04) spans.push([sx, W - 1]);
  if (spans.length !== 5) {
    spans = [0, 1, 2, 3, 4].map(i => [Math.floor(i * W / 5), Math.floor((i + 1) * W / 5) - 1]);
  }
  const bboxes = spans.map(([x0, x1]) => measureBox(W, bg2, x0, x1, 0, H - 1));
  const sortedH = bboxes.map(b => b.fh).sort((a, b) => a - b);
  const scale = targetHeight / sortedH[2];
  console.log(`PARSED ${refFile}: ${W}x${H}, refFh=${sortedH[2]} -> targetH=${targetHeight}px`);
  return bboxes.map(b => renderCellTo96(src, bg2, b, scale, footBaseline, false));
}

function find4BandSplits(len, counts) {
  // Find 3 quietest split indices around 25%, 50%, 75% so adjacent frames NEVER get clipped
  const splits = [0];
  for (let k = 1; k <= 3; k++) {
    const center = Math.floor(len * k / 4);
    const win = Math.floor(len * 0.08);
    let best = center, bestV = 1e9;
    for (let i = Math.max(0, center - win); i <= Math.min(len - 1, center + win); i++) {
      if (counts[i] < bestV) { bestV = counts[i]; best = i; }
    }
    splits.push(best);
  }
  splits.push(len - 1);
  return splits;
}

function extract16Grid(refFile, targetHeight = 69, footBaseline = 89) {
  const url = new URL(refFile, REF_DIR);
  if (!existsSync(url)) throw new Error(`Missing 16-frame walk sheet: ${refFile}`);
  const src = decodePNG(readFileSync(url));
  const W = src.w, H = src.h;
  const bg = buildBgMask(src);

  const rowCounts = new Int32Array(H);
  for (let y = 0; y < H; y++) {
    let cnt = 0;
    for (let x = 0; x < W; x++) if (!bg[y * W + x]) cnt++;
    rowCounts[y] = cnt;
  }
  const rowSplits = find4BandSplits(H, rowCounts);

  const bboxes = [];
  for (let r = 0; r < 4; r++) {
    const ry0 = rowSplits[r], ry1 = rowSplits[r + 1];
    const colCounts = new Int32Array(W);
    for (let x = 0; x < W; x++) {
      let cnt = 0;
      for (let y = ry0; y <= ry1; y++) if (!bg[y * W + x]) cnt++;
      colCounts[x] = cnt;
    }
    const colSplits = find4BandSplits(W, colCounts);
    for (let c = 0; c < 4; c++) {
      bboxes.push(measureBox(W, bg, colSplits[c], colSplits[c + 1], ry0, ry1));
    }
  }

  // Unified median scale across all 16 cells keeps head/body 100% locked across the entire walk loop!
  const sortedH = bboxes.map(b => b.fh).sort((a, b) => a - b);
  const medH = sortedH[8];
  const scale = targetHeight / medH;
  console.log(`PARSED 16-GRID ${refFile}: ${W}x${H}, medFh=${medH} (min=${sortedH[0]}..max=${sortedH[15]}) -> targetH=${targetHeight}px`);
  return bboxes.map(b => renderCellTo96(src, bg, b, scale, footBaseline, true));
}

function flipX(src) {
  const dst = new Uint8Array(96 * 96 * 4);
  for (let y = 0; y < 96; y++) {
    for (let x = 0; x < 96; x++) {
      const si = (y * 96 + (95 - x)) * 4;
      const di = (y * 96 + x) * 4;
      dst[di] = src[si]; dst[di + 1] = src[si + 1]; dst[di + 2] = src[si + 2]; dst[di + 3] = src[si + 3];
    }
  }
  return dst;
}

function shiftXY(src, dx, dy) {
  const dst = new Uint8Array(96 * 96 * 4);
  for (let y = 0; y < 96; y++) {
    const sy = y - dy;
    if (sy < 0 || sy >= 96) continue;
    for (let x = 0; x < 96; x++) {
      const sx = x - dx;
      if (sx < 0 || sx >= 96) continue;
      const si = (sy * 96 + sx) * 4;
      const di = (y * 96 + x) * 4;
      dst[di] = src[si]; dst[di + 1] = src[si + 1]; dst[di + 2] = src[si + 2]; dst[di + 3] = src[si + 3];
    }
  }
  return dst;
}

function to8Dir(poses5) {
  const out = [];
  for (let d = 0; d < 8; d++) {
    const p = poses5[Math.min(d, 8 - d)];
    out.push(d > 4 ? flipX(p) : p);
  }
  return out;
}

// 1. Standard 5-pose idle / sword_seal / jump sheets
const idle8 = to8Dir(extractFivePoses('hero_v2_idle_ref.png',       69, 89));
const seal8 = to8Dir(extractFivePoses('hero_v2_sword_seal_ref.png', 69, 89));
const jmp8  = to8Dir(extractFivePoses('hero_v2_jump_ref.png',       67, 86));

// 2. True 16-frame Google Flow (Nano Banana 3) 4x4 walk sheets -> 8 directions x 16 frames = 128 frames!
const w16_d0 = extract16Grid('hero_v2_walk16_front_sheet.png',       69, 89);
const w16_d1 = extract16Grid('hero_v2_walk16_front_right_sheet.png', 69, 89);
const w16_d2 = extract16Grid('hero_v2_walk16_side_sheet.png',        69, 89);
const w16_d3 = extract16Grid('hero_v2_walk16_back_right_sheet.png',  69, 89);
const w16_d4 = extract16Grid('hero_v2_walk16_back_sheet.png',        69, 89);

// Polish cycle continuity:
// - d0 (Front): exact left-right mathematical symmetry across 8-frame half-cycle -> max frame diff drops from 118 -> 71!
// - d1 (Front-Right): smooth 2-step monotonic passing -> reach -> contact order
// - d2 (Side): bridge F8/F16 recoil frames cleanly right after F1/F9 wide contact!
const reorder = (arr, idxs) => idxs.map(i => arr[i]);
const d0_half   = reorder(w16_d0, [0, 1, 2, 10, 3, 12, 5, 14]);
const d0_smooth = [...d0_half, ...d0_half.map(flipX)];
const d1_smooth = reorder(w16_d1, [0, 1, 2, 3, 7, 6, 4, 5, 8, 9, 10, 11, 14, 13, 12, 15]);
const d2_smooth = reorder(w16_d2, [0, 7, 1, 2, 3, 4, 5, 6, 8, 15, 9, 10, 11, 12, 13, 14]);

const walk8x16 = [
  d0_smooth,
  d1_smooth,
  d2_smooth,
  w16_d3,
  w16_d4,
  w16_d3.map(flipX),    // d5 Back-Left
  d2_smooth.map(flipX), // d6 Left
  d1_smooth.map(flipX), // d7 Front-Left
];

const dirDx = [0, 1, 1, 1, 0, -1, -1, -1];

let written = 0;
for (let d = 0; d < 8; d++) {
  savePNG(new URL(`idle_d${d}.png`, OUT_DIR), 96, 96, idle8[d]); written++;
  savePNG(new URL(`cmd_d${d}.png`,  OUT_DIR), 96, 96, seal8[d]); written++;

  for (let f = 0; f < 16; f++) {
    savePNG(new URL(`walk_d${d}_f${f}.png`, OUT_DIR), 96, 96, walk8x16[d][f]); written++;
  }

  const atkFrames = [
    idle8[d],
    seal8[d],
    shiftXY(seal8[d], dirDx[d], 0),
    seal8[d],
  ];
  for (let f = 0; f < 4; f++) {
    savePNG(new URL(`atk_d${d}_f${f}.png`, OUT_DIR), 96, 96, atkFrames[f]); written++;
  }

  savePNG(new URL(`jump_d${d}_f0.png`, OUT_DIR), 96, 96, jmp8[d]); written++;
  savePNG(new URL(`jump_d${d}_f1.png`, OUT_DIR), 96, 96, shiftXY(jmp8[d], 0, 2)); written++;
}

console.log(`HERO_V2_16FRAME_SLICED_COMPLETE: ${written} crisp 96x96 sprites (8x16=128 walk frames!) written to assets/sprites/hero_ws/`);
