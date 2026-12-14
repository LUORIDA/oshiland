extends Node3D
class_name XianxiaWorldBuilder

var cloud_mat: ShaderMaterial
var aura_taiji_mat: ShaderMaterial

# REAL CC0 2K PHOTOSCANNED PBR MATERIAL SUITES (Poly Haven + World-Space Weathering Shaders!)
var market_inn: Node3D
var _inn_exterior: Array[MeshInstance3D] = []
var _inn_cutaway := false
var _inn_lamp: OmniLight3D
var _inn_visitor: Node3D
var mat_inn_lime: ShaderMaterial
var mat_inn_wood: ShaderMaterial
var mat_inn_window: StandardMaterial3D
var mat_market_slate: ShaderMaterial
var _legacy_paving: Array[MeshInstance3D] = []
var mat_pavers: ShaderMaterial
var mat_carved_stone: ShaderMaterial
var mat_cliff_rock: ShaderMaterial
var mat_boulder_rock: ShaderMaterial
var mat_bark_maple: ShaderMaterial
var mat_bark_pine: ShaderMaterial
var mat_bark_willow: ShaderMaterial
var mat_bark_camphor: ShaderMaterial

# Aged Market Stall Woven Linen & Weathered Ceramic/Goods Materials (shared PBR, 0 VRAM bloat!)
var mat_stall_indigo: ShaderMaterial
var mat_stall_flax: ShaderMaterial
var mat_stall_binding: ShaderMaterial
var mat_stall_linen: ShaderMaterial
var mat_stall_terracotta: ShaderMaterial
var mat_stall_charcoal: ShaderMaterial
var mat_stall_ochre: ShaderMaterial
var mat_cloth_red: ShaderMaterial
var mat_stall_hemp: StandardMaterial3D
var mat_stall_wicker: Material
var mat_bamboo_steamer: Material
var mat_stall_celadon: Material
var mat_stall_darkclay: Material
var mat_stall_jarclay: Material
var mat_stall_iron: Material
var mat_forge_coal: StandardMaterial3D
var mat_forge_embers: StandardMaterial3D
var mat_stall_bokchoy_g: StandardMaterial3D
var mat_stall_bokchoy_l: StandardMaterial3D
var mat_stall_carrot: StandardMaterial3D
var mat_stall_eggplant: StandardMaterial3D
var mat_stall_radish: StandardMaterial3D
var mat_stall_stems: StandardMaterial3D

# Aged Pavilion Photoscanned Wood, Lacquer, Glazed Ceramic & Antique Bronze-Gold Materials!
var mat_vermilion: ShaderMaterial
var mat_cedar: ShaderMaterial
var mat_roof_tile: ShaderMaterial
var mat_roof_ridge: ShaderMaterial
var mat_inn_roof: ShaderMaterial
var mat_enclosure_roof: ShaderMaterial
var mat_pixel_stone: ShaderMaterial
var mat_smithy_floor: ShaderMaterial
var mat_step_granite: ShaderMaterial
var mat_town_atlas: ShaderMaterial
var mat_town_atlas_emit: ShaderMaterial
var mat_parapet_shrub: ShaderMaterial
var mat_gold: ShaderMaterial
var mat_lantern: Material

# Stylized True-3D Volumetric Foliage Materials (Cloud-Dome Smooth Normals + Backlight + Breeze)
var mat_maple_leaves: ShaderMaterial
var mat_pine_needles: ShaderMaterial
var mat_willow_leaves: ShaderMaterial
var mat_camphor_leaves: ShaderMaterial
var mat_grass_3d: ShaderMaterial
var mat_fallen_maple: ShaderMaterial

var scene_cliff_base: PackedScene
var scene_pavilion: PackedScene
var scene_maple: PackedScene
var scene_pine: PackedScene
var scene_camphor: PackedScene
var scene_rock_grass: PackedScene
var scene_dragon_stele: PackedScene
var scene_mountain_clearing: PackedScene

# Real Poly Haven PBR 3-Layer Terrain Splat Material for Mountain Foot Clearing
var mat_terrain_splat: ShaderMaterial

# Animated Pavilion Celestial Armillary Sphere (浑天仪) + warm lantern & blacksmith forge pulse
var armillary_rings: Array[Node3D] = []
var armillary_core: Node3D
var pavilion_center_light: OmniLight3D
var forge_fire_light: OmniLight3D
var world_time := 0.0

const RING_SPEEDS := [
	Vector3(0.18, 0.36, 0.06),
	Vector3(-0.24, 0.28, 0.14),
	Vector3(0.32, -0.22, 0.18),
	Vector3(-0.16, 0.44, -0.26),
	Vector3(0.42, -0.34, 0.30),
]

# Exact synchronous 3D terrain & cliff mesh sampler (2.5m XZ buckets) -> ZERO floating trees, rocks, or grass!
const GROUND_CELL_SIZE := 2.5
var _ground_tri_buckets: Dictionary = {}
var _ground_snap_hits := 0
var _ground_snap_total := 0

var pixel_style := true

func build_world(use_pixels := true) -> void:
	pixel_style = use_pixels
	_load_3d_assets()
	_init_materials()
	_build_silky_cloud_sea()
	_build_unified_cliff_and_pavilion()
	_build_mountain_foot_clearing()
	_build_true3d_trees_and_grounded_foliage()
	_build_atmosphere_particles()
	# Free the startup triangle index after all trees and boulders are grounded.
	_ground_tri_buckets.clear()
	print("GROUND_SNAP_SUMMARY grounded=%d/%d" % [_ground_snap_hits, _ground_snap_total])

func _process(delta: float) -> void:
	world_time += delta
	_update_inn_cutaway()
	# Smooth independent multi-axis orbital precession for all 5 golden Armillary Sphere rings!
	for i in range(armillary_rings.size()):
		var ring := armillary_rings[i]
		if ring != null and is_instance_valid(ring):
			var sp: Vector3 = RING_SPEEDS[i % RING_SPEEDS.size()]
			ring.rotate_x(sp.x * delta)
			ring.rotate_y(sp.y * delta)
			ring.rotate_z(sp.z * delta)
	if armillary_core != null and is_instance_valid(armillary_core):
		var sc := 1.0 + sin(world_time * 2.6) * 0.08
		armillary_core.scale = Vector3.ONE * sc
	if pavilion_center_light != null and is_instance_valid(pavilion_center_light):
		pavilion_center_light.light_energy = 5.3 + sin(world_time * 2.6) * 0.38
	if forge_fire_light != null and is_instance_valid(forge_fire_light):
		forge_fire_light.light_energy = 2.35 + sin(world_time * 6.8) * 0.24 + sin(world_time * 13.4) * 0.12

func _load_3d_assets() -> void:
	scene_cliff_base        = load("res://assets/models/cliff_terrace_base.glb")
	scene_pavilion          = load("res://assets/models/pavilion_hero_v1.glb")
	scene_maple             = load("res://assets/models/maple_tree.glb")
	scene_camphor           = load("res://assets/models/camphor_tree.glb")
	scene_pine              = load("res://assets/models/huangshan_pine.glb")
	scene_rock_grass        = load("res://assets/models/mossy_rock_grass.glb")
	scene_dragon_stele      = load("res://assets/models/dragon_stele.glb")
	scene_mountain_clearing = load("res://assets/models/mountain_foot_clearing.glb")

