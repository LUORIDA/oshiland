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
            # Smoothly recess cliff mass ONLY strictly beneath the 0° straight-South upper mountain staircase corridor!
            # Unified centerline in Blender XY: P0 (1.40, -4.65) -> P1_NORTH (1.40, -12.75), u_b = (0.0, -1.0)
            wx, wy = loc.x + px, loc.y + py
            s_along = -4.65 - wy
            d_perp  = abs(wx - 1.40)
            if s_along > -0.6 and s_along < 9.0 and d_perp < 3.4:
                # Smooth cosine falloff (ZERO razor-sharp triangular overhangs!)
                m_along = max(0.0, min(1.0, (s_along + 0.6) / 1.4))
                m_perp  = max(0.0, min(1.0, (3.4 - d_perp) / 1.5))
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

# Primary sheer mountain massif supporting the 0° Orthogonal Wudang Taiji Courtyard & Raised Pavilion Terrace!
# Centered symmetrically on X = +1.40 (aligning straight South into Mountain Stairs & Town Archway!)
build_jagged_cliff_column("Cliff_MainCore",      Vector(( 1.40,  0.20, 0.0)), 9.4, 6.2, 26.0, 101, top_z=-0.56)
build_jagged_cliff_column("Cliff_PavilionSpire", Vector(( 1.40, 11.40, 0.0)), 6.2, 4.5, 27.0, 102, top_z= 0.68)
build_jagged_cliff_column("Cliff_WestButtress",  Vector((-6.60,  3.20, 0.0)), 4.4, 5.2, 25.0, 103, top_z=-0.55, jagged_top=False)
build_jagged_cliff_column("Cliff_EastButtress",  Vector(( 9.40,  3.20, 0.0)), 4.4, 5.2, 25.0, 104, top_z=-0.55, jagged_top=False)
build_jagged_cliff_column("Cliff_SouthWestCrag", Vector((-5.20, -4.60, 0.0)), 3.8, 3.0, 24.0, 105, top_z=-0.62, jagged_top=True)
build_jagged_cliff_column("Cliff_SouthEastCrag", Vector(( 8.00, -4.60, 0.0)), 3.8, 3.0, 24.0, 106, top_z=-0.62, jagged_top=True)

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

# Anchor dramatic layered rock faces symmetrically along the West, East, SW, SE & Pavilion shoulders!
anchored_crags = [
    (Vector((-7.40, -2.60, -0.58)), Vector((1.7, 1.4, 1.35)), 0.3, 301),
    (Vector((-7.60,  1.40, -0.55)), Vector((1.6, 1.3, 1.25)), 1.1, 302),
    (Vector((-6.60,  6.20, -0.10)), Vector((1.8, 1.5, 1.40)), 2.2, 303),
    (Vector((10.20, -2.60, -0.58)), Vector((1.7, 1.4, 1.35)), 0.8, 304),
    (Vector((10.40,  1.40, -0.55)), Vector((1.6, 1.3, 1.25)), 1.7, 305),
    (Vector(( 9.40,  6.20, -0.10)), Vector((1.8, 1.5, 1.40)), 0.4, 306),
    (Vector((-4.40, -5.60, -0.68)), Vector((1.6, 1.3, 1.25)), 2.4, 307),
    (Vector(( 7.20, -5.60, -0.68)), Vector((1.6, 1.3, 1.25)), 1.2, 308),
]
for idx, (p, sv, rz, sd) in enumerate(anchored_crags):
    add_anchored_boulder(f"CliffEdgeCrag_{idx}", p, sv, rz, sd)

# =========================================================================
# 2. SYMMETRICAL 0° ORTHOGONAL BLUESTONE TAIJI COURTYARD (Z = 0.0)
#    Strictly axis-aligned X in [-6.20, +9.00] (15.2m wide, center X=+1.40),
#    Blender Y in [-4.80, +5.20] (Godot Z in [-5.20, +4.80], 10.0m deep)!
#    -> Every flagstone course runs 100% horizontal (0°) with ZERO diagonal skew!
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

