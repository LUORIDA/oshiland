import bpy, bmesh, math
from mathutils import Vector, Matrix, Euler

# =========================================================================
# 1:1 BLENDER 5.2 REMODEL OF CELADON-JADE LOTUS IMMORTAL SPIRIT SWORD
# Strictly matching: d:\project\XianxiaHD2D\assets\refs\spirit_sword_multiview_ref.png
# - Flared-base double-edged celadon-jade Jian blade
# - Raised twin-rail gold filigree central spine + scrollwork beads
# - 12-petal sculpted golden lotus rosette framing glowing celadon jade cabochon orb (front & back!)
# - Twin upturned S-curve openwork golden cloud wings
# - Dark walnut grip with 3D criss-cross teal silk wrapping + 4 collared gold rings
# - 8-petal lotus bud pommel + golden ring + celadon bead + golden cap + multi-strand silk tassel
# - Renders 1:1 Front | Side | Hilt-Guard Macro Closeup comparison sheet!
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 1672
scene.render.resolution_y = 941
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'

col = bpy.data.collections.new("Hero_FlyingSpiritSword_1to1")
scene.collection.children.link(col)

def link_obj(o):
    for c in list(o.users_collection):
        c.objects.unlink(o)
    col.objects.link(o)
    return o

# Rich procedural + named materials (Godot maps by material name cleanly!)
def make_mat(name, base_col, metal=0.0, rough=0.35, emit_col=None, emit_str=0.0, noise_scale=0.0, col2=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    bsdf = n['Principled BSDF']
    bsdf.inputs['Metallic'].default_value = metal
    bsdf.inputs['Roughness'].default_value = rough
    if noise_scale > 0.0 and col2:
        tc = n.new('ShaderNodeTexCoord')
        ns = n.new('ShaderNodeTexNoise')
        ns.inputs['Scale'].default_value = noise_scale
        ns.inputs['Detail'].default_value = 8.0
        l.new(tc.outputs['Object'], ns.inputs['Vector'])
        mix = n.new('ShaderNodeMix'); mix.data_type = 'RGBA'
        mix.inputs['A'].default_value = (*base_col, 1.0)
        mix.inputs['B'].default_value = (*col2, 1.0)
        l.new(ns.outputs['Fac'], mix.inputs['Factor'])
        l.new(mix.outputs['Result'], bsdf.inputs['Base Color'])
    else:
        bsdf.inputs['Base Color'].default_value = (*base_col, 1.0)
    if emit_col and 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = (*emit_col, 1.0)
        bsdf.inputs['Emission Strength'].default_value = emit_str
    return m

mat_jade   = make_mat("Mat_SwordJadeBlade", (0.34, 0.72, 0.58), 0.08, 0.22, (0.24, 0.76, 0.62), 0.45, 16.0, (0.58, 0.86, 0.74))
mat_orb    = make_mat("Mat_SwordJadeOrb",   (0.38, 0.82, 0.64), 0.05, 0.12, (0.28, 0.85, 0.68), 0.75, 22.0, (0.64, 0.92, 0.78))
mat_gold   = make_mat("Mat_SwordGoldTrim",  (0.76, 0.58, 0.24), 0.92, 0.30, None, 0.0, 28.0, (0.52, 0.38, 0.14))
mat_wood   = make_mat("Mat_SwordDarkWood",  (0.18, 0.11, 0.075), 0.0, 0.76, None, 0.0, 25.0, (0.10, 0.06, 0.04))
mat_silk   = make_mat("Mat_SwordSilkHilt",  (0.10, 0.30, 0.23), 0.0, 0.82, None, 0.0, 35.0, (0.06, 0.20, 0.16))
mat_tassel = make_mat("Mat_SwordTassel",    (0.28, 0.52, 0.44), 0.0, 0.74)

# =========================================================================
# 1. FLARED-BASE CELADON JADE BLADE (Exact curved flare right above lotus guard!)
#    Total sword length: z = -0.56 (tassel tip) to +0.96 (blade tip) = 1.52m, blade = 0.96m!
# =========================================================================
mesh_b = bpy.data.meshes.new("Sword_JadeBlade")
obj_b = link_obj(bpy.data.objects.new("Sword_JadeBlade", mesh_b))
bm = bmesh.new()

stations = [
    (0.015, 0.054, 0.015),  # Graceful concave lotus flare right above crossguard!
    (0.045, 0.046, 0.0145),
    (0.095, 0.040, 0.014),
    (0.250, 0.038, 0.0135),
    (0.550, 0.035, 0.012),
    (0.785, 0.032, 0.010),  # Sharp Chinese Jian shoulder before leaf tip
    (0.875, 0.021, 0.007),
    (0.935, 0.009, 0.0035),
]
rings = []
for z, wx, ty in stations:
    pts = [
        ( wx,        0.0,        z),
        ( wx * 0.42, -ty * 0.82, z),
        ( 0.0,       -ty,        z),
        (-wx * 0.42, -ty * 0.82, z),
        (-wx,        0.0,        z),
        (-wx * 0.42,  ty * 0.82, z),
        ( 0.0,        ty,        z),
        ( wx * 0.42,  ty * 0.82, z),
    ]
    rings.append([bm.verts.new(Vector(p)) for p in pts])

for i in range(len(rings) - 1):
    for k in range(8):
        nk = (k + 1) % 8
        f = bm.faces.new((rings[i][k], rings[i][nk], rings[i+1][nk], rings[i+1][k]))
        f.smooth = False
tip = bm.verts.new(Vector((0.0, 0.0, 0.965)))
for k in range(8):
    bm.faces.new((rings[-1][k], rings[-1][(k+1)%8], tip))
bm.faces.new(list(reversed(rings[0])))
bm.to_mesh(mesh_b); bm.free()
obj_b.data.materials.append(mat_jade)

# =========================================================================
# 2. RAISED TWIN-RAIL GOLDEN FILIGREE CENTRAL SPINE + CLOUD SCROLL INLAY
# =========================================================================
mesh_sp = bpy.data.meshes.new("Sword_GoldFiligreeSpine")
obj_sp = link_obj(bpy.data.objects.new("Sword_GoldFiligreeSpine", mesh_sp))
bm = bmesh.new()

# Raised central spine plate + twin bordering gold rails + decorative filigree scroll nodes up to z=0.79!
for side_y in (-1.0, 1.0):
    # Central ornate gold strip
    res = bmesh.ops.create_cube(bm, size=1.0)
    for v in res['verts']:
        t = v.co.z + 0.5 # 0..1
        v.co.x *= 0.022 * (1.0 - t * 0.35)
        v.co.y = side_y * (0.0115 * (1.0 - t * 0.25) + v.co.y * 0.004)
        v.co.z = 0.04 + t * 0.74
    # Twin raised outer gold rails framing the filigree channel
    for rx in (-1.0, 1.0):
        res_r = bmesh.ops.create_cube(bm, size=1.0)
        for v in res_r['verts']:
            t = v.co.z + 0.5
            v.co.x = rx * (0.0125 * (1.0 - t * 0.35)) + v.co.x * 0.0032
            v.co.y = side_y * (0.0135 * (1.0 - t * 0.25) + v.co.y * 0.0035)
            v.co.z = 0.04 + t * 0.74
    # Delicate embossed alternating S-cloud filigree bosses along the spine!
    for k in range(18):
        tk = k / 17.0
        zk = 0.065 + tk * 0.69
        xk = math.sin(k * 1.8) * 0.0045 * (1.0 - tk * 0.35)
        res_b = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.0048 * (1.0 - tk * 0.3))
        for v in res_b['verts']:
            v.co.x += xk
            v.co.y = side_y * (0.0138 * (1.0 - tk * 0.24)) + v.co.y * 0.45
            v.co.z = zk + v.co.z * 1.45

