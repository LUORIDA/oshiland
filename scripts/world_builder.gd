@tool
extends Node3D
class_name XianxiaWorldBuilder

var cloud_mat: ShaderMaterial
var aura_taiji_mat: ShaderMaterial

# 《逸剑风云决》 16-bit HD-2D Pixel Art Material Suite (installed by pixel_palette.gd)
var market_inn: Node3D
var _inn_exterior: Array[MeshInstance3D] = []
var _inn_cutaway := false
var _inn_lamp: OmniLight3D
var _inn_visitor: Node3D
var mat_inn_lime: ShaderMaterial
var mat_inn_wood: ShaderMaterial
var mat_inn_window: Material
var mat_market_slate: ShaderMaterial
var mat_pavers: ShaderMaterial
var mat_pavers_oct: ShaderMaterial
var mat_pavilion_deck: ShaderMaterial
var mat_dragon_stele: ShaderMaterial
var mat_carved_stone: ShaderMaterial
var mat_cliff_rock: ShaderMaterial
var mat_boulder_rock: ShaderMaterial
var mat_bark_maple: ShaderMaterial
var mat_bark_pine: ShaderMaterial
var mat_bark_willow: ShaderMaterial
var mat_bark_camphor: ShaderMaterial
var mat_qinglan_bark: ShaderMaterial
var mat_weathered_plank: ShaderMaterial
var mat_warm_timber: ShaderMaterial
var mat_boat_hull: ShaderMaterial
var mat_bridge_limestone: ShaderMaterial
var mat_retaining_wall: ShaderMaterial
var mat_stele_carved: ShaderMaterial
var mat_slate_roof_clean: ShaderMaterial
var mat_bamboo_awning: ShaderMaterial
var mat_burlap_sack: ShaderMaterial
var mat_meadow_tufts: ShaderMaterial
var mat_south_shrub: ShaderMaterial
var mat_riverbank_cliff: ShaderMaterial
var mat_riverbank_turf: ShaderMaterial
var mat_granite_facet: ShaderMaterial
var mat_riverbed_stone: ShaderMaterial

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
var mat_pavilion_ridge: ShaderMaterial
var mat_inn_roof: ShaderMaterial
var mat_enclosure_roof: ShaderMaterial
var mat_pixel_stone: ShaderMaterial
var mat_smithy_floor: ShaderMaterial
var mat_step_granite: ShaderMaterial
var mat_town_atlas: ShaderMaterial
var mat_town_atlas_emit: ShaderMaterial
var mat_parapet_shrub: ShaderMaterial
var mat_flora_atlas: ShaderMaterial
var mat_gold: ShaderMaterial
var mat_lantern: Material

# Stylized True-3D Volumetric Foliage Materials (Cloud-Dome Smooth Normals + Backlight + Breeze)
var mat_maple_leaves: ShaderMaterial
var mat_pine_needles: ShaderMaterial
var mat_willow_leaves: ShaderMaterial
var mat_camphor_leaves: ShaderMaterial
var mat_mill_maple_leaves: ShaderMaterial
var mat_bamboo_leaves: ShaderMaterial
var mat_bamboo_culm: ShaderMaterial
var mat_pixel_water: ShaderMaterial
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
var _south_waterwheel: Node3D
var _south_boat: Node3D
var _south_boat_base_y := -8.72
var _south_bobber: Node3D
var _south_bobber_base_y := -8.74
var _south_spout_mat: ShaderMaterial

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

func build_world() -> void:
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
	if Engine.is_editor_hint():
		return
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
	# Qinglan South Suburb live waterwheel spin, gentle black-awning boat rocking & fishing bobber dip!
	if _south_waterwheel != null and is_instance_valid(_south_waterwheel):
		_south_waterwheel.rotation.z += delta * 0.72
	if _south_boat != null and is_instance_valid(_south_boat):
		_south_boat.position.y = _south_boat_base_y + sin(world_time * 1.45) * 0.032
		_south_boat.rotation.x = sin(world_time * 1.15 + 0.8) * 0.018
		_south_boat.rotation.z = cos(world_time * 1.65) * 0.022
	if _south_bobber != null and is_instance_valid(_south_bobber):
		var nibble := sin(world_time * 2.4) * 0.014 + maxf(0.0, sin(world_time * 0.55) - 0.86) * -0.18
		_south_bobber.position.y = _south_bobber_base_y + nibble

func _load_3d_assets() -> void:
	scene_cliff_base        = load("res://assets/models/cliff_terrace_base.glb")
	scene_pavilion          = load("res://assets/models/pavilion_hero_v1.glb")
	scene_maple             = load("res://assets/models/maple_tree.glb")
	scene_camphor           = load("res://assets/models/camphor_tree.glb")
	scene_pine              = load("res://assets/models/huangshan_pine.glb")
	scene_rock_grass        = load("res://assets/models/mossy_rock_grass.glb")
	scene_dragon_stele      = load("res://assets/models/dragon_stele.glb")
	scene_mountain_clearing = load("res://assets/models/mountain_foot_clearing.glb")

func _init_materials() -> void:
	cloud_mat = ShaderMaterial.new()
	cloud_mat.shader = load("res://shaders/cloud_sea.gdshader")

	aura_taiji_mat = ShaderMaterial.new()
	aura_taiji_mat.shader = load("res://shaders/pixel_taiji_mosaic.gdshader")
	aura_taiji_mat.set_shader_parameter("mosaic", load("res://assets/textures/pixel/taiji_mosaic_pixel.png"))
	aura_taiji_mat.set_shader_parameter("gold_glow", 0.34)

	_init_surfaces()

