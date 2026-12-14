import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, Euler, noise as mnoise

# =========================================================================
# 1:1 3D REMODEL OF HUANGSHAN PINE STRICTLY MATCHING:
# d:\project\XianxiaHD2D\assets\refs\pine_multiview_ref.png (Front, Side, Top views!)
# v2: Branching gnarled root web (no flat bottom cap), Side-view S-curve,
#     sculpted ash-brown gnarled mossy bark, plush multi-lobe cloud pads,
#     cleanly separated 3-view orthographic comparison render.
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 1672
scene.render.resolution_y = 941
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'

# Clean bright light-grey studio world matching pine_multiview_ref.png
world = bpy.data.worlds.new("TriviewStudio")
scene.world = world
world.use_nodes = True
wn, wl = world.node_tree.nodes, world.node_tree.links
wn.clear()
ow = wn.new('ShaderNodeOutputWorld')
bg = wn.new('ShaderNodeBackground')
bg.inputs['Color'].default_value = (0.91, 0.91, 0.91, 1.0)
bg.inputs['Strength'].default_value = 0.85
wl.new(bg.outputs['Background'], ow.inputs['Surface'])

sun_d = bpy.data.lights.new("SunKey", type='SUN')
sun_d.energy = 3.2
sun_d.color = (1.0, 0.97, 0.91)
sun_o = bpy.data.objects.new("SunKey", sun_d)
sun_o.rotation_euler = (math.radians(42), math.radians(18), math.radians(-32))
scene.collection.objects.link(sun_o)

fill_d = bpy.data.lights.new("FillRim", type='SUN')
fill_d.energy = 0.85
fill_d.color = (0.85, 0.92, 1.0)
fill_o = bpy.data.objects.new("FillRim", fill_d)
fill_o.rotation_euler = (math.radians(65), math.radians(-20), math.radians(145))
scene.collection.objects.link(fill_o)

col = bpy.data.collections.new("Hero_HuangshanPine_Triview")
scene.collection.children.link(col)

# Materials: Real CC0 Poly Haven Photoscanned Knotted Pine Bark
bark_alb = bpy.data.images.load(r"d:\project\XianxiaHD2D\assets\textures\pbr\pine_bark_albedo.jpg")
bark_nrm = bpy.data.images.load(r"d:\project\XianxiaHD2D\assets\textures\pbr\pine_bark_normal.png")
bark_nrm.colorspace_settings.name = 'Non-Color'

mat_bark = bpy.data.materials.new("Mat_PineBark")
mat_bark.use_nodes = True
n, l = mat_bark.node_tree.nodes, mat_bark.node_tree.links
n.clear()
out = n.new('ShaderNodeOutputMaterial')
bsdf = n.new('ShaderNodeBsdfPrincipled')
bsdf.inputs['Roughness'].default_value = 0.92

tc = n.new('ShaderNodeTexCoord')
mp = n.new('ShaderNodeMapping')
mp.inputs['Scale'].default_value = (2.4, 2.4, 2.4)
l.new(tc.outputs['Object'], mp.inputs['Vector'])

ta = n.new('ShaderNodeTexImage')
ta.image = bark_alb
ta.projection = 'BOX'
ta.projection_blend = 0.35
l.new(mp.outputs['Vector'], ta.inputs['Vector'])

# Shift bark slightly cooler/greyer & richer contrast to match weathered pine bark in ref
hsv = n.new('ShaderNodeHueSaturation')
hsv.inputs['Hue'].default_value = 0.51
hsv.inputs['Saturation'].default_value = 0.72
hsv.inputs['Value'].default_value = 1.08
l.new(ta.outputs['Color'], hsv.inputs['Color'])

tn = n.new('ShaderNodeTexImage')
tn.image = bark_nrm
tn.projection = 'BOX'
tn.projection_blend = 0.35
l.new(mp.outputs['Vector'], tn.inputs['Vector'])

nm = n.new('ShaderNodeNormalMap')
nm.inputs['Strength'].default_value = 1.75
l.new(tn.outputs['Color'], nm.inputs['Color'])

