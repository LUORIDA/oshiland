import bpy, os
from mathutils import Vector

bpy.ops.wm.open_mainfile(filepath=r"d:\project\XianxiaHD2D\blender_assets\foliage_showcase_v2.blend")
out_dir = r"d:\project\XianxiaHD2D\assets\models"
os.makedirs(out_dir, exist_ok=True)

exports = [
    ("01_RedMapleTree",       Vector((-4.8, 0.0, 0.0)), "maple_tree.glb"),
    ("02_HuangshanPine",      Vector(( 0.4, 0.0, 0.0)), "huangshan_pine.glb"),
    ("03_MossyRockAndGrass",  Vector(( 5.4, 0.0, 0.0)), "mossy_rock_grass.glb"),
]

for col_name, origin, fname in exports:
    col = bpy.data.collections.get(col_name)
    if not col:
        print("Missing collection:", col_name)
        continue
    # Apply DataTransfer normals cleanly and shift objects to local origin (0,0,0)
    objs = [o for o in col.objects if o.type == 'MESH' and not o.hide_render]
    saved_locs = {}
    for o in objs:
        saved_locs[o] = o.location.copy()
        # Apply modifiers (like FluffyNormals DATA_TRANSFER) before moving so world-space transfer stays intact!
        bpy.ops.object.select_all(action='DESELECT')
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        for mod in list(o.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception as e:
                print("Mod apply skip:", o.name, mod.name, e)
    for o in objs:
        o.location = saved_locs[o] - origin

    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)

    out_path = os.path.join(out_dir, fname)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        use_selection=True,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_attributes=True,
    )
    print(f"Exported {fname} ({len(objs)} meshes) -> {out_path}")

    # Restore original showcase positions
    for o in objs:
        o.location = saved_locs[o]