# Half-runs include the hidden overlap in the Blender meshes. They affect
# only the painted edge. Physics continues to use the smooth stair ramps.
func _set_tread_frame(mesh: MeshInstance3D) -> void:
	var down: Vector2
	var width := 3.20
	if mesh.name.begins_with("MtnStair1_Step_"):
		down = Vector2(0.0, (8.10 / 18.0 + 0.16) * 0.5)
	elif mesh.name.begins_with("MtnStair2_Step_"):
		down = Vector2(0.0, (5.40 / 12.0 + 0.16) * 0.5)
	elif mesh.name.begins_with("PavConnectStep_"):
		down = Vector2(0.0, 0.23)
		width = 3.20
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
	mat_forge_coal      = _make_matte_prop(Color(0.06, 0.055, 0.052), 0.96, 0.04)
	mat_forge_embers    = StandardMaterial3D.new()
	mat_forge_embers.albedo_color = Color(1.0, 0.36, 0.05)
	mat_forge_embers.roughness = 0.76
	mat_forge_embers.emission_enabled = true
	mat_forge_embers.emission = Color(1.0, 0.26, 0.02)
	mat_forge_embers.emission_energy_multiplier = 3.8
	mat_stall_bokchoy_g = _make_matte_prop(Color(0.24, 0.42, 0.18), 0.82, 0.12)
	mat_stall_bokchoy_l = _make_matte_prop(Color(0.42, 0.54, 0.28), 0.84, 0.12)
	mat_stall_carrot    = _make_matte_prop(Color(0.72, 0.36, 0.14), 0.82, 0.12)
	mat_stall_eggplant  = _make_matte_prop(Color(0.32, 0.18, 0.30), 0.52, 0.26)
	mat_stall_radish    = _make_matte_prop(Color(0.78, 0.74, 0.62), 0.84, 0.12)
	mat_stall_stems     = _make_matte_prop(Color(0.66, 0.66, 0.44), 0.86, 0.10)

	load("res://scripts/pixel_palette.gd").new().install(self)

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
		if n is CurvedStoneStairs:
			continue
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
					if mname in ["Mat_LanternPaper", "Mat_Stall_Hemp", "Mat_PixelWater"] and mi.mesh.get_surface_count() == 1:
						cast_sh = false
					if root.scene_file_path.get_file() == "market_inn.glb":
						# 模块屋顶有多个材质面，进门时每个网格只切换一次。
						if si == 0 and (mname.begins_with("Cut_") or mname in ["Mat_RoofRidge", "Mat_LanternPaper", "Mat_Stall_Indigo", "Mat_Stall_Iron", "Mat_Stall_Ochre"]):
							_inn_exterior.append(mi)
						mname = mname.trim_prefix("Cut_")
						# The permanently visible proxy contains the entire structural shell.
						cast_sh = false
					# Permanently hide legacy 2D paper grass/shrub cards baked inside old props/parapets/boulders (ZERO cardboard tufts!)
					if mname.begins_with("Mat_ParapetShrub") or mname.begins_with("Mat_True3D_Grass") or mname.begins_with("Mat_True3D_FallenMaple"):
						mi.visible = false
						cast_sh = false
						continue
					# These trees and shrubs retain a separate CanopyShadowProxy.
					if (
						mname.begins_with("Mat_True3D_MapleLeaves") or
						mname.begins_with("Mat_True3D_PineNeedles") or
						mname.begins_with("Mat_True3D_WillowLeaves") or
						mname.begins_with("Mat_WillowSprays") or
						mname.begins_with("Mat_True3D_CamphorLeaves") or
						mname.begins_with("Mat_True3D_BambooLeaves") or
						mname.begins_with("Mat_True3D_SouthShrub")
					):
						cast_sh = false
					var m := _resolve_material(mname, mi.name)
					if m:
						mi.set_surface_override_material(si, m)
						# The town bluestone lives directly on the terrain (market_paving.png).
						if m == mat_market_slate:
							mi.visible = false
						if m == mat_carved_stone:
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
				mi.name.begins_with("MtnStairV2_Step_") or
				mi.name.contains("_NOCOL") or
				mi.name.begins_with("MtnStair_OctDeck") or
				mi.name.begins_with("MtnStair_OctCoping") or
				mi.name.begins_with("MtnStair_LotusMedallion") or
				mi.name.begins_with("ClearingFlagstone_")
			)
			if add_collision and mi.mesh and not is_stair_step:
				mi.create_trimesh_collision()
		for c in n.get_children():
			stack.append(c)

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
	if mname == "Mat_WeatheredPlank": return mat_weathered_plank
	if mname == "Mat_WarmTimber": return mat_boat_hull if mesh_name == "Boat_WoodenHull" else mat_warm_timber
	if mname == "Mat_BridgeLimestone": return mat_retaining_wall if mesh_name.begins_with("SouthTerrace_") else mat_bridge_limestone
	if mname in ["Mat_HillStone", "Mat_PierMossyStep"]: return mat_retaining_wall
	if mname == "Mat_SteleCarved": return mat_stele_carved
	if mname == "Mat_SlateRoofClean": return mat_slate_roof_clean
	if mname == "Mat_BambooAwning": return mat_bamboo_awning
	if mname == "Mat_BurlapSack": return mat_burlap_sack
	if mname == "Mat_RiverbankCliff": return mat_riverbank_cliff
	if mname == "Mat_RiverbankTurfCap": return mat_riverbank_turf
	if mname == "Mat_GraniteFacetRock": return mat_granite_facet
	if mname == "Mat_RiverbedStone": return mat_riverbed_stone
	if mname == "Mat_PixelWater": return mat_pixel_water
	if mname == "Mat_InnWindow": return mat_inn_window
	if mname.begins_with("Mat_TerrainSplat"):      return mat_terrain_splat
	if mname.begins_with("Mat_CourtyardPavers"):
		if mesh_name.begins_with("ClearingFlagstone_"):
			return mat_market_slate
		if mesh_name.begins_with("Kit_RoundDeckPavers"):
			return mat_pavers_oct
		return mat_pavers
	if mname.begins_with("Mat_CarvedStone"):
		if mesh_name == "Pavilion_TerraceCoping":
			return mat_pavilion_deck
		return mat_carved_stone
	if mname.begins_with("Mat_PavilionStoneDark"): return mat_carved_stone
	if mname.begins_with("Mat_PavilionStone"):
		if mesh_name == "Base_UpperDeck" or mesh_name == "WorldV2_PavilionDeck_SOLID":
			return mat_pavilion_deck
		return mat_carved_stone
	if mname.begins_with("Mat_DragonStele"):       return mat_dragon_stele
	if mname.begins_with("Mat_CliffRock"):
		if mesh_name.contains("AnchorRock") or mesh_name.contains("Boulder"):
			return mat_boulder_rock
		return mat_cliff_rock
	if mname.begins_with("Mat_MossyRock"):         return mat_boulder_rock
	if mname.begins_with("Mat_MapleBark"):         return mat_bark_maple
	if mname.begins_with("Mat_PineBark"):          return mat_bark_pine
	if mname.begins_with("Mat_WillowBark"):        return mat_bark_willow
	if mname.begins_with("Mat_CamphorBark"):
		if mesh_name in ["WS_Camphor_TrunkAndBoughs", "CamphorButtresses"]:
			return mat_qinglan_bark
		return mat_bark_camphor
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
		if mesh_name == "market_inn_RoofRidge":
			return mat_inn_roof
		if mesh_name == "Pavilion_Merged_Mat_RoofRidge":
			return mat_pavilion_ridge
		return mat_roof_ridge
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
	if mname.begins_with("Mat_True3D_BambooLeaves"): return mat_bamboo_leaves
	if mname.begins_with("Mat_True3D_SouthShrub"):   return mat_south_shrub
	if mname.begins_with("Mat_BambooCulm"):          return mat_bamboo_culm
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
				nm.begins_with("TaijiCourtyard_Deck") or
				nm.begins_with("WorldV2_") or
				nm.begins_with("Kit_GrassCap") or
				nm.begins_with("Kit_DeckPavers") or
				nm.begins_with("Kit_RoundDeckPavers") or
				nm.begins_with("Kit_PavDeck") or
				nm.begins_with("Kit_RiverbankCap")
			) and not nm.contains("_NOCOL")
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
						# Index playable mountain, town & northern forested ridge horizon so all ridge pines snap cleanly!
						var min_x := minf(a.x, minf(b.x, c.x))
						var max_x := maxf(a.x, maxf(b.x, c.x))
						var min_z := minf(a.z, minf(b.z, c.z))
						var max_z := maxf(a.z, maxf(b.z, c.z))
						if max_x < -42.0 or min_x > 46.0 or max_z < -38.0 or min_z > 106.0:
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
		if n is CurvedStoneStairs:
			continue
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

	# 4 zero-shadow warm Xianxia stone lantern point lights (symmetrical Mid-Platform piers & twin entry lanterns!)
	var lantern_lights := [
		Vector3(-1.70, -2.12, 13.75), # Integrated West Corner Pier Stone Lantern
		Vector3( 4.50, -2.12, 13.75), # Integrated East Corner Pier Stone Lantern
		Vector3(-1.15, -5.00, 23.25), # Lower Clearing Entry West Lantern
		Vector3( 3.95, -5.00, 23.25), # Lower Clearing Entry East Lantern
	]
	for lp in lantern_lights:
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.72, 0.30)
		ol.light_energy = 1.9
		ol.omni_range = 7.2
		ol.shadow_enabled = false
		ol.position = lp
		add_child(ol)

	# Flanking mountainside pines framing the 0° axial viewing platform (stately tall Wandering-Sword pines!)
	_spawn_pine_solid(Vector3( 7.6, -5.8, 15.6),  25.0, 0.90)
	_spawn_pine_solid(Vector3(-5.0, -5.8, 15.6), 145.0, 0.88)

	var perimeter_rocks := [
		# Mossy retaining boulders tucked organically outside the 0° symmetrical platform & stair flanks (0 clipping!)
		[Vector3( -3.8, -5.55, 17.6),  20.0, 1.12],
		[Vector3( -3.4, -5.95, 19.8), -45.0, 0.98],
		[Vector3(  6.5, -5.55, 17.6),  65.0, 1.08],
		[Vector3(  6.1, -5.95, 19.8), -20.0, 0.94],
		[Vector3( -3.6, -6.48, 22.4),  40.0, 0.96],
		[Vector3(  5.6, -6.48, 20.8), -65.0, 0.96],
		[Vector3( -3.2, -3.15,  9.6),  15.0, 1.00],
		[Vector3(  6.0, -3.15,  9.6), -75.0, 0.98],
		# Outer town perimeter boulders (kept cleanly outside the 42m x 26m orthogonal town plateau & north of South Suburb!)
		[Vector3(-22.0, -6.50, 24.5),  75.0, 1.25],
		[Vector3( 29.2, -6.50, 35.8),  55.0, 1.08],
		[Vector3( 11.1, -6.52, 14.7), -85.0, 1.05],
		[Vector3(  8.8, -6.52, 11.4),  32.0, 1.12],
	]
	for r in perimeter_rocks:
		_spawn_boulder_solid(r[0], r[1], r[2])
	_spawn_willow_solid(Vector3(6.60, -6.50, 22.60), -18.0, 0.88)
	_build_entrance_market()

func _build_entrance_market() -> void:
	# =========================================================================
	# 方向 2：山脚古镇·青石主街骨架 — Unified 0° Orthogonal Mountain-Foot Ancient Town!
	# =========================================================================
	# 1. CENTERPIECE: 百年古樟树 dead-centered in the Town Square & South Town Gate axis (3.40, 33.40)!
	var camphor_inst := _spawn_camphor_centerpiece(Vector3(3.40, -6.50, 33.40), -15.0, 0.72)

	# 2. NORTH MOUNTAIN-GATE AXIS: Strict 0° 古镇木牌楼 welcoming the straight-South Mountain Stairs + Notice Board
	var arch_inst := _spawn_market_archway(Vector3(1.40, -6.50, 24.40), 0.0, 1.0)
	if arch_inst:
		_mount_pixel_signboard(arch_inst, "res://assets/textures/pixel/sign_town_gate.png", Vector3(0.0, 3.16, 0.118), Vector2(1.30, 0.40), false)
	var scene_notice: PackedScene = load("res://assets/models/market_notice_board.glb")
	_spawn_market_prop(scene_notice, Vector3(-1.55, -6.50, 26.55), 0.0, 1.0, "MarketNoticeBoard", Vector3(1.66, 2.25, 0.68))

	# 3. NORTH-ROW STREET SHOPS & PLAZA STALLS (Direction 2 Step 2: Bespoke Tiled-Roof 16-bit Pixel Shops!)
	var smith_inst := _spawn_enclosure_piece(
		load("res://assets/models/shop_blacksmith.glb"),
		Vector3(-10.55, -6.50, 26.80), 0.0, 2.55, 1.75, "ShopBlacksmith", [
			[Vector3(0.0, 1.80, -0.05), Vector3(5.24, 3.60, 3.62)],
		]
	)
	if smith_inst:
		_mount_pixel_signboard(smith_inst, "res://assets/textures/pixel/sign_blacksmith.png", Vector3(0.0, 2.34, 2.32), Vector2(1.56, 0.42), false, false)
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
		_mount_pixel_signboard(gen_inst, "res://assets/textures/pixel/sign_general.png", Vector3(0.0, 2.21, 2.34), Vector2(1.48, 0.40), false)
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
	#    Produce stall + Grower NPC backed cleanly against Inn-left white plaster courtyard wall (generous square margin!)
	var produce := _spawn_market_stall(load("res://assets/models/produce_stall.glb"), Vector3(7.45, -6.50, 28.60), 0.0, "produce")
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

	# Outer corner accent stones cleanly clear of all streets, buildings & South Suburb!
	_spawn_boulder_solid(Vector3(-19.20, -6.50, 34.50),  38.0, 0.82)
	_spawn_boulder_solid(Vector3( 28.20, -6.50, 24.80),  18.0, 0.84)
	_build_market_verges()
	_build_market_inn()
	_build_market_enclosure()
	_build_town_edge_foliage()
	# Legacy chibi NPCs temporarily removed until M4 96x96 Wandering-Sword NPC overhaul
	_build_camphor_leaves_and_chimney_smoke(camphor_inst, smith_inst)
	_build_qinglan_south_suburb()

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
	_mount_pixel_signboard(market_inn, "res://assets/textures/pixel/sign_inn.png", Vector3(0.0, 3.71, 3.36), Vector2(1.42, 0.46), true)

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

func _spawn_flora_clump(parent: Node3D, card_mesh: QuadMesh, pos: Vector3, sc: float, kind: int, rng: RandomNumberGenerator) -> void:
	var fp := _sample_ground_point(pos.x, pos.z, pos.y)
	if not fp["hit"]:
		return
	var gy: float = fp["y"]
	# Taller slender silhouette for silver mountain reeds (kind=1), plump spreading cluster for grass/fern/bush!
	var h_mult := 1.48 if kind == 1 else (1.14 if kind == 0 else 1.0)
	var offsets := [
		[Vector3(-0.26, 0.0,  0.07), -22.0, 0.92],
		[Vector3( 0.00, 0.0, -0.05),   0.0, 1.06],
		[Vector3( 0.26, 0.0,  0.07),  22.0, 0.90],
	]
	for o in offsets:
		var mi := MeshInstance3D.new()
		mi.mesh = card_mesh
		mi.material_override = mat_flora_atlas
		mi.set_instance_shader_parameter("flora_idx", float(kind))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var off: Vector3 = o[0] * sc
		var yw_deg: float = o[1] + rng.randf_range(-8.0, 8.0)
		var s: float = sc * o[2]
		mi.position = Vector3(pos.x + off.x, gy + 0.30 * s * h_mult, pos.z + off.z)
		mi.rotation = Vector3(deg_to_rad(-18.0), deg_to_rad(yw_deg), 0.0)
		mi.scale = Vector3(s, s * h_mult, s)
		parent.add_child(mi)