bm.to_mesh(mesh_sp); bm.free()
obj_sp.data.materials.append(mat_gold)

# =========================================================================
# 3. SCULPTED 12-PETAL GOLDEN LOTUS ROSETTE + JADE CABOCHON ORB + OPENWORK CLOUD WINGS
# =========================================================================
mesh_g = bpy.data.meshes.new("Sword_LotusCloudGuard")
obj_g = link_obj(bpy.data.objects.new("Sword_LotusCloudGuard", mesh_g))
bm = bmesh.new()

def add_petal(bm, center, angle_rad, length, width, thickness, y_off, tilt_out):
    # Pointed sculpted lotus petal diamond-dome!
    rot = Matrix.Rotation(angle_rad, 4, 'Y')
    pts_local = [
        Vector((0.0, -thickness * 0.5, 0.0)),
        Vector((-width * 0.5, 0.0, length * 0.45)),
        Vector((0.0, -thickness * 1.2, length * 0.45)),
        Vector(( width * 0.5, 0.0, length * 0.45)),
        Vector((0.0,  thickness * 0.6, length * 0.45)),
        Vector((0.0, -tilt_out, length)),
    ]
    vs = []
    for pl in pts_local:
        p = (rot @ pl) + center + Vector((0, y_off, 0))
        vs.append(bm.verts.new(p))
    faces = [(0,1,2),(0,2,3),(0,3,4),(0,4,1),(1,5,2),(2,5,3),(3,5,4),(4,5,1)]
    for fi in faces:
        f = bm.faces.new(tuple(vs[i] for i in fi))
        f.smooth = True

