// 演武堂青铜木甲斗笠武傀 — 16-bit 8方向像素图集与法线贴图光栅化器
// 严格对齐主角 oshi_base_v1 (mortal_12/render.mjs) 的 23.5° 俯视正交投影、1.54 px/unit 像素颗粒度与 0x201c29 1px 轮廓线。
// 纯 Node.js + zlib，无外部依赖。
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'

process.chdir(import.meta.dirname)
const { tones, clip_eyes, model, clips } = JSON.parse(fs.readFileSync('poses.json', 'utf8'))
const palette = Object.fromEntries(
  Object.entries(tones).map(([k, v]) => [k, v.split(' ').map(c => parseInt(c, 16))])
)

// 单帧画布 176x176，脚底地面锚点 (88, 160.5)，像素比例严格锁定 1.54 px/unit（与主角完全 1:1 对齐）
const N = 176
const ANCHOR_X = 88.0
const ANCHOR_Y = 160.5
const SCALE = 1.54
const H = N * N
const OUTLINE = 0x201c29
const PITCH = Math.tan((23.5 * Math.PI) / 180)

function normalsOf(pts, faces) {
  const list = pts.map(() => [0, 0, 0])
  for (const [i, j, k] of faces) {
    const p = pts[i], q = pts[j], r = pts[k]
    const ax = q[3] - p[3], ay = q[4] - p[4], az = q[5] - p[5]
    const bx = r[3] - p[3], by = r[4] - p[4], bz = r[5] - p[5]
    const x = ay * bz - az * by
    const y = az * bx - ax * bz
    const z = ax * by - ay * bx
    const len = Math.hypot(x, y, z) || 1
    for (const a of [i, j, k]) {
      list[a][0] += x / len
      list[a][1] += y / len
      list[a][2] += z / len
    }
  }
  return list.map(n => {
    const l = Math.hypot(...n) || 1
    return [n[0] / l, n[1] / l, n[2] / l]
  })
}

