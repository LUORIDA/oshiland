"""Build 《欧世兰德传奇 2.0》 Lightweight Modular HD-2D Diorama Kit (Blender 5.2 LTS).

Replaces the 1.66 MB monolithic terrain blob with 16 tiny, reusable, world-space-textured
modular pieces (5–45 KB each!) designed for real Godot Editor level design (`scenes/world_v2.tscn`).

Every mesh uses zero embedded textures and semantic material slots bound in Godot by
`pixel_palette.gd` + Nano Banana 3 decomposed 16-bit pixel textures:
  - Mat_TerrainSplat      -> pixel_world_v2.gdshader (lush meadow turf, cobble plazas, dirt trails)
  - Mat_GraniteFacetRock  -> pixel_granite_rock.gdshader (stratified cliff rock + mossy flat ledges)
  - Mat_CourtyardPavers   -> weathered flagstones
  - Mat_PavilionStone     -> imperial dressed temple slabs
  - Mat_CarvedStone       -> carved stone walls, balustrades & stair treads
  - Mat_BridgeLimestone   -> stacked mossy cobble/ashlar retaining walls
  - Mat_PixelWater        -> turquoise-jade flowing mountain stream

Run:
  & "D:\Blender\blender.exe" --background --python d:\project\XianxiaHD2D\blender_assets\build_modular_v2_kit.py
"""
import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix

OUT_DIR = r"d:\project\XianxiaHD2D\assets\models\kit"
os.makedirs(OUT_DIR, exist_ok=True)


def g2b(gx, gy, gz):
    """Godot (X east, Y up, Z south) -> Blender (X east, Y=-Z north, Z=Y up)."""
    return Vector((gx, -gz, gy))


def reset_scene_clean():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)
    for ma in list(bpy.data.materials):
        if ma.users == 0:
            bpy.data.materials.remove(ma)


def make_mat(name, rgba, rough=0.90):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = rough
    return m


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / max(1e-6, e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def river_center_z(gx):
    return 43.0 - 0.30 * (gx - 3.0) - 2.6 * math.cos((gx - 3.0) * 0.11)


def river_half_width(gx):
    bridge_pinch = -0.55 * math.exp(-((gx - 3.0) / 4.2) ** 2)
    cove = 1.85 * math.exp(-((gx + 11.5) / 5.5) ** 2)
    canyon = -0.60 * math.exp(-((gx - 16.5) / 5.0) ** 2)
    return 4.15 + bridge_pinch + cove + canyon


def add_box(bm, center_g, size_g, yaw_deg=0.0):
    res = bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size_g
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    M = Matrix.Translation(g2b(center_g[0], center_g[1], center_g[2])) @ R
    for v in res["verts"]:
        v.co = M @ Vector((v.co.x * sx, v.co.y * sz, v.co.z * sy))
    return res["verts"]


def add_cylinder(bm, center_g, radius, height, segs=8, yaw_deg=0.0):
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=radius, radius2=radius, depth=height
    )
    R = Matrix.Rotation(math.radians(yaw_deg), 4, 'Z')
    M = Matrix.Translation(g2b(center_g[0], center_g[1], center_g[2])) @ R
    for v in res["verts"]:
        v.co = M @ v.co
    return res["verts"]


def add_finial_post(bm, pos_g, h=1.06, w=0.34, yaw_deg=0.0):
    px, py, pz = pos_g
    add_box(bm, (px, py + h * 0.5, pz), (w, h, w), yaw_deg=yaw_deg)
    add_box(bm, (px, py + h + 0.05, pz), (w * 1.24, 0.10, w * 1.24), yaw_deg=yaw_deg)
    res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=w * 0.40)
    bc = g2b(px, py + h + 0.20, pz)
    for v in res["verts"]:
        v.co += bc


def finalize_bm(bm, col, name, mat, smooth=False, force_up=False, add_uv=True):
    if force_up:
        bm.normal_update()
        for f in bm.faces:
            if f.normal.z < 0.0:
                f.normal_flip()
    else:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if add_uv and not bm.loops.layers.uv:
        uv_layer = bm.loops.layers.uv.new("UVMap")
        for f in bm.faces:
            n = f.normal
            for loop in f.loops:
                co = loop.vert.co
                if abs(n.z) >= max(abs(n.x), abs(n.y)):
                    loop[uv_layer].uv = (co.x * 0.25, co.y * 0.25)
                elif abs(n.x) >= abs(n.y):
                    loop[uv_layer].uv = (co.y * 0.25, co.z * 0.25)
                else:
                    loop[uv_layer].uv = (co.x * 0.25, co.z * 0.25)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    return ob