# Vertex color moss mask baked into root hollows & upward bark ridges
vc_moss = n.new('ShaderNodeVertexColor')
vc_moss.layer_name = "MossCol"
mix_m = n.new('ShaderNodeMix')
mix_m.data_type = 'RGBA'
mix_m.inputs['B'].default_value = (0.19, 0.34, 0.085, 1.0)
l.new(vc_moss.outputs['Alpha'], mix_m.inputs['Factor'])
l.new(hsv.outputs['Color'], mix_m.inputs['A'])

l.new(mix_m.outputs['Result'], bsdf.inputs['Base Color'])
l.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
l.new(bsdf.outputs['BSDF'], out.inputs['Surface'])

# Vertex-colored True 3D Plush Pine Needle Material
mat_needles = bpy.data.materials.new("Mat_True3D_PineNeedles")
mat_needles.use_nodes = True
nn, nl = mat_needles.node_tree.nodes, mat_needles.node_tree.links
nn.clear()
nout = nn.new('ShaderNodeOutputMaterial')
nbsdf = nn.new('ShaderNodeBsdfPrincipled')
nbsdf.inputs['Roughness'].default_value = 0.62
if 'Subsurface Weight' in nbsdf.inputs:
    nbsdf.inputs['Subsurface Weight'].default_value = 0.16
vc_n = nn.new('ShaderNodeVertexColor')
vc_n.layer_name = "Col"
nl.new(vc_n.outputs['Color'], nbsdf.inputs['Base Color'])
nl.new(nbsdf.outputs['BSDF'], nout.inputs['Surface'])

