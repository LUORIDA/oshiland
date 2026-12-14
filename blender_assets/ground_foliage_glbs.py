import bpy, os, shutil, math
from mathutils import Vector

MODELS_DIR = r"d:\project\XianxiaHD2D\assets\models"
BACKUP_DIR = r"d:\project\XianxiaHD2D\blender_assets\backup_orig_glbs"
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

def print_bounds(tag, objs):
    bpy.context.view_layer.update()
    print(f"=== {tag} ===")
    for o in objs:
        mw = o.matrix_world
        if len(o.data.vertices) < 12000:
            vs = [mw @ v.co for v in o.data.vertices]
        else:
            vs = [mw @ Vector(c) for c in o.bound_box]
        xs = [v.x for v in vs]; ys = [v.y for v in vs]; zs = [v.z for v in vs]
        print(f"  {o.name}: X=[{min(xs):.2f},{max(xs):.2f}] Y=[{min(ys):.2f},{max(ys):.2f}] Z(up)=[{min(zs):.2f},{max(zs):.2f}]")

# -------------------------------------------------------------------------
# 1. FIX mossy_rock_grass.glb (Drop floating boulders + deep buried granite base + tight grounded grass)
# -------------------------------------------------------------------------
bak, out = ensure_backup("mossy_rock_grass.glb")
objs = load_glb(bak)

rock_drops = {
    "MossyBoulder_Main":  0.38,
    "MossyBoulder_Side1": 0.18,
    "MossyBoulder_Side2": 0.11,
}

for o in objs:
    mw = o.matrix_world.copy()
    mwi = mw.inverted()
    me = o.data

    if o.name.startswith("MossyBoulder_"):
        drop = 0.20
        for k, v in rock_drops.items():
            if o.name.startswith(k):
                drop = v
                break
        # First measure world bounds before deforming
        wpts = [mw @ v.co for v in me.vertices]
        z_min = min(p.z for p in wpts) - drop
        z_max = max(p.z for p in wpts) - drop
        cx = sum(p.x for p in wpts) / len(wpts)
        cy = sum(p.y for p in wpts) / len(wpts)
        # Equator threshold: lower ~55% of rock stretches smoothly down to deep buried base (-0.65m)
        z_eq = z_min + (z_max - z_min) * 0.52

        for v in me.vertices:
            wp = mw @ v.co
            wp.z -= drop
            if wp.z < z_eq:
                t = max(0.0, min(1.0, (z_eq - wp.z) / max(0.05, z_eq - z_min)))
                wp.z -= 0.62 * (t ** 1.30)
                flare = 1.0 + 0.14 * t
                wp.x = cx + (wp.x - cx) * flare
                wp.y = cy + (wp.y - cy) * flare
            v.co = mwi @ wp
        me.update()

    elif o.name.startswith("True3D_GrassClumps"):
        for v in me.vertices:
            wp = mw @ v.co
            wp.x *= 0.76
            wp.y *= 0.76
            r = math.hypot(wp.x, wp.y)
            # Embed grass root tips below ground & slightly follow gentle convex rock-mound slope
            wp.z -= 0.06 + max(0.0, r - 0.65) * 0.06
            v.co = mwi @ wp
        me.update()

    elif o.name.startswith("True3D_FallenLeaves"):
        for v in me.vertices:
            wp = mw @ v.co
            wp.x *= 0.74
            wp.y *= 0.74
            r = math.hypot(wp.x, wp.y)
            wp.z = wp.z * 0.5 + 0.008 - max(0.0, r - 0.65) * 0.05
            v.co = mwi @ wp
        me.update()

print_bounds("mossy_rock_grass.glb (FIXED)", objs)
save_glb(objs, out)

# -------------------------------------------------------------------------
# 2. FIX maple_tree.glb (Deep cliff-anchoring granite base down to Z=-1.35m + plunging root tips)
# -------------------------------------------------------------------------
bak, out = ensure_backup("maple_tree.glb")
objs = load_glb(bak)

for o in objs:
    mw = o.matrix_world.copy()
    mwi = mw.inverted()
    me = o.data

    if o.name.startswith("Maple_AnchorRock"):
        for v in me.vertices:
            wp = mw @ v.co
            if wp.z < 0.38:
                t = max(0.0, min(1.0, (0.38 - wp.z) / 0.38))
                wp.z -= 1.38 * (t ** 1.28)
                flare = 1.0 + 0.20 * t
                wp.x *= flare
                wp.y *= flare
            v.co = mwi @ wp
        me.update()

    elif o.name.startswith("Maple_HeroTrunk"):
        for v in me.vertices:
            wp = mw @ v.co
            if wp.z < 0.34:
                t = max(0.0, min(1.0, (0.34 - wp.z) / 0.34))
                r = math.hypot(wp.x, wp.y)
                wp.z -= (0.20 + 0.45 * min(1.5, r)) * (t ** 1.35)
            v.co = mwi @ wp
        me.update()

print_bounds("maple_tree.glb (FIXED)", objs)
save_glb(objs, out)

# -------------------------------------------------------------------------
# 3. FIX huangshan_pine.glb (Plunging mountain-gripping pine roots + deep buried trunk base down to Z=-1.45m)
# -------------------------------------------------------------------------
bak, out = ensure_backup("huangshan_pine.glb")
objs = load_glb(bak)

for o in objs:
    mw = o.matrix_world.copy()
    mwi = mw.inverted()
    me = o.data

    if o.name.startswith("Pine_HeroTrunk"):
        for v in me.vertices:
            wp = mw @ v.co
            if wp.z < 0.64:
                t = max(0.0, min(1.0, (0.64 - wp.z) / 0.64))
                r = math.hypot(wp.x, wp.y)
                # Central trunk base plunges -0.48m underground; wide outer roots arc downward to -1.48m gripping slopes!
                wp.z -= (0.48 + 0.62 * min(1.65, r)) * (t ** 1.42)
            v.co = mwi @ wp
        me.update()

print_bounds("huangshan_pine.glb (FIXED)", objs)
save_glb(objs, out)

print("ALL_3_GLBS_GROUNDED_SUCCESSFULLY")
