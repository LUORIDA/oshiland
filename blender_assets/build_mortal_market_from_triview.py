"""1:1 Faithful Blender 5.2.3 LTS reconstructions of the 4 ChatGPT-designed mortal market
hero structures from `assets/refs/{market_archway,snack_stall,blacksmith_stall,goods_stall}_ref.webp`,
sharing the exact carpentry, dyed-linen, vessel, wicker, and studio-review craftsmanship of
`blender_assets/build_market_stalls.py` + `docs/ART_PIPELINE.md`!

Usage:
  - Studio review renders (front + side + 3/4 preview in blender_assets/market_review/):
      blender --background --python blender_assets/build_mortal_market_from_triview.py
  - Clean lightweight game GLB export (zero packed 2K textures -> binds Godot shared PBR!):
      blender --background --python blender_assets/build_mortal_market_from_triview.py -- --game-export
"""

from math import atan2, cos, exp, pi, sin, tau
from pathlib import Path
from random import Random
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector

# Reuse proven carpentry, dyed-linen, vessel, basket, and clearance-check primitives directly!
SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))
import v2_architecture as arch
import build_market_stalls as MS


ROOT = SCRIPT_DIR.parent
MODELS_DIR = ROOT / "assets" / "models"
REVIEW_DIR = ROOT / "blender_assets" / "market_review"
UP = Vector((0.0, 0.0, 1.0))


def flat_or_pbr(name, prefix, color, normal_str, game_export):
    if game_export:
        return MS.material(name, color, 0.88)
    return MS.pbr(name, prefix, color, normal_str)


def linen_or_flat(name, color, game_export):
    if game_export:
        return MS.material(name, color, 0.94)
    return MS.linen_material(name, color)


def emit_mat(name, color, strength=2.4, roughness=0.72):
    m = MS.material(name, color, roughness)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
    bsdf.inputs["Emission Strength"].default_value = strength
    return m


def add_ribbed_lantern(lx, ly, lz_body_bot, hook_z, paper, dark, rope):
    """Exact same ribbed warm paper lantern silhouette as tea_stall.glb & all 4 ChatGPT turnarounds!"""
    prof = [
        (0.002, 0.01), (0.064, 0.02), (0.098, 0.055), (0.118, 0.115),
        (0.120, 0.195), (0.098, 0.255), (0.064, 0.285), (0.002, 0.295),
    ]
    MS.vessel("Lantern paper shell", (lx, ly, lz_body_bot), prof, paper, 20)
    for h in (0.022, 0.272):
        MS.vessel("Lantern cap", (lx, ly, lz_body_bot + h),
                  [(0.003, 0), (0.066, 0), (0.066, 0.026), (0.003, 0.026)], dark, 18)
    for i in range(1, 9):
        t = i / 9.0
        MS.toroidal_cord((lx, ly, lz_body_bot + 0.025 + 0.248 * t),
                         0.062 + 0.056 * (sin(pi * t) ** 0.62), 0.0032, rope, 20)
    MS.cord([(lx, ly, lz_body_bot + 0.29), (lx, ly, hook_z)], 0.0085, dark, 6)


def add_stitched_gable_awning(wood, rope, fabric_mat, binding_mat, game_export):
    """Exact tea_stall-style pitched stitched coarse-linen awning with 4-turn corner rope lashings!"""
    ridge = 0.19
    canopy = MS.canopy_sheet(True, fabric_mat, binding_mat)
    MS.beam((-1.76, ridge, 2.795), (1.76, ridge, 2.795), 0.105, wood)
    for y in (-1.10, 1.07):
        MS.beam((-1.77, y, 2.002), (1.77, y, 2.002), 0.095, wood)
    for x in (-1.52, 1.52):
        sections = [-1.10 + i * (ridge + 1.10) / 5.0 for i in range(6)]
        sections.extend(ridge + i * (1.08 - ridge) / 4.0 for i in range(1, 5))
        for a, b in zip(sections, sections[1:]):
            MS.beam((x, a, MS.cloth_height(x, a, True) - 0.113),
                    (x, b, MS.cloth_height(x, b, True) - 0.113), 0.086, wood)
        for y, z in ((-1.10, 2.067), (ridge, 2.825)):
            for offset in (-0.028, -0.009, 0.010, 0.029):
                pts = [(x + offset + 0.007 * t / 15.0, y + 0.076 * cos(tau * t / 17.0),
                        z + 0.100 * sin(tau * t / 17.0)) for t in range(18)]
                MS.cord(pts, 0.0095, rope)
    edge_y = MS.FRONT_EDGE
    MS.cord([(x / 40.0, edge_y - 0.004, MS.cloth_height(x / 40.0, edge_y, True) - 0.004)
             for x in range(-65, 66)], 0.010, rope)
    # Iconic horizontal stitched linen seam across front slope (matches ALL 4 ChatGPT stall refs!)
    seam_y = -0.46
    for row in (-0.013, 0.013):
        for i in range(-22, 23):
            x = i * 0.071
            pts = [(x + dx, seam_y + row + dy, MS.cloth_height(x + dx, seam_y + row + dy, True) + 0.008)
                   for dx, dy in ((-0.011, -0.002), (0.0, 0.0), (0.011, 0.002))]
            MS.cord(pts, 0.0028, rope, 5)
    MS.verify_canopy_clearance("stall", canopy, wood)
    return canopy


def vessel_uv(name, center, profile, mat, sides=24, direction=UP, uv_scale=(1.4, 1.0)):
    """Cylindrical-UV wrapper around MS.vessel so stone plinths, stumps & stave tubs show rich PBR grain!"""
    obj = MS.vessel(name, center, profile, mat, sides, direction)
    mesh = obj.data
    layer = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            ang = (atan2(v.y, v.x) + pi) / tau
            layer.data[li].uv = (ang * uv_scale[0], v.z * uv_scale[1])
    return obj