def export_current_scene(filename):
    out_path = os.path.join(OUT_DIR, filename)
    col = bpy.context.scene.collection
    bpy.ops.object.select_all(action='DESELECT')
    for o in col.objects:
        if o.type == 'MESH':
            o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
    )
    kb = os.path.getsize(out_path) / 1024.0
    print(f"  [KIT] {filename:<30s} -> {kb:5.1f} KB")
    return kb


def build_terrace_cliff_polygon(filename, ring_pts_top, height, flare=1.28, strata=3, seed=7):
    """Build an authentic 《逸剑风云决》 organic stepped grass-topped stratified granite cliff block.
    Features soft organic 24-pt contour, gentle rounded mossy lip shoulder (zero cookie-cutter tabletop edges!),
    and bold fractured vertical granite rock strata below.
    """
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_turf = make_mat("Mat_TerrainSplat", (0.36, 0.52, 0.30, 1.0), 0.94)
    mat_rock = make_mat("Mat_GraniteFacetRock", (0.46, 0.49, 0.48, 1.0), 0.92)
    rng = random.Random(seed)
    n = len(ring_pts_top)

    # 1. Organic gentle crowned grass cap with soft sloped rim shoulder (Y = +0.08 at center -> -0.32 tucked into rock!)
    bm_top = bmesh.new()
    v_ctr = bm_top.verts.new(g2b(0.0, 0.08, 0.0))
    v_inner = [bm_top.verts.new(g2b(x * 0.86, 0.02 + rng.uniform(-0.04, 0.05), z * 0.86)) for (x, z) in ring_pts_top]
    v_rim = [bm_top.verts.new(g2b(x * 0.99, -0.10 + rng.uniform(-0.06, 0.04), z * 0.99)) for (x, z) in ring_pts_top]
    v_tuck = [bm_top.verts.new(g2b(x * 0.95, -0.36, z * 0.95)) for (x, z) in ring_pts_top]
    for i in range(n):
        ni = (i + 1) % n
        bm_top.faces.new((v_ctr, v_inner[i], v_inner[ni]))
        bm_top.faces.new((v_inner[i], v_rim[i], v_rim[ni], v_inner[ni]))
        bm_top.faces.new((v_rim[i], v_tuck[i], v_tuck[ni], v_rim[ni]))
    bm_top.faces.new(list(reversed(v_tuck)))
    finalize_bm(bm_top, col, "Kit_GrassCap_SOLID", mat_turf, smooth=True, add_uv=True)

    # 2. Bold faceted stratified granite cliff skirt (flares naturally into hillside with irregular crag buttresses!)
    bm_rock = bmesh.new()
    rings = []
    for k in range(strata + 1):
        t = k / float(strata)
        y = -0.08 - t * (height - 0.08)
        scale_t = 0.96 + (flare - 0.96) * (t ** 0.82)
        ring = []
        for i, (x, z) in enumerate(ring_pts_top):
            # Organic buttress ribs & stratified fracture ledges
            rib = 0.055 * math.sin(i * 1.7 + seed) + 0.035 * math.cos(i * 3.1 - k * 1.4)
            jag = 1.0 + rib + (rng.uniform(-0.055, 0.065) if k > 0 else rng.uniform(-0.02, 0.02))
            ring.append(bm_rock.verts.new(g2b(x * scale_t * jag, y, z * scale_t * jag)))
        rings.append(ring)
    for k in range(strata):
        r0, r1 = rings[k], rings[k + 1]
        for i in range(n):
            ni = (i + 1) % n
            bm_rock.faces.new((r0[i], r1[i], r1[ni], r0[ni]))
    bm_rock.faces.new(list(rings[0]))
    bm_rock.faces.new(list(reversed(rings[-1])))
    finalize_bm(bm_rock, col, "Kit_CliffSkirt_SOLID", mat_rock, smooth=False, add_uv=True)
    return export_current_scene(filename)


