// Bespoke 16-bit Wandering-Sword HD-2D pixel textures for Mountaintop / Summit Peak:
//   1. cliff_strata_pixel.png  (256x256) - Jagged natural Huangshan granite crags & mossy fissures
//   2. meadow_turf_pixel.png   (256x256) - Rich 16-bit mountain meadow tufts & highland wildflowers
//   3. pavilion_jade_tiles.png (128x128) - Imperial glazed emerald-jade pan-and-cover roof tiles
//   4. taiji_mosaic_pixel.png  (256x256) - Carved stone-inlay Taiji & 8-Bagua plaza mosaic (RGBA)
//   5. dragon_stele_pixel.png  (256x256) - True 16-bit pixel-quantized coiled dragon relief from stele_multiview_ref.png
// Run: node blender_assets/build_summit_pixel_textures.mjs
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { deflateSync, inflateSync, crc32 } from 'node:zlib';

const outDir = new URL('../assets/textures/pixel/', import.meta.url);
mkdirSync(outDir, { recursive: true });

const u32 = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n >>> 0); return b; };
const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]); return Buffer.concat([u32(d.length), b, u32(crc32(b))]); };
const hex = s => {
  const clean = s.replace('#', '');
  const r = parseInt(clean.slice(0, 2), 16);
  const g = parseInt(clean.slice(2, 4), 16);
  const b = parseInt(clean.slice(4, 6), 16);
  const a = clean.length >= 8 ? parseInt(clean.slice(6, 8), 16) : 255;
  return [r, g, b, a];
};

function decodePng(fileUrl) {
  const buf = readFileSync(fileUrl);
  let pos = 8, w = 0, h = 0, bitDepth = 8, colorType = 2;
  const idats = [];
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos);
    const type = buf.subarray(pos + 4, pos + 8).toString('ascii');
    const data = buf.subarray(pos + 8, pos + 8 + len);
    if (type === 'IHDR') {
      w = data.readUInt32BE(0);
      h = data.readUInt32BE(4);
      bitDepth = data[8];
      colorType = data[9];
    } else if (type === 'IDAT') {
      idats.push(data);
    } else if (type === 'IEND') break;
    pos += 12 + len;
  }
  if (bitDepth !== 8 || (colorType !== 2 && colorType !== 6)) {
    throw new Error(`Unsupported PNG format: bitDepth=${bitDepth} colorType=${colorType}`);
  }
  const ch = colorType === 6 ? 4 : 3;
  const raw = inflateSync(Buffer.concat(idats));
  const stride = w * ch;
  const out = new Uint8Array(w * h * ch);
  const paeth = (a, b, c) => {
    const p = a + b - c;
    const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
    return (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c);
  };
  for (let y = 0; y < h; y++) {
    const filter = raw[y * (stride + 1)];
    const srcOff = y * (stride + 1) + 1;
    const dstOff = y * stride;
    for (let i = 0; i < stride; i++) {
      const x = raw[srcOff + i];
      const a = i >= ch ? out[dstOff + i - ch] : 0;
      const b = y > 0 ? out[dstOff - stride + i] : 0;
      const c = (y > 0 && i >= ch) ? out[dstOff - stride + i - ch] : 0;
      let v = x;
      if (filter === 1) v = (x + a) & 255;
      else if (filter === 2) v = (x + b) & 255;
      else if (filter === 3) v = (x + ((a + b) >> 1)) & 255;
      else if (filter === 4) v = (x + paeth(a, b, c)) & 255;
      out[dstOff + i] = v;
    }
  }
  return { w, h, ch, data: out };
}

function makeCanvas(w, h, rgba = false) {
  const ch = rgba ? 4 : 3;
  const buf = new Uint8Array(w * h * ch);
  const wrapX = x => ((Math.floor(x) % w) + w) % w;
  const wrapY = y => ((Math.floor(y) % h) + h) % h;
  const put = (x, y, col, wrap = true) => {
    let xi = Math.floor(x), yi = Math.floor(y);
    if (wrap) { xi = wrapX(xi); yi = wrapY(yi); }
    else if (xi < 0 || xi >= w || yi < 0 || yi >= h) return;
    const i = (yi * w + xi) * ch;
    buf[i] = col[0]; buf[i + 1] = col[1]; buf[i + 2] = col[2];
    if (rgba) buf[i + 3] = col[3] ?? 255;
  };
  const rect = (x, y, rw, rh, col, wrap = true) => {
    for (let j = 0; j < rh; j++) for (let i = 0; i < rw; i++) put(x + i, y + j, col, wrap);
  };
  const fill = col => { for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) put(x, y, col, false); };
  const save = name => {
    const stride = w * ch + 1;
    const raw = Buffer.alloc(h * stride);
    for (let y = 0; y < h; y++) {
      raw[y * stride] = 0;
      const srcOff = y * w * ch;
      raw.set(buf.subarray(srcOff, srcOff + w * ch), y * stride + 1);
    }
    const hdr = Buffer.concat([u32(w), u32(h), Buffer.from([8, rgba ? 6 : 2, 0, 0, 0])]);
    const png = Buffer.concat([
      Buffer.from('89504e470d0a1a0a', 'hex'),
      chunk('IHDR', hdr),
      chunk('IDAT', deflateSync(raw, { level: 9 })),
      chunk('IEND', Buffer.alloc(0)),
    ]);
    writeFileSync(new URL(name, outDir), png);
    console.log(`Wrote ${name} (${w}x${h}${rgba ? ' RGBA' : ' RGB'}, ${png.length} B)`);
  };
  return { w, h, put, rect, fill, save };
}

