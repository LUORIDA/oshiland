"""Build 《欧世兰德传奇 2.0》 Asymmetric Greybox World Skeleton (Blender 5.2 LTS).
Follows the 《无日港》 greybox-first architecture:
  1. Breaks ALL rigid central-axis symmetry with diagonal Xianxia topography:
     - NW High Cliff Asking-the-Dao Peak (-14, +5.2, -12), facing SE (+28 deg)
     - S-curve Zigzag Mountain Stone Stairs via cantilevered Mid-Cliff Pine Deck (-2.5, +1.6, +2.0)
     - Two-tier Cascading Qinglan Town:
         * Upper NE Inn Terrace (+11.5, -5.2, +14.5) & NW Gate Terrace (-8.5, -5.2, +16.2)
         * Curved 12-deg Old Street opening into off-center Camphor Plaza (-2.2, -6.4, +24.8)
     - NE-to-SW S-bend Jade Stream with 17-deg angled Stone Arch Bridge (+3.0, -7.2, +40.4),
       recessed West Fisherman Cove Pier (-10.5, -8.0, +43.5), East Cliff Waterwheel Mill (+16.2, -7.85, +37.5),
       and angled South Roadside Pavilion (+12.8, -7.85, +51.2) + SW Bamboo Trail.
  2. Strict Hard-Base vs Free-Eave separation:
     - `GB_Terrain`, `GB_Paths_And_Stairs`, `GB_BuildingBases_SOLID` -> SOLID physics collision
     - `GB_Roofs_And_Eaves_NOCOL`, `GB_Trees_NOCOL`, `GB_Water_NOCOL` -> visual silhouette only (zero snagging!)

Exports:
  - assets/models/world_v2_greybox.glb

Run:
  & "D:\Blender\blender.exe" --background --python d:\project\XianxiaHD2D\blender_assets\build_world_v2_greybox.py
"""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

OUT_DIR = r"d:\project\XianxiaHD2D\assets\models"
os.makedirs(OUT_DIR, exist_ok=True)


def g2b(gx, gy, gz):
    """Convert Godot (X east, Y up, Z south) -> Blender (X east, Y north=-Z, Z up=Y)."""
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


def make_mat(name, rgba, rough=0.88):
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
    dx = px - (ax + vx * t)
    dz = pz - (az + vz * t)
    return math.hypot(dx, dz), t


# ---- S-bend Jade Stream centerline (NE waterfall canyon -> angled bridge -> SW bamboo cove) ----
def river_center_z(gx):
    return 43.0 - 0.30 * (gx - 3.0) - 2.6 * math.cos((gx - 3.0) * 0.11)


def river_half_width(gx):
    # Slightly wider serene cove at west fisherman pier (x ~ -11), tighter canyon under east waterwheel (x ~ +16)
    cove = 1.65 * math.exp(-((gx + 11.0) / 5.5) ** 2)
    canyon = -0.65 * math.exp(-((gx - 16.5) / 5.0) ** 2)
    return 4.35 + cove + canyon


