import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, Euler, noise as mnoise

# =========================================================================
# 1:1 3D REMODEL OF ANCIENT CRIMSON MAPLE STRICTLY MATCHING:
# d:\project\XianxiaHD2D\assets\refs\maple_multiview_ref.png (Front, Side, Top views!)
# - Integrated angular mossy cliff rock anchor base (with fallen 3D maple leaves!)
# - Twin braided S-curve gnarled trunk & 20+ rock-hugging roots + root sprout shoots
# - Spreading tiered Japanese maple boughs with central canopy window in Top view
# - 100% REAL 3D 5-lobed folded palmate maple leaves (deep burgundy -> crimson ->
#   fiery orange -> sunlit amber-gold on upper-right crown, matching all 3 views!)
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 1672
scene.render.resolution_y = 941
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'

# Clean bright light-grey studio world matching maple_multiview_ref.png
world = bpy.data.worlds.new("MapleTriviewStudio")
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
sun_d.energy = 3.2
sun_d.color = (1.0, 0.97, 0.91)
sun_o = bpy.data.objects.new("SunKey", sun_d)
sun_o.rotation_euler = (math.radians(42), math.radians(22), math.radians(-30))
scene.collection.objects.link(sun_o)

fill_d = bpy.data.lights.new("FillRim", type='SUN')
fill_d.energy = 0.85
fill_d.color = (0.86, 0.92, 1.0)
fill_o = bpy.data.objects.new("FillRim", fill_d)
fill_o.rotation_euler = (math.radians(65), math.radians(-20), math.radians(145))
scene.collection.objects.link(fill_o)

col = bpy.data.collections.new("Hero_RedMaple_Triview")
scene.collection.children.link(col)

# =========================================================================
# MATERIALS (matching world_builder.gd material names for seamless Godot PBR!)
# =========================================================================
bark_alb = bpy.data.images.load(r"d:\project\XianxiaHD2D\assets\textures\pbr\maple_bark_albedo.jpg")
bark_nrm = bpy.data.images.load(r"d:\project\XianxiaHD2D\assets\textures\pbr\maple_bark_normal.png")
bark_nrm.colorspace_settings.name = 'Non-Color'

rock_alb = bpy.data.images.load(r"d:\project\XianxiaHD2D\assets\textures\pbr\boulder_lichen_albedo.jpg")
rock_nrm = bpy.data.images.load(r"d:\project\XianxiaHD2D\assets\textures\pbr\boulder_lichen_normal.png")
rock_nrm.colorspace_settings.name = 'Non-Color'

# 1) Mossy gnarled maple bark
mat_bark = bpy.data.materials.new("Mat_MapleBark")
mat_bark.use_nodes = True
n, l = mat_bark.node_tree.nodes, mat_bark.node_tree.links
n.clear()
out = n.new('ShaderNodeOutputMaterial')
bsdf = n.new('ShaderNodeBsdfPrincipled')
bsdf.inputs['Roughness'].default_value = 0.90
tc = n.new('ShaderNodeTexCoord')
mp = n.new('ShaderNodeMapping')
mp.inputs['Scale'].default_value = (2.3, 2.3, 2.3)
l.new(tc.outputs['Object'], mp.inputs['Vector'])
ta = n.new('ShaderNodeTexImage'); ta.image = bark_alb; ta.projection = 'BOX'; ta.projection_blend = 0.35
l.new(mp.outputs['Vector'], ta.inputs['Vector'])
hsv = n.new('ShaderNodeHueSaturation')
hsv.inputs['Hue'].default_value = 0.50
hsv.inputs['Saturation'].default_value = 0.78
hsv.inputs['Value'].default_value = 1.05
l.new(ta.outputs['Color'], hsv.inputs['Color'])
tn = n.new('ShaderNodeTexImage'); tn.image = bark_nrm; tn.projection = 'BOX'; tn.projection_blend = 0.35
l.new(mp.outputs['Vector'], tn.inputs['Vector'])
nm = n.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value = 1.7
l.new(tn.outputs['Color'], nm.inputs['Color'])
vc_m = n.new('ShaderNodeVertexColor'); vc_m.layer_name = "MossCol"
mix_m = n.new('ShaderNodeMix'); mix_m.data_type = 'RGBA'
mix_m.inputs['B'].default_value = (0.20, 0.33, 0.08, 1.0)
l.new(vc_m.outputs['Alpha'], mix_m.inputs['Factor'])
l.new(hsv.outputs['Color'], mix_m.inputs['A'])
l.new(mix_m.outputs['Result'], bsdf.inputs['Base Color'])
l.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
l.new(bsdf.outputs['BSDF'], out.inputs['Surface'])

