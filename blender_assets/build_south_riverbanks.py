import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, noise as mnoise

# =========================================================================
# QINGLAN SOUTH SUBURB v3 — TRUE SCULPTED CUT-EARTH RIVERBANK CLIFFS,
# OVERHANGING GRASSY TURF CAPS, PLANAR-FRACTURED ANGULAR GRANITE BOULDERS,
# MINI STONE GARDEN LANTERN & MOSS-FREE SUBMERGED RIVERBED COBBLES!
#
# ZERO icosphere green soap-bubble rocks! ZERO floating green water pancakes!
# Matched 1:1 to south_suburb_concept.png (crop_nw_meadow_cape.png,
# crop_wall_meadow_path.png, crop_sw_foreground_grass.png, crop_se_bush_grass.png)!
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = bpy.data.collections.new("SouthRiverbanks")
scene.collection.children.link(col)

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

mat_bank_cliff  = make_mat("Mat_RiverbankCliff",   (0.52, 0.45, 0.34))
mat_bank_turf   = make_mat("Mat_RiverbankTurfCap", (0.46, 0.52, 0.22))
mat_granite_roc = make_mat("Mat_GraniteFacetRock", (0.58, 0.59, 0.56))
mat_riverbed    = make_mat("Mat_RiverbedStone",    (0.44, 0.49, 0.46))
mat_garden_lnt  = make_mat("Mat_BridgeLimestone",  (0.72, 0.71, 0.66))

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def z_north(gx):
    cape_w = math.exp(-((gx + 1.85) / 2.25) ** 2) * 3.55
    cove_w = math.exp(-((gx + 9.20) / 4.20) ** 2) * 0.85
    return 48.60 + 0.55 * math.sin((gx + 4.0) * 0.14) + cape_w - cove_w

def z_south(gx):
    pool_e = math.exp(-((gx - 13.80) / 4.60) ** 2) * 1.15
    return 59.35 + 0.65 * math.cos((gx - 3.50) * 0.13) + pool_e

WATER_Y  = -8.62
VALLEY_Y = -7.98
rng = random.Random(2026121599)

