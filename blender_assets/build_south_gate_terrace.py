import bpy, bmesh, math, os
from mathutils import Vector, Matrix

# =========================================================================
# SOUTH GATE RETAINING TERRACE & 6-STEP PALE ASHLAR LIMESTONE STAIRS (v3)
# - Matched 1:1 to south_suburb_concept.png (crop_wall_meadow_path.png)!
# - Uses Google Flow ws_ashlar_stone_flow.png (Mat_BridgeLimestone): 6 neat horizontal
#   weathered pale grey limestone courses, crisp coping cap, stepped cheek walls,
#   and 6 clean wide beveled rectangular limestone stair treads!
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
col = bpy.data.collections.new("SouthGateTerrace")
scene.collection.children.link(col)

def make_mat(name, base_col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*base_col, 1.0)
    return m

mat_limestone = make_mat("Mat_BridgeLimestone", (0.76, 0.75, 0.70))

def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def add_beveled_block(bm, x0, x1, y0, y1, z0, z1, uv, uv_scale_x=0.38, uv_scale_y=0.62, bevel_w=0.015):
    cx, cy, cz = 0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)
    sx, sy, sz = abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res['verts']
    for v in verts:
        v.co = g2b(cx + v.co.x * sx, cy + v.co.z * sy, cz - v.co.y * sz)
    vset = set(verts)
    if bevel_w > 0.0:
        edges = [e for e in bm.edges if e.verts[0] in vset and e.verts[1] in vset]
        b_res = bmesh.ops.bevel(bm, geom=edges, offset=bevel_w, segments=1, affect='EDGES', clamp_overlap=True)
        for v in b_res.get('verts', []):
            vset.add(v)
    for f in bm.faces:
        if all(v in vset for v in f.verts):
            f.smooth = False
            n = f.normal
            for lp in f.loops:
                co = lp.vert.co
                if abs(n.z) > 0.7:
                    lp[uv].uv = (co.x * uv_scale_x, co.y * uv_scale_x)
                elif abs(n.y) > 0.7:
                    # South-facing vertical wall: 6 horizontal courses across ~1.50m height!
                    lp[uv].uv = (co.x * uv_scale_x, (co.z - (-7.98)) * uv_scale_y)
                else:
                    lp[uv].uv = (co.y * uv_scale_x, (co.z - (-7.98)) * uv_scale_y)