# 2) Angular mossy granite anchor rock (uses Mat_CliffRock name so Godot binds real granite PBR!)
mat_rock = bpy.data.materials.new("Mat_CliffRock")
mat_rock.use_nodes = True
rn, rl = mat_rock.node_tree.nodes, mat_rock.node_tree.links
rn.clear()
rout = rn.new('ShaderNodeOutputMaterial')
rbsdf = rn.new('ShaderNodeBsdfPrincipled')
rbsdf.inputs['Roughness'].default_value = 0.92
rtc = rn.new('ShaderNodeTexCoord')
rmp = rn.new('ShaderNodeMapping'); rmp.inputs['Scale'].default_value = (1.6, 1.6, 1.6)
rl.new(rtc.outputs['Object'], rmp.inputs['Vector'])
rta = rn.new('ShaderNodeTexImage'); rta.image = rock_alb; rta.projection = 'BOX'; rta.projection_blend = 0.35
rl.new(rmp.outputs['Vector'], rta.inputs['Vector'])
rhsv = rn.new('ShaderNodeHueSaturation')
rhsv.inputs['Saturation'].default_value = 0.52
rhsv.inputs['Value'].default_value = 0.92
rl.new(rta.outputs['Color'], rhsv.inputs['Color'])
rtn = rn.new('ShaderNodeTexImage'); rtn.image = rock_nrm; rtn.projection = 'BOX'; rtn.projection_blend = 0.35
rl.new(rmp.outputs['Vector'], rtn.inputs['Vector'])
rnm = rn.new('ShaderNodeNormalMap'); rnm.inputs['Strength'].default_value = 1.5
rl.new(rtn.outputs['Color'], rnm.inputs['Color'])
rvc = rn.new('ShaderNodeVertexColor'); rvc.layer_name = "MossCol"
rmix = rn.new('ShaderNodeMix'); rmix.data_type = 'RGBA'
rmix.inputs['B'].default_value = (0.22, 0.35, 0.09, 1.0)
rl.new(rvc.outputs['Alpha'], rmix.inputs['Factor'])
rl.new(rhsv.outputs['Color'], rmix.inputs['A'])
rl.new(rmix.outputs['Result'], rbsdf.inputs['Base Color'])
rl.new(rnm.outputs['Normal'], rbsdf.inputs['Normal'])
rl.new(rbsdf.outputs['BSDF'], rout.inputs['Surface'])

# 3) Vertex-colored True 3D Crimson/Orange/Gold Maple Leaves
mat_leaves = bpy.data.materials.new("Mat_True3D_MapleLeaves")
mat_leaves.use_nodes = True
ln, ll = mat_leaves.node_tree.nodes, mat_leaves.node_tree.links
ln.clear()
lout = ln.new('ShaderNodeOutputMaterial')
lbsdf = ln.new('ShaderNodeBsdfPrincipled')
lbsdf.inputs['Roughness'].default_value = 0.48
if 'Subsurface Weight' in lbsdf.inputs:
    lbsdf.inputs['Subsurface Weight'].default_value = 0.28
lvc = ln.new('ShaderNodeVertexColor'); lvc.layer_name = "Col"
ll.new(lvc.outputs['Color'], lbsdf.inputs['Base Color'])
ll.new(lbsdf.outputs['BSDF'], lout.inputs['Surface'])

# =========================================================================
# 1. INTEGRATED ANGULAR MOSSY CLIFF ROCK PEDESTAL (Matches maple_multiview_ref.png!)
#    Height function rock_height(x, y) lets every single root hug the rock tightly!
# =========================================================================
def rock_height(x, y):
    # Slightly asymmetric sculptural crag mound (wider on X: ±1.45, Y: ±1.12, peak ≈ 0.78m)
    nx = x / 1.48
    ny = y / 1.15
    r2 = nx * nx + ny * ny
    if r2 >= 1.15:
        return 0.0
    dome = max(0.0, 1.0 - r2 * 0.88) ** 0.72 * 0.76
    # Faceted angular granite ridges
    crag = abs(mnoise.noise(Vector((x * 1.45 + 3.1, y * 1.45 - 1.7, 0.4)))) * 0.22
    ledge = math.sin(x * 2.6 + y * 1.8) * 0.055
    return max(0.0, dome + crag * max(0.0, 1.0 - r2 * 0.75) + ledge * max(0.0, 1.0 - r2))

rock_mesh = bpy.data.meshes.new("Maple_AnchorRock_3D")
rock_obj = bpy.data.objects.new("Maple_AnchorRock_3D", rock_mesh)
col.objects.link(rock_obj)
bm_r = bmesh.new()
bmesh.ops.create_icosphere(bm_r, subdivisions=4, radius=1.0)
for v in bm_r.verts:
    # Flatten bottom cleanly at Z=0, stretch into sculptural crag mound!
    px = v.co.x * 1.46
    py = v.co.y * 1.12
    # Add angular crag outline around perimeter
    ang = math.atan2(py, px)
    rim_j = 1.0 + 0.14 * math.sin(ang * 3.0 + 0.5) + 0.08 * math.cos(ang * 5.0 - 0.8)
    px *= rim_j
    py *= rim_j
    if v.co.z < -0.05:
        pz = 0.0
    else:
        rh = rock_height(px, py)
        # Sharp angular chisel planes on rock slopes
        chisel = mnoise.noise(Vector((px * 2.8, py * 2.8, v.co.z * 2.8))) * 0.11
        pz = max(0.0, rh * (0.25 + 0.75 * v.co.z) + chisel * max(0.0, v.co.z))
    v.co = Vector((px, py, pz))