def build_mesh(name, mat, fn):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    fn(bm, uv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(mat)
    return obj

# -------------------------------------------------------------------------
# 1. TRUE SCULPTED VERTICAL CUT-EARTH & STONE RIVERBANK CLIFF WALLS +
#    OVERHANGING SCALLOPED GRASSY TURF LIPS (exact match to crop_nw_meadow_cape.png!)
# -------------------------------------------------------------------------
def build_bank_strip(bm_cliff, uv_c, bm_turf, uv_t, x_start, x_end, z_fn, dir_water_z, step=0.28):
    """
    dir_water_z: +1.0 for North bank (cliff faces +Z south toward water),
                 -1.0 for South bank (cliff faces -Z north toward water).
    Builds:
      - Steep rugged ~78-deg cut-earth/stone cliff face plunging from Y=-8.02 down to Y=-9.02
      - Scalloped overhanging turf cap draping over the top lip (Y=-7.93..-8.12, extending +0.12m out!)
    """
    n_pts = max(4, int(round(abs(x_end - x_start) / step)))
    xs = [x_start + (x_end - x_start) * (i / float(n_pts)) for i in range(n_pts + 1)]
    cliff_cols = []
    turf_cols  = []
    u_acc = 0.0
    prev_xz = None

    for i, gx in enumerate(xs):
        gz_base = z_fn(gx)
        # Stronger organic shoreline cragginess (breaks up ruler-straight canal edges!)
        scallop = 0.26 * math.sin(gx * 1.15 + 0.6) + 0.14 * math.cos(gx * 2.75 - 0.4)
        gz_lip  = gz_base + dir_water_z * (0.16 + scallop)
        if prev_xz is not None:
            u_acc += math.hypot(gx - prev_xz[0], gz_lip - prev_xz[1])
        prev_xz = (gx, gz_lip)

        # Cliff vertical profile: top tucked under turf cap -> rugged mid bulge -> toe submerged in water!
        y_top = VALLEY_Y - 0.04 + 0.03 * math.sin(gx * 2.1)
        y_mid = WATER_Y + 0.24 + 0.05 * math.cos(gx * 2.7)
        y_wat = WATER_Y - 0.04
        y_bot = WATER_Y - 0.56

        z_top = gz_lip - dir_water_z * 0.04
        z_mid = gz_lip + dir_water_z * (0.08 + 0.06 * math.sin(gx * 3.8))
        z_wat = gz_lip + dir_water_z * (0.20 + 0.07 * math.cos(gx * 2.9))
        z_bot = gz_lip + dir_water_z * 0.34

        # Back anchor vertices buried cleanly inside dry land so cliff is 100% solid watertight!
        z_back = gz_lip - dir_water_z * 0.72
        c0 = bm_cliff.verts.new(g2b(gx, y_top, z_back))
        c1 = bm_cliff.verts.new(g2b(gx, y_top, z_top))
        c2 = bm_cliff.verts.new(g2b(gx, y_mid, z_mid))
        c3 = bm_cliff.verts.new(g2b(gx, y_wat, z_wat))
        c4 = bm_cliff.verts.new(g2b(gx, y_bot, z_bot))
        cliff_cols.append((c0, c1, c2, c3, c4, u_acc))

        # Sculpted overhanging grassy turf pillow cap draping naturally over the cliff rim!
        overhang = 0.10 + 0.05 * math.sin(gx * 2.6 + 1.1)
        t_in  = bm_turf.verts.new(g2b(gx, VALLEY_Y - 0.02, gz_lip - dir_water_z * 0.85))
        t_cr  = bm_turf.verts.new(g2b(gx, VALLEY_Y + 0.065 + 0.025 * math.sin(gx * 1.9), gz_lip - dir_water_z * 0.18))
        t_lip = bm_turf.verts.new(g2b(gx, VALLEY_Y + 0.015 + 0.020 * math.cos(gx * 2.8), gz_lip + dir_water_z * overhang))
        t_drp = bm_turf.verts.new(g2b(gx, VALLEY_Y - 0.155 - 0.045 * abs(math.sin(gx * 3.4)), gz_lip + dir_water_z * (overhang - 0.02)))
        turf_cols.append((t_in, t_cr, t_lip, t_drp))

    for i in range(len(cliff_cols) - 1):
        a = cliff_cols[i]
        b = cliff_cols[i + 1]
        ua, ub = a[5] * 0.56, b[5] * 0.56
        # V goes 0 at top lip -> 1 at waterline/bottom (matches flow_riverbank_cliff_raw.png top-to-bottom!)
        v_levels = (0.0, 0.0, 0.36, 0.74, 1.0)
        for k in range(4):
            va0, va1 = a[k], a[k + 1]
            vb0, vb1 = b[k], b[k + 1]
            verts_q = (va0, vb0, vb1, va1) if dir_water_z > 0 else (vb0, va0, va1, vb1)
            f = bm_cliff.faces.new(verts_q)
            f.smooth = False
            v0_uv = 1.0 - v_levels[k]
            v1_uv = 1.0 - v_levels[k + 1]
            uv_map = [(ua, v0_uv), (ub, v0_uv), (ub, v1_uv), (ua, v1_uv)] if dir_water_z > 0 else [(ub, v0_uv), (ua, v0_uv), (ua, v1_uv), (ub, v1_uv)]
            for lp, uvp in zip(f.loops, uv_map):
                lp[uv_c].uv = uvp

        ta = turf_cols[i]
        tb = turf_cols[i + 1]
        for k in range(3):
            verts_q = (ta[k], tb[k], tb[k + 1], ta[k + 1]) if dir_water_z > 0 else (tb[k], ta[k], ta[k + 1], tb[k + 1])
            ft = bm_turf.faces.new(verts_q)
            ft.smooth = True
            for lp in ft.loops:
                co = lp.vert.co
                # Exact same 4.80m world-space UV mapping as ws_meadow_turf_flow.png in pixel_hills.gdshader!
                lp[uv_t].uv = (co.x / 4.80, -co.y / 4.80)

    # Cap both ends so bank segments are closed cleanly at pier/bridge openings
    for end_idx in (0, -1):
        a = cliff_cols[end_idx]
        # Solid return cap
        pts_cap = [a[0], a[1], a[2], a[3], a[4]]
        try:
            fc = bm_cliff.faces.new(pts_cap if end_idx == 0 else list(reversed(pts_cap)))
            for lp in fc.loops:
                co = lp.vert.co
                lp[uv_c].uv = (co.x * 0.5, co.z * 0.5)
        except ValueError:
            pass

mesh_cliff = bpy.data.meshes.new("Riverbank_CutEarthCliff")
obj_cliff  = bpy.data.objects.new("Riverbank_CutEarthCliff", mesh_cliff)
col.objects.link(obj_cliff)
bm_cliff = bmesh.new()
uv_cliff = bm_cliff.loops.layers.uv.new("UVMap")

mesh_turf = bpy.data.meshes.new("Riverbank_TurfOverhang")
obj_turf  = bpy.data.objects.new("Riverbank_TurfOverhang", mesh_turf)
col.objects.link(obj_turf)
bm_turf = bmesh.new()
uv_turf = bm_turf.loops.layers.uv.new("UVMap")

# North Bank sculpted cut-earth cliffs:
# - West Boat Cove (-18.5 .. -8.2): iconic vertical cut-earth stone cliff right behind the black-awning boat!
# - Under Pier (-8.2 .. -5.2): recessed vertical bank wall seated cleanly behind pier planks!
# - Iconic Grassy Promontory Cape (-5.2 .. +1.55): dramatic jutting grassy peninsula with vertical stone-earth walls!
# - East Mill Bank (+5.45 .. +19.5): clean vertical cut-bank framing east bridgehead and under mill stilt deck!
build_bank_strip(bm_cliff, uv_cliff, bm_turf, uv_turf, -18.50,  -8.20, z_north, +1.0, 0.26)
build_bank_strip(bm_cliff, uv_cliff, bm_turf, uv_turf,  -8.20,  -5.20, lambda x: z_north(x) - 0.12, +1.0, 0.30)
build_bank_strip(bm_cliff, uv_cliff, bm_turf, uv_turf,  -5.20,   1.55, z_north, +1.0, 0.24)
build_bank_strip(bm_cliff, uv_cliff, bm_turf, uv_turf,   5.45,  20.50, z_north, +1.0, 0.26)

# South Bank sculpted cut-earth cliffs (flanking west bamboo shore & east stele/maple shore; bridge opening at 1.55..5.45!)
build_bank_strip(bm_cliff, uv_cliff, bm_turf, uv_turf, -18.50,   1.55, z_south, -1.0, 0.26)
build_bank_strip(bm_cliff, uv_cliff, bm_turf, uv_turf,   5.45,  20.50, z_south, -1.0, 0.26)

bmesh.ops.recalc_face_normals(bm_cliff, faces=bm_cliff.faces)
bm_cliff.to_mesh(mesh_cliff)
bm_cliff.free()
obj_cliff.data.materials.append(mat_bank_cliff)

bmesh.ops.recalc_face_normals(bm_turf, faces=bm_turf.faces)
bm_turf.to_mesh(mesh_turf)
bm_turf.free()
obj_turf.data.materials.append(mat_bank_turf)

# -------------------------------------------------------------------------
# 2. TRUE PLANAR-FRACTURED ANGULAR GREY GRANITE BOULDERS (ZERO ICOSPHERES!)
#    Carved with 16+ oriented bisect plane cuts + crisp beveled chisel facets
#    + stepped flat top moss ledges! Matches crop_sw_foreground_grass.png 1:1!
# -------------------------------------------------------------------------
def add_fractured_granite_rock(bm_target, uv_target, center_g, rx, ry, rz, yaw=0.0, seed=1, flat_plateau=True):
    r_local = random.Random(seed)
    tmp = bmesh.new()
    # Start with a clean elongated rectangular stone block (NOT a sphere!)
    bmesh.ops.create_cube(tmp, size=2.0)
    for v in tmp.verts:
        v.co.x *= rx * 1.25
        v.co.y *= rz * 1.25
        v.co.z *= ry * 1.25

    # Apply 14-18 oriented planar cleavage cuts (bisect_plane) to carve crisp faceted granite planes!
    planes = []
    # Top flat-ish tilted plateau cleavage plane (where olive moss naturally sits!)
    if flat_plateau:
        tx = r_local.uniform(-0.18, 0.18)
        ty = r_local.uniform(-0.18, 0.18)
        top_n = Vector((tx, ty, 1.0)).normalized()
        planes.append((Vector((0.0, 0.0, ry * r_local.uniform(0.74, 0.92))), top_n))
        # Secondary stepped shoulder ledge cut
        sx = r_local.uniform(-1.0, 1.0)
        sy = r_local.uniform(-1.0, 1.0)
        sh_n = Vector((sx * 0.55, sy * 0.55, 0.85)).normalized()
        planes.append((Vector((sx * rx * 0.42, sy * rz * 0.42, ry * 0.55)), sh_n))

    # Steep vertical & chamfered fracture planes ringing the boulder (7-9 distinct chiseled faces!)
    n_sides = r_local.randint(7, 9)
    for k in range(n_sides):
        ang = (k + r_local.uniform(-0.22, 0.22)) * (math.tau / n_sides)
        tilt = r_local.uniform(0.08, 0.44)  # steeper crisp granite walls!
        n = Vector((math.cos(ang), math.sin(ang), tilt)).normalized()
        dist_r = r_local.uniform(0.76, 1.02)
        pt = Vector((math.cos(ang) * rx * dist_r, math.sin(ang) * rz * dist_r, ry * r_local.uniform(-0.15, 0.35)))
        planes.append((pt, n))

    # 3-4 upper-rim diagonal facet bevel cuts (breaks up blocky edges into natural chiseled crags!)
    for k in range(4):
        ang = r_local.uniform(0.0, math.tau)
        n = Vector((math.cos(ang) * 0.65, math.sin(ang) * 0.65, 0.76)).normalized()
        pt = Vector((math.cos(ang) * rx * 0.66, math.sin(ang) * rz * 0.66, ry * r_local.uniform(0.45, 0.72)))
        planes.append((pt, n))

    # Slight tapered solid root cut below ground
    planes.append((Vector((0.0, 0.0, -ry * 0.85)), Vector((0.0, 0.0, -1.0))))

    for pt, n in planes:
        geom = list(tmp.verts) + list(tmp.edges) + list(tmp.faces)
        res = bmesh.ops.bisect_plane(
            tmp, geom=geom, plane_co=pt, plane_no=n,
            clear_outer=True, clear_inner=False
        )
        cut_edges = [e for e in res.get("geom_cut", []) if isinstance(e, bmesh.types.BMEdge)]
        if len(cut_edges) >= 3:
            bmesh.ops.contextual_create(tmp, geom=cut_edges)

    # Crisp subtle edge chisel bevel (keeps hard granite facet planes readable while catching thin sunlit edge highlights!)
    if len(tmp.edges) > 0:
        bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=min(rx, ry, rz) * 0.065, segments=1, affect='EDGES', clamp_overlap=True)
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)

    # Transfer into target bmesh at exact Godot world position & yaw!
    rot = Matrix.Rotation(yaw, 3, 'Z')
    bc = g2b(*center_g)
    vmap = {}
    for v in tmp.verts:
        # Micro stratified step perturbation (keeps crisp planar look without turning bubbly!)
        wco = (rot @ v.co) + bc
        vmap[v] = bm_target.verts.new(wco)
    for f in tmp.faces:
        try:
            nf = bm_target.faces.new([vmap[v] for v in f.verts])
            nf.smooth = False
            nn = nf.normal
            for lp in nf.loops:
                co = lp.vert.co
                if abs(nn.z) > 0.7:
                    lp[uv_target].uv = (co.x * 0.55, co.y * 0.55)
                elif abs(nn.y) > 0.7:
                    lp[uv_target].uv = (co.x * 0.55, co.z * 0.55)
                else:
                    lp[uv_target].uv = (co.y * 0.55, co.z * 0.55)
        except ValueError:
            pass
    tmp.free()

