// Qinglan South Suburb v3 — Clean weathered limestone flagstones ONLY!
// Warm dusty ochre country earth & crisp pixelated grass-to-dirt transitions are now rendered
// directly in pixel_hills.gdshader from Google Flow's ws_country_earth_flow.png & ws_meadow_turf_flow.png!
// Covers Godot X in [-20, +28], Z in [41.5, +85.5] (48m x 44m at 40 px/m = 1920x1760).
// Run: node blender_assets/build_south_paving.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';

const ppm = 40;
const worldX0 = -20.0, worldZ0 = 41.5;
const worldW = 48, worldH = 44;
const W = worldW * ppm, H = worldH * ppm;
const stride = 4 * W + 1;
const raw = Buffer.alloc(stride * H);

const { abs, floor, sin, cos, exp, min, max, hypot } = Math;
const frac = x => x - floor(x);
const clamp = x => max(0, min(1, x));

function hash(x, z) {
  let n = Math.imul(x, 73856093) ^ Math.imul(z, 19349663);
  n = Math.imul(n ^ (n >>> 16), 0x7feb352d);
  n = Math.imul(n ^ (n >>> 15), 0x846ca68b);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}

// Clean cool-neutral weathered grey flagstones matched seamlessly to bridge stone & ref_crop_bridge.png!
const stones = [
  [144, 145, 137], [154, 155, 146], [162, 163, 153], [134, 135, 128],
  [124, 126, 119], [166, 166, 156], [148, 149, 140], [118, 120, 113]
];
const trim = [
  [76, 76, 68], [86, 85, 76], [94, 93, 84], [80, 80, 72]
];
const moss = [
  [84, 98, 52], [96, 110, 60], [72, 86, 44]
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

function zNorth(gx) {
  const capeW = exp(-(((gx + 1.85) / 2.25) ** 2)) * 3.55;
  const coveW = exp(-(((gx + 9.20) / 4.20) ** 2)) * 0.85;
  return 48.60 + 0.55 * sin((gx + 4.0) * 0.14) + capeW - coveW;
}

function zSouth(gx) {
  const poolE = exp(-(((gx - 13.80) / 4.60) ** 2)) * 1.15;
  return 59.35 + 0.65 * cos((gx - 3.50) * 0.13) + poolE;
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
  if (joint < 0.92) {
    if (grain < 0.30) return ink(i, moss, variation, -4, alpha);
    return ink(i, trim, variation, -14 + bias * 0.22, alpha);
  }
  if (joint < 1.85) shade += y < h * ppm * 0.5 && grain > 0.22 ? 12 : -10;
  ink(i, palette, variation, shade, alpha);
}

function paint(i, x, z) {
  // Never paint inside the organic curved stream channel!
  const zn = zNorth(x), zs = zSouth(x);
  if (z > zn - 0.18 && z < zs + 0.18) return;

  const grain = hash(floor(x * 16 + z * 6), floor(z * 24 - x * 3));
  const sun = 2.6 * sin(0.68 * x + z * 0.92) + 3.0 * cos(z * 1.55 - x * 1.05);

  // Main north & south weathered limestone avenues matching crop_wall_meadow_path.png & crop_sw_foreground_grass.png
  const dNorthRoad = sdSeg(x, z, 3.50, 43.00, 3.50, 48.20) - 1.24;
  // Subtle west stepping-stone spur extending briefly toward west pier (exact match to crop_wall_meadow_path.png!)
  const westFade   = clamp((2.4 - x) / 4.2);
  const dWestSpur  = sdSeg(x, z, 2.60, 45.60, -1.80, 45.90) - (0.62 - westFade * 0.30);
  const dSouthRoad = sdSeg(x, z, 3.50, 59.85, 3.35, 78.50) - 1.42;
  // Subtle narrow 3-course stepping-stone spur east toward roadside pavilion steps (Z=63.40, crop_se_bush_grass.png!)
  const pavFade    = clamp((x - 4.8) / 4.2);
  const dPavSpur   = sdSeg(x, z, 4.70, 63.40, 8.40, 63.40) - (0.68 - pavFade * 0.34);
  const dStone     = min(dNorthRoad, dWestSpur, dSouthRoad, dPavSpur);

  // Organic broken-flagstone margins (individual weathered blocks feathering cleanly into Google Flow earth!)
  const stoneRow = floor(z / 0.44);
  const stoneCol = floor((x + (stoneRow & 1) * 0.35) / 0.70);
  const blockKeep = hash(stoneCol + 31, stoneRow + 73);
  const spurThin = (dPavSpur < dSouthRoad && x > 5.2) ? pavFade * 0.50 : ((dWestSpur < dNorthRoad && x < 2.2) ? westFade * 0.52 : 0.0);
  const edgeErode = clamp((dStone + 0.42) / 0.92 + spurThin);
  const hole = hash(stoneCol + 101, stoneRow + 19);
  if (hole < 0.025) return;
  if (dStone < 0.50 && (edgeErode <= 0.02 || blockKeep > edgeErode * 0.86)) {
    return course(i, x, z, 0.70, 0.44, stones, 1 + sun, grain, 37, 1.0);
  }
  // ZERO blurred JS dirt painted here -> transparent alpha lets Google Flow ws_country_earth_flow.png shine natively!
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
console.log(`PAINTED_SOUTH_SUBURB_PAVING_V3_STONES_ONLY ${W}x${H}`);
