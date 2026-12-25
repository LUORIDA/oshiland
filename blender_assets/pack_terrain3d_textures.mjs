// Pack 4 Nano Banana 3 decomposed 256x256 seamless pixel textures into native Terrain3D v1.1 format:
//   - tex_N_<name>_albedo.png : RGB = crisp 16-bit sRGB albedo, A = height map (bright = raised, dark = crevice)
//   - tex_N_<name>_normal.png : RGB = subtle tangent-space pixel normal, A = roughness (0.90-0.96 matte HD-2D)
// All textures share exact 256x256 RGBA8 format + mipmaps so Terrain3D's GPU Texture2DArray loads cleanly!

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve, join, basename } from 'node:path';
import { inflateSync, deflateSync, crc32 } from 'node:zlib';

const { abs, min, max, round, sqrt } = Math;

function decodePNG(buf) {
  let pos = 8, w = 0, h = 0, colorType = 6;
  const idat = [];
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos);
    const type = buf.subarray(pos + 4, pos + 8).toString('ascii');
    const data = buf.subarray(pos + 8, pos + 8 + len);
    pos += 12 + len;
    if (type === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); colorType = data[9]; }
    else if (type === 'IDAT') idat.push(data);
    else if (type === 'IEND') break;
  }
  const bpp = colorType === 6 ? 4 : 3;
  const stride = w * bpp;
  const raw = inflateSync(Buffer.concat(idat));
  const out = new Uint8Array(w * h * 4);
  const prev = new Uint8Array(stride);
  const cur = new Uint8Array(stride);
  const paeth = (a, b, c) => {
    const p = a + b - c;
    const pa = abs(p - a), pb = abs(p - b), pc = abs(p - c);
    return pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
  };
  for (let y = 0; y < h; y++) {
    const rowOff = y * (stride + 1);
    const ftype = raw[rowOff];
    for (let i = 0; i < stride; i++) {
      const x = raw[rowOff + 1 + i];
      const a = i >= bpp ? cur[i - bpp] : 0;
      const b = prev[i];
      const c = i >= bpp ? prev[i - bpp] : 0;
      let val = x;
      if (ftype === 1) val = (x + a) & 0xff;
      else if (ftype === 2) val = (x + b) & 0xff;
      else if (ftype === 3) val = (x + ((a + b) >> 1)) & 0xff;
      else if (ftype === 4) val = (x + paeth(a, b, c)) & 0xff;
      cur[i] = val;
    }
    for (let x = 0; x < w; x++) {
      const si = x * bpp, di = (y * w + x) * 4;
      out[di] = cur[si]; out[di + 1] = cur[si + 1]; out[di + 2] = cur[si + 2]; out[di + 3] = 255;
    }
    prev.set(cur);
  }
  return { w, h, data: out };
}

function uint32(n) { const b = Buffer.alloc(4); b.writeUInt32BE(n >>> 0); return b; }
function makeChunk(type, bytes) {
  const body = Buffer.concat([Buffer.from(type), bytes]);
  return Buffer.concat([uint32(bytes.length), body, uint32(crc32(body))]);
}
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc(h * (1 + w * 4));
  for (let y = 0; y < h; y++) {
    const rowOff = y * (1 + w * 4);
    raw[rowOff] = 0;
    for (let x = 0; x < w * 4; x++) raw[rowOff + 1 + x] = rgba[y * w * 4 + x];
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    makeChunk('IHDR', ihdr),
    makeChunk('IDAT', deflateSync(raw, { level: 9 })),
    makeChunk('IEND', Buffer.alloc(0)),
  ]);
}

function writeImport(pngPath, isNormal) {
  const rel = pngPath.replace(/\\/g, '/');
  const resPath = 'res://' + rel.slice(rel.indexOf('assets/'));
  // Terrain3D requires uncompressed RGBA8 (compress/mode=0) with mipmaps enabled and identical format across all slots!
  const body = `[remap]

importer="texture"
type="CompressedTexture2D"
metadata={
"vram_texture": false
}

[deps]

source_file="${resPath}"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
`;
  writeFileSync(pngPath + '.import', body, 'utf8');
}