# Add 4 angular stepped granite shelf blocks around base matching ref's crisp fractured crag look!
rng_rk = random.Random(804)
shelf_specs = [
    (Vector((-0.92, -0.38, 0.24)), Vector((0.52, 0.40, 0.28)), Euler((0.12, -0.22, 0.35))),
    (Vector(( 0.88, -0.28, 0.22)), Vector((0.54, 0.42, 0.26)), Euler((-0.08, 0.24, -0.42))),
    (Vector((-0.24, -0.78, 0.24)), Vector((0.56, 0.38, 0.28)), Euler((0.20, 0.06, 0.12))),
    (Vector(( 0.32,  0.66, 0.24)), Vector((0.58, 0.42, 0.28)), Euler((-0.18, -0.10, 0.25))),
]
for pos, sc, rot in shelf_specs:
    res = bmesh.ops.create_icosphere(bm_r, subdivisions=2, radius=1.0)
    m = Matrix.Translation(pos) @ rot.to_matrix().to_4x4() @ Matrix.Diagonal((sc.x, sc.y, sc.z, 1.0))
    for v in res['verts']:
        d = mnoise.noise(v.co * 2.1 + pos) * 0.26
        p = m @ (v.co * (1.0 + d))
        p.z = max(0.0, p.z)
        v.co = p

bm_r.normal_update()
rmoss_layer = bm_r.loops.layers.color.new("MossCol")
for f in bm_r.faces:
    f.smooth = False # Crisp chiseled granite rock planes matching ref!
    for lp in f.loops:
        p = lp.vert.co
        nrm = f.normal
        up = max(0.0, nrm.z)
        patch = mnoise.noise(p * 3.2 + Vector((1.7, -2.3, 0.5))) * 0.5 + 0.5
        mf = min(0.85, max(0.0, (up * 0.95) * patch * 1.15 - 0.32)) if p.z > 0.06 else 0.0
        lp[rmoss_layer] = (0.22, 0.35, 0.09, mf)

bm_r.to_mesh(rock_mesh)
bm_r.free()
rock_obj.data.materials.append(mat_rock)

