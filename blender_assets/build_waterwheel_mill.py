import bpy, bmesh, math, os
from mathutils import Vector, Matrix

# =========================================================================
# QINGLAN SOUTH SUBURB — EAST BANK WATERWHEEL TIMBER MILL + AQUEDUCT + WHEEL
# Exports TWO clean GLBs:
#   1) assets/models/waterwheel_mill.glb   (Millhouse, timber stilt deck, firewood,
#      grain sacks, bucket, elevated wooden aqueduct & trestles — origin at (14.60,-8.00,49.40))
#   2) assets/models/waterwheel_wheel.glb  (Centered at axle (0,0,0), radius 1.95m,
#      placed at local (+1.55, +0.55, +3.75) -> Godot (16.15, -7.45, 53.15), rotates around Z!)
# =========================================================================

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def add_box_g(bm, x0, x1, y0, y1, z0, z1, uv=None, uv_scale=0.55, rot_z=0.0, pivot_g=None):
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res['verts']
    pv = pivot_g if pivot_g is not None else (cx, cy, cz)
    c, s = math.cos(rot_z), math.sin(rot_z)
    for v in verts:
        gx = cx + v.co.x * sx
        gy = cy + v.co.z * sy
        gz = cz - v.co.y * sz
        if abs(rot_z) > 1e-5:
            dx, dy = gx - pv[0], gy - pv[1]
            gx = pv[0] + dx * c - dy * s
            gy = pv[1] + dx * s + dy * c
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

def add_cyl_g(bm, center_g, radius, length, axis='Y', segs=12, uv=None, uv_scale=0.6):
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=radius, depth=length
    )
    verts = res['verts']
    # Blender cylinder defaults along Blender Z (= Godot Y)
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

def add_slope_roof_g(bm, x0, x1, z_ridge, y_ridge, z_eave, y_eave, thick=0.14, uv=None, uv_scale=0.58):
    # Creates a clean solid sloped roof slab from ridge (z_ridge, y_ridge) to eave (z_eave, y_eave)
    dx_z = z_eave - z_ridge
    dy_r = y_eave - y_ridge
    slen = math.hypot(dx_z, dy_r)
    # Outward normal perpendicular to slope pointing down/inward for thickness
    nz = dy_r / max(1e-5, slen)
    ny = -dx_z / max(1e-5, slen)
    if ny > 0:
        ny, nz = -ny, -nz
    pts_top = [
        g2b(x0, y_ridge, z_ridge),
        g2b(x1, y_ridge, z_ridge),
        g2b(x1, y_eave,  z_eave),
        g2b(x0, y_eave,  z_eave),
    ]
    pts_bot = [
        g2b(x0, y_ridge + ny * thick, z_ridge + nz * thick),
        g2b(x1, y_ridge + ny * thick, z_ridge + nz * thick),
        g2b(x1, y_eave  + ny * thick, z_eave  + nz * thick),
        g2b(x0, y_eave  + ny * thick, z_eave  + nz * thick),
    ]
    tv = [bm.verts.new(p) for p in pts_top]
    bv = [bm.verts.new(p) for p in pts_bot]
    faces = [
        bm.faces.new(tv),
        bm.faces.new(list(reversed(bv))),
    ]
    for i in range(4):
        ni = (i + 1) % 4
        faces.append(bm.faces.new((bv[i], bv[ni], tv[ni], tv[i])))
    if uv is not None:
        # Roof UVs aligned straight along ridge X and slope run so tile rows run perfectly horizontal!
        span_x = abs(x1 - x0)
        for lp in faces[0].loops:
            idx = tv.index(lp.vert)
            u_c = 0.0 if idx in (0, 3) else span_x * uv_scale
            v_c = 0.0 if idx in (0, 1) else slen * uv_scale
            lp[uv].uv = (u_c, v_c)
        for f in faces[1:]:
            for lp in f.loops:
                co = lp.vert.co
                lp[uv].uv = (co.x * uv_scale, (co.y + co.z) * uv_scale)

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
# PART 1: WATERWHEEL MILLHOUSE + STILT DECK + AQUEDUCT + PROPS
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
col1 = bpy.data.collections.new("WaterwheelMill")
bpy.context.scene.collection.children.link(col1)