function makeRng(seed0) {
  let s = seed0 >>> 0;
  const next = () => ((s = (Math.imul(1664525, s) + 1013904223) >>> 0) / 4294967296);
  const ir = (a, b) => a + Math.floor(next() * (b - a + 1));
  const pick = arr => arr[Math.floor(next() * arr.length)];
  return { next, ir, pick };
}

// =========================================================================
// 1. CLIFF STRATA PIXEL (256x256) — Natural Jagged Geological Crags (NON-brick!)
// =========================================================================
{
  const c = makeCanvas(256, 256, false);
  const rng = makeRng(202612149);
  const P = [
    hex('#171e27'), // 0 deep fissure crevice ink
    hex('#26313c'), // 1 dark overhang shadow
    hex('#394651'), // 2 cool shaded slate rock
    hex('#4e5c64'), // 3 mid-dark cliff granite
    hex('#667375'), // 4 mid weathered granite
    hex('#818b85'), // 5 sunlit warm stone
    hex('#9fa292'), // 6 bright crag shelf highlight
    hex('#beb7a0'), // 7 crisp sunlit ridge edge
  ];
  const M = [hex('#1f3825'), hex('#345831'), hex('#517c3c'), hex('#7ba04c')];

  // Generate 54 irregular tiled Voronoi rock facet seeds (stretched wider horizontally for stratified geological look!)
  const seeds = [];
  for (let i = 0; i < 54; i++) {
    seeds.push({
      x: rng.next() * 256,
      y: rng.next() * 256,
      tone: rng.pick([2, 3, 3, 4, 4, 5]),
      tiltX: (rng.next() - 0.5) * 0.7,
      tiltY: -0.55 - rng.next() * 0.55, // top-lit crag facets
      mossy: rng.next() < 0.36,
    });
  }

  // Evaluate jagged rock facets on crisp 2px pixel grid (128x128 native visual pixels!)
  const STEP = 2;
  for (let py = 0; py < 256; py += STEP) {
    for (let px = 0; px < 256; px += STEP) {
      // Geological domain warp so rock fractures are jagged & organic, never straight geometric cells!
      const u = (px / 256) * Math.PI * 2, v = (py / 256) * Math.PI * 2;
      const wx = px + 6.5 * Math.sin(v * 3 + Math.cos(u * 2)) + 3.0 * Math.cos(u * 5 - v * 4);
      const wy = py + 5.0 * Math.cos(u * 2 + Math.sin(v * 4)) + 2.5 * Math.sin(u * 4 + v * 6);

      let d1 = 1e9, d2 = 1e9, s1 = null, dx1 = 0, dy1 = 0;
      for (const sd of seeds) {
        let dx = wx - sd.x;
        let dy = wy - sd.y;
        if (dx > 128) dx -= 256; else if (dx < -128) dx += 256;
        if (dy > 128) dy -= 256; else if (dy < -128) dy += 256;
        // Stratified horizontal anisotropy (rocks fracture wider than tall!)
        const dist = Math.hypot(dx * 0.62, dy * 1.28);
        if (dist < d1) {
          d2 = d1;
          d1 = dist;
          s1 = sd;
          dx1 = dx;
          dy1 = dy;
        } else if (dist < d2) {
          d2 = dist;
        }
      }

      const border = d2 - d1;
      // Directional plane light across each irregular crag facet + diagonal strata bands
      const strata = Math.sin((wx * 0.08 + wy * 0.24) + s1.tone * 1.7);
      const lit = (dx1 * s1.tiltX + dy1 * s1.tiltY) * 0.075 + strata * 0.45;
      let ci = Math.round(s1.tone + lit);

      // Bold dark-ink crevice fractures + sunlit upper bevel edge right below fractures!
      let col;
      if (border < 1.35) {
        col = P[0];
      } else if (border < 3.4 && dy1 < -2.0) {
        // Upper lip of a fractured rock shelf catches crisp sunlight (or moss!)
        if (s1.mossy && dy1 < -3.5 && border < 4.2) {
          col = (border < 2.3) ? M[1] : M[3];
        } else {
          col = P[Math.min(7, Math.max(5, ci + 2))];
        }
      } else if (border < 3.6 && dy1 > 2.5) {
        // Bottom overhang edge drops into deep slate shadow
        col = P[Math.max(1, ci - 2)];
      } else {
        // Subtle 16-bit ordered dither for crisp stepped crag shading
        const dither = (((px / STEP) ^ (py / STEP)) & 1) ? 0.22 : -0.22;
        ci = Math.max(1, Math.min(6, Math.round(s1.tone + lit + dither)));
        col = P[ci];
      }
      c.rect(px, py, STEP, STEP, col, false);
    }
  }
  // Crisp diagonal geological striations & tiny moss tufts tucked into shadow crevices
  for (let i = 0; i < 85; i++) {
    const sx = rng.ir(0, 127) * 2, sy = rng.ir(0, 127) * 2;
    const len = rng.ir(3, 8);
    const sc = rng.next() < 0.55 ? P[1] : P[6];
    for (let k = 0; k < len; k++) {
      c.rect(sx + k * 2, sy + Math.floor(k * 0.4) * 2, 2, 2, sc, true);
    }
  }
  c.save('cliff_strata_pixel.png');
}

