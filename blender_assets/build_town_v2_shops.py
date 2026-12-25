"""Direction 2 Step-2 Ancient Town Architectural Assets — True 16-Bit Pixel Craft (1:1 from turnaround refs):
  1. shop_blacksmith     <- assets/refs/shop_blacksmith_ref.png  (5.20m x 3.60m x 4.12m tiled-roof open smithy)
  2. shop_general        <- assets/refs/shop_general_ref.png     (4.80m x 3.60m x 3.96m tiled-roof cloth/general shop)
  3. town_parapet        <- assets/refs/town_parapet_ref.png     (3.20m x 0.72m x 0.86m rail + 1.84m tiled stone lantern pier)
  4. town_parapet_mid    <- matching 3.20m continuation section (no lantern pier, seamless 2.84m pitch along South street)

True 16-bit Pixel Craft Guarantees:
  - Roofs (including stone lantern mini curved pavilion roof!) -> 1:1 UV-mapped `inn_pan_tiles.png` (`Mat_PixelTileRoof`).
  - Stone masonry blocks, piers, steps, forge hearth & chimney -> per-block UV-mapped `stone_masonry_wall.png` (`Mat_PixelStoneWall`).
  - All bespoke props (floral batik / brocade cloth bolts with spiral end-caps, fret-border fringed runner,
    4 patterned hanging banners, blue-and-white Qinghua porcelain jars, braided wicker baskets, pleated oiled-paper umbrellas,
    forged steel anvil/weapons/riveted hoops, staved barrels, carved blank signboard, cloud-scroll stone pedestal relief,
    bamboo-ribbed lanterns, 3x3 wooden-lattice glowing lantern windows, blazing forge coals) -> 1:1 UV-mapped `town_shop_atlas.png`
    (`Mat_TownAtlas` & `Mat_TownAtlasEmit`).
  - Parapet shrubs -> lush overlapping alpha-cutout 16-bit pixel bush + 5-petal daisy cards (`Mat_ParapetShrub`).
  - Anvil tree stump -> gnarly flared-root `Mat_CamphorBark` trunk.
  - Default run exports review GLBs to `blender_assets/market_review/`; pass `-- --game-export` ONLY after user sign-off!
"""
from pathlib import Path
from math import sin, cos, pi, radians
from random import Random
from collections import defaultdict
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import v2_architecture as arch
import build_mortal_market_from_triview as M
from build_market_stalls import material

EXPORT = "--game-export" in sys.argv
OUT_REVIEW = HERE / "market_review"
OUT_REVIEW.mkdir(exist_ok=True)
OUT_MODELS = M.MODELS_DIR

ALLOWED_GODOT_MATS = {
    "Mat_DarkCedar", "Mat_InnJoinery", "Mat_InnLime", "Mat_CarvedStone", "Mat_InnLane",
    "Mat_PixelTileRoof", "Mat_PixelStoneWall", "Mat_SmithyFloor", "Mat_StepGranite",
    "Mat_TownAtlas", "Mat_TownAtlasEmit", "Mat_ParapetShrub",
    "Mat_CamphorBark", "Mat_ClothRed", "Mat_ForgeCoal", "Mat_Stall_Celadon", "Mat_Stall_DarkClay",
    "Mat_Stall_Iron", "Mat_InnWindow",
}


def atlas_rect(col: int, row: int, sx0=0.0, sy0=0.0, sx1=1.0, sy1=1.0, pad=0.0045):
    """Returns (u0, v_bot, u1, v_top) in Blender UV space for tile (col, row) in 4x4 town_shop_atlas.png.
    sx0..sx1 left->right [0..1]; sy0..sy1 top->bottom [0..1] in image space."""
    u0 = (col + sx0) * 0.25 + pad
    u1 = (col + sx1) * 0.25 - pad
    v_top = 1.0 - ((row + sy0) * 0.25 + pad)
    v_bot = 1.0 - ((row + sy1) * 0.25 - pad)
    return (u0, v_bot, u1, v_top)


# Pre-verified UV rectangles inside 256x256 town_shop_atlas.png (4x4 tiles of 64x64)
UV_CLOTH_INDIGO   = atlas_rect(0, 0)
UV_CLOTH_CRIMSON  = atlas_rect(1, 0)
UV_CLOTH_CELADON  = atlas_rect(2, 0, 0.0, 0.0, 1.0, 0.5)
UV_CLOTH_FLAX     = atlas_rect(2, 0, 0.0, 0.5, 1.0, 1.0)
UV_CLOTH_TERRA    = atlas_rect(3, 0, 0.0, 0.0, 1.0, 0.5)
UV_CLOTH_CHARCOAL = atlas_rect(3, 0, 0.0, 0.5, 1.0, 1.0)

UV_RUNNER_FRINGE  = atlas_rect(0, 1)
UV_BANNER_0       = atlas_rect(1, 1, 0.00, 0.0, 0.25, 1.0, pad=0.0025)
UV_BANNER_1       = atlas_rect(1, 1, 0.25, 0.0, 0.50, 1.0, pad=0.0025)
UV_BANNER_2       = atlas_rect(1, 1, 0.50, 0.0, 0.75, 1.0, pad=0.0025)
UV_BANNER_3       = atlas_rect(1, 1, 0.75, 0.0, 1.00, 1.0, pad=0.0025)

UV_SPIRAL_INDIGO  = atlas_rect(2, 1, 0.0, 0.0, 0.5, 0.5)
UV_SPIRAL_CRIMSON = atlas_rect(2, 1, 0.5, 0.0, 1.0, 0.5)
UV_SPIRAL_FLAX    = atlas_rect(2, 1, 0.0, 0.5, 0.5, 1.0)
UV_SPIRAL_CELADON = atlas_rect(2, 1, 0.5, 0.5, 1.0, 1.0)

UV_QINGHUA_JAR    = atlas_rect(3, 1, 0.0, 0.0, 1.0, 0.5)
UV_WICKER_BASKET  = atlas_rect(3, 1, 0.0, 0.5, 1.0, 1.0)

UV_UMB_TERRA      = atlas_rect(0, 2, 0.00, 0.0, 0.33, 1.0, pad=0.003)
UV_UMB_IVORY      = atlas_rect(0, 2, 0.33, 0.0, 0.67, 1.0, pad=0.003)
UV_UMB_INDIGO     = atlas_rect(0, 2, 0.67, 0.0, 1.00, 1.0, pad=0.003)

UV_STEEL_BODY     = atlas_rect(1, 2, 0.08, 0.06, 0.92, 0.70, pad=0.004)
UV_STEEL_BLADE    = atlas_rect(1, 2, 0.00, 0.06, 1.00, 0.70, pad=0.003)
UV_IRON_HOOP      = atlas_rect(1, 2, 0.00, 0.76, 1.00, 1.00, pad=0.003)

UV_STAVED_WOOD    = atlas_rect(2, 2)
UV_SIGNBOARD      = atlas_rect(3, 2, 0.0, 0.0, 1.0, 0.5)
UV_CLOUD_RELIEF   = atlas_rect(3, 2, 0.0, 0.5, 1.0, 1.0)

UV_LANTERN_RIBBED = atlas_rect(0, 3)
UV_LANTERN_LATTICE = atlas_rect(1, 3)
UV_FORGE_EMBERS   = atlas_rect(2, 3)
UV_HEARTH_BRICK   = atlas_rect(3, 3)


