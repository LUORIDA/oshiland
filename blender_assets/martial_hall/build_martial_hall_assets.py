"""演武堂模块化原创三维资产生成器（本地 Blender 5.x 独立进程运行）。

严格对齐青岚镇西坡民居定色与《模块化资产规范》：
- 仅输出到 blender_assets/martial_hall/、assets/models/martial_hall/ 与 scripts/martial_hall_colors.gd
- 绝不修改或覆盖青岚镇主世界及任何共用 GLB 资源
- 共享像素纹理留在外部（export_image_format='NONE'），运行时与 west_cottage.gdshader 色阶一致
"""

import bpy
import bmesh
from pathlib import Path
from math import pi, sin, cos, tau, radians
from mathutils import Vector, Matrix
from random import Random

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
TEX_DIR = PROJECT / "assets" / "textures" / "pixel"
GLB_DIR = PROJECT / "assets" / "models" / "martial_hall"
RENDER_DIR = HERE / "renders"
GLB_DIR.mkdir(parents=True, exist_ok=True)
RENDER_DIR.mkdir(parents=True, exist_ok=True)

rng = Random(707)
rand = rng.uniform

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

col_proto = bpy.data.collections.new("00_Prototypes")
col_scene = bpy.data.collections.new("01_MartialHall_Assembly")
scene.collection.children.link(col_proto)
scene.collection.children.link(col_scene)

mats = {}
mat_meta = {}


def srgb_hex(h: str):
    return tuple((int(h[i:i + 2], 16) / 255.0) ** 2.2 for i in (0, 2, 4)) + (1.0,)


