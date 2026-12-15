import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix

# =========================================================================
# QINGLAN SOUTH SUBURB — 16-BIT HD-2D SEGMENTED EMERALD BAMBOO CLUMP
# - 6 gracefully arching segmented bamboo culms with physical bamboo nodes (竹节)
# - ~76 airy 3D crossed bamboo frond sprig cards (Mat_True3D_BambooLeaves) with
#   baked dome normals & vertex-color crown AO matching pixel_foliage_cluster.gdshader!
# - Dedicated CanopyShadowProxy for crisp dappled bamboo shadows at 0 extra draw cost!
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = bpy.data.collections.new("BambooClump")
scene.collection.children.link(col)

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

mat_culm   = make_mat("Mat_BambooCulm",          (0.28, 0.56, 0.24))
mat_leaves = make_mat("Mat_True3D_BambooLeaves", (0.34, 0.66, 0.28))

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

rng = random.Random(20261215)

# 6 organically arranged bold emerald culms in one natural grove clump (x0, z0, height, base_r, lean_x, lean_z)
STALKS = [
    ( 0.00,  0.00, 6.60, 0.118,  0.22,  0.14),
    (-0.52,  0.34, 5.85, 0.110, -0.44,  0.28),
    ( 0.56,  0.30, 5.55, 0.106,  0.48,  0.22),
    (-0.30, -0.46, 6.20, 0.112, -0.26, -0.34),
    ( 0.46, -0.40, 5.05, 0.100,  0.38, -0.32),
    (-0.82, -0.06, 4.55, 0.094, -0.54, -0.08),
]

def stalk_pos(st, t):
    x0, z0, h, r0, lx, lz = st
    # Smooth upward growth with graceful upper-half bamboo arch
    bend = (max(0.0, t) ** 1.85)
    gx = x0 + lx * bend
    gy = -0.45 + (h + 0.45) * t
    gz = z0 + lz * bend
    return Vector((gx, gy, gz))

# 1. Segmented Bamboo Culms with Visible Raised Nodal Rings (竹节) & Slender Twig Shoots
mesh_c = bpy.data.meshes.new("Bamboo_Culms")
obj_c = bpy.data.objects.new("Bamboo_Culms", mesh_c)
col.objects.link(obj_c)
bm_c = bmesh.new()
uv_c = bm_c.loops.layers.uv.new("UVMap")

N_SEGS = 12
N_RING = 7
leaf_anchors = []

for s_idx, st in enumerate(STALKS):
    _, _, h, r0, _, _ = st
    rings = []
    for i in range(N_SEGS + 1):
        t = i / N_SEGS
        p = stalk_pos(st, t)
        p_next = stalk_pos(st, min(1.0, t + 0.04))
        tang = (p_next - p)
        if tang.length < 1e-5:
            tang = Vector((0, 1, 0))
        tang.normalize()
        # Orthonormal frame in Godot coords
        up_ref = Vector((1, 0, 0)) if abs(tang.x) < 0.8 else Vector((0, 0, 1))
        right = tang.cross(up_ref).normalized()
        fwd = right.cross(tang).normalized()

        # Subtle taper + physical nodal ring bulge every segment!
        r = r0 * (1.0 - 0.54 * t)
        ring_verts = []
        for k in range(N_RING):
            ang = k * (math.tau / N_RING)
            off = right * (math.cos(ang) * r) + fwd * (math.sin(ang) * r)
            wp = p + off
            ring_verts.append(bm_c.verts.new(g2b(wp.x, wp.y, wp.z)))
        rings.append((ring_verts, t))

        # Slight raised bamboo node collar ring at internode joints (0.12 .. 0.88)
        if 1 <= i <= N_SEGS - 1:
            r_node = r * 1.18
            nr_b, nr_t = [], []
            for k in range(N_RING):
                ang = k * (math.tau / N_RING)
                off = right * (math.cos(ang) * r_node) + fwd * (math.sin(ang) * r_node)
                pb = p - tang * 0.025 + off
                pt = p + tang * 0.025 + off
                nr_b.append(bm_c.verts.new(g2b(pb.x, pb.y, pb.z)))
                nr_t.append(bm_c.verts.new(g2b(pt.x, pt.y, pt.z)))
            for k in range(N_RING):
                nk = (k + 1) % N_RING
                f = bm_c.faces.new((nr_b[k], nr_b[nk], nr_t[nk], nr_t[k]))
                for lp in f.loops:
                    lp[uv_c].uv = (0.1, 0.01) # Maps cleanly to dark bamboo node band!

        # Keep lower 45% of emerald bamboo culms crisp & visible (iconic segmented bamboo trunks!)
        if t >= 0.46:
            leaf_anchors.append((p, t, s_idx))

    for i in range(N_SEGS):
        r_a, ta = rings[i]
        r_b, tb = rings[i + 1]
        for k in range(N_RING):
            nk = (k + 1) % N_RING
            f = bm_c.faces.new((r_a[k], r_a[nk], r_b[nk], r_b[k]))
            f.smooth = True
            u0, u1 = k / float(N_RING), (k + 1) / float(N_RING)
            v0, v1 = ta * (h * 0.55), tb * (h * 0.55)
            for lp, (u_v, v_v) in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                lp[uv_c].uv = (u_v, v_v)
    # Cap top tip
    bm_c.faces.new(rings[-1][0])