function renderFrame(pose, d, eyeTone, bump) {
  const depth = new Float32Array(H).fill(-1e5)
  const pixels = new Uint32Array(H)
  const isEye = new Uint8Array(H)
  const a = (Math.PI * d) / 4
  const c = Math.cos(a)
  const s = Math.sin(a)

  for (const [part, [verts, faces]] of Object.entries(model)) {
    const [X, Y, Z] = pose[part]
    const pts = verts.map(([x, y, z]) => {
      const u = X[0] * x + X[1] * y + X[2] * z + X[3]
      const v = Y[0] * x + Y[1] * y + Y[2] * z + Y[3]
      const h = Z[0] * x + Z[1] * y + Z[2] * z + Z[3]
      const side = u * c - v * s
      const front = -u * s - v * c
      return [
        ANCHOR_X + SCALE * side,
        ANCHOR_Y + SCALE * (PITCH * front - h),
        front + PITCH * h,
        side,
        h,
        front,
      ]
    })
    const normals = normalsOf(pts, faces)

    for (const [i, j, k, rawMat] of faces) {
      const [x, y, z] = pts[i]
      const [x1, y1, z1] = pts[j]
      const [x2, y2, z2] = pts[k]
      const ax = x1 - x, ay = y1 - y, az = z1 - z
      const bx = x2 - x, by = y2 - y, bz = z2 - z
      const det = ax * by - bx * ay
      if (det >= -0.000001) continue

      const nx = az * by - ay * bz
      const ny = ax * bz - az * bx
      const nz = -det
      const nlen = Math.hypot(nx, ny, nz) || 1
      const light = (-0.48 * nx - 0.71 * ny + 0.51 * nz) / nlen

      const matKey = rawMat === 'eye_cyan' ? eyeTone : rawMat
      const ramp = palette[matKey]
      const glowing = rawMat === 'eye_cyan' && eyeTone !== 'eye_dim'

      const xmin = Math.max(0, Math.ceil(Math.min(x, x1, x2) - 0.5))
      const xmax = Math.min(N - 1, Math.floor(Math.max(x, x1, x2) - 0.5))
      const ymin = Math.max(0, Math.ceil(Math.min(y, y1, y2) - 0.5))
      const ymax = Math.min(N - 1, Math.floor(Math.max(y, y1, y2) - 0.5))

      for (let r = ymin; r <= ymax; r++) {
        for (let col = xmin; col <= xmax; col++) {
          const u = ((col + 0.5 - x) * by - (r + 0.5 - y) * bx) / det
          const v = (ax * (r + 0.5 - y) - ay * (col + 0.5 - x)) / det
          if (u < -0.0001 || v < -0.0001 || u + v > 1.0001) continue
          const p = r * N + col
          const f = z + az * u + bz * v
          if (f <= depth[p]) continue
          depth[p] = f

          let level
          if (glowing) {
            level = light > 0.25 ? 4 : light > -0.15 ? 3 : 2
          } else {
            // 与 mortal_12 的 Top2 / 素体一致：以局部明暗分色，避免高处斗笠被深度补光洗白
            const L = light + 0.08 + (matKey === 'bronze' ? 0.06 : 0.0)
            level = L < -0.50 ? 0 : L < -0.08 ? 1 : L < 0.38 ? 2 : L < 0.88 ? 3 : 4
          }
          pixels[p] = ramp[level]
          isEye[p] = glowing ? 1 : 0

          if (bump) {
            const w = 1 - u - v
            const na = normals[i], nb = normals[j], nc = normals[k]
            const dx = na[0] * w + nb[0] * u + nc[0] * v
            const dy = na[1] * w + nb[1] * u + nc[1] * v
            const dz = Math.max(0.26, na[2] * w + nb[2] * u + nc[2] * v)
            const gain = 127 / Math.hypot(dx, dy, dz)
            bump[p] =
              (Math.round(128 + gain * dx) << 16) |
              (Math.round(128 + gain * dy) << 8) |
              Math.round(128 + gain * dz)
          }
        }
      }
    }
  }

  // 1px 外轮廓（与主角一致 0x201c29）+ 眼周暗框提锐 + 明显前后景深遮挡处柔和内描线（让前景重拳/斗笠与躯干层次分明！）
  const out = pixels.slice()
  const darken = (rgb, factor) => {
    const r = Math.max(20, Math.round(((rgb >> 16) & 255) * factor))
    const g = Math.max(18, Math.round(((rgb >> 8) & 255) * factor))
    const b = Math.max(24, Math.round((rgb & 255) * factor))
    return (r << 16) | (g << 8) | b
  }
  for (let r = 1; r < N - 1; r++) {
    for (let col = 1; col < N - 1; col++) {
      const i = r * N + col
      if (!pixels[i]) {
        if (pixels[i - 1] || pixels[i + 1] || pixels[i - N] || pixels[i + N]) {
          out[i] = OUTLINE
        }
      } else if (!isEye[i]) {
        if (isEye[i - 1] || isEye[i + 1] || isEye[i - N] || isEye[i + N]) {
          out[i] = 0x17141d
        } else {
          // 当前像素若比相邻像素明显靠后（被前景斗笠或前挥重拳遮挡边缘），轻压暗 1px 增强立体分离感
          const d0 = depth[i]
          if (
            (pixels[i - 1] && depth[i - 1] - d0 > 7.5) ||
            (pixels[i + 1] && depth[i + 1] - d0 > 7.5) ||
            (pixels[i - N] && depth[i - N] - d0 > 7.5) ||
            (pixels[i + N] && depth[i + N] - d0 > 7.5)
          ) {
            out[i] = darken(pixels[i], 0.56)
          }
        }
      }
    }
  }
  return out
}

function writePng(filepath, w, h, px) {
  const num = n => {
    const b = Buffer.alloc(4)
    b.writeUInt32BE(n)
    return b
  }
  function chunk(id, bytes) {
    const data = Buffer.concat([Buffer.from(id), bytes])
    return Buffer.concat([num(bytes.length), data, num(zlib.crc32(data))])
  }
  const raw = Buffer.alloc((w * 4 + 1) * h)
  for (let j = 0; j < h; j++) {
    for (let i = 0; i < w; i++) {
      const rgb = px[j * w + i]
      if (rgb) raw.writeUInt32BE(rgb * 256 + 255, (j * w + i) * 4 + j + 1)
    }
  }
  fs.mkdirSync(path.dirname(filepath), { recursive: true })
  fs.writeFileSync(
    filepath,
    Buffer.concat([
      Buffer.from('89504e470d0a1a0a', 'hex'),
      chunk('IHDR', Buffer.concat([num(w), num(h), Buffer.from([8, 6, 0, 0, 0])])),
      chunk('IDAT', zlib.deflateSync(raw)),
      chunk('IEND', Buffer.alloc(0)),
    ])
  )
}