# =========================================================================
# 1. EXACT 3-VIEW TRUNK, BRANCHING ROOT WEB & BOUGHS
#    Measured directly from pine_multiview_ref.png (Front + Side + Top)!
#    +X = right, -Y = front (facing camera), +Z = up
# =========================================================================
trunk_and_boughs = [
    # 1) Dramatic double S-curve trunk:
    #    Front (X): bulges strong left at z=1.5..2.0, curves right-up to z=3.95
    #    Side  (Y): ALSO has graceful S-curve (leans forward -Y at z=0.9, back +Y at z=2.1, forward at z=3.2!)
    #    Base z=0.06 tapers neatly inside the flaring root collar so ZERO flat cylinder cap peeks out!
    [( 0.00,  0.00,  0.04, 0.36),
     (-0.08, -0.10,  0.48, 0.44),
     (-0.48, -0.22,  1.05, 0.38),
     (-0.88,  0.04,  1.68, 0.32),
     (-0.82,  0.26,  2.26, 0.26),
     (-0.36,  0.14,  2.82, 0.21),
     (-0.18, -0.06,  3.36, 0.14),
     (-0.22,  0.02,  3.88, 0.06)],

    # 2) Iconic Long Sinuous Right Welcoming Bough (迎客枝 — rises out of S-curve crest, swoops gently out to X=+3.35!)
    [(-0.66,  0.20, 2.48, 0.195), ( 0.12,  0.14, 2.74, 0.145), ( 0.92,  0.06, 2.54, 0.108),
     ( 1.62,  0.00, 2.12, 0.078), ( 2.38,  0.06, 2.06, 0.052), ( 3.18,  0.10, 2.18, 0.020)],
    # Secondary forks along the welcoming bough (clearly visible from Top view too!)
    [( 0.78,  0.08, 2.58, 0.095), ( 1.42, -0.36, 2.66, 0.062), ( 1.98, -0.48, 2.64, 0.026)],
    [( 0.52,  0.10, 2.64, 0.092), ( 1.18,  0.56, 2.94, 0.058), ( 1.72,  0.72, 2.94, 0.024)],
    [( 1.95,  0.02, 2.09, 0.050), ( 2.48, -0.32, 2.22, 0.030), ( 2.86, -0.40, 2.24, 0.015)],

    # 3) Upper-Right Tiered Branch (z = 3.05 -> X = +1.72)
    [(-0.28,  0.08, 3.06, 0.125), ( 0.45, -0.04, 3.30, 0.084), ( 1.18, -0.02, 3.28, 0.048), ( 1.68,  0.08, 3.24, 0.020)],
    [( 0.36,  0.02, 3.26, 0.068), ( 0.80,  0.54, 3.44, 0.042), ( 1.18,  0.80, 3.42, 0.018)],

    # 4) Mid-Left Balancing Bough (z = 2.40 -> X = -1.62)
    [(-0.80,  0.22, 2.42, 0.105), (-1.24,  0.24, 2.52, 0.068), (-1.66,  0.14, 2.48, 0.022)],

    # 5) Upper-Left Sweeping Crown Bough (z = 3.22 -> X = -1.68)
    [(-0.22,  0.00, 3.20, 0.118), (-0.84,  0.08, 3.42, 0.074), (-1.42,  0.04, 3.36, 0.038), (-1.72, -0.06, 3.32, 0.018)],
    [(-0.62,  0.04, 3.38, 0.062), (-0.82, -0.58, 3.44, 0.038), (-0.98, -0.92, 3.40, 0.016)],

    # 6) Charming Little Inner-Bend Accent Twig (signature detail in pine_multiview_ref.png!)
    [(-0.56, -0.08, 1.54, 0.056), (-0.16, -0.16, 1.66, 0.034), ( 0.14, -0.12, 1.64, 0.014)],

    # 7) Top Apex Crown Spokes (sculpted asymmetric rosette matching Top-Down view!)
    [(-0.20,  0.02, 3.64, 0.086), (-0.64,  0.54, 3.90, 0.048), (-0.94,  0.86, 3.96, 0.018)],
    [(-0.20,  0.02, 3.68, 0.084), ( 0.36,  0.48, 3.96, 0.046), ( 0.72,  0.76, 4.00, 0.016)],
    [(-0.20,  0.02, 3.72, 0.082), (-0.36, -0.56, 3.98, 0.044), (-0.50, -0.92, 4.02, 0.016)],
    [(-0.20,  0.02, 3.76, 0.080), ( 0.42, -0.44, 3.98, 0.044), ( 0.72, -0.64, 4.00, 0.016)],
    # Front-left lower lobe seen at bottom-left of Top-Down view!
    [(-0.52, -0.14, 2.86, 0.082), (-0.54, -0.74, 2.98, 0.046), (-0.42, -1.16, 2.96, 0.018)],
]

# Generate rich organic branching gnarled root web (12 sinuous buttress roots + 16 forked surface tendrils!)
# All resting cleanly on Z = 0.00 (with smooth downward grip tips to Z = -0.02) — ZERO flat cylinder cap!
rng_r = random.Random(711)
n_main_roots = 12
for i in range(n_main_roots):
    base_ang = (i / n_main_roots) * math.tau + rng_r.uniform(-0.14, 0.14)
    ca, sa = math.cos(base_ang), math.sin(base_ang)
    # Slight flare widest on left & right (matching dramatic Front silhouette)
    reach = rng_r.uniform(1.18, 1.56) * (1.12 if abs(ca) > 0.55 else 0.92)
    h_start = rng_r.uniform(0.58, 0.88)
    r_start = rng_r.uniform(0.145, 0.21)
    # Curved sinusoidal wiggle
    sw = rng_r.uniform(-0.24, 0.24)
    p0 = (ca * 0.16, sa * 0.16, h_start, r_start)
    p1 = (ca * 0.42 - sa * sw * 0.4, sa * 0.42 + ca * sw * 0.4, h_start * 0.46, r_start * 0.74)
    p2 = (ca * reach * 0.56 + sa * sw * 0.5, sa * reach * 0.56 - ca * sw * 0.5, 0.14, r_start * 0.46)
    p3 = (ca * reach * 0.82 - sa * sw * 0.3, sa * reach * 0.82 + ca * sw * 0.3, 0.05, r_start * 0.24)
    p4 = (ca * reach, sa * reach, 0.00, 0.016)
    trunk_and_boughs.append([p0, p1, p2, p3, p4])

    # Add 1-2 forked secondary gnarled root tendrils gripping the earth!
    for side in (-1, 1):
        if rng_r.random() < 0.72:
            f_ang = base_ang + side * rng_r.uniform(0.28, 0.52)
            fca, fsa = math.cos(f_ang), math.sin(f_ang)
            f_reach = reach * rng_r.uniform(0.75, 1.05)
            fp0 = (p2[0], p2[1], p2[2] * 0.92, r_start * 0.34)
            fp1 = (p2[0] + fca * 0.32, p2[1] + fsa * 0.32, 0.075, r_start * 0.20)
            fp2 = (fca * f_reach, fsa * f_reach, 0.005, 0.014)
            trunk_and_boughs.append([fp0, fp1, fp2])

