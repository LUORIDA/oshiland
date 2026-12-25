// Bespoke color-matched 16-bit pixel textures directly sampled from south_suburb_concept.png
// and our 4 Google Flow 4-view orthographic blueprints!
// Outputs under assets/textures/pixel/:
//   - ws_bridge_limestone.png  (256x256 irregular weathered grey ashlar, 40 px/m, olive moss seams)
//   - ws_stele_carved.png      (128x256 carved cloud-scroll border + vertical calligraphy waymarker face)
//   - ws_weathered_timber.png  (256x256 warm honey-tan drifted oak planks — NEVER dark chocolate!)
//   - ws_slate_roof_clean.png  (256x256 crisp cool charcoal-slate clay pan tiles, ZERO green blotches!)
//   - ws_bamboo_awning.png     (128x128 fine woven dark charcoal-brown boat cane canopy)
//   - ws_burlap_sack.png       (128x128 woven golden-hemp burlap grain sack)
// Run: node blender_assets/build_south_textures.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';

const DIR = new URL('../assets/textures/pixel/', import.meta.url);
const { floor, abs, sin, cos, min, max } = Math;
const clamp = (v, lo = 0, hi = 255) => max(lo, min(hi, floor(v)));

function hash(x, y, s = 0) {
  let n = Math.imul(x + s * 17, 73856093) ^ Math.imul(y + s * 31, 19349663) ^ Math.imul(s + 1, 83492791);
  n = Math.imul(n ^ (n >>> 16), 0x7feb352d);
  n = Math.imul(n ^ (n >>> 15), 0x846ca68b);
  return ((n ^ (n >>> 16)) >>> 0) / 4294967296;
}

function saveRGB(filename, w, h, rgb) {
  const raw = Buffer.alloc(h * (w * 3 + 1));
  for (let y = 0; y < h; y++) {
    raw[y * (w * 3 + 1)] = 0;
    for (let x = 0; x < w * 3; x++) raw[y * (w * 3 + 1) + 1 + x] = rgb[y * w * 3 + x];
  }
  const uint = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; };
  const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]); return Buffer.concat([uint(d.length), b, uint(crc32(b))]); };
  const ihdr = Buffer.concat([uint(w), uint(h), Buffer.from([8, 2, 0, 0, 0])]);
  writeFileSync(
    new URL(filename, DIR),
    Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))])
  );
  console.log(`SAVED_TEX: ${filename} (${w}x${h})`);
}

function saveRGBA(filename, w, h, rgba) {
  const raw = Buffer.alloc(h * (w * 4 + 1));
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    for (let x = 0; x < w * 4; x++) raw[y * (w * 4 + 1) + 1 + x] = rgba[y * w * 4 + x];
  }
  const uint = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; };
  const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]); return Buffer.concat([uint(d.length), b, uint(crc32(b))]); };
  const ihdr = Buffer.concat([uint(w), uint(h), Buffer.from([8, 6, 0, 0, 0])]);
  writeFileSync(
    new URL(filename, DIR),
    Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', ihdr), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))])
  );
  console.log(`SAVED_TEX_RGBA: ${filename} (${w}x${h})`);
}

function setPx(buf, w, x, y, r, g, b) {
  const i = (y * w + x) * 3;
  buf[i] = clamp(r); buf[i + 1] = clamp(g); buf[i + 2] = clamp(b);
}