function blit(dst, dstW, src, srcW, srcH, x, y, scale = 1) {
  const dstH = dst.length / dstW
  for (let j = 0; j < srcH * scale; j++) {
    const dy = y + j
    if (dy < 0 || dy >= dstH) continue
    const sy = Math.floor(j / scale)
    for (let i = 0; i < srcW * scale; i++) {
      const dx = x + i
      if (dx < 0 || dx >= dstW) continue
      const p = src[sy * srcW + Math.floor(i / scale)]
      if (p) dst[dy * dstW + dx] = p
    }
  }
}

// 解码 PNG（用于加载主角 base.png 进行 1:1 同像素颗粒度对比）
function readPngSimple(filepath) {
  const buf = fs.readFileSync(filepath)
  let off = 8
  let w = 0, h = 0
  const idats = []
  while (off < buf.length) {
    const len = buf.readUInt32BE(off)
    const type = buf.toString('ascii', off + 4, off + 8)
    const data = buf.subarray(off + 8, off + 8 + len)
    if (type === 'IHDR') {
      w = data.readUInt32BE(0)
      h = data.readUInt32BE(4)
    } else if (type === 'IDAT') {
      idats.push(data)
    } else if (type === 'IEND') {
      break
    }
    off += 12 + len
  }
  const raw = zlib.inflateSync(Buffer.concat(idats))
  const px = new Uint32Array(w * h)
  const stride = w * 4 + 1
  const recon = Buffer.alloc(w * h * 4)
  for (let y = 0; y < h; y++) {
    const f = raw[y * stride]
    for (let x = 0; x < w * 4; x++) {
      const cur = raw[y * stride + 1 + x]
      const a = x >= 4 ? recon[y * w * 4 + x - 4] : 0
      const b = y > 0 ? recon[(y - 1) * w * 4 + x] : 0
      const c = x >= 4 && y > 0 ? recon[(y - 1) * w * 4 + x - 4] : 0
      let v = cur
      if (f === 1) v = (cur + a) & 255
      else if (f === 2) v = (cur + b) & 255
      else if (f === 3) v = (cur + ((a + b) >> 1)) & 255
      else if (f === 4) {
        const p = a + b - c
        const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c)
        const pr = pa <= pb && pa <= pc ? a : pb <= pc ? b : c
        v = (cur + pr) & 255
      }
      recon[y * w * 4 + x] = v
    }
    for (let x = 0; x < w; x++) {
      const k = (y * w + x) * 4
      if (recon[k + 3] >= 128) {
        px[y * w + x] = (recon[k] << 16) | (recon[k + 1] << 8) | recon[k + 2]
      }
    }
  }
  return { w, h, px }
}

// -------------------------------------------------------------------------
// 1. 导出正式游戏图集：assets/animations/mh_puppet_v1/<clip>_d<0..7>.png (+ _normal.png)
// -------------------------------------------------------------------------
const GAME_OUT = path.resolve('../../../assets/animations/mh_puppet_v1')
fs.mkdirSync(GAME_OUT, { recursive: true })

let exportedCount = 0
for (const [clip, frames] of Object.entries(clips)) {
  const eyeTone = clip_eyes[clip] || 'eye_cyan'
  const cols = 4
  const rows = Math.ceil(frames.length / cols)
  const sheetW = cols * N
  const sheetH = rows * N
  for (let d = 0; d < 8; d++) {
    const sheet = new Uint32Array(sheetW * sheetH)
    const normal = new Uint32Array(sheetW * sheetH).fill(0x8080ff)
    frames.forEach((pose, f) => {
      const bump = new Uint32Array(H)
      const img = renderFrame(pose, d, eyeTone, bump)
      const cx = (f % cols) * N
      const cy = Math.floor(f / cols) * N
      blit(sheet, sheetW, img, N, N, cx, cy, 1)
      blit(normal, sheetW, bump, N, N, cx, cy, 1)
    })
    writePng(path.join(GAME_OUT, `${clip}_d${d}.png`), sheetW, sheetH, sheet)
    writePng(path.join(GAME_OUT, `${clip}_d${d}_normal.png`), sheetW, sheetH, normal)
    exportedCount += 2
  }
}

