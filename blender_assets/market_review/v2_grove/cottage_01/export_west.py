"""使用已定色的独立 Blender 原稿，导出西坡民居和匹配的色阶数据。"""
from pathlib import Path
import bpy

project = Path(__file__).resolve().parents[4]
house = bpy.data.collections["西坡民居 · 组合件"]
bpy.ops.object.select_all(action="DESELECT")
# 只合并静态网格。门、灯、入口定位保留独立变换，地砖保留原来的实体高差。
for obj in house.objects:
    if obj.type == 'MESH' and not obj.name.startswith(("09_Door", "14_Lantern")):
        obj.select_set(True)
bpy.context.view_layer.objects.active = house.objects["01_Foundation"]
bpy.ops.object.join()
body = bpy.context.active_object
body.name = "WestCottageExterior"
body.data.name = body.name
materials = {}
for obj in house.objects:
    obj.select_set(True)
    if obj.type == "MESH":
        for mat in obj.data.materials:
            materials[mat.name] = mat

# 直接从 Blender 读色阶，避免 Godot 维护另一份木色。
rows = ["# 从西坡民居原稿生成，改色后用 export_west.py 更新。", "extends RefCounted", "", "const FINISHES := {"]
for name, mat in sorted(materials.items()):
    mat.name = name.replace("Mat_", "Mat_West_")
    nodes = mat.node_tree.nodes
    tex = next((n.image.name for n in nodes if n.type == "TEX_IMAGE"), "")
    ramp = next((n.color_ramp for n in nodes if n.type == "VALTORGB"), None)
    stops = [(e.color, e.position) for e in ramp.elements] if ramp else [(mat.diffuse_color, 0)]
    strength = nodes.get("Principled BSDF").inputs["Emission Strength"].default_value
    tones = ", ".join("Vector4(%.6f, %.6f, %.6f, %.4f)" % (*c[:3], t) for c,t in stops)
    rows.append(f'\t"{mat.name}": ["{tex}", {strength:.3f}, [{tones}]],')
rows.append("}")
(project / "scripts/west_cottage_colors.gd").write_text("\n".join(rows)+"\n", encoding="utf8")
bpy.ops.export_scene.gltf(filepath=str(project / "assets/models/qinglan_west_cottage.glb"),
                          use_selection=True, export_format="GLB", export_extras=True,
                          export_image_format="NONE", export_texcoords=True)