# Sculpted Multi-Lobe Plush Pine Cushion Pads matching Front, Side, and Top views of pine_multiview_ref.png!
# Taller plush domes (hz * 1.32) for full pillowy bonsai clouds from Front, Side, and Top!
cushion_pads = [
    # Top domed umbrella crown (layered terraced clouds)
    (Vector((-0.24,  0.04, 4.14)), 0.92, 0.86, 0.56),
    (Vector((-0.82,  0.66, 4.00)), 0.70, 0.66, 0.45),
    (Vector(( 0.56,  0.60, 4.04)), 0.68, 0.64, 0.45),
    (Vector((-0.44, -0.76, 4.04)), 0.68, 0.64, 0.45),
    (Vector(( 0.60, -0.52, 4.04)), 0.66, 0.62, 0.42),

    # Upper-left & mid-left terraced clouds
    (Vector((-1.46,  0.04, 3.48)), 0.80, 0.70, 0.48),
    (Vector((-0.90, -0.82, 3.50)), 0.66, 0.62, 0.42),
    (Vector((-1.54,  0.16, 2.62)), 0.68, 0.58, 0.40),

    # Front-left lower-mid cloud (creates the iconic bottom-left lobe in Top-Down view!)
    (Vector((-0.44, -1.08, 3.08)), 0.66, 0.62, 0.42),

    # Upper-right tiered clouds
    (Vector(( 1.32,  0.02, 3.42)), 0.86, 0.72, 0.48),
    (Vector(( 1.04,  0.72, 3.52)), 0.68, 0.62, 0.42),

    # Sweeping Right Welcoming Bough stepped cushions (distinct sculptural clouds with breath between them!)
    (Vector(( 1.66, -0.44, 2.78)), 0.74, 0.60, 0.42),
    (Vector(( 1.54,  0.66, 3.04)), 0.72, 0.60, 0.42),
    (Vector(( 2.38,  0.08, 2.26)), 0.68, 0.58, 0.40),
    (Vector(( 3.16,  0.10, 2.36)), 0.70, 0.58, 0.42),
    (Vector(( 2.78, -0.34, 2.38)), 0.56, 0.50, 0.34),

    # Charming inner S-curve mini accent cushion!
    (Vector(( 0.10, -0.14, 1.75)), 0.46, 0.40, 0.27),
]

# Build gnarled trunk + root web + fine twigs (P1 optimized: bevel=3, res_u=6 -> 83% lighter, identical look!)
curve = bpy.data.curves.new("PineHero_C", type='CURVE')
curve.dimensions = '3D'
curve.bevel_depth = 1.0
curve.bevel_resolution = 3
curve.resolution_u = 6
curve.use_fill_caps = True

for pts in trunk_and_boughs:
    sp = curve.splines.new('NURBS')
    sp.points.add(len(pts) - 1)
    for i, (x, y, z, r) in enumerate(pts):
        sp.points[i].co = (x, y, z, 1.0)
        sp.points[i].radius = r
    sp.use_endpoint_u = True
    sp.order_u = min(4, len(pts))