// -------------------------------------------------------------------------
// 2. 生成三张检视预览图：
//    - preview_turnaround.png: 8方向待机转面图（上排 1x 原大 + 下排 2x 放大细节）
//    - preview_actions.png:    关键战斗动作预览（idle/walk/telegraph_sweep/sweep/telegraph_lunge/lunge/hit/defeated）
//    - preview_vs_hero.png:    与主角 oshi_base_v1 1:1 像素同框比例尺 & 颗粒度对照图（3x 放大）
// -------------------------------------------------------------------------
{
  const step = 136
  const w = 8 * step * 2
  const h = 180 * 2
  const dst = new Uint32Array(w * h)
  // 浅暖石板背景，方便清晰检视轮廓与明暗
  dst.fill(0xe4d7c1)
  for (let d = 0; d < 8; d++) {
    const img = renderFrame(clips.idle[0], d, clip_eyes.idle, null)
    blit(dst, w, img, N, N, (d * step + Math.floor(step / 2) - ANCHOR_X) * 2, 4, 2)
  }
  writePng('preview_turnaround.png', w, h, dst)
}

{
  // 动作展示板：每行一个动作，显示 d=0 正面、d=1 右前45°、d=2 正侧、d=4 背面（2x 放大）
  const showcase = [
    ['idle', 0],
    ['walk', 1],
    ['telegraph_sweep', 7],
    ['sweep', 3],
    ['telegraph_lunge', 7],
    ['lunge', 3],
    ['hit', 1],
    ['defeated', 3],
  ]
  const dirs = [0, 1, 2, 4]
  const cellW = 148
  const cellH = 180
  const zoom = 2
  const w = dirs.length * cellW * zoom
  const h = showcase.length * cellH * zoom
  const dst = new Uint32Array(w * h)
  showcase.forEach(([clip, f], rowIdx) => {
    dst.fill(rowIdx % 2 ? 0xdfd2bc : 0xede2cf, rowIdx * cellH * zoom * w, (rowIdx + 1) * cellH * zoom * w)
    const eyeTone = clip_eyes[clip] || 'eye_cyan'
    dirs.forEach((d, colIdx) => {
      const img = renderFrame(clips[clip][f], d, eyeTone, null)
      const ox = (colIdx * cellW + Math.floor(cellW / 2) - ANCHOR_X) * zoom
      const oy = (rowIdx * cellH + 2) * zoom
      blit(dst, w, img, N, N, ox, oy, zoom)
    })
  })
  writePng('preview_actions.png', w, h, dst)
}

{
  // 与主角 1:1 像素同框（3x 放大）：脚底基准线完全对齐！
  const zoom = 3
  const w = 520 * zoom
  const h = 186 * zoom
  const dst = new Uint32Array(w * h).fill(0xe4d7c1)
  // 画一条地面脚底基准线 (y = 166)
  const groundY = 166
  for (let x = 0; x < w; x++) {
    for (let dy = 0; dy < zoom; dy++) {
      dst[(groundY * zoom + dy) * w + x] = 0xa8967c
    }
  }
  const heroPath = path.resolve('../../hero_review/mortal_12/base.png')
  if (fs.existsSync(heroPath)) {
    const hero = readPngSimple(heroPath)
    // 主角脚底在 y = 144.5 -> 放到 groundY 对齐
    blit(dst, w, hero.px, hero.w, hero.h, Math.round((85 - 80) * zoom), Math.round((groundY - 144.5) * zoom), zoom)
  }
  // 武傀正面 d=0 (青瞳待机)
  const p0 = renderFrame(clips.idle[0], 0, 'eye_cyan', null)
  blit(dst, w, p0, N, N, Math.round((215 - ANCHOR_X) * zoom), Math.round((groundY - ANCHOR_Y) * zoom), zoom)
  // 武傀斜前 d=1 (赤瞳蓄力前摇)
  const p1 = renderFrame(clips.telegraph_sweep[7], 1, 'eye_red', null)
  blit(dst, w, p1, N, N, Math.round((335 - ANCHOR_X) * zoom), Math.round((groundY - ANCHOR_Y) * zoom), zoom)
  // 武傀正侧 d=2 (横扫重拳)
  const p2 = renderFrame(clips.sweep[3], 2, 'eye_red', null)
  blit(dst, w, p2, N, N, Math.round((450 - ANCHOR_X) * zoom), Math.round((groundY - ANCHOR_Y) * zoom), zoom)
  writePng('preview_vs_hero.png', w, h, dst)
}

console.log(`OK: exported ${exportedCount} sprite/normal PNGs to ${GAME_OUT} + 3 preview sheets`)
