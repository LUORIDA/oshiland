import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, Euler, noise as mnoise

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 1440
scene.render.resolution_y = 900
scene.view_settings.view_transform = 'AgX'

# Studio lighting for verification render
world = bpy.data.worlds.new("CliffWorld")
scene.world = world
world.use_nodes = True
wn, wl = world.node_tree.nodes, world.node_tree.links
wn.clear()
ow = wn.new('ShaderNodeOutputWorld')
bg = wn.new('ShaderNodeBackground')
sky = wn.new('ShaderNodeTexSky')
sky.sky_type = 'MULTIPLE_SCATTERING'
sky.sun_elevation = math.radians(18)
bg.inputs['Strength'].default_value = 0.30
wl.new(sky.outputs['Color'], bg.inputs['Color'])
wl.new(bg.outputs['Background'], ow.inputs['Surface'])

sun_d = bpy.data.lights.new("Sun", type='SUN')
sun_d.energy = 2.8
sun_d.color = (1.0, 0.88, 0.72)
sun_o = bpy.data.objects.new("Sun", sun_d)
sun_o.rotation_euler = (math.radians(52), math.radians(12), math.radians(-35))
scene.collection.objects.link(sun_o)

col = bpy.data.collections.new("Unified_CliffTerrace")
scene.collection.children.link(col)

def make_named_mat(name, color, rough=0.85):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Base Color'].default_value = (*color, 1.0)
    bsdf.inputs['Roughness'].default_value = rough
    return mat

# Distinct named materials (Godot binds our 4 distinct PBR texture suites by exact material name!)
mat_pavers = make_named_mat("Mat_CourtyardPavers", (0.48, 0.46, 0.42), 0.82)
mat_carved = make_named_mat("Mat_CarvedStone",     (0.62, 0.60, 0.56), 0.78)
mat_cliff  = make_named_mat("Mat_CliffRock",       (0.24, 0.25, 0.24), 0.92)
mat_moss   = make_named_mat("Mat_CliffMossCap",    (0.14, 0.28, 0.14), 0.92)

def link_obj(obj):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj

def add_beveled_box(name, size, loc, rot=(0,0,0), mat=None, bevel_w=0.025):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.rotation_euler = rot
    bpy.ops.object.transform_apply(scale=True)
    if bevel_w > 0:
        b = o.modifiers.new("Bevel", type='BEVEL')
        b.width = bevel_w
        b.segments = 2
    if mat:
        o.data.materials.append(mat)
    return link_obj(o)