# ---- Analytical continuous asymmetric 2.0 topography heightfield (Godot Y in meters) ----
def terrain_height(gx, gz):
    # 1. Base regional gradient: NW highland massif sloping down toward SE valley
    h = -6.40
    # Broad NW mountain massif rise
    nw_d = math.hypot((gx + 19.0) * 0.85, (gz + 17.0) * 0.90)
    h += 12.2 * (1.0 - smoothstep(10.0, 32.0, nw_d))
    # Distant dramatic N & NE misty mountain backdrop ridge (frames town from 25 deg camera!)
    north_ridge = (1.0 - smoothstep(-10.0, 12.0, gz + 0.18 * gx)) * (9.5 + 3.2 * math.sin(gx * 0.09 + 0.8) + 1.8 * math.cos(gx * 0.21))
    h = max(h, -5.8 + north_ridge)

    # Organic rolling terrain undulation outside flat settlements
    undul = 0.55 * math.sin(gx * 0.11 + gz * 0.09) + 0.32 * math.cos(gx * 0.23 - gz * 0.17)
    h += undul

    # 2. Carve NW Asking-the-Dao Cliff Peak Plateau (-14, +5.20, -12), rotated +28 deg facing SE
    # Matches Blender Matrix.Rotation(+yaw_deg, 'Z'): local_x = dx*cos(a) - dz*sin(a), local_z = dx*sin(a) + dz*cos(a)
    ca, sa = math.cos(math.radians(28.0)), math.sin(math.radians(28.0))
    lx = (gx + 14.0) * ca - (gz + 12.0) * sa
    lz = (gx + 14.0) * sa + (gz + 12.0) * ca
    peak_box = max(abs(lx) - 8.2, abs(lz) - 7.6)
    w_peak = 1.0 - smoothstep(0.0, 5.2, peak_box)
    h = h * (1.0 - w_peak) + 5.20 * w_peak

    # 3. Halfway Cantilevered Pine Viewing Deck (-2.5, +1.60, +2.0)
    d_mid = math.hypot(gx + 2.5, gz - 2.0)
    w_mid = 1.0 - smoothstep(3.2, 6.8, d_mid)
    h = h * (1.0 - w_mid) + 1.60 * w_mid

    # 4. Town Lower Main Terrace & Off-Center Camphor Plaza (Y = -6.40, curved 12 deg street belt)
    town_z_center = 24.5 + 0.14 * gx
    town_edge = max(abs(gx - 2.0) - 21.5, abs(gz - town_z_center) - 8.0)
    w_town = 1.0 - smoothstep(0.0, 5.0, town_edge)
    h = h * (1.0 - w_town) + (-6.40) * w_town

    # 5. Upper Town Terraces (Y = -5.20):
    #    - Upper NE Inn Terrace (+11.5, -5.20, +14.5) -> Zuiyunju Inn overlooks entire town!
    inn_d = max(abs(gx - 12.0) - 8.5, abs(gz - 14.5) - 4.8)
    w_inn = 1.0 - smoothstep(0.0, 2.8, inn_d)
    h = h * (1.0 - w_inn) + (-5.20) * w_inn
    #    - Upper NW Gate Terrace (-8.5, -5.20, +16.2) -> Mountain Gate landing from S-stairs
    gate_d = max(abs(gx + 9.5) - 6.8, abs(gz - 16.0) - 4.0)
    w_gate = 1.0 - smoothstep(0.0, 2.8, gate_d)
    h = h * (1.0 - w_gate) + (-5.20) * w_gate

    # 6. South Valley Terrace (Y = -8.00) south of town retaining curve
    rz = river_center_z(gx)
    retaining_z = rz - 7.4
    w_valley = smoothstep(retaining_z - 1.2, retaining_z + 1.6, gz)
    valley_base = -8.00 + 0.22 * math.sin(gx * 0.14) * smoothstep(52.0, 68.0, gz)
    # East cliff shoulder rises smoothly beside waterwheel canyon (x > +17.5)
    east_rise = 3.2 * smoothstep(17.5, 29.0, gx) * (1.0 - smoothstep(46.0, 60.0, gz))
    valley_y = valley_base + east_rise
    h = h * (1.0 - w_valley) + valley_y * w_valley

    # 7. Crisp S-bend Jade Stream channel cut (water surface Y = -8.65, bed Y = -9.60)
    r_dist = abs(gz - rz)
    r_hw = river_half_width(gx)
    w_river = 1.0 - smoothstep(r_hw - 1.15, r_hw + 0.55, r_dist)
    h = h * (1.0 - w_river) + (-9.60) * w_river

    # 8. Gentle S-stair corridor earth bedding so stair undersides sit seamlessly into hillside
    stair_segs = [
        ((-9.6, 5.20, -4.8), (-2.8, 1.60,  1.6), 3.6),
        ((-4.2, 1.60,  4.4), (-7.8, -1.80, 10.2), 3.4),
        ((-7.8, -1.80, 10.2), (-8.5, -5.20, 16.2), 3.4),
    ]
    for (ax, ay, az), (bx, by, bz), hw in stair_segs:
        d, t = sd_segment_2d(gx, gz, ax, az, bx, bz)
        if d < hw + 3.2:
            w_s = 1.0 - smoothstep(hw * 0.65, hw + 3.0, d)
            target_y = ay + (by - ay) * t - 0.18
            h = h * (1.0 - w_s) + target_y * w_s

    return h


