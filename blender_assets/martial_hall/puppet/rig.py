"""演武堂青铜木甲斗笠武傀（Route A 像素管线精修版）。
与主角 oshi_base_v1 共享同一套 23.5° 俯视正交像素尺度（Z 向上，-Y 朝前，1 单位 = 1.54 px）。
用本地 Blender 后台执行：生成可编辑 puppet.blend 与动作矩阵 poses.json。
"""
import bpy
import json
from mathutils import Vector as V, Matrix as M
from math import sin, cos, tau, pi, sqrt, radians
from pathlib import Path

OUT = Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.render.fps = 24

# 5 级像素色阶（与青岚镇 & 演武堂实机日光校准，匹配 hd2d_pixel_hero.gdshader painted 分支）
TONES = {
    "bamboo":      "5a3f26 825e38 ab814d cfa66b e6c58b",
    "bamboo_rib":  "2f2017 483222 664931 856243 a37d57",
    "wood":        "251916 3f2a22 5d3f32 795643 967058",
    "wood_dark":   "16141d 24202b 352e3a 49404d 605563",
    "bronze":      "3f2c1c 6a4d2f 9a7343 c49b5c e4c783",
    "bronze_dark": "242524 383b36 52574e 6f7668 8f9885",
    "crimson":     "3b161a 632124 8f302d b6433a d65f4e",
    "hemp":        "4e3e2f 78624a a48968 c8ad87 e2cca8",
    "cloth":       "181c2a 242b3e 343f56 46546f 5c6d8a",
    "iron":        "191b25 292e3b 3e4555 566073 748096",
    "eye_cyan":    "24b59c 3ce0c4 5ff6dc 96fff0 d8fff9",
    "eye_amber":   "c96918 e98f24 ffb83c ffd96c fff2ad",
    "eye_red":     "ad1814 dc291c ff452a ff7a50 ffc59e",
    "eye_dim":     "1c2028 282f3a 363f4d 475263 59667a",
}

mats = {}
for k, row in TONES.items():
    mat = bpy.data.materials.new(k)
    c = row.split()[3]
    mat.diffuse_color = (*[(int(c[i : i + 2], 16) / 255.0) ** 2.2 for i in (0, 2, 4)], 1.0)
    mats[k] = mat

# -------------------------------------------------------------------------
# 骨骼系统（Z 向上，-Y 朝前，脚底 z = 0，总高 z ≈ 94）
# -------------------------------------------------------------------------
rig = bpy.data.objects.new("演武武傀 · 骨骼母版", bpy.data.armatures.new("PuppetArmature"))
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")


def bone(name, p, q, parent=None):
    b = rig.data.edit_bones.new(name)
    b.head = p
    b.tail = q
    if parent:
        b.parent = rig.data.edit_bones[parent]


bone("Root", (0, 0, 0), (0, 0, 5))
bone("Hip", (0, 0, 40), (0, 0, 49), "Root")
bone("Spine", (0, 0, 49), (0, 0, 70), "Hip")
bone("Head", (0, 0, 70), (0, 0, 82.5), "Spine")
bone("Hat", (0, 0.5, 81.6), (0, 0.5, 94.0), "Head")
bone("Tassel", (0, 22.0, 78.0), (0, 24.4, 63.8), "Hat")
bone("Sash", (5.8, -5.8, 46.0), (7.6, -7.2, 31.0), "Hip")

bone("TassetF", (0, -6.0, 45.0), (0, -7.2, 29.0), "Hip")
bone("TassetB", (0, 6.0, 45.0), (0, 7.2, 29.0), "Hip")
bone("TassetL", (8.2, 0, 45.0), (9.6, 0, 30.0), "Hip")
bone("TassetR", (-8.2, 0, 45.0), (-9.6, 0, 30.0), "Hip")

for s, k in [(-1, "R"), (1, "L")]:
    bone("Arm" + k, (11.8 * s, 0, 65.8), (13.4 * s, 0, 52.0), "Spine")
    bone("Elbow" + k, (13.4 * s, 0, 52.0), (14.0 * s, -1.5, 37.8), "Arm" + k)
    bone("Hand" + k, (14.0 * s, -1.5, 37.8), (14.0 * s, -1.8, 31.2), "Elbow" + k)
    bone("Leg" + k, (5.5 * s, 0, 40.0), (5.9 * s, 0, 21.5), "Hip")
    bone("Knee" + k, (5.9 * s, 0, 21.5), (6.1 * s, 0, 3.5), "Leg" + k)
    bone("Foot" + k, (6.1 * s, 0, 3.5), (6.1 * s, -6.5, 2.0), "Knee" + k)

bpy.ops.object.mode_set(mode="OBJECT")
rig.data.display_type = "STICK"

# -------------------------------------------------------------------------
# 几何构造工具（全部保证外向逆时针法线）
# -------------------------------------------------------------------------
data = {}
part = "Spine"


def geom(mat, v, f):
    vs, fs = data.setdefault(part, ([], []))
    start = len(vs)
    vs.extend(v)
    for face in f:
        fs.append(([start + i for i in face], mat))


def rings(mat, rows, n=16):
    vs = []
    fs = []
    for row in rows:
        z, w, d = row[0], row[1], row[2]
        x, y = (row[3], row[4]) if len(row) >= 5 else (0.0, 0.0)
        for i in range(n):
            a = tau * (i + 0.5) / n
            vs.append((x + w * cos(a), y + d * sin(a), z))
    fs.append(list(reversed(range(n))))
    for j in range(len(rows) - 1):
        for i in range(n):
            a = j * n + i
            b = j * n + (i + 1) % n
            fs.append([a, b, b + n, a + n])
    fs.append(list(range(len(vs) - n, len(vs))))
    geom(mat, vs, fs)


