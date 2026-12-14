import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix, Euler

sys.path.insert(0, r"d:\project\XianxiaHD2D\.agents\skills\capybala-bpy\assets")
import shape_lib as S

# Clean factory scene (safe in headless Blender!)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 1440
scene.render.resolution_y = 960
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'

world = bpy.data.worlds.new("PavilionStudioWorld")
scene.world = world
world.use_nodes = True
wn, wl = world.node_tree.nodes, world.node_tree.links
wn.clear()
ow = wn.new('ShaderNodeOutputWorld')
bg = wn.new('ShaderNodeBackground')
sky = wn.new('ShaderNodeTexSky')
sky.sky_type = 'MULTIPLE_SCATTERING'
sky.sun_elevation = math.radians(16)
sky.sun_rotation = math.radians(130)
bg.inputs['Strength'].default_value = 0.22
wl.new(sky.outputs['Color'], bg.inputs['Color'])
wl.new(bg.outputs['Background'], ow.inputs['Surface'])

sun_d = bpy.data.lights.new("DawnSun", type='SUN')
sun_d.energy = 2.8
sun_d.color = (1.0, 0.88, 0.72)
sun_d.angle = math.radians(2.0)
sun_o = bpy.data.objects.new("DawnSun", sun_d)
sun_o.rotation_euler = (math.radians(56), math.radians(14), math.radians(-42))
scene.collection.objects.link(sun_o)

fill_d = bpy.data.lights.new("SkyFill", type='AREA')
fill_d.energy = 75.0
fill_d.size = 12.0
fill_d.color = (0.60, 0.84, 0.94)
fill_o = bpy.data.objects.new("SkyFill", fill_d)
fill_o.location = (-9.0, 8.0, 7.0)
fill_o.rotation_euler = (math.radians(58), 0, math.radians(-135))
scene.collection.objects.link(fill_o)

col = bpy.data.collections.new("Hero_ImmortalPavilion")
scene.collection.children.link(col)

def link_to_col(obj):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj

def make_weathered_stone(name, base_col=(0.24, 0.27, 0.28), moss_amt=0.38):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    n.clear()
    out = n.new('ShaderNodeOutputMaterial')
    bsdf = n.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value = 0.86

    tc = n.new('ShaderNodeTexCoord')
    n1 = n.new('ShaderNodeTexNoise')
    n1.inputs['Scale'].default_value = 5.5
    n1.inputs['Detail'].default_value = 12.0
    n1.inputs['Roughness'].default_value = 0.72
    l.new(tc.outputs['Object'], n1.inputs['Vector'])

    sr = n.new('ShaderNodeValToRGB')
    sr.color_ramp.elements[0].position = 0.2
    sr.color_ramp.elements[0].color = (base_col[0]*0.55, base_col[1]*0.55, base_col[2]*0.55, 1.0)
    sr.color_ramp.elements[1].position = 0.8
    sr.color_ramp.elements[1].color = (base_col[0]*1.18, base_col[1]*1.18, base_col[2]*1.12, 1.0)
    l.new(n1.outputs['Fac'], sr.inputs['Fac'])

    geom = n.new('ShaderNodeNewGeometry')
    sep = n.new('ShaderNodeSeparateXYZ')
    l.new(geom.outputs['Normal'], sep.inputs['Vector'])
    mm = n.new('ShaderNodeMath')
    mm.operation = 'MULTIPLY'
    l.new(sep.outputs['Z'], mm.inputs[0])
    l.new(n1.outputs['Fac'], mm.inputs[1])
    mr = n.new('ShaderNodeValToRGB')
    mr.color_ramp.elements[0].position = 0.38
    mr.color_ramp.elements[0].color = (0, 0, 0, 1)
    mr.color_ramp.elements[1].position = 0.62
    mr.color_ramp.elements[1].color = (moss_amt, moss_amt, moss_amt, 1)
    l.new(mm.outputs['Value'], mr.inputs['Fac'])

    mix_m = n.new('ShaderNodeMix')
    mix_m.data_type = 'RGBA'
    mix_m.inputs['B'].default_value = (0.06, 0.16, 0.06, 1.0)
    l.new(mr.outputs['Color'], mix_m.inputs['Factor'])
    l.new(sr.outputs['Color'], mix_m.inputs['A'])

    ao = n.new('ShaderNodeAmbientOcclusion')
    ao.inputs['Distance'].default_value = 0.45
    mix_ao = n.new('ShaderNodeMix')
    mix_ao.data_type = 'RGBA'
    mix_ao.blend_type = 'MULTIPLY'
    mix_ao.inputs['Factor'].default_value = 0.55
    l.new(mix_m.outputs['Result'], mix_ao.inputs['A'])
    l.new(ao.outputs['Color'], mix_ao.inputs['B'])

    bump = n.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.65
    bump.inputs['Distance'].default_value = 0.03
    l.new(n1.outputs['Fac'], bump.inputs['Height'])

    l.new(mix_ao.outputs['Result'], bsdf.inputs['Base Color'])
    l.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    l.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    return mat