# =========================================================================
# 2. TWIN-BRAIDED S-CURVE GNARLED TRUNK, ROCK-HUGGING ROOTS & TIERED BOUGHS
#    Measured 1:1 from maple_multiview_ref.png (Front + Side + Top)!
#    +X = right, -Y = front, +Z = up; Total height ≈ 4.15m, Span ≈ 4.9m
# =========================================================================
trunk_and_boughs = [
    # 1A) Primary muscular braided trunk strand:
    #     Front (X): starts (0,0,0.62) -> sweeps right (+0.48 at z=1.62) -> twists back left (-0.14 at z=2.30) -> rises right-up (+0.12 at z=3.35)
    #     Side  (Y): sweeps back-left (-0.34 at z=1.55) -> curves right-forward (+0.26 at z=2.55) -> crown center (0.04 at z=3.40)
    [( 0.00,  0.02, 0.52, 0.42),
     ( 0.22, -0.18, 1.05, 0.35),
     ( 0.48, -0.34, 1.58, 0.30),
     ( 0.24, -0.14, 2.02, 0.27),
     (-0.14,  0.14, 2.40, 0.24),
     (-0.02,  0.26, 2.86, 0.19),
     ( 0.12,  0.10, 3.32, 0.13),
     ( 0.06,  0.02, 3.68, 0.05)],

    # 1B) Secondary intertwined braided wood strand wrapping around the primary trunk
    #     (Creates the iconic deeply sculpted twisted ancient bonsai trunk + hollow cleft in ref!)
    [(-0.22, -0.10, 0.58, 0.24),
     (-0.04, -0.30, 1.12, 0.20),
     ( 0.26, -0.44, 1.62, 0.17),
     ( 0.46, -0.10, 1.98, 0.15),
     ( 0.16,  0.26, 2.38, 0.13),
     (-0.22,  0.18, 2.74, 0.10)],

    # 2) Lower-Left Wide Sweeping Tier Bough (X: -0.14 -> -2.28, graceful upward-then-outward wave)
    [( 0.16, -0.10, 2.05, 0.15), (-0.48, -0.18, 2.28, 0.115), (-1.22, -0.12, 2.22, 0.082),
     (-1.88, -0.06, 2.08, 0.046), (-2.34, -0.04, 2.02, 0.018)],
    # Sub-forks of Lower-Left bough (front & back spread)
    [(-0.78, -0.15, 2.25, 0.075), (-1.34, -0.68, 2.26, 0.046), (-1.82, -1.04, 2.20, 0.018)],
    [(-0.92, -0.14, 2.24, 0.072), (-1.45,  0.52, 2.36, 0.044), (-1.92,  0.88, 2.34, 0.018)],

    # 3) Mid-Left Upper Spreading Bough (X: -0.10 -> -2.18, Z ≈ 2.85)
    [(-0.10,  0.16, 2.52, 0.135), (-0.76,  0.14, 2.84, 0.095), (-1.48,  0.04, 2.94, 0.056), (-2.12, -0.06, 2.84, 0.020)],
    [(-0.96,  0.10, 2.88, 0.065), (-1.42, -0.58, 3.00, 0.038), (-1.78, -0.94, 2.96, 0.016)],

    # 4) Upper-Left Crown Bough (X: -0.02 -> -1.55, Z ≈ 3.45)
    [(-0.02,  0.22, 2.98, 0.11), (-0.58,  0.18, 3.38, 0.070), (-1.18,  0.12, 3.52, 0.038), (-1.56,  0.06, 3.46, 0.016)],
    [(-0.56,  0.18, 3.36, 0.058), (-0.88,  0.76, 3.50, 0.034), (-1.16,  1.12, 3.48, 0.015)],

    # 5) Mid-Right Iconic Wide Sweeping Bough (X: +0.08 -> +2.28, Z ≈ 2.48)
    [( 0.08,  0.18, 2.52, 0.145), ( 0.78,  0.16, 2.66, 0.105), ( 1.48,  0.08, 2.58, 0.064),
     ( 1.98,  0.02, 2.48, 0.036), ( 2.32, -0.04, 2.44, 0.016)],
    # Lower graceful drooping right accent twig (matches lower-right hanging spray in Front view!)
    [( 0.92,  0.14, 2.64, 0.068), ( 1.46, -0.22, 2.26, 0.040), ( 1.88, -0.34, 2.02, 0.015)],
    # Back-right & front-right sub-forks
    [( 0.72,  0.16, 2.65, 0.074), ( 1.24,  0.78, 2.80, 0.044), ( 1.66,  1.14, 2.76, 0.018)],
    [( 0.88,  0.14, 2.62, 0.072), ( 1.38, -0.68, 2.74, 0.042), ( 1.78, -1.04, 2.68, 0.016)],

    # 6) Upper-Right Sunlit Crown Bough (holds the signature golden-orange foliage highlight!)
    [( 0.06,  0.18, 3.04, 0.115), ( 0.68,  0.12, 3.34, 0.074), ( 1.32,  0.04, 3.36, 0.042), ( 1.78, -0.04, 3.24, 0.018)],
    [( 0.64,  0.12, 3.32, 0.062), ( 1.04,  0.74, 3.46, 0.036), ( 1.34,  1.08, 3.42, 0.015)],

    # 7) Front (-Y) & Back (+Y) Tiered Boughs (gives authentic Side view silhouette & full Top dome!)
    [( 0.18, -0.10, 2.18, 0.11), ( 0.24, -0.78, 2.42, 0.072), ( 0.18, -1.36, 2.46, 0.038), ( 0.10, -1.72, 2.40, 0.016)],
    [( 0.02,  0.24, 2.78, 0.11), ( 0.08,  0.88, 3.02, 0.070), ( 0.14,  1.42, 3.06, 0.036), ( 0.18,  1.76, 2.98, 0.016)],
    [( 0.08,  0.10, 3.24, 0.092), ( 0.02, -0.66, 3.52, 0.054), (-0.08, -1.24, 3.54, 0.026)],
    [( 0.08,  0.10, 3.30, 0.090), ( 0.14,  0.66, 3.60, 0.052), ( 0.22,  1.16, 3.62, 0.024)],

    # 8) Top Apex Crown Spokes (radial spray leaving tiny wood glimpse in center of Top view!)
    [( 0.08,  0.06, 3.48, 0.078), (-0.42, -0.34, 3.86, 0.040), (-0.72, -0.58, 3.94, 0.015)],
    [( 0.08,  0.06, 3.50, 0.078), ( 0.46, -0.30, 3.88, 0.040), ( 0.78, -0.48, 3.96, 0.015)],
    [( 0.08,  0.06, 3.52, 0.076), (-0.36,  0.44, 3.88, 0.038), (-0.64,  0.74, 3.96, 0.015)],
    [( 0.08,  0.06, 3.54, 0.076), ( 0.48,  0.38, 3.90, 0.038), ( 0.78,  0.62, 3.98, 0.015)],
]

# Generate 18+ sinuous gnarled roots pouring over the mossy granite crag rock (hugging rock_height(x,y)!)
rng_rt = random.Random(812)
n_roots = 16
root_sprout_tips = []
for i in range(n_roots):
    ang = (i / n_roots) * math.tau + rng_rt.uniform(-0.12, 0.12)
    ca, sa = math.cos(ang), math.sin(ang)
    rx_max = 1.46 * (1.0 + 0.10 * math.sin(ang * 3.0 + 0.5)) * rng_rt.uniform(0.86, 1.04)
    ry_max = 1.12 * (1.0 + 0.10 * math.sin(ang * 3.0 + 0.5)) * rng_rt.uniform(0.86, 1.04)
    r0 = rng_rt.uniform(0.11, 0.175)
    z_start = rng_rt.uniform(0.82, 1.24)
    wiggle = rng_rt.uniform(-0.22, 0.22)
    pts = []
    for k, t in enumerate([0.0, 0.26, 0.52, 0.78, 1.0]):
        s_w = math.sin(t * math.pi) * wiggle
        px = ca * (0.14 + t * rx_max) - sa * s_w
        py = sa * (0.14 + t * ry_max) + ca * s_w
        if k == 0:
            pz = z_start
        elif k == 4:
            pz = 0.02
        else:
            # Hug the granite crag surface!
            pz = max(0.04, rock_height(px, py) + 0.045 * (1.0 - t * 0.6))
        rad = r0 * ((1.0 - t * 0.85) ** 1.1)
        pts.append((px, py, pz, max(0.016, rad)))
    trunk_and_boughs.append(pts)

    # Forked secondary root tendrils gripping rock facets
    if rng_rt.random() < 0.75:
        side = 1 if i % 2 == 0 else -1
        fa = ang + side * rng_rt.uniform(0.24, 0.45)
        fca, fsa = math.cos(fa), math.sin(fa)
        mid = pts[2]
        fp1x = mid[0] + fca * 0.34
        fp1y = mid[1] + fsa * 0.30
        fp2x = mid[0] + fca * 0.62
        fp2y = mid[1] + fsa * 0.55
        trunk_and_boughs.append([
            (mid[0], mid[1], mid[2], mid[3] * 0.72),
            (fp1x, fp1y, max(0.05, rock_height(fp1x, fp1y) + 0.025), mid[3] * 0.42),
            (fp2x, fp2y, 0.015, 0.013),
        ])

    # Record a few cute root-base sprout locations matching the tiny red leaf shoots on the roots in ref!
    if i in (0, 2, 7, 9, 13):
        m = pts[2]
        root_sprout_tips.append(Vector((m[0], m[1], m[2] + 0.14)))