mat_stone  = make_mat("Mat_PixelStoneWall", (0.56, 0.58, 0.55))
mat_plaster= make_mat("Mat_InnLime",        (0.84, 0.80, 0.72))
mat_wood   = make_mat("Mat_WeatheredPlank", (0.72, 0.58, 0.42))
mat_cedar  = make_mat("Mat_DarkCedar",      (0.28, 0.20, 0.14))
mat_roof   = make_mat("Mat_PixelTileRoof",  (0.22, 0.25, 0.28))
mat_ridge  = make_mat("Mat_RoofRidge",      (0.32, 0.36, 0.40))
mat_flax   = make_mat("Mat_Stall_Ochre",    (0.76, 0.60, 0.38))
mat_hemp   = make_mat("Mat_Stall_Hemp",     (0.52, 0.41, 0.27))
mat_iron   = make_mat("Mat_Stall_Iron",     (0.24, 0.26, 0.28))
mat_bark   = make_mat("Mat_DarkCedar",      (0.34, 0.24, 0.16))

# 1a. Stone Foundation Plinth under Millhouse (buried deep so zero gap on bank slope!)
def make_mill_plinth(bm, uv):
    add_box_g(bm, -2.55, 2.65, -1.60, 0.36, -1.95, 1.95, uv, 0.45)
    # West step up to wooden porch deck
    add_box_g(bm, -4.35, -3.75, -0.60, 0.04, 1.65, 3.05, uv, 0.48)

build_mesh(col1, "Mill_StonePlinth", mat_stone, make_mill_plinth)

# 1b. Aged White Plaster Walls & Flush Triangular Gable Ends (strictly tucked under roof underside!)
def make_mill_walls(bm, uv):
    add_box_g(bm, -2.42, 2.52, 0.34, 2.84, -1.82, 1.82, uv, 0.42)
    # Clean sloped triangular gable prisms nestled strictly BELOW the tiled roof underside (0.0mm poke-through!)
    for x0, x1 in ((-2.48, -2.30), (2.40, 2.58)):
        # Roof underside at Z=0 is ~4.42, at Z=±1.82 is ~3.00 -> stay cleanly 0.10m below!
        pts_a = [g2b(x0, 2.82, -1.78), g2b(x0, 2.82, 1.78), g2b(x0, 4.30, 0.0)]
        pts_b = [g2b(x1, 2.82, -1.78), g2b(x1, 2.82, 1.78), g2b(x1, 4.30, 0.0)]
        va = [bm.verts.new(p) for p in pts_a]
        vb = [bm.verts.new(p) for p in pts_b]
        bm.faces.new(va)
        bm.faces.new(list(reversed(vb)))
        for k in range(3):
            nk = (k + 1) % 3
            bm.faces.new((va[k], va[nk], vb[nk], vb[k]))
    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co
            lp[uv].uv = ((co.x + co.y) * 0.42, co.z * 0.42)

build_mesh(col1, "Mill_PlasterWalls", mat_plaster, make_mill_walls)