# =========================================================================
# 1. SCULPTED STRATIFIED MOUNTAIN CLIFF CRAG MASS (Zero flat tofu-slice walls!)
#    Coordinate system: Blender (X, Y, Z) -> Godot (X, Z, -Y)!
#    So Blender +Y = Godot -Z (back/north), Blender -Y = Godot +Z (front/south)!
# =========================================================================
def build_jagged_cliff_column(name, loc, rx, ry, depth, seed, top_z=0.0, jagged_top=False):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    rng = random.Random(seed)

    # Multi-layered craggy stratified cliff spire tapering & stepping organically downward
    r_segs = 28
    z_segs = 18
    rings = []
    for iz in range(z_segs + 1):
        t = iz / float(z_segs) # 0 = bottom (-depth), 1 = top (top_z)
        z = top_z - depth * (1.0 - t)
        # Dramatic sheer vertical Huangshan rock buttress profile (widest near top/mid, slightly stepped shelves)
        step_ledge = math.sin(t * math.pi * 6.0) * 0.08 * (1.0 - t * 0.5)
        taper = (0.74 + 0.34 * (t ** 0.45)) + step_ledge
        ring = []
        for ir in range(r_segs):
            ang = ir * math.tau / r_segs
            ca, sa = math.cos(ang), math.sin(ang)
            # Angular faceted fracture noise (creates sharp vertical cliff ribs & rock strata!)
            n_rib = abs(mnoise.noise(Vector((ca * 2.4 + seed, sa * 2.4, t * 1.6))))
            n_strata = mnoise.noise(Vector((ca * 4.5, sa * 4.5, t * 8.5 + seed)))
            crag = 0.78 + n_rib * 0.42 + n_strata * 0.12
            if iz == z_segs and not jagged_top:
                # Keep top edge crisp to tuck right under stone terrace!
                crag = 0.90 + n_rib * 0.22
            px = ca * rx * taper * crag
            py = sa * ry * taper * crag
            pz = z
            if iz == z_segs and jagged_top:
                pz += (n_rib - 0.35) * 0.85
            # Smoothly recess cliff mass ONLY strictly beneath the unified upper mountain staircase corridor!
            # Unified centerline in Blender XY: P_TOP (-2.87, -4.17) -> P1_NORTH (-4.60, -12.08), u_b = (-0.2137, -0.9769)
            wx, wy = loc.x + px, loc.y + py
            rel_x, rel_y = wx - (-2.87), wy - (-4.17)
            s_along = rel_x * (-0.2137) + rel_y * (-0.9769)
            d_perp  = abs(rel_x * 0.9769 - rel_y * 0.2137)
            if s_along > -0.6 and s_along < 9.0 and d_perp < 3.6:
                # Smooth cosine falloff (ZERO razor-sharp triangular overhangs!)
                m_along = max(0.0, min(1.0, (s_along + 0.6) / 1.4))
                m_perp  = max(0.0, min(1.0, (3.6 - d_perp) / 1.6))
                m_smooth = (m_along * m_along * (3.0 - 2.0 * m_along)) * (m_perp * m_perp * (3.0 - 2.0 * m_perp))
                t_st = max(0.0, min(1.0, s_along / 8.10))
                stair_bed_z = -0.35 - t_st * 3.55
                if pz > stair_bed_z:
                    pz = pz + (stair_bed_z - pz) * m_smooth
            ring.append(bm.verts.new(Vector((px, py, pz))))
        rings.append(ring)

    for iz in range(z_segs):
        for ir in range(r_segs):
            nr = (ir + 1) % r_segs
            f = bm.faces.new((rings[iz][ir], rings[iz][nr], rings[iz+1][nr], rings[iz+1][ir]))
            f.smooth = False # Crisp faceted rock strata!

    # Cap top cleanly
    top_center = bm.verts.new(Vector((0, 0, top_z + (0.35 if jagged_top else 0.0))))
    for ir in range(r_segs):
        nr = (ir + 1) % r_segs
        f = bm.faces.new((top_center, rings[z_segs][ir], rings[z_segs][nr]))
        f.smooth = False

    bm.to_mesh(mesh)
    bm.free()
    obj.location = loc
    obj.data.materials.append(mat_cliff)
    return obj

# Primary sheer mountain massif supporting the Taiji Courtyard, Pavilion Terrace & Overlook Promontory!
# Built from 6 interlocking sculpted rocky crags so EVERY silhouette & underside is craggy mountain cliff!
build_jagged_cliff_column("Cliff_MainCore",       Vector((-1.4,  0.6, 0.0)), 8.2, 6.8, 26.0, 101, top_z=-0.56)
build_jagged_cliff_column("Cliff_PavilionSpire",  Vector((-7.1,  5.9, 0.0)), 5.0, 4.9, 27.0, 102, top_z= 0.72)
build_jagged_cliff_column("Cliff_OverlookPro",    Vector(( 6.8, -0.5, 0.0)), 4.2, 3.4, 24.0, 103, top_z=-0.55, jagged_top=False)
build_jagged_cliff_column("Cliff_FrontLeftSlope", Vector((-7.6, -2.8, 0.0)), 3.2, 2.4, 24.0, 104, top_z=-0.95, jagged_top=False)
build_jagged_cliff_column("Cliff_BackButtress",   Vector(( 1.8,  5.4, 0.0)), 4.4, 3.6, 25.0, 105, top_z=-0.65, jagged_top=True)
build_jagged_cliff_column("Cliff_RightPrecipice", Vector(( 4.8, -4.6, 0.0)), 4.2, 3.4, 24.0, 106, top_z=-0.65, jagged_top=True)

# Sculpted jagged cliff rim rock outcrops firmly anchored INTO the cliff mass (zero floating rocks!)
def add_anchored_boulder(name, loc, scale_vec, rot_z, seed):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    rng = random.Random(seed)
    planes = [(Vector((rng.uniform(-1,1), rng.uniform(-1,1), rng.uniform(-0.6,1.0))).normalized(), rng.uniform(0.45, 0.82)) for _ in range(12)]
    for v in bm.verts:
        p = v.co.copy()
        for nrm, d in planes:
            proj = p.dot(nrm)
            if proj > d:
                p -= nrm * (proj - d) * 0.85
        p += v.co.normalized() * (abs(mnoise.noise(p * 2.5 + Vector((seed, 0, 0)))) * 0.20)
        p.x *= scale_vec.x
        p.y *= scale_vec.y
        p.z *= scale_vec.z
        v.co = p
    bm.to_mesh(mesh)
    bm.free()
    obj.location = loc
    obj.rotation_euler.z = rot_z
    obj.data.materials.append(mat_cliff)
    return obj