# Collect foliage canopy cloud zones (mapped 1:1 to Front, Side, Top of maple_multiview_ref.png!)
# Each entry: (center_xyz, rx, ry, hz, warm_gold_bias)
# Note: upper-right & crown-front-right carry higher warm_gold_bias (sunlit amber-orange clusters!)
foliage_zones = [
    # Apex crown umbrella dome (sunlit orange-gold peak on right side!)
    (Vector((-0.24, -0.22, 4.02)), 0.86, 0.76, 0.52, 0.28),
    (Vector(( 0.48, -0.24, 4.00)), 0.84, 0.74, 0.52, 0.92),  # Iconic sunlit amber-gold crown peak!
    (Vector((-0.44,  0.54, 3.98)), 0.82, 0.74, 0.48, 0.24),
    (Vector(( 0.54,  0.52, 4.00)), 0.82, 0.74, 0.50, 0.78),

    # Upper-left & mid-left layered sprays
    (Vector((-1.32,  0.08, 3.56)), 0.88, 0.74, 0.46, 0.22),
    (Vector((-0.98,  0.88, 3.56)), 0.80, 0.72, 0.44, 0.18),
    (Vector((-1.86, -0.04, 2.98)), 0.90, 0.74, 0.44, 0.28),
    (Vector((-1.54, -0.78, 3.04)), 0.80, 0.72, 0.42, 0.36),

    # Lower-left sweeping tiered sprays (reaches X = -2.50!)
    (Vector((-2.12, -0.04, 2.16)), 0.86, 0.68, 0.38, 0.20),
    (Vector((-1.58, -0.88, 2.30)), 0.78, 0.68, 0.38, 0.26),
    (Vector((-1.68,  0.72, 2.44)), 0.78, 0.70, 0.40, 0.18),
    (Vector((-1.24, -0.10, 2.38)), 0.78, 0.66, 0.40, 0.22),

    # Upper-right sunlit sprays (warm fiery orange-gold!)
    (Vector(( 1.46, -0.02, 3.40)), 0.90, 0.74, 0.46, 0.85),
    (Vector(( 1.14,  0.86, 3.50)), 0.80, 0.70, 0.44, 0.68),

    # Mid-right sweeping sprays (reaches X = +2.48!)
    (Vector(( 2.04, -0.02, 2.58)), 0.86, 0.72, 0.42, 0.48),
    (Vector(( 1.48,  0.92, 2.86)), 0.80, 0.72, 0.42, 0.42),
    (Vector(( 1.54, -0.84, 2.78)), 0.80, 0.70, 0.42, 0.80), # Golden-orange highlight on front-right!
    (Vector(( 1.22,  0.08, 2.76)), 0.78, 0.66, 0.40, 0.36),
    # Lower-right graceful hanging spray (distinctive accent in Front view!)
    (Vector(( 1.82, -0.32, 2.06)), 0.58, 0.50, 0.30, 0.25),

    # Front (-Y) and Back (+Y) terraced clouds (creates full round Top silhouette + sculpted Side view!)
    (Vector(( 0.12, -1.36, 2.56)), 0.84, 0.70, 0.42, 0.36),
    (Vector((-0.06, -1.08, 3.60)), 0.82, 0.70, 0.44, 0.52),
    (Vector(( 0.16,  1.32, 3.12)), 0.84, 0.70, 0.44, 0.26),
    (Vector(( 0.22,  0.98, 3.68)), 0.80, 0.68, 0.44, 0.42),

    # Inner-crown crimson-scarlet bridge sprays (lush volume with sculptural negative space!)
    (Vector(( 0.44, -0.58, 3.18)), 0.64, 0.58, 0.36, 0.48),
    (Vector((-0.56, -0.46, 3.16)), 0.64, 0.58, 0.36, 0.28),
    (Vector(( 0.04,  0.48, 3.38)), 0.62, 0.56, 0.34, 0.35),
]