def chamfer_box(mat, cx, cy, cz, hx, hy, hz, c=0.55, tilt_x=0.0, tilt_y=0.0):
    c = min(c, hx * 0.42, hy * 0.42, hz * 0.42)
    profile = list(
        reversed(
            [
                (hx - c, hy),
                (hx, hy - c),
                (hx, -(hy - c)),
                (hx - c, -hy),
                (-(hx - c), -hy),
                (-hx, -(hy - c)),
                (-hx, hy - c),
                (-(hx - c), hy),
            ]
        )
    )
    tiers = [(-hz, 0.78), (-hz + c, 1.0), (hz - c, 1.0), (hz, 0.78)]
    n = len(profile)
    xf = M.Translation((cx, cy, cz)) @ M.Rotation(radians(tilt_y), 4, "Y") @ M.Rotation(radians(tilt_x), 4, "X")
    vs = []
    for dz, sc in tiers:
        for px, py in profile:
            p = xf @ V((px * sc, py * sc, dz))
            vs.append((p.x, p.y, p.z))
    fs = [list(reversed(range(n)))]
    for j in range(len(tiers) - 1):
        for i in range(n):
            a = j * n + i
            b = j * n + (i + 1) % n
            fs.append([a, b, b + n, a + n])
    fs.append(list(range(len(vs) - n, len(vs))))
    geom(mat, vs, fs)


def ball(mat, x, y, z, w, d, h, n=12):
    rings(
        mat,
        [(z + h * sin(a), w * cos(a), d * cos(a), x, y) for a in (-1.46, -0.95, -0.47, 0.0, 0.47, 0.95, 1.46)],
        n,
    )


def tube(mat, a, b, r, t=None, n=10):
    p = V(a)
    q = V(b)
    axis = (q - p).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    t = r if t is None else t
    vs = [
        list(o + (cos(i * tau / n) * u + sin(i * tau / n) * v) * size)
        for o, size in [(p, r), (q, t)]
        for i in range(n)
    ]
    geom(
        mat,
        vs,
        [list(reversed(range(n))), list(range(n, 2 * n))]
        + [[i, (i + 1) % n, (i + 1) % n + n, i + n] for i in range(n)],
    )


def disc_y(mat, cx, cy, cz, rx, rz, thick, n=16):
    y0, y1 = cy - thick * 0.5, cy + thick * 0.5
    vs = []
    for y in (y0, y1):
        for i in range(n):
            a = tau * (i + 0.5) / n
            vs.append((cx + rx * cos(a), y, cz + rz * sin(a)))
    fs = [list(range(n))]
    for i in range(n):
        a = i
        b = (i + 1) % n
        fs.append([b, a, a + n, b + n])
    fs.append(list(reversed(range(n, 2 * n))))
    geom(mat, vs, fs)


# -------------------------------------------------------------------------
# 1. 竹编斗笠（Hat）：略带古风笠帽弧面，低扣于额上，后垂朱红流苏
# -------------------------------------------------------------------------
part = "Hat"
hat_xf = M.Translation((0.0, 0.6, 81.6)) @ M.Rotation(radians(-8.5), 4, "X")


def hat_rings(mat, rows, n=26):
    vs = []
    fs = []
    for z, w, d in rows:
        for i in range(n):
            a = tau * (i + 0.5) / n
            p = hat_xf @ V((w * cos(a), d * sin(a), z))
            vs.append((p.x, p.y, p.z))
    fs.append(list(reversed(range(n))))
    for j in range(len(rows) - 1):
        for i in range(n):
            a = j * n + i
            b = j * n + (i + 1) % n
            fs.append([a, b, b + n, a + n])
    fs.append(list(range(len(vs) - n, len(vs))))
    geom(mat, vs, fs)


# 斗笠包边竹圈 + 微弧斗笠坡面（传统宋明侠客弧面竹笠，而非生硬尖锥）
hat_rings(
    "bamboo_rib",
    [
        (-1.0, 23.4, 23.4),
        (-0.3, 24.0, 24.0),
        (0.5, 23.7, 23.7),
        (1.0, 22.8, 22.8),
    ],
    26,
)
hat_rings(
    "bamboo",
    [
        (0.6, 22.9, 22.9),
        (2.8, 19.0, 19.0),
        (5.4, 14.3, 14.3),
        (7.8, 9.3, 9.3),
        (9.6, 4.6, 4.6),
        (10.6, 2.0, 2.0),
    ],
    26,
)
for rz, rr in [(2.9, 18.8), (5.6, 13.9), (8.0, 8.9)]:
    hat_rings(
        "bamboo_rib",
        [(rz - 0.34, rr + 0.62, rr + 0.62), (rz + 0.34, rr + 0.18, rr + 0.18)],
        26,
    )
# 笠底深木内碗（遮光阴影，突出笠下双瞳）
hat_rings("wood_dark", [(-0.9, 11.0, 11.0), (-0.1, 18.2, 18.2), (0.3, 17.2, 17.2)], 18)
# 笠顶朱红绳结 + 低矮古铜宝珠顶钮
hat_rings("crimson", [(9.8, 3.5, 3.5), (10.6, 3.8, 3.8), (11.1, 3.0, 3.0)], 16)
hat_rings("bronze", [(10.9, 2.6, 2.6), (11.9, 2.9, 2.9), (12.8, 1.9, 1.9), (13.3, 0.8, 0.8)], 16)

part = "Tassel"
ball("bronze", 0.0, 21.8, 78.2, 1.25, 1.25, 1.15, 10)
tube("crimson", (0.0, 21.8, 77.8), (0.0, 23.4, 71.5), 0.72, 0.62, 8)
tube("crimson", (0.0, 23.4, 71.5), (0.0, 24.4, 64.0), 1.05, 1.55, 8)
tube("crimson", (-1.1, 22.6, 74.6), (-2.1, 24.0, 66.2), 0.54, 0.88, 8)
tube("crimson", (1.1, 22.6, 74.6), (2.1, 24.0, 66.2), 0.54, 0.88, 8)

