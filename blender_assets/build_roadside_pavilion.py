import bpy, bmesh, math, os
from mathutils import Vector, Matrix

# =========================================================================
# QINGLAN SOUTH SUBURB — ROADSIDE TILED REST PAVILION + CARVED WAYMARKER STELE
# Exports TWO clean GLBs matching south_suburb_concept.png 1:1:
#   1) assets/models/roadside_pavilion.glb (Placed at (13.80, -8.00, 70.60), yaw = 0°)
#      Square 4.2m x 4.2m open-air dark-tiled Jiangnan rest pavilion on 2-step bluestone
#      plinth, west walk-in steps, cedar columns & rails, stone benches, low tea table
#      with teapot & cups, warm hanging paper lantern, wicker basket!
#   2) assets/models/waymarker_stele.glb   (Placed at (7.60, -8.00, 65.40), yaw = 0°)
#      Carved weathered bluestone roadside waymarker tablet on stepped plinth!
# =========================================================================

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def add_box_g(bm, x0, x1, y0, y1, z0, z1, uv=None, uv_scale=0.55):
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

def add_cyl_g(bm, center_g, radius, length, axis='Y', segs=12, uv=None, uv_scale=0.65):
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
# PART 1: ROADSIDE TILED REST PAVILION
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
col1 = bpy.data.collections.new("RoadsidePavilion")
bpy.context.scene.collection.children.link(col1)

m_stone   = make_mat("Mat_PixelStoneWall", (0.56, 0.58, 0.55))
m_carved  = make_mat("Mat_CarvedStone",    (0.68, 0.67, 0.63))
m_paver   = make_mat("Mat_CourtyardPavers",(0.54, 0.54, 0.50))
m_cedar   = make_mat("Mat_DarkCedar",      (0.28, 0.20, 0.14))
m_wood    = make_mat("Mat_InnJoinery",     (0.54, 0.40, 0.28))
m_roof    = make_mat("Mat_PixelTileRoof",  (0.22, 0.25, 0.28))
m_ridge   = make_mat("Mat_RoofRidge",      (0.32, 0.36, 0.40))
m_lantern = make_mat("Mat_LanternPaper",   (1.00, 0.78, 0.36))
m_clay    = make_mat("Mat_Stall_JarClay",  (0.56, 0.30, 0.22))
m_wicker  = make_mat("Mat_Stall_Wicker",   (0.70, 0.56, 0.34))

# 1a. Two-Step Bluestone Plinth + West Entrance Steps (buried to -0.85m!)
def make_pav_plinth(bm, uv):
    # Outer lower stone plinth tier (4.44m x 4.44m, Y = -0.85 .. +0.18)
    add_box_g(bm, -2.22, 2.22, -0.85, 0.18, -2.22, 2.22, uv, 0.48)
    # Upper stone platform skirt (4.06m x 4.06m, Y = 0.16 .. +0.34)
    add_box_g(bm, -2.03, 2.03, 0.16, 0.34, -2.03, 2.03, uv, 0.48)
    # West walk-in steps welcoming straight off the South Suburb path (X = -2.62 .. -2.02, Z in [-0.96..+0.96])
    add_box_g(bm, -2.62, -2.18, -0.55, 0.17, -0.98, 0.98, uv, 0.55)
    add_box_g(bm, -2.28, -1.96, -0.55, 0.35, -0.92, 0.92, uv, 0.55)

def make_pav_deck(bm, uv):
    # Crisp dressed bluestone floor pavers on top of plinth (Y = 0.34 .. 0.38)
    add_box_g(bm, -2.02, 2.02, 0.33, 0.38, -2.02, 2.02, uv, 0.52)

def make_pav_stone_benches(bm, uv):
    # 4 carved column pedestal drums at (±1.62, ±1.62)
    for sx in (-1.62, 1.62):
        for sz in (-1.62, 1.62):
            add_cyl_g(bm, (sx, 0.45, sz), 0.19, 0.16, 'Y', 10, uv, 0.6)
    # Built-in carved stone rest benches along North (-Z) and East (+X) inner perimeter!
    add_box_g(bm, -1.25, 1.25, 0.38, 0.80, -1.56, -1.06, uv, 0.55) # North stone bench
    add_box_g(bm,  1.06, 1.56, 0.38, 0.80, -1.25,  1.25, uv, 0.55) # East stone bench
    # Stone finial lotus orb at roof apex (Y = 4.65)
    add_cyl_g(bm, (0.0, 4.54, 0.0), 0.22, 0.14, 'Y', 8, uv, 0.8)
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.16)
    for v in res['verts']:
        v.co.z *= 1.30
        v.co += g2b(0.0, 4.74, 0.0)