# Anchor dramatic layered rock faces right along the cliff drop-offs (especially right overlook & front-left!)
anchored_crags = [
    (Vector(( 8.1, -0.8, -0.55)), Vector((1.7, 1.3, 1.35)), 0.3, 301),
    (Vector(( 7.2,  1.2, -0.65)), Vector((1.5, 1.2, 1.20)), 1.1, 302),
    (Vector(( 6.6, -2.5, -0.70)), Vector((1.6, 1.3, 1.35)), 2.2, 303),
    (Vector(( 3.8, -5.4, -0.60)), Vector((1.8, 1.3, 1.20)), 0.8, 304),
    (Vector(( 1.6, -5.8, -0.95)), Vector((1.4, 1.15, 1.15)), 1.7, 305),
    (Vector((-7.4, -2.0, -1.05)), Vector((1.6, 1.35, 1.20)), 0.4, 306),
    (Vector((-9.8,  2.2,  0.45)), Vector((1.9, 1.6, 1.50)), 2.4, 307),
    (Vector((-2.6,  5.8,  0.15)), Vector((1.7, 1.4, 1.25)), 1.2, 308),
]
for idx, (p, sv, rz, sd) in enumerate(anchored_crags):
    add_anchored_boulder(f"CliffEdgeCrag_{idx}", p, sv, rz, sd)

# =========================================================================
# 2. MAIN BLUESTONE TAIJI COURTYARD TERRACE (Z = 0.0) + OVERLOOK LEDGE
#    Clean rectangular/polygonal flagstone deck (NO clipping, clean curb trim!)
# =========================================================================
def build_polygon_slab(name, pts_2d, z_bot, z_top, mat):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    bm = bmesh.new()
    bot_v = [bm.verts.new(Vector((x, y, z_bot))) for x, y in pts_2d]
    top_v = [bm.verts.new(Vector((x, y, z_top))) for x, y in pts_2d]
    n = len(pts_2d)
    bm.faces.new(top_v)
    bm.faces.new(list(reversed(bot_v)))
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((bot_v[i], bot_v[ni], top_v[ni], top_v[i]))
    bm.to_mesh(mesh)
    bm.free()
    b = obj.modifiers.new("Bevel", type='BEVEL')
    b.width = 0.04
    b.segments = 2
    obj.data.materials.append(mat)
    return obj

# Broad organic stone terrace matching chatgpt_map_v1.png:
# Extends cleanly from pavilion base (-4.5, +4.0) across Taiji center (+0.3, -0.9) out to right cliff overlook (+7.8, -0.6)!
terrace_poly = [
    (-5.2, -3.8),  # Front-left by stairs
    ( 1.2, -5.2),  # Front-center edge
    ( 5.4, -3.2),  # Front-right balustrade corner
    ( 8.2, -1.6),  # Jutting cliff overlook south corner
    ( 8.4,  0.6),  # Jutting cliff overlook north corner
    ( 5.6,  1.8),  # Back-right balustrade corner
    ( 1.6,  4.4),  # Back-center cliff edge
    (-4.4,  4.6),  # Meets raised pavilion terrace
    (-6.6,  0.6),  # Left rocky flank
]
build_polygon_slab("TaijiCourtyard_Deck", terrace_poly, -0.55, 0.0, mat_pavers)

# =========================================================================
# 3. RAISED UPPER-LEFT PAVILION TERRACE (Z = +1.30) + EXACT ALIGNED CONNECTING STAIRS!
#    Pavilion sits at Blender (-6.8, +5.6, +1.30) -> Godot (-6.8, +1.30, -5.6), rotated +42° around Godot Y (= +42° around Blender Z!)
# =========================================================================
pav_cx, pav_cy = -6.8, 5.6
pav_z = 1.30
# Octagonal carved stone terrace right under the pavilion (radius = 4.55m)
# Top stops cleanly at Z = pav_z - 0.16 (1.14m) so it NEVER coplanar Z-fights with Pavilion_TerraceCoping (1.14..1.30m)!
bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.55, depth=1.52, location=(pav_cx, pav_cy, (pav_z - 0.16) - 0.76))
up_deck = bpy.context.active_object
up_deck.name = "Pavilion_RaisedTerrace"
up_deck.rotation_euler.z = math.radians(42.0 + 22.5)
bpy.ops.object.transform_apply(rotation=True)
b = up_deck.modifiers.new("Bevel", type='BEVEL')
b.width = 0.04; b.segments = 2
up_deck.data.materials.append(mat_carved)
link_obj(up_deck)

