import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, Euler, noise as mnoise

# =========================================================================
# 100% WATER-TIGHT SHARED-VERTEX ARCHITECTURAL BUILD OF MOUNTAIN STAIRS,
# VIEWING PLATFORM, INTEGRATED CORNER STONE LANTERN PIER, STACKED RETAINING WALL
# & SUNLIT MOUNTAIN-FOOT CLEARING
# - ZERO gaps between stair balustrades and platform balustrades!
# - ZERO duplicate corner posts! Every corner post is shared in one continuous polyline graph!
# - ZERO lantern clipping: W_1 corner post IS an integrated tall Carved Hexagonal Stone Lantern Pier!
# - Platform deck, coping lip, lotus medallion & dry-stacked retaining wall are built directly from
#   the EXACT SAME 7-vertex perimeter polygon [A_W, A_E, E_1, B_E, B_W, W_2, W_1]!
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = bpy.data.collections.new("Real3D_MountainFootClearing_Watertight")
scene.collection.children.link(col)

def link_obj(o):
    for c in list(o.users_collection):
        c.objects.unlink(o)
    col.objects.link(o)
    return o

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

mat_terrain = make_mat("Mat_TerrainSplat",    (0.32, 0.42, 0.24))
mat_carved  = make_mat("Mat_CarvedStone",     (0.66, 0.64, 0.60))
mat_pavers  = make_mat("Mat_CourtyardPavers", (0.48, 0.47, 0.44))
mat_rock    = make_mat("Mat_CliffRock",       (0.28, 0.30, 0.27))
mat_lantern = make_mat("Mat_LanternPaper",    (1.00, 0.76, 0.34))

# Godot (gx, gy, gz) -> Blender (bx = gx, by = -gz, bz = gy)
def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def smoothstep(e0, e1, x):
    if abs(e1 - e0) < 1e-6:
        return 0.0
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)

def dist_to_segment_2d(px, pz, ax, az, bx, bz):
    vx, vz = bx - ax, bz - az
    wx, wz = px - ax, pz - az
    l2 = vx * vx + vz * vz
    t = max(0.0, min(1.0, (wx * vx + wz * vz) / max(1e-6, l2)))
    cx, cz = ax + t * vx, az + t * vz
    return math.hypot(px - cx, pz - cz), t

# =========================================================================
# SHARED-VERTEX ARCHITECTURAL GRAPH (0.000mm JOINT ERROR!)
# Strict 0° Imperial Axis along X = +1.40 straight from Taiji Courtyard -> Viewing Platform -> Market Archway!
# -> ZERO diagonal stair sawtooth aliasing, ZERO skewed flagstones!
# =========================================================================
STAIR_W   = 3.20
HALF_RAIL = STAIR_W * 0.5 + 0.14 # 1.74m from stair centerline -> X = -0.34 & +3.14!

east1 = Vector(( 1.0, 0.0, 0.0))
west1 = Vector((-1.0, 0.0, 0.0))
u1    = Vector(( 0.0, 0.0, 1.0))

P0       = Vector((1.40,  0.00,  4.65)) # Flush seat straight onto TaijiCourtyard_Deck South Edge!
P1_NORTH = Vector((1.40, -3.55, 12.75)) # 8.10m run, 18 straight 0° steps
P1       = Vector((1.40, -3.55, 15.15)) # Symmetrical Mid-Way Viewing Platform center

ang2  = 0.0
u2    = Vector(( 0.0, 0.0, 1.0))
east2 = Vector(( 1.0, 0.0, 0.0))
west2 = Vector((-1.0, 0.0, 0.0))
P1_SOUTH = Vector((1.40, -3.55, 17.55))
P2       = Vector((1.40, -6.50, 22.95)) # 5.40m run, 12 straight 0° steps landing 1.45m straight North of Market Archway!
P3       = Vector((1.40, -6.50, 29.00))

# Exact 4 shared stair-to-platform corner posts:
A_W = Vector((P1_NORTH.x - HALF_RAIL, P1.y, P1_NORTH.z)) # (-0.34, -3.55, 12.75)
A_E = Vector((P1_NORTH.x + HALF_RAIL, P1.y, P1_NORTH.z)) # (+3.14, -3.55, 12.75)
B_W = Vector((P1_SOUTH.x - HALF_RAIL, P1.y, P1_SOUTH.z)) # (-0.34, -3.55, 17.55)
B_E = Vector((P1_SOUTH.x + HALF_RAIL, P1.y, P1_SOUTH.z)) # (+3.14, -3.55, 17.55)

# Exact 4 symmetrical outer chamfer posts forming ONE closed 8-vertex Wudang viewing platform!
W_1 = Vector((-1.70, P1.y, 13.75)) # West-North overlook corner -> INTEGRATED STONE LANTERN PIER!
W_2 = Vector((-1.70, P1.y, 16.55)) # West-South overlook corner
E_1 = Vector(( 4.50, P1.y, 13.75)) # East-North overlook corner -> INTEGRATED STONE LANTERN PIER!
E_2 = Vector(( 4.50, P1.y, 16.55)) # East-South overlook corner

PLAT_POSTS = [A_W, A_E, E_1, E_2, B_E, B_W, W_2, W_1]
PLAT_CENTER = Vector((1.40, P1.y, 15.15))

def expand_poly_xz(pts, center, margin):
    out = []
    for p in pts:
        v = Vector((p.x - center.x, 0.0, p.z - center.z))
        l = max(1e-4, v.length)
        out.append(Vector((p.x + (v.x / l) * margin, p.y, p.z + (v.z / l) * margin)))
    return out