build_mesh(col1, "Pav_StonePlinth", m_stone, make_pav_plinth)
build_mesh(col1, "Pav_BluestoneDeck", m_paver, make_pav_deck)
build_mesh(col1, "Pav_StoneBenchesAndFinial", m_carved, make_pav_stone_benches)

# 1b. Dark Cedar Columns, Perimeter Rails, Overhead Eaves Lintels & Brackets
def make_pav_cedar(bm, uv):
    # 4 square-beveled dark cedar columns at (±1.62, ±1.62), Y = 0.48 .. 2.86
    for sx in (-1.62, 1.62):
        for sz in (-1.62, 1.62):
            add_cyl_g(bm, (sx, 1.68, sz), 0.125, 2.40, 'Y', 10, uv, 0.65)
    # Upper ring beams + carved frieze rail + corner brackets
    for sz in (-1.62, 1.62):
        add_box_g(bm, -1.74, 1.74, 2.66, 2.86, sz - 0.11, sz + 0.11, uv, 0.65)
        add_box_g(bm, -1.68, 1.68, 2.38, 2.50, sz - 0.06, sz + 0.06, uv, 0.65)
    for sx in (-1.62, 1.62):
        add_box_g(bm, sx - 0.11, sx + 0.11, 2.66, 2.86, -1.74, 1.74, uv, 0.65)
        add_box_g(bm, sx - 0.06, sx + 0.06, 2.38, 2.50, -1.68, 1.68, uv, 0.65)

    # Rustic wooden backrest railings along North (-Z), East (+X), and South (+Z) (West side 100% open!)
    # South balustrade (X in [-1.52..+1.52], Z = +1.62)
    add_box_g(bm, -1.56, 1.56, 1.06, 1.15, 1.56, 1.68, uv, 0.7)
    add_box_g(bm, -1.56, 1.56, 0.56, 0.64, 1.58, 1.66, uv, 0.7)
    for bx in (-1.05, -0.52, 0.0, 0.52, 1.05):
        add_box_g(bm, bx - 0.04, bx + 0.04, 0.58, 1.10, 1.59, 1.65, uv, 0.7)
    # North balustrade (X in [-1.52..+1.52], Z = -1.62)
    add_box_g(bm, -1.56, 1.56, 1.06, 1.15, -1.68, -1.56, uv, 0.7)
    for bx in (-1.05, -0.52, 0.0, 0.52, 1.05):
        add_box_g(bm, bx - 0.04, bx + 0.04, 0.78, 1.10, -1.65, -1.59, uv, 0.7)
    # East balustrade (X = +1.62, Z in [-1.52..+1.52])
    add_box_g(bm, 1.56, 1.68, 1.06, 1.15, -1.56, 1.56, uv, 0.7)
    for bz in (-1.05, -0.52, 0.0, 0.52, 1.05):
        add_box_g(bm, 1.59, 1.65, 0.78, 1.10, bz - 0.04, bz + 0.04, uv, 0.7)

    # Low wooden tea table centered inside pavilion (-0.15, 0.38..1.04, +0.18)
    add_box_g(bm, -0.68, 0.38, 0.94, 1.02, -0.22, 0.56, uv, 0.75)
    for lx in (-0.60, 0.30):
        for lz in (-0.14, 0.48):
            add_box_g(bm, lx - 0.045, lx + 0.045, 0.38, 0.96, lz - 0.045, lz + 0.045, uv, 0.75)

    # Lantern hanging hook rod on SW eave (-1.62, 1.88..2.68, +1.08)
    add_box_g(bm, -1.64, -1.60, 2.08, 2.68, 1.06, 1.10, uv, 0.8)
    add_box_g(bm, -1.74, -1.50, 2.04, 2.10, 0.96, 1.20, uv, 0.8)
    add_box_g(bm, -1.72, -1.52, 1.68, 1.74, 0.98, 1.18, uv, 0.8)

build_mesh(col1, "Pav_TimberColumnsAndTable", m_cedar, make_pav_cedar)