# 1c. Dark Cedar Structural Framing, Window Lattice, Door, Roof Bargeboards & Aqueduct Trestles
def make_mill_cedar(bm, uv):
    # Corner & mid wall posts
    for px in (-2.48, -0.95, 0.85, 2.58):
        for pz in (-1.88, 1.88):
            add_box_g(bm, px - 0.11, px + 0.11, 0.30, 2.94, pz - 0.11, pz + 0.11, uv, 0.6)
    # Horizontal wall beams (sill, mid-rail, top eave plate)
    for py in (0.38, 1.48, 2.86):
        add_box_g(bm, -2.56, 2.66, py - 0.08, py + 0.08, 1.78, 1.96, uv, 0.6)
        add_box_g(bm, -2.56, 2.66, py - 0.08, py + 0.08, -1.96, -1.78, uv, 0.6)
        add_box_g(bm, -2.56, -2.38, py - 0.08, py + 0.08, -1.92, 1.92, uv, 0.6)
        add_box_g(bm, 2.46, 2.66, py - 0.08, py + 0.08, -1.92, 1.92, uv, 0.6)

    # Front lattice window frame & wooden grid bars (X in [-1.45..-0.25], Y in [1.52..2.46], Z = 1.88)
    add_box_g(bm, -1.52, -0.18, 1.48, 2.52, 1.82, 1.97, uv, 0.7)
    for gx in (-1.22, -0.95, -0.68, -0.42):
        add_box_g(bm, gx - 0.025, gx + 0.025, 1.54, 2.46, 1.88, 2.00, uv, 0.8)
    for gy in (1.76, 2.00, 2.24):
        add_box_g(bm, -1.46, -0.24, gy - 0.025, gy + 0.025, 1.88, 2.00, uv, 0.8)

    # West lean-to porch roof posts & crossbeam (X = -3.95, Z = -1.10 & +1.45)
    for pz in (-1.05, 1.42):
        add_box_g(bm, -4.05, -3.85, 0.02, 2.12, pz - 0.10, pz + 0.10, uv, 0.6)
    add_box_g(bm, -4.08, -3.82, 2.00, 2.16, -1.25, 1.58, uv, 0.6)
    add_box_g(bm, -4.05, -2.42, 2.04, 2.18, 1.32, 1.50, uv, 0.6)

    # Submerged heavy wooden pilings & cross-braces holding up the over-water stilt deck (Y = -2.45 .. +0.02)
    for px in (-4.05, -2.45, -0.85, 0.75, 2.35):
        for pz in (1.75, 3.05, 4.25):
            add_cyl_g(bm, (px, -1.22, pz), 0.13, 2.48, 'Y', 10, uv, 0.6)
    # Horizontal under-deck stringers & water-level tie rails
    for pz in (1.85, 3.05, 4.22):
        add_box_g(bm, -4.22, 2.52, -0.18, -0.02, pz - 0.11, pz + 0.11, uv, 0.6)
    for px in (-4.05, -2.45, -0.85, 0.75):
        add_box_g(bm, px - 0.09, px + 0.09, -0.78, -0.62, 1.75, 4.25, uv, 0.6)

    # Waterwheel outer axle bearing pier post (at X = +1.55, Z = +4.25 -> supports front end of axle!)
    add_box_g(bm, 1.40, 1.70, -2.45, 0.72, 4.18, 4.46, uv, 0.6)
    # Back axle support pier emerging from bank/mill corner (X = +1.55, Z = +3.10)
    add_box_g(bm, 1.40, 1.70, -2.45, 0.72, 3.02, 3.30, uv, 0.6)

    # Elevated Wooden Aqueduct Support Trestles extending EAST (X = +3.8, +6.2, +8.6, Z = +3.75)
    for tx in (3.85, 6.25, 8.65):
        y_top = 2.32 + (tx - 1.85) * 0.045
        for oz in (-0.42, 0.42):
            add_box_g(bm, tx - 0.10, tx + 0.10, -2.45, y_top, 3.75 + oz - 0.10, 3.75 + oz + 0.10, uv, 0.6)
        # Cross cap beam & mid brace
        add_box_g(bm, tx - 0.12, tx + 0.12, y_top - 0.16, y_top + 0.02, 3.20, 4.30, uv, 0.6)
        add_box_g(bm, tx - 0.08, tx + 0.08, 0.45, 0.62, 3.28, 4.22, uv, 0.6)
        # Diagonal brace strut
        add_box_g(bm, tx - 0.07, tx + 0.07, 0.60, y_top - 0.25, 3.35, 3.50, uv, 0.6, rot_z=0.32, pivot_g=(tx, 1.35, 3.42))

build_mesh(col1, "Mill_DarkTimberFrame", mat_cedar, make_mill_cedar)

