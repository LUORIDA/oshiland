// Upgrade blocky 32x32 tree leaf sprigs to crisp 128x128 botanical HD-2D pixel clusters!
// Matches fine painterly leaf density of ref_crop_mill.png & ref_crop_pavilion.png (ZERO Minecraft blocks!).
// Run: node blender_assets/upgrade_tree_sprigs.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync, crc32 } from 'node:zlib';

const { sin, cos, atan2, hypot, floor, min, max, pow, abs, PI } = Math;

function mulberry32(a) {
  return function() {
    a |= 0; a = a + 0x6D2B79F5 | 0;
    let t = Math.imul(a ^ a >>> 15, 1 | a);
    t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;
    return ((t ^ t >>> 14) >>> 0) / 4294967296;
  };
}

function makeCanvas(W, H) {
  const buf = new Uint8Array(W * H * 4);
  const setPx = (x, y, r, g, b, a = 255) => {
    const ix = x | 0, iy = y | 0;
    if (ix < 0 || ix >= W || iy < 0 || iy >= H) return;
    const i = (iy * W + ix) * 4;
    const sa = a / 255;
    if (sa >= 0.99 || buf[i + 3] === 0) {
      buf[i] = max(0, min(255, r | 0));
      buf[i + 1] = max(0, min(255, g | 0));
      buf[i + 2] = max(0, min(255, b | 0));
      buf[i + 3] = max(0, min(255, a | 0));
    } else {
      const da = buf[i + 3] / 255;
      const oa = sa + da * (1 - sa);
      if (oa > 0) {
        buf[i]     = ((r * sa + buf[i]     * da * (1 - sa)) / oa) | 0;
        buf[i + 1] = ((g * sa + buf[i + 1] * da * (1 - sa)) / oa) | 0;
        buf[i + 2] = ((b * sa + buf[i + 2] * da * (1 - sa)) / oa) | 0;
        buf[i + 3] = (oa * 255) | 0;
      }
    }
  };
  return { W, H, buf, setPx };
}

function savePNG(path, W, H, buf) {
  const stride = W * 4 + 1;
  const raw = Buffer.alloc(stride * H);
  for (let y = 0; y < H; y++) {
    raw[y * stride] = 0;
    raw.set(buf.subarray(y * W * 4, (y + 1) * W * 4), y * stride + 1);
  }
  const u32 = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; };
  const chunk = (t, d) => {
    const body = Buffer.concat([Buffer.from(t), d]);
    return Buffer.concat([u32(d.length), body, u32(crc32(body))]);
  };
  const ihdr = Buffer.concat([u32(W), u32(H), Buffer.from([8, 6, 0, 0, 0])]);
  writeFileSync(path, Buffer.concat([
    Buffer.from('89504e470d0a1a0a', 'hex'),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]));
}

function drawLine(cv, x0, y0, x1, y1, col, rad = 1) {
  const steps = max(1, Math.ceil(hypot(x1 - x0, y1 - y0) * 1.5));
  for (let s = 0; s <= steps; s++) {
    const t = s / steps;
    const cx = x0 + (x1 - x0) * t;
    const cy = y0 + (y1 - y0) * t;
    for (let dy = -rad; dy <= rad; dy++) {
      for (let dx = -rad; dx <= rad; dx++) {
        if (dx * dx + dy * dy <= rad * rad + 0.3) {
          cv.setPx(cx + dx, cy + dy, col[0], col[1], col[2], 255);
        }
      }
    }
  }
}