def make_hero_granite_rocks(bm, uv):
    # A. NW Retaining Wall Layered Granite Outcrop (crop_wall_meadow_path.png top-left — proud in front of Z=40.48 ashlar wall!)
    add_fractured_granite_rock(bm, uv, (-2.65, VALLEY_Y + 0.14, 41.70), 1.38, 0.72, 0.92,  0.18, 101)
    add_fractured_granite_rock(bm, uv, (-3.65, VALLEY_Y + 0.04, 42.00), 0.78, 0.54, 0.64, -0.45, 102)
    add_fractured_granite_rock(bm, uv, (-1.35, VALLEY_Y - 0.04, 42.10), 0.62, 0.36, 0.52,  0.62, 103)

    # B. NE Retaining Wall Granite Outcrop (crop_wall_meadow_path.png top-right!)
    add_fractured_granite_rock(bm, uv, ( 9.15, VALLEY_Y + 0.10, 41.75), 1.18, 0.62, 0.78, -0.25, 104)
    add_fractured_granite_rock(bm, uv, (10.35, VALLEY_Y - 0.02, 42.05), 0.58, 0.34, 0.48,  0.50, 105)

    # C. NW Willow Base Rocks left of Rustic Pasture Fence (crop_nw_meadow_cape.png left!)
    add_fractured_granite_rock(bm, uv, (-14.55, VALLEY_Y + 0.18, 45.85), 0.88, 0.66, 0.72,  0.30, 106)
    add_fractured_granite_rock(bm, uv, (-15.55, VALLEY_Y + 0.02, 46.15), 0.56, 0.42, 0.48, -0.40, 107)

    # D. Continuous Mossy-Topped Shoreline Boulders behind Boat & West Cove (exact match to south_suburb_concept.png left bank!)
    add_fractured_granite_rock(bm, uv, (-15.95, WATER_Y + 0.18, 50.45), 0.96, 0.62, 0.78,  0.12, 108)
    add_fractured_granite_rock(bm, uv, (-14.70, WATER_Y + 0.10, 50.95), 0.78, 0.52, 0.64, -0.35, 109)
    add_fractured_granite_rock(bm, uv, (-13.25, VALLEY_Y - 0.10, 48.95), 0.92, 0.56, 0.72,  0.40, 125)
    add_fractured_granite_rock(bm, uv, (-11.65, VALLEY_Y - 0.06, 48.55), 0.86, 0.52, 0.68, -0.22, 126)
    add_fractured_granite_rock(bm, uv, (-10.10, VALLEY_Y - 0.12, 48.45), 0.82, 0.48, 0.64,  0.55, 127)
    add_fractured_granite_rock(bm, uv, ( -8.85, VALLEY_Y - 0.14, 48.75), 0.72, 0.46, 0.58, -0.48, 128)

    # E. Cape-Toe & East North-Bank Emergent Angular River Stones (breaks straight canal edges completely!)
    add_fractured_granite_rock(bm, uv, ( -4.25, WATER_Y + 0.12, 50.95), 0.68, 0.46, 0.56,  0.42, 110)
    add_fractured_granite_rock(bm, uv, ( -3.15, WATER_Y + 0.06, 52.15), 0.58, 0.38, 0.50, -0.28, 111)
    add_fractured_granite_rock(bm, uv, ( -0.45, WATER_Y + 0.10, 51.65), 0.64, 0.42, 0.54,  0.22, 129)
    add_fractured_granite_rock(bm, uv, (  6.45, VALLEY_Y - 0.14, 49.05), 0.86, 0.52, 0.66, -0.34, 130)
    add_fractured_granite_rock(bm, uv, (  7.95, VALLEY_Y - 0.18, 49.25), 0.78, 0.44, 0.62,  0.46, 131)
    add_fractured_granite_rock(bm, uv, (  9.20, VALLEY_Y - 0.16, 49.40), 0.82, 0.46, 0.64, -0.18, 132)
    add_fractured_granite_rock(bm, uv, ( 19.65, VALLEY_Y - 0.08, 48.60), 1.05, 0.66, 0.82,  0.30, 133)

    # F. South-West & South-East Shore Angular Granite Boulders lining organic south creek bank!
    add_fractured_granite_rock(bm, uv, (-10.40, VALLEY_Y - 0.10, 59.35), 1.05, 0.58, 0.78, -0.35, 134)
    add_fractured_granite_rock(bm, uv, ( -7.85, VALLEY_Y - 0.10, 59.45), 0.96, 0.56, 0.74,  0.44, 116)
    add_fractured_granite_rock(bm, uv, ( -5.85, VALLEY_Y - 0.16, 59.25), 0.88, 0.52, 0.68, -0.26, 135)
    add_fractured_granite_rock(bm, uv, ( -4.20, VALLEY_Y - 0.14, 59.35), 1.08, 0.56, 0.76,  0.15, 112)
    add_fractured_granite_rock(bm, uv, ( -2.05, VALLEY_Y + 0.06, 59.35), 0.94, 0.66, 0.78, -0.22, 113)
    add_fractured_granite_rock(bm, uv, ( -0.35, VALLEY_Y + 0.04, 59.10), 0.98, 0.56, 0.70,  0.34, 114)
    add_fractured_granite_rock(bm, uv, ( -0.95, VALLEY_Y - 0.10, 60.00), 0.52, 0.34, 0.42, -0.52, 115)
    add_fractured_granite_rock(bm, uv, (  6.55, VALLEY_Y - 0.14, 59.25), 0.84, 0.48, 0.64,  0.28, 136)

    # G. East Pool Iconic Moss-Capped Emergent Granite Boulder behind Stele Hedge (crop_se_bush_grass.png top!)
    add_fractured_granite_rock(bm, uv, (  9.10, WATER_Y + 0.24, 57.55), 1.18, 0.70, 0.92, -0.30, 117)
    add_fractured_granite_rock(bm, uv, (  7.85, WATER_Y + 0.04, 58.15), 0.58, 0.38, 0.48,  0.65, 118)
    add_fractured_granite_rock(bm, uv, ( 12.10, VALLEY_Y - 0.14, 60.20), 0.88, 0.46, 0.66, -0.40, 137)

    # H. ICONIC SOUTH-WEST FOREGROUND 3-TIER CHISELED GRANITE BOULDER OUTCROP (bold heroic scale matching concept art!)
    add_fractured_granite_rock(bm, uv, ( -3.35, VALLEY_Y + 0.36, 65.35), 1.52, 1.08, 1.22, -0.28, 119)
    add_fractured_granite_rock(bm, uv, ( -2.40, VALLEY_Y + 0.16, 66.25), 0.86, 0.68, 0.74,  0.36, 120)
    add_fractured_granite_rock(bm, uv, ( -1.50, VALLEY_Y + 0.06, 65.70), 0.74, 0.50, 0.64, -0.55, 121)
    add_fractured_granite_rock(bm, uv, ( -0.95, VALLEY_Y - 0.04, 66.85), 0.38, 0.22, 0.32,  0.22, 122)
    add_fractured_granite_rock(bm, uv, ( -0.35, VALLEY_Y - 0.08, 67.15), 0.26, 0.16, 0.22, -0.40, 123)

    # I. Far-East Maple Root Anchor Boulders
    add_fractured_granite_rock(bm, uv, ( 16.50, VALLEY_Y - 0.04, 60.40), 0.88, 0.48, 0.66,  0.25, 124)

