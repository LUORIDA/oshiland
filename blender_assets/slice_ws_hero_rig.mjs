// Precision Modular 2D Skeletal Rig Parts Slicer for 《欧世兰德传奇》
// Extracts clean, de-spilled, proportionally locked transparent PNG body parts from
// Google Flow (Nano Banana 3) 2x4 parts sheets:
//   - assets/refs/hero_rig_side_parts.png  -> assets/sprites/hero_ws_rig/side/*.png
//   - assets/refs/hero_rig_front_parts.png -> assets/sprites/hero_ws_rig/front/*.png
//   - assets/refs/hero_rig_back_parts.png  -> assets/sprites/hero_ws_rig/back/*.png
// Outputs unified scale metadata to assets/sprites/hero_ws_rig/rig_meta.json
// Run: node blender_assets/slice_ws_hero_rig.mjs

import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const REF_DIR = new URL('../assets/refs/', import.meta.url);
const OUT_ROOT = new URL('../assets/sprites/hero_ws_rig/', import.meta.url);
mkdirSync(OUT_ROOT, { recursive: true });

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

function segmentBg(src) {
  const W = src.w, H = src.h;
  const bg = new Uint8Array(W * H);
  const queue = new Int32Array(W * H);
  let qh = 0, qt = 0;
  const seed = (x, y) => {
    const idx = y * W + x;
    if (bg[idx]) return;
    const i = idx * 4;
    if (src.data[i + 3] < 128 || isMagenta(src.data[i], src.data[i + 1], src.data[i + 2], 44)) {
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
  // Catch any enclosed interior magenta pockets (e.g. between ribbon tails or coat flaps)
  for (let idx = 0; idx < W * H; idx++) {
    if (bg[idx]) continue;
    const i = idx * 4;
    if (isMagenta(src.data[i], src.data[i + 1], src.data[i + 2], 62)) bg[idx] = 1;
  }
  // 1px fringe erosion on magenta halo pixels
  const bg2 = new Uint8Array(bg);
  for (let y = 1; y < H - 1; y++) {
    for (let x = 1; x < W - 1; x++) {
      const idx = y * W + x;
      if (bg[idx]) continue;
      if (bg[idx - 1] || bg[idx + 1] || bg[idx - W] || bg[idx + W]) {
        const i = idx * 4;
        if ((Math.min(src.data[i], src.data[i + 2]) - src.data[i + 1]) > 20 && src.data[i + 2] > 76) {
          bg2[idx] = 1;
        }
      }
    }
  }
  return bg2;
}

function findRowSplitY(W, H, bg) {
  // Find the emptiest horizontal band around middle 35%..65% of image
  let bestY = Math.floor(H / 2), bestCnt = 1e9;
  const y0 = Math.floor(H * 0.35), y1 = Math.floor(H * 0.65);
  for (let y = y0; y <= y1; y++) {
    let cnt = 0;
    for (let x = 0; x < W; x++) if (!bg[y * W + x]) cnt++;
    if (cnt < bestCnt) { bestCnt = cnt; bestY = y; }
  }
  return bestY;
}

function find4ColsInRow(W, bg, ry0, ry1) {
  const colCounts = new Int32Array(W);
  for (let x = 0; x < W; x++) {
    let cnt = 0;
    for (let y = ry0; y < ry1; y++) if (!bg[y * W + x]) cnt++;
    colCounts[x] = cnt;
  }
  const minPx = Math.max(4, Math.floor((ry1 - ry0) * 0.015));
  let spans = [];
  let inSpan = false, sx = 0;
  for (let x = 0; x < W; x++) {
    if (!inSpan && colCounts[x] >= minPx) { inSpan = true; sx = x; }
    else if (inSpan && colCounts[x] < minPx) {
      if (x - sx > W * 0.02) spans.push([sx, x - 1]);
      inSpan = false;
    }
  }
  if (inSpan && W - sx > W * 0.02) spans.push([sx, W - 1]);
  if (spans.length !== 4) {
    console.log(`NOTE row [${ry0}..${ry1}]: detected ${spans.length} spans, falling back to 4 equal columns`);
    spans = [0, 1, 2, 3].map(i => [Math.floor(i * W / 4), Math.floor((i + 1) * W / 4) - 1]);
  }
  return spans.map(([x0, x1]) => {
    let minX = x1, maxX = x0, minY = ry1, maxY = ry0;
    for (let y = ry0; y < ry1; y++) {
      for (let x = x0; x <= x1; x++) {
        if (!bg[y * W + x]) {
          if (x < minX) minX = x; if (x > maxX) maxX = x;
          if (y < minY) minY = y; if (y > maxY) maxY = y;
        }
      }
    }
    return { minX, maxX, minY, maxY, fw: maxX - minX + 1, fh: maxY - minY + 1 };
  });
}

function resamplePart(src, bg, box, scale, pad = 2) {
  const W = src.w;
  const dstW = Math.max(6, Math.round(box.fw * scale));
  const dstH = Math.max(6, Math.round(box.fh * scale));
  const outW = dstW + pad * 2;
  const outH = dstH + pad * 2;
  const out = new Uint8Array(outW * outH * 4);
  for (let dy = 0; dy < dstH; dy++) {
    const sy = box.minY + Math.min(box.fh - 1, Math.floor((dy + 0.5) * box.fh / dstH));
    for (let dx = 0; dx < dstW; dx++) {
      const sx = box.minX + Math.min(box.fw - 1, Math.floor((dx + 0.5) * box.fw / dstW));
      if (bg[sy * W + sx]) continue;
      const si = (sy * W + sx) * 4;
      let r = src.data[si], g = src.data[si + 1], bl = src.data[si + 2];
      // Clean residual magenta spill on edge outline pixels -> rich dark plum (#281724)
      if (bl > g + 20 && r > g + 16 && Math.abs(r - bl) < 92) {
        r = 40; g = 23; bl = 36;
      }
      const di = ((dy + pad) * outW + (dx + pad)) * 4;
      out[di] = r; out[di + 1] = g; out[di + 2] = bl; out[di + 3] = 255;
    }
  }
  return { w: outW, h: outH, data: out };
}

// Exact anatomical target heights calibrated 1:1 to 96x96 hero_ws (69px standing height, y=20..89):
// Head = 37px, Torso = 21px, Robe Skirt = 17px, Arm = 20px, Leg = 21px, Hair Ribbon = 25px.
const VIEW_SPECS = [
  {
    view: 'side',
    ref: 'hero_rig_side_parts.png',
    topParts: [
      { name: 'head',   targetH: 37 },
      { name: 'ribbon', targetH: 25 },
      { name: 'torso',  targetH: 21 },
      { name: 'robe',   targetH: 17 },
    ],
    botParts: [
      { name: 'arm_near', targetH: 20 },
      { name: 'arm_far',  targetH: 20 },
      { name: 'leg_near', targetH: 21 },
      { name: 'leg_far',  targetH: 21 },
    ],
  },
  {
    view: 'front',
    ref: 'hero_rig_front_parts.png',
    topParts: [
      { name: 'head',   targetH: 37 },
      { name: 'torso',  targetH: 21 },
      { name: 'robe_l', targetH: 17 },
      { name: 'robe_r', targetH: 17 },
    ],
    botParts: [
      { name: 'arm_l',  targetH: 20 },
      { name: 'arm_r',  targetH: 20 },
      { name: 'leg_l',  targetH: 21 },
      { name: 'leg_r',  targetH: 21 },
    ],
  },
  {
    view: 'back',
    ref: 'hero_rig_back_parts.png',
    topParts: [
      { name: 'head',   targetH: 37 },
      { name: 'ribbon', targetH: 25 },
      { name: 'torso',  targetH: 21 },
      { name: 'robe',   targetH: 17 },
    ],
    botParts: [
      { name: 'arm_l',  targetH: 20 },
      { name: 'arm_r',  targetH: 20 },
      { name: 'leg_l',  targetH: 21 },
      { name: 'leg_r',  targetH: 21 },
    ],
  },
];

const meta = { views: {} };
const slicedImgs = {};

for (const spec of VIEW_SPECS) {
  const refUrl = new URL(spec.ref, REF_DIR);
  if (!existsSync(refUrl)) {
    console.log(`SKIP ${spec.view}: missing ${spec.ref}`);
    continue;
  }
  const viewDir = new URL(`${spec.view}/`, OUT_ROOT);
  mkdirSync(viewDir, { recursive: true });
  const src = decodePNG(readFileSync(refUrl));
  const bg = segmentBg(src);
  const splitY = findRowSplitY(src.w, src.h, bg);
  const topBoxes = find4ColsInRow(src.w, bg, 0, splitY);
  const botBoxes = find4ColsInRow(src.w, bg, splitY, src.h);

  const viewMeta = {};
  slicedImgs[spec.view] = {};
  const allPairs = [
    ...spec.topParts.map((p, i) => ({ part: p, box: topBoxes[i] })),
    ...spec.botParts.map((p, i) => ({ part: p, box: botBoxes[i] })),
  ];

  for (const { part, box } of allPairs) {
    // Exact anatomical target height keeps assembled character locked at 69px (identical to hero_ws & all 5 NPCs!)
    const s = part.targetH / box.fh;
    const img = resamplePart(src, bg, box, s, 2);
    savePNG(new URL(`${part.name}.png`, viewDir), img.w, img.h, img.data);
    viewMeta[part.name] = { w: img.w, h: img.h, srcW: box.fw, srcH: box.fh };
    slicedImgs[spec.view][part.name] = img;
    console.log(`  [${spec.view}] ${part.name.padEnd(9)} src=${box.fw}x${box.fh} -> out=${img.w}x${img.h}`);
  }
  meta.views[spec.view] = viewMeta;
}

writeFileSync(new URL('rig_meta.json', OUT_ROOT), JSON.stringify(meta, null, 2));

// Build a quick 3x2 zoomed assembly preview (top row: legacy idle_d0/d2/d4, bottom row: assembled modular rig!)
function blit(dst, dw, dh, src, ox, oy) {
  for (let y = 0; y < src.h; y++) {
    const dy = oy + y;
    if (dy < 0 || dy >= dh) continue;
    for (let x = 0; x < src.w; x++) {
      const dx = ox + x;
      if (dx < 0 || dx >= dw) continue;
      const si = (y * src.w + x) * 4;
      if (src.data[si + 3] < 128) continue;
      const di = (dy * dw + dx) * 4;
      dst[di] = src.data[si]; dst[di + 1] = src.data[si + 1]; dst[di + 2] = src.data[si + 2]; dst[di + 3] = 255;
    }
  }
}
function assembleView(view) {
  const c = new Uint8Array(96 * 96 * 4);
  const p = slicedImgs[view];
  if (!p) return c;
  const cx = 48;
  const put = (name, ax, ay) => {
    const im = p[name];
    if (!im) return;
    blit(c, 96, 96, im, Math.round(ax - im.w / 2), Math.round(ay));
  };
  if (view === 'front') {
    put('leg_l',  cx - 4, 67);
    put('leg_r',  cx + 4, 67);
    put('robe_l', cx - 6, 65);
    put('robe_r', cx + 6, 65);
    put('arm_l',  cx - 9, 53);
    put('arm_r',  cx + 9, 53);
    put('torso',  cx,     52);
    put('head',   cx,     19);
  } else if (view === 'side') {
    put('arm_far',  cx + 4, 54);
    put('leg_far',  cx + 2, 67);
    put('ribbon',   cx - 11, 29);
    put('leg_near', cx - 2, 67);
    put('robe',     cx - 4, 65);
    put('torso',    cx,     52);
    put('arm_near', cx - 2, 54);
    put('head',     cx,     19);
  } else if (view === 'back') {
    put('leg_l',  cx - 4, 67);
    put('leg_r',  cx + 4, 67);
    put('arm_l',  cx - 9, 53);
    put('arm_r',  cx + 9, 53);
    put('robe',   cx,     65);
    put('torso',  cx,     52);
    put('head',   cx,     19);
    put('ribbon', cx,     29);
  }
  return c;
}

const scale = 3, CW = 96 * scale * 3, CH = 96 * scale * 2;
const preview = new Uint8Array(CW * CH * 4);
for (let y = 0; y < CH; y++) {
  for (let x = 0; x < CW; x++) {
    const di = (y * CW + x) * 4;
    const ly = Math.floor((y % (96 * scale)) / scale);
    let r = 212, g = 208, b = 198;
    if (ly === 89) { r = 210; g = 80; b = 70; }
    preview[di] = r; preview[di + 1] = g; preview[di + 2] = b; preview[di + 3] = 255;
  }
}
const legIds = [0, 2, 4];
const rigViews = ['front', 'side', 'back'];
for (let col = 0; col < 3; col++) {
  const oldImg = decodePNG(readFileSync(new URL(`../assets/sprites/hero_ws/idle_d${legIds[col]}.png`, import.meta.url)));
  const newData = assembleView(rigViews[col]);
  for (let row = 0; row < 2; row++) {
    const src = row === 0 ? oldImg.data : newData;
    for (let y = 0; y < 96; y++) {
      for (let x = 0; x < 96; x++) {
        const si = (y * 96 + x) * 4;
        if (src[si + 3] < 128) continue;
        for (let sy = 0; sy < scale; sy++) {
          for (let sx = 0; sx < scale; sx++) {
            const dx = col * 96 * scale + x * scale + sx;
            const dy = row * 96 * scale + y * scale + sy;
            const di = (dy * CW + dx) * 4;
            preview[di] = src[si]; preview[di + 1] = src[si + 1]; preview[di + 2] = src[si + 2]; preview[di + 3] = 255;
          }
        }
      }
    }
  }
}
savePNG('C:/Users/Administrator/.gemini/antigravity/brain/f97cd9dd-a8c3-46da-bf42-f801b06b4bad/scratch/ego-ws-hero-v2/rig_assembly_preview.png', CW, CH, preview);
console.log('HERO_RIG_SLICED_OK + rig_assembly_preview.png saved!');
