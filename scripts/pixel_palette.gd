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
	w.mat_terrain_splat.set_shader_parameter("clearing_mask", load(ROOT + "clearing_mask.png"))
	w.mat_terrain_splat.set_shader_parameter("market_paving", load(ROOT + "market_paving.png"))
	# Authentic Wandering-Sword weathered flagstones (Taiji plaza / viewing platform) & imperial temple slabs (Pavilion deck)!
	w.mat_pavers = _paint("ws_plaza_flagstone", "f7f4ec", 0.38, "paving")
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
	w.mat_bark_pine = _paint("bark", "d8e3df", 0.30, "bark")
	w.mat_bark_maple = _paint("bark", "dbbdba", 0.34, "bark")
	w.mat_bark_willow = _paint("bark", "cedbb3", 0.29, "bark")
	w.mat_bark_camphor = _paint("bark", "e2dbc5", 0.24, "bark")

	w.mat_cedar = _paint("aged_fir", "b2a59c", 0.43, "timber")
	w.mat_inn_wood = _paint("aged_fir", "d8c4ae", 0.56, "timber")
	w.mat_inn_lime = _paint("lime_plaster", "dccfc0", 0.32, "plaster")
	w.mat_vermilion = _paint("aged_fir", "cc4832", 0.45, "timber")
	w.mat_vermilion.set_shader_parameter("lacquer", true)
	w.mat_roof_tile = _paint("pavilion_jade_tiles", "ecf7f2", 0.62, "radial_roof")
	w.mat_roof_ridge = _paint("tile", "d8e6f5", 0.40, "roof")
	w.mat_pavilion_ridge = _paint("stone_masonry_wall", "4b615f", 0.55)
	w.mat_inn_roof = ShaderMaterial.new()
	w.mat_inn_roof.shader = load("res://shaders/inn_pan_tiles.gdshader")
	w.mat_inn_roof.set_shader_parameter("tiles", load(ROOT + "inn_pan_tiles.png"))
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
	w.mat_parapet_shrub.set_shader_parameter("tint", Color("f4f8e2"))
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

	var tree_sh: Shader = load("res://shaders/pixel_tree_sprite.gdshader")
	w.mat_maple_leaves = ShaderMaterial.new()
	w.mat_maple_leaves.shader = tree_sh
	w.mat_maple_leaves.set_shader_parameter("sprite_tex", load(ROOT + "tree_maple_pixel.png"))
	w.mat_maple_leaves.set_shader_parameter("tint", Color("fff4ea"))
	w.mat_maple_leaves.set_shader_parameter("sway", 0.048)
	w.mat_maple_leaves.set_shader_parameter("canopy_center_y", 3.6)

	w.mat_pine_needles = ShaderMaterial.new()
	w.mat_pine_needles.shader = tree_sh
	w.mat_pine_needles.set_shader_parameter("sprite_tex", load(ROOT + "tree_pine_pixel.png"))
	w.mat_pine_needles.set_shader_parameter("tint", Color("f2f7ec"))
	w.mat_pine_needles.set_shader_parameter("sway", 0.028)
	w.mat_pine_needles.set_shader_parameter("canopy_center_y", 3.5)

	w.mat_willow_leaves = ShaderMaterial.new()
	w.mat_willow_leaves.shader = tree_sh
	w.mat_willow_leaves.set_shader_parameter("sprite_tex", load(ROOT + "tree_willow_pixel.png"))
	w.mat_willow_leaves.set_shader_parameter("tint", Color("f5f8e6"))
	w.mat_willow_leaves.set_shader_parameter("sway", 0.056)
	w.mat_willow_leaves.set_shader_parameter("canopy_center_y", 3.3)

	w.mat_camphor_leaves = _leaves(["143a40","39714a","97b151"],Vector3(0,1,0),0.022)
	w.mat_camphor_leaves.set_shader_parameter("camphor",true)
	w.mat_camphor_leaves.set_shader_parameter("sprig",load("res://assets/textures/foliage/camphor_sprig_albedo.png"))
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
	w.mat_inn_window.emission_energy_multiplier = 0.65
	var lamp_px := ShaderMaterial.new()
	lamp_px.shader = load("res://shaders/pixel_lantern.gdshader")
	lamp_px.set_shader_parameter("emit_strength", 1.55)
	w.mat_lantern = lamp_px