func _build_town_edge_foliage() -> void:
	# Softens outer south parapet edges, shop wall bases & cottage corners with 4-variety 16-bit pixel flora (ZERO lane block!)
	# Varieties: 0=Wild Grass, 1=Silver Reeds(芦苇), 2=Forest Fern, 3=Wildflower Bush
	var bush_root := Node3D.new()
	bush_root.name = "TownEdgePixelBushes"
	add_child(bush_root)
	# 2D cardboard flora cards permanently retired: replace town edge accents with true 3D volumetric shrubs!
	var scene_shrub_low: PackedScene = load("res://assets/models/shrub_low_herb.glb")
	var scene_shrub_round: PackedScene = load("res://assets/models/shrub_leafy_round.glb")
	var bush_spots := [
		[Vector3(-13.60, -6.50, 29.00), 0.78, scene_shrub_low,   18.0],
		[Vector3( 20.10, -6.50, 28.60), 0.82, scene_shrub_round, -22.0],
		[Vector3( 25.80, -6.50, 29.40), 0.88, scene_shrub_round, 34.0],
		[Vector3( -3.50, -6.50, 25.20), 0.72, scene_shrub_low,   -14.0],
		[Vector3(  5.25, -6.50, 25.40), 0.74, scene_shrub_low,   26.0],
		[Vector3(  7.60, -6.50, 23.60), 0.80, scene_shrub_low,   -30.0],
	]
	for bs in bush_spots:
		var sc_res: PackedScene = bs[2]
		if sc_res == null:
			continue
		var p: Vector3 = bs[0]
		var fp := _sample_ground_point(p.x, p.z, p.y)
		if fp["hit"]:
			p.y = fp["y"] - 0.04
		var sinst := _spawn_glb(sc_res, p, float(bs[3]), float(bs[1]), false)
		if sinst != null:
			sinst.name = "TownEdgeVolumetricShrub"

	# Framing village pixel trees tucked neatly outside the 2nd-row cottages (adds rich mountain-village silhouette!)
	if scene_maple != null:
		_spawn_maple_solid(Vector3(-14.60, -6.50, 19.60), 32.0, 0.98)
	if scene_pine != null:
		_spawn_pine_solid(Vector3( 27.40, -6.50, 33.40), 110.0, 0.86)
		_spawn_pine_solid(Vector3(-20.40, -6.50, 32.80),  45.0, 0.84)

func _build_market_verges() -> void:
	# 2D paper grass & scattered card verges retired (replaced by clean hard-edge paving & true 3D shrubs).
	pass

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
	var valley := has_node("Terrain3D")
	if valley:
		spans = [
			[poles[1].to_global(Vector3(0,2.74,0)),camphor_inst.to_global(Vector3(-.55,3.66,.29)),.29,4],
			[camphor_inst.to_global(Vector3(.51,3.66,.29)),poles[2].to_global(Vector3(0,2.74,0)),.41,6],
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
	lan_sph.radius = .175 if valley else .135
	lan_sph.height = .36 if valley else .29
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
			for dy in ([-.18,.18] if valley else [-.145,.145]):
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

	# Symmetrical 0° Wudang Peak Asking-the-Dao Pavilion centered on the X = +1.40 imperial axis!
	var pav_pos := Vector3(1.40, 1.285, -10.50)
	var pav_inst := _spawn_glb(scene_pavilion, pav_pos, 0.0, 1.0, true)
	_build_smooth_stair_ramps()

	# Subtle warm ambient lantern fill under pavilion eaves (shadow_enabled = false!)
	var pav_lantern_fill := OmniLight3D.new()
	pav_lantern_fill.light_color = Color(1.0, 0.72, 0.34)
	pav_lantern_fill.light_energy = 1.65
	pav_lantern_fill.omni_range = 9.5
	pav_lantern_fill.shadow_enabled = false
	pav_lantern_fill.position = pav_pos + Vector3(0.0, 3.15, 0.0)
	add_child(pav_lantern_fill)

	# Warm subtle lantern spillover light straight south toward the imperial stairs & courtyard!
	var front_lantern := OmniLight3D.new()
	front_lantern.light_color = Color(1.0, 0.64, 0.24)
	front_lantern.light_energy = 2.8
	front_lantern.omni_range = 12.5
	front_lantern.shadow_enabled = false
	front_lantern.position = pav_pos + Vector3(0.0, 3.3, 4.2)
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
	# Precision invisible smooth ramps along strict 0° imperial axis X = +1.40 -> silky zero-snag climb!
	# 1. Lower 6-step imperial connecting staircase: Taiji Courtyard (Y=0.0, Z=-2.80) -> Terrace Coping (Y=1.32, Z=-5.24)
	_add_stair_ramp(
		"Ramp_CourtyardToTerrace",
		Vector3(1.40, 0.00, -2.80),
		Vector3(1.40, 1.32, -5.24),
		3.16
	)

	# 2. Upper 4-step Pavilion entrance staircase: Terrace landing (Z=-5.96, Y=1.30) -> Pavilion Plinth lip (Z=-7.22, Y=2.22)
	_add_stair_ramp(
		"Ramp_TerraceToPavilion",
		Vector3(1.40, 1.30, -5.96),
		Vector3(1.40, 2.22, -7.22),
		1.84
	)

	# 2b. Flat entry bridge seamlessly joining top of Pavilion steps onto Pavilion Interior Deck (Y=2.205)
	_add_stair_ramp(
		"Ramp_PavilionEntryBridge",
		Vector3(1.40, 2.22, -7.22),
		Vector3(1.40, 2.21, -7.78),
		1.84
	)

	# 3. Straight-South (0°) Unified Upper Mountain Flight (Platform P1_NORTH -> Taiji Courtyard P0):
	var p0_top := Vector3(1.40,  0.02,  4.65)
	var p1_n   := Vector3(1.40, -3.54, 12.75)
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
		Vector3(1.40, 0.00, 3.70),
		3.56,
		1.20
	)
	_add_stair_ramp(
		"Bridge_OctNorth",
		Vector3(1.40, -3.54, 13.85),
		Vector3(1.40, -3.54, 12.68),
		3.56,
		2.20
	)

	# 4b. Solid Symmetrical Mid-Way Viewing Platform Deck + Full Bedrock Core (ZERO hollow under-deck space!)
	var oct_body := StaticBody3D.new()
	oct_body.name = "Deck_OctViewingPlatform"
	var oct_col := CollisionShape3D.new()
	var oct_box := BoxShape3D.new()
	oct_box.size = Vector3(6.20, 0.28, 4.80)
	oct_col.shape = oct_box
	oct_body.add_child(oct_col)
	oct_body.position = Vector3(1.40, -3.55 - 0.14, 15.15)
	add_child(oct_body)

	var ret_core := StaticBody3D.new()
	ret_core.name = "Core_OctRetainingWall"
	var ret_col := CollisionShape3D.new()
	var ret_box := BoxShape3D.new()
	ret_box.size = Vector3(5.60, 3.60, 4.40)
	ret_col.shape = ret_box
	ret_core.add_child(ret_col)
	ret_core.position = Vector3(1.40, -3.80 - 1.80, 15.15)
	add_child(ret_core)

	# 5. Straight-South (0°) Lower Mountain Flight (Clearing P2 -> Viewing Platform P1_SOUTH):
	_add_stair_ramp(
		"Ramp_MtnStair2",
		Vector3(1.40, -6.56, 23.05),
		Vector3(1.40, -3.54, 17.55),
		3.58,
		3.20
	)
	_add_stair_ramp(
		"Bridge_OctSouth",
		Vector3(1.40, -3.54, 17.60),
		Vector3(1.40, -3.54, 15.60),
		3.58,
		3.20
	)

func _build_true3d_trees_and_grounded_foliage() -> void:
	# Symmetrical Wudang Peak Framing: Airy Autumn Maple (West wing) + Ancient Dragon Stele & Tall Mountain Pines (East/NW flanks)!
	_spawn_maple_solid(Vector3(-7.35, -0.15, -3.50), 18.0, 1.12)

	# Monumental Ancient Mossy Dragon Stone Stele facing strictly 0° South on East wing of Taiji Courtyard!
	var stele_pos := Vector3(5.85, -0.02, -3.45)
	_spawn_glb(scene_dragon_stele, stele_pos, 0.0, 1.04, false)
	var stele_body := StaticBody3D.new()
	stele_body.position = stele_pos + Vector3(0.0, 1.40, 0.0)
	var stele_col := CollisionShape3D.new()
	var stele_box := BoxShape3D.new()
	stele_box.size = Vector3(1.45, 2.80, 0.88)
	stele_col.shape = stele_box
	stele_body.add_child(stele_col)
	add_child(stele_body)

	# Twin Stately Tall Mountain Pines cradling the Pavilion Terrace & East cliff wing!
	_spawn_pine_solid(Vector3(10.35, -0.15, -4.40),  40.0, 0.94)
	_spawn_pine_solid(Vector3(-6.20,  0.35, -10.80), 155.0, 0.88)

	# Grounded Lichen-Mossy Boulders tucked cleanly outside the 0° balustrades (ZERO clipping!)
	var grounded_foliage := [
		[Vector3(-7.40, -0.15,  1.80),  30.0, 0.78],
		[Vector3(-7.20, -0.20, -1.40), -25.0, 0.82],
		[Vector3(-4.80, -0.30,  5.60),  70.0, 0.78],
		[Vector3(10.20, -0.15,  1.80), -55.0, 0.78],
		[Vector3(10.00, -0.20, -1.40),  40.0, 0.80],
		[Vector3( 7.60, -0.30,  5.60), 110.0, 0.78],
		[Vector3(-5.60,  0.30, -7.20), 140.0, 0.82],
		[Vector3( 8.40,  0.30, -7.20),  15.0, 0.82],
	]
	for g in grounded_foliage:
		_spawn_boulder_solid(g[0], g[1], g[2])

	_build_summit_cliff_foliage()
	_build_distant_ridge_pines()

func _build_summit_cliff_foliage() -> void:
	# 2D cardboard flora cards retired! Use sparse sculptural true-3D volumetric shrubs anchoring cliff corners & stele!
	var scene_shrub_low: PackedScene = load("res://assets/models/shrub_low_herb.glb")
	var scene_shrub_round: PackedScene = load("res://assets/models/shrub_leafy_round.glb")
	var scene_shrub_flower: PackedScene = load("res://assets/models/shrub_white_flower.glb")
	var rim_spots := [
		[Vector3(-6.85, -0.10,  3.20), 0.88, scene_shrub_round,  22.0],
		[Vector3(-6.85, -0.10, -1.80), 0.82, scene_shrub_low,   -18.0],
		[Vector3( 9.55, -0.10,  3.10), 0.88, scene_shrub_flower,-26.0],
		[Vector3( 9.55, -0.10, -1.80), 0.82, scene_shrub_low,    15.0],
		[Vector3( 6.85, -0.02, -3.55), 0.72, scene_shrub_low,   -12.0],
		[Vector3(-4.85, -0.02, -4.30), 0.76, scene_shrub_low,    28.0],
		[Vector3(-2.60, -3.65, 14.20), 0.86, scene_shrub_round,  14.0],
		[Vector3( 5.40, -3.65, 14.20), 0.86, scene_shrub_flower,-20.0],
	]
	for bs in rim_spots:
		var sc_res: PackedScene = bs[2]
		if sc_res == null:
			continue
		var p: Vector3 = bs[0]
		var fp := _sample_ground_point(p.x, p.z, p.y)
		if fp["hit"]:
			p.y = fp["y"] - 0.04
		var sinst := _spawn_glb(sc_res, p, float(bs[3]), float(bs[1]), false)
		if sinst != null:
			sinst.name = "SummitVolumetricShrub"