// =========================================================================
// 2. MEADOW TURF PIXEL (256x256) — Rich 16-bit Highland Grass & Wildflowers
// =========================================================================
{
  const c = makeCanvas(256, 256, false);
  const rng = makeRng(202612142);
  const G = [
    hex('#233c2e'), hex('#315035'), hex('#43663a'),
    hex('#577c3f'), hex('#719446'), hex('#90ad52'), hex('#b3c165'),
  ];
  const FL = [hex('#f3ecd1'), hex('#ffe9a3'), hex('#d99a3c'), hex('#9db5d8')];

  for (let y = 0; y < 256; y++) {
    for (let x = 0; x < 256; x++) {
      const u = x * Math.PI * 2 / 256, v = y * Math.PI * 2 / 256;
      const h = 2.45
        + 0.72 * Math.sin(u * 2 + Math.sin(v * 3))
        + 0.66 * Math.cos(v * 2 + Math.sin(u * 3))
        + 0.42 * Math.sin(u * 5 - v * 4)
        + ((x ^ y) & 1) * 0.25;
      c.put(x, y, G[Math.max(1, Math.min(4, Math.round(h)))], false);
    }
  }
  for (let k = 0; k < 1500; k++) {
    c.rect(rng.ir(0, 255), rng.ir(0, 255), rng.ir(2, 5), rng.ir(1, 2), G[rng.pick([1, 2, 2, 3, 3, 4, 4, 5])], true);
  }
  const tufts = [
    ['..3...', '2.3.4.', '.223..', '..00..'],
    ['.4..3.', '.3.22.', '..111.', '..00..'],
    ['...4..', '2.33.3', '.1221.', '..000.'],
  ];
  for (let i = 0; i < 540; i++) {
    const tx = rng.ir(0, 255), ty = rng.ir(0, 255), shift = rng.ir(0, 2), pat = rng.pick(tufts);
    for (let py = 0; py < pat.length; py++) {
      for (let px = 0; px < pat[py].length; px++) {
        const ch = pat[py][px];
        if (ch !== '.') c.put(tx + px, ty + py, G[Math.max(0, Math.min(6, Number(ch) + shift - 1))], true);
      }
    }
  }
  for (let i = 0; i < 24; i++) {
    const fx = rng.ir(0, 255), fy = rng.ir(0, 255), count = rng.ir(2, 4);
    for (let j = 0; j < count; j++) {
      const dx = fx + rng.ir(-6, 6), dy = fy + rng.ir(-5, 5);
      const petal = rng.next() < 0.84 ? FL[rng.ir(0, 1)] : FL[3];
      c.put(dx, dy + 2, G[0], true); c.put(dx + 1, dy + 2, G[1], true);
      c.put(dx, dy - 1, petal, true); c.put(dx - 1, dy, petal, true);
      c.put(dx + 1, dy, petal, true); c.put(dx, dy + 1, petal, true);
      c.put(dx, dy, FL[2], true);
    }
  }
  c.save('meadow_turf_pixel.png');
}

// =========================================================================
// 3. PAVILION JADE TILES (128x128) — Horizontal Overlapping Temple Jade Courses ONLY
//    (pavilion_hero_v1.glb already has real 3D curved tile ribs! Painting horizontal kiln-glazed
//     tile overlap courses aligns 100% with the 3D ribs & avoids vertical double-rib moiré!)
// =========================================================================
{
  const c = makeCanvas(128, 128, false);
  const rng = makeRng(202612143);
  // Restrained, classy antique Wudang temple jade-teal ceramic (NO neon cyan/toothpaste glare!)
  const J = [
    hex('#102124'), // 0 deep course overlap shadow
    hex('#173134'), // 1 dark shaded jade ceramic
    hex('#1f4243'), // 2 deep temple jade base
    hex('#2a5552'), // 3 weathered emerald-jade mid
    hex('#376a62'), // 4 sunlit temple jade
    hex('#4c8276'), // 5 subtle ceramic drip-lip highlight
    hex('#38522d'), // 6 sparse tucked eave moss
  ];
  // 8 horizontal overlapping tile courses (16px tall each), staggered subtly per 16px tile width
  for (let row = 0; row < 8; row++) {
    const y0 = row * 16;
    for (let col = 0; col < 8; col++) {
      const x0 = col * 16;
      const toneShift = ((row * 3 + col * 5) % 4 === 0) ? -1 : (((row + col * 2) % 5 === 0) ? 1 : 0);
      for (let ly = 0; ly < 16; ly++) {
        for (let lx = 0; lx < 16; lx++) {
          let ci;
          if (ly === 0 || ly === 1) ci = 0;       // crisp horizontal overlap shadow line
          else if (ly === 2) ci = 1;               // under-eave shadow band
          else if (ly === 3) ci = 2;
          else if (ly >= 14) ci = 5;               // sunlit overlapping front drip rim
          else if (ly >= 12) ci = 4;
          else ci = 3;
          // Subtle kiln-glaze tone variation per tile block (clean horizontal patina, zero streaks!)
          if (ly >= 3 && ly <= 13) {
            ci = Math.max(1, Math.min(4, ci + toneShift));
          }
          // Subtle 1px dark vertical tile-joint seam
          if (lx === 0 && ly > 1) ci = Math.max(0, ci - 1);
          c.put(x0 + lx, y0 + ly, J[ci], false);
        }
      }
      if (rng.next() < 0.24) {
        c.rect(x0 + 4 + rng.ir(0, 6), y0 + 2, rng.ir(3, 5), 2, J[6], false);
      }
    }
  }
  c.save('pavilion_jade_tiles.png');
}

