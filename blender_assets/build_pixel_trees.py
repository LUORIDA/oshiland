import bpy, bmesh, math, os
from mathutils import Vector, Matrix, Euler

# =========================================================================
# 《逸剑风云决》 16-bit HD-2D Multi-Layered 3D Pixel Tree Builder
# Replaces 109 MB smooth high-poly realistic trees with ~30 KB authentic
# chunky 16-bit pixel trees that stay lush from BOTH 0° ground AND 360° flight!
# =========================================================================

OUT_DIR = r"d:\project\XianxiaHD2D\assets\models"
os.makedirs(OUT_DIR, exist_ok=True)


def make_mat(name, color):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1.0)
    return m


def add_uv_quad(bm, uv_layer, center, width, height, rot_euler, u0=0.0, u1=1.0, v0=0.0, v1=1.0):
    """Build a single double-sided-ready sprite plane with exact glTF UVs (v=1 top, v=0 bottom)."""
    rot = Euler(rot_euler, 'XYZ').to_matrix()
    hw, hh = width * 0.5, height * 0.5
    # Local plane in Blender XZ (facing -Y = Godot +Z toward 0° South camera!)
    local_pts = [
        Vector((-hw, 0.0, -hh)),
        Vector(( hw, 0.0, -hh)),
        Vector(( hw, 0.0,  hh)),
        Vector((-hw, 0.0,  hh)),
    ]
    uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    verts = [bm.verts.new(rot @ p + center) for p in local_pts]
    f = bm.faces.new(verts)
    f.smooth = True
    for loop, uv in zip(f.loops, uvs):
        loop[uv_layer].uv = uv
    return f


def build_pixel_tree_glb(
    glb_name,
    leaf_mat_name,
    bark_mat_name,
    leaf_col,
    bark_col,
    width,
    height,
    root_depth=1.45,
    trunk_rad=0.32,
    canopy_v0=0.38,
    crown_lobe_r=(2.05, 1.85, 1.45),
    crown_z=3.45,
):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    col = bpy.data.collections.new(glb_name)
    scene.collection.children.link(col)

    mat_leaf = make_mat(leaf_mat_name, leaf_col)
    mat_bark = make_mat(bark_mat_name, bark_col)
    mat_shad = make_mat("Mat_ShadowProxy", (0.2, 0.2, 0.2))

    # 1. Multi-plane 3D Pixel Sprite Sculpture (Front Hero + Depth Canopy Layer + ±56° 3D Cross + Overhead Caps)
    mesh_sp = bpy.data.meshes.new(f"PixelTree_{glb_name}_Sprites")
    obj_sp = bpy.data.objects.new(f"PixelTree_{glb_name}_Sprites", mesh_sp)
    col.objects.link(obj_sp)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # 1a. Primary 0° Front-Facing Hero Sprite (full gnarled trunk + roots + crown, tilted gently toward 23° camera)
    add_uv_quad(
        bm, uv_layer,
        center=Vector((0.0, 0.0, height * 0.5 - 0.16)),
        width=width, height=height,
        rot_euler=(math.radians(9.0), 0.0, 0.0),
        u0=0.0, u1=1.0, v0=0.0, v1=1.0,
    )

    # 1b. Secondary Depth-Staggered Canopy Backing Plate (canopy ONLY -> zero double-trunk X-arch!)
    can_h = height * (1.0 - canopy_v0)
    can_zc = height * (canopy_v0 + (1.0 - canopy_v0) * 0.5) - 0.12
    add_uv_quad(
        bm, uv_layer,
        center=Vector((0.08, 0.44, can_zc + 0.10)),
        width=width * 0.90, height=can_h * 1.02,
        rot_euler=(math.radians(12.0), 0.0, math.radians(-8.0)),
        u0=1.0, u1=0.0, v0=canopy_v0, v1=1.0,
    )

    # 1c. Two Angled 3D Cross Canopy Planes (+58° & -58°, CANOPY ONLY -> lush 360° flight volume, ZERO double trunks!)
    add_uv_quad(
        bm, uv_layer,
        center=Vector((0.0, 0.08, can_zc)),
        width=width * 0.88, height=can_h * 0.98,
        rot_euler=(math.radians(8.0), 0.0, math.radians(58.0)),
        u0=0.0, u1=1.0, v0=canopy_v0, v1=1.0,
    )
    add_uv_quad(
        bm, uv_layer,
        center=Vector((0.0, -0.08, can_zc)),
        width=width * 0.88, height=can_h * 0.98,
        rot_euler=(math.radians(8.0), 0.0, math.radians(-58.0)),
        u0=1.0, u1=0.0, v0=canopy_v0, v1=1.0,
    )

    # 1d. Gently Inclined Upper Crown Layer (26° tilt -> NEVER turns into a 1px edge-on line from 23° ground camera!)
    top_v0 = min(0.58, canopy_v0 + 0.18)
    top_h = height * (1.0 - top_v0)
    top_zc = height * (top_v0 + (1.0 - top_v0) * 0.5) - 0.06
    add_uv_quad(
        bm, uv_layer,
        center=Vector((0.0, -0.26, top_zc + 0.06)),
        width=width * 0.78, height=top_h * 1.04,
        rot_euler=(math.radians(24.0), 0.0, math.radians(14.0)),
        u0=0.06, u1=0.94, v0=top_v0, v1=1.0,
    )

    bm.to_mesh(mesh_sp)
    bm.free()
    obj_sp.data.materials.append(mat_leaf)

    # 2. Grounded Sub-Root Anchor Base (buried -root_depth..+0.04m ONLY so cliff slopes never show floating gaps,
    #    while leaving 100% of the hand-painted gnarled 16-bit pixel trunk unobstructed!)
    mesh_rt = bpy.data.meshes.new(f"PixelTree_{glb_name}_RootAnchor")
    obj_rt = bpy.data.objects.new(f"PixelTree_{glb_name}_RootAnchor", mesh_rt)
    col.objects.link(obj_rt)
    bm_r = bmesh.new()
    collar_top_z = 0.04
    res = bmesh.ops.create_cone(
        bm_r,
        cap_ends=True,
        cap_tris=False,
        segments=8,
        radius1=trunk_rad * 1.35,
        radius2=trunk_rad * 0.85,
        depth=root_depth + collar_top_z,
    )
    for v in res["verts"]:
        v.co.z += (collar_top_z - root_depth) * 0.5
    bmesh.ops.recalc_face_normals(bm_r, faces=bm_r.faces)
    bm_r.to_mesh(mesh_rt)
    bm_r.free()
    obj_rt.data.materials.append(mat_bark)

    # 3. Dedicated SHADOWS_ONLY CanopyShadowProxy (casts rich organic 3D tree shadow at 0 alpha-scissor cost!)
    mesh_sh = bpy.data.meshes.new("CanopyShadowProxy")
    obj_sh = bpy.data.objects.new("CanopyShadowProxy", mesh_sh)
    col.objects.link(obj_sh)
    bm_s = bmesh.new()
    # Main canopy shadow ellipsoid + two flanking lobes + trunk column
    for (ox, oy, oz), (rx, ry, rz) in (
        ((0.0, 0.0, crown_z), crown_lobe_r),
        ((-crown_lobe_r[0] * 0.45, 0.1, crown_z - 0.35), (crown_lobe_r[0] * 0.65, crown_lobe_r[1] * 0.62, crown_lobe_r[2] * 0.68)),
        (( crown_lobe_r[0] * 0.45, -0.1, crown_z - 0.25), (crown_lobe_r[0] * 0.62, crown_lobe_r[1] * 0.60, crown_lobe_r[2] * 0.65)),
    ):
        r_ic = bmesh.ops.create_icosphere(bm_s, subdivisions=2, radius=1.0)
        for v in r_ic["verts"]:
            v.co.x = v.co.x * rx + ox
            v.co.y = v.co.y * ry + oy
            v.co.z = v.co.z * rz + oz
    r_tr = bmesh.ops.create_cone(bm_s, cap_ends=True, segments=8, radius1=trunk_rad * 1.05, radius2=trunk_rad * 0.72, depth=crown_z)
    for v in r_tr["verts"]:
        v.co.z += crown_z * 0.5 - 0.2
    bmesh.ops.recalc_face_normals(bm_s, faces=bm_s.faces)
    bm_s.to_mesh(mesh_sh)
    bm_s.free()
    obj_sh.data.materials.append(mat_shad)

    out_path = os.path.join(OUT_DIR, f"{glb_name}.glb")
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
    sz_kb = os.path.getsize(out_path) / 1024.0
    print(f"BUILT_PIXEL_TREE {glb_name}.glb -> {sz_kb:.1f} KB")