def build_crag(filename, radii_g, seed=42, count=1):
    """Build crisp planar-fractured granite cliff crag (authentic sharp rock facets, zero blobby spheres!)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_rock = make_mat("Mat_GraniteFacetRock", (0.45, 0.48, 0.49, 1.0), 0.92)
    bm = bmesh.new()
    rng = random.Random(seed)
    rx, ry, rz = radii_g
    offsets = [(0.0, 0.0, 0.0, 1.0)] if count == 1 else [
        (0.0, 0.0, 0.0, 1.0),
        (rx * 0.62, -ry * 0.24, rz * 0.28, 0.72),
        (-rx * 0.56, -ry * 0.30, -rz * 0.22, 0.66),
    ]
    for idx, (ox, oy, oz, sc) in enumerate(offsets):
        res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        planes = []
        for _ in range(6):
            nv = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.25, 1.0))).normalized()
            planes.append((nv, rng.uniform(0.58, 0.84)))
        bc = g2b(ox, oy + ry * 0.38 * sc, oz)
        for v in res["verts"]:
            p = v.co.copy()
            if p.z > 0.54:
                p.z = 0.54 + (p.z - 0.54) * 0.22
            if p.z < -0.70:
                p.z = -0.70
            for nv, d in planes:
                proj = p.dot(nv)
                if proj > d:
                    p -= nv * (proj - d) * 0.78
            p.x *= rx * sc * (0.90 + 0.18 * math.sin(p.y * 3.1 + seed + idx))
            p.y *= rz * sc * (0.90 + 0.18 * math.cos(p.x * 2.9 - seed - idx))
            p.z *= ry * sc
            v.co = p + bc
    finalize_bm(bm, col, "Kit_GraniteCrag_SOLID", mat_rock, smooth=False, add_uv=True)
    return export_current_scene(filename)


def build_valley_stream_bed():
    """Lightweight flat South Valley Meadow (Y=-7.98) + razor-sharp S-bend Jade Stream cut (Y=-9.62)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_terrain = make_mat("Mat_TerrainSplat", (0.36, 0.50, 0.30, 1.0), 0.94)
    bm = bmesh.new()
    x0, x1 = -64.0, 70.0
    z0, z1 = 26.0, 84.0
    nx, nz = 56, 34
    grid_v = []
    for iz in range(nz + 1):
        gz = z0 + (z1 - z0) * (iz / float(nz))
        row = []
        for ix in range(nx + 1):
            gx = x0 + (x1 - x0) * (ix / float(nx))
            rz = river_center_z(gx)
            r_hw = river_half_width(gx)
            r_dist = abs(gz - rz)
            # Crisp bank drop from Y=-7.98 to streambed Y=-9.62!
            w_river = 1.0 - smoothstep(r_hw - 0.85, r_hw + 0.35, r_dist)
            gy = -7.98 * (1.0 - w_river) + (-9.62) * w_river
            row.append(bm.verts.new(g2b(gx, gy, gz)))
        grid_v.append(row)
    for iz in range(nz):
        for ix in range(nx):
            bm.faces.new((grid_v[iz][ix], grid_v[iz][ix + 1], grid_v[iz + 1][ix + 1], grid_v[iz + 1][ix]))
    finalize_bm(bm, col, "WorldV2_ValleyGround_SOLID", mat_terrain, smooth=False, force_up=True, add_uv=True)
    return export_current_scene("kit_valley_stream_bed.glb")