// =========================================================================
// 1. ws_bridge_limestone.png (256x256) — Irregular weathered grey ashlar (16-bit, 40 px/m)
//    Mapped with UV scale 0.15625: one tile = 6.4 m; 8 x 20 staggered cells = ~0.8 m x 0.32 m blocks.
//    Palette sampled from the south_suburb_concept.png retaining wall; no per-pixel noise.
// =========================================================================
{
  const W = 256, H = 256;
  const buf = new Uint8Array(W * H * 3);
  const cols = 6, rows = 16;
  const seeds = [];
  const stonePal = [
    [116, 110, 96], [128, 121, 105], [139, 132, 114], [148, 140, 121],
    [157, 148, 128], [167, 158, 137], [142, 130, 106], [123, 126, 122],
  ];
  const mortar = [63, 59, 50];
  const mortarDeep = [47, 44, 37];
  const mossPal = [[86, 96, 58], [97, 104, 64], [75, 84, 51]];
  for (let j = 0; j < rows; j++) {
    for (let i = 0; i < cols; i++) {
      const stagger = (j & 1) ? 0.5 : 0.0;
      const sx = ((i + stagger + (hash(i, j, 201) - 0.5) * 0.30) / cols) * W;
      const sy = ((j + (hash(i, j, 207) - 0.5) * 0.45) / rows) * H;
      seeds.push({ x: sx, y: sy, tone: hash(i, j, 211), warm: hash(i, j, 223), bright: hash(i, j, 227) });
    }
  }
  const wrap = (v, n) => v - Math.round(v / n) * n;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      let d1 = 1e12, d2 = 1e12, s1 = null, dx1 = 0, dy1 = 0;
      for (let k = 0; k < seeds.length; k++) {
        const s = seeds[k];
        const dx = wrap(x - s.x, W), dy = wrap(y - s.y, H);
        const d = dx * dx + dy * dy;
        if (d < d1) { d2 = d1; d1 = d; s1 = s; dx1 = dx; dy1 = dy; }
        else if (d < d2) { d2 = d; }
      }
      const edge = (Math.sqrt(d2) - Math.sqrt(d1)) * 0.5; // pixel distance to the nearest joint
      const u = x / W, v = y / H;
      const mossZone = 0.5
        + 0.25 * Math.sin(u * Math.PI * 6 + 0.7)
        + 0.22 * Math.cos(v * Math.PI * 4 - 0.4)
        + 0.10 * Math.sin((u * 5 - v * 3) * Math.PI * 2 + 1.3);
      let r, g, b;
      if (edge < 1.25) {
        if (mossZone > 0.72 && hash(x >> 1, y >> 1, 251) > 0.55) {
          const m = mossPal[(x + y) & 1]; r = m[0]; g = m[1]; b = m[2];
        } else {
          const d = hash(x, y, 263) > 0.80 ? mortarDeep : mortar; r = d[0]; g = d[1]; b = d[2];
        }
      } else {
        let base = stonePal[Math.min(stonePal.length - 1, Math.floor(s1.tone * stonePal.length))];
        if (s1.warm > 0.74) base = [base[0] + 10, base[1] + 5, base[2] - 4];
        else if (s1.warm < 0.22) base = [base[0] - 4, base[1] + 1, base[2] + 8];
        const mottle = (hash(x >> 2, y >> 2, 271) - 0.5) * 12 + (s1.bright - 0.5) * 12;
        r = base[0] + mottle; g = base[1] + mottle; b = base[2] + mottle * 0.85;
        if (edge < 3.0) {
          const lit = (dy1 < 0) || (dx1 < 0);
          const sh = lit ? 14 : -20;
          r += sh; g += sh; b += sh * 0.9;
        }
        if (edge < 2.2 && hash(x >> 1, y >> 1, 281) > 0.86) { r = 89; g = 80; b = 65; }
        if (edge < 3.6 && mossZone > 0.64 && hash(x >> 1, y >> 1, 293) > 0.55) {
          const m = mossPal[(x + y * 3) % 3]; r = m[0]; g = m[1]; b = m[2];
        }
      }
      setPx(buf, W, x, y, r, g, b);
    }
  }
  // A few thin wrapped hairline cracks along stone faces.
  for (let k = 0; k < 7; k++) {
    const px = Math.floor(hash(k, 1, 301) * W), py = Math.floor(hash(k, 2, 305) * H);
    const len = 8 + Math.floor(hash(k, 3, 307) * 14);
    for (let t = 0; t < len; t++) {
      const x = ((px + t) % W + W) % W;
      const y = ((py + Math.round(Math.sin(t * 0.8 + k) * 1.2)) % H + H) % H;
      setPx(buf, W, x, y, mortarDeep[0], mortarDeep[1], mortarDeep[2]);
    }
  }
  saveRGB('ws_bridge_limestone.png', W, H, buf);
  console.log('DONE ws_bridge_limestone.png (256x256 irregular weathered ashlar @ 40 px/m)');
}