// =========================================================================
// 3b. WANDERING SWORD PLAZA FLAGSTONE (256x256) — Compact Rugged Weathered Stone Pavers
//     Modeled directly on ws_steam_09.jpg (Wudang Taiji Plaza) & ws_steam_08.jpg!
// =========================================================================
{
  const c = makeCanvas(256, 256, false);
  const rng = makeRng(202612147);
  const INK = hex('#21272b');  // deep weathered mortar crevice
  const MOSS0 = hex('#344c2c'), MOSS1 = hex('#4e6d37');
  // Rich Wandering-Sword weathered temple stone palette (cool slate + warm ash + olive-grey + pale limestone!)
  const STONES = [
    [hex('#464d4f'), hex('#586060'), hex('#6e7572'), hex('#858b84')], // cool slate block
    [hex('#565b55'), hex('#6b7067'), hex('#808476'), hex('#989b8a')], // weathered moss-ash block
    [hex('#636459'), hex('#7a796b'), hex('#908e7c'), hex('#a8a590')], // warm sandstone-grey block
    [hex('#51585a'), hex('#666d6e'), hex('#7b817f'), hex('#939892')], // mid bluestone block
    [hex('#6e6c5e'), hex('#858271'), hex('#9b9682'), hex('#b2ab94')], // sunlit worn limestone block
    [hex('#4c524c'), hex('#5f665d'), hex('#737a6d'), hex('#899080')], // damp olive-slate block
  ];

  // 8 horizontal courses (32px tall each -> ~0.34m in world), 5-6 staggered rugged blocks per row (~0.46m wide)
  const STEP = 2; // crisp 2px native visual pixels (128x128 visual texels!)
  for (let row = 0; row < 8; row++) {
    const y0 = row * 32;
    let x0 = rng.ir(0, 22) * 2;
    const xEnd = x0 + 256;
    while (x0 < xEnd) {
      let bw = rng.ir(18, 28) * 2; // 36..56px wide
      if (xEnd - x0 - bw < 32) bw = xEnd - x0;
      const pal = rng.pick(STONES);
      const chipTL = rng.next() < 0.45, chipBR = rng.next() < 0.40;
      const hasCrack = rng.next() < 0.30;
      const crackX = rng.ir(5, Math.max(6, Math.floor(bw / 2) - 5)) * 2;

      for (let ly = 0; ly < 32; ly += STEP) {
        for (let lx = 0; lx < bw; lx += STEP) {
          let col;
          const isMortar = (ly === 0 || lx === 0)
            || (chipTL && lx === 2 && ly === 2)
            || (chipBR && lx === bw - 2 && ly === 30);
          if (isMortar) {
            col = (rng.next() < 0.14) ? (rng.next() < 0.5 ? MOSS0 : MOSS1) : INK;
          } else if (ly === 2 || lx === 2) {
            // Crisp sunlit chiseled upper-left stone bevel!
            col = (rng.next() < 0.22) ? pal[2] : pal[3];
          } else if (ly === 30 || lx === bw - 2) {
            // Shaded lower-right bevel drop into mortar groove
            col = pal[0];
          } else {
            // Calm, authentic 16-bit Wandering-Sword cut stone face (subtle flat chisel streaks, ZERO polka dots!)
            let idx = 1;
            const h1 = ((Math.imul((x0 + lx) >> 1, 73856093) ^ Math.imul((y0 + ly) >> 1, 19349663)) >>> 0) / 4294967296;
            const streak = ((Math.imul((x0 + lx) >> 3, 2654435761) ^ Math.imul((y0 + ly) >> 1, 1597334677)) >>> 0) / 4294967296;
            if (streak > 0.78) idx = 2;
            else if (streak < 0.16) idx = 0;
            if (h1 > 0.88) idx = Math.min(2, idx + 1);
            else if (h1 < 0.08) idx = Math.max(0, idx - 1);
            // Gentle worn sunlit top-left slope inside block
            if (ly <= 10 && lx <= bw * 0.55 && streak > 0.45) idx = 2;
            if (hasCrack && Math.abs(lx - crackX - Math.floor(ly * 0.2)) <= 1 && ly > 4 && ly < 24) idx = 0;
            col = pal[idx];
          }
          c.rect(x0 + lx, y0 + ly, STEP, STEP, col, true);
        }
      }
      // Sparse tucked crevice moss speck at ~28% of block corners
      if (rng.next() < 0.28) {
        const mx = x0 + 2 + rng.ir(0, 3) * 2;
        c.rect(mx, y0 + 2, 4, 2, MOSS1, true);
        c.rect(mx, y0, 4, 2, MOSS0, true);
      }
      x0 += bw;
    }
  }
  c.save('ws_plaza_flagstone.png');
}