# 1c. Sweeping 4-Slope Pyramidal Dark-Grey Tiled Roof (四坡攒尖青瓦顶) + Smooth Continuous Corner Hip Ridges
def make_pav_roof(bm, uv):
    # Subtle concavely curved Chinese hip pyramid built in 3 clean tiered slopes!
    # CRITICAL: inn_pan_tiles.gdshader treats UV.x < -0.5 as solid grey ridge cap, so ALL tile UVs MUST be strictly >= 0.0!
    rings = [
        (2.58, 2.50),
        (1.86, 3.04),
        (0.98, 3.74),
        (0.16, 4.50),
    ]
    thick = 0.14
    v_acc = 0.0
    for r_i in range(len(rings) - 1):
        w0, y0 = rings[r_i]
        w1, y1 = rings[r_i + 1]
        sides = [
            ((-w0, -w0), ( w0, -w0), ( w1, -w1), (-w1, -w1)), # North
            (( w0, -w0), ( w0,  w0), ( w1,  w1), ( w1, -w1)), # East
            (( w0,  w0), (-w0,  w0), (-w1,  w1), ( w1,  w1)), # South
            ((-w0,  w0), (-w0, -w0), (-w1, -w1), (-w1,  w1)), # West
        ]
        run_len = math.hypot(w0 - w1, y1 - y0) * 0.62
        for p0, p1, p2, p3 in sides:
            tv = [
                bm.verts.new(g2b(p0[0], y0, p0[1])),
                bm.verts.new(g2b(p1[0], y0, p1[1])),
                bm.verts.new(g2b(p2[0], y1, p2[1])),
                bm.verts.new(g2b(p3[0], y1, p3[1])),
            ]
            bv = [
                bm.verts.new(g2b(p0[0], y0 - thick, p0[1])),
                bm.verts.new(g2b(p1[0], y0 - thick, p1[1])),
                bm.verts.new(g2b(p2[0], y1 - thick, p2[1])),
                bm.verts.new(g2b(p3[0], y1 - thick, p3[1])),
            ]
            f_top = bm.faces.new(tv)
            bm.faces.new(list(reversed(bv)))
            for k in range(4):
                nk = (k + 1) % 4
                bm.faces.new((bv[k], bv[nk], tv[nk], tv[k]))
            # Strictly positive centered UVs (>= 0.0!) so EVERY slope renders crisp horizontal clay tile courses!
            u_center = 3.0
            u_h0 = w0 * 0.95
            u_h1 = w1 * 0.95
            uv_pts = [
                (u_center - u_h0, v_acc),
                (u_center + u_h0, v_acc),
                (u_center + u_h1, v_acc + run_len),
                (u_center - u_h1, v_acc + run_len),
            ]
            for lp, uv_c in zip(f_top.loops, uv_pts):
                lp[uv].uv = uv_c
        v_acc += run_len
    # Ensure bottom & eave edge loops also have safe positive UVs
    for f in bm.faces:
        for lp in f.loops:
            if lp[uv].uv.x == 0.0 and lp[uv].uv.y == 0.0:
                lp[uv].uv = (0.25, 0.25)

def make_pav_ridges(bm, uv):
    # 4 smooth continuous swept corner hip ridge ribs curving gracefully from apex down to upturned eaves corners!
    n_pts = 9
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            # Perpendicular horizontal axis for ridge rib width
            px, pz = -sz * 0.7071, sx * 0.7071
            hw = 0.085
            hh = 0.095
            rings_r = []
            for i in range(n_pts):
                t = i / float(n_pts - 1)
                rad = 0.10 + t * 2.58
                # Follows exact concave roof slope + gentle upturned flying eave corner!
                if t < 0.35:
                    y = 4.54 - (t / 0.35) * 0.78
                elif t < 0.70:
                    y = 3.76 - ((t - 0.35) / 0.35) * 0.70
                else:
                    y = 3.06 - ((t - 0.70) / 0.30) * 0.54 + 0.10 * (((t - 0.70) / 0.30) ** 2)
                cx, cz = sx * rad, sz * rad
                v0 = bm.verts.new(g2b(cx - px * hw, y - hh * 0.4, cz - pz * hw))
                v1 = bm.verts.new(g2b(cx + px * hw, y - hh * 0.4, cz + pz * hw))
                v2 = bm.verts.new(g2b(cx + px * hw * 0.72, y + hh, cz + pz * hw * 0.72))
                v3 = bm.verts.new(g2b(cx - px * hw * 0.72, y + hh, cz - pz * hw * 0.72))
                rings_r.append((v0, v1, v2, v3))
            for i in range(n_pts - 1):
                ra, rb = rings_r[i], rings_r[i + 1]
                for k in range(4):
                    nk = (k + 1) % 4
                    bm.faces.new((ra[k], ra[nk], rb[nk], rb[k]))
            bm.faces.new(rings_r[0])
            bm.faces.new(list(reversed(rings_r[-1])))
    for f in bm.faces:
        for lp in f.loops:
            co = lp.vert.co
            lp[uv].uv = (abs(co.x) * 0.8 + 0.2, abs(co.y) * 0.8 + 0.2)