def make_mat(key: str, colors: str, texture: str = "", levels=(), glow: float = 0.0, direct_tex: str = ""):
    """建立与青岚镇 west_cottage.gdshader 一一对应的量化像素材质。"""
    mname = f"Mat_MH_{key}"
    m = bpy.data.materials.new(mname)
    mats[key] = m
    m.use_nodes = True
    tree = m.node_tree
    bs = tree.nodes.get("Principled BSDF")
    bs.inputs["Roughness"].default_value = 0.94
    bs.inputs["Specular IOR Level"].default_value = 0.06

    if direct_tex:
        im = tree.nodes.new("ShaderNodeTexImage")
        im.image = bpy.data.images.load(str(TEX_DIR / direct_tex), check_existing=True)
        im.interpolation = "Closest"
        im.location = (-420, 210)
        tree.links.new(im.outputs["Color"], bs.inputs["Base Color"])
        m.diffuse_color = srgb_hex("36271d")
        mat_meta[mname] = {"direct": direct_tex, "glow": glow}
        return key

    palette = colors.split()
    mid = srgb_hex(palette[len(palette) // 2])
    m.diffuse_color = mid
    bs.inputs["Base Color"].default_value = mid
    stops = []

    if texture:
        tex_file = f"v2_{texture}.png"
        im = tree.nodes.new("ShaderNodeTexImage")
        im.image = bpy.data.images.load(str(TEX_DIR / tex_file), check_existing=True)
        im.interpolation = "Closest"
        im.location = (-740, 210)
        ramp = tree.nodes.new("ShaderNodeValToRGB")
        ramp.location = (-420, 210)
        r = ramp.color_ramp
        r.interpolation = "CONSTANT"
        r.elements.remove(r.elements[1])
        for i, (lev, shade) in enumerate(zip(levels, palette)):
            el = r.elements.new(lev) if i else r.elements[0]
            col = srgb_hex(shade)
            el.color = col
            stops.append((col[:3], lev))
        tree.links.new(im.outputs["Color"], ramp.inputs[0])
        tree.links.new(ramp.outputs[0], bs.inputs["Base Color"])
        mat_meta[mname] = {"tex": tex_file, "glow": glow, "stops": stops}
    else:
        mat_meta[mname] = {"tex": "", "glow": glow, "stops": [(mid[:3], 0.0)]}

    if glow > 0.0:
        bs.inputs["Emission Color"].default_value = mid
        bs.inputs["Emission Strength"].default_value = glow
    return key


# === 与青岚镇完全统一的色板（对齐 west_cottage_colors.gd） ===
WOOD = make_mat("DarkCedar", "332c27 52473c 6c5f4f 867761 a39178 c4b294", "aged_walnut_wood", [0, .012, .025, .05, .083, .15])
JOINERY = make_mat("Joinery", "3f342a 5f5242 7c6b56 988469 b39f81 d1bc9c", "aged_walnut_wood", [0, .014, .028, .048, .095, .16])
WALNUT = make_mat("Walnut", "4a2d1b 683d22 824e2a a06436 bd844e", "aged_walnut_wood", [0, .018, .038, .084, .16])
WAXWOOD = make_mat("Waxwood", "7d6346 9a7c58 b8986e d2b488 e6cca2", "aged_walnut_wood", [0, .018, .042, .088, .16])
VERMILION = make_mat("Vermilion", "481d18 6a2920 8a3629 a64734 c06145", "aged_walnut_wood", [0, .016, .036, .080, .15])
LIME = make_mat("Lime", "66523b 90724d b4936e d4b68d e5cfab f3e2c5", "aged_lime_plaster", [0, .14, .28, .43, .52, .62])
ROOF = make_mat("TileRoof", "262630 363744 474958 565b68 6a707a 888c96 b2af9e", "roof_dark_tiles", [0, .006, .014, .028, .046, .075, .15])
RIDGE = make_mat("RoofRidge", "28252a 46444a 616067 818183 989798", "aged_lime_plaster", [0, .22, .41, .54, .64])
STONE = [
    make_mat(f"Stone{i}", p, "aged_lime_plaster", [0, .24, .42, .54, .62])
    for i, p in enumerate([
        "4a4844 66615c 827a6d a59c8d bdb3a0",
        "474544 61605c 797874 95938b b2ac9e",
        "50473e 696052 8b7f6b b5a489 ccb89b",
        "414044 595960 74747a 898a8a aaaa9e",
    ])
]
ROCK = make_mat("CliffRock", "353839 4d5252 676d6b 838882 9fa399", "cliff_stone", [0, .16, .34, .52, .68])
BRONZE = make_mat("Bronze", "3e301d 5c4829 7d6438 9e8049 bd9f62", "aged_lime_plaster", [0, .22, .40, .55, .68])
BRASS = make_mat("Brass", "bf8145")
IRON = make_mat("Iron", "342e2a")
STEEL = make_mat("Steel", "6a7178 868e96 a8b0b8 c8d0d8", "aged_lime_plaster", [0, .28, .48, .64])
HEMP = make_mat("Hemp", "6e583a 8f744f b09369 ccaf82 e0c79c", "hemp_awning", [0, .20, .38, .54, .68])
HEMP_DARK = make_mat("HempDark", "4f3e29 6b5539 876c4a a1845d", "hemp_awning", [0, .24, .46, .64])
CRIMSON = make_mat("Crimson", "6e1f1b 962c24 b93d2e d65842", "hemp_awning", [0, .24, .46, .66])
BANNER_CLOTH = make_mat("BannerCloth", "8a7254 ab906b c7ae86 dec8a2", "hemp_awning", [0, .22, .44, .64])
MORTAR = make_mat("Mortar", "393531")
CLAY_CAP = make_mat("FiredClay", "4b4545")
MOSS = make_mat("Moss", "687638")
MAPLE_LEAF = make_mat("MapleLeaf", "8f2f24 b8442a d46c32", "aged_lime_plaster", [0, .36, .62])
LANTERN_LIT = make_mat("LanternPaper", "ff9b37", glow=1.35)
LANTERN_RIB = make_mat("LanternRib", "be6225", glow=0.55)
EMBER = make_mat("Ember", "e65824", glow=1.15)
PLAQUE_FACE = make_mat("PlaqueFace", "221814", direct_tex="mh_plaque_yanwutang.png")
BACKDROP_MAT = make_mat("Backdrop", "e8dfd0")


class Part:
    """单网格多材质建模构建器（沿用西坡民居验证过的 UV 朝向与倒角石块手法）。"""

    def __init__(self, name: str):
        self.name = name
        self.v = []
        self.f = []
        self.uv = []
        self.keys = []

    def face(self, mat, ids, uv=None):
        self.keys.append(mat)
        self.f.append(list(ids))
        if uv is not None:
            self.uv.extend(uv)
            return
        a, b, c = [Vector(self.v[j]) for j in ids[:3]]
        n = (b - a).cross(c - a)
        i = max(range(3), key=lambda k: abs(n[k]))
        u, v = [(1, 2), (0, 2), (0, 1)][i]
        if mat in (WOOD, JOINERY, WALNUT, WAXWOOD, VERMILION):
            delta = lambda k: max(self.v[j][k] for j in ids) - min(self.v[j][k] for j in ids)
            if delta(u) < delta(v):
                u, v = v, u
            start = min(self.v[j][v] for j in ids)
            row = rng.randrange(12)
            self.uv.extend(
                (self.v[j][u] * 0.34, (row + 0.11 + (self.v[j][v] - start) * 0.78 / max(0.18, delta(v))) / 12.0)
                for j in ids
            )
        elif mat == LIME:
            self.uv.extend((self.v[j][u] * 0.39, 0.99 - (self.v[j][v] - 0.50) * 0.46) for j in ids)
        elif mat in (HEMP, HEMP_DARK, CRIMSON, BANNER_CLOTH):
            self.uv.extend((self.v[j][u] * 1.15, self.v[j][v] * 1.15) for j in ids)
        else:
            du, dv = rand(0.0, 0.65), rand(0.15, 0.31)
            self.uv.extend((du + (self.v[j][u] - a[u]) * 0.45, dv + (self.v[j][v] - a[v]) * 0.31 + 0.21) for j in ids)

    def loft(self, mat, rings, cap_bottom=True, cap_top=True):
        start = len(self.v)
        n = len(rings[0])
        for ring in rings:
            self.v.extend(ring)
        if cap_bottom:
            self.face(mat, list(reversed(range(start, start + n))))
        for k in range(len(rings) - 1):
            a = start + k * n
            for j in range(n):
                x, y = a + j, a + (j + 1) % n
                self.face(mat, [x, y, y + n, x + n])
        if cap_top:
            self.face(mat, list(range(len(self.v) - n, len(self.v))))

    def box(self, mat, x, y, z, w, d, h, b=0.0):
        hw, hd, hh = w * 0.5, d * 0.5, h * 0.5
        b = min(b, hw * 0.65, hd * 0.65, hh * 0.65)
        def ring(dz, r):
            a, c = hw - r, hd - r
            return [(x + i, y + j, z + dz) for i, j in [(-a, -c), (a, -c), (a, c), (-a, c)]]
        if b > 0.0:
            self.loft(mat, [ring(-hh, b), ring(b - hh, 0.0), ring(hh - b, 0.0), ring(hh, b)])
        else:
            self.loft(mat, [ring(-hh, 0.0), ring(hh, 0.0)])

    def rot_box(self, mat, center, size, euler_xyz, b=0.0):
        """任意旋转角度的倒角盒体（用于斜撑、木人桩手臂、鼓架交叉腿等）。"""
        w, d, h = size
        hw, hd, hh = w * 0.5, d * 0.5, h * 0.5
        b = min(b, hw * 0.65, hd * 0.65, hh * 0.65)
        rot = (
            Matrix.Rotation(euler_xyz[2], 3, 'Z')
            @ Matrix.Rotation(euler_xyz[1], 3, 'Y')
            @ Matrix.Rotation(euler_xyz[0], 3, 'X')
        )
        c_vec = Vector(center)
        def ring(dz, r):
            a, c = hw - r, hd - r
            pts = []
            for i, j in [(-a, -c), (a, -c), (a, c), (-a, c)]:
                v = rot @ Vector((i, j, dz)) + c_vec
                pts.append((v.x, v.y, v.z))
            return pts
        if b > 0.0:
            self.loft(mat, [ring(-hh, b), ring(b - hh, 0.0), ring(hh - b, 0.0), ring(hh, b)])
        else:
            self.loft(mat, [ring(-hh, 0.0), ring(hh, 0.0)])

    def lathe(self, mat, x, y, profile, n=12, z_off=0.0, rot_euler=None):
        """围绕 Z 轴或任意旋转轴的车床回转体。"""
        rot = None
        if rot_euler is not None:
            rot = (
                Matrix.Rotation(rot_euler[2], 3, 'Z')
                @ Matrix.Rotation(rot_euler[1], 3, 'Y')
                @ Matrix.Rotation(rot_euler[0], 3, 'X')
            )
        origin = Vector((x, y, z_off))
        rings = []
        for z, r in profile:
            ring = []
            for i in range(n):
                a = tau * i / n
                v = Vector((r * cos(a), r * sin(a), z))
                if rot is not None:
                    v = rot @ v
                v = v + origin
                ring.append((v.x, v.y, v.z))
            rings.append(ring)
        self.loft(mat, rings)

    def brick(self, x, y, z, w, d, h, mat, chip=0.045, jitter=0.004):
        """带侧面厚度、磨圆顶边与自然微缺口的实体石砖。"""
        a, b = w * 0.5, d * 0.5
        cuts = [rand(0.32, 1.55) * chip for _ in range(8)]
        outline = [
            (-a + cuts[0], -b), (a - cuts[1], -b), (a, -b + cuts[2]), (a, b - cuts[3]),
            (a - cuts[4], b), (-a + cuts[5], b), (-a, b - cuts[6]), (-a, -b + cuts[7]),
        ]
        def ring(s, l):
            return [(x + u * s, y + v * s, z + l + rand(-jitter, jitter)) for u, v in outline]
        self.loft(mat, [ring(0.97, 0.0), ring(1.0, max(0.015, h - 0.026)), ring(0.92, h)])

    def quad_slab(self, pts_xy, z0, h, mat, bevel=0.022):
        """任意 4 点凸多边形厚石板（用于八角擂台放射梯形石砖与斜切石块）。"""
        cx = sum(p[0] for p in pts_xy) / len(pts_xy)
        cy = sum(p[1] for p in pts_xy) / len(pts_xy)
        def ring(shrink, z):
            out = []
            for px, py in pts_xy:
                vx, vy = px - cx, py - cy
                ln = max(1e-4, (vx * vx + vy * vy) ** 0.5)
                sc = max(0.2, (ln - shrink) / ln)
                out.append((cx + vx * sc, cy + vy * sc, z + rand(-0.0025, 0.0025)))
            return out
        self.loft(mat, [ring(bevel * 0.35, z0), ring(0.0, z0 + h - bevel), ring(bevel, z0 + h)])

    def finish(self, recalc_normals=True):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.v, [], self.f)
        mesh.update()
        uv = mesh.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", [val for pair in self.uv for val in pair])
        keys = list(dict.fromkeys(self.keys))
        for k in keys:
            mesh.materials.append(mats[k])
        for poly, k in zip(mesh.polygons, self.keys):
            poly.material_index = keys.index(k)
        if recalc_normals:
            bm = bmesh.new()
            bm.from_mesh(mesh)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(mesh)
            bm.free()
        mesh.update()
        return mesh


def add_curved_tile_roof(p: Part, width: float, half_depth: float, ridge_z: float, drop_z: float,
                         cols: int, rows: int = 8, flare_z: float = 0.24, y_center: float = 0.0,
                         add_lichen: bool = True, add_ends: bool = True, add_ridge: bool = True):
    """青岚镇同工艺曲坡筒瓦双坡屋顶（含波浪瓦垄、瓦当滴水与石正脊）。"""
    def rz(x, t):
        # x in [-width/2, width/2], t in [0, 1] (0=ridge, 1=eave)
        edge = (abs(x) / max(0.2, width * 0.5)) ** 4
        return ridge_z - drop_z * (1.28 * t - 0.28 * t * t) + flare_z * t * t * edge

    n = cols * 6
    for side in (-1, 1):
        base_top = len(p.v)
        for j in range(rows + 1):
            t = j / rows
            for i in range(n + 1):
                x = (i / n - 0.5) * width
                y = y_center + side * half_depth * t
                wave = 0.068 * (sin(pi * i / 6.0) ** 2)
                p.v.append((x, y, rz(x, t) + wave))
        base_bot = len(p.v)
        for j in range(rows + 1):
            t = j / rows
            for i in range(n + 1):
                x = (i / n - 0.5) * width
                y = y_center + side * half_depth * t
                p.v.append((x, y, rz(x, t) - 0.088))
        for j in range(rows):
            for i in range(n):
                a = base_top + j * (n + 1) + i
                u = i / 72.0
                v = 1.0 - j * 9.0 / (14.0 * rows)
                dv = 9.0 / (14.0 * rows)
                quad = [a, a + n + 1, a + n + 2, a + 1] if side == -1 else [a, a + 1, a + n + 2, a + n + 1]
                uvs = [(u, v), (u, v - dv), (u + 1.0 / 72.0, v - dv), (u + 1.0 / 72.0, v)]
                if side == 1:
                    uvs = [uvs[0], uvs[3], uvs[2], uvs[1]]
                p.face(ROOF, quad, uvs)
                ab = base_bot + j * (n + 1) + i
                quad_b = [ab, ab + 1, ab + n + 2, ab + n + 1] if side == -1 else [ab, ab + n + 1, ab + n + 2, ab + 1]
                p.face(WOOD, quad_b)
        # 封闭檐口与山墙侧厚度
        for j in range(rows):
            for i in (0, n):
                at = base_top + j * (n + 1) + i
                ab = base_bot + j * (n + 1) + i
                ids = [at, ab, ab + n + 1, at + n + 1]
                if (side == -1 and i == n) or (side == 1 and i == 0):
                    ids = list(reversed(ids))
                p.face(RIDGE, ids)
        for i in range(n):
            at = base_top + rows * (n + 1) + i
            ab = base_bot + rows * (n + 1) + i
            ids = [at, at + 1, ab + 1, ab] if side == -1 else [at, ab, ab + 1, at + 1]
            p.face(CLAY_CAP, ids)

        # 山墙斜垂脊
        for s_x in (-1, 1):
            rings = []
            for j in range(rows + 1):
                t = j / rows
                ex = (width * 0.5 - 0.045) * s_x
                ey = y_center + side * half_depth * t
                ez = rz(ex, t)
                rings.append([(ex + dx, ey, ez + dz) for dx, dz in [(-0.058, -0.075), (0.058, -0.075), (0.058, 0.095), (-0.058, 0.095)]])
            p.loft(RIDGE, rings)

        # 圆形瓦当滴水
        if add_ends:
            for i in range(cols):
                x = width * ((i + 0.5) / cols - 0.5)
                ez = rz(x, 1.0)
                ey = y_center + side * (half_depth + 0.015)
                for mat, dy_in, dy_out, rad in ((RIDGE, -0.05, 0.0, 0.078), (CLAY_CAP, 0.0, 0.018, 0.056)):
                    r0 = [(x + rad * cos(tau * k / 8), ey + side * dy_in, ez - 0.005 + rad * sin(tau * k / 8)) for k in range(8)]
                    r1 = [(x + rad * cos(tau * k / 8), ey + side * dy_out, ez - 0.005 + rad * sin(tau * k / 8)) for k in range(8)]
                    p.loft(mat, [r0, r1] if side == 1 else [r1, r0])
                # 椽头
                p.box(WOOD, x, y_center + side * (half_depth - 0.12), ez - 0.11, 0.082, 0.22, 0.095, 0.008)

        if add_lichen:
            lic = Random(811 + (0 if side < 0 else 53))
            for _ in range(max(2, cols // 5)):
                ci = lic.randrange(cols)
                t = lic.uniform(0.22, 0.82)
                for _k in range(5):
                    xx = (ci + lic.uniform(0.2, 0.78)) / cols
                    yy = t + lic.uniform(-0.04, 0.04)
                    lx = (xx - 0.5) * width
                    p.box(MOSS, lx, y_center + side * half_depth * yy, rz(lx, yy) + 0.052, 0.036, 0.042, 0.022)

    if add_ridge:
        p.box(CLAY_CAP, 0.0, y_center, ridge_z + 0.055, width - 0.16, 0.24, 0.14, 0.01)
        rcnt = max(4, int(round((width - 0.30) / 0.38)))
        step = (width - 0.36) / rcnt
        for i in range(rcnt):
            rx = (i + 0.5) * step - (width - 0.36) * 0.5
            p.brick(rx, y_center, ridge_z + 0.06, step - 0.012, 0.28, 0.145, RIDGE, 0.022)
        for sx in (-1, 1):
            wx = sx * (width * 0.5 - 0.14)
            p.brick(wx, y_center, ridge_z + 0.04, 0.28, 0.32, 0.28, RIDGE, 0.03)
            p.brick(wx, y_center, ridge_z + 0.29, 0.22, 0.24, 0.06, STONE[0], 0.018)


def add_lantern(p: Part, x: float, y: float, top_z: float, scale: float = 1.0):
    """青岚同款竹骨暖光挂灯（原点在吊环顶）。"""
    s = scale
    p.lathe(IRON, x, y, [(-0.15 * s, 0.012 * s), (0.0, 0.012 * s)], 8, z_off=top_z)
    p.lathe(LANTERN_LIT, x, y, [
        (-0.52 * s, 0.088 * s), (-0.45 * s, 0.148 * s),
        (-0.22 * s, 0.148 * s), (-0.15 * s, 0.088 * s),
    ], 14, z_off=top_z)
    for dz in (-0.548, -0.168):
        p.lathe(WOOD, x, y, [(dz * s, 0.106 * s), ((dz + 0.042) * s, 0.106 * s)], 12, z_off=top_z)
    # 底部小穗
    p.lathe(CRIMSON, x, y, [(-0.68 * s, 0.018 * s), (-0.54 * s, 0.026 * s)], 8, z_off=top_z)
    for dz in (-0.46, -0.40, -0.34, -0.28, -0.22):
        p.lathe(LANTERN_RIB, x, y, [(dz * s, 0.150 * s), ((dz + 0.011) * s, 0.150 * s)], 14, z_off=top_z)
    for i in range(8):
        a = tau * i / 8.0
        p.box(LANTERN_RIB, x + 0.146 * s * cos(a), y + 0.146 * s * sin(a), top_z - 0.335 * s, 0.010 * s, 0.010 * s, 0.26 * s)


# ==============================================================================
# 1. 演武场模块化实心石砖（mh_paver_a..d, mh_curb_edge, mh_seam_grass, mh_maple_leaves）
# ==============================================================================
meshes = {}

for idx, tag in enumerate(("a", "b", "c", "d")):
    p = Part(f"mh_paver_{tag}")
    p.brick(0.0, 0.0, 0.0, 0.82, 0.54, 0.095, STONE[idx], chip=0.052 if idx != 2 else 0.038)
    if idx == 3:
        for _ in range(6):
            p.box(MOSS, rand(-0.26, 0.26), rand(0.14, 0.22), 0.095, rand(0.022, 0.055), rand(0.022, 0.048), 0.010)
    meshes[p.name] = p.finish()

p = Part("mh_curb_edge")
p.brick(0.0, 0.0, 0.0, 1.20, 0.26, 0.115, STONE[1], chip=0.028)
meshes[p.name] = p.finish()

p = Part("mh_seam_grass")
for _ in range(16):
    gx, gy = rand(-0.14, 0.14), rand(-0.07, 0.07)
    gh = rand(0.07, 0.21)
    dx, dy = rand(-0.09, 0.09), rand(-0.06, 0.06)
    p.loft(MOSS, [
        [(gx + dx * t + cos(a) * r, gy + dy * t + sin(a) * r, z) for a in (0.0, 2.094, 4.188)]
        for t, r, z in ((0.0, 0.015, -0.02), (0.38, 0.018, gh * 0.48), (1.0, 0.002, gh))
    ])
meshes[p.name] = p.finish()

p = Part("mh_maple_leaves")
for _ in range(14):
    lx, ly = rand(-0.48, 0.48), rand(-0.36, 0.36)
    p.rot_box(MAPLE_LEAF, (lx, ly, 0.008), (rand(0.045, 0.085), rand(0.035, 0.068), 0.008), (rand(-0.06, 0.06), rand(-0.06, 0.06), rand(0, tau)))
meshes[p.name] = p.finish()


# ==============================================================================
# 2. 中央八角青石嵌铜擂台（mh_ring_curb_seg, mh_ring_corner_bronze, mh_ring_wedge, mh_ring_medallion）
# ==============================================================================
RING_APOTHEM = 6.22  # 内切圆半径（八角顶点外接半径 ~6.73 m，与原 6.8 m 擂台一致且为西侧木人桩留足通道）
RING_OUTER_R = RING_APOTHEM / cos(pi / 8.0)
RING_EDGE_HALF = RING_APOTHEM * sin(pi / 8.0) / cos(pi / 8.0)

# 2a. 单边八角锁边青石压顶（5 块厚实倒角条石，高出周边院砖约 4cm 形成利落台缘又不绊脚）
p = Part("mh_ring_curb_seg")
seg_span = RING_EDGE_HALF * 2.0 - 0.50
n_blocks = 5
bw = seg_span / n_blocks
for i in range(n_blocks):
    bx = (i + 0.5) * bw - seg_span * 0.5
    p.brick(bx, -RING_APOTHEM, -0.02, bw - 0.016, 0.52, 0.135, STONE[(i + 1) % 4], chip=0.024, jitter=0.002)
p.box(MORTAR, 0.0, -RING_APOTHEM, -0.02, seg_span + 0.24, 0.56, 0.095)
meshes[p.name] = p.finish()

# 2b. 八角顶点做旧嵌铜护角（位于顶点 (0, -RING_OUTER_R)，外沿切角自然衔接两侧石边）
p = Part("mh_ring_corner_bronze")
cy = -RING_OUTER_R + 0.10
p.brick(0.0, cy, -0.02, 0.68, 0.64, 0.152, BRONZE, chip=0.085, jitter=0.001)
p.box(BRONZE, 0.0, cy, 0.138, 0.44, 0.40, 0.020, 0.006)
p.box(IRON, 0.0, cy, 0.146, 0.24, 0.20, 0.012, 0.004)
for rx in (-0.17, 0.17):
    for ry in (-0.14, 0.14):
        p.lathe(BRASS, rx, cy + ry, [(0.140, 0.026), (0.158, 0.018)], 8)
meshes[p.name] = p.finish()

# 2c. 1/8 擂台放射状石砖扇面（6 圈同心手工倒角梯形石砖 + 暗铜嵌线，绕原点旋转 8 次）
p = Part("mh_ring_wedge")
a0, a1 = -pi / 8.0, pi / 8.0
radii = [0.96, 1.78, 2.64, 3.52, 4.44, 5.36, RING_APOTHEM - 0.22]
for ci in range(len(radii) - 1):
    r_in, r_out = radii[ci], radii[ci + 1]
    sub_n = 2 if ci < 2 else (3 if ci < 4 else 4)
    for sj in range(sub_n):
        t0 = a0 + (a1 - a0) * (sj / sub_n)
        t1 = a0 + (a1 - a0) * ((sj + 1) / sub_n)
        gap_a = 0.007 / max(1.0, r_in)
        ta, tb = t0 + gap_a, t1 - gap_a
        ri0 = r_in / cos(ta)
        ri1 = r_in / cos(tb)
        ro0 = (r_out - 0.018) / cos(ta)
        ro1 = (r_out - 0.018) / cos(tb)
        pts = [
            (ri0 * sin(ta), -ri0 * cos(ta)),
            (ri1 * sin(tb), -ri1 * cos(tb)),
            (ro1 * sin(tb), -ro1 * cos(tb)),
            (ro0 * sin(ta), -ro0 * cos(ta)),
        ]
        st_idx = (ci * 3 + sj) % 3
        p.quad_slab(pts, -0.02, 0.072, STONE[st_idx], bevel=0.020)
    if ci in (1, 4):
        rm = radii[ci + 1] - 0.008
        for k in range(4):
            ta = a0 + (a1 - a0) * (k / 4.0)
            tb = a0 + (a1 - a0) * ((k + 1) / 4.0)
            r1a, r1b = (rm - 0.032) / cos(ta), (rm - 0.032) / cos(tb)
            r2a, r2b = (rm + 0.032) / cos(ta), (rm + 0.032) / cos(tb)
            pts_b = [
                (r1a * sin(ta), -r1a * cos(ta)),
                (r1b * sin(tb), -r1b * cos(tb)),
                (r2b * sin(tb), -r2b * cos(tb)),
                (r2a * sin(ta), -r2a * cos(ta)),
            ]
            p.quad_slab(pts_b, 0.018, 0.042, BRONZE, bevel=0.006)
p.quad_slab([
    (0.0, 0.0),
    (RING_OUTER_R * sin(a0), -RING_OUTER_R * cos(a0)),
    (RING_OUTER_R * sin(a1), -RING_OUTER_R * cos(a1)),
    (0.0, -0.02),
], -0.04, 0.068, MORTAR, bevel=0.002)
meshes[p.name] = p.finish()

# 2d. 擂台中心做旧青铜武道纹盘（清晰立体八向铜辐 + 双同心浮雕环 + 玄铁中枢）
p = Part("mh_ring_medallion")
p.lathe(STONE[3], 0.0, 0.0, [(-0.02, 0.98), (0.046, 0.96), (0.062, 0.92)], 16)
p.lathe(MORTAR, 0.0, 0.0, [(0.050, 0.88), (0.064, 0.86)], 16)
# 外铜环（清晰凸出 6mm）
p.lathe(BRONZE, 0.0, 0.0, [(0.056, 0.88), (0.074, 0.85), (0.074, 0.74), (0.056, 0.72)], 16)
# 凹石纹底盘
p.lathe(STONE[0], 0.0, 0.0, [(0.052, 0.73), (0.062, 0.72)], 16)
# 八向青铜武道辐线（清晰高于石盘表面）
for k in range(8):
    ang = k * pi / 4.0
    p.rot_box(BRONZE, (0.55 * cos(ang), 0.55 * sin(ang), 0.067), (0.38, 0.065, 0.018), (0.0, 0.0, ang), 0.004)
# 内铜环与玄铁太极中枢
p.lathe(BRONZE, 0.0, 0.0, [(0.056, 0.42), (0.075, 0.39), (0.075, 0.25), (0.056, 0.23)], 16)
p.lathe(IRON, 0.0, 0.0, [(0.058, 0.23), (0.070, 0.20)], 12)
p.lathe(BRASS, 0.0, 0.0, [(0.064, 0.11), (0.076, 0.08)], 12)
meshes[p.name] = p.finish()


# ==============================================================================
# 3. 训练木人桩（拆成固定石礅 + 随 _body_pivot 弹簧摇摆的缠麻实木桩身）
# ==============================================================================
# 3a. 固定八角凿石礅（高 0.24 m）
p = Part("mh_dummy_base")
p.lathe(STONE[1], 0.0, 0.0, [(0.0, 0.55), (0.06, 0.56), (0.16, 0.50), (0.22, 0.44), (0.24, 0.40)], 8)
# 顶部凿刻石环与深暗榫槽
p.lathe(STONE[0], 0.0, 0.0, [(0.22, 0.34), (0.255, 0.31)], 8)
p.lathe(MORTAR, 0.0, 0.0, [(0.23, 0.24), (0.258, 0.23)], 8)
# 四枚锻铁固定楔块
for k in range(4):
    a = k * pi * 0.5 + pi * 0.25
    p.rot_box(IRON, (0.29 * cos(a), 0.29 * sin(a), 0.255), (0.085, 0.048, 0.045), (0.0, 0.0, a), 0.006)
meshes[p.name] = p.finish()

# 3b. 摇摆实木缠麻木人桩身（原点在枢轴底 z=0，挂接 _body_pivot @ y=0.22m；正前方为 Blender -Y -> Godot +Z）
p = Part("mh_dummy_body")
# 老硬木车削主干（微收分 + 顶部圆冠 + 微微击打磨亮腰节）
p.lathe(WALNUT, 0.0, 0.0, [
    (0.00, 0.225), (0.12, 0.228), (0.58, 0.218), (0.64, 0.205),
    (1.20, 0.202), (1.26, 0.214), (1.50, 0.206), (1.58, 0.188),
    (1.66, 0.145), (1.72, 0.075), (1.74, 0.015),
], 12)
# 顶部木冠颈槽装饰环
p.lathe(WOOD, 0.0, 0.0, [(1.48, 0.216), (1.515, 0.216)], 12)
# 胸腹多层粗麻绳立体螺旋缠扎（11 圈有起伏与色差的真实绳股 + 垂尾绳结）
for ci in range(11):
    rz = 0.65 + ci * 0.049
    r_bulge = 0.232 + 0.009 * sin(ci * 1.1) + rand(-0.003, 0.004)
    rmat = HEMP_DARK if ci in (3, 4, 5, 6) else HEMP  # 中段拳脚击打汗渍磨损偏深
    p.lathe(rmat, 0.0, 0.0, [
        (rz - 0.023, r_bulge - 0.016),
        (rz - 0.011, r_bulge),
        (rz + 0.011, r_bulge),
        (rz + 0.023, r_bulge - 0.016),
    ], 14)
# 侧面麻绳结与两根垂尾
p.rot_box(HEMP_DARK, (0.235, 0.04, 0.66), (0.055, 0.068, 0.052), (0.12, 0.2, 0.1), 0.012)
p.rot_box(HEMP, (0.242, 0.06, 0.56), (0.028, 0.032, 0.17), (0.15, -0.08, 0.0), 0.007)
p.rot_box(HEMP_DARK, (0.228, 0.09, 0.58), (0.024, 0.028, 0.13), (-0.12, 0.08, 0.0), 0.006)
# 上下两道铆钉锻铁箍
for bz in (0.605, 1.215):
    p.lathe(IRON, 0.0, 0.0, [(bz - 0.028, 0.236), (bz + 0.028, 0.236)], 12)
    for k in range(8):
        a = tau * k / 8.0
        p.box(BRASS, 0.242 * cos(a), 0.242 * sin(a), bz, 0.022, 0.022, 0.022, 0.004)

# 经典咏春/武侠木人桩三根榫卯木手 + 一根屈膝踢腿桩（朝向 Blender -Y 即 Godot +Z！）
arm_defs = [
    # (origin_xyz, euler_xyz, length, r_base, r_tip)
    ((-0.14, -0.10, 1.15), (radians(84.0), 0.0, radians(-18.0)), 0.58, 0.056, 0.038),  # 左上桩手
    ((0.14, -0.10, 1.07), (radians(86.0), 0.0, radians(18.0)), 0.58, 0.056, 0.038),    # 右上桩手
    ((0.00, -0.12, 0.80), (radians(88.0), 0.0, 0.0), 0.54, 0.058, 0.040),              # 中路护腹手
]
for orig, eul, ln, rb, rt in arm_defs:
    # 穿身木手（带磨损亮木尖端）
    p.lathe(WALNUT, orig[0], orig[1], [(0.0, rb), (ln * 0.78, rt * 1.08), (ln * 0.94, rt), (ln, rt * 0.55)], 8, z_off=orig[2], rot_euler=eul)
    # 桩身正背面的方形木榫框与固定木楔
    p.box(WOOD, orig[0] * 0.7, 0.21, orig[2], 0.085, 0.095, 0.092, 0.01)
    p.box(WAXWOOD, orig[0] * 0.7, 0.26, orig[2], 0.042, 0.055, 0.135, 0.007)

# 下路屈膝踢腿木桩（先斜出再向下折）
p.rot_box(WALNUT, (0.0, -0.27, 0.44), (0.105, 0.34, 0.105), (radians(18.0), 0.0, 0.0), 0.018)
p.rot_box(WAXWOOD, (0.0, -0.44, 0.26), (0.098, 0.105, 0.36), (radians(-22.0), 0.0, 0.0), 0.018)
p.box(WOOD, 0.0, 0.22, 0.48, 0.11, 0.09, 0.12, 0.01)
meshes[p.name] = p.finish()


# ==============================================================================
# 4. 榫卯实木兵器架 + 4 件独立可复用兵器 + 练功石锁 + 演武立鼓
# ==============================================================================
# 4a. 兵器架（2.28 m 宽 × 1.54 m 高 × 0.66 m 深，底部槽位对应 4 件兵器）
p = Part("mh_weapon_rack")
for sx in (-1.02, 1.02):
    # 八字虎脚底座 + 双阶稳足
    p.box(WOOD, sx, 0.0, 0.065, 0.18, 0.72, 0.13, 0.016)
    p.box(JOINERY, sx, -0.28, 0.095, 0.21, 0.15, 0.14, 0.018)
    p.box(JOINERY, sx, 0.28, 0.095, 0.21, 0.15, 0.14, 0.018)
    # 主立柱 + 顶卷云头
    p.box(WALNUT, sx, 0.0, 0.78, 0.13, 0.13, 1.38, 0.014)
    p.box(JOINERY, sx, 0.0, 1.50, 0.17, 0.19, 0.09, 0.016)
    p.box(WALNUT, sx, 0.0, 1.57, 0.11, 0.13, 0.08, 0.014)
    # 前后斜撑雀替
    p.rot_box(JOINERY, (sx, -0.17, 0.24), (0.08, 0.28, 0.075), (radians(42.0), 0.0, 0.0), 0.008)
    p.rot_box(JOINERY, (sx, 0.17, 0.24), (0.08, 0.28, 0.075), (radians(-42.0), 0.0, 0.0), 0.008)
    # 锻铁角码
    p.box(IRON, sx, 0.0, 0.14, 0.155, 0.16, 0.06, 0.005)
    p.box(IRON, sx, 0.0, 1.32, 0.155, 0.15, 0.055, 0.005)

# 底部承槽与防滑隔档
p.box(WOOD, 0.0, 0.0, 0.16, 2.18, 0.30, 0.09, 0.010)
p.box(JOINERY, 0.0, -0.13, 0.22, 2.04, 0.045, 0.065, 0.006)
p.box(JOINERY, 0.0, 0.13, 0.22, 2.04, 0.045, 0.065, 0.006)
# 中梁 + 上托梁（预留前后托槽）
for hy in (0.68, 1.24):
    p.box(WALNUT, 0.0, 0.0, hy, 2.28, 0.095, 0.095, 0.010)
    # 兵器限位木钉
    for px in (-0.80, -0.40, 0.0, 0.40, 0.80):
        p.box(JOINERY, px, -0.075, hy + 0.02, 0.036, 0.085, 0.055, 0.006)
meshes[p.name] = p.finish()

# 4b. 独立兵器 1：唐横刀（竖置，原点在刀柄底端 z=0，长 1.26 m，宽厚刃身一眼区分于长剑）
p = Part("mh_weapon_dao")
p.lathe(BRONZE, 0.0, 0.0, [(0.0, 0.026), (0.036, 0.032), (0.050, 0.022)], 10)
p.lathe(HEMP_DARK, 0.0, 0.0, [(0.050, 0.022), (0.30, 0.024)], 10)
for z in (0.10, 0.15, 0.20, 0.25):
    p.lathe(WOOD, 0.0, 0.0, [(z - 0.009, 0.027), (z + 0.009, 0.027)], 10)
p.box(BRONZE, 0.0, 0.0, 0.315, 0.115, 0.065, 0.028, 0.007)
blade_rings = [
    [(0.036, -0.010, 0.325), (0.036, 0.010, 0.325), (-0.038, 0.003, 0.325), (-0.038, -0.003, 0.325)],
    [(0.034, -0.009, 1.040), (0.034, 0.009, 1.040), (-0.036, 0.003, 1.040), (-0.036, -0.003, 1.040)],
    [(0.030, -0.005, 1.260), (0.030, 0.005, 1.260), (0.018, 0.001, 1.260), (0.018, -0.001, 1.260)],
]
p.loft(STEEL, blade_rings)
# 刀背深暗玄铁脊线
p.box(IRON, 0.032, 0.0, 0.72, 0.014, 0.022, 0.76, 0.003)
meshes[p.name] = p.finish()

# 4c. 独立兵器 2：古风长剑（竖置，原点在剑首底 z=0，长 1.22 m）
p = Part("mh_weapon_jian")
p.lathe(BRONZE, 0.0, 0.0, [(0.0, 0.026), (0.036, 0.032), (0.050, 0.019)], 10)
p.lathe(WOOD, 0.0, 0.0, [(0.050, 0.019), (0.255, 0.021)], 10)
p.box(BRONZE, 0.0, 0.0, 0.272, 0.160, 0.046, 0.038, 0.008)
p.box(BRASS, 0.0, 0.0, 0.272, 0.068, 0.052, 0.048, 0.008)
jian_rings = [
    [(0.030, 0.0, 0.290), (0.0, 0.011, 0.290), (-0.030, 0.0, 0.290), (0.0, -0.011, 0.290)],
    [(0.022, 0.0, 1.070), (0.0, 0.008, 1.070), (-0.022, 0.0, 1.070), (0.0, -0.008, 1.070)],
    [(0.002, 0.0, 1.220), (0.0, 0.002, 1.220), (-0.002, 0.0, 1.220), (0.0, -0.002, 1.220)],
]
p.loft(STEEL, jian_rings)
p.rot_box(CRIMSON, (0.034, -0.016, -0.070), (0.028, 0.028, 0.145), (0.08, -0.18, 0.0), 0.007)
meshes[p.name] = p.finish()

# 4d. 独立兵器 3：红缨长枪（竖置，原点在枪鐏底 z=0，长 2.34 m）
p = Part("mh_weapon_spear")
p.lathe(IRON, 0.0, 0.0, [(0.0, 0.012), (0.09, 0.027), (0.13, 0.025)], 10)
p.lathe(WAXWOOD, 0.0, 0.0, [(0.13, 0.025), (1.84, 0.022)], 10)
p.lathe(IRON, 0.0, 0.0, [(1.82, 0.027), (1.92, 0.028)], 10)
p.lathe(CRIMSON, 0.0, 0.0, [(1.62, 0.082), (1.74, 0.068), (1.84, 0.050), (1.89, 0.028)], 12)
p.lathe(CRIMSON, 0.0, 0.0, [(1.68, 0.064), (1.79, 0.056), (1.88, 0.032)], 10)
spear_rings = [
    [(0.024, 0.0, 1.92), (0.0, 0.014, 1.92), (-0.024, 0.0, 1.92), (0.0, -0.014, 1.92)],
    [(0.052, 0.0, 2.04), (0.0, 0.016, 2.04), (-0.052, 0.0, 2.04), (0.0, -0.016, 2.04)],
    [(0.028, 0.0, 2.20), (0.0, 0.010, 2.20), (-0.028, 0.0, 2.20), (0.0, -0.010, 2.20)],
    [(0.002, 0.0, 2.34), (0.0, 0.002, 2.34), (-0.002, 0.0, 2.34), (0.0, -0.002, 2.34)],
]
p.loft(STEEL, spear_rings)
meshes[p.name] = p.finish()

# 4e. 独立兵器 4：齐眉白蜡长棍（竖置，长 2.00 m）
p = Part("mh_weapon_staff")
p.lathe(IRON, 0.0, 0.0, [(0.0, 0.026), (0.065, 0.029)], 10)
p.lathe(WAXWOOD, 0.0, 0.0, [(0.065, 0.029), (1.935, 0.025)], 10)
p.lathe(IRON, 0.0, 0.0, [(1.935, 0.026), (2.00, 0.023)], 10)
for gz in (0.58, 0.99, 1.40):
    p.lathe(HEMP_DARK, 0.0, 0.0, [(gz - 0.052, 0.031), (gz + 0.052, 0.031)], 10)
meshes[p.name] = p.finish()

# 4f. 练功石锁（厚重凿石练功道具，放在东北角外围）
p = Part("mh_stone_lock")
# 下半块厚重梯形石体
p.brick(0.0, 0.0, 0.0, 0.56, 0.30, 0.24, STONE[1], chip=0.032)
# 左右石肩 + 顶部横梁（留出真实掏空抓手窗！）
p.brick(-0.20, 0.0, 0.22, 0.14, 0.26, 0.20, STONE[0], chip=0.022)
p.brick(0.20, 0.0, 0.22, 0.14, 0.26, 0.20, STONE[0], chip=0.022)
p.box(STONE[2], 0.0, 0.0, 0.39, 0.52, 0.16, 0.085, 0.022)
meshes[p.name] = p.finish()

# 4g. 演武立鼓（朱漆桶身 + 铜钉 + 绷紧古牛皮鼓面 + 交叉硬木鼓架 + 鼓槌）
p = Part("mh_war_drum")
# 交叉老木鼓架
for sx in (-0.36, 0.36):
    p.rot_box(WALNUT, (sx, 0.0, 0.36), (0.09, 0.10, 0.86), (radians(34.0), 0.0, 0.0), 0.010)
    p.rot_box(WALNUT, (sx, 0.0, 0.36), (0.09, 0.10, 0.86), (radians(-34.0), 0.0, 0.0), 0.010)
    p.box(WOOD, sx, 0.0, 0.05, 0.12, 0.72, 0.10, 0.012)
p.box(JOINERY, 0.0, 0.0, 0.30, 0.86, 0.09, 0.09, 0.010)
# 倾斜朱漆鼓腔（面向西南/南侧）
drum_rot = (radians(76.0), 0.0, 0.0)
drum_c = (0.0, 0.0, 0.90)
p.lathe(VERMILION, drum_c[0], drum_c[1], [
    (-0.28, 0.38), (-0.18, 0.45), (0.0, 0.48), (0.18, 0.45), (0.28, 0.38),
], 16, z_off=drum_c[2], rot_euler=drum_rot)
# 前后绷紧鼓皮 + 鼓心磨损暗圈
for side in (-1, 1):
    p.lathe(HEMP, drum_c[0], drum_c[1], [(side * 0.275, 0.395), (side * 0.295, 0.378)], 16, z_off=drum_c[2], rot_euler=drum_rot)
    p.lathe(HEMP_DARK, drum_c[0], drum_c[1], [(side * 0.294, 0.21), (side * 0.300, 0.19)], 14, z_off=drum_c[2], rot_euler=drum_rot)
    # 铜鼓钉一圈
    rot_m = Matrix.Rotation(drum_rot[0], 3, 'X')
    for k in range(12):
        a = tau * k / 12.0
        pt = rot_m @ Vector((0.405 * cos(a), 0.405 * sin(a), side * 0.245)) + Vector(drum_c)
        p.box(BRASS, pt.x, pt.y, pt.z, 0.026, 0.026, 0.026, 0.005)
# 鼓槌斜靠在架侧
p.lathe(WAXWOOD, 0.44, -0.10, [(0.0, 0.016), (0.44, 0.018), (0.49, 0.032), (0.52, 0.022)], 8, z_off=0.22, rot_euler=(radians(24.0), radians(-14.0), 0.0))
meshes[p.name] = p.finish()


# ==============================================================================
# 5. 青岚风粉墙黛瓦漏窗院墙、瓦檐木灯柱、南返程门、墙外山石
# ==============================================================================
def build_wall_segment(name: str, length: float = 3.20, with_window: bool = False):
    """墙段按《模块化资产规范》原点在正视图左端底部，沿 +X 延伸。"""
    p = Part(name)
    # 底层两皮厚实青石砌基（h = 0.52 m）
    p.box(MORTAR, length * 0.5, 0.0, 0.24, length - 0.02, 0.38, 0.50)
    for row in range(2):
        cnt = 5 + row
        step = length / cnt
        for i in range(cnt):
            bx = (i + 0.5) * step
            for sy in (-0.19, 0.19):
                p.brick(bx, sy, row * 0.255, step - 0.012, 0.15, 0.255, STONE[(i + row) % 4], chip=0.020)
    # 暖灰白粉墙主体（h = 0.50 .. 1.94 m）
    if not with_window:
        p.box(LIME, length * 0.5, 0.0, 1.22, length, 0.30, 1.44)
    else:
        # 居中留出 0.90 × 0.64 m 镂空石雕花窗洞口
        wl = (length - 0.90) * 0.5
        p.box(LIME, wl * 0.5, 0.0, 1.22, wl, 0.30, 1.44)
        p.box(LIME, length - wl * 0.5, 0.0, 1.22, wl, 0.30, 1.44)
        p.box(LIME, length * 0.5, 0.0, 0.72, 0.90, 0.30, 0.44)
        p.box(LIME, length * 0.5, 0.0, 1.76, 0.90, 0.30, 0.36)
        # 青石雕花窗框 + 菱格镂空窗棂
        cx, cz = length * 0.5, 1.26
        for dx in (-0.45, 0.45):
            p.box(STONE[1], cx + dx, 0.0, cz, 0.09, 0.35, 0.70, 0.010)
        for dz in (-0.32, 0.32):
            p.box(STONE[0], cx, 0.0, cz + dz, 0.98, 0.36, 0.09, 0.010)
        # 窗内精细暗石/老木菱格花窗
        for ox in (-0.24, 0.0, 0.24):
            p.rot_box(RIDGE, (cx + ox, 0.0, cz), (0.042, 0.14, 0.60), (0.0, radians(45.0), 0.0), 0.005)
            p.rot_box(RIDGE, (cx + ox, 0.0, cz), (0.042, 0.14, 0.60), (0.0, radians(-45.0), 0.0), 0.005)
        p.box(RIDGE, cx, 0.0, cz, 0.84, 0.15, 0.042, 0.005)

    # 墙顶老木垫梁
    p.box(WOOD, length * 0.5, 0.0, 1.94, length + 0.02, 0.36, 0.12, 0.010)
    # 院墙双坡青灰筒瓦帽（与青岚民居瓦距统一）
    # 局部移至 x = length/2 构建屋顶
    roof_part = Part(name + "_tmp")
    add_curved_tile_roof(roof_part, width=length + 0.04, half_depth=0.46, ridge_z=2.24, drop_z=0.30,
                         cols=12, rows=4, flare_z=0.0, y_center=0.0, add_lichen=True, add_ends=True, add_ridge=True)
    # 合并进 p（沿 +X 平移 length/2）
    v_off = len(p.v)
    for vx, vy, vz in roof_part.v:
        p.v.append((vx + length * 0.5, vy, vz))
    for fk, fids in zip(roof_part.keys, roof_part.f):
        p.keys.append(fk)
        p.f.append([j + v_off for j in fids])
    p.uv.extend(roof_part.uv)
    return p.finish()


meshes["mh_wall_straight"] = build_wall_segment("mh_wall_straight", 3.20, False)
meshes["mh_wall_window"] = build_wall_segment("mh_wall_window", 3.20, True)

# 5c. 院墙转角/端头瓦顶望柱（0.62 × 0.62 × 2.52 m）
p = Part("mh_wall_pier")
p.brick(0.0, 0.0, 0.0, 0.64, 0.64, 0.30, STONE[0], 0.026)
p.brick(0.0, 0.0, 0.28, 0.58, 0.58, 0.28, STONE[1], 0.024)
p.box(LIME, 0.0, 0.0, 1.24, 0.50, 0.50, 1.42, 0.012)
p.box(WOOD, 0.0, 0.0, 1.98, 0.58, 0.58, 0.12, 0.012)
# 四坡攒尖小瓦帽 + 石宝顶
p.loft(ROOF, [
    [(-0.46, -0.46, 2.02), (0.46, -0.46, 2.02), (0.46, 0.46, 2.02), (-0.46, 0.46, 2.02)],
    [(-0.24, -0.24, 2.24), (0.24, -0.24, 2.24), (0.24, 0.24, 2.24), (-0.24, 0.24, 2.24)],
    [(-0.08, -0.08, 2.38), (0.08, -0.08, 2.38), (0.08, 0.08, 2.38), (-0.08, 0.08, 2.38)],
])
p.brick(0.0, 0.0, 2.36, 0.20, 0.20, 0.14, RIDGE, 0.022)
meshes[p.name] = p.finish()

# 5d. 青石础小瓦檐挑梁木灯柱（高 2.95 m，悬青岚同款竹骨暖灯）
p = Part("mh_lantern_post")
# 阶梯青石柱础
p.brick(0.0, 0.0, 0.0, 0.48, 0.48, 0.18, STONE[1], 0.032)
p.brick(0.0, 0.0, 0.16, 0.34, 0.34, 0.16, STONE[0], 0.024)
# 老杉木灯柱 + 铁包脚
p.box(IRON, 0.0, 0.0, 0.34, 0.18, 0.18, 0.08, 0.008)
p.box(WALNUT, 0.0, 0.0, 1.54, 0.145, 0.145, 2.46, 0.014)
# 顶横挑梁 + 斜撑雀替（灯悬在 +X 侧 0.48 m）
p.box(JOINERY, 0.22, 0.0, 2.66, 0.78, 0.11, 0.11, 0.010)
p.rot_box(JOINERY, (0.22, 0.0, 2.42), (0.44, 0.085, 0.085), (0.0, radians(-42.0), 0.0), 0.008)
# 小瓦檐遮雨顶（精巧低矮脊饰，避免灯顶头重脚轻）
roof_l = Part("tmp_lamp_roof")
add_curved_tile_roof(roof_l, width=1.08, half_depth=0.40, ridge_z=2.92, drop_z=0.20,
                     cols=6, rows=3, flare_z=0.05, y_center=0.0, add_lichen=False, add_ends=True, add_ridge=False)
roof_l.box(CLAY_CAP, 0.0, 0.0, 2.95, 1.04, 0.14, 0.08, 0.01)
roof_l.brick(0.0, 0.0, 2.97, 0.98, 0.16, 0.075, RIDGE, 0.016)
v_off = len(p.v)
for vx, vy, vz in roof_l.v:
    p.v.append((vx + 0.16, vy, vz))
for fk, fids in zip(roof_l.keys, roof_l.f):
    p.keys.append(fk)
    p.f.append([j + v_off for j in fids])
p.uv.extend(roof_l.uv)
add_lantern(p, 0.46, 0.0, 2.60, scale=0.92)
meshes[p.name] = p.finish()

# 5e. 演武堂南返程山门（总宽 6.40 m 精准咬合 x=±3.20 院墙，净门洞 3.40 m）
p = Part("mh_south_gate")
for sx in (-1.82, 1.82):
    # 抱鼓青石柱础 + 双柱
    p.brick(sx, 0.0, 0.0, 0.66, 0.74, 0.34, STONE[1], 0.032)
    p.box(WALNUT, sx, 0.0, 1.72, 0.26, 0.26, 2.86, 0.018)
    # 左右对接短翼墙（精确延伸至 ±3.22 m 与南侧院墙严丝合缝咬合）
    wing_cx = sx + (0.68 if sx > 0 else -0.68)
    p.brick(wing_cx, 0.0, 0.0, 1.44, 0.44, 0.50, STONE[0], 0.024)
    p.box(LIME, wing_cx, 0.0, 1.22, 1.42, 0.30, 1.44)
    p.box(WOOD, wing_cx, 0.0, 1.94, 1.46, 0.36, 0.12, 0.010)
    # 左右外侧小瓦脊封边
    p.brick(sx + (1.36 if sx > 0 else -1.36), 0.0, 0.0, 0.52, 0.52, 0.52, STONE[1], 0.022)
# 门楣大梁 + 雀替斗拱
p.box(JOINERY, 0.0, 0.0, 2.84, 4.46, 0.30, 0.22, 0.016)
p.box(WALNUT, 0.0, 0.0, 3.12, 4.96, 0.34, 0.24, 0.018)
for sx in (-1.40, 1.40):
    p.rot_box(JOINERY, (sx, 0.0, 2.62), (0.58, 0.16, 0.16), (0.0, radians(-28.0 if sx < 0 else 28.0), 0.0), 0.012)
# 门楼曲檐青灰筒瓦大屋顶（覆盖至 ±3.28 m 压住翼墙接缝）
add_curved_tile_roof(p, width=6.60, half_depth=1.42, ridge_z=4.22, drop_z=1.08,
                     cols=24, rows=8, flare_z=0.28, y_center=0.0, add_lichen=True, add_ends=True, add_ridge=True)
# 门廊双挂暖灯（面向演武堂内侧 +Y 及外侧 -Y）
for sx in (-1.38, 1.38):
    add_lantern(p, sx, 0.62, 2.94, scale=1.02)
    add_lantern(p, sx, -0.62, 2.94, scale=1.02)
meshes[p.name] = p.finish()

# 5f. 墙外层叠花岗山石（2 款，打破绿草坪边缘）
for tag, seed_v, sx_s, sy_s, sz_s in (("a", 901, 2.6, 2.1, 2.3), ("b", 902, 3.2, 2.4, 1.75)):
    p = Part(f"mh_outer_rock_{tag}")
    rr = Random(seed_v)
    # 主山石堆叠 4 块错落斜切花岗岩块
    specs = [
        (0.0, 0.0, 0.0, sx_s * 0.62, sy_s * 0.62, sz_s * 0.95),
        (-sx_s * 0.34, -sy_s * 0.12, 0.0, sx_s * 0.48, sy_s * 0.46, sz_s * 0.62),
        (sx_s * 0.36, sy_s * 0.14, 0.0, sx_s * 0.44, sy_s * 0.42, sz_s * 0.54),
        (0.08, -sy_s * 0.34, 0.0, sx_s * 0.38, sy_s * 0.34, sz_s * 0.38),
    ]
    for ox, oy, oz, w, d, h in specs:
        pts_base = []
        n_s = 7
        for k in range(n_s):
            a = tau * k / n_s + rr.uniform(-0.18, 0.18)
            rad_x = w * rr.uniform(0.45, 0.62)
            rad_y = d * rr.uniform(0.45, 0.62)
            pts_base.append((ox + cos(a) * rad_x, oy + sin(a) * rad_y))
        def r_ring(sc, z, shift_x=0.0, shift_y=0.0):
            return [(ox + (px - ox) * sc + shift_x, oy + (py - oy) * sc + shift_y, z + rr.uniform(-0.06, 0.06)) for px, py in pts_base]
        p.loft(ROCK, [
            r_ring(1.06, oz - 0.15),
            r_ring(1.00, oz + h * 0.35, rr.uniform(-0.08, 0.08), rr.uniform(-0.08, 0.08)),
            r_ring(0.76, oz + h * 0.78, rr.uniform(-0.12, 0.12), rr.uniform(-0.12, 0.12)),
            r_ring(0.42, oz + h),
        ])
        # 岩顶苔藓块
        p.brick(ox, oy, oz + h - 0.05, w * 0.42, d * 0.38, 0.08, MOSS, chip=0.05)
    meshes[p.name] = p.finish()


# ==============================================================================
# 6. 北侧演武高台、三开间曲檐「演武堂」碑亭、青铜香炉与武馆挂幡
# ==============================================================================
# 6a. 北侧两级青石须弥台基（11.6 × 4.0 × 0.66 m，含中轴三步石阶与垂带踏跺）
p = Part("mh_north_dais")
DW, DD, DH = 11.6, 4.0, 0.66
p.box(MORTAR, 0.0, 0.0, DH * 0.5 - 0.02, DW - 0.16, DD - 0.16, DH - 0.04)
# 四周两皮厚实青石护壁（正面 -Y 中央留出 3.0 m 阶梯口）
for row in range(2):
    z0 = row * 0.32
    # 正面 -Y 左右两段
    for side in (-1, 1):
        seg_w = (DW - 3.0) * 0.5
        cnt = 6
        bw = seg_w / cnt
        for i in range(cnt):
            bx = side * (1.50 + (i + 0.5) * bw)
            p.brick(bx, -DD * 0.5 + 0.12, z0, bw - 0.015, 0.30, 0.33, STONE[(i + row) % 4], 0.024)
    # 背面 +Y 整段
    cnt_b = 14
    bw_b = DW / cnt_b
    for i in range(cnt_b):
        bx = (i + 0.5) * bw_b - DW * 0.5
        p.brick(bx, DD * 0.5 - 0.12, z0, bw_b - 0.015, 0.30, 0.33, STONE[(i + row + 1) % 4], 0.024)
    # 东西两侧
    cnt_s = 5
    bd_s = (DD - 0.50) / cnt_s
    for sx in (-1, 1):
        for i in range(cnt_s):
            by = (i + 0.5) * bd_s - (DD - 0.50) * 0.5
            p.brick(sx * (DW * 0.5 - 0.12), by, z0, 0.30, bd_s - 0.015, 0.33, STONE[(i + row + 2) % 4], 0.024)

# 台面压顶实心石砖（6 × 14 块，顶面高 z = 0.66 m）
nx, ny = 14, 5
tw, td = DW / nx, DD / ny
for iy in range(ny):
    for ix in range(nx):
        tx = (ix + 0.5) * tw - DW * 0.5
        ty = (iy + 0.5) * td - DD * 0.5
        p.brick(tx, ty, DH - 0.085, tw - 0.018, td - 0.018, 0.090, STONE[(ix + iy * 2) % 4], 0.022, jitter=0.002)

# 中轴三步宽石阶（向南 -Y 伸出至 y = -2.0 - 1.12 = -3.12 m）
for st in range(3):
    sh = DH * (3 - st) / 3.0
    sy = -DD * 0.5 - 0.18 - st * 0.38
    for j in range(3):
        sx = (j - 1) * 0.94
        p.brick(sx, sy, 0.0, 0.92, 0.42, sh, STONE[(st + j) % 3], 0.024)
# 左右阶梯垂带护石（踏跺）
for sx in (-1.58, 1.58):
    p.loft(STONE[1], [
        [(sx - 0.16, -DD * 0.5 + 0.05, 0.0), (sx + 0.16, -DD * 0.5 + 0.05, 0.0),
         (sx + 0.16, -DD * 0.5 - 1.24, 0.0), (sx - 0.16, -DD * 0.5 - 1.24, 0.0)],
        [(sx - 0.14, -DD * 0.5 + 0.05, DH + 0.14), (sx + 0.14, -DD * 0.5 + 0.05, DH + 0.14),
         (sx + 0.14, -DD * 0.5 - 1.24, 0.24), (sx - 0.14, -DD * 0.5 - 1.24, 0.24)],
    ])
    p.brick(sx, -DD * 0.5 - 1.22, 0.22, 0.34, 0.28, 0.14, STONE[0], 0.022)
meshes[p.name] = p.finish()

# 6b. 北侧三开间曲檐木构「演武堂」碑亭（原点在台基顶面 z=0，中开间净宽 3.40 m 完整托起龙碑）
p = Part("mh_north_pavilion")
col_xs = (-4.50, -1.75, 1.75, 4.50)
col_ys = (-1.30, 1.30)
EAVE_Z = 3.36

for cx in col_xs:
    for cy in col_ys:
        p.lathe(STONE[0], cx, cy, [(0.0, 0.34), (0.10, 0.33), (0.20, 0.27), (0.26, 0.24)], 8)
        p.lathe(VERMILION, cx, cy, [(0.24, 0.175), (EAVE_Z - 0.05, 0.158)], 12)
        p.box(JOINERY, cx, cy, EAVE_Z - 0.14, 0.42, 0.46, 0.14, 0.014)
        p.box(WOOD, cx, cy, EAVE_Z, 0.50, 0.56, 0.14, 0.014)

for cy in col_ys:
    p.box(WALNUT, 0.0, cy, EAVE_Z - 0.24, 9.65, 0.26, 0.24, 0.016)
    p.box(JOINERY, 0.0, cy, EAVE_Z + 0.02, 9.90, 0.30, 0.20, 0.016)
for cx in col_xs:
    p.box(WALNUT, cx, 0.0, EAVE_Z - 0.20, 0.26, 3.30, 0.24, 0.016)
for x0, x1 in ((-4.50, -1.75), (-1.75, 1.75), (1.75, 4.50)):
    for cx, sgn in ((x0 + 0.38, 1.0), (x1 - 0.38, -1.0)):
        p.rot_box(JOINERY, (cx, -1.30, EAVE_Z - 0.46), (0.52, 0.12, 0.15), (0.0, radians(sgn * 22.0), 0.0), 0.012)

for x0, x1 in ((-4.50, -1.75), (1.75, 4.50)):
    mx = (x0 + x1) * 0.5
    mw = (x1 - x0) - 0.36
    p.box(WOOD, mx, -1.30, 0.18, mw, 0.12, 0.12, 0.010)
    p.box(JOINERY, mx, -1.30, 0.78, mw, 0.13, 0.09, 0.010)
    p.box(WALNUT, mx, -1.30, 0.52, mw, 0.07, 0.07, 0.008)
    for k in range(5):
        bx = x0 + 0.38 + k * (mw - 0.36) / 4.0
        p.box(WALNUT, bx, -1.30, 0.48, 0.065, 0.065, 0.54, 0.006)
    side_x = x0 if x0 < 0 else x1
    p.box(WOOD, side_x, 0.0, 0.18, 0.12, 2.24, 0.12, 0.010)
    p.box(JOINERY, side_x, 0.0, 0.78, 0.13, 2.24, 0.09, 0.010)
    for k in range(4):
        by = -0.82 + k * 0.55
        p.box(WALNUT, side_x, by, 0.48, 0.065, 0.065, 0.54, 0.006)

# 碑亭青岚同风格曲檐青灰筒瓦大屋顶（檐口微收至 2.10 m，确保前檐匾额三字在 23.5°~35° 俯角下 100% 无遮挡！）
add_curved_tile_roof(p, width=10.80, half_depth=2.10, ridge_z=4.74, drop_z=1.34,
                     cols=36, rows=10, flare_z=0.34, y_center=0.0, add_lichen=True, add_ends=True, add_ridge=True)

# 实体黑木金字「演武堂」大匾额（前移至檐口正下方 y=-2.04，带 12° 微俯角与金属吊钩，任何游玩机位三字都完整醒目！）
pw, ph, pd = 2.34, 0.74, 0.12
pz, py = EAVE_Z - 0.36, -2.04
tilt = radians(-12.0)  # 上端略前倾，牌面微朝下仰望相机（在 Blender -Y 正视下绕 X 轴负转使面微向上？注意：俯视相机在上方 -Y/+Z，面朝 (-Y, +Z) 才迎着俯视镜头！所以绕 X 轴正转 +16°！）
tilt = radians(16.0)
p.rot_box(WOOD, (0.0, py + 0.03, pz), (pw + 0.18, pd, ph + 0.16), (tilt, 0.0, 0.0), 0.018)
p.rot_box(BRONZE, (0.0, py - 0.01, pz), (pw + 0.08, pd * 0.55, ph + 0.06), (tilt, 0.0, 0.0), 0.010)
# 顶部两根挂匾玄铁吊耳衔接入前檐椽
for sx in (-0.82, 0.82):
    p.box(IRON, sx, py + 0.10, pz + 0.44, 0.045, 0.14, 0.24, 0.006)
rot_p = Matrix.Rotation(tilt, 3, 'X')
pc = Vector((0.0, py, pz))
v_idx = len(p.v)
for lx, lz in ((-pw * 0.5, -ph * 0.5), (pw * 0.5, -ph * 0.5), (pw * 0.5, ph * 0.5), (-pw * 0.5, ph * 0.5)):
    wp = rot_p @ Vector((lx, -pd * 0.54, lz)) + pc
    p.v.append((wp.x, wp.y, wp.z))
p.face(PLAQUE_FACE, [v_idx, v_idx + 1, v_idx + 2, v_idx + 3], [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)])

# 两侧前檐暖光宫灯
for lx in (-4.42, 4.42):
    add_lantern(p, lx, -1.78, EAVE_Z - 0.10, scale=1.18)
meshes[p.name] = p.finish(recalc_normals=False)

# 6c. 三足青铜香炉（沉稳古铜 + 深灰香灰丘 + 三支细香与极微星火，去掉刺眼亮橙大饼）
p = Part("mh_incense_brazier")
p.lathe(STONE[0], 0.0, 0.0, [(0.0, 0.42), (0.14, 0.39)], 8)
for k in range(3):
    a = tau * k / 3.0 + pi / 6.0
    p.rot_box(BRONZE, (0.24 * cos(a), 0.24 * sin(a), 0.30), (0.09, 0.09, 0.36), (0.0, 0.0, a), 0.014)
p.lathe(BRONZE, 0.0, 0.0, [
    (0.38, 0.22), (0.48, 0.36), (0.64, 0.38), (0.76, 0.30),
    (0.84, 0.34), (0.90, 0.34), (0.90, 0.26), (0.80, 0.25),
], 14)
p.lathe(IRON, 0.0, 0.0, [(0.54, 0.39), (0.60, 0.39)], 14)
# 深灰香灰丘 + 三支祭香与极微红点
p.lathe(STONE[3], 0.0, 0.0, [(0.78, 0.25), (0.86, 0.16), (0.88, 0.04)], 12)
for sx, sy in ((-0.045, 0.01), (0.0, -0.02), (0.045, 0.015)):
    p.lathe(WALNUT, sx, sy, [(0.84, 0.008), (1.06, 0.007)], 6)
    p.lathe(EMBER, sx, sy, [(1.06, 0.009), (1.09, 0.004)], 6)
for sx in (-0.36, 0.36):
    p.box(BRONZE, sx, 0.0, 0.90, 0.08, 0.06, 0.26, 0.014)
    p.box(BRONZE, sx * 0.88, 0.0, 1.02, 0.14, 0.06, 0.07, 0.012)
meshes[p.name] = p.finish()

# 6d. 武馆垂挂布幡（挂于碑亭次间后额枋下）
p = Part("mh_martial_banner")
p.box(WALNUT, 0.0, 0.0, 0.0, 0.86, 0.06, 0.06, 0.010)
p.box(BRONZE, -0.45, 0.0, 0.0, 0.06, 0.07, 0.07, 0.010)
p.box(BRONZE, 0.45, 0.0, 0.0, 0.06, 0.07, 0.07, 0.010)
# 幡面（微厚实体防背面剔除）+ 朱褐边饰 + 中央武道圆徽
p.box(BANNER_CLOTH, 0.0, 0.0, -0.78, 0.74, 0.022, 1.50, 0.004)
for sx in (-0.34, 0.34):
    p.box(CRIMSON, sx, 0.0, -0.78, 0.065, 0.028, 1.50, 0.003)
p.box(CRIMSON, 0.0, 0.0, -1.48, 0.74, 0.028, 0.09, 0.003)
p.lathe(BRONZE, 0.0, 0.0, [(-0.018, 0.20), (0.018, 0.20)], 12, z_off=-0.62, rot_euler=(radians(90.0), 0.0, 0.0))
p.lathe(BANNER_CLOTH, 0.0, 0.0, [(-0.020, 0.14), (0.020, 0.14)], 12, z_off=-0.62, rot_euler=(radians(90.0), 0.0, 0.0))
p.box(WALNUT, 0.0, 0.0, -1.55, 0.82, 0.055, 0.055, 0.009)
meshes[p.name] = p.finish()


# ==============================================================================
# 导出所有独立模块化 GLB（每个母版位于自身原点，零内嵌纹理）
# ==============================================================================
def export_glb(path: Path, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        use_selection=True,
        export_image_format="NONE",
        export_extras=True,
        export_cameras=False,
        export_texcoords=True,
    )


def spawn(col, name, loc=(0, 0, 0), rot_z=0.0, scale=(1, 1, 1)):
    ob = bpy.data.objects.new(name, meshes[name])
    col.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (0.0, 0.0, rot_z)
    ob.scale = scale
    return ob


for mname, mesh in meshes.items():
    proto = bpy.data.objects.new(mname, mesh)
    col_proto.objects.link(proto)
    export_glb(GLB_DIR / f"{mname}.glb", [proto])
    proto.hide_viewport = True
    proto.hide_render = True

# 同步生成 scripts/martial_hall_colors.gd（与 west_cottage.gdshader 1:1 对应，避免手抄色值漂移）
color_rows = [
    "# 由 blender_assets/martial_hall/build_martial_hall_assets.py 自动生成，请勿手改。",
    "extends RefCounted",
    "",
    "const FINISHES := {",
]
for mname in sorted(mat_meta.keys()):
    info = mat_meta[mname]
    if "direct" in info:
        color_rows.append(f'\t"{mname}": ["DIRECT:{info["direct"]}", {info["glow"]:.3f}, []],')
    else:
        t_str = ", ".join("Vector4(%.6f, %.6f, %.6f, %.4f)" % (*c, lv) for c, lv in info["stops"])
        color_rows.append(f'\t"{mname}": ["{info["tex"]}", {info["glow"]:.3f}, [{t_str}]],')
color_rows.append("}")
(PROJECT / "scripts" / "martial_hall_colors.gd").write_text("\n".join(color_rows) + "\n", encoding="utf-8")


# ==============================================================================
# 在 01_MartialHall_Assembly 中按 Godot 实机坐标装配完整演武堂（Godot (x,y,z) -> Blender (x,-z,y)）
# ==============================================================================
def g2b(gx, gy, gz):
    return (gx, -gz, gy)


# 基底暗泥面 + 外围草地仅作棚拍预览（不导出）
bpy.ops.mesh.primitive_plane_add(size=32.0, location=(0.0, 0.0, 0.0))
yard_bed = bpy.context.object
yard_bed.name = "Preview_YardBed"
yard_bed.scale = (1.0, 28.0 / 32.0, 1.0)
yard_bed.data.materials.append(mats[MORTAR])

# 1. 中央八角擂台（Godot (0,0,-1) -> Blender (0, 1.0, 0)）
ring_c = g2b(0.0, 0.0, -1.0)
spawn(col_scene, "mh_ring_medallion", ring_c)
for k in range(8):
    ang = k * pi / 4.0
    spawn(col_scene, "mh_ring_wedge", ring_c, ang)
    spawn(col_scene, "mh_ring_curb_seg", ring_c, ang)
    spawn(col_scene, "mh_ring_corner_bronze", ring_c, ang + pi / 8.0)

# 2. 院内实体石砖（边缘砖自然插至八角锁边石底下，杜绝任何黑缝缺口！）
prng = Random(303)
paver_names = ["mh_paver_a", "mh_paver_b", "mh_paver_c", "mh_paver_d"]
for iy in range(-23, 24):
    by = iy * 0.56
    for ix in range(-19, 20):
        bx = ix * 0.84 + (0.42 if iy % 2 else 0.0)
        if abs(bx) > 15.85 or abs(by) > 12.65:
            continue
        dx, dy = abs(bx - ring_c[0]), abs(by - ring_c[1])
        oct_d = max(dx, dy, (dx + dy) * 0.7071)
        # 仅跳过八角擂台内部（保留紧贴外沿的砖块并略压低，完全压在锁边条石底下零黑缝！）
        if oct_d < RING_APOTHEM - 0.12:
            continue
        if abs(bx) < 5.70 and by > 9.35:
            continue
        near_wall = abs(bx) > 14.0 or abs(by) > 11.0
        choice = paver_names[3] if (near_wall and prng.random() < 0.45) else prng.choice(paver_names[:3])
        z_tile = prng.uniform(-0.074, -0.064)
        if oct_d < RING_APOTHEM + 0.52:
            z_tile -= 0.012  # 紧贴锁边石外沿微压 1.2cm 防穿面
        ob = spawn(col_scene, choice, (bx, by, z_tile), prng.choice([0.0, pi]) + prng.uniform(-0.016, 0.016))
        ob.rotation_euler.x = prng.uniform(-0.010, 0.010)
        ob.rotation_euler.y = prng.uniform(-0.010, 0.010)

# 西侧练功区条石边框
for k in range(7):
    spawn(col_scene, "mh_curb_edge", (-10.2, -3.5 + k * 1.20, -0.06), pi * 0.5)
for k in range(3):
    spawn(col_scene, "mh_curb_edge", (-9.4 + k * 1.15, -4.1, -0.06), 0.0)
    spawn(col_scene, "mh_curb_edge", (-9.4 + k * 1.15, 4.3, -0.06), 0.0)

# 3. 两座训练木人桩（Godot (-7.6, 0, 1.2) 与 (-7.6, 0, -3.0)）
for gx, gz, gyaw in ((-7.6, 1.2, radians(68.0)), (-7.6, -3.0, radians(106.0))):
    spawn(col_scene, "mh_dummy_base", g2b(gx, 0.0, gz), gyaw)
    spawn(col_scene, "mh_dummy_body", g2b(gx, 0.22, gz), gyaw)

# 4. 东侧兵器架 + 4 件独立兵器 + 石锁 + 演武立鼓（Godot (9.4, 0, -5.2)）
rack_loc = g2b(9.4, 0.0, -5.2)
rack_yaw = radians(-24.0)
spawn(col_scene, "mh_weapon_rack", rack_loc, rack_yaw)
rmat = Matrix.Rotation(rack_yaw, 3, 'Z')
for wname, lx, lean in (
    ("mh_weapon_dao", -0.60, 0.06),
    ("mh_weapon_jian", -0.20, 0.05),
    ("mh_weapon_spear", 0.20, 0.04),
    ("mh_weapon_staff", 0.60, 0.05),
):
    off = rmat @ Vector((lx, 0.02, 0.20))
    ob = spawn(col_scene, wname, Vector(rack_loc) + off, rack_yaw)
    ob.rotation_euler.x = lean
spawn(col_scene, "mh_stone_lock", g2b(7.4, 0.0, -8.8), radians(16.0))
spawn(col_scene, "mh_stone_lock", g2b(8.4, 0.0, -8.6), radians(-12.0))
spawn(col_scene, "mh_war_drum", g2b(12.2, 0.0, -8.2), radians(-34.0))

# 5. 四周粉墙黛瓦漏窗院墙（精确 3.20m 整数倍闭环：X=±16.00 共10段，Y=±12.80 共8段，零缺口！）
# 北墙（y = +12.80）：中段 4 段碑亭背后用实墙作照壁，两侧用漏花窗墙！
for i in range(10):
    wx = -16.0 + i * 3.20
    wtype = "mh_wall_straight" if i in (3, 4, 5, 6) else ("mh_wall_window" if i in (0, 2, 7, 9) else "mh_wall_straight")
    spawn(col_scene, wtype, (wx, 12.80, 0.0), 0.0)
# 南墙（y = -12.80）：西4段 + 中央 6.40m 山门 + 东4段
for i in (0, 1, 2, 3, 6, 7, 8, 9):
    wx = -16.0 + i * 3.20
    wtype = "mh_wall_window" if i in (1, 8) else "mh_wall_straight"
    spawn(col_scene, wtype, (wx, -12.80, 0.0), 0.0)
# 西墙（x = -16.00）与东墙（x = +16.00）：各精确 8 段
for j in range(8):
    wy = -12.80 + j * 3.20
    wtype = "mh_wall_window" if j in (1, 3, 5, 6) else "mh_wall_straight"
    spawn(col_scene, wtype, (-16.00, wy, 0.0), pi * 0.5)
    spawn(col_scene, wtype, (16.00, wy + 3.20, 0.0), -pi * 0.5)
# 四角压角望柱严丝合缝锁死转角
for cx, cy in ((-16.00, 12.80), (16.00, 12.80), (-16.00, -12.80), (16.00, -12.80)):
    spawn(col_scene, "mh_wall_pier", (cx, cy, 0.0))
spawn(col_scene, "mh_south_gate", g2b(0.0, 0.0, 12.80), 0.0)
for lx, lz, lyaw in (
    (-10.2, -9.2, 0.0), (10.2, -9.2, pi),
    (-10.2, 8.8, 0.0), (10.2, 8.8, pi),
):
    spawn(col_scene, "mh_lantern_post", g2b(lx, 0.0, lz), lyaw)

# 6. 北侧演武高台 + 三开间曲檐「演武堂」碑亭 + 青铜香炉 + 武馆挂幡（紧贴北墙 y=+12.80 内侧）
spawn(col_scene, "mh_north_dais", g2b(0.0, 0.0, -10.8), 0.0)
spawn(col_scene, "mh_north_pavilion", g2b(0.0, 0.66, -10.8), 0.0)
for sx in (-3.15, 3.15):
    spawn(col_scene, "mh_incense_brazier", g2b(sx, 0.66, -10.8), 0.0)
    spawn(col_scene, "mh_martial_banner", g2b(sx, 3.68, -11.9), 0.0)

# 墙外山石轮廓（棚拍示意）
for rname, gx, gz, gyaw in (
    ("mh_outer_rock_a", -12.5, -16.2, 0.3),
    ("mh_outer_rock_b", 12.0, -16.5, -0.5),
    ("mh_outer_rock_a", -18.8, -5.5, 1.1),
    ("mh_outer_rock_b", 18.8, -4.0, -1.2),
):
    spawn(col_scene, rname, g2b(gx, -0.2, gz), gyaw)

# 保存可编辑原稿（打包贴图便于独立打开检查）
bpy.ops.file.pack_all()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "martial_hall_kit.blend"))