# ---- BMesh solid helper builders (strict CCW / recalculated outward normals!) ----
def add_box(bm, center_g, size_g, yaw_deg=0.0):
    res = bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size_g
    R = Matrix.Rotation(math.radians(-yaw_deg), 4, 'Z')  # Godot +Y yaw -> Blender -Z? Wait: verify rotation!
    # In Godot, +yaw rotates +Z toward +X (counter-clockwise looking down +Y).
    # In Blender (X east, Y=-Z north, Z=Y up), rotating counter-clockwise looking down +Z rotates +X toward +Y (-Z),
    # which is ALSO counter-clockwise looking from above! So Godot +yaw == Blender +Z rotation!
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    T = Matrix.Translation(g2b(center_g[0], center_g[1], center_g[2]))
    M = T @ R
    for v in res["verts"]:
        # Box dimensions in Blender: X=sx, Y=sz, Z=sy
        v.co = M @ Vector((v.co.x * sx, v.co.y * sz, v.co.z * sy))
    return res["verts"]


def add_cylinder(bm, center_g, radius, height, segs=12):
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=radius, depth=height
    )
    bc = g2b(center_g[0], center_g[1], center_g[2])
    for v in res["verts"]:
        v.co += bc
    return res["verts"]


def add_ramp_segment(bm, p0_g, p1_g, width, skirt_depth=2.4):
    """Build a clean, watertight solid inclined stone ramp flush-joined at p0_g -> p1_g (zero flipped normals!)."""
    a = Vector((p0_g[0], p0_g[1], p0_g[2]))
    b = Vector((p1_g[0], p1_g[1], p1_g[2]))
    horiz = Vector((b.x - a.x, 0.0, b.z - a.z))
    fwd = horiz.normalized()
    # Left/Right perpendicular to fwd in Godot XZ (right = (-fwd.z, 0, fwd.x) so right x fwd points +Y!)
    right = Vector((-fwd.z, 0.0, fwd.x))
    hw = width * 0.5

    # Build closed wedge prism: p0 -> p1 at exact deck heights (slight 0.12m overlap into decks at identical Y!)
    a_p = a - fwd * 0.12
    b_p = b + fwd * 0.12
    t0 = g2b((a_p - right * hw).x, a_p.y, (a_p - right * hw).z)
    t1 = g2b((a_p + right * hw).x, a_p.y, (a_p + right * hw).z)
    t2 = g2b((b_p + right * hw).x, b_p.y, (b_p + right * hw).z)
    t3 = g2b((b_p - right * hw).x, b_p.y, (b_p - right * hw).z)

    b0 = Vector((t0.x, t0.y, t0.z - skirt_depth))
    b1 = Vector((t1.x, t1.y, t1.z - skirt_depth))
    b2 = Vector((t2.x, t2.y, t2.z - skirt_depth))
    b3 = Vector((t3.x, t3.y, t3.z - skirt_depth))

    vt = [bm.verts.new(p) for p in (t0, t1, t2, t3)]
    vb = [bm.verts.new(p) for p in (b0, b1, b2, b3)]
    # Watertight 6-face prism; recalc_face_normals on closed manifold guarantees 100% outward normals!
    bm.faces.new((vt[0], vt[1], vt[2], vt[3]))
    bm.faces.new((vb[3], vb[2], vb[1], vb[0]))
    for i in range(4):
        ni = (i + 1) % 4
        bm.faces.new((vb[i], vb[ni], vt[ni], vt[i]))