def build_town_ground_terrace():
    """Lightweight flat Qinglan Town main terrace (Y=-6.40) whose south rim follows the curved river!"""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_terrain = make_mat("Mat_TerrainSplat", (0.36, 0.50, 0.30, 1.0), 0.94)
    mat_rock = make_mat("Mat_GraniteFacetRock", (0.45, 0.48, 0.48, 1.0), 0.92)
    bm_top = bmesh.new()
    bm_skirt = bmesh.new()

    x0, x1 = -78.0, 86.0
    z_north = -68.0
    nx = 56
    nz = 18
    grid_v = []
    south_edge_pts = []
    for ix in range(nx + 1):
        gx = x0 + (x1 - x0) * (ix / float(nx))
        # Curved south retaining line matches world_v2_overview_concept.jpg & leaves clean corridor north of stream!
        z_south = river_center_z(gx) - 7.70
        south_edge_pts.append((gx, z_south))
    for iz in range(nz + 1):
        tv = iz / float(nz)
        row = []
        for ix in range(nx + 1):
            gx, z_south = south_edge_pts[ix]
            gz = z_north + (z_south - z_north) * tv
            row.append(bm_top.verts.new(g2b(gx, -6.40, gz)))
        grid_v.append(row)
    for iz in range(nz):
        for ix in range(nx):
            bm_top.faces.new((grid_v[iz][ix], grid_v[iz][ix + 1], grid_v[iz + 1][ix + 1], grid_v[iz + 1][ix]))

    # Solid closed vertical stone/earth skirt plunging cleanly down from Y=-6.40 to Y=-8.40 along the curved south rim!
    for ix in range(nx):
        xa, za = south_edge_pts[ix]
        xb, zb = south_edge_pts[ix + 1]
        cx, cz = (xa + xb) * 0.5, (za + zb) * 0.5
        seg_len = math.hypot(xb - xa, zb - za) + 0.14
        yaw = math.degrees(math.atan2(xb - xa, zb - za)) - 90.0
        # Tucked 0.52m north of curved south rim so modular SouthCobbleWall sits proudly in front!
        add_box(bm_skirt, (cx, -7.42, cz - 0.52), (seg_len, 2.04, 0.64), yaw_deg=yaw)

    finalize_bm(bm_top, col, "WorldV2_TownGround_SOLID", mat_terrain, smooth=False, force_up=True, add_uv=True)
    finalize_bm(bm_skirt, col, "WorldV2_TownRimSkirt_SOLID", mat_rock, smooth=False, add_uv=True)
    return export_current_scene("kit_town_terrace_ground.glb")


def build_stream_ribbon():
    """Lightweight UV-flow-aligned S-bend turquoise-jade stream surface ribbon (VISUAL ONLY)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_water = make_mat("Mat_PixelWater", (0.18, 0.56, 0.62, 1.0), 0.20)
    bm = bmesh.new()
    uv_w = bm.loops.layers.uv.new("UVMap")
    wx0, wx1, wsegs = -62.0, 68.0, 72
    wy = -8.65
    prev_pair = None
    prev_u = 0.0
    for i in range(wsegs + 1):
        t = i / float(wsegs)
        gx = wx0 + (wx1 - wx0) * t
        rz = river_center_z(gx)
        hw = river_half_width(gx) + 1.8
        v_n = bm.verts.new(g2b(gx, wy, rz - hw))
        v_s = bm.verts.new(g2b(gx, wy, rz + hw))
        u_cur = t * 14.0
        if prev_pair is not None:
            f = bm.faces.new((prev_pair[0], prev_pair[1], v_s, v_n))
            for loop, uv in zip(f.loops, [(prev_u, 0.0), (prev_u, 1.0), (u_cur, 1.0), (u_cur, 0.0)]):
                loop[uv_w].uv = uv
        prev_pair = (v_n, v_s)
        prev_u = u_cur
    finalize_bm(bm, col, "WorldV2_JadeStream_NOCOL", mat_water, smooth=False, force_up=True, add_uv=False)
    return export_current_scene("kit_stream_ribbon.glb")


def build_stone_deck_rect():
    """Unit-scalable modular rectangular carved stone plaza deck (1x1 top at Y=0, deep masonry base)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_pavers = make_mat("Mat_CourtyardPavers", (0.72, 0.70, 0.64, 1.0), 0.90)
    mat_carved = make_mat("Mat_CarvedStone", (0.62, 0.65, 0.66, 1.0), 0.90)
    bm_top = bmesh.new()
    bm_base = bmesh.new()
    add_box(bm_top, (0.0, -0.08, 0.0), (1.00, 0.16, 1.00))
    add_box(bm_base, (0.0, -2.16, 0.0), (1.03, 4.00, 1.03))
    finalize_bm(bm_top, col, "Kit_DeckPavers_SOLID", mat_pavers, smooth=False)
    finalize_bm(bm_base, col, "Kit_DeckMasonry_SOLID", mat_carved, smooth=False)
    return export_current_scene("kit_stone_deck_rect.glb")