def add_charcoal_ember_bed(cx, cy, z0, rx, ry, coal_mat, ember_mat, seed=71):
    """Realistic charred coal mound studded with recessed fiery-orange glowing lumps (no flat peach block!)."""
    rng = Random(seed)
    # Dark soot charcoal mound base
    MS.ellipsoid("CoalMoundBase", (cx, cy, z0), (rx * 0.96, ry * 0.92, 0.055), coal_mat)
    # Dark charred lumps around outer edge
    for k in range(10):
        ang = k * (tau / 10.0) + rng.uniform(-0.18, 0.18)
        rr = rng.uniform(0.45, 0.88)
        MS.ellipsoid("CharcoalLump",
                     (cx + cos(ang) * rx * rr, cy + sin(ang) * ry * rr, z0 + rng.uniform(0.015, 0.055)),
                     (rng.uniform(0.042, 0.072), rng.uniform(0.038, 0.064), rng.uniform(0.028, 0.046)),
                     coal_mat)
    # Recessed glowing molten red-orange ember core nuggets nestled between dark coals
    for k in range(8):
        ang = k * (tau / 8.0) + 0.35 + rng.uniform(-0.22, 0.22)
        rr = rng.uniform(0.10, 0.56)
        MS.ellipsoid("GlowingEmber",
                     (cx + cos(ang) * rx * rr, cy + sin(ang) * ry * rr, z0 + rng.uniform(0.025, 0.068)),
                     (rng.uniform(0.032, 0.056), rng.uniform(0.028, 0.048), rng.uniform(0.022, 0.038)),
                     ember_mat)


def add_stave_tub(cx, cy, r_bot, r_top, height, wood, hoop_mat, water_mat=None):
    """Watertight traditional wooden stave tub with flush tangential staves & snug iron hoops!"""
    # 1. Solid inner/outer tapered wooden shell (zero see-through gaps!)
    wall = 0.028
    vessel_uv("TubBody", (cx, cy, 0.0),
              [(0.006, 0.0), (r_bot, 0.0), (r_top, height),
               (r_top - wall, height), (r_bot - wall, 0.06), (0.006, 0.06)],
              wood, sides=20, uv_scale=(1.8, 1.4))
    # 2. 16 flush tangential exterior vertical staves hugging the tapered wall cleanly
    n_staves = 16
    r_mid = (r_bot + r_top) * 0.5
    stave_w = (tau * r_mid / n_staves) * 0.88
    flare = atan2(r_top - r_bot, height)
    for k in range(n_staves):
        ang = k * (tau / n_staves)
        dx, dy = cos(ang), sin(ang)
        sx = cx + dx * (r_mid + 0.003)
        sy = cy + dy * (r_mid + 0.003)
        obj = MS.box("TubStave", (sx, sy, height * 0.5), (0.016, stave_w, height + 0.004), wood, 0.004)
        # Rotate tangentially around Z, then tilt local +Z outward along +X by +flare!
        obj.rotation_mode = "XYZ"
        mat_rot = Matrix.Rotation(ang, 3, 'Z') @ Matrix.Rotation(flare, 3, 'Y')
        obj.rotation_euler = mat_rot.to_euler()
    # 3. Optional dark calm quench water surface inside tub
    if water_mat is not None:
        MS.vessel("QuenchWater", (cx, cy, height * 0.85),
                  [(0.005, 0.0), (r_top - wall + 0.004, 0.0),
                   (r_top - wall + 0.004, 0.018), (0.005, 0.018)], water_mat, 18)
    # 4. Twin snug forged iron barrel hoops wrapping the staves cleanly
    for t_h in (0.24, 0.76):
        rr = r_bot + (r_top - r_bot) * t_h + 0.015
        MS.toroidal_cord((cx, cy, height * t_h), rr, 0.015, hoop_mat, 24)


def render_review_views(name, target, scale_main, out_dir):
    out_dir.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "AgX"
    scene.render.resolution_x, scene.render.resolution_y = 1280, 960
    scene.render.resolution_percentage = 100
    scene.world = bpy.data.worlds.new("WarmStudio")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.76, 0.78, 0.86, 1.0)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.45
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0.0))
    bpy.context.object.name = "ReviewGround"
    bpy.context.object.data.materials.append(MS.material("WarmLimestone", (0.56, 0.48, 0.37)))

    for label, pos, power, sz, col in (
        ("KeySun",  (-4.5, -6.2, 7.6), 920, 5.5, (1.00, 0.88, 0.73)),
        ("OpenSky", ( 4.8, -3.5, 4.6), 420, 5.5, (0.81, 0.89, 1.00)),
        ("RimBack", ( 0.4,  5.8, 6.4), 680, 5.8, (1.00, 0.91, 0.79)),
    ):
        ld = bpy.data.lights.new(label, "AREA")
        ld.energy, ld.size, ld.color = power, sz, col
        lo = bpy.data.objects.new(label, ld)
        scene.collection.objects.link(lo)
        lo.location = pos
        lo.rotation_euler = (target - lo.location).to_track_quat("-Z", "Y").to_euler()

    cd = bpy.data.cameras.new("ReviewCam")
    cd.type = "ORTHO"
    cam = bpy.data.objects.new("ReviewCam", cd)
    scene.collection.objects.link(cam)
    scene.camera = cam

    for label, pos, sc in (
        ("preview", ( 5.2, -9.2, 5.4), scale_main),
        ("front",   ( 0.0, -9.8, target.z + 0.35), scale_main * 0.92),
        ("side",    ( 9.8,  0.0, target.z + 0.35), scale_main * 0.86),
    ):
        cam.location = pos
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        cd.ortho_scale = sc
        scene.render.filepath = str(out_dir / f"{name}_{label}.png")
        bpy.ops.render.render(write_still=True)


def export_model(name, game_export, target, review_scale):
    objs = MS.consolidate(name)
    # Light silhouette-preserving decimate for game export on dense cords/canopies so 165Hz stays rock-solid!
    if game_export:
        for o in objs:
            n_poly = len(o.data.polygons)
            if n_poly > 3500:
                bpy.ops.object.select_all(action="DESELECT")
                bpy.context.view_layer.objects.active = o
                o.select_set(True)
                mod = o.modifiers.new("GameDecimate", "DECIMATE")
                mod.ratio = 0.48 if n_poly > 7000 else 0.62
                mod.use_collapse_triangulate = True
                bpy.ops.object.modifier_apply(modifier=mod.name)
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
    print(f"BUILT {name} ({'GAME' if game_export else 'REVIEW'}): meshes={len(objs)} | tris={tris} | {out_glb.stat().st_size/1024:.1f} KB", flush=True)
    if not game_export:
        render_review_views(name, target, review_scale, REVIEW_DIR)


