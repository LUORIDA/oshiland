// Qinglan South Suburb weathered bluestone & country dirt footpath map (48m x 44m at 32 px/m = 1536x1408).
// Covers Godot X in [-20, +28], Z in [41.5, +85.5]. Exact same pixel stone palette as market_paving.png!
// Run: node blender_assets/build_south_paving.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';

const ppm = 32;
const worldX0 = -20.0, worldZ0 = 41.5;
const worldW = 48, worldH = 44;
const W = worldW * ppm, H = worldH * ppm; // 1536 x 1408
const stride = 4 * W + 1;
const raw = Buffer.alloc(stride * H);

const { abs, floor, sin, cos, min, max, hypot } = Math;
const frac = x => x - floor(x);
const clamp = x => max(0, min(1, x));

function hash(x, z) {
  let n = Math.imul(x, 73856093) ^ Math.imul(z, 19349663);
  n = Math.imul(n ^ (n >>> 16), 0x7feb352d);
  n = Math.imul(n ^ (n >>> 15), 0x846ca68b);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}

const stones = [
  [108, 112, 106], [122, 124, 114], [134, 134, 120], [146, 142, 126],
  [128, 129, 121], [116, 120, 116], [150, 145, 128], [136, 133, 118]
];
const trim = [
  [76, 82, 80], [86, 90, 86], [94, 97, 92], [82, 87, 84]
];
const earth = [
  [146, 126, 94], [134, 116, 88], [156, 136, 102], [124, 109, 84]
];
const moss = [
  [66, 92, 50], [82, 106, 56], [96, 116, 62]
];

function ink(i, colors, t, shade, a = 1) {
  const col = colors[floor(frac(t) * colors.length)];
  raw[i]     = clamp((col[0] + shade) / 255) * 255;
  raw[i + 1] = clamp((col[1] + shade) / 255) * 255;
  raw[i + 2] = clamp((col[2] + shade) / 255) * 255;
  raw[i + 3] = Math.round(255 * clamp(a));
}

function sdSeg(px, pz, ax, az, bx, bz) {
  const vx = bx - ax, vz = bz - az;
  const wx = px - ax, wz = pz - az;
  const l2 = vx * vx + vz * vz;
  const t = clamp((wx * vx + wz * vz) / max(1e-6, l2));
  return hypot(px - (ax + vx * t), pz - (az + vz * t));
}

function course(i, u, v, w, h, palette, bias, grain, seed, alpha = 1.0) {
  const row = floor(v / h), phase = hash(row, seed);
  const block = u / w + (row & 1) * 0.5 + phase * 0.24;
  const id = floor(block), tint = hash(id + seed, row);
  const delta = (hash(id, row + seed) - 0.5) * 0.18;
  const xx = frac(block);
  const left = xx < 0.5 ? xx - delta : xx - 1 - (hash(id + 1, row + seed) - 0.5) * 0.18;
  const stone = xx < 0.5 && left < 0 ? id - 1 : xx >= 0.5 && left > 0 ? id + 1 : id;
  const dx = abs(left) * w * ppm, y = frac(v / h) * h * ppm, dy = min(y, h * ppm - y);
  const corner = dx + dy;
  const joint = min(dx, dy, corner - 0.65 - 0.70 * tint);
  const variation = hash(stone + seed, row);
  const dapple = (grain > 0.78 ? 8 : grain < 0.18 ? -9 : (grain > 0.55 ? 3 : -3));
  let shade = bias + dapple;
  if (joint < 0.88) {
    if (grain < 0.20) return ink(i, moss, variation, -6, alpha);
    return ink(i, trim, variation, -16 + bias * 0.25, alpha);
  }
  if (joint < 1.75) shade += y < h * ppm * 0.5 && grain > 0.22 ? 12 : -10;
  ink(i, palette, variation, shade, alpha);
}