def build_stone_deck_round():
    """Modular 8-sided octagonal stone cliff viewing deck (radius=1.0, flat faces on 0/45/90 deg, top at Y=0)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_pavers = make_mat("Mat_CourtyardPavers", (0.72, 0.70, 0.64, 1.0), 0.90)
    mat_carved = make_mat("Mat_CarvedStone", (0.62, 0.65, 0.66, 1.0), 0.90)
    bm_top = bmesh.new()
    bm_base = bmesh.new()
    add_cylinder(bm_top, (0.0, -0.08, 0.0), 1.00, 0.16, segs=8, yaw_deg=22.5)
    add_cylinder(bm_base, (0.0, -2.58, 0.0), 1.025, 4.86, segs=8, yaw_deg=22.5)
    finalize_bm(bm_top, col, "Kit_RoundDeckPavers_SOLID", mat_pavers, smooth=False)
    finalize_bm(bm_base, col, "Kit_RoundDeckMasonry_SOLID", mat_carved, smooth=False)
    return export_current_scene("kit_stone_deck_round.glb")


def build_pavilion_plinth_oct():
    """Octagonal imperial temple stone plinth (radius=4.55m, top at Y=0) for Asking-the-Dao Pavilion."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_pav = make_mat("Mat_PavilionStone", (0.78, 0.76, 0.70, 1.0), 0.88)
    mat_carved = make_mat("Mat_CarvedStone", (0.62, 0.65, 0.66, 1.0), 0.90)
    bm_top = bmesh.new()
    bm_base = bmesh.new()
    add_cylinder(bm_top, (0.0, -0.07, 0.0), 4.44, 0.14, segs=8)
    add_cylinder(bm_base, (0.0, -1.24, 0.0), 4.58, 2.24, segs=8)
    finalize_bm(bm_top, col, "Kit_PavDeck_SOLID", mat_pav, smooth=False)
    finalize_bm(bm_base, col, "Kit_PavMasonry_SOLID", mat_carved, smooth=False)
    return export_current_scene("kit_pavilion_plinth_oct.glb")


def build_camphor_curb():
    """Octagonal carved stone planter curb for the Century Village Camphor Tree."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_carved = make_mat("Mat_CarvedStone", (0.62, 0.65, 0.66, 1.0), 0.90)
    bm = bmesh.new()
    add_cylinder(bm, (0.0, 0.24, 0.0), 1.66, 0.56, segs=8)
    add_cylinder(bm, (0.0, 0.53, 0.0), 1.74, 0.10, segs=8)
    finalize_bm(bm, col, "Kit_CamphorCurb_SOLID", mat_carved, smooth=False)
    return export_current_scene("kit_camphor_curb.glb")


def build_balustrade_seg():
    """Modular carved stone balustrade segment (length=3.2m along X, height=0.90m, finial posts at ends)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_carved = make_mat("Mat_CarvedStone", (0.62, 0.65, 0.66, 1.0), 0.90)
    bm = bmesh.new()
    rail_h, thick, length = 0.88, 0.26, 3.20
    add_box(bm, (0.0, rail_h * 0.46, 0.0), (length, rail_h * 0.92, thick))
    add_box(bm, (0.0, rail_h + 0.04, 0.0), (length + 0.08, 0.11, thick * 1.32))
    add_finial_post(bm, (-length * 0.5, 0.0, 0.0), h=rail_h + 0.16, w=thick * 1.32)
    add_finial_post(bm, ( length * 0.5, 0.0, 0.0), h=rail_h + 0.16, w=thick * 1.32)
    finalize_bm(bm, col, "Kit_Balustrade_SOLID", mat_carved, smooth=False)
    return export_current_scene("kit_balustrade_seg.glb")