class TownShopBuilder:
    """Clean batched 16-bit pixel geometry builder preserving exact per-face UV rectangles."""

    def __init__(self, name: str, seed: int = 2026):
        arch.clear_export_scene()
        self.name = name
        self.rng = Random(seed)
        self.parts = defaultdict(lambda: ([], [], []))
        self._init_materials()

    def _init_materials(self):
        self.wood = material("Mat_DarkCedar", (0.26, 0.14, 0.07))
        self.trim = material("Mat_InnJoinery", (0.46, 0.28, 0.14))
        self.plaster = material("Mat_InnLime", (0.80, 0.70, 0.54))
        self.stone_wall = material("Mat_PixelStoneWall", (0.58, 0.56, 0.54))
        self.smithy_floor = material("Mat_SmithyFloor", (0.28, 0.24, 0.21))
        self.step_granite = material("Mat_StepGranite", (0.36, 0.36, 0.38))
        self.slate = material("Mat_InnLane", (0.30, 0.33, 0.38))
        self.tile = material("Mat_PixelTileRoof", (0.24, 0.27, 0.31))
        self.atlas = material("Mat_TownAtlas", (0.55, 0.45, 0.38))
        self.atlas_emit = M.emit_mat("Mat_TownAtlasEmit", (1.0, 0.68, 0.24), 2.4)
        self.shrub_sprig = material("Mat_ParapetShrub", (0.36, 0.56, 0.22))
        self.bark = material("Mat_CamphorBark", (0.30, 0.20, 0.12))
        self.cloth_red = material("Mat_ClothRed", (0.58, 0.18, 0.14))
        self.coal = material("Mat_ForgeCoal", (0.06, 0.05, 0.05))
        self.celadon = material("Mat_Stall_Celadon", (0.48, 0.64, 0.58))
        self.dark_clay = material("Mat_Stall_DarkClay", (0.16, 0.10, 0.07))
        self.iron = material("Mat_Stall_Iron", (0.12, 0.13, 0.16))

    def solid(self, mat, verts, faces, bevel=0.0, uvs=None, recalc=True):
        has_uv = uvs is not None
        v, f, uv_list = self.parts[(mat, bevel, has_uv, recalc)]
        start = len(v)
        v.extend(verts)
        f.extend(tuple(start + idx for idx in face) for face in faces)
        if has_uv:
            uv_list.extend(uvs)

    def quad_uv(self, mat, p0, p1, p2, p3, uv_rect, flip_u=False):
        """Adds one oriented outward-CCW 4-vertex quad with exact (u0, v_bot, u1, v_top) UVs (NEVER recalc-flipped!)."""
        u0, vb, u1, vt = uv_rect
        if flip_u:
            u0, u1 = u1, u0
        self.solid(mat, [p0, p1, p2, p3], [(0, 1, 2, 3)], 0.0, uvs=[(u0, vb), (u1, vb), (u1, vt), (u0, vt)], recalc=False)

    def box(self, mat, x, y, z, w, d, h, b=0.010, uv_const=None):
        pts = [
            (x + i * w * 0.5, y + j * d * 0.5, z + k * h * 0.5)
            for k in (-1, 1)
            for i, j in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        ]
        uvs = [uv_const] * 8 if uv_const is not None else None
        self.solid(
            mat, pts,
            [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)],
            b, uvs=uvs,
        )

    def box_uv(self, mat, x, y, z, w, d, h, side_uv, top_uv=None, front_uv=None, rot_deg=None):
        """6 independent UV-mapped faces so 16-bit pixel borders & patterns align cleanly with ZERO smearing."""
        hx, hy, hz = w * 0.5, d * 0.5, h * 0.5
        R = Matrix.Identity(3)
        if rot_deg is not None:
            R = (
                Matrix.Rotation(radians(rot_deg[2]), 3, "Z")
                @ Matrix.Rotation(radians(rot_deg[1]), 3, "Y")
                @ Matrix.Rotation(radians(rot_deg[0]), 3, "X")
            )
        O = Vector((x, y, z))
        def P(ix, iy, iz):
            return tuple(O + R @ Vector((ix * hx, iy * hy, iz * hz)))

        f_uv = front_uv if front_uv is not None else side_uv
        t_uv = top_uv if top_uv is not None else side_uv
        # Front (-Y), Back (+Y), Right (+X), Left (-X), Top (+Z), Bottom (-Z)
        self.quad_uv(mat, P(-1, -1, -1), P( 1, -1, -1), P( 1, -1,  1), P(-1, -1,  1), f_uv)
        self.quad_uv(mat, P( 1,  1, -1), P(-1,  1, -1), P(-1,  1,  1), P( 1,  1,  1), f_uv)
        self.quad_uv(mat, P( 1, -1, -1), P( 1,  1, -1), P( 1,  1,  1), P( 1, -1,  1), side_uv)
        self.quad_uv(mat, P(-1,  1, -1), P(-1, -1, -1), P(-1, -1,  1), P(-1,  1,  1), side_uv)
        self.quad_uv(mat, P(-1, -1,  1), P( 1, -1,  1), P( 1,  1,  1), P(-1,  1,  1), t_uv)
        self.quad_uv(mat, P(-1,  1, -1), P( 1,  1, -1), P( 1, -1, -1), P(-1, -1, -1), t_uv)

    # Exact measured individual stone-block cells (u0, u1, row) from ChatGPT-painted stone_masonry_wall.png!
    STONE_CELLS = [
        (0.00, 0.58, 0),  # Row 0 left warm dove-taupe
        (0.58, 1.00, 0),  # Row 0 right cool slate-grey
        (0.00, 0.37, 1),  # Row 1 left cool slate-grey
        (0.37, 1.00, 1),  # Row 1 right warm dove-taupe
        (0.00, 0.63, 2),  # Row 2 left warm dove-taupe
        (0.63, 1.00, 2),  # Row 2 right cool slate-grey
        (0.00, 0.40, 3),  # Row 3 left cool slate-grey
        (0.40, 1.00, 3),  # Row 3 right warm dove-taupe
    ]

    def stone_block_uv(self, cell_idx=None, top_face=False):
        """Samples ONE exact whole cut-stone block from stone_masonry_wall.png!
        Preserves crisp 1-2px dark ink mortar borders & sunlit pale chipped top bevels with ZERO mid-brick seam cuts!"""
        idx = cell_idx if cell_idx is not None else self.rng.randint(0, len(self.STONE_CELLS) - 1)
        cu0, cu1, r = self.STONE_CELLS[idx % len(self.STONE_CELLS)]
        # On top faces inset slightly inside the dark mortar rim so caps show crisp bright sunlit bevelled stone
        upad = 0.016 if top_face else 0.002
        vpad_t = 0.014 if top_face else 0.002
        vpad_b = 0.022 if top_face else 0.002
        u0 = cu0 + upad
        u1 = cu1 - upad
        v_top = 1.0 - (r * 0.25 + vpad_t)
        v_bot = 1.0 - ((r + 1) * 0.25 - vpad_b)
        if self.rng.random() < 0.5:
            u0, u1 = u1, u0
        return (u0, v_bot, u1, v_top)

    def box_stone(self, x, y, z, w, d, h, tile_world=False):
        """Pixel-crafted dressed stone block using stone_masonry_wall.png!
        If tile_world=True (large slabs/walls), tiles UVs proportionally at 0.96m per full 4-course repeat;
        otherwise maps ONE exact whole hand-painted stone brick cell to each face!"""
        if not tile_world:
            ci = self.rng.randint(0, len(self.STONE_CELLS) - 1)
            s_uv = self.stone_block_uv(ci, top_face=False)
            t_uv = self.stone_block_uv(ci, top_face=True)
            self.box_uv(self.stone_wall, x, y, z, w, d, h, s_uv, top_uv=t_uv)
        else:
            # Continuous proportional multi-course stone wall UV (0.95m per 4 courses -> 0.24m per brick row!)
            sc = 1.0 / 0.96
            hx, hy, hz = w * 0.5, d * 0.5, h * 0.5
            def P(ix, iy, iz):
                return (x + ix * hx, y + iy * hy, z + iz * hz)
            wu, du, hu = w * sc, d * sc, h * sc
            self.quad_uv(self.stone_wall, P(-1, -1, -1), P( 1, -1, -1), P( 1, -1,  1), P(-1, -1,  1), (0.0, 0.0, wu, hu))
            self.quad_uv(self.stone_wall, P( 1,  1, -1), P(-1,  1, -1), P(-1,  1,  1), P( 1,  1,  1), (0.0, 0.0, wu, hu))
            self.quad_uv(self.stone_wall, P( 1, -1, -1), P( 1,  1, -1), P( 1,  1,  1), P( 1, -1,  1), (0.0, 0.0, du, hu))
            self.quad_uv(self.stone_wall, P(-1,  1, -1), P(-1, -1, -1), P(-1, -1,  1), P(-1,  1,  1), (0.0, 0.0, du, hu))
            self.quad_uv(self.stone_wall, P(-1, -1,  1), P( 1, -1,  1), P( 1,  1,  1), P(-1,  1,  1), (0.0, 0.0, wu, du))
            self.quad_uv(self.stone_wall, P(-1,  1, -1), P( 1,  1, -1), P( 1, -1, -1), P(-1, -1, -1), (0.0, 0.0, wu, du))

    def loft(self, mat, rings, bevel=0.0, ring_uvs=None, cap_ends=True):
        n = len(rings[0])
        last = n * (len(rings) - 1)
        faces = []
        if cap_ends:
            faces.extend([tuple(reversed(range(n))), tuple(range(last, last + n))])
        for j in range(len(rings) - 1):
            for i in range(n):
                a = j * n + i
                b = j * n + (i + 1) % n
                faces.append((a, b, b + n, a + n))
        verts = [p for row in rings for p in row]
        uvs = [u for row in ring_uvs for u in row] if ring_uvs is not None else None
        self.solid(mat, verts, faces, bevel, uvs=uvs)

    def cyl_z(self, mat, x, y, z0, z1, r0, r1, segs=12, top_mat=None):
        b_ring = [(x + cos(2 * pi * k / segs) * r0, y + sin(2 * pi * k / segs) * r0, z0) for k in range(segs)]
        t_ring = [(x + cos(2 * pi * k / segs) * r1, y + sin(2 * pi * k / segs) * r1, z1) for k in range(segs)]
        faces = [(k, (k + 1) % segs, segs + (k + 1) % segs, segs + k) for k in range(segs)]
        self.solid(mat, b_ring + t_ring, faces, 0.0)
        tm = top_mat if top_mat is not None else mat
        tv = [(x, y, z1 + 0.002)] + t_ring
        tf = [(0, 1 + k, 1 + (k + 1) % segs) for k in range(segs)]
        self.solid(tm, tv, tf, 0.0)
        bv = [(x, y, z0)] + b_ring
        bf = [(0, 1 + (k + 1) % segs, 1 + k) for k in range(segs)]
        self.solid(mat, bv, bf, 0.0)

    def cyl_z_uv(self, mat, x, y, z0, z1, r0, r1, side_uv, cap_uv=None, segs=12, u_wraps=1):
        """Cylinder along Z with clean seam-free per-quad wrapped side UVs + optional circular cap UVs."""
        u0, vb, u1, vt = side_uv
        for k in range(segs):
            a0 = 2.0 * pi * k / segs
            a1 = 2.0 * pi * (k + 1) / segs
            p0 = (x + cos(a0) * r0, y + sin(a0) * r0, z0)
            p1 = (x + cos(a1) * r0, y + sin(a1) * r0, z0)
            p2 = (x + cos(a1) * r1, y + sin(a1) * r1, z1)
            p3 = (x + cos(a0) * r1, y + sin(a0) * r1, z1)
            f0 = ((k * u_wraps) % segs) / segs
            f1 = f0 + u_wraps / segs
            if f1 > 1.0001:
                f0, f1 = 0.0, u_wraps / segs
            su0 = u0 + (u1 - u0) * f0
            su1 = u0 + (u1 - u0) * min(1.0, f1)
            self.quad_uv(mat, p0, p1, p2, p3, (su0, vb, su1, vt))
        c_uv = cap_uv if cap_uv is not None else side_uv
        cu0, cvb, cu1, cvt = c_uv
        um, vm = 0.5 * (cu0 + cu1), 0.5 * (cvb + cvt)
        ur, vr = 0.48 * (cu1 - cu0), 0.48 * (cvt - cvb)
        tv = [(x, y, z1 + 0.001)]
        tuv = [(um, vm)]
        for k in range(segs):
            a = 2.0 * pi * k / segs
            tv.append((x + cos(a) * r1, y + sin(a) * r1, z1))
            tuv.append((um + cos(a) * ur, vm + sin(a) * vr))
        tf = [(0, 1 + k, 1 + (k + 1) % segs) for k in range(segs)]
        self.solid(mat, tv, tf, 0.0, uvs=tuv, recalc=False)

    def cyl_axis_uv(self, mat, p0: Vector, p1: Vector, r0: float, r1: float, side_uv, cap_uv=None, segs=12):
        """Arbitrary-axis cylinder with clean pixel side wrap + circular spiral cap UVs on BOTH ends!"""
        d = p1 - p0
        if d.length < 1e-5:
            return
        z_ax = d.normalized()
        up = Vector((0, 0, 1)) if abs(z_ax.z) < 0.92 else Vector((1, 0, 0))
        x_ax = up.cross(z_ax).normalized()
        y_ax = z_ax.cross(x_ax).normalized()
        u0, vb, u1, vt = side_uv
        for k in range(segs):
            a0 = 2.0 * pi * k / segs
            a1 = 2.0 * pi * (k + 1) / segs
            q0 = tuple(p0 + (x_ax * cos(a0) + y_ax * sin(a0)) * r0)
            q1 = tuple(p0 + (x_ax * cos(a1) + y_ax * sin(a1)) * r0)
            q2 = tuple(p1 + (x_ax * cos(a1) + y_ax * sin(a1)) * r1)
            q3 = tuple(p1 + (x_ax * cos(a0) + y_ax * sin(a0)) * r1)
            su0 = u0 + (u1 - u0) * (k / segs)
            su1 = u0 + (u1 - u0) * ((k + 1) / segs)
            self.quad_uv(mat, q0, q1, q2, q3, (su0, vb, su1, vt))
        # Circular end caps (concentric rolled cloth spirals!)
        c_uv = cap_uv if cap_uv is not None else side_uv
        cu0, cvb, cu1, cvt = c_uv
        um, vm = 0.5 * (cu0 + cu1), 0.5 * (cvb + cvt)
        ur, vr = 0.46 * (cu1 - cu0), 0.46 * (cvt - cvb)
        for end_p, rad, flip in [(p0, r0, True), (p1, r1, False)]:
            vs = [tuple(end_p)]
            uvs = [(um, vm)]
            for k in range(segs):
                a = 2.0 * pi * k / segs
                vs.append(tuple(end_p + (x_ax * cos(a) + y_ax * sin(a)) * rad))
                uvs.append((um + cos(a) * ur, vm + sin(a) * vr))
            fs = [(0, 1 + (k + 1) % segs, 1 + k) if flip else (0, 1 + k, 1 + (k + 1) % segs) for k in range(segs)]
            self.solid(mat, vs, fs, 0.0, uvs=uvs, recalc=False)

    def vessel_uv(self, mat, origin, profile, uv_rect, segs=12):
        """Lathed ceramic jar or woven basket with crisp 1:1 UV wrap from uv_rect!
        profile: list of (radius, height) pairs from bottom to top."""
        ox, oy, oz = origin
        u0, vb, u1, vt = uv_rect
        n_rings = len(profile)
        for j in range(n_rings - 1):
            r0, h0 = profile[j]
            r1, h1 = profile[j + 1]
            v0 = vb + (vt - vb) * (j / (n_rings - 1))
            v1 = vb + (vt - vb) * ((j + 1) / (n_rings - 1))
            for k in range(segs):
                a0 = 2.0 * pi * k / segs
                a1 = 2.0 * pi * (k + 1) / segs
                p0 = (ox + cos(a0) * r0, oy + sin(a0) * r0, oz + h0)
                p1 = (ox + cos(a1) * r0, oy + sin(a1) * r0, oz + h0)
                p2 = (ox + cos(a1) * r1, oy + sin(a1) * r1, oz + h1)
                p3 = (ox + cos(a0) * r1, oy + sin(a0) * r1, oz + h1)
                su0 = u0 + (u1 - u0) * (k / segs)
                su1 = u0 + (u1 - u0) * ((k + 1) / segs)
                self.quad_uv(mat, p0, p1, p2, p3, (su0, v0, su1, v1))

    def add_lantern(self, x, y, z_top, r=0.15, h=0.34):
        """Bamboo-ribbed glowing warm paper shop lantern (UV-mapped to town_shop_atlas!) + dark caps & crimson tassel."""
        self.box_uv(self.atlas, x, y, z_top - 0.06, 0.025, 0.025, 0.14, UV_IRON_HOOP)
        z_mid = z_top - 0.13 - h * 0.5
        self.cyl_z_uv(self.atlas, x, y, z_mid + h * 0.44, z_mid + h * 0.53, r * 0.60, r * 0.50, UV_STAVED_WOOD, segs=10)
        self.cyl_z_uv(self.atlas, x, y, z_mid - h * 0.53, z_mid - h * 0.44, r * 0.50, r * 0.60, UV_STAVED_WOOD, segs=10)
        # Sculpted ribbed glowing paper lantern body (UV -> UV_LANTERN_RIBBED!)
        prof = [
            (r * 0.60, -0.45 * h),
            (r * 0.94, -0.24 * h),
            (r * 1.00,  0.00 * h),
            (r * 0.94,  0.24 * h),
            (r * 0.60,  0.45 * h),
        ]
        self.vessel_uv(self.atlas_emit, (x, y, z_mid), prof, UV_LANTERN_RIBBED, segs=12)
        # Small crimson hanging silk tassel beneath lantern
        self.cyl_z(self.cloth_red, x, y, z_mid - h * 0.78, z_mid - h * 0.52, 0.024, 0.012, 6)

    def add_shrub_card(self, cx, cy, z_base, width, height, yaw_deg=0.0, tilt_deg=8.0, flip_u=False):
        """Alpha-cutout 16-bit pixel bush + 5-petal daisy card tucked organically into the parapet flowerbed!"""
        hw = width * 0.5
        R = Matrix.Rotation(radians(yaw_deg), 3, "Z") @ Matrix.Rotation(radians(tilt_deg), 3, "X")
        O = Vector((cx, cy, z_base))
        p0 = tuple(O + R @ Vector((-hw, 0.0, 0.0)))
        p1 = tuple(O + R @ Vector(( hw, 0.0, 0.0)))
        p2 = tuple(O + R @ Vector(( hw, 0.0, height)))
        p3 = tuple(O + R @ Vector((-hw, 0.0, height)))
        # Blender UV: V=0 bottom of PNG (row 63), V=1 top of PNG (row 0)
        # Shrub sits in rows 10..56 -> map bottom of card to v_bot=0.11 so base sits flush in soil!
        self.quad_uv(self.shrub_sprig, p0, p1, p2, p3, (0.01, 0.11, 0.99, 0.99), flip_u=flip_u)

    def add_stone_courses(self, x0, x1, y_face, y_dir, z_base, row_h, n_rows, n_blocks, depth=0.14):
        span = x1 - x0
        bw = span / n_blocks
        for r in range(n_rows):
            zc = z_base + (r + 0.5) * row_h
            offset = 0.42 * bw if (r % 2 == 1) else 0.0
            cur = x0
            while cur < x1 - 0.02:
                nxt = min(x1, cur + (offset if (cur == x0 and offset > 0.01) else bw * self.rng.uniform(0.92, 1.08)))
                if x1 - nxt < bw * 0.42:
                    nxt = x1
                w = (nxt - cur) - 0.010
                if w > 0.05:
                    self.box_stone(0.5 * (cur + nxt), y_face + y_dir * (depth * 0.5 - 0.03), zc, w, depth, row_h - 0.010)
                cur = nxt

    def add_barrel_slope(self, x_half, y_origin, side, depth, rows, cols, z_fn, tile_scale=0.94):
        """1:1 pixel-aligned inn_pan_tiles.png barrel-and-pan tile courses + cedar soffit & verge."""
        for k in range(4):
            x0 = -x_half + (2.0 * x_half) * (k / 4.0)
            x1 = -x_half + (2.0 * x_half) * ((k + 1) / 4.0)
            def sec(xv):
                top = [(xv, y_origin + side * (i / rows) * depth, z_fn(xv, i / rows) - 0.055 * tile_scale) for i in range(rows + 1)]
                bot = [(xv, y_origin + side * (i / rows) * depth, z_fn(xv, i / rows) - 0.135 * tile_scale) for i in reversed(range(rows + 1))]
                return top + bot
            self.loft(self.wood, [sec(x0), sec(x1)])

        pitch = (2.0 * x_half) / cols
        profile = [
            (-0.51, -0.050), (0.51, -0.050), (0.51, 0.014), (0.35, 0.006),
            (0.23, 0.068), (0.0, 0.092), (-0.23, 0.068), (-0.35, 0.006), (-0.51, 0.014),
        ]
        for i in range(cols):
            xv = -x_half + pitch * (i + 0.5)
            for j in range(rows):
                rings, ruvs = [], []
                for step_idx, (t, lift) in enumerate([(j / rows, 0.0), ((j + 1) / rows + 0.006, 0.024 * tile_scale)]):
                    ring, uv_row = [], []
                    v_bl = 1.0 - ((j + step_idx) - 0.11) * 0.25
                    for dx, dz in profile:
                        ring.append((xv + dx * pitch, y_origin + side * depth * t, z_fn(xv, t) + dz * tile_scale + lift))
                        uv_row.append((((i + (dx + 0.5)) - 0.17) * 0.25, v_bl))
                    rings.append(ring)
                    ruvs.append(uv_row)
                self.loft(self.tile, rings, ring_uvs=ruvs)
            if i % 2 == 0:
                self.box(self.trim, xv, y_origin + side * (depth - 0.13), z_fn(xv, 1.0) - 0.125 * tile_scale, 0.078, 0.30, 0.095, 0.006)

        for xv in (-x_half, x_half):
            rings = [
                [
                    (xv + dx, y_origin + side * (i / rows) * depth, z_fn(xv, i / rows) + h)
                    for dx, h in [(-0.074, -0.095), (0.074, -0.095), (0.074, 0.095), (-0.074, 0.095)]
                ]
                for i in range(rows + 1)
            ]
            self.loft(self.tile, rings, ring_uvs=[[(-1.0, -1.0)] * 4 for _ in range(rows + 1)])

    def add_mini_tiled_pavilion_roof(self, cx, cy, z_eave, half_span=0.40, peak_rise=0.31):
        """Curved 4-hipped traditional Chinese miniature tiled pavilion cap roof (matching town_parapet_ref.png 1:1!)."""
        # Dark cedar eave fascia under-frame
        self.box(self.wood, cx, cy, z_eave - 0.015, half_span * 1.44, half_span * 1.44, 0.055, 0.006)

        # Build 4 gracefully curved, upturned-corner tiled roof faces mapped cleanly to inn_pan_tiles.png!
        def hip_pt(u, t):
            """u in [-1..1] along slope width, t in [0..1] apex->eave."""
            r_top = 0.06
            rad = r_top + (half_span - r_top) * t
            # Flared upturned Chinese corner lift as |u|->1 and t->1!
            sag = peak_rise * (1.0 - (1.42 * t - 0.42 * t * t))
            corner_lift = 0.065 * (t ** 2.2) * (abs(u) ** 2.6)
            return rad, z_eave + sag + corner_lift

        n_u, n_t = 6, 4
        for rot_k in range(4):
            R = Matrix.Rotation(rot_k * pi * 0.5, 3, "Z")
            # Emit tiled triangular-trapezoidal curved slope
            for jt in range(n_t):
                t0, t1 = jt / n_t, (jt + 1) / n_t
                for iu in range(n_u):
                    u0 = -1.0 + 2.0 * (iu / n_u)
                    u1 = -1.0 + 2.0 * ((iu + 1) / n_u)
                    r00, z00 = hip_pt(u0, t0)
                    r10, z10 = hip_pt(u1, t0)
                    r11, z11 = hip_pt(u1, t1)
                    r01, z01 = hip_pt(u0, t1)
                    pts = [
                        tuple(Vector((cx, cy, 0.0)) + R @ Vector((u0 * r01, -r01, z01))),
                        tuple(Vector((cx, cy, 0.0)) + R @ Vector((u1 * r11, -r11, z11))),
                        tuple(Vector((cx, cy, 0.0)) + R @ Vector((u1 * r10, -r10, z10))),
                        tuple(Vector((cx, cy, 0.0)) + R @ Vector((u0 * r00, -r00, z00))),
                    ]
                    # Map 3 crisp barrel tiles across eave width & 2 overlapping tile courses down slope!
                    uv_u0 = ((iu / n_u) * 3.0) * 0.25
                    uv_u1 = (((iu + 1) / n_u) * 3.0) * 0.25
                    uv_v0 = 1.0 - (t1 * 2.0) * 0.25
                    uv_v1 = 1.0 - (t0 * 2.0) * 0.25
                    self.solid(self.tile, pts, [(0, 1, 2, 3)], 0.0, uvs=[(uv_u0, uv_v0), (uv_u1, uv_v0), (uv_u1, uv_v1), (uv_u0, uv_v1)], recalc=False)
            # Crisp raised slate corner hip ridge sweeping out to upturned corner tip!
            hip_rings = []
            for k in range(5):
                t = k / 4.0
                rad, zv = hip_pt(1.0, t)
                p = Vector((cx, cy, 0.0)) + R @ Vector((rad, -rad, zv + 0.016))
                dx = R @ Vector((0.032, 0.032, 0.0))
                dz = Vector((0.0, 0.0, 0.028))
                hip_rings.append([tuple(p - dx - dz), tuple(p + dx - dz), tuple(p + dx + dz), tuple(p - dx + dz)])
            self.loft(self.tile, hip_rings, ring_uvs=[[(-1.0, -1.0)] * 4 for _ in range(5)])

        # Carved miniature stone finial lotus orb crowning the roof apex
        z_peak = z_eave + peak_rise
        self.box_stone(cx, cy, z_peak + 0.025, 0.14, 0.14, 0.055)
        self.vessel_uv(
            self.stone_wall, (cx, cy, z_peak + 0.05),
            [(0.045, 0.0), (0.068, 0.035), (0.062, 0.075), (0.028, 0.105), (0.006, 0.12)],
            self.stone_block_uv(0, top_face=True), segs=10,
        )

    def add_granite_step(self, x, y, z_bot, width, depth, height, slabs=2):
        """Long chiseled dark-slate granite threshold step (Mat_StepGranite) — COMPLETELY distinct from wall bricks & street!
        Top face maps worn granite tread + chipped pale front nosing lip; vertical risers map dark shadowed mossy granite."""
        # step_granite_pixel.png: top half (Blender V 0.505..0.995) = tread (nosing lip at bottom of top half -> V=0.505 = front -Y!)
        # Bottom half (Blender V 0.005..0.495) = shadowed dark vertical riser (top overhang dark at V=0.495, mossy base at V=0.005!)
        uv_tread = (0.01, 0.508, 0.99, 0.992)
        uv_riser = (0.01, 0.008, 0.99, 0.492)
        sw = width / slabs
        for k in range(slabs):
            sx = x - width * 0.5 + (k + 0.5) * sw
            self.box_uv(
                self.step_granite,
                sx, y, z_bot + height * 0.5,
                sw - 0.012, depth, height,
                side_uv=uv_riser, top_uv=uv_tread, front_uv=uv_riser,
            )

    def add_shop_shell(self, half_w: float, half_d: float, eave_h: float, peak_h: float, cols: int, floor_kind: str = "wood", n_steps: int = 1):
        """Shared open-front 16-bit pixel Chinese mountain-town shopfront shell.
        Grounded 0.34m plinth + distinct interior floor (smithy dark hearth bricks vs antique wood floorboards)
        + compact chiseled dark-slate granite threshold steps (NEVER bright white wall bricks or street copies!)."""
        w_full, d_full = half_w * 2.0, half_d * 2.0
        fl_h = 0.34  # grounded, realistic Wandering-Sword shop threshold height!

        # Buried foundation plinth (z = -0.65..fl_h-0.025)
        self.box_stone(0.0, 0.0, (-0.65 + (fl_h - 0.025)) * 0.5, w_full - 0.04, d_full - 0.04, (fl_h - 0.025) + 0.65, tile_world=True)

        # Distinct interior floor deck (z = fl_h-0.03 .. fl_h)
        if floor_kind == "smithy":
            # Dark soot-stained ancient clay hearth bricks (1.40m per 128x128 repeat -> ~17.5cm rustic hearth bricks!)
            iw, idp = w_full - 0.24, d_full - 0.24
            u_rep, v_rep = iw / 1.40, idp / 1.40
            self.box_uv(
                self.smithy_floor, 0.0, 0.04, fl_h - 0.018, iw, idp, 0.036,
                side_uv=(0.0, 0.0, 1.0, 0.2), top_uv=(0.0, 0.0, u_rep, v_rep),
            )
            # Crisp dark chiseled granite front curb/sill separating smoky smithy interior from steps!
            self.add_granite_step(0.0, -(half_d - 0.14), fl_h - 0.035, w_full - 0.56, 0.26, 0.045, slabs=3)
        else:
            # Deep antique dark-cedar staggered plank floorboards + carved timber front threshold sill (门槛)!
            self.box(self.wood, 0.0, 0.04, fl_h - 0.018, w_full - 0.24, d_full - 0.24, 0.036, 0.006)
            self.box(self.trim, 0.0, -(half_d - 0.10), fl_h + 0.012, w_full - 0.52, 0.18, 0.055, 0.008)

        # Front, side & rear 2-course individual weathered pixel stone plinth blocks (row_h = 0.17m)
        row_h = fl_h * 0.5
        self.add_stone_courses(-(half_w - 0.34), half_w - 0.34, -(half_d - 0.04), -1, 0.0, row_h, 2, 6, depth=0.14)
        self.add_stone_courses(-(half_w - 0.30), half_w - 0.30, half_d - 0.06, 1, 0.0, row_h, 2, 8, depth=0.14)
        for sx in (-(half_w - 0.10), half_w - 0.10):
            for sy in (-(half_d - 0.10), half_d - 0.10):
                for r in range(2):
                    self.box_stone(sx, sy, (r + 0.5) * row_h, 0.42, 0.42, row_h - 0.008)
        for sx, xdir in [(-(half_w - 0.06), -1), (half_w - 0.06, 1)]:
            for r in range(2):
                zc = (r + 0.5) * row_h
                for j in range(6):
                    self.box_stone(sx + xdir * 0.04, -1.25 + j * 0.50 + (0.12 if r == 1 and j < 5 else 0.0), zc, 0.14, 0.48, row_h - 0.008)

        # Compact chiseled dark-slate granite threshold steps (distinct material + grounded low rise!)
        if n_steps == 2:
            # Blacksmith: 2 low compact chiseled granite steps (total projection only 0.56m, dark risers!)
            self.add_granite_step(0.0, -half_d - 0.14, 0.0, w_full - 0.86, 0.32, 0.31, slabs=3)
            self.add_granite_step(0.0, -half_d - 0.42, 0.0, w_full - 0.78, 0.28, 0.16, slabs=3)
        else:
            # General/Cloth Shop: 1 wide compact chiseled granite threshold slab (matching shop_general_ref.png!)
            self.add_granite_step(0.0, -half_d - 0.19, 0.0, w_full - 1.24, 0.38, 0.175, slabs=2)

        # Warm cream lime plaster back wall & left/right side walls (open front!)
        wall_h = eave_h - (fl_h + 0.02)
        wall_zc = (fl_h + 0.02) + wall_h * 0.5
        self.box(self.plaster, 0.0, half_d - 0.12, wall_zc, w_full - 0.22, 0.18, wall_h, 0.006)
        for sx in (-(half_w - 0.12), half_w - 0.12):
            self.box(self.plaster, sx, 0.0, wall_zc, 0.18, d_full - 0.22, wall_h, 0.006)

        over_x = half_w + 0.54
        over_y = half_d + 0.78
        def roof_z(x, t):
            return peak_h - (peak_h - eave_h - 0.06) * (1.36 * t - 0.36 * t * t) + 0.32 * t * t * (abs(x) / over_x) ** 6

        # Curved plaster gable infills on left & right sides
        for sx in (-(half_w - 0.12), half_w - 0.12):
            gable = [(-(half_d - 0.08), eave_h - 0.04), (half_d - 0.08, eave_h - 0.04)]
            for j in range(6, -7, -1):
                yv = j * ((half_d - 0.08) / 6.0)
                t = abs(yv) / over_y
                gable.append((yv, roof_z(sx, t) - 0.12))
            self.loft(self.plaster, [[(sx + dx, yv, zv) for yv, zv in gable] for dx in (-0.08, 0.08)])

        # Dark cedar corner posts, mid-back post, horizontal beams, corbel brackets & gable framing
        post_h = eave_h - fl_h + 0.04
        for sx in (-(half_w - 0.10), half_w - 0.10):
            for sy in (-(half_d - 0.10), half_d - 0.10):
                self.box(self.wood, sx, sy, fl_h + post_h * 0.5, 0.23, 0.23, post_h, 0.012)
                self.box(self.trim, sx, sy, eave_h - 0.18, 0.32, 0.44, 0.14, 0.008)
                self.box(self.wood, sx, sy, eave_h - 0.05, 0.40, 0.54, 0.12, 0.008)
        self.box(self.wood, 0.0, half_d - 0.10, fl_h + post_h * 0.5, 0.20, 0.22, post_h, 0.011)
        for sx in (-(half_w - 0.32), half_w - 0.32):
            self.box(self.trim, sx, -(half_d - 0.10), eave_h - 0.28, 0.26, 0.14, 0.20, 0.008)
        self.box(self.wood, 0.0, -(half_d - 0.10), eave_h - 0.05, w_full + 0.08, 0.24, 0.18, 0.010)
        self.box(self.wood, 0.0,   half_d - 0.10,  eave_h - 0.05, w_full + 0.08, 0.24, 0.18, 0.010)
        self.box(self.wood, 0.0,   half_d - 0.10,  fl_h + 0.06, w_full - 0.08, 0.20, 0.12, 0.009)
        self.box(self.wood, 0.0,   half_d - 0.10,  fl_h + 0.76, w_full - 0.08, 0.18, 0.11, 0.009)
        for sx in (-(half_w - 0.10), half_w - 0.10):
            self.box(self.wood, sx, 0.0, fl_h + 0.06, 0.20, d_full - 0.08, 0.12, 0.009)
            self.box(self.wood, sx, 0.0, fl_h + 0.76, 0.20, d_full - 0.08, 0.12, 0.009)
            self.box(self.wood, sx, 0.0, eave_h - 0.05, 0.24, d_full + 0.06, 0.16, 0.010)
            self.box(self.wood, sx, 0.0, eave_h + (peak_h - eave_h) * 0.44, 0.20, 0.18, (peak_h - eave_h) * 0.92, 0.010)
            for side in (-1, 1):
                pts = []
                for k in range(5):
                    t = (k / 4.0) * ((half_d + 0.10) / over_y)
                    yv = side * (k / 4.0) * (half_d + 0.10)
                    zv = roof_z(sx, t) - 0.10
                    pts.append([(sx + dx, yv, zv + dz) for dx, dz in [(-0.11, 0.0), (0.11, 0.0), (0.11, -0.13), (-0.11, -0.13)]])
                self.loft(self.wood, pts)

        # Curved barrel-and-pan tiled gable roof + ridge blocks
        for side in (-1, 1):
            self.add_barrel_slope(over_x, 0.0, side, over_y, rows=6, cols=cols, z_fn=roof_z, tile_scale=0.94)
        n_ridge = 11
        for i in range(n_ridge):
            rx = -(over_x - 0.36) + i * (2.0 * (over_x - 0.36) / (n_ridge - 1))
            self.box(self.tile, rx, 0.0, peak_h + 0.08, 0.46, 0.30, 0.24, 0.016, uv_const=(-1.0, -1.0))
        for sx in (-(over_x - 0.10), over_x - 0.10):
            self.box(self.tile, sx, 0.0, peak_h + 0.20, 0.38, 0.38, 0.38, 0.018, uv_const=(-1.0, -1.0))
            self.box(self.tile, sx, 0.0, peak_h + 0.38, 0.30, 0.30, 0.08, 0.014, uv_const=(-1.0, -1.0))

        # Lit rear bays frame the stock without blocking the open forge.
        paper = material("Mat_InnWindow", (.95,.51,.16))
        for sign in (-1,1):
            x = sign*half_w*.48
            for y in (half_d-.23,half_d):
                self.box(paper,x,y,1.68,1.64,.06,1.00,0)
                for j in (-1,1):
                    self.box(self.trim,x+j*.84,y,1.68,.085,.14,1.14,0)
                    self.box(self.wood,x,y,1.68+j*.54,1.75,.18,.09,0)
            self.box(self.wood,sign*(half_w-.1),-half_d-.22,eave_h-.096,.18,.84,.15)
            self.box(self.trim,sign*(half_w-.1),-half_d-.13,eave_h-.22,.20,.56,.11)
        # Twin warm bamboo-ribbed paper lanterns hanging at front corners
        for sx in (-(half_w - 0.16), half_w - 0.16):
            self.add_lantern(sx, -(half_d + 0.22), eave_h - 0.08, r=0.148, h=0.34)

    def finalize_and_export(self, max_tris: int):
        for (mat, bev, has_uv, recalc), (v, f, uv_list) in self.parts.items():
            mesh = bpy.data.meshes.new(mat.name)
            mesh.from_pydata(v, [], f)
            mesh.update()
            ob = bpy.data.objects.new(mat.name, mesh)
            bpy.context.collection.objects.link(ob)
            ob.data.materials.append(mat)

            if recalc:
                bm = bmesh.new()
                bm.from_mesh(ob.data)
                bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
                bm.to_mesh(ob.data)
                bm.free()

            uv_layer = ob.data.uv_layers.new(name="UVMap")
            if has_uv:
                for face in ob.data.polygons:
                    for li in face.loop_indices:
                        uv_layer.data[li].uv = uv_list[ob.data.loops[li].vertex_index]
            else:
                for face in ob.data.polygons:
                    a = max(range(3), key=lambda idx: abs(face.normal[idx]))
                    for li in face.loop_indices:
                        co = ob.data.vertices[ob.data.loops[li].vertex_index].co
                        uv_layer.data[li].uv = tuple(co[k] * 0.39 for k in range(3) if k != a)

            if bev > 0.0:
                bevel = ob.modifiers.new("WornArris", "BEVEL")
                bevel.width = bev
                bevel.segments = 1
                ob.modifiers.new("Normals", "WEIGHTED_NORMAL")

        by_mat = defaultdict(list)
        for ob in list(bpy.context.scene.objects):
            if ob.type != "MESH":
                continue
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            for mod in list(ob.modifiers):
                bpy.ops.object.modifier_apply(modifier=mod.name)
            mname = ob.data.materials[0].name if ob.data.materials else "Default"
            by_mat[mname].append(ob)

        objects = []
        for mname, group in by_mat.items():
            for g in group:
                if not g.data.uv_layers:
                    g.data.uv_layers.new(name="UVMap")
                else:
                    g.data.uv_layers[0].name = "UVMap"
            bpy.ops.object.select_all(action="DESELECT")
            for g in group:
                g.select_set(True)
            bpy.context.view_layer.objects.active = group[0]
            if len(group) > 1:
                bpy.ops.object.join()
            joined = bpy.context.view_layer.objects.active
            joined.name = f"{self.name}_{mname.replace('Mat_', '')}"
            objects.append(joined)

        tris = sum(len(p.vertices) - 2 for ob in objects for p in ob.data.polygons)
        mats_used = sorted({m.name for ob in objects for m in ob.data.materials if m})
        unknown = [m for m in mats_used if m not in ALLOWED_GODOT_MATS]
        assert not unknown, f"{self.name} unmapped materials: {unknown}"
        assert tris <= max_tris, f"{self.name} tris={tris} > {max_tris}"
        print(f"[BUILD] {self.name}: meshes={len(objects)} tris={tris} mats={mats_used}")

        out_glb = (OUT_MODELS if EXPORT else OUT_REVIEW) / f"{self.name}.glb"
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(
            filepath=str(out_glb),
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_normals=True,
            export_attributes=True,
            export_image_format="NONE",
        )