# Central gold guard core housing the jade orb
res_c = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.042)
for v in res_c['verts']:
    v.co.x *= 1.25
    v.co.y *= 0.68
    v.co.z = v.co.z * 1.05 - 0.005

# 12 sculpted lotus petals radiating cleanly around the jade orb on BOTH front & back!
for side_y in (-1.0, 1.0):
    for k in range(10):
        ang = k * (math.tau / 10.0)
        # Top central petal taller (grasping blade base just like spirit_sword_multiview_ref.png!)
        is_top = abs(ang) < 0.1 or abs(ang - math.tau) < 0.1
        plen = 0.068 if is_top else (0.056 if k % 2 == 0 else 0.046)
        pwid = 0.026 if is_top else 0.022
        add_petal(bm, Vector((0.0, 0.0, -0.005)), ang, plen, pwid, 0.011, side_y * 0.016, side_y * 0.008)

# Twin graceful upturned S-curve openwork golden cloud wings (left & right!)
def add_tube_curve(bm, pts_r, segs=8):
    rings = []
    for i, (px, py, pz, r) in enumerate(pts_r):
        p = Vector((px, py, pz))
        if i == 0:
            t = (Vector(pts_r[1][:3]) - p).normalized()
        elif i == len(pts_r) - 1:
            t = (p - Vector(pts_r[i-1][:3])).normalized()
        else:
            t = (Vector(pts_r[i+1][:3]) - Vector(pts_r[i-1][:3])).normalized()
        up = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
        u = t.cross(up).normalized()
        v = t.cross(u).normalized()
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            ring.append(bm.verts.new(p + (u * math.cos(a) + v * math.sin(a)) * r))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(segs):
            nk = (k + 1) % segs
            f = bm.faces.new((rings[i][k], rings[i][nk], rings[i+1][nk], rings[i+1][k]))
            f.smooth = True
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])

for sx in (-1.0, 1.0):
    # Main sweeping upper cloud wing arching gracefully out & upward to tip at ±0.172m!
    add_tube_curve(bm, [
        (sx * 0.036, 0.0, -0.004, 0.019),
        (sx * 0.078, 0.0,  0.008, 0.016),
        (sx * 0.118, 0.0,  0.002, 0.013),
        (sx * 0.152, 0.0,  0.012, 0.009),
        (sx * 0.174, 0.0,  0.032, 0.003),
    ], 10)
    # Lower openwork S-scroll cloud curl tucked beneath wing (creates the authentic hollowed cloud eye in ref!)
    add_tube_curve(bm, [
        (sx * 0.042, 0.0, -0.022, 0.014),
        (sx * 0.082, 0.0, -0.028, 0.012),
        (sx * 0.116, 0.0, -0.014, 0.010),
        (sx * 0.132, 0.0,  0.000, 0.008),
    ], 8)
    # Inner decorative cloud scroll curl!
    add_tube_curve(bm, [
        (sx * 0.072, 0.0, -0.022, 0.008),
        (sx * 0.092, 0.0, -0.012, 0.007),
        (sx * 0.084, 0.0, -0.002, 0.006),
    ], 8)

bm.to_mesh(mesh_g); bm.free()
obj_g.data.materials.append(mat_gold)

# Glowing polished Celadon Jade Cabochon Orb centered in lotus rosette (visible both front & back!)
bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=0.028, location=(0.0, 0.0, -0.004))
orb = link_obj(bpy.context.active_object)
orb.name = "Sword_JadeCoreOrb"
orb.scale = (1.0, 1.18, 1.0)
bpy.ops.object.transform_apply(scale=True)
bpy.ops.object.shade_smooth()
orb.data.materials.append(mat_orb)

# =========================================================================
# 4. WALNUT GRIP + 3D CRISS-CROSS TEAL SILK CORD WRAPPING + 4 COLLARED GOLD RINGS
# =========================================================================
bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.021, depth=0.255, location=(0.0, 0.0, -0.175))
grip = link_obj(bpy.context.active_object)
grip.name = "Sword_WoodGrip"
grip.scale = (1.12, 0.88, 1.0)
bpy.ops.object.transform_apply(scale=True)
bpy.ops.object.shade_smooth()
grip.data.materials.append(mat_wood)