# -------------------------------------------------------------------------
# 2. 古风木傀假面（Head）：稳坐高领之上，笠檐投暗，仅亮双灵瞳
# -------------------------------------------------------------------------
part = "Head"
rings("wood_dark", [(68.0, 5.2, 4.9), (70.5, 4.7, 4.5), (72.5, 4.8, 4.6)], 14)
rings("bronze", [(69.6, 5.4, 5.1), (70.9, 5.4, 5.1)], 14)
# 暗漆木面具头颅
rings(
    "wood_dark",
    [
        (71.4, 4.4, 4.3),
        (73.2, 5.6, 5.5),
        (75.8, 6.4, 6.3),
        (78.8, 6.5, 6.4),
        (81.2, 6.0, 5.9),
        (82.6, 4.4, 4.3),
    ],
    14,
)
# 古铜护额 + 雕刻胡桃木面颊护颌（保留武傀雕刻脸纹，去机器人味）
chamfer_box("bronze", 0.0, -4.5, 79.2, 5.6, 2.2, 0.85, 0.30)
chamfer_box("wood", 0.0, -4.2, 73.8, 5.2, 2.4, 1.65, 0.55)
chamfer_box("bronze", 0.0, -5.85, 73.6, 2.2, 0.65, 0.95, 0.22)
for s in (-1, 1):
    ball("bronze", s * 6.5, 0.2, 76.6, 1.15, 1.50, 1.50, 10)
    # 狭长犀利灵瞳（位于 z = 76.8, y = -6.15，在 23.5° 俯视下恰好清澈透出斗笠阴影！）
    chamfer_box("eye_cyan", s * 2.45, -6.12, 76.75, 1.25, 0.62, 0.66, 0.16)

# -------------------------------------------------------------------------
# 3. 躯干古风武甲（Spine）：高领护项 + 贴身胡桃木曲铠 + 交叉甲绦 + 古铜护心镜（去方盒科幻感！）
# -------------------------------------------------------------------------
part = "Spine"
# 厚实武袍高领护项（衔接头部与肩甲，不露细脖）
rings("cloth", [(66.8, 7.6, 6.1), (69.2, 7.1, 5.7), (71.4, 6.0, 5.0)], 16)
rings("crimson", [(68.2, 7.4, 5.9), (69.5, 7.1, 5.7)], 16)
# 流线收腰武甲躯干（圆润贴身胡桃木胸铠，而非方箱）
rings(
    "wood",
    [
        (48.2, 7.5, 5.4),
        (51.8, 8.2, 5.8),
        (56.8, 9.7, 6.7),
        (62.8, 11.4, 7.2),
        (67.2, 10.6, 6.6),
        (69.8, 7.8, 5.6),
    ],
    20,
)
# 分层中式鱼鳞/札甲胸片（顺应躯干弧度，上阔下收）
rings(
    "wood_dark",
    [
        (52.0, 8.5, 6.1),
        (55.6, 9.5, 6.8),
        (59.6, 10.5, 7.3),
        (64.2, 11.2, 7.4),
        (66.5, 10.4, 6.8),
    ],
    20,
)
# 胸甲横向三道古铜压条与甲钉（宋明山文/札甲工艺感！）
for bz, bw, bd in [(53.4, 8.8, 6.45), (58.0, 10.1, 7.25), (63.8, 11.3, 7.60)]:
    rings("bronze", [(bz - 0.55, bw, bd), (bz + 0.55, bw, bd)], 20)
# 交叉朱红甲绦（系绑护心铜镜的传统武人披挂）
for sx in (-1, 1):
    tube("crimson", (sx * 6.8, -6.5, 66.8), (sx * 1.4, -7.8, 59.5), 0.92, 0.85, 8)
    tube("crimson", (sx * 5.8, -6.2, 52.8), (sx * 1.4, -7.8, 59.5), 0.85, 0.85, 8)
    tube("crimson", (sx * 5.2, -6.4, 67.2), (sx * 5.4, 6.2, 66.8), 1.05, 1.05, 8)
    tube("crimson", (sx * 6.2, 6.3, 66.2), (sx * 1.2, 7.5, 59.5), 0.90, 0.82, 8)
    tube("crimson", (sx * 5.4, 6.0, 52.8), (sx * 1.2, 7.5, 59.5), 0.85, 0.82, 8)
# 中央古朴「护心铜镜」（实心古铜圆镜 + 暗青铜凹纹 + 中心铸铜圆钮，纯武侠质感！）
disc_y("bronze", 0.0, -7.65, 59.8, 4.35, 4.35, 1.25, 18)
disc_y("bronze_dark", 0.0, -8.25, 59.8, 3.25, 3.25, 0.55, 16)
disc_y("bronze", 0.0, -8.52, 59.8, 1.45, 1.45, 0.48, 12)
# 后背古铜「护背镜」+ 脊柱木榫铜钮（背面视角和正面同样经典！）
disc_y("bronze", 0.0, 7.45, 59.8, 4.1, 4.1, 1.15, 16)
disc_y("bronze_dark", 0.0, 8.0, 59.8, 2.9, 2.9, 0.50, 14)
disc_y("bronze", 0.0, 8.22, 59.8, 1.25, 1.25, 0.42, 10)

# -------------------------------------------------------------------------
# 4. 腰封（Hip）+ 悬垂朱红飘带（Sash）+ 四片战裙甲（TassetF/B/L/R）
# -------------------------------------------------------------------------
part = "Hip"
rings("cloth", [(37.5, 8.2, 5.9), (42.5, 8.6, 6.2), (46.8, 8.0, 5.8)], 16)
rings("crimson", [(44.6, 8.9, 6.6), (47.2, 9.0, 6.7), (49.6, 8.6, 6.4)], 18)
rings("bronze", [(44.3, 9.1, 6.8), (45.2, 9.1, 6.8)], 18)
rings("bronze", [(49.0, 8.8, 6.5), (49.9, 8.8, 6.5)], 18)
chamfer_box("bronze", 0.0, -7.0, 47.0, 3.0, 1.2, 2.4, 0.45)
ball("crimson", 5.8, -6.2, 46.8, 1.5, 1.3, 1.3, 10)