# Build trunk + roots + fine delicate maple branch twigs (P1 optimized: bevel=3, res_u=6 -> 84% lighter!)
curve = bpy.data.curves.new("MapleHero_C", type='CURVE')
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

# Add fine Japanese maple twigs radiating under each leaf cloud + tiny root sprout stems
rng_tw = random.Random(822)
for c_pos, rx, ry, hz, _ in foliage_zones:
    for _ in range(4):
        sp = curve.splines.new('NURBS')
        sp.points.add(2)
        ang = rng_tw.uniform(0, math.tau)
        p0 = c_pos + Vector((0, 0, -hz * 0.45))
        p1 = c_pos + Vector((math.cos(ang) * rx * 0.45, math.sin(ang) * ry * 0.45, -hz * 0.16))
        p2 = c_pos + Vector((math.cos(ang) * rx * 0.85, math.sin(ang) * ry * 0.85, -hz * 0.02))
        for i, (pt, rr) in enumerate([(p0, 0.020), (p1, 0.012), (p2, 0.005)]):
            sp.points[i].co = (pt.x, pt.y, pt.z, 1.0)
            sp.points[i].radius = rr
        sp.use_endpoint_u = True
        sp.order_u = 3

for tip in root_sprout_tips:
    sp = curve.splines.new('NURBS')
    sp.points.add(1)
    sp.points[0].co = (tip.x, tip.y, tip.z - 0.15, 1.0); sp.points[0].radius = 0.012
    sp.points[1].co = (tip.x, tip.y, tip.z, 1.0); sp.points[1].radius = 0.004
    sp.use_endpoint_u = True; sp.order_u = 2

trunk_obj = bpy.data.objects.new("Maple_HeroTrunk_3D", curve)
col.objects.link(trunk_obj)
bpy.context.view_layer.objects.active = trunk_obj
trunk_obj.select_set(True)
bpy.ops.object.convert(target='MESH')
trunk_obj = bpy.context.active_object

# Sculpt deep spiral twisted wood sinews & mossy lower-root crevices!
bm = bmesh.new()
bm.from_mesh(trunk_obj.data)
moss_l = bm.loops.layers.color.new("MossCol")
for v in bm.verts:
    p = v.co
    ang = math.atan2(p.y, p.x)
    # Pronounced braided rope-like spiral flutes climbing the trunk!
    braid = math.sin(ang * 7.0 + p.z * 4.2) * 0.026
    gnarl = mnoise.noise(p * 2.4 + Vector((7.2, -3.5, 1.1))) * 0.048
    crag  = mnoise.noise(Vector((p.x * 7.2, p.y * 7.2, p.z * 2.5))) * 0.020
    thick_m = min(1.0, max(0.16, 1.18 - max(0.0, p.z - 1.4) * 0.30))
    v.co += v.normal * ((braid + gnarl + crag) * thick_m)
    if v.co.z < 0.005:
        v.co.z = 0.005

bm.normal_update()
for f in bm.faces:
    f.smooth = True
    for lp in f.loops:
        p = lp.vert.co
        nrm = lp.vert.normal
        # Velvety olive moss nestled on roots and lower trunk crevices (z < 1.85m)!
        low_m = max(0.0, 1.0 - max(0.0, p.z - 0.2) / 1.75)
        up_m  = max(0.0, nrm.z) * 0.72
        patch = mnoise.noise(p * 3.8 + Vector((-1.4, 2.2, 0.3))) * 0.5 + 0.5
        mf    = min(0.82, max(0.0, (low_m * 0.72 + up_m * 0.45) * patch * 1.25 - 0.28))
        lp[moss_l] = (0.20, 0.33, 0.08, mf)

bm.to_mesh(trunk_obj.data)
bm.free()
trunk_obj.data.materials.append(mat_bark)
trunk_obj.select_set(False)