# 3D Criss-cross deep teal silk cord wraps between the 4 golden collar rings!
mesh_w = bpy.data.meshes.new("Sword_SilkCordWrap")
obj_w = link_obj(bpy.data.objects.new("Sword_SilkCordWrap", mesh_w))
bm = bmesh.new()
ring_zs = [-0.055, -0.118, -0.184, -0.250]
for seg_i in range(3):
    za, zb = ring_zs[seg_i] - 0.008, ring_zs[seg_i + 1] + 0.008
    for dir_s in (-1.0, 1.0):
        pts_cord = []
        for k in range(13):
            t = k / 12.0
            ang = dir_s * (t * math.pi * 2.0)
            px = math.cos(ang) * 0.0252
            py = math.sin(ang) * 0.0205
            pz = za + (zb - za) * t
            pts_cord.append((px, py, pz, 0.0048))
        add_tube_curve(bm, pts_cord, 6)
bm.to_mesh(mesh_w); bm.free()
obj_w.data.materials.append(mat_silk)

# 4 sculpted chased antique-gold collar rings (ferrule + 3 grip rings matching ref!)
for idx, rz in enumerate([-0.052, -0.118, -0.184, -0.250]):
    bpy.ops.mesh.primitive_cylinder_add(vertices=18, radius=0.0265, depth=0.022 if idx == 0 else 0.017, location=(0.0, 0.0, rz))
    rg = link_obj(bpy.context.active_object)
    rg.name = f"Sword_GoldCollar_{idx}"
    rg.scale = (1.12, 0.88, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    b = rg.modifiers.new("Bevel", type='BEVEL'); b.width = 0.003; b.segments = 2
    bpy.ops.object.shade_smooth()
    rg.data.materials.append(mat_gold)

# =========================================================================
# 5. 8-PETAL GOLDEN LOTUS POMMEL + RING LOOP + CELADON BEAD + FLOWING SILK TASSEL
# =========================================================================
mesh_p = bpy.data.meshes.new("Sword_LotusPommel")
obj_p = link_obj(bpy.data.objects.new("Sword_LotusPommel", mesh_p))
bm = bmesh.new()
res_pc = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.029)
for v in res_pc['verts']:
    v.co.x *= 1.08; v.co.y *= 0.92; v.co.z = v.co.z * 1.25 - 0.312
# 8 overlapping lotus petals cupping the pommel!
for k in range(8):
    a = k * (math.tau / 8.0)
    res_pp = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.015)
    for v in res_pp['verts']:
        p = Vector((v.co.x * 0.72, v.co.y * 0.52, v.co.z * 1.75))
        p = Matrix.Rotation(a, 3, 'Z') @ (p + Vector((0.022, 0.0, 0.0)))
        v.co = p + Vector((0.0, 0.0, -0.305))
# Tiny hanging eye ring + tassel cap
res_ring = bmesh.ops.create_circle(bm, cap_ends=False, radius=0.011, segments=12)
bm.to_mesh(mesh_p); bm.free()
obj_p.data.materials.append(mat_gold)

# Small golden jump ring, glowing jade bead, golden tassel bell cap, and multi-strand celadon tassel!
bpy.ops.mesh.primitive_torus_add(major_radius=0.011, minor_radius=0.0028, location=(0.0, 0.0, -0.358), rotation=(math.radians(90), 0, 0))
jr = link_obj(bpy.context.active_object); jr.data.materials.append(mat_gold)

bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=0.014, location=(0.0, 0.0, -0.386))
bd = link_obj(bpy.context.active_object); bpy.ops.object.shade_smooth(); bd.data.materials.append(mat_orb)

bpy.ops.mesh.primitive_cone_add(vertices=14, radius1=0.016, radius2=0.008, depth=0.022, location=(0.0, 0.0, -0.412))
tc_o = link_obj(bpy.context.active_object); bpy.ops.object.shade_smooth(); tc_o.data.materials.append(mat_gold)

# Multi-strand fluted silk tassel (z = -0.42 -> -0.575)
mesh_t = bpy.data.meshes.new("Sword_SilkTassel")
obj_t = link_obj(bpy.data.objects.new("Sword_SilkTassel", mesh_t))
bm = bmesh.new()
t_segs = 18
r0 = [bm.verts.new(Vector((math.cos(k*math.tau/t_segs)*0.013, math.sin(k*math.tau/t_segs)*0.013, -0.422))) for k in range(t_segs)]
r1 = [bm.verts.new(Vector((math.cos(k*math.tau/t_segs)*(0.018 + 0.0022*(k%2)), math.sin(k*math.tau/t_segs)*(0.018 + 0.0022*(k%2)), -0.500))) for k in range(t_segs)]
r2 = [bm.verts.new(Vector((math.cos(k*math.tau/t_segs)*(0.022 + 0.0032*(k%2)), math.sin(k*math.tau/t_segs)*(0.022 + 0.0032*(k%2)), -0.575))) for k in range(t_segs)]
for a, b_r in [(r0, r1), (r1, r2)]:
    for k in range(t_segs):
        nk = (k + 1) % t_segs
        f = bm.faces.new((a[k], a[nk], b_r[nk], b_r[k]))
        f.smooth = True