func _make_weathered_stone(sh: Shader, prefix: String, moss_alb: Texture2D, moss_nrm: Texture2D,
		tint: Color, uv_sc: float, nrm_str: float, moss_amt: float, moss_slope: float,
		damp_h: float, damp_str: float, rough_m: float, rough_b: float, macro_v: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", load("res://assets/textures/pbr/%s_albedo.jpg" % prefix))
	m.set_shader_parameter("normal_tex", load("res://assets/textures/pbr/%s_normal.png" % prefix))
	m.set_shader_parameter("arm_tex",    load("res://assets/textures/pbr/%s_arm.jpg" % prefix))
	m.set_shader_parameter("moss_albedo_tex", moss_alb)
	m.set_shader_parameter("moss_normal_tex", moss_nrm)
	m.set_shader_parameter("tint_color", tint)
	m.set_shader_parameter("moss_tint", Color(0.56, 0.76, 0.34))
	m.set_shader_parameter("uv_scale", uv_sc)
	m.set_shader_parameter("moss_uv_scale", 0.38)
	m.set_shader_parameter("normal_strength", nrm_str)
	m.set_shader_parameter("moss_amount", moss_amt)
	m.set_shader_parameter("moss_slope_min", moss_slope)
	m.set_shader_parameter("damp_height", damp_h)
	m.set_shader_parameter("damp_strength", damp_str)
	m.set_shader_parameter("roughness_mult", rough_m)
	m.set_shader_parameter("roughness_bias", rough_b)
	m.set_shader_parameter("macro_variation", macro_v)
	m.set_shader_parameter("ao_strength", 0.88)
	m.set_shader_parameter("crevice_darken", 0.28)
	return m

func _make_aged_pavilion(sh: Shader, prefix: String, base_c: Color, wear_c: Color,
		tint_b: float, uv_sc: float, nrm_str: float, r_min: float, r_max: float,
		metal: float, coat: float, coat_r: float, wear_amt: float, moss_r: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", load("res://assets/textures/pbr/%s_albedo.jpg" % prefix))
	m.set_shader_parameter("normal_tex", load("res://assets/textures/pbr/%s_normal.png" % prefix))
	m.set_shader_parameter("arm_tex",    load("res://assets/textures/pbr/%s_arm.jpg" % prefix))
	m.set_shader_parameter("base_tint", base_c)
	m.set_shader_parameter("wear_tint", wear_c)
	m.set_shader_parameter("tint_blend", tint_b)
	m.set_shader_parameter("uv_scale", uv_sc)
	m.set_shader_parameter("normal_strength", nrm_str)
	m.set_shader_parameter("roughness_min", r_min)
	m.set_shader_parameter("roughness_max", r_max)
	m.set_shader_parameter("metallic_val", metal)
	m.set_shader_parameter("clearcoat_val", coat)
	m.set_shader_parameter("clearcoat_rough", coat_r)
	m.set_shader_parameter("wear_amount", wear_amt)
	m.set_shader_parameter("moss_roof_amount", moss_r)
	return m

func _init_materials() -> void:
	cloud_mat = ShaderMaterial.new()
	cloud_mat.shader = load("res://shaders/cloud_sea.gdshader")

	aura_taiji_mat = ShaderMaterial.new()
	aura_taiji_mat.shader = load("res://shaders/aura_ring.gdshader")
	aura_taiji_mat.set_shader_parameter("rune_color", Color(1.0, 0.78, 0.34))
	aura_taiji_mat.set_shader_parameter("emission_strength", 1.38)

	_init_surfaces()

func set_pixel_style(enabled: bool) -> void:
	if enabled == pixel_style:
		return
	# Switch the material references in place, including hidden inn sections.
	# Never respawn geometry, rebuild collisions or reset animated props.
	var names := {}
	for prop in get_script().get_script_property_list():
		var key := String(prop.name)
		if key.begins_with("mat_") and get(key) is Material:
			names[get(key)] = key
	pixel_style = enabled
	for slab in _legacy_paving:
		slab.visible = not enabled
	_init_surfaces()
	for item: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if names.has(item.material_override):
			item.material_override = get(names[item.material_override])
		elif item is MeshInstance3D:
			for i in item.get_surface_override_material_count():
				var old: Material = item.get_surface_override_material(i)
				if names.has(old):
					item.set_surface_override_material(i, get(names[old]))
					if enabled and names[old] == "mat_carved_stone":
						_set_tread_frame(item)

# Half-runs include the hidden overlap in the Blender meshes. They affect
# only the painted edge. Physics continues to use the smooth stair ramps.
func _set_tread_frame(mesh: MeshInstance3D) -> void:
	var down: Vector2
	var width := 3.20
	if mesh.name.begins_with("MtnStair1_Step_"):
		down = Vector2(-1.4, 6.4).normalized() * ((8.10 / 18.0 + 0.16) * 0.5)
	elif mesh.name.begins_with("MtnStair2_Step_"):
		down = Vector2.DOWN.rotated(deg_to_rad(-34.0)) * ((5.85 / 12.0 + 0.16) * 0.5)
	elif mesh.name.begins_with("PavConnectStep_"):
		down = Vector2.DOWN.rotated(deg_to_rad(-42.0)) * 0.23
		width = 2.65
	elif mesh.name.begins_with("Stair_Step_"):
		down = Vector2(0.0, 0.22)
		width = 1.85
	else:
		return
	var center := mesh.get_aabb().get_center()
	mesh.set_instance_shader_parameter("tread_frame", Vector4(center.x, center.z, down.x, down.y))
	mesh.set_instance_shader_parameter("tread_width", width)

func _init_surfaces() -> void:
	mat_stall_hemp      = _make_matte_prop(Color(0.52, 0.41, 0.27), 0.94, 0.08)
	mat_stall_wicker    = _make_matte_prop(Color(0.54, 0.39, 0.22), 0.90, 0.10)
	mat_bamboo_steamer  = _make_matte_prop(Color(0.66, 0.50, 0.29), 0.85, 0.12)
	mat_stall_darkclay  = _make_matte_prop(Color(0.28, 0.21, 0.16), 0.78, 0.18)
	mat_stall_jarclay   = _make_matte_prop(Color(0.44, 0.30, 0.19), 0.80, 0.18)
	mat_stall_iron      = _make_matte_prop(Color(0.22, 0.20, 0.19), 0.62, 0.35, 0.72)
	mat_forge_coal      = _make_matte_prop(Color(0.06, 0.055, 0.052), 0.96, 0.04)
	mat_forge_embers    = StandardMaterial3D.new()
	mat_forge_embers.albedo_color = Color(1.0, 0.36, 0.05)
	mat_forge_embers.roughness = 0.76
	mat_forge_embers.emission_enabled = true
	mat_forge_embers.emission = Color(1.0, 0.26, 0.02)
	mat_forge_embers.emission_energy_multiplier = 3.8
	mat_stall_celadon   = _make_matte_prop(Color(0.55, 0.66, 0.56), 0.32, 0.35, 0.0, 0.55)
	mat_stall_bokchoy_g = _make_matte_prop(Color(0.24, 0.42, 0.18), 0.82, 0.12)
	mat_stall_bokchoy_l = _make_matte_prop(Color(0.42, 0.54, 0.28), 0.84, 0.12)
	mat_stall_carrot    = _make_matte_prop(Color(0.72, 0.36, 0.14), 0.82, 0.12)
	mat_stall_eggplant  = _make_matte_prop(Color(0.32, 0.18, 0.30), 0.52, 0.26)
	mat_stall_radish    = _make_matte_prop(Color(0.78, 0.74, 0.62), 0.84, 0.12)
	mat_stall_stems     = _make_matte_prop(Color(0.66, 0.66, 0.44), 0.86, 0.10)

	var lamp_std := StandardMaterial3D.new()
	lamp_std.albedo_color = Color(1.0, 0.78, 0.36)
	lamp_std.emission_enabled = true
	lamp_std.emission = Color(1.0, 0.62, 0.18)
	lamp_std.emission_energy_multiplier = 3.2
	mat_lantern = lamp_std

	mat_inn_window = _make_matte_prop(Color(0.78, 0.55, 0.29), 0.94, 0.05)
	mat_inn_window.emission_enabled = true
	mat_inn_window.emission = Color(1.0, 0.70, 0.33)
	mat_inn_window.emission_energy_multiplier = 0.85

	if pixel_style:
		load("res://scripts/pixel_palette.gd").new().install(self)
		return

	var sh_stone: Shader   = load("res://shaders/weathered_pbr.gdshader")
	var sh_bark: Shader    = load("res://shaders/mossy_pbr.gdshader")
	var sh_pav: Shader     = load("res://shaders/aged_pavilion.gdshader")
	var sh_foliage: Shader = load("res://shaders/stylized_foliage.gdshader")

	var moss_alb: Texture2D = load("res://assets/textures/pbr/moss_overlay_albedo.jpg")
	var moss_nrm: Texture2D = load("res://assets/textures/pbr/moss_overlay_normal.png")

	# 1. Courtyard ancient weathered bluestone slate flagstones (clean calm normal -> ZERO pixel sparkle!)
	mat_pavers = _make_weathered_stone(
		sh_stone, "courtyard_slate", moss_alb, moss_nrm,
		Color(0.86, 0.94, 0.98), 0.40, 0.72, 0.18, 0.72, -1.5, 0.14, 0.90, 0.04, 0.14
	)
	mat_pavers.set_shader_parameter("desaturate_base", 0.78)
	mat_pavers.set_shader_parameter("crevice_darken", 0.34)
	mat_pavers.set_shader_parameter("tex_mip_bias", 0.70)
	mat_pavers.set_shader_parameter("top_projection_only", true)

	# Cool, slightly mossy lane stones against warm rammed earth.
	mat_market_slate = mat_pavers.duplicate()
	mat_market_slate.set_shader_parameter("tint_color", Color(0.92, 1.13, 1.19))
	mat_market_slate.set_shader_parameter("moss_amount", 0.42)
	mat_market_slate.set_shader_parameter("damp_strength", 0.06)

	# 2. Carved pale weathered limestone for balustrades, posts, stairs & pavilion plinth (silky clean carving!)
	mat_carved_stone = _make_weathered_stone(
		sh_stone, "carved_stone", moss_alb, moss_nrm,
		Color(1.06, 1.04, 0.98), 0.40, 0.48, 0.12, 0.74, -0.35, 0.20, 0.94, 0.04, 0.12
	)
	mat_carved_stone.set_shader_parameter("desaturate_base", 0.45)
	mat_carved_stone.set_shader_parameter("tex_mip_bias", 0.85)

	# 3. Stratified Huangshan granite cliff massif & retaining ashlar (sculptural clean stone, zero sandy static!)
	mat_cliff_rock = _make_weathered_stone(
		sh_stone, "cliff_granite", moss_alb, moss_nrm,
		Color(0.95, 0.97, 0.94), 0.20, 0.74, 0.44, 0.56, -2.2, 0.30, 0.94, 0.04, 0.20
	)
	mat_cliff_rock.set_shader_parameter("desaturate_base", 0.32)
	mat_cliff_rock.set_shader_parameter("tex_mip_bias", 1.15)

	# 4. Velvety weathered mossy mountain boulders (replaces noisy white-speckled lichen photo with smooth warm granite + moss!)
	mat_boulder_rock = _make_weathered_stone(
		sh_stone, "cliff_granite", moss_alb, moss_nrm,
		Color(0.84, 0.80, 0.72), 0.30, 0.62, 0.50, 0.54, -0.4, 0.24, 0.94, 0.05, 0.18
	)
	mat_boulder_rock.set_shader_parameter("desaturate_base", 0.22)
	mat_boulder_rock.set_shader_parameter("tex_mip_bias", 1.25)

	# 5. Real Photoscanned Ancient Tree Bark (calm normal strength -> rich bark without micro-pixel buzz!)
	mat_bark_pine = ShaderMaterial.new()
	mat_bark_pine.shader = sh_bark
	mat_bark_pine.set_shader_parameter("albedo_tex", load("res://assets/textures/pbr/pine_bark_albedo.jpg"))
	mat_bark_pine.set_shader_parameter("normal_tex", load("res://assets/textures/pbr/pine_bark_normal.png"))
	mat_bark_pine.set_shader_parameter("arm_tex",    load("res://assets/textures/pbr/pine_bark_arm.jpg"))
	mat_bark_pine.set_shader_parameter("moss_albedo_tex", moss_alb)
	mat_bark_pine.set_shader_parameter("moss_normal_tex", moss_nrm)
	mat_bark_pine.set_shader_parameter("tint_color", Color(1.06, 0.98, 0.90))
	mat_bark_pine.set_shader_parameter("moss_tint", Color(0.54, 0.75, 0.32))
	mat_bark_pine.set_shader_parameter("uv_scale", 0.82)
	mat_bark_pine.set_shader_parameter("normal_strength", 0.78)
	mat_bark_pine.set_shader_parameter("tex_mip_bias", 0.85)
	mat_bark_pine.set_shader_parameter("moss_max_height", 1.30)
	mat_bark_pine.set_shader_parameter("moss_strength", 0.60)

	mat_bark_maple = ShaderMaterial.new()
	mat_bark_maple.shader = sh_bark
	mat_bark_maple.set_shader_parameter("albedo_tex", load("res://assets/textures/pbr/maple_bark_albedo.jpg"))
	mat_bark_maple.set_shader_parameter("normal_tex", load("res://assets/textures/pbr/maple_bark_normal.png"))
	mat_bark_maple.set_shader_parameter("arm_tex",    load("res://assets/textures/pbr/maple_bark_arm.jpg"))
	mat_bark_maple.set_shader_parameter("moss_albedo_tex", moss_alb)
	mat_bark_maple.set_shader_parameter("moss_normal_tex", moss_nrm)
	mat_bark_maple.set_shader_parameter("tint_color", Color(1.08, 1.02, 0.95))
	mat_bark_maple.set_shader_parameter("moss_tint", Color(0.52, 0.72, 0.30))
	mat_bark_maple.set_shader_parameter("uv_scale", 0.78)
	mat_bark_maple.set_shader_parameter("normal_strength", 0.80)
	mat_bark_maple.set_shader_parameter("tex_mip_bias", 0.85)
	mat_bark_maple.set_shader_parameter("moss_max_height", 1.50)
	mat_bark_maple.set_shader_parameter("moss_strength", 0.62)

	mat_bark_willow = mat_bark_maple.duplicate() as ShaderMaterial
	mat_bark_willow.set_shader_parameter("tint_color", Color(0.92, 0.89, 0.82))
	mat_bark_willow.set_shader_parameter("uv_scale", 0.72)
	mat_bark_willow.set_shader_parameter("normal_strength", 0.74)
	mat_bark_willow.set_shader_parameter("moss_max_height", 1.55)
	mat_bark_willow.set_shader_parameter("moss_strength", 0.68)

	mat_bark_camphor = mat_bark_maple.duplicate() as ShaderMaterial
	mat_bark_camphor.set_shader_parameter("tint_color", Color(0.96, 0.90, 0.82))
	mat_bark_camphor.set_shader_parameter("uv_scale", 0.84)
	mat_bark_camphor.set_shader_parameter("normal_strength", 0.76)
	mat_bark_camphor.set_shader_parameter("moss_max_height", 1.35)
	mat_bark_camphor.set_shader_parameter("moss_strength", 0.64)

	# 5b. Weathered Woven Rough-Linen Canopies & Artisanal Market Goods (shares rough_linen PBR -> 0 extra VRAM!)
	var linen_alb: Texture2D = load("res://assets/textures/pbr/rough_linen_albedo.jpg")
	var linen_nrm: Texture2D = load("res://assets/textures/pbr/rough_linen_normal.jpg")
	var linen_arm: Texture2D = load("res://assets/textures/pbr/rough_linen_arm.jpg")
	mat_stall_indigo     = _make_aged_linen(sh_pav, linen_alb, linen_nrm, linen_arm, Color(0.24, 0.35, 0.48), Color(0.35, 0.43, 0.52), 0.74)
	mat_stall_flax       = _make_aged_linen(sh_pav, linen_alb, linen_nrm, linen_arm, Color(0.76, 0.68, 0.54), Color(0.58, 0.50, 0.38), 0.68)
	mat_stall_binding    = _make_aged_linen(sh_pav, linen_alb, linen_nrm, linen_arm, Color(0.66, 0.44, 0.34), Color(0.50, 0.34, 0.26), 0.72)
	mat_stall_linen      = _make_aged_linen(sh_pav, linen_alb, linen_nrm, linen_arm, Color(0.74, 0.66, 0.52), Color(0.56, 0.48, 0.36), 0.66)
	mat_stall_terracotta = _make_aged_linen(sh_pav, linen_alb, linen_nrm, linen_arm, Color(0.56, 0.24, 0.16), Color(0.42, 0.19, 0.13), 0.74)
	mat_stall_charcoal   = _make_aged_linen(sh_pav, linen_alb, linen_nrm, linen_arm, Color(0.21, 0.24, 0.27), Color(0.30, 0.32, 0.34), 0.76)
	mat_stall_ochre      = _make_aged_linen(sh_pav, linen_alb, linen_nrm, linen_arm, Color(0.66, 0.44, 0.19), Color(0.52, 0.34, 0.16), 0.72)
	mat_cloth_red        = _make_aged_linen(sh_pav, linen_alb, linen_nrm, linen_arm, Color(0.56, 0.17, 0.12), Color(0.42, 0.14, 0.10), 0.76)

	# 6. Aged Photoscanned Pavilion Architecture (ZERO flat single-color CG plastic!)
	#    - Vermilion Lacquer Pillars: vertical weathered wood grain + warm cinnabar lacquer coat + subtle peeling patina
	mat_vermilion = _make_aged_pavilion(
		sh_pav, "pavilion_lacquer",
		Color(0.54, 0.135, 0.088), Color(0.28, 0.11, 0.075),
		0.72, 0.85, 0.82, 0.34, 0.72, 0.0, 0.38, 0.28, 0.28, 0.0
	)
	mat_vermilion.set_shader_parameter("vertical_grain", true)
	#    - Dark Aged Cedar Beams, Eave Brackets & Lattice Railings: real Japanese cedar planks grain!
	mat_cedar = _make_aged_pavilion(
		sh_pav, "pavilion_wood",
		Color(0.24, 0.145, 0.095), Color(0.14, 0.09, 0.06),
		0.55, 0.95, 1.05, 0.58, 0.88, 0.0, 0.05, 0.55, 0.26, 0.0
	)
	#    - Glazed Jade-Teal Ceramic Roof Tiles: real ceramic roof tiles + clearcoat glaze + subtle weathered moss!
	mat_roof_tile = _make_aged_pavilion(
		sh_pav, "roof_ceramic",
		Color(0.15, 0.30, 0.28), Color(0.11, 0.20, 0.19),
		0.68, 0.65, 1.15, 0.24, 0.56, 0.06, 0.55, 0.22, 0.24, 0.22
	)
	#    - Carved Stone/Grey Ceramic Roof Ridges
	mat_roof_ridge = _make_aged_pavilion(
		sh_pav, "carved_stone",
		Color(0.32, 0.36, 0.34), Color(0.22, 0.26, 0.24),
		0.62, 0.65, 0.95, 0.62, 0.88, 0.0, 0.0, 0.5, 0.24, 0.15
	)
	#    - Antique Tarnished Temple Gold (spire, eave trim, armillary sphere — brushed worn metal, NOT toy plastic!)
	mat_inn_roof = mat_roof_ridge.duplicate() as ShaderMaterial
	mat_enclosure_roof = mat_roof_ridge.duplicate() as ShaderMaterial
	mat_pixel_stone = mat_carved_stone.duplicate() as ShaderMaterial
	mat_smithy_floor = mat_market_slate.duplicate() as ShaderMaterial
	mat_step_granite = mat_carved_stone.duplicate() as ShaderMaterial
	var sh_town_atlas: Shader = load("res://shaders/pixel_town_atlas.gdshader")
	var tex_town_atlas: Texture2D = load("res://assets/textures/pixel/town_shop_atlas.png")
	mat_town_atlas = ShaderMaterial.new()
	mat_town_atlas.shader = sh_town_atlas
	mat_town_atlas.set_shader_parameter("atlas", tex_town_atlas)
	mat_town_atlas.set_shader_parameter("rough", 0.84)
	mat_town_atlas.set_shader_parameter("edge_ink", 0.22)
	mat_town_atlas_emit = mat_town_atlas.duplicate() as ShaderMaterial
	mat_town_atlas_emit.set_shader_parameter("emissive_mode", true)
	mat_town_atlas_emit.set_shader_parameter("emit_strength", 1.95)
	mat_town_atlas_emit.set_shader_parameter("edge_ink", 0.14)
	mat_parapet_shrub = ShaderMaterial.new()
	mat_parapet_shrub.shader = load("res://shaders/pixel_shrub_sprig.gdshader")
	mat_parapet_shrub.set_shader_parameter("sprig", load("res://assets/textures/pixel/parapet_shrub_sprig.png"))
	mat_gold = _make_aged_pavilion(
		sh_pav, "carved_stone",
		Color(0.92, 0.71, 0.28), Color(0.46, 0.33, 0.14),
		0.80, 1.20, 0.55, 0.20, 0.48, 0.90, 0.12, 0.28, 0.26, 0.0
	)

	mat_inn_lime = mat_carved_stone.duplicate()
	mat_inn_lime.set_shader_parameter("tint_color", Color(1.22, 1.13, 0.97))
	mat_inn_lime.set_shader_parameter("normal_strength", 0.24)
	mat_inn_lime.set_shader_parameter("moss_amount", 0.0)
	mat_inn_lime.set_shader_parameter("damp_strength", 0.0)
	mat_inn_wood = mat_cedar.duplicate()
	mat_inn_wood.set_shader_parameter("base_tint", Color(0.34, 0.20, 0.11))
	# 7. Stylized True-3D Foliage Shaders (Smooth Cloud-Dome Normals + Backlight Glow + Mountain Breeze!)
	mat_maple_leaves = ShaderMaterial.new()
	mat_maple_leaves.shader = sh_foliage
	mat_maple_leaves.set_shader_parameter("tint_color", Color(1.04, 1.00, 0.96))
	mat_maple_leaves.set_shader_parameter("backlight_color", Color(0.85, 0.22, 0.05))
	mat_maple_leaves.set_shader_parameter("roughness_val", 0.72)
	mat_maple_leaves.set_shader_parameter("specular_val", 0.12)
	mat_maple_leaves.set_shader_parameter("wind_strength", 0.036)

	mat_pine_needles = ShaderMaterial.new()
	mat_pine_needles.shader = sh_foliage
	mat_pine_needles.set_shader_parameter("tint_color", Color(1.02, 1.06, 0.96))
	mat_pine_needles.set_shader_parameter("backlight_color", Color(0.24, 0.46, 0.12))
	mat_pine_needles.set_shader_parameter("roughness_val", 0.76)
	mat_pine_needles.set_shader_parameter("specular_val", 0.10)
	mat_pine_needles.set_shader_parameter("wind_strength", 0.020)

	mat_willow_leaves = mat_pine_needles.duplicate() as ShaderMaterial
	mat_willow_leaves.set_shader_parameter("backlight_color", Color(0.27, 0.45, 0.19))
	mat_willow_leaves.set_shader_parameter("roughness_val", 0.91)
	mat_willow_leaves.set_shader_parameter("micro_vein_strength", 0.035)
	mat_willow_leaves.set_shader_parameter("wind_strength", 0.028)

	mat_camphor_leaves = ShaderMaterial.new()
	mat_camphor_leaves.shader = load("res://shaders/camphor_foliage.gdshader")
	mat_camphor_leaves.set_shader_parameter("albedo_tex", load("res://assets/textures/foliage/camphor_sprig_albedo.png"))
	mat_camphor_leaves.set_shader_parameter("normal_tex", load("res://assets/textures/foliage/camphor_sprig_normal.png"))
	mat_camphor_leaves.set_shader_parameter("tint_color", Color(1.06, 1.12, 0.96))
	mat_camphor_leaves.set_shader_parameter("backlight_color", Color(0.30, 0.52, 0.13))
	mat_camphor_leaves.set_shader_parameter("alpha_scissor", 0.44)
	mat_camphor_leaves.set_shader_parameter("normal_strength", 0.34)
	mat_camphor_leaves.set_shader_parameter("roughness_base", 0.64)
	mat_camphor_leaves.set_shader_parameter("specular_val", 0.16)
	mat_camphor_leaves.set_shader_parameter("clearcoat_val", 0.03)
	mat_camphor_leaves.set_shader_parameter("clearcoat_rough", 0.52)
	mat_camphor_leaves.set_shader_parameter("wind_strength", 0.022)

	mat_grass_3d = ShaderMaterial.new()
	mat_grass_3d.shader = sh_foliage
	mat_grass_3d.set_shader_parameter("tint_color", Color(1.0, 1.04, 0.95))
	mat_grass_3d.set_shader_parameter("backlight_color", Color(0.28, 0.50, 0.14))
	mat_grass_3d.set_shader_parameter("roughness_val", 0.70)
	mat_grass_3d.set_shader_parameter("specular_val", 0.12)
	mat_grass_3d.set_shader_parameter("wind_strength", 0.028)

	mat_fallen_maple = ShaderMaterial.new()
	mat_fallen_maple.shader = sh_foliage
	mat_fallen_maple.set_shader_parameter("tint_color", Color(1.02, 0.96, 0.92))
	mat_fallen_maple.set_shader_parameter("backlight_color", Color(0.55, 0.15, 0.05))
	mat_fallen_maple.set_shader_parameter("roughness_val", 0.75)
	mat_fallen_maple.set_shader_parameter("specular_val", 0.10)
	mat_fallen_maple.set_shader_parameter("wind_strength", 0.0)

	# 8. Real CC0 Poly Haven 3-Layer World-Space PBR Terrain Splat Material (Meadow + Path + Auto-Slope Granite!)
	mat_terrain_splat = ShaderMaterial.new()
	mat_terrain_splat.shader = load("res://shaders/terrain_splat.gdshader")
	mat_terrain_splat.set_shader_parameter("grass_albedo", moss_alb)
	mat_terrain_splat.set_shader_parameter("grass_normal", moss_nrm)
	mat_terrain_splat.set_shader_parameter("path_albedo",  load("res://assets/textures/pbr/courtyard_slate_albedo.jpg"))
	mat_terrain_splat.set_shader_parameter("path_normal",  load("res://assets/textures/pbr/courtyard_slate_normal.png"))
	mat_terrain_splat.set_shader_parameter("rock_albedo",  load("res://assets/textures/pbr/cliff_granite_albedo.jpg"))
	mat_terrain_splat.set_shader_parameter("rock_normal",  load("res://assets/textures/pbr/cliff_granite_normal.png"))
	mat_terrain_splat.set_shader_parameter("grass_tint",   Color(1.06, 1.22, 0.72))
	mat_terrain_splat.set_shader_parameter("path_tint",    Color(1.12, 1.06, 0.96))
	mat_terrain_splat.set_shader_parameter("rock_tint",    Color(0.96, 0.96, 0.92))

func _spawn_glb(packed: PackedScene, pos: Vector3, yaw_deg: float, sc: float, add_collision: bool = false) -> Node3D:
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = deg_to_rad(yaw_deg)
	inst.scale = Vector3.ONE * sc
	add_child(inst)
	_apply_pbr_overrides(inst, add_collision)
	return inst

func _apply_pbr_overrides(root: Node, add_collision: bool) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.name.contains("CanopyShadowProxy") or mi.name.contains("InnRoofShadow"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				continue
			var cast_sh := true
			if mi.mesh:
				for si in range(mi.mesh.get_surface_count()):
					var src_mat := mi.get_active_material(si)
					if src_mat == null:
						continue
					var mname := src_mat.resource_name
					if mname in ["Mat_LanternPaper", "Mat_Stall_Hemp"] and mi.mesh.get_surface_count() == 1:
						cast_sh = false
					if root.scene_file_path == "res://assets/models/market_inn.glb":
						if mname.begins_with("Cut_") or mname in ["Mat_RoofRidge", "Mat_LanternPaper", "Mat_Stall_Indigo", "Mat_Stall_Iron", "Mat_Stall_Ochre"]:
							_inn_exterior.append(mi)
						mname = mname.trim_prefix("Cut_")
						# The permanently visible proxy contains the entire structural shell.
						cast_sh = false
					# Lossless 165Hz shadow optimization: dense 3D leaf meshes skip raw shadow pass (exact CanopyShadowProxy casts their shadows!); grass blades never cast shadow!
					if (
						mname.begins_with("Mat_True3D_Grass") or
						mname.begins_with("Mat_ParapetShrub") or
						mname.begins_with("Mat_True3D_FallenMaple") or
						mname.begins_with("Mat_True3D_MapleLeaves") or
						mname.begins_with("Mat_True3D_PineNeedles") or
						mname.begins_with("Mat_True3D_WillowLeaves") or
						mname.begins_with("Mat_True3D_CamphorLeaves")
					):
						cast_sh = false
					var m := _resolve_material(mname, mi.name)
					if m:
						mi.set_surface_override_material(si, m)
						# The pixel layout lives directly on the terrain. Both old
						# decorative meshes remain available for the original style.
						if m == mat_market_slate:
							_legacy_paving.append(mi)
							mi.visible = not pixel_style
						if pixel_style and m == mat_carved_stone:
							_set_tread_frame(mi)
						# Keep the market trees, ground cover and shadow proxies at their original bias.
						if m == mat_maple_leaves or m == mat_pine_needles or m == mat_bark_maple or m == mat_bark_pine:
							mi.add_to_group("pine_maple_lod")
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Skip sharp 90° vertical step-riser & flat deck trimeshes (flush ramps + deck handle steps),
			# while MtnStair_StoneRetainingWall KEEPS 100% SOLID trimesh collision so under-platform is NEVER hollow!
			var is_stair_step := (
				mi.name.begins_with("PavConnectStep_") or
				mi.name.begins_with("Stair_Step_") or
				mi.name.begins_with("FG_ApproachStep_") or
				mi.name.begins_with("MtnStair1_Step_") or
				mi.name.begins_with("MtnStair2_Step_") or
				mi.name.begins_with("MtnStair_OctDeck") or
				mi.name.begins_with("MtnStair_OctCoping") or
				mi.name.begins_with("MtnStair_LotusMedallion") or
				mi.name.begins_with("ClearingFlagstone_")
			)
			if add_collision and mi.mesh and not is_stair_step:
				mi.create_trimesh_collision()
		for c in n.get_children():
			stack.append(c)

func _make_aged_linen(sh: Shader, alb: Texture2D, nrm: Texture2D, arm: Texture2D,
		base_c: Color, wear_c: Color, tint_b: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", alb)
	m.set_shader_parameter("normal_tex", nrm)
	m.set_shader_parameter("arm_tex", arm)
	m.set_shader_parameter("base_tint", base_c)
	m.set_shader_parameter("wear_tint", wear_c)
	m.set_shader_parameter("tint_blend", tint_b)
	m.set_shader_parameter("woven_border", true)
	m.set_shader_parameter("uv_scale", 1.55)
	m.set_shader_parameter("normal_strength", 0.52)
	m.set_shader_parameter("roughness_min", 0.86)
	m.set_shader_parameter("roughness_max", 0.96)
	m.set_shader_parameter("metallic_val", 0.0)
	m.set_shader_parameter("clearcoat_val", 0.0)
	m.set_shader_parameter("wear_amount", 0.36)
	m.set_shader_parameter("moss_roof_amount", 0.0)
	return m

func _make_matte_prop(col: Color, rough: float, spec: float, metal: float = 0.0, coat: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = spec
	if coat > 0.01:
		m.clearcoat_enabled = true
		m.clearcoat = coat
		m.clearcoat_roughness = 0.22
	return m

func _resolve_material(mname: String, mesh_name: String) -> Material:
	if mname == "Mat_InnLane": return mat_market_slate
	if mname == "Mat_InnLime": return mat_inn_lime
	if mname == "Mat_InnJoinery": return mat_inn_wood
	if mname == "Mat_InnWindow": return mat_inn_window
	if mname.begins_with("Mat_TerrainSplat"):      return mat_terrain_splat
	if mname.begins_with("Mat_CourtyardPavers"):
		return mat_market_slate if mesh_name.begins_with("ClearingFlagstone_") else mat_pavers
	if mname.begins_with("Mat_CarvedStone"):       return mat_carved_stone
	if mname.begins_with("Mat_PavilionStoneDark"): return mat_carved_stone
	if mname.begins_with("Mat_PavilionStone"):     return mat_carved_stone
	if mname.begins_with("Mat_CliffRock"):
		if mesh_name.contains("AnchorRock") or mesh_name.contains("Boulder"):
			return mat_boulder_rock
		return mat_cliff_rock
	if mname.begins_with("Mat_MossyRock"):         return mat_boulder_rock
	if mname.begins_with("Mat_MapleBark"):         return mat_bark_maple
	if mname.begins_with("Mat_PineBark"):          return mat_bark_pine
	if mname.begins_with("Mat_WillowBark"):        return mat_bark_willow
	if mname.begins_with("Mat_CamphorBark"):       return mat_bark_camphor
	if mname.begins_with("Mat_VermilionWood"):     return mat_vermilion
	if mname.begins_with("Mat_DarkCedar"):         return mat_cedar
	if mname.begins_with("Mat_GlazedRoofTile"):    return mat_roof_tile
	if mname.begins_with("Mat_PixelTileRoof"):     return mat_enclosure_roof
	if mname.begins_with("Mat_PixelStoneWall"):    return mat_pixel_stone
	if mname.begins_with("Mat_SmithyFloor"):       return mat_smithy_floor
	if mname.begins_with("Mat_StepGranite"):       return mat_step_granite
	if mname.begins_with("Mat_TownAtlasEmit"):     return mat_town_atlas_emit
	if mname.begins_with("Mat_TownAtlas"):         return mat_town_atlas
	if mname.begins_with("Mat_ParapetShrub"):      return mat_parapet_shrub
	if mname.begins_with("Mat_RoofRidge"):
		return mat_inn_roof if mesh_name == "market_inn_RoofRidge" else mat_roof_ridge
	if mname.begins_with("Mat_AntiqueGold"):       return mat_gold
	if mname.begins_with("Mat_LanternPaper"):      return mat_lantern
	if mname.begins_with("Mat_Stall_Indigo"):      return mat_stall_indigo
	if mname.begins_with("Mat_Stall_Flax"):        return mat_stall_flax
	if mname.begins_with("Mat_Stall_Binding"):     return mat_stall_binding
	if mname.begins_with("Mat_Stall_Linen"):       return mat_stall_linen
	if mname.begins_with("Mat_Stall_Terracotta"):  return mat_stall_terracotta
	if mname.begins_with("Mat_Stall_Charcoal"):    return mat_stall_charcoal
	if mname.begins_with("Mat_Stall_Ochre"):       return mat_stall_ochre
	if mname.begins_with("Mat_ClothRed"):          return mat_cloth_red
	if mname.begins_with("Mat_Stall_Hemp"):        return mat_stall_hemp
	if mname.begins_with("Mat_Stall_Wicker"):      return mat_stall_wicker
	if mname.begins_with("Mat_BambooSteamer"):     return mat_bamboo_steamer
	if mname.begins_with("Mat_Stall_Celadon"):     return mat_stall_celadon
	if mname.begins_with("Mat_Stall_DarkClay"):    return mat_stall_darkclay
	if mname.begins_with("Mat_Stall_JarClay"):     return mat_stall_jarclay
	if mname.begins_with("Mat_Stall_Iron"):        return mat_stall_iron
	if mname.begins_with("Mat_ForgeCoal"):         return mat_forge_coal
	if mname.begins_with("Mat_ForgeEmbers"):       return mat_forge_embers
	if mname.begins_with("Mat_Stall_BokChoyGreen"):return mat_stall_bokchoy_g
	if mname.begins_with("Mat_Stall_BokChoyDark"): return mat_stall_bokchoy_g
	if mname.begins_with("Mat_Stall_BokChoyLight"):return mat_stall_bokchoy_l
	if mname.begins_with("Mat_Stall_Carrot"):      return mat_stall_carrot
	if mname.begins_with("Mat_Stall_Eggplant"):    return mat_stall_eggplant
	if mname.begins_with("Mat_Stall_Radish"):      return mat_stall_radish
	if mname.begins_with("Mat_Stall_PaleStems"):   return mat_stall_stems
	if mname.begins_with("Mat_True3D_MapleLeaves"):return mat_maple_leaves
	if mname.begins_with("Mat_True3D_PineNeedles"):return mat_pine_needles
	if mname.begins_with("Mat_True3D_WillowLeaves"):return mat_willow_leaves
	if mname.begins_with("Mat_True3D_CamphorLeaves"):return mat_camphor_leaves
	if mname.begins_with("Mat_True3D_Grass"):      return mat_grass_3d
	if mname.begins_with("Mat_True3D_FallenMaple"):return mat_fallen_maple
	return null

func _build_silky_cloud_sea() -> void:
	# Low abyss clouds tucked well below the real 3D Mountain-Foot Clearing (Y=-6.5m) for pure eastern cliff depth!
	var layers := [
		[-16.5, 0.015,  0.010, 0.58, 0.0],
		[-23.5, 0.010, -0.007, 0.85, 5.4],
	]
	for ly in layers:
		var cloud := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(560, 560)
		cloud.mesh = plane
		var m: ShaderMaterial = cloud_mat.duplicate()
		m.set_shader_parameter("cloud_scale", ly[1])
		m.set_shader_parameter("flow_speed", ly[2])
		m.set_shader_parameter("opacity", ly[3])
		m.set_shader_parameter("seed_offset", ly[4])
		cloud.material_override = m
		cloud.position = Vector3(15.0, ly[0], -20.0)
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cloud)

func _index_ground_meshes(root: Node) -> void:
	if root == null:
		return
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var xf: Transform3D = item[1]
		if n is Node3D:
			xf = xf * (n as Node3D).transform
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var nm := mi.name
			var is_ground := (
				nm.begins_with("MountainFoot_ClearingTerrain") or
				nm.begins_with("Cliff_") or
				nm.begins_with("CliffEdgeCrag_") or
				nm.begins_with("TaijiCourtyard_Deck")
			)
			if is_ground and mi.mesh != null:
				for si in range(mi.mesh.get_surface_count()):
					var arr := mi.mesh.surface_get_arrays(si)
					if arr.is_empty():
						continue
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var idx = arr[Mesh.ARRAY_INDEX]
					var has_idx: bool = (idx != null and (idx as PackedInt32Array).size() > 0)
					var tri_count: int = ((idx as PackedInt32Array).size() / 3) if has_idx else (verts.size() / 3)
					for ti in range(tri_count):
						var a: Vector3
						var b: Vector3
						var c: Vector3
						if has_idx:
							var pi := idx as PackedInt32Array
							a = xf * verts[pi[ti * 3]]
							b = xf * verts[pi[ti * 3 + 1]]
							c = xf * verts[pi[ti * 3 + 2]]
						else:
							a = xf * verts[ti * 3]
							b = xf * verts[ti * 3 + 1]
							c = xf * verts[ti * 3 + 2]
						# Only index playable mountain & peak zone (skip far distant mountain rim for instant boot!)
						var min_x := minf(a.x, minf(b.x, c.x))
						var max_x := maxf(a.x, maxf(b.x, c.x))
						var min_z := minf(a.z, minf(b.z, c.z))
						var max_z := maxf(a.z, maxf(b.z, c.z))
						if max_x < -28.0 or min_x > 36.0 or max_z < -16.0 or min_z > 52.0:
							continue
						var fn := (b - a).cross(c - a)
						if fn.y < 0.0:
							fn = -fn
						var flen := fn.length()
						if flen < 1e-5 or (fn.y / flen) < 0.28:
							continue
						var tri_rec := [a, b, c, fn / flen]
						var ix0 := floori(min_x / GROUND_CELL_SIZE)
						var ix1 := floori(max_x / GROUND_CELL_SIZE)
						var iz0 := floori(min_z / GROUND_CELL_SIZE)
						var iz1 := floori(max_z / GROUND_CELL_SIZE)
						for ix in range(ix0, ix1 + 1):
							for iz in range(iz0, iz1 + 1):
								var key := Vector2i(ix, iz)
								if not _ground_tri_buckets.has(key):
									_ground_tri_buckets[key] = [tri_rec]
								else:
									(_ground_tri_buckets[key] as Array).append(tri_rec)
		for ch in n.get_children():
			stack.append([ch, xf])

func _sample_ground_point(gx: float, gz: float, hint_y: float) -> Dictionary:
	var key := Vector2i(floori(gx / GROUND_CELL_SIZE), floori(gz / GROUND_CELL_SIZE))
	if not _ground_tri_buckets.has(key):
		return {"hit": false, "y": hint_y, "normal": Vector3.UP}
	var tris: Array = _ground_tri_buckets[key]
	var best_hit := false
	var best_y := -9999.0
	var best_n := Vector3.UP
	var best_score := 9999.0
	var ceiling_y := hint_y + 2.8
	for tri in tris:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var v0x := c.x - a.x
		var v0z := c.z - a.z
		var v1x := b.x - a.x
		var v1z := b.z - a.z
		var det := v0x * v1z - v1x * v0z
		if absf(det) < 1e-6:
			continue
		var v2x := gx - a.x
		var v2z := gz - a.z
		var u := (v2x * v1z - v1x * v2z) / det
		var v := (v0x * v2z - v2x * v0z) / det
		if u >= -0.002 and v >= -0.002 and (u + v) <= 1.002:
			var hy := a.y + u * (c.y - a.y) + v * (b.y - a.y)
			if hy > ceiling_y:
				continue
			# Prefer highest surface within ceiling_y (or closest ledge when near cliff overhang)
			var score := absf(hy - hint_y) if (hint_y > -2.5) else -hy
			if not best_hit or score < best_score:
				best_hit = true
				best_score = score
				best_y = hy
				best_n = tri[3]
	return {"hit": best_hit, "y": best_y if best_hit else hint_y, "normal": best_n}

func _sample_ground_footprint(pos: Vector3, radius: float) -> Dictionary:
	_ground_snap_total += 1
	var c_res := _sample_ground_point(pos.x, pos.z, pos.y)
	if not c_res["hit"]:
		return {"hit": false, "y_center": pos.y, "y_min": pos.y, "y_avg": pos.y, "normal": Vector3.UP}
	_ground_snap_hits += 1
	var yc: float = c_res["y"]
	var ymin := yc
	var ysum := yc
	var nsum: Vector3 = c_res["normal"] * 2.0
	var count := 1
	for k in range(8):
		var a := float(k) * (TAU / 8.0)
		var r_res := _sample_ground_point(pos.x + cos(a) * radius, pos.z + sin(a) * radius, yc)
		if r_res["hit"]:
			var ry: float = r_res["y"]
			ymin = minf(ymin, ry)
			ysum += ry
			nsum += r_res["normal"]
			count += 1
	return {
		"hit": true,
		"y_center": yc,
		"y_min": ymin,
		"y_avg": ysum / float(count),
		"normal": nsum.normalized(),
	}

func _spawn_pine_solid(pos: Vector3, yaw_deg: float, sc: float) -> Node3D:
	var fp := _sample_ground_footprint(pos, 0.90 * sc)
	var grounded_pos := pos
	if fp["hit"]:
		# Keep trunk upright; deep -1.52m plunging pine roots grip slopes with ZERO floating gap!
		grounded_pos.y = lerpf(fp["y_center"], fp["y_min"], 0.35) - 0.06 * sc
	var inst := _spawn_glb(scene_pine, grounded_pos, yaw_deg, sc, false)
	if inst == null:
		return null
	# Solid physical trunk cylinder collider (0 FPS cost; lets hero collide solidly with trunk while walking freely under high boughs!)
	var body := StaticBody3D.new()
	body.name = "PineTrunkCollider"
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.54
	cyl.height = 3.20
	col.shape = cyl
	col.position = Vector3(0.0, 1.55, 0.0)
	body.add_child(col)
	inst.add_child(body)
	return inst

func _spawn_maple_solid(pos: Vector3, yaw_deg: float, sc: float) -> Node3D:
	var fp := _sample_ground_footprint(pos, 1.05 * sc)
	var grounded_pos := pos
	if fp["hit"]:
		# Keep trunk upright; deep -1.38m granite anchor foundation embeds seamlessly into steep slopes!
		grounded_pos.y = lerpf(fp["y_center"], fp["y_min"], 0.35) - 0.05 * sc
	var inst := _spawn_glb(scene_maple, grounded_pos, yaw_deg, sc, false)
	if inst == null:
		return null
	# Solid root anchor rock mound (jumpable!) + solid gnarled trunk cylinder collider!
	var body := StaticBody3D.new()
	body.name = "MapleTrunkCollider"
	var col_rock := CollisionShape3D.new()
	var cyl_rock := CylinderShape3D.new()
	cyl_rock.radius = 1.00
	cyl_rock.height = 0.78
	col_rock.shape = cyl_rock
	col_rock.position = Vector3(0.0, 0.38, 0.0)
	body.add_child(col_rock)

	var col_tr := CollisionShape3D.new()
	var cyl_tr := CylinderShape3D.new()
	cyl_tr.radius = 0.44
	cyl_tr.height = 3.00
	col_tr.shape = cyl_tr
	col_tr.position = Vector3(0.0, 1.50, 0.0)
	body.add_child(col_tr)
	inst.add_child(body)
	return inst

func _spawn_willow_solid(pos: Vector3, yaw_deg: float, sc: float) -> void:
	var fp := _sample_ground_footprint(pos, 1.05 * sc)
	if not fp["hit"]:
		push_warning("Entrance willow has no terrain support.")
		return
	pos.y = lerpf(fp["y_center"], fp["y_min"], 0.35) - 0.05 * sc
	var inst := _spawn_glb(load("res://assets/models/willow.glb"), pos, yaw_deg, sc, false)
	if inst == null:
		return
	inst.name = "EntranceWillow"
	var body := StaticBody3D.new()
	body.name = "WillowTrunkCollider"
	inst.add_child(body)
	# Follow the curved trunk with two overlapping sections, leaving dangling leaves walkable.
	var joints := [Vector3(-0.13, -0.10, 0.0), Vector3(-0.47, 0.96, -0.03), Vector3(0.53, 2.57, -0.14)]
	var radii := [0.44, 0.34]
	for i in range(radii.size()):
		var axis: Vector3 = joints[i + 1] - joints[i]
		var shape := CylinderShape3D.new()
		shape.radius = radii[i]
		shape.height = axis.length() + 0.25
		var section := CollisionShape3D.new()
		section.shape = shape
		section.position = (joints[i] + joints[i + 1]) * 0.5
		section.quaternion = Quaternion(Vector3.UP, axis.normalized())
		body.add_child(section)

func _spawn_boulder_solid(pos: Vector3, yaw_deg: float, sc: float) -> Node3D:
	var fp := _sample_ground_footprint(pos, 0.90 * sc)
	var grounded_pos := pos
	var slope_n := Vector3.UP
	if fp["hit"]:
		# Seat solidly into earth + tilt naturally to conform grass tufts & fallen leaves flush onto mountain slopes!
		grounded_pos.y = minf(fp["y_center"], fp["y_avg"]) - 0.05 * sc
		var raw_n: Vector3 = fp["normal"]
		# Clamp max tilt to 36 degrees so boulders sit naturally without flipping sideways
		var tilt_ang := Vector3.UP.angle_to(raw_n)
		if tilt_ang > 0.01:
			var axis := Vector3.UP.cross(raw_n).normalized()
			slope_n = Vector3.UP.rotated(axis, minf(tilt_ang, deg_to_rad(36.0))).normalized()
	var inst := _spawn_glb(scene_rock_grass, grounded_pos, yaw_deg, sc, false)
	if inst == null:
		return null
	if slope_n.distance_to(Vector3.UP) > 0.005:
		var yaw_rad := deg_to_rad(yaw_deg)
		var ref_fwd := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
		var right_v := slope_n.cross(ref_fwd)
		if right_v.length_squared() < 1e-4:
			right_v = slope_n.cross(Vector3.RIGHT)
		right_v = right_v.normalized()
		var fwd_v := right_v.cross(slope_n).normalized()
		inst.basis = Basis(right_v, slope_n, fwd_v).scaled(Vector3.ONE * sc)
	# Exact 3D rock surface collision ONLY on MossyBoulder_* meshes (never blocks on thin grass blades/fallen leaves!)
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.name.begins_with("MossyBoulder_") and mi.mesh != null:
				mi.create_convex_collision()
		for c in n.get_children():
			stack.append(c)
	return inst

# Instanced after collision generation and sampling so tile boundaries never
# introduce extra physics edges. Older imported scenes still draw as one mesh.
func _install_terrain_tiles(root: Node3D) -> void:
	var terrain := root.find_child("MountainFoot_ClearingTerrain*", true, false) as MeshInstance3D
	if not terrain or not terrain.has_meta("render_tiles"):
		return
	var tiles: Array = terrain.get_meta("render_tiles")
	if tiles.is_empty():
		return
	for mesh: ArrayMesh in tiles:
		var tile := MeshInstance3D.new()
		tile.name = mesh.resource_name
		tile.mesh = mesh
		tile.material_override = mat_terrain_splat
		terrain.add_child(tile)
	terrain.mesh = null
	print("TERRAIN_TILES count=", tiles.size())

func _build_mountain_foot_clearing() -> void:
	# Real 3D walkable mountainside, watertight shared-vertex lotus stairs, octagonal viewing landing & spacious clearing!
	var clearing_root := _spawn_glb(scene_mountain_clearing, Vector3.ZERO, 0.0, 1.0, true)
	_index_ground_meshes(clearing_root)
	_install_terrain_tiles(clearing_root)

	# 3 zero-shadow warm Xianxia stone lantern point lights (aligned cleanly to integrated W_1 pier & twin entry lanterns!)
	var lantern_lights := [
		Vector3(-7.92, -2.12, 13.70), # Integrated W_1 Corner Pier Stone Lantern
		Vector3(-2.07, -5.00, 23.76), # Lower Clearing Entry West Lantern
		Vector3( 2.01, -5.00, 21.01), # Lower Clearing Entry East Lantern
	]
	for lp in lantern_lights:
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.72, 0.30)
		ol.light_energy = 1.9
		ol.omni_range = 7.2
		ol.shadow_enabled = false
		ol.position = lp
		add_child(ol)

	# Single landmark beside the lower stairs. Keep the approaches clear.
	_spawn_pine_solid(Vector3(3.4, -5.9, 15.8), -22.0, 1.18)

	var perimeter_rocks := [
		# Mossy retaining boulders & lush wild fern tufts tucked organically around platform & stair flanks (0 clipping!)
		[Vector3( -8.8, -5.55, 17.2),  20.0, 1.18],
		[Vector3( -7.4, -5.85, 19.2), -45.0, 1.00],
		[Vector3( -0.6, -4.85, 14.6),  65.0, 1.02],
		[Vector3( -0.1, -5.60, 16.8), -20.0, 0.92],
		[Vector3( -4.8, -6.48, 22.8),  40.0, 1.02],
		[Vector3(  3.5, -6.48, 20.0), -65.0, 0.98],
		[Vector3( -7.6, -3.45,  9.6),  15.0, 1.00],
		[Vector3( -0.3, -2.95,  8.8), -75.0, 0.95],
		# Outer town perimeter boulders (kept cleanly outside the 42m x 26m orthogonal town plateau!)
		[Vector3(-22.0, -6.50, 24.5),  75.0, 1.25],
		[Vector3(-10.5, -6.50, 43.2), 130.0, 1.15],
		[Vector3(  8.8, -6.50, 43.4), -15.0, 1.10],
		[Vector3( 29.2, -6.50, 35.8),  55.0, 1.08],
		[Vector3( 11.1, -6.52, 14.7), -85.0, 1.05],
		[Vector3(  6.2, -6.52, 11.4),  32.0, 1.12],
	]
	for r in perimeter_rocks:
		_spawn_boulder_solid(r[0], r[1], r[2])
	_spawn_willow_solid(Vector3(6.60, -6.50, 22.60), -18.0, 0.88)
	_build_entrance_market()

func _build_entrance_market() -> void:
	# =========================================================================
	# 方向 2：山脚古镇·青石主街骨架 — Unified 0° Orthogonal Mountain-Foot Ancient Town!
	# =========================================================================
	# 1. CENTERPIECE: 百年古樟树 anchoring the expanded bluestone Central Town Square
	var camphor_inst := _spawn_camphor_centerpiece(Vector3(3.60, -6.50, 31.80), -15.0, 0.76)

	# 2. NORTH MOUNTAIN-GATE AXIS: 古镇木牌楼 welcoming the Mountain Stairs + Notice Board
	var arch_inst := _spawn_market_archway(Vector3(1.40, -6.50, 24.40), 10.0, 1.0)
	var scene_notice: PackedScene = load("res://assets/models/market_notice_board.glb")
	_spawn_market_prop(scene_notice, Vector3(-1.25, -6.50, 26.55), 10.0, 1.0, "MarketNoticeBoard", Vector3(1.66, 2.25, 0.68))

	# 3. NORTH-ROW STREET SHOPS & PLAZA STALLS (Direction 2 Step 2: Bespoke Tiled-Roof 16-bit Pixel Shops!)
	var smith_inst := _spawn_enclosure_piece(
		load("res://assets/models/shop_blacksmith.glb"),
		Vector3(-10.55, -6.50, 26.80), 0.0, 2.55, 1.75, "ShopBlacksmith", [
			[Vector3(0.0, 1.80, -0.05), Vector3(5.24, 3.60, 3.62)],
		]
	)
	if smith_inst:
		# Pulsing warm forge ember light inside the arched masonry hearth (shadow_enabled = false!)
		forge_fire_light = OmniLight3D.new()
		forge_fire_light.name = "BlacksmithForgeLight"
		forge_fire_light.light_color = Color(1.0, 0.44, 0.12)
		forge_fire_light.light_energy = 2.85
		forge_fire_light.omni_range = 5.4
		forge_fire_light.omni_attenuation = 1.6
		forge_fire_light.shadow_enabled = false
		forge_fire_light.position = Vector3(-1.55, 1.32, -0.08)
		smith_inst.add_child(forge_fire_light)
		for lx in [-2.16, 2.16]:
			var el := OmniLight3D.new()
			el.light_color = Color(1.0, 0.72, 0.34)
			el.light_energy = 1.15
			el.omni_range = 4.2
			el.omni_attenuation = 1.65
			el.shadow_enabled = false
			el.position = Vector3(lx, 2.18, 1.98)
			smith_inst.add_child(el)

	var gen_inst := _spawn_enclosure_piece(
		load("res://assets/models/shop_general.glb"),
		Vector3(-5.40, -6.50, 26.80), 0.0, 2.35, 1.75, "ShopGeneral", [
			[Vector3(0.0, 1.75, -0.05), Vector3(4.84, 3.50, 3.62)],
		]
	)
	if gen_inst:
		for lx in [-1.96, 1.96]:
			var el := OmniLight3D.new()
			el.light_color = Color(1.0, 0.72, 0.34)
			el.light_energy = 1.20
			el.omni_range = 4.2
			el.omni_attenuation = 1.65
			el.shadow_enabled = false
			el.position = Vector3(lx, 2.12, 1.98)
			gen_inst.add_child(el)
	#    Steaming baozi/noodle stall neatly tucked by West shopfront curb before Archway approach (clean gap from ShopGeneral!)
	var snack_inst := _spawn_market_stall(load("res://assets/models/snack_stall.glb"), Vector3(-1.35, -6.50, 29.85), 8.0, "snack")
	#    Produce stall + Grower NPC backed cleanly against Inn-left white plaster courtyard wall (0 Inn block!)
	var produce := _spawn_market_stall(load("res://assets/models/produce_stall.glb"), Vector3(6.90, -6.50, 28.60), 0.0, "produce")
	if produce:
		var stand := produce.to_global(Vector3(0.82, 0.0, 1.43))
		var foot := _sample_ground_footprint(stand, 0.20)
		if foot.hit:
			var grower = load("res://scripts/market_grower.gd").new()
			grower.name = "MarketGrower"
			grower.position = Vector3(stand.x, foot.y_center, stand.z)
			grower.facing = produce.rotation.y + deg_to_rad(12.0)
			add_child(grower)
	#    Indigo Tea Stall framing the sunlit right foreground of the Camphor Square (2.5m clear of Inn walk!)
	var tea_inst := _spawn_market_stall(load("res://assets/models/tea_stall.glb"), Vector3(16.60, -6.50, 34.40), -14.0, "tea")

	var scene_tea_table: PackedScene = load("res://assets/models/market_tea_table.glb")
	_spawn_market_prop(scene_tea_table, Vector3( 9.60, -6.50, 35.60),  0.0, 0.96, "MarketTeaTable1", Vector3(1.78, 0.78, 0.94))
	_spawn_market_prop(scene_tea_table, Vector3(14.55, -6.50, 35.95),  0.0, 0.96, "MarketTeaTable2", Vector3(1.78, 0.78, 0.94))
	_spawn_market_prop(scene_tea_table, Vector3(-3.65, -6.50, 35.80),  0.0, 0.92, "MarketTeaTableWest", Vector3(1.78, 0.78, 0.94))

	# 4. LOW SOUTH MAIN-STREET FRAMING (Direction 2 Step 2: 0.86m stone-and-cedar flowerbed parapets + twin gate lanterns!)
	var scene_handcart: PackedScene = load("res://assets/models/market_handcart.glb")
	_spawn_market_prop(scene_handcart, Vector3(19.40, -6.50, 36.20), -90.0, 0.96, "MarketHandcart", Vector3(1.82, 0.82, 1.02))
	_spawn_market_prop(scene_handcart, Vector3(-13.30, -6.50, 30.30), 90.0, 0.92, "MarketDeliveryCart", Vector3(1.82, 0.82, 1.02))

	var scene_parapet_mid: PackedScene = load("res://assets/models/town_parapet_mid.glb")
	var scene_parapet_r: PackedScene = load("res://assets/models/town_parapet.glb")
	var scene_parapet_l: PackedScene = load("res://assets/models/town_parapet_left.glb")
	var parapet_col := [[Vector3(0.0, 0.44, 0.0), Vector3(3.16, 0.88, 0.72)]]
	# Symmetrical 0° straight south flowerbed parapets (2.84m pier-to-pier pitch) flanking 8.56m South Town Gate Avenue!
	var parapet_specs := [
		[scene_parapet_mid, Vector3(-10.72, -6.50, 38.40), "TownParapetW_1", 0],
		[scene_parapet_mid, Vector3( -7.88, -6.50, 38.40), "TownParapetW_2", 0],
		[scene_parapet_mid, Vector3( -5.04, -6.50, 38.40), "TownParapetW_3", 0],
		[scene_parapet_r,   Vector3( -2.20, -6.50, 38.40), "TownParapetW_Gate", 1],   # Lantern pier at X = -0.78
		[scene_parapet_l,   Vector3(  9.20, -6.50, 38.40), "TownParapetE_Gate", -1],  # Lantern pier at X = +7.78
		[scene_parapet_mid, Vector3( 12.04, -6.50, 38.40), "TownParapetE_2", 0],
		[scene_parapet_mid, Vector3( 14.88, -6.50, 38.40), "TownParapetE_3", 0],
		[scene_parapet_mid, Vector3( 17.72, -6.50, 38.40), "TownParapetE_4", 0],
	]
	for ps in parapet_specs:
		var p_inst := _spawn_enclosure_piece(ps[0], ps[1], 0.0, 1.45, 0.34, ps[2], parapet_col)
		var l_side: int = ps[3]
		if p_inst and l_side != 0:
			var gl := OmniLight3D.new()
			gl.light_color = Color(1.0, 0.72, 0.32)
			gl.light_energy = 1.65
			gl.omni_range = 5.4
			gl.omni_attenuation = 1.6
			gl.shadow_enabled = false
			gl.position = Vector3(1.42 * l_side, 1.46, 0.0)
			p_inst.add_child(gl)

	var scene_lantern_post: PackedScene = load("res://assets/models/market_lantern_post.glb")
	var pole_specs := [
		[Vector3(-6.20, -6.50, 36.80),   0.0], # West Main Street lantern post
		[Vector3(-1.40, -6.50, 36.80), -90.0], # South-West town gate lantern post (clear of stone gate lantern!)
		[Vector3(11.20, -6.50, 37.00),  90.0], # South-East plaza post
		[Vector3(18.60, -6.50, 36.80), 180.0], # East Main Street lantern post
	]
	var poles: Array[Node3D] = []
	for pi in range(pole_specs.size()):
		var ps: Array = pole_specs[pi]
		poles.append(_spawn_lantern_post(scene_lantern_post, ps[0], ps[1], "MarketLanternPost_%d" % (pi + 1)))

	# 5. Overhead rustic hemp lantern garlands spanning cleanly across the Main Street + cooking/forge particles
	_build_market_overhead_garlands(arch_inst, camphor_inst, poles)
	_build_market_life_particles(tea_inst, snack_inst, smith_inst)

	# Outer corner accent stones cleanly clear of all streets & buildings
	_spawn_boulder_solid(Vector3(-19.20, -6.50, 34.50),  38.0, 0.82)
	_spawn_boulder_solid(Vector3( -2.40, -6.50, 42.20), -52.0, 0.72)
	_spawn_boulder_solid(Vector3( 19.60, -6.50, 42.40), -25.0, 0.78)
	_spawn_boulder_solid(Vector3( 28.20, -6.50, 24.80),  18.0, 0.84)
	_build_market_verges()
	_build_market_inn()
	_build_market_enclosure()
	_build_town_edge_foliage()

# The entrance faces local +Z, aligned squarely onto the 0° East-West Ancient Town Main Street!
func _build_market_inn() -> void:
	var center := Vector3(12.60, -6.50, 25.60)
	var yaw := 0.0
	var axes := Basis(Vector3.UP, deg_to_rad(yaw))
	var threshold := center + axes * Vector3(0, 0, 3.22)
	var foot := _sample_ground_footprint(threshold, 1.16)
	if not foot.hit:
		push_error("Inn threshold has no ground support.")
		return
	center.y = foot.y_center - 0.012
	# Corner soil must meet the buried skirt without covering the wood floor.
	for x in [-3.90, 3.90]:
		for z in [-2.4, 2.4]:
			var corner := center + axes * Vector3(x, 0, z)
			var ground := _sample_ground_point(corner.x, corner.z, center.y)
			if not ground.hit or ground.y < center.y - 0.67 or ground.y > center.y + 0.30:
				push_error("Inn footing misses terrain at %s" % corner)
				return
	market_inn = _spawn_glb(load("res://assets/models/market_inn.glb"), center, yaw, 1.0)
	market_inn.name = "MarketInn"
	var shell := StaticBody3D.new()
	shell.name = "InnWalls"
	market_inn.add_child(shell)
	# Continuous floor, counter, rear wall, both jambs and side walls.
	_inn_box(shell, Vector3(0, -0.15, 0), Vector3(7.92, 1.02, 4.85))
	_inn_box(shell, Vector3(0, 1.70, -2.34), Vector3(7.83, 2.82, 0.22))
	for side in [-1.0, 1.0]:
		_inn_box(shell, Vector3(side * 3.84, 1.7, 0), Vector3(0.24, 2.82, 4.86))
		_inn_box(shell, Vector3(side * 2.55, 1.7, 2.39), Vector3(2.82, 2.82, 0.26))
		_inn_box(shell, Vector3(side * 2.58, 1.13, 2.56), Vector3(1.91, 0.22, 0.25))
	_inn_box(shell, Vector3(0, 2.8, 2.42), Vector3(2.36, 0.61, 0.22))
	_inn_box(shell, Vector3(0, 3.17, 0.46), Vector3(8.10, 0.19, 5.94))
	_inn_box(shell, Vector3(0, 4.5, 0), Vector3(7.88, 2.55, 4.9))
	_inn_box(shell, Vector3(0, 3.68, 3.27), Vector3(7.88, 0.82, 0.15))
	_inn_box(shell, Vector3(0, 0.72, 0.77), Vector3(1.24, 0.72, 0.72))
	_inn_box(shell, Vector3(-3.45, 1.31, 0.08), Vector3(0.46, 1.90, 1.55))
	for side in [-1.0, 1.0]:
		_inn_box(shell, Vector3(side * 2.48, 0.70, -1.53), Vector3(1.22, 0.68, 0.68))
		_inn_box(shell, Vector3(side * 2.48, 0.56, -0.91), Vector3(0.96, 0.40, 0.27))
		_inn_box(shell, Vector3(side * 0.92, 0.58, 0.75), Vector3(0.39, 0.46, 0.77))
	for mesh: MeshInstance3D in market_inn.find_children("*", "MeshInstance3D", true, false):
		if mesh.get_active_material(0) == mat_inn_roof:
			mesh.create_trimesh_collision()
	_add_stair_ramp("InnThreshold", market_inn.to_global(Vector3(0, -0.028, 3.40)),
		market_inn.to_global(Vector3(0, 0.36, 2.46)), 2.46, 0.20)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.71, 0.32)
	light.light_energy = 1.85
	light.omni_range = 4.1
	light.shadow_enabled = false
	light.position = Vector3(0, 2.14, 1.69)
	market_inn.add_child(light)
	_inn_lamp = OmniLight3D.new()
	_inn_lamp.position = Vector3(0, 2.55, -0.66)
	_inn_lamp.light_color = Color(1.0, 0.74, 0.34)
	_inn_lamp.light_energy = 3.4
	_inn_lamp.omni_range = 5.4
	_inn_lamp.shadow_enabled = false
	_inn_lamp.visible = false
	market_inn.add_child(_inn_lamp)

# Change only the draw pass. The sun and the physics world still see the entire inn.
func _update_inn_cutaway() -> void:
	if not market_inn:
		return
	if not is_instance_valid(_inn_visitor):
		_inn_visitor = get_tree().get_first_node_in_group("market_visitor")
		if not _inn_visitor:
			return
	var local := market_inn.to_local(_inn_visitor.global_position)
	var margin := 0.15 if _inn_cutaway else 0.0
	var inside := absf(local.x) < 3.77 + margin and local.z > -2.30 - margin and local.z < 2.35 + margin and local.y < 2.90
	if inside == _inn_cutaway:
		return
	_inn_cutaway = inside
	_inn_lamp.visible = inside
	for mesh in _inn_exterior:
		mesh.visible = not inside

func _inn_box(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	collision.position = center
	body.add_child(collision)

func _spawn_enclosure_piece(packed: PackedScene, pos: Vector3, yaw_deg: float, half_w: float, half_d: float,
		piece_name: String, col_boxes: Array) -> Node3D:
	var axes := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var fp := _sample_ground_footprint(pos, maxf(half_w, half_d) * 0.65)
	if not fp["hit"]:
		push_warning("Enclosure piece %s has no ground support." % piece_name)
		return null
	var y_min: float = fp["y_center"]
	var y_max: float = fp["y_center"]
	for sx in [-half_w, half_w]:
		for sz in [-half_d, half_d]:
			var c := pos + axes * Vector3(sx, 0.0, sz)
			var g := _sample_ground_point(c.x, c.z, fp["y_center"])
			if g["hit"]:
				y_min = minf(y_min, g["y"])
				y_max = maxf(y_max, g["y"])
	# Seat solidly so buried (-0.60m) stone plinth seals every downhill corner without burying uphill steps!
	pos.y = lerpf(fp["y_center"], y_min, 0.45) - 0.015
	var inst := _spawn_glb(packed, pos, yaw_deg, 1.0, false)
	if inst == null:
		return null
	inst.name = piece_name
	var body := StaticBody3D.new()
	body.name = "EnclosureCollider"
	inst.add_child(body)
	for cb in col_boxes:
		_inn_box(body, cb[0], cb[1])
	print("ENCLOSURE_GROUND name=%s y=%.3f span=[%.3f..%.3f]" % [piece_name, pos.y, y_min, y_max])
	return inst

func _build_market_enclosure() -> void:
	# Direction 2 Ancient Town Architectural Envelope:
	# Continuous tiled-roof North & South street flanks + 2nd-row stepped skyline roofs!
	var scene_wall: PackedScene = load("res://assets/models/market_courtyard_wall.glb")
	var scene_shed: PackedScene = load("res://assets/models/market_woodshed.glb")
	var scene_cottage: PackedScene = load("res://assets/models/market_cottage.glb")

	var wall_col := [
		[Vector3(0.0, 1.04, 0.0), Vector3(3.62, 2.08, 0.52)],
		[Vector3(-1.24, 0.28, 0.35), Vector3(0.46, 0.56, 0.46)],
	]
	var cottage_col := [
		[Vector3(0.0, 1.90, 0.0), Vector3(5.22, 3.80, 3.64)],
		[Vector3(-1.16, 0.26, 2.15), Vector3(1.74, 0.52, 0.78)],
		[Vector3(0.02, 0.30, 1.98), Vector3(0.56, 0.60, 0.56)],
	]

	# 1. Open Unobstructed Woodshed tucked flush at Inn's right plaster flank (yaw = 0°!)
	_spawn_enclosure_piece(scene_shed, Vector3(18.00, -6.50, 26.50), 0.0, 1.20, 0.64, "MarketWoodshed", [
		[Vector3(0.0, 1.22, 0.0), Vector3(2.42, 2.44, 1.32)],
	])

	# 2. North-Row Front Buildings & Courtyard Walls along Main Street (yaw = 0°)
	#    (West Smithy & General Shop slots are now filled by full tiled-roof ShopBlacksmith & ShopGeneral!)
	_spawn_enclosure_piece(scene_cottage, Vector3(-16.10, -6.50, 26.80), 0.0, 2.55, 1.75, "MarketCottage_WestEnd", cottage_col)
	_spawn_enclosure_piece(scene_wall, Vector3( 6.85, -6.50, 26.60), 0.0, 1.75, 0.25, "MarketWall_InnLeft", wall_col)
	_spawn_enclosure_piece(scene_cottage, Vector3(23.00, -6.50, 27.00), 0.0, 2.55, 1.75, "MarketCottage_EastFront", cottage_col)
	_spawn_enclosure_piece(scene_wall, Vector3(27.40, -6.50, 27.60), 0.0, 1.75, 0.25, "MarketWall_EastEnd", wall_col)

	# 3. Second-Row Stepped Background Skyline Cottages & Walls (eliminates empty upper lawn!)
	_spawn_enclosure_piece(scene_cottage, Vector3(-11.20, -6.50, 21.00),  0.0, 2.55, 1.75, "MarketCottage_NW1", cottage_col)
	_spawn_enclosure_piece(scene_cottage, Vector3(-17.40, -6.50, 21.80),  8.0, 2.55, 1.75, "MarketCottage_NW2", cottage_col)
	_spawn_enclosure_piece(scene_wall,    Vector3( -6.80, -6.50, 21.60),  0.0, 1.75, 0.25, "MarketWall_NW", wall_col)
	_spawn_enclosure_piece(scene_cottage, Vector3( 19.60, -6.50, 19.80),  0.0, 2.55, 1.75, "MarketCottage_NE1", cottage_col)
	_spawn_enclosure_piece(scene_cottage, Vector3( 25.80, -6.50, 21.20), -8.0, 2.55, 1.75, "MarketCottage_NE2", cottage_col)
	_spawn_enclosure_piece(scene_wall,    Vector3( 21.00, -6.50, 23.60),  0.0, 1.75, 0.25, "MarketWall_NE", wall_col)

	# 4. South Corner Framing Cottages (far bottom-left & bottom-right -> real 2-sided street canyon, 0 center block!)
	_spawn_enclosure_piece(scene_cottage, Vector3(-15.60, -6.50, 40.60), 180.0, 2.55, 1.75, "MarketCottage_SW", cottage_col)
	_spawn_enclosure_piece(scene_cottage, Vector3( 23.20, -6.50, 40.60), 180.0, 2.55, 1.75, "MarketCottage_SE", cottage_col)

func _build_town_edge_foliage() -> void:
	# Softens outer south parapet edges & cottage corners with crisp 16-bit pixel bush clusters + framing trees (ZERO lane block!)
	var bush_root := Node3D.new()
	bush_root.name = "TownEdgePixelBushes"
	add_child(bush_root)
	var bush_spots := [
		# Hugged tightly against the outer base of South parapets, boulders & cottage corners (natural rounded clusters!)
		[Vector3( -2.40, -6.50, 38.95), 0.86],
		[Vector3( -6.40, -6.50, 38.95), 0.94],
		[Vector3(-10.60, -6.50, 39.00), 0.90],
		[Vector3( -2.85, -6.50, 41.55), 1.05], # tucked right by SW outer boulder
		[Vector3(  9.40, -6.50, 38.95), 0.88],
		[Vector3( 13.80, -6.50, 38.95), 0.95],
		[Vector3( 17.60, -6.50, 39.00), 0.92],
		[Vector3( 18.85, -6.50, 41.75), 1.08], # tucked right by SE outer boulder
		[Vector3(-13.60, -6.50, 29.00), 0.85],
		[Vector3( 20.10, -6.50, 28.60), 0.88],
		[Vector3( 25.80, -6.50, 29.40), 0.98],
		[Vector3(-13.20, -6.50, 39.60), 0.92],
		[Vector3( 20.40, -6.50, 39.60), 0.92],
	]
	var card_mesh := QuadMesh.new()
	card_mesh.size = Vector2(0.92, 0.72)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214
	for bs in bush_spots:
		var p: Vector3 = bs[0]
		var sc: float = bs[1]
		var fp := _sample_ground_point(p.x, p.z, -6.50)
		if not fp["hit"]:
			continue
		var gy: float = fp["y"]
		# 3 gently fanned front-facing overlapping cards tilted softly back -> plump bush mound from ground AND overhead!
		var offsets := [
			[Vector3(-0.24, 0.0,  0.06), -22.0, 0.92],
			[Vector3( 0.00, 0.0, -0.05),   0.0, 1.06],
			[Vector3( 0.24, 0.0,  0.06),  22.0, 0.90],
		]
		for o in offsets:
			var mi := MeshInstance3D.new()
			mi.mesh = card_mesh
			mi.material_override = mat_parapet_shrub
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var off: Vector3 = o[0] * sc
			var yw_deg: float = o[1] + rng.randf_range(-6.0, 6.0)
			var s: float = sc * o[2]
			mi.position = Vector3(p.x + off.x, gy + 0.24 * s, p.z + off.z)
			mi.rotation = Vector3(deg_to_rad(-24.0), deg_to_rad(yw_deg), 0.0)
			mi.scale = Vector3(s, s, s)
			bush_root.add_child(mi)

	# Framing village trees tucked neatly outside the 2nd-row cottages (adds rich mountain-village silhouette!)
	if scene_maple != null:
		_spawn_maple_solid(Vector3(-14.60, -6.50, 19.60), 28.0, 0.86)
	if scene_pine != null:
		_spawn_pine_solid(Vector3( 27.40, -6.50, 33.40), -42.0, 0.92)
		_spawn_pine_solid(Vector3(-20.40, -6.50, 32.80),  35.0, 0.88)

func _build_market_verges() -> void:
	# Reuse the grass and leaf meshes without any extra rock or collision.
	var source := scene_rock_grass.instantiate()
	var grass := source.find_child("True3D_GrassClumps*", true, false) as MeshInstance3D
	var leaves := source.find_child("True3D_FallenLeaves*", true, false) as MeshInstance3D
	if not grass or not leaves:
		source.free()
		push_warning("Market verge meshes missing from the boulder scene.")
		return
	# Store X, uniform scale and Z. Y is sampled from the ground mesh.
	var verge: Array[Vector3] = [
		# Soft wild grass & fallen leaf clusters hugging South parapets & town edges
		Vector3(-11.2, 0.72, 38.7), Vector3(-7.6, 0.68, 38.7),
		Vector3( -3.8, 0.74, 38.7), Vector3(-1.2, 0.62, 38.7),
		Vector3(  8.4, 0.68, 38.7), Vector3(11.8, 0.72, 38.7),
		Vector3( 15.2, 0.70, 38.7), Vector3(18.4, 0.66, 38.7),
		Vector3(-12.6, 0.68, 28.6), Vector3(-7.2, 0.62, 26.2),
		Vector3(  5.2, 0.64, 27.0), Vector3(19.6, 0.66, 27.6),
		Vector3( 25.8, 0.70, 28.8), Vector3(-13.2, 0.68, 39.2),
		Vector3( 20.6, 0.68, 39.2), Vector3( 3.2, 0.56, 23.6)
	]
	var locations: Array[Vector3] = verge.duplicate()
	locations.append_array([
		Vector3( 8.6, 0.68, 26.9),
		Vector3(16.8, 0.65, 27.2), Vector3(-14.2, 0.70, 28.8),
		Vector3( 0.2, 0.50, 24.4)
	])
	for i in range(locations.size()):
		var point := locations[i]
		var base := Vector3(point.x, -6.50, point.z)
		var fp := _sample_ground_footprint(base, point.y)
		if not fp.hit:
			continue
		base.y = fp.y_min - 0.012
		var rot := Basis(Vector3.UP, i * 2.4)
		if i < verge.size():
			_add_ground_cover(grass.mesh, mat_grass_3d, rot.scaled(Vector3.ONE * point.y), base)
		_add_ground_cover(leaves.mesh, mat_fallen_maple, rot.scaled(Vector3.ONE * point.y * 1.15), base + Vector3.UP * 0.017)
	source.free()

# Each patch keeps its own bounds. Forward+ can instance visible patches
# with the same mesh and material as the ground cover around the boulders.
func _add_ground_cover(mesh: Mesh, finish: Material, axes: Basis, base: Vector3) -> void:
	var patch := MeshInstance3D.new()
	patch.mesh = mesh
	patch.material_override = finish
	patch.transform = Transform3D(axes, base)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch)

func _add_static_batch(parent: Node3D, mesh: Mesh, finish: Material, poses: Array[Transform3D]) -> void:
	if poses.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = poses.size()
	for i in range(poses.size()):
		batch.set_instance_transform(i, poses[i])
	var cover := MultiMeshInstance3D.new()
	cover.multimesh = batch
	cover.material_override = finish
	cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(cover)

func _spawn_camphor_centerpiece(pos: Vector3, yaw_deg: float, sc: float) -> Node3D:
	var fp := _sample_ground_footprint(pos, 1.55 * sc)
	if fp["hit"]:
		pos.y = lerpf(fp["y_center"], fp["y_min"], 0.35) - 0.015
	var inst := _spawn_glb(scene_camphor, pos, yaw_deg, sc, false)
	if inst == null:
		return null
	inst.name = "MarketCenturyCamphor"
	var body := StaticBody3D.new()
	body.name = "CamphorCurbAndTrunkCollider"
	# Octagonal dressed limestone bench curb (jumpable & smoothly walkable around!)
	var col_curb := CollisionShape3D.new()
	var cyl_curb := CylinderShape3D.new()
	cyl_curb.radius = 1.62
	cyl_curb.height = 0.60
	col_curb.shape = cyl_curb
	col_curb.position = Vector3(0.0, 0.28, 0.0)
	body.add_child(col_curb)
	# Ancient fluted camphor trunk core
	var col_tr := CollisionShape3D.new()
	var cyl_tr := CylinderShape3D.new()
	cyl_tr.radius = 0.72
	cyl_tr.height = 3.20
	col_tr.shape = cyl_tr
	col_tr.position = Vector3(0.0, 1.58, 0.0)
	body.add_child(col_tr)
	inst.add_child(body)
	# Twin zero-shadow warm candle lights tucked right inside the two hanging folk lanterns!
	for lpos in [Vector3(-1.59, 2.18, 0.14), Vector3(1.63, 2.30, 0.11)]:
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.74, 0.34)
		ol.light_energy = 1.75
		ol.omni_range = 7.4
		ol.shadow_enabled = false
		ol.position = lpos
		inst.add_child(ol)
	return inst

func _spawn_market_archway(pos: Vector3, yaw_deg: float, sc: float) -> Node3D:
	var packed: PackedScene = load("res://assets/models/market_archway.glb")
	var fp := _sample_ground_footprint(pos, 2.10 * sc)
	if fp["hit"]:
		pos.y = lerpf(fp["y_center"], fp["y_min"], 0.45) - 0.015
	var inst := _spawn_glb(packed, pos, yaw_deg, sc, false)
	if inst == null:
		return null
	inst.name = "MarketEntranceArchway"
	# Pillars & outer diagonal braces ONLY — leaves wide 3.44m central road 100% open & walkable!
	var body := StaticBody3D.new()
	body.name = "ArchwayPillarCollider"
	for sx in [-1.0, 1.0]:
		var col_p := CollisionShape3D.new()
		var cyl_p := CylinderShape3D.new()
		cyl_p.radius = 0.39
		cyl_p.height = 3.70
		col_p.shape = cyl_p
		col_p.position = Vector3(sx * 1.88, 1.85, 0.0)
		body.add_child(col_p)
		var col_b := CollisionShape3D.new()
		var box_b := BoxShape3D.new()
		box_b.size = Vector3(0.70, 1.55, 0.34)
		col_b.shape = box_b
		col_b.position = Vector3(sx * 2.42, 0.78, 0.0)
		body.add_child(col_b)
	inst.add_child(body)
	for sx in [-1.0, 1.0]:
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.74, 0.34)
		ol.light_energy = 1.50
		ol.omni_range = 6.2
		ol.shadow_enabled = false
		ol.position = Vector3(sx * 2.12, 2.50, 0.34)
		inst.add_child(ol)
	return inst