part = "Sash"
tube("crimson", (5.8, -6.4, 46.2), (7.0, -7.2, 37.5), 1.15, 0.95, 8)
tube("crimson", (7.0, -7.2, 37.5), (8.2, -7.8, 30.2), 0.95, 0.65, 8)
tube("crimson", (4.8, -6.5, 45.6), (5.1, -7.3, 34.0), 0.85, 0.60, 8)
ball("bronze", 8.2, -7.8, 30.0, 0.75, 0.75, 0.75, 8)

part = "TassetF"
chamfer_box("wood", 0.0, -6.6, 40.2, 4.9, 1.15, 4.2, 0.40, tilt_x=-5.0)
chamfer_box("wood", 0.0, -7.2, 33.4, 5.5, 1.15, 3.9, 0.40, tilt_x=-7.0)
chamfer_box("bronze", 0.0, -7.6, 29.8, 5.7, 1.25, 1.1, 0.35, tilt_x=-7.0)
for sx in (-2.6, 2.6):
    chamfer_box("crimson", sx, -7.5, 36.8, 0.65, 0.7, 5.2, 0.15, tilt_x=-6.0)

part = "TassetB"
chamfer_box("wood", 0.0, 6.6, 40.2, 5.2, 1.15, 4.2, 0.40, tilt_x=5.0)
chamfer_box("wood", 0.0, 7.2, 33.4, 5.8, 1.15, 3.9, 0.40, tilt_x=7.0)
chamfer_box("bronze", 0.0, 7.6, 29.8, 6.0, 1.25, 1.1, 0.35, tilt_x=7.0)

for s, k in [(-1, "R"), (1, "L")]:
    part = "Tasset" + k
    chamfer_box("wood", s * 8.6, 0.0, 40.4, 1.25, 4.9, 4.0, 0.40, tilt_y=s * 7.0)
    chamfer_box("wood", s * 9.5, 0.0, 34.0, 1.25, 5.4, 3.8, 0.40, tilt_y=s * 9.0)
    chamfer_box("bronze", s * 9.9, 0.0, 30.6, 1.35, 5.6, 1.1, 0.35, tilt_y=s * 9.0)
    chamfer_box("crimson", s * 9.6, 0.0, 37.2, 0.75, 0.85, 5.0, 0.15, tilt_y=s * 8.0)

# -------------------------------------------------------------------------
# 5. 双肩重甲（ArmL/R）+ 麻绳缠臂（ElbowL/R）+ 青铜机关重拳（HandL/R）
# -------------------------------------------------------------------------
for s, k in [(-1, "R"), (1, "L")]:
    part = "Arm" + k
    ball("wood_dark", s * 11.4, 0.0, 65.5, 3.2, 3.2, 3.2, 12)
    chamfer_box("crimson", s * 13.4, 0.0, 67.6, 4.5, 5.2, 2.2, 0.75, tilt_y=s * 17.0)
    chamfer_box("bronze", s * 14.3, 0.0, 65.7, 4.6, 5.5, 1.05, 0.35, tilt_y=s * 19.0)
    chamfer_box("wood", s * 14.2, 0.0, 62.6, 3.9, 4.6, 2.0, 0.55, tilt_y=s * 15.0)
    tube("wood", (s * 12.2, 0.0, 63.8), (s * 13.4, 0.0, 52.4), 3.1, 2.85, 12)
    tube("bronze", (s * 12.9, 0.0, 57.0), (s * 13.1, 0.0, 55.1), 3.25, 3.25, 12)

    part = "Elbow" + k
    ball("wood_dark", s * 13.4, 0.0, 52.0, 2.7, 2.7, 2.7, 12)
    ball("bronze", s * 15.8, 0.0, 52.0, 0.9, 1.2, 1.2, 8)
    tube("wood", (s * 13.5, -0.2, 51.0), (s * 14.0, -1.5, 38.0), 2.85, 2.65, 12)
    for t_idx in range(5):
        frac0 = 0.14 + t_idx * 0.165
        frac1 = frac0 + 0.125
        p0 = V((s * 13.5, -0.2, 51.0)).lerp(V((s * 14.0, -1.5, 38.0)), frac0)
        p1 = V((s * 13.5, -0.2, 51.0)).lerp(V((s * 14.0, -1.5, 38.0)), frac1)
        tube("hemp", p0, p1, 3.18, 3.12, 12)
    tube("bronze", (s * 13.9, -1.3, 40.2), (s * 14.0, -1.5, 38.2), 3.15, 3.05, 12)

    part = "Hand" + k
    ball("wood_dark", s * 14.0, -1.5, 37.6, 2.1, 2.1, 1.8, 10)
    chamfer_box("iron", s * 14.0, -1.8, 34.2, 2.95, 3.25, 3.35, 0.85)
    chamfer_box("bronze", s * 14.6, -2.5, 34.0, 2.65, 2.45, 1.55, 0.45)
    chamfer_box("wood", s * 11.4, -3.4, 34.7, 1.15, 1.85, 1.65, 0.40)