def build_shop_blacksmith():
    b = TownShopBuilder("shop_blacksmith", seed=3001)
    # 5.20m wide x 3.60m deep x 4.06m ridge height — smoky dark clay hearth-brick interior + 2 compact granite steps!
    b.add_shop_shell(half_w=2.60, half_d=1.80, eave_h=2.52, peak_h=4.06, cols=20, floor_kind="smithy", n_steps=2)
    fl = 0.34

    # 1. Arched Brick-and-Stone Blacksmith Hearth Forge + Stepped Pyramidal Masonry Chimney Hood (fx=-1.56, fy=+0.42)
    fx, fy = -1.56, 0.42
    # Lower dressed masonry hearth pedestal (3 courses of crisp pixel stone blocks!)
    b.box_stone(fx, fy + 0.04, fl + 0.30, 1.38, 1.04, 0.60, tile_world=True)
    b.add_stone_courses(fx - 0.68, fx + 0.68, fy - 0.48, -1, fl, 0.20, 3, 4, depth=0.12)
    # Thick dressed stone hearth shelf slab
    b.box_stone(fx - 0.36, fy - 0.08, fl + 0.64, 0.74, 1.24, 0.095)
    b.box_stone(fx + 0.36, fy - 0.08, fl + 0.64, 0.74, 1.24, 0.095)
    # Left/right/back soot-brick firebox cheeks
    b.box_uv(b.atlas, fx - 0.52, fy + 0.06, fl + 1.04, 0.30, 0.94, 0.72, UV_HEARTH_BRICK)
    b.box_uv(b.atlas, fx + 0.52, fy + 0.06, fl + 1.04, 0.30, 0.94, 0.72, UV_HEARTH_BRICK)
    b.box_uv(b.atlas, fx,        fy + 0.44, fl + 1.04, 0.80, 0.22, 0.72, UV_HEARTH_BRICK)
    # Real 7-voussoir curved stone arch over the glowing firebox mouth (matching shop_blacksmith_ref.png!)
    arch_r = 0.44
    arch_cz = fl + 0.96
    for k in range(7):
        ang = radians(162.0 - k * 24.0)
        vx = fx + cos(ang) * arch_r
        vz = arch_cz + sin(ang) * (arch_r * 0.82)
        b.box_uv(b.atlas, vx, fy - 0.44, vz, 0.18, 0.20, 0.16, UV_HEARTH_BRICK, rot_deg=(0.0, -(90.0 - (162.0 - k * 24.0)), 0.0))
    # Blazing heaped pixel charcoal & molten glowing ember mound (Mat_TownAtlasEmit -> UV_FORGE_EMBERS!)
    b.box_uv(b.atlas_emit, fx, fy - 0.16, fl + 0.76, 0.74, 0.56, 0.15, UV_FORGE_EMBERS)
    b.box_uv(b.atlas_emit, fx - 0.08, fy - 0.20, fl + 0.87, 0.48, 0.38, 0.13, UV_FORGE_EMBERS)
    b.box_uv(b.atlas_emit, fx + 0.14, fy - 0.12, fl + 0.85, 0.34, 0.30, 0.11, UV_FORGE_EMBERS)
    # Glowing red-hot iron billet poking out of coals + forged tongs on hearth ledge
    b.box_uv(b.atlas_emit, fx + 0.08, fy - 0.44, fl + 0.74, 0.06, 0.42, 0.045, UV_FORGE_EMBERS, rot_deg=(6, 0, -14))
    b.box_uv(b.atlas,      fx + 0.15, fy - 0.62, fl + 0.71, 0.045, 0.34, 0.035, UV_STEEL_BODY, rot_deg=(0, 0, -14))
    # 4-tier stepped pyramidal stone masonry chimney hood rising cleanly into roof!
    for tier_z, tw, td, th in [
        (fl + 1.44, 1.38, 1.00, 0.22),
        (fl + 1.66, 1.16, 0.86, 0.22),
        (fl + 1.88, 0.94, 0.74, 0.24),
        (fl + 2.24, 0.72, 0.62, 0.52),
    ]:
        b.box_stone(fx, fy + 0.08, tier_z, tw, td, th, tile_world=True)

    # Low wooden coal crate packed with black charcoal lumps right beside forge (x=-1.68, y=-0.82)
    cx_b, cy_b = -1.68, -0.82
    b.box_uv(b.atlas, cx_b, cy_b, fl + 0.18, 0.66, 0.52, 0.36, UV_STAVED_WOOD)
    b.box(b.trim, cx_b, cy_b, fl + 0.36, 0.70, 0.56, 0.045, 0.006)
    for k_c, (dx, dy, dz, sx_c, sy_c, sz_c) in enumerate([
        (-0.15, -0.07, 0.39, 0.21, 0.19, 0.14),
        ( 0.10, -0.05, 0.40, 0.23, 0.20, 0.16),
        (-0.02,  0.09, 0.41, 0.24, 0.19, 0.14),
        ( 0.16,  0.08, 0.38, 0.17, 0.17, 0.12),
    ]):
        b.box_uv(b.atlas, cx_b + dx, cy_b + dy, fl + dz, sx_c, sy_c, sz_c, UV_CLOTH_CHARCOAL, rot_deg=(12 * k_c, -9 * k_c, 27 * k_c))

    # 2. Classic Chinese Wooden Pull-Box Bellows (风箱, x=-0.46, y=+0.34)
    bx, by = -0.46, 0.34
    for dx in (-0.30, 0.30):
        for dy in (-0.18, 0.18):
            b.box(b.wood, bx + dx, by + dy, fl + 0.28, 0.065, 0.065, 0.56, 0.006)
    b.box_uv(b.atlas, bx, by, fl + 0.72, 0.78, 0.44, 0.46, UV_STAVED_WOOD)
    b.box(b.trim, bx + 0.48, by, fl + 0.74, 0.30, 0.05, 0.05, 0.005)
    b.box(b.trim, bx + 0.62, by, fl + 0.74, 0.06, 0.24, 0.06, 0.005)
    b.box_uv(b.atlas, bx - 0.48, by + 0.04, fl + 0.66, 0.32, 0.09, 0.09, UV_STEEL_BODY)

    # 3. Gnarly Flared-Root Old Tree Stump Anvil Block (Mat_CamphorBark!) + Forged Steel Horn Anvil & Hammer!
    ax, ay = -0.22, -0.70
    # Sculpted gnarled organic bark stump with 6 bulging flared root buttresses gripping the stone floor!
    stump_rings = []
    for t, r_base, z_off in [(0.0, 0.38, 0.0), (0.28, 0.31, 0.18), (0.68, 0.28, 0.44), (1.0, 0.29, 0.62)]:
        ring = []
        for k in range(18):
            ang = 2.0 * pi * k / 18.0
            root_lobe = (1.0 - t) ** 1.6 * (0.095 * max(0.0, cos(6.0 * ang))) + 0.015 * sin(3.0 * ang + t * 2.0)
            rad = r_base + root_lobe
            ring.append((ax + cos(ang) * rad, ay + sin(ang) * rad, fl + z_off))
        stump_rings.append(ring)
    b.loft(b.wood, stump_rings, cap_ends=False)
    # Warm pale cut-wood top disk of the stump
    b.cyl_z(b.trim, ax, ay, fl + 0.60, fl + 0.625, 0.285, 0.285, segs=16)

    # Forged hammered steel horn anvil + hammer (Mat_TownAtlas -> UV_STEEL_BODY & UV_STEEL_BLADE!)
    az = fl + 0.625
    b.box_uv(b.atlas, ax, ay, az + 0.05, 0.46, 0.27, 0.10, UV_STEEL_BODY)
    b.box_uv(b.atlas, ax, ay, az + 0.15, 0.30, 0.18, 0.12, UV_STEEL_BODY)
    b.box_uv(b.atlas, ax + 0.03, ay, az + 0.28, 0.58, 0.23, 0.15, UV_STEEL_BODY, top_uv=UV_STEEL_BLADE)
    # Tapered steel beak horn pointing left toward forge
    b.box_uv(b.atlas, ax - 0.34, ay, az + 0.30, 0.28, 0.14, 0.10, UV_STEEL_BLADE, rot_deg=(0, 8, 0))
    b.box_uv(b.atlas, ax - 0.49, ay, az + 0.31, 0.14, 0.07, 0.055, UV_STEEL_BLADE, rot_deg=(0, 10, 0))
    # Blacksmith hammer resting atop anvil
    b.box_uv(b.atlas, ax + 0.13, ay - 0.02, az + 0.39, 0.36, 0.036, 0.036, UV_STAVED_WOOD, rot_deg=(0, 0, -28))
    b.box_uv(b.atlas, ax - 0.02, ay + 0.05, az + 0.40, 0.085, 0.155, 0.085, UV_STEEL_BLADE, rot_deg=(0, 0, -28))

    # 4. Crisp Staved Wooden Quenching Water Tub with Riveted Iron Hoops (x=+0.62, y=-0.88)
    tx, ty = 0.62, -0.88
    b.cyl_z_uv(b.atlas, tx, ty, fl, fl + 0.50, 0.26, 0.295, UV_STAVED_WOOD, segs=14, u_wraps=2)
    b.cyl_z_uv(b.atlas, tx, ty, fl + 0.11, fl + 0.17, 0.276, 0.282, UV_IRON_HOOP, segs=14, u_wraps=2)
    b.cyl_z_uv(b.atlas, tx, ty, fl + 0.35, fl + 0.41, 0.292, 0.298, UV_IRON_HOOP, segs=14, u_wraps=2)
    b.cyl_z(b.celadon, tx, ty, fl + 0.445, fl + 0.46, 0.255, 0.260, segs=12)

    # 5. Right-Bay Dark Cedar Weapon & Farm-Tool Rack with Gleaming Forged-Steel Blades (rx=+1.42, ry=+0.02)
    rx, ry = 1.42, 0.02
    for dx in (-0.74, 0.74):
        b.box(b.wood, rx + dx, ry, fl + 0.68, 0.09, 0.09, 1.36, 0.008)
        b.box(b.wood, rx + dx, ry, fl + 0.04, 0.12, 0.48, 0.08, 0.008)
    for zh in (0.14, 0.68, 1.22):
        b.box(b.wood, rx, ry, fl + zh, 1.56, 0.075, 0.075, 0.006)
    # 3 iron spears (长枪) with red tassels & gleaming pixel-steel spearheads!
    for i in range(3):
        sx = rx - 0.54 + i * 0.22
        b.cyl_z(b.trim, sx, ry - 0.06, fl + 0.06, fl + 1.34, 0.024, 0.022, 8)
        b.cyl_z(b.cloth_red, sx, ry - 0.06, fl + 1.24, fl + 1.35, 0.044, 0.026, 8)
        b.box_uv(b.atlas, sx, ry - 0.06, fl + 1.48, 0.095, 0.028, 0.26, UV_STEEL_BLADE)
        b.box_uv(b.atlas, sx, ry - 0.06, fl + 1.66, 0.055, 0.020, 0.14, UV_STEEL_BLADE)
    # 2 broadswords (朴刀) with gleaming steel edge highlight!
    for sx in (rx + 0.12, rx + 0.34):
        b.box_uv(b.atlas, sx, ry - 0.07, fl + 0.78, 0.11, 0.024, 0.78, UV_STEEL_BLADE)
        b.box_uv(b.atlas, sx, ry - 0.07, fl + 1.19, 0.20, 0.034, 0.038, UV_IRON_HOOP)
        b.cyl_z(b.wood, sx, ry - 0.07, fl + 1.21, fl + 1.44, 0.024, 0.024, 8)
    # 2 curved village sickles / hoe on far right
    for sx in (rx + 0.56, rx + 0.66):
        b.cyl_z(b.trim, sx, ry - 0.06, fl + 0.08, fl + 1.26, 0.024, 0.022, 8)
        b.box_uv(b.atlas, sx - 0.09, ry - 0.06, fl + 1.28, 0.27, 0.028, 0.08, UV_STEEL_BLADE, rot_deg=(0, 0, 18))

    b.finalize_and_export(max_tris=38000)


