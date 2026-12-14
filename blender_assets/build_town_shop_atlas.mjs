// Native 16-bit Pixel Art Textures for Direction-2 Town Shops & Parapet (calibrated to Wandering Sword in-game values).
// Run with: node blender_assets/build_town_shop_atlas.mjs
// Outputs:
//   1. assets/textures/pixel/town_shop_atlas.png      (256x256, 4x4 grid of 64x64 bespoke pixel tiles)
//   2. assets/textures/pixel/parapet_shrub_sprig.png  (64x64 RGBA deep-forest pixel leaf bush + crisp daisies)
//   3. assets/textures/pixel/smithy_floor_pixel.png   (128x128 worn dark charcoal-brick & soot-earth workshop floor)
//   4. assets/textures/pixel/step_granite_pixel.png   (128x128 chiseled dark-slate granite step tread & shadow riser)
import { mkdirSync, writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';

const OUT_DIR = new URL('../assets/textures/pixel/', import.meta.url);
mkdirSync(OUT_DIR, { recursive: true });

const uint = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n >>> 0); return b; };
function chunk(type, bytes) {
  const data = Buffer.concat([Buffer.from(type), bytes]);
  return Buffer.concat([uint(bytes.length), data, uint(crc32(data))]);
}
function savePNG(name, w, h, rgba) {
  const stride = w * 4 + 1;
  const raw = Buffer.alloc(h * stride);
  for (let y = 0; y < h; y++) {
    raw[y * stride] = 0;
    rgba.copy(raw, y * stride + 1, y * w * 4, (y + 1) * w * 4);
  }
  const ihdr = Buffer.concat([uint(w), uint(h), Buffer.from([8, 6, 0, 0, 0])]);
  const png = Buffer.concat([
    Buffer.from('89504e470d0a1a0a', 'hex'),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
  writeFileSync(new URL(name + '.png', OUT_DIR), png);
  console.log(`[PIXEL_ATLAS] saved ${name}.png (${w}x${h}, ${png.length} bytes)`);
}

function hex(s) {
  const v = parseInt(s.replace('#', ''), 16);
  if (s.replace('#', '').length === 8) return [(v >>> 24) & 255, (v >>> 16) & 255, (v >>> 8) & 255, v & 255];
  return [(v >> 16) & 255, (v >> 8) & 255, v & 255, 255];
}

class Canvas {
  constructor(w, h) {
    this.w = w; this.h = h;
    this.buf = Buffer.alloc(w * h * 4);
    this.seed = 90210;
  }
  rand() { this.seed = (Math.imul(1664525, this.seed) + 1013904223) >>> 0; return this.seed / 4294967296; }
  roll(n) { return Math.floor(this.rand() * n); }
  set(x, y, c) {
    x = Math.floor(x); y = Math.floor(y);
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return;
    const o = (y * this.w + x) * 4;
    this.buf[o] = c[0]; this.buf[o + 1] = c[1]; this.buf[o + 2] = c[2]; this.buf[o + 3] = c[3];
  }
  get(x, y) {
    x = Math.floor(x); y = Math.floor(y);
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return [0, 0, 0, 0];
    const o = (y * this.w + x) * 4;
    return [this.buf[o], this.buf[o + 1], this.buf[o + 2], this.buf[o + 3]];
  }
  rect(x, y, w, h, c) {
    for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) this.set(x + i, y + j, c);
  }
  frame(x, y, w, h, c, t = 1) {
    this.rect(x, y, w, t, c); this.rect(x, y + h - t, w, t, c);
    this.rect(x, y, t, h, c); this.rect(x + w - t, y, t, h, c);
  }
  sprite(ox, oy, rows, map) {
    for (let j = 0; j < rows.length; j++) {
      const r = rows[j];
      for (let i = 0; i < r.length; i++) {
        const ch = r[i];
        if (ch !== '.' && map[ch]) this.set(ox + i, oy + j, map[ch]);
      }
    }
  }
  circle(cx, cy, r, c) {
    const r2 = r * r;
    for (let dy = -Math.ceil(r); dy <= Math.ceil(r); dy++) {
      for (let dx = -Math.ceil(r); dx <= Math.ceil(r); dx++) {
        if (dx * dx + dy * dy <= r2) this.set(cx + dx, cy + dy, c);
      }
    }
  }
}

// =========================================================================
// 1. TOWN SHOP 16-BIT PIXEL ART ATLAS (256x256 = 4x4 tiles of 64x64)
// =========================================================================
// Tile UV convention (Blender / Godot top-down):
//   col c in 0..3 -> u in [c/4 .. (c+1)/4]
//   row r in 0..3 -> top-down image y in [r*64 .. (r+1)*64]
//   (In Blender UV space V=1 is image top, V=0 is image bottom!)
const A = new Canvas(256, 256);
const INK = hex('#2c2430');
const WOOD_INK = hex('#3a2118');

function fillTileWeave(tx, ty, w, h, pal, foldDir = 'h', motifFn = null) {
  for (let j = 0; j < h; j++) {
    for (let i = 0; i < w; i++) {
      const f = foldDir === 'h'
        ? Math.sin((j / h) * Math.PI * 6.0) * 0.55 + Math.sin((i / w) * Math.PI * 4.0) * 0.25
        : Math.sin((i / w) * Math.PI * 6.0) * 0.55 + Math.sin((j / h) * Math.PI * 4.0) * 0.25;
      const weave = ((i + j) % 2 === 0 ? 0.16 : -0.16) + (j % 4 === 0 ? -0.12 : 0);
      let idx = Math.round(1.65 + f + weave);
      idx = Math.max(0, Math.min(pal.length - 1, idx));
      A.set(tx + i, ty + j, pal[idx]);
    }
  }
  if (motifFn) motifFn(tx, ty, w, h);
}

// --- Tile (0,0): Indigo White-Floral Batik Cloth (靛蓝印花布) ---
{
  const pal = [hex('#1f324d'), hex('#2c476b'), hex('#3d618c'), hex('#5680ad')];
  const cream = hex('#efe6cf'), pale = hex('#bcd1e0');
  const flower = [
    '..c..',
    '.cpc.',
    'cpipc',
    '.cpc.',
    '..c..',
  ];
  fillTileWeave(0, 0, 64, 64, pal, 'h', (tx, ty) => {
    for (let r = 0; r < 4; r++) {
      for (let c = 0; c < 4; c++) {
        const ox = tx + 5 + c * 16 + (r % 2) * 8;
        const oy = ty + 5 + r * 16;
        A.sprite(((ox - tx) % 60) + tx, oy, flower, { c: cream, p: pale, i: pal[0] });
        A.set(tx + ((c * 16 + 13) % 64), ty + ((r * 16 + 12) % 64), pale);
      }
    }
    // Crisp top/bottom stitched border trim
    for (let i = 0; i < 64; i++) {
      A.set(tx + i, ty + 2, (i % 4 < 2) ? cream : pal[0]);
      A.set(tx + i, ty + 61, (i % 4 < 2) ? cream : pal[0]);
    }
  });
}

// --- Tile (1,0): Crimson & Rose Brocade Cloth (朱红织锦布) ---
{
  const pal = [hex('#692329'), hex('#8e3336'), hex('#b54b47'), hex('#d67465')];
  const gold = hex('#f2cf88'), rose = hex('#f0b6a8');
  const diamond = [
    '...g...',
    '..grg..',
    '.grirg.',
    'grigirg',
    '.grirg.',
    '..grg..',
    '...g...',
  ];
  fillTileWeave(64, 0, 64, 64, pal, 'h', (tx, ty) => {
    for (let r = 0; r < 4; r++) {
      for (let c = 0; c < 4; c++) {
        const ox = tx + 4 + c * 16 + (r % 2) * 8;
        const oy = ty + 4 + r * 16;
        A.sprite(tx + ((ox - tx) % 58), oy, diamond, { g: gold, r: rose, i: pal[0] });
      }
    }
    // Subtle dark fold crease lines
    for (let i = 0; i < 64; i++) {
      A.set(tx + i, ty + 1, pal[0]);
      A.set(tx + i, ty + 32, pal[0]);
      A.set(tx + i, ty + 33, pal[3]);
    }
  });
}

// --- Tile (2,0): Top=Celadon Scroll Brocade, Bottom=Warm Flax Linen Stripe ---
{
  const cel = [hex('#3c5e56'), hex('#568074'), hex('#76a694'), hex('#a2ccb8')];
  const gold = hex('#ecd79e');
  fillTileWeave(128, 0, 64, 32, cel, 'h', (tx, ty) => {
    for (let c = 0; c < 4; c++) {
      const ox = tx + 3 + c * 16;
      A.sprite(ox, ty + 6, [
        '..gggg..',
        '.g....g.',
        'g..gg..g',
        'g.g..g.g',
        '.g....g.',
        '..gggg..',
      ], { g: gold });
      A.sprite(ox + 6, ty + 18, [
        '..gg..',
        '.g..g.',
        '..gg..',
      ], { g: cel[3] });
    }
    for (let i = 0; i < 64; i++) {
      A.set(tx + i, ty + 2, gold);
      A.set(tx + i, ty + 29, cel[0]);
    }
  });

  const flax = [hex('#8c7154'), hex('#b59670'), hex('#d4b990'), hex('#eedac0')];
  const rust = hex('#8f3f2e'), ind = hex('#335073');
  fillTileWeave(128, 32, 64, 32, flax, 'h', (tx, ty) => {
    for (let i = 0; i < 64; i++) {
      A.set(tx + i, ty + 4, rust);
      A.set(tx + i, ty + 6, (i % 3 === 0) ? ind : flax[3]);
      A.set(tx + i, ty + 15, flax[0]);
      A.set(tx + i, ty + 16, flax[3]);
      A.set(tx + i, ty + 25, (i % 3 === 0) ? ind : flax[3]);
      A.set(tx + i, ty + 27, rust);
    }
  });
}

// --- Tile (3,0): Top=Terracotta Damask, Bottom=Charcoal Woven Stripe ---
{
  const ter = [hex('#6e3124'), hex('#964731'), hex('#bd6242'), hex('#de8d64')];
  const cream = hex('#f2d6a7');
  fillTileWeave(192, 0, 64, 32, ter, 'h', (tx, ty) => {
    for (let c = 0; c < 4; c++) {
      A.sprite(tx + 4 + c * 16, ty + 8, [
        '...c...',
        '..c.c..',
        '.c.c.c.',
        '..c.c..',
        '...c...',
      ], { c: cream });
    }
    for (let i = 0; i < 64; i++) {
      A.set(tx + i, ty + 3, cream);
      A.set(tx + i, ty + 28, ter[0]);
    }
  });

  const ch = [hex('#252a36'), hex('#384050'), hex('#505a6e'), hex('#6e798c')];
  const gold = hex('#c9ba93');
  fillTileWeave(192, 32, 64, 32, ch, 'h', (tx, ty) => {
    for (let i = 0; i < 64; i++) {
      if (i % 8 === 2) for (let j = 0; j < 32; j++) A.set(tx + i, ty + j, ch[0]);
      if (i % 8 === 3) for (let j = 0; j < 32; j++) A.set(tx + i, ty + j, (j % 4 === 0) ? gold : ch[3]);
    }
  });
}

// --- Tile (0,1): Embroidered Ochre Counter Runner with Fret Border & Fringe Tassels ---
{
  const tx = 0, ty = 64;
  const och = [hex('#8c5625'), hex('#b87833'), hex('#d99b45'), hex('#f0c26c')];
  const umb = hex('#4a291a'), red = hex('#9e372b'), cr = hex('#f7e4b5');
  fillTileWeave(tx, ty, 64, 56, och, 'v');
  // Outer dark border + crimson band + stepped Chinese key-fret border on left/right/bottom!
  A.frame(tx + 1, ty + 1, 62, 54, umb, 2);
  A.frame(tx + 4, ty + 4, 56, 48, red, 2);
  for (let i = 8; i < 56; i += 8) {
    A.sprite(tx + i, ty + 44, [
      'cccccc',
      'c....c',
      'c.cc.c',
      'c.c..c',
      'c.cccc',
    ], { c: cr });
    A.sprite(tx + i, ty + 8, [
      'cccccc',
      'c....c',
      'c.cc.c',
    ], { c: umb });
  }
  // Center geometric diamond medallion
  A.sprite(tx + 24, ty + 20, [
    '.......r.......',
    '......rcr......',
    '.....rcucr.....',
    '....rcu.ucr....',
    '...rcu.c.ucr...',
    '....rcu.ucr....',
    '.....rcucr.....',
    '......rcr......',
    '.......r.......',
  ], { r: red, c: cr, u: umb });
  // Crisp dangling pixel fringe tassels along bottom 8 rows (y = 56..63)
  A.rect(tx, ty + 55, 64, 2, umb);
  for (let i = 0; i < 64; i++) {
    const isGap = (i % 4 === 0);
    for (let j = 57; j < 64; j++) {
      A.set(tx + i, ty + j, isGap ? umb : (j % 2 === 0 ? cr : och[2]));
    }
  }
}

// --- Tile (1,1): 4 Hanging Dyed Shop Banners (4 vertical 16x64 strips) ---
{
  const tx = 64, ty = 64;
  // Banner 0: Indigo floral
  fillTileWeave(tx + 0, ty, 16, 64, [hex('#213654'), hex('#2f4e78'), hex('#456d9c'), hex('#638ec0')], 'v');
  A.frame(tx + 0, ty, 16, 64, INK, 1);
  A.sprite(tx + 4, ty + 14, ['..c..', '.ccc.', 'ccicc', '.ccc.', '..c..'], { c: hex('#f2ead2'), i: hex('#213654') });
  A.sprite(tx + 4, ty + 34, ['..c..', '.ccc.', 'ccicc', '.ccc.', '..c..'], { c: hex('#f2ead2'), i: hex('#213654') });
  A.rect(tx + 1, ty + 56, 14, 2, hex('#f2ead2')); A.rect(tx + 1, ty + 60, 14, 2, hex('#213654'));

  // Banner 1: Ivory-flax cloud-key hem
  fillTileWeave(tx + 16, ty, 16, 64, [hex('#b5a389'), hex('#d1c1a7'), hex('#e6d9c3'), hex('#f5ecdc')], 'v');
  A.frame(tx + 16, ty, 16, 64, INK, 1);
  for (let i = 0; i < 2; i++) {
    A.sprite(tx + 18 + i * 6, ty + 48, ['bbbbb', 'b...b', 'b.b.b', 'b...b', 'bbbbb'], { b: hex('#4d586e') });
  }
  A.rect(tx + 17, ty + 44, 14, 2, hex('#4d586e'));
  A.rect(tx + 17, ty + 56, 14, 2, hex('#8f3f2e'));

  // Banner 2: Crimson blossom
  fillTileWeave(tx + 32, ty, 16, 64, [hex('#6b2226'), hex('#943235'), hex('#bd4a46'), hex('#de7264')], 'v');
  A.frame(tx + 32, ty, 16, 64, INK, 1);
  A.sprite(tx + 36, ty + 18, ['..g..', '.grg.', 'grgrg', '.grg.', '..g..'], { g: hex('#f5d58c'), r: hex('#f2b6a8') });
  A.sprite(tx + 36, ty + 36, ['.g.g.', '..g..', '.g.g.'], { g: hex('#f5d58c') });
  A.rect(tx + 33, ty + 55, 14, 3, hex('#f5d58c'));

  // Banner 3: Ochre scroll
  fillTileWeave(tx + 48, ty, 16, 64, [hex('#875021'), hex('#b06e2c'), hex('#d4903e'), hex('#edb864')], 'v');
  A.frame(tx + 48, ty, 16, 64, INK, 1);
  for (let y = 12; y <= 46; y += 12) {
    A.sprite(tx + 51, ty + y, ['.uuuuuu.', 'u......u', 'u.uuuu.u', 'u.u....u', '.uuuuuu.'], { u: hex('#5e3119') });
  }
  A.rect(tx + 49, ty + 57, 14, 2, hex('#f5e4b8'));
}

// --- Tile (2,1): Rolled Cloth Bolt Spiral End-Caps (2x2 of 32x32) ---
{
  const tx = 128, ty = 64;
  const specs = [
    [0, 0, [hex('#1c2d45'), hex('#2d4a70'), hex('#4e75a3'), hex('#92b5d6')]],   // indigo
    [32, 0, [hex('#5e1e24'), hex('#8f3033'), hex('#c25048'), hex('#eba094')]],  // crimson
    [0, 32, [hex('#7a6248'), hex('#ad8f6c'), hex('#d6bc96'), hex('#f5e6ca')]],  // flax
    [32, 32, [hex('#34524b'), hex('#527d70'), hex('#7ba898'), hex('#b8dcd0')]], // celadon
  ];
  for (const [ox, oy, pal] of specs) {
    A.rect(tx + ox, ty + oy, 32, 32, pal[1]);
    for (let j = 0; j < 32; j++) {
      for (let i = 0; i < 32; i++) {
        const dx = i - 15.5, dy = j - 15.5;
        const r = Math.hypot(dx, dy);
        const a = Math.atan2(dy, dx);
        if (r > 14.5) { A.set(tx + ox + i, ty + oy + j, pal[0]); continue; }
        const spiral = ((r * 0.85 + a * 0.65) % 4.0 + 4.0) % 4.0;
        let c = pal[2];
        if (spiral < 0.85) c = pal[0];
        else if (spiral < 1.55) c = pal[1];
        else if (spiral > 3.15) c = pal[3];
        if (r > 13.3) c = INK;
        A.set(tx + ox + i, ty + oy + j, c);
      }
    }
  }
}

// --- Tile (3,1): Top=Blue-and-White Porcelain (青花瓷), Bottom=Woven Wicker Basket ---
{
  const tx = 192, ty = 64;
  // Top 64x32: Qinghua blue-and-white porcelain
  const por = [hex('#9fb0b5'), hex('#ccd8d6'), hex('#e6eee8'), hex('#fafcf7')];
  const cob = [hex('#1e3a6b'), hex('#325b99'), hex('#5784bf')];
  for (let j = 0; j < 32; j++) {
    for (let i = 0; i < 64; i++) {
      const shade = j < 4 ? 1 : (j > 27 ? 0 : (i % 16 < 4 ? 3 : 2));
      A.set(tx + i, ty + j, por[shade]);
    }
  }
  // Rim rings + hand-painted cobalt-blue floral sprigs
  A.rect(tx, ty + 2, 64, 2, cob[0]);
  A.rect(tx, ty + 5, 64, 1, cob[1]);
  A.rect(tx, ty + 27, 64, 2, cob[0]);
  A.rect(tx, ty + 25, 64, 1, cob[1]);
  for (let c = 0; c < 4; c++) {
    A.sprite(tx + 3 + c * 16, ty + 9, [
      '....b.....',
      '..bb.bb...',
      '.b.l.l.b..',
      'b.l.d.l.b.',
      '.b.l.l.b..',
      '..bb.bb.b.',
      '....b..b..',
      '...b..b...',
      '..bb.bb...',
    ], { d: cob[0], b: cob[1], l: cob[2] });
  }

  // Bottom 64x32: Warm braided wicker bamboo basket weave
  const wk = [hex('#54341c'), hex('#7d5128'), hex('#a67038'), hex('#cc9552'), hex('#e8be76')];
  for (let j = 0; j < 32; j++) {
    for (let i = 0; i < 64; i++) {
      const row = Math.floor(j / 4);
      const col = Math.floor((i + (row % 2) * 4) / 8);
      const lx = (i + (row % 2) * 4) % 8;
      const ly = j % 4;
      let c = wk[2];
      if (ly === 0 || lx === 0) c = wk[0];
      else if (ly === 1) c = (col % 2 === 0) ? wk[4] : wk[3];
      else if (ly === 3) c = wk[1];
      else c = (lx < 4) ? wk[3] : wk[2];
      A.set(tx + i, ty + 32 + j, c);
    }
  }
  // Braided top basket lip
  A.rect(tx, ty + 32, 64, 2, wk[0]);
  for (let i = 0; i < 64; i++) A.set(tx + i, ty + 34, (i % 4 < 2) ? wk[4] : wk[1]);
  A.rect(tx, ty + 35, 64, 1, wk[0]);
}

// --- Tile (0,2): Pleated Bamboo-Ribbed Oiled-Paper Umbrellas (3 vertical strips) ---
{
  const tx = 0, ty = 128;
  const umbs = [
    [0, 21,  [hex('#6e2a1f'), hex('#9e432e'), hex('#c96444'), hex('#e6956c')], hex('#f2d6a0')], // terracotta
    [21, 22, [hex('#8c7a62'), hex('#baaa90'), hex('#ded1b8'), hex('#f5eedc')], hex('#9e432e')], // ivory
    [43, 21, [hex('#1c304d'), hex('#2d4b73'), hex('#466e9e'), hex('#6e97c4')], hex('#f0e4c8')], // indigo
  ];
  for (const [ox, w, pal, accent] of umbs) {
    for (let j = 0; j < 64; j++) {
      for (let i = 0; i < w; i++) {
        const rib = i % 5;
        let c = pal[rib === 0 ? 0 : (rib === 1 ? 3 : (rib === 2 ? 2 : 1))];
        if (j >= 54 && j <= 57) c = (rib === 0) ? pal[0] : accent;
        if (j >= 60) c = pal[0];
        A.set(tx + ox + i, ty + j, c);
      }
    }
  }
}

// --- Tile (1,2): Forged Hammered Steel & Cold Gunmetal Iron (anvil, blades, riveted barrel hoops) ---
{
  const tx = 64, ty = 128;
  const st = [hex('#1c2029'), hex('#2a313e'), hex('#3d4759'), hex('#59677d'), hex('#8597b0'), hex('#c4d4e6')];
  for (let j = 0; j < 48; j++) {
    for (let i = 0; i < 64; i++) {
      // Subtle organic hammered iron dimples (NO loud diagonal barber-pole stripes!)
      const d1 = ((i * 7 + j * 13) % 17 === 0) ? -1 : 0;
      const d2 = ((i * 11 + j * 5) % 23 === 0) ? 1 : 0;
      const grad = j < 10 ? 3 : (j < 28 ? 2 : 1);
      let idx = grad + d1 + d2;
      if (i < 3 || i > 60) idx = 5;          // crisp gleaming steel blade bevel edge!
      else if (i === 3 || i === 60) idx = 0; // dark fuller ink line!
      else if (j < 2) idx = 4;               // sunlit top anvil sheen
      else if (j === 2 || j === 47) idx = 0; // crisp dark rim
      idx = Math.max(0, Math.min(st.length - 1, idx));
      A.set(tx + i, ty + j, st[idx]);
    }
  }
  // Bottom 16 rows (y=48..63): Riveted dark forged iron barrel hoop band
  A.rect(tx, ty + 48, 64, 16, st[1]);
  A.rect(tx, ty + 48, 64, 2, st[0]);
  A.rect(tx, ty + 50, 64, 2, st[3]);
  A.rect(tx, ty + 62, 64, 2, st[0]);
  for (let i = 6; i < 64; i += 12) {
    A.rect(tx + i, ty + 54, 4, 4, st[0]);
    A.rect(tx + i + 1, ty + 55, 2, 2, st[4]);
  }
}

// --- Tile (2,2): Rich Aged Antique Dark-Walnut Staved Barrel & Counter Panels (calibrated to Wandering Sword wood!) ---
{
  const tx = 128, ty = 128;
  const wd = [hex('#26130e'), hex('#3d2016'), hex('#57301e'), hex('#704027'), hex('#8c5534'), hex('#ad7248')];
  for (let j = 0; j < 64; j++) {
    for (let i = 0; i < 64; i++) {
      const stave = Math.floor(i / 8);
      const lx = i % 8;
      const grain = Math.sin(j * 0.35 + stave * 1.9) * 0.55 + ((j + stave * 5) % 9 === 0 ? 0.45 : 0);
      let idx = Math.round(2.25 + grain + (stave % 3 === 0 ? -0.45 : 0.25));
      if (lx === 0) idx = 0;       // dark 1px stave groove
      else if (lx === 1) idx = 4;  // subtle warm worn bevel
      else if (lx === 7) idx = 1;  // shadow side of stave
      if (j === 0 || j === 63) idx = 0;
      else if (j === 1) idx = 5;
      else if (j >= 56) idx = Math.max(0, idx - 1); // grounded dark base contact wear!
      idx = Math.max(0, Math.min(wd.length - 1, idx));
      A.set(tx + i, ty + j, wd[idx]);
    }
  }
}

// --- Tile (3,2): Top=Carved Blank Cedar Signboard, Bottom=Cloud-Scroll Stone Pedestal Relief ---
{
  const tx = 192, ty = 128;
  // Top 64x32: Carved dark cedar signboard plaque with warm inner frame & brass corner studs
  const wd = [hex('#331b13'), hex('#522d1c'), hex('#734227'), hex('#965c36'), hex('#bd804d')];
  const br = hex('#e8bf68');
  A.rect(tx, ty, 64, 32, wd[2]);
  for (let j = 4; j < 28; j++) for (let i = 4; i < 60; i++) {
    const g = Math.sin(i * 0.22 + Math.sin(j * 0.5) * 1.4);
    A.set(tx + i, ty + j, wd[g > 0.45 ? 3 : (g < -0.55 ? 1 : 2)]);
  }
  A.frame(tx, ty, 64, 32, wd[0], 2);
  A.frame(tx + 2, ty + 2, 60, 28, wd[4], 2);
  A.frame(tx + 4, ty + 4, 56, 24, wd[0], 1);
  // Corner brass rivets
  for (const [rx, ry] of [[6, 6], [56, 6], [6, 24], [56, 24]]) {
    A.rect(tx + rx, ty + ry, 2, 2, br);
  }

  // Bottom 64x32: Carved stone double-spiral cloud-scroll relief (town_parapet_ref pedestal!)
  const st = [hex('#3c3947'), hex('#666370'), hex('#8c8890'), hex('#b0aba8'), hex('#d4ccc0')];
  A.rect(tx, ty + 32, 64, 32, st[3]);
  A.frame(tx, ty + 32, 64, 32, st[0], 2);
  A.frame(tx + 2, ty + 34, 60, 28, st[4], 2);
  A.frame(tx + 5, ty + 37, 54, 22, st[1], 1);
  A.rect(tx + 6, ty + 38, 52, 20, st[2]);
  // Symmetrical carved cloud scroll motif (如意双卷云纹)
  const scroll = [
    '....llllll..........llllll....',
    '..ll......ll......ll......ll..',
    '.l..ddddd...l....l...ddddd..l.',
    'l..d.....d...l..l...d.....d..l',
    'l.d..lll..d..l..l..d..lll..d.l',
    'l.d.l...d.d..l..l..d.d...l.d.l',
    'l.d..ddd..d...ll...d..ddd..d.l',
    '.l...ddd..d........d..ddd...l.',
    '..ll......d........d......ll..',
    '....dddddd..........dddddd....',
  ];
  A.sprite(tx + 17, ty + 43, scroll, { l: st[4], d: st[0] });
}

// --- Tile (0,3): EMISSIVE Bamboo-Ribbed Warm Paper Lantern (竹骨纸灯笼) ---
{
  const tx = 0, ty = 192;
  const lp = [hex('#5e2d14'), hex('#a84d18'), hex('#e68729'), hex('#f7ba48'), hex('#ffe182'), hex('#fff7cc')];
  for (let j = 0; j < 64; j++) {
    const ny = (j - 31.5) / 31.5;
    for (let i = 0; i < 64; i++) {
      const nx = ((i % 16) - 7.5) / 7.5;
      const glow = 1.0 - (ny * ny * 0.72 + nx * nx * 0.16);
      let idx = glow > 0.80 ? 5 : (glow > 0.60 ? 4 : (glow > 0.40 ? 3 : 2));
      // Crisp horizontal bamboo ribs every 8 pixels + vertical seams every 16 pixels!
      if (j % 8 === 0) idx = 1;
      else if (j % 8 === 1) idx = Math.min(5, idx + 1);
      if (i % 16 === 0) idx = Math.max(1, idx - 1);
      if (j < 4 || j > 59) idx = 0; // dark wood lantern collars!
      A.set(tx + i, ty + j, lp[idx]);
    }
  }
}

// --- Tile (1,3): EMISSIVE 3x3 Wooden-Lattice Stone Lantern Window (3×3木格灯窗) ---
{
  const tx = 64, ty = 192;
  const bar = hex('#4a2d1b'), barHi = hex('#754b2e');
  const lp = [hex('#d97824'), hex('#f2a83b'), hex('#ffdb73'), hex('#fff6c7')];
  for (let j = 0; j < 64; j++) {
    for (let i = 0; i < 64; i++) {
      const d = Math.hypot((i - 31.5) / 30, (j - 31.5) / 30);
      let c = d < 0.35 ? lp[3] : (d < 0.65 ? lp[2] : (d < 0.92 ? lp[1] : lp[0]));
      // Outer wooden sash frame + crisp 3x3 lattice bars (at 21 and 42)
      const isOuter = i < 4 || i >= 60 || j < 4 || j >= 60;
      const isMullion = (i >= 20 && i <= 23) || (i >= 40 && i <= 43) || (j >= 20 && j <= 23) || (j >= 40 && j <= 43);
      if (isOuter || isMullion) {
        const isLitEdge = (i === 4 || i === 23 || i === 43 || j === 4 || j === 23 || j === 43);
        c = isLitEdge ? barHi : bar;
      }
      A.set(tx + i, ty + j, c);
    }
  }
}

// --- Tile (2,3): EMISSIVE Blazing Forge Charcoal & Molten Embers (炭火炉芯) ---
{
  const tx = 128, ty = 192;
  const em = [hex('#29181c'), hex('#591b18'), hex('#b02b14'), hex('#eb6218'), hex('#ffa826'), hex('#fff099')];
  for (let j = 0; j < 64; j++) {
    for (let i = 0; i < 64; i++) {
      const v = Math.sin(i * 0.42 + Math.sin(j * 0.31) * 2.0) + Math.cos(j * 0.48 - Math.sin(i * 0.27) * 1.8);
      const center = 1.0 - Math.hypot((i - 31.5) / 36, (j - 31.5) / 36);
      const heat = v * 0.45 + center * 1.45;
      let idx = heat > 1.25 ? 5 : (heat > 0.95 ? 4 : (heat > 0.65 ? 3 : (heat > 0.35 ? 2 : (heat > 0.05 ? 1 : 0))));
      // Scatter dark cracked coal chunks on top
      if (((i * 13 + j * 7) % 23 < 4) && center < 0.72) idx = Math.max(0, idx - 2);
      A.set(tx + i, ty + j, em[idx]);
    }
  }
}

// --- Tile (3,3): Sooty Chipped Forge Hearth Brickwork (熏黑石砖炉膛) ---
{
  const tx = 192, ty = 192;
  const br = [hex('#2d2933'), hex('#4f4a54'), hex('#736d73'), hex('#968f8e'), hex('#b5aba2'), hex('#cfc5b8')];
  for (let row = 0; row < 4; row++) {
    const y0 = row * 16;
    const off = (row % 2) * 10;
    for (let col = -1; col < 4; col++) {
      const x0 = col * 22 + off;
      const base = 2 + ((row * 3 + col * 5 + 10) % 3);
      for (let j = 0; j < 16; j++) {
        for (let i = 0; i < 22; i++) {
          const px = ((x0 + i) % 64 + 64) % 64;
          const py = y0 + j;
          let idx = base;
          if (j === 0 || i === 0) idx = 0;
          else if (j === 1 || i === 1) idx = Math.min(5, base + 1);
          else if (j === 15) idx = Math.max(0, base - 2);
          else if (((px * 11 + py * 17) % 19) === 0) idx = Math.max(1, base - 1);
          // Warm fire soot tint near top/bottom
          A.set(tx + px, ty + py, br[idx]);
        }
      }
    }
  }
}

savePNG('town_shop_atlas', 256, 256, A.buf);

// =========================================================================
// 2. PARAPET SHRUB & 5-PETAL WILDFLOWER PIXEL SPRIG (64x64 RGBA)
//    Deep forest foliage contrast (matching Wandering Sword planters!) + crisp petite white/gold daisies!
// =========================================================================
const S = new Canvas(64, 64);
const F_INK = hex('#12211a');
const F0 = hex('#193324'); // deep dark forest shadow
const F1 = hex('#284f2e'); // rich mid-dark leaf
const F2 = hex('#487833'); // lush leaf green
const F3 = hex('#85ab3e'); // sunlit olive-chartreuse tip
const F4 = hex('#bcd158'); // sparse sparkle highlight
const DW = hex('#faf5df'); // warm cream daisy petal
const DS = hex('#c9c6a8'); // daisy shadow petal
const DG = hex('#e09326'); // golden daisy center

const puffs = [
  [12, 50, 9, F0], [24, 51, 11, F0], [38, 51, 11, F0], [51, 50, 9, F0], [7, 45, 6, F0], [56, 45, 6, F0],
  [12, 42, 8, F1], [23, 41, 10, F1], [35, 41, 10, F1], [47, 42, 9, F1], [55, 43, 6, F1],
  [17, 34, 8, F1], [29, 32, 9, F1], [42, 33, 9, F1], [50, 36, 7, F1],
  [13, 37, 6, F2], [22, 35, 7, F2], [33, 34, 8, F2], [45, 35, 7, F2], [53, 38, 5, F2],
  [19, 28, 6, F2], [29, 25, 7, F2], [41, 26, 7, F2], [49, 30, 5, F2],
  [18, 25, 4, F3], [28, 22, 5, F3], [40, 23, 5, F3], [48, 27, 4, F3],
  [12, 33, 3, F3], [24, 31, 4, F3], [35, 30, 4, F3], [45, 32, 4, F3], [53, 35, 3, F3],
  [27, 20, 2, F4], [40, 21, 2, F4], [18, 23, 2, F4], [34, 28, 2, F4], [48, 25, 2, F4],
];
for (const [cx, cy, r, c] of puffs) S.circle(cx, cy, r, c);
const sprouts = [
  [24, 15, ['..l..', '.lgl.', '..g..']],
  [36, 16, ['.l..', 'lgl.', '.g..']],
  [45, 19, ['..l.', '.lg.', '.g..']],
  [12, 24, ['.l.', 'lg.', '..g']],
  [53, 27, ['.l.', '.gl', 'g..']],
];
for (const [sx, sy, rows] of sprouts) S.sprite(sx, sy, rows, { l: F3, g: F2 });

const toOutline = [];
for (let y = 1; y < 63; y++) {
  for (let x = 1; x < 63; x++) {
    if (S.get(x, y)[3] === 0) {
      if (S.get(x - 1, y)[3] > 0 || S.get(x + 1, y)[3] > 0 || S.get(x, y - 1)[3] > 0 || S.get(x, y + 1)[3] > 0) {
        toOutline.push([x, y]);
      }
    }
  }
}
for (const [x, y] of toOutline) S.set(x, y, F_INK);

for (const [ix, iy] of [
  [16, 40], [17, 40], [27, 38], [28, 39], [38, 38], [48, 40], [49, 40],
  [22, 31], [34, 29], [44, 31], [19, 46], [31, 47], [43, 46],
]) S.set(ix, iy, F0);

// Crisp restrained petite daisies (never overcrowded white blobs!) nestled cleanly in dark green foliage
const daisyPetite = [
  '.w.w.',
  'wwgww',
  '.sgs.',
  '.w.w.',
];
const daisyDot = [
  '.w.',
  'wgw',
  '.s.',
];
for (const [dx, dy, big] of [
  [17, 29, true], [32, 23, true], [44, 30, true],
  [24, 37, false], [38, 35, false],
]) {
  S.sprite(dx, dy, big ? daisyPetite : daisyDot, { w: DW, s: DS, g: DG });
}
for (let y = 57; y < 64; y++) for (let x = 0; x < 64; x++) S.set(x, y, [0, 0, 0, 0]);
savePNG('parapet_shrub_sprig', 64, 64, S.buf);

// =========================================================================
// 3. BLACKSMITH WORKSHOP FLOOR (128x128): Dark Soot-Stained Clay Hearth Bricks & Compacted Earth
//    100% hand-clustered organic 16-bit pixel art (ZERO repeating diagonal modulo patterns!)
// =========================================================================
const SF = new Canvas(128, 128);
SF.seed = 40411;
const sfPal = [
  hex('#201b1a'), // deep soot mortar joint
  hex('#332b28'), // dark charred clay / compacted earth
  hex('#453a35'), // smoked hearth brick shadow
  hex('#574942'), // worn warm umber brick midtone
  hex('#69584f'), // warm dusty earth-brick face
  hex('#7d6b5e'), // subtle pale worn highlight edge
];
// Staggered tight square/rectangular ancient clay hearth bricks (16x16 & 16x24)
for (let row = 0; row < 8; row++) {
  const y0 = row * 16;
  const off = (row % 2) * 10;
  let x = -off;
  let colIdx = 0;
  while (x < 128) {
    const bw = ((row * 5 + colIdx * 3) % 3 === 0) ? 24 : 16;
    const base = 2 + ((row * 7 + colIdx * 11) % 3); // 2, 3, or 4
    for (let j = 0; j < 16; j++) {
      for (let i = 0; i < bw; i++) {
        const px = ((x + i) % 128 + 128) % 128;
        const py = y0 + j;
        let c = base;
        if (j === 0 || i === 0) c = 0;
        else if (j === 15 || i === bw - 1) c = Math.max(0, base - 2);
        else if (j === 1 && i > 1 && i < bw - 2) c = Math.min(5, base + 1);
        else if (i === 1 && j > 1 && j < 13) c = Math.min(5, base + 1);
        SF.set(px, py, sfPal[c]);
      }
    }
    // Hand-placed horizontal pixel texture clusters inside each brick (organic wear, zero grid artifacts!)
    for (let k = 0; k < 5; k++) {
      const bx = ((x + 2 + SF.roll(Math.max(2, bw - 5))) % 128 + 128) % 128;
      const by = y0 + 2 + SF.roll(12);
      const sw = 1 + SF.roll(4);
      const sc = SF.roll(3) === 0 ? Math.max(1, base - 1) : Math.min(5, base + 1);
      for (let di = 0; di < sw; di++) SF.set((bx + di) % 128, by, sfPal[sc]);
    }
    x += bw;
    colIdx++;
  }
}
// Subtle smoky forge soot & ash dusting clusters
for (let k = 0; k < 95; k++) {
  const px = SF.roll(128), py = SF.roll(128);
  const c = SF.roll(3) === 0 ? 1 : 2;
  SF.rect(px, py, 2 + SF.roll(3), 1 + SF.roll(2), sfPal[c]);
}
savePNG('smithy_floor_pixel', 128, 128, SF.buf);

// =========================================================================
// 4. CHISELED DARK-SLATE GRANITE THRESHOLD STEPS (128x128)
//    Top half (y=0..63): Long chiseled weathered granite step tread (warm worn walking middle, pale nosing!)
//    Bottom half (y=64..127): Dark shadowed vertical granite riser with subtle moss base contact!
// =========================================================================
const ST = new Canvas(128, 128);
ST.seed = 50522;
const stPal = [
  hex('#23252c'), // deep dark crevice / overhang shadow
  hex('#363840'), // dark weathered granite riser
  hex('#4d4e54'), // mid-dark slate granite
  hex('#666568'), // aged neutral granite slab
  hex('#807d78'), // warm foot-worn granite center
  hex('#9c968c'), // sunlit chiseled nosing edge highlight
  hex('#465236'), // grounded base moss accent
];

// Top half (y = 0..63): Long horizontal chiseled granite step tread
for (let y = 0; y < 64; y++) {
  for (let x = 0; x < 128; x++) {
    const wear = Math.sin((x / 128) * Math.PI);
    let idx = wear > 0.65 ? 4 : (wear > 0.28 ? 3 : 2);
    if (x <= 1 || x >= 126 || y === 0 || y === 63) idx = 0;
    else if (y >= 57 && y <= 61) idx = 5; // crisp pale worn front step nosing lip!
    else if (y === 62) idx = 1;           // dark bevel right under nosing lip
    else if (y <= 3) idx = 1;             // shadow tucked beneath upper step riser!
    ST.set(x, y, stPal[idx]);
  }
}
// Organic hand-placed horizontal pixel chisel clusters & subtle weathered tone swaths
for (let k = 0; k < 210; k++) {
  const px = 3 + ST.roll(118), py = 4 + ST.roll(52);
  const w = 2 + ST.roll(8);
  const cur = ST.get(px, py);
  const c = ST.roll(2) === 0 ? stPal[2] : (px > 26 && px < 102 ? stPal[4] : stPal[3]);
  ST.rect(px, py, w, 1 + ST.roll(2), c);
}
// Chipped pixel detail along the pale front nosing edge (y=57..61) so it looks hand-hewn, never ruler-straight!
for (let k = 0; k < 18; k++) {
  const px = 4 + ST.roll(118);
  ST.rect(px, 57 + ST.roll(4), 1 + ST.roll(3), 1, stPal[3]);
}

// Bottom half (y = 64..127): Dark shadowed vertical stone step riser + grounded dark street-contact skirt
for (let j = 0; j < 64; j++) {
  const y = 64 + j;
  for (let x = 0; x < 128; x++) {
    let idx = 2;
    if (j < 6) idx = 0;       // deep overhang shadow right beneath step lip!
    else if (j < 13) idx = 1; // upper riser shadow
    else if (j > 56) idx = 0; // crisp dark ground contact line at street level!
    else if (j > 48) idx = 1; // lower damp weathered base
    if (x <= 1 || x >= 126) idx = 0;
    ST.set(x, y, stPal[idx]);
  }
}
// Hand-hewn stone blocks & subtle vertical chisel marks on riser face
for (let k = 0; k < 120; k++) {
  const px = 3 + ST.roll(120), py = 76 + ST.roll(36);
  ST.rect(px, py, 2 + ST.roll(5), 2 + ST.roll(4), stPal[ST.roll(2) === 0 ? 1 : 3]);
}
// Tiny sparse mossy clusters hugging the dark street contact line
for (let k = 0; k < 9; k++) {
  const px = 6 + ST.roll(112), py = 116 + ST.roll(5);
  ST.rect(px, py, 2 + ST.roll(3), 2, stPal[6]);
}
savePNG('step_granite_pixel', 128, 128, ST.buf);