// 2. ws_stele_carved.png (128x256) — Carved Waymarker Stele Front Face
//    Matched directly to triview_arch_bridge.png bottom-left stele!
// =========================================================================
{
  const W = 128, H = 256;
  const buf = new Uint8Array(W * H * 3);
  for (let y = 0; y < H; y++) {
    const py = y >> 1;
    for (let x = 0; x < W; x++) {
      const px = x >> 1;
      const g1 = hash(px, py, 71);
      const g2 = hash(px >> 1, py >> 1, 79);
      let r = 186 + (g1 - 0.5) * 16 + (g2 - 0.5) * 14;
      let g = 183 + (g1 - 0.5) * 15 + (g2 - 0.5) * 13;
      let b = 169 + (g1 - 0.5) * 14 + (g2 - 0.5) * 12;

      // Outer carved frame border (x in [10..118], y in [22..234])
      const inOuter = (x >= 12 && x < 116 && y >= 24 && y < 236);
      const inInner = (x >= 24 && x < 104 && y >= 58 && y < 224);
      const onOuterBevel = inOuter && (x < 18 || x >= 110 || y < 30 || y >= 230);
      const onInnerGroove = (x >= 20 && x < 108 && y >= 54 && y < 228) && !inInner;

      if (onOuterBevel) { r += 16; g += 15; b += 12; }
      if (onInnerGroove) { r -= 42; g -= 40; b -= 36; }
      if (inInner) { r -= 10; g -= 10; b -= 9; }

      // Ornate cloud-scroll header relief (y in [28..52])
      if (x >= 24 && x < 104 && y >= 30 && y < 50) {
        const wave = sin((x - 64) * 0.24) * cos((y - 40) * 0.35);
        if (wave > 0.25) { r += 20; g += 19; b += 14; }
        else if (wave < -0.25) { r -= 26; g -= 25; b -= 22; }
      }

      // Mossy weathering near lower base & top corners
      const mossP = hash(px >> 2, py >> 2, 93);
      if ((y > 195 && mossP > 0.45) || (y < 42 && (x < 28 || x > 100) && mossP > 0.55)) {
        const m = y > 215 ? 0.58 : 0.38;
        r = r * (1 - m) + 92 * m;
        g = g * (1 - m) + 116 * m;
        b = b * (1 - m) + 56 * m;
      }
      setPx(buf, W, x, y, r, g, b);
    }
  }
  // Crisp engraved vertical calligraphy glyphs ("青 岚 南 渡" stylized pixel strokes centered at x=64!)
  const glyphs = [
    // 青
    [[48,74,32,4],[52,82,24,4],[46,90,36,4],[62,68,4,24],[52,96,24,4],[52,96,4,20],[72,96,4,20],[56,104,16,4],[56,112,16,4]],
    // 岚
    [[62,124,4,10],[48,128,4,8],[76,128,4,8],[48,134,32,4],[50,142,28,4],[50,142,4,22],[74,142,4,20],[58,148,12,4],[62,146,4,16]],
    // 南
    [[46,174,36,4],[62,168,4,14],[48,184,32,4],[48,184,4,24],[76,184,4,24],[56,192,16,4],[62,190,4,18],[54,200,20,4]],
  ];
  for (const g of glyphs) {
    for (const [gx, gy, gw, gh] of g) {
      for (let yy = gy; yy < gy + gh; yy++) {
        for (let xx = gx; xx < gx + gw; xx++) {
          setPx(buf, W, xx, yy, 76, 75, 68);
          if (xx + 2 < W) setPx(buf, W, xx + 2, yy + 1, 204, 200, 186); // tiny sunlit carved chisel highlight!
        }
      }
    }
  }
  saveRGB('ws_stele_carved.png', W, H, buf);
}

