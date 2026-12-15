import bpy, bmesh, math, os
from mathutils import Vector, Matrix

# =========================================================================
# QINGLAN SOUTH SUBURB — WEST BANK FERRY PIER + BLACK-AWNING SAMPAN BOAT
# Exports TWO clean GLBs:
#   1) assets/models/river_pier.glb         (Placed at (-6.80, -8.00, 52.80), yaw = 0°)
#   2) assets/models/black_awning_boat.glb  (Placed at (-11.10, -8.72, 54.80), yaw = +22°, bobs on water!)
# =========================================================================

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def add_box_g(bm, x0, x1, y0, y1, z0, z1, uv=None, uv_scale=0.65):
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res['verts']
    for v in verts:
        gx = cx + v.co.x * sx
        gy = cy + v.co.z * sy
        gz = cz - v.co.y * sz
        v.co = g2b(gx, gy, gz)
    if uv is not None:
        vset = set(verts)
        for f in bm.faces:
            if all(v in vset for v in f.verts):
                n = f.normal
                for lp in f.loops:
                    co = lp.vert.co
                    if abs(n.z) > 0.7:
                        lp[uv].uv = (co.x * uv_scale, co.y * uv_scale)
                    elif abs(n.y) > 0.7:
                        lp[uv].uv = (co.x * uv_scale, co.z * uv_scale)
                    else:
                        lp[uv].uv = (co.y * uv_scale, co.z * uv_scale)
    return verts

def add_cyl_g(bm, center_g, radius, length, axis='Y', segs=10, uv=None, uv_scale=0.65):
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=radius, depth=length
    )
    verts = res['verts']
    if axis == 'X':
        rot = Matrix.Rotation(math.pi * 0.5, 3, 'Y')
    elif axis == 'Z':
        rot = Matrix.Rotation(math.pi * 0.5, 3, 'X')
    else:
        rot = Matrix.Identity(3)
    bc = g2b(*center_g)
    for v in verts:
        v.co = (rot @ v.co) + bc
    if uv is not None:
        vset = set(verts)
        for f in bm.faces:
            if all(v in vset for v in f.verts):
                for lp in f.loops:
                    co = lp.vert.co
                    lp[uv].uv = ((co.x + co.y) * uv_scale, co.z * uv_scale)
    return verts

def build_mesh(col, name, mat, fn):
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

# =========================================================================
# PART 1: WEST BANK WOODEN FERRY PIER + DOCK LANTERN + RUSTIC BANK FENCE
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
col1 = bpy.data.collections.new("RiverPier")
bpy.context.scene.collection.children.link(col1)

p_wood    = make_mat("Mat_WeatheredPlank", (0.72, 0.58, 0.42))
p_cedar   = make_mat("Mat_DarkCedar",      (0.28, 0.20, 0.14))
p_hemp    = make_mat("Mat_Stall_Hemp",   (0.52, 0.41, 0.27))
p_lantern = make_mat("Mat_LanternPaper", (1.00, 0.78, 0.36))

def make_pier_planks(bm, uv):
    # 24 weathered horizontal deck planks (X in [-1.62, +1.62], Z in [-3.05, +3.00], top Y = +0.06m)
    n_planks = 24
    for i in range(n_planks):
        z0 = -3.02 + i * 0.252
        z1 = z0 + 0.222
        # Subtle rustic length irregularity on outer edge planks
        jit_l = 0.04 * math.sin(i * 1.9)
        jit_r = 0.04 * math.cos(i * 2.3)
        y_jit = 0.008 * math.sin(i * 3.1)
        add_box_g(bm, -1.62 + jit_l, 1.62 + jit_r, -0.04, 0.06 + y_jit, z0, z1, uv, 0.72)