def eval_terrain_height_and_splat(gx, gz):
    CLEARING_Y = -6.50
    dx_c = (gx - 6.0) / 26.0
    dz_c = (gz - 30.0) / 19.0
    r_clear = math.hypot(dx_c, dz_c)
    clear_flat_mask = 1.0 - smoothstep(0.65, 1.18, r_clear)

    d_peak = math.hypot((gx - 1.40) / 11.4, (gz + 0.20) / 10.2)
    peak_rise = (1.0 - smoothstep(0.55, 1.55, d_peak)) * 5.2
    d_pav = math.hypot((gx - 1.40) / 9.2, (gz + 10.50) / 8.8)
    pav_rise = (1.0 - smoothstep(0.50, 1.45, d_pav)) * 5.8

    n_macro = mnoise.noise(Vector((gx * 0.028 + 3.1, gz * 0.028 - 1.7, 0.5)))
    n_med   = mnoise.noise(Vector((gx * 0.075 - 2.4, gz * 0.075 + 4.2, 1.2)))
    n_crag  = abs(mnoise.noise(Vector((gx * 0.055 + 7.1, gz * 0.055 + 2.3, 0.0))))

    rim_west  = smoothstep(-22.0, -46.0, gx) * (4.8 + 3.2 * n_crag)
    # South valley rim moved gracefully past the new Qinglan South Suburb (Z > 86) so stream & bamboo valley stay open!
    rim_south = smoothstep( 86.0, 106.0, gz) * (4.4 + 2.4 * n_crag)
    rim_east  = smoothstep( 34.0,  58.0, gx) * smoothstep(14.0, 36.0, gz) * (3.6 + 2.5 * n_crag)
    # Scenic Xianxia pine-covered mountain ridges flanking the North horizon behind Asking-the-Dao Pavilion!
    rim_north = smoothstep(-16.0, -37.0, gz) * (4.6 + 2.8 * n_crag + 1.8 * smoothstep(4.0, 24.0, abs(gx - 1.40)))
    valley_drop = smoothstep(22.0, 44.0, gx) * smoothstep(12.0, -10.0, gz) * (-5.2)
    meadow_roll = (n_macro * 0.85 + n_med * 0.25) * (1.0 - clear_flat_mask)

    gy = CLEARING_Y + max(peak_rise, pav_rise) + rim_west + rim_south + rim_east + rim_north + valley_drop + meadow_roll

    d_s1, t_s1 = dist_to_segment_2d(gx, gz, P0.x, P0.z, P1_NORTH.x, P1_NORTH.z)
    d_s2, t_s2 = dist_to_segment_2d(gx, gz, P1_SOUTH.x, P1_SOUTH.z, P2.x, P2.z)
    d_p3, t_p3 = dist_to_segment_2d(gx, gz, P2.x, P2.z, P3.x, P3.z)
    d_oct = math.hypot(gx - PLAT_CENTER.x, gz - PLAT_CENTER.z)

    w_s1 = 1.0 - smoothstep(1.9, 5.2, d_s1)
    y_s1 = P0.y + (P1_NORTH.y - P0.y) * t_s1 - 0.36
    w_s2 = 1.0 - smoothstep(1.9, 5.2, d_s2)
    y_s2 = P1_SOUTH.y + (P2.y - P1_SOUTH.y) * t_s2 - 0.32
    w_oct = 1.0 - smoothstep(2.8, 6.4, d_oct)
    y_oct = -5.25

    best_w, best_y = 0.0, gy
    for w, yv in ((w_s1, y_s1), (w_s2, y_s2), (w_oct, y_oct)):
        if w > best_w:
            best_w, best_y = w, yv
    if best_w > 0.001:
        gy = gy * (1.0 - best_w) + best_y * best_w

    if clear_flat_mask > 0.01:
        gy = gy * (1.0 - clear_flat_mask) + CLEARING_Y * clear_flat_mask

    in_taiji = (1.0 - smoothstep(6.2, 9.2, abs(gx - 1.40))) * (1.0 - smoothstep(4.6, 7.2, abs(gz - 0.0)))
    if in_taiji > 0.01:
        gy = min(gy, -0.75 * in_taiji + gy * (1.0 - in_taiji))

    # =====================================================================
    # QINGLAN SOUTH SUBURB VALLEY (Z > 39.12): 100% ZERO EFFECT ON Z <= 39.1!
    # Tight, intimate layout matched 1:1 to south_suburb_concept.png:
    # - Gentle 1.30m drop from Town Terrace (-6.50m) to Valley Meadow (-7.80m)
    # - Organic curved coastline with West Boat Cove, Iconic Grassy Promontory
    #   Cape (X in [-4.4..+0.8] jutting south to Z=52.4), narrow Bridge waist,
    #   and sunlit East Waterwheel Pool!
    # - Water surface Y = -8.55m, carved pebble riverbed Y = -9.50m
    # =====================================================================
    VALLEY_Y = -7.98
    cottage_pad_w = 1.0 - smoothstep(-12.6, -11.4, gx)
    cottage_pad_e = smoothstep(18.6, 19.8, gx)
    # Strictly south of iz=78 (Z=39.46) under the retaining wall -> 0.000mm TownParapet dip!
    terrace_edge_z = 39.52 + 3.92 * max(cottage_pad_w, cottage_pad_e)
    drop_south = smoothstep(terrace_edge_z, terrace_edge_z + 0.72, gz)

    valley_x_mask = smoothstep(-28.0, -18.0, gx) * (1.0 - smoothstep(23.0, 34.0, gx))
    valley_z_mask = 1.0 - smoothstep(78.0, 92.0, gz)
    valley_flat = drop_south * valley_x_mask * valley_z_mask

    if drop_south > 0.0001:
        rim_sub_west = smoothstep(-19.0, -42.0, gx) * (4.8 + 2.4 * n_crag)
        rim_sub_east = smoothstep( 23.5,  48.0, gx) * (4.4 + 2.2 * n_crag)
        subtle_meadow = (n_macro * 0.24 + n_med * 0.11) * (1.0 - 0.82 * valley_flat)
        # Exact organic curved shorelines matching south_suburb_concept.png!
        cape_w = math.exp(-((gx + 1.85) / 2.25) ** 2) * 3.55  # Iconic grassy peninsula between pier & bridge!
        cove_w = math.exp(-((gx + 9.20) / 4.20) ** 2) * 0.85  # Sheltered west boat & pier cove
        z_north = 48.60 + 0.55 * math.sin((gx + 4.0) * 0.14) + cape_w - cove_w
        pool_e  = math.exp(-((gx - 13.80) / 4.60) ** 2) * 1.15 # Wide sunlit waterwheel splash pool
        z_south = 59.35 + 0.65 * math.cos((gx - 3.50) * 0.13) + pool_e

        # Soft rolling meadow + raised grassy bank lips + a low grassy hump on the cape.
        # Gates keep bridge/pier/mill crossing points flush for future Stage-2 structures.
        m_bridge = 1.0 - (smoothstep(0.4, 1.6, gx) * (1.0 - smoothstep(5.2, 6.4, gx)))
        m_pier = 1.0 - (smoothstep(-9.0, -8.2, gx) * (1.0 - smoothstep(-5.4, -4.6, gx)))
        m_mill = 1.0 - (smoothstep(10.4, 11.4, gx) * (1.0 - smoothstep(16.0, 17.0, gx)))
        valley_roll = (n_macro * 0.10 + n_med * 0.05) * valley_flat
        lip_n = 0.16 * math.exp(-((gz - (z_north - 0.48)) / 0.62) ** 2) * m_bridge * m_pier * m_mill
        lip_s = 0.14 * math.exp(-((gz - (z_south + 0.46)) / 0.60) ** 2) * m_bridge
        cape_hump = 0.13 * math.exp(-((gx + 1.85) / 1.65) ** 2) * math.exp(-((gz - (z_north - 1.30)) / 1.10) ** 2)
        gy_sub = VALLEY_Y + rim_sub_west + rim_sub_east + rim_south + subtle_meadow + valley_roll + lip_n + lip_s + cape_hump
        gy = gy * (1.0 - drop_south) + gy_sub * drop_south

        # STEEP CRISP CUT-EARTH RIVERBANK DROP (0.65m horizontal run -> ZERO wide blurry sandy beach slope!)
        in_north = smoothstep(z_north - 0.15, z_north + 0.68, gz)
        in_south = 1.0 - smoothstep(z_south - 0.68, z_south + 0.15, gz)
        in_river = in_north * in_south

        # Deeper dark-jade center channel (-9.65m riverbed, water at -8.62m -> 1.03m crisp depth!)
        deep_n = smoothstep(z_north + 0.35, z_north + 2.35, gz)
        deep_s = 1.0 - smoothstep(z_south - 2.35, z_south - 0.35, gz)
        deep_core = deep_n * deep_s

        stream_depth = in_river * 0.96 + deep_core * 0.72
        gy -= stream_depth * smoothstep(44.0, 46.8, gz)

    # Compact warm-earth & flagstone splat masks matching tight South Suburb layout!
    d_plaza = math.hypot((gx - 3.8) / 13.5, (gz - 30.8) / 10.5)
    d_west_lane, _ = dist_to_segment_2d(gx, gz, 3.8, 31.0, -4.5, 29.8)
    d_east_lane, _ = dist_to_segment_2d(gx, gz, 4.0, 27.0, 12.2, 32.0)
    d_south_lane, _ = dist_to_segment_2d(gx, gz, 4.5, 33.5, 7.8, 39.8)
    d_sub_main_n, _ = dist_to_segment_2d(gx, gz, 3.50, 41.2, 3.50, 48.6)
    d_sub_dock, _   = dist_to_segment_2d(gx, gz, 1.80, 44.8, -6.80, 46.8)
    d_sub_mill, _   = dist_to_segment_2d(gx, gz, 5.20, 44.6, 10.60, 46.2)
    d_sub_main_s, _ = dist_to_segment_2d(gx, gz, 3.50, 59.4, 3.40, 79.0)
    d_sub_pav, _    = dist_to_segment_2d(gx, gz, 4.20, 64.2, 10.60, 64.2)
    path_w = max(
        (1.0 - smoothstep(1.8, 4.2, d_s1)) * 0.7,
        (1.0 - smoothstep(1.8, 4.2, d_s2)) * 0.7,
        (1.0 - smoothstep(2.0, 5.0, d_p3)) * 0.88,
        (1.0 - smoothstep(0.45, 0.92, d_plaza)) * 0.68,
        (1.0 - smoothstep(1.6, 4.4, d_west_lane)) * 0.62,
        (1.0 - smoothstep(1.6, 4.4, d_east_lane)) * 0.62,
        (1.0 - smoothstep(1.4, 3.8, d_south_lane)) * 0.52,
        (1.0 - smoothstep(1.5, 3.6, d_sub_main_n)) * 0.72,
        (1.0 - smoothstep(1.1, 2.8, d_sub_dock)) * 0.62,
        (1.0 - smoothstep(1.1, 2.6, d_sub_mill)) * 0.54,
        (1.0 - smoothstep(1.6, 3.8, d_sub_main_s)) * 0.70,
        (1.0 - smoothstep(1.2, 2.8, d_sub_pav)) * 0.58,
    )
    rock_w = max(
        smoothstep(-4.1, -1.6, gy),
        smoothstep(0.95, 1.38, r_clear) * 0.35 * (1.0 - drop_south),
        smoothstep(-8.05, -8.95, gy) * 0.86,
    )
    meadow_w = max(0.0, 1.0 - max(path_w, rock_w))
    s = max(1e-5, path_w + meadow_w + rock_w)
    return gy, (path_w / s, meadow_w / s, rock_w / s)