def make_aged_wood(name, col_dark, col_light, rough=0.62):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    n.clear()
    out = n.new('ShaderNodeOutputMaterial')
    bsdf = n.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value = rough

    tc = n.new('ShaderNodeTexCoord')
    mp = n.new('ShaderNodeMapping')
    mp.inputs['Scale'].default_value = (6.0, 6.0, 1.5)
    l.new(tc.outputs['Object'], mp.inputs['Vector'])

    nw = n.new('ShaderNodeTexNoise')
    nw.inputs['Scale'].default_value = 8.0
    nw.inputs['Detail'].default_value = 10.0
    nw.inputs['Distortion'].default_value = 1.6
    l.new(mp.outputs['Vector'], nw.inputs['Vector'])

    r = n.new('ShaderNodeValToRGB')
    r.color_ramp.elements[0].position = 0.25
    r.color_ramp.elements[0].color = (*col_dark, 1.0)
    r.color_ramp.elements[1].position = 0.78
    r.color_ramp.elements[1].color = (*col_light, 1.0)
    l.new(nw.outputs['Fac'], r.inputs['Fac'])

    ao = n.new('ShaderNodeAmbientOcclusion')
    ao.inputs['Distance'].default_value = 0.35
    mix_ao = n.new('ShaderNodeMix')
    mix_ao.data_type = 'RGBA'
    mix_ao.blend_type = 'MULTIPLY'
    mix_ao.inputs['Factor'].default_value = 0.45
    l.new(r.outputs['Color'], mix_ao.inputs['A'])
    l.new(ao.outputs['Color'], mix_ao.inputs['B'])

    bump = n.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.35
    bump.inputs['Distance'].default_value = 0.015
    l.new(nw.outputs['Fac'], bump.inputs['Height'])

    l.new(mix_ao.outputs['Result'], bsdf.inputs['Base Color'])
    l.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    l.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    return mat