# 1d. Weathered Timber Deck Planks, Rustic Door, Open Wooden Aqueduct Flume & Bucket
def make_mill_woodwork(bm, uv):
    # Individual plank courses across the stilt deck (X in [-4.22..+1.15], Z in [1.60..4.38], leaving open bay around wheel at X=+1.55!)
    n_planks = 12
    for i in range(n_planks):
        z0 = 1.62 + i * 0.23
        z1 = z0 + 0.205
        # Leave recessed bay on right front for spinning waterwheel (Z > 2.80, X > 0.35)
        x_end = 0.22 if z0 > 2.65 else 2.52
        add_box_g(bm, -4.22, x_end, -0.02, 0.08, z0, z1, uv, 0.72)

    # Low rustic deck bollard posts along water edge
    for px in (-4.10, -2.55, -0.95, 0.12):
        add_box_g(bm, px - 0.09, px + 0.09, 0.06, 0.48, 4.24, 4.40, uv, 0.7)

    # Open U-shaped Elevated Wooden Water Aqueduct Flume (X = +1.72 -> +9.80, Z = 3.38..4.12)
    # Slopes gently downward from East (+9.80, Y=2.66) to West spout (+1.72, Y=2.30) right over wheel top!
    n_seg = 10
    for i in range(n_seg):
        t0 = i / n_seg
        t1 = (i + 1) / n_seg
        xa = 1.68 + t0 * 8.12
        xb = 1.68 + t1 * 8.12 + 0.04
        ym = 2.30 + 0.5 * (t0 + t1) * 0.36
        # Bottom flume plank
        add_box_g(bm, xa, xb, ym - 0.08, ym + 0.02, 3.40, 4.10, uv, 0.65)
        # North & South trough side boards
        add_box_g(bm, xa, xb, ym, ym + 0.36, 3.34, 3.44, uv, 0.65)
        add_box_g(bm, xa, xb, ym, ym + 0.36, 4.06, 4.16, uv, 0.65)

    # Rustic timber bucket resting on deck near west porch (-3.15, 0.08, 2.15)
    add_cyl_g(bm, (-3.15, 0.34, 2.18), 0.24, 0.52, 'Y', 10, uv, 0.85)
    # Mill wooden door on west plaster wall
    add_box_g(bm, -2.54, -2.42, 0.36, 2.02, -0.25, 0.85, uv, 0.7)

build_mesh(col1, "Mill_TimberDeckAndAqueduct", mat_wood, make_mill_woodwork)

# 1e. Dark Grey Tiled Gable Roof + West Lean-To Tiled Awning + Roof Ridge
def make_mill_roof(bm, uv):
    # Main gable roof slopes (South & North) with generous Jiangnan eaves overhang
    add_slope_roof_g(bm, -3.05, 3.15, 0.0, 4.58,  2.42, 2.66, 0.14, uv, 0.55)
    add_slope_roof_g(bm, -3.05, 3.15, 0.0, 4.58, -2.42, 2.66, 0.14, uv, 0.55)
    # West side lean-to awning roof sloping outward toward -X (from X=-2.45, Y=2.72 down to X=-4.30, Y=2.04)
    pts_top = [
        g2b(-2.42, 2.74, -1.42),
        g2b(-2.42, 2.74,  1.72),
        g2b(-4.32, 2.02,  1.72),
        g2b(-4.32, 2.02, -1.42),
    ]
    pts_bot = [
        g2b(-2.42, 2.60, -1.42),
        g2b(-2.42, 2.60,  1.72),
        g2b(-4.32, 1.88,  1.72),
        g2b(-4.32, 1.88, -1.42),
    ]
    tv = [bm.verts.new(p) for p in pts_top]
    bv = [bm.verts.new(p) for p in pts_bot]
    f_top = bm.faces.new(tv)
    bm.faces.new(list(reversed(bv)))
    for i in range(4):
        ni = (i + 1) % 4
        bm.faces.new((bv[i], bv[ni], tv[ni], tv[i]))
    for lp in f_top.loops:
        idx = tv.index(lp.vert)
        lp[uv].uv = (0.0 if idx in (0, 3) else 1.85, 0.0 if idx in (0, 1) else 1.25)