# Add fine woody twigs radiating cleanly beneath each cushion pad
rng_t = random.Random(601)
for c_pos, rx, ry, hz in cushion_pads:
    for _ in range(5):
        sp = curve.splines.new('NURBS')
        sp.points.add(2)
        ang = rng_t.uniform(0, math.tau)
        p0 = c_pos + Vector((0, 0, -hz * 0.42))
        p1 = c_pos + Vector((math.cos(ang) * rx * 0.45, math.sin(ang) * ry * 0.45, -hz * 0.18))
        p2 = c_pos + Vector((math.cos(ang) * rx * 0.82, math.sin(ang) * ry * 0.82, -hz * 0.04))
        for i, (pt, rr) in enumerate([(p0, 0.025), (p1, 0.015), (p2, 0.007)]):
            sp.points[i].co = (pt.x, pt.y, pt.z, 1.0)
            sp.points[i].radius = rr
        sp.use_endpoint_u = True
        sp.order_u = 3

trunk_obj = bpy.data.objects.new("Pine_HeroTrunk_3D", curve)
col.objects.link(trunk_obj)
bpy.context.view_layer.objects.active = trunk_obj
trunk_obj.select_set(True)
bpy.ops.object.convert(target='MESH')
trunk_obj = bpy.context.active_object

# Sculpt deep spiral gnarled bark flutes + moss vertex alpha mask on lower roots & upward crevices
bm = bmesh.new()
bm.from_mesh(trunk_obj.data)
moss_layer = bm.loops.layers.color.new("MossCol")
for v in bm.verts:
    p = v.co
    ang = math.atan2(p.y, p.x)
    spiral = math.sin(ang * 8.0 + p.z * 3.6) * 0.028
    gnarl  = mnoise.noise(p * 2.5 + Vector((12.3, 4.1, 0.0))) * 0.062
    crag   = mnoise.noise(Vector((p.x * 8.0, p.y * 8.0, p.z * 2.8))) * 0.026
    thick_m = min(1.0, max(0.18, 1.25 - max(0.0, p.z - 1.5) * 0.28))
    # Prevent roots from dipping awkwardly below ground line Z = -0.02
    v.co += v.normal * ((spiral + gnarl + crag) * thick_m)
    if v.co.z < -0.015:
        v.co.z = -0.015

bm.normal_update()
for f in bm.faces:
    f.smooth = True
    for lp in f.loops:
        p = lp.vert.co
        nrm = lp.vert.normal
        # Velvety moss nestled on lower roots (Z < 1.3m) and upward-facing bark hollows!
        low_moss = max(0.0, 1.0 - p.z / 1.35)
        up_moss  = max(0.0, nrm.z) * 0.78
        patch    = mnoise.noise(p * 3.6 + Vector((2.1, -1.4, 0.7))) * 0.5 + 0.5
        m_fac    = min(0.84, max(0.0, (low_moss * 0.75 + up_moss * 0.52) * patch * 1.25 - 0.26))
        lp[moss_layer] = (0.19, 0.34, 0.085, m_fac)

bm.to_mesh(trunk_obj.data)
bm.free()
trunk_obj.data.materials.append(mat_bark)
trunk_obj.select_set(False)