// 1. CRISP 128x128 5-POINTED AUTUMN RED MAPLE LEAF CLUSTER (ref_crop_pavilion.png top-right!)
{
  const W = 128, H = 128;
  const cv = makeCanvas(W, H);
  const rng = mulberry32(202601);
  // Subtle dark woody twigs at center
  drawLine(cv, 64, 114, 62, 54, [58, 32, 24], 1.5);
  drawLine(cv, 63, 78, 36, 56, [58, 32, 24], 1.0);
  drawLine(cv, 63, 74, 92, 54, [58, 32, 24], 1.0);

  const pal = [
    [98, 22, 14],   // deep shadowed burgundy
    [138, 34, 18],  // rich crimson
    [176, 48, 22],  // classic maple scarlet
    [206, 76, 26],  // warm sunlit vermilion
    [224, 112, 38], // bright autumn gold-orange tip
  ];

  // Draw 22 authentic 5-lobed palmate maple leaves layered back-to-front (dark underside -> bright top!)
  const leaves = [];
  for (let i = 0; i < 24; i++) {
    const ang = rng() * PI * 2;
    const rad = pow(rng(), 0.65) * 38;
    const cx = 64 + cos(ang) * rad;
    const cy = 62 + sin(ang) * rad * 0.92;
    const sz = 13 + rng() * 11;
    const rot = (rng() - 0.5) * 1.9;
    // Higher & upper-left leaves catch warmer brighter sunlight!
    const sun = max(0, min(1, (108 - cy) / 92 * 0.68 + (100 - cx) / 110 * 0.32 + (rng() - 0.5) * 0.25));
    leaves.push({ cx, cy, sz, rot, sun });
  }
  leaves.sort((a, b) => a.sun - b.sun);

  for (const lf of leaves) {
    const r0 = Math.ceil(lf.sz + 3);
    const c = pal[min(pal.length - 1, floor(lf.sun * pal.length))];
    const dark = [max(28, c[0] * 0.62), max(10, c[1] * 0.58), max(8, c[2] * 0.60)];
    const hi   = [min(250, c[0] * 1.16), min(220, c[1] * 1.24), min(160, c[2] * 1.15)];
    const ca = cos(-lf.rot), sa = sin(-lf.rot);
    for (let dy = -r0; dy <= r0; dy++) {
      for (let dx = -r0; dx <= r0; dx++) {
        // Rotate into local leaf frame (tip up = -y)
        const lx = (dx * ca - dy * sa) / lf.sz;
        const ly = (dx * sa + dy * ca) / lf.sz;
        const rr = hypot(lx, ly);
        if (rr > 1.15) continue;
        // 5-pointed palmate maple silhouette polar function!
        const a = atan2(-ly, lx); // +PI/2 is center lobe pointing UP
        let lobe = 0.0;
        const lobeDirs = [PI * 0.5, PI * 0.18, PI * 0.82, -PI * 0.14, PI * 1.14];
        const lobeLens = [1.05, 0.86, 0.86, 0.56, 0.56];
        for (let k = 0; k < 5; k++) {
          let da = a - lobeDirs[k];
          while (da > PI) da -= 2 * PI;
          while (da < -PI) da += 2 * PI;
          const w = k < 3 ? 0.34 : 0.38;
          const v = pow(max(0, 1 - abs(da) / w), 1.35) * lobeLens[k];
          if (v > lobe) lobe = v;
        }
        const edge = max(0.32, lobe);
        if (rr < edge) {
          const isOutline = rr > edge - 0.13;
          const isMidrib = abs(lx) < 0.07 && ly < 0.15 && ly > -0.65;
          const isLit = ly < -0.10 && rr > 0.32 && !isOutline;
          const col = isOutline ? dark : (isMidrib ? dark : (isLit ? hi : c));
          cv.setPx(lf.cx + dx, lf.cy + dy, col[0], col[1], col[2], 255);
        }
      }
    }
  }
  savePNG(new URL('../assets/textures/pixel/ws_sprig_maple.png', import.meta.url), W, H, cv.buf);
  console.log('UPGRADED ws_sprig_maple.png 128x128');
}

// 2. CRISP 128x192 FINE WEEPING WILLOW DRAPING FRONDS (ref_crop_mill.png top-right!)
{
  const W = 128, H = 192;
  const cv = makeCanvas(W, H);
  const rng = mulberry32(202602);
  const strands = 9;
  for (let s = 0; s < strands; s++) {
    const sx = 12 + (s / (strands - 1)) * 104 + (rng() - 0.5) * 6;
    const yStart = 4 + rng() * 14;
    const yEnd = 132 + rng() * 54;
    const swayA = (rng() - 0.5) * 8;
    // Thin olive hanging vine stem
    let prevX = sx, prevY = yStart;
    for (let y = yStart; y <= yEnd; y += 4) {
      const t = (y - yStart) / max(1, yEnd - yStart);
      const x = sx + sin(t * PI * 1.4 + s) * 3.5 + swayA * t;
      drawLine(cv, prevX, prevY, x, y, [56, 76, 30], 0.8);
      prevX = x; prevY = y;
      // Pairs of delicate pointed lancet willow leaves hanging down-outward!
      for (const side of [-1, 1]) {
        if (rng() < 0.16) continue;
        const len = (7 + rng() * 5.5) * (1.0 - t * 0.25);
        const wid = 2.1 + rng() * 1.0;
        const ang = PI * 0.5 + side * (0.28 + rng() * 0.34);
        const sun = max(0, min(1, (1.0 - t * 0.55) * 0.7 + rng() * 0.3));
        const r = (58 + sun * 78) | 0;
        const g = (84 + sun * 82) | 0;
        const b = (28 + sun * 30) | 0;
        const dr = (r * 0.65) | 0, dg = (g * 0.68) | 0, db = (b * 0.62) | 0;
        const ca = cos(ang), sa = sin(ang);
        for (let u = 0; u <= len; u += 0.6) {
          const f = u / len;
          const halfW = wid * sin(f * PI);
          for (let v = -halfW; v <= halfW; v += 0.6) {
            const px = x + ca * u - sa * v;
            const py = y + sa * u + ca * v;
            const edge = abs(v) > halfW * 0.62;
            cv.setPx(px, py, edge ? dr : r, edge ? dg : g, edge ? db : b, 255);
          }
        }
      }
    }
  }
  savePNG(new URL('../assets/textures/pixel/ws_sprig_willow.png', import.meta.url), W, H, cv.buf);
  console.log('UPGRADED ws_sprig_willow.png 128x192');
}

