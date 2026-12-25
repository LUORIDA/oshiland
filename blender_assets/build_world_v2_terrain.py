"""Build 《欧世兰德传奇 2.0》 High-Craft Asymmetric Terrain, Mountain Stairs, Terraces & Stream (Blender 5.2 LTS).

Zero-texture architectural GLB bound 100% to Godot `pixel_palette.gd` + `pixel_world_v2.gdshader`:
  1. `WorldV2_Terrain` (`Mat_WorldV2Terrain`, SOLID):
     - Continuous 180x180 asymmetric Xianxia topography:
       * NW High Cliff Asking-the-Dao Peak massif (-14, +5.20, -12), facing SE (+28 deg)
       * Steep sculpted mountain backdrop ridges & granite crag shoulders
       * Cantilevered Mid-Cliff Pine Viewing Deck pad (-2.5, +1.80, +1.4)
       * Two-tier cascading Qinglan Town: NE Upper Inn Terrace (+11.8, -5.20, +14.6, -14 deg),
         NW Mountain Gate Terrace (-8.5, -5.20, +19.0), Lower Curved 12-deg Old Street & Camphor Plaza (Y=-6.40)
       * Recessed earth corridors (-0.38m) under ALL stair legs & ramps -> ZERO stair-corner dirt clipping!
       * South Valley Meadow (Y=-7.98) & crisp S-bend Jade Stream cut (water Y=-8.65, bed Y=-9.62)
  2. `WorldV2_PeakPlaza_SOLID`, `WorldV2_MidDeck_SOLID`, `WorldV2_TownTerraces_SOLID`, `WorldV2_Balustrades_SOLID`
     (`Mat_CourtyardPavers`, `Mat_CarvedStone`, `Mat_BridgeLimestone`, SOLID):
     - Carved ashlar retaining walls plunging deeply into hillside, octagonal raised Asking-the-Dao Pavilion plinth,
       Dragon Stele plinth, carved cliff balustrades with stone finial posts, curved South Town retaining stone wall
       with ashlar bridgehead embankments flanking the 17-deg angled bridge.
  3. `MtnStairV2_Step_*` (`Mat_CarvedStone`, VISUAL ONLY — smooth invisible Godot ramps handle climbing!):
     - Real sculpted stone stair treads on Peak Pavilion steps, S-curve Mountain Stairs (Legs 1, 2a, 2b),
       NW Gate grand steps, NE Zuiyunju Inn grand steps, and South Town-to-Bridge grand steps!
  4. `WorldV2_GraniteOutcrops_SOLID` (`Mat_GraniteFacetRock`, SOLID):
     - Angular planar-fractured mossy granite crags anchoring cliff walls, riverbank lips, bridge abutments,
       and the east waterwheel canyon (matched 1:1 to `world_v2_valley_concept.jpg`).
  5. `WorldV2_JadeStream_NOCOL` (`Mat_PixelWater`, VISUAL ONLY):
     - Continuous UV-flow-aligned S-bend turquoise-jade stream ribbon from NE waterfall canyon to SW cove!

Exports:
  - assets/models/world_v2_terrain.glb

Run:
  & "D:\Blender\blender.exe" --background --python d:\project\XianxiaHD2D\blender_assets\build_world_v2_terrain.py
"""
import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix

OUT_DIR = r"d:\project\XianxiaHD2D\assets\models"
os.makedirs(OUT_DIR, exist_ok=True)


def g2b(gx, gy, gz):
    """Godot (X east, Y up, Z south) -> Blender (X east, Y=-Z north, Z=Y up)."""
    return Vector((gx, -gz, gy))


def reset_scene_clean():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)
    for ma in list(bpy.data.materials):
        if ma.users == 0:
            bpy.data.materials.remove(ma)