def build_mesh(name, mat, fn, ground_y=None):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    fn(bm, uv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    if ground_y is not None:
        xs = [v.co.x for v in mesh.vertices]
        ys = [v.co.y for v in mesh.vertices]
        origin = Vector(((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, ground_y))
        mesh.transform(Matrix.Translation(-origin))
        obj.location = origin
    obj.data.materials.append(mat)
    return obj

Y_TOP = -6.50
Y_BOT = -7.98
Y_BURY = -8.55

# 1. Sturdy 6-Course Pale Ashlar Limestone Retaining Wall (strictly south of terrain ramp Z=39.47..40.46 -> 100% crisp stone!)
def make_wall(bm, uv):
    add_beveled_block(bm, -12.10,  1.18, Y_BURY, Y_TOP - 0.11, 39.20, 40.48, uv, 0.34, 0.64, 0.014)
    add_beveled_block(bm,   5.82, 19.30, Y_BURY, Y_TOP - 0.11, 39.20, 40.48, uv, 0.34, 0.64, 0.014)
    # West & East cottage terrace return wings (strictly south of cottage ramp Z=43.44..44.44!)
    add_beveled_block(bm, -12.45, -11.15, Y_BURY, Y_TOP - 0.11, 40.10, 44.52, uv, 0.34, 0.64, 0.014)
    add_beveled_block(bm, -19.20, -11.15, Y_BURY, Y_TOP - 0.11, 43.00, 44.52, uv, 0.34, 0.64, 0.014)
    add_beveled_block(bm,  18.45,  19.75, Y_BURY, Y_TOP - 0.11, 40.10, 44.52, uv, 0.34, 0.64, 0.014)
    add_beveled_block(bm,  18.45,  26.40, Y_BURY, Y_TOP - 0.11, 43.00, 44.52, uv, 0.34, 0.64, 0.014)

build_mesh("SouthTerrace_RetainingWall", mat_limestone, make_wall, Y_BOT)

# 2. Clean Flat Overhanging Coping Cap + Smooth Stepped Cheek Walls (exact match to crop_wall_meadow_path.png!)
def make_coping_and_cheeks(bm, uv):
    # Flush stone promenade cap spanning seamlessly from south parapet base (Z=38.80) out over ashlar lip (Z=40.58)
    add_beveled_block(bm, -12.18,  1.20, Y_TOP - 0.12, Y_TOP + 0.024, 38.80, 40.58, uv, 0.36, 0.62, 0.016)
    add_beveled_block(bm,   5.80, 19.38, Y_TOP - 0.12, Y_TOP + 0.024, 38.80, 40.58, uv, 0.36, 0.62, 0.016)
    add_beveled_block(bm, -12.50, -11.10, Y_TOP - 0.12, Y_TOP + 0.024, 40.10, 44.60, uv, 0.36, 0.62, 0.016)
    add_beveled_block(bm, -19.24, -11.10, Y_TOP - 0.12, Y_TOP + 0.024, 42.90, 44.62, uv, 0.36, 0.62, 0.016)
    add_beveled_block(bm,  18.40,  19.80, Y_TOP - 0.12, Y_TOP + 0.024, 40.10, 44.60, uv, 0.36, 0.62, 0.016)
    add_beveled_block(bm,  18.40,  26.44, Y_TOP - 0.12, Y_TOP + 0.024, 42.90, 44.62, uv, 0.36, 0.62, 0.016)

    # Crisp inclined stone cheek walls framing the 6-step staircase cleanly (X = 1.06..1.40 & 5.60..5.94)
    for sx0, sx1 in ((1.06, 1.40), (5.60, 5.94)):
        add_beveled_block(bm, sx0, sx1, Y_BURY, Y_TOP + 0.14, 38.92, 40.48, uv, 0.34, 0.62, 0.012)
        # Smooth continuous sloped cheek prism down to Z = 43.06
        p_nw_b = g2b(sx0, Y_BURY, 40.42); p_ne_b = g2b(sx1, Y_BURY, 40.42)
        p_sw_b = g2b(sx0, Y_BURY, 43.06); p_se_b = g2b(sx1, Y_BURY, 43.06)
        p_nw_t = g2b(sx0, Y_TOP + 0.14, 40.42); p_ne_t = g2b(sx1, Y_TOP + 0.14, 40.42)
        p_sw_t = g2b(sx0, Y_BOT + 0.18, 43.06); p_se_t = g2b(sx1, Y_BOT + 0.18, 43.06)
        vs = [bm.verts.new(p) for p in (p_nw_b, p_ne_b, p_se_b, p_sw_b, p_nw_t, p_ne_t, p_se_t, p_sw_t)]
        faces_def = [
            (0, 3, 2, 1), (4, 5, 6, 7),
            (0, 1, 5, 4), (2, 3, 7, 6),
            (0, 4, 7, 3), (1, 2, 6, 5),
        ]
        for fd in faces_def:
            f = bm.faces.new([vs[i] for i in fd])
            f.smooth = False
            for lp in f.loops:
                co = lp.vert.co
                lp[uv].uv = ((co.x + co.y) * 0.34, (co.z - Y_BOT) * 0.62)

build_mesh("SouthTerrace_CopingAndCheeks", mat_limestone, make_coping_and_cheeks, Y_BOT)

# 3. 6-Step Crisp Dressed Pale Limestone Stairway (individual beveled stone treads + recessed shadow risers!)
def make_steps(bm, uv):
    n_steps = 6
    tread = 0.42
    rise = (Y_TOP - Y_BOT) / n_steps
    # Seamless top limestone landing slab bridging straight from town plaza (Z=38.80) to stair nosing (Z=40.48)!
    add_beveled_block(bm, 1.40, 5.60, Y_BURY, Y_TOP + 0.012, 38.80, 40.48, uv, 0.38, 0.62, 0.012)
    for i in range(n_steps):
        z0 = 40.44 + i * tread
        z1 = z0 + tread
        step_y = Y_TOP - (i + 1) * rise
        if i == n_steps - 1:
            add_beveled_block(bm, 1.40, 5.60, Y_BURY, Y_BOT + 0.025, z0 - 0.04, z1 + 0.14, uv, 0.38, 0.62, 0.012)
        else:
            # Recessed vertical stone riser + crisp beveled overhanging top tread slab (segmented into 3 natural slabs!)
            add_beveled_block(bm, 1.40, 5.60, Y_BURY, step_y - 0.072, z0 - 0.02, z1 - 0.025, uv, 0.38, 0.62, 0.0)
            splits = [1.40, 2.75 + 0.14 * ((i % 2) * 2 - 1), 4.22 - 0.12 * ((i % 2) * 2 - 1), 5.60]
            for s_i in range(3):
                add_beveled_block(
                    bm, splits[s_i] + 0.004, splits[s_i + 1] - 0.004,
                    step_y - 0.075, step_y + 0.006, z0 - 0.015, z1 + 0.022, uv, 0.38, 0.62, 0.012
                )

build_mesh("SouthTerrace_Stairs", mat_limestone, make_steps, Y_BOT)

os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
out_glb = r"d:\project\XianxiaHD2D\assets\models\south_gate_terrace.glb"
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
print(f"DONE_SOUTH_GATE_TERRACE_V3 -> {out_glb}")
