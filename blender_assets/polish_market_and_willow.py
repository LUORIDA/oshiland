import bpy, bmesh, os, shutil, random, math
from mathutils import Vector, Matrix

MODELS_DIR = r"d:\project\XianxiaHD2D\assets\models"
BACKUP_DIR = r"d:\project\XianxiaHD2D\blender_assets\backup_pre_market_polish"
os.makedirs(BACKUP_DIR, exist_ok=True)

def ensure_backup(fname):
    src = os.path.join(MODELS_DIR, fname)
    bak = os.path.join(BACKUP_DIR, fname)
    if not os.path.exists(bak):
        shutil.copy2(src, bak)
    return bak, src

def load_glb(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    return [o for o in bpy.context.scene.objects if o.type == 'MESH']

def strip_packed_textures(objs):
    # ONLY strip materials that actually reference packed image textures (preserve Vertex Color node trees like WillowLeaves!)
    seen = set()
    for o in objs:
        for slot in o.material_slots:
            m = slot.material
            if not m or m.name in seen:
                continue
            seen.add(m.name)
            if not (m.use_nodes and m.node_tree):
                continue
            has_img = any(n.type == 'TEX_IMAGE' for n in m.node_tree.nodes)
            if not has_img:
                continue
            base_col = (0.75, 0.75, 0.75, 1.0)
            rough = 0.88
            for n in m.node_tree.nodes:
                if n.type == 'BSDF_PRINCIPLED':
                    base_col = tuple(n.inputs['Base Color'].default_value)
                    rough = float(n.inputs['Roughness'].default_value)
                    break
            nt = m.node_tree
            nt.nodes.clear()
            out = nt.nodes.new('ShaderNodeOutputMaterial')
            bsdf = nt.nodes.new('ShaderNodeBsdfPrincipled')
            bsdf.inputs['Base Color'].default_value = base_col
            bsdf.inputs['Roughness'].default_value = rough
            nt.links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    for img in list(bpy.data.images):
        bpy.data.images.remove(img)

def decimate_obj(o, ratio):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    mod = o.modifiers.new("PolishDecimate", type='DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    o.data.validate(verbose=False)

def save_glb(objs, out_path):
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_attributes=True,
    )

# -------------------------------------------------------------------------
# 1. POLISH willow.glb
#    - Replace blobby sphere shadow proxy (which cast round dark spots onto willow leaves!)
#      with 380 tiny scattered lacy leaf-curtain shadow wisps (~760 tris!) -> natural feathery ground shadow, ZERO round blobs!
#    - Strip redundant 12MB packed bark textures (Godot binds Mat_WillowBark -> mossy_pbr directly!)
# -------------------------------------------------------------------------
bak, out = ensure_backup("willow.glb")
objs = load_glb(bak)

foliage_o = None
old_proxies = []
keep_objs = []
for o in objs:
    if "CanopyShadowProxy" in o.name:
        old_proxies.append(o)
    else:
        keep_objs.append(o)
        if "Foliage" in o.name:
            foliage_o = o

for p in old_proxies:
    bpy.data.objects.remove(p, do_unlink=True)

if foliage_o is not None:
    mw = foliage_o.matrix_world
    # Sample real hanging willow foliage vertices in upper/mid crown (Z >= 2.2m) to place lacy shadow wisps
    cand_pts = []
    step = max(1, len(foliage_o.data.vertices) // 2400)
    for idx in range(0, len(foliage_o.data.vertices), step):
        wp = mw @ foliage_o.data.vertices[idx].co
        if wp.z >= 2.35:
            cand_pts.append(wp)
    rng = random.Random(2026)
    rng.shuffle(cand_pts)
    chosen = []
    # Poisson-like spacing (min 0.24m apart) -> even, airy, feathery willow canopy shadow with ZERO solid round balls!
    for p in cand_pts:
        if len(chosen) >= 360:
            break
        ok = True
        for q in chosen:
            if (p - q).length_squared < 0.24 * 0.24:
                ok = False
                break
        if ok:
            chosen.append(p)

    mesh_p = bpy.data.meshes.new("willow_CanopyShadowProxy")
    obj_p = bpy.data.objects.new("willow_CanopyShadowProxy", mesh_p)
    bpy.context.scene.collection.objects.link(obj_p)
    bm = bmesh.new()
    for p in chosen:
        # Crossed tiny slender drooping leaf strip (4 tris per wisp, thin 0.14m x 0.42m -> lacy shadow, zero blobs!)
        yaw = rng.uniform(0.0, math.tau)
        tilt = rng.uniform(-0.18, 0.18)
        w = rng.uniform(0.11, 0.16)
        h = rng.uniform(0.32, 0.48)
        for ang in (yaw, yaw + math.pi * 0.5):
            rot = Matrix.Rotation(ang, 3, 'Z') @ Matrix.Rotation(tilt, 3, 'X')
            v0 = bm.verts.new(p + rot @ Vector((-w * 0.5, 0.0,  h * 0.5)))
            v1 = bm.verts.new(p + rot @ Vector(( w * 0.5, 0.0,  h * 0.5)))
            v2 = bm.verts.new(p + rot @ Vector(( w * 0.35, 0.0, -h * 0.5)))
            v3 = bm.verts.new(p + rot @ Vector((-w * 0.35, 0.0, -h * 0.5)))
            bm.faces.new((v0, v1, v2, v3))
    bm.to_mesh(mesh_p)
    bm.free()
    mat_p = bpy.data.materials.new("Mat_CanopyShadowProxy")
    obj_p.data.materials.append(mat_p)
    keep_objs.append(obj_p)
    print(f"Willow lacy shadow proxy created: {len(chosen)} wisps = {len(obj_p.data.polygons)*2} tris")

strip_packed_textures(keep_objs)
save_glb(keep_objs, out)
print(f"willow.glb size: {os.path.getsize(out)/1024/1024:.2f} MB")

# -------------------------------------------------------------------------
# 2. POLISH tea_stall.glb & produce_stall.glb
#    - Strip 22MB packed uncompressed 2K PNGs (Godot binds shared rough_linen PBR shader!)
#    - Silhouette-preserving decimation on ropes, canopies, timber & baskets (112k -> ~32k tris!)
# -------------------------------------------------------------------------
stall_decimate_rules = {
    "Stall_Hemp":       0.35,
    "Stall_Indigo":     0.26,
    "Stall_Flax":       0.30,
    "DarkCedar":        0.34,
    "Stall_Wicker":     0.38,
    "Stall_PaleStems":  0.38,
    "Stall_BokChoy":    0.55,
    "Stall_DarkClay":   0.50,
    "Stall_Linen":      0.48,
}

for fn in ("tea_stall.glb", "produce_stall.glb"):
    bak, out = ensure_backup(fn)
    objs = load_glb(bak)
    before_tris = sum(len(o.data.polygons) for o in objs)
    for o in objs:
        for key, ratio in stall_decimate_rules.items():
            if key in o.name:
                decimate_obj(o, ratio)
                break
    after_tris = sum(len(o.data.polygons) for o in objs)
    strip_packed_textures(objs)
    save_glb(objs, out)
    print(f"{fn}: {before_tris} -> {after_tris} tris | size: {os.path.getsize(out)/1024/1024:.2f} MB")

# Clean up redundant auto-extracted bloated textures in assets/models/ (now bound cleanly via assets/textures/pbr/!)
redundant_files = [
    "willow_maple_bark_albedo.jpg",
    "willow_maple_bark_arm.png",
    "willow_maple_bark_normal.png",
    "tea_stall_Mat_Stall_Binding_DyedLinen.png",
    "tea_stall_Mat_Stall_Indigo_DyedLinen.png",
    "tea_stall_rough_linen_arm.png",
    "tea_stall_rough_linen_normal.jpg",
    "produce_stall_Mat_Stall_Binding_DyedLinen.png",
    "produce_stall_Mat_Stall_Flax_DyedLinen.png",
    "produce_stall_rough_linen_arm.png",
    "produce_stall_rough_linen_normal.jpg",
]
removed = 0
for rf in redundant_files:
    for ext in ("", ".import"):
        fp = os.path.join(MODELS_DIR, rf + ext)
        if os.path.exists(fp):
            os.remove(fp)
            removed += 1
print(f"Removed {removed} redundant unpacked model texture files from assets/models/")
print("POLISH_MARKET_AND_WILLOW_DONE")