func _spawn_fence_chain(packed: PackedScene, pts: Array, prefix: String) -> void:
	# Join adjacent fence modules post-to-post (outer posts sit at local x = ±1.05m -> 2.10m span)
	# with exact Godot Y-yaw = atan2(-dz, dx) so every corner connects cleanly with zero sawtooth!
	for i in range(pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var dx := b.x - a.x
		var dz := b.z - a.z
		var seg_len := sqrt(dx * dx + dz * dz)
		if seg_len < 0.2:
			continue
		var mid := (a + b) * 0.5
		var yaw_deg := rad_to_deg(atan2(-dz, dx))
		var sx := seg_len / 2.10
		var fp := _sample_ground_footprint(mid, 0.95)
		if fp["hit"]:
			mid.y = lerpf(fp["y_center"], fp["y_min"], 0.45) - 0.012
		var inst := _spawn_glb(packed, mid, yaw_deg, 1.0, false)
		if inst == null:
			continue
		inst.name = "%s_%d" % [prefix, i + 1]
		inst.scale = Vector3(sx, 1.0, 1.0)
		var body := StaticBody3D.new()
		body.name = "PropCollider"
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.26, 0.88, 0.24)
		col.shape = box
		col.position = Vector3(0.0, 0.44, 0.0)
		body.add_child(col)
		inst.add_child(body)