def make_mill_ridge(bm, uv):
    add_box_g(bm, -3.12, 3.22, 4.50, 4.74, -0.14, 0.14, uv, 0.6)
    # Upturned ridge end caps
    for sx in (-3.12, 3.22):
        add_box_g(bm, sx - 0.10, sx + 0.10, 4.58, 4.86, -0.16, 0.16, uv, 0.6)

build_mesh(col1, "Mill_TiledRoof", mat_roof, make_mill_roof)
build_mesh(col1, "Mill_RoofRidge", mat_ridge, make_mill_ridge)

# 1f. Plump Tied Burlap Grain Sacks on Deck + Stacked Rustic Firewood Logs outside West side!
def make_sacks(bm, uv):
    sack_specs = [
        (-1.42, 0.38, 2.48, 0.35, 0.38, 0.28),
        (-0.82, 0.34, 2.56, 0.33, 0.35, 0.28),
        (-1.10, 0.22, 2.98, 0.38, 0.23, 0.26),
    ]
    for cx, cy, cz, rx, ry, rz in sack_specs:
        res = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
        for v in res['verts']:
            # Soft settled bottom + cinched tied sack top!
            nz = v.co.z
            pinch = 1.0 - 0.34 * max(0.0, nz) ** 1.5
            if nz < -0.55:
                nz = -0.55 + (nz + 0.55) * 0.35
            v.co = g2b(cx + v.co.x * rx * pinch, cy + nz * ry, cz - v.co.y * rz * pinch)
    for f in bm.faces:
        f.smooth = True
        for lp in f.loops:
            lp[uv].uv = (lp.vert.co.x * 1.1, lp.vert.co.z * 1.1)

def make_firewood(bm, uv):
    # Two rustic pyramid firewood log piles west of mill (warm dark cedar bark, zero green moss!)
    piles = [(-5.45, 0.10, 0.40), (-5.10, 0.10, 2.65)]
    for bx, by, bz in piles:
        rows = [(4, 0.0), (3, 0.21), (2, 0.42)]
        for count, y_off in rows:
            for j in range(count):
                z_off = (j - (count - 1) * 0.5) * 0.24
                add_cyl_g(bm, (bx, by + y_off, bz + z_off), 0.115, 1.32, 'X', 8, uv, 0.8)

def make_firewood_ends(bm, uv):
    # Crisp pale cut wood end-caps on each firewood log (reads unmistakably as chopped logs!)
    piles = [(-5.45, 0.10, 0.40), (-5.10, 0.10, 2.65)]
    for bx, by, bz in piles:
        rows = [(4, 0.0), (3, 0.21), (2, 0.42)]
        for count, y_off in rows:
            for j in range(count):
                z_off = (j - (count - 1) * 0.5) * 0.24
                for sx in (-0.67, 0.67):
                    add_cyl_g(bm, (bx + sx, by + y_off, bz + z_off), 0.095, 0.025, 'X', 8, uv, 0.9)

def make_iron_hoops(bm, uv):
    for hy in (0.20, 0.46):
        add_cyl_g(bm, (-3.15, hy, 2.18), 0.252, 0.045, 'Y', 12, uv, 1.0)
    # Rope neck ties around top of grain sacks
    for cx, cy, cz in ((-1.42, 0.64, 2.48), (-0.82, 0.58, 2.56)):
        add_cyl_g(bm, (cx, cy, cz), 0.11, 0.04, 'Y', 10, uv, 1.0)

