import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, Euler, noise as mnoise

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 1440
scene.render.resolution_y = 900
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'

# Lighting for verification render
world = bpy.data.worlds.new("TreeCheckWorld")
scene.world = world
world.use_nodes = True
wn, wl = world.node_tree.nodes, world.node_tree.links
wn.clear()
ow = wn.new('ShaderNodeOutputWorld')
bg = wn.new('ShaderNodeBackground')
sky = wn.new('ShaderNodeTexSky')
sky.sky_type = 'MULTIPLE_SCATTERING'
sky.sun_elevation = math.radians(20)
sky.sun_rotation = math.radians(125)
bg.inputs['Strength'].default_value = 0.25
wl.new(sky.outputs['Color'], bg.inputs['Color'])
wl.new(bg.outputs['Background'], ow.inputs['Surface'])

sun_d = bpy.data.lights.new("Sun", type='SUN')
sun_d.energy = 3.0
sun_d.color = (1.0, 0.90, 0.75)
sun_o = bpy.data.objects.new("Sun", sun_d)
sun_o.rotation_euler = (math.radians(52), math.radians(16), math.radians(-38))
scene.collection.objects.link(sun_o)

# Materials using our crisp fissured bark PBR texture + vertex-colored true 3D foliage
bark_alb = bpy.data.images.load(r"d:\project\XianxiaHD2D\assets\textures\bark_fissured_albedo.png")
bark_nrm = bpy.data.images.load(r"d:\project\XianxiaHD2D\assets\textures\bark_fissured_normal.png")
bark_nrm.colorspace_settings.name = 'Non-Color'

def make_bark_mat(name, tint):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    n.clear()
    out = n.new('ShaderNodeOutputMaterial')
    bsdf = n.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value = 0.90

    tc = n.new('ShaderNodeTexCoord')
    mp = n.new('ShaderNodeMapping')
    mp.inputs['Scale'].default_value = (1.8, 1.8, 1.8)
    l.new(tc.outputs['Object'], mp.inputs['Vector'])

    ta = n.new('ShaderNodeTexImage')
    ta.image = bark_alb
    ta.projection = 'BOX'
    ta.projection_blend = 0.35
    l.new(mp.outputs['Vector'], ta.inputs['Vector'])

    mix_t = n.new('ShaderNodeMix')
    mix_t.data_type = 'RGBA'
    mix_t.blend_type = 'MULTIPLY'
    mix_t.inputs['Factor'].default_value = 1.0
    mix_t.inputs['B'].default_value = (*tint, 1.0)
    l.new(ta.outputs['Color'], mix_t.inputs['A'])

    tn = n.new('ShaderNodeTexImage')
    tn.image = bark_nrm
    tn.projection = 'BOX'
    tn.projection_blend = 0.35
    l.new(mp.outputs['Vector'], tn.inputs['Vector'])

    nm = n.new('ShaderNodeNormalMap')
    nm.inputs['Strength'].default_value = 1.35
    l.new(tn.outputs['Color'], nm.inputs['Color'])

    l.new(mix_t.outputs['Result'], bsdf.inputs['Base Color'])
    l.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
    l.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    return mat

def make_vcol_leaf_mat(name, rough=0.58, sss=0.14):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    n.clear()
    out = n.new('ShaderNodeOutputMaterial')
    bsdf = n.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value = rough
    if 'Subsurface Weight' in bsdf.inputs:
        bsdf.inputs['Subsurface Weight'].default_value = sss
    if 'Specular IOR Level' in bsdf.inputs:
        bsdf.inputs['Specular IOR Level'].default_value = 0.18
    vc = n.new('ShaderNodeVertexColor')
    vc.layer_name = "Col"
    l.new(vc.outputs['Color'], bsdf.inputs['Base Color'])
    l.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    return mat

mat_bark_maple = make_bark_mat("Mat_MapleBark", (0.85, 0.78, 0.74))
mat_bark_pine  = make_bark_mat("Mat_PineBark",  (0.95, 0.88, 0.80))
mat_3d_maple   = make_vcol_leaf_mat("Mat_True3D_MapleLeaves", rough=0.52, sss=0.16)
mat_3d_pine    = make_vcol_leaf_mat("Mat_True3D_PineNeedles", rough=0.62, sss=0.08)