build_mesh(col1, "Pav_TiledRoof", m_roof, make_pav_roof)
build_mesh(col1, "Pav_CornerRidges", m_ridge, make_pav_ridges)

# 1d. Warm Paper Lantern, Clay Teapot & Cups on Table, Rustic Wicker Basket outside East Corner!
def make_pav_lantern(bm, uv):
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.165)
    for v in res['verts']:
        v.co.z *= 1.25
        v.co += g2b(-1.62, 1.88, 1.08)

def make_pav_tea_set(bm, uv):
    # Clay teapot + 2 tiny teacups resting on the low wooden table (Y = 1.02)
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.12)
    for v in res['verts']:
        v.co.z *= 0.85
        v.co += g2b(-0.22, 1.11, 0.16)
    for cx, cz in ((-0.44, 0.28), (0.04, 0.08)):
        add_cyl_g(bm, (cx, 1.06, cz), 0.048, 0.08, 'Y', 8, uv, 1.0)

def make_pav_basket(bm, uv):
    # Plump woven harvest basket tucked right outside east plinth (2.38, 0.26, 0.65)
    add_cyl_g(bm, (2.38, 0.26, 0.65), 0.28, 0.52, 'Y', 10, uv, 0.85)

build_mesh(col1, "Pav_LanternGlow", m_lantern, make_pav_lantern)
build_mesh(col1, "Pav_ClayTeaSet", m_clay, make_pav_tea_set)
build_mesh(col1, "Pav_WickerBasket", m_wicker, make_pav_basket)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col1.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_pav = r"d:\project\XianxiaHD2D\assets\models\roadside_pavilion.glb"
bpy.ops.export_scene.gltf(
    filepath=out_pav,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_ROADSIDE_PAVILION -> {out_pav}")

# =========================================================================
# PART 2: CARVED BLUESTONE WAYMARKER STELE (青石指路碑)
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
col2 = bpy.data.collections.new("WaymarkerStele")
bpy.context.scene.collection.children.link(col2)

s_base  = make_mat("Mat_PixelStoneWall", (0.54, 0.56, 0.53))
s_stele = make_mat("Mat_CarvedStone",    (0.68, 0.67, 0.62))

def make_stele_base(bm, uv):
    # Stepped weathered bluestone plinth buried to -0.45m
    add_box_g(bm, -0.56, 0.56, -0.45, 0.18, -0.36, 0.36, uv, 0.6)
    add_box_g(bm, -0.46, 0.46,  0.16, 0.34, -0.28, 0.28, uv, 0.6)

def make_stele_tablet(bm, uv):
    # Tall classic Chinese rounded-cap stone waymarker stele (0.76m wide x 1.62m high)
    add_box_g(bm, -0.38, 0.38, 0.32, 1.44, -0.14, 0.14, uv, 0.65)
    # Recessed carved border molding frame on front & back
    add_box_g(bm, -0.32, 0.32, 0.46, 1.38, -0.165, 0.165, uv, 0.65)
    # Rounded stone arch cap
    for k in range(5):
        t = (k + 0.5) / 5.0
        hw = 0.38 * math.sqrt(max(0.05, 1.0 - t * t))
        y0 = 1.42 + k * 0.06
        add_box_g(bm, -hw, hw, y0, y0 + 0.075, -0.145, 0.145, uv, 0.65)

build_mesh(col2, "Waymarker_Base", s_base, make_stele_base)
build_mesh(col2, "Waymarker_Tablet", s_stele, make_stele_tablet)

bpy.ops.object.select_all(action='DESELECT')
for o in col2.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_stele = r"d:\project\XianxiaHD2D\assets\models\waymarker_stele.glb"
bpy.ops.export_scene.gltf(
    filepath=out_stele,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_WAYMARKER_STELE -> {out_stele}")