// =========================================================================
// 3. ws_weathered_timber.png (256x256) — Warm Sunlit Honey-Oak Weathered Wood Planks (#B08D60)
//    Directly matched to triview_pier_boat.png & triview_waterwheel_mill.png!
// =========================================================================
{
  const W = 256, H = 256;
  const buf = new Uint8Array(W * H * 3);
  const plankH = 32; // 8 horizontal weathered planks across tile
  for (let y = 0; y < H; y++) {
    const py = y >> 1;
    const row = floor(y / plankH);
    const ly = y % plankH;
    const rowTint = hash(row, 3, 101);
    const buttX = floor(hash(row, 9, 107) * 180) + 36;
    for (let x = 0; x < W; x++) {
      const px = x >> 1;
      const seg = x < buttX ? 0 : 1;
      const st = hash(row, seg, 113);
      // Long horizontal sunlit wood grain streaks
      const streak = sin((py + row * 7) * 0.72 + sin(px * 0.08 + st * 6.28) * 1.4) * 0.5 + 0.5;
      const fine = hash(px, py, 127);

      // Rich warm golden honey-oak (#A58052 .. #C9A576) — bright & natural in AgX sunlight!
      let r = 176 + (rowTint - 0.5) * 26 + (st - 0.5) * 16 + (streak - 0.5) * 22 + (fine - 0.5) * 10;
      let g = 138 + (rowTint - 0.5) * 22 + (st - 0.5) * 14 + (streak - 0.5) * 18 + (fine - 0.5) * 8;
      let b =  94 + (rowTint - 0.5) * 16 + (st - 0.5) * 10 + (streak - 0.5) * 13 + (fine - 0.5) * 7;

      // Crisp upper plank chamfer highlight & lower drop shadow
      if (ly >= 2 && ly <= 4) { r += 18; g += 15; b += 11; }
      else if (ly >= plankH - 3 && ly < plankH - 1) { r -= 22; g -= 18; b -= 14; }

      // Dark plank gap seam + vertical butt joint
      if (ly < 2 || abs(x - buttX) < 1) {
        r = 68; g = 48; b = 32;
      }
      setPx(buf, W, x, y, r, g, b);
    }
  }
  saveRGB('ws_weathered_timber.png', W, H, buf);
}

// =========================================================================
// 4. ws_slate_roof_clean.png (256x256) — Clean Cool Charcoal-Slate Chinese Pan Tiles
//    Directly matched to triview_pavilion.png & triview_waterwheel_mill.png (ZERO green blobs!)
// =========================================================================
{
  const W = 256, H = 256;
  const buf = new Uint8Array(W * H * 3);
  const colW = 16, rowH = 24;
  for (let y = 0; y < H; y++) {
    const py = y >> 1;
    const rId = floor(y / rowH);
    const ly = y % rowH;
    for (let x = 0; x < W; x++) {
      const px = x >> 1;
      const cId = floor(x / colW);
      const lx = x % colW;
      const tileVar = hash(cId, rId, 211);
      const grain = hash(px, py, 223);

      // Cylindrical pan-and-barrel shading across each 16px tile column (convex barrel rib + concave pan trough!)
      const u = lx / colW;
      let shade = 0.0;
      if (u < 0.25) shade = -0.35 + (u / 0.25) * 0.55;       // left shadow valley
      else if (u < 0.62) shade = 0.20 + sin(((u - 0.25) / 0.37) * Math.PI) * 0.38; // sunlit barrel crown!
      else shade = 0.15 - ((u - 0.62) / 0.38) * 0.55;        // right roll-off into shadow trough

      // Crisp clean cool charcoal-slate palette (#2E343B shadow -> #545C66 mid -> #777F88 sunlit edge)
      let r = 74 + shade * 38 + (tileVar - 0.5) * 16 + (grain - 0.5) * 8;
      let g = 80 + shade * 40 + (tileVar - 0.5) * 16 + (grain - 0.5) * 8;
      let b = 88 + shade * 42 + (tileVar - 0.5) * 16 + (grain - 0.5) * 9;

      // Crisp horizontal overlapping tile eave drip lip every rowH pixels!
      if (ly < 2) { r -= 32; g -= 33; b -= 34; }
      else if (ly >= rowH - 3) { r += 20; g += 21; b += 22; }
      setPx(buf, W, x, y, r, g, b);
    }
  }
  saveRGB('ws_slate_roof_clean.png', W, H, buf);
}

// =========================================================================
// 5. ws_bamboo_awning.png (128x128) — Fine Woven Dark Charcoal-Brown Cane Awning (乌篷)
// =========================================================================
{
  const W = 128, H = 128;
  const buf = new Uint8Array(W * H * 3);
  for (let y = 0; y < H; y++) {
    const py = y >> 1;
    for (let x = 0; x < W; x++) {
      const px = x >> 1;
      const wx = px % 4, wy = py % 4;
      const over = ((px >> 2) + (py >> 2)) & 1;
      const weave = over ? (wx === 0 ? -12 : wy === 1 ? 10 : 0) : (wy === 0 ? -12 : wx === 1 ? 10 : 0);
      const n = (hash(px, py, 307) - 0.5) * 10;
      setPx(buf, W, x, y, 66 + weave + n, 60 + weave + n, 54 + weave + n);
    }
  }
  saveRGB('ws_bamboo_awning.png', W, H, buf);
}