# -------------------------------------------------------------------------
# 6. 双腿（LegL/R）+ 青铜护膝与麻绳绑腿（KneeL/R）+ 玄铁战靴（FootL/R）
# -------------------------------------------------------------------------
for s, k in [(-1, "R"), (1, "L")]:
    part = "Leg" + k
    rings(
        "cloth",
        [
            (21.5, 3.3, 3.7, s * 5.9, 0.0),
            (27.5, 3.9, 4.3, s * 5.8, 0.0),
            (34.5, 4.3, 4.7, s * 5.6, 0.0),
            (40.5, 4.2, 4.6, s * 5.5, 0.0),
        ],
        14,
    )

    part = "Knee" + k
    ball("wood_dark", s * 5.9, 0.0, 21.5, 3.1, 3.2, 2.9, 12)
    chamfer_box("bronze", s * 5.9, -3.2, 21.6, 3.1, 1.5, 2.9, 0.55)
    rings(
        "wood",
        [
            (4.0, 2.5, 2.9, s * 6.1, 0.0),
            (10.5, 2.9, 3.3, s * 6.05, 0.0),
            (17.5, 3.2, 3.6, s * 5.95, 0.0),
            (20.8, 3.0, 3.4, s * 5.9, 0.0),
        ],
        14,
    )
    for hz in (8.0, 11.2, 14.4, 17.4):
        rings("hemp", [(hz - 0.85, 3.25, 3.65, s * 6.05, 0.0), (hz + 0.85, 3.22, 3.62, s * 6.02, 0.0)], 14)

    part = "Foot" + k
    chamfer_box("iron", s * 6.1, -2.0, 2.15, 2.95, 5.45, 2.15, 0.70)
    chamfer_box("bronze", s * 6.1, -6.2, 1.65, 2.65, 2.15, 1.45, 0.50)
    chamfer_box("wood_dark", s * 6.1, -2.1, 0.50, 3.05, 5.65, 0.50, 0.18)

# -------------------------------------------------------------------------
# 绑定网格与骨骼
# -------------------------------------------------------------------------
rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
model = {}

for name, (verts, faces) in data.items():
    mesh = bpy.data.meshes.new("Puppet." + name)
    mesh.from_pydata(verts, [], [f for f, _ in faces])
    keys = list(dict.fromkeys(m for _, m in faces))
    for k in keys:
        mesh.materials.append(mats[k])
    for poly, (_, m) in zip(mesh.polygons, faces):
        poly.use_smooth = True
        poly.material_index = keys.index(m)
    mesh.update()
    ob = bpy.data.objects.new("Puppet." + name, mesh)
    scene.collection.objects.link(ob)
    ob.parent = rig
    vg = ob.vertex_groups.new(name=name)
    vg.add(list(range(len(verts))), 1.0, "REPLACE")
    mod = ob.modifiers.new("Rig", "ARMATURE")
    mod.object = rig
    mesh.calc_loop_triangles()
    model[name] = [
        [[round(c, 4) for c in v] for v in verts],
        [[*tri.vertices, faces[tri.polygon_index][1]] for tri in mesh.loop_triangles],
    ]

# -------------------------------------------------------------------------
# 动作与姿势求值系统（修正胸胯旋转叠加，确保每套动作 8 方向始终面向目标、拳路大开大合！）
# -------------------------------------------------------------------------
T = M.Translation


def rot(angle, axis="X"):
    return M.Rotation(radians(angle), 4, axis)


def pivot(p, r):
    return T(p) @ r @ T(-V(p))


def align(name, a, b):
    base = rig.data.bones[name]
    q = (base.tail_local - base.head_local).rotation_difference(V(b) - V(a))
    return T(a) @ q.to_matrix().to_4x4() @ T(-base.head_local)


def sample_kf(pts, t):
    if t <= pts[0][0]:
        return pts[0][1]
    for idx in range(len(pts) - 1):
        t0, v0 = pts[idx]
        t1, v1 = pts[idx + 1]
        if t <= t1:
            u = (t - t0) / max(1e-6, t1 - t0)
            u = u * u * (3.0 - 2.0 * u)
            return v0 + (v1 - v0) * u
    return pts[-1][1]


WALK_FOOT = [
    (-11.5, 0.0, -10.0, 22.0, -44.0),
    (-4.5, 0.0, 0.0, 14.0, -48.0),
    (3.5, 0.0, 4.0, 0.0, -54.0),
    (10.5, 0.2, 18.0, -14.0, -58.0),
    (11.5, 2.2, 26.0, -22.0, -60.0),
    (4.5, 3.6, 16.0, -12.0, -56.0),
    (-4.5, 3.0, 2.0, 4.0, -50.0),
    (-11.0, 1.2, -10.0, 16.0, -46.0),
]

CLIP_SPEC = {
    "idle":            (8, "eye_cyan"),
    "walk":            (8, "eye_amber"),
    "recover":         (8, "eye_amber"),
    "telegraph_sweep": (8, "eye_red"),
    "telegraph_lunge": (8, "eye_red"),
    "sweep":           (8, "eye_red"),
    "lunge":           (8, "eye_red"),
    "hit":             (4, "eye_amber"),
    "defeated":        (4, "eye_dim"),
}


def leg_ik(hip_mat, s, k, foot_x, foot_y, foot_z, toe_deg, pose):
    l1, l2 = 18.5, 18.0
    A = hip_mat @ V((5.5 * s, 0.0, 40.0))
    B = V((foot_x, foot_y, foot_z))
    diff = B - A
    max_len = l1 + l2 - 0.15
    if diff.length > max_len:
        A.z = B.z + sqrt(max(0.01, max_len * max_len - (B.y - A.y) ** 2 - (B.x - A.x) ** 2))
        diff = B - A
    dist = max(4.0, min(max_len, diff.length))
    axis = diff.normalized()
    front = V((s * 0.22, -1.0, 0.0))
    front = (front - axis * front.dot(axis)).normalized()
    cos_a = max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)))
    along = l1 * cos_a
    perp = sqrt(max(0.05, l1 * l1 - along * along))
    K = A + axis * along + front * perp
    pose["Leg" + k] = align("Leg" + k, A, K)
    pose["Knee" + k] = align("Knee" + k, K, B)
    pose["Foot" + k] = T(B) @ rot(s * 10.0, "Z") @ rot(toe_deg, "X") @ T((-6.1 * s, 0.0, -3.5))
    return K