def build_cobble_wall():
    """Modular mossy stacked cobble/ashlar retaining wall (length=4.4m along X, top coping at Y=0)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_ret = make_mat("Mat_BridgeLimestone", (0.58, 0.61, 0.60, 1.0), 0.90)
    bm = bmesh.new()
    add_box(bm, (0.0, -0.95, 0.0), (4.40, 1.90, 0.94))
    add_box(bm, (0.0,  0.04, 0.0), (4.48, 0.16, 1.10))
    finalize_bm(bm, col, "SouthTerrace_CobbleWall_SOLID", mat_ret, smooth=False)
    return export_current_scene("kit_cobble_wall.glb")


def build_riverbank_ledge():
    """Modular organic faceted mossy rock riverbank cluster (ZERO boxy square bricks!)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_rock = make_mat("Mat_GraniteFacetRock", (0.45, 0.48, 0.48, 1.0), 0.92)
    bm = bmesh.new()
    rng = random.Random(309)
    specs = [
        (-1.45, -0.52, -0.10, (1.15, 0.82, 0.95)),
        ( 0.00, -0.46,  0.08, (1.35, 0.88, 1.02)),
        ( 1.48, -0.54, -0.06, (1.12, 0.78, 0.92)),
    ]
    for idx, (ox, oy, oz, (rx, ry, rz)) in enumerate(specs):
        res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        planes = []
        for _ in range(5):
            nv = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 1.0))).normalized()
            planes.append((nv, rng.uniform(0.62, 0.84)))
        bc = g2b(ox, oy, oz)
        for v in res["verts"]:
            p = v.co.copy()
            if p.z > 0.56:
                p.z = 0.56 + (p.z - 0.56) * 0.22
            for nv, d in planes:
                proj = p.dot(nv)
                if proj > d:
                    p -= nv * (proj - d) * 0.76
            p.x *= rx * (0.92 + 0.14 * math.sin(p.y * 2.8 + idx))
            p.y *= rz * (0.92 + 0.14 * math.cos(p.x * 2.6 - idx))
            p.z *= ry
            v.co = p + bc
    finalize_bm(bm, col, "Kit_RiverbankStone_SOLID", mat_rock, smooth=False, add_uv=True)
    return export_current_scene("kit_riverbank_ledge.glb")


def build_modular_stairs(filename, width, run, rise, step_count, cheek_w=0.36, skirt_depth=3.6):
    """Modular carved stone staircase: top lip at (0, 0, 0), descends along +Z to (0, -rise, +run)."""
    reset_scene_clean()
    col = bpy.context.scene.collection
    mat_carved = make_mat("Mat_CarvedStone", (0.62, 0.65, 0.66, 1.0), 0.90)
    bm_treads = bmesh.new()
    bm_cheeks = bmesh.new()

    run_per = run / float(step_count)
    rise_per = rise / float(step_count)
    for i in range(step_count):
        t_mid = (i + 0.5) / float(step_count)
        cz = run * t_mid
        top_y = -i * rise_per
        h_blk = rise_per + 0.44
        add_box(bm_treads, (0.0, top_y - h_blk * 0.5, cz), (width, h_blk, run_per + 0.06))

    hw_in = width * 0.5
    hw_out = hw_in + cheek_w
    for side in (-1.0, 1.0):
        x_in = side * hw_in
        x_out = side * hw_out
        x0, x1 = (x_in, x_out) if x_in < x_out else (x_out, x_in)
        pts_top = [
            g2b(x0,  0.42, 0.0),
            g2b(x1,  0.42, 0.0),
            g2b(x1, -rise + 0.42, run),
            g2b(x0, -rise + 0.42, run),
        ]
        vt = [bm_cheeks.verts.new(p) for p in pts_top]
        vb = [bm_cheeks.verts.new(Vector((p.x, p.y, p.z - skirt_depth))) for p in pts_top]
        bm_cheeks.faces.new((vt[0], vt[1], vt[2], vt[3]))
        bm_cheeks.faces.new((vb[3], vb[2], vb[1], vb[0]))
        for k in range(4):
            nk = (k + 1) % 4
            bm_cheeks.faces.new((vb[k], vb[nk], vt[nk], vt[k]))
        cx = (x0 + x1) * 0.5
        add_finial_post(bm_cheeks, (cx, 0.0, 0.0), h=0.72, w=cheek_w * 1.18)
        add_finial_post(bm_cheeks, (cx, -rise, run), h=0.72, w=cheek_w * 1.18)

    # Solid under-stair masonry foundation so side view is 100% grounded rock wall
    pts_core = [
        g2b(-hw_out, -0.16, 0.0),
        g2b( hw_out, -0.16, 0.0),
        g2b( hw_out, -rise - 0.16, run),
        g2b(-hw_out, -rise - 0.16, run),
    ]
    vt = [bm_cheeks.verts.new(p) for p in pts_core]
    vb = [bm_cheeks.verts.new(Vector((p.x, p.y, p.z - skirt_depth))) for p in pts_core]
    bm_cheeks.faces.new((vt[0], vt[1], vt[2], vt[3]))
    bm_cheeks.faces.new((vb[3], vb[2], vb[1], vb[0]))
    for k in range(4):
        nk = (k + 1) % 4
        bm_cheeks.faces.new((vb[k], vb[nk], vt[nk], vt[k]))

    finalize_bm(bm_treads, col, "MtnStairV2_Step_Treads", mat_carved, smooth=False)
    finalize_bm(bm_cheeks, col, "Kit_StairCheeks_SOLID", mat_carved, smooth=False)
    return export_current_scene(filename)