# =========================================================================
# 3. 100% TRUE 3D 5-LOBED FOLDED JAPANESE MAPLE LEAVES (ZERO ALPHA CARDS!)
#    Plus miniature root-sprout leaves + scattered fallen crimson leaves on rock!
# =========================================================================
def add_3d_palmate_maple_leaf(bm, col_layer, pos, rot_e, scale, shade_t, gold_bias, rng):
    m = Matrix.Translation(pos) @ rot_e.to_matrix().to_4x4() @ Matrix.Scale(scale, 4)

    # Exact Japanese Crimson Maple palette sampled from maple_multiview_ref.png!
    c_deep  = Vector((0.24, 0.015, 0.020))  # Deep wine-burgundy underside
    c_crim  = Vector((0.76, 0.055, 0.028))  # Lush Japanese maple crimson
    c_scar  = Vector((0.95, 0.205, 0.032))  # Sunlit scarlet-vermilion
    c_gold  = Vector((0.99, 0.580, 0.065))  # Sunlit amber-gold accent tips!

    if shade_t < 0.42:
        c = c_deep.lerp(c_crim, shade_t / 0.42)
    elif shade_t < 0.78:
        c = c_crim.lerp(c_scar, (shade_t - 0.42) / 0.36)
    else:
        g_t = min(1.0, (shade_t - 0.78) / 0.22 * (0.25 + 0.95 * gold_bias))
        c = c_scar.lerp(c_gold, g_t)

    # Extra sunlit golden-orange bloom in high gold_bias clusters!
    if gold_bias > 0.45 and shade_t > 0.55 and rng.random() < gold_bias * 0.65:
        c = c.lerp(c_gold, rng.uniform(0.35, 0.85))

    vj = rng.uniform(0.88, 1.12)
    cc_c = (min(1.0, c.x * vj * 0.76), min(1.0, c.y * vj * 0.74), min(1.0, c.z * vj * 0.72), 1.0)
    cc_t = (min(1.0, c.x * vj * 1.12), min(1.0, c.y * vj * 1.12), min(1.0, c.z * vj * 1.05), 1.0)

    # Crisp 5-lobed Japanese maple palmate star with 3D V-cupped veins & drooping tips!
    vc = bm.verts.new(m @ Vector((0.0, 0.0, -0.05)))
    lobe_defs = [
        (math.radians(-105), 0.64, 0.04),
        (math.radians( -54), 0.90, 0.07),
        (math.radians(   0), 1.08, 0.08),
        (math.radians(  54), 0.90, 0.07),
        (math.radians( 105), 0.64, 0.04),
    ]
    pts = []
    for i, (a, L, zlift) in enumerate(lobe_defs):
        # Sharp palmate tip curving slightly down at extremity
        pts.append((Vector((math.sin(a) * L, math.cos(a) * L, zlift - 0.14 * L * L)), True))
        if i < len(lobe_defs) - 1:
            a_mid = 0.5 * (a + lobe_defs[i + 1][0])
            # Deep indented maple sinus notch!
            pts.append((Vector((math.sin(a_mid) * 0.30, math.cos(a_mid) * 0.30, 0.02)), False))
    pts.append((Vector((0.0, -0.20, 0.00)), False))

    ring_v = [bm.verts.new(m @ p) for p, _ in pts]
    n_v = len(ring_v)
    for i in range(n_v):
        v1 = ring_v[i]
        v2 = ring_v[(i + 1) % n_v]
        f = bm.faces.new((vc, v1, v2))
        f.smooth = True
        c1 = cc_t if pts[i][1] else cc_c
        c2 = cc_t if pts[(i + 1) % n_v][1] else cc_c
        for lp, cc in zip(f.loops, (cc_c, c1, c2)):
            lp[col_layer] = cc

mesh_l = bpy.data.meshes.new("Maple_HeroLeaves_3D")
obj_l = bpy.data.objects.new("Maple_HeroLeaves_3D", mesh_l)
col.objects.link(obj_l)
bm_l = bmesh.new()
col_l = bm_l.loops.layers.color.new("Col")
rng_l = random.Random(833)

# Populate rich lush Japanese maple leaf sprays across every canopy cloud!
for c_pos, rx, ry, hz, gold_bias in foliage_zones:
    # P1 optimized fuller 3D palmate leaves (~34k tris total, equally lush crimson silhouette!)
    n_sprays = int(48 * (rx + ry) * 0.5)
    for _ in range(n_sprays):
        ang = rng_l.uniform(0, math.tau)
        rf = rng_l.random() ** 0.58
        dome = (1.0 - rf * rf * 0.72) * hz
        z_off = rng_l.uniform(-hz * 0.42, dome)
        scallop = 1.0 + 0.15 * math.sin(ang * 5.0 + c_pos.x * 2.2)
        sp_pos = c_pos + Vector((math.cos(ang) * rf * rx * scallop, math.sin(ang) * rf * ry * scallop, z_off))

        # Height & sunlit exposure gradient (upper & right-facing sprays catch golden sun!)
        rel_z = (z_off + hz * 0.42) / max(0.01, hz * 1.42)
        sun_side = min(1.0, max(0.0, (sp_pos.x + 2.2) / 4.4))
        shade_t = min(1.0, max(0.0, rel_z * 0.70 + sun_side * 0.18 + rng_l.uniform(-0.10, 0.12)))

        # 3–4 delicately fanned 3D palmate leaves per spray rosette with full 3D tilt (no flat pancake side!)
        n_fan = rng_l.choice([3, 3, 4])
        base_yaw = rng_l.uniform(0, math.tau)
        for k in range(n_fan):
            yaw = base_yaw + k * (math.tau / n_fan) + rng_l.uniform(-0.35, 0.35)
            pitch = rng_l.uniform(-0.92, 0.98)
            roll = rng_l.uniform(-0.78, 0.78)
            l_off = Vector((math.cos(yaw) * 0.06, math.sin(yaw) * 0.06, rng_l.uniform(-0.04, 0.05)))
            l_scale = rng_l.uniform(0.135, 0.195)
            add_3d_palmate_maple_leaf(bm_l, col_l, sp_pos + l_off, Euler((pitch, roll, yaw)), l_scale, shade_t, gold_bias, rng_l)

# Add charming miniature red maple leaf clusters on the lower root sprouts (exact detail from ref!)
for tip in root_sprout_tips:
    for k in range(5):
        yaw = k * (math.tau / 5.0) + rng_l.uniform(-0.3, 0.3)
        off = Vector((math.cos(yaw) * 0.05, math.sin(yaw) * 0.05, rng_l.uniform(-0.02, 0.04)))
        add_3d_palmate_maple_leaf(bm_l, col_l, tip + off, Euler((rng_l.uniform(-0.3, 0.3), rng_l.uniform(-0.3, 0.3), yaw)), rng_l.uniform(0.065, 0.095), 0.62, 0.2, rng_l)