func _spawn_market_prop(packed: PackedScene, pos: Vector3, yaw_deg: float, sc: float, prop_name: String, col_size: Vector3) -> Node3D:
	var fp := _sample_ground_footprint(pos, 0.85 * sc)
	if fp["hit"]:
		pos.y = lerpf(fp["y_center"], fp["y_min"], 0.40) - 0.010
	var inst := _spawn_glb(packed, pos, yaw_deg, sc, false)
	if inst == null:
		return null
	inst.name = prop_name
	var body := StaticBody3D.new()
	body.name = "PropCollider"
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = col_size
	col.shape = box
	col.position = Vector3(0.0, col_size.y * 0.5, 0.0)
	body.add_child(col)
	inst.add_child(body)
	return inst

func _spawn_lantern_post(packed: PackedScene, pos: Vector3, yaw_deg: float, prop_name: String) -> Node3D:
	var fp := _sample_ground_footprint(pos, 0.40)
	if fp["hit"]:
		pos.y = fp["y_center"] - 0.012
	var inst := _spawn_glb(packed, pos, yaw_deg, 1.0, false)
	if inst == null:
		return null
	inst.name = prop_name
	var body := StaticBody3D.new()
	body.name = "LanternPostCollider"
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.16
	cyl.height = 2.85
	col.shape = cyl
	col.position = Vector3(0.0, 1.42, 0.0)
	body.add_child(col)
	inst.add_child(body)
	var ol := OmniLight3D.new()
	ol.light_color = Color(1.0, 0.74, 0.34)
	ol.light_energy = 1.55
	ol.omni_range = 6.8
	ol.shadow_enabled = false
	ol.position = Vector3(0.55, 2.22, 0.0)
	inst.add_child(ol)
	return inst