function paint(i, x, z) {
  // Never paint inside the wet stream riverbed channel (leave natural river pebbles & banks!)
  const streamCz = 57.50 + 1.10 * sin((x - 3.50) * 0.082);
  const streamHw = 5.05 + 0.55 * sin((x + 6.0) * 0.11);
  if (abs(z - streamCz) < streamHw + 0.25) return;

  const grain = hash(floor(x * 14 + z * 6), floor(z * 26 - x * 3));
  const sun = 2.4 * sin(0.68 * x + z * 0.92) + 3.0 * cos(z * 1.55 - x * 1.05);

  // Primary bluestone country avenue (north of bridge & south of bridge)
  const dNorthRoad = sdSeg(x, z, 3.50, 42.10, 3.50, 51.35) - 1.72;
  const dSouthRoad = sdSeg(x, z, 3.50, 63.65, 3.40, 82.80) - 1.88;
  // Stone spur east to Roadside Rest Pavilion west steps (X=10.8, Z=68.4)
  const dPavSpur   = sdSeg(x, z, 4.40, 68.40, 10.95, 68.40) - 1.05;
  const dStone     = min(dNorthRoad, dSouthRoad, dPavSpur);

  // Warm sandy-earth footpaths to West Ferry Pier, East Waterwheel Mill, and Bamboo Grove trail
  const dDockPath  = sdSeg(x, z, 1.80, 46.20, -6.80, 49.90) - 1.15;
  const dDockPad   = sdSeg(x, z, -6.80, 48.60, -6.80, 50.40) - 1.65;
  const dMillPath  = sdSeg(x, z, 5.20, 46.50, 11.40, 49.60) - 1.12;
  const dBambooTr  = sdSeg(x, z, 2.20, 72.50, -7.80, 76.20) - 0.98;
  const dDirt      = min(dStone - 1.05, dDockPath, dDockPad, dMillPath, dBambooTr);

  // Organic weathered flagstone broken-edge logic (matches concept art's natural village stone road!)
  const stoneRow = floor(z / 0.34);
  const stoneCol = floor((x + (stoneRow & 1) * 0.28) / 0.56);
  const blockKeep = hash(stoneCol + 31, stoneRow + 73);
  const edgeErode = clamp((dStone + 0.55) / 1.15);
  if (dStone < 0.65 && (edgeErode <= 0.01 || blockKeep > edgeErode * 0.92)) {
    const useHoriz = dPavSpur < dSouthRoad && x > 5.2;
    if (useHoriz) {
      return course(i, z, x, 0.52, 0.32, stones, 2 + sun, grain, 41, 1.0);
    }
    return course(i, x, z, 0.56, 0.34, stones, 2 + sun, grain, 37, 1.0);
  }

  // Natural mossy sandy-earth country trail & eroded shoulders
  if (dDirt > 1.25) return;
  const patch = sin(x * 3.8 + sin(z * 2.5)) + sin(z * 4.4 - x * 2.1);
  const cover = clamp(0.68 - dDirt * 0.72 + patch * 0.16 + (grain - 0.5) * 0.18);
  if (cover <= 0.02) return;

  const s = floor(x * 4.5), t = floor(z * 5.5);
  const pebble = hash(s, t), px = frac(x * 4.5) - 0.5, py = frac(z * 5.5) - 0.5;
  const rim = abs(px) + abs(py) * 1.15;
  if (pebble < 0.24 && rim < 0.34) {
    ink(i, earth, hash(s, t + 9), py < -0.15 ? 16 : py > 0.15 ? -16 : 4, cover * 0.92);
  } else if (patch > 1.02 && grain > 0.48 && dDirt > 0.10) {
    ink(i, moss, grain, grain > 0.75 ? 14 : -4, cover * 0.78);
  } else {
    ink(i, earth, hash(s + 3, t), (grain - 0.5) * 10 + patch * 3, cover * 0.86);
  }
}

for (let y = 0; y < H; y++) {
  const z = worldZ0 + (y + 0.5) / ppm;
  for (let x = 0; x < W; x++) {
    paint(y * stride + 1 + x * 4, worldX0 + (x + 0.5) / ppm, z);
  }
}

function uint(n) { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; }
function chunk(type, data) {
  const body = Buffer.concat([Buffer.from(type), data]);
  return Buffer.concat([uint(data.length), body, uint(crc32(body))]);
}
const header = Buffer.concat([uint(W), uint(H), Buffer.from([8, 6, 0, 0, 0])]);
writeFileSync(
  new URL('../assets/textures/pixel/south_paving.png', import.meta.url),
  Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', header), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))])
);
console.log(`PAINTED_SOUTH_SUBURB_PAVING ${W}x${H} covering X=[${worldX0}..${worldX0 + worldW}] Z=[${worldZ0}..${worldZ0 + worldH}]`);