def add_curved_arch_bridge(bm, center_g, length, width, arch_rise, yaw_deg):
    """Build a smooth walkable arched stone bridge rotated by yaw_deg across the S-bend stream."""
    segs = 12
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    bc = g2b(center_g[0], center_g[1], center_g[2])
    M = Matrix.Translation(bc) @ R
    hw = width * 0.5

    rings = []
    for i in range(segs + 1):
        t = i / float(segs)
        u = (t - 0.5) * length  # along bridge length (Blender Y = -Godot Z)
        arch_z = arch_rise * math.sin(t * math.pi)
        deck_t = 0.45 + 0.35 * (1.0 - math.sin(t * math.pi))
        pts = [
            Vector((-hw, -u, arch_z)),
            Vector(( hw, -u, arch_z)),
            Vector(( hw, -u, arch_z - deck_t)),
            Vector((-hw, -u, arch_z - deck_t)),
        ]
        rings.append([bm.verts.new(M @ p) for p in pts])

    for i in range(segs):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(4):
            nj = (j + 1) % 4
            bm.faces.new((r0[j], r0[nj], r1[nj], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])


def add_gable_roof(bm, center_g, width, depth, ridge_h, yaw_deg=0.0):
    """Non-colliding greybox gable eave silhouette hovering cleanly over building base."""
    hw, hd = width * 0.5, depth * 0.5
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    M = Matrix.Translation(g2b(center_g[0], center_g[1], center_g[2])) @ R
    pts = [
        Vector((-hw, -hd, 0.0)),
        Vector(( hw, -hd, 0.0)),
        Vector(( hw,  hd, 0.0)),
        Vector((-hw,  hd, 0.0)),
        Vector((-hw, 0.0, ridge_h)),
        Vector(( hw, 0.0, ridge_h)),
    ]
    v = [bm.verts.new(M @ p) for p in pts]
    bm.faces.new((v[0], v[1], v[2], v[3]))
    bm.faces.new((v[0], v[1], v[5], v[4]))
    bm.faces.new((v[2], v[3], v[4], v[5]))
    bm.faces.new((v[3], v[0], v[4]))
    bm.faces.new((v[1], v[2], v[5]))


def add_hip_pavilion_roof(bm, center_g, radius, height, sides=8, yaw_deg=0.0):
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=sides,
        radius1=radius, radius2=0.14, depth=height
    )
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    M = Matrix.Translation(g2b(center_g[0], center_g[1] + height * 0.5, center_g[2])) @ R
    for v in res["verts"]:
        v.co = M @ v.co


def add_tree_anchor(bm, pos_g, trunk_h, crown_r, crown_h, lobes=3):
    """Visual greybox hero tree anchor (trunk + sculpted crown mass) to evaluate sightlines & framing."""
    gy = terrain_height(pos_g[0], pos_g[2])
    add_cylinder(bm, (pos_g[0], gy + trunk_h * 0.5 - 0.3, pos_g[2]), 0.24, trunk_h + 0.6, segs=8)
    for k in range(lobes):
        ang = k * (math.tau / max(1, lobes)) + 0.4
        ox = math.cos(ang) * crown_r * 0.36 if lobes > 1 else 0.0
        oz = math.sin(ang) * crown_r * 0.36 if lobes > 1 else 0.0
        oy = crown_h * (0.28 * (k % 2))
        res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        bc = g2b(pos_g[0] + ox, gy + trunk_h + oy, pos_g[2] + oz)
        for v in res["verts"]:
            v.co = Vector((v.co.x * crown_r * 0.72, v.co.y * crown_r * 0.72, v.co.z * crown_h * 0.58)) + bc