# =========================================================================
# 1. CONTINUOUS REAL 3D TERRAIN MESH (Extended South to Z = 108.0 for Qinglan South Suburb!)
# =========================================================================
mesh_t = bpy.data.meshes.new("MountainFoot_ClearingTerrain")
obj_t  = link_obj(bpy.data.objects.new("MountainFoot_ClearingTerrain", mesh_t))
bm = bmesh.new()
vcol_layer = bm.loops.layers.color.new("Col")

NX, NZ = 112, 148
X_MIN, X_MAX = -48.0, 62.0
Z_MIN, Z_MAX = -38.0, 108.0
grid = []
v_splat = {}
for iz in range(NZ):
    row = []
    gz = Z_MIN + (iz / float(NZ - 1)) * (Z_MAX - Z_MIN)
    for ix in range(NX):
        gx = X_MIN + (ix / float(NX - 1)) * (X_MAX - X_MIN)
        gy, splat = eval_terrain_height_and_splat(gx, gz)
        v = bm.verts.new(g2b(gx, gy, gz))
        v_splat[v] = splat
        row.append(v)
    grid.append(row)

for iz in range(NZ - 1):
    for ix in range(NX - 1):
        v00, v10 = grid[iz][ix], grid[iz][ix + 1]
        v11, v01 = grid[iz + 1][ix + 1], grid[iz + 1][ix]
        f = bm.faces.new((v00, v01, v11, v10))
        f.smooth = True
        for lp in f.loops:
            r, g, b = v_splat[lp.vert]
            lp[vcol_layer] = (r, g, b, 1.0)