def make_pier_structure(bm, uv):
    # 4 pairs of heavy submerged timber pilings (buried to Y = -2.45m -> world -10.45m!)
    # Front and mid-front pilings extend cleanly up to Y = +0.52m as mooring bollards!
    piling_zs = [-2.55, -0.80, 1.05, 2.75]
    for idx, pz in enumerate(piling_zs):
        top_y = 0.48 if idx >= 2 else (0.34 if idx == 1 else 0.02)
        for px in (-1.48, 1.48):
            add_cyl_g(bm, (px, 0.5 * (-2.45 + top_y), pz), 0.145, top_y + 2.45, 'Y', 10, uv, 0.65)
        # Under-deck cross bearer beam
        add_box_g(bm, -1.64, 1.64, -0.22, -0.03, pz - 0.11, pz + 0.11, uv, 0.65)
        # Low water-level tie beam on water-submerged bays
        if idx >= 1:
            add_box_g(bm, -1.52, 1.52, -0.86, -0.72, pz - 0.08, pz + 0.08, uv, 0.65)

    # Longitudinal under-deck stringers (X = -1.20, 0.0, +1.20)
    for sx in (-1.20, 0.0, 1.20):
        add_box_g(bm, sx - 0.10, sx + 0.10, -0.18, -0.02, -3.02, 2.95, uv, 0.65)

    # Tall Wooden Dock Lantern Post on NW entrance corner (-1.62, 0.0, -2.62)
    add_box_g(bm, -1.72, -1.52, -0.65, 2.92, -2.72, -2.52, uv, 0.65)
    # Cross arm projecting east over the dock entrance
    add_box_g(bm, -1.90, -0.68, 2.66, 2.80, -2.69, -2.55, uv, 0.65)
    # Diagonal knee brace under cross arm
    add_box_g(bm, -1.55, -1.08, 2.28, 2.70, -2.67, -2.57, uv, 0.65)
    # Mini wooden rain-cap over hanging lantern (lantern at X = -0.92, Y = 2.08..2.46, Z = -2.62)
    add_box_g(bm, -1.16, -0.68, 2.46, 2.54, -2.86, -2.38, uv, 0.8)
    add_box_g(bm, -1.06, -0.78, 2.53, 2.60, -2.76, -2.48, uv, 0.8)
    # Hanging rod
    add_box_g(bm, -0.94, -0.90, 2.54, 2.68, -2.64, -2.60, uv, 0.8)

    # Rustic Low Wooden Bank Fence west of the pier (X in [-5.85 .. -2.15], Z = -3.35) matching concept art!
    fence_xs = [-5.75, -4.55, -3.35, -2.20]
    for fx in fence_xs:
        add_box_g(bm, fx - 0.08, fx + 0.08, -0.55, 0.94, -3.43, -3.27, uv, 0.65)
    for ry in (0.34, 0.72):
        add_box_g(bm, -5.85, -2.12, ry - 0.055, ry + 0.055, -3.39, -3.31, uv, 0.65)

def make_pier_ropes(bm, uv):
    # Rope coils wrapped cleanly around the front mooring bollards
    for px in (-1.48, 1.48):
        for pz in (1.05, 2.75):
            for k in range(3):
                add_cyl_g(bm, (px, 0.22 + k * 0.065, pz), 0.168, 0.052, 'Y', 10, uv, 1.0)

def make_pier_lantern(bm, uv):
    # Warm glowing paper lantern suspended from the NW dock post arm (-0.92, 2.24, -2.62)
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.20)
    for v in res['verts']:
        v.co.z *= 1.24
        v.co += g2b(-0.92, 2.24, -2.62)