def motion(clip, idx, total):
    u = idx / max(1, total - 1) if total > 1 else 0.0
    w = tau * idx / max(1, total)
    c = cos(w)
    sn = sin(w)

    bob = 0.0
    lean = 4.0
    twist = 0.0
    pelvis = 0.0
    roll = 0.0
    sway = 0.0
    head_pitch = -4.0
    hat_tilt = 0.0
    tassel_swing = 6.0 * sn
    tassel_side = 4.0 * c

    # 沉稳侠客四六步架势（重心略低、双脚微开，绝不站军姿僵直！）
    feet = {
        "L": (7.4, -4.8, 3.5, -2.0),
        "R": (-7.6, 4.8, 3.5, 4.0),
    }
    arms = {
        "L": (-46.0, -76.0, 14.0, -16.0, 1.0),
        "R": (-24.0, -86.0, 15.0, 14.0, -0.5),
    }

    if clip == "idle":
        bob = -2.4 + 0.55 * sn
        lean = 5.0 + 0.8 * sn
        pelvis = -10.0
        twist = -12.0 + 1.5 * sn
        sway = 0.45 * c
        tassel_swing = 5.0 + 3.5 * sn
        arms["L"] = (-48.0 - 2.0 * sn, -74.0 - 3.0 * sn, 14.0, -18.0, 1.2)
        arms["R"] = (-22.0 + 1.5 * sn, -88.0 + 2.0 * sn, 16.0, 14.0, -0.6)

    elif clip == "walk":
        bob = [-2.8, -2.1, -1.3, -2.1][idx % 4]
        lean = 8.5 + 1.2 * sin(w * 2.0)
        pelvis = -7.0 * c
        twist = 9.0 * c
        roll = 2.0 * sn
        sway = 0.9 * sn
        tassel_swing = 15.0 + 6.0 * sin(w * 2.0)
        for s, k in [(-1, "R"), (1, "L")]:
            j = (idx + (4 if s < 0 else 0)) % 8
            fy, clr, toe, swing, elb = WALK_FOOT[j]
            rad = radians(toe)
            fz = clr + 3.5 * cos(rad) + (6.8 if toe > 0 else -2.5) * sin(rad)
            feet[k] = (6.8 * s, fy, fz, toe)
            arms[k] = (swing - 26.0, elb, 12.0, -s * 8.0, 0.0)

    elif clip == "recover":
        bob = -4.2 + 1.1 * sn
        lean = 12.0 - 2.2 * sn
        pelvis = -6.0
        twist = -4.0 * c
        head_pitch = -8.0 + 2.0 * sn
        tassel_swing = 10.0 + 4.0 * sn
        feet["L"] = (7.6, -5.8, 3.5, 0.0)
        feet["R"] = (-7.6, 5.8, 3.5, 8.0)
        arms["L"] = (-18.0, -52.0, 18.0, -8.0, 0.0)
        arms["R"] = (-14.0, -48.0, 20.0, 8.0, 0.0)

    elif clip == "telegraph_sweep":
        # 横扫重拳蓄力：左弓步前探，胸口微向右拧（总拧身 <= 28° 绝不转背），右拳大开后拉蓄满力！
        bob = sample_kf([(0, -2.4), (0.35, -5.2), (1.0, -6.6)], u)
        lean = sample_kf([(0, 5.0), (0.4, 8.5), (1.0, 11.5)], u)
        pelvis = sample_kf([(0, -8.0), (1.0, -18.0)], u)
        twist = sample_kf([(0, -10.0), (0.45, -24.0), (1.0, -30.0)], u)
        roll = sample_kf([(0, 0.0), (1.0, 4.5)], u)
        head_pitch = sample_kf([(0, -4.0), (1.0, -7.0)], u)
        tassel_swing = sample_kf([(0, 6.0), (1.0, 24.0)], u)
        tassel_side = sample_kf([(0, 0.0), (1.0, -22.0)], u)
        feet["L"] = (7.8, -7.4, 3.5, -2.0)
        feet["R"] = (-8.0, 7.6, 4.0, 12.0)
        arms["L"] = (
            sample_kf([(0, -46.0), (1.0, -74.0)], u),
            sample_kf([(0, -74.0), (1.0, -28.0)], u),
            sample_kf([(0, 14.0), (1.0, 10.0)], u),
            sample_kf([(0, -16.0), (1.0, -18.0)], u),
            sample_kf([(0, 0.5), (1.0, 2.2)], u),
        )
        arms["R"] = (
            sample_kf([(0, -22.0), (1.0, 14.0)], u),
            sample_kf([(0, -84.0), (1.0, -56.0)], u),
            sample_kf([(0, 15.0), (1.0, 68.0)], u),
            sample_kf([(0, 12.0), (1.0, -34.0)], u),
            sample_kf([(0, 0.0), (1.0, -2.2)], u),
        )

    elif clip == "sweep":
        # 横扫重拳爆发：总拧身仅从 -28° 甩到 +28°（从正/斜/侧始终看清重拳横扫过胸前！）
        bob = sample_kf([(0, -6.2), (0.28, -4.6), (0.65, -4.0), (1.0, -3.2)], u)
        lean = sample_kf([(0, 11.5), (0.35, 14.0), (1.0, 9.0)], u)
        pelvis = sample_kf([(0, -16.0), (0.35, 14.0), (1.0, 10.0)], u)
        twist = sample_kf([(0, -28.0), (0.32, 26.0), (0.70, 30.0), (1.0, 18.0)], u)
        roll = sample_kf([(0, 4.5), (0.35, -5.5), (1.0, -2.5)], u)
        tassel_swing = sample_kf([(0, 22.0), (0.4, 46.0), (1.0, 24.0)], u)
        tassel_side = sample_kf([(0, -20.0), (0.45, 34.0), (1.0, 18.0)], u)
        feet["L"] = (7.8, -8.2, 3.5, 0.0)
        feet["R"] = (-7.6, 8.0, 4.4, 20.0)
        arms["L"] = (
            sample_kf([(0, -72.0), (0.35, 22.0), (1.0, 10.0)], u),
            sample_kf([(0, -28.0), (0.35, -86.0), (1.0, -74.0)], u),
            sample_kf([(0, 10.0), (0.35, 22.0), (1.0, 16.0)], u),
            sample_kf([(0, -16.0), (0.35, 12.0), (1.0, 6.0)], u),
            0.0,
        )
        arms["R"] = (
            sample_kf([(0, 10.0), (0.28, -82.0), (0.65, -72.0), (1.0, -48.0)], u),
            sample_kf([(0, -54.0), (0.28, -24.0), (0.65, -34.0), (1.0, -56.0)], u),
            sample_kf([(0, 68.0), (0.28, 34.0), (0.65, 18.0), (1.0, 14.0)], u),
            sample_kf([(0, -32.0), (0.28, 56.0), (0.65, 68.0), (1.0, 36.0)], u),
            sample_kf([(0, -1.5), (0.32, 4.2), (1.0, 1.5)], u),
        )

    elif clip == "telegraph_lunge":
        # 突进铁山靠蓄力：深沉压低重心，右肩微斜前顶（twist = +26°），双拳紧扣，赤瞳直视前方！
        bob = sample_kf([(0, -2.6), (0.4, -7.0), (1.0, -9.0)], u)
        lean = sample_kf([(0, 6.0), (0.4, 15.0), (1.0, 21.0)], u)
        pelvis = sample_kf([(0, -4.0), (1.0, 16.0)], u)
        twist = sample_kf([(0, -4.0), (1.0, 26.0)], u)
        roll = sample_kf([(0, 0.0), (1.0, -5.0)], u)
        head_pitch = sample_kf([(0, -4.0), (1.0, -10.0)], u)
        hat_tilt = sample_kf([(0, 0.0), (1.0, 6.0)], u)
        tassel_swing = sample_kf([(0, 8.0), (1.0, 32.0)], u)
        feet["L"] = (7.4, 8.0, 4.2, 16.0)
        feet["R"] = (-7.4, -7.8, 3.5, -2.0)
        arms["R"] = (
            sample_kf([(0, -26.0), (1.0, -22.0)], u),
            sample_kf([(0, -82.0), (1.0, -108.0)], u),
            sample_kf([(0, 15.0), (1.0, 22.0)], u),
            sample_kf([(0, 10.0), (1.0, 24.0)], u),
            sample_kf([(0, 0.0), (1.0, 2.8)], u),
        )
        arms["L"] = (
            sample_kf([(0, -40.0), (1.0, 20.0)], u),
            sample_kf([(0, -72.0), (1.0, -86.0)], u),
            sample_kf([(0, 14.0), (1.0, 22.0)], u),
            0.0,
            0.0,
        )

    elif clip == "lunge":
        # 铁山靠冲锋突撞：右肩甲猛撞向前（twist = +32° 不转背！），后脚蹬地，流苏平飘！
        bob = sample_kf([(0, -8.2), (0.45, -7.0), (1.0, -5.8)], u)
        lean = sample_kf([(0, 22.0), (0.5, 25.0), (1.0, 18.0)], u)
        pelvis = sample_kf([(0, 18.0), (0.6, 22.0), (1.0, 14.0)], u)
        twist = sample_kf([(0, 28.0), (0.55, 34.0), (1.0, 22.0)], u)
        roll = sample_kf([(0, -6.0), (0.5, -7.5), (1.0, -4.0)], u)
        head_pitch = -11.0
        hat_tilt = 7.0
        tassel_swing = 60.0 + 6.0 * sin(w * 2.0)
        feet["R"] = (-7.4, -10.4, 3.5, -4.0)
        feet["L"] = (7.6, 11.8, 5.8, 30.0)
        arms["R"] = (-24.0, -112.0, 26.0, 28.0, 3.8)
        arms["L"] = (28.0, -78.0, 26.0, 12.0, -1.5)

    elif clip == "hit":
        bob = sample_kf([(0, -1.8), (0.35, -3.2), (1.0, -2.2)], u)
        lean = sample_kf([(0, -7.0), (0.35, -16.0), (1.0, -5.0)], u)
        pelvis = sample_kf([(0, 4.0), (0.35, 10.0), (1.0, 3.0)], u)
        twist = sample_kf([(0, 8.0), (0.35, 18.0), (1.0, 5.0)], u)
        roll = sample_kf([(0, -3.5), (0.35, -7.0), (1.0, -2.0)], u)
        head_pitch = sample_kf([(0, 10.0), (0.35, 16.0), (1.0, 5.0)], u)
        hat_tilt = sample_kf([(0, -6.0), (0.35, -12.0), (1.0, -3.0)], u)
        tassel_swing = sample_kf([(0, -14.0), (0.4, -22.0), (1.0, 6.0)], u)
        feet["L"] = (7.4, -5.2, 3.5, 0.0)
        feet["R"] = (-7.4, 5.6, 3.8, 8.0)
        arms["L"] = (-26.0, -36.0, 42.0, -22.0, -1.0)
        arms["R"] = (-18.0, -30.0, 46.0, 20.0, -1.0)

    elif clip == "defeated":
        # 击倒单膝跪伏关机：左脚前撑、右膝跪地，上身微倾、双臂低垂，斗笠半掩熄灭双瞳（8 方向可读性极佳！）
        bob = sample_kf([(0, -5.5), (0.45, -14.0), (1.0, -18.5)], u)
        lean = sample_kf([(0, 8.0), (0.5, 18.0), (1.0, 24.0)], u)
        pelvis = sample_kf([(0, 4.0), (1.0, -8.0)], u)
        twist = sample_kf([(0, 4.0), (1.0, -10.0)], u)
        head_pitch = sample_kf([(0, 2.0), (1.0, 12.0)], u)
        hat_tilt = sample_kf([(0, 0.0), (1.0, 10.0)], u)
        tassel_swing = sample_kf([(0, 8.0), (1.0, 22.0)], u)
        feet["L"] = (7.8, -6.8, 3.5, 0.0)
        feet["R"] = (-7.4, 9.2, 4.2, 46.0)
        arms["L"] = (
            sample_kf([(0, -12.0), (1.0, -28.0)], u),
            sample_kf([(0, -40.0), (1.0, -18.0)], u),
            sample_kf([(0, 20.0), (1.0, 16.0)], u),
            -6.0,
            0.0,
        )
        arms["R"] = (
            sample_kf([(0, -10.0), (1.0, -18.0)], u),
            sample_kf([(0, -38.0), (1.0, -16.0)], u),
            sample_kf([(0, 22.0), (1.0, 18.0)], u),
            6.0,
            0.0,
        )

    # 关键：与 mortal_12 一致，chest 以 root 为基准独立施拧（不与 pelvis 双倍叠加！）
    root = T((sway, 0.0, bob))
    hip = root @ pivot((0, 0, 40), rot(pelvis, "Z") @ rot(roll, "Y"))
    chest = root @ pivot((0, 0, 49), rot(lean, "X") @ rot(twist, "Z") @ rot(-roll * 0.65, "Y"))
    head = chest @ pivot((0, 0, 70), rot(-twist * 0.72, "Z") @ rot(-lean * 0.50 + head_pitch, "X") @ rot(roll * 0.5, "Y"))
    hat = head @ pivot((0, 0.5, 81.6), rot(hat_tilt, "X"))
    tassel = hat @ pivot((0, 22.0, 78.0), rot(tassel_swing, "X") @ rot(tassel_side, "Y"))

    pose = {
        "Root": M.Identity(4),
        "Hip": hip,
        "Spine": chest,
        "Head": head,
        "Hat": hat,
        "Tassel": tassel,
    }

    knees = {}
    for s, k in [(-1, "R"), (1, "L")]:
        fx, fy, fz, toe = feet[k]
        knees[k] = leg_ik(hip, s, k, fx, fy, fz, toe, pose)

    lift_f = max(0.0, -(min(knees["L"].y, knees["R"].y)) * 1.45)
    lift_b = max(0.0, (max(knees["L"].y, knees["R"].y)) * 1.35)
    pose["TassetF"] = hip @ pivot((0, -6.0, 45.0), rot(-min(28.0, 4.0 + lift_f), "X"))
    pose["TassetB"] = hip @ pivot((0, 6.0, 45.0), rot(min(26.0, 4.0 + lift_b), "X"))
    pose["TassetL"] = hip @ pivot((8.2, 0, 45.0), rot(6.0 + max(0.0, -knees["L"].y * 0.8), "Y"))
    pose["TassetR"] = hip @ pivot((-8.2, 0, 45.0), rot(-(6.0 + max(0.0, -knees["R"].y * 0.8)), "Y"))
    pose["Sash"] = hip @ pivot((5.8, -5.8, 46.0), rot(-min(34.0, 6.0 + lift_f * 0.9), "X") @ rot(4.0 * c, "Y"))

    for s, k in [(-1, "R"), (1, "L")]:
        ap, eb, fl, ay, py = arms[k]
        upper = chest @ T((0.0, -py, 0.0)) @ pivot((11.8 * s, 0.0, 65.8), rot(ay, "Z") @ rot(ap, "X") @ rot(-s * fl, "Y"))
        fore = upper @ pivot((13.4 * s, 0.0, 52.0), rot(eb, "X"))
        pose["Arm" + k] = upper
        pose["Elbow" + k] = fore
        pose["Hand" + k] = fore

    return pose