func _build_distant_ridge_pines() -> void:
	# Stately Wandering-Sword tall mountain pine forest crowning the North/NW/NE ridges behind Asking-the-Dao Pavilion!
	# Every tree rotates freely in 360° & varies naturally in scale -> organic ink-painting forest, ZERO clone look!
	if scene_pine == null:
		return
	var ridge_spots := [
		# Mid-distance pine belt framing behind & beside the Pavilion Terrace (Z = -18 .. -24)
		[Vector3(-16.5, -2.0, -17.5),  38.0, 0.92],
		[Vector3(-11.2, -1.5, -18.5), 142.0, 0.98],
		[Vector3( -6.4, -1.2, -19.8), 265.0, 0.88],
		[Vector3( 10.2, -1.5, -18.5),  84.0, 0.94],
		[Vector3( 15.8, -2.0, -17.8), 210.0, 0.98],
		[Vector3( 21.4, -3.5, -17.0), 315.0, 0.90],
		[Vector3(-22.4, -2.5, -15.2), 118.0, 0.96],
		# Upper North mountain ridge horizon forest (Z = -24 .. -35, melts softly into tilt-shift DoF bokeh!)
		[Vector3(-29.0,  0.0, -25.0),  52.0, 1.14],
		[Vector3(-23.5, -0.5, -26.5), 174.0, 1.18],
		[Vector3(-18.2, -0.8, -25.2), 288.0, 1.06],
		[Vector3(-13.4, -1.0, -27.4),  22.0, 1.22],
		[Vector3( -8.6, -1.4, -26.2), 196.0, 1.04],
		[Vector3( -4.2, -1.6, -28.5), 310.0, 1.12],
		[Vector3(  1.2, -1.8, -29.2),  76.0, 1.16],
		[Vector3(  6.4, -1.6, -28.2), 232.0, 1.08],
		[Vector3( 11.4, -1.2, -26.8), 115.0, 1.18],
		[Vector3( 16.8, -1.0, -25.6), 340.0, 1.12],
		[Vector3( 22.2, -1.2, -26.5), 158.0, 1.16],
		[Vector3( 28.0, -1.8, -25.2),  44.0, 1.08],
		# Far misty summit crest silhouettes (Z = -32 .. -36)
		[Vector3(-26.0,  1.5, -33.5), 205.0, 1.28],
		[Vector3(-19.5,  1.2, -34.2),  68.0, 1.32],
		[Vector3(-12.5,  0.8, -33.8), 295.0, 1.24],
		[Vector3( -5.5,  0.5, -34.6), 132.0, 1.26],
		[Vector3(  1.8,  0.4, -35.2), 348.0, 1.30],
		[Vector3(  9.2,  0.6, -34.5),  92.0, 1.26],
		[Vector3( 16.5,  0.8, -33.8), 244.0, 1.28],
		[Vector3( 24.0,  0.5, -33.2), 160.0, 1.22],
		[Vector3( 31.5, -0.5, -32.0),  18.0, 1.18],
		# Western flank ridge pines (fills far-left summit flight vista)
		[Vector3(-34.5,  1.2, -28.0), 125.0, 1.26],
		[Vector3(-39.0,  2.2, -23.5), 275.0, 1.32],
		[Vector3(-32.0,  0.6, -19.5),  56.0, 1.14],
		[Vector3(-36.5,  2.5, -34.5), 188.0, 1.34],
		[Vector3(-27.5,  0.2, -16.0), 312.0, 1.10],
		[Vector3(-34.0,  0.8, -11.5),  82.0, 1.12],
		[Vector3(-28.0, -0.5,  -7.0), 220.0, 1.04],
		# Scattered autumn red maple accents tucked among the pine ridges
		[Vector3(-15.0, -1.2, -21.8),  42.0, 1.18],
		[Vector3( 14.2, -1.4, -22.2), 165.0, 1.16],
		[Vector3(-31.0,  1.0, -24.0), 285.0, 1.28],
	]
	for i in range(ridge_spots.size()):
		var rs: Array = ridge_spots[i]
		var pos: Vector3 = rs[0]
		var yaw: float = rs[1]
		var sc: float = rs[2]
		var fp := _sample_ground_point(pos.x, pos.z, pos.y + 4.0)
		if not fp["hit"]:
			continue
		pos.y = fp["y"] - 0.12 * sc
		var packed := scene_maple if (i >= ridge_spots.size() - 3 and scene_maple != null) else scene_pine
		_spawn_glb(packed, pos, yaw, sc, false)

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
	leaves.position = Vector3(-6.85, 4.8, -3.60)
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
	motes.position = Vector3(1.40, 0.9, -1.2)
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

func _mount_pixel_signboard(parent: Node3D, tex_path: String, local_pos: Vector3, size_xy: Vector2, add_to_inn_ext: bool = false, add_straps: bool = false) -> void:
	if parent == null:
		return
	var tex: Texture2D = load(tex_path)
	if tex == null:
		return
	var holder := Node3D.new()
	holder.name = "PixelSign_" + tex_path.get_file().get_basename()
	holder.position = local_pos

	# Thin dark weathered walnut backing board (cast shadow off -> crisp 16-bit clarity!)
	var back_mi := MeshInstance3D.new()
	var back_box := BoxMesh.new()
	back_box.size = Vector3(size_xy.x + 0.04, size_xy.y + 0.04, 0.048)
	back_mi.mesh = back_box
	back_mi.material_override = mat_cedar
	back_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(back_mi)

	# Front crisp nearest-neighbor pixel calligraphy face
	var face_mi := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = size_xy
	face_mi.mesh = fq
	face_mi.position = Vector3(0.0, 0.0, 0.028)
	face_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = tex
	smat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	smat.roughness = 0.88
	smat.metallic_specular = 0.08
	face_mi.material_override = smat
	holder.add_child(face_mi)

	if add_straps:
		for sx in [-size_xy.x * 0.34, size_xy.x * 0.34]:
			var st := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.036, 0.24, 0.036)
			st.mesh = sb
			st.position = Vector3(sx, size_xy.y * 0.5 + 0.10, 0.0)
			st.material_override = mat_stall_iron
			st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(st)
			if add_to_inn_ext:
				_inn_exterior.append(st)

	parent.add_child(holder)
	if add_to_inn_ext:
		_inn_exterior.append(back_mi)
		_inn_exterior.append(face_mi)

func _spawn_town_npc_entry(spec: Dictionary) -> void:
	var npc_script: Script = load("res://scripts/town_npc.gd")
	if npc_script == null:
		return
	var pos: Vector3 = spec["pos"]
	var snap_ground: bool = bool(spec.get("snap_ground", true))
	if snap_ground:
		var foot := _sample_ground_footprint(pos, 0.20)
		if foot.hit:
			pos.y = foot.y_center
	var npc = npc_script.new()
	npc.name = String(spec["node_name"])
	npc.npc_id = String(spec["id"])
	npc.sprite_pack_id = String(spec["pack"])
	npc.display_name = String(spec["name"])
	npc.title_tag = String(spec["title"])
	npc.position = pos
	npc.facing = deg_to_rad(float(spec.get("facing_deg", 0.0)))
	npc.interact_radius = float(spec.get("radius", 2.85))
	npc.dialogue_pages = spec.get("pages", [])
	npc.choices = spec.get("choices", [])
	add_child(npc)