def make_glazed_roof_tile(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    n.clear()
    out = n.new('ShaderNodeOutputMaterial')
    bsdf = n.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value = 0.48
    if 'Coat Weight' in bsdf.inputs:
        bsdf.inputs['Coat Weight'].default_value = 0.22

    tc = n.new('ShaderNodeTexCoord')
    n1 = n.new('ShaderNodeTexNoise')
    n1.inputs['Scale'].default_value = 3.2
    n1.inputs['Detail'].default_value = 10.0
    n1.inputs['Roughness'].default_value = 0.65
    l.new(tc.outputs['Object'], n1.inputs['Vector'])

    r = n.new('ShaderNodeValToRGB')
    r.color_ramp.elements[0].position = 0.28
    r.color_ramp.elements[0].color = (0.04, 0.09, 0.10, 1.0)
    r.color_ramp.elements[1].position = 0.78
    r.color_ramp.elements[1].color = (0.11, 0.19, 0.18, 1.0)
    l.new(n1.outputs['Fac'], r.inputs['Fac'])

    mr = n.new('ShaderNodeValToRGB')
    mr.color_ramp.elements[0].position = 0.62
    mr.color_ramp.elements[0].color = (0, 0, 0, 1)
    mr.color_ramp.elements[1].position = 0.78
    mr.color_ramp.elements[1].color = (0.65, 0.65, 0.65, 1)
    l.new(n1.outputs['Fac'], mr.inputs['Fac'])

    mix_m = n.new('ShaderNodeMix')
    mix_m.data_type = 'RGBA'
    mix_m.inputs['B'].default_value = (0.08, 0.18, 0.06, 1.0)
    l.new(mr.outputs['Color'], mix_m.inputs['Factor'])
    l.new(r.outputs['Color'], mix_m.inputs['A'])

    bump = n.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.35
    bump.inputs['Distance'].default_value = 0.02
    l.new(n1.outputs['Fac'], bump.inputs['Height'])

    l.new(mix_m.outputs['Result'], bsdf.inputs['Base Color'])
    l.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    l.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    return mat

def make_antique_gold(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (0.86, 0.64, 0.22, 1.0)
    bsdf.inputs['Metallic'].default_value = 0.92
    bsdf.inputs['Roughness'].default_value = 0.30
    return mat

def make_lantern_paper(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (1.0, 0.56, 0.14, 1.0)
    bsdf.inputs['Roughness'].default_value = 0.65
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = (1.0, 0.48, 0.10, 1.0)
        bsdf.inputs['Emission Strength'].default_value = 3.2
    return mat

mat_stone     = make_weathered_stone("Mat_PavilionStone", (0.26, 0.29, 0.30), 0.42)
mat_stone_dk  = make_weathered_stone("Mat_PavilionStoneDark", (0.16, 0.19, 0.21), 0.30)
mat_vermilion = make_aged_wood("Mat_VermilionWood", (0.20, 0.045, 0.032), (0.44, 0.11, 0.075), 0.56)
mat_cedar     = make_aged_wood("Mat_DarkCedar", (0.06, 0.038, 0.025), (0.16, 0.10, 0.065), 0.72)
mat_tile      = make_glazed_roof_tile("Mat_GlazedRoofTile")
mat_ridge     = make_weathered_stone("Mat_RoofRidge", (0.18, 0.22, 0.20), 0.25)
mat_gold      = make_antique_gold("Mat_AntiqueGold")
mat_lantern   = make_lantern_paper("Mat_LanternPaper")

def add_beveled_oct_prism(name, radius, height, z_bot, mat, bevel_w=0.025):
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=radius, depth=height, location=(0, 0, z_bot + height * 0.5))
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler.z = math.pi / 8.0
    bpy.ops.object.transform_apply(rotation=True)
    bev = obj.modifiers.new("Bevel", type='BEVEL')
    bev.width = bevel_w
    bev.segments = 2
    obj.data.materials.append(mat)
    return link_to_col(obj)

def add_box(name, size, loc, rot=(0,0,0), mat=None, bevel_w=0.012):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    obj.rotation_euler = rot
    bpy.ops.object.transform_apply(scale=True)
    if bevel_w > 0:
        b = obj.modifiers.new("Bevel", type='BEVEL')
        b.width = bevel_w
        b.segments = 2
    if mat:
        obj.data.materials.append(mat)
    return link_to_col(obj)

# 1. Tiered Carved Octagonal Stone Base + Front Carved Steps
add_beveled_oct_prism("Base_LowerPlinth", 3.55, 0.42, 0.0, mat_stone_dk, 0.035)
add_beveled_oct_prism("Base_WaistCarving", 3.22, 0.26, 0.42, mat_stone, 0.025)
add_beveled_oct_prism("Base_UpperDeck",   3.38, 0.24, 0.68, mat_stone, 0.03)
DECK_Z = 0.92

for i in range(4):
    step_z = i * (DECK_Z / 4.0)
    step_y = -3.15 - (3 - i) * 0.36
    add_box(f"Stair_Step_{i}", (1.85, 0.44, DECK_Z / 4.0 + 0.04), (0.0, step_y, step_z + DECK_Z / 8.0), (0,0,0), mat_stone, 0.015)
for side in (-1.0, 1.0):
    add_box(f"Stair_Cheek_{'L' if side<0 else 'R'}", (0.24, 1.75, 0.56), (side * 1.02, -3.72, 0.46), (math.radians(-28), 0, 0), mat_stone_dk, 0.02)
    add_box(f"Stair_Newel_{'L' if side<0 else 'R'}", (0.28, 0.28, 0.72), (side * 1.02, -4.48, 0.36), (0,0,0), mat_stone, 0.02)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.14, location=(side * 1.02, -4.48, 0.78))
    cap = bpy.context.active_object
    cap.name = f"Stair_Cap_{'L' if side<0 else 'R'}"
    cap.data.materials.append(mat_stone)
    link_to_col(cap)

# 2. 8 Tapered Pillars + Stone Plinths + Dougong Brackets + Lattice Railings
PILLAR_R = 2.68
PILLAR_H = 3.15
EAVE1_Z  = DECK_Z + PILLAR_H

pillar_pts = []
for i in range(8):
    ang = (i + 0.5) * (math.tau / 8.0) - math.pi * 0.5
    px, py = math.cos(ang) * PILLAR_R, math.sin(ang) * PILLAR_R
    pillar_pts.append((px, py, ang))

    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.23, depth=0.22, location=(px, py, DECK_Z + 0.11))
    pl = bpy.context.active_object
    pl.name = f"PillarPlinth_{i}"
    pl.data.materials.append(mat_stone_dk)
    link_to_col(pl)

    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.155, radius2=0.132, depth=PILLAR_H, location=(px, py, DECK_Z + PILLAR_H * 0.5))
    pil = bpy.context.active_object
    pil.name = f"Pillar_{i}"
    bpy.ops.object.shade_smooth()
    pil.data.materials.append(mat_vermilion)
    link_to_col(pil)

    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.145, depth=0.09, location=(px, py, EAVE1_Z - 0.34))
    band = bpy.context.active_object
    band.name = f"PillarBand_{i}"
    band.data.materials.append(mat_gold)
    link_to_col(band)

    for tier, (dw, dd, dh, dz) in enumerate([
        (0.36, 0.36, 0.11, EAVE1_Z - 0.14),
        (0.54, 0.44, 0.10, EAVE1_Z - 0.04),
        (0.72, 0.54, 0.11, EAVE1_Z + 0.06),
    ]):
        add_box(f"Dougong_{i}_{tier}", (dw, dd, dh), (px, py, dz), (0, 0, ang), mat_cedar if tier != 1 else mat_vermilion, 0.01)