# Carved stone coping cap slab cleanly sitting on top (Z = 1.14..1.30, beveled top lip, ZERO coplanar overlap!)
bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.68, depth=0.16, location=(pav_cx, pav_cy, pav_z - 0.08))
up_lip = bpy.context.active_object
up_lip.name = "Pavilion_TerraceCoping"
up_lip.rotation_euler.z = math.radians(42.0 + 22.5)
bpy.ops.object.transform_apply(rotation=True)
b2 = up_lip.modifiers.new("Bevel", type='BEVEL')
b2.width = 0.025; b2.segments = 2
up_lip.data.materials.append(mat_carved)
link_obj(up_lip)

# ALIGNED CONNECTING STONE STAIRS descending straight from the pavilion's front entrance
# Pavilion front direction in Blender: local -Y rotated by +42° around Z = (+sin(42°), -cos(42°)) = (+0.6691, -0.7431)!
fwd_x, fwd_y = math.sin(math.radians(42.0)), -math.cos(math.radians(42.0))
side_x, side_y = math.cos(math.radians(42.0)), math.sin(math.radians(42.0))
stair_yaw = math.radians(42.0) # Matches pavilion exact front angle!

# 6 crisp wide carved stone steps descending cleanly from r=4.35 (Z=1.30) to r=6.35 (Z=0.0)
# Bottom step lands at (-6.8 + 6.35*0.669, 5.6 - 6.35*0.743) = (-2.55, +0.88) -> Godot (-2.55, 0.0, -0.88)
# Distance to Taiji center (Blender +0.3, -0.9) is sqrt(2.85^2 + 1.78^2) = 3.36m > Taiji radius 2.65m! ZERO CLIPPING!!
n_steps = 6
for i in range(n_steps):
    r_d = 4.45 + i * 0.38
    sz_top = pav_z * (1.0 - (i + 1) / float(n_steps + 0.5))
    sh = max(0.22, sz_top + 0.25)
    px = pav_cx + fwd_x * r_d
    py = pav_cy + fwd_y * r_d
    add_beveled_box(f"PavConnectStep_{i}", (2.65, 0.46, sh), (px, py, sz_top - sh * 0.5), (0, 0, stair_yaw), mat_carved, 0.015)

# Two clean sloped stone cheek walls (垂带) flanking the connecting stairs
for sgn in (-1.0, 1.0):
    mid_r = 5.35
    cx = pav_cx + fwd_x * mid_r + side_x * (sgn * 1.46)
    cy = pav_cy + fwd_y * mid_r + side_y * (sgn * 1.46)
    # Sloped stone cheek beam descending cleanly at +28° along stair_yaw
    rot_m = Euler((0, 0, stair_yaw)).to_matrix() @ Euler((math.radians(28.0), 0, 0)).to_matrix()
    add_beveled_box(f"PavStairCheek_{'L' if sgn<0 else 'R'}", (0.28, 2.55, 0.56), (cx, cy, 0.62), rot_m.to_euler(), mat_carved, 0.02)
    # Bottom carved newel post cleanly terminating each cheek rail
    bx = pav_cx + fwd_x * 6.52 + side_x * (sgn * 1.46)
    by = pav_cy + fwd_y * 6.52 + side_y * (sgn * 1.46)
    add_beveled_box(f"PavStairNewel_{'L' if sgn<0 else 'R'}", (0.34, 0.34, 0.85), (bx, by, 0.42), (0, 0, stair_yaw), mat_carved, 0.02)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.14, location=(bx, by, 0.92))
    cap = bpy.context.active_object
    cap.name = f"PavStairCap_{'L' if sgn<0 else 'R'}"
    cap.data.materials.append(mat_carved)
    link_obj(cap)

# =========================================================================
# 4. UNIFIED UPPER STAIRWAY NOW BUILT CONTINUOUSLY IN build_mountain_clearing.py
#    (Seamless 18-step unbroken flight + shared lotus balustrades from Taiji Courtyard!)
# =========================================================================

