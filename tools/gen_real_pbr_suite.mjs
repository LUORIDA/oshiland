import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

const OUT = 'd:/project/XianxiaHD2D/assets/textures';
fs.mkdirSync(OUT, { recursive: true });

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length, 0);
  const tb = Buffer.from(type, 'ascii');
  const cb = Buffer.alloc(4); cb.writeUInt32BE(crc32(Buffer.concat([tb, data])), 0);
  return Buffer.concat([len, tb, data, cb]);
}
function writePNG(fname, w, h, rgba) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  const raw = Buffer.alloc(h * (1 + w * 4));
  for (let y = 0; y < h; y++) {
    raw[y * (1 + w * 4)] = 0;
    rgba.copy(raw, y * (1 + w * 4) + 1, y * w * 4, (y + 1) * w * 4);
  }
  const idat = zlib.deflateSync(raw, { level: 6 });
  fs.writeFileSync(path.join(OUT, fname), Buffer.concat([sig, chunk('IHDR', ihdr), chunk('IDAT', idat), chunk('IEND', Buffer.alloc(0))]));
}

function hash2(x, y, seed = 1337) {
  let h = (Math.imul(x, 374761393) + Math.imul(y, 668265263) + Math.imul(seed, 1442695041)) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
function tileNoise(u, v, px, py, seed) {
  const x = ((u % 1) + 1) % 1 * px;
  const y = ((v % 1) + 1) % 1 * py;
  const x0 = Math.floor(x), y0 = Math.floor(y);
  const fx = x - x0, fy = y - y0;
  const sx = fx * fx * fx * (fx * (fx * 6 - 15) + 10);
  const sy = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
  const ix0 = x0 % px, iy0 = y0 % py;
  const ix1 = (ix0 + 1) % px, iy1 = (iy0 + 1) % py;
  const a = hash2(ix0, iy0, seed), b = hash2(ix1, iy0, seed);
  const c = hash2(ix0, iy1, seed), d = hash2(ix1, iy1, seed);
  return (a * (1 - sx) + b * sx) * (1 - sy) + (c * (1 - sx) + d * sx) * sy;
}
function fbm(u, v, px, py, octs, seed) {
  let s = 0, a = 0.5, norm = 0;
  for (let i = 0; i < octs; i++) {
    s += tileNoise(u, v, px << i, py << i, seed + i * 101) * a;
    norm += a; a *= 0.5;
  }
  return s / norm;
}
function clamp(v, lo = 0, hi = 1) { return v < lo ? lo : (v > hi ? hi : v); }

function makeNormal(hmap, w, h, strength) {
  const out = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) {
    const ym = (y - 1 + h) % h, yp = (y + 1) % h;
    for (let x = 0; x < w; x++) {
      const xm = (x - 1 + w) % w, xp = (x + 1) % w;
      const dx = (hmap[y * w + xp] - hmap[y * w + xm]) * strength;
      const dy = (hmap[yp * w + x] - hmap[ym * w + x]) * strength;
      let nx = -dx, ny = -dy, nz = 1.0;
      const l = Math.hypot(nx, ny, nz);
      nx /= l; ny /= l; nz /= l;
      const i = (y * w + x) * 4;
      out[i] = Math.round((nx * 0.5 + 0.5) * 255);
      out[i + 1] = Math.round((ny * 0.5 + 0.5) * 255);
      out[i + 2] = Math.round((nz * 0.5 + 0.5) * 255);
      out[i + 3] = 255;
    }
  }
  return out;
}