// =========================================================================
// 3c. WANDERING SWORD PAVILION TERRACE FLAGSTONE (256x256) — Refined Imperial Temple Slabs
//     Cool-warm dove limestone square flagstones (NO pinkish-peach bathroom tile!)
// =========================================================================
{
  const c = makeCanvas(256, 256, false);
  const rng = makeRng(202612148);
  const INK = hex('#272e33');
  const STONES = [
    [hex('#5c6365'), hex('#717877'), hex('#868c87'), hex('#9ea39b')], // refined dove-slate
    [hex('#696e6b'), hex('#7e837d'), hex('#94978e'), hex('#aba99d')], // pale imperial limestone
    [hex('#565e61'), hex('#6b7375'), hex('#7f8685'), hex('#969c96')], // cool jade-stone grey
    [hex('#6f7168'), hex('#85867a'), hex('#9b9b8b'), hex('#b0ae9c')], // warm weathered stone
  ];
  const STEP = 2;
  // Clean 4x4 dressed imperial square/near-square slabs (64x64px each) with running half-bond offset!
  for (let row = 0; row < 4; row++) {
    const y0 = row * 64;
    const xOff = (row % 2) * 32;
    for (let col = 0; col < 4; col++) {
      const x0 = xOff + col * 64;
      const pal = rng.pick(STONES);
      for (let ly = 0; ly < 64; ly += STEP) {
        for (let lx = 0; lx < 64; lx += STEP) {
          let pix;
          if (ly === 0 || lx === 0) pix = INK;
          else if (ly === 2 || lx === 2) pix = pal[3];
          else if (ly === 62 || lx === 62) pix = pal[0];
          else if ((ly === 6 || ly === 58 || lx === 6 || lx === 58) && ly >= 6 && ly <= 58 && lx >= 6 && lx <= 58) {
            // Subtle temple dressed inner-chisel frame border (matches classic martial-arts hall floor!)
            pix = (ly === 6 || lx === 6) ? pal[0] : pal[2];
          } else {
            // Calm chiseled imperial temple stone grain (horizontal micro-streaks, ZERO polka dots!)
            const h1 = ((Math.imul((x0 + lx) >> 1, 73856093) ^ Math.imul((y0 + ly) >> 1, 19349663)) >>> 0) / 4294967296;
            const streak = ((Math.imul((x0 + lx) >> 3, 2654435761) ^ Math.imul((y0 + ly) >> 1, 1597334677)) >>> 0) / 4294967296;
            let idx = streak > 0.80 ? 2 : (streak < 0.14 ? 0 : 1);
            if (h1 > 0.90) idx = Math.min(2, idx + 1);
            else if (h1 < 0.07) idx = Math.max(0, idx - 1);
            if (ly <= 18 && lx <= 30 && streak > 0.50) idx = 2;
            pix = pal[idx];
          }
          c.rect(x0 + lx, y0 + ly, STEP, STEP, pix, true);
        }
      }
    }
  }
  c.save('ws_pavilion_flagstone.png');
}