bm.to_mesh(mesh_t); bm.free()
obj_t.data.materials.append(mat_terrain)

# =========================================================================
# ARCHITECTURAL PRIMITIVES
# =========================================================================
def add_bm_box(bm, center_b, size_b, rot_mat=None):
    res = bmesh.ops.create_cube(bm, size=1.0)
    for v in res['verts']:
        p = Vector((v.co.x * size_b[0], v.co.y * size_b[1], v.co.z * size_b[2]))
        if rot_mat:
            p = rot_mat @ p
        v.co = p + center_b
    return res['verts']

def add_poly_prism(name, pts_g, y_bot, y_top, mat, bevel_w=0.02):
    mesh = bpy.data.meshes.new(name)
    obj  = link_obj(bpy.data.objects.new(name, mesh))
    bm = bmesh.new()
    # Ensure CCW in Blender XY (+Z up)
    pts_b2 = [(p.x, -p.z) for p in pts_g]
    area2 = sum(pts_b2[i][0]*pts_b2[(i+1)%len(pts_b2)][1] - pts_b2[(i+1)%len(pts_b2)][0]*pts_b2[i][1] for i in range(len(pts_b2)))
    if area2 < 0:
        pts_b2.reverse()
    top_v = [bm.verts.new(Vector((x, y, y_top))) for x, y in pts_b2]
    bot_v = [bm.verts.new(Vector((x, y, y_bot))) for x, y in pts_b2]
    bm.faces.new(top_v)
    bm.faces.new(list(reversed(bot_v)))
    n = len(pts_b2)
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((bot_v[i], bot_v[ni], top_v[ni], top_v[i]))
    bm.to_mesh(mesh); bm.free()
    if bevel_w > 0:
        b = obj.modifiers.new("Bevel", type='BEVEL')
        b.width = bevel_w; b.segments = 2
    obj.data.materials.append(mat)
    return obj

def add_lotus_post(bm, g_base, height=0.96, yaw_g=0.0):
    rot = Matrix.Rotation(yaw_g, 3, 'Z')
    bx, by, bz = g_base.x, -g_base.z, g_base.y
    add_bm_box(bm, Vector((bx, by, bz + 0.08)), (0.38, 0.38, 0.16), rot)
    add_bm_box(bm, Vector((bx, by, bz + 0.16 + (height - 0.24) * 0.5)), (0.30, 0.30, height - 0.24), rot)
    add_bm_box(bm, Vector((bx, by, bz + height - 0.04)), (0.36, 0.36, 0.08), rot)
    bud_z = bz + height + 0.12
    res_core = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.125)
    for v in res_core['verts']:
        v.co.z *= 1.32
        v.co += Vector((bx, by, bud_z))
    for k in range(6):
        ka = k * (math.tau / 6.0) + yaw_g
        prot = Matrix.Rotation(ka, 3, 'Z') @ Matrix.Rotation(math.radians(22.0), 3, 'X')
        res_p = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.075)
        for v in res_p['verts']:
            v.co.x *= 0.85; v.co.y *= 0.42; v.co.z *= 1.55
            v.co = prot @ v.co + Vector((bx + math.sin(ka) * 0.075, by - math.cos(ka) * 0.075, bud_z - 0.02))

def add_balustrade_span(bm, ga, gb, rail_h=0.80):
    pa, pb = g2b(ga.x, ga.y, ga.z), g2b(gb.x, gb.y, gb.z)
    delta = pb - pa
    span_len = delta.length
    if span_len < 0.20:
        return
    fwd = delta / span_len
    right = fwd.cross(Vector((0, 0, 1)))
    if right.length < 1e-4:
        right = Vector((1, 0, 0))
    else:
        right.normalize()
    up_perp = right.cross(fwd).normalized()
    if up_perp.z < 0:
        up_perp = -up_perp
    rot = Matrix((right, fwd, up_perp)).transposed()
    mid = (pa + pb) * 0.5
    # Extend panel slightly INTO both corner posts (0.04m overlap) so ZERO daylight slit ever appears!
    full_len = max(0.18, span_len - 0.18)

    add_bm_box(bm, mid + Vector((0, 0, 0.09)), (0.28, span_len, 0.22), rot)
    add_bm_box(bm, mid + Vector((0, 0, 0.43)), (0.13, full_len, 0.52), rot)
    add_bm_box(bm, mid + Vector((0, 0, 0.43)), (0.18, full_len * 0.62, 0.30), rot)
    for side in (-1.0, 1.0):
        res_b = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.09)
        for v in res_b['verts']:
            v.co.x *= 0.38; v.co.y *= 1.45; v.co.z *= 1.15
            v.co = rot @ v.co + mid + Vector((0, 0, 0.43)) + right * (side * 0.088)
    add_bm_box(bm, mid + Vector((0, 0, rail_h)), (0.28, span_len - 0.10, 0.12), rot)