def make_mat(name, rgba, rough=0.90):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = rough
    return m


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / max(1e-6, e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def clamp(v, lo, hi):
    return lo if v < lo else (hi if v > hi else v)


def sd_segment_2d(px, pz, ax, az, bx, bz):
    vx, vz = bx - ax, bz - az
    wx, wz = px - ax, pz - az
    l2 = vx * vx + vz * vz
    t = clamp((wx * vx + wz * vz) / max(1e-6, l2), 0.0, 1.0)
    return math.hypot(px - (ax + vx * t), pz - (az + vz * t)), t


# ---- S-bend Jade Stream centerline (NE canyon -> 17-deg angled bridge -> SW fisherman cove) ----
def river_center_z(gx):
    return 43.0 - 0.30 * (gx - 3.0) - 2.6 * math.cos((gx - 3.0) * 0.11)


def river_half_width(gx):
    # Slightly narrower at 17-deg bridge (+3.0) so stone_arch_bridge.glb (11.4m span) anchors solidly on BOTH banks!
    bridge_pinch = -0.55 * math.exp(-((gx - 3.0) / 4.2) ** 2)
    cove = 1.85 * math.exp(-((gx + 11.5) / 5.5) ** 2)
    canyon = -0.60 * math.exp(-((gx - 16.5) / 5.0) ** 2)
    return 4.15 + bridge_pinch + cove + canyon


# ---- Analytical continuous asymmetric 2.0 topography heightfield (Godot Y in meters) ----
def terrain_height(gx, gz):
    # 1. Base regional gradient: NW highland massif sloping down toward SE valley
    h = -6.40
    nw_d = math.hypot((gx + 19.0) * 0.85, (gz + 17.0) * 0.90)
    h += 12.6 * (1.0 - smoothstep(10.0, 32.0, nw_d))
    # Dramatic N & NE sculpted misty mountain backdrop ridge framing Qinglan Town!
    north_ridge = (1.0 - smoothstep(-10.0, 11.5, gz + 0.18 * gx)) * (
        10.2 + 3.4 * math.sin(gx * 0.09 + 0.8) + 2.0 * math.cos(gx * 0.21)
    )
    h = max(h, -5.8 + north_ridge)

    # Organic rolling hills outside flat settlements
    undul = 0.58 * math.sin(gx * 0.11 + gz * 0.09) + 0.34 * math.cos(gx * 0.23 - gz * 0.17)
    h += undul

    # 2. NW Asking-the-Dao Cliff Peak Plateau (-14, +5.10, -12), rotated +28 deg SE
    # Slightly below the carved stone plaza deck (top Y=+5.40) so stone walls step proudly down into cliff rock!
    ca, sa = math.cos(math.radians(28.0)), math.sin(math.radians(28.0))
    lx = (gx + 14.0) * ca - (gz + 12.0) * sa
    lz = (gx + 14.0) * sa + (gz + 12.0) * ca
    peak_box = max(abs(lx) - 7.8, abs(lz) - 7.2)
    w_peak = 1.0 - smoothstep(0.0, 5.2, peak_box)
    h = h * (1.0 - w_peak) + 5.05 * w_peak

    # 3. Mid-Cliff Pine Viewing Deck pad (-2.5, +1.50, +1.4)
    d_mid = math.hypot(gx + 2.5, gz - 1.4)
    w_mid = 1.0 - smoothstep(2.8, 6.4, d_mid)
    h = h * (1.0 - w_mid) + 1.45 * w_mid

    # 4. Town Lower Main Terrace & Off-Center Camphor Plaza (Y = -6.40, gently curved 12-deg street belt)
    town_z_center = 24.8 + 0.12 * gx
    town_edge = max(abs(gx - 2.0) - 21.8, abs(gz - town_z_center) - 8.4)
    w_town = 1.0 - smoothstep(0.0, 4.8, town_edge)
    h = h * (1.0 - w_town) + (-6.40) * w_town

    # 5. Upper Town Terraces (Y = -5.20):
    #    - Upper NE Zuiyunju Inn Terrace (+11.8, -5.20, +14.6)
    inn_d = max(abs(gx - 12.2) - 8.8, abs(gz - 14.6) - 4.8)
    w_inn = 1.0 - smoothstep(0.0, 2.6, inn_d)
    h = h * (1.0 - w_inn) + (-5.24) * w_inn
    #    - Upper NW Mountain Gate Terrace (-8.5, -5.20, +18.6)
    gate_d = max(abs(gx + 9.2) - 6.4, abs(gz - 17.8) - 3.6)
    w_gate = 1.0 - smoothstep(0.0, 2.6, gate_d)
    h = h * (1.0 - w_gate) + (-5.24) * w_gate

    # 6. South Valley Meadow Terrace (Y = -7.98) south of curved town retaining wall
    rz = river_center_z(gx)
    retaining_z = rz - 7.8
    w_valley = smoothstep(retaining_z - 1.1, retaining_z + 1.4, gz)
    valley_base = -7.98 + 0.24 * math.sin(gx * 0.14) * smoothstep(54.0, 72.0, gz)
    # East cliff shoulder rising behind waterwheel canyon (x > +18.0)
    east_rise = 3.8 * smoothstep(18.0, 30.0, gx) * (1.0 - smoothstep(46.0, 62.0, gz))
    # Gentle west hillside framing past pier cove (x < -19.5)
    west_rise = 2.6 * smoothstep(-19.5, -34.0, gx) * (1.0 - smoothstep(52.0, 68.0, gz))
    valley_y = valley_base + east_rise + west_rise
    h = h * (1.0 - w_valley) + valley_y * w_valley

    # 7. Crisp S-bend Jade Stream cut (water surface Y = -8.65, riverbed Y = -9.62)
    r_dist = abs(gz - rz)
    r_hw = river_half_width(gx)
    w_river = 1.0 - smoothstep(r_hw - 1.10, r_hw + 0.45, r_dist)
    h = h * (1.0 - w_river) + (-9.62) * w_river

    # 8. Recessed earth corridors (-0.36m) strictly along mid-ramp spans (0.14 < t < 0.88) so top/bottom landings stay 100% flush!
    stair_segs = [
        ((-10.62, 5.40, -5.64), (-5.20,  1.80, -1.20), 2.5),
        ((-4.85,  1.80,  5.10), (-7.80, -1.70,  9.20), 2.4),
        ((-8.45, -1.70, 12.15), (-8.50, -5.20, 17.20), 2.4),
        ((-8.00, -5.20, 20.85), (-6.80, -6.40, 23.20), 2.5),
        (( 9.80, -5.20, 18.80), ( 8.80, -6.40, 22.00), 2.6),
        (( 0.20, -6.40, 31.60), ( 1.38, -7.98, 35.15), 2.9),
    ]
    for (ax, ay, az), (bx, by, bz), hw in stair_segs:
        d, t = sd_segment_2d(gx, gz, ax, az, bx, bz)
        end_fade = smoothstep(0.06, 0.22, t) * (1.0 - smoothstep(0.78, 0.94, t))
        if d < hw + 2.4 and end_fade > 0.001:
            w_s = (1.0 - smoothstep(hw * 0.78, hw + 2.2, d)) * end_fade
            target_y = ay + (by - ay) * t - 0.36
            h = h * (1.0 - w_s) + target_y * w_s

    return h


# ---- BMesh Solid Architectural Helpers ----
def add_box(bm, center_g, size_g, yaw_deg=0.0):
    res = bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size_g
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    M = Matrix.Translation(g2b(center_g[0], center_g[1], center_g[2])) @ R
    for v in res["verts"]:
        v.co = M @ Vector((v.co.x * sx, v.co.y * sz, v.co.z * sy))
    return res["verts"]


def add_cylinder(bm, center_g, radius, height, segs=8, yaw_deg=0.0):
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=radius, depth=height
    )
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    M = Matrix.Translation(g2b(center_g[0], center_g[1], center_g[2])) @ R
    for v in res["verts"]:
        v.co = M @ v.co
    return res["verts"]