func _spawn_town_and_summit_npcs(produce: Node3D, tea_inst: Node3D) -> void:
	# 1. Produce Stall Grower (阿莲姑娘) — exact proven plaza stand position
	if produce:
		var stand := produce.to_global(Vector3(0.82, 0.0, 1.43))
		_spawn_town_npc_entry({
			"node_name": "MarketGrower",
			"id": "grower",
			"pack": "market_grower",
			"name": "阿莲姑娘",
			"title": "青岚果蔬",
			"pos": stand,
			"facing_deg": rad_to_deg(produce.rotation.y) + 12.0,
			"pages": [
				"少侠早安！刚从南坡摘下来的山橘子，还带着露水呢，闻着可甜啦。",
				"这几日青岚镇热热闹闹的，好多过路侠客从问道峰下来，都在百年古樟下歇脚听曲儿。"
			],
			"choices": [
				{
					"label": "这山橘子看着真新鲜",
					"toast": "阿莲姑娘笑着递来一颗清甜山橘，满袖柑香。",
					"reply": ["送少侠一颗尝尝鲜！山脚土好水清，种出来的果子比别处都脆甜。"]
				},
				{
					"label": "打听青岚镇的去处",
					"reply": [
						"东边那座二层木楼就是「醉云居」，沈掌柜人最和气，走累了进去喝壶热茶歇歇脚准没错。",
						"西街是铁师傅的「百炼铁铺」和「锦绣坊」，门前挂着木匾，顺着青石主街一走就能看见。"
					]
				},
				{"label": "告辞", "action": "close"}
			]
		})

	# 2. Blacksmith Master (铁师傅) — standing warmly beside Blacksmith Forge & Anvil!
	_spawn_town_npc_entry({
		"node_name": "TownBlacksmith",
		"id": "blacksmith",
		"pack": "npc_blacksmith",
		"name": "铁师傅",
		"title": "百炼铁铺",
		"pos": Vector3(-10.10, -6.50, 29.08),
		"facing_deg": 6.0,
		"radius": 3.05,
		"pages": [
			"叮当！少侠好眼力，老铁这炉火从五更天烧到现在，正旺着呢！",
			"哟——你身后悬着的那口青玉莲花剑灵光内敛，剑脊走的是古法百炼寒铁，绝非凡铁匠铺能打出来的宝贝。"
		],
		"choices": [
			{
				"label": "请教铸剑与百炼门道",
				"toast": "铁师傅拍案畅谈炉火淬锋之理，令人心胸一畅。",
				"reply": [
					"好剑三分靠铁、七分靠火候！山泉淬火时听那一瞬清鸣，剑骨才算真正醒过来。",
					"少侠平时按左键或 J 键练剑时，不妨多留神剑气收放的劲道。"
				]
			},
			{
				"label": "这铺子平日都打些什么？",
				"reply": ["平日里帮镇上乡亲修修镰刀锄头，偶尔也给过路江湖客磨磨刀刃、补补护臂，图个清净自在。"]
			},
			{"label": "师傅慢忙，告辞", "action": "close"}
		]
	})

	# 3. Innkeeper (沈掌柜) — welcoming guests outside 醉云居 entrance (offers Inn Rest!)
	_spawn_town_npc_entry({
		"node_name": "TownInnkeeper",
		"id": "innkeeper",
		"pack": "npc_innkeeper",
		"name": "沈掌柜",
		"title": "醉云居掌柜",
		"pos": Vector3(14.15, -6.50, 29.30),
		"facing_deg": -14.0,
		"radius": 3.10,
		"pages": [
			"客官里边请！欢迎光临青岚镇「醉云居」——一楼品茶会友，二楼凭栏望山，风月无边呐！",
			"方才见少侠从问道峰石阶一路下来，想来舟车劳顿，可要在店里歇歇脚？"
		],
		"choices": [
			{
				"label": "在此小憩片刻（免费饮茶歇脚）",
				"action": "inn_rest",
				"toast": "你在「醉云居」临窗小憩片刻，品罢山泉新茶，顿时神清气爽！"
			},
			{
				"label": "打听近期江湖传闻",
				"reply": [
					"听说近来有不少欧世兰德的同门道友结伴御剑而来，常在古樟广场和问道峰顶相聚论剑。",
					"客官若有好友同行，进屋坐下喝盏茶、按回车键聊聊近况，最是惬意不过！"
				]
			},
			{"label": "多谢掌柜，先四处逛逛", "action": "close"}
		]
	})

	# 4. Tea Stall Host (茶老伯) — standing openly right beside the sunlit Indigo Tea Stall teapot!
	if tea_inst:
		var tea_stand := tea_inst.to_global(Vector3(-1.78, 0.0, 0.48))
		_spawn_town_npc_entry({
			"node_name": "TownTeaHost",
			"id": "teahost",
			"pack": "npc_teahost",
			"name": "茶老伯",
			"title": "古樟茶摊",
			"pos": tea_stand,
			"facing_deg": -28.0,
			"radius": 2.95,
			"pages": [
				"小友且慢走，壶里刚沏好一壶青岚云雾茶，水是从山腰石涧挑来的，清甘解乏！",
				"坐在百年古樟树荫下喝口热茶，看云卷云舒，比做神仙还快活哩。"
			],
			"choices": [
				{
					"label": "讨一碗青岚云雾茶",
					"toast": "热茶入喉清香回甘，满身风尘顿消。",
					"reply": ["哈哈，慢用慢用！出门在外，一碗热茶不值几个铜板，权当结个善缘。"]
				},
				{
					"label": "打听广场中央百年古樟的来历",
					"reply": [
						"这株古樟早在青岚镇建镇前就扎根在这儿了，算起来足有数百年光景。",
						"镇里人每逢佳节都会往树干上系条红绸祈福，晚间灯串一亮，远在山顶问道亭都能瞧见呢。"
					]
				},
				{"label": "老伯保重，告辞", "action": "close"}
			]
		})

	# 5. Wudang Summit Taoist Elder (清虚道长) — serene guardian beside Taiji Courtyard & Asking-the-Dao Pavilion!
	_spawn_town_npc_entry({
		"node_name": "SummitDaoElder",
		"id": "elder",
		"pack": "npc_elder",
		"name": "清虚道长",
		"title": "问道峰长老",
		"pos": Vector3(-1.45, 0.02, -0.45),
		"snap_ground": false,
		"facing_deg": 32.0,
		"radius": 3.15,
		"pages": [
			"无量天尊。少侠御风登临问道峰，神气清朗，颇具仙缘。",
			"身后问道亭中那尊鎏金浑天仪日夜随星宿运转，与此地太极阵眼相呼应，正是悟剑修心之妙境。"
		],
		"choices": [
			{
				"label": "请教御剑飞行与轻功要诀",
				"toast": "清虚道长轻拂拂尘，传授了御风乘剑之法。",
				"reply": [
					"御剑之道贵在心静意随：轻按「F」键便可召出脚下飞剑凌空遨游，空中按「E / 空格」拔升、「Q / Ctrl」沉降，并可自由环顾云海群峰。",
					"落地时按「空格」施展轻功纵跃，按「左键 / J」可催动护体仙剑斩出青玉剑气。"
				]
			},
			{
				"label": "打听山脚青岚古镇",
				"reply": [
					"沿着太极广场正南石阶拾级而下，穿过观景台与木牌楼，便是烟火气十足的青岚古镇。",
					"镇中铁师傅、醉云居沈掌柜、茶老伯与阿莲姑娘皆是淳朴良善之人，少侠不妨多去走动交谈。"
				]
			},
			{"label": "多谢道长指点，告辞", "action": "close"}
		]
	})

func _build_camphor_leaves_and_chimney_smoke(camphor_inst: Node3D, smith_inst: Node3D) -> void:
	# 1. Gentle Drifting Ancient Camphor Leaves spiraling softly beneath the Century Camphor canopy!
	if camphor_inst != null:
		var leaf_img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
		leaf_img.fill(Color(0, 0, 0, 0))
		for py in range(3, 9):
			for px in range(2, 10):
				var dx := absf(float(px) - 5.5) / 4.0
				var dy := absf(float(py) - 5.5) / 3.0
				if dx + dy < 1.15:
					leaf_img.set_pixel(px, py, Color(1.0, 1.0, 1.0, 1.0))
		var leaf_tex := ImageTexture.create_from_image(leaf_img)
		var cleaves := GPUParticles3D.new()
		cleaves.name = "CamphorDriftingLeaves"
		cleaves.amount = 22
		cleaves.lifetime = 6.2
		cleaves.preprocess = 3.0
		cleaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cleaves.position = camphor_inst.position + Vector3(0.0, 4.15, 0.0)
		cleaves.visibility_aabb = AABB(Vector3(-4.5, -4.6, -4.5), Vector3(9.0, 6.0, 9.0))
		var cp := ParticleProcessMaterial.new()
		cp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		cp.emission_box_extents = Vector3(2.35, 0.55, 2.25)
		cp.direction = Vector3(0.28, -1.0, 0.14)
		cp.spread = 32.0
		cp.initial_velocity_min = 0.14
		cp.initial_velocity_max = 0.36
		cp.gravity = Vector3(0.22, -0.34, 0.08)
		cp.angular_velocity_min = -110.0
		cp.angular_velocity_max = 110.0
		cp.turbulence_enabled = true
		cp.turbulence_noise_strength = 0.42
		cp.turbulence_noise_scale = 2.4
		cp.scale_min = 0.72
		cp.scale_max = 1.18
		var cg := Gradient.new()
		cg.offsets = PackedFloat32Array([0.0, 0.14, 0.72, 1.0])
		cg.colors = PackedColorArray([
			Color(0.32, 0.50, 0.24, 0.0),
			Color(0.42, 0.60, 0.28, 0.95),
			Color(0.56, 0.68, 0.32, 0.85),
			Color(0.52, 0.62, 0.28, 0.0),
		])
		var cgt := GradientTexture1D.new()
		cgt.gradient = cg
		cp.color_ramp = cgt
		cleaves.process_material = cp
		var cm := QuadMesh.new()
		cm.size = Vector2(0.11, 0.11)
		var cmat := StandardMaterial3D.new()
		cmat.albedo_texture = leaf_tex
		cmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		cmat.alpha_scissor_threshold = 0.45
		cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cmat.vertex_color_use_as_albedo = true
		cmat.roughness = 0.82
		cm.material = cmat
		cleaves.draw_pass_1 = cm
		add_child(cleaves)

	# 2. Gentle Morning Hearth Chimney Smoke rising softly from Blacksmith Forge & Inn Kitchen Roof!
	var sm_img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	for y in range(24):
		for x in range(24):
			var d := Vector2(float(x) - 11.5, float(y) - 11.5).length() / 11.0
			sm_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(clampf(1.0 - d, 0.0, 1.0), 1.9)))
	var sm_tex := ImageTexture.create_from_image(sm_img)
	var sm_mesh := QuadMesh.new()
	sm_mesh.size = Vector2(0.75, 0.75)
	var sm_mat := StandardMaterial3D.new()
	sm_mat.albedo_texture = sm_tex
	sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm_mat.vertex_color_use_as_albedo = true
	sm_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	sm_mesh.material = sm_mat

	var chimneys: Array = []
	if smith_inst != null:
		chimneys.append([smith_inst.global_position + Vector3(-1.56, 3.85, -0.45), 14, Color(0.86, 0.84, 0.82, 0.24)])
	if market_inn != null:
		chimneys.append([market_inn.global_position + Vector3(2.90, 5.95, -1.85), 12, Color(0.94, 0.91, 0.86, 0.22)])
	for ch in chimneys:
		var gp := GPUParticles3D.new()
		gp.name = "TownChimneySmoke"
		gp.amount = int(ch[1])
		gp.lifetime = 4.6
		gp.preprocess = 3.0
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gp.position = ch[0]
		gp.visibility_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(6.5, 6.5, 5.5))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.16
		pm.direction = Vector3(0.32, 1.0, -0.10)
		pm.spread = 14.0
		pm.initial_velocity_min = 0.42
		pm.initial_velocity_max = 0.68
		pm.gravity = Vector3(0.18, 0.12, -0.05)
		pm.scale_min = 0.65
		pm.scale_max = 2.15
		var g := Gradient.new()
		var base_c: Color = ch[2]
		g.offsets = PackedFloat32Array([0.0, 0.18, 0.68, 1.0])
		g.colors = PackedColorArray([
			Color(base_c.r, base_c.g, base_c.b, 0.0),
			base_c,
			Color(base_c.r, base_c.g, base_c.b, base_c.a * 0.52),
			Color(base_c.r, base_c.g, base_c.b, 0.0),
		])
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		gp.process_material = pm
		gp.draw_pass_1 = sm_mesh
		add_child(gp)

# =========================================================================
# 方向 1：《青岚南郊 · 溪桥竹林与水车渡口》 — 逐阶段精修验收体系
# Stage 1: 大环境底子（紧凑自然曲线河岸 + 3D 苔石/水底卵石 + 透底碧水 + 暖阳光影与景深 + 暖青石护坡石阶）
# Stage 2..5: 严格对照 Google Flow 四视图逐件精雕单品并逐件验收装配！
# =========================================================================
const SOUTH_BUILD_STAGE := 5