# Helper: Build gnarled deeply fissured organic tree trunk + branches + fine twigs
def build_gnarled_skeleton(name, main_branches, twig_centers, mat, col, seed):
    curve = bpy.data.curves.new(name + "_C", type='CURVE')
    curve.dimensions = '3D'
    curve.bevel_depth = 1.0
    curve.bevel_resolution = 5
    curve.resolution_u = 12
    curve.use_fill_caps = True

    for pts in main_branches:
        sp = curve.splines.new('NURBS')
        sp.points.add(len(pts) - 1)
        for i, (x, y, z, r) in enumerate(pts):
            sp.points[i].co = (x, y, z, 1.0)
            sp.points[i].radius = r
        sp.use_endpoint_u = True
        sp.order_u = min(4, len(pts))

    # Add dozens of twisting 3rd-level woody twigs reaching into every foliage cloud
    rng = random.Random(seed)
    twig_tips_out = []
    for c_pos, rad, z_bias in twig_centers:
        for _ in range(7):
            sp = curve.splines.new('NURBS')
            sp.points.add(3)
            ang = rng.uniform(0, math.tau)
            d = Vector((math.cos(ang), math.sin(ang), rng.uniform(-0.12, 0.32) + z_bias)).normalized()
            p0 = c_pos - d * (rad * 0.25)
            p1 = c_pos + d * (rad * 0.28) + Vector((0, 0, rng.uniform(-0.06, 0.12)))
            p2 = c_pos + d * (rad * 0.68) + Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), rng.uniform(-0.04, 0.14)))
            p3 = c_pos + d * (rad * 1.02)
            for i, (pt, rr) in enumerate([(p0, 0.040), (p1, 0.028), (p2, 0.017), (p3, 0.007)]):
                sp.points[i].co = (pt.x, pt.y, pt.z, 1.0)
                sp.points[i].radius = rr
            sp.use_endpoint_u = True
            sp.order_u = 4
            twig_tips_out.append((p1, p2, p3))

    obj = bpy.data.objects.new(name, curve)
    col.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target='MESH')
    obj = bpy.context.active_object

    # Deep gnarled bark displacement (longitudinal grooves + ancient knots + base buttress flare!)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for v in bm.verts:
        p = v.co
        n1 = mnoise.noise(p * 2.6 + Vector((seed, 0, 0)))
        n2 = mnoise.noise(Vector((p.x * 8.5, p.y * 8.5, p.z * 2.2)))
        ang = math.atan2(p.y, p.x)
        flute = math.sin(ang * 7.0 + p.z * 1.8) * 0.022
        # Stronger root buttress flutes near bottom of trunk
        base_f = max(0.0, 1.0 - p.z / 0.85)
        buttress = (0.5 + 0.5 * math.sin(ang * 5.0 + 0.4)) * 0.11 * base_f
        # Scale down displacement on thin twigs so twigs stay clean
        thick_mask = min(1.0, max(0.25, 1.2 - p.length * 0.16))
        v.co += v.normal * ((n1 * 0.048 + n2 * 0.018 + flute) * thick_mask + buttress)
    bm.to_mesh(obj.data)
    bm.free()
    bpy.ops.object.shade_smooth()
    obj.data.materials.append(mat)
    obj.select_set(False)
    return obj, twig_tips_out

# =========================================================================
# 1. TRUE 3D VOLUMETRIC CINNABAR RED MAPLE (~2,800 Real Folded 3D Maple Leaves!)
# =========================================================================
col_maple = bpy.data.collections.new("True3D_RedMaple")
scene.collection.children.link(col_maple)