def add_finial_post(bm, pos_g, h=1.08, w=0.34, yaw_deg=0.0):
    """Carved stone balustrade corner post with cap molding & lotus finial."""
    px, py, pz = pos_g
    add_box(bm, (px, py + h * 0.5, pz), (w, h, w), yaw_deg=yaw_deg)
    add_box(bm, (px, py + h + 0.05, pz), (w * 1.24, 0.10, w * 1.24), yaw_deg=yaw_deg)
    res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=w * 0.42)
    bc = g2b(px, py + h + 0.21, pz)
    for v in res["verts"]:
        v.co += bc


def add_balustrade_run(bm, p0_g, p1_g, rail_h=0.88, thick=0.26, post_step=3.2):
    """Carved stone parapet wall + coping cap + evenly spaced finial posts between p0 and p1."""
    a = Vector(p0_g)
    b = Vector(p1_g)
    d = b - a
    horiz_len = math.hypot(d.x, d.z)
    if horiz_len < 0.2:
        return
    yaw_deg = math.degrees(math.atan2(d.x, d.z)) - 90.0  # local +X along run
    mid = (a + b) * 0.5
    # Main wall body + slightly wider coping cap
    add_box(bm, (mid.x, mid.y + rail_h * 0.46, mid.z), (horiz_len, rail_h * 0.92, thick), yaw_deg=yaw_deg)
    add_box(bm, (mid.x, mid.y + rail_h + 0.04, mid.z), (horiz_len + 0.08, 0.11, thick * 1.32), yaw_deg=yaw_deg)
    n_posts = max(1, int(round(horiz_len / post_step)))
    for k in range(n_posts + 1):
        t = k / float(n_posts)
        pt = a.lerp(b, t)
        add_finial_post(bm, (pt.x, pt.y, pt.z), h=rail_h + 0.16, w=thick * 1.32, yaw_deg=yaw_deg)