for i in range(8):
    x1, y1, _ = pillar_pts[i]
    x2, y2, _ = pillar_pts[(i + 1) % 8]
    mx, my = (x1 + x2) * 0.5, (y1 + y2) * 0.5
    edge_len = math.hypot(x2 - x1, y2 - y1)
    edge_ang = math.atan2(y2 - y1, x2 - x1)

    add_box(f"Beam_Top_{i}", (edge_len, 0.22, 0.24), (mx, my, EAVE1_Z - 0.14), (0, 0, edge_ang), mat_cedar, 0.012)
    add_box(f"Beam_Sub_{i}", (edge_len - 0.22, 0.14, 0.11), (mx, my, EAVE1_Z - 0.44), (0, 0, edge_ang), mat_vermilion, 0.008)
    for k in range(-2, 3):
        frac = k * 0.18
        sx = mx + math.cos(edge_ang) * (edge_len * frac)
        sy = my + math.sin(edge_ang) * (edge_len * frac)
        add_box(f"FriezeStrut_{i}_{k}", (0.06, 0.10, 0.24), (sx, sy, EAVE1_Z - 0.29), (0, 0, edge_ang), mat_gold if k == 0 else mat_cedar, 0.004)

    if my < -2.2 and abs(mx) < 0.6:
        continue

    add_box(f"Rail_Top_{i}", (edge_len - 0.16, 0.14, 0.08), (mx, my, DECK_Z + 0.86), (0, 0, edge_ang), mat_cedar, 0.008)
    add_box(f"Rail_Bot_{i}", (edge_len - 0.16, 0.14, 0.12), (mx, my, DECK_Z + 0.18), (0, 0, edge_ang), mat_stone, 0.008)
    n_bays = 4
    for b in range(n_bays + 1):
        t = (b / n_bays) - 0.5
        bx = mx + math.cos(edge_ang) * ((edge_len - 0.30) * t)
        by = my + math.sin(edge_ang) * ((edge_len - 0.30) * t)
        add_box(f"Baluster_{i}_{b}", (0.065, 0.065, 0.62), (bx, by, DECK_Z + 0.52), (0, 0, edge_ang), mat_vermilion, 0.005)
        if b < n_bays:
            tm = ((b + 0.5) / n_bays) - 0.5
            cx = mx + math.cos(edge_ang) * ((edge_len - 0.30) * tm)
            cy = my + math.sin(edge_ang) * ((edge_len - 0.30) * tm)
            for sgn in (-1, 1):
                rot_m = Euler((0, 0, edge_ang)).to_matrix() @ Euler((0, sgn * math.radians(38), 0)).to_matrix()
                add_box(f"LatticeX_{i}_{b}_{sgn}", (0.58, 0.04, 0.04), (cx, cy, DECK_Z + 0.52), rot_m.to_euler(), mat_cedar, 0.003)