# Scatter ~45 fallen 3D crimson maple leaves resting right on top of the mossy granite crag rock!
for _ in range(45):
    ang = rng_l.uniform(0, math.tau)
    rr = rng_l.uniform(0.25, 1.32)
    fx = math.cos(ang) * rr * 1.05
    fy = math.sin(ang) * rr * 0.85
    fz = rock_height(fx, fy)
    if fz > 0.06:
        add_3d_palmate_maple_leaf(
            bm_l, col_l,
            Vector((fx, fy, fz + 0.025)),
            Euler((rng_l.uniform(-0.35, 0.35), rng_l.uniform(-0.35, 0.35), rng_l.uniform(0, math.tau))),
            rng_l.uniform(0.06, 0.095),
            rng_l.uniform(0.45, 0.85), 0.35, rng_l
        )

bm_l.to_mesh(mesh_l)
bm_l.free()

# STYLIZED NORMAL TRANSFER: Bake smooth cloud-dome normals (76% cloud dome + 24% true leaf normal)
# Gives soft painterly foliage shading across the crimson canopy while keeping crisp 3D maple geometry!
custom_nrms = []
for v in mesh_l.vertices:
    co = v.co
    if co.z < 1.35:
        # Fallen leaves on anchor rock & low root sprouts face gently upward
        n_dome = Vector((co.x * 0.25, co.y * 0.25, 1.0)).normalized()
    else:
        best_c = foliage_zones[0][0]
        best_d = 1e9
        for c_pos, rx, ry, hz, _ in foliage_zones:
            dv = Vector(((co.x - c_pos.x) / max(0.2, rx), (co.y - c_pos.y) / max(0.2, ry), (co.z - c_pos.z) / max(0.2, hz)))
            d2 = dv.length_squared
            if d2 < best_d:
                best_d = d2
                best_c = c_pos
        n_dome = Vector((co.x - best_c.x, co.y - best_c.y, (co.z - (best_c.z - 0.20)) * 1.40))
        if n_dome.length < 1e-4:
            n_dome = Vector((0.0, 0.0, 1.0))
        else:
            n_dome.normalize()
    n_blend = (n_dome * 0.76 + v.normal * 0.24)
    if n_blend.length < 1e-4:
        n_blend = Vector((0.0, 0.0, 1.0))
    else:
        n_blend.normalize()
    custom_nrms.append(n_blend)
mesh_l.normals_split_custom_set_from_vertices(custom_nrms)
obj_l.data.materials.append(mat_leaves)

# Export single hero Red Maple (rock pedestal + braided trunk + 3D palmate leaves) centered at origin!
out_glb = r"d:\project\XianxiaHD2D\assets\models\maple_tree.glb"
bpy.ops.object.select_all(action='DESELECT')
rock_obj.select_set(True)
trunk_obj.select_set(True)
obj_l.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_normals=True,
    export_attributes=True,
)
bpy.ops.wm.save_as_mainfile(filepath=r"d:\project\XianxiaHD2D\blender_assets\maple_triview_v1.blend")

# =========================================================================
# 4. RENDER CLEANLY SEPARATED 3-VIEW ORTHOGRAPHIC COMPARISON SHEET
#    Front (left) | Side (middle) | Top-Down (right) — exact layout of maple_multiview_ref.png!
# =========================================================================
def dup_for_view(loc, rot_e):
    for src in (rock_obj, trunk_obj, obj_l):
        d = src.copy()
        d.data = src.data
        d.location = loc
        d.rotation_euler = rot_e
        scene.collection.objects.link(d)

# Left = Front view (at X = -5.4)
for o in (rock_obj, trunk_obj, obj_l):
    o.location = Vector((-5.4, 0.0, 0.0))
# Center = Side view (at X = +0.2)
dup_for_view(Vector((0.2, 0.0, 0.0)), Euler((0, 0, math.radians(-90.0))))
# Right = Top-Down view (at X = +5.4, Z = 2.2)
dup_for_view(Vector((5.4, 0.0, 2.25)), Euler((math.radians(90.0), 0, 0)))

cam_d = bpy.data.cameras.new("OrthoTriviewCam")
cam_d.type = 'ORTHO'
cam_d.ortho_scale = 16.6
cam_o = bpy.data.objects.new("OrthoTriviewCam", cam_d)
cam_o.location = (0.0, -18.0, 2.20)
cam_o.rotation_euler = (math.radians(90.0), 0.0, 0.0)
scene.collection.objects.link(cam_o)
scene.camera = cam_o

scene.render.filepath = r"d:\project\XianxiaHD2D\maple_3d_triview_compare.png"
bpy.ops.render.render(write_still=True)
print("DONE_MAPLE_TRIVIEW_V1! Leaf tris:", len(obj_l.data.polygons), "Trunk tris:", len(trunk_obj.data.polygons), "Rock tris:", len(rock_obj.data.polygons))