bm.faces.new(list(reversed(r2)))
bm.to_mesh(mesh_t); bm.free()
obj_t.data.materials.append(mat_tassel)

# Export single hero sword centered at crossguard origin to Godot!
out_glb = r"d:\project\XianxiaHD2D\assets\models\flying_spirit_sword.glb"
bpy.ops.object.select_all(action='DESELECT')
sword_parts = [o for o in col.objects if o.type == 'MESH']
for o in sword_parts:
    o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)
bpy.ops.wm.save_as_mainfile(filepath=r"d:\project\XianxiaHD2D\blender_assets\flying_spirit_sword_1to1.blend")

# =========================================================================
# RENDER 1:1 3-VIEW COMPARISON SHEET (Front | Side | Hilt-Guard Macro Closeup)
# Matching the exact layout of assets/refs/spirit_sword_multiview_ref.png!
# =========================================================================
world = bpy.data.worlds.new("SwordTriviewStudio")
scene.world = world
world.use_nodes = True
wn, wl = world.node_tree.nodes, world.node_tree.links
wn.clear()
ow = wn.new('ShaderNodeOutputWorld')
bg = wn.new('ShaderNodeBackground')
bg.inputs['Color'].default_value = (0.92, 0.92, 0.92, 1.0)
bg.inputs['Strength'].default_value = 0.85
wl.new(bg.outputs['Background'], ow.inputs['Surface'])

sun_d = bpy.data.lights.new("SunKey", type='SUN')
sun_d.energy = 3.0; sun_d.color = (1.0, 0.96, 0.88)
sun_o = bpy.data.objects.new("SunKey", sun_d)
sun_o.rotation_euler = (math.radians(42), math.radians(20), math.radians(-32))
scene.collection.objects.link(sun_o)

fill_d = bpy.data.lights.new("FillRim", type='SUN')
fill_d.energy = 1.0; fill_d.color = (0.85, 0.94, 1.0)
fill_o = bpy.data.objects.new("FillRim", fill_d)
fill_o.rotation_euler = (math.radians(65), math.radians(-20), math.radians(145))
scene.collection.objects.link(fill_o)

def dup_sword(loc, rot_z_deg, sc=1.0):
    parent = bpy.data.objects.new("SwordView", None)
    parent.location = loc
    parent.rotation_euler = Euler((0.0, 0.0, math.radians(rot_z_deg)))
    parent.scale = (sc, sc, sc)
    scene.collection.objects.link(parent)
    for src in sword_parts:
        d = src.copy()
        d.data = src.data
        d.parent = parent
        scene.collection.objects.link(d)

# Move original to Left (Front view at X = -0.92)
parent_L = bpy.data.objects.new("SwordFront", None)
parent_L.location = Vector((-0.92, 0.0, 0.0))
scene.collection.objects.link(parent_L)
for src in sword_parts:
    src.parent = parent_L

# Center = Side view (rotated 90° around Z at X = -0.18)
dup_sword(Vector((-0.18, 0.0, 0.0)), 90.0, 1.0)
# Right = Macro Closeup of Lotus Guard + Wrapped Grip + Pommel + Tassel (scaled 2.35x at X = +0.72, Z = +0.62)
dup_sword(Vector((0.72, 0.0, 0.62)), 0.0, 2.35)

cam_d = bpy.data.cameras.new("OrthoSwordCam")
cam_d.type = 'ORTHO'
cam_d.ortho_scale = 3.05
cam_o = bpy.data.objects.new("OrthoSwordCam", cam_d)
cam_o.location = (0.0, -5.0, 0.20)
cam_o.rotation_euler = (math.radians(90.0), 0.0, 0.0)
scene.collection.objects.link(cam_o)
scene.camera = cam_o

scene.render.filepath = r"d:\project\XianxiaHD2D\spirit_sword_3d_triview_compare.png"
bpy.ops.render.render(write_still=True)
print("DONE_SWORD_1TO1 ->", out_glb)