# ==============================================================================
# 独立棚拍验证图（全景装配 + 北碑亭近景 + 兵器/木人桩/道具拆件总览 + 擂台与院墙特写）
# ==============================================================================
bpy.ops.mesh.primitive_plane_add(size=180.0, location=(0.0, 0.0, -0.18))
outer_g = bpy.context.object
outer_g.name = "Preview_OuterBackdrop"
outer_g.data.materials.append(mats[BACKDROP_MAT])

bpy.ops.object.camera_add()
cam = scene.camera = bpy.context.object
cam.data.type = "ORTHO"


def set_cam(eye, target, span):
    cam.location = Vector(eye)
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = span


bpy.ops.object.light_add(type="SUN", location=(-10, -12, 18))
sun = bpy.context.object
sun.rotation_euler = Vector((6.0, 9.0, -14.0)).to_track_quat("-Z", "Y").to_euler()
sun.data.energy = 2.15
sun.data.angle = 0.22
sun.data.color = (1.0, 0.96, 0.89)

scene.world = bpy.data.worlds.new("QinglanDaySky")
scene.world.color = (0.72, 0.78, 0.86)
scene.render.engine = "CYCLES"
scene.cycles.samples = 12
scene.cycles.max_bounces = 3
scene.cycles.use_denoising = True
scene.render.resolution_percentage = 100
scene.render.filter_size = 0.48
scene.view_settings.view_transform = "Standard"
scene.render.image_settings.file_format = "PNG"