# =========================================================================
# 5. AUTHENTIC CARVED CHINESE STONE BALUSTRADES (望柱 + 寻杖 + 雕花栏板)
#    Placed cleanly ALONG the cliff edge — Rail_SouthEast joins S1_TOP_E (-1.17, -4.54) seamlessly!
# =========================================================================
def build_carved_balustrade_run(prefix, pts_2d, z_base=0.0, skip_last_post=False):
    for i in range(len(pts_2d)):
        x, y = pts_2d[i]
        if not (skip_last_post and i == len(pts_2d) - 1):
            # Carved square stone post (望柱) + lotus head cap
            add_beveled_box(f"{prefix}_Post_{i}", (0.30, 0.30, 1.05), (x, y, z_base + 0.525), (0, 0, 0), mat_carved, 0.018)
            add_beveled_box(f"{prefix}_PostBase_{i}", (0.38, 0.38, 0.14), (x, y, z_base + 0.07), (0, 0, 0), mat_carved, 0.015)
            add_beveled_box(f"{prefix}_PostNeck_{i}", (0.36, 0.36, 0.09), (x, y, z_base + 1.06), (0, 0, 0), mat_carved, 0.012)
            bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.13, location=(x, y, z_base + 1.19))
            bud = bpy.context.active_object
            bud.name = f"{prefix}_PostFinial_{i}"
            bud.scale = (1.0, 1.0, 1.25)
            bud.data.materials.append(mat_carved)
            link_obj(bud)

        if i < len(pts_2d) - 1:
            x2, y2 = pts_2d[i + 1]
            mx, my = (x + x2) * 0.5, (y + y2) * 0.5
            seg_len = math.hypot(x2 - x, y2 - y)
            ang = math.atan2(y2 - y, x2 - x)
            # Bottom stone curb (地栿) — extend slightly inside shared corner post so 0.000mm gap!
            add_beveled_box(f"{prefix}_Curb_{i}", (seg_len - 0.14, 0.26, 0.16), (mx, my, z_base + 0.08), (0, 0, ang), mat_carved, 0.012)
            # Recessed carved panel slab (栏板)
            add_beveled_box(f"{prefix}_Panel_{i}", (seg_len - 0.16, 0.12, 0.58), (mx, my, z_base + 0.45), (0, 0, ang), mat_carved, 0.010)
            # Raised central carved relief medallion frame on both sides of panel
            add_beveled_box(f"{prefix}_Relief_{i}", (seg_len * 0.58, 0.17, 0.34), (mx, my, z_base + 0.45), (0, 0, ang), mat_carved, 0.012)
            # Smooth overhanging top rail coping (寻杖)
            add_beveled_box(f"{prefix}_TopRail_{i}", (seg_len - 0.12, 0.28, 0.12), (mx, my, z_base + 0.80), (0, 0, ang), mat_carved, 0.015)

# Back-right cliff balustrade (runs cleanly from back-center around to overlook entrance!)
build_carved_balustrade_run("Rail_NorthEast", [
    (1.4,  4.1),
    (3.5,  2.9),
    (5.5,  1.6),
])
# Front-right cliff balustrade: connects SEAMLESSLY right into unified stair corner post S1_TOP_E (-1.17, -4.54)!
build_carved_balustrade_run("Rail_SouthEast", [
    (5.2,  -2.9),
    (3.2,  -3.9),
    (1.10, -4.96),
    (-1.17, -4.54),
], z_base=0.0, skip_last_post=True)

# Export unified cliff & architectural terrace GLB directly into Godot!
out_glb = r"d:\project\XianxiaHD2D\assets\models\cliff_terrace_base.glb"
bpy.ops.object.select_all(action='DESELECT')
for o in col.objects:
    if o.type == 'MESH':
        o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_apply=True,
    export_normals=True,
)

# Verification render
cam_d = bpy.data.cameras.new("CliffCam")
cam_d.lens = 34
cam_o = bpy.data.objects.new("CliffCam", cam_d)
cam_o.location = (2.5, -18.0, 7.2)
cam_o.rotation_euler = (Vector((-0.5, 0.5, 0.2)) - cam_o.location).to_track_quat('-Z', 'Y').to_euler()
scene.collection.objects.link(cam_o)
scene.camera = cam_o

bpy.ops.wm.save_as_mainfile(filepath=r"d:\project\XianxiaHD2D\blender_assets\cliff_terrace_base_v1.blend")
scene.render.filepath = r"d:\project\XianxiaHD2D\cliff_terrace_check.png"
bpy.ops.render.render(write_still=True)
print("DONE_CLIFF_TERRACE ->", out_glb)
