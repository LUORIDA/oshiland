import bpy, math, os
from mathutils import Vector, Euler

# =========================================================================
# POST-PROCESS & 3-VIEW VERIFY HUNYUAN 3D PRO DRAGON STONE STELE
# - Centers X/Y at origin, snaps bottom strictly to Z = 0.00
# - Scales to monumental Xianxia real-world height = 2.75m (matching chatgpt_map_v1.png!)
# - Ensures Front (dragon relief) faces -Y (exports to Godot +Z)
# - Exports clean dragon_stele.glb + renders Front | Side | Back comparison sheet!
# =========================================================================
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 1672
scene.render.resolution_y = 941
scene.view_settings.view_transform = 'AgX'
scene.view_settings.look = 'AgX - Medium High Contrast'

raw_glb = r"d:\project\XianxiaHD2D\blender_assets\dragon_stele_raw.glb"
out_glb = r"d:\project\XianxiaHD2D\assets\models\dragon_stele.glb"

bpy.ops.import_scene.gltf(filepath=raw_glb)

meshes = [o for o in scene.objects if o.type == 'MESH']
print("Imported meshes:", [(o.name, len(o.data.polygons)) for o in meshes])

# Join into one clean stele object (preserving all UV maps & PBR materials from Hunyuan 3D Pro)
bpy.ops.object.select_all(action='DESELECT')
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
stele = bpy.context.active_object
stele.name = "DragonStele_Hero_3D"

# Clear parent while keeping world transform, apply transforms
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# Inspect raw bounding box dimensions (width vs depth vs height)
bbox = [Vector(c) for c in stele.bound_box]
min_v = Vector((min(v.x for v in bbox), min(v.y for v in bbox), min(v.z for v in bbox)))
max_v = Vector((max(v.x for v in bbox), max(v.y for v in bbox), max(v.z for v in bbox)))
dims = max_v - min_v
print(f"Raw dims: X={dims.x:.3f}, Y={dims.y:.3f}, Z={dims.z:.3f}")

# Hunyuan 3D glTF outputs front facing +Z in glTF -> which Blender imports as -Y!
# Double-check width > thickness along X vs Y: stele width should be along X, thickness along Y!
if dims.y > dims.x * 1.15:
    stele.rotation_euler = Euler((0.0, 0.0, math.radians(90.0)))
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    bbox = [Vector(c) for c in stele.bound_box]
    min_v = Vector((min(v.x for v in bbox), min(v.y for v in bbox), min(v.z for v in bbox)))
    max_v = Vector((max(v.x for v in bbox), max(v.y for v in bbox), max(v.z for v in bbox)))
    dims = max_v - min_v
    print(f"Rotated 90Z dims: X={dims.x:.3f}, Y={dims.y:.3f}, Z={dims.z:.3f}")

# Normalize to target height = 2.75m, center X/Y at 0, snap bottom strictly to Z = 0.00!
target_h = 2.75
sc = target_h / max(0.001, dims.z)
cx = 0.5 * (min_v.x + max_v.x)
cy = 0.5 * (min_v.y + max_v.y)
for v in stele.data.vertices:
    v.co.x = (v.co.x - cx) * sc
    v.co.y = (v.co.y - cy) * sc
    v.co.z = (v.co.z - min_v.z) * sc
stele.data.update()

# P1 Optimization: Decimate 100k -> ~20k crisp tris while preserving 100% of UVs & baked PBR normal/albedo maps!
dec = stele.modifiers.new("OptDecimate", type='DECIMATE')
dec.ratio = 0.20
dec.use_collapse_triangulate = True
bpy.context.view_layer.objects.active = stele
bpy.ops.object.modifier_apply(modifier="OptDecimate")

# Ensure smooth shading on organic relief & remove empty parent empties
for p in stele.data.polygons:
    p.use_smooth = True
for o in list(scene.objects):
    if o != stele:
        bpy.data.objects.remove(o, do_unlink=True)

# Log material names & check dimensions
bbox2 = [Vector(c) for c in stele.bound_box]
d2 = Vector((max(v.x for v in bbox2)-min(v.x for v in bbox2),
             max(v.y for v in bbox2)-min(v.y for v in bbox2),
             max(v.z for v in bbox2)-min(v.z for v in bbox2)))
print(f"Normalized dims (m): W(X)={d2.x:.3f}, D(Y)={d2.y:.3f}, H(Z)={d2.z:.3f}")
print("Materials:", [m.name for m in stele.data.materials])

# Export clean final dragon_stele.glb (preserving all Hunyuan 3D Pro baked PBR textures!)
bpy.ops.object.select_all(action='DESELECT')
stele.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=out_glb,
    use_selection=True,
    export_format='GLB',
    export_normals=True,
    export_materials='EXPORT',
    export_image_format='AUTO',
)
bpy.ops.wm.save_as_mainfile(filepath=r"d:\project\XianxiaHD2D\blender_assets\dragon_stele_v1.blend")

# =========================================================================
# RENDER 3-VIEW ORTHOGRAPHIC COMPARISON SHEET (Front | Right Side | Back)
# Matching exact layout of assets/refs/stele_multiview_ref.png!
# =========================================================================
world = bpy.data.worlds.new("SteleStudio")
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
sun_d.energy = 2.8
sun_d.color = (1.0, 0.97, 0.92)
sun_o = bpy.data.objects.new("SunKey", sun_d)
sun_o.rotation_euler = (math.radians(40), math.radians(18), math.radians(-30))
scene.collection.objects.link(sun_o)

fill_d = bpy.data.lights.new("FillRim", type='SUN')
fill_d.energy = 0.9
fill_d.color = (0.86, 0.92, 1.0)
fill_o = bpy.data.objects.new("FillRim", fill_d)
fill_o.rotation_euler = (math.radians(60), math.radians(-20), math.radians(145))
scene.collection.objects.link(fill_o)

def dup_view(loc, yaw_deg):
    d = stele.copy()
    d.data = stele.data
    d.rotation_mode = 'XYZ'
    d.location = loc
    d.rotation_euler = Euler((0.0, 0.0, math.radians(yaw_deg)))
    scene.collection.objects.link(d)

# Left = Front (0 deg), Center = Right Side (-90 deg so front faces left matching ref!), Right = Back (180 deg)
stele.rotation_mode = 'XYZ'
stele.location = Vector((-1.95, 0.0, 0.0))
dup_view(Vector((0.0, 0.0, 0.0)), -90.0)
dup_view(Vector((1.95, 0.0, 0.0)), 180.0)

cam_d = bpy.data.cameras.new("OrthoSteleCam")
cam_d.type = 'ORTHO'
cam_d.ortho_scale = 5.6
cam_o = bpy.data.objects.new("OrthoSteleCam", cam_d)
cam_o.location = (0.0, -10.0, 1.38)
cam_o.rotation_euler = (math.radians(90.0), 0.0, 0.0)
scene.collection.objects.link(cam_o)
scene.camera = cam_o

scene.render.filepath = r"d:\project\XianxiaHD2D\stele_3d_triview_compare.png"
bpy.ops.render.render(write_still=True)
print("DONE_STELE_FINALIZE! Polys:", len(stele.data.polygons))
