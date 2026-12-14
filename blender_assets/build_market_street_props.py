"""Companion rustic Chinese ancient-town market street props built with the exact
weathered cedar, stone footing, hemp cord, pottery, and clay-tile craftsmanship of
`build_market_stalls.py` and `build_mortal_market_from_triview.py`!

Exports 5 lightweight, zero-noise, studio-verified props:
  1. market_tea_table.glb     (outdoor square cedar tea table + 2 benches + teapot + 3 celadon cups)
  2. market_notice_board.glb  (village wooden notice board with pitched grey clay tile cap & 3 pinned paper sheets)
  3. market_fence.glb         (0.86m low foreground cedar post-and-rail market edge fence)
  4. market_lantern_post.glb  (2.88m tall village cedar lantern pole with knee-braced arm + ribbed cream lantern)
  5. market_handcart.glb      (rustic two-wheeled spoked wooden market handcart loaded with burlap sacks & basket)

Usage:
  Studio preview sheet:
      blender --background --python blender_assets/build_market_street_props.py
  Clean game GLB export:
      blender --background --python blender_assets/build_market_street_props.py -- --game-export
"""

from math import cos, pi, sin, tau
from pathlib import Path
import sys

import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))
import build_market_stalls as MS
import build_mortal_market_from_triview as MM


ROOT = SCRIPT_DIR.parent
MODELS_DIR = ROOT / "assets" / "models"
REVIEW_DIR = ROOT / "blender_assets" / "market_review"


def consolidate_prop(name):
    """Apply all modifiers & join mesh objects cleanly per material (allows 1..12 materials for compact props)."""
    by_mat = {}
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            continue
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        for mod in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        mname = o.data.materials[0].name if o.data.materials else "Default"
        by_mat.setdefault(mname, []).append(o)
    out = []
    for mname, group in by_mat.items():
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = group[0]
        for o in group:
            o.select_set(True)
        if len(group) > 1:
            bpy.ops.object.join()
        joined = bpy.context.view_layer.objects.active
        joined.name = f"{name}_{mname}"
        out.append(joined)
    return out


def export_prop(name, game_export, target, review_scale):
    objs = consolidate_prop(name)
    out_dir = MODELS_DIR if game_export else REVIEW_DIR
    out_dir.mkdir(parents=True, exist_ok=True)
    out_glb = out_dir / f"{name}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_normals=True,
        export_attributes=True,
    )
    tris = sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)
    print(f"BUILT PROP {name} ({'GAME' if game_export else 'REVIEW'}): meshes={len(objs)} | tris={tris} | {out_glb.stat().st_size/1024:.1f} KB", flush=True)
    if not game_export:
        # Single crisp 3/4 studio preview render per prop for quick visual verification!
        scene = bpy.context.scene
        scene.render.engine = "BLENDER_EEVEE"
        scene.view_settings.view_transform = "AgX"
        scene.render.resolution_x, scene.render.resolution_y = 960, 720
        scene.render.resolution_percentage = 100
        scene.world = bpy.data.worlds.new("WarmStudio")
        scene.world.use_nodes = True
        scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.76, 0.78, 0.86, 1.0)
        scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.45
        bpy.ops.mesh.primitive_plane_add(size=100, location=(0, 0, 0.0))
        bpy.context.object.data.materials.append(MS.material("WarmLimestone", (0.56, 0.48, 0.37)))
        for label, pos, power, sz, col in (
            ("KeySun",  (-3.5, -5.0, 6.2), 760, 4.5, (1.00, 0.88, 0.73)),
            ("OpenSky", ( 4.0, -3.0, 3.8), 350, 4.5, (0.81, 0.89, 1.00)),
            ("RimBack", ( 0.4,  4.8, 5.2), 540, 4.8, (1.00, 0.91, 0.79)),
        ):
            ld = bpy.data.lights.new(label, "AREA")
            ld.energy, ld.size, ld.color = power, sz, col
            lo = bpy.data.objects.new(label, ld)
            scene.collection.objects.link(lo)
            lo.location = pos
            lo.rotation_euler = (target - lo.location).to_track_quat("-Z", "Y").to_euler()
        cd = bpy.data.cameras.new("PropCam")
        cd.type = "ORTHO"
        cd.ortho_scale = review_scale
        cam = bpy.data.objects.new("PropCam", cd)
        scene.collection.objects.link(cam)
        scene.camera = cam
        cam.location = (4.2, -6.8, target.z + 2.8)
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(REVIEW_DIR / f"{name}_preview.png")
        bpy.ops.render.render(write_still=True)