func _build_qinglan_south_suburb() -> void:
	var sub_root := Node3D.new()
	sub_root.name = "QinglanSouthSuburb"
	add_child(sub_root)

	# 1. SOUTH GATE WARM-LIMESTONE RETAINING TERRACE & NARROW 4.2m 6-STEP STAIRS (Y = -6.50 -> -7.98)
	var terrace_inst := _spawn_glb(load("res://assets/models/south_gate_terrace.glb"), Vector3.ZERO, 0.0, 1.0, false)
	if terrace_inst != null:
		terrace_inst.name = "SouthGateTerrace"
	_add_stair_ramp("Ramp_SouthGateStairs", Vector3(3.50, -7.98, 43.06), Vector3(3.50, -6.50, 40.40), 4.20, 0.24)
	var terrace_col := StaticBody3D.new()
	terrace_col.name = "SouthTerraceCollider"
	sub_root.add_child(terrace_col)
	# Solid top limestone landing slab bridging plaza (Z=38.80) straight into Ramp_SouthGateStairs (Z=40.44)!
	_inn_box(terrace_col, Vector3(3.50, -6.62, 39.65), Vector3(4.24, 0.24, 1.72))
	_inn_box(terrace_col, Vector3(-5.50, -7.24, 39.88), Vector3(13.20, 1.65, 1.24))
	_inn_box(terrace_col, Vector3(12.60, -7.24, 39.88), Vector3(13.40, 1.65, 1.24))
	_inn_box(terrace_col, Vector3(-11.80, -7.24, 42.30), Vector3(1.30, 1.65, 4.40))
	_inn_box(terrace_col, Vector3(-15.50, -7.24, 43.80), Vector3(7.40, 1.65, 1.45))
	_inn_box(terrace_col, Vector3(19.10, -7.24, 42.30), Vector3(1.30, 1.65, 4.40))
	_inn_box(terrace_col, Vector3(22.70, -7.24, 43.80), Vector3(7.40, 1.65, 1.45))
	_inn_box(terrace_col, Vector3(1.26, -7.16, 41.68), Vector3(0.36, 1.55, 2.90))
	_inn_box(terrace_col, Vector3(5.74, -7.16, 41.68), Vector3(0.36, 1.55, 2.90))

	# 2. SCULPTED 3D MOSSY RIVERBANK BOULDER RIMS & ORGANIC DEEP RIVERBED LEDGES (south_riverbanks.glb)
	var banks_inst := _spawn_glb(load("res://assets/models/south_riverbanks.glb"), Vector3.ZERO, 0.0, 1.0, false)
	if banks_inst != null:
		banks_inst.name = "SouthSculptedRiverbanks"

	# 3. DEEP CRYSTAL EMERALD-JADE STREAM (Water surface Y = -8.62m, riverbed -9.65m, ZERO milky mist!)
	var water_mi := MeshInstance3D.new()
	water_mi.name = "SouthSuburbJadeStream"
	var water_plane := PlaneMesh.new()
	water_plane.size = Vector2(96.0, 22.0)
	water_plane.subdivide_width = 80
	water_plane.subdivide_depth = 24
	water_mi.mesh = water_plane
	water_mi.material_override = mat_pixel_water
	water_mi.position = Vector3(3.50, -8.62, 54.00)
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sub_root.add_child(water_mi)

	# 3b. 2D cardboard grass-blade carpet permanently retired (clean 16-bit hand-painted meadow turf + true 3D shrubs!)
	# _build_south_meadow_grass_carpet(sub_root)

	# 4. SIGNATURE FRAMING TREES (Weeping Willows, Pines & Deep Crimson East Red Maple tucked right behind pavilion & waterfall!)
	if scene_maple != null:
		_spawn_maple_solid(Vector3(18.60, -7.98, 59.20), -28.0, 0.96)
	_spawn_willow_solid(Vector3(-15.80, -7.98, 45.40),  24.0, 1.04)
	_spawn_willow_solid(Vector3( 21.20, -7.98, 45.40), -42.0, 1.00)
	if scene_pine != null:
		_spawn_pine_solid(Vector3( -9.40, -7.98, 42.35),  38.0, 0.92)
		_spawn_pine_solid(Vector3( 17.60, -7.98, 42.35), 115.0, 0.88)
		_spawn_pine_solid(Vector3(-19.20, -7.98, 58.50),  62.0, 1.04)
		_spawn_pine_solid(Vector3( 23.80, -7.98, 53.00), -54.0, 1.02)

	# 5. (Old icosphere mossy_rock_grass accents replaced 100% by planar-fractured angular granite outcrops in south_riverbanks.glb!)

	# 6. TRUE VOLUMETRIC 3D PIXEL SHRUBS & ICONIC WHITE-BLOSSOM CAPE BUSH (exact concept positions & dark-green contrast!)
	var scene_shrub_round: PackedScene  = load("res://assets/models/shrub_leafy_round.glb")
	var scene_shrub_flower: PackedScene = load("res://assets/models/shrub_white_flower.glb")
	var scene_shrub_hedge: PackedScene  = load("res://assets/models/shrub_hedge_wide.glb")
	var scene_shrub_herb: PackedScene   = load("res://assets/models/shrub_low_herb.glb")
	var shrub_placements := [
		# Retaining wall base rounded deep-green bushes flanking stairs (flush against Z=40.48 ashlar stone wall!)
		[scene_shrub_round,  Vector3(  0.35, -7.98, 41.15),  12.0, 0.92],
		[scene_shrub_round,  Vector3(  6.65, -7.98, 41.15), -18.0, 0.94],
		# Low lush woodland herbs hugging NW rock outcrop & far wall corners
		[scene_shrub_herb,   Vector3( -4.75, -7.98, 42.65),  28.0, 0.94],
		[scene_shrub_herb,   Vector3(-10.55, -7.98, 41.25), -24.0, 1.00],
		[scene_shrub_herb,   Vector3( 15.80, -7.98, 41.25),  36.0, 0.98],
		# Iconic Grassy Promontory Cape: Proud White-Blossom Bush + low green bush behind it (crop_nw_meadow_cape.png!)
		[scene_shrub_flower, Vector3( -1.30, -7.98, 49.45),  -8.0, 1.24],
		[scene_shrub_herb,   Vector3( -2.65, -7.98, 47.90),  22.0, 1.08],
		# South-East sweeping lush shrub hedge behind waymarker stele & pavilion (crop_se_bush_grass.png!)
		[scene_shrub_hedge,  Vector3(  9.25, -7.98, 60.85), -10.0, 1.18],
		# Foreground South-West boulder bush & South-East corner shrubs (crop_sw_foreground_grass.png & crop_se_bush_grass.png!)
		[scene_shrub_round,  Vector3( -4.75, -7.98, 66.55),  26.0, 1.02],
		[scene_shrub_herb,   Vector3( -1.85, -7.98, 61.35), -15.0, 0.86],
		[scene_shrub_round,  Vector3( 14.20, -7.98, 67.60), -30.0, 1.02],
		[scene_shrub_herb,   Vector3( 16.40, -7.98, 65.80),  40.0, 0.92],
	]
	for sp in shrub_placements:
		var sc_res: PackedScene = sp[0]
		if sc_res == null:
			continue
		var spos: Vector3 = sp[1]
		var fp := _sample_ground_point(spos.x, spos.z, -7.98)
		if fp["hit"]:
			spos.y = fp["y"] - 0.05
		var sinst := _spawn_glb(sc_res, spos, float(sp[2]), float(sp[3]), false)
		if sinst != null:
			sinst.name = "SouthSuburbShrub"

	# 7. South-west emerald bamboo grove (environment/vegetation pass, live from Stage 1!)
	_build_south_bamboo_grove()

	if SOUTH_BUILD_STAGE < 2:
		return

	# Stage 2..5 sculpted hero landmarks (1:1 matched to south_suburb_concept.png & Google Flow 4-view blueprints!)
	var stream_col := StaticBody3D.new()
	stream_col.name = "JadeStreamBankBlockers"
	sub_root.add_child(stream_col)
	_inn_box(stream_col, Vector3(-18.20, -7.65, 54.00), Vector3(19.50, 2.20, 10.20))
	_inn_box(stream_col, Vector3(-6.60, -7.65, 56.20), Vector3(3.30, 2.20, 6.80))
	_inn_box(stream_col, Vector3(-1.70, -7.65, 54.00), Vector3(6.80, 2.20, 9.60))
	_inn_box(stream_col, Vector3(19.60, -7.65, 54.50), Vector3(28.60, 2.20, 9.60))

	# 3. CENTERPIECE: COMPACT BROAD SINGLE-ARCH BLUESTONE BRIDGE WITH 4 BOLD CONCAVE PAGODA LANTERNS (X = +3.50, Z = 54.00, 0°!)
	var bridge_pos := Vector3(3.50, -7.98, 54.00)
	var bridge_inst := _spawn_glb(load("res://assets/models/stone_arch_bridge.glb"), bridge_pos, 0.0, 1.0, false)
	if bridge_inst != null:
		bridge_inst.name = "SouthArchBridge"
		for lx in [-2.04, 2.04]:
			for lz in [-5.05, 5.05]:
				var bl := OmniLight3D.new()
				bl.light_color = Color(1.0, 0.74, 0.34)
				bl.light_energy = 1.75
				bl.omni_range = 5.8
				bl.omni_attenuation = 1.55
				bl.shadow_enabled = false
				bl.position = Vector3(lx, 1.38, lz)
				bridge_inst.add_child(bl)
	_add_stair_ramp("Ramp_BridgeN_Low",  Vector3(3.50, -7.98, 48.60), Vector3(3.50, -7.38, 50.80), 3.80, 0.24)
	_add_stair_ramp("Ramp_BridgeN_High", Vector3(3.50, -7.38, 50.80), Vector3(3.50, -6.78, 52.75), 3.80, 0.24)
	_add_stair_ramp("Ramp_BridgeS_High", Vector3(3.50, -7.38, 57.20), Vector3(3.50, -6.78, 55.25), 3.80, 0.24)
	_add_stair_ramp("Ramp_BridgeS_Low",  Vector3(3.50, -7.98, 59.40), Vector3(3.50, -7.38, 57.20), 3.80, 0.24)
	var bridge_col := StaticBody3D.new()
	bridge_col.name = "SouthArchBridgeCollider"
	sub_root.add_child(bridge_col)
	_inn_box(bridge_col, Vector3(3.50, -6.90, 54.00), Vector3(3.84, 0.24, 2.62))
	_inn_box(bridge_col, Vector3(1.44, -6.50, 54.00), Vector3(0.42, 2.50, 10.70))
	_inn_box(bridge_col, Vector3(5.56, -6.50, 54.00), Vector3(0.42, 2.50, 10.70))

	# 4. EAST BANK: 1:1 WATERWHEEL MILL, ZERO-CLIPPING LEFT DECK & OCTAGONAL TIMBER WATERWHEEL (ref_crop_mill.png!)
	var mill_pos := Vector3(13.80, -7.86, 47.05)
	var mill_inst := _spawn_glb(load("res://assets/models/waterwheel_mill.glb"), mill_pos, 0.0, 1.0, false)
	if mill_inst != null:
		mill_inst.name = "EastWaterwheelMill"
		var mill_col := StaticBody3D.new()
		mill_col.name = "WaterwheelMillCollider"
		mill_inst.add_child(mill_col)
		_inn_box(mill_col, Vector3(-0.15, 1.65, -0.05), Vector3(4.90, 3.80, 3.35))
		_inn_box(mill_col, Vector3(-1.86, -0.06, 2.55), Vector3(4.48, 0.28, 2.02))
		_inn_box(mill_col, Vector3(-3.98, 1.05, 1.36), Vector3(0.30, 2.10, 0.30))
		_inn_box(mill_col, Vector3(-1.86, 0.55, 3.66), Vector3(4.48, 1.35, 0.24))
		_inn_box(mill_col, Vector3(2.45, 0.85, 2.55), Vector3(3.95, 2.60, 1.40))
		_inn_box(mill_col, Vector3(-5.15, 0.35, -0.35), Vector3(1.15, 0.72, 1.32))
		_inn_box(mill_col, Vector3(-4.85, 0.35, 2.25), Vector3(1.15, 0.72, 1.32))
		var ml := OmniLight3D.new()
		ml.light_color = Color(1.0, 0.76, 0.42)
		ml.light_energy = 1.25
		ml.omni_range = 5.0
		ml.shadow_enabled = false
		ml.position = Vector3(-3.10, 1.75, 0.90)
		mill_inst.add_child(ml)

	# Mathematically verified ZERO-CLIPPING wheel position: X_min=+0.57 > Deck_max=+0.35, Y_max=+2.46 < Aqueduct_bot=+2.70!
	var wheel_pos := mill_pos + Vector3(2.45, 0.58, 2.48)
	_south_waterwheel = _spawn_glb(load("res://assets/models/waterwheel_wheel.glb"), wheel_pos, 0.0, 1.0, false)
	if _south_waterwheel != null:
		_south_waterwheel.name = "RotatingWaterwheel"

	_build_waterwheel_waterfall_and_spray(sub_root, mill_pos, wheel_pos)

	# 5. WEST BANK: WOODEN FERRY PIER, BOBBING BLACK-AWNING BOAT & SEATED FISHERMAN NPC!
	var pier_pos := Vector3(-6.80, -7.98, 50.60)
	var pier_inst := _spawn_glb(load("res://assets/models/river_pier.glb"), pier_pos, 0.0, 1.0, false)
	if pier_inst != null:
		pier_inst.name = "WestFerryPier"
		var pier_col := StaticBody3D.new()
		pier_col.name = "FerryPierCollider"
		pier_inst.add_child(pier_col)
		_inn_box(pier_col, Vector3(0.0, -0.08, 0.0), Vector3(3.12, 0.28, 5.75))
		_inn_box(pier_col, Vector3(-1.75, 1.20, -3.15), Vector3(0.45, 2.50, 0.45))
		_inn_box(pier_col, Vector3(-4.18, 0.50, -3.35), Vector3(3.90, 1.10, 0.28))
		var dl := OmniLight3D.new()
		dl.light_color = Color(1.0, 0.74, 0.34)
		dl.light_energy = 1.95
		dl.omni_range = 6.2
		dl.shadow_enabled = false
		dl.position = Vector3(-1.04, 2.13, -3.15)
		pier_inst.add_child(dl)

	_south_boat_base_y = -8.56
	_south_boat = _spawn_glb(load("res://assets/models/black_awning_boat.glb"), Vector3(-11.35, _south_boat_base_y, 51.35), 18.0, 1.0, false)
	if _south_boat != null:
		_south_boat.name = "BlackAwningBoat"
	# Legacy chibi Fisherman NPC & fishing line temporarily removed until M4 NPC overhaul!

	# 6. SOUTH-EAST FOREGROUND: DELICATE 1:1 ROADSIDE CONCAVE-ROOF REST PAVILION + STELE (ref_crop_pavilion.png!)
	var pav_pos := Vector3(12.20, -7.98, 63.40)
	var pav_inst := _spawn_glb(load("res://assets/models/roadside_pavilion.glb"), pav_pos, 0.0, 1.08, false)
	if pav_inst != null:
		pav_inst.name = "SouthRoadsidePavilion"
		var pav_col := StaticBody3D.new()
		pav_col.name = "RoadsidePavilionCollider"
		pav_inst.add_child(pav_col)
		_inn_box(pav_col, Vector3(0.08, 0.24, 0.0), Vector3(3.56, 0.20, 3.72))
		for sx in [-1.46, 1.46]:
			for sz in [-1.46, 1.46]:
				_inn_box(pav_col, Vector3(sx, 1.55, sz), Vector3(0.28, 2.40, 0.28))
		_inn_box(pav_col, Vector3(0.0, 0.72, -1.20), Vector3(2.20, 0.85, 0.48))
		_inn_box(pav_col, Vector3(1.46, 0.72, 0.0), Vector3(0.42, 0.95, 2.90))
		_inn_box(pav_col, Vector3(0.0, 0.72, 1.46), Vector3(2.90, 0.95, 0.28))
		_inn_box(pav_col, Vector3(-0.02, 0.62, 0.05), Vector3(0.92, 0.56, 0.66))
		var pl := OmniLight3D.new()
		pl.light_color = Color(1.0, 0.76, 0.34)
		pl.light_energy = 2.65
		pl.omni_range = 6.2
		pl.shadow_enabled = false
		pl.position = Vector3(-1.74, 1.44, 0.82)
		pav_inst.add_child(pl)
	_add_stair_ramp("Ramp_RoadsidePavilion", Vector3(9.30, -7.98, 63.40), Vector3(10.35, -7.62, 63.40), 1.90, 0.20)

	var stele_inst := _spawn_glb(load("res://assets/models/waymarker_stele.glb"), Vector3(7.45, -7.98, 61.55), 0.0, 1.08, false)
	if stele_inst != null:
		stele_inst.name = "SouthWaymarkerStele"
		var sc_body := StaticBody3D.new()
		sc_body.name = "WaymarkerCollider"
		stele_inst.add_child(sc_body)
		_inn_box(sc_body, Vector3(0.0, 0.85, 0.0), Vector3(1.12, 1.72, 0.72))