# 3. Two-Tiered Flying-Eaves Octagonal Roofs with 3D Barrel Tiles & Upturned Corner Horns
def build_chinese_flying_roof(prefix, ridge_z, eave_r, rise, ridge_r_frac, eave_curl, corner_lift, tile_cols_per_face=10):
    sides = 8
    rot_off = math.pi / 8.0

    def rp(face, u, t):
        a = rot_off + 2.0 * math.pi * face / sides
        b = rot_off + 2.0 * math.pi * (face + 1) / sides
        rad = eave_r * (ridge_r_frac + (1.0 - ridge_r_frac) * t)
        xx = ((1.0 - u) * math.cos(a) + u * math.cos(b)) * rad
        yy = ((1.0 - u) * math.sin(a) + u * math.sin(b)) * rad
        zz = (ridge_z - rise) + rise * ((1.0 - t) ** 2.0) \
             + eave_curl * (t ** 7.0) \
             + corner_lift * (t ** 5.2) * (abs(2.0 * u - 1.0) ** 5.0)
        return Vector((xx, yy, zz))

    mesh = bpy.data.meshes.new(prefix + "_Shell")
    obj = bpy.data.objects.new(prefix + "_Shell", mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    u_steps, v_steps = 12, 10
    for f_idx in range(sides):
        grid = []
        for iv in range(v_steps + 1):
            t = iv / float(v_steps)
            row = []
            for iu in range(u_steps + 1):
                u = iu / float(u_steps)
                row.append(bm.verts.new(rp(f_idx, u, t)))
            grid.append(row)
        for iv in range(v_steps):
            for iu in range(u_steps):
                f = bm.faces.new((grid[iv][iu], grid[iv+1][iu], grid[iv+1][iu+1], grid[iv][iu+1]))
                f.smooth = True
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
    bm.to_mesh(mesh)
    bm.free()
    sol = obj.modifiers.new("Solidify", type='SOLIDIFY')
    sol.thickness = 0.14
    sol.offset = -1.0
    obj.data.materials.append(mat_tile)

    tile_curve = bpy.data.curves.new(prefix + "_TilesCurve", type='CURVE')
    tile_curve.dimensions = '3D'
    tile_curve.bevel_depth = 0.044
    tile_curve.bevel_resolution = 2
    tile_curve.use_fill_caps = True
    for f_idx in range(sides):
        for c in range(1, tile_cols_per_face):
            u = c / float(tile_cols_per_face)
            sp = tile_curve.splines.new('POLY')
            segs = 9
            sp.points.add(segs)
            for iv in range(segs + 1):
                t = iv / float(segs)
                p = rp(f_idx, u, t) + Vector((0, 0, 0.042))
                sp.points[iv].co = (p.x, p.y, p.z, 1.0)
                sp.points[iv].radius = 1.0
    tile_obj = bpy.data.objects.new(prefix + "_TileRibs", tile_curve)
    col.objects.link(tile_obj)
    bpy.context.view_layer.objects.active = tile_obj
    tile_obj.select_set(True)
    bpy.ops.object.convert(target='MESH')
    tile_obj = bpy.context.active_object
    tile_obj.data.materials.append(mat_tile)
    tile_obj.select_set(False)

    ridge_curve = bpy.data.curves.new(prefix + "_RidgesCurve", type='CURVE')
    ridge_curve.dimensions = '3D'
    ridge_curve.bevel_depth = 0.068
    ridge_curve.bevel_resolution = 3
    ridge_curve.use_fill_caps = True
    for f_idx in range(sides):
        sp = ridge_curve.splines.new('POLY')
        segs = 10
        sp.points.add(segs)
        for iv in range(segs + 1):
            t = iv / float(segs)
            p = rp(f_idx, 0.0, t) + Vector((0, 0, 0.065))
            sp.points[iv].co = (p.x, p.y, p.z, 1.0)
            sp.points[iv].radius = 0.85 + 0.25 * t
        # Subtle carved golden corner scroll tip (套兽) at exact eave corner
        p_end = rp(f_idx, 0.0, 1.0) + Vector((0, 0, 0.09))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=8, radius=0.075, location=p_end)
        orn = bpy.context.active_object
        orn.name = f"{prefix}_CornerOrn_{f_idx}"
        orn.scale = (0.9, 0.9, 1.35)
        orn.data.materials.append(mat_gold)
        link_to_col(orn)
    ridge_obj = bpy.data.objects.new(prefix + "_HipRidges", ridge_curve)
    col.objects.link(ridge_obj)
    bpy.context.view_layer.objects.active = ridge_obj
    ridge_obj.select_set(True)
    bpy.ops.object.convert(target='MESH')
    ridge_obj = bpy.context.active_object
    ridge_obj.data.materials.append(mat_ridge)
    ridge_obj.select_set(False)

    fascia_curve = bpy.data.curves.new(prefix + "_EaveTrimC", type='CURVE')
    fascia_curve.dimensions = '3D'
    fascia_curve.bevel_depth = 0.055
    fascia_curve.bevel_resolution = 2
    for f_idx in range(sides):
        sp = fascia_curve.splines.new('POLY')
        sp.points.add(8)
        for iu in range(9):
            p = rp(f_idx, iu / 8.0, 0.99) + Vector((0, 0, -0.06))
            sp.points[iu].co = (p.x, p.y, p.z, 1.0)
    f_obj = bpy.data.objects.new(prefix + "_GoldEaveTrim", fascia_curve)
    col.objects.link(f_obj)
    bpy.context.view_layer.objects.active = f_obj
    f_obj.select_set(True)
    bpy.ops.object.convert(target='MESH')
    f_obj = bpy.context.active_object
    f_obj.data.materials.append(mat_gold)
    f_obj.select_set(False)