# =========================================================================
# 1. OUTDOOR RUSTIC TEA TABLE + TWO BENCHES + TEAPOT & CUPS
# =========================================================================
def build_tea_table(game_export=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wood  = MM.flat_or_pbr("Mat_DarkCedar", "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    clay  = MS.material("Mat_Stall_DarkClay", (0.14, 0.082, 0.046), 0.78)
    glaze = MS.material("Mat_Stall_Celadon",  (0.32, 0.41,  0.28),  0.52)

    # Sturdy mortised square cedar table (0.88m x 0.88m x 0.74m)
    for i in range(4):
        MS.box("TablePlank", (0.0, -0.33 + i * 0.22, 0.715), (0.90, 0.212, 0.052), wood, 0.008, grain_axis=0)
    for sx in (-0.36, 0.36):
        for sy in (-0.36, 0.36):
            MS.box("TableLeg", (sx, sy, 0.345), (0.082, 0.082, 0.69), wood, 0.008)
    for sy in (-0.36, 0.36):
        MS.box("TableApronX", (0.0, sy, 0.62), (0.72, 0.045, 0.095), wood, 0.006, grain_axis=0)
        MS.box("TableStretcherX", (0.0, sy, 0.16), (0.72, 0.045, 0.055), wood, 0.005, grain_axis=0)
    for sx in (-0.36, 0.36):
        MS.box("TableApronY", (sx, 0.0, 0.62), (0.045, 0.72, 0.095), wood, 0.006, grain_axis=1)
        MS.box("TableStretcherY", (sx, 0.0, 0.16), (0.045, 0.72, 0.055), wood, 0.005, grain_axis=1)

    # Twin matching low rustic cedar benches flanking left & right (-X, +X)
    for bx in (-0.72, 0.72):
        MS.box("BenchSeat", (bx, 0.0, 0.445), (0.28, 0.82, 0.048), wood, 0.008, grain_axis=1)
        for sy in (-0.30, 0.30):
            MS.beam((bx - 0.09, sy, 0.0), (bx - 0.07, sy, 0.43), 0.052, wood)
            MS.beam((bx + 0.09, sy, 0.0), (bx + 0.07, sy, 0.43), 0.052, wood)
            MS.box("BenchCross", (bx, sy, 0.15), (0.18, 0.04, 0.045), wood, 0.005, grain_axis=0)
        MS.box("BenchRail", (bx, 0.0, 0.16), (0.045, 0.60, 0.048), wood, 0.005, grain_axis=1)

    # Stoneware teapot + 3 pale celadon tea cups on table top (z = 0.741)
    MS.vessel("TeapotBody", (-0.12, 0.04, 0.741),
              [(0.004, 0.0), (0.068, 0.0), (0.102, 0.055), (0.096, 0.115), (0.058, 0.148),
               (0.062, 0.162), (0.022, 0.182), (0.004, 0.190)], clay, 20)
    MS.cord([(-0.04, 0.04, 0.79), (0.02, 0.04, 0.85), (0.06, 0.04, 0.88)], 0.014, clay, 6)
    MS.cord([(-0.20, 0.04, 0.87), (-0.26, 0.04, 0.84), (-0.25, 0.04, 0.78), (-0.19, 0.04, 0.77)], 0.012, clay, 6)
    for cx, cy in ((0.14, -0.14), (0.18, 0.12), (-0.18, -0.19)):
        MS.vessel("TeaCup", (cx, cy, 0.741),
                  [(0.004, 0.001), (0.026, 0.001), (0.042, 0.022), (0.048, 0.050),
                   (0.043, 0.051), (0.032, 0.026), (0.018, 0.010), (0.004, 0.010)], glaze, 16)

    export_prop("market_tea_table", game_export, Vector((0.0, 0.0, 0.45)), 2.55)


# =========================================================================
# 2. VILLAGE WOODEN NOTICE BOARD (村口木制告示栏)
# =========================================================================
def build_notice_board(game_export=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wood  = MM.flat_or_pbr("Mat_DarkCedar",   "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    stone = MM.flat_or_pbr("Mat_CarvedStone", "carved_stone",  (0.38, 0.36,  0.32),  0.46, game_export)
    tile  = MM.flat_or_pbr("Mat_RoofRidge",   "carved_stone",  (0.135, 0.142, 0.140), 0.40, game_export)
    paper = MS.material("Mat_Stall_Linen",    (0.68, 0.57, 0.39), 0.92)
    pin   = MS.material("Mat_Stall_Iron",     (0.09, 0.08, 0.07), 0.76)

    for sx in (-0.72, 0.72):
        MS.stone_foot(sx, 0.0, stone)
        MS.box("NoticePost", (sx, 0.0, 1.06), (0.12, 0.12, 2.02), wood, 0.010)
        # Front-back stabilizing wood feet braces
        MS.beam((sx, -0.34, 0.02), (sx, 0.0, 0.46), 0.072, wood)
        MS.beam((sx,  0.34, 0.02), (sx, 0.0, 0.46), 0.072, wood)

    # Framed slatted posting board (z = 0.88..1.80)
    MS.box("BoardBacking", (0.0, 0.0, 1.34), (1.36, 0.055, 0.88), wood, 0.006, grain_axis=0)
    for bz in (0.88, 1.80):
        MS.box("BoardHFrame", (0.0, 0.0, bz), (1.56, 0.14, 0.09), wood, 0.010, grain_axis=0)
    # 3 weathered folk notices pinned cleanly on front face (-Y)
    for nx, nz, nw, nh, ang in ((-0.40, 1.38, 0.32, 0.44, 0.04),
                                ( 0.02, 1.34, 0.34, 0.48, -0.02),
                                ( 0.42, 1.36, 0.28, 0.38, 0.03)):
        p = MS.box("NoticePaper", (nx, -0.042, nz), (nw, 0.008, nh), paper, 0.002)
        p.rotation_euler = (0.0, ang, 0.0)
        MS.ellipsoid("PaperPin", (nx, -0.048, nz + nh * 0.42), (0.014, 0.010, 0.014), pin)

    # Small pitched grey clay-tiled rain hood roof (z = 1.96..2.32)
    roof_half_x = 0.98
    eave_y = 0.42
    z_eave, z_ridge = 1.92, 2.26
    slope_len = Vector((0.0, eave_y, z_ridge - z_eave)).length
    for side in (-1.0, 1.0):
        n = Vector((0.0, side * (z_ridge - z_eave), eave_y)).normalized()
        mid = Vector((0.0, side * eave_y * 0.5, (z_ridge + z_eave) * 0.5))
        MS.box("HoodDeck", mid - n * 0.04, (roof_half_x * 1.98, slope_len, 0.045), wood, 0.006, direction=n, grain_axis=0)
        MS.box("HoodTile", mid + n * 0.01, (roof_half_x * 2.02, slope_len + 0.03, 0.045), tile, 0.008, direction=n, grain_axis=0)
        for ri in range(9):
            rx = -roof_half_x + 0.09 + ri * ((roof_half_x * 2.0 - 0.18) / 8.0)
            p_t = Vector((rx, side * 0.03, z_ridge)) + n * 0.042
            p_b = Vector((rx, side * (eave_y + 0.02), z_eave)) + n * 0.042
            MS.sweep([p_t, p_b], [0.042, 0.042], tile, 6, name="HoodRib")
    MS.box("HoodRidge", (0.0, 0.0, z_ridge + 0.09), (roof_half_x * 2.04, 0.14, 0.12), tile, 0.012, grain_axis=0)

    export_prop("market_notice_board", game_export, Vector((0.0, 0.0, 1.15)), 3.10)


# =========================================================================
# 3. LOW FOREGROUND CEDAR MARKET FENCE (0.86m LOW — ZERO CAMERA BLOCK!)
# =========================================================================
def build_fence(game_export=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wood  = MM.flat_or_pbr("Mat_DarkCedar",   "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    stone = MM.flat_or_pbr("Mat_CarvedStone", "carved_stone",  (0.38, 0.36,  0.32),  0.46, game_export)
    rope  = MS.material("Mat_Stall_Hemp", (0.44, 0.29, 0.14), 0.94)

    for px in (-1.05, 0.0, 1.05):
        MS.stone_foot(px, 0.0, stone)
        MS.box("FencePost", (px, 0.0, 0.44), (0.11, 0.11, 0.84), wood, 0.012)
        MS.box("FenceCap",  (px, 0.0, 0.87), (0.13, 0.13, 0.04), wood, 0.008)
        for rz in (0.32, 0.68):
            MS.toroidal_cord((px, 0.0, rz), 0.068, 0.010, rope, 12)
    for rz in (0.32, 0.68):
        MS.box("FenceRail", (0.0, 0.0, rz), (2.28, 0.065, 0.085), wood, 0.008, grain_axis=0)

    export_prop("market_fence", game_export, Vector((0.0, 0.0, 0.45)), 2.80)


# =========================================================================
# 4. VILLAGE TIMBER STREET LANTERN POLE (村镇灯杆)
# =========================================================================
def build_lantern_post(game_export=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wood  = MM.flat_or_pbr("Mat_DarkCedar",   "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    stone = MM.flat_or_pbr("Mat_CarvedStone", "carved_stone",  (0.38, 0.36,  0.32),  0.46, game_export)
    rope  = MS.material("Mat_Stall_Hemp", (0.44, 0.29, 0.14), 0.94)
    iron  = MS.material("Mat_Stall_Iron", (0.09, 0.08, 0.07), 0.78)
    paper = MM.emit_mat("Mat_LanternPaper", (0.95, 0.72, 0.36), strength=1.8)

    MS.stone_foot(0.0, 0.0, stone)
    MS.box("LanternMast", (0.0, 0.0, 1.44), (0.13, 0.13, 2.78), wood, 0.014)
    MS.box("MastTopCap",  (0.0, 0.0, 2.86), (0.18, 0.18, 0.07), wood, 0.012)
    # Cross-arm + diagonal knee brace + hanging warm ribbed cream paper lantern!
    MS.box("LanternArm", (0.26, 0.0, 2.66), (0.76, 0.085, 0.09), wood, 0.010, grain_axis=0)
    MS.beam((0.04, 0.0, 2.24), (0.46, 0.0, 2.64), 0.068, wood)
    for dx in (-0.014, 0.014):
        MS.cord([(0.55 + dx, cos(tau * t / 14.0) * 0.054, 2.66 + sin(tau * t / 14.0) * 0.056)
                 for t in range(15)], 0.009, rope, 6)
    MM.add_ribbed_lantern(0.55, 0.0, 2.08, 2.66, paper, iron, rope)

    export_prop("market_lantern_post", game_export, Vector((0.18, 0.0, 1.45)), 3.60)


# =========================================================================
# 5. TWO-WHEELED RUSTIC WOODEN MARKET HANDCART (古镇木板推车)
# =========================================================================
def build_handcart(game_export=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wood   = MM.flat_or_pbr("Mat_DarkCedar", "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    iron   = MS.material("Mat_Stall_Iron",   (0.10, 0.095, 0.09), 0.68)
    rope   = MS.material("Mat_Stall_Hemp",   (0.44, 0.29, 0.14), 0.94)
    flax   = MS.material("Mat_Stall_Flax", (0.36, 0.26, 0.145), 0.94)
    wicker = MS.material("Mat_Stall_Wicker", (0.33, 0.18, 0.07), 0.90)
    veg    = MS.material("Mat_Stall_BokChoyDark", (0.10, 0.20, 0.075), 0.86)
    squash = MS.material("Mat_Stall_Ochre", (0.44, 0.21, 0.045), 0.80)

    # Slatted wooden cart bed tilted gently back on twin spoked wooden wheels (wheel R = 0.34m!)
    wheel_r = 0.34
    for sy in (-0.48, 0.48):
        # Spoked cart wheel (wooden hub + 8 spokes + upright X-Z wooden felloe + iron tire!)
        MS.vessel("WheelHub", (0.0, sy, wheel_r),
                  [(0.01, -0.07), (0.075, -0.07), (0.075, 0.07), (0.01, 0.07)], wood, 14, direction=(0, 1, 0))
        felloe_r = wheel_r - 0.024
        MS.cord([(cos(tau * t / 24.0) * felloe_r, sy, wheel_r + sin(tau * t / 24.0) * felloe_r)
                 for t in range(25)], 0.028, wood, 8)
        MS.cord([(cos(tau * t / 24.0) * wheel_r, sy, wheel_r + sin(tau * t / 24.0) * wheel_r)
                 for t in range(25)], 0.013, iron, 8)
        for sp in range(8):
            a = sp * (tau / 8.0)
            MS.beam((0.0, sy, wheel_r),
                    (cos(a) * (wheel_r - 0.03), sy, wheel_r + sin(a) * (wheel_r - 0.03)),
                    0.032, wood)
    # Axle + twin long chassis shafts + front rest legs
    MS.beam((0.0, -0.56, wheel_r), (0.0, 0.56, wheel_r), 0.068, wood)
    for sy in (-0.36, 0.36):
        MS.beam((-0.68, sy, 0.44), (1.16, sy, 0.56), 0.068, wood)
        MS.box("CartSupportLeg", (0.58, sy, 0.25), (0.06, 0.06, 0.48), wood, 0.006)
    # Slatted cart bed + low side rails (z ~ 0.52m)
    for i in range(6):
        MS.box("CartBedPlank", (-0.06, -0.32 + i * 0.128, 0.50), (1.22, 0.118, 0.038), wood, 0.005, grain_axis=0)
    for sy in (-0.38, 0.38):
        for px in (-0.58, 0.0, 0.52):
            MS.box("SideStanchion", (px, sy, 0.64), (0.048, 0.048, 0.28), wood, 0.005)
        MS.box("SideRailTop", (-0.03, sy, 0.76), (1.22, 0.042, 0.055), wood, 0.005, grain_axis=0)
    MS.box("BackHeadboard", (-0.62, 0.0, 0.65), (0.048, 0.76, 0.28), wood, 0.006, grain_axis=1)

    # Load: 2 plump cinched burlap grain sacks with hemp neck ties + 1 woven produce basket!
    for sx, sy, sz, yaw_t in ((-0.26, -0.14, 0.64, 0.0), (-0.22, 0.15, 0.66, 0.12)):
        MS.ellipsoid("GrainSack", (sx, sy, sz), (0.27, 0.17, 0.135), flax)
        MS.vessel("SackCinchedNeck", (sx + 0.23, sy, sz + 0.02),
                  [(0.042, 0.0), (0.026, 0.04), (0.058, 0.10), (0.005, 0.10)],
                  flax, 10, direction=(1.0, yaw_t, 0.25))
        MS.cord([(sx + 0.24, sy + cos(tau * t / 12.0) * 0.046, sz + 0.025 + sin(tau * t / 12.0) * 0.046)
                 for t in range(13)], 0.010, rope, 6)
    MS.basket((0.26, 0.02, 0.52), 0.24, 0.16, wicker, rope)
    for vx, vy, vz, pmat in (
        (0.21, -0.06, 0.70, veg),
        (0.32,  0.07, 0.71, squash),
        (0.24,  0.08, 0.69, veg),
        (0.32, -0.06, 0.68, veg),
    ):
        MS.ellipsoid("CartProduce", (vx, vy, vz), (0.078, 0.070, 0.056), pmat)

    export_prop("market_handcart", game_export, Vector((0.12, 0.0, 0.45)), 2.55)


if __name__ == "__main__":
    ge = "--game-export" in sys.argv
    build_tea_table(ge)
    build_notice_board(ge)
    build_fence(ge)
    build_lantern_post(ge)
    build_handcart(ge)
    print("ALL_MARKET_STREET_PROPS_DONE", flush=True)