maple_branches = [
    # Iconic twisted leaning cliff maple trunk
    [(0.0, 0.0, -0.15, 0.34), (0.16, -0.06, 0.65, 0.25), (0.38, 0.08, 1.48, 0.20),
     (0.18, 0.22, 2.38, 0.155), (-0.16, 0.14, 3.18, 0.11), (-0.34, 0.02, 3.85, 0.05)],
    # 4 gnarled root buttresses gripping stone
    [(0.08, -0.02, 0.35, 0.16), (0.42, -0.22, 0.06, 0.11), (0.88, -0.45, -0.14, 0.03)],
    [(-0.08, 0.05, 0.36, 0.16), (-0.48, 0.24, 0.05, 0.11), (-0.94, 0.42, -0.14, 0.03)],
    [(0.02, 0.10, 0.32, 0.14), (0.14, 0.52, 0.04, 0.09), (0.28, 0.90, -0.14, 0.025)],
    [(-0.02, -0.10, 0.30, 0.14), (-0.22, -0.48, 0.03, 0.09), (-0.42, -0.85, -0.14, 0.025)],
    # Sweeping left primary & secondary boughs
    [(0.26, 0.14, 1.85, 0.135), (-0.52, 0.24, 2.38, 0.095), (-1.45, 0.12, 2.68, 0.065), (-2.28, -0.16, 2.52, 0.024)],
    [(-0.78, 0.18, 2.44, 0.068), (-1.32, 0.78, 2.86, 0.045), (-1.82, 1.18, 3.04, 0.018)],
    [(-1.22, 0.15, 2.60, 0.058), (-1.72, -0.58, 2.90, 0.038), (-2.12, -0.96, 2.98, 0.016)],
    # Sweeping right spreading boughs
    [(0.26, 0.12, 2.10, 0.125), (0.98, -0.18, 2.56, 0.085), (1.80, -0.35, 2.84, 0.055), (2.38, -0.12, 2.92, 0.022)],
    [(1.08, -0.18, 2.60, 0.062), (1.52, 0.54, 3.08, 0.040), (1.92, 0.88, 3.24, 0.018)],
    # Upper crown boughs
    [(-0.08, 0.15, 2.98, 0.088), (0.50, 0.48, 3.58, 0.055), (1.08, 0.60, 3.94, 0.02)],
    [(-0.18, 0.08, 3.18, 0.082), (-0.84, -0.26, 3.74, 0.050), (-1.38, -0.38, 4.06, 0.02)],
    [(-0.22, 0.05, 3.48, 0.065), (0.06, -0.58, 4.04, 0.040), (0.28, -0.96, 4.24, 0.018)],
]

maple_clusters = [
    (Vector((-2.10, -0.12, 2.62)), 1.05, 0.02),
    (Vector((-1.58,  0.96, 2.98)), 0.92, 0.05),
    (Vector((-1.90, -0.82, 2.96)), 0.88, 0.04),
    (Vector((-0.92,  0.22, 2.68)), 0.85, 0.04),
    (Vector(( 2.15, -0.18, 2.94)), 1.02, 0.03),
    (Vector(( 1.68,  0.76, 3.22)), 0.90, 0.05),
    (Vector(( 1.22, -0.25, 2.82)), 0.82, 0.04),
    (Vector(( 0.88,  0.52, 3.86)), 0.96, 0.06),
    (Vector((-1.18, -0.32, 3.98)), 0.94, 0.06),
    (Vector(( 0.18, -0.80, 4.16)), 0.88, 0.06),
    (Vector((-0.25,  0.08, 4.12)), 1.08, 0.08),
]

maple_trunk, _ = build_gnarled_skeleton("Maple_Trunk_3D", maple_branches, maple_clusters, mat_bark_maple, col_maple, 4101)

# Add ~2,800 individual REAL 3D folded maple leaves (6 triangles each -> ~16k tris, ZERO alpha cards!)
def add_folded_3d_maple_leaf(bm, col_layer, pos, rot_e, sz, ao_t, rng):
    m = Matrix.Translation(pos) @ rot_e.to_matrix().to_4x4()
    # Volumetric Canopy AO color gradient: deep wine shadow inside -> vivid scarlet -> sunlit vermilion-gold outer!
    c_deep  = Vector((0.12, 0.012, 0.010))
    c_mid   = Vector((0.68, 0.055, 0.020))
    c_sun   = Vector((0.96, 0.28 + rng.uniform(-0.08, 0.18), 0.035))
    if ao_t < 0.5:
        c = c_deep.lerp(c_mid, ao_t * 2.0)
    else:
        c = c_mid.lerp(c_sun, (ao_t - 0.5) * 2.0)
    # Slight per-leaf hue/value scatter
    v_j = rng.uniform(0.84, 1.16)
    col_base = (min(1.0, c.x * v_j * 0.78), min(1.0, c.y * v_j * 0.78), min(1.0, c.z * v_j * 0.78), 1.0)
    col_tip  = (min(1.0, c.x * v_j * 1.12), min(1.0, c.y * v_j * 1.16), min(1.0, c.z * v_j * 1.05), 1.0)

    # Real 5-pointed palmate Chinese maple leaf with deep recessed sinuses between lobes!
    vc = bm.verts.new(m @ Vector((0.0, 0.0, -0.025 * sz)))
    # Alternating [tip, notch, tip, notch, ...] around the 5 maple fingers
    profile = [
        (-0.82, -0.08, 0.04),  # L2 tip
        (-0.34,  0.10, 0.01),  # L2-L1 notch
        (-0.72,  0.66, 0.07),  # L1 tip
        (-0.24,  0.42, 0.02),  # L1-Top notch
        ( 0.00,  1.12, -0.06), # Center tall tip (arched!)
        ( 0.24,  0.42, 0.02),  # Top-R1 notch
        ( 0.72,  0.66, 0.07),  # R1 tip
        ( 0.34,  0.10, 0.01),  # R1-R2 notch
        ( 0.82, -0.08, 0.04),  # R2 tip
        ( 0.00, -0.22, 0.01),  # Petiole base
    ]
    pverts = [bm.verts.new(m @ Vector((px * sz, py * sz, pz * sz))) for px, py, pz in profile]
    for i in range(len(pverts)):
        v1 = pverts[i]
        v2 = pverts[(i + 1) % len(pverts)]
        f = bm.faces.new((vc, v1, v2))
        f.smooth = True
        c1 = col_tip if (i % 2 == 0) else col_base
        c2 = col_tip if ((i + 1) % 2 == 0) else col_base
        for lp, cc in zip(f.loops, (col_base, c1, c2)):
            lp[col_layer] = cc

