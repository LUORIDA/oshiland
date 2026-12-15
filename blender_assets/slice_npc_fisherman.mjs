// Crisp 96x96 8-direction sprite slicer for Qinglan South Suburb Pier Angler NPC (渡口渔翁)
// Source: assets/refs/npc_fisherman_sheet.png (2048x2048 2x2 grid from Google Flow / Nano Banana 3)
// Output: assets/sprites/npc_fisherman/idle_d0..d7.png
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const IN_PATH = new URL('../assets/refs/npc_fisherman_sheet.png', import.meta.url);
const OUT_DIR = new URL('../assets/sprites/npc_fisherman/', import.meta.url);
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
  const prev = new Uint8Array(stride), cur = new Uint8Array(stride);
  const paeth = (a, b, c) => {
    const p = a + b - c;
    const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
    return pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
  };
  for (let y = 0; y < h; y++) {
    const rowOff = y * (stride + 1), ftype = raw[rowOff];
    for (let i = 0; i < stride; i++) {
      const x = raw[rowOff + 1 + i];
      const a = i >= bpp ? cur[i - bpp] : 0;
      const b = prev[i];
      const c = i >= bpp ? prev[i - bpp] : 0;
      cur[i] = (ftype === 1 ? x + a : ftype === 2 ? x + b : ftype === 3 ? x + ((a + b) >> 1) : ftype === 4 ? x + paeth(a, b, c) : x) & 0xff;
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

function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1));
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    for (let x = 0; x < w * 4; x++) raw[y * (w * 4 + 1) + 1 + x] = rgba[y * w * 4 + x];
  }
  const uint = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; };
  const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]); return Buffer.concat([uint(d.length), b, uint(crc32(b))]); };
  const ihdr = Buffer.concat([uint(w), uint(h), Buffer.from([8, 6, 0, 0, 0])]);
  return Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

function isMagenta(r, g, b) {
  return (r > 180 && b > 180 && g < 110 && (r - g) > 85 && (b - g) > 85);
}

function extractCell(src, cx, cy, cw, ch, targetH = 66, footY = 89) {
  // Flood-fill outer magenta background cleanly from border
  const mask = new Uint8Array(cw * ch);
  const qx = new Int32Array(cw * ch), qy = new Int32Array(cw * ch);
  let head = 0, tail = 0;
  const push = (x, y) => {
    const idx = y * cw + x;
    if (mask[idx]) return;
    const si = ((cy + y) * src.w + (cx + x)) * 4;
    if (!isMagenta(src.data[si], src.data[si + 1], src.data[si + 2])) return;
    mask[idx] = 1; qx[tail] = x; qy[tail] = y; tail++;
  };
  for (let x = 0; x < cw; x++) { push(x, 0); push(x, ch - 1); }
  for (let y = 0; y < ch; y++) { push(0, y); push(cw - 1, y); }
  while (head < tail) {
    const x = qx[head], y = qy[head]; head++;
    if (x > 0) push(x - 1, y);
    if (x + 1 < cw) push(x + 1, y);
    if (y > 0) push(x, y - 1);
    if (y + 1 < ch) push(x, y + 1);
  }
  // Also clear enclosed magenta holes (e.g. between legs / fishing line) & 1px anti-alias pink fringe
  for (let y = 0; y < ch; y++) {
    for (let x = 0; x < cw; x++) {
      const si = ((cy + y) * src.w + (cx + x)) * 4;
      const r = src.data[si], g = src.data[si + 1], b = src.data[si + 2];
      if (isMagenta(r, g, b) || (r > 170 && b > 170 && g < 130 && (r + b - 2 * g) > 150)) {
        mask[y * cw + x] = 1;
      }
    }
  }
  // Find tight bounding box of foreground pixels
  let minX = cw, maxX = -1, minY = ch, maxY = -1;
  for (let y = 0; y < ch; y++) {
    for (let x = 0; x < cw; x++) {
      if (!mask[y * cw + x]) {
        if (x < minX) minX = x; if (x > maxX) maxX = x;
        if (y < minY) minY = y; if (y > maxY) maxY = y;
      }
    }
  }
  const bw = maxX - minX + 1, bh = maxY - minY + 1;
  // Find character head/torso X center (top 40% of sprite — excludes protruding fishing rod!)
  let hx0 = cw, hx1 = -1;
  const headYEnd = minY + Math.floor(bh * 0.42);
  for (let y = minY; y <= headYEnd; y++) {
    for (let x = minX; x <= maxX; x++) {
      if (!mask[y * cw + x]) {
        if (x < hx0) hx0 = x; if (x > hx1) hx1 = x;
      }
    }
  }
  const headCenter = 0.5 * (hx0 + hx1);

  const scale = targetH / bh;
  const out = new Uint8Array(96 * 96 * 4);
  for (let dy = 0; dy < 96; dy++) {
    const sy = Math.round(maxY - (footY - dy) / scale);
    if (sy < minY || sy > maxY) continue;
    for (let dx = 0; dx < 96; dx++) {
      const sx = Math.round(headCenter + (dx - 48) / scale);
      if (sx < minX || sx > maxX) continue;
      if (mask[sy * cw + sx]) continue;
      const si = ((cy + sy) * src.w + (cx + sx)) * 4;
      let r = src.data[si], g = src.data[si + 1], b = src.data[si + 2];
      // Despill any faint magenta edge tint cleanly
      if (r > g + 30 && b > g + 30) {
        const avg = Math.min(r, b);
        r = Math.round((r + g) * 0.5);
        b = Math.round((b + g) * 0.5);
        if (avg > 150 && g < 90) continue;
      }
      const di = (dy * 96 + dx) * 4;
      out[di] = r; out[di + 1] = g; out[di + 2] = b; out[di + 3] = 255;
    }
  }
  return out;
}

function flipX(rgba) {
  const out = new Uint8Array(96 * 96 * 4);
  for (let y = 0; y < 96; y++) {
    for (let x = 0; x < 96; x++) {
      const si = (y * 96 + (95 - x)) * 4, di = (y * 96 + x) * 4;
      out[di] = rgba[si]; out[di + 1] = rgba[si + 1]; out[di + 2] = rgba[si + 2]; out[di + 3] = rgba[si + 3];
    }
  }
  return out;
}

const src = decodePNG(readFileSync(IN_PATH));
const halfW = src.w >> 1, halfH = src.h >> 1;
const seatedFront   = extractCell(src, 0,     0,     halfW, halfH, 68, 91); // Seated fishing pose dangling slightly lower over dock edge!
const standingFront = extractCell(src, halfW, 0,     halfW, halfH, 66, 89);
const rightSide     = extractCell(src, 0,     halfH, halfW, halfH, 66, 89);
const leftSide      = flipX(rightSide);
const backView      = extractCell(src, halfW, halfH, halfW, halfH, 66, 89);

// 8-direction pack: d0 = Seated Fishing Front (default pier pose!), d1/d7 = Smiling Front, d2/d3 = Right, d4 = Back, d5/d6 = Left
const dirMap = [
  seatedFront,   // d0: South (facing camera, seated peacefully fishing!)
  standingFront, // d1: South-East
  rightSide,     // d2: East
  rightSide,     // d3: North-East
  backView,      // d4: North
  leftSide,      // d5: North-West
  leftSide,      // d6: West
  standingFront, // d7: South-West
];

for (let d = 0; d < 8; d++) {
  writeFileSync(new URL(`idle_d${d}.png`, OUT_DIR), encodePNG(96, 96, dirMap[d]));
}
console.log("SLICED_NPC_FISHERMAN_8DIR -> assets/sprites/npc_fisherman/idle_d0..d7.png");