terrace_poly = [
    (-6.20, -4.80),  # South-West corner
    ( 9.00, -4.80),  # South-East corner
    ( 9.00,  5.20),  # North-East corner (meets Pavilion Terrace cleanly)
    (-6.20,  5.20),  # North-West corner
]
build_polygon_slab("TaijiCourtyard_Deck", terrace_poly, -0.55, 0.0, mat_pavers)

# =========================================================================
# 3. SYMMETRICAL 0° RAISED PAVILION TERRACE (Z = +1.30) + STRAIGHT-SOUTH STAIRS!
#    Pavilion sits at Blender (1.40, +10.50, +1.285) -> Godot (1.40, +1.285, -10.50), yaw = 0.0°!
#    Built-in pavilion steps descend straight South from Blender Y=+7.57..+5.88 (Godot Z=-7.57..-5.88)
#    leaving a generous 0.68m flat terrace landing before the 6-step imperial staircase!
# =========================================================================
pav_cx, pav_cy = 1.40, 10.50
pav_z = 1.30

# Orthogonal carved stone raised terrace base (X in [-3.80, +6.60], Blender Y in [+5.20, +15.20])
# Top stops cleanly at Z = pav_z - 0.16 (1.14m) -> ZERO coplanar Z-fight with Pavilion_TerraceCoping!
pav_base_poly = [
    (-3.76,  5.24),
    ( 6.56,  5.24),
    ( 6.56, 15.16),
    (-3.76, 15.16),
]
build_polygon_slab("Pavilion_RaisedTerrace", pav_base_poly, -0.35, pav_z - 0.16, mat_carved)

# Carved stone coping cap slab sitting cleanly on top (Z = 1.14..1.30m)
pav_cope_poly = [
    (-3.88,  5.12),
    ( 6.68,  5.12),
    ( 6.68, 15.28),
    (-3.88, 15.28),
]
build_polygon_slab("Pavilion_TerraceCoping", pav_cope_poly, pav_z - 0.16, pav_z, mat_carved)

# STRAIGHT-SOUTH (0°) IMPERIAL CONNECTING STAIRS (width 3.20m matching Mountain Stairs!)
# Descends cleanly from Terrace South edge Blender Y = +5.20 (Z = 1.30) -> Courtyard Blender Y = +2.92 (Z = 0.00)
# Godot Z = -5.20 -> -2.92! Bottom newels sit at Godot Z = -2.85, leaving 1.05m clear walkway to Taiji rim (Z = -1.80)!
n_steps = 6
step_run = 0.38
stair_w = 3.20
for i in range(n_steps):
    py = 5.20 - (i + 0.5) * step_run # Blender Y: +5.01 down to +3.11 (Godot Z: -5.01 to -3.11)
    sz_top = pav_z * (1.0 - (i + 1) / float(n_steps + 0.5))
    sh = max(0.24, sz_top + 0.25)
    add_beveled_box(f"PavConnectStep_{i}", (stair_w, step_run + 0.08, sh), (pav_cx, py, sz_top - sh * 0.5), (0, 0, 0), mat_carved, 0.015)

# Two clean 0° sloped stone cheek walls (垂带) + lotus newels at X = 1.40 ± 1.74 (-0.34, +3.14)!
for sgn in (-1.0, 1.0):
    cx = pav_cx + sgn * 1.74
    cy = 4.06 # midpoint of Blender Y = 5.20..2.92
    rot_m = Euler((math.radians(28.5), 0, 0)).to_matrix()
    add_beveled_box(f"PavStairCheek_{'L' if sgn<0 else 'R'}", (0.28, 2.66, 0.60), (cx, cy, 0.62), rot_m.to_euler(), mat_carved, 0.02)
    # Bottom carved newel post cleanly terminating each cheek rail at Blender Y = +2.85 (Godot Z = -2.85)
    by = 2.85
    add_beveled_box(f"PavStairNewel_{'L' if sgn<0 else 'R'}", (0.34, 0.34, 0.88), (cx, by, 0.44), (0, 0, 0), mat_carved, 0.02)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.14, location=(cx, by, 0.96))
    cap = bpy.context.active_object
    cap.name = f"PavStairCap_{'L' if sgn<0 else 'R'}"
    cap.data.materials.append(mat_carved)
    link_obj(cap)