# 1. Crimson Autumn Red Maple (West summit flank + NW village)
build_pixel_tree_glb(
    glb_name="maple_tree",
    leaf_mat_name="Mat_True3D_MapleLeaves",
    bark_mat_name="Mat_MapleBark",
    leaf_col=(0.82, 0.26, 0.14),
    bark_col=(0.24, 0.15, 0.12),
    width=5.6, height=5.8,
    root_depth=1.45, trunk_rad=0.34,
    canopy_v0=0.36,
    crown_lobe_r=(2.10, 1.85, 1.48), crown_z=3.75,
)

# 2. Ancient Huangshan Cliff Pine (East summit flank, Pavilion backdrop, Distant Pine Ridges!)
build_pixel_tree_glb(
    glb_name="huangshan_pine",
    leaf_mat_name="Mat_True3D_PineNeedles",
    bark_mat_name="Mat_PineBark",
    leaf_col=(0.18, 0.42, 0.28),
    bark_col=(0.26, 0.20, 0.16),
    width=6.4, height=5.6,
    root_depth=1.55, trunk_rad=0.34,
    canopy_v0=0.38,
    crown_lobe_r=(2.35, 1.95, 1.32), crown_z=3.65,
)

# 3. Village Weeping Willow (Mountain-foot archway east flank)
build_pixel_tree_glb(
    glb_name="willow",
    leaf_mat_name="Mat_True3D_WillowLeaves",
    bark_mat_name="Mat_WillowBark",
    leaf_col=(0.45, 0.62, 0.28),
    bark_col=(0.30, 0.26, 0.21),
    width=6.0, height=5.8,
    root_depth=1.35, trunk_rad=0.36,
    canopy_v0=0.22,
    crown_lobe_r=(2.20, 1.90, 1.65), crown_z=3.40,
)
