// Authentic 《逸剑风云决》 (Wandering Sword) Outline-Free Coarse 16-bit Pixel Foliage Sprigs
// Zero black cartoon outlines! Airy, breathable coarse square-pixel leaf clusters matching
// ws_steam_02.jpg (willow), ws_steam_05.jpg (autumn maple), and ws_steam_07.jpg (tall pines).
// Outputs:
//   - assets/textures/pixel/ws_sprig_maple.png    (32x32 RGBA)
//   - assets/textures/pixel/ws_sprig_pine.png     (40x24 RGBA)
//   - assets/textures/pixel/ws_sprig_willow.png   (32x48 RGBA)
//   - assets/textures/pixel/ws_sprig_camphor.png  (32x32 RGBA)
// Run: node blender_assets/build_ws_foliage_sprigs.mjs

import { writeFileSync, mkdirSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';

const OUT = new URL('../assets/textures/pixel/', import.meta.url);
mkdirSync(OUT, { recursive: true });

function makeRng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (Math.imul(1664525, s) + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

function uint32(n) { const b = Buffer.alloc(4); b.writeUInt32BE(n >>> 0); return b; }
function chunk(type, bytes) {
  const body = Buffer.concat([Buffer.from(type), bytes]);
  return Buffer.concat([uint32(bytes.length), body, uint32(crc32(body))]);
}
function saveRGBA(name, w, h, buf) {
  const stride = w * 4 + 1;
  const raw = Buffer.alloc(stride * h);
  for (let y = 0; y < h; y++) {
    raw[y * stride] = 0;
    buf.copy(raw, y * stride + 1, y * w * 4, (y + 1) * w * 4);
  }
  const ihdr = Buffer.concat([uint32(w), uint32(h), Buffer.from([8, 6, 0, 0, 0])]);
  writeFileSync(
    new URL(name, OUT),
    Buffer.concat([
      Buffer.from('89504e470d0a1a0a', 'hex'),
      chunk('IHDR', ihdr),
      chunk('IDAT', deflateSync(raw, { level: 9 })),
      chunk('IEND', Buffer.alloc(0)),
    ])
  );
}

function makeCanvas(w, h) {
  const buf = Buffer.alloc(w * h * 4); // RGBA transparent
  const set = (x, y, hex) => {
    const ix = Math.round(x), iy = Math.round(y);
    if (ix < 0 || ix >= w || iy < 0 || iy >= h) return;
    const i = (iy * w + ix) * 4;
    buf[i]     = (hex >> 16) & 255;
    buf[i + 1] = (hex >> 8) & 255;
    buf[i + 2] = hex & 255;
    buf[i + 3] = 255;
  };
  const rect = (x, y, rw, rh, hex) => {
    for (let dy = 0; dy < rh; dy++)
      for (let dx = 0; dx < rw; dx++)
        set(x + dx, y + dy, hex);
  };
  return { w, h, buf, set, rect };
}

// =========================================================================
// 1. AUTUMN MAPLE SPRIG (32x32) — exact ws_steam_05.jpg airy pixel autumn cluster
//    NO black outline! Scattered 2x2 / 3x2 crimson-tangerine-gold leaf bursts with open air!
// =========================================================================
{
  const c = makeCanvas(32, 32);
  const rng = makeRng(5011);
  // Subtle slender dark-umber inner twig fork
  const twig = 0x3b2219;
  for (let y = 14; y <= 27; y++) c.set(16 + Math.round((y - 20) * 0.12), y, twig);
  for (let t = 0; t <= 7; t++) {
    c.set(16 - t, 17 - Math.round(t * 0.55), twig);
    c.set(16 + t, 18 - Math.round(t * 0.5), twig);
  }
  const pal = [0x5e1d14, 0x8f2d14, 0xc24c17, 0xe48022, 0xf2b542];
  // 68 loose angular maple-leaf pixel clusters concentrated in airy cloud, open sky breathing between clusters!
  const spots = [];
  for (let k = 0; k < 68; k++) {
    const ang = rng() * Math.PI * 2;
    const rad = Math.pow(rng(), 0.56) * 12.6;
    const cx = 15.5 + Math.cos(ang) * rad;
    const cy = 15.0 + Math.sin(ang) * rad * 0.90;
    if (cx < 2 || cx > 29 || cy < 2 || cy > 28) continue;
    // Higher & upper-left leaves catch warm tangerine/gold sunlight; lower/inner sit in deep burnt-rust shadow!
    const light = (1.0 - (cy - 2) / 26) * 0.65 + (1.0 - (cx - 2) / 28) * 0.20 + rng() * 0.35;
    const ci = Math.max(0, Math.min(4, Math.floor(light * 4.5)));
    spots.push({ cx, cy, ci });
  }
  // Draw deeper shadows first, bright sunlit leaf clusters on top
  spots.sort((a, b) => a.ci - b.ci);
  for (const s of spots) {
    const col = pal[s.ci];
    const colHi = pal[Math.min(4, s.ci + 1)];
    const shape = Math.floor(rng() * 3);
    const x = Math.round(s.cx), y = Math.round(s.cy);
    if (shape === 0) {
      // Classic 3x2 jagged pixel leaf tuft
      c.set(x, y, col); c.set(x + 1, y, colHi); c.set(x - 1, y + 1, col); c.set(x, y + 1, col);
      if (rng() > 0.45) c.set(x + 1, y - 1, colHi);
    } else if (shape === 1) {
      // Plus/star 5-pixel maple tip
      c.set(x, y, col); c.set(x - 1, y, col); c.set(x + 1, y, colHi); c.set(x, y - 1, colHi); c.set(x, y + 1, col);
    } else {
      // Diagonal twin leaf cluster
      c.rect(x, y, 2, 2, col);
      c.set(x + (rng() > 0.5 ? 2 : -1), y - 1, colHi);
    }
  }
  saveRGBA('ws_sprig_maple.png', 32, 32, c.buf);
}

// =========================================================================
// 2. MOUNTAIN PINE BOUGH SPRAY (40x24) — exact ws_steam_07.jpg feathery horizontal pine needles!
//    NO cartoon outline, NO neon yellow! Deep spruce-pine ink greens & spiky airy needle silhouette!
// =========================================================================
{
  const c = makeCanvas(40, 24);
  const rng = makeRng(7022);
  const bark = 0x261c16;
  const pal = [0x0f2018, 0x1b3623, 0x2d502b, 0x486b33, 0x678540];

  // Horizontal tapering pine bough twig spine
  for (let x = 3; x <= 36; x++) {
    const y = Math.round(13 + Math.sin(x * 0.16) * 1.2);
    c.set(x, y, bark);
    if (x < 18) c.set(x, y + 1, bark);
  }
  // 98 radiating feathery spiky pixel pine-needle tufts along horizontal bough (wider in middle, spiky airy tips!)
  const tufts = [];
  for (let k = 0; k < 98; k++) {
    const u = rng(); // 0..1 along bough length
    const bx = 3 + u * 34;
    const env = Math.sin(Math.pow(u, 0.85) * Math.PI); // natural taper at base & tip
    const spreadY = (2.5 + env * 7.8);
    const by = 12.2 + (rng() - 0.54) * 2.0 * spreadY;
    if (bx < 1 || bx > 38 || by < 1 || by > 22) continue;
    const sun = (1.0 - (by - 1) / 21) * 0.72 + rng() * 0.34;
    const ci = Math.max(0, Math.min(4, Math.floor(sun * 4.3)));
    tufts.push({ bx, by, ci, u });
  }
  tufts.sort((a, b) => a.ci - b.ci);
  for (const t of tufts) {
    const x = Math.round(t.bx), y = Math.round(t.by);
    const col = pal[t.ci];
    const tip = pal[Math.min(4, t.ci + 1)];
    // Feathery spiky pine-needle bursts (upward/outward 1px spikes -> unmistakable Wandering-Sword pine texture!)
    c.set(x, y, col);
    c.set(x + 1, y, col);
    if (y <= 12) {
      // Upper needles fan upward
      c.set(x, y - 1, tip);
      if (rng() > 0.35) c.set(x + (rng() > 0.5 ? 1 : -1), y - 2, tip);
      if (rng() > 0.50) c.set(x + 2, y - 1, col);
    } else {
      // Lower needles hang slightly downward in deep shadow
      c.set(x, y + 1, col);
      if (rng() > 0.40) c.set(x + (rng() > 0.5 ? 1 : -1), y + 2, pal[Math.max(0, t.ci - 1)]);
    }
  }
  saveRGBA('ws_sprig_pine.png', 40, 24, c.buf);
}

// =========================================================================
// 3. WEEPING WILLOW CURTAIN FROND (32x48) — exact ws_steam_02.jpg cascading dotted-pixel willow!
//    Slender hanging dark-green to soft-olive willow strands with open air between tendrils!
// =========================================================================
{
  const c = makeCanvas(32, 48);
  const rng = makeRng(2033);
  const pal = [0x1c331b, 0x315223, 0x4b722d, 0x6f923d, 0x92ac4f];
  const stem = 0x2b3e1f;

  // 10 delicate gracefully curving vertical hanging strands of varying lengths (24..44px)
  const strands = [
    { x0:  4, len: 31, sway: -0.05 },
    { x0:  7, len: 41, sway: -0.03 },
    { x0: 10, len: 36, sway: -0.02 },
    { x0: 13, len: 45, sway:  0.00 },
    { x0: 16, len: 44, sway:  0.01 },
    { x0: 19, len: 42, sway:  0.02 },
    { x0: 22, len: 39, sway:  0.03 },
    { x0: 25, len: 43, sway:  0.04 },
    { x0: 28, len: 32, sway:  0.06 },
  ];
  for (const st of strands) {
    const startY = 1 + Math.floor(rng() * 4);
    for (let dy = 0; dy < st.len; dy++) {
      const y = startY + dy;
      if (y >= 47) break;
      const t = dy / st.len;
      const x = Math.round(st.x0 + Math.sin(dy * 0.14 + st.x0) * 0.9 + dy * st.sway);
      // Intermittent thin stem core
      if (dy % 2 === 0 || dy < st.len - 5) c.set(x, y, stem);
      // Alternating tiny pixel willow leaves sprouting down both sides of the tendril
      if (dy % 2 === 0 || rng() > 0.35) {
        const sun = (1.0 - t * 0.42) * 0.65 + (1.0 - Math.abs(st.x0 - 15) / 16) * 0.15 + rng() * 0.35;
        const ci = Math.max(0, Math.min(4, Math.floor(sun * 4.2)));
        const side = ((dy >> 1) & 1) ? 1 : -1;
        c.set(x, y, pal[ci]);
        if (t < 0.88) {
          c.set(x + side, y, pal[Math.min(4, ci + (rng() > 0.5 ? 1 : 0))]);
          if (rng() > 0.55 && t < 0.72) {
            c.set(x + side, y + 1, pal[Math.max(0, ci - 1)]);
          }
        }
      }
    }
  }
  saveRGBA('ws_sprig_willow.png', 32, 48, c.buf);
}

// =========================================================================
// 4. CENTURY CAMPHOR PIXEL LEAF CLUSTER (32x32) — authentic 《逸剑风云决》 ancient village shade tree!
//    Zero black cartoon outline! Airy breathable 2x2 / 3x2 bold 16-bit square leaf bursts in
//    restrained deep-jade / olive-moss / dusty-sage tones + subtle dark gnarled inner twig fork!
// =========================================================================
{
  const c = makeCanvas(32, 32);
  const rng = makeRng(8049);
  const twig = 0x261d17;
  // Subtle dark gnarled inner branch fork peeking organically through the open leaf clusters
  for (let y = 16; y <= 27; y++) c.set(16 + Math.round((y - 21) * 0.14), y, twig);
  for (let t = 0; t <= 6; t++) {
    c.set(16 - t, 18 - Math.round(t * 0.45), twig);
    c.set(16 + t, 17 - Math.round(t * 0.50), twig);
  }
  // Restrained historic 《逸剑风云决》 ancient camphor palette (deep ink-jade -> weathered olive-moss -> dusty sunlit sage)
  const pal = [0x15281d, 0x233f27, 0x38582f, 0x547439, 0x769148];
  const leaves = [];
  // 64 bold airy leaf-sprig bursts (leaving natural sky-breathing gaps matching maple & willow!)
  for (let k = 0; k < 64; k++) {
    const ang = rng() * Math.PI * 2;
    const rad = Math.pow(rng(), 0.56) * 12.4;
    const cx = 15.5 + Math.cos(ang) * rad;
    const cy = 14.8 + Math.sin(ang) * rad * 0.88;
    if (cx < 2 || cx > 29 || cy < 2 || cy > 28) continue;
    const sun = (1.0 - (cy - 2) / 26) * 0.64 + (1.0 - (cx - 2) / 27) * 0.22 + rng() * 0.34;
    const ci = Math.max(0, Math.min(4, Math.floor(sun * 4.35)));
    leaves.push({ cx, cy, ci });
  }
  leaves.sort((a, b) => a.ci - b.ci);
  for (const lf of leaves) {
    const x = Math.round(lf.cx), y = Math.round(lf.cy);
    const col = pal[lf.ci];
    const hi = pal[Math.min(4, lf.ci + 1)];
    const sh = pal[Math.max(0, lf.ci - 1)];
    const shape = Math.floor(rng() * 3);
    if (shape === 0) {
      // Bold 3x2 jagged camphor leaf cluster (unmistakable 16-bit square pixel silhouette)
      c.rect(x, y, 2, 2, col);
      c.set(x + 2, y, hi);
      c.set(x - 1, y + 1, sh);
    } else if (shape === 1) {
      // Star/tuft 5-pixel leaf spray
      c.set(x, y, col); c.set(x - 1, y, sh); c.set(x + 1, y, hi);
      c.set(x, y - 1, hi); c.set(x, y + 1, sh);
    } else {
      // Offset twin leaf block with warm tip
      c.rect(x, y, 2, 2, col);
      c.set(x + (rng() > 0.5 ? 2 : -1), y - 1, hi);
      if (rng() > 0.5) c.set(x + 1, y + 2, sh);
    }
  }
  saveRGBA('ws_sprig_camphor.png', 32, 32, c.buf);
}

console.log('BUILT_WS_SPRIGS maple(32x32) pine(40x24) willow(32x48) camphor(32x32)');