// =========================================================================
// 1. REAL ANCIENT CHINESE COURTYARD RECTANGULAR FLAGSTONE PAVERS (NO GREEN HONEYCOMB!)
// =========================================================================
function genCourtyardPavers() {
  const S = 512;
  const alb = Buffer.alloc(S * S * 4);
  const rgh = Buffer.alloc(S * S * 4);
  const hm  = new Float32Array(S * S);

  const rows = 8;
  for (let y = 0; y < S; y++) {
    const v = y / S;
    for (let x = 0; x < S; x++) {
      const u = x / S;
      // Subtle chipped edge warp
      const wu = u + (fbm(u, v, 12, 12, 3, 11) - 0.5) * 0.008;
      const wv = v + (fbm(u, v, 12, 12, 3, 23) - 0.5) * 0.008;

      const gy = ((wv % 1) + 1) % 1 * rows;
      const rowIdx = Math.floor(gy);
      const fy = gy - rowIdx;

      // Running-bond alternating slab widths (4 slabs per row, staggered by 0.5 + subtle per-row jitter)
      const cols = (rowIdx % 2 === 0) ? 4 : 5;
      const rowOff = (rowIdx % 2 === 0) ? 0.0 : 0.37;
      const gx = (((wu + rowOff) % 1) + 1) % 1 * cols;
      const colIdx = Math.floor(gx);
      const fx = gx - colIdx;

      const edgeX = Math.min(fx, 1 - fx) * (rows / cols);
      const edgeY = Math.min(fy, 1 - fy);
      const dEdge = Math.min(edgeX, edgeY);

      const seam = 1.0 - clamp((dEdge - 0.022) / 0.024, 0, 1);
      const bevel = clamp((dEdge - 0.020) / 0.075, 0, 1);

      const slabTone = hash2(colIdx, rowIdx, 77);
      const grain = fbm(u, v, 16, 16, 4, 131);
      const micro = fbm(u, v, 48, 48, 3, 197);
      const warmDust = fbm(u, v, 6, 6, 3, 251);
      const mossMask = clamp((seam * 1.15 - 0.35) * (fbm(u, v, 10, 10, 3, 311) * 1.5 - 0.25), 0, 0.72);

      hm[y * S + x] = clamp((1.0 - seam) * (0.62 + slabTone * 0.14 + (grain - 0.5) * 0.16 + (micro - 0.5) * 0.06) * bevel, 0, 1);

      // Authentic warm weathered grey-ochre bluestone (like chatgpt_map_v1.png!)
      const tv = 0.80 + slabTone * 0.28 + (grain - 0.5) * 0.22 + (micro - 0.5) * 0.08;
      let r = 136 * tv + (warmDust - 0.5) * 24;
      let g = 132 * tv + (warmDust - 0.5) * 18;
      let b = 120 * tv + (warmDust - 0.5) * 10;

      // Dark stone mortar crevice
      r = r * (1 - seam * 0.78) + 34 * (seam * 0.78);
      g = g * (1 - seam * 0.78) + 36 * (seam * 0.78);
      b = b * (1 - seam * 0.78) + 32 * (seam * 0.78);

      // Restrained natural dark olive moss ONLY tucked in deep cracks
      r = r * (1 - mossMask) + 52 * mossMask;
      g = g * (1 - mossMask) + 86 * mossMask;
      b = b * (1 - mossMask) + 42 * mossMask;

      const idx = (y * S + x) * 4;
      alb[idx] = clamp(Math.round(r), 0, 255);
      alb[idx + 1] = clamp(Math.round(g), 0, 255);
      alb[idx + 2] = clamp(Math.round(b), 0, 255);
      alb[idx + 3] = 255;

      const rv = Math.round(clamp(0.68 + seam * 0.26 + mossMask * 0.22 + (micro - 0.5) * 0.14, 0.4, 0.98) * 255);
      rgh[idx] = rv; rgh[idx + 1] = rv; rgh[idx + 2] = rv; rgh[idx + 3] = 255;
    }
  }
  writePNG('courtyard_pavers_albedo.png', S, S, alb);
  writePNG('courtyard_pavers_normal.png', S, S, makeNormal(hm, S, S, 8.5));
  writePNG('courtyard_pavers_roughness.png', S, S, rgh);
}

// =========================================================================
// 2. CLEAN CARVED WEATHRED LIMESTONE / ASHLAR (For Balustrades, Pillars & Stairs - ZERO GREEN SCALES!)
// =========================================================================
function genCarvedStone() {
  const S = 512;
  const alb = Buffer.alloc(S * S * 4);
  const hm  = new Float32Array(S * S);

  for (let y = 0; y < S; y++) {
    const v = y / S;
    for (let x = 0; x < S; x++) {
      const u = x / S;
      const macro = fbm(u, v, 5, 5, 4, 401);
      const grain = fbm(u, v, 24, 24, 4, 419);
      const chisel = fbm(u, v, 48, 12, 2, 439);
      const stain = clamp((macro - 0.54) * 2.2, 0, 0.45);

      hm[y * S + x] = clamp(0.5 + (grain - 0.5) * 0.25 + (chisel - 0.5) * 0.12, 0, 1);

      const base = 0.86 + (grain - 0.5) * 0.16 + (chisel - 0.5) * 0.06;
      let r = 166 * base - stain * 42;
      let g = 162 * base - stain * 38;
      let b = 152 * base - stain * 36;

      const idx = (y * S + x) * 4;
      alb[idx] = clamp(Math.round(r), 0, 255);
      alb[idx + 1] = clamp(Math.round(g), 0, 255);
      alb[idx + 2] = clamp(Math.round(b), 0, 255);
      alb[idx + 3] = 255;
    }
  }
  writePNG('carved_stone_albedo.png', S, S, alb);
  writePNG('carved_stone_normal.png', S, S, makeNormal(hm, S, S, 4.5));
}