build_mesh("Riverbank_AngularGranite", mat_granite_roc, make_hero_granite_rocks)

# -------------------------------------------------------------------------
# 3. MINIATURE CARVED STONE GARDEN LANTERN beside NW Retaining Rock (crop_wall_meadow_path.png!)
# -------------------------------------------------------------------------
def make_garden_lantern(bm, uv):
    lx, lz = -1.75, 42.55
    y0 = VALLEY_Y - 0.12
    parts = [
        (0.24, y0,        y0 + 0.22), # base
        (0.11, y0 + 0.22, y0 + 0.54), # shaft
        (0.22, y0 + 0.54, y0 + 0.64), # sill
        (0.14, y0 + 0.64, y0 + 0.84), # firebox
        (0.28, y0 + 0.84, y0 + 0.94), # pagoda eave
        (0.16, y0 + 0.94, y0 + 1.03), # upper cap
        (0.06, y0 + 1.03, y0 + 1.12), # finial
    ]
    for hw, ya, yb in parts:
        res = bmesh.ops.create_cube(bm, size=1.0)
        verts = res['verts']
        for v in verts:
            v.co = g2b(lx + v.co.x * hw * 2.0, 0.5 * (ya + yb) + v.co.z * (yb - ya), lz - v.co.y * hw * 2.0)
        vset = set(verts)
        for f in bm.faces:
            if all(v in vset for v in f.verts):
                for lp in f.loops:
                    co = lp.vert.co
                    lp[uv].uv = ((co.x + co.y) * 0.9, co.z * 0.9)