# =========================================================================
# 4. UNIFIED STRAIGHT-SOUTH UPPER STAIRWAY NOW BUILT IN build_mountain_clearing.py
#    (Seamless 18-step 0° flight from P0=(1.40, 0, 4.65) -> Mid Platform -> Archway!)
# =========================================================================

# =========================================================================
# 5. SYMMETRICAL 0° / 90° CARVED WUDANG STONE BALUSTRADES (望柱 + 寻杖 + 雕花栏板)
#    Every run is strictly 0° East-West or 90° North-South -> ZERO diagonal sawtooth aliasing!
#    South-West & South-East rails join S1_TOP_W (-0.34, -4.65) and S1_TOP_E (+3.14, -4.65) with 0.000mm gap!
# =========================================================================
def build_carved_balustrade_run(prefix, pts_2d, z_base=0.0, skip_first_post=False, skip_last_post=False):
    for i in range(len(pts_2d)):
        x, y = pts_2d[i]
        if not ((skip_first_post and i == 0) or (skip_last_post and i == len(pts_2d) - 1)):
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

# Taiji Courtyard Symmetrical 0° / 90° Balustrades (Blender Y = -Godot Z!)
# South-West & South-East connect 0.000mm flush into Mountain Stair top posts S1_TOP_W (-0.34, -4.65) & S1_TOP_E (+3.14, -4.65)!
build_carved_balustrade_run("Rail_SouthWest", [
    (-6.05, -4.65),
    (-3.20, -4.65),
    (-0.34, -4.65),
], z_base=0.0, skip_last_post=True)

build_carved_balustrade_run("Rail_SouthEast", [
    ( 8.85, -4.65),
    ( 6.00, -4.65),
    ( 3.14, -4.65),
], z_base=0.0, skip_last_post=True)

build_carved_balustrade_run("Rail_West", [
    (-6.05,  5.02),
    (-6.05,  1.80),
    (-6.05, -1.42),
    (-6.05, -4.65),
], z_base=0.0, skip_last_post=True)

build_carved_balustrade_run("Rail_East", [
    ( 8.85,  5.02),
    ( 8.85,  1.80),
    ( 8.85, -1.42),
    ( 8.85, -4.65),
], z_base=0.0, skip_last_post=True)

build_carved_balustrade_run("Rail_NorthWest", [
    (-6.05,  5.02),
    (-3.88,  5.02),
], z_base=0.0, skip_first_post=True)

build_carved_balustrade_run("Rail_NorthEast", [
    ( 8.85,  5.02),
    ( 6.68,  5.02),
], z_base=0.0, skip_first_post=True)

# Symmetrical Upper Pavilion Terrace Balustrades (Z = +1.30m) framing the Asking-the-Dao Pavilion!
build_carved_balustrade_run("PavRail_FrontWest", [
    (-3.68,  5.32),
    (-2.01,  5.32),
    (-0.34,  5.32),
], z_base=pav_z)

build_carved_balustrade_run("PavRail_FrontEast", [
    ( 3.14,  5.32),
    ( 4.81,  5.32),
    ( 6.48,  5.32),
], z_base=pav_z)

build_carved_balustrade_run("PavRail_West", [
    (-3.68,  5.32),
    (-3.68,  8.52),
    (-3.68, 11.72),
    (-3.68, 14.95),
], z_base=pav_z, skip_first_post=True)

build_carved_balustrade_run("PavRail_East", [
    ( 6.48,  5.32),
    ( 6.48,  8.52),
    ( 6.48, 11.72),
    ( 6.48, 14.95),
], z_base=pav_z, skip_first_post=True)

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
cam_d.lens = 38
cam_o = bpy.data.objects.new("CliffCam", cam_d)
cam_o.location = (1.4, -22.0, 9.5)
cam_o.rotation_euler = (Vector((1.4, 2.5, 0.8)) - cam_o.location).to_track_quat('-Z', 'Y').to_euler()
scene.collection.objects.link(cam_o)
scene.camera = cam_o

bpy.ops.wm.save_as_mainfile(filepath=r"d:\project\XianxiaHD2D\blender_assets\cliff_terrace_base_v1.blend")
scene.render.filepath = r"d:\project\XianxiaHD2D\cliff_terrace_check.png"
bpy.ops.render.render(write_still=True)
print("DONE_CLIFF_TERRACE ->", out_glb)