func _spawn_market_stall(packed: PackedScene, pos: Vector3, yaw: float, kind: String) -> Node3D:
	const STALL_SCALE := 0.92
	var footprint := _sample_ground_footprint(pos, 1.55 * STALL_SCALE)
	if not footprint["hit"]:
		push_warning("Entrance market stall has no terrain support.")
		return null
	var stall_basis := Basis(Vector3.UP, deg_to_rad(yaw))
	var lowest_foot := INF
	var solids: Array[AABB] = []
	var is_produce := (kind == "produce")
	for x in [-1.47, 1.47]:
		for z in [-0.85, 0.88]:
			var foot := pos + stall_basis * Vector3(x, 0.0, z) * STALL_SCALE
			var ground := _sample_ground_point(foot.x, foot.z, footprint["y_center"])
			if not ground["hit"]:
				push_warning("Entrance market stall footing has no terrain support.")
				return null
			lowest_foot = minf(lowest_foot, ground["y"])
			var height: float = 2.82 if (is_produce and z <= 0.0) else 2.12
			solids.append(AABB(Vector3(x - 0.09, 0.0, z - 0.09), Vector3(0.18, height, 0.18)))
	pos.y = lowest_foot - 0.012
	var inst := _spawn_glb(packed, pos, yaw, STALL_SCALE)
	if inst == null:
		return null
	match kind:
		"tea":
			inst.name = "EntranceTeaStall"
			solids.append(AABB(Vector3(-1.45, 0.0, 0.14), Vector3(2.15, 0.875, 0.72)))
			solids.append(AABB(Vector3(0.76, 0.0, -0.84), Vector3(0.64, 0.71, 0.88)))
			solids.append(AABB(Vector3(0.885, 0.0, 0.23), Vector3(0.39, 0.41, 0.34)))
			solids.append(AABB(Vector3(1.655, 0.0, -0.30), Vector3(0.35, 0.40, 0.34)))
		"produce":
			inst.name = "EntranceProduceStall"
			solids.append(AABB(Vector3(-1.45, 0.0, 0.14), Vector3(2.69, 0.875, 0.72)))
			solids.append(AABB(Vector3(0.81, 0.0, -0.82), Vector3(0.62, 1.005, 0.62)))
		"snack":
			inst.name = "MarketSnackStall"
			solids.append(AABB(Vector3(-1.45, 0.0, -0.35), Vector3(2.90, 0.90, 1.24)))
			solids.append(AABB(Vector3(-0.68, 0.0, 0.90), Vector3(1.26, 0.48, 0.42)))
		"blacksmith":
			inst.name = "MarketBlacksmithStall"
			solids.append(AABB(Vector3(-1.44, 0.0, -0.76), Vector3(1.06, 1.90, 1.56)))
			solids.append(AABB(Vector3(-0.56, 0.0, 0.08), Vector3(1.52, 0.92, 0.84)))
			solids.append(AABB(Vector3(-0.08, 0.0, -0.82), Vector3(1.48, 1.65, 0.34)))
		"goods":
			inst.name = "MarketGoodsStall"
			solids.append(AABB(Vector3(-1.45, 0.0, -0.06), Vector3(2.26, 1.22, 0.96)))
			solids.append(AABB(Vector3(0.80, 0.0, 0.14), Vector3(0.66, 1.05, 0.66)))

	var body := StaticBody3D.new()
	body.name = "StallCollider"
	inst.add_child(body)
	for solid in solids:
		var box := BoxShape3D.new()
		box.size = solid.size
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = solid.get_center()
		body.add_child(shape)

	# Warm zero-shadow stall lanterns & cooking/forge firelight (100% 165Hz safe!)
	if kind == "tea":
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.73, 0.34)
		lamp.light_energy = 1.65
		lamp.omni_range = 5.4
		lamp.shadow_enabled = false
		lamp.position = Vector3(0.76, 1.72, 0.86)
		inst.add_child(lamp)
	elif kind == "snack":
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.74, 0.34)
		lamp.light_energy = 1.65
		lamp.omni_range = 5.8
		lamp.shadow_enabled = false
		lamp.position = Vector3(1.30, 1.78, 0.94)
		inst.add_child(lamp)
		var stove_glow := OmniLight3D.new()
		stove_glow.light_color = Color(1.0, 0.42, 0.10)
		stove_glow.light_energy = 1.35
		stove_glow.omni_range = 3.4
		stove_glow.shadow_enabled = false
		stove_glow.position = Vector3(0.98, 1.02, 0.62)
		inst.add_child(stove_glow)
	elif kind == "blacksmith":
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.74, 0.34)
		lamp.light_energy = 1.60
		lamp.omni_range = 5.6
		lamp.shadow_enabled = false
		lamp.position = Vector3(1.30, 1.78, 0.94)
		inst.add_child(lamp)
		forge_fire_light = OmniLight3D.new()
		forge_fire_light.light_color = Color(1.0, 0.38, 0.08)
		forge_fire_light.light_energy = 2.35
		forge_fire_light.omni_range = 5.6
		forge_fire_light.shadow_enabled = false
		forge_fire_light.position = Vector3(-0.92, 1.08, -0.05)
		inst.add_child(forge_fire_light)
	elif kind == "goods":
		for lx in [-1.02, 1.04]:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.74, 0.34)
			lamp.light_energy = 1.40
			lamp.omni_range = 5.2
			lamp.shadow_enabled = false
			lamp.position = Vector3(lx, 1.72, 0.88)
			inst.add_child(lamp)
	return inst