build_mesh(col1, "Pier_TimberPlanks", p_wood, make_pier_planks)
build_mesh(col1, "Pier_PilingsAndFence", p_cedar, make_pier_structure)
build_mesh(col1, "Pier_MooringRopes", p_hemp, make_pier_ropes)
build_mesh(col1, "Pier_LanternGlow", p_lantern, make_pier_lantern)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col1.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_pier = r"d:\project\XianxiaHD2D\assets\models\river_pier.glb"
bpy.ops.export_scene.gltf(
    filepath=out_pier,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_RIVER_PIER -> {out_pier}")

# =========================================================================
# PART 2: JIANGNAN BLACK-AWNING SAMPAN BOAT (乌篷船)
# Origin (0,0,0) right at waterline center; length X in [-2.45..+2.45], beam Z in [-0.76..+0.76]
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
col2 = bpy.data.collections.new("BlackAwningBoat")
bpy.context.scene.collection.children.link(col2)

b_cedar   = make_mat("Mat_DarkCedar",      (0.26, 0.18, 0.12))
b_wood    = make_mat("Mat_InnJoinery",     (0.56, 0.42, 0.30))
b_awning  = make_mat("Mat_Stall_Charcoal", (0.18, 0.21, 0.24))

def hull_half_w(x):
    # Graceful traditional sampan beam tapering to narrow upturned bow (+X) & stern (-X)
    t = abs(x) / 2.45
    return max(0.14, 0.76 * (1.0 - (t ** 2.15) * 0.84))

def hull_sheer_y(x):
    # Gently upturned bow & stern gunwale sheer line
    t = abs(x) / 2.45
    return 0.36 + 0.34 * (t ** 2.4)

def hull_keel_y(x):
    t = abs(x) / 2.45
    return -0.22 + 0.44 * (t ** 3.2)

def make_boat_hull(bm, uv):
    N = 16
    xs = [-2.45 + 4.90 * (i / N) for i in range(N + 1)]
    # Build solid thick double-walled hull shell (outer + inner surface so interior is open!)
    outer_top_l, outer_top_r, outer_bot_l, outer_bot_r = [], [], [], []
    inner_top_l, inner_top_r, inner_bot_l, inner_bot_r = [], [], [], []
    for x in xs:
        hw = hull_half_w(x)
        hw_b = hw * 0.68
        yt = hull_sheer_y(x)
        yb = hull_keel_y(x)
        th = 0.08
        outer_top_l.append(bm.verts.new(g2b(x, yt, -hw)))
        outer_top_r.append(bm.verts.new(g2b(x, yt,  hw)))
        outer_bot_l.append(bm.verts.new(g2b(x, yb, -hw_b)))
        outer_bot_r.append(bm.verts.new(g2b(x, yb,  hw_b)))

        hw_i = max(0.05, hw - th)
        hw_bi = max(0.04, hw_b - th * 0.8)
        yb_i = yb + 0.08
        inner_top_l.append(bm.verts.new(g2b(x, yt, -hw_i)))
        inner_top_r.append(bm.verts.new(g2b(x, yt,  hw_i)))
        inner_bot_l.append(bm.verts.new(g2b(x, yb_i, -hw_bi)))
        inner_bot_r.append(bm.verts.new(g2b(x, yb_i,  hw_bi)))

    for i in range(N):
        # Outer sides & flat bottom
        bm.faces.new((outer_bot_l[i], outer_bot_l[i+1], outer_top_l[i+1], outer_top_l[i]))
        bm.faces.new((outer_top_r[i], outer_top_r[i+1], outer_bot_r[i+1], outer_bot_r[i]))
        bm.faces.new((outer_bot_r[i], outer_bot_r[i+1], outer_bot_l[i+1], outer_bot_l[i]))
        # Inner sides & interior sole
        bm.faces.new((inner_top_l[i], inner_top_l[i+1], inner_bot_l[i+1], inner_bot_l[i]))
        bm.faces.new((inner_bot_r[i], inner_bot_r[i+1], inner_top_r[i+1], inner_top_r[i]))
        bm.faces.new((inner_bot_l[i], inner_bot_l[i+1], inner_bot_r[i+1], inner_bot_r[i]))
        # Gunwale top cap rims
        bm.faces.new((outer_top_l[i], outer_top_l[i+1], inner_top_l[i+1], inner_top_l[i]))
        bm.faces.new((inner_top_r[i], inner_top_r[i+1], outer_top_r[i+1], outer_top_r[i]))

    # Bow & Stern solid end transoms
    bm.faces.new((outer_bot_l[0], outer_top_l[0], outer_top_r[0], outer_bot_r[0]))
    bm.faces.new((outer_bot_r[-1], outer_top_r[-1], outer_top_l[-1], outer_bot_l[-1]))

    # Smooth continuous curved bamboo awning rib hoops seated cleanly outside the arched canopy!
    for rx in (-0.98, -0.34, 0.34, 0.98):
        hw = hull_half_w(rx) + 0.045
        y_base = hull_sheer_y(rx) - 0.02
        n_arc = 14
        ring_a = []
        for k in range(n_arc + 1):
            ang = math.pi * (k / n_arc)
            zo = -hw * math.cos(ang)
            yo = y_base + 0.895 * math.sin(ang)
            zi = -(hw - 0.045) * math.cos(ang)
            yi = y_base + 0.845 * math.sin(ang)
            ring_a.append((
                bm.verts.new(g2b(rx - 0.036, yo, zo)),
                bm.verts.new(g2b(rx + 0.036, yo, zo)),
                bm.verts.new(g2b(rx + 0.036, yi, zi)),
                bm.verts.new(g2b(rx - 0.036, yi, zi)),
            ))
        for k in range(n_arc):
            ra, rb = ring_a[k], ring_a[k + 1]
            for j in range(4):
                nj = (j + 1) % 4
                bm.faces.new((ra[j], ra[nj], rb[nj], rb[j]))

    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co
            lp[uv].uv = (co.x * 0.7, (co.y + co.z) * 0.7)

def make_boat_interior_and_oar(bm, uv):
    # Solid waterproof interior bilge floor so no water/sky sliver ever peeks through open bow/stern!
    add_box_g(bm, -1.92, 1.92, -0.14, -0.02, -0.44, 0.44, uv, 0.75)
    # Interior cross-thwart benches
    for bx in (-1.55, -0.85, 0.85, 1.52):
        hw = hull_half_w(bx) - 0.08
        add_box_g(bm, bx - 0.16, bx + 0.16, 0.16, 0.24, -hw, hw, uv, 0.75)
    # Rustic sculling oar resting diagonally across stern deck
    add_box_g(bm, -2.35, -0.95, 0.34, 0.42, -0.18, -0.10, uv, 0.8)
    add_box_g(bm, -2.55, -2.05, 0.33, 0.43, -0.24, -0.04, uv, 0.8)

def make_boat_awning(bm, uv):
    # Arched woven dark-charcoal bamboo canopy roof (乌篷! X in [-1.02, +1.02])
    n_x = 6
    n_a = 12
    xs = [-1.02 + 2.04 * (i / n_x) for i in range(n_x + 1)]
    grid_out, grid_in = [], []
    for x in xs:
        hw = hull_half_w(x) + 0.02
        y_base = hull_sheer_y(x) - 0.02
        ro, ri = [], []
        for k in range(n_a + 1):
            ang = math.pi * (k / n_a)
            zo = -hw * math.cos(ang)
            yo = y_base + 0.86 * math.sin(ang)
            zi = -(hw - 0.05) * math.cos(ang)
            yi = y_base + 0.81 * math.sin(ang)
            ro.append(bm.verts.new(g2b(x, yo, zo)))
            ri.append(bm.verts.new(g2b(x, yi, zi)))
        grid_out.append(ro)
        grid_in.append(ri)
    for i in range(n_x):
        for k in range(n_a):
            bm.faces.new((grid_out[i][k], grid_out[i+1][k], grid_out[i+1][k+1], grid_out[i][k+1]))
            bm.faces.new((grid_in[i][k+1], grid_in[i+1][k+1], grid_in[i+1][k], grid_in[i][k]))
    for k in range(n_a):
        bm.faces.new((grid_out[0][k], grid_out[0][k+1], grid_in[0][k+1], grid_in[0][k]))
        bm.faces.new((grid_in[-1][k], grid_in[-1][k+1], grid_out[-1][k+1], grid_out[-1][k]))
    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co
            lp[uv].uv = (co.x * 0.9, (co.y + co.z) * 0.9)

build_mesh(col2, "Boat_CedarHull", b_cedar, make_boat_hull)
build_mesh(col2, "Boat_PlanksAndOar", b_wood, make_boat_interior_and_oar)
build_mesh(col2, "Boat_BlackAwning", b_awning, make_boat_awning)

bpy.ops.object.select_all(action='DESELECT')
for o in col2.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_boat = r"d:\project\XianxiaHD2D\assets\models\black_awning_boat.glb"
bpy.ops.export_scene.gltf(
    filepath=out_boat,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_BLACK_AWNING_BOAT -> {out_boat}")