func _build_south_bamboo_grove() -> void:
	# 16-bit segmented forest-jade bamboo culms + lush fronds framing the entire south-west foreground!
	var scene_bamboo: PackedScene = load("res://assets/models/bamboo_clump.glb")
	var bamboo_spots := [
		# Lush balanced left-foreground bamboo grove framing left edge cleanly without blocking boat or pier!
		[Vector3( -5.90, -8.00, 65.40),  14.0, 0.98],
		[Vector3( -8.00, -8.00, 65.80),  72.0, 1.04],
		[Vector3(-10.40, -8.00, 64.60), -35.0, 1.06],
		[Vector3( -7.20, -8.00, 69.20), 118.0, 1.00],
		[Vector3( -9.80, -8.00, 70.20), -64.0, 1.04],
		[Vector3(-13.20, -8.00, 68.40),  28.0, 1.06],
		[Vector3( -7.60, -8.00, 74.20), 152.0, 1.00],
		[Vector3( -4.80, -8.00, 76.00), -18.0, 0.96],
		# Scenic bamboo backdrop along far south-east rim (kept cleanly clear of pavilion sightlines!)
		[Vector3( 13.80, -8.00, 82.80),  44.0, 1.08],
		[Vector3( 19.20, -8.00, 76.40), -82.0, 1.12],
		[Vector3( 21.80, -8.00, 70.00),  22.0, 1.08],
	]
	if scene_bamboo != null:
		for bi in range(bamboo_spots.size()):
			var bs: Array = bamboo_spots[bi]
			var bpos: Vector3 = bs[0]
			var fp := _sample_ground_point(bpos.x, bpos.z, bpos.y)
			if fp["hit"]:
				bpos.y = fp["y"] - 0.04
			var binst := _spawn_glb(scene_bamboo, bpos, float(bs[1]), float(bs[2]), false)
			if binst != null:
				binst.name = "SouthBambooClump_%d" % (bi + 1)
				var bcol := StaticBody3D.new()
				bcol.name = "BambooTrunkCollider"
				var cyl := CollisionShape3D.new()
				var cs := CylinderShape3D.new()
				cs.radius = 0.62
				cs.height = 3.20
				cyl.shape = cs
				cyl.position = Vector3(0.0, 1.60, 0.0)
				bcol.add_child(cyl)
				binst.add_child(bcol)

func _sd_seg_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / maxf(1e-5, ba.dot(ba)), 0.0, 1.0)
	return (pa - ba * h).length()

func _south_dirt_sdf(gx: float, gz: float) -> float:
	# Exact mirror of pixel_hills.gdshader South Suburb country dirt footpath SDF -> 100% grass-on-grass, ZERO tufts on bare dirt!
	var p := Vector2(gx, gz)
	var d_n_road := _sd_seg_2d(p, Vector2(3.50, 42.90), Vector2(3.50, 48.20)) - 1.92
	var d_nw_trk := minf(
		_sd_seg_2d(p, Vector2(2.60, 44.30), Vector2(-2.00, 45.15)),
		_sd_seg_2d(p, Vector2(-2.00, 45.15), Vector2(-6.80, 46.00))) - 0.95
	var d_pier_p := _sd_seg_2d(p, Vector2(-6.60, 45.60), Vector2(-8.40, 46.40)) - 1.15
	var d_nw_far := minf(
		_sd_seg_2d(p, Vector2(-8.20, 45.80), Vector2(-11.80, 45.10)),
		_sd_seg_2d(p, Vector2(-11.80, 45.10), Vector2(-15.50, 44.30))) - 0.86
	var d_ne_trk := minf(
		_sd_seg_2d(p, Vector2(4.60, 44.30), Vector2(8.20, 45.00)),
		_sd_seg_2d(p, Vector2(8.20, 45.00), Vector2(11.60, 46.20))) - 0.92
	var d_s_road := _sd_seg_2d(p, Vector2(3.50, 59.80), Vector2(3.35, 78.50)) - 1.92
	var d_sw_trk := _sd_seg_2d(p, Vector2(2.20, 64.20), Vector2(-7.80, 62.90)) - 0.88
	var d_se_trk := _sd_seg_2d(p, Vector2(4.80, 63.40), Vector2(9.60, 63.40)) - 1.04
	var d := minf(minf(minf(d_n_road, d_nw_trk), minf(d_pier_p, d_nw_far)),
	              minf(minf(d_ne_trk, d_s_road), minf(d_sw_trk, d_se_trk)))
	var wob := 0.36 * sin(gx * 1.15 + gz * 0.95) + 0.22 * cos(gx * 2.35 - gz * 1.90) + 0.14 * sin(gx * 4.40 + gz * 3.80)
	return d + wob