func _build_market_overhead_garlands(arch_inst: Node3D, camphor_inst: Node3D, poles: Array[Node3D]) -> void:
	# Physically anchored overhead catenary hemp cords + warm cream lanterns spanning cleanly across the Main Street!
	if arch_inst == null or camphor_inst == null or poles.size() < 4:
		return
	var spans := [
		[poles[0].to_global(Vector3(0.0, 2.74, 0.0)), camphor_inst.to_global(Vector3(-1.85, 3.18, 0.20)), 0.34, 4],
		[camphor_inst.to_global(Vector3(-1.60, 3.12, 0.45)), poles[1].to_global(Vector3(0.0, 2.74, 0.0)), 0.28, 3],
		[camphor_inst.to_global(Vector3( 1.90, 3.22, 0.25)), poles[2].to_global(Vector3(0.0, 2.74, 0.0)), 0.34, 4],
		[poles[2].to_global(Vector3(0.0, 2.74, 0.0)), poles[3].to_global(Vector3(0.0, 2.74, 0.0)),          0.30, 4],
	]
	var holder := Node3D.new()
	holder.name = "MarketOverheadGarlands"
	add_child(holder)

	var cord_cyl := CylinderMesh.new()
	cord_cyl.top_radius = 0.012
	cord_cyl.bottom_radius = 0.012
	cord_cyl.height = 1.0
	cord_cyl.radial_segments = 6
	cord_cyl.rings = 0
	cord_cyl.cap_top = false
	cord_cyl.cap_bottom = false

	var paper := ShaderMaterial.new()
	paper.shader = load("res://shaders/market_lantern.gdshader")
	var lan_sph := SphereMesh.new()
	lan_sph.radius = 0.135
	lan_sph.height = 0.29
	lan_sph.radial_segments = 12
	lan_sph.rings = 6

	var cap_cyl := CylinderMesh.new()
	cap_cyl.top_radius = 0.068
	cap_cyl.bottom_radius = 0.068
	cap_cyl.height = 0.032
	cap_cyl.radial_segments = 10
	cap_cyl.rings = 0

	var cords: Array[Transform3D] = []
	var shades: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	for sp in spans:
		var p0: Vector3 = sp[0]
		var p1: Vector3 = sp[1]
		var sag: float = sp[2]
		var n_lan: int = sp[3]
		var segs := (n_lan + 1) * 2
		var prev := p0
		for i in range(1, segs + 1):
			var t := float(i) / float(segs)
			var cur := p0.lerp(p1, t) - Vector3(0.0, 4.0 * sag * t * (1.0 - t), 0.0)
			var d := cur - prev
			var axis := Basis(Quaternion(Vector3.UP, d.normalized())).scaled_local(Vector3(1.0, d.length(), 1.0))
			cords.append(Transform3D(axis, (prev + cur) * 0.5))
			prev = cur
		for li in range(n_lan):
			var t := float(li + 1) / float(n_lan + 1)
			var lp := p0.lerp(p1, t) - Vector3(0.0, 4.0 * sag * t * (1.0 - t) + 0.157, 0.0)
			shades.append(Transform3D(Basis.IDENTITY, lp))
			for dy in [-0.145, 0.145]:
				caps.append(Transform3D(Basis.IDENTITY, lp + Vector3(0.0, dy, 0.0)))
	_add_static_batch(holder, cord_cyl, mat_stall_hemp, cords)
	_add_static_batch(holder, lan_sph, paper, shades)
	_add_static_batch(holder, cap_cyl, mat_stall_iron, caps)