// =========================================================================
// 3. DRAMATIC STRATIFIED MOUNTAIN CLIFF ROCK (For Sheer Cliffs & Boulders!)
// =========================================================================
function genCliffRock() {
  const S = 512;
  const alb = Buffer.alloc(S * S * 4);
  const hm  = new Float32Array(S * S);

  for (let y = 0; y < S; y++) {
    const v = y / S;
    for (let x = 0; x < S; x++) {
      const u = x / S;
      // Natural Huangshan stratified cliff rock (no contour squiggle loops!)
      const warp = (fbm(u, v, 4, 4, 3, 503) - 0.5) * 0.14;
      const strata = fbm(u, v + warp, 3, 12, 4, 521);
      const blocks = fbm(u * 1.0, v * 1.0, 8, 8, 4, 541);
      const fine = fbm(u, v, 32, 32, 3, 563);
      const ledge = Math.sin((v + warp * 0.7) * Math.PI * 10.0) * 0.5 + 0.5;

      const hVal = clamp(strata * 0.42 + blocks * 0.34 + ledge * 0.14 + fine * 0.14, 0, 1);
      hm[y * S + x] = hVal;

      const vTone = 0.46 + strata * 0.38 + blocks * 0.24 + (fine - 0.5) * 0.14;
      const warm = clamp((blocks - 0.52) * 2.5, 0, 0.35);
      let r = (108 + warm * 45) * vTone;
      let g = (106 + warm * 28) * vTone;
      let b = (102 + warm * 6)  * vTone;

      const idx = (y * S + x) * 4;
      alb[idx] = clamp(Math.round(r), 0, 255);
      alb[idx + 1] = clamp(Math.round(g), 0, 255);
      alb[idx + 2] = clamp(Math.round(b), 0, 255);
      alb[idx + 3] = 255;
    }
  }
  writePNG('cliff_rock_albedo.png', S, S, alb);
  writePNG('cliff_rock_normal.png', S, S, makeNormal(hm, S, S, 11.0));
}

// =========================================================================
// 4. DEEP FISSURED ANCIENT TREE BARK (For Real Sculpted Maple & Huangshan Pine Trunks!)
// =========================================================================
function genBark() {
  const S = 512;
  const alb = Buffer.alloc(S * S * 4);
  const hm  = new Float32Array(S * S);

  for (let y = 0; y < S; y++) {
    const v = y / S;
    for (let x = 0; x < S; x++) {
      const u = x / S;
      const warpU = u + (fbm(u, v, 6, 4, 3, 607) - 0.5) * 0.06;
      // Vertical bark ridges (high X frequency, low Y frequency!)
      const furrow = 1.0 - Math.abs(fbm(warpU, v, 18, 4, 4, 619) - 0.5) * 2.0;
      const plate = Math.pow(clamp(furrow, 0, 1), 1.4);
      const cross = fbm(u, v, 24, 16, 3, 641);
      const lichen = clamp((fbm(u, v, 8, 8, 3, 659) - 0.66) * 4.0, 0, 0.42);

      hm[y * S + x] = clamp(plate * 0.72 + cross * 0.28, 0, 1);

      let r = 34 + plate * 56 + cross * 16;
      let g = 26 + plate * 42 + cross * 12;
      let b = 20 + plate * 30 + cross * 10;

      // Subtle sage-olive mountain lichen on ancient pine/maple bark
      r = r * (1 - lichen) + 66 * lichen;
      g = g * (1 - lichen) + 84 * lichen;
      b = b * (1 - lichen) + 52 * lichen;

      const idx = (y * S + x) * 4;
      alb[idx] = clamp(Math.round(r), 0, 255);
      alb[idx + 1] = clamp(Math.round(g), 0, 255);
      alb[idx + 2] = clamp(Math.round(b), 0, 255);
      alb[idx + 3] = 255;
    }
  }
  writePNG('bark_fissured_albedo.png', S, S, alb);
  writePNG('bark_fissured_normal.png', S, S, makeNormal(hm, S, S, 10.5));
}

genCourtyardPavers();
genCarvedStone();
genCliffRock();
genBark();
console.log('Generated all 4 distinct realistic PBR texture suites!');
