import bpy, bmesh, math, os
from mathutils import Vector, Matrix

# =========================================================================
# SOUTH GATE RETAINING TERRACE & 6-STEP BLUESTONE STAIRS
# - Matches south_suburb_concept.png 1:1!
# - Continuous dressed bluestone retaining wall along Z = 39.20 dropping from
#   Ancient Town terrace (Y = -6.50m) to Riverside Valley (Y = -8.00m)
# - Stepped West/East corner returns cleanly cradling MarketCottage_SW & SE
# - Wide 6-step orthogonal bluestone stairway (width 5.80m, center X = +3.50)
#   descending from Z = 39.20 (Y = -6.50m) -> Z = 42.08 (Y = -8.00m)
# - Zero embedded textures; binds directly to pixel_palette.gd materials!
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

mat_wall  = make_mat("Mat_PixelStoneWall",  (0.56, 0.58, 0.55))
mat_step  = make_mat("Mat_CourtyardPavers", (0.66, 0.65, 0.60))
mat_curb  = make_mat("Mat_CarvedStone",     (0.68, 0.66, 0.62))

# Godot (gx, gy, gz) -> Blender (bx = gx, by = -gz, bz = gy)
def g2b(gx, gy, gz):
    return Vector((gx, -gz, gy))

def add_box_g(bm, x0, x1, y0, y1, z0, z1, uv_layer=None, uv_scale=0.45):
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

Y_TOP = -6.50
Y_BOT = -8.00
Y_BURY = -8.55

# 1. Dressed Bluestone Retaining Wall + Coping Cap + Cottage Return Wings
def make_retaining_wall(bm, uv):
    # Main straight retaining wall left of stairs (X = -12.10 .. +0.35, Z = 38.75 .. 39.32)
    add_box_g(bm, -12.10, 0.35, Y_BURY, Y_TOP - 0.08, 38.72, 39.30, uv, 0.42)
    # Main straight retaining wall right of stairs (X = +6.65 .. +19.30, Z = 38.75 .. 39.32)
    add_box_g(bm, 6.65, 19.30, Y_BURY, Y_TOP - 0.08, 38.72, 39.30, uv, 0.42)
    # West corner return supporting MarketCottage_SW terrace (X = -12.35 .. -11.75, Z = 39.20 .. 43.35)
    add_box_g(bm, -12.35, -11.75, Y_BURY, Y_TOP - 0.08, 39.20, 43.35, uv, 0.42)
    # West outer cottage front retaining wall (X = -19.20 .. -11.75, Z = 42.80 .. 43.40)
    add_box_g(bm, -19.20, -11.75, Y_BURY, Y_TOP - 0.08, 42.80, 43.40, uv, 0.42)
    # East corner return supporting MarketCottage_SE terrace (X = +18.95 .. +19.55, Z = 39.20 .. 43.35)
    add_box_g(bm, 18.95, 19.55, Y_BURY, Y_TOP - 0.08, 39.20, 43.35, uv, 0.42)
    # East outer cottage front retaining wall (X = +18.95 .. +26.40, Z = 42.80 .. 43.40)
    add_box_g(bm, 18.95, 26.40, Y_BURY, Y_TOP - 0.08, 42.80, 43.40, uv, 0.42)
    # Subtle projecting stone buttress piers every ~4m along wall face for Wandering Sword pixel relief
    for px in (-9.6, -5.8, -2.0, 9.0, 12.8, 16.6):
        add_box_g(bm, px - 0.24, px + 0.24, Y_BURY, Y_TOP - 0.09, 39.24, 39.42, uv, 0.45)

build_mesh("SouthTerrace_RetainingWall", mat_wall, make_retaining_wall)

