import bpy, bmesh, math, os
from mathutils import Vector

# =========================================================================
# QINGLAN SOUTH SUBURB — SINGLE-ARCH BLUESTONE BRIDGE WITH 4 TILED LANTERNS
# - Local origin (0, 0, 0) placed at Godot (3.50, -8.00, 57.50), yaw = 0°
# - Length: Z in [-6.40, +6.40] (12.80m total), Walkable deck X in [-1.68, +1.68]
# - Graceful arch crown at Y = +1.22m (world Y = -6.78m, clear arch vault above -8.75m stream!)
# - Submerged stone abutments buried to Y = -2.30m (world -10.30m, zero gap!)
# - 4 Iconic Tiled-Roof Bridgehead Stone Lanterns matching south_suburb_concept.png!
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = bpy.data.collections.new("StoneArchBridge")
scene.collection.children.link(col)

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

mat_wall    = make_mat("Mat_PixelStoneWall",  (0.56, 0.58, 0.55))
mat_carved  = make_mat("Mat_CarvedStone",     (0.68, 0.67, 0.63))
mat_step    = make_mat("Mat_CourtyardPavers", (0.66, 0.65, 0.60))
mat_roof    = make_mat("Mat_PixelTileRoof",   (0.22, 0.25, 0.28))
mat_cedar   = make_mat("Mat_DarkCedar",      (0.28, 0.20, 0.14))
mat_lantern = make_mat("Mat_LanternPaper",   (1.00, 0.78, 0.36))

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def arch_deck_y(gz):
    # Smooth arch profile: 0.0 at |gz| >= 6.10, +1.22m flat-ish crown at gz = 0
    az = abs(gz)
    if az >= 6.10:
        return 0.0
    if az <= 1.20:
        return 1.22
    t = (az - 1.20) / (6.10 - 1.20) # 0 at crown edge -> 1 at approach foot
    return 1.22 * (0.5 * (1.0 + math.cos(t * math.pi))) ** 0.92

def arch_vault_y(gz):
    # Semicircular under-arch vault over stream (Z in [-4.25, +4.25]), springing from Y = -1.15m to Y = +0.62m!
    az = abs(gz)
    R = 4.25
    if az >= R:
        return -2.35
    # Elliptical arch: semi-major Z = 4.25, rise = 1.77m from -1.15m to +0.62m
    return -1.15 + 1.77 * math.sqrt(max(0.0, 1.0 - (az / R) ** 2))

def add_box_g(bm, x0, x1, y0, y1, z0, z1, uv_layer=None, uv_scale=0.50):
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res['verts']
    for v in verts:
        gx = cx + v.co.x * sx
        gy = cy + v.co.z * sy
        gz = cz - v.co.y * sz
        v.co = g2b(gx, gy, gz)
    if uv_layer is not None:
        vset = set(verts)
        for f in bm.faces:
            if all(v in vset for v in f.verts):
                n = f.normal
                for lp in f.loops:
                    co = lp.vert.co
                    if abs(n.z) > 0.7:
                        lp[uv_layer].uv = (co.x * uv_scale, co.y * uv_scale)
                    elif abs(n.y) > 0.7:
                        lp[uv_layer].uv = (co.x * uv_scale, co.z * uv_scale)
                    else:
                        lp[uv_layer].uv = (co.y * uv_scale, co.z * uv_scale)
    return verts

def build_mesh(name, mat, fn):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    fn(bm, uv_layer)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(mat)
    return obj