def add_sculpted_staircase(bm_treads, bm_cheeks, p_top_g, p_bot_g, width, step_count, cheek_w=0.36, skirt_depth=3.0):
    """Build real sculpted stone stair treads (visual) + solid stone retaining foundation & stepped cheek walls!"""
    a = Vector(p_top_g)
    b = Vector(p_bot_g)
    horiz = Vector((b.x - a.x, 0.0, b.z - a.z))
    h_len = horiz.length
    fwd = horiz / max(1e-5, h_len)
    right = Vector((-fwd.z, 0.0, fwd.x))
    yaw_deg = math.degrees(math.atan2(fwd.x, fwd.z))

    # 1. Individual crisp carved stone treads (bm_treads -> visual only, Godot smooth ramp carries feet!)
    run_per = h_len / float(step_count)
    rise_per = (a.y - b.y) / float(step_count)
    for i in range(step_count):
        t_mid = (i + 0.5) / float(step_count)
        cx = a.x + (b.x - a.x) * t_mid
        cz = a.z + (b.z - a.z) * t_mid
        top_y = a.y - i * rise_per
        # Thick stepped block plunging cleanly into foundation so there are zero air gaps!
        h_blk = rise_per + 0.42
        add_box(bm_treads, (cx, top_y - h_blk * 0.5, cz), (width, h_blk, run_per + 0.06), yaw_deg=yaw_deg)

    # 2. Solid watertight under-stair masonry foundation + flanking stepped stone cheek parapets (bm_cheeks -> SOLID!)
    hw_in = width * 0.5
    hw_out = hw_in + cheek_w
    for side in (-1.0, 1.0):
        # Continuous inclined cheek curb flanking left & right of stairs
        c_off = right * (side * (hw_in + cheek_w * 0.5))
        t0 = g2b((a + c_off - right * (cheek_w * 0.5)).x, a.y + 0.42, (a + c_off - right * (cheek_w * 0.5)).z)
        t1 = g2b((a + c_off + right * (cheek_w * 0.5)).x, a.y + 0.42, (a + c_off + right * (cheek_w * 0.5)).z)
        t2 = g2b((b + c_off + right * (cheek_w * 0.5)).x, b.y + 0.42, (b + c_off + right * (cheek_w * 0.5)).z)
        t3 = g2b((b + c_off - right * (cheek_w * 0.5)).x, b.y + 0.42, (b + c_off - right * (cheek_w * 0.5)).z)
        pts_top = [t0, t1, t2, t3]
        pts_bot = [Vector((p.x, p.y, p.z - skirt_depth)) for p in pts_top]
        vt = [bm_cheeks.verts.new(p) for p in pts_top]
        vb = [bm_cheeks.verts.new(p) for p in pts_bot]
        bm_cheeks.faces.new((vt[0], vt[1], vt[2], vt[3]))
        bm_cheeks.faces.new((vb[3], vb[2], vb[1], vb[0]))
        for k in range(4):
            nk = (k + 1) % 4
            bm_cheeks.faces.new((vb[k], vb[nk], vt[nk], vt[k]))
        # Top & bottom stone finial posts on cheek walls
        for end_p in (a, b):
            ep = end_p + c_off
            add_finial_post(bm_cheeks, (ep.x, ep.y, ep.z), h=0.72, w=cheek_w * 1.18, yaw_deg=yaw_deg)

    # Solid masonry core underneath treads so side view of mountain stairs is 100% solid rock-wall!
    t0 = g2b((a - right * hw_out).x, a.y - 0.16, (a - right * hw_out).z)
    t1 = g2b((a + right * hw_out).x, a.y - 0.16, (a + right * hw_out).z)
    t2 = g2b((b + right * hw_out).x, b.y - 0.16, (b + right * hw_out).z)
    t3 = g2b((b - right * hw_out).x, b.y - 0.16, (b - right * hw_out).z)
    vt = [bm_cheeks.verts.new(p) for p in (t0, t1, t2, t3)]
    vb = [bm_cheeks.verts.new(Vector((p.x, p.y, p.z - skirt_depth))) for p in (t0, t1, t2, t3)]
    bm_cheeks.faces.new((vt[0], vt[1], vt[2], vt[3]))
    bm_cheeks.faces.new((vb[3], vb[2], vb[1], vb[0]))
    for k in range(4):
        nk = (k + 1) % 4
        bm_cheeks.faces.new((vb[k], vb[nk], vt[nk], vt[k]))


def add_faceted_granite_rock(bm, pos_g, radii_g, yaw_deg=0.0, seed=1):
    """Angular planar-fractured granite outcrop (authentic 《逸剑风云决》 sharp rock facets, NOT muddy spheres!)."""
    rng = random.Random(seed)
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    rx, ry, rz = radii_g
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    bc = g2b(pos_g[0], pos_g[1], pos_g[2])
    # Generate 5 crisp fracture planes for flat angular rock ledges
    planes = []
    for _ in range(5):
        n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.35, 1.0))).normalized()
        d = rng.uniform(0.62, 0.86)
        planes.append((n, d))
    for v in res["verts"]:
        p = v.co.copy()
        # Flatten top slightly for mossy shelf + shear angular fracture planes
        if p.z > 0.58:
            p.z = 0.58 + (p.z - 0.58) * 0.26
        for n, d in planes:
            proj = p.dot(n)
            if proj > d:
                p -= n * (proj - d) * 0.72
        p.x *= rx * (0.92 + 0.16 * math.sin(p.y * 3.1 + seed))
        p.y *= rz * (0.92 + 0.16 * math.cos(p.x * 2.9 - seed))
        p.z *= ry
        v.co = (R @ p) + bc