def build_shop_general():
    b = TownShopBuilder("shop_general", seed=3002)
    # 4.80m wide x 3.60m deep x 3.90m ridge height — deep antique cedar floorboards + 1 compact chiseled granite threshold slab!
    b.add_shop_shell(half_w=2.40, half_d=1.80, eave_h=2.44, peak_h=3.90, cols=19, floor_kind="wood", n_steps=1)
    fl = 0.34

    # 1. Carved Blank Cedar Horizontal Shop Signboard Plaque (1:1 UV -> UV_SIGNBOARD with brass rivets!)
    b.box_uv(b.atlas, 0.0, -1.78, 2.19, 1.82, 0.09, 0.36, UV_STAVED_WOOD, front_uv=UV_SIGNBOARD)
    for sx in (-0.62, 0.62):
        b.box_uv(b.atlas, sx, -1.78, 2.40, 0.035, 0.035, 0.12, UV_IRON_HOOP)

    # 2. Panelled Wooden Shopfront Counter (staved pixel front panels + warm cedar countertop!)
    cx, cy = -0.44, -0.84
    b.box_uv(b.atlas, cx, cy, fl + 0.38, 2.48, 0.66, 0.76, UV_STAVED_WOOD)
    b.box(b.trim, cx, cy - 0.02, fl + 0.79, 2.60, 0.76, 0.075, 0.010)
    for k in range(5):
        px = cx - 1.08 + k * 0.54
        b.box(b.trim, px, cy - 0.34, fl + 0.38, 0.065, 0.04, 0.68, 0.005)
    top_z = fl + 0.83

    # Embroidered Ochre Counter Runner with Fret Border & Dangling Pixel Fringe (1:1 UV -> UV_RUNNER_FRINGE!)
    b.box_uv(b.atlas, cx - 0.80, cy - 0.38, fl + 0.52, 0.60, 0.036, 0.58, UV_RUNNER_FRINGE, front_uv=UV_RUNNER_FRINGE)
    b.box_uv(b.atlas, cx - 0.80, cy - 0.16, top_z + 0.015, 0.60, 0.44, 0.03, UV_RUNNER_FRINGE, top_uv=UV_RUNNER_FRINGE)

    # 9 Rolled & Stacked Dyed Cloth Bolts with 16-bit Pixel Patterns + Concentric Rolled Spiral End-Caps!!
    bolt_specs = [
        # Left 3 bolts facing forward -> concentric pixel spirals face the player!!
        (UV_CLOTH_INDIGO,   UV_SPIRAL_INDIGO,  Vector((cx - 0.96, cy - 0.12, top_z + 0.15)), Vector((cx - 0.96, cy + 0.26, top_z + 0.15)), 0.135),
        (UV_CLOTH_CRIMSON,  UV_SPIRAL_CRIMSON, Vector((cx - 0.69, cy - 0.12, top_z + 0.15)), Vector((cx - 0.69, cy + 0.26, top_z + 0.15)), 0.135),
        (UV_CLOTH_FLAX,     UV_SPIRAL_FLAX,    Vector((cx - 0.42, cy - 0.12, top_z + 0.15)), Vector((cx - 0.42, cy + 0.26, top_z + 0.15)), 0.130),
        # Center horizontal folded stacks (terracotta damask + warm flax linen stripe)
        (UV_CLOTH_TERRA,    UV_SPIRAL_CRIMSON, Vector((cx - 0.18, cy + 0.02, top_z + 0.095)), Vector((cx + 0.36, cy + 0.02, top_z + 0.095)), 0.098),
        (UV_CLOTH_FLAX,     UV_SPIRAL_FLAX,    Vector((cx - 0.16, cy + 0.02, top_z + 0.260)), Vector((cx + 0.34, cy + 0.02, top_z + 0.260)), 0.098),
        # Right horizontal stacked bolts (celadon scroll, charcoal stripe, flax, crimson brocade)
        (UV_CLOTH_CELADON,  UV_SPIRAL_CELADON, Vector((cx + 0.46, cy + 0.04, top_z + 0.10)), Vector((cx + 1.14, cy + 0.04, top_z + 0.10)), 0.102),
        (UV_CLOTH_CHARCOAL, UV_SPIRAL_INDIGO,  Vector((cx + 0.48, cy - 0.15, top_z + 0.10)), Vector((cx + 1.12, cy - 0.15, top_z + 0.10)), 0.098),
        (UV_CLOTH_FLAX,     UV_SPIRAL_FLAX,    Vector((cx + 0.50, cy - 0.05, top_z + 0.265)), Vector((cx + 1.10, cy - 0.05, top_z + 0.265)), 0.098),
        (UV_CLOTH_CRIMSON,  UV_SPIRAL_CRIMSON, Vector((cx + 0.52, cy + 0.13, top_z + 0.265)), Vector((cx + 1.08, cy + 0.13, top_z + 0.265)), 0.098),
    ]
    for s_uv, c_uv, p0, p1, rad in bolt_specs:
        b.cyl_axis_uv(b.atlas, p0, p1, rad, rad, side_uv=s_uv, cap_uv=c_uv, segs=12)

    # 3. Stepped Wooden Back Shelf with Braided Wicker Baskets & Blue-and-White (青花瓷) Porcelain Jars!
    sx, sy = -0.48, 0.34
    for dx in (-1.08, 0.0, 1.08):
        b.box(b.wood, sx + dx, sy, fl + 0.56, 0.085, 0.44, 1.12, 0.008)
    for zh in (0.56, 1.08):
        b.box(b.wood, sx, sy, fl + zh, 2.30, 0.48, 0.072, 0.008)
    sh_z = fl + 1.12
    for bx_w in (sx - 0.80, sx - 0.34):
        b.cyl_z_uv(b.atlas, bx_w, sy, sh_z, sh_z + 0.28, 0.18, 0.215, UV_WICKER_BASKET, segs=12, u_wraps=2)
        b.cyl_z_uv(b.atlas, bx_w, sy, sh_z + 0.27, sh_z + 0.34, 0.22, 0.17, UV_WICKER_BASKET, segs=12, u_wraps=2)
    for jx, jr in [(sx + 0.22, 0.15), (sx + 0.56, 0.165), (sx + 0.88, 0.15)]:
        b.vessel_uv(
            b.atlas, (jx, sy, sh_z),
            [(0.01, 0.0), (0.65 * jr, 0.0), (jr, 0.95 * jr), (0.62 * jr, 1.75 * jr), (0.72 * jr, 2.0 * jr), (0.01, 2.0 * jr)],
            UV_QINGHUA_JAR, segs=12,
        )

    # Front-porch woven wicker dry-goods basket + stout Blue-and-White (青花瓷) Porcelain Jar!
    b.cyl_z_uv(b.atlas, 1.56, -0.18, fl, fl + 0.36, 0.22, 0.265, UV_WICKER_BASKET, segs=12, u_wraps=2)
    b.cyl_z_uv(b.atlas, 1.56, -0.18, fl + 0.35, fl + 0.42, 0.27, 0.21, UV_WICKER_BASKET, segs=12, u_wraps=2)
    b.vessel_uv(
        b.atlas, (-1.94, -1.04, fl),
        [(0.01, 0.0), (0.14, 0.0), (0.23, 0.24), (0.13, 0.45), (0.165, 0.52), (0.01, 0.52)],
        UV_QINGHUA_JAR, segs=14,
    )

    # 4. 4 Patterned Hanging Dyed Fabric Banners on Right-Bay Display Rack (1:1 UV -> UV_BANNER_0..3!)
    b.box(b.wood, 1.38, -0.16, fl + 1.52, 1.24, 0.06, 0.06, 0.005)
    for dx in (-0.58, 0.58):
        b.box(b.wood, 1.38 + dx, -0.16, fl + 0.76, 0.065, 0.065, 1.52, 0.006)
    for i, buv in enumerate([UV_BANNER_0, UV_BANNER_1, UV_BANNER_2, UV_BANNER_3]):
        fx = 0.96 + i * 0.28
        b.box_uv(b.atlas, fx, -0.18, fl + 1.12, 0.24, 0.032, 0.74, buv, front_uv=buv)

    # 5. Staved Wooden Umbrella Barrel (with Riveted Iron Hoops) + 3 Pleated Bamboo-Ribbed Oiled-Paper Umbrellas!
    ux, uy = 1.36, -0.94
    b.cyl_z_uv(b.atlas, ux, uy, fl, fl + 0.52, 0.25, 0.295, UV_STAVED_WOOD, segs=14, u_wraps=2)
    b.cyl_z_uv(b.atlas, ux, uy, fl + 0.13, fl + 0.19, 0.266, 0.272, UV_IRON_HOOP, segs=14, u_wraps=2)
    b.cyl_z_uv(b.atlas, ux, uy, fl + 0.35, fl + 0.41, 0.286, 0.292, UV_IRON_HOOP, segs=14, u_wraps=2)
    for (u_uv, dx, dy, tx, ty) in [
        (UV_UMB_TERRA,  -0.10, -0.02, -0.26, -0.10),
        (UV_UMB_IVORY,   0.00,  0.04,  0.02,  0.14),
        (UV_UMB_INDIGO,  0.10, -0.02,  0.26, -0.06),
    ]:
        p_bot = Vector((ux + dx * 0.4, uy + dy * 0.4, fl + 0.26))
        p_top = Vector((ux + tx,       uy + ty,       fl + 1.18))
        p_tip = Vector((ux + tx * 1.18, uy + ty * 1.18, fl + 1.36))
        b.cyl_axis_uv(b.atlas, p_bot, p_top, 0.046, 0.098, side_uv=u_uv, segs=12)
        b.cyl_axis_uv(b.atlas, p_top, p_tip, 0.018, 0.014, side_uv=UV_STAVED_WOOD, segs=8)

    b.finalize_and_export(max_tris=38000)