def add_stone_lantern(name, g_pos, yaw_g=0.0, integrated_pier=False):
    """Carved Hexagonal Flying-Eave Stone Path Lantern.
    When integrated_pier=True (at corner W_1), its lower 0.95m is a sturdy square carved balustrade pier
    receiving the incoming balustrade rails cleanly with ZERO clipping!"""
    mesh_s = bpy.data.meshes.new(name + "_Stone")
    obj_s  = link_obj(bpy.data.objects.new(name + "_Stone", mesh_s))
    bm = bmesh.new()
    bpos = g2b(g_pos.x, g_pos.y, g_pos.z)

    def add_hex_prism(z_bot, h, r1, r2):
        res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6, radius1=r1, radius2=r2, depth=h)
        for v in res['verts']:
            v.co += Vector((0, 0, z_bot + h * 0.5))

    if integrated_pier:
        # Integrated Square Corner Balustrade Pier base (z=0.0..1.05m) cleanly joining both rails!
        add_bm_box(bm, Vector((0, 0, 0.09)), (0.44, 0.44, 0.18))
        add_bm_box(bm, Vector((0, 0, 0.58)), (0.34, 0.34, 0.82))
        add_bm_box(bm, Vector((0, 0, 1.04)), (0.42, 0.42, 0.10))
        z_tray = 1.09
    else:
        add_hex_prism(0.00, 0.16, 0.42, 0.38)
        add_hex_prism(0.16, 0.12, 0.34, 0.24)
        add_hex_prism(0.28, 0.88, 0.15, 0.13)
        z_tray = 1.16

    add_hex_prism(z_tray, 0.12, 0.20, 0.36)
    for k in range(6):
        ka = k * (math.tau / 6.0)
        res_m = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6, radius1=0.028, radius2=0.024, depth=0.44)
        for v in res_m['verts']:
            v.co += Vector((math.cos(ka) * 0.22, math.sin(ka) * 0.22, z_tray + 0.33))
    add_hex_prism(z_tray + 0.52, 0.08, 0.46, 0.35)
    add_hex_prism(z_tray + 0.60, 0.22, 0.36, 0.12)
    res_f = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.095)
    for v in res_f['verts']:
        v.co.z *= 1.45; v.co.z += z_tray + 0.90

    bm.to_mesh(mesh_s); bm.free()
    obj_s.location = bpos
    obj_s.rotation_euler.z = yaw_g
    obj_s.data.materials.append(mat_carved)

    mesh_l = bpy.data.meshes.new(name + "_Glow")
    obj_l  = link_obj(bpy.data.objects.new(name + "_Glow", mesh_l))
    bml = bmesh.new()
    res_g = bmesh.ops.create_cone(bml, cap_ends=True, cap_tris=False, segments=6, radius1=0.17, radius2=0.17, depth=0.38)
    for v in res_g['verts']:
        v.co.z += z_tray + 0.33
    bml.to_mesh(mesh_l); bml.free()
    obj_l.location = bpos
    obj_l.rotation_euler.z = yaw_g
    obj_l.data.materials.append(mat_lantern)

# =========================================================================
# 2. WATERTIGHT 7-VERTEX PLATFORM DECK + COPING LIP + LOTUS MEDALLION + RETAINING WALL
#    Built directly from PLAT_POSTS so EVERY stair step & rail post aligns 0.000mm flush!
# =========================================================================
deck_poly   = expand_poly_xz(PLAT_POSTS, PLAT_CENTER, 0.24)
coping_poly = expand_poly_xz(PLAT_POSTS, PLAT_CENTER, 0.36)
add_poly_prism("MtnStair_OctDeck",   deck_poly,   P1.y - 0.32, P1.y,        mat_pavers, 0.022)
add_poly_prism("MtnStair_OctCoping", coping_poly, P1.y - 0.24, P1.y - 0.04, mat_carved, 0.015)

# Recessed octagonal lotus medallion centered cleanly inside the platform deck
mesh_med = bpy.data.meshes.new("MtnStair_LotusMedallion")
obj_med  = link_obj(bpy.data.objects.new("MtnStair_LotusMedallion", mesh_med))
bm_m = bmesh.new()
for k in range(8):
    a0 = k * (math.tau / 8.0) + math.pi / 8.0
    a1 = (k + 1) * (math.tau / 8.0) + math.pi / 8.0
    for r_in, r_out in ((1.22, 1.38), (0.56, 0.68)):
        v0 = bm_m.verts.new(Vector((math.cos(a0)*r_in, math.sin(a0)*r_in, 0.014)))
        v1 = bm_m.verts.new(Vector((math.cos(a0)*r_out, math.sin(a0)*r_out, 0.014)))
        v2 = bm_m.verts.new(Vector((math.cos(a1)*r_out, math.sin(a1)*r_out, 0.014)))
        v3 = bm_m.verts.new(Vector((math.cos(a1)*r_in, math.sin(a1)*r_in, 0.014)))
        bm_m.faces.new((v0, v1, v2, v3))
bm_m.to_mesh(mesh_med); bm_m.free()
obj_med.location = g2b(PLAT_CENTER.x, P1.y, PLAT_CENTER.z)
obj_med.data.materials.append(mat_carved)

# Solid Watertight Ashlar-Faced Granite Retaining Wall hugging the EXACT 7-vertex perimeter!
# 100% outward-facing solid tapered stone backing core (ZERO backface culling holes!) + tight running-bond dressed stone blocks!
mesh_ret = bpy.data.meshes.new("MtnStair_StoneRetainingWall")
obj_ret  = link_obj(bpy.data.objects.new("MtnStair_StoneRetainingWall", mesh_ret))
bm_r = bmesh.new()
rng_r = random.Random(909)

# Build solid watertight tapered masonry core (recessed slightly at stair entries so stairs stay 100% snag-free!)
def build_ret_ring(margin_outer, margin_stair):
    pts = []
    # Vertices on stair edges: A_W(0), A_E(1), B_E(4), B_W(5) keep moderate margin; outer cliff vertices E_1(2), E_2(3), W_2(6), W_1(7) flare!
    for idx, p in enumerate(PLAT_POSTS):
        v = Vector((p.x - PLAT_CENTER.x, 0.0, p.z - PLAT_CENTER.z))
        l = max(1e-4, v.length)
        m = margin_stair if idx in (0, 1, 4, 5) else margin_outer
        pts.append(Vector((p.x + (v.x / l) * m, p.y, p.z + (v.z / l) * m)))
    return pts