def main():
    print("=== Building 《欧世兰德传奇 2.0》 Lightweight Modular HD-2D Kit ===")
    total_kb = 0.0

    # 1. Base walkable valley stream floor & flat curved Qinglan Town ground
    total_kb += build_valley_stream_bed()
    total_kb += build_town_ground_terrace()
    total_kb += build_stream_ribbon()

    # 2. Stepped Grass-Topped Stratified Cliff Terraces (24-pt organic contours, authentic 《逸剑风云决》 cliffs!)
    hex_pts = []
    for i in range(24):
        ang = i * (2.0 * math.pi / 24.0)
        rad = 5.5 * (1.0 + 0.11 * math.sin(ang * 3.0 + 0.5) + 0.06 * math.cos(ang * 5.0 - 0.8))
        hex_pts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    total_kb += build_terrace_cliff_polygon("kit_terrace_cliff_hex.glb", hex_pts, height=4.4, flare=1.28, strata=3, seed=11)

    rect_pts = []
    for i in range(24):
        ang = i * (2.0 * math.pi / 24.0)
        cx, cz = math.cos(ang), math.sin(ang)
        # Superellipse-like organic wide cliff plateau
        rx = (5.8 * abs(cx) ** 0.78 * (1 if cx >= 0 else -1)) * (1.0 + 0.07 * math.sin(ang * 4.0 + 0.3))
        rz = (3.8 * abs(cz) ** 0.78 * (1 if cz >= 0 else -1)) * (1.0 + 0.07 * math.cos(ang * 3.0 - 0.6))
        rect_pts.append((rx, rz))
    total_kb += build_terrace_cliff_polygon("kit_terrace_cliff_rect.glb", rect_pts, height=4.2, flare=1.26, strata=3, seed=22)

    low_pts = []
    for i in range(24):
        ang = i * (2.0 * math.pi / 24.0)
        rad = 4.8 * (1.0 + 0.13 * math.sin(ang * 3.0 - 0.4) + 0.07 * math.cos(ang * 5.0 + 1.1))
        low_pts.append((math.cos(ang) * rad, math.sin(ang) * rad))
    total_kb += build_terrace_cliff_polygon("kit_terrace_cliff_low.glb", low_pts, height=1.65, flare=1.22, strata=2, seed=33)

    # 3. Sculpted Planar-Fractured Granite Crags & Riverbank Ledges
    total_kb += build_crag("kit_cliff_crag_tall.glb", (2.8, 4.2, 2.4), seed=41, count=3)
    total_kb += build_crag("kit_cliff_crag_wide.glb", (3.2, 1.9, 2.3), seed=52, count=3)
    total_kb += build_riverbank_ledge()

    # 4. Architectural Stone Terraces, Cobble Walls, Balustrades & Modular Stairs
    total_kb += build_stone_deck_rect()
    total_kb += build_stone_deck_round()
    total_kb += build_pavilion_plinth_oct()
    total_kb += build_camphor_curb()
    total_kb += build_balustrade_seg()
    total_kb += build_cobble_wall()
    total_kb += build_modular_stairs("kit_stone_stairs_6.glb",  width=3.8, run=3.20, rise=1.35, step_count=6,  cheek_w=0.34, skirt_depth=2.4)
    total_kb += build_modular_stairs("kit_stone_stairs_15.glb", width=3.4, run=5.60, rise=3.55, step_count=15, cheek_w=0.36, skirt_depth=4.4)

    print(f"=== COMPLETE: 17 modular HD-2D kit GLBs -> TOTAL {total_kb:.1f} KB (vs 1661.5 KB old monolith!) ===")


if __name__ == "__main__":
    main()