# =========================================================================
# 1. VILLAGE MARKET ARCHWAY (1:1 from `market_archway_ref.webp`)
# =========================================================================
def build_archway(game_export=False):
    arch.clear_export_scene()
    wood  = flat_or_pbr("Mat_DarkCedar",    "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    stone = flat_or_pbr("Mat_CarvedStone",  "carved_stone",  (0.38, 0.36,  0.32),  0.46, game_export)
    tile  = flat_or_pbr("Mat_RoofRidge",    "carved_stone",  (0.135, 0.142, 0.140), 0.40, game_export)
    ridge = flat_or_pbr("Mat_RoofRidge",    "carved_stone",  (0.175, 0.180, 0.178), 0.40, game_export)
    paper = emit_mat("Mat_LanternPaper", (0.95, 0.72, 0.36), strength=1.8)
    dark  = MS.material("Mat_Stall_Iron", (0.09, 0.075, 0.06), 0.86)
    rope  = MS.material("Mat_Stall_Hemp", (0.46, 0.31, 0.16), 0.94)

    span_x = 1.88  # Generous 3.44m clear opening between massive 0.30m timber columns!
    col_top = 3.74

    # 1. Twin Carved Lotus-Petal Drum Stone Plinths (莲瓣鼓形柱础, buried -0.65m) + Columns + Outer Diagonal Braces!
    for sx in (-1.0, 1.0):
        px = sx * span_x
        vessel_uv("DrumPlinthBase", (px, 0.0, -0.65),
                  [(0.01, 0.0), (0.37, 0.0), (0.37, 0.78), (0.34, 0.86), (0.01, 0.86)], stone, 12, uv_scale=(1.6, 1.2))
        vessel_uv("DrumPlinthBody", (px, 0.0, 0.14),
                  [(0.32, 0.0), (0.35, 0.18), (0.33, 0.42), (0.27, 0.56), (0.01, 0.56)], stone, 16, uv_scale=(1.6, 1.2))
        for k in range(12):
            ang = k * (tau / 12.0)
            MS.ellipsoid("LotusPetalFlute",
                         (px + cos(ang) * 0.322, sin(ang) * 0.322, 0.36),
                         (0.052, 0.052, 0.155), stone)
        # Massive weathered square-chamfered cedar column (0.30m x 0.30m)
        MS.box("ArchMainColumn", (px, 0.0, 0.66 + (col_top - 0.66) * 0.5),
               (0.30, 0.30, col_top - 0.66), wood, bevel=0.022)
        # Outer diagonal timber brace post + dedicated buried square stone pad (exact ref silhouette!)
        bx = px + sx * 0.74
        MS.stone_foot(bx, 0.0, stone)
        MS.beam((bx, 0.0, 0.10), (px + sx * 0.12, 0.0, 1.72), 0.145, wood)
        MS.box("BraceNotchCollar", (px + sx * 0.16, 0.0, 1.72), (0.12, 0.24, 0.14), wood, 0.010)
        # Inner stepped bracket corbel supporting lower crossbeam cleanly!
        MS.box("InnerCorbel1", (px - sx * 0.24, 0.0, 2.50), (0.28, 0.18, 0.13), wood, 0.010)
        MS.box("InnerCorbel2", (px - sx * 0.34, 0.0, 2.61), (0.44, 0.20, 0.11), wood, 0.010)

    # 2. Twin Heavy Crossbeams (额枋) + Open Transom with Blank Framed Cedar Plaque + Stepped Eave Brackets!
    MS.box("LowerCrossbeam", (0.0, 0.0, 2.75), (span_x * 2.0 + 0.96, 0.24, 0.24), wood, 0.016, grain_axis=0)
    MS.box("UpperCrossbeam", (0.0, 0.0, 3.56), (span_x * 2.0 + 1.18, 0.26, 0.22), wood, 0.016, grain_axis=0)
    # 4 stepped bracket clusters sitting cleanly on the upper crossbeam / under eaves!
    for bx in (-1.88, -1.04, 1.04, 1.88):
        MS.box("BracketCap",  (bx, 0.0, 3.16), (0.22, 0.34, 0.18), wood, 0.010)
        MS.box("BracketArm1", (bx, 0.0, 3.34), (0.24, 0.60, 0.14), wood, 0.010, grain_axis=1)
        MS.box("BracketArm2", (bx, 0.0, 3.49), (0.26, 0.90, 0.14), wood, 0.010, grain_axis=1)
    # Vertical queen posts flanking the central plaque between LowerCrossbeam and UpperCrossbeam
    for qx in (-1.04, 1.04):
        MS.box("TransomPost", (qx, 0.0, 3.04), (0.16, 0.18, 0.42), wood, 0.008)
    # Eave purlin beams carrying the front & back pitched rafters
    for sy in (-0.54, 0.54):
        MS.box("EavePurlin", (0.0, sy, 3.58), (span_x * 2.0 + 1.48, 0.14, 0.14), wood, 0.012, grain_axis=0)
    # Central blank weathered cedar plaque nestled cleanly between LowerCrossbeam (top 2.87) & UpperCrossbeam (bot 3.45)!
    pz = 3.16
    MS.box("PlaqueBack", (0.0, 0.0, pz), (1.42, 0.14, 0.50), wood, 0.010, grain_axis=0)
    for dy in (-0.082, 0.082):
        MS.box("PlaqueFace", (0.0, dy, pz), (1.28, 0.04, 0.38), wood, 0.006, grain_axis=0)
    for dz in (-0.23, 0.23):
        MS.box("PlaqueHFrame", (0.0, 0.0, pz + dz), (1.50, 0.22, 0.08), wood, 0.010, grain_axis=0)
    for dx in (-0.71, 0.71):
        MS.box("PlaqueVFrame", (dx, 0.0, pz), (0.08, 0.22, 0.54), wood, 0.010)

    # 3. Authentic Grey Clay Barrel-and-Pan Tiled Pitched Saddle Roof (筒板灰瓦坡顶 — outward slope verified!)
    roof_half_x = 2.86
    eave_y = 1.04
    z_eave = 3.54
    z_ridge = 4.34
    slope_len = Vector((0.0, eave_y, z_ridge - z_eave)).length

    for side in (-1.0, 1.0):
        # Outward upward normal for slope going from (0, z_ridge) down to (side * eave_y, z_eave)!
        slope_normal = Vector((0.0, side * (z_ridge - z_eave), eave_y)).normalized()
        mid_y = side * (eave_y * 0.5)
        mid_z = (z_ridge + z_eave) * 0.5
        # Solid wooden roof sheathing boards tucked cleanly UNDER the pan-tile bed!
        p_deck = Vector((0.0, mid_y, mid_z)) - slope_normal * 0.075
        MS.box("RoofDeck", p_deck, (roof_half_x * 1.98, slope_len, 0.075), wood, 0.008,
               direction=slope_normal, grain_axis=0)
        # Sculpted grey clay pan-tile bed sitting flush directly on RoofDeck
        p_pan = Vector((0.0, mid_y, mid_z)) + slope_normal * 0.005
        MS.box("PanTileBed", p_pan, (roof_half_x * 2.02, slope_len + 0.04, 0.060), tile, 0.010,
               direction=slope_normal, grain_axis=0)
        # 15 crisp half-round cylindrical barrel tile ribs (筒瓦) + round eave WaDang medallions (瓦当)!
        n_ribs = 16
        for ri in range(n_ribs):
            rx = -roof_half_x + 0.14 + ri * ((roof_half_x * 2.0 - 0.28) / (n_ribs - 1))
            p_top = Vector((rx, side * 0.04, z_ridge)) + slope_normal * 0.055
            p_bot = Vector((rx, side * (eave_y + 0.04), z_eave)) + slope_normal * 0.055
            MS.sweep([p_top, p_bot], [0.068, 0.068], tile, sides=8, name="BarrelTileRib")
            MS.vessel("EaveDripTile", p_bot + Vector((0.0, side * 0.015, -0.008)),
                      [(0.004, -0.022), (0.072, -0.022), (0.072, 0.026), (0.004, 0.026)], tile, 12, direction=(0, side, 0))
        # Gable verge stone trim tiles on left & right ends
        for ex in (-roof_half_x, roof_half_x):
            p_vt = Vector((ex, 0.0, z_ridge)) + slope_normal * 0.095
            p_vb = Vector((ex, side * (eave_y + 0.05), z_eave)) + slope_normal * 0.095
            MS.beam(p_vt, p_vb, 0.12, ridge, 0.14)
            tip = p_vb + Vector((.26 if ex>0 else -.26,side*.17,.19))
            MS.sweep([p_vb,tip],[.106,.048],ridge,8,"Upturned verge")
            MS.box("Corbel",(ex*.69,side*.46,3.57),(.49,.88,.12),wood,.012)
            MS.box("Corbel shoe",(ex*.69,side*.25,3.43),(.38,.54,.15),wood,.012)

    # Heavy weathered stone main ridge beam + iconic twin square carved ridge end-caps (matching ref!)
    MS.box("MainRoofRidge", (0.0, 0.0, z_ridge + 0.15), (roof_half_x * 2.02, 0.24, 0.22), ridge, 0.020, grain_axis=0)
    MS.box("RidgeCapStrip", (0.0, 0.0, z_ridge + 0.27), (roof_half_x * 1.94, 0.28, 0.06), ridge, 0.012, grain_axis=0)
    for ex in (-roof_half_x + 0.16, roof_half_x - 0.16):
        MS.box("RidgeEndBlock", (ex, 0.0, z_ridge + 0.28), (0.34, 0.30, 0.32), stone, 0.024)

    # 4. Twin Warm Ribbed Cream Paper Lanterns hanging cleanly under left & right eaves!
    for sx in (-1.0, 1.0):
        add_ribbed_lantern(sx * 2.12, -0.34, 2.34, 2.86, paper, dark, rope)

    export_model("market_archway", game_export, Vector((0.0, 0.0, 2.25)), 6.8)


# =========================================================================
# 2. STEAMING BAOZI & NOODLE STALL (1:1 from `snack_stall_ref.webp`)
# =========================================================================
def build_snack_stall(game_export=False):
    arch.clear_export_scene()
    wood   = flat_or_pbr("Mat_DarkCedar",   "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    stone  = flat_or_pbr("Mat_CarvedStone", "carved_stone",  (0.42, 0.39,  0.35),  0.46, game_export)
    rope   = MS.material("Mat_Stall_Hemp",     (0.44, 0.29, 0.14), 0.94)
    cream  = MS.material("Mat_Stall_Linen",    (0.54, 0.42, 0.27), 0.92)
    clay   = MS.material("Mat_Stall_DarkClay", (0.11, 0.068, 0.042), 0.82)
    jclay  = MS.material("Mat_Stall_JarClay",  (0.24, 0.135, 0.060), 0.84)
    glaze  = MS.material("Mat_Stall_Celadon",  (0.32, 0.41, 0.28), 0.56)
    bamboo = MS.material("Mat_BambooSteamer",  (0.48, 0.31, 0.13), 0.86)
    wicker = MS.material("Mat_Stall_Wicker",   (0.30, 0.17, 0.07), 0.90)
    iron   = MS.material("Mat_Stall_Iron",     (0.08, 0.072, 0.068), 0.66)
    coal   = MS.material("Mat_ForgeCoal",      (0.032, 0.028, 0.026), 0.96)
    embers = emit_mat("Mat_ForgeEmbers", (0.95, 0.16, 0.014), strength=3.4)
    paper  = emit_mat("Mat_LanternPaper", (0.95, 0.72, 0.36), strength=1.8)

    # Identical 4-post cedar frame + stone footings + aged rustic brick-terracotta stitched awning!
    MS.frame(True, wood, stone)
    fabric = linen_or_flat("Mat_Stall_Terracotta", (0.21, 0.052, 0.025), game_export)
    binding = linen_or_flat("Mat_Stall_Flax", (0.50, 0.36, 0.21), game_export)
    add_stitched_gable_awning(wood, rope, fabric, binding, game_export)

    # Full-width slatted cedar counter (front -Y) + deep prep deck extending toward rear right!
    xmin, xmax = -1.41, 1.41
    mid, width = 0.0, xmax - xmin
    for i in range(6):
        MS.box("Counter plank", (mid, -0.78 + 0.205 * i, 0.83), (width + 0.08, 0.198, 0.082), wood, grain_axis=0)
    for x in (xmin + 0.06, 0.0, xmax - 0.06):
        for y in (-0.82, 0.26):
            MS.box("Counter leg", (x, y, 0.405), (0.10, 0.10, 0.805), wood)
    for i in range(16):
        pitch = (width - 0.18) / 16.0
        MS.box("Front apron slat", (xmin + 0.09 + pitch * (i + 0.5), -0.818, 0.422), (pitch - 0.008, 0.068, 0.66), wood, 0.006)
    MS.box("Apron backing", (mid, -0.774, 0.422), (width - 0.14, 0.030, 0.65), wood, 0.006)
    for h in (0.105, 0.752):
        MS.box("Apron rail", (mid, -0.86, h), (width, 0.055, 0.085), wood, grain_axis=0)
    MS.beam((-1.35, 0.26, 0.22), (1.35, 0.26, 0.22), 0.075, wood)

    # Left: 2 stout earthenware wine/soy jugs with cloth covers & twine!
    for jx, jy, sc, jm in ((-1.12, -0.46, 1.04, clay), (-0.78, -0.44, 0.86, jclay)):
        MS.vessel("SeasoningJug", (jx, jy, 0.872),
                  [(r * sc, z * sc) for r, z in ((0.005, 0), (0.118, 0), (0.165, 0.095),
                   (0.160, 0.225), (0.112, 0.300), (0.104, 0.325), (0.005, 0.325))], jm, 22)
        MS.jar_cover(jx, jy, 0.872 + 0.322 * sc, sc, cream, rope)

    # Bamboo chopstick cylinder packed with chopsticks + 3 pale celadon noodle bowls
    MS.vessel("ChopstickPot", (-0.48, -0.56, 0.872),
              [(0.004, 0), (0.056, 0), (0.062, 0.165), (0.052, 0.168), (0.048, 0.02), (0.004, 0.02)], bamboo, 16)
    for k in range(8):
        ang = k * (tau / 8.0)
        MS.beam((-0.48 + cos(ang) * 0.018, -0.56 + sin(ang) * 0.018, 0.90),
                (-0.48 + cos(ang) * 0.042, -0.56 + sin(ang) * 0.042, 1.18), 0.009, wood)
    for i in range(3):
        MS.vessel("NoodleBowl", (-0.24 + i * 0.185, -0.62, 0.872),
                  [(0.004, 0.002), (0.038, 0.002), (0.064, 0.032), (0.076, 0.072),
                   (0.068, 0.073), (0.052, 0.042), (0.030, 0.016), (0.004, 0.016)], glaze, 20)

    # Helper for woven round bamboo dim-sum steamers with woven rim hoops & lid handle!
    def add_steamer_stack(cx, cy, z0, tiers, r=0.205):
        ht = 0.118
        for t in range(tiers):
            zt = z0 + t * ht
            MS.vessel("BambooTier", (cx, cy, zt),
                      [(0.006, 0.0), (r, 0.0), (r + 0.005, ht * 0.5), (r, ht), (0.006, ht)], bamboo, 22)
            MS.toroidal_cord((cx, cy, zt + 0.014), r + 0.006, 0.011, wicker, 24)
            MS.toroidal_cord((cx, cy, zt + ht - 0.012), r + 0.008, 0.012, wicker, 24)
        z_lid = z0 + tiers * ht
        MS.vessel("SteamerLid", (cx, cy, z_lid),
                  [(r + 0.010, 0.0), (r + 0.008, 0.026), (r * 0.72, 0.066), (0.005, 0.082)], bamboo, 22)
        MS.cord([(cx - 0.065, cy, z_lid + 0.062), (cx, cy, z_lid + 0.115), (cx + 0.065, cy, z_lid + 0.062)],
                0.012, wicker, 6)

    # Center-right: 2-tier bamboo steamer sitting cleanly on the counter!
    add_steamer_stack(0.36, -0.52, 0.872, 2, r=0.195)

    # Right: Compact grey carved-stone cooking stove with arched firebox + glowing embers + curved cast-iron wok + 3-tier steamer!
    sx, sy = 0.98, -0.46
    MS.box("StoneStoveLeft",  (sx - 0.22, sy, 1.02), (0.18, 0.52, 0.30), stone, 0.016)
    MS.box("StoneStoveRight", (sx + 0.22, sy, 1.02), (0.18, 0.52, 0.30), stone, 0.016)
    MS.box("StoneStoveBack",  (sx, sy + 0.17, 1.02), (0.58, 0.18, 0.30), stone, 0.016)
    MS.box("StoneStoveTop",   (sx, sy, 1.15),        (0.62, 0.54, 0.09), stone, 0.018)
    MS.box("FireboxSootBack", (sx, sy + 0.06, 0.99), (0.30, 0.10, 0.22), coal, 0.008)
    add_charcoal_ember_bed(sx, sy - 0.08, 0.90, 0.14, 0.13, coal, embers, seed=21)
    # Curved cast-iron wok + twin ear handles
    MS.vessel("IronWok", (sx, sy, 1.16),
              [(0.12, 0.0), (0.25, 0.045), (0.31, 0.14), (0.29, 0.145), (0.23, 0.055), (0.11, 0.018)], iron, 24)
    for h_dir in (-1.0, 1.0):
        MS.cord([(sx + h_dir * 0.28, sy - 0.05, 1.29),
                 (sx + h_dir * 0.36, sy,        1.34),
                 (sx + h_dir * 0.28, sy + 0.05, 1.29)], 0.014, iron, 6)
    add_steamer_stack(sx, sy, 1.26, 3, r=0.205)

    # Two short weathered cedar customer stools in front of counter (exact ref!)
    MS.seat((-0.44, -1.10), 0.44, 0.34, 0.46, wood)
    MS.seat(( 0.32, -1.10), 0.44, 0.34, 0.46, wood)

    # Single warm cream paper lantern under right front corner
    add_ribbed_lantern(1.30, -0.94, 1.62, 2.12, paper, iron, rope)

    export_model("snack_stall", game_export, Vector((0.0, 0.0, 1.40)), 5.65)


# =========================================================================
# 3. VILLAGE BLACKSMITH & TOOL FORGE (1:1 from `blacksmith_stall_ref.webp`)
# =========================================================================
def build_blacksmith_stall(game_export=False):
    arch.clear_export_scene()
    wood   = flat_or_pbr("Mat_DarkCedar",   "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    stone  = flat_or_pbr("Mat_CarvedStone", "carved_stone",  (0.40, 0.38,  0.35),  0.46, game_export)
    bark   = flat_or_pbr("Mat_CamphorBark", "maple_bark",    (0.26, 0.18,  0.12),  0.42, game_export)
    rope   = MS.material("Mat_Stall_Hemp",     (0.44, 0.29, 0.14), 0.94)
    clay   = MS.material("Mat_Stall_DarkClay", (0.22, 0.18, 0.15), 0.86)
    iron   = MS.material("Mat_Stall_Iron",     (0.11, 0.105, 0.102), 0.56)
    coal   = MS.material("Mat_ForgeCoal",      (0.032, 0.028, 0.026), 0.96)
    water  = MS.material("Mat_Stall_Celadon",  (0.12, 0.17, 0.18), 0.16)
    embers = emit_mat("Mat_ForgeEmbers", (0.95, 0.16, 0.014), strength=3.6)
    paper  = emit_mat("Mat_LanternPaper", (0.95, 0.72, 0.36), strength=1.8)

    MS.frame(True, wood, stone)
    # Weathered dark charcoal-slate stitched awning with warm grey-flax binding (exact ref!)
    fabric = linen_or_flat("Mat_Stall_Charcoal", (0.068, 0.078, 0.090), game_export)
    binding = linen_or_flat("Mat_Stall_Flax", (0.42, 0.36, 0.28), game_export)
    add_stitched_gable_awning(wood, rope, fabric, binding, game_export)

    # 1. Left Rear: Ashlar Stone Brick Forge Hearth + Domed Clay Hood + Chimney + Glowing Charcoal Bed!
    fx, fy = -0.92, 0.22
    # Coursed stone masonry base (4 visible courses of dressed blocks!)
    for tier in range(4):
        zt = 0.09 + tier * 0.18
        MS.box("ForgeBrickTier", (fx, fy, zt), (0.94 - (tier == 3) * 0.02, 0.86, 0.172), stone, 0.016)
    # Recessed firebox back/side walls framing glowing charcoal bed
    MS.box("ForgeSideL", (fx - 0.38, fy, 0.96), (0.18, 0.78, 0.42), stone, 0.016)
    MS.box("ForgeSideR", (fx + 0.38, fy, 0.96), (0.18, 0.78, 0.42), stone, 0.016)
    MS.box("ForgeBack",  (fx, fy + 0.32, 0.96), (0.88, 0.20, 0.42), stone, 0.016)
    # Glowing orange-red charcoal bed mound nestled inside dark charred coals!
    add_charcoal_ember_bed(fx, fy - 0.04, 0.76, 0.26, 0.23, coal, embers, seed=77)
    # Sculpted rounded clay dome hood + vertical flue rising neatly beneath canopy
    vessel_uv("ForgeHood", (fx, fy + 0.08, 1.12),
              [(0.46, 0.0), (0.44, 0.24), (0.34, 0.50), (0.24, 0.68), (0.21, 1.24), (0.23, 1.28), (0.01, 1.28)],
              clay, 20, uv_scale=(1.4, 1.0))

    # 2. Left Front: Rustic Wooden Pull-Box Hand Bellows (木风箱) with twin push-pull rods!
    bx, by = -0.94, -0.58
    MS.box("BellowsBody", (bx, by, 0.26), (0.50, 0.36, 0.34), wood, 0.012, grain_axis=0)
    for dx in (-0.21, 0.21):
        for dy in (-0.14, 0.14):
            MS.box("BellowsLeg", (bx + dx, by + dy, 0.07), (0.06, 0.06, 0.16), wood, 0.005)
    MS.beam((bx - 0.10, by, 0.42), (bx - 0.38, by - 0.18, 0.66), 0.042, wood)
    MS.beam((bx + 0.04, by, 0.42), (bx + 0.32, by - 0.18, 0.66), 0.042, wood)

    # 3. Center Front: Thick Ancient Tree-Stump Block (with UVs + bark flutes!) + Cast-Iron Horn Anvil + Hammer!
    ax, ay = -0.14, -0.44
    vessel_uv("AnvilStump", (ax, ay, -0.08),
              [(0.40, 0.0), (0.37, 0.22), (0.35, 0.68), (0.33, 0.70), (0.01, 0.70)], bark, 18, uv_scale=(1.8, 1.2))
    for k in range(8):
        ang = k * (tau / 8.0) + 0.2
        MS.ellipsoid("StumpRootFlute",
                     (ax + cos(ang) * 0.33, ay + sin(ang) * 0.33, 0.18),
                     (0.075, 0.075, 0.26), bark)
    # Sculpted iron horn anvil
    MS.box("AnvilBase",  (ax, ay, 0.66), (0.40, 0.24, 0.09), iron, 0.012)
    MS.box("AnvilWaist", (ax, ay, 0.77), (0.28, 0.17, 0.15), iron, 0.012)
    MS.box("AnvilTop",   (ax, ay, 0.89), (0.48, 0.21, 0.12), iron, 0.014)
    MS.vessel("AnvilHorn", (ax + 0.23, ay, 0.90),
              [(0.076, 0.0), (0.052, 0.12), (0.016, 0.24)], iron, 12, direction=(1, 0, 0))
    MS.box("AnvilHeel", (ax - 0.27, ay, 0.91), (0.14, 0.18, 0.08), iron, 0.008)
    # Blacksmith hammer lying cleanly on stump front beside anvil
    MS.box("HammerHead", (ax - 0.12, ay - 0.24, 0.66), (0.15, 0.068, 0.068), iron, 0.008)
    MS.beam((ax - 0.12, ay - 0.24, 0.66), (ax + 0.22, ay - 0.24, 0.65), 0.032, wood)

    # 4. Right Front: Iron-Hooped Wooden Quenching Water Tub!
    add_stave_tub(0.62, -0.52, 0.27, 0.30, 0.56, wood, iron, water_mat=water)

    # 5. Back Right Wall: Slatted Cedar Tool Rack holding Sickles, Cleaver, Hoes & Spades (1:1 from ref!)
    rx_mid, ry = 0.64, 0.62
    for sx in (-0.64, 0.64):
        MS.box("ToolRackPost", (rx_mid + sx, ry, 0.80), (0.09, 0.09, 1.62), wood, 0.008)
    for rz in (0.26, 0.62, 0.98, 1.34):
        MS.box("ToolRackPlank", (rx_mid, ry + 0.03, rz), (1.36, 0.05, 0.30), wood, 0.006, grain_axis=0)
    MS.box("ToolRackBar", (rx_mid, ry - 0.05, 1.24), (1.32, 0.06, 0.08), wood, 0.006, grain_axis=0)

    # 2 curved tapered village sickles hanging upper-left of rack
    for sx in (rx_mid - 0.48, rx_mid - 0.26):
        MS.beam((sx, ry - 0.08, 1.12), (sx, ry - 0.08, 1.32), 0.028, wood)
        pts = [(sx + 0.12 * cos(a), ry - 0.08, 1.32 + 0.13 * sin(a)) for a in [pi * k / 9.0 for k in range(0, 10)]]
        rads = [0.026 * (1.0 - 0.72 * (k / 9.0)) for k in range(10)]
        MS.sweep(pts, rads, iron, 6, name="SickleBlade")
    # 1 forged woodcutter cleaver with thickened spine + beveled edge
    MS.beam((rx_mid - 0.08, ry - 0.08, 0.84), (rx_mid - 0.08, ry - 0.08, 1.04), 0.028, wood)
    MS.box("CleaverBlade", (rx_mid - 0.06, ry - 0.08, 1.18), (0.14, 0.016, 0.24), iron, 0.004)
    # 2 long-handled village hoes (angled blade heads!) + 1 pointed iron spade neatly racked vertically!
    for tx, kind in ((rx_mid + 0.12, "hoe"), (rx_mid + 0.31, "hoe"), (rx_mid + 0.49, "spade")):
        MS.beam((tx, ry - 0.09, 0.08), (tx, ry - 0.09, 1.46), 0.032, wood)
        if kind == "hoe":
            MS.box("HoeSocket", (tx, ry - 0.10, 1.38), (0.065, 0.055, 0.065), iron, 0.006)
            MS.box("HoeBlade",  (tx, ry - 0.13, 1.24), (0.16, 0.020, 0.22), iron, 0.004,
                   direction=Vector((0.0, -0.18, 1.0)))
        else:
            MS.box("SpadeSocket", (tx, ry - 0.10, 0.40), (0.055, 0.050, 0.09), iron, 0.006)
            MS.box("SpadeBlade",  (tx, ry - 0.11, 0.22), (0.19, 0.020, 0.26), iron, 0.006)
            MS.box("SpadeTip",    (tx, ry - 0.11, 0.08), (0.13, 0.016, 0.08), iron, 0.005)

    # Warm cream paper lantern hanging from right front corner
    add_ribbed_lantern(1.30, -0.94, 1.62, 2.12, paper, iron, rope)

    export_model("blacksmith_stall", game_export, Vector((0.0, 0.0, 1.40)), 5.65)


# =========================================================================
# 4. CLOTH, UMBRELLA & LANTERN BAZAAR STALL (1:1 from `goods_stall_ref.webp`)
# =========================================================================
def build_goods_stall(game_export=False):
    arch.clear_export_scene()
    wood   = flat_or_pbr("Mat_DarkCedar", "pavilion_wood", (0.23, 0.115, 0.053), 0.44, game_export)
    stone  = flat_or_pbr("Mat_CarvedStone", "carved_stone", (0.42, 0.39, 0.35), 0.46, game_export)
    rope   = MS.material("Mat_Stall_Hemp",    (0.44, 0.29, 0.14), 0.94)
    wicker = MS.material("Mat_Stall_Wicker",  (0.33, 0.18, 0.07), 0.90)
    glaze  = MS.material("Mat_Stall_Celadon", (0.32, 0.41, 0.28), 0.52)
    clay   = MS.material("Mat_Stall_DarkClay",(0.14, 0.085, 0.048), 0.80)
    jclay  = MS.material("Mat_Stall_JarClay", (0.26, 0.145, 0.068), 0.82)
    iron   = MS.material("Mat_Stall_Iron",    (0.09, 0.08, 0.075), 0.72)
    bamboo = MS.material("Mat_BambooSteamer", (0.50, 0.35, 0.16), 0.84)
    paper  = emit_mat("Mat_LanternPaper", (0.95, 0.72, 0.36), strength=1.8)

    # Dyed rustic cloth bolt materials matching `goods_stall_ref.webp` 1:1 under AgX!
    c_indigo = linen_or_flat("Mat_Stall_Indigo",      (0.032, 0.062, 0.115), game_export)
    c_rust   = linen_or_flat("Mat_Stall_Terracotta",  (0.22,  0.052, 0.026), game_export)
    c_ochre  = linen_or_flat("Mat_Stall_Ochre",       (0.34,  0.175, 0.042), game_export)
    c_sage   = linen_or_flat("Mat_Stall_BokChoyLight",(0.17,  0.225, 0.115), game_export)
    c_flax   = linen_or_flat("Mat_Stall_Flax",        (0.50,  0.37,  0.215), game_export)
    c_cream  = MS.material("Mat_Stall_Linen",         (0.66,  0.56,  0.38),  0.90)

    MS.frame(True, wood, stone)
    # Warm raw hemp-oatmeal awning with muted indigo border (exact ref!)
    awning_fab = linen_or_flat("Mat_Stall_Flax",   (0.46, 0.32, 0.175), game_export)
    awning_bnd = linen_or_flat("Mat_Stall_Indigo", (0.055, 0.088, 0.145), game_export)
    add_stitched_gable_awning(wood, rope, awning_fab, awning_bnd, game_export)

    # 1. Stepped Two-Tier Slatted Cedar Display Counter (xmin=-1.41, xmax=+0.76 — leaving right bay for umbrella tub!)
    xmin, xmax = -1.41, 0.76
    mid, width = (xmin + xmax) * 0.5, xmax - xmin
    # Lower slatted apron box (z = 0..0.42m)
    for i in range(13):
        pitch = (width - 0.14) / 13.0
        MS.box("LowerApronSlat", (xmin + 0.07 + pitch * (i + 0.5), -0.82, 0.21), (pitch - 0.008, 0.065, 0.36), wood, 0.005)
    MS.box("LowerShelfDeck", (mid, -0.58, 0.42), (width + 0.06, 0.58, 0.065), wood, 0.010, grain_axis=0)
    # Middle stepped shelf for upper cloth bolts (z = 0.68m, recessed back slightly!)
    MS.box("MidShelfDeck",   (mid, -0.44, 0.68), (width + 0.04, 0.54, 0.060), wood, 0.010, grain_axis=0)
    # Top goods shelf for celadon jars & baskets (z = 0.96m, back half!)
    MS.box("TopShelfDeck",   (mid, -0.26, 0.96), (width + 0.06, 0.58, 0.065), wood, 0.012, grain_axis=0)
    # Sturdy side/rear cabinet walls enclosing the stepped display cleanly
    for sx in (xmin + 0.05, xmax - 0.05):
        MS.box("StepSideWall", (sx, -0.46, 0.48), (0.09, 0.82, 0.94), wood, 0.008)
    MS.box("StepBackWall", (mid, -0.02, 0.48), (width, 0.07, 0.94), wood, 0.008)

    # 2. 6 Plump Horizontal Rolled Bolts of Naturally Dyed Rural Cloth (2 rows x 3 cols — 1:1 from ref!)
    bolt_specs = [
        # Bottom shelf (z = 0.545, y = -0.72)
        (-0.98, -0.72, 0.545, c_sage),
        (-0.32, -0.72, 0.545, c_flax),
        ( 0.34, -0.72, 0.545, c_indigo),
        # Upper shelf (z = 0.805, y = -0.54)
        (-0.98, -0.54, 0.805, c_indigo),
        (-0.32, -0.54, 0.805, c_rust),
        ( 0.34, -0.54, 0.805, c_ochre),
    ]
    for bx, by, bz, bmat in bolt_specs:
        MS.vessel("ClothBolt", (bx, by, bz),
                  [(0.01, -0.295), (0.096, -0.295), (0.102, 0.0), (0.096, 0.295), (0.01, 0.295)],
                  bmat, 18, direction=(1, 0, 0))
        # Subtle cord band around center of each cloth roll
        MS.vessel("BoltTieBand", (bx, by, bz),
                  [(0.105, -0.014), (0.105, 0.014)], rope, 16, direction=(1, 0, 0))

    # 3. Top Shelf: Celadon lidded jar + 2 dark/amber clay jars + 2 woven wicker baskets of silk cocoons/yarn balls!
    MS.vessel("CeladonJar", (-1.14, -0.34, 0.992),
              [(0.005, 0.0), (0.105, 0.0), (0.145, 0.09), (0.138, 0.20), (0.092, 0.26), (0.098, 0.29), (0.005, 0.29)], glaze, 20)
    MS.vessel("CeladonLid", (-1.14, -0.34, 1.275),
              [(0.095, 0.0), (0.088, 0.025), (0.032, 0.045), (0.036, 0.068), (0.005, 0.072)], glaze, 16)
    MS.vessel("ClayJar1", (-0.82, -0.32, 0.992),
              [(0.005, 0.0), (0.082, 0.0), (0.115, 0.08), (0.110, 0.18), (0.075, 0.24), (0.082, 0.265), (0.005, 0.265)], clay, 18)
    MS.vessel("ClayJar2", (-0.62, -0.38, 0.992),
              [(0.005, 0.0), (0.062, 0.0), (0.082, 0.055), (0.078, 0.13), (0.056, 0.175), (0.005, 0.175)], jclay, 16)

    rng = Random(309)
    # Basket 1: cream silk cocoons / yarn balls
    MS.basket((-0.24, -0.34, 0.992), 0.21, 0.115, wicker, rope)
    for k in range(14):
        ang = k * 1.9
        rr = 0.03 + 0.12 * ((k % 5) / 4.0)
        zz = 1.07 + (0.048 if k > 7 else 0.0) + rng.uniform(-0.01, 0.015)
        MS.ellipsoid("SilkBall", (-0.24 + cos(ang) * rr, -0.34 + sin(ang) * rr, zz), (0.046, 0.044, 0.040), c_cream)
    # Basket 2: naturally dyed indigo/ochre/rust yarn balls
    MS.basket((0.30, -0.34, 0.992), 0.21, 0.115, wicker, rope)
    ymats = (c_indigo, c_ochre, c_rust, c_flax)
    for k in range(12):
        ang = k * 2.1 + 0.4
        rr = 0.03 + 0.11 * ((k % 4) / 3.0)
        zz = 1.07 + (0.046 if k > 6 else 0.0)
        MS.ellipsoid("DyedYarn", (0.30 + cos(ang) * rr, -0.34 + sin(ang) * rr, zz), (0.052, 0.050, 0.046), ymats[k % 4])

    # 4. Right Flank: Wooden Stave Tub holding 3 Furled Oiled-Paper Umbrellas (红/白/靛青油纸伞 — 1:1 from ref!)
    ux, uy = 1.12, -0.46
    add_stave_tub(ux, uy, 0.24, 0.28, 0.56, wood, iron)
    for dx, dy, tx, ty, umat in (
        (-0.10, -0.02, -0.14, -0.08, c_rust),
        ( 0.01,  0.04,  0.00,  0.05, c_cream),
        ( 0.11, -0.02,  0.14, -0.08, c_indigo),
    ):
        d = Vector((tx, ty, 1.0)).normalized()
        p0 = Vector((ux + dx, uy + dy, 0.14))
        p_top = p0 + d * 1.18
        MS.beam(p0, p_top, 0.028, bamboo)
        # Turned bamboo top ferrule cap & curved J-handle pommel
        MS.vessel("UmbrellaFerrule", p_top - d * 0.04, [(0.024, 0.0), (0.020, 0.08), (0.006, 0.11)], wood, 10, direction=d)
        # Furled conical oiled-paper umbrella canopy + pleated rib band
        MS.vessel("FurledUmbrella", p0 + d * 0.24,
                  [(0.026, 0.0), (0.076, 0.26), (0.082, 0.48), (0.056, 0.68), (0.024, 0.78)],
                  umat, 10, direction=d)
        MS.vessel("UmbrellaTie", p0 + d * 0.60, [(0.084, -0.014), (0.084, 0.014)], rope, 14, direction=d)
        MS.vessel("UmbrellaCap", p0 + d * 0.99, [(0.032, 0.0), (0.026, 0.05), (0.010, 0.07)], wood, 10, direction=d)

    # 5. Twin Warm Ribbed Cream Paper Lanterns hanging cleanly at left & right front eaves!
    add_ribbed_lantern(-1.02, -0.88, 1.56, 2.06, paper, iron, rope)
    add_ribbed_lantern( 1.04, -0.88, 1.56, 2.06, paper, iron, rope)

    export_model("goods_stall", game_export, Vector((0.0, 0.0, 1.40)), 5.65)


if __name__ == "__main__":
    ge = "--game-export" in sys.argv
    only = [a for a in sys.argv[1:] if a in ("archway", "snack", "blacksmith", "goods")]
    run_set = only if only else ["archway", "snack", "blacksmith", "goods"]
    if "archway" in run_set:    build_archway(ge)
    if "snack" in run_set:      build_snack_stall(ge)
    if "blacksmith" in run_set: build_blacksmith_stall(ge)
    if "goods" in run_set:      build_goods_stall(ge)
    print("ALL_TRIVIEW_MARKET_STRUCTURES_DONE", flush=True)