def finalize_bm(bm, col, name, mat, smooth=False, force_up=False):
    if force_up:
        bm.normal_update()
        for f in bm.faces:
            if f.normal.z < 0.0:
                f.normal_flip()
    else:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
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

    # Semantic 《无日港》 Greybox Materials (zero textures, instant readability!)
    mat_ground = make_mat("Mat_GB_Ground",      (0.38, 0.48, 0.35, 1.0), 0.94)
    mat_path   = make_mat("Mat_GB_Path",        (0.74, 0.71, 0.65, 1.0), 0.90)
    mat_solid  = make_mat("Mat_GB_SolidBase",   (0.78, 0.46, 0.31, 1.0), 0.88)
    mat_roof   = make_mat("Mat_GB_Roof",        (0.86, 0.82, 0.70, 1.0), 0.85)
    mat_water  = make_mat("Mat_GB_Water",       (0.22, 0.54, 0.60, 1.0), 0.25)
    mat_pine   = make_mat("Mat_GB_TreePine",    (0.20, 0.36, 0.24, 1.0), 0.92)
    mat_maple  = make_mat("Mat_GB_TreeMaple",   (0.72, 0.24, 0.16, 1.0), 0.92)
    mat_willow = make_mat("Mat_GB_TreeWillow",  (0.42, 0.58, 0.26, 1.0), 0.92)
    mat_camph  = make_mat("Mat_GB_TreeCamphor", (0.26, 0.45, 0.24, 1.0), 0.92)

    # ------------------------------------------------------------------
    # 1. CONTINUOUS ASYMMETRIC TERRAIN MESH (GB_Terrain -> SOLID)
    # ------------------------------------------------------------------
    bm_t = bmesh.new()
    x0, x1, z0, z1 = -54.0, 58.0, -40.0, 74.0
    nx, nz = 128, 128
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
            # Strict upward-facing CCW winding in Blender (X east, Y=-Z north: ix+ is +X, iz+ is -Y -> (v00, v10, v11, v01) points +Z!)
            v00 = grid_v[iz][ix]
            v10 = grid_v[iz][ix + 1]
            v11 = grid_v[iz + 1][ix + 1]
            v01 = grid_v[iz + 1][ix]
            bm_t.faces.new((v00, v10, v11, v01))
    finalize_bm(bm_t, col, "GB_Terrain", mat_ground, smooth=True, force_up=True)

    # ------------------------------------------------------------------
    # 2. WALKABLE STONE PATHS, S-CURVE MOUNTAIN STAIRS, DECKS & ANGLED BRIDGE (SOLID)
    # ------------------------------------------------------------------
    bm_p = bmesh.new()

    # 2a. NW Asking-the-Dao Cliff Plaza & Raised Pavilion Octagonal Plinth (top Y = +5.40, rotated +28 deg SE!)
    add_box(bm_p, (-14.0, 4.90, -12.0), (15.6, 1.00, 14.4), yaw_deg=28.0)
    add_cylinder(bm_p, (-16.6, 5.95, -15.6), 4.6, 1.40, segs=8)  # Raised Pavilion deck Y=+6.65
    add_ramp_segment(bm_p, (-14.8, 6.65, -13.0), (-13.2, 5.40, -10.5), 3.2, 1.6)  # Pavilion steps
    add_box(bm_p, (-7.4, 5.95, -12.2), (1.8, 1.30, 1.4), yaw_deg=28.0)  # Dragon Stele plinth on E cliff edge

    # 2b. S-Curve Zigzag Mountain Stairs + Cantilevered Mid-Cliff Pine Viewing Deck (all ramps 23-35 deg, exact rim-to-rim!)
    add_ramp_segment(bm_p, (-10.62, 5.40, -5.64), (-5.20, 1.80, -1.20), 3.6, 2.8)  # Leg 1 (27.5 deg)
    add_cylinder(bm_p, (-2.5, 0.80, 1.4), 4.4, 2.00, segs=12)                      # Mid-Cliff Pine Deck top Y=+1.80
    add_ramp_segment(bm_p, (-4.85, 1.80, 5.10), (-7.80, -1.70, 9.20), 3.4, 2.8)    # Leg 2a (34.5 deg)
    add_box(bm_p, (-8.4, -2.45, 10.6), (4.6, 1.50, 3.2), yaw_deg=-6.0)             # Switchback landing top Y=-1.70
    add_ramp_segment(bm_p, (-8.45, -1.70, 12.15), (-8.50, -5.20, 17.20), 3.4, 2.6) # Leg 2b (34.7 deg)

    # 2c. Upper Town Terraces -> Lower Off-Center Camphor Plaza Stairs
    add_box(bm_p, (-8.5, -5.80, 19.0), (8.2, 1.20, 3.8), yaw_deg=0.0)              # NW Mountain Gate Terrace Y=-5.20
    add_ramp_segment(bm_p, (-8.0, -5.20, 20.85), (-6.8, -6.36, 23.20), 4.0, 1.6)   # Gate steps down to Plaza (24 deg)
    add_box(bm_p, (11.5, -5.80, 14.6), (14.0, 1.20, 8.6), yaw_deg=-14.0)           # NE Upper Inn Terrace Y=-5.20
    add_ramp_segment(bm_p, (9.8, -5.20, 18.8), (8.8, -6.36, 22.0), 4.2, 1.6)       # Inn grand steps down to Old St

    # 2d. Gently Curved 12-deg Old Street & Asymmetric Camphor Plaza (top Y=-6.36)
    add_box(bm_p, (-10.0, -6.70, 25.0), (14.4, 0.68, 7.8), yaw_deg=10.0)           # West street wing
    add_cylinder(bm_p, (-1.8, -6.70, 25.6), 7.6, 0.68, segs=12)                    # Asymmetric Camphor Plaza core
    add_box(bm_p, (10.5, -6.70, 26.2), (16.4, 0.68, 7.4), yaw_deg=-10.0)           # East angled old street
    # South retaining bank steps down to Angled Bridge North Approach (exact rim-to-rim into bridge north apron!)
    add_ramp_segment(bm_p, (0.2, -6.36, 32.0), (1.15, -7.96, 35.3), 4.4, 2.0)

    # 2e. 17-deg Angled Stone Arch Bridge across S-bend Jade Stream!
    add_curved_arch_bridge(bm_p, (3.0, -7.96, 41.2), length=12.8, width=4.2, arch_rise=1.22, yaw_deg=17.0)

    # 2f. West Recessed Fisherman Pier, East Waterwheel Deck & South Diverging Paths
    add_box(bm_p, (-10.8, -8.35, 44.0), (5.6, 0.72, 4.6), yaw_deg=-14.0)       # West Fisherman Pier
    add_box(bm_p, (15.8, -8.25, 37.8), (5.8, 0.90, 4.2), yaw_deg=16.0)         # East Mill Wharf
    add_box(bm_p, (7.6, -8.12, 48.2), (8.2, 0.28, 3.0), yaw_deg=-34.0)         # SE trail -> Roadside Pavilion
    add_box(bm_p, (-1.8, -8.12, 49.4), (10.5, 0.28, 2.8), yaw_deg=24.0)        # SW trail -> Bamboo Grove

    finalize_bm(bm_p, col, "GB_Paths_And_Stairs", mat_path, smooth=False)

    # ------------------------------------------------------------------
    # 3. BUILDING HARD BASES (SOLID COLLISION) vs FREE EAVES & ROOFS (NO COLLISION!)
    # ------------------------------------------------------------------
    bm_s = bmesh.new()  # Hard bases ONLY -> solid collision!
    bm_r = bmesh.new()  # Roofs & overhanging eaves -> ZERO collision!

    # (a) Asking-the-Dao Octagonal Pavilion (NW High Cliff, facing SE +28 deg)
    add_cylinder(bm_s, (-16.6, 7.25, -15.6), 2.4, 1.2, segs=8)                 # Core base/altar footprint
    add_hip_pavilion_roof(bm_r, (-16.6, 10.6, -15.6), 4.8, 2.8, sides=8, yaw_deg=28.0)

    # (b) NW Mountain Gate Archway (wide 4.8m clear span, twin pillar footings SOLID, upper lintel roof NOCOL)
    add_box(bm_s, (-11.3, -4.10, 19.0), (0.85, 2.2, 0.85), yaw_deg=0.0)
    add_box(bm_s, ( -5.7, -4.10, 19.0), (0.85, 2.2, 0.85), yaw_deg=0.0)
    add_gable_roof(bm_r, (-8.5, -1.40, 19.0), 6.8, 2.2, 1.35, yaw_deg=0.0)

    # (c) Upper NE Two-Story Zuiyunju Inn (踞高临街, angled -14 deg overlooking plaza & river!)
    add_box(bm_s, (12.2, -3.40, 13.6), (11.2, 3.6, 6.2), yaw_deg=-14.0)        # Ground floor hard base
    add_box(bm_r, (12.2, -0.35, 13.8), (12.2, 2.6, 7.0), yaw_deg=-14.0)        # 2nd-story cantilevered gallery
    add_gable_roof(bm_r, (12.2, 0.95, 13.8), 13.6, 8.2, 2.8, yaw_deg=-14.0)

    # (d) West Protruding Blacksmith Shop (+10 deg, lively street stagger!)
    add_box(bm_s, (-13.0, -4.85, 20.6), (6.6, 3.1, 4.8), yaw_deg=10.0)
    add_gable_roof(bm_r, (-13.0, -3.25, 20.6), 8.0, 6.2, 2.1, yaw_deg=10.0)

    # (e) East Recessed Silk & General Shop (-12 deg, creates charming alley pocket!)
    add_box(bm_s, (15.5, -4.85, 22.8), (6.8, 3.1, 4.8), yaw_deg=-12.0)
    add_gable_roof(bm_r, (15.5, -3.25, 22.8), 8.2, 6.2, 2.1, yaw_deg=-12.0)

    # (f) Asymmetric Framing Cottages (staggered heights & angles, zero mirror symmetry!)
    add_box(bm_s, (-18.5, -4.20, 14.5), (5.8, 3.0, 4.4), yaw_deg=22.0)
    add_gable_roof(bm_r, (-18.5, -2.65, 14.5), 7.0, 5.6, 1.9, yaw_deg=22.0)

    add_box(bm_s, (22.6, -4.40, 18.8), (6.0, 3.0, 4.6), yaw_deg=-26.0)
    add_gable_roof(bm_r, (22.6, -2.85, 18.8), 7.2, 5.8, 1.9, yaw_deg=-26.0)

    # (g) Staggered Market Stalls (Tea Stall overlooking East river cliff, Produce Stall near West plaza)
    add_box(bm_s, (6.4, -5.85, 28.4), (3.0, 1.1, 1.6), yaw_deg=-16.0)
    add_gable_roof(bm_r, (6.4, -3.65, 28.4), 3.8, 2.8, 0.9, yaw_deg=-16.0)

    add_box(bm_s, (-8.4, -5.85, 27.6), (3.0, 1.1, 1.6), yaw_deg=12.0)
    add_gable_roof(bm_r, (-8.4, -3.65, 27.6), 3.8, 2.8, 0.9, yaw_deg=12.0)

    # (h) Off-Center Camphor Stone Curb Base (SOLID curb only; wide umbrella canopy NOCOL!)
    add_cylinder(bm_s, (-2.2, -6.10, 24.8), 1.68, 0.72, segs=8)

    # (i) East Cliff Waterwheel Mill (angled +16 deg tucked into NE waterfall canyon!)
    add_box(bm_s, (16.4, -6.45, 35.6), (5.4, 2.8, 4.0), yaw_deg=16.0)
    add_gable_roof(bm_r, (16.4, -5.00, 35.6), 6.6, 5.2, 1.8, yaw_deg=16.0)
    # Iconic giant waterwheel disc placeholder on west mill flank
    add_cylinder(bm_s, (19.6, -6.70, 36.8), 2.1, 0.55, segs=12)

    # (j) South Bank Angled Roadside Rest Pavilion (+12.8, -7.85, +51.2, facing NW toward Bridge & Peak!)
    add_box(bm_s, (12.8, -7.75, 51.2), (4.8, 0.55, 4.8), yaw_deg=-22.0)        # Raised stone base
    add_hip_pavilion_roof(bm_r, (12.8, -4.65, 51.2), 3.8, 2.0, sides=4, yaw_deg=-22.0)

    finalize_bm(bm_s, col, "GB_BuildingBases_SOLID", mat_solid, smooth=False)
    finalize_bm(bm_r, col, "GB_Roofs_And_Eaves_NOCOL", mat_roof, smooth=False)

    # ------------------------------------------------------------------
    # 4. ASYMMETRIC HERO TREE SILHOUETTE ANCHORS (NO COLLISION -> COMPOSITION CHECK!)
    # ------------------------------------------------------------------
    bm_pine, bm_maple, bm_willow, bm_camph = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()

    # Hero Crimson Maples (diagonal visual rhythm: NW Peak flank, Mid-cliff bend, East bridgehead!)
    for mp in ((-22.5, 0, -10.5), (-6.5, 0, -2.5), (12.5, 0, 41.5), (-16.5, 0, 24.5)):
        add_tree_anchor(bm_maple, mp, trunk_h=3.4, crown_r=2.3, crown_h=2.4, lobes=3)

    # Hero Huangshan Pines (dramatic NW ridge skyline + cantilevered pine on mid-cliff viewing deck!)
    for pp in (
        (-25.0, 0, -20.5), (-18.0, 0, -23.0), (-9.5, 0, -21.5), (-3.0, 0, -16.5),
        (-5.8, 0, 1.8), (4.5, 0, 8.5), (23.5, 0, 11.5), (-22.0, 0, 32.0), (22.5, 0, 48.0),
    ):
        add_tree_anchor(bm_pine, pp, trunk_h=5.2, crown_r=2.1, crown_h=3.2, lobes=3)

    # Hero Weeping Willows (asymmetric riverside framing: West pier cove & far east bend, NOT mirrored!)
    for wp in ((-14.2, 0, 41.0), (-5.2, 0, 45.8), (11.2, 0, 34.5)):
        add_tree_anchor(bm_willow, wp, trunk_h=3.6, crown_r=2.4, crown_h=2.5, lobes=3)

    # Century Village Camphor (golden-ratio plaza centerpiece at (-2.2, -6.4, +24.8))
    add_tree_anchor(bm_camph, (-2.2, 0, 24.8), trunk_h=4.6, crown_r=3.6, crown_h=2.8, lobes=4)

    # SW Bamboo Grove mass framing the foreground bottom-left
    for bp in ((-14.5, 0, 54.0), (-11.8, 0, 56.5), (-17.0, 0, 51.5), (-9.2, 0, 58.2)):
        add_tree_anchor(bm_willow, bp, trunk_h=5.4, crown_r=1.35, crown_h=2.8, lobes=2)

    finalize_bm(bm_pine,   col, "GB_Trees_Pine_NOCOL",    mat_pine,   smooth=True)
    finalize_bm(bm_maple,  col, "GB_Trees_Maple_NOCOL",   mat_maple,  smooth=True)
    finalize_bm(bm_willow, col, "GB_Trees_Willow_NOCOL",  mat_willow, smooth=True)
    finalize_bm(bm_camph,  col, "GB_Trees_Camphor_NOCOL", mat_camph,  smooth=True)

    # ------------------------------------------------------------------
    # 5. S-BEND JADE STREAM WATER RIBBON (GB_Water_NOCOL)
    # ------------------------------------------------------------------
    bm_w = bmesh.new()
    wx0, wx1, wsegs = -48.0, 50.0, 64
    wy = -8.65
    prev_pair = None
    for i in range(wsegs + 1):
        gx = wx0 + (wx1 - wx0) * (i / float(wsegs))
        rz = river_center_z(gx)
        hw = river_half_width(gx) + 1.8
        v_n = bm_w.verts.new(g2b(gx, wy, rz - hw))
        v_s = bm_w.verts.new(g2b(gx, wy, rz + hw))
        if prev_pair is not None:
            bm_w.faces.new((prev_pair[0], prev_pair[1], v_s, v_n))
        prev_pair = (v_n, v_s)
    finalize_bm(bm_w, col, "GB_Water_NOCOL", mat_water, smooth=False, force_up=True)

    # Export clean zero-texture greybox GLB
    out_path = os.path.join(OUT_DIR, "world_v2_greybox.glb")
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
    )
    print(f"BUILT_V2_GREYBOX world_v2_greybox.glb -> {os.path.getsize(out_path)/1024.0:.1f} KB")


if __name__ == "__main__":
    main()