build_mesh(col1, "Mill_GrainSacks", mat_flax, make_sacks)
build_mesh(col1, "Mill_FirewoodPiles", mat_bark, make_firewood)
build_mesh(col1, "Mill_FirewoodEnds", mat_wood, make_firewood_ends)
build_mesh(col1, "Mill_BucketHoops", mat_iron, make_iron_hoops)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col1.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_mill = r"d:\project\XianxiaHD2D\assets\models\waterwheel_mill.glb"
bpy.ops.export_scene.gltf(
    filepath=out_mill,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_WATERWHEEL_MILL -> {out_mill}")

# =========================================================================
# PART 2: INDEPENDENT ROTATING WOODEN PADDLE WATERWHEEL (axle at local 0,0,0!)
# Rotates smoothly around Godot Z axis (wheel face parallel to XY plane!)
# Radius = 1.95m (diameter 3.90m), Depth = 0.68m along Z
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
col2 = bpy.data.collections.new("WaterwheelWheel")
bpy.context.scene.collection.children.link(col2)

w_cedar = make_mat("Mat_DarkCedar",      (0.28, 0.20, 0.14))
w_wood  = make_mat("Mat_WeatheredPlank", (0.72, 0.58, 0.42))
w_iron  = make_mat("Mat_Stall_Iron",     (0.24, 0.26, 0.28))

R_OUT = 1.95
R_IN  = 1.56
Z_RIM = 0.28

def make_wheel_frame(bm, uv):
    # Central axle shaft spanning between front & back piers (Z in [-0.62, +0.62])
    add_cyl_g(bm, (0.0, 0.0, 0.0), 0.22, 1.24, 'Z', 12, uv, 0.7)
    # 12 heavy radial timber spokes on front & back wheel discs
    n_spokes = 12
    for i in range(n_spokes):
        ang = i * (math.tau / n_spokes)
        for sz in (-Z_RIM, Z_RIM):
            add_box_g(bm, -0.075, 0.075, 0.15, R_OUT - 0.06, sz - 0.06, sz + 0.06, uv, 0.7, rot_z=ang, pivot_g=(0.0, 0.0, sz))
    # Segmented double wooden circular rims (front & back, 24 crisp chords each!)
    n_seg = 24
    for r_mid, r_thick in ((R_OUT - 0.11, 0.18), (R_IN - 0.06, 0.12)):
        chord = (math.tau * r_mid / n_seg) * 1.12
        for i in range(n_seg):
            ang = i * (math.tau / n_seg)
            for sz in (-Z_RIM, Z_RIM):
                add_box_g(bm, -chord * 0.5, chord * 0.5, r_mid - r_thick * 0.5, r_mid + r_thick * 0.5, sz - 0.065, sz + 0.065, uv, 0.7, rot_z=ang, pivot_g=(0.0, 0.0, sz))

def make_wheel_paddles(bm, uv):
    # 16 broad angled wooden waterwheel paddle boards spanning cleanly between front & back rims!
    n_pad = 16
    for i in range(n_pad):
        ang = i * (math.tau / n_pad)
        # Main paddle blade
        add_box_g(bm, -0.045, 0.045, R_IN - 0.02, R_OUT + 0.08, -Z_RIM - 0.06, Z_RIM + 0.06, uv, 0.8, rot_z=ang, pivot_g=(0.0, 0.0, 0.0))
        # Inner scoop lip so buckets catch water convincingly
        add_box_g(bm, 0.0, 0.18, R_IN - 0.04, R_IN + 0.04, -Z_RIM - 0.05, Z_RIM + 0.05, uv, 0.8, rot_z=ang, pivot_g=(0.0, 0.0, 0.0))

def make_wheel_iron(bm, uv):
    for sz in (-0.34, 0.34):
        add_cyl_g(bm, (0.0, 0.0, sz), 0.25, 0.08, 'Z', 12, uv, 1.0)

build_mesh(col2, "Waterwheel_SpokesAndRims", w_cedar, make_wheel_frame)
build_mesh(col2, "Waterwheel_Paddles", w_wood, make_wheel_paddles)
build_mesh(col2, "Waterwheel_HubIron", w_iron, make_wheel_iron)

bpy.ops.object.select_all(action='DESELECT')
for o in col2.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_wheel = r"d:\project\XianxiaHD2D\assets\models\waterwheel_wheel.glb"
bpy.ops.export_scene.gltf(
    filepath=out_wheel,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_WATERWHEEL_WHEEL -> {out_wheel}")