# Render 1: 演武堂全景装配图
scene.render.resolution_x = 1280
scene.render.resolution_y = 760
set_cam((0.0, -34.0, 22.0), (0.0, 0.8, 0.6), 34.5)
scene.render.filepath = str(RENDER_DIR / "render_assembly_overview.png")
bpy.ops.render.render(write_still=True)

# Render 2: 北侧演武高台 + 三开间曲檐「演武堂」碑亭 + 香炉 + 挂幡特写
scene.render.resolution_x = 1200
scene.render.resolution_y = 760
set_cam((2.2, -10.5, 8.2), (0.0, 11.0, 2.3), 13.5)
scene.render.filepath = str(RENDER_DIR / "render_north_pavilion.png")
bpy.ops.render.render(write_still=True)

# Render 3: 中央八角青石嵌铜擂台 + 院墙漏窗特写
set_cam((-10.0, -16.5, 11.5), (-1.5, 2.0, 0.6), 16.5)
scene.render.filepath = str(RENDER_DIR / "render_ring_and_walls.png")
bpy.ops.render.render(write_still=True)

# Render 4: 独立核心道具棚拍拆件图（木人桩、兵器架、刀剑枪棍、石锁、立鼓、灯柱、漏窗墙、石砖）
for ob in list(col_scene.objects):
    ob.hide_render = True