# 1. Vaulted Stone Arch Body & Deep Submerged Abutments
def make_arch_body(bm, uv):
    N = 32
    zs = [-6.30 + (12.60 * i / N) for i in range(N + 1)]
    hw = 2.04
    rings_w, rings_e = [], []
    for z in zs:
        yt = arch_deck_y(z) - 0.04
        yb = arch_vault_y(z)
        if yb > yt - 0.26:
            yb = yt - 0.26
        vw_t = bm.verts.new(g2b(-hw, yt, z))
        vw_b = bm.verts.new(g2b(-hw, yb, z))
        ve_t = bm.verts.new(g2b( hw, yt, z))
        ve_b = bm.verts.new(g2b( hw, yb, z))
        rings_w.append((vw_t, vw_b))
        rings_e.append((ve_t, ve_b))

    for i in range(N):
        wt0, wb0 = rings_w[i]
        wt1, wb1 = rings_w[i + 1]
        et0, eb0 = rings_e[i]
        et1, eb1 = rings_e[i + 1]
        # West spandrel wall, East spandrel wall, Under-arch vault soffit, Deck sub-bed
        bm.faces.new((wb0, wb1, wt1, wt0))
        bm.faces.new((eb1, eb0, et0, et1))
        bm.faces.new((wb1, wb0, eb0, eb1))
        bm.faces.new((wt0, wt1, et1, et0))
    # Cap North and South ends buried cleanly into earth
    bm.faces.new((rings_w[0][1], rings_w[0][0], rings_e[0][0], rings_e[0][1]))
    bm.faces.new((rings_e[-1][1], rings_e[-1][0], rings_w[-1][0], rings_w[-1][1]))

    # Deep sturdy stone bank-wing abutments at both ends (Z in [-6.55..-4.20] & [+4.20..+6.55])
    for sz in (-1.0, 1.0):
        z0 = min(sz * 4.20, sz * 6.50)
        z1 = max(sz * 4.20, sz * 6.50)
        add_box_g(bm, -2.14, 2.14, -2.35, -0.02, z0, z1, uv, 0.45)

    for f in bm.faces:
        n = f.normal
        for lp in f.loops:
            co = lp.vert.co
            if abs(n.z) > 0.7:
                lp[uv].uv = (co.x * 0.45, co.y * 0.45)
            elif abs(n.y) > 0.7:
                lp[uv].uv = (co.x * 0.45, co.z * 0.45)
            else:
                lp[uv].uv = (co.y * 0.45, co.z * 0.45)

build_mesh("ArchBridge_MasonryBody", mat_wall, make_arch_body)

# 2. Stepped Bluestone Arch Deck (Broad flat crown + 8 crisp ascending/descending steps per side!)
def make_bridge_steps(bm, uv):
    # Flat center crown deck (Z in [-1.25, +1.25], Y = +1.22m)
    add_box_g(bm, -1.72, 1.72, 1.04, 1.24, -1.26, 1.26, uv, 0.56)
    # Symmetrical broad gentle steps on North (-Z) and South (+Z) ramps
    n_steps = 8
    z_start = 1.24
    z_end   = 6.16
    dz = (z_end - z_start) / n_steps # ~0.615m comfortable broad bridge treads
    for side in (-1.0, 1.0):
        for k in range(n_steps):
            za = side * (z_start + k * dz)
            zb = side * (z_start + (k + 1) * dz + 0.04)
            z0, z1 = min(za, zb), max(za, zb)
            z_mid = 0.5 * (z0 + z1)
            yt = arch_deck_y(z_mid)
            add_box_g(bm, -1.72, 1.72, yt - 0.24, yt + 0.02, z0, z1, uv, 0.56)
    # Flush ground-entry threshold slabs on both banks (Z = ±6.15..±6.55)
    for side in (-1.0, 1.0):
        z0 = min(side * 6.08, side * 6.56)
        z1 = max(side * 6.08, side * 6.56)
        add_box_g(bm, -1.78, 1.78, -0.35, 0.03, z0, z1, uv, 0.56)

build_mesh("ArchBridge_SteppedDeck", mat_step, make_bridge_steps)