// =========================================================================
// 6. ws_burlap_sack.png (128x128) — Warm Woven Golden-Hemp Grain Sack Burlap
// =========================================================================
{
  const W = 128, H = 128;
  const buf = new Uint8Array(W * H * 3);
  for (let y = 0; y < H; y++) {
    const py = y >> 1;
    for (let x = 0; x < W; x++) {
      const px = x >> 1;
      const thread = (((px + py) & 1) ? 7 : -7) + (((px % 3 === 0) || (py % 3 === 0)) ? -5 : 4);
      const n = (hash(px, py, 401) - 0.5) * 14;
      setPx(buf, W, x, y, 198 + thread + n, 168 + thread + n, 118 + thread + n);
    }
  }
  saveRGB('ws_burlap_sack.png', W, H, buf);
}

// =========================================================================
// 7. ws_meadow_tufts.png (96x24 RGBA — 4 crisp 24x24 16-bit 3D grass & wildflower tuft sprites!)
//    Matched directly to south_suburb_concept.png earthy olive-moss grass + golden tips + tiny wildflowers!
// =========================================================================
{
  const W = 96, H = 24;
  const rgba = new Uint8Array(W * H * 4);
  const put = (x, y, r, g, b, a = 255) => {
    if (x < 0 || x >= W || y < 0 || y >= H) return;
    const i = (y * W + x) * 4;
    rgba[i] = clamp(r); rgba[i + 1] = clamp(g); rgba[i + 2] = clamp(b); rgba[i + 3] = a;
  };
  const pal = [
    [34, 52, 22],   // deep grounded root shadow
    [56, 78, 30],   // earthy olive shadow
    [82, 108, 40],  // lush warm olive mid
    [114, 138, 52], // sunlit sage-olive
    [152, 166, 68], // warm sunlit grass tip
  ];
  const drawBlade = (ox, x0, len, bend, ciBase) => {
    for (let s = 0; s <= len; s++) {
      const t = s / Math.max(1, len);
      const bx = ox + Math.round(x0 + bend * t * t);
      const by = 23 - s;
      const ci = Math.min(4, Math.max(0, Math.floor(ciBase + t * 2.4)));
      const [r, g, b] = pal[ci];
      put(bx, by, r, g, b);
      if (t < 0.45 && len >= 10) {
        const [r2, g2, b2] = pal[Math.max(0, ci - 1)];
        put(bx + (bend >= 0 ? -1 : 1), by, r2, g2, b2);
      }
    }
  };
  // Variant 0 (x 0..23): Dense lush olive grass tuft
  [[4,11,-4,0],[7,14,-3,1],[10,16,-1,1],[12,18,0,2],[14,15,2,1],[17,13,4,1],[19,9,5,0],[9,9,-2,0],[15,10,3,0]].forEach(b => drawBlade(0, ...b));
  // Variant 1 (x 24..47): Tall windswept sunlit meadow sedge blades
  [[5,13,-5,0],[8,17,-3,1],[11,20,-1,2],[13,19,2,2],[16,15,4,1],[19,11,5,1],[10,12,0,0],[15,12,2,0]].forEach(b => drawBlade(24, ...b));
  // Variant 2 (x 48..71): Grass tuft dotted with tiny sunlit yellow & cream wildflowers!
  [[4,10,-4,0],[7,13,-2,1],[10,15,-1,1],[13,14,1,1],[16,13,3,1],[19,10,4,0],[11,11,0,0]].forEach(b => drawBlade(48, ...b));
  for (const [fx, fy, c] of [[54,9,[242,226,118]],[61,7,[248,244,218]],[66,10,[238,214,96]],[57,13,[248,244,218]]]) {
    put(fx, fy, c[0], c[1], c[2]); put(fx + 1, fy, c[0], c[1], c[2]); put(fx, fy + 1, c[0] - 25, c[1] - 25, c[2] - 20);
  }
  // Variant 3 (x 72..95): Low compact bushy clover/moss bank edge clump
  [[3,8,-3,0],[6,11,-2,1],[9,12,-1,1],[12,13,0,2],[15,12,2,1],[18,10,3,1],[20,7,4,0],[8,8,0,0],[14,9,1,0]].forEach(b => drawBlade(72, ...b));
  put(82, 11, 245, 240, 210); put(88, 12, 236, 214, 108);
  saveRGBA('ws_meadow_tufts.png', W, H, rgba);
}
