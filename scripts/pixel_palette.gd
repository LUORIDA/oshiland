extends RefCounted

# Shared paint tiles are independent of mesh UVs, including meshes without a UV channel.
const ROOT := "res://assets/textures/pixel/"
var craft: Shader = load("res://shaders/pixel_craft.gdshader")
var canopy: Shader = load("res://shaders/pixel_canopy.gdshader")

func _paint(tile: String, dye: String, scale: float, mode := "") -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = craft
	mat.set_shader_parameter("paint", load(ROOT + tile + ".png"))
	mat.set_shader_parameter("dye", Color(dye))
	mat.set_shader_parameter("repeats", scale)
	if not mode.is_empty():
		mat.set_shader_parameter(mode, true)
	return mat

func _cloth(color: String, edge: String) -> ShaderMaterial:
	var mat := _paint("weave", color, 0.38, "cloth")
	mat.set_shader_parameter("thread", Color(edge))
	return mat

func _leaves(colors: Array, weight: Vector3, wind: float, lift := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = canopy
	mat.set_shader_parameter("deep", Color(colors[0]))
	mat.set_shader_parameter("middle", Color(colors[1]))
	mat.set_shader_parameter("light_leaf", Color(colors[2]))
	mat.set_shader_parameter("color_weight", weight)
	mat.set_shader_parameter("sway", wind)
	mat.set_shader_parameter("lift", lift)
	return mat

func install(w: Node) -> void:
	w.mat_terrain_splat = ShaderMaterial.new()
	w.mat_terrain_splat.shader = load("res://shaders/pixel_hills.gdshader")
	w.mat_terrain_splat.set_shader_parameter("meadow", load(ROOT + "meadow_turf_pixel.png"))
	w.mat_terrain_splat.set_shader_parameter("earth", load(ROOT + "earth.png"))
	w.mat_terrain_splat.set_shader_parameter("granite", load(ROOT + "cliff_strata_pixel.png"))
	w.mat_terrain_splat.set_shader_parameter("south_meadow", load(ROOT + "ws_meadow_turf_flow.png"))
	w.mat_terrain_splat.set_shader_parameter("south_earth", load(ROOT + "ws_country_earth_flow.png"))
	w.mat_terrain_splat.set_shader_parameter("clearing_mask", load(ROOT + "clearing_mask.png"))
	w.mat_terrain_splat.set_shader_parameter("market_paving", load(ROOT + "market_paving.png"))
	w.mat_terrain_splat.set_shader_parameter("south_paving", load(ROOT + "south_paving.png"))
	# Authentic Wandering-Sword weathered flagstones (Taiji plaza / viewing platform) & imperial temple slabs (Pavilion deck)!
	w.mat_pavers = _paint("ws_plaza_flagstone", "f7f4ec", 0.38, "paving")
	w.mat_pavers_oct = w.mat_pavers.duplicate() as ShaderMaterial
	w.mat_pavers_oct.set_shader_parameter("oct_paving", true)
	w.mat_pavilion_deck = _paint("ws_pavilion_flagstone", "f5f4ee", 0.42, "paving")
	w.mat_pavilion_deck.set_shader_parameter("pavilion_deck", true)
	w.mat_market_slate = w.mat_pavers.duplicate() as ShaderMaterial
	w.mat_carved_stone = ShaderMaterial.new()
	w.mat_carved_stone.shader = load("res://shaders/pixel_masonry.gdshader")
	w.mat_carved_stone.set_shader_parameter("wash", load(ROOT + "wash.png"))
	w.mat_carved_stone.set_shader_parameter("masonry", load(ROOT + "stone_masonry_wall.png"))
	w.mat_carved_stone.set_shader_parameter("top_pavers", load(ROOT + "ws_pavilion_flagstone.png"))
	var moss_turf: Texture2D = load(ROOT + "meadow_turf_pixel.png")
	w.mat_cliff_rock = _paint("cliff_strata_pixel", "dbe3e6", 0.22, "rock")
	w.mat_cliff_rock.set_shader_parameter("moss_paint", moss_turf)
	w.mat_cliff_rock.set_shader_parameter("rock_contrast", 0.88)
	w.mat_boulder_rock = _paint("cliff_strata_pixel", "d4ddd8", 0.32, "rock")
	w.mat_boulder_rock.set_shader_parameter("moss_paint", moss_turf)
	w.mat_boulder_rock.set_shader_parameter("rock_contrast", 0.90)
	w.mat_bark_pine = _paint("bark", "8f877f", 0.38, "bark")
	w.mat_bark_maple = _paint("bark", "967b72", 0.40, "bark")
	w.mat_bark_willow = _paint("bark", "9a9484", 0.36, "bark")
	w.mat_bark_camphor = _paint("bark", "6d5e4e", 0.42, "bark")
	w.mat_qinglan_bark = ShaderMaterial.new()
	w.mat_qinglan_bark.shader = load("res://shaders/qinglan_camphor_bark.gdshader")
	w.mat_qinglan_bark.set_shader_parameter("grain", load(ROOT + "bark.png"))

	w.mat_cedar = _paint("aged_fir", "8f7e70", 0.43, "timber")
	w.mat_inn_wood = _paint("aged_fir", "a48a72", 0.56, "timber")
	# Ground-truth sRGB-calibrated South Suburb materials sampled directly from south_suburb_concept.png!
	var sh_atlas_s: Shader = load("res://shaders/pixel_town_atlas.gdshader")
	w.mat_weathered_plank = ShaderMaterial.new()
	w.mat_weathered_plank.shader = sh_atlas_s
	w.mat_weathered_plank.set_shader_parameter("atlas", load(ROOT + "ws_timber_planks_flow.png"))
	w.mat_weathered_plank.set_shader_parameter("tint", Color("#b8b4a4"))
	w.mat_weathered_plank.set_shader_parameter("rough", 0.92)
	w.mat_weathered_plank.set_shader_parameter("spec", 0.04)
	w.mat_weathered_plank.set_shader_parameter("edge_ink", 0.18)

	w.mat_warm_timber = ShaderMaterial.new()
	w.mat_warm_timber.shader = sh_atlas_s
	w.mat_warm_timber.set_shader_parameter("atlas", load(ROOT + "ws_warm_timber_flow.png"))
	w.mat_warm_timber.set_shader_parameter("tint", Color("#a89a88"))
	w.mat_warm_timber.set_shader_parameter("rough", 0.92)
	w.mat_warm_timber.set_shader_parameter("spec", 0.04)
	w.mat_warm_timber.set_shader_parameter("edge_ink", 0.18)

	w.mat_boat_hull = w.mat_warm_timber.duplicate() as ShaderMaterial
	w.mat_boat_hull.set_shader_parameter("tint", Color("#a28d76"))

	w.mat_bridge_limestone = ShaderMaterial.new()
	w.mat_bridge_limestone.shader = sh_atlas_s
	w.mat_bridge_limestone.set_shader_parameter("atlas", load(ROOT + "ws_ashlar_stone_flow.png"))
	w.mat_bridge_limestone.set_shader_parameter("tint", Color("#dfe2df"))
	w.mat_bridge_limestone.set_shader_parameter("stone_shade", true)
	w.mat_bridge_limestone.set_shader_parameter("rough", 0.90)
	w.mat_bridge_limestone.set_shader_parameter("spec", 0.04)
	w.mat_bridge_limestone.set_shader_parameter("edge_ink", 0.18)

	w.mat_retaining_wall = w.mat_bridge_limestone.duplicate() as ShaderMaterial
	w.mat_retaining_wall.set_shader_parameter("tint", Color("#c8cbc4"))
	w.mat_retaining_wall.set_shader_parameter("retaining_moss", true)
	w.mat_retaining_wall.set_shader_parameter("edge_ink", 0.22)

	w.mat_stele_carved = ShaderMaterial.new()
	w.mat_stele_carved.shader = sh_atlas_s
	w.mat_stele_carved.set_shader_parameter("atlas", load(ROOT + "ws_stele_carved.png"))
	w.mat_stele_carved.set_shader_parameter("tint", Color("#d8dbd6"))
	w.mat_stele_carved.set_shader_parameter("stone_shade", true)
	w.mat_stele_carved.set_shader_parameter("rough", 0.90)
	w.mat_stele_carved.set_shader_parameter("spec", 0.04)
	w.mat_stele_carved.set_shader_parameter("edge_ink", 0.18)

	w.mat_slate_roof_clean = ShaderMaterial.new()
	w.mat_slate_roof_clean.shader = sh_atlas_s
	w.mat_slate_roof_clean.set_shader_parameter("atlas", load(ROOT + "ws_charcoal_tiles_flow.png"))
	w.mat_slate_roof_clean.set_shader_parameter("tint", Color("#b6b8bc"))
	w.mat_slate_roof_clean.set_shader_parameter("rough", 0.92)
	w.mat_slate_roof_clean.set_shader_parameter("spec", 0.05)
	w.mat_slate_roof_clean.set_shader_parameter("edge_ink", 0.20)

	w.mat_riverbank_cliff = ShaderMaterial.new()
	w.mat_riverbank_cliff.shader = load("res://shaders/pixel_riverbank_cliff.gdshader")
	w.mat_riverbank_cliff.set_shader_parameter("cliff_tex", load(ROOT + "ws_riverbank_cliff_flow.png"))

	w.mat_riverbank_turf = ShaderMaterial.new()
	w.mat_riverbank_turf.shader = load("res://shaders/pixel_riverbank_turf.gdshader")
	w.mat_riverbank_turf.set_shader_parameter("south_meadow", load(ROOT + "ws_meadow_turf_flow.png"))

	w.mat_granite_facet = ShaderMaterial.new()
	w.mat_granite_facet.shader = load("res://shaders/pixel_granite_rock.gdshader")
	w.mat_granite_facet.set_shader_parameter("granite_tex", load(ROOT + "ws_granite_rock_flow.png"))
	w.mat_granite_facet.set_shader_parameter("moss_tex", load(ROOT + "ws_meadow_turf_flow.png"))
	w.mat_granite_facet.set_shader_parameter("moss_amount", 1.0)
	w.mat_granite_facet.set_shader_parameter("stone_tint", Color(0.96, 0.96, 0.92))

	w.mat_riverbed_stone = ShaderMaterial.new()
	w.mat_riverbed_stone.shader = load("res://shaders/pixel_granite_rock.gdshader")
	w.mat_riverbed_stone.set_shader_parameter("granite_tex", load(ROOT + "ws_granite_rock_flow.png"))
	w.mat_riverbed_stone.set_shader_parameter("moss_tex", load(ROOT + "ws_meadow_turf_flow.png"))
	w.mat_riverbed_stone.set_shader_parameter("moss_amount", 0.0)
	w.mat_riverbed_stone.set_shader_parameter("stone_tint", Color(0.84, 0.92, 0.90))

	w.mat_bamboo_awning = ShaderMaterial.new()
	w.mat_bamboo_awning.shader = sh_atlas_s
	w.mat_bamboo_awning.set_shader_parameter("atlas", load(ROOT + "ws_bamboo_awning.png"))
	w.mat_bamboo_awning.set_shader_parameter("rough", 0.92)
	w.mat_bamboo_awning.set_shader_parameter("spec", 0.05)
	w.mat_bamboo_awning.set_shader_parameter("edge_ink", 0.20)

	w.mat_burlap_sack = ShaderMaterial.new()
	w.mat_burlap_sack.shader = sh_atlas_s
	w.mat_burlap_sack.set_shader_parameter("atlas", load(ROOT + "ws_burlap_sack.png"))
	w.mat_burlap_sack.set_shader_parameter("tint", Color("#dcc8a4"))
	w.mat_burlap_sack.set_shader_parameter("rough", 0.94)
	w.mat_burlap_sack.set_shader_parameter("spec", 0.04)
	w.mat_burlap_sack.set_shader_parameter("edge_ink", 0.16)
	w.mat_inn_lime = _paint("ws_aged_plaster", "f4f1ea", 0.38, "plaster")
	w.mat_vermilion = _paint("aged_fir", "cc4832", 0.45, "timber")
	w.mat_vermilion.set_shader_parameter("lacquer", true)
	w.mat_roof_tile = _paint("pavilion_jade_tiles", "ecf7f2", 0.62, "radial_roof")
	w.mat_roof_ridge = _paint("ws_dark_roof_tiles", "b8bec4", 0.42, "roof")
	w.mat_pavilion_ridge = _paint("stone_masonry_wall", "4b615f", 0.55)
	w.mat_inn_roof = ShaderMaterial.new()
	w.mat_inn_roof.shader = load("res://shaders/inn_pan_tiles.gdshader")
	w.mat_inn_roof.set_shader_parameter("tiles", load(ROOT + "ws_dark_roof_tiles.png"))
	w.mat_enclosure_roof = w.mat_inn_roof.duplicate() as ShaderMaterial
	w.mat_enclosure_roof.set_shader_parameter("use_mesh_uv", true)
	var sh_atlas: Shader = load("res://shaders/pixel_town_atlas.gdshader")
	w.mat_pixel_stone = ShaderMaterial.new()
	w.mat_pixel_stone.shader = sh_atlas
	w.mat_pixel_stone.set_shader_parameter("atlas", load(ROOT + "stone_masonry_wall.png"))
	w.mat_pixel_stone.set_shader_parameter("stone_shade", true)
	w.mat_pixel_stone.set_shader_parameter("rough", 0.90)
	w.mat_pixel_stone.set_shader_parameter("spec", 0.06)
	w.mat_pixel_stone.set_shader_parameter("edge_ink", 0.28)
	w.mat_dragon_stele = ShaderMaterial.new()
	w.mat_dragon_stele.shader = sh_atlas
	w.mat_dragon_stele.set_shader_parameter("atlas", load(ROOT + "dragon_stele_pixel.png"))
	w.mat_dragon_stele.set_shader_parameter("stone_shade", true)
	w.mat_dragon_stele.set_shader_parameter("rough", 0.90)
	w.mat_dragon_stele.set_shader_parameter("spec", 0.07)
	w.mat_dragon_stele.set_shader_parameter("edge_ink", 0.20)
	w.mat_smithy_floor = ShaderMaterial.new()
	w.mat_smithy_floor.shader = sh_atlas
	w.mat_smithy_floor.set_shader_parameter("atlas", load(ROOT + "smithy_floor_pixel.png"))
	w.mat_smithy_floor.set_shader_parameter("rough", 0.92)
	w.mat_smithy_floor.set_shader_parameter("spec", 0.05)
	w.mat_smithy_floor.set_shader_parameter("edge_ink", 0.14)
	w.mat_step_granite = ShaderMaterial.new()
	w.mat_step_granite.shader = sh_atlas
	w.mat_step_granite.set_shader_parameter("atlas", load(ROOT + "step_granite_pixel.png"))
	w.mat_step_granite.set_shader_parameter("rough", 0.90)
	w.mat_step_granite.set_shader_parameter("spec", 0.06)
	w.mat_step_granite.set_shader_parameter("edge_ink", 0.22)
	w.mat_town_atlas = ShaderMaterial.new()
	w.mat_town_atlas.shader = sh_atlas
	w.mat_town_atlas.set_shader_parameter("atlas", load(ROOT + "town_shop_atlas.png"))
	w.mat_town_atlas.set_shader_parameter("rough", 0.84)
	w.mat_town_atlas.set_shader_parameter("spec", 0.10)
	w.mat_town_atlas.set_shader_parameter("edge_ink", 0.26)
	w.mat_town_atlas_emit = w.mat_town_atlas.duplicate() as ShaderMaterial
	w.mat_town_atlas_emit.set_shader_parameter("emissive_mode", true)
	w.mat_town_atlas_emit.set_shader_parameter("emit_strength", 2.05)
	w.mat_town_atlas_emit.set_shader_parameter("edge_ink", 0.14)
	w.mat_parapet_shrub = ShaderMaterial.new()
	w.mat_parapet_shrub.shader = load("res://shaders/pixel_shrub_sprig.gdshader")
	w.mat_parapet_shrub.set_shader_parameter("sprig", load(ROOT + "parapet_shrub_sprig.png"))
	w.mat_parapet_shrub.set_shader_parameter("tint", Color("d2ddc2"))
	w.mat_flora_atlas = ShaderMaterial.new()
	w.mat_flora_atlas.shader = load("res://shaders/pixel_shrub_sprig.gdshader")
	w.mat_flora_atlas.set_shader_parameter("sprig", load(ROOT + "flora_atlas_pixel.png"))
	w.mat_flora_atlas.set_shader_parameter("atlas_2x2", true)
	w.mat_flora_atlas.set_shader_parameter("tint", Color("f6f5ea"))
	w.mat_gold = _paint("wash", "ffbf56", 0.31, "gold")
	w.mat_gold.set_shader_parameter("metal", 0.45)
	w.mat_gold.set_shader_parameter("sheen", 0.36)
	w.mat_stall_indigo = _cloth("436c99", "e8c17d")
	w.mat_stall_flax = _cloth("ffdfad", "8b4636")
	w.mat_stall_binding = _cloth("ca8050", "ffe0a0")
	w.mat_stall_linen = _cloth("ebd4ac", "774531")
	w.mat_stall_terracotta = _cloth("c56443", "f6cd83")
	w.mat_stall_charcoal = _cloth("475465", "a99c79")
	w.mat_stall_ochre = _cloth("de9940", "fed897")
	w.mat_cloth_red = _cloth("bc4936", "ffe0a6")

	var fol_sh: Shader = load("res://shaders/pixel_foliage_cluster.gdshader")
	w.mat_maple_leaves = ShaderMaterial.new()
	w.mat_maple_leaves.shader = fol_sh
	w.mat_maple_leaves.set_shader_parameter("sprig", load(ROOT + "ws_atlas_maple.png"))
	w.mat_maple_leaves.set_shader_parameter("sprig_normal", load(ROOT + "ws_atlas_maple_normal.png"))
	w.mat_maple_leaves.set_shader_parameter("use_normal_map", true)
	w.mat_maple_leaves.set_shader_parameter("normal_strength", 0.72)
	w.mat_maple_leaves.set_shader_parameter("per_cluster_sway", true)
	w.mat_maple_leaves.set_shader_parameter("tint", Color("#f2e2d4"))
	w.mat_maple_leaves.set_shader_parameter("sway", 0.044)

	w.mat_pine_needles = ShaderMaterial.new()
	w.mat_pine_needles.shader = fol_sh
	w.mat_pine_needles.set_shader_parameter("sprig", load(ROOT + "ws_atlas_pine.png"))
	w.mat_pine_needles.set_shader_parameter("sprig_normal", load(ROOT + "ws_atlas_pine_normal.png"))
	w.mat_pine_needles.set_shader_parameter("use_normal_map", true)
	w.mat_pine_needles.set_shader_parameter("normal_strength", 0.70)
	w.mat_pine_needles.set_shader_parameter("per_cluster_sway", true)
	w.mat_pine_needles.set_shader_parameter("tint", Color("#ebf2e8"))
	w.mat_pine_needles.set_shader_parameter("sway", 0.026)

	w.mat_willow_leaves = ShaderMaterial.new()
	w.mat_willow_leaves.shader = fol_sh
	w.mat_willow_leaves.set_shader_parameter("sprig", load(ROOT + "ws_atlas_willow.png"))
	w.mat_willow_leaves.set_shader_parameter("sprig_normal", load(ROOT + "ws_atlas_willow_normal.png"))
	w.mat_willow_leaves.set_shader_parameter("use_normal_map", true)
	w.mat_willow_leaves.set_shader_parameter("normal_strength", 0.65)
	w.mat_willow_leaves.set_shader_parameter("per_cluster_sway", true)
	w.mat_willow_leaves.set_shader_parameter("tint", Color("#f0f6e6"))
	w.mat_willow_leaves.set_shader_parameter("sway", 0.056)
	w.mat_willow_leaves.set_shader_parameter("hanging_willow", true)

	# Only the green maple by the mill still uses this atlas.
	w.mat_mill_maple_leaves = ShaderMaterial.new()
	w.mat_mill_maple_leaves.shader = fol_sh
	w.mat_mill_maple_leaves.set_shader_parameter("sprig", load(ROOT + "ws_atlas_camphor.png"))
	w.mat_mill_maple_leaves.set_shader_parameter("sprig_normal", load(ROOT + "ws_atlas_camphor_normal.png"))
	w.mat_mill_maple_leaves.set_shader_parameter("use_normal_map", true)
	w.mat_mill_maple_leaves.set_shader_parameter("normal_strength", 0.72)
	w.mat_mill_maple_leaves.set_shader_parameter("per_cluster_sway", true)
	w.mat_mill_maple_leaves.set_shader_parameter("tint", Color("#eaf2e2"))
	w.mat_mill_maple_leaves.set_shader_parameter("sway", 0.028)

	w.mat_bamboo_leaves = ShaderMaterial.new()
	w.mat_bamboo_leaves.shader = fol_sh
	w.mat_bamboo_leaves.set_shader_parameter("sprig", load(ROOT + "ws_sprig_bamboo.png"))
	w.mat_bamboo_leaves.set_shader_parameter("tint", Color("#cadac0"))
	w.mat_bamboo_leaves.set_shader_parameter("sway", 0.034)

	w.mat_bamboo_culm = ShaderMaterial.new()
	w.mat_bamboo_culm.shader = sh_atlas
	w.mat_bamboo_culm.set_shader_parameter("atlas", load(ROOT + "ws_bamboo_culm.png"))
	w.mat_bamboo_culm.set_shader_parameter("tint", Color("#8ea66e"))
	w.mat_bamboo_culm.set_shader_parameter("rough", 0.86)
	w.mat_bamboo_culm.set_shader_parameter("spec", 0.08)
	w.mat_bamboo_culm.set_shader_parameter("edge_ink", 0.20)

	w.mat_pixel_water = ShaderMaterial.new()
	w.mat_pixel_water.shader = load("res://shaders/pixel_water.gdshader")
	w.mat_pixel_water.set_shader_parameter("water_ripples", load(ROOT + "ws_water_ripples_flow.png"))
	w.mat_pixel_water.set_shader_parameter("wheel_center", Vector2(16.25, 49.53))
	w.mat_pixel_water.set_shader_parameter("wheel_foam_active", 1.0)

	w.mat_meadow_tufts = ShaderMaterial.new()
	w.mat_meadow_tufts.shader = load("res://shaders/pixel_grass_tuft.gdshader")
	w.mat_meadow_tufts.set_shader_parameter("tuft_sheet", load(ROOT + "ws_grass_blades_flow.png"))

	w.mat_camphor_leaves = ShaderMaterial.new()
	w.mat_camphor_leaves.shader = load("res://shaders/qinglan_camphor_leaves.gdshader")
	w.mat_south_shrub = ShaderMaterial.new()
	w.mat_south_shrub.shader = load("res://shaders/pixel_solid_foliage.gdshader")
	w.mat_south_shrub.set_shader_parameter("pixel_size", 0.022)
	w.mat_south_shrub.set_shader_parameter("sway", 0.013)

	w.mat_grass_3d = _leaves(["254634","668443","a9b954"],Vector3(0,7,0),0.028,0.13)
	w.mat_fallen_maple = _leaves(["712937","bd4b25","e99938"],Vector3(1,0.6,0),0.0)

	# A narrow, warmer ceramic palette keeps the countertop distinct from the roof.
	w.mat_stall_celadon = _paint("wash", "c6eedb", 0.58, "glaze")
	w.mat_stall_jarclay = _paint("wash", "cd723f", 0.55, "glaze")
	w.mat_stall_darkclay = _paint("wash", "824233", 0.56, "glaze")
	w.mat_stall_wicker = _paint("weave", "c98849", 0.5, "wicker")
	w.mat_bamboo_steamer = _paint("weave", "edc474", 0.55, "wicker")
	var iron_mat := _paint("granite", "525d70", 0.55)
	iron_mat.set_shader_parameter("metal", 0.35)
	iron_mat.set_shader_parameter("sheen", 0.24)
	w.mat_stall_iron = iron_mat
	w.mat_stall_carrot.albedo_color = Color("da7129")
	w.mat_stall_bokchoy_g.albedo_color = Color("508541")
	w.mat_stall_bokchoy_l.albedo_color = Color("96b457")
	w.mat_stall_eggplant.albedo_color = Color("58345a")
	var win_px := ShaderMaterial.new()
	win_px.shader = load("res://shaders/pixel_window_paper.gdshader")
	w.mat_inn_window = win_px
	var lamp_px := ShaderMaterial.new()
	lamp_px.shader = load("res://shaders/pixel_lantern.gdshader")
	lamp_px.set_shader_parameter("emit_strength", 1.55)
	w.mat_lantern = lamp_px

# Projected in local metres on consolidated, pivot-preserving batches only.
func architecture_v2() -> Dictionary:
	var slots := {}
	var shader := preload("res://shaders/v2_architecture.gdshader")
	for row in [
		["roof_dark_tiles", 1, Vector3(1.06,1.08,1.05), 0.0, ["RoofRidge","PixelTileRoof","SlateRoofClean"]],
		["roof_dark_tiles", 2, Vector3.ONE, 0.0, ["RadialRoof"]],
		["aged_walnut_wood", 7, Vector3(1.08,1.10,1.10), 0.0, ["WarmTimber","DarkCedar","WeatheredPlank"]],
		["aged_walnut_wood", 7, Vector3(1.30,1.22,1.12), 0.0, ["InnJoinery","MillLogs"]],
		["aged_lime_plaster", 3, Vector3(.94,.98,1.04), 0.0, ["InnLime"]],
		["warm_lattice_window", 4, Vector3(1.0,.88,.62), 1.36, ["InnWindow"]],
		["hemp_awning", 5, Vector3(.80,.77,.72), 0.0, ["Stall_Flax"]],
		["hemp_awning", 0, Vector3(.66,.57,.49), 0.0, ["Stall_Binding","BurlapSack","Stall_Indigo","MillEndGrain"]],
		["hemp_awning", 6, Vector3(.18,.19,.21), 0.0, ["BambooAwning"]],
		["carved_bridge_stone", 10, Vector3(.94,.93,.87), 0.0, ["HillTread"]],
		["carved_bridge_stone", 9, Vector3(.87,.87,.84), 0.0, ["HillStone"]],
		["carved_bridge_stone", 11, Vector3(.70,.71,.64), 0.0, ["PierMossyStep"]],
		["carved_bridge_stone", 8, Vector3(1.20,1.16,1.09), 0.0, ["CarvedStone","BridgeLimestone","PixelStoneWall","StepGranite"]],
	]:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("tile", load("res://assets/textures/pixel/v2_%s.png" % row[0]))
		mat.set_shader_parameter("kind", row[1])
		mat.set_shader_parameter("tint", row[2])
		mat.set_shader_parameter("emission", row[3])
		for slot in row[4]:
			slots["Mat_" + slot] = mat
	for silk in [false,true]:
		var lamp := ShaderMaterial.new()
		lamp.shader = preload("res://shaders/pixel_lantern.gdshader")
		lamp.set_shader_parameter("paper_tint", Vector3(1,.068,.04) if silk else Vector3(1,.62,.32))
		lamp.set_shader_parameter("emit_strength", 1.08 if silk else .92)
		slots["Mat_InnSilk" if silk else "Mat_LanternPaper"] = lamp
	# 青岚镇模块共用西坡民居定色，材质名与旧版地图隔离。
	const WEST := preload("res://scripts/west_cottage_colors.gd").FINISHES
	for slot in WEST:
		var row: Array = WEST[slot]
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/west_cottage.gdshader")
		if row[0] != "":
			mat.set_shader_parameter("grain", load(ROOT + row[0]))
		mat.set_shader_parameter("glow", row[1])
		var tones := PackedVector4Array(row[2])
		mat.set_shader_parameter("tone_count", tones.size())
		tones.resize(7)
		mat.set_shader_parameter("tones", tones)
		slots[slot] = mat
	return slots

func qinglan_foliage(species: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/qinglan_foliage.gdshader")
	mat.set_shader_parameter("species", species)
	mat.set_shader_parameter("paint", load(ROOT + ("ws_atlas_willow.png" if species == 0 else "v2_meadow_turf.png")))
	return mat