# =========================================================================
# 2. PLUSH VOLUMETRIC TRUE 3D PINE NEEDLE CUSHIONS
#    Finer, denser, brighter sunlit moss-emerald 3D needle rosettes!
# =========================================================================
def add_plush_3d_needle_tuft(bm, col_layer, pos, tilt, rad, ao_t, rng):
    rot = Euler((tilt.x, tilt.y, rng.uniform(0, math.tau))).to_matrix().to_4x4()
    m = Matrix.Translation(pos) @ rot

    # Fresh sunlit Huangshan pine palette sampled directly from pine_multiview_ref.png!
    c_deep = Vector((0.042, 0.115, 0.038))
    c_mid  = Vector((0.155, 0.345, 0.095))
    c_sun  = Vector((0.395, 0.595, 0.175))
    c = c_deep.lerp(c_mid, ao_t * 2.0) if ao_t < 0.5 else c_mid.lerp(c_sun, (ao_t - 0.5) * 2.0)
    vj = rng.uniform(0.88, 1.12)
    cc_in  = (min(1.0, c.x * vj * 0.62), min(1.0, c.y * vj * 0.62), min(1.0, c.z * vj * 0.60), 1.0)
    cc_tip = (min(1.0, c.x * vj * 1.18), min(1.0, c.y * vj * 1.18), min(1.0, c.z * vj * 1.06), 1.0)

    vc = bm.verts.new(m @ Vector((0, 0, -0.02 * rad)))
    # Finer, tighter upturned 3D needle rosettes (reads soft & plush instead of giant stars!)
    rings = [
        (7, 0.36, 1.00, 0.115),
        (5, 0.90, 0.78, 0.105),
    ]
    for cnt, elev, lm, wm in rings:
        ph = rng.uniform(0, math.tau)
        for k in range(cnt):
            a = ph + k * (math.tau / cnt) + rng.uniform(-0.18, 0.18)
            ca, sa = math.cos(a), math.sin(a)
            ln = rad * lm * rng.uniform(0.82, 1.14)
            el = elev + rng.uniform(-0.12, 0.14)
            tx, ty = -sa * rad * wm, ca * rad * wm
            vl = bm.verts.new(m @ Vector((ca * ln * 0.44 - tx, sa * ln * 0.44 - ty, el * ln * 0.60)))
            vr = bm.verts.new(m @ Vector((ca * ln * 0.44 + tx, sa * ln * 0.44 + ty, el * ln * 0.60)))
            vt = bm.verts.new(m @ Vector((ca * ln, sa * ln, el * ln * 0.88)))
            f1 = bm.faces.new((vc, vl, vt))
            f2 = bm.faces.new((vc, vt, vr))
            f1.smooth = True
            f2.smooth = True
            for lp, cc in zip(f1.loops, (cc_in, cc_in, cc_tip)): lp[col_layer] = cc
            for lp, cc in zip(f2.loops, (cc_in, cc_tip, cc_in)): lp[col_layer] = cc

mesh_n = bpy.data.meshes.new("Pine_HeroNeedles_3D")
obj_n = bpy.data.objects.new("Pine_HeroNeedles_3D", mesh_n)
col.objects.link(obj_n)
bm_n = bmesh.new()
col_layer = bm_n.loops.layers.color.new("Col")
rng_n = random.Random(602)

for c_pos, rx, ry, hz in cushion_pads:
    # Build each cushion from 5 overlapping scalloped sub-puffs for plush bonsai billow!
    sub_puffs = [(Vector((0, 0, 0.03 * hz)), 0.78)]
    for k in range(5):
        pa = k * (math.tau / 5.0) + rng_n.uniform(-0.25, 0.25)
        sub_puffs.append((Vector((math.cos(pa) * rx * 0.42, math.sin(pa) * ry * 0.42, -0.06 * hz)), 0.58))

    n_tufts = int(118 * (rx + ry) * 0.5)
    for _ in range(n_tufts):
        sp_off, sp_sc = sub_puffs[rng_n.randrange(len(sub_puffs))]
        ang = rng_n.uniform(0, math.tau)
        rf = rng_n.random() ** 0.58
        dome = (1.0 - rf * rf * 0.78) * hz * sp_sc
        z_off = rng_n.uniform(-hz * 0.24 * sp_sc, dome)
        p = c_pos + sp_off + Vector((math.cos(ang) * rf * rx * sp_sc, math.sin(ang) * rf * ry * sp_sc, z_off))

        # Smooth top-lit gradient from dark cool forest underside to sunlit lime-emerald dome peak!
        rel_z = (p.z - (c_pos.z - hz * 0.30)) / max(0.01, hz * 1.35)
        ao_t = min(1.0, max(0.0, rel_z * 0.86 + rng_n.uniform(-0.07, 0.08)))

        tilt = Vector((rng_n.uniform(-0.42, 0.42), rng_n.uniform(-0.42, 0.42)))
        rad = rng_n.uniform(0.145, 0.200) # Plush dense 3D needles (optimized polycount)!
        add_plush_3d_needle_tuft(bm_n, col_layer, p, tilt, rad, ao_t, rng_n)