def build_town_parapet(lantern_side: int = 1):
    """lantern_side: 1 -> right pier (+1.42, town_parapet), -1 -> left pier (-1.42, town_parapet_left), 0 -> middle (town_parapet_mid)."""
    name = "town_parapet" if lantern_side == 1 else ("town_parapet_left" if lantern_side == -1 else "town_parapet_mid")
    b = TownShopBuilder(name, seed=3003 if lantern_side == 1 else (3005 if lantern_side == -1 else 3004))

    # Buried stone skirt z = -0.55..0.0 -> zero slope gaps!
    b.box_stone(0.0, 0.0, -0.275, 3.16, 0.68, 0.55, tile_world=True)

    # Low 2-course dressed pixel stone planter curb (height=0.46m, depth=0.68m — matching town_parapet_ref!)
    b.box_stone(0.0, 0.0, 0.22, 2.74, 0.62, 0.44, tile_world=True)
    b.add_stone_courses(-1.26, 1.26, -0.32, -1, 0.0, 0.22, 2, 6, depth=0.10)
    b.add_stone_courses(-1.26, 1.26,  0.32,  1, 0.0, 0.22, 2, 6, depth=0.10)
    # Crisp dressed stone coping lip blocks along front & back of planter wall
    for k in range(4):
        cx_c = -0.945 + k * 0.63
        b.box_stone(cx_c, -0.31, 0.455, 0.615, 0.14, 0.058)
        b.box_stone(cx_c,  0.31, 0.455, 0.615, 0.14, 0.058)

    # Left & right sturdy square dressed pixel stone piers (x = ±1.42, height 0.86m)
    for sx in (-1.42, 1.42):
        for r in range(2):
            b.box_stone(sx, 0.0, 0.11 + r * 0.22, 0.44, 0.72, 0.212)
        if lantern_side != 0 and (sx * lantern_side) > 0.0:
            # Carved Double-Spiral Cloud-Scroll Relief Block (如意双卷云纹, matching town_parapet_ref.png!)
            b.box_uv(b.atlas, sx, 0.0, 0.64, 0.40, 0.64, 0.40, UV_CLOUD_RELIEF, front_uv=UV_CLOUD_RELIEF)
        else:
            b.box_stone(sx, 0.0, 0.64, 0.38, 0.64, 0.40)
        b.box_stone(sx, 0.0, 0.858, 0.45, 0.71, 0.068)

    # Waist-low dark cedar railing on front edge of planter (strictly <=0.86m -> ZERO 23° boot occlusion!)
    ry = -0.26
    b.box(b.wood, 0.0, ry, 0.79, 2.56, 0.09, 0.085, 0.008)
    b.box(b.wood, 0.0, ry, 0.54, 2.56, 0.075, 0.065, 0.008)
    b.box(b.wood, 0.0, ry, 0.66, 0.12, 0.11, 0.42, 0.008)
    for bx in (-1.00, -0.68, -0.36, 0.36, 0.68, 1.00):
        b.box(b.wood, bx, ry, 0.66, 0.068, 0.065, 0.36, 0.006)

    # Recessed dark soil bed inside planter (y in [-0.18..+0.24])
    b.box(b.dark_clay, 0.0, 0.04, 0.44, 2.40, 0.44, 0.05, 0.004)

    # Lush 16-Bit Pixel Bush + 5-Petal White Daisy Alpha-Cutout Sprig Cards (ZERO pointy origami triangles!!)
    rng = Random(7711 if lantern_side == 1 else (7733 if lantern_side == -1 else 7722))
    # Two full overlapping bush banks (left bay x in [-1.12..-0.18], right bay x in [+0.18..+1.12])
    card_specs = [
        # Front-facing upright lush main cards (peeking cleanly 18-24cm above the 0.86m cedar rail with bright daisies!)
        (-0.92, -0.02, 0.46, 0.66, 0.62,  -8, 10, False),
        (-0.56,  0.04, 0.47, 0.72, 0.68,   6,  8, True),
        (-0.26,  0.00, 0.46, 0.58, 0.58, -12, 11, False),
        ( 0.26,  0.00, 0.46, 0.58, 0.58,  10, 10, True),
        ( 0.58,  0.04, 0.47, 0.72, 0.68,  -6,  8, False),
        ( 0.92, -0.02, 0.46, 0.66, 0.62,   9, 10, True),
        # Back-row fuller depth cards (creates rich 3D pixel bush volume from ALL camera angles!)
        (-0.74,  0.14, 0.47, 0.70, 0.64,  14, -8, True),
        (-0.38,  0.15, 0.46, 0.62, 0.60, -14, -8, False),
        ( 0.40,  0.15, 0.46, 0.62, 0.60,  14, -8, True),
        ( 0.74,  0.14, 0.47, 0.70, 0.64, -14, -8, False),
        # Angled cross-fill cards so side/overhead flight views ALSO show seamless round foliage!
        (-0.76,  0.06, 0.46, 0.52, 0.56,  58,  6, False),
        (-0.40,  0.07, 0.46, 0.50, 0.54, -56,  6, True),
        ( 0.42,  0.07, 0.46, 0.50, 0.54,  56,  6, False),
        ( 0.76,  0.06, 0.46, 0.52, 0.56, -58,  6, True),
    ]
    for cx_s, cy_s, zb, wid, hgt, yw, tl, flp in card_specs:
        b.add_shrub_card(
            cx_s + rng.uniform(-0.02, 0.02),
            cy_s + rng.uniform(-0.015, 0.015),
            zb,
            wid * rng.uniform(0.95, 1.06),
            hgt * rng.uniform(0.94, 1.06),
            yaw_deg=yw + rng.uniform(-5, 5),
            tilt_deg=tl,
            flip_u=flp,
        )

    # Integrated Carved Stone Street Lantern on specified end pier (1:1 match to town_parapet_ref.png!)
    if lantern_side != 0:
        lx = 1.42 * lantern_side
        # Carved stepped lantern pedestal + tapered stone shaft + lotus collar
        b.box_stone(lx, 0.0, 0.94, 0.35, 0.35, 0.11)
        b.box_stone(lx, 0.0, 1.11, 0.25, 0.25, 0.24)
        b.box_stone(lx, 0.0, 1.26, 0.38, 0.38, 0.072)
        # Real 3x3 Glowing Wooden-Lattice Lantern Firebox (Mat_TownAtlasEmit -> UV_LANTERN_LATTICE!)
        b.box_uv(b.atlas_emit, lx, 0.0, 1.43, 0.27, 0.27, 0.28, UV_LANTERN_LATTICE, front_uv=UV_LANTERN_LATTICE)
        # 4 slim stone corner frame mullions anchoring the lantern roof
        for dx in (-0.145, 0.145):
            for dy in (-0.145, 0.145):
                b.box_stone(lx + dx, dy, 1.43, 0.045, 0.045, 0.30)
        # Curved 4-Hipped Traditional Chinese Miniature Tiled Pavilion Roof + Finial Orb (total height ~1.98m!)
        b.add_mini_tiled_pavilion_roof(lx, 0.0, z_eave=1.58, half_span=0.41, peak_rise=0.29)

    b.finalize_and_export(max_tris=18000)


if __name__ == "__main__":
    build_shop_blacksmith()
    build_shop_general()
    if "--architecture-only" not in sys.argv:
        for side in (1,-1,0):
            build_town_parapet(lantern_side=side)
    print("ALL_TOWN_V2_STEP2_ASSETS_BUILT_OK")