def finalize_bm(bm, col, name, mat, smooth=False, force_up=False, add_uv=False):
    if force_up:
        bm.normal_update()
        for f in bm.faces:
            if f.normal.z < 0.0:
                f.normal_flip()
    else:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if add_uv and not bm.loops.layers.uv:
        uv_layer = bm.loops.layers.uv.new("UVMap")
        for f in bm.faces:
            n = f.normal
            for loop in f.loops:
                co = loop.vert.co
                if abs(n.z) >= max(abs(n.x), abs(n.y)):
                    loop[uv_layer].uv = (co.x * 0.25, co.y * 0.25)
                elif abs(n.x) >= abs(n.y):
                    loop[uv_layer].uv = (co.y * 0.25, co.z * 0.25)
                else:
                    loop[uv_layer].uv = (co.x * 0.25, co.z * 0.25)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    return ob


def main():
    reset_scene_clean()
    col = bpy.context.scene.collection

    # Semantic Zero-Texture Material Slots resolved by Godot `pixel_palette.gd`!
    mat_terrain   = make_mat("Mat_TerrainSplat",    (0.36, 0.48, 0.32, 1.0), 0.94)
    mat_pavers    = make_mat("Mat_CourtyardPavers", (0.72, 0.70, 0.64, 1.0), 0.90)
    mat_pav_deck  = make_mat("Mat_PavilionStone",   (0.78, 0.76, 0.70, 1.0), 0.88)
    mat_carved    = make_mat("Mat_CarvedStone",     (0.62, 0.65, 0.66, 1.0), 0.90)
    mat_retaining = make_mat("Mat_BridgeLimestone", (0.58, 0.61, 0.60, 1.0), 0.90)
    mat_granite   = make_mat("Mat_GraniteFacetRock",(0.44, 0.48, 0.49, 1.0), 0.92)
    mat_water     = make_mat("Mat_PixelWater",      (0.18, 0.56, 0.62, 1.0), 0.20)

    # ------------------------------------------------------------------
    # 1. CONTINUOUS 196x196 ASYMMETRIC TERRAIN MESH (SOLID, extended edges -> zero void corners!)
    # ------------------------------------------------------------------
    bm_t = bmesh.new()
    x0, x1, z0, z1 = -74.0, 80.0, -58.0, 88.0
    nx, nz = 196, 196
    grid_v = []
    for iz in range(nz + 1):
        gz = z0 + (z1 - z0) * (iz / float(nz))
        row = []
        for ix in range(nx + 1):
            gx = x0 + (x1 - x0) * (ix / float(nx))
            gy = terrain_height(gx, gz)
            row.append(bm_t.verts.new(g2b(gx, gy, gz)))
        grid_v.append(row)
    for iz in range(nz):
        for ix in range(nx):
            v00 = grid_v[iz][ix]
            v10 = grid_v[iz][ix + 1]
            v11 = grid_v[iz + 1][ix + 1]
            v01 = grid_v[iz + 1][ix]
            bm_t.faces.new((v00, v10, v11, v01))
    finalize_bm(bm_t, col, "WorldV2_Terrain", mat_terrain, smooth=True, force_up=True)

    # ------------------------------------------------------------------
    # 2. NW ASKING-THE-DAO PEAK PLAZA, PAVILION PLINTH & CARVED BALUSTRADES
    # ------------------------------------------------------------------
    bm_pavers = bmesh.new()
    bm_carved = bmesh.new()
    bm_treads = bmesh.new()
    bm_pavdeck = bmesh.new()

    # Peak Plaza core: center (-14.0, -12.0), top Y = +5.40, rotated +28 deg facing SE!
    # Deep masonry foundation wall plunging 4.8m down into the cliff rock
    add_box(bm_carved, (-14.0, 5.40 - 2.40 - 0.14, -12.0), (15.8, 4.80, 14.6), yaw_deg=28.0)
    # Crisp flagstone deck cap (top Y = +5.40)
    add_box(bm_pavers, (-14.0, 5.40 - 0.08, -12.0), (15.4, 0.16, 14.2), yaw_deg=28.0)

    # Raised Octagonal Asking-the-Dao Pavilion Plinth (pulled 1.2m NW so pavilion steps & plinth steps sit 100% cleanly apart!)
    add_cylinder(bm_carved, (-17.4, 6.68 - 1.10 - 0.12, -16.8), 4.55, 2.20, segs=8, yaw_deg=28.0)
    add_cylinder(bm_pavdeck, (-17.4, 6.68 - 0.07, -16.8), 4.42, 0.14, segs=8, yaw_deg=28.0)
    # Dragon Stele carved plinth on E cliff edge
    add_box(bm_carved, (-7.6, 5.40 + 0.18, -12.0), (1.75, 0.36, 1.45), yaw_deg=-24.0)

    # Carved Stone Balustrades framing Peak Plaza (rotated +28 deg, leaving open SE stair mouth!)
    ca, sa = math.cos(math.radians(28.0)), math.sin(math.radians(28.0))
    def peak_pt(lx, lz, y=5.40):
        # Inverse of local transform: dx = lx*ca + lz*sa, dz = -lx*sa + lz*ca
        return (-14.0 + lx * ca + lz * sa, y, -12.0 - lx * sa + lz * ca)

    # North, West, East, and split South cliff parapets (leaves clean 4.0m SE stair opening around lx=0, lz=+7.0!)
    add_balustrade_run(bm_carved, peak_pt(-7.5, -6.9), peak_pt( 7.5, -6.9), rail_h=0.90)  # North rim
    add_balustrade_run(bm_carved, peak_pt(-7.5, -6.9), peak_pt(-7.5,  6.9), rail_h=0.90)  # West rim
    add_balustrade_run(bm_carved, peak_pt( 7.5, -6.9), peak_pt( 7.5,  6.9), rail_h=0.90)  # East rim
    add_balustrade_run(bm_carved, peak_pt(-7.5,  6.9), peak_pt(-2.1,  6.9), rail_h=0.90)  # South-West rim
    add_balustrade_run(bm_carved, peak_pt( 2.1,  6.9), peak_pt( 7.5,  6.9), rail_h=0.90)  # South-East rim

    # Peak Pavilion plinth steps (Y=+6.68 -> +5.40, 6 carved treads cleanly clear of Pavilion front stairs & Taiji ring!)
    add_sculpted_staircase(bm_treads, bm_carved, (-14.95, 6.68, -13.15), (-13.65, 5.40, -11.15), width=3.1, step_count=6, cheek_w=0.32, skirt_depth=2.0)

    # ------------------------------------------------------------------
    # 3. S-CURVE MOUNTAIN STONE STAIRS + CANTILEVERED MID-CLIFF VIEWING DECK
    # ------------------------------------------------------------------
    # Leg 1: Peak Plaza SE mouth -> Mid-Cliff Pine Viewing Deck (Y=+5.40 -> +1.80)
    add_sculpted_staircase(bm_treads, bm_carved, (-10.62, 5.40, -5.64), (-5.20, 1.80, -1.20), width=3.5, step_count=16, cheek_w=0.38, skirt_depth=4.0)

    # Cantilevered Mid-Cliff Pine Viewing Deck (center (-2.5, +1.80, +1.4), radius 4.45m)
    add_cylinder(bm_carved, (-2.5, 1.80 - 2.60 - 0.14, 1.4), 4.55, 5.20, segs=12)
    add_cylinder(bm_pavers, (-2.5, 1.80 - 0.08, 1.4), 4.42, 0.16, segs=12)
    # Curved stone balustrade around the scenic E/SE/N cliff rim of Mid-Cliff Deck (leaving NW & SW stair openings!)
    deck_angles = [-95, -60, -25, 10, 45, 80, 115]
    for i in range(len(deck_angles) - 1):
        a0 = math.radians(deck_angles[i])
        a1 = math.radians(deck_angles[i + 1])
        r = 4.22
        p0 = (-2.5 + math.cos(a0) * r, 1.80, 1.4 + math.sin(a0) * r)
        p1 = (-2.5 + math.cos(a1) * r, 1.80, 1.4 + math.sin(a1) * r)
        add_balustrade_run(bm_carved, p0, p1, rail_h=0.86, thick=0.24, post_step=2.6)

    # Leg 2a: Mid-Cliff Deck -> Switchback Landing (Y=+1.80 -> -1.70)
    add_sculpted_staircase(bm_treads, bm_carved, (-4.85, 1.80, 5.10), (-7.80, -1.70, 9.20), width=3.3, step_count=15, cheek_w=0.36, skirt_depth=4.0)

    # Switchback Stone Landing (-8.4, -1.70, 10.6)
    add_box(bm_carved, (-8.4, -1.70 - 2.20 - 0.14, 10.6), (4.8, 4.40, 3.4), yaw_deg=-6.0)
    add_box(bm_pavers, (-8.4, -1.70 - 0.08, 10.6), (4.5, 0.16, 3.1), yaw_deg=-6.0)
    # West cliff parapet on switchback landing
    add_balustrade_run(bm_carved, (-10.6, -1.70, 9.1), (-10.4, -1.70, 12.1), rail_h=0.84, thick=0.24, post_step=2.8)

    # Leg 2b: Switchback Landing -> NW Mountain Gate Terrace (Y=-1.70 -> -5.20)
    add_sculpted_staircase(bm_treads, bm_carved, (-8.45, -1.70, 12.15), (-8.50, -5.20, 17.20), width=3.3, step_count=15, cheek_w=0.36, skirt_depth=3.6)

    # ------------------------------------------------------------------
    # 4. TWO-TIER CASCADING QINGLAN TOWN MASONRY TERRACES & GRAND STEPS
    # ------------------------------------------------------------------
    # (a) Upper NW Mountain Gate Terrace (-8.5, -5.20, +19.0) + Grand Steps down to Camphor Plaza (Y=-6.40)
    add_box(bm_carved, (-8.5, -5.20 - 1.40 - 0.10, 19.0), (8.6, 2.80, 4.0), yaw_deg=0.0)
    add_box(bm_pavers, (-8.5, -5.20 - 0.06, 19.0), (8.3, 0.12, 3.7), yaw_deg=0.0)
    add_sculpted_staircase(bm_treads, bm_carved, (-8.0, -5.20, 20.85), (-6.8, -6.40, 23.20), width=3.9, step_count=6, cheek_w=0.34, skirt_depth=2.0)

    # (b) Upper NE Zuiyunju Inn Terrace (+11.8, -5.20, +14.6, yaw=-14 deg) + Grand Steps down to Old Street!
    add_box(bm_carved, (11.8, -5.20 - 1.40 - 0.10, 14.6), (14.4, 2.80, 8.8), yaw_deg=-14.0)
    add_box(bm_pavers, (11.8, -5.20 - 0.06, 14.6), (14.0, 0.12, 8.4), yaw_deg=-14.0)
    add_sculpted_staircase(bm_treads, bm_carved, (9.8, -5.20, 18.80), (8.8, -6.40, 22.00), width=4.2, step_count=6, cheek_w=0.36, skirt_depth=2.0)
    # Low carved terrace curb overlooking the plaza along the Inn terrace front (split around grand stairs)
    ci, si = math.cos(math.radians(-14.0)), math.sin(math.radians(-14.0))
    def inn_pt(lx, lz, y=-5.20):
        return (11.8 + lx * ci + lz * si, y, 14.6 - lx * si + lz * ci)
    add_balustrade_run(bm_carved, inn_pt(-6.9, 4.1), inn_pt(-3.3, 4.1), rail_h=0.72, thick=0.24, post_step=3.2)
    add_balustrade_run(bm_carved, inn_pt( 2.2, 4.1), inn_pt( 6.9, 4.1), rail_h=0.72, thick=0.24, post_step=3.2)

    # (c) Curved South Town Retaining Wall (SouthTerrace_* -> mat_retaining_wall with mossy ashlar!)
    bm_ret = bmesh.new()
    # Curved stone retaining ledge stepping cleanly from town (Y=-6.40) down to valley (Y=-7.98)
    # Left of south steps (X = -19.. -2.4) and Right of south steps (X = +3.2.. +18.5)
    for seg_xs in ([-19.0, -14.5, -10.0, -5.8, -2.3], [3.1, 6.8, 10.8, 14.6, 18.2]):
        for i in range(len(seg_xs) - 1):
            xa, xb = seg_xs[i], seg_xs[i + 1]
            za = river_center_z(xa) - 7.75
            zb = river_center_z(xb) - 7.75
            cx, cz = (xa + xb) * 0.5, (za + zb) * 0.5
            seg_len = math.hypot(xb - xa, zb - za) + 0.35
            yaw = math.degrees(math.atan2(xb - xa, zb - za)) - 90.0
            add_box(bm_ret, (cx, -7.26, cz), (seg_len, 1.85, 0.92), yaw_deg=yaw)
            # Crisp ashlar stone coping slab along top of retaining wall
            add_box(bm_ret, (cx, -6.36, cz), (seg_len + 0.06, 0.16, 1.08), yaw_deg=yaw)

    # Grand South Plaza-to-Bridge Steps (Y=-6.40 -> -7.98, 7 carved treads joining seamlessly onto north bridgehead!)
    add_sculpted_staircase(bm_treads, bm_carved, (0.20, -6.40, 31.60), (1.38, -7.98, 35.15), width=4.4, step_count=7, cheek_w=0.38, skirt_depth=2.2)

    # Solid mossy ashlar bridgehead embankment wings anchoring the 17-deg stone arch bridge (center Z=40.40) into both banks!
    cb, sb = math.cos(math.radians(17.0)), math.sin(math.radians(17.0))
    def bridge_pt(lx, lz, y=-7.98):
        return (3.0 + lx * cb + lz * sb, y, 40.40 - lx * sb + lz * cb)
    for end_z in (-5.2, 5.2):
        for side_x in (-2.9, 2.9):
            bp = bridge_pt(side_x, end_z, -8.52)
            add_box(bm_ret, bp, (2.2, 1.45, 1.6), yaw_deg=17.0)

    # Century Village Camphor octagonal carved stone curb at (-2.2, -6.40, +24.8)
    add_cylinder(bm_carved, (-2.2, -6.40 + 0.24, 24.8), 1.66, 0.56, segs=8)

    finalize_bm(bm_pavers,  col, "WorldV2_StonePlazas_SOLID", mat_pavers, smooth=False, add_uv=True)
    finalize_bm(bm_pavdeck, col, "WorldV2_PavilionDeck_SOLID", mat_pav_deck, smooth=False, add_uv=True)
    finalize_bm(bm_carved,  col, "WorldV2_MasonryWalls_SOLID", mat_carved, smooth=False, add_uv=True)
    finalize_bm(bm_ret,     col, "SouthTerrace_RetainingWall_SOLID", mat_retaining, smooth=False, add_uv=True)
    finalize_bm(bm_treads,  col, "MtnStairV2_Step_Treads", mat_carved, smooth=False, add_uv=True)

    # ------------------------------------------------------------------
    # 5. ANGULAR PLANAR-FRACTURED GRANITE RIVERBANK & CLIFF OUTCROPS (SOLID)
    # ------------------------------------------------------------------
    bm_rock = bmesh.new()
    rock_specs = [
        # Bridgehead & S-bend riverbank granite ledges (matching world_v2_valley_concept.jpg!)
        ((-2.4,  0, 39.2), (1.85, 1.15, 1.35),  24.0, 101),
        ((-5.8,  0, 40.6), (2.10, 1.20, 1.40), -18.0, 102),
        (( 8.6,  0, 37.2), (2.25, 1.30, 1.55),  15.0, 103),
        ((12.4,  0, 36.2), (2.40, 1.45, 1.65), -28.0, 104),
        ((19.6,  0, 34.4), (3.10, 2.20, 2.30),  12.0, 105),  # East cliff canyon shoulder behind waterwheel
        ((21.8,  0, 38.2), (2.80, 1.95, 2.10), -35.0, 106),
        ((-2.2,  0, 48.2), (1.75, 0.95, 1.30),  42.0, 107),  # South-west grassy shore boulder
        (( 8.8,  0, 44.4), (1.80, 1.05, 1.35), -14.0, 108),  # South-east shore rock beneath maple
        ((-15.8, 0, 49.4), (2.15, 1.25, 1.60),  32.0, 109),  # West cove far bank boulder
        # Dramatic NW Cliff & S-Stair shoulder granite crags (matching world_v2_overview_concept.jpg!)
        ((-14.2, 0, -1.8), (3.40, 2.60, 2.60),  18.0, 110),
        ((-22.8, 0, -4.5), (3.80, 2.90, 2.80), -22.0, 111),
        (( 2.6,  0,  3.2), (3.20, 2.40, 2.40),  35.0, 112),
        ((-1.4,  0, 11.2), (2.70, 1.95, 2.10), -12.0, 113),
        (( 2.4,  0, 15.8), (2.20, 1.45, 1.70),  28.0, 114),
        ((-16.2, 0,  8.5), (3.10, 2.30, 2.30), -30.0, 115),
    ]
    for (rx, _, rz), rads, yaw, sd in rock_specs:
        gy = terrain_height(rx, rz)
        add_faceted_granite_rock(bm_rock, (rx, gy + rads[1] * 0.22 - 0.32, rz), rads, yaw_deg=yaw, seed=sd)
    finalize_bm(bm_rock, col, "WorldV2_GraniteOutcrops_SOLID", mat_granite, smooth=False, add_uv=True)

    # ------------------------------------------------------------------
    # 6. FLOW-ALIGNED S-BEND JADE STREAM WATER RIBBON (VISUAL ONLY)
    # ------------------------------------------------------------------
    bm_w = bmesh.new()
    uv_w = bm_w.loops.layers.uv.new("UVMap")
    wx0, wx1, wsegs = -68.0, 74.0, 112
    wy = -8.65
    prev_pair = None
    prev_u = 0.0
    for i in range(wsegs + 1):
        t = i / float(wsegs)
        gx = wx0 + (wx1 - wx0) * t
        rz = river_center_z(gx)
        hw = river_half_width(gx) + 2.2
        v_n = bm_w.verts.new(g2b(gx, wy, rz - hw))
        v_s = bm_w.verts.new(g2b(gx, wy, rz + hw))
        u_cur = t * 14.0
        if prev_pair is not None:
            f = bm_w.faces.new((prev_pair[0], prev_pair[1], v_s, v_n))
            uvs = [(prev_u, 0.0), (prev_u, 1.0), (u_cur, 1.0), (u_cur, 0.0)]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_w].uv = uv
        prev_pair = (v_n, v_s)
        prev_u = u_cur
    finalize_bm(bm_w, col, "WorldV2_JadeStream_NOCOL", mat_water, smooth=False, force_up=True)

    # Export clean zero-texture high-craft terrain GLB
    out_path = os.path.join(OUT_DIR, "world_v2_terrain.glb")
    bpy.ops.object.select_all(action='DESELECT')
    for o in col.objects:
        if o.type == 'MESH':
            o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
    )
    print(f"BUILT_V2_TERRAIN world_v2_terrain.glb -> {os.path.getsize(out_path)/1024.0:.1f} KB")


if __name__ == "__main__":
    main()