build_chinese_flying_roof("Roof_Lower", 5.32, 4.18, 1.24, 0.48, 0.12, 0.38, 11)

add_beveled_oct_prism("Upper_DrumWall", 1.92, 0.95, 5.20, mat_vermilion, 0.02)
add_beveled_oct_prism("Upper_GoldTrim", 2.02, 0.12, 5.20, mat_cedar, 0.015)
for i in range(8):
    ang = i * (math.tau / 8.0) - math.pi * 0.5
    wx, wy = math.cos(ang) * 1.82, math.sin(ang) * 1.82
    wrot = (0, 0, ang + math.pi * 0.5)
    add_box(f"UpperWinFrame_{i}", (0.82, 0.14, 0.54), (wx, wy, 5.72), wrot, mat_cedar, 0.008)
    add_box(f"UpperWinPane_{i}",  (0.70, 0.155, 0.42), (wx, wy, 5.72), wrot, mat_lantern, 0.002)
    # Traditional Chinese window lattice mullions (棂格窗)
    add_box(f"UpperWinBarH_{i}",  (0.72, 0.175, 0.035), (wx, wy, 5.72), wrot, mat_cedar, 0.002)
    for ox in (-0.18, 0.0, 0.18):
        mx = wx + math.cos(ang + math.pi * 0.5) * ox
        my = wy + math.sin(ang + math.pi * 0.5) * ox
        add_box(f"UpperWinBarV_{i}_{ox:.2f}", (0.035, 0.175, 0.44), (mx, my, 5.72), wrot, mat_cedar, 0.002)

build_chinese_flying_roof("Roof_Upper", 7.95, 3.08, 1.82, 0.05, 0.10, 0.34, 9)

finial_pts = [
    (0.0, 7.82), (0.48, 7.86), (0.56, 7.98), (0.38, 8.10),
    (0.22, 8.18), (0.34, 8.36), (0.30, 8.54), (0.14, 8.64),
    (0.22, 8.80), (0.16, 8.96), (0.04, 9.18), (0.0, 9.35),
]
finial = S.lathe_profile("Roof_SpireFinial", finial_pts, segments=20, mat=mat_gold, center=(0, 0, 0))
link_to_col(finial)