bmesh.ops.recalc_face_normals(bm_c, faces=bm_c.faces)
bm_c.to_mesh(mesh_c)
bm_c.free()
obj_c.data.materials.append(mat_culm)

# 2. Airy Volumetric 3D Pixel Bamboo Leaf Fronds (Mat_True3D_BambooLeaves)
mesh_l = bpy.data.meshes.new("Bamboo_FoliageFronds")
obj_l = bpy.data.objects.new("Bamboo_FoliageFronds", mesh_l)
col.objects.link(obj_l)
bm_l = bmesh.new()
uv_l = bm_l.loops.layers.uv.new("UVMap")
col_l = bm_l.loops.layers.color.new("Col")

# Compute grove canopy center for dome normal shading (matches pixel_foliage_cluster.gdshader!)
CANOPY_CENTER = Vector((0.0, 4.10, 0.0))

def add_bamboo_card(center_g, width, height, yaw, pitch, roll, ao_val):
    rot = Matrix.Rotation(yaw, 3, 'Z') @ Matrix.Rotation(pitch, 3, 'X') @ Matrix.Rotation(roll, 3, 'Y')
    hw, hh = width * 0.5, height * 0.5
    # Local quad in Blender XZ plane (facing -Y = Godot +Z toward camera!)
    local_pts = [
        Vector((-hw, 0.0, -hh)),
        Vector(( hw, 0.0, -hh)),
        Vector(( hw, 0.0,  hh)),
        Vector((-hw, 0.0,  hh)),
    ]
    uvs = [(0.0, 1.0), (1.0, 1.0), (1.0, 0.0), (0.0, 0.0)]
    bc = g2b(center_g.x, center_g.y, center_g.z)
    vs = [bm_l.verts.new(bc + (rot @ lp)) for lp in local_pts]
    f = bm_l.faces.new(vs)
    f.smooth = True
    # Sculptural canopy AO color (sunlit upper-west tips bright, deep emerald core rich!)
    c_val = max(0.54, min(1.08, ao_val))
    for lp, uv_pt in zip(f.loops, uvs):
        lp[uv_l].uv = uv_pt
        lp[col_l] = (c_val * 0.96, c_val * 1.02, c_val * 0.92, 1.0)

for p, t, s_idx in leaf_anchors:
    # More dense layered plumes near crown top (t > 0.65), airy side shoots mid-stalk!
    n_cards = 3 if t > 0.68 else 2
    for c_i in range(n_cards):
        ang = rng.uniform(0.0, math.tau)
        rad = rng.uniform(0.18, 0.68) * (0.65 + 0.55 * t)
        off = Vector((math.cos(ang) * rad, rng.uniform(-0.18, 0.28), math.sin(ang) * rad))
        pos = p + off
        w = rng.uniform(0.95, 1.48) * (0.85 + 0.30 * t)
        h = w * 0.82
        # Tilt gently toward camera & outward so both side & elevated 30° HD-2D views feel lush and never flat!
        yaw = rng.uniform(-1.35, 1.35)
        pitch = rng.uniform(-0.48, 0.32)
        roll = rng.uniform(-0.28, 0.28)
        ao = 0.62 + 0.42 * t + (-pos.x * 0.05) + rng.uniform(-0.06, 0.06)
        add_bamboo_card(pos, w, h, yaw, pitch, roll, ao)

bm_l.to_mesh(mesh_l)
bm_l.free()

# Bake smooth outward volumetric dome normals onto every leaf vertex so lighting wraps like one sculpted canopy!
c_b = g2b(CANOPY_CENTER.x, CANOPY_CENTER.y, CANOPY_CENTER.z)
custom_norms = []
for v in mesh_l.vertices:
    d = (v.co - c_b)
    d.z *= 0.82
    if d.length < 1e-4:
        d = Vector((0, 0, 1))
    else:
        d.normalize()
    # Bias slightly upward (+Z in Blender = +Y in Godot) for warm morning canopy top-light
    d = (d * 0.72 + Vector((0.0, 0.0, 0.65))).normalized()
    custom_norms.append(d)
mesh_l.normals_split_custom_set_from_vertices(custom_norms)
obj_l.data.materials.append(mat_leaves)

# 3. Lightweight CanopyShadowProxy (casts soft natural bamboo shadow without shadow-pass cost on cards!)
mesh_s = bpy.data.meshes.new("Bamboo_CanopyShadowProxy")
obj_s = bpy.data.objects.new("Bamboo_CanopyShadowProxy", mesh_s)
col.objects.link(obj_s)
bm_s = bmesh.new()
for cx, cy, cz, rx, ry, rz in (
    ( 0.05, 5.20,  0.05, 1.15, 1.10, 1.05),
    (-0.55, 4.45,  0.30, 0.90, 0.85, 0.85),
    ( 0.55, 4.30, -0.25, 0.85, 0.80, 0.80),
):
    res = bmesh.ops.create_icosphere(bm_s, subdivisions=1, radius=1.0)
    for v in res['verts']:
        v.co = g2b(cx + v.co.x * rx, cy + v.co.z * ry, cz - v.co.y * rz)
bm_s.to_mesh(mesh_s)
bm_s.free()
obj_s.data.materials.append(mat_culm)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_glb = r"d:\project\XianxiaHD2D\assets\models\bamboo_clump.glb"
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_BAMBOO_CLUMP -> {out_glb}")