const SRC = resolve('d:/project/XianxiaHD2D/assets/textures/pixel');
const OUT = resolve('d:/project/XianxiaHD2D/assets/terrain_v2/textures');
mkdirSync(OUT, { recursive: true });

const specs = [
  { id: 0, src: 'v2_meadow_turf.png',  name: 'tex_0_meadow', normalStrength: 0.75, baseRough: 0.94, heightGamma: 0.90 },
  { id: 1, src: 'v2_cobble_plaza.png', name: 'tex_1_cobble', normalStrength: 1.35, baseRough: 0.90, heightGamma: 1.15 },
  { id: 2, src: 'v2_cliff_stone.png',  name: 'tex_2_cliff',  normalStrength: 1.65, baseRough: 0.92, heightGamma: 1.10 },
  { id: 3, src: 'v2_dirt_trail.png',   name: 'tex_3_dirt',   normalStrength: 0.85, baseRough: 0.95, heightGamma: 0.95 },
];

for (const sp of specs) {
  const img = decodePNG(readFileSync(join(SRC, sp.src)));
  const { w, h, data } = img;
  const lum = new Float32Array(w * h);
  let lo = 1.0, hi = 0.0;
  for (let i = 0; i < w * h; i++) {
    const l = (data[i * 4] * 0.299 + data[i * 4 + 1] * 0.587 + data[i * 4 + 2] * 0.114) / 255.0;
    lum[i] = l;
    if (l < lo) lo = l;
    if (l > hi) hi = l;
  }
  const span = max(0.08, hi - lo);
  const height = new Float32Array(w * h);
  for (let i = 0; i < w * h; i++) {
    const normL = min(1.0, max(0.0, (lum[i] - lo) / span));
    height[i] = Math.pow(normL, sp.heightGamma);
  }

  const albedoOut = new Uint8Array(w * h * 4);
  const normalOut = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    const ym = (y + h - 1) % h, yp = (y + 1) % h;
    for (let x = 0; x < w; x++) {
      const xm = (x + w - 1) % w, xp = (x + 1) % w;
      const i = y * w + x;
      // Albedo RGB + Height A
      albedoOut[i * 4]     = data[i * 4];
      albedoOut[i * 4 + 1] = data[i * 4 + 1];
      albedoOut[i * 4 + 2] = data[i * 4 + 2];
      albedoOut[i * 4 + 3] = min(255, max(16, round(height[i] * 255)));

      // Sobel tangent-space normal + matte HD-2D roughness in Alpha
      const tl = height[ym * w + xm], tc = height[ym * w + x], tr = height[ym * w + xp];
      const ml = height[y  * w + xm],                          mr = height[y  * w + xp];
      const bl = height[yp * w + xm], bc = height[yp * w + x], br = height[yp * w + xp];
      const dx = ((tr + 2 * mr + br) - (tl + 2 * ml + bl)) * sp.normalStrength;
      const dy = ((bl + 2 * bc + br) - (tl + 2 * tc + tr)) * sp.normalStrength;
      let nx = -dx, ny = -dy, nz = 1.0;
      const invLen = 1.0 / sqrt(nx * nx + ny * ny + nz * nz);
      nx *= invLen; ny *= invLen; nz *= invLen;
      normalOut[i * 4]     = min(255, max(0, round((nx * 0.5 + 0.5) * 255)));
      normalOut[i * 4 + 1] = min(255, max(0, round((ny * 0.5 + 0.5) * 255)));
      normalOut[i * 4 + 2] = min(255, max(0, round((nz * 0.5 + 0.5) * 255)));
      normalOut[i * 4 + 3] = min(255, max(0, round(sp.baseRough * 255)));
    }
  }

  const aPath = join(OUT, `${sp.name}_albedo.png`);
  const nPath = join(OUT, `${sp.name}_normal.png`);
  writeFileSync(aPath, encodePNG(w, h, albedoOut));
  writeFileSync(nPath, encodePNG(w, h, normalOut));
  writeImport(aPath, false);
  writeImport(nPath, true);
  console.log(`Packed Terrain3D Slot ${sp.id}: ${basename(aPath)} + ${basename(nPath)} (${w}x${h})`);
}
