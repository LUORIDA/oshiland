// Pure-Node 5-Pose -> 8-Direction 16-Bit Pixel NPC Slicer (96x96 RGBA, feet strictly at y=89!)
// Automatically finds the 5 standing turnaround poses on solid #FF00FF magenta background,
// strips & despills magenta fringe cleanly, scales to exact market_grower / hero_ws pixel height (66px),
// and mirrors poses 1/2/3 into 7/6/5 to emit complete 8-direction idle_d0..d7.png sprite packs!
// Run: node blender_assets/slice_ws_npcs.mjs

import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const REF_DIR = new URL('../assets/refs/', import.meta.url);
const SPR_DIR = new URL('../assets/sprites/', import.meta.url);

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

function isMagenta(r, g, b, tol = 54) {
  return (Math.min(r, b) - g) > tol && r > 105 && b > 105 && Math.abs(r - b) < 95;
}

function sliceFivePoseNpc(refFile, packName, targetHeight = 68) {
  const refUrl = new URL(refFile, REF_DIR);
  if (!existsSync(refUrl)) {
    console.log(`SKIP_MISSING ${refFile}`);
    return;
  }
  const src = decodePNG(readFileSync(refUrl));
  const W = src.w, H = src.h;

  // 1. Flood-fill solid magenta background from outer border (protects interior details!)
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
  // Also punch out enclosed magenta gaps (e.g., between legs/arms)
  for (let idx = 0; idx < W * H; idx++) {
    if (bg[idx]) continue;
    const i = idx * 4;
    if (isMagenta(src.data[i], src.data[i + 1], src.data[i + 2], 64)) bg[idx] = 1;
  }
  // Erode 1px of semi-magenta fringe directly touching background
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

  // 2. Column projection to split into 5 clean horizontal character bounding boxes
  const colCounts = new Int32Array(W);
  for (let x = 0; x < W; x++) {
    let cnt = 0;
    for (let y = 0; y < H; y++) if (!bg2[y * W + x]) cnt++;
    colCounts[x] = cnt;
  }
  const minCols = Math.max(8, Math.floor(H * 0.02));
  const rawSpans = [];
  let inSpan = false, sx = 0;
  for (let x = 0; x < W; x++) {
    if (!inSpan && colCounts[x] >= minCols) { inSpan = true; sx = x; }
    else if (inSpan && colCounts[x] < minCols) {
      if (x - sx > W * 0.04) rawSpans.push([sx, x - 1]);
      inSpan = false;
    }
  }
  if (inSpan && W - sx > W * 0.04) rawSpans.push([sx, W - 1]);

  // Fallback to even 5ths if anything merged
  let spans = rawSpans;
  if (spans.length !== 5) {
    console.log(`NOTE ${packName}: detected ${spans.length} spans, falling back to clean 5-column split`);
    spans = [0, 1, 2, 3, 4].map(i => [Math.floor(i * W / 5), Math.floor((i + 1) * W / 5) - 1]);
  }

  // Compute tight Y bounds per pose + shared unified height scale so all 5 poses are 100% consistent!
  const bboxes = spans.map(([x0, x1]) => {
    let minX = x1, maxX = x0, minY = H, maxY = 0;
    for (let y = 0; y < H; y++) {
      for (let x = x0; x <= x1; x++) {
        if (!bg2[y * W + x]) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    return { minX, maxX, minY, maxY, fw: maxX - minX + 1, fh: maxY - minY + 1 };
  });
  const refFh = Math.max(...bboxes.map(b => b.fh));
  const scale = targetHeight / refFh;

  const outDir = new URL(`${packName}/`, SPR_DIR);
  mkdirSync(outDir, { recursive: true });

  // Render 5 base poses onto 96x96 RGBA (feet pinned to y=89, matching market_grower & hero_ws!)
  const baseFrames = bboxes.map((b) => {
    const dstW = Math.min(84, Math.max(12, Math.round(b.fw * scale)));
    const dstH = Math.min(84, Math.max(12, Math.round(b.fh * scale)));
    const offX = Math.floor((96 - dstW) / 2);
    const offY = 89 - dstH;
    const out = new Uint8Array(96 * 96 * 4);
    for (let dy = 0; dy < dstH; dy++) {
      const sy = b.minY + Math.min(b.fh - 1, Math.floor((dy + 0.5) * b.fh / dstH));
      for (let dx = 0; dx < dstW; dx++) {
        const sx = b.minX + Math.min(b.fw - 1, Math.floor((dx + 0.5) * b.fw / dstW));
        if (bg2[sy * W + sx]) continue;
        const si = (sy * W + sx) * 4;
        let r = src.data[si], g = src.data[si + 1], bl = src.data[si + 2];
        // Clean despill of any edge purple/magenta cast into authentic dark-plum #281724 outline!
        if (bl > g + 20 && r > g + 16 && Math.abs(r - bl) < 90) {
          r = 40; g = 23; bl = 36;
        }
        const di = ((offY + dy) * 96 + (offX + dx)) * 4;
        out[di] = r; out[di + 1] = g; out[di + 2] = bl; out[di + 3] = 255;
      }
    }
    return out;
  });

  const flipX = (srcBuf) => {
    const dst = new Uint8Array(96 * 96 * 4);
    for (let y = 0; y < 96; y++) {
      for (let x = 0; x < 96; x++) {
        const si = (y * 96 + (95 - x)) * 4;
        const di = (y * 96 + x) * 4;
        dst[di] = srcBuf[si]; dst[di + 1] = srcBuf[si + 1]; dst[di + 2] = srcBuf[si + 2]; dst[di + 3] = srcBuf[si + 3];
      }
    }
    return dst;
  };

  for (let d = 0; d < 8; d++) {
    const poseIdx = Math.min(d, 8 - d);
    const buf = d > 4 ? flipX(baseFrames[poseIdx]) : baseFrames[poseIdx];
    savePNG(new URL(`idle_d${d}.png`, outDir), 96, 96, buf);
  }
  console.log(`NPC_SLICED ${packName}: 8 dirs (96x96, refFh=${refFh} -> targetH=${targetHeight}px, spans=${bboxes.length})`);
}

sliceFivePoseNpc('npc_blacksmith_ref.png', 'npc_blacksmith', 68);
sliceFivePoseNpc('npc_innkeeper_ref.png',  'npc_innkeeper',  67);
sliceFivePoseNpc('npc_teahost_ref.png',    'npc_teahost',    66);
sliceFivePoseNpc('npc_elder_ref.png',      'npc_elder',      69);