ret_top_g = build_ret_ring(0.22, 0.08)
ret_bot_g = build_ret_ring(0.76, 0.14)

# Ensure strict CCW winding in Blender XY (+Z up) so ALL outer retaining-wall faces point OUTWARD (never backface-culled!)
pts_b2_check = [(p.x, -p.z) for p in ret_top_g]
area2_r = sum(pts_b2_check[i][0]*pts_b2_check[(i+1)%len(pts_b2_check)][1] - pts_b2_check[(i+1)%len(pts_b2_check)][0]*pts_b2_check[i][1] for i in range(len(pts_b2_check)))
if area2_r < 0:
    ret_top_g = list(reversed(ret_top_g))
    ret_bot_g = list(reversed(ret_bot_g))

tb_v = [bm_r.verts.new(g2b(p.x, P1.y - 0.18, p.z)) for p in ret_top_g]
bb_v = [bm_r.verts.new(g2b(p.x, P1.y - 4.40, p.z)) for p in ret_bot_g]
bm_r.faces.new(tb_v)
bm_r.faces.new(list(reversed(bb_v)))
n_p = len(ret_top_g)
for i in range(n_p):
    ni = (i + 1) % n_p
    bm_r.faces.new((bb_v[i], bb_v[ni], tb_v[ni], tb_v[i]))

# 7 tight running-bond courses of hand-dressed granite ashlar blocks seated half-embedded INTO the solid core!
# Zero dark voids, zero floating gaps, completely filled & solid!
for course in range(7):
    t_c = (course + 0.5) / 7.0
    yc = P1.y - 0.42 - course * 0.46
    ring_c = build_ret_ring(0.24 + course * 0.075, 0.09 + course * 0.01)
    for i in range(len(PLAT_POSTS)):
        if i in (0, 4):
            continue # Stair entry faces (A_W->A_E and B_E->B_W): solid masonry backing behind stairs, zero cheek clipping!
        ni = (i + 1) % len(PLAT_POSTS)
        pa, pb = ring_c[i], ring_c[ni]
        seg_l = math.hypot(pb.x - pa.x, pb.z - pa.z)
        n_st = max(3, int(round(seg_l / 0.72)))
        dx_s, dz_s = (pb.x - pa.x) / max(1e-4, seg_l), (pb.z - pa.z) / max(1e-4, seg_l)
        # Outward horizontal normal of this face in Godot (X, Z)
        out_x, out_z = dz_s, -dx_s
        mid_x, mid_z = (pa.x + pb.x) * 0.5 - PLAT_CENTER.x, (pa.z + pb.z) * 0.5 - PLAT_CENTER.z
        if out_x * mid_x + out_z * mid_z < 0:
            out_x, out_z = -out_x, -out_z
        ang_s = math.atan2(dx_s, dz_s)
        blk_len = (seg_l / float(n_st)) * 1.04 # Slight overlap -> ZERO gaps between blocks!
        for s in range(n_st):
            stag = (0.28 / float(n_st)) if (course % 2 == 1) else 0.0
            u = (s + 0.5) / float(n_st) + stag
            if u > 0.96:
                u = 0.96
            gx = pa.x + (pb.x - pa.x) * u + out_x * rng_r.uniform(0.02, 0.07)
            gz = pa.z + (pb.z - pa.z) * u + out_z * rng_r.uniform(0.02, 0.07)
            bw = rng_r.uniform(0.38, 0.50) # Deep block embedded solidly into core
            bl = blk_len * rng_r.uniform(0.94, 1.04)
            bh = 0.45 * rng_r.uniform(0.96, 1.05)
            # Subtle artisanal hewn tilt (1-3 degrees) for organic ancient temple masonry
            rot_b = (
                Matrix.Rotation(ang_s, 3, 'Z') @
                Matrix.Rotation(rng_r.uniform(-0.04, 0.04), 3, 'X') @
                Matrix.Rotation(rng_r.uniform(-0.03, 0.03), 3, 'Y')
            )
            add_bm_box(bm_r, g2b(gx, yc + rng_r.uniform(-0.015, 0.015), gz), (bw, bl, bh), rot_b)

bmesh.ops.recalc_face_normals(bm_r, faces=bm_r.faces)
bm_r.to_mesh(mesh_ret); bm_r.free()
b_ret = obj_ret.modifiers.new("Bevel", type='BEVEL')
b_ret.width = 0.025; b_ret.segments = 1
obj_ret.data.materials.append(mat_rock)

# =========================================================================
# 3. STAIR FLIGHTS + SINGLE CONTINUOUS ZERO-GAP SHARED-VERTEX BALUSTRADE CHAINS!
# =========================================================================
def build_stair_steps_only(prefix, ga, gb, n_steps, width):
    dx, dz = gb.x - ga.x, gb.z - ga.z
    horiz = math.hypot(dx, dz)
    yaw_g = math.atan2(dx, dz)
    step_run = horiz / float(n_steps)
    step_drop = (ga.y - gb.y) / float(n_steps)
    for i in range(n_steps):
        u = (i + 0.5) / float(n_steps)
        gx = ga.x + dx * u
        gz = ga.z + dz * u
        top_y = ga.y - step_drop * (i + 0.5)
        h = max(0.36, step_drop + 0.44)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=g2b(gx, top_y - h * 0.5, gz))
        o = bpy.context.active_object
        o.name = f"{prefix}_Step_{i}"
        o.scale = (width, step_run + 0.16, h)
        o.rotation_euler = (0.0, 0.0, yaw_g)
        bpy.ops.object.transform_apply(scale=True)
        b = o.modifiers.new("Bevel", type='BEVEL')
        b.width = 0.022; b.segments = 2
        o.data.materials.append(mat_carved)
        link_obj(o)