clips_out = {}
clip_eyes = {}
rig.animation_data_create()

for clip, (n_frames, eye_tone) in CLIP_SPEC.items():
    action = bpy.data.actions.new(clip)
    action.use_fake_user = True
    rig.animation_data.action = action
    clips_out[clip] = []
    clip_eyes[clip] = eye_tone
    for i in range(n_frames):
        pose = motion(clip, i, n_frames)
        frame = 1 + i * 2
        for b in rig.pose.bones:
            name = b.name
            parent = pose[b.parent.name] if b.parent else M.Identity(4)
            b.matrix_basis = rest[name].inverted() @ parent.inverted() @ pose[name] @ rest[name]
            for chan in ("location", "rotation_quaternion", "scale"):
                b.keyframe_insert(data_path=chan, frame=frame)
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        clips_out[clip].append(
            {
                name: [[round(v, 5) for v in row] for row in (rig.pose.bones[name].matrix @ rest[name].inverted())][:3]
                for name in rest
            }
        )
    action.asset_mark()

rig.animation_data.action = bpy.data.actions["idle"]
scene.frame_start = 1
scene.frame_end = 16
scene.frame_set(1)

unit = 1.48 / 85.0
rig.scale = (unit, unit, unit)
bpy.ops.object.camera_add(location=(0, -210 * unit, unit * (46 + 210 * sin(radians(23.5)) / cos(radians(23.5)))))
cam = bpy.context.object
cam.rotation_euler = (V((0, 0, 46 * unit)) - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.type = "ORTHO"
cam.data.ortho_scale = 114 * unit
scene.camera = cam

bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "puppet.blend"))
(OUT / "poses.json").write_text(
    json.dumps(
        {"tones": TONES, "clip_eyes": clip_eyes, "model": model, "clips": clips_out},
        separators=(",", ":"),
    ),
    encoding="utf-8",
)
print(f"OK: saved polished puppet.blend and poses.json ({len(model)} parts, {len(clips_out)} clips)")
