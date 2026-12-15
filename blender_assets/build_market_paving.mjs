// Direction 2 Ancient Mountain-Foot Town orthogonal bluestone paving (50m x 32m at 48 px/m = 2400x1536).
// Covers Godot X in [-20, +30], Z in [16, +48]. Zero floating geometry; razor-sharp axis-aligned pixel stones.
// Run: node blender_assets/build_market_paving.mjs, then Godot --headless --import --quit.
import { writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';

const ppm = 48;
const worldX0 = -20.0, worldZ0 = 16.0;
const worldW = 50, worldH = 32;
const W = worldW * ppm, H = worldH * ppm; // 2400 x 1536
const stride = 4 * W + 1;
const raw = Buffer.alloc(stride * H);

const { abs, floor, sin, cos, min, max, hypot, PI } = Math;
const frac = x => x - floor(x);
const clamp = x => max(0, min(1, x));

function hash(x, z) {
  let n = Math.imul(x, 73856093) ^ Math.imul(z, 19349663);
  n = Math.imul(n ^ (n >>> 16), 0x7feb352d);
  n = Math.imul(n ^ (n >>> 15), 0x846ca68b);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}

// Authentic Wandering-Sword weathered ancient town flagstones (rich stone-to-stone contrast & deep dark-moss mortar!)
const stones = [
  [104, 108, 104], [118, 121, 112], [130, 130, 118], [142, 139, 124],
  [124, 126, 120], [112, 116, 114], [148, 143, 126], [134, 131, 116]
];
const trim = [
  [78, 84, 82], [88, 92, 88], [96, 99, 94], [84, 89, 86]
];
const inn = [
  [124, 125, 116], [136, 135, 122], [114, 117, 111], [144, 140, 126]
];
const earth = [
  [136, 120, 92], [126, 112, 88], [148, 131, 102], [120, 108, 86]
];
const moss = [
  [66, 88, 52], [82, 102, 58], [96, 112, 64]
];

function ink(i, colors, t, shade, a = 1) {
  const col = colors[floor(frac(t) * colors.length)];
  raw[i]     = clamp((col[0] + shade) / 255) * 255;
  raw[i + 1] = clamp((col[1] + shade) / 255) * 255;
  raw[i + 2] = clamp((col[2] + shade) / 255) * 255;
  raw[i + 3] = Math.round(255 * clamp(a));
}

// Crisp axis-aligned pixel flagstone masonry course (calm scale matching 96px hero sprite!)
function course(i, u, v, w, h, palette, bias, grain, seed) {
  const row = floor(v / h), phase = hash(row, seed);
  const block = u / w + (row & 1) * 0.5 + phase * 0.22;
  const id = floor(block), tint = hash(id + seed, row);
  const delta = (hash(id, row + seed) - 0.5) * 0.20;
  const xx = frac(block);
  const left = xx < 0.5 ? xx - delta : xx - 1 - (hash(id + 1, row + seed) - 0.5) * 0.20;
  const stone = xx < 0.5 && left < 0 ? id - 1 : xx >= 0.5 && left > 0 ? id + 1 : id;
  const dx = abs(left) * w * ppm, y = frac(v / h) * h * ppm, dy = min(y, h * ppm - y);
  const corner = dx + dy;
  const joint = min(dx, dy, corner - 0.72 - 0.85 * tint);
  const variation = hash(stone + seed, row);
  // Subtle pixel-dappled stone texture inside each weathered paver (eliminates flat pastel tiles!)
  const dapple = (grain > 0.78 ? 8 : grain < 0.18 ? -9 : (grain > 0.55 ? 3 : -3));
  let shade = bias + dapple;
  if (joint < 0.96) {
    if (grain < 0.10) return ink(i, moss, variation, -8);
    return ink(i, trim, variation, -15 + bias * 0.25);
  }
  if (joint < 1.95) shade += y < h * ppm * 0.5 && grain > 0.22 ? 12 : -10;
  ink(i, palette, variation, shade);
}

// Signed distance to an axis-aligned rectangle [x0..x1, z0..z1] (negative inside)
function sdBox(x, z, x0, x1, z0, z1) {
  const cx = 0.5 * (x0 + x1), cz = 0.5 * (z0 + z1);
  const hx = 0.5 * (x1 - x0), hz = 0.5 * (z1 - z0);
  const dx = abs(x - cx) - hx, dz = abs(z - cz) - hz;
  return hypot(max(dx, 0), max(dz, 0)) + min(max(dx, dz), 0);
}

// Anchors around shop fronts, stalls & building aprons for compacted warm earth under-skirts
const apronBoxes = [
  [-18.8, 28.5, 25.4, 39.2], // Full town corridor compacted earth apron
  [-18.4, -2.5, 20.0, 26.2], // NW rear cottages lane
  [ 16.5, 28.5, 19.0, 26.2], // NE rear cottages lane
];

function paint(i, x, z) {
  if (x < -19.5 || x > 29.5 || z < 17.5 || z > 39.32) return;

  const tx = x - 3.40, tz = z - 33.40; // Century Camphor Tree dead-centered in Town Square & South Gate axis (3.40, 33.40)
  const treeRad = max(abs(tx), abs(tz), 0.707107 * (abs(tx) + abs(tz)));
  const grain = hash(floor(x * 14 + z * 6), floor(z * 26 - x * 3));
  const wear = (grain - 0.5) * 0.09 + sin(x * 5.8 + z * 7.2) * 0.045 + sin(z * 13.0 - x * 4.5) * 0.038;
  const sun = 2.2 * sin(0.68 * x + z * 0.92) + 3.2 * cos(z * 1.55 - x * 1.05);

  // 1. Two crisp fan-set stone courses encircling the octagonal Camphor Tree curb
  if (treeRad < 1.98) {
    const angle = Math.atan2(tz, tx) / (PI * 2) + 0.5;
    const row = treeRad < 1.70 ? 0 : 1;
    return course(i, angle * 11, treeRad - 1.42, 11 / (row ? 32 : 28), 0.27, trim, 11, grain, 3);
  }

  // 2. Inn Front Threshold Dressed Flagstones (paired broad slabs running straight from Inn door Z=28.0..30.1)
  if (x >= 11.20 && x <= 14.00 && z >= 28.05 && z <= 30.15) {
    const u = x - 12.60;
    const v = z - 28.05;
    const slabD = 0.48;
    const row = floor(v / slabD);
    const center = (hash(11, row) - 0.5) * 0.36;
    const along = frac(v / slabD);
    const end = abs(u - center) < 0.015 || abs(u) > 1.35 || along < 0.048;
    if (end && grain < 0.08) return ink(i, moss, hash(19, row), -4);
    const tex = grain > 0.82 ? 4 : grain < 0.14 ? -4 : 0;
    return ink(i, inn, hash(u < center ? 12 : 13, row), end ? -22 : (along < 0.09 ? 8 : along > 0.93 ? -6 : 0) + sun + tex);
  }

  // 3. Unified Orthogonal Ancient-Town Bluestone Network (Main Street + Plaza + Archway Ave + Inn Porch + South Gate)
  const dMain   = sdBox(x, z, -18.2, 27.6, 29.6, 36.8); // 7.2m wide Grand East-West Main Street!
  const dPlaza  = sdBox(x, z,  -2.6, 17.0, 28.2, 37.8); // Expansive Central Camphor & Inn Plaza!
  const dNorth  = sdBox(x, z,  -1.1,  3.9, 21.6, 28.6); // North Archway & Mountain Stairs Avenue!
  const dSouth  = sdBox(x, z,   0.4,  6.6, 36.4, 39.25); // South Town Gate Avenue stopping flush at terrace stair lip!
  const dInnPad = sdBox(x, z,   8.2, 17.2, 27.9, 30.4); // Inn front bluestone veranda apron!
  const dShedLane = sdBox(x, z, 17.0, 20.4, 27.2, 30.0); // Woodshed & East alley stone pad!

  const dPaved = min(dMain, dPlaza, dNorth, dSouth, dInnPad, dShedLane);

  // Soft natural erosion ONLY at the far East/West/South exits where the town meets the countryside
  let erosion = 0;
  if (x < -15.0) erosion = max(erosion, clamp((-15.0 - x) / 3.4));
  if (x >  24.2) erosion = max(erosion, clamp((x - 24.2) / 3.6));
  if (z >  41.0) erosion = max(erosion, clamp((z - 41.0) / 3.4));
  const intact = erosion === 0 || hash(floor(x * 2.8), floor(z * 2.8)) > erosion;

  if (dPaved + wear * 0.45 < 0 && intact) {
    // Crisp dressed curb border stones along street/plaza edges (gives true ancient-town architecture!)
    const onCurb = dPaved > -0.34 && erosion < 0.25;
    if (onCurb) {
      // Align curb blocks cleanly along whichever axis the edge runs
      const nearHoriz = abs(z - 29.6) < 0.40 || abs(z - 36.8) < 0.40 || abs(z - 37.8) < 0.40 || abs(z - 28.2) < 0.40;
      if (nearHoriz) {
        return course(i, x, z, 0.56, 0.34, trim, 9 + sun, grain, 21);
      }
      return course(i, z, x, 0.56, 0.34, trim, 9 + sun, grain, 22);
    }
    // North & South avenues use vertically running flagstones; Main Street & Plaza use horizontal running courses
    if (dNorth < 0 && z < 28.2) {
      return course(i, x, z, 0.44, 0.28, stones, 3 + sun, grain, 17);
    }
    if (dSouth < 0 && z > 37.6) {
      return course(i, x, z, 0.48, 0.30, stones, 2 + sun, grain, 19);
    }
    // Main East-West Street & Central Plaza: broad, calm, razor-sharp axis-aligned ancient town flagstones!
    return course(i, x, z, 0.52, 0.28, stones, sun, grain, 7);
  }

  // 4. Compacted warm village earth, pebbles & moss along building skirts, alleys & exits
  let edge = dPaved - 1.15;
  for (const [ax0, ax1, az0, az1] of apronBoxes) {
    edge = min(edge, sdBox(x, z, ax0, ax1, az0, az1));
  }
  if (edge > 0.72) return;
  const patch = sin(x * 4.5 + sin(z * 2.8)) + sin(z * 5.2 - x * 2.2);
  const cover = clamp(0.58 - edge * 1.18 + patch * 0.20 + wear * 1.4);
  if (cover <= 0) return;

  const dirt = hash(floor(x * 3), floor(z * 5));
  const jitter = hash(floor(x * 17), floor(z * 26));
  const s = floor(x * 5), t = floor(z * 6);
  const pebble = hash(s, t), px = frac(x * 5) - 0.52, py = frac(z * 6) - 0.5;
  const rim = abs(px) + abs(py) * 1.16 + 0.26 * max(abs(px), abs(py));
  if (pebble < 0.20 + 0.50 * clamp(1 - dPaved * 1.6) * (1 - 0.65 * erosion) && rim < 0.30 + 0.32 * hash(s + 21, t)) {
    ink(i, earth, hash(s, t + 11), py < -0.17 ? 20 : py > 0.18 ? -20 : 5, cover);
  } else if (patch > 1.08 && jitter > 0.42 && dPaved > 0.18) {
    ink(i, moss, jitter, grain > 0.73 ? 17 : 0, cover * 0.82);
  } else {
    ink(i, earth, 0.13, (dirt - 0.5) * 10 + (grain - 0.5) * 6 + patch * 3, cover * 0.80);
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
  new URL('../assets/textures/pixel/market_paving.png', import.meta.url),
  Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', header), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))])
);
console.log(`PAINTED_TOWN_V2_PAVING ${W}x${H} covering X=[${worldX0}..${worldX0 + worldW}] Z=[${worldZ0}..${worldZ0 + worldH}]`);