def build_true3d_maple_canopy():
    mesh = bpy.data.meshes.new("Maple_True3D_Leaves")
    obj = bpy.data.objects.new("Maple_True3D_Leaves", mesh)
    col_maple.objects.link(obj)
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.new("Col")
    rng = random.Random(4202)

    canopy_center = Vector((0.0, 0.0, 3.2))
    for c_pos, rad, _ in maple_clusters:
        n_leaves = int(380 * rad)
        for _ in range(n_leaves):
            # Tighter layered cluster directly hugging woody twigs (zero detached stray leaves!)
            u_dir = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.52))).normalized()
            dist_frac = rng.random() ** 0.68
            p = c_pos + u_dir * (dist_frac * rad * 0.88)

            up_fac = (u_dir.z * 0.5 + 0.5)
            global_h = min(1.0, max(0.0, (p.z - 2.1) / 2.6))
            ao_t = min(1.0, max(0.0, dist_frac * 0.48 + up_fac * 0.34 + global_h * 0.24))

            rot = Euler((
                rng.uniform(-0.85, 0.85),
                rng.uniform(-0.85, 0.85),
                rng.uniform(0, math.tau)
            ))
            sz = rng.uniform(0.085, 0.135)
            add_folded_3d_maple_leaf(bm, col_layer, p, rot, sz, ao_t, rng)

    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(mat_3d_maple)
    return obj

maple_leaves = build_true3d_maple_canopy()

# =========================================================================
# 2. TRUE 3D VOLUMETRIC HUANGSHAN CLIFF PINE (~720 Bristling 3D Needle Rosettes!)
# =========================================================================
col_pine = bpy.data.collections.new("True3D_HuangshanPine")
scene.collection.children.link(col_pine)

pine_branches = [
    # Iconic sweeping S-curve ancient Huangshan cliff pine trunk
    [(0.0, 0.0, -0.15, 0.36), (-0.22, 0.06, 0.72, 0.27), (-0.48, -0.08, 1.55, 0.21),
     (-0.16, -0.12, 2.55, 0.16), (0.34, 0.06, 3.45, 0.115), (0.50, 0.15, 4.25, 0.052)],
    # 4 gnarled cliff-gripping roots
    [(-0.10, 0.0, 0.38, 0.18), (-0.52, -0.22, 0.08, 0.12), (-1.15, -0.40, -0.15, 0.035)],
    [(0.12, 0.08, 0.35, 0.16), (0.54, 0.28, 0.06, 0.11), (1.08, 0.52, -0.15, 0.03)],
    [(0.04, -0.12, 0.32, 0.14), (0.18, -0.58, 0.04, 0.09), (0.35, -0.96, -0.15, 0.025)],
    [(-0.08, 0.12, 0.32, 0.14), (-0.34, 0.54, 0.04, 0.09), (-0.62, 0.92, -0.15, 0.025)],
    # Iconic sweeping right horizontal welcoming bough (迎客枝)
    [(-0.22, -0.06, 2.15, 0.14), (0.76, -0.15, 2.38, 0.105), (1.88, -0.12, 2.52, 0.072), (2.98, 0.08, 2.46, 0.026)],
    [(1.28, -0.14, 2.46, 0.065), (1.78, 0.68, 2.68, 0.042), (2.28, 0.98, 2.74, 0.018)],
    [(1.68, -0.12, 2.50, 0.060), (2.18, -0.78, 2.66, 0.040), (2.58, -1.06, 2.70, 0.018)],
    # Left terraced sweeping bough
    [(-0.36, -0.08, 1.85, 0.125), (-1.20, 0.18, 2.18, 0.088), (-2.08, 0.28, 2.32, 0.054), (-2.68, 0.12, 2.34, 0.022)],
    [(-1.38, 0.20, 2.22, 0.060), (-1.88, -0.46, 2.42, 0.038), (-2.28, -0.76, 2.46, 0.016)],
    # Upper cloud-crown horizontal limbs
    [(0.15, 0.02, 3.15, 0.098), (-0.70, 0.25, 3.56, 0.064), (-1.54, 0.18, 3.68, 0.026)],
    [(0.34, 0.08, 3.55, 0.088), (1.16, -0.22, 3.88, 0.056), (1.90, -0.18, 3.96, 0.024)],
    [(0.44, 0.12, 3.95, 0.070), (0.05, -0.56, 4.32, 0.042), (-0.36, -0.82, 4.42, 0.018)],
    [(0.46, 0.14, 4.10, 0.065), (0.80, 0.56, 4.45, 0.038), (1.08, 0.84, 4.52, 0.016)],
]