# 2. Projecting Dressed Coping Cap & Stepped Stair Cheek Curbs
def make_coping_and_cheeks(bm, uv):
    # Top coping lip flush at Y = -6.50m overhanging 6cm south
    add_box_g(bm, -12.20, 0.40, Y_TOP - 0.12, Y_TOP + 0.02, 38.70, 39.38, uv, 0.50)
    add_box_g(bm, 6.60, 19.40, Y_TOP - 0.12, Y_TOP + 0.02, 38.70, 39.38, uv, 0.50)
    add_box_g(bm, -12.42, -11.72, Y_TOP - 0.12, Y_TOP + 0.02, 39.20, 43.44, uv, 0.50)
    add_box_g(bm, -19.25, -11.72, Y_TOP - 0.12, Y_TOP + 0.02, 42.76, 43.46, uv, 0.50)
    add_box_g(bm, 18.92, 19.62, Y_TOP - 0.12, Y_TOP + 0.02, 39.20, 43.44, uv, 0.50)
    add_box_g(bm, 18.92, 26.45, Y_TOP - 0.12, Y_TOP + 0.02, 42.76, 43.46, uv, 0.50)

    # Low stepped stone stair cheek walls flanking the 6-step South Gate stairs (X=0.22..0.60 & 6.40..6.78)
    for sx0, sx1 in ((0.22, 0.62), (6.38, 6.78)):
        # Upper stairhead pier block
        add_box_g(bm, sx0, sx1, Y_BURY, Y_TOP + 0.24, 39.00, 39.66, uv, 0.52)
        # Stepped sloped cheek segments descending with the 6 steps
        for k in range(6):
            zk0 = 39.20 + k * 0.48
            zk1 = zk0 + 0.50
            yk_top = Y_TOP - k * 0.25 + 0.14
            add_box_g(bm, sx0, sx1, Y_BURY, yk_top, zk0, zk1, uv, 0.52)
        # Lower foot block
        add_box_g(bm, sx0 - 0.02, sx1 + 0.02, Y_BURY, Y_BOT + 0.26, 41.96, 42.44, uv, 0.52)

build_mesh("SouthTerrace_CopingAndCheeks", mat_curb, make_coping_and_cheeks)

# 3. Wide 6-Step Bluestone South Gate Stairway (X = +0.60 .. +6.40, Z = 39.20 .. 42.08)
def make_steps(bm, uv):
    n_steps = 6
    tread = 0.48
    rise = (Y_TOP - Y_BOT) / n_steps # 0.25m exact per step
    for i in range(n_steps):
        z0 = 39.18 + i * tread
        z1 = z0 + tread + 0.04 # slight overlap so zero cracks
        yt = Y_TOP - (i + 1) * rise + rise * 0.0 # wait: step 0 sits just below Y_TOP!
        # Step 0 top = -6.75m (0.25m down from -6.50m town deck) ... Step 5 top = -8.00m?
        # Even better: 6 visible risers means top flush apron at -6.50m, then 5 descending treads at -6.75, -7.00, -7.25, -7.50, -7.75, landing at -8.00m!
        step_y = Y_TOP - (i + 1) * rise
        if i == n_steps - 1:
            # Ground-flush landing threshold slab at Y = -8.00m
            add_box_g(bm, 0.60, 6.40, Y_BURY, Y_BOT + 0.03, z0, z1 + 0.14, uv, 0.55)
        else:
            add_box_g(bm, 0.60, 6.40, Y_BURY, step_y, z0, z1, uv, 0.55)
            # Subtle dressed front nosing lip
            add_box_g(bm, 0.60, 6.40, step_y - 0.06, step_y + 0.005, z1 - 0.06, z1 + 0.02, uv, 0.55)
    # Flush top header slab tying seamlessly into Town Gate paving (Z = 38.90 .. 39.24, Y = -6.50m)
    add_box_g(bm, 0.60, 6.40, Y_BURY, Y_TOP + 0.008, 38.90, 39.24, uv, 0.55)

build_mesh("SouthTerrace_Stairs", mat_step, make_steps)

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
print(f"DONE_SOUTH_GATE_TERRACE -> {out_glb}")