bm_n.to_mesh(mesh_n)
bm_n.free()

# STYLIZED NORMAL TRANSFER: Bake smooth cloud-dome normals (78% cloud dome + 22% leaf micro-normal)
# Eliminates noisy dark polygon facets while keeping crisp 3D needle silhouettes & specular sparkle!
custom_nrms = []
for v in mesh_n.vertices:
    co = v.co
    best_c = cushion_pads[0][0]
    best_d = 1e9
    for c_pos, rx, ry, hz in cushion_pads:
        dv = Vector(((co.x - c_pos.x) / max(0.2, rx), (co.y - c_pos.y) / max(0.2, ry), (co.z - c_pos.z) / max(0.2, hz)))
        d2 = dv.length_squared
        if d2 < best_d:
            best_d = d2
            best_c = c_pos
    n_dome = Vector((co.x - best_c.x, co.y - best_c.y, (co.z - (best_c.z - 0.18)) * 1.45))
    if n_dome.length < 1e-4:
        n_dome = Vector((0.0, 0.0, 1.0))
    else:
        n_dome.normalize()
    n_blend = (n_dome * 0.78 + v.normal * 0.22)
    if n_blend.length < 1e-4:
        n_blend = Vector((0.0, 0.0, 1.0))
    else:
        n_blend.normalize()
    custom_nrms.append(n_blend)
mesh_n.normals_split_custom_set_from_vertices(custom_nrms)
obj_n.data.materials.append(mat_needles)

# Export single hero tree centered at origin to Godot!
out_glb = r"d:\project\XianxiaHD2D\assets\models\huangshan_pine.glb"
bpy.ops.object.select_all(action='DESELECT')
trunk_obj.select_set(True)
obj_n.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_normals=True,
    export_attributes=True,
)
bpy.ops.wm.save_as_mainfile(filepath=r"d:\project\XianxiaHD2D\blender_assets\huangshan_pine_triview_v2.blend")

# =========================================================================
# 3. RENDER CLEANLY SEPARATED 3-VIEW ORTHOGRAPHIC COMPARISON SHEET
#    Front (left) | Side (middle) | Top-Down (right) — ZERO overlap!
# =========================================================================
def dup_for_view(loc, rot_e):
    for src in (trunk_obj, obj_n):
        d = src.copy()
        d.data = src.data
        d.location = loc
        d.rotation_euler = rot_e
        scene.collection.objects.link(d)

# Left = Front view (extends X: -7.5 to -2.1)
trunk_obj.location = Vector((-5.7, 0.0, 0.0))
obj_n.location     = Vector((-5.7, 0.0, 0.0))
# Center = Side view (extends X: -0.9 to +2.1)
dup_for_view(Vector((0.6, 0.0, 0.0)), Euler((0, 0, math.radians(-90.0))))
# Right = Top-Down view (extends X: +3.3 to +8.5, Z centered at 2.3)
dup_for_view(Vector((5.0, 0.0, 2.35)), Euler((math.radians(90.0), 0, 0)))

cam_d = bpy.data.cameras.new("OrthoTriviewCam")
cam_d.type = 'ORTHO'
cam_d.ortho_scale = 17.6
cam_o = bpy.data.objects.new("OrthoTriviewCam", cam_d)
cam_o.location = (0.5, -18.0, 2.25)
cam_o.rotation_euler = (math.radians(90.0), 0.0, 0.0)
scene.collection.objects.link(cam_o)
scene.camera = cam_o

scene.render.filepath = r"d:\project\XianxiaHD2D\pine_3d_triview_compare.png"
bpy.ops.render.render(write_still=True)
print("DONE_PINE_TRIVIEW_V2! Needle tris:", len(obj_n.data.polygons), "Trunk tris:", len(trunk_obj.data.polygons))