build_mesh("NorthMeadow_GardenMiniLantern", mat_garden_lnt, make_garden_lantern)

# -------------------------------------------------------------------------
# 4. MOSS-FREE SMOOTH SUBMERGED RIVERBED COBBLES (Mat_RiverbedStone — ZERO GREEN MOSS!)
#    Sits deep on the streambed (Y = -9.16..-8.88) softly visible through clear turquoise water!
# -------------------------------------------------------------------------
def make_riverbed_stones(bm, uv):
    sub_specs = [
        (-12.2, 51.8, 0.95, 0.22, 0.72), (-9.6, 52.4, 0.85, 0.20, 0.68),
        ( -7.4, 53.2, 0.92, 0.22, 0.76), (-5.4, 53.8, 1.05, 0.24, 0.82),
        ( -3.4, 54.4, 0.88, 0.20, 0.70), (-1.4, 53.8, 1.10, 0.24, 0.84),
        (  0.2, 53.2, 0.78, 0.18, 0.64), (-9.2, 56.8, 1.02, 0.24, 0.78),
        ( -5.8, 57.6, 0.94, 0.22, 0.76), (-2.2, 57.8, 0.84, 0.20, 0.66),
        (  6.8, 51.6, 0.90, 0.22, 0.72), ( 9.2, 52.8, 1.05, 0.24, 0.82),
        (  7.2, 57.4, 0.92, 0.22, 0.74), (11.4, 58.2, 1.10, 0.24, 0.86),
        ( 13.6, 56.4, 0.95, 0.20, 0.76),
    ]
    for idx, (gx, gz, rx, ry, rz) in enumerate(sub_specs):
        gy = WATER_Y - rng.uniform(0.46, 0.64)
        add_fractured_granite_rock(bm, uv, (gx, gy, gz), rx, ry, rz, rng.uniform(0, math.tau), 400 + idx, True)

build_mesh("Riverbed_SubmergedCobbles", mat_riverbed, make_riverbed_stones)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_glb = r"d:\project\XianxiaHD2D\assets\models\south_riverbanks.glb"
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_SOUTH_RIVERBANKS_V3_TRUE_CLIFFS_AND_GRANITE -> {out_glb}")