// =========================================================================
// 4. TAIJI PLAZA MOSAIC (256x256 RGBA) — Wandering Sword Wudang Stone Inlay
// =========================================================================
{
  const c = makeCanvas(256, 256, true);
  const CLEAR = [0, 0, 0, 0];
  const INK   = hex('#20262c');
  const YIN0  = hex('#232a32'), YIN1 = hex('#2e3740'), YIN2 = hex('#3d4750');
  const YANG0 = hex('#b0a890'), YANG1 = hex('#cbc3aa'), YANG2 = hex('#ded6be'), YANG3 = hex('#ece5cf');
  const SLATE0 = hex('#3f474a'), SLATE1 = hex('#525b5d'), SLATE2 = hex('#656e6d');
  const GOLD0 = hex('#7d673b'), GOLD1 = hex('#a98c4e'), GOLD2 = hex('#c9ae68'), GOLD3 = hex('#dfd093');

  c.fill(CLEAR);
  const cx = 127.5, cy = 127.5, STEP = 2;
  for (let py = 0; py < 256; py += STEP) {
    for (let px = 0; px < 256; px += STEP) {
      const dx = (px + 0.5) - cx, dy = (py + 0.5) - cy;
      const r = Math.hypot(dx, dy);
      if (r > 124.0) continue;
      const angPos = (Math.atan2(dy, dx) + Math.PI * 2) % (Math.PI * 2);
      const hash = ((Math.sin(px * 12.9898 + py * 78.233) * 43758.5453) % 1 + 1) % 1;
      const radialBlock = Math.floor(angPos / (Math.PI / 12));
      const radialSeam = Math.abs((angPos % (Math.PI / 12))) < 0.018;
      let col = SLATE1;
      if (r >= 120.5) col = INK;
      else if (r >= 115.5) col = (r >= 117.0 && r <= 119.0) ? (hash > 0.35 ? GOLD2 : GOLD1) : SLATE0;
      else if (r >= 112.5) col = INK;
      else if (r >= 64.0) {
        const sectorSize = Math.PI / 4;
        const shifted = (angPos + Math.PI / 8) % (Math.PI * 2);
        const secIdx = Math.floor(shifted / sectorSize) % 8;
        const localA = (shifted % sectorSize) - sectorSize * 0.5;
        col = (hash < 0.32 ? SLATE0 : (hash < 0.78 ? SLATE1 : SLATE2));
        if (Math.abs(Math.abs(localA) - sectorSize * 0.5) < 0.028) col = INK;
        else if (Math.abs(Math.abs(localA) - (sectorSize * 0.5 - 0.032)) < 0.016) col = GOLD0;
        else if (Math.abs(r - 88.0) < 1.2 || radialSeam) col = SLATE0;
        const baguaBits = [7, 3, 5, 1, 6, 2, 4, 0];
        const bits = baguaBits[secIdx];
        const barRadii = [73.0, 88.0, 103.0];
        if (Math.abs(localA) <= 0.255) {
          for (let bi = 0; bi < 3; bi++) {
            const dr = Math.abs(r - barRadii[bi]);
            const isBroken = ((bits >> bi) & 1) === 0;
            if (!(isBroken && Math.abs(localA) < 0.048)) {
              if (dr <= 2.6) col = (r < barRadii[bi] - 1.0) ? GOLD3 : (hash > 0.28 ? GOLD2 : GOLD1);
              else if (dr <= 4.1) col = INK;
            }
          }
        }
      } else if (r >= 60.0) col = (r >= 61.5 && r <= 62.8) ? GOLD2 : INK;
      else if (r >= 57.5) col = INK;
      else {
        const tr = 57.5;
        const dTop = Math.hypot(dx, dy + tr * 0.5), dBot = Math.hypot(dx, dy - tr * 0.5);
        let isYang = dx >= 0;
        if (dTop <= tr * 0.5) isYang = true;
        if (dBot <= tr * 0.5) isYang = false;
        const eyeR = 8.2;
        if (dTop <= eyeR) isYang = false;
        if (dBot <= eyeR) isYang = true;
        const nearTopArc = Math.abs(dTop - tr * 0.5) < 1.5 && dx < 1.0;
        const nearBotArc = Math.abs(dBot - tr * 0.5) < 1.5 && dx > -1.0;
        const nearEye = Math.abs(dTop - eyeR) < 1.4 || Math.abs(dBot - eyeR) < 1.4;
        const stoneRing = (Math.abs(r - 28.0) < 1.0 || Math.abs(r - 44.0) < 1.0) && !nearEye;
        const stoneJoint = ((radialBlock % 2 === 0) && radialSeam && r > 18.0);
        if (nearTopArc || nearBotArc || nearEye) col = INK;
        else if (isYang) {
          col = hash < 0.25 ? YANG1 : (hash < 0.78 ? YANG2 : YANG3);
          if (stoneRing || stoneJoint) col = YANG0;
          if (dy < -20 && hash > 0.55) col = YANG3;
        } else {
          col = hash < 0.30 ? YIN0 : (hash < 0.78 ? YIN1 : YIN2);
          if (stoneRing || stoneJoint) col = INK;
        }
      }
      c.rect(px, py, STEP, STEP, col, false);
    }
  }
  c.save('taiji_mosaic_pixel.png');
}

