@tool
extends Node3D

const FINISH := preload("res://shaders/shop_display.gdshader")

func _ready() -> void:
	# 从原始 GLB 读取定色，同一组货物共享同名材质，避免覆盖其他店铺。
	var finishes := {}
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for index in range(part.mesh.get_surface_count()):
			var source := part.mesh.surface_get_material(index) as StandardMaterial3D
			if source == null or not source.resource_name.begins_with("Mat_Trade_"):
				continue
			var slot := source.resource_name.trim_prefix("Mat_Trade_").get_slice(".", 0)
			# 单层酒旗沿用 GLB 双面布料，背面同样可见。
			if slot.ends_with("_Silk"):
				continue
			if not finishes.has(slot):
				var finish := ShaderMaterial.new()
				finish.shader = FINISH
				finish.set_shader_parameter("pigment", source.albedo_color)
				finish.set_shader_parameter("timber", slot in ["oak", "knot", "honey"])
				if slot in ["ember", "hot"]:
					finish.set_shader_parameter("heat", 4.0 if slot == "hot" else 2.0)
				finishes[slot] = finish
			part.set_surface_override_material(index, finishes[slot])