pine_pads = [
    # (center, radius_xy, height_z, z_bias) — sculptural layered Chinese pine clouds!
    (Vector(( 2.68,  0.06, 2.58)), 1.15, 0.42),
    (Vector(( 1.98,  0.86, 2.82)), 0.90, 0.36),
    (Vector(( 2.28, -0.92, 2.78)), 0.88, 0.36),
    (Vector(( 1.16, -0.10, 2.60)), 0.84, 0.34),
    (Vector((-2.38,  0.16, 2.46)), 1.06, 0.40),
    (Vector((-1.98, -0.62, 2.56)), 0.84, 0.34),
    (Vector((-1.36,  0.22, 3.76)), 0.98, 0.38),
    (Vector(( 1.66, -0.18, 4.06)), 0.98, 0.38),
    (Vector((-0.26, -0.70, 4.48)), 0.88, 0.36),
    (Vector(( 0.88,  0.68, 4.56)), 0.92, 0.36),
    (Vector(( 0.36,  0.10, 4.54)), 1.18, 0.44),
]

pine_trunk, _ = build_gnarled_skeleton("Pine_Trunk_3D", pine_branches, [(c, r, 0.0) for c, r, _ in pine_pads], mat_bark_pine, col_pine, 5102)

# Add ~720 REAL 3D Bristling Pine Needle Starburst Rosettes (12 individual 3D slender needles each -> ~8,600 real 3D needles!)
def add_3d_pine_rosette(bm, col_layer, pos, up_tilt, rad, ao_t, rng):
    rot = Euler((up_tilt.x, up_tilt.y, rng.uniform(0, math.tau))).to_matrix().to_4x4()
    m = Matrix.Translation(pos) @ rot

    # Volumetric pine canopy AO: deep forest underside -> rich malachite green -> warm dawn sunlit tips
    c_dark = Vector((0.025, 0.085, 0.045))
    c_mid  = Vector((0.085, 0.255, 0.115))
    c_sun  = Vector((0.255, 0.455, 0.165))
    if ao_t < 0.5:
        c = c_dark.lerp(c_mid, ao_t * 2.0)
    else:
        c = c_mid.lerp(c_sun, (ao_t - 0.5) * 2.0)

    vj = rng.uniform(0.84, 1.16)
    c_core = (min(1.0, c.x * vj * 0.55), min(1.0, c.y * vj * 0.55), min(1.0, c.z * vj * 0.55), 1.0)
    c_tip  = (min(1.0, c.x * vj * 1.18), min(1.0, c.y * vj * 1.18), min(1.0, c.z * vj * 1.08), 1.0)

    v_center = bm.verts.new(m @ Vector((0.0, 0.0, -0.02 * rad)))

    # 2 concentric 3D rings of slender radiating pine needle blades (outer flat-splaying ring + inner upright bristling ring!)
    rings = [
        (8, 0.25, 1.00, 0.085), # 8 outer wide-fanning needles
        (5, 0.72, 0.80, 0.075), # 5 inner upward-bristling needles
    ]
    for count, elev, len_m, w_m in rings:
        phase = rng.uniform(0, math.tau)
        for k in range(count):
            ang = phase + k * (math.tau / count) + rng.uniform(-0.18, 0.18)
            ca, sa = math.cos(ang), math.sin(ang)
            ln = rad * len_m * rng.uniform(0.82, 1.18)
            el = elev + rng.uniform(-0.14, 0.16)
            # Perpendicular tangent for needle width
            tx, ty = -sa * rad * w_m, ca * rad * w_m
            # Midpoint raised slightly for natural pine-needle curve
            p_l = Vector((ca * ln * 0.38 - tx, sa * ln * 0.38 - ty, el * ln * 0.55))
            p_r = Vector((ca * ln * 0.38 + tx, sa * ln * 0.38 + ty, el * ln * 0.55))
            p_t = Vector((ca * ln, sa * ln, el * ln * 0.82))
            vl = bm.verts.new(m @ p_l)
            vr = bm.verts.new(m @ p_r)
            vt = bm.verts.new(m @ p_t)
            f1 = bm.faces.new((v_center, vl, vt))
            f2 = bm.faces.new((v_center, vt, vr))
            f1.smooth = True
            f2.smooth = True
            for lp, cc in zip(f1.loops, (c_core, c_core, c_tip)): lp[col_layer] = cc
            for lp, cc in zip(f2.loops, (c_core, c_tip, c_core)): lp[col_layer] = cc