# 4. Hanging Palace Lanterns + Interior Golden Armillary Sphere (浑天仪)
for i in range(0, 8, 2):
    ang = (i + 0.5) * (math.tau / 8.0) - math.pi * 0.5
    lx, ly = math.cos(ang) * 3.25, math.sin(ang) * 3.25
    lz = 3.55
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.015, depth=0.65, location=(lx, ly, lz + 0.48))
    link_to_col(bpy.context.active_object).data.materials.append(mat_gold)
    # Hexagonal glowing palace lantern body + dark wooden corner ribs
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.16, depth=0.42, location=(lx, ly, lz))
    lan = bpy.context.active_object
    lan.name = f"PalaceLantern_{i}"
    lan.data.materials.append(mat_lantern)
    link_to_col(lan)
    for k in range(6):
        ka = k * math.tau / 6.0
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.014, depth=0.43, location=(lx + math.cos(ka)*0.165, ly + math.sin(ka)*0.165, lz))
        link_to_col(bpy.context.active_object).data.materials.append(mat_cedar)
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.22, depth=0.06, location=(lx, ly, lz + 0.22))
    link_to_col(bpy.context.active_object).data.materials.append(mat_gold)
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.19, depth=0.05, location=(lx, ly, lz - 0.22))
    link_to_col(bpy.context.active_object).data.materials.append(mat_gold)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.05, radius2=0.01, depth=0.24, location=(lx, ly, lz - 0.36))
    link_to_col(bpy.context.active_object).data.materials.append(mat_vermilion)

    ld = bpy.data.lights.new(f"LanternLight_{i}", type='POINT')
    ld.energy = 110.0
    ld.color = (1.0, 0.68, 0.28)
    ld.shadow_soft_size = 0.25
    lo = bpy.data.objects.new(f"LanternLight_{i}", ld)
    lo.location = (lx, ly, lz)
    col.objects.link(lo)

add_beveled_oct_prism("Armillary_Pedestal", 0.68, 0.72, DECK_Z, mat_stone_dk, 0.02)
arm_z = DECK_Z + 1.52
for idx, (r_maj, r_min, rot_e) in enumerate([
    (0.68, 0.032, (0, 0, 0)),
    (0.64, 0.028, (math.radians(90), 0, 0)),
    (0.60, 0.026, (math.radians(90), 0, math.radians(60))),
    (0.56, 0.026, (math.radians(55), math.radians(25), math.radians(-30))),
    (0.42, 0.022, (math.radians(28), math.radians(-40), math.radians(15))),
]):
    bpy.ops.mesh.primitive_torus_add(major_radius=r_maj, minor_radius=r_min, major_segments=36, minor_segments=10, location=(0, 0, arm_z), rotation=rot_e)
    ring = bpy.context.active_object
    ring.name = f"ArmillaryRing_{idx}"
    bpy.ops.object.shade_smooth()
    ring.data.materials.append(mat_gold)
    link_to_col(ring)

bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.14, location=(0, 0, arm_z))
core = bpy.context.active_object
core.name = "ArmillaryCore"
bpy.ops.object.shade_smooth()
core.data.materials.append(mat_lantern)
link_to_col(core)

cl = bpy.data.lights.new("CenterAltarGlow", type='POINT')
cl.energy = 160.0
cl.color = (1.0, 0.76, 0.36)
cl.shadow_soft_size = 0.4
clo = bpy.data.objects.new("CenterAltarGlow", cl)
clo.location = (0, 0, arm_z)
col.objects.link(clo)

bpy.ops.mesh.primitive_plane_add(size=36, location=(0, 0, 0))
fl = bpy.context.active_object
fl.name = "Showcase_Floor"
fm = bpy.data.materials.new("Mat_Floor")
fm.use_nodes = True
fm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.04, 0.05, 0.055, 1.0)
fm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.92
fl.data.materials.append(fm)

cam_d = bpy.data.cameras.new("PavilionCam")
cam_d.lens = 38
cam_o = bpy.data.objects.new("PavilionCam", cam_d)
cam_o.location = (5.4, -14.8, 5.2)
cam_o.rotation_euler = (Vector((0, 0, 4.55)) - cam_o.location).to_track_quat('-Z', 'Y').to_euler()
scene.collection.objects.link(cam_o)
scene.camera = cam_o

os.makedirs(r"d:\project\XianxiaHD2D\blender_assets", exist_ok=True)
blend_path = r"d:\project\XianxiaHD2D\blender_assets\pavilion_hero_v1.blend"
bpy.ops.wm.save_as_mainfile(filepath=blend_path)

# Render crisp hero preview directly via EEVEE!
scene.render.filepath = r"d:\project\XianxiaHD2D\pavilion_hero_v1.png"
bpy.ops.render.render(write_still=True)

# Also export game-ready GLB directly into Godot assets/models!
os.makedirs(r"d:\project\XianxiaHD2D\assets\models", exist_ok=True)
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
bpy.ops.export_scene.gltf(filepath=r"d:\project\XianxiaHD2D\assets\models\pavilion_hero_v1.glb", use_selection=True, export_format='GLB')
print("DONE_PAVILION:", blend_path)