// =========================================================================
// 5. DRAGON STELE PIXEL ATLAS (256x256) — True 16-bit Pixel Quantization of stele_multiview_ref.png!
//    - Front Dragon Relief : x 0..127,   y 0..255  (64x128 native super-texels -> 2x crisp!)
//    - Back Taiji & Clouds : x 128..255, y 0..143  (64x72  native super-texels)
//    - Side Stratified Rock: x 128..191, y 144..255 (32x56 native super-texels)
//    - Lotus & Fret Base   : x 192..255, y 144..255 (32x56 native super-texels)
// =========================================================================
{
  const ref = decodePng(new URL('../assets/refs/stele_multiview_ref.png', import.meta.url));
  const c = makeCanvas(256, 256, false);

  // Detect the 3 orthographic views automatically by scanning non-studio-white columns
  const isBg = (x, y) => {
    const i = (y * ref.w + x) * ref.ch;
    const r = ref.data[i], g = ref.data[i + 1], b = ref.data[i + 2];
    const mn = Math.min(r, g, b), mx = Math.max(r, g, b);
    return mn > 206 && (mx - mn) < 16;
  };
  const segs = [];
  let inSeg = false, sx = 0;
  for (let x = 0; x < ref.w; x++) {
    let any = false;
    for (let y = 0; y < ref.h; y += 6) if (!isBg(x, y)) { any = true; break; }
    if (any && !inSeg) { inSeg = true; sx = x; }
    else if (!any && inSeg) { if (x - sx > 40) segs.push([sx, x - 1]); inSeg = false; }
  }
  if (inSeg && ref.w - sx > 40) segs.push([sx, ref.w - 1]);
  const views = segs.map(([x0, x1]) => {
    let y0 = ref.h, y1 = 0;
    for (let y = 0; y < ref.h; y++) {
      for (let x = x0; x <= x1; x += 6) {
        if (!isBg(x, y)) { if (y < y0) y0 = y; if (y > y1) y1 = y; break; }
      }
    }
    return { x0, x1, y0, y1, w: x1 - x0 + 1, h: y1 - y0 + 1 };
  });
  console.log('Detected stele_multiview_ref views:', views);

  // Curated 16-bit Wandering-Sword Granite (9 tones) + Moss (5 tones) palette
  const PAL = [
    hex('#1a212b'), hex('#2c3641'), hex('#404c56'), hex('#56636c'),
    hex('#6e7b80'), hex('#889393'), hex('#a5aca6'), hex('#c2c5ba'), hex('#dddcc9'),
    hex('#1e3420'), hex('#33542a'), hex('#4f7835'), hex('#759c43'), hex('#9ec059'),
  ];
  const STONE_ONLY = PAL.slice(0, 9);

  function nearestPal(r, g, b, pal) {
    let best = pal[0], bestD = 1e9;
    for (const p of pal) {
      const dr = r - p[0], dg = g - p[1], db = b - p[2];
      // Perceptual weight prioritizing luminance & green-vs-grey separation
      const d = dr * dr * 0.29 + dg * dg * 0.56 + db * db * 0.15;
      if (d < bestD) { bestD = d; best = p; }
    }
    return best;
  }

  // Area-average crop from ref -> native pixel grid -> relief contrast sharpen -> quantize -> 2x crisp block write!
  function pixelizeCrop(srcRect, dstX, dstY, dstW, dstH, step = 2, allowMoss = true) {
    const gw = Math.floor(dstW / step), gh = Math.floor(dstH / step);
    const gridR = new Float32Array(gw * gh);
    const gridG = new Float32Array(gw * gh);
    const gridB = new Float32Array(gw * gh);
    const gridValid = new Uint8Array(gw * gh);

    for (let gy = 0; gy < gh; gy++) {
      const sy0 = Math.floor(srcRect.y0 + (gy / gh) * srcRect.h);
      const sy1 = Math.max(sy0 + 1, Math.floor(srcRect.y0 + ((gy + 1) / gh) * srcRect.h));
      for (let gx = 0; gx < gw; gx++) {
        const sx0 = Math.floor(srcRect.x0 + (gx / gw) * srcRect.w);
        const sx1 = Math.max(sx0 + 1, Math.floor(srcRect.x0 + ((gx + 1) / gw) * srcRect.w));
        let sr = 0, sg = 0, sb = 0, cnt = 0;
        for (let y = sy0; y < sy1; y++) {
          for (let x = sx0; x < sx1; x++) {
            const idx = (y * ref.w + x) * ref.ch;
            const r = ref.data[idx], g = ref.data[idx + 1], b = ref.data[idx + 2];
            // Ignore near-white studio background so ZERO beige halo bleeds into arched stele corners!
            const mn = Math.min(r, g, b), mx = Math.max(r, g, b);
            if (mn > 206 && (mx - mn) < 16) continue;
            sr += r; sg += g; sb += b; cnt++;
          }
        }
        const k = gy * gw + gx;
        if (cnt > 0) {
          gridR[k] = sr / cnt; gridG[k] = sg / cnt; gridB[k] = sb / cnt;
          gridValid[k] = 1;
        }
      }
    }
    // Inpaint any corner pixels that fell in white studio background from nearest valid stone/moss neighbor
    for (let pass = 0; pass < 14; pass++) {
      let missing = 0;
      for (let gy = 0; gy < gh; gy++) {
        for (let gx = 0; gx < gw; gx++) {
          const k = gy * gw + gx;
          if (gridValid[k]) continue;
          missing++;
          let sr = 0, sg = 0, sb = 0, cnt = 0;
          for (const [ox, oy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
            const nx = gx + ox, ny = gy + oy;
            if (nx >= 0 && nx < gw && ny >= 0 && ny < gh && gridValid[ny * gw + nx]) {
              const nk = ny * gw + nx;
              sr += gridR[nk]; sg += gridG[nk]; sb += gridB[nk]; cnt++;
            }
          }
          if (cnt > 0) {
            gridR[k] = sr / cnt; gridG[k] = sg / cnt; gridB[k] = sb / cnt;
            gridValid[k] = 2;
          }
        }
      }
      for (let i = 0; i < gridValid.length; i++) if (gridValid[i] === 2) gridValid[i] = 1;
      if (missing === 0) break;
    }

    // Crisp unsharp relief contrast boost + palette snap
    for (let gy = 0; gy < gh; gy++) {
      for (let gx = 0; gx < gw; gx++) {
        const k = gy * gw + gx;
        let ar = 0, ag = 0, ab = 0, ac = 0;
        for (const [ox, oy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
          const nx = Math.max(0, Math.min(gw - 1, gx + ox));
          const ny = Math.max(0, Math.min(gh - 1, gy + oy));
          const nk = ny * gw + nx;
          ar += gridR[nk]; ag += gridG[nk]; ab += gridB[nk]; ac++;
        }
        ar /= ac; ag /= ac; ab /= ac;
        // Boost relief detail & micro-contrast so carved dragon scales pop at gameplay distance!
        const sharpen = 1.15;
        let r = gridR[k] + (gridR[k] - ar) * sharpen;
        let g = gridG[k] + (gridG[k] - ag) * sharpen;
        let b = gridB[k] + (gridB[k] - ab) * sharpen;
        // Mild S-curve contrast around mid-grey
        r = 124 + (r - 124) * 1.24;
        g = 126 + (g - 126) * 1.24;
        b = 124 + (b - 124) * 1.22;
        // Boost green chroma on moss pixels so lush moss never turns muddy grey
        const isMossy = allowMoss && (g - Math.max(r, b) > 7 || (g > r + 5 && g > b + 12));
        if (isMossy) { g += 18; r -= 8; b -= 18; }
        const col = nearestPal(
          Math.max(0, Math.min(255, r)),
          Math.max(0, Math.min(255, g)),
          Math.max(0, Math.min(255, b)),
          isMossy ? PAL : STONE_ONLY
        );
        c.rect(dstX + gx * step, dstY + gy * step, step, step, col, false);
      }
    }
  }

  const vFront = views[0], vSide = views[1], vBack = views[2];
  // Front Dragon Slab (top 73% of front view, inset horizontally past loose rock base flare)
  pixelizeCrop({
    x0: Math.round(vFront.x0 + vFront.w * 0.14),
    y0: Math.round(vFront.y0 + vFront.h * 0.01),
    w:  Math.round(vFront.w * 0.72),
    h:  Math.round(vFront.h * 0.72),
  }, 0, 0, 128, 256, 2, true);

  // Back Taiji & Cloud Slab (top 73% of back view)
  pixelizeCrop({
    x0: Math.round(vBack.x0 + vBack.w * 0.14),
    y0: Math.round(vBack.y0 + vBack.h * 0.01),
    w:  Math.round(vBack.w * 0.72),
    h:  Math.round(vBack.h * 0.72),
  }, 128, 0, 128, 144, 2, true);

  // Side Stratified Rock Slab (top 73% of middle side view)
  pixelizeCrop({
    x0: Math.round(vSide.x0 + vSide.w * 0.28),
    y0: Math.round(vSide.y0 + vSide.h * 0.02),
    w:  Math.round(vSide.w * 0.44),
    h:  Math.round(vSide.h * 0.71),
  }, 128, 144, 64, 112, 2, true);

  // Panel D (192..255, 144..255): Crisp hand-crafted 16-bit carved upright lotus petals & cloud-fret stone waist!
  const S = PAL.slice(0, 9);
  const MOSS = PAL.slice(9, 14);
  // Top half (y 144..199): 4 sculpted upright granite lotus petals (16px wide each, zero green striping!)
  c.rect(192, 144, 64, 56, S[2], false);
  c.rect(192, 144, 64, 4, S[1], false);
  c.rect(192, 196, 64, 4, S[0], false);
  for (let k = 0; k < 4; k++) {
    const px0 = 192 + k * 16;
    for (let ly = 4; ly < 52; ly += 2) {
      const t = (ly - 4) / 48;
      const hw = Math.max(2, Math.round(7.0 * Math.sin(Math.pow(t, 0.75) * Math.PI * 0.88)));
      for (let lx = 0; lx < 16; lx += 2) {
        const dx = (lx + 1) - 8;
        let ci = 1;
        if (Math.abs(dx) <= hw) {
          if (Math.abs(dx) >= hw - 1 || ly === 4 || ly >= 50) ci = 0;
          else if (dx < -hw + 3 || ly < 10) ci = 6;
          else if (Math.abs(dx) <= 1 && ly > 10 && ly < 42) ci = 5;
          else if (dx > hw - 3) ci = 2;
          else ci = 4;
        }
        c.rect(px0 + lx, 144 + ly, 2, 2, S[ci], false);
      }
    }
    // Delicate moss dot tucked strictly in upper petal valley
    if (k % 2 === 0) {
      c.rect(px0 + 14, 146, 2, 4, MOSS[2], false);
      c.rect(px0 + 12, 146, 2, 2, MOSS[3], false);
    }
  }
  // Bottom half (y 200..255): Crisp carved Chinese cloud-fret (回字纹) stone pedestal frieze
  c.rect(192, 200, 64, 56, S[3], false);
  c.rect(192, 200, 64, 4, S[6], false);
  c.rect(192, 204, 64, 2, S[0], false);
  c.rect(192, 250, 64, 2, S[0], false);
  c.rect(192, 252, 64, 4, S[5], false);
  for (let k = 0; k < 4; k++) {
    const fx = 192 + k * 16;
    c.rect(fx + 2, 210, 12, 36, S[0], false);
    c.rect(fx + 4, 212,  8, 32, S[5], false);
    c.rect(fx + 6, 216,  4, 24, S[1], false);
    c.rect(fx + 6, 220,  2, 16, S[6], false);
  }

  c.save('dragon_stele_pixel.png');
}