yard_bed.hide_render = True

col_sheet = bpy.data.collections.new("99_PartsSheet")
scene.collection.children.link(col_sheet)


def place_sheet(mname, x, y, z=0.0, scale=1.0, rot_z=-0.22):
    ob = spawn(col_sheet, mname, (x, y, z), rot_z, (scale, scale, scale))
    return ob


# 后排：建筑与大型件
place_sheet("mh_wall_window", -5.2, 2.2, 0.0, 0.88, -0.15)
place_sheet("mh_wall_pier", -1.6, 2.2, 0.0, 0.88, -0.25)
place_sheet("mh_lantern_post", -0.2, 2.2, 0.0, 0.86, -0.20)
place_sheet("mh_incense_brazier", 1.5, 2.2, 0.0, 1.35, -0.20)
place_sheet("mh_martial_banner", 3.1, 2.2, 2.1, 1.05, -0.15)
place_sheet("mh_war_drum", 4.7, 2.2, 0.0, 1.15, -0.35)

# 前排：核心训练道具 + 四件独立兵器 + 擂台护角与石砖
place_sheet("mh_dummy_base", -5.2, -1.6, 0.0, 1.15, -0.25)
place_sheet("mh_dummy_body", -5.2, -1.6, 0.25, 1.15, -0.25)
place_sheet("mh_weapon_rack", -2.5, -1.6, 0.0, 1.05, -0.22)
place_sheet("mh_weapon_dao", -0.5, -1.6, 0.0, 1.45, -0.35)
place_sheet("mh_weapon_jian", 0.3, -1.6, 0.0, 1.45, -0.35)
place_sheet("mh_weapon_spear", 1.1, -1.6, 0.0, 0.95, -0.30)
place_sheet("mh_weapon_staff", 1.9, -1.6, 0.0, 1.05, -0.30)
place_sheet("mh_stone_lock", 3.0, -1.6, 0.0, 1.65, -0.35)
place_sheet("mh_ring_medallion", 4.7, -1.6, 0.0, 0.95, 0.0)
for idx, pn in enumerate(("mh_paver_a", "mh_paver_b", "mh_paver_c", "mh_paver_d", "mh_curb_edge")):
    place_sheet(pn, -4.6 + idx * 1.45, -4.1, 0.0, 1.25, -0.12)

scene.render.resolution_x = 1360
scene.render.resolution_y = 860
set_cam((0.0, -16.0, 10.2), (0.0, -0.6, 0.7), 13.8)
scene.render.filepath = str(RENDER_DIR / "render_props_closeup.png")
bpy.ops.render.render(write_still=True)

print(f"MARTIAL_HALL_ASSETS_BUILT count={len(meshes)} glb_dir={GLB_DIR}")