# 3. Carved Arch Keystone Ring, Continuous Curved Stone Balustrades, Posts & Lantern Pedestals
def make_carved_stonework(bm, uv):
    # Protruding carved voussoir arch trim along West & East arch openings
    N_ring = 20
    R = 4.25
    for sx in (-2.04, 2.04):
        x0, x1 = (sx - 0.11, sx + 0.04) if sx < 0 else (sx - 0.04, sx + 0.11)
        for i in range(N_ring):
            a0 = math.pi * (i / N_ring)
            a1 = math.pi * ((i + 1) / N_ring)
            am = 0.5 * (a0 + a1)
            zm = -R * math.cos(am)
            ym = -1.15 + 1.77 * math.sin(am)
            add_box_g(bm, x0, x1, ym - 0.04, ym + 0.24, zm - 0.24, zm + 0.24, uv, 0.6)

    # Continuous carved stone balustrades following the smooth arch curve on West & East edges
    N_rail = 24
    for sx in (-1.88, 1.88):
        # Lower plinth curb + carved parapet panel + rounded top handrail
        for i in range(N_rail):
            z0 = -5.75 + (11.50 * i / N_rail)
            z1 = -5.75 + (11.50 * (i + 1) / N_rail) + 0.02
            zm = 0.5 * (z0 + z1)
            ym = arch_deck_y(zm)
            # Base plinth curb
            add_box_g(bm, sx - 0.20, sx + 0.20, ym - 0.16, ym + 0.18, z0, z1, uv, 0.52)
            # Solid carved balustrade stone slab (recessed slightly)
            add_box_g(bm, sx - 0.13, sx + 0.13, ym + 0.16, ym + 0.72, z0, z1, uv, 0.52)
            # Broad top stone handrail coping
            add_box_g(bm, sx - 0.20, sx + 0.20, ym + 0.70, ym + 0.84, z0, z1, uv, 0.52)

        # Intermediate carved stone newel posts with lotus bud finials
        for pz in (-3.85, -1.65, 1.65, 3.85):
            yp = arch_deck_y(pz)
            add_box_g(bm, sx - 0.23, sx + 0.23, yp - 0.08, yp + 0.96, pz - 0.22, pz + 0.22, uv, 0.55)
            add_box_g(bm, sx - 0.26, sx + 0.26, yp + 0.94, yp + 1.04, pz - 0.25, pz + 0.25, uv, 0.55)
            # Lotus bud finial
            res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.115)
            for v in res['verts']:
                v.co.z *= 1.25
                v.co += g2b(sx, yp + 1.15, pz)

        # 4 Corner Bridgehead Stone Lantern Pedestals (Z = ±5.95)
        for pz in (-5.95, 5.95):
            yp = arch_deck_y(pz) # ~0.04m
            # Heavy stepped stone pedestal base (buried deep so never floats!)
            add_box_g(bm, sx - 0.34, sx + 0.34, -0.55, yp + 0.22, pz - 0.34, pz + 0.34, uv, 0.55)
            add_box_g(bm, sx - 0.26, sx + 0.26, yp + 0.20, yp + 1.06, pz - 0.26, pz + 0.26, uv, 0.55)
            # Carved stone lantern sill plate
            add_box_g(bm, sx - 0.34, sx + 0.34, yp + 1.04, yp + 1.16, pz - 0.34, pz + 0.34, uv, 0.55)

build_mesh("ArchBridge_CarvedBalustrades", mat_carved, make_carved_stonework)

# 4. Bridgehead Lantern Glowing Cores (Mat_LanternPaper) + Wooden Mullions (Mat_DarkCedar) + Tiled Pyramidal Roof Caps (Mat_PixelTileRoof)
LANTERN_COORDS = [(-1.88, -5.95), (1.88, -5.95), (-1.88, 5.95), (1.88, 5.95)]

def make_lantern_glow(bm, uv):
    for sx, pz in LANTERN_COORDS:
        yp = arch_deck_y(pz)
        add_box_g(bm, sx - 0.20, sx + 0.20, yp + 1.15, yp + 1.56, pz - 0.20, pz + 0.20, uv, 1.0)

def make_lantern_frames(bm, uv):
    for sx, pz in LANTERN_COORDS:
        yp = arch_deck_y(pz)
        for ox in (-0.21, 0.21):
            for oz in (-0.21, 0.21):
                add_box_g(bm, sx + ox - 0.035, sx + ox + 0.035, yp + 1.14, yp + 1.58, pz + oz - 0.035, pz + oz + 0.035, uv, 1.0)

def make_lantern_roofs(bm, uv):
    for sx, pz in LANTERN_COORDS:
        yp = arch_deck_y(pz)
        # 4-tier swept pyramidal dark-grey tiled roof cap (exact match to south_suburb_concept.png!)
        tiers = [
            (0.48, yp + 1.54, yp + 1.66),
            (0.37, yp + 1.65, yp + 1.77),
            (0.24, yp + 1.76, yp + 1.88),
            (0.11, yp + 1.87, yp + 1.98),
        ]
        for hw, y0, y1 in tiers:
            add_box_g(bm, sx - hw, sx + hw, y0, y1, pz - hw, pz + hw, uv, 0.85)
        # Roof apex finial knob
        add_box_g(bm, sx - 0.055, sx + 0.055, yp + 1.96, yp + 2.09, pz - 0.055, pz + 0.055, uv, 0.85)

build_mesh("ArchBridge_LanternGlow", mat_lantern, make_lantern_glow)
build_mesh("ArchBridge_LanternFrames", mat_cedar, make_lantern_frames)
build_mesh("ArchBridge_LanternRoofs", mat_roof, make_lantern_roofs)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_glb = r"d:\project\XianxiaHD2D\assets\models\stone_arch_bridge.glb"
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_STONE_ARCH_BRIDGE -> {out_glb}")