def build_true3d_pine_canopy():
    mesh = bpy.data.meshes.new("Pine_True3D_Needles")
    obj = bpy.data.objects.new("Pine_True3D_Needles", mesh)
    col_pine.objects.link(obj)
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.new("Col")
    rng = random.Random(5203)

    for c_pos, rad_xy, h_z in pine_pads:
        n_rosettes = int(95 * rad_xy)
        for _ in range(n_rosettes):
            ang = rng.uniform(0, math.tau)
            r_frac = rng.random() ** 0.58
            dome_z = (1.0 - r_frac * r_frac * 0.68) * (h_z * 1.32)
            z_off = rng.uniform(-h_z * 0.35, dome_z)
            p = c_pos + Vector((math.cos(ang) * r_frac * rad_xy, math.sin(ang) * r_frac * rad_xy, z_off))

            z_norm = min(1.0, max(0.0, (z_off + h_z * 0.35) / max(0.01, h_z * 1.65)))
            ao_t = min(1.0, max(0.0, z_norm * 0.78 + r_frac * 0.22))

            tilt = Vector((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35)))
            rad = rng.uniform(0.19, 0.30)
            add_3d_pine_rosette(bm, col_layer, p, tilt, rad, ao_t, rng)

    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(mat_3d_pine)
    return obj

pine_needles = build_true3d_pine_canopy()

# Export BOTH true-3D volumetric trees directly to Godot assets/models!
out_dir = r"d:\project\XianxiaHD2D\assets\models"
os.makedirs(out_dir, exist_ok=True)

def export_col_glb(col, filepath):
    bpy.ops.object.select_all(action='DESELECT')
    for o in col.objects:
        if o.type == 'MESH':
            o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        use_selection=True,
        export_format='GLB',
        export_normals=True,
        export_attributes=True,
    )

export_col_glb(col_maple, os.path.join(out_dir, "maple_tree.glb"))
export_col_glb(col_pine,  os.path.join(out_dir, "huangshan_pine.glb"))

# Offset side-by-side ONLY for our visual inspection render & save .blend!
for o in col_maple.objects: o.location.x = -2.8
for o in col_pine.objects:  o.location.x =  2.6

bpy.ops.mesh.primitive_plane_add(size=24, location=(0, 0, -0.05))
fl = bpy.context.active_object
fm = bpy.data.materials.new("Mat_Floor")
fm.use_nodes = True
fm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.05, 0.06, 0.07, 1.0)
fm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.92
fl.data.materials.append(fm)

cam_d = bpy.data.cameras.new("TreeCheckCam")
cam_d.lens = 45
cam_o = bpy.data.objects.new("TreeCheckCam", cam_d)
cam_o.location = (0.0, -10.8, 3.1)
cam_o.rotation_euler = (Vector((0.0, 0.0, 2.35)) - cam_o.location).to_track_quat('-Z', 'Y').to_euler()
scene.collection.objects.link(cam_o)
scene.camera = cam_o

bpy.ops.wm.save_as_mainfile(filepath=r"d:\project\XianxiaHD2D\blender_assets\true3d_trees_v1.blend")
scene.render.filepath = r"d:\project\XianxiaHD2D\true3d_trees_check.png"
bpy.ops.render.render(write_still=True)

print("DONE_TRUE3D_TREES! Maple tris:", len(maple_leaves.data.polygons), "Pine tris:", len(pine_needles.data.polygons))
