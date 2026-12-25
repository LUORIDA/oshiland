class_name XianxiaGreyboxV2Builder
extends Node3D

# 《无日港》-style 2.0 Asymmetric World Greybox Builder
# - Loads world_v2_greybox.glb with clean architectural scale-grid shading (1m & 5m lines + slope rock tint)
# - Enforces strict Hard-Base vs Free-Eave collision rule:
#     * GB_Terrain, GB_Paths_And_Stairs, GB_BuildingBases_SOLID -> SOLID physics trimesh
#     * GB_Roofs_And_Eaves_NOCOL, GB_Trees_*_NOCOL, GB_Water_NOCOL -> visual only, ZERO snagging!

const GREYBOX_SHADER_SRC := """
shader_type spatial;
render_mode cull_back, diffuse_lambert;

uniform vec4 base_col : source_color = vec4(0.45, 0.54, 0.42, 1.0);
uniform vec4 slope_col : source_color = vec4(0.36, 0.40, 0.43, 1.0);
uniform bool show_slope = false;
uniform float grid_strength = 0.22;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 col = base_col.rgb;
	if (show_slope) {
		float steep = 1.0 - smoothstep(0.62, 0.86, n.y);
		col = mix(col, slope_col.rgb, steep);
	}
	// Crisp 1m minor & 5m major architectural scale grid lines for instant spatial proportion reading
	vec2 g1 = abs(fract(wp.xz - 0.5) - 0.5) / max(fwidth(wp.xz), vec2(0.002));
	float line1 = 1.0 - min(min(g1.x, g1.y), 1.0);
	vec2 g5 = abs(fract(wp.xz * 0.2 - 0.5) - 0.5) / max(fwidth(wp.xz * 0.2), vec2(0.002));
	float line5 = 1.0 - min(min(g5.x, g5.y), 1.0);
	float top_mask = smoothstep(0.35, 0.75, n.y);
	col = mix(col, col * 0.78, line1 * grid_strength * top_mask);
	col = mix(col, col * 0.62, line5 * grid_strength * 1.4 * top_mask);
	ALBEDO = col;
	ROUGHNESS = 0.90;
}
"""

var _gb_shader: Shader

func _make_gb_mat(col: Color, show_slope := false, grid_s := 0.20, slope_c := Color(0.35, 0.39, 0.43)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _gb_shader
	m.set_shader_parameter("base_col", col)
	m.set_shader_parameter("slope_col", slope_c)
	m.set_shader_parameter("show_slope", show_slope)
	m.set_shader_parameter("grid_strength", grid_s)
	return m

func build_greybox_world() -> void:
	name = "GreyboxV2World"
	_gb_shader = Shader.new()
	_gb_shader.code = GREYBOX_SHADER_SRC

	var packed := load("res://assets/models/world_v2_greybox.glb") as PackedScene
	if packed == null:
		push_error("Missing res://assets/models/world_v2_greybox.glb")
		return
	var root := packed.instantiate()
	root.name = "WorldV2GreyboxRoot"
	add_child(root)

	var mat_terrain := _make_gb_mat(Color("#5d7556"), true, 0.22, Color("#4a5359"))
	var mat_path    := _make_gb_mat(Color("#c4bfb0"), false, 0.28)
	var mat_solid   := _make_gb_mat(Color("#c6754e"), false, 0.14)
	var mat_roof := StandardMaterial3D.new()
	mat_roof.albedo_color = Color(0.92, 0.87, 0.74, 0.56)
	mat_roof.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_roof.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_roof.roughness = 0.85

	var mat_water := StandardMaterial3D.new()
	mat_water.albedo_color = Color(0.20, 0.58, 0.65, 0.76)
	mat_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_water.roughness = 0.22

	var mat_pine   := _make_gb_mat(Color("#2d5234"), false, 0.0)
	var mat_maple  := _make_gb_mat(Color("#b63e28"), false, 0.0)
	var mat_willow := _make_gb_mat(Color("#698c3e"), false, 0.0)
	var mat_camph  := _make_gb_mat(Color("#3a6a38"), false, 0.0)

	var solid_count := 0
	var nocol_count := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var nm := mi.name
			var is_solid := false
			if nm.begins_with("GB_Terrain"):
				mi.material_override = mat_terrain
				is_solid = true
			elif nm.begins_with("GB_Paths_And_Stairs"):
				mi.material_override = mat_path
				is_solid = true
			elif nm.begins_with("GB_BuildingBases_SOLID"):
				mi.material_override = mat_solid
				is_solid = true
			elif nm.begins_with("GB_Roofs_And_Eaves"):
				mi.material_override = mat_roof
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif nm.begins_with("GB_Water"):
				mi.material_override = mat_water
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif nm.begins_with("GB_Trees_Pine"):
				mi.material_override = mat_pine
			elif nm.begins_with("GB_Trees_Maple"):
				mi.material_override = mat_maple
			elif nm.begins_with("GB_Trees_Willow"):
				mi.material_override = mat_willow
			elif nm.begins_with("GB_Trees_Camphor"):
				mi.material_override = mat_camph

			if is_solid:
				mi.create_trimesh_collision()
				solid_count += 1
			else:
				nocol_count += 1

	print("GREYBOX_V2_BUILT solid_meshes=%d nocol_meshes=%d" % [solid_count, nocol_count])