// 3. CRISP 128x128 SLENDER FAN-CLUSTER BAMBOO LEAVES (ref_crop_bridge.png / concept bottom-left!)
{
  const W = 128, H = 128;
  const cv = makeCanvas(W, H);
  const rng = mulberry32(202603);
  const tufts = [
    [64, 52, 8], [38, 62, 6], [90, 60, 6], [58, 34, 6], [72, 76, 5],
  ];
  for (const [tx, ty, count] of tufts) {
    for (let i = 0; i < count; i++) {
      const ang = -PI * 0.15 + (i / max(1, count - 1)) * PI * 1.25 + (rng() - 0.5) * 0.25;
      const len = 24 + rng() * 18;
      const wid = 3.2 + rng() * 1.4;
      const sun = max(0, min(1, (105 - ty) / 90 * 0.6 + rng() * 0.4));
      const r = (46 + sun * 58) | 0;
      const g = (84 + sun * 70) | 0;
      const b = (28 + sun * 22) | 0;
      const dr = (r * 0.62) | 0, dg = (g * 0.65) | 0, db = (b * 0.62) | 0;
      const ca = cos(ang), sa = sin(ang);
      for (let u = 0; u <= len; u += 0.55) {
        const f = u / len;
        // Graceful slight downward arch at bamboo leaf tip
        const droop = f * f * 5.2;
        const halfW = wid * pow(sin(f * PI), 0.78);
        for (let v = -halfW; v <= halfW; v += 0.55) {
          const px = tx + ca * u - sa * v;
          const py = ty + sa * u + ca * v + droop;
          const edge = abs(v) > halfW * 0.65;
          cv.setPx(px, py, edge ? dr : r, edge ? dg : g, edge ? db : b, 255);
        }
      }
    }
  }
  savePNG(new URL('../assets/textures/pixel/ws_sprig_bamboo.png', import.meta.url), W, H, cv.buf);
  console.log('UPGRADED ws_sprig_bamboo.png 128x128');
}

// 4. CRISP 128x96 LAYERED PINE NEEDLE FAN CLUSTER
{
  const W = 128, H = 96;
  const cv = makeCanvas(W, H);
  const rng = mulberry32(202604);
  const pads = [[64, 58, 18], [36, 56, 14], [92, 56, 14], [52, 38, 15], [78, 40, 15], [64, 28, 13]];
  for (const [cx, cy, n] of pads) {
    const sun = max(0, min(1, (76 - cy) / 56));
    for (let i = 0; i < n; i++) {
      const ang = -PI * 0.92 + (i / max(1, n - 1)) * PI * 0.84 + (rng() - 0.5) * 0.15;
      const len = 14 + rng() * 11;
      const r = (44 + sun * 52 + rng() * 14) | 0;
      const g = (76 + sun * 58 + rng() * 14) | 0;
      const b = (40 + sun * 22 + rng() * 10) | 0;
      drawLine(cv, cx, cy, cx + cos(ang) * len, cy + sin(ang) * len * 0.82, [r, g, b], 1.3);
    }
  }
  savePNG(new URL('../assets/textures/pixel/ws_sprig_pine.png', import.meta.url), W, H, cv.buf);
  console.log('UPGRADED ws_sprig_pine.png 128x96');
}