func _build_market_life_particles(tea_inst: Node3D, snack_inst: Node3D, smith_inst: Node3D) -> void:
	# Soft radial wisp texture shared by cooking steam & forge sparks (zero asset bloat!)
	var wisp_img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in range(24):
		for x in range(24):
			var d := Vector2(float(x) - 11.5, float(y) - 11.5).length() / 11.0
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.8)
			wisp_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var wisp_tex := ImageTexture.create_from_image(wisp_img)

	var steam_mesh := QuadMesh.new()
	steam_mesh.size = Vector2(0.41, 0.41)
	var steam_mat := StandardMaterial3D.new()
	steam_mat.albedo_texture = wisp_tex
	steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	steam_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	steam_mat.vertex_color_use_as_albedo = true
	steam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	steam_mesh.material = steam_mat

	# Steamer baskets and the actual teapot spout, in each stall's local space.
	var steam_sources: Array = []
	if snack_inst != null:
		steam_sources.append([snack_inst, Vector3(0.98, 1.72, 0.46), 16, 0.34])
		steam_sources.append([snack_inst, Vector3(0.36, 1.18, 0.52), 10, 0.24])
	if tea_inst != null:
		# build_market_stalls.py: (-1.12 + .242, -.54 - .062, .877 + .190).
		steam_sources.append([tea_inst, Vector3(-0.878, 1.067, 0.602), 9, 0.105])
	for ss in steam_sources:
		var parent_n: Node3D = ss[0]
		var gp := GPUParticles3D.new()
		gp.name = "MarketCookingSteam"
		gp.amount = ss[2]
		gp.local_coords = true
		gp.lifetime = 1.55
		gp.preprocess = 1.5
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gp.position = ss[1]
		gp.visibility_aabb = AABB(Vector3(-0.8, -0.4, -0.6), Vector3(1.6, 1.8, 2.4))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.012 if parent_n == tea_inst else 0.075
		# Local +Z points out of the stall. Steam clears the eave before rising.
		pm.direction = Vector3(0.0, 0.24, 1.0) if parent_n == snack_inst else Vector3.UP
		pm.spread = 8.0
		pm.initial_velocity_min = 0.52 if parent_n == snack_inst else 0.24
		pm.initial_velocity_max = 0.68 if parent_n == snack_inst else 0.36
		pm.gravity = Vector3(0.045, 0.15, 0.12)
		pm.scale_min = ss[3] * 1.6
		pm.scale_max = ss[3] * 3.4
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.06 if parent_n == tea_inst else 0.22, 0.72, 1.0])
		g.colors = PackedColorArray([
			Color(0.98, 0.96, 0.92, 0.0),
			Color(0.98, 0.95, 0.90, 0.36),
			Color(0.96, 0.94, 0.90, 0.17),
			Color(0.95, 0.93, 0.90, 0.0),
		])
		if parent_n == tea_inst:
			# Gentle, translucent wisps that start narrow enough to see the spout.
			g.set_color(1, Color(0.98, 0.95, 0.90, 0.10))
			g.set_color(2, Color(0.96, 0.94, 0.90, 0.035))
			var expansion := CurveTexture.new()
			expansion.curve = Curve.new()
			expansion.curve.add_point(Vector2(0.0, 0.32))
			expansion.curve.add_point(Vector2(0.48, 0.74))
			expansion.curve.add_point(Vector2(1.0, 1.0))
			pm.scale_curve = expansion
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		gp.process_material = pm
		gp.draw_pass_1 = steam_mesh
		parent_n.add_child(gp)

	# 2. Subtle amber hearth embers drifting up from Blacksmith's coal forge!
	if smith_inst != null:
		var sparks := GPUParticles3D.new()
		sparks.name = "BlacksmithForgeSparks"
		sparks.amount = 14
		sparks.lifetime = 1.5
		sparks.preprocess = 1.0
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sparks.position = Vector3(-1.56, 1.18, -0.26)
		sparks.visibility_aabb = AABB(Vector3(-0.8, -0.2, -0.8), Vector3(1.6, 1.8, 1.6))
		var spm := ParticleProcessMaterial.new()
		spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		spm.emission_sphere_radius = 0.18
		spm.direction = Vector3(0.0, 1.0, 0.0)
		spm.spread = 24.0
		spm.initial_velocity_min = 0.35
		spm.initial_velocity_max = 0.78
		spm.gravity = Vector3(0.04, 0.18, 0.02)
		spm.turbulence_enabled = true
		spm.turbulence_noise_strength = 0.28
		spm.scale_min = 0.35
		spm.scale_max = 0.75
		var sg := Gradient.new()
		sg.offsets = PackedFloat32Array([0.0, 0.20, 0.75, 1.0])
		sg.colors = PackedColorArray([
			Color(1.0, 0.78, 0.24, 0.0),
			Color(1.0, 0.52, 0.08, 0.95),
			Color(0.95, 0.24, 0.03, 0.72),
			Color(0.85, 0.12, 0.02, 0.0),
		])
		var sgt := GradientTexture1D.new()
		sgt.gradient = sg
		spm.color_ramp = sgt
		sparks.process_material = spm
		var smesh := QuadMesh.new()
		smesh.size = Vector2(0.065, 0.065)
		var smat := StandardMaterial3D.new()
		smat.albedo_texture = wisp_tex
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		smat.vertex_color_use_as_albedo = true
		smesh.material = smat
		sparks.draw_pass_1 = smesh
		smith_inst.add_child(sparks)