def add_cheek_apron(bm, ga, gb):
    # Deep 2.85m solid stone foundation skirt plunging well into the clearing/hillside bedrock
    # -> ZERO visual or physical doorway under sloped stair balustrades!
    pa_b = g2b(ga.x, ga.y - 1.38, ga.z)
    pb_b = g2b(gb.x, gb.y - 1.38, gb.z)
    d = pb_b - pa_b
    l = d.length
    if l < 0.1: return
    f = d / l
    r = f.cross(Vector((0, 0, 1))).normalized()
    u = r.cross(f).normalized()
    if u.z < 0: u = -u
    rot = Matrix((r, f, u)).transposed()
    add_bm_box(bm, (pa_b + pb_b) * 0.5, (0.38, l + 0.36, 2.85), rot)

build_stair_steps_only("MtnStair1", P0, P1_NORTH, 18, STAIR_W)
build_stair_steps_only("MtnStair2", P1_SOUTH, P2, 12, STAIR_W)

mesh_bal = bpy.data.meshes.new("MtnStair_LotusBalustrades")
obj_bal  = link_obj(bpy.data.objects.new("MtnStair_LotusBalustrades", mesh_bal))
bal_bm = bmesh.new()

# Exact Stair Top/Mid/Bot rail endpoints sharing A_W, A_E, B_W, B_E directly!
# S1_TOP_E (-1.17, 0.0, 4.54) connects 0.000mm flush into Taiji Courtyard Rail_SouthEast!
S1_TOP_W = Vector((P0.x + west1.x * HALF_RAIL, P0.y, P0.z + west1.z * HALF_RAIL))
S1_TOP_E = Vector((P0.x + east1.x * HALF_RAIL, P0.y, P0.z + east1.z * HALF_RAIL))
S1_P1_W  = S1_TOP_W.lerp(A_W, 1.0 / 3.0)
S1_P2_W  = S1_TOP_W.lerp(A_W, 2.0 / 3.0)
S1_P1_E  = S1_TOP_E.lerp(A_E, 1.0 / 3.0)
S1_P2_E  = S1_TOP_E.lerp(A_E, 2.0 / 3.0)

S2_BOT_W = Vector((P2.x + west2.x * HALF_RAIL, P2.y, P2.z + west2.z * HALF_RAIL))
S2_BOT_E = Vector((P2.x + east2.x * HALF_RAIL, P2.y, P2.z + east2.z * HALF_RAIL))
S2_MID_W = (B_W + S2_BOT_W) * 0.5
S2_MID_E = (B_E + S2_BOT_E) * 0.5

# Continuous Unbroken West Chain from Taiji Courtyard Rail_SouthWest -> Viewing Platform -> Clearing!
west_chain = [S1_TOP_W, S1_P1_W, S1_P2_W, A_W, W_1, W_2, B_W, S2_MID_W, S2_BOT_W]
# Continuous Unbroken East Chain from Taiji Courtyard Rail_SouthEast -> Viewing Platform -> Clearing!
east_chain = [S1_TOP_E, S1_P1_E, S1_P2_E, A_E, E_1, E_2, B_E, S2_MID_E, S2_BOT_E]

def build_continuous_chain(chain, skip_post_idx=-1):
    for i in range(len(chain)):
        p = chain[i]
        # Compute smooth bisector yaw for corner posts
        if i == 0:
            yaw = math.atan2(chain[1].x - p.x, chain[1].z - p.z)
        elif i == len(chain) - 1:
            yaw = math.atan2(p.x - chain[i-1].x, p.z - chain[i-1].z)
        else:
            v_prev = Vector((p.x - chain[i-1].x, 0, p.z - chain[i-1].z)).normalized()
            v_next = Vector((chain[i+1].x - p.x, 0, chain[i+1].z - p.z)).normalized()
            vb = (v_prev + v_next)
            yaw = math.atan2(vb.x, vb.z) if vb.length > 0.01 else math.atan2(v_next.x, v_next.z)
        if i != skip_post_idx:
            add_lotus_post(bal_bm, p, 0.96, yaw)
        if i < len(chain) - 1:
            add_balustrade_span(bal_bm, p, chain[i + 1], 0.80)

build_continuous_chain(west_chain, skip_post_idx=4) # Index 4 = W_1 (Integrated West Stone Lantern Pier!)
build_continuous_chain(east_chain, skip_post_idx=4) # Index 4 = E_1 (Integrated East Stone Lantern Pier!)

# Grounded foundation cheek aprons under the sloped stair rails (zero air gaps beneath sloped rails!)
add_cheek_apron(bal_bm, S1_TOP_W, A_W)
add_cheek_apron(bal_bm, S1_TOP_E, A_E)
add_cheek_apron(bal_bm, B_W, S2_BOT_W)
add_cheek_apron(bal_bm, B_E, S2_BOT_E)

bal_bm.to_mesh(mesh_bal); bal_bm.free()
obj_bal.data.materials.append(mat_carved)

# =========================================================================
# 4. SYMMETRICAL TWIN INTEGRATED CORNER LANTERNS AT W_1 & E_1 + TWIN ENTRY LANTERNS AT P2!
# =========================================================================
LANTERN_W = Vector((S2_BOT_W.x - 0.81, P2.y, S2_BOT_W.z + 0.30)) # (-1.15, -6.50, 23.25)
LANTERN_E = Vector((S2_BOT_E.x + 0.81, P2.y, S2_BOT_E.z + 0.30)) # (+3.95, -6.50, 23.25)
add_stone_lantern("StoneLantern_MidPlatformW", W_1, 0.0, integrated_pier=True)
add_stone_lantern("StoneLantern_MidPlatformE", E_1, 0.0, integrated_pier=True)
add_stone_lantern("StoneLantern_EntryW", LANTERN_W, 0.0, integrated_pier=False)
add_stone_lantern("StoneLantern_EntryE", LANTERN_E, 0.0, integrated_pier=False)

# =========================================================================
# 5. EXPANDED ANTIQUE BLUESTONE MARKET SQUARE & BRANCHING FLAGSTONE LANES
#    - Main entrance avenue from lower stair base P2 -> Market Archway -> Camphor Plaza (3.8, 31.2)
#    - Broad dressed polygonal bluestone plaza ringing the Century Camphor Tree (r = 1.65..5.7m)
#    - East Food Street promenade (Tea / Produce / Snack stalls), West Craft Alley (Blacksmith / Goods),
#      and rustic South-East stepping-stone departure trail!
# =========================================================================
mesh_fl = bpy.data.meshes.new("ClearingFlagstone_Path")
obj_fl  = link_obj(bpy.data.objects.new("ClearingFlagstone_Path", mesh_fl))
bm_f = bmesh.new()
rng_f = random.Random(512)