func _build_south_meadow_grass_carpet(parent: Node3D) -> void:
	# Refined airy 3-plane 3D sunlit pixel grass tufts (height 0.28m — lets golden-olive turf & white-flower cape bush breathe!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.22
	var hh := 0.28
	for ang_deg in [-36.0, 2.0, 38.0]:
		var a := deg_to_rad(ang_deg)
		var dx := cos(a) * hw
		var dz := sin(a) * hw
		var lean_z := -0.035 if absf(ang_deg) < 10.0 else 0.025
		var p0 := Vector3(-dx, 0.0, -dz)
		var p1 := Vector3( dx, 0.0,  dz)
		var p2 := Vector3( dx,  hh,  dz + lean_z)
		var p3 := Vector3(-dx,  hh, -dz + lean_z)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p1)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p0)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p2)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p3)
	var tuft_mesh := st.commit()

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026121588
	var transforms: Array[Transform3D] = []
	var customs: Array[Color] = []

	var z_north_fn := func(gx: float) -> float:
		var cape_w := exp(-pow((gx + 1.85) / 2.25, 2.0)) * 3.55
		var cove_w := exp(-pow((gx + 9.20) / 4.20, 2.0)) * 0.85
		return 48.60 + 0.55 * sin((gx + 4.0) * 0.14) + cape_w - cove_w
	var z_south_fn := func(gx: float) -> float:
		var pool_e := exp(-pow((gx - 13.80) / 4.60, 2.0)) * 1.15
		return 59.35 + 0.65 * cos((gx - 3.50) * 0.13) + pool_e

	var try_place := func(gx: float, gz: float, sc_min: float, sc_max: float, flower_prob: float = 0.06, dark_prob: float = 0.04, allow_edge: bool = false):
		var zn: float = z_north_fn.call(gx)
		var zs: float = z_south_fn.call(gx)
		if gz > zn - 0.14 and gz < zs + 0.14:
			return
		# Keep retaining wall, cottage return wings, stairs, mill house/deck, pier entrance, pavilion plinth & cape white-flower bush core strictly clear!
		if gz < 40.68:
			return
		if (gx < -11.0 or gx > 18.2) and gz < 44.75:
			return
		if gx > 0.8 and gx < 6.2 and gz < 43.35:
			return
		if gx > 10.4 and gx < 17.8 and gz > 43.2 and gz < 50.2:
			return
		if gx > 9.0 and gx < 15.5 and gz > 60.8 and gz < 66.0:
			return
		if gx > -8.6 and gx < -5.1 and gz > 47.4 and gz < 54.0:
			return
		if Vector2(gx + 1.30, gz - 49.45).length() < 0.95:
			return
		var d_edge := _south_dirt_sdf(gx, gz)
		var near_cape_lip := (gz > zn - 0.65 and gz < zn - 0.12 and absf(gx - 3.50) > 2.25) or (gz > zs + 0.12 and gz < zs + 0.70 and absf(gx - 3.50) > 2.35)
		var min_d := 0.02 if allow_edge else 0.16
		if not near_cape_lip and d_edge < min_d:
			return
		var fp := _sample_ground_point(gx, gz, -7.98)
		if not fp["hit"]:
			return
		var gy: float = fp["y"]
		if gy < -8.14:
			return
		var sc := rng.randf_range(sc_min, sc_max)
		var y_sc := sc * rng.randf_range(0.76, 1.20)
		var basis := Basis(Vector3.UP, rng.randf_range(-0.75, 0.75)).scaled(Vector3(sc, y_sc, sc))
		transforms.append(Transform3D(basis, Vector3(gx, gy - 0.03, gz)))
		var r_v := rng.randf()
		var variant := 0
		if r_v < flower_prob:
			variant = 2
		elif r_v < flower_prob + dark_prob:
			variant = 3
		elif r_v < flower_prob + dark_prob + 0.36:
			variant = 1
		else:
			variant = 0
		customs.append(Color((float(variant) + 0.25) * 0.25, rng.randf(), 0.0, 1.0))

	# A. Retaining wall foot golden grass + subtle tiny white wildflowers (strictly south of Z=40.48 ashlar wall!)
	for i in range(250):
		var gx := rng.randf_range(-16.5, 22.0)
		if gx > 0.7 and gx < 6.3:
			continue
		var gz := rng.randf_range(40.72, 43.20)
		var fl := 0.16 if (gx < -2.2 or gx > 9.5) else 0.04
		try_place.call(gx, gz, 0.74, 1.12, fl, 0.02, false)

	# B. Airy natural golden-olive grass rim along North & South riverbanks (lets turf & vertical cliff lip shine!)
	for i in range(340):
		var gx := rng.randf_range(-17.8, 21.5)
		var zn: float = z_north_fn.call(gx)
		var gz := zn - rng.randf_range(0.18, 1.50)
		try_place.call(gx, gz, 0.76, 1.18, 0.05, 0.04, true)
	for i in range(320):
		var gx := rng.randf_range(-17.8, 21.5)
		var zs: float = z_south_fn.call(gx)
		var gz := zs + rng.randf_range(0.18, 1.65)
		try_place.call(gx, gz, 0.78, 1.18, 0.06, 0.05, true)

	# C. Balanced sunlit grass framing Grassy Cape (lets white-flower bush stand proud & crisp!)
	for i in range(130):
		var gx := rng.randf_range(-4.3, 0.8)
		var gz := rng.randf_range(46.5, 52.0)
		try_place.call(gx, gz, 0.76, 1.14, 0.08, 0.03, true)

	# D. Soft organic grass tufts hugging grass-to-dirt trail edges (crop_sw_foreground_grass.png!)
	for i in range(740):
		var gx := rng.randf_range(-17.5, 21.5)
		var gz := rng.randf_range(40.2, 74.5)
		var d_edge := _south_dirt_sdf(gx, gz)
		if d_edge >= 0.04 and d_edge <= 1.02:
			try_place.call(gx, gz, 0.68, 1.10, 0.05, 0.04, true)

	# E. Broad clustered sunlit meadow waves across NW, NE, SW, SE lawns
	for i in range(1140):
		var gx := rng.randf_range(-18.0, 22.0)
		var gz := rng.randf_range(40.5, 76.0)
		var clump := sin(gx * 0.65 + cos(gz * 0.55) * 1.4) + cos(gz * 0.72 - gx * 0.42)
		if clump < -0.45 and rng.randf() < 0.76:
			continue
		var near_sw_rock := Vector2(gx + 3.45, gz - 65.80).length() < 2.6
		var fl := 0.22 if near_sw_rock else 0.03
		var dk := 0.22 if near_sw_rock else 0.03
		try_place.call(gx, gz, 0.66, 1.08, fl, dk, false)

	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = tuft_mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_custom_data(i, customs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SouthSuburbMeadowGrass3D"
	mmi.multimesh = mm
	mmi.material_override = mat_meadow_tufts
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	print("SOUTH_GRASS_3D_CARPET count=", transforms.size())

func _build_waterwheel_waterfall_and_spray(parent: Node3D, mill_pos: Vector3, wheel_pos: Vector3) -> void:
	# 1. Natural Parabolic Waterfall Pour Arc spilling out of the open wooden aqueduct lip right onto the top paddle!
	var spout_sh := Shader.new()
	spout_sh.code = """
shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_lambert, specular_disabled;
void fragment() {
	vec2 px = floor(UV * vec2(16.0, 28.0)) / vec2(16.0, 28.0);
	float v = fract(px.y - TIME * 2.40);
	float edge = smoothstep(0.02, 0.24, px.x) * smoothstep(0.98, 0.76, px.x) * smoothstep(0.0, 0.16, px.y) * smoothstep(1.0, 0.82, px.y);
	float streak = sin(px.x * 24.0 + v * 16.0) * 0.5 + 0.5;
	float streak2 = cos(px.x * 46.0 - v * 26.0) * 0.5 + 0.5;
	float foam = step(0.30, streak * 0.60 + streak2 * 0.40 + px.y * 0.32);
	ALBEDO = mix(vec3(0.46, 0.72, 0.72), vec3(0.95, 0.98, 0.97), foam);
	ALPHA = edge * (0.48 + 0.46 * foam);
	ROUGHNESS = 0.85;
}
"""
	_south_spout_mat = ShaderMaterial.new()
	_south_spout_mat.shader = spout_sh

	# Flowing water ribbon inside elevated aqueduct trough (local X in [2.68..9.90], Z = 2.48, Y = 2.84)
	var flume_water := MeshInstance3D.new()
	flume_water.name = "AqueductWaterRibbon"
	var fm := PlaneMesh.new()
	fm.size = Vector2(7.24, 0.54)
	flume_water.mesh = fm
	flume_water.material_override = _south_spout_mat
	flume_water.position = mill_pos + Vector3(6.30, 2.86, 2.48)
	flume_water.rotation.z = deg_to_rad(2.0)
	flume_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flume_water)

	# Smooth curved parabolic water arc pouring cleanly from spout lip (2.68, 2.74) onto top paddle (2.10, 2.38)!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_arc := 8
	var hw_z := 0.24
	for i in range(n_arc):
		var t0 := float(i) / float(n_arc)
		var t1 := float(i + 1) / float(n_arc)
		var p0 := mill_pos + Vector3(2.68 - t0 * 0.62, 2.76 - t0 * t0 * 0.48, 2.48)
		var p1 := mill_pos + Vector3(2.68 - t1 * 0.62, 2.76 - t1 * t1 * 0.48, 2.48)
		var a0 := p0 + Vector3(0.0, 0.0, -hw_z)
		var b0 := p0 + Vector3(0.0, 0.0,  hw_z)
		var a1 := p1 + Vector3(0.0, 0.0, -hw_z * 1.12)
		var b1 := p1 + Vector3(0.0, 0.0,  hw_z * 1.12)
		st.set_uv(Vector2(0.0, t0)); st.add_vertex(a0)
		st.set_uv(Vector2(1.0, t0)); st.add_vertex(b0)
		st.set_uv(Vector2(1.0, t1)); st.add_vertex(b1)
		st.set_uv(Vector2(0.0, t0)); st.add_vertex(a0)
		st.set_uv(Vector2(1.0, t1)); st.add_vertex(b1)
		st.set_uv(Vector2(0.0, t1)); st.add_vertex(a1)
	st.generate_normals()
	var pour_mi := MeshInstance3D.new()
	pour_mi.name = "AqueductWaterfallArc"
	pour_mi.mesh = st.commit()
	pour_mi.material_override = _south_spout_mat
	pour_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pour_mi)

	# 2. Fine Delicate Whitewater Spray Droplets (0.065m crisp mist dots — ZERO giant white snowballs!)
	var sp_img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for py in range(8):
		for px in range(8):
			var d := Vector2(float(px) - 3.5, float(py) - 3.5).length() / 3.5
			var a := clampf(1.0 - d * d, 0.0, 1.0)
			sp_img.set_pixel(px, py, Color(0.96, 0.99, 0.98, a))
	var sp_tex := ImageTexture.create_from_image(sp_img)
	var sp_mesh := QuadMesh.new()
	sp_mesh.size = Vector2(0.072, 0.072)
	var sp_mat := StandardMaterial3D.new()
	sp_mat.albedo_texture = sp_tex
	sp_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sp_mat.vertex_color_use_as_albedo = true
	sp_mesh.material = sp_mat

	var gp := GPUParticles3D.new()
	gp.name = "WaterwheelPixelSplash"
	gp.amount = 180
	gp.lifetime = 0.88
	gp.preprocess = 1.4
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gp.position = Vector3(wheel_pos.x, -8.56, wheel_pos.z + 0.16)
	gp.visibility_aabb = AABB(Vector3(-3.2, -1.2, -2.0), Vector3(6.8, 4.2, 4.8))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.55, 0.25, 0.45)
	pm.direction = Vector3(-0.15, 1.0, 0.30)
	pm.spread = 54.0
	pm.initial_velocity_min = 0.85
	pm.initial_velocity_max = 2.10
	pm.gravity = Vector3(-0.15, -5.8, 0.12)
	pm.scale_min = 0.55
	pm.scale_max = 1.35
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.72, 1.0])
	g.colors = PackedColorArray([
		Color(0.95, 0.99, 1.0, 0.0),
		Color(0.92, 0.98, 0.99, 0.95),
		Color(0.72, 0.92, 0.94, 0.78),
		Color(0.65, 0.88, 0.92, 0.0),
	])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	gp.process_material = pm
	gp.draw_pass_1 = sp_mesh
	parent.add_child(gp)