func _build_unified_cliff_and_pavilion() -> void:
	var cliff_root := _spawn_glb(scene_cliff_base, Vector3.ZERO, 0.0, 1.0, true)
	_index_ground_meshes(cliff_root)

	var taiji := MeshInstance3D.new()
	var tquad := PlaneMesh.new()
	tquad.size = Vector2(5.4, 5.4)
	taiji.mesh = tquad
	taiji.material_override = aura_taiji_mat
	taiji.position = Vector3(0.3, 0.025, 0.9)
	add_child(taiji)

	# Seat pavilion plinth 1.5cm into the Z=1.30 coping slab so ZERO bottom/top faces are coplanar!
	var pav_pos := Vector3(-6.8, 1.285, -5.6)
	var pav_inst := _spawn_glb(scene_pavilion, pav_pos, 42.0, 1.0, true)
	_register_armillary_sphere(pav_inst)
	_build_smooth_stair_ramps()

	# P0 Optimized Warm Pavilion Glow (NO 6-face omnidirectional shadow cubemap! Saves millions of tris/frame!)
	pavilion_center_light = OmniLight3D.new()
	pavilion_center_light.light_color = Color(1.0, 0.70, 0.28)
	pavilion_center_light.light_energy = 5.4
	pavilion_center_light.omni_range = 17.0
	pavilion_center_light.shadow_enabled = false
	pavilion_center_light.position = pav_pos + Vector3(0.0, 2.7, 0.0)
	add_child(pavilion_center_light)

	# Single warm subtle lantern spillover light toward the stairs & dragon stele (zero shadow cost!)
	var front_lantern := OmniLight3D.new()
	front_lantern.light_color = Color(1.0, 0.64, 0.24)
	front_lantern.light_energy = 2.8
	front_lantern.omni_range = 11.5
	front_lantern.shadow_enabled = false
	front_lantern.position = pav_pos + Vector3(2.8, 3.3, 2.6)
	add_child(front_lantern)

func _add_stair_ramp(ramp_name: String, p_bot: Vector3, p_top: Vector3, width: float, thickness: float = 0.24) -> void:
	var delta := p_top - p_bot
	var ramp_len := delta.length()
	if ramp_len < 0.05:
		return
	var fwd_up := delta / ramp_len
	var right_dir := fwd_up.cross(Vector3.UP).normalized()
	var ramp_nrm := right_dir.cross(fwd_up).normalized()
	if ramp_nrm.y < 0.0:
		right_dir = -right_dir
		ramp_nrm = -ramp_nrm
	# Strictly right-handed orthonormal basis (X x Y = +Z, det = +1.000!) so physics normals & depenetration NEVER invert!
	var z_axis := right_dir.cross(ramp_nrm).normalized()

	var body := StaticBody3D.new()
	body.name = ramp_name
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, thickness, ramp_len)
	col.shape = box
	body.add_child(col)
	var center := (p_bot + p_top) * 0.5 - ramp_nrm * (thickness * 0.5)
	body.transform = Transform3D(Basis(right_dir, ramp_nrm, z_axis), center)
	add_child(body)

func _build_smooth_stair_ramps() -> void:
	# Precision invisible smooth ramps clearing all 90° terrace/plinth coping lips -> silky zero-snag climb straight into the Pavilion!
	var pav_base := Vector3(-6.8, 0.0, -5.6)
	var fwd_down := Vector3(sin(deg_to_rad(42.0)), 0.0, cos(deg_to_rad(42.0)))

	# 1. Lower 6-step connecting staircase: Taiji Courtyard (Y=0.0) -> cleanly over Terrace Coping lip (r=4.56, Y=1.32)
	_add_stair_ramp(
		"Ramp_CourtyardToTerrace",
		pav_base + fwd_down * 6.72 + Vector3(0.0, 0.0, 0.0),
		pav_base + fwd_down * 4.56 + Vector3(0.0, 1.32, 0.0),
		2.60
	)

	# 2. Upper 4-step Pavilion entrance staircase: Terrace lip (r=4.56, Y=1.32) -> cleanly over Pavilion Plinth lip (r=3.30, Y=2.22)
	_add_stair_ramp(
		"Ramp_TerraceToPavilion",
		pav_base + fwd_down * 4.56 + Vector3(0.0, 1.32, 0.0),
		pav_base + fwd_down * 3.30 + Vector3(0.0, 2.22, 0.0),
		1.82
	)

	# 2b. Flat entry bridge seamlessly joining top of Pavilion steps onto Pavilion Interior Deck (Y=2.205)
	_add_stair_ramp(
		"Ramp_PavilionEntryBridge",
		pav_base + fwd_down * 3.30 + Vector3(0.0, 2.22, 0.0),
		pav_base + fwd_down * 2.80 + Vector3(0.0, 2.21, 0.0),
		1.82
	)

	# 3. Single Dead-Straight Unified Upper Mountain Flight (Octagonal Platform P1_N -> Taiji Courtyard P0):
	#    Deep solid bedrock foundation (2.20m thick, 3.56m wide) -> 100% ZERO hollow void, ZERO snag, ZERO tunnel!
	var u1_dir := Vector3(-0.2137, 0.0, 0.9769)
	var p0_top := Vector3(-2.87, 0.02, 4.17)
	var p1_n   := Vector3(-4.60, -3.54, 12.08)
	_add_stair_ramp(
		"Ramp_UpperUnified",
		p1_n,
		p0_top,
		3.56,
		2.20
	)
	_add_stair_ramp(
		"Bridge_TaijiEntry",
		p0_top,
		p0_top - u1_dir * 0.95 + Vector3(0.0, -0.02, 0.0),
		3.56,
		1.20
	)
	_add_stair_ramp(
		"Bridge_OctNorth",
		Vector3(-4.84, -3.54, 13.18),
		Vector3(-4.58, -3.54, 12.02),
		3.56,
		2.20
	)

	# 4b. Solid Octagonal Viewing Platform Deck + Full Bedrock Core (ZERO hollow under-deck space!)
	var oct_body := StaticBody3D.new()
	oct_body.name = "Deck_OctViewingPlatform"
	var oct_col := CollisionShape3D.new()
	var oct_cyl := CylinderShape3D.new()
	oct_cyl.radius = 2.56
	oct_cyl.height = 0.28
	oct_col.shape = oct_cyl
	oct_body.add_child(oct_col)
	oct_body.position = Vector3(-4.90, -3.55 - 0.14, 14.64)
	add_child(oct_body)

	# Failsafe solid masonry cylinder core (Y = -7.40 .. -3.80) -> 100% impossible to walk under platform!
	var ret_core := StaticBody3D.new()
	ret_core.name = "Core_OctRetainingWall"
	var ret_col := CollisionShape3D.new()
	var ret_cyl := CylinderShape3D.new()
	ret_cyl.radius = 2.52
	ret_cyl.height = 3.60
	ret_col.shape = ret_cyl
	ret_core.add_child(ret_col)
	ret_core.position = Vector3(-4.90, -3.80 - 1.80, 14.64)
	add_child(ret_core)

	# 5. Lower Mountain Flight (Clearing P2 -> Octagonal Platform P1_SOUTH):
	#    Deep 3.20m solid bedrock prism reaching Y=-3.54 BEFORE Bridge_OctSouth & spanning full rail width (3.58m) ->
	#    100% ZERO wall lip climbing UP + 100% solid underside so player can NEVER enter or get stuck under stairs!
	_add_stair_ramp(
		"Ramp_MtnStair2",
		Vector3(-0.22, -6.56, 22.09),
		Vector3(-3.45, -3.54, 17.31),
		3.58,
		3.20
	)
	_add_stair_ramp(
		"Bridge_OctSouth",
		Vector3(-3.42, -3.54, 17.35),
		Vector3(-4.85, -3.54, 15.20),
		3.58,
		3.20
	)

func _build_true3d_trees_and_grounded_foliage() -> void:
	# One red maple on the west shoulder, opposite the summit pine.
	_spawn_maple_solid(Vector3(-8.3, -0.35, -1.1), 22.0, 1.16)

	# Monumental Ancient Mossy Dragon Stone Stele (P1: decimated 20k + 1 simple BoxShape3D instead of 100k trimesh!)
	var stele_pos := Vector3(-1.52, -0.02, -3.02)
	_spawn_glb(scene_dragon_stele, stele_pos, 28.0, 1.04, false)
	var stele_body := StaticBody3D.new()
	stele_body.position = stele_pos + Vector3(0.0, 1.40, 0.0)
	stele_body.rotation.y = deg_to_rad(28.0)
	var stele_col := CollisionShape3D.new()
	var stele_box := BoxShape3D.new()
	stele_box.size = Vector3(1.45, 2.80, 0.88)
	stele_col.shape = stele_box
	stele_body.add_child(stele_col)
	add_child(stele_body)

	_spawn_pine_solid(Vector3(-0.35, -0.10, -4.85), -10.0, 1.18)

	# Grounded 3D Lichen-Mossy Boulders (cleanly clear of ALL stair treads & balustrades — ZERO clipping!)
	var grounded_foliage := [
		[Vector3(-6.1,  0.00,  1.2),  30.0, 0.72],
		[Vector3(-8.4, -2.50,  8.8), -25.0, 0.92], # Moved cleanly off stair steps onto west mountainside!
		[Vector3( 2.2, -0.05,  4.6),  70.0, 0.72], # Moved cleanly clear of east stair rail onto cliff edge!
		[Vector3(-3.3, -0.02, -4.6), 140.0, 0.72],
		[Vector3( 0.35, -0.02, -4.45), 15.0, 0.76],
		[Vector3(-9.2,  0.45, -3.2), 110.0, 1.05],
		[Vector3( 6.8, -0.08,  1.2), -55.0, 0.72],
		[Vector3( 6.5, -0.08, -0.8),  40.0, 0.68],
	]
	for g in grounded_foliage:
		_spawn_boulder_solid(g[0], g[1], g[2])

func _register_armillary_sphere(pav_root: Node) -> void:
	armillary_rings.clear()
	armillary_core = null
	if pav_root == null:
		return
	var stack: Array[Node] = [pav_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D:
			if n.name.begins_with("ArmillaryRing_"):
				armillary_rings.append(n as Node3D)
			elif n.name == "ArmillaryCore":
				armillary_core = n as Node3D
		for c in n.get_children():
			stack.append(c)

func _build_atmosphere_particles() -> void:
	# 1. Drifting Autumn Cinnabar Maple Leaves (delicate razor-sharp 5-pointed Japanese maple star matching real 3D foliage!)
	var leaf_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	leaf_img.fill(Color(0, 0, 0, 0))
	var lobe_dirs := [
		Vector2(0.0, -1.0),
		Vector2(0.76, -0.58),
		Vector2(-0.76, -0.58),
		Vector2(0.84, 0.26),
		Vector2(-0.84, 0.26),
	]
	var lobe_lens := [0.95, 0.80, 0.80, 0.56, 0.56]
	for y in range(32):
		for x in range(32):
			var p := Vector2((float(x) - 15.5) / 14.5, (float(y) - 17.5) / 14.5)
			var inside := false
			for li in range(5):
				var d: Vector2 = lobe_dirs[li].normalized()
				var proj := p.dot(d)
				var perp := absf(p.x * d.y - p.y * d.x)
				var max_l: float = lobe_lens[li]
				if proj >= -0.06 and proj <= max_l:
					var u := clampf(proj / max_l, 0.0, 1.0)
					var half_w := sin(u * PI) * 0.22 * (1.0 - u * 0.35)
					if perp <= half_w:
						inside = true
						break
			# Tiny slender leaf stem
			if absf(p.x) < 0.055 and p.y > 0.0 and p.y < 0.45:
				inside = true
			if inside:
				var shade := clampf(1.0 - p.length() * 0.26, 0.72, 1.0)
				leaf_img.set_pixel(x, y, Color(shade, shade * 0.92, shade * 0.88, 1.0))
	var leaf_tex := ImageTexture.create_from_image(leaf_img)

	var leaves := GPUParticles3D.new()
	leaves.name = "FallingMapleLeaves"
	leaves.amount = 18
	leaves.lifetime = 6.8
	leaves.preprocess = 4.5
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaves.position = Vector3(-8.3, 4.8, -1.1)
	leaves.visibility_aabb = AABB(Vector3(-12, -9, -12), Vector3(28, 16, 24))

	var lp := ParticleProcessMaterial.new()
	lp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	lp.emission_box_extents = Vector3(1.65, 0.85, 1.65)
	lp.direction = Vector3(1.0, -0.52, 0.24).normalized()
	lp.spread = 26.0
	lp.initial_velocity_min = 0.85
	lp.initial_velocity_max = 1.85
	lp.gravity = Vector3(0.38, -0.52, 0.12)
	lp.angular_velocity_min = -130.0
	lp.angular_velocity_max = 130.0
	lp.turbulence_enabled = true
	lp.turbulence_noise_strength = 0.58
	lp.turbulence_noise_scale = 2.6
	lp.scale_min = 0.75
	lp.scale_max = 1.25

	var lgrad := Gradient.new()
	lgrad.offsets = PackedFloat32Array([0.0, 0.10, 0.55, 0.88, 1.0])
	lgrad.colors = PackedColorArray([
		Color(0.84, 0.14, 0.04, 0.0),
		Color(0.86, 0.13, 0.03, 1.0),
		Color(0.76, 0.10, 0.02, 1.0),
		Color(0.90, 0.22, 0.05, 0.90),
		Color(0.84, 0.16, 0.04, 0.0),
	])
	var lgrad_tex := GradientTexture1D.new()
	lgrad_tex.gradient = lgrad
	lp.color_ramp = lgrad_tex
	leaves.process_material = lp

	var lmesh := QuadMesh.new()
	lmesh.size = Vector2(0.14, 0.14)
	var lmat := StandardMaterial3D.new()
	lmat.albedo_texture = leaf_tex
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	lmat.alpha_scissor_threshold = 0.45
	lmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lmat.vertex_color_use_as_albedo = true
	lmat.roughness = 0.78
	lmesh.material = lmat
	leaves.draw_pass_1 = lmesh
	add_child(leaves)

	# 2. Luminous Xianxia Golden-Jade Spirit Qi Motes (灵气浮光 rising around Taiji Plaza & Pavilion!)
	var mote_img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in range(24):
		for x in range(24):
			var d := Vector2(float(x) - 11.5, float(y) - 11.5).length() / 11.0
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
			mote_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var mote_tex := ImageTexture.create_from_image(mote_img)

	var motes := GPUParticles3D.new()
	motes.name = "SpiritQiMotes"
	motes.amount = 44
	motes.lifetime = 5.4
	motes.preprocess = 3.5
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.position = Vector3(-1.2, 0.9, -1.2)
	motes.visibility_aabb = AABB(Vector3(-12, -3, -12), Vector3(24, 14, 24))

	var mp := ParticleProcessMaterial.new()
	mp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mp.emission_box_extents = Vector3(6.8, 1.2, 6.2)
	mp.direction = Vector3(0.0, 1.0, 0.0)
	mp.spread = 22.0
	mp.initial_velocity_min = 0.25
	mp.initial_velocity_max = 0.65
	mp.gravity = Vector3(0.08, 0.14, -0.04)
	mp.turbulence_enabled = true
	mp.turbulence_noise_strength = 0.35
	mp.turbulence_noise_scale = 1.8
	mp.scale_min = 0.55
	mp.scale_max = 1.25

	var mgrad := Gradient.new()
	mgrad.offsets = PackedFloat32Array([0.0, 0.22, 0.72, 1.0])
	mgrad.colors = PackedColorArray([
		Color(0.45, 0.96, 0.85, 0.0),
		Color(0.98, 0.88, 0.52, 0.85),
		Color(0.42, 0.95, 0.86, 0.78),
		Color(0.98, 0.88, 0.52, 0.0),
	])
	var mgrad_tex := GradientTexture1D.new()
	mgrad_tex.gradient = mgrad
	mp.color_ramp = mgrad_tex
	motes.process_material = mp

	var mmesh := QuadMesh.new()
	mmesh.size = Vector2(0.14, 0.14)
	var mmat := StandardMaterial3D.new()
	mmat.albedo_texture = mote_tex
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mmat.vertex_color_use_as_albedo = true
	mmesh.material = mmat
	motes.draw_pass_1 = mmesh
	add_child(motes)