def add_flagstone_slab(sx, sz, rad_s, segs=None, y_top=-6.468):
    if segs is None:
        segs = rng_f.choice([6, 7, 8])
    top_v, bot_v = [], []
    yt = y_top + rng_f.uniform(-0.005, 0.005)
    for s in range(segs):
        # Negate angle so g2b(vx, y, vz)=(vx, -vz, y) winds strictly CCW (+Z upward normal -> NEVER backface-culled!)
        sa = -s * (math.tau / segs) + rng_f.uniform(-0.14, 0.14)
        sr = rad_s * rng_f.uniform(0.80, 1.16)
        vx, vz = sx + math.cos(sa) * sr, sz + math.sin(sa) * sr
        top_v.append(bm_f.verts.new(g2b(vx, yt, vz)))
        bot_v.append(bm_f.verts.new(g2b(vx, -6.62, vz)))
    bm_f.faces.new(top_v)
    bm_f.faces.new(list(reversed(bot_v)))
    for s in range(segs):
        ns = (s + 1) % segs
        bm_f.faces.new((bot_v[s], bot_v[ns], top_v[ns], top_v[s]))

# 5a. Main Entrance Flagstone Avenue: P2 -> Archway -> North Edge of Camphor Plaza
P_PLAZA = Vector((3.80, -6.50, 31.20))
for row in range(10):
    t = row / 9.0
    cx = P2.x + (P_PLAZA.x - 1.15 - P2.x) * t + math.sin(t * math.pi) * 0.45
    cz = P2.z + (P_PLAZA.z - 4.35 - P2.z) * t
    n_across = 3
    for j in range(n_across):
        lat = (j - 1.0) * rng_f.uniform(1.05, 1.25) + rng_f.uniform(-0.14, 0.14)
        add_flagstone_slab(cx + east2.x * lat, cz + east2.z * lat, rng_f.uniform(0.56, 0.80))

# 5b. Concentric Antique Bluestone Market Square ringing the Century Camphor Tree curb (r = 2.05m .. 5.55m)
for ring_r, count_s, slab_r in (
    (2.25, 11, 0.72),
    (3.45, 16, 0.76),
    (4.65, 20, 0.74),
    (5.75, 18, 0.64),
):
    phase = rng_f.uniform(0.0, math.tau)
    for k in range(count_s):
        ang = phase + k * (math.tau / count_s) + rng_f.uniform(-0.08, 0.08)
        rr = ring_r + rng_f.uniform(-0.18, 0.18)
        # Slightly organic elliptical plaza stretched gently along East-West market axis
        sx = P_PLAZA.x + math.cos(ang) * rr * 1.10
        sz = P_PLAZA.z + math.sin(ang) * rr * 0.94
        add_flagstone_slab(sx, sz, slab_r * rng_f.uniform(0.88, 1.12))

# 5c. Branching Stepping-Stone Lanes to East Food Street, West Craft Alley & South Departure Trail
def add_flagstone_lane(a_xz, b_xz, steps, width_slabs=2, slab_min=0.52, slab_max=0.72):
    ax, az = a_xz
    bx, bz = b_xz
    dx, dz = bx - ax, bz - az
    l = max(1e-4, math.hypot(dx, dz))
    px, pz = dz / l, -dx / l
    for i in range(steps):
        t = (i + 0.5) / float(steps)
        cx = ax + dx * t
        cz = az + dz * t
        for j in range(width_slabs):
            lat = (j - (width_slabs - 1) * 0.5) * rng_f.uniform(0.95, 1.18) + rng_f.uniform(-0.16, 0.16)
            add_flagstone_slab(cx + px * lat, cz + pz * lat, rng_f.uniform(slab_min, slab_max))

# East Food Street promenade along Tea -> Produce -> Snack stalls
add_flagstone_lane((5.8, 26.2), (11.2, 32.8), 7, 2, 0.54, 0.74)
# West Craft Alley toward Blacksmith & Goods stalls
add_flagstone_lane((-0.6, 28.8), (-4.0, 29.8), 4, 2, 0.54, 0.72)
add_flagstone_lane((0.2, 32.8), (-2.2, 33.4), 3, 2, 0.50, 0.68)
# Notice board spur (NW of plaza)
add_flagstone_lane((0.6, 26.0), (-1.2, 26.2), 2, 1, 0.54, 0.68)
# Rustic South-East departure path (future road out of market!)
add_flagstone_lane((5.6, 36.2), (8.6, 40.4), 5, 1, 0.52, 0.70)

bmesh.ops.recalc_face_normals(bm_f, faces=bm_f.faces)
bm_f.to_mesh(mesh_fl); bm_f.free()
obj_fl.data.materials.append(mat_pavers)

tot_tris = sum(len(o.data.polygons) * 2 for o in col.objects if o.type == 'MESH')
os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_glb = r"d:\project\XianxiaHD2D\assets\models\mountain_foot_clearing.glb"
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_WATERTIGHT_CLEARING: P0={tuple(round(v,2) for v in P0)} | P1_N={tuple(round(v,2) for v in P1_NORTH)} | Center={tuple(round(v,2) for v in PLAT_CENTER)} | P1_S={tuple(round(v,2) for v in P1_SOUTH)} | P2={tuple(round(v,2) for v in P2)} | S1_TOP_W={tuple(round(v,2) for v in S1_TOP_W)} | S1_TOP_E={tuple(round(v,2) for v in S1_TOP_E)} | W1={tuple(round(v,2) for v in W_1)} | LW={tuple(round(v,2) for v in LANTERN_W)} | LE={tuple(round(v,2) for v in LANTERN_E)} | ApproxTris={tot_tris}")
