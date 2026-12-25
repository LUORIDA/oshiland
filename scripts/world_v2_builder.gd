@tool
extends XianxiaWorldBuilder
class_name XianxiaWorldV2Builder

# 《欧世兰德传奇 2.0》 Native Godot Terrain3D + Live MCP Editable World Controller
# Attached directly to `res://scenes/world_v2.tscn`:
#   - Terrain is a REAL, Godot-Editor-sculptable & texture-paintable `Terrain3D` node (0.5m precision!)
#     stored natively in `res://assets/terrain_v2/` using 4 Nano Banana 3 decomposed seamless 16-bit textures:
#       Slot 0 = Meadow Grass (`tex_0_meadow`)
#       Slot 1 = Weathered Cobblestone Plaza (`tex_1_cobble`)
#       Slot 2 = Stratified Mountain Cliff Rock (`tex_2_cliff`)
#       Slot 3 = Warm Ochre Country Dirt Trail (`tex_3_dirt`)
#   - All stone decks, balustrades, cobble walls, staircases, granite crags, buildings, bridge,
#     waterwheel mill, ferry pier, boat, roadside pavilion, hero trees & volumetric shrubs live as
#     individual editable Godot nodes inside `scenes/world_v2.tscn`!
#   - ZERO giant Blender terrain GLBs, ZERO 2D cardboard grass tufts, ZERO legacy chibi NPCs!

var terrain_3d: Terrain3D

@export_tool_button("刷新编辑器像素材质预览") var refresh_editor_materials: Callable = _editor_preview_refresh

func _ready() -> void:
	if Engine.is_editor_hint():
		call_deferred("_editor_preview_refresh")

func _editor_preview_refresh() -> void:
	if not is_inside_tree():
		return
	terrain_3d = get_node_or_null("Terrain3D") as Terrain3D
	if terrain_3d != null and terrain_3d.material != null:
		terrain_3d.material.shader_override_enabled = true
	mcp_apply_editor_materials()
	_lay_market_pavers()
	# Refresh any Path3D curved staircases right inside the editor viewport!
	for n in find_children("*", "CurvedStoneStairs", true, false):
		(n as CurvedStoneStairs).rebuild(false)

func build_world() -> void:
	name = "XianxiaWorldV2"
	_load_3d_assets()
	_init_materials()
	_install_v2_decomposed_materials()
	_build_silky_cloud_sea()

	# 1. Bind native Terrain3D (built-in GPU clipmap + C++ heightfield collision!)
	terrain_3d = get_node_or_null("Terrain3D") as Terrain3D
	if terrain_3d != null:
		# 先清出运行时通道，再建立高度场碰撞。
		terrain_3d.collision_mode = 0
		_build_v2_smooth_stair_ramps()
		terrain_3d.collision_mode = 3
		terrain_3d.collision_layer = 1
		terrain_3d.collision_mask = 1
		if terrain_3d.material != null:
			terrain_3d.material.shader_override_enabled = true

	# 2. Apply HD-2D shaders + SOLID trimesh collisions on modular architectural masonry, crags & water
	var g_base := get_node_or_null("BaseGround")
	var g_cliffs := get_node_or_null("SteppedCliffTerraces")
	var g_stone := get_node_or_null("StoneTerracesAndStairs")
	if g_base != null:
		_apply_pbr_overrides(g_base, true)
	if g_cliffs != null:
		_apply_pbr_overrides(g_cliffs, true)
	if g_stone != null:
		_apply_pbr_overrides(g_stone, true)

	# Index stone decks & crags (Terrain3D heights are sampled directly via `terrain_3d.data.get_height`!)
	_index_ground_meshes(g_stone)

	_lay_market_pavers()

	# 4. Bind materials, colliders, signboards, lights, cutaway & live animations on all authored landmarks!
	_bind_v2_peak_landmarks()
	_bind_v2_trees_and_shrubs()
	_bind_v2_qinglan_town()
	_bind_v2_valley_landmarks()
	_dress_qinglan_banks()
	_build_atmosphere_particles()

	_ground_tri_buckets.clear()
	print("GROUND_SNAP_SUMMARY grounded=%d/%d" % [_ground_snap_hits, _ground_snap_total])

func _sample_ground_point(gx: float, gz: float, hint_y: float) -> Dictionary:
	# Prefer exact stone deck mesh if directly over a stone terrace/plaza; otherwise sample native Terrain3D C++ height!
	var mesh_res := super._sample_ground_point(gx, gz, hint_y)
	if terrain_3d != null and terrain_3d.data != null:
		var ty: float = terrain_3d.data.get_height(Vector3(gx, 0.0, gz))
		if not is_nan(ty):
			var tn: Vector3 = terrain_3d.data.get_normal(Vector3(gx, 0.0, gz))
			if not mesh_res["hit"] or ty > float(mesh_res["y"]) + 0.05:
				return {"hit": true, "y": ty, "normal": tn if tn.length_squared() > 0.01 else Vector3.UP}
	return mesh_res

var _architecture: Dictionary
var _willow_sprays: ShaderMaterial
var _binding_buildings := false

func _apply_pbr_overrides(root: Node, add_collision: bool) -> void:
	_binding_buildings = root.name in [&"QinglanTown", &"ValleyLandmarks"] or root.get_parent() in [
		get_node_or_null("QinglanTown"), get_node_or_null("ValleyLandmarks")]
	super._apply_pbr_overrides(root, add_collision)
	_binding_buildings = false

func _resolve_material(mname: String, mesh_name: String) -> Material:
	if mesh_name.begins_with("Kit_") and mname == "Mat_CarvedStone":
		return _architecture["Mat_HillStone"]
	if mesh_name == "MtnStairV2_Step_Treads":
		return _architecture["Mat_HillTread"]
	if mesh_name == "SouthTerrace_CobbleWall_SOLID":
		return _architecture["Mat_HillStone"]
	if mname == "Mat_WillowSprays":
		return _willow_sprays
	if _binding_buildings:
		# 编辑器从街区根节点预览，客栈的外墙也需要匹配同一套色阶。
		var slot := mname.trim_prefix("Cut_").get_slice(".", 0)
		if slot == "Mat_PlanterLeaf":
			return mat_stall_bokchoy_g
		if mesh_name == "market_inn_LanternPaper":
			slot = "Mat_InnSilk"
		if mesh_name == "Pav_CharcoalTiledRoof":
			slot = "Mat_RadialRoof"
		if slot.begins_with("Mat_West_Stone") and (mesh_name.ends_with("_PixelStoneWall")
				or mesh_name in ["market_woodshed_CarvedStone", "market_courtyard_wall_CarvedStone", "HillExterior", "AnnexExterior"]):
			var base := _architecture[slot] as ShaderMaterial
			var finish := base.duplicate() as ShaderMaterial
			finish.set_shader_parameter("wall_foot", true)
			return finish
		if _architecture.has(slot):
			return _architecture[slot]
	return super._resolve_material(mname, mesh_name)

func _install_v2_decomposed_materials() -> void:
	var palette := preload("res://scripts/pixel_palette.gd").new()
	_architecture = palette.architecture_v2()
	var willow_finish := preload("res://scripts/willow_finish.gd")
	_willow_sprays = willow_finish.create(true)
	mat_bark_willow = willow_finish.create(false)
	mat_inn_roof = _architecture["Mat_West_PixelTileRoof"]
	const ROOT := "res://assets/textures/pixel/"
	var tex_meadow: Texture2D = load(ROOT + "v2_meadow_turf.png")
	var tex_cobble: Texture2D = load(ROOT + "v2_cobble_plaza.png")
	var tex_cliff:  Texture2D = load(ROOT + "v2_cliff_stone.png")
	var tex_dirt:   Texture2D = load(ROOT + "v2_dirt_trail.png")

	mat_terrain_splat = ShaderMaterial.new()
	mat_terrain_splat.shader = load("res://shaders/pixel_world_v2.gdshader")
	mat_terrain_splat.set_shader_parameter("south_meadow", tex_meadow)
	mat_terrain_splat.set_shader_parameter("south_earth",  tex_dirt)
	mat_terrain_splat.set_shader_parameter("granite",      tex_cliff)
	mat_terrain_splat.set_shader_parameter("plaza_stone",  tex_cobble)

	if mat_granite_facet != null:
		mat_granite_facet.set_shader_parameter("granite_tex", tex_cliff)
		mat_granite_facet.set_shader_parameter("moss_tex", tex_meadow)
		mat_granite_facet.set_shader_parameter("tex_scale", 4.40)
		mat_granite_facet.set_shader_parameter("moss_amount", 0.49)
		mat_granite_facet.set_shader_parameter("stone_tint", Color(.80, .76, .65))

	if mat_retaining_wall != null:
		mat_retaining_wall.set_shader_parameter("atlas", tex_cobble)
		mat_retaining_wall.set_shader_parameter("tint", Color("#d6d4cc"))
		mat_retaining_wall.set_shader_parameter("retaining_moss", true)
		mat_retaining_wall.set_shader_parameter("edge_ink", 0.22)

	if mat_pixel_water != null:
		var wheel := get_node("ValleyLandmarks/V2EastWaterwheelMill/RotatingWaterwheel") as Node3D
		var center := wheel.global_position
		mat_pixel_water.set_shader_parameter("wheel_center", Vector2(center.x, center.z))
		mat_pixel_water.set_shader_parameter("wheel_foam_active", 1.0)

func _build_v2_smooth_stair_ramps() -> void:
	var changed := false
	for child in $StoneTerracesAndStairs.get_children():
		var stair := child as Node3D
		var strip := PackedVector3Array()
		if stair is CurvedStoneStairs:
			strip = stair.global_transform * stair.walk_strip()
		elif stair.scene_file_path in ["res://assets/models/kit/kit_stone_stairs_6.glb",
				"res://assets/models/kit/kit_stone_stairs_15.glb"]:
			var long_run := stair.scene_file_path.ends_with("_15.glb")
			var steps := 15 if long_run else 6
			var half := 1.70 if long_run else 1.90
			var run := 5.60 if long_run else 3.20
			var drop := 3.55 if long_run else 1.35
			var run_per := run / float(steps)
			var rise_per := drop / float(steps)
			var bot_z := run + 0.03
			var bot_y := -drop + rise_per * 0.62 + 0.015
			var lead_z := bot_z + minf(run_per * 0.48, 0.22)
			var top_row := PackedVector3Array()
			for x in [-half, half]:
				var start := maxf(0.34, run_per * 0.72)
				if stair.name == &"Stairs_GateToPlaza":
					# 斜接镇门平台，两侧分别按平台前沿收坡。
					var deck := $StoneTerracesAndStairs/NWGate_Terrace as Node3D
					var edge := deck.to_global(Vector3(0, 0, 0.5))
					start = maxf(start, (edge.z + 0.08 - stair.to_global(Vector3(x, 0, 0)).z) / stair.global_basis.z.z)
				top_row.append(Vector3(x, 0.015, start))
			strip = PackedVector3Array([
				Vector3(-half, 0.015, -0.48), Vector3(half, 0.015, -0.48),
				top_row[0], top_row[1],
				Vector3(-half, bot_y, bot_z), Vector3(half, bot_y, bot_z),
				Vector3(-half, -drop + 0.015, lead_z), Vector3(half, -drop + 0.015, lead_z),
				Vector3(-half, -drop + 0.015, run + 0.58), Vector3(half, -drop + 0.015, run + 0.58),
			])
			strip = stair.global_transform * strip
			CurvedStoneStairs.add_walk_surface(self, global_transform.affine_inverse() * strip)
		else:
			continue
		for k in range(0, strip.size() - 2, 2):
			changed = _clear_stair_triangle(strip[k], strip[k+1], strip[k+3]) or changed
			changed = _clear_stair_triangle(strip[k], strip[k+3], strip[k+2]) or changed
	if changed:
		terrain_3d.data.update_maps(Terrain3DRegion.TYPE_HEIGHT, true, false)

# 只压低坡面内突出的网格点，不写回手刷地形文件。
func _clear_stair_triangle(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var spacing := terrain_3d.vertex_spacing
	var low := a.min(b).min(c) / spacing
	var high := a.max(b).max(c) / spacing
	var plane := Plane(a, b, c)
	if absf(plane.normal.y) < 0.01:
		return false
	var polygon := PackedVector2Array([Vector2(a.x,a.z), Vector2(b.x,b.z), Vector2(c.x,c.z)])
	var changed := false
	for x in range(ceili(low.x), floori(high.x) + 1):
		for z in range(ceili(low.z), floori(high.z) + 1):
			var p := Vector3(x * spacing, 0, z * spacing)
			if not Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), polygon):
				continue
			var limit := -plane.distance_to(p) / plane.normal.y - (0.015 if absf(plane.normal.y) > 0.999 else 0.09)
			if terrain_3d.data.get_height(p) > limit:
				terrain_3d.data.set_height(p, limit)
				changed = true
	return changed

func _bind_v2_peak_landmarks() -> void:
	var pav_inst := get_node_or_null("PeakLandmarks/AskingTheDaoPavilion") as Node3D
	if pav_inst != null:
		_apply_pbr_overrides(pav_inst, true)
		# 亭口四级石阶与亭内地板共用连续入口，点序沿局部 +Z，坡面贴合各级踏步外沿。
		var entry := PackedVector3Array()
		for center in [Vector3(0, 0.95, 2.55), Vector3(0, 0.95, 3.34), Vector3(0, 0.16, 4.46), Vector3(0, 0.015, 4.66)]:
			entry.append(center - Vector3.RIGHT * 0.95)
			entry.append(center + Vector3.RIGHT * 0.95)
		CurvedStoneStairs.add_walk_surface(self, global_transform.affine_inverse() * pav_inst.global_transform * entry)
		var pav_lantern_fill := OmniLight3D.new()
		pav_lantern_fill.light_color = Color(1.0, 0.72, 0.34)
		pav_lantern_fill.light_energy = 1.65
		pav_lantern_fill.omni_range = 9.5
		pav_lantern_fill.shadow_enabled = false
		pav_lantern_fill.position = pav_inst.position + Vector3(0.0, 3.15, 0.0)
		add_child(pav_lantern_fill)

		var front_lantern := OmniLight3D.new()
		front_lantern.light_color = Color(1.0, 0.68, 0.30)
		front_lantern.light_energy = 1.45
		front_lantern.omni_range = 9.0
		front_lantern.shadow_enabled = false
		front_lantern.position = pav_inst.to_global(Vector3(0.0, 3.3, 4.2))
		add_child(front_lantern)

	var stele := get_node_or_null("PeakLandmarks/PeakDragonStele") as Node3D
	if stele != null:
		_apply_pbr_overrides(stele, false)
		stele.add_to_group("martial_hall_portal")
		var sb := StaticBody3D.new()
		sb.name = "DragonSteleCollider"
		stele.add_child(sb)
		_inn_box(sb, Vector3(0.0, 1.45, 0.0), Vector3(1.18, 2.90, 0.72))

func set_terrain_collision_enabled(enabled: bool) -> void:
	if terrain_3d == null:
		terrain_3d = get_node_or_null("Terrain3D") as Terrain3D
	if terrain_3d == null:
		return
	terrain_3d.collision_mode = 3 if enabled else 0
	terrain_3d.collision_layer = 1 if enabled else 0
	terrain_3d.collision_mask = 1 if enabled else 0

func _bind_box_collider(node: Node3D, body_name: String, boxes: Array) -> void:
	if node == null:
		return
	var sb := StaticBody3D.new()
	sb.name = body_name
	node.add_child(sb)
	for b in boxes:
		_inn_box(sb, b[0], b[1])

func _bind_v2_qinglan_town() -> void:
	var g_town := get_node_or_null("QinglanTown")
	if g_town == null:
		return
	for ch in g_town.get_children():
		_apply_pbr_overrides(ch, false)

	var arch_inst := g_town.get_node_or_null("MarketArchway") as Node3D
	if arch_inst != null:
		_mount_pixel_signboard(arch_inst, "res://assets/textures/pixel/sign_town_gate.png", Vector3(0.0, 3.16, 0.118), Vector2(1.30, 0.40), false)
		_bind_box_collider(arch_inst, "ArchwayPillars", [
			[Vector3(-1.95, 1.85, 0.0), Vector3(0.54, 3.70, 0.60)],
			[Vector3( 1.95, 1.85, 0.0), Vector3(0.54, 3.70, 0.60)],
		])
		for lx in [-1.42, 1.42]:
			var al := OmniLight3D.new()
			al.light_color = Color(1.0, 0.72, 0.34)
			al.light_energy = 1.65
			al.omni_range = 5.4
			al.shadow_enabled = false
			al.position = Vector3(lx, 2.58, 0.0)
			arch_inst.add_child(al)

	var notice := g_town.get_node_or_null("TownNoticeBoard") as Node3D
	_bind_box_collider(notice, "NoticeCollider", [[Vector3(0.0, 1.12, 0.0), Vector3(1.66, 2.25, 0.68)]])

	market_inn = g_town.get_node_or_null("MarketInn") as Node3D
	if market_inn != null:
		var shell := StaticBody3D.new()
		shell.name = "InnWalls"
		market_inn.add_child(shell)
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
		var inn_entry := PackedVector3Array()
		for center in [Vector3(0.0, 0.365, 2.38), Vector3(0.0, 0.365, 2.74), Vector3(0.0, 0.13, 3.20), Vector3(0.0, -0.01, 3.38)]:
			inn_entry.append(center - Vector3.RIGHT * 1.23)
			inn_entry.append(center + Vector3.RIGHT * 1.23)
		CurvedStoneStairs.add_walk_surface(market_inn, inn_entry)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.71, 0.32)
		light.light_energy = 1.95
		light.omni_range = 4.6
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

	var smith_inst := g_town.get_node_or_null("ShopBlacksmith") as Node3D
	if smith_inst != null:
		_bind_box_collider(smith_inst, "BlacksmithCol", [
			[Vector3(0.0, 1.80, 0.0), Vector3(5.40, 3.60, 3.82)],
			[Vector3(0.0, 0.175, 2.13), Vector3(4.62, 0.35, 0.46)]])
		_mount_pixel_signboard(smith_inst, "res://assets/textures/pixel/sign_blacksmith.png", Vector3(0.0, 2.34, 2.32), Vector2(1.56, 0.42), false, false)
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

	var gen_inst := g_town.get_node_or_null("ShopGeneral") as Node3D
	if gen_inst != null:
		_bind_box_collider(gen_inst, "GeneralCol", [
			[Vector3(0.0, 1.75, 0.0), Vector3(5.0, 3.50, 3.82)],
			[Vector3(0.0, 0.085, 2.04), Vector3(3.54, 0.17, 0.28)]])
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

	# 两栋民居的开间顺序不同，台阶跟随各自的入口，门前留出交互位置。
	for house_name in ["TownWestHillCottage", "TownEastInnAnnex"]:
		var house := g_town.get_node_or_null(house_name) as Node3D
		if house == null:
			continue
		var boxes := [[Vector3(0, 1.8, 0), Vector3(5.29, 3.60, 3.72)]]
		var entry := house.get_node_or_null("EntryAnchor") as Node3D
		if entry != null:
			# 两级门阶的高度分别为 0.264 和 0.53 米。坡脚埋入地面，门前留水平站位。
			var strip := PackedVector3Array()
			for point in [Vector2(1.84, .54), Vector2(2.21, .54), Vector2(2.94, -.065)]:
				var center := Vector3(entry.position.x, point.y, point.x)
				strip.append(center - Vector3.RIGHT * .81)
				strip.append(center + Vector3.RIGHT * .81)
			CurvedStoneStairs.add_walk_surface(house, strip)
		_bind_box_collider(house, "CottageCol" if house_name == "TownWestHillCottage" else "AnnexCol", boxes)
	_bind_box_collider(g_town.get_node_or_null("MarketWoodshed") as Node3D, "ShedCol", [
		[Vector3(0, 1.16, .035), Vector3(2.44, 2.32, 1.49)]])
	_bind_box_collider(g_town.get_node_or_null("TownInnWestGardenWall") as Node3D, "WallCol", [
		[Vector3(0, 1.1, 0), Vector3(3.76, 2.2, .52)],
		[Vector3(-1.24, .27, .35), Vector3(.46, .54, .46)]])

	var prod_inst := g_town.get_node_or_null("ProduceStall") as Node3D
	var tea_inst  := g_town.get_node_or_null("TeaStall") as Node3D
	for stall in [prod_inst, tea_inst]:
		if stall != null:
			_bind_box_collider(stall, "StallCollider", [[Vector3(0.0, 1.15, 0.0), Vector3(3.15, 2.30, 2.15)]])
			var sl := OmniLight3D.new()
			sl.light_color = Color(1.0, 0.72, 0.34)
			sl.light_energy = .94
			sl.omni_range = 4.8
			sl.shadow_enabled = false
			sl.position = Vector3(0.0, 1.60, 0.75)
			stall.add_child(sl)

	_bind_box_collider(g_town.get_node_or_null("TownTeaTableE") as Node3D, "TableCol", [[Vector3(0.0, 0.39, 0.0), Vector3(1.78, 0.78, 0.94)]])
	_bind_box_collider(g_town.get_node_or_null("TownHandcartW") as Node3D, "CartCol",  [[Vector3(0.0, 0.41, 0.0), Vector3(1.82, 0.82, 1.02)]])

	var poles: Array[Node3D] = []
	for pnm in ["V2LanternPost_W", "V2LanternPost_SW", "V2LanternPost_E", "V2LanternPost_SE"]:
		var lp := g_town.get_node_or_null(pnm) as Node3D
		if lp != null:
			poles.append(lp)
			_bind_box_collider(lp, "LanternPostCol", [[Vector3(0.0, 1.35, 0.0), Vector3(0.36, 2.70, 0.36)]])
			var pl := OmniLight3D.new()
			pl.light_color = Color(1.0, 0.72, 0.34)
			pl.light_energy = 1.60
			pl.omni_range = 5.2
			pl.shadow_enabled = false
			pl.position = Vector3(0.0, 2.85, 0.55)
			lp.add_child(pl)

	var camphor_inst := get_node_or_null("HeroTrees/CenturyCamphor") as Node3D
	_build_market_overhead_garlands(arch_inst, camphor_inst, poles)
	_build_market_life_particles(tea_inst, prod_inst, smith_inst)
	_build_camphor_leaves_and_chimney_smoke(camphor_inst, smith_inst)

func _bind_v2_valley_landmarks() -> void:
	var g_val := get_node_or_null("ValleyLandmarks")
	if g_val == null:
		return
	for ch in g_val.get_children():
		_apply_pbr_overrides(ch, false)

	var bridge_inst := g_val.get_node_or_null("V2AngledArchBridge") as Node3D
	if bridge_inst != null:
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
		_add_stair_ramp("Ramp_V2BridgeN_Low",  bridge_inst.to_global(Vector3(0, 0.00, -5.45)), bridge_inst.to_global(Vector3(0, 0.60, -3.20)), 3.85, 0.26)
		_add_stair_ramp("Ramp_V2BridgeN_High", bridge_inst.to_global(Vector3(0, 0.60, -3.20)), bridge_inst.to_global(Vector3(0, 1.20, -1.25)), 3.85, 0.26)
		_add_stair_ramp("Ramp_V2BridgeS_High", bridge_inst.to_global(Vector3(0, 0.60,  3.20)), bridge_inst.to_global(Vector3(0, 1.20,  1.25)), 3.85, 0.26)
		_add_stair_ramp("Ramp_V2BridgeS_Low",  bridge_inst.to_global(Vector3(0, 0.00,  5.45)), bridge_inst.to_global(Vector3(0, 0.60,  3.20)), 3.85, 0.26)
		_bind_box_collider(bridge_inst, "V2BridgeCollider", [
			[Vector3( 0.00, 1.08, 0.0), Vector3(3.88, 0.24,  2.66)],
			[Vector3(-2.06, 1.48, 0.0), Vector3(0.42, 2.50, 10.80)],
			[Vector3( 2.06, 1.48, 0.0), Vector3(0.42, 2.50, 10.80)],
		])

	_bind_box_collider(g_val.get_node("MillGardenHurdle") as Node3D, "HurdleCollider", [
		[Vector3(0,.32,0),Vector3(3.20,.87,.15)]])
	var mill_inst := g_val.get_node_or_null("V2EastWaterwheelMill") as Node3D
	if mill_inst != null:
		_bind_box_collider(mill_inst, "WaterwheelMillCollider", [
			[Vector3(0.86, 2.15, 0.0), Vector3(5.12, 4.80, 3.58)],
			[Vector3(-2.65, 1.10, 0.0), Vector3(1.90, 2.60, 2.96)],
			[Vector3(4.40, 1.10, 0.0), Vector3(1.96, 2.60, 3.22)],
			[Vector3(0.54, -0.22, 2.48), Vector3(3.92, 3.92, 0.86)],
		])
		var ml := OmniLight3D.new()
		ml.light_color = Color(1.0, 0.76, 0.42)
		ml.light_energy = 1.35
		ml.omni_range = 5.2
		ml.shadow_enabled = false
		ml.position = Vector3(-3.10, 1.75, 0.90)
		mill_inst.add_child(ml)
		_south_waterwheel = mill_inst.get_node_or_null("RotatingWaterwheel") as Node3D

	var pier_inst := g_val.get_node_or_null("V2WestFerryPier") as Node3D
	if pier_inst != null:
		var pier_steps := PackedVector3Array()
		for center in [Vector3(0.0, 1.46, -5.92), Vector3(0.0, 1.44, -5.30), Vector3(0.0, 0.22, -2.84), Vector3(0.0, 0.06, -2.62)]:
			pier_steps.append(center - Vector3.RIGHT * 1.12)
			pier_steps.append(center + Vector3.RIGHT * 1.12)
		CurvedStoneStairs.add_walk_surface(pier_inst, pier_steps)
		_bind_box_collider(pier_inst, "FerryPierCollider", [
			[Vector3(-1.68,.38,-1.42),Vector3(.18,.8,2.6)],
			[Vector3(1.68,.38,-1.42),Vector3(.18,.8,2.6)],
			[Vector3( 0.00, -0.08,  0.00), Vector3(3.64, 0.28, 5.75)],
			[Vector3(-1.36,  1.20, 1.35), Vector3(0.45, 2.50, 0.45)],
			[Vector3(-2.58, -0.08, 1.88), Vector3(1.52, 0.28, 1.94)],
		])
		var dl := OmniLight3D.new()
		dl.light_color = Color(1.0, 0.74, 0.34)
		dl.light_energy = 1.95
		dl.omni_range = 6.2
		dl.shadow_enabled = false
		dl.position = Vector3(-.65, 2.13, 1.35)
		pier_inst.add_child(dl)

	_south_boat = g_val.get_node_or_null("BlackAwningBoat") as Node3D
	if _south_boat != null:
		_south_boat_base_y = _south_boat.position.y

	var pav_inst := g_val.get_node_or_null("V2RoadsidePavilion") as Node3D
	if pav_inst != null:
		var boxes := [
			[Vector3(0, 0.62, 0.05), Vector3(1.02, 0.66, 0.70)],
		]
		var body := StaticBody3D.new()
		body.name = "OctagonalRails"
		pav_inst.add_child(body)
		var deck := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for i in range(8):
			var angle := i * PI / 4.0
			var dir := Vector3(cos(angle), 0, sin(angle))
			var post_angle := angle + PI / 8.0
			for y in [.02, .34]:
				points.append(Vector3(cos(post_angle)*2.11, y, sin(post_angle)*2.11))
			boxes.append([Vector3(cos(post_angle)*1.764, 1.55, sin(post_angle)*1.764), Vector3(.28,2.40,.28)])
			if i == 4:
				continue
			var rail := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(.35,.90,1.35)
			rail.shape = shape
			rail.position = dir * 1.62 + Vector3.UP * .77
			rail.rotation.y = -angle
			body.add_child(rail)
		hull.points = points
		deck.shape = hull
		body.add_child(deck)
		_bind_box_collider(pav_inst, "RoadsidePavilionCollider", boxes)
		var pl := OmniLight3D.new()
		pl.light_color = Color(1.0, 0.76, 0.34)
		pl.light_energy = 2.65
		pl.omni_range = 6.2
		pl.shadow_enabled = false
		pl.position = Vector3(-1.74, 1.44, 0.82)
		pav_inst.add_child(pl)
		_add_stair_ramp(
			"Ramp_V2RoadsidePav",
			pav_inst.to_global(Vector3(-2.85, 0.0, 0.0)),
			pav_inst.to_global(Vector3(-1.82, 0.34, 0.0)),
			1.90, 0.20
		)

	_bind_box_collider(g_val.get_node_or_null("V2WaymarkerStele") as Node3D, "WaymarkerCollider", [
		[Vector3(0.0, 0.85, 0.0), Vector3(1.12, 1.72, 0.72)],
	])

	var river_col := StaticBody3D.new()
	river_col.name = "V2JadeStreamBlockers"
	g_val.add_child(river_col)
	var blocker_segs := [
		[Vector3(-22.0, -7.75, 51.0), Vector3(18.0, 2.2, 8.2), -14.0],
		[Vector3( -4.2, -7.75, 44.5), Vector3( 6.8, 2.2, 7.6), -16.0],
		[Vector3( 12.2, -7.75, 39.8), Vector3( 9.5, 2.2, 7.2), -18.0],
		[Vector3( 26.0, -7.75, 36.2), Vector3(18.0, 2.2, 7.4), -18.0],
	]
	for bs in blocker_segs:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = bs[1]
		cs.shape = bx
		cs.position = bs[0]
		cs.rotation.y = deg_to_rad(float(bs[2]))
		river_col.add_child(cs)

# Low ground cover follows the native terrain paint, including edits to road margins.
# 以店铺本地坐标布置侧沟和墙脚。沟长 1.2 米，转角处接碎石，门前不设沟。
func _dress_shop_edges(batches: Array) -> void:
	for shop in [$QinglanTown/ShopBlacksmith, $QinglanTown/ShopGeneral, $QinglanTown/MarketWoodshed]:
		var building := shop as Node3D
		var shed := building.name == &"MarketWoodshed"
		var half_width := 1.22 if shed else (2.71 if building.name == &"ShopBlacksmith" else 2.51)
		for side: float in [-1.0, 1.0]:
			var axis := Basis(Vector3.UP, side * PI * 0.5)
			var x := side * (half_width + 0.23)
			var channels := 1 if shed else 2
			for j in range(channels):
				var z := 0.0 if shed else -0.48 + j * 1.2
				batches[8].append(building.transform * Transform3D(axis, Vector3(x, 0, z)))
			var corner := 0.96 if shed else 1.74
			var base := Vector3(x, 0, corner)
			batches[9].append(building.transform * Transform3D(axis * 0.72, base))
			batches[6].append(building.transform * Transform3D(axis * 0.83, base + Vector3(side * 0.09, 0.01, -0.18)))
			if not shed:
				batches[10].append(building.transform * Transform3D(axis, Vector3(x, 0, -1.41)))
				batches[6].append(building.transform * Transform3D(axis * 0.66, Vector3(x, 0, -1.18)))
	var wall := $QinglanTown/TownInnWestGardenWall as Node3D
	for x: float in [-1.27, -0.39, 0.55]:
		var at := Vector3(x, 0.014, 0.38)
		batches[9].append(wall.transform * Transform3D(Basis.IDENTITY * 0.77, at))
		batches[6].append(wall.transform * Transform3D(Basis.IDENTITY, at + Vector3(0.23, 0, 0.08)))

func _lay_market_pavers() -> void:
	if terrain_3d == null or terrain_3d.data == null:
		return
	var old := get_node_or_null("_QinglanPaving")
	if old != null:
		remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = "_QinglanPaving"
	add_child(holder)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7241
	var models := ["17_Paver_1", "17_Paver_2", "17_Paver_3", "17_Paver_4", "17_Paver_5", "17_Paver_6",
		"18_SeamGrass", "19_SplitPaver", "20_EaveChannel", "21_FootingRubble", "22_LooseChips"]
	var batches := []
	for i in range(models.size()):
		var poses: Array[Transform3D] = []
		batches.append(poses)
	_dress_shop_edges(batches)
	var smith := $QinglanTown/ShopBlacksmith as Node3D
	var shop := $QinglanTown/ShopGeneral as Node3D
	# 广场绕开樟树石座，东西向主街在河岸坡顶逐渐收窄。
	for row in range(24):
		var z := 22.54 + row * 0.442
		var west := -10.6 if row < 14 else -16.3
		var east := 10.3 if row < 12 else 18.5
		if row >= 17:
			east = 7.4 - (row - 17) * 0.67
		var x0 := west + rng.randf_range(0, 0.20)
		var first := true
		while x0 < east - 0.30:
			var small := (first and row % 2 == 1) or east - x0 < 0.61 or rng.randf() < 0.065
			first = false
			var pitch := 0.31 if small else 0.62
			var x := x0 + pitch * 0.5
			x0 += pitch
			var radius := Vector2(x + 2.2, z - 24.8).length()
			if radius < 1.98:
				continue
			# 沿桥头方向多铺几步，两侧提前退入草地，树池和侧巷也留渐变带。
			var bridge := 1.0 - smoothstep(0.0, 2.8, absf(x - 2.65))
			var lip := 30.28 + 1.73 * bridge + .34 * sin(x * 1.38) + .25 * cos(x * .81)
			if x > 6.0:
				lip = 29.05 + .30 * sin(x * 1.76)
			var margin := minf(lip - z, minf(x - west, east - x))
			margin = minf(margin, minf(z - 22.4, radius - 1.98))
			if x < -10.6:
				margin = minf(margin, z - 28.30)
			elif x > 10.3:
				margin = minf(margin, z - 27.62)
			var erosion := 1.0 - smoothstep(-.50, 1.46, margin)
			var edge := erosion > .18
			var pos := Vector3(x, 0, z)
			# 店铺自带门阶和两排铺砖，主街只接到原砖外缘。
			var west_local := smith.to_local(pos)
			var east_local := shop.to_local(pos)
			if (absf(west_local.x) < 2.48 and west_local.z < 3.49) or (absf(east_local.x) < 2.48 and east_local.z < 3.35):
				continue
			if (absf(west_local.x) < 3.42 and west_local.z < 2.48) or (absf(east_local.x) < 3.22 and east_local.z < 2.48):
				continue
			if margin < -.48:
				continue
			var ground := terrain_3d.data.get_height(pos)
			# 只落在镇内平地，避开门阶、挡墙和河岸落差。
			if is_nan(ground) or absf(ground + 6.4) > (0.095 if edge else 0.035):
				continue
			var normal := terrain_3d.data.get_normal(pos)
			if normal.y < (0.982 if edge else 0.997):
				continue
			if rng.randf() < erosion * erosion:
				if not small and rng.randf() < 0.24:
					pos.y = ground
					batches[10].append(Transform3D(Basis(Vector3.UP, rng.randf_range(-.6, .6)) * rng.randf_range(.48, .86), pos))
				continue
			if not small and rng.randf() < .68 * erosion:
				small = true
				pos.x += rng.randf_range(-.13, .13)
			var tile := rng.randi_range(4, 5) if small else rng.randi_range(0, 3)
			if not small and rng.randf() < (0.14 if edge else 0.018):
				tile = 7
			if tile == 3 and rng.randf() < .77:
				tile = 1
			var turn := .012 + .13 * erosion
			var yaw := PI * rng.randi_range(0, 1) + rng.randf_range(-turn, turn)
			var tilt := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, yaw)
			tilt = tilt.scaled_local(Vector3(1.0 - .18 * erosion, 1, 1.0 - .17 * erosion))
			pos.y = ground + rng.randf_range(0.014, 0.032) - .021 * erosion
			if tile == 7:
				pos.y += 0.007
			batches[tile].append(Transform3D(tilt, pos - tilt.y * 0.119))
			if edge and rng.randf() < 0.12:
				batches[6].append(Transform3D(Basis(Vector3.UP, yaw) * rng.randf_range(0.45, 0.76),
						pos + Vector3.BACK * 0.22))

	# 弯阶石缝只在靠侧墙的位置长草，留出中间的通行带。
	for node in $StoneTerracesAndStairs.get_children():
		if not node is CurvedStoneStairs:
			continue
		var stair := node as CurvedStoneStairs
		var length := stair.curve.get_baked_length()
		for i in range(1, stair.step_count - 1):
			if rng.randf() > 0.33:
				continue
			var frame := stair._frame_at(length * i / stair.step_count, length)
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var pos: Vector3 = frame.p + frame.right * side * (stair.stair_width * 0.5 - 0.13)
			pos += frame.fwd * 0.055
			var pose := Transform3D(Basis(Vector3.UP, rng.randf_range(0, PI)) * 0.55, pos)
			batches[6].append(stair.transform * pose)

	for i in range(models.size()):
		var model: String = models[i]
		var packed := load("res://assets/models/kit/qinglan_pavers/" + model + ".glb") as PackedScene
		var source := packed.instantiate()
		var part := source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var mesh := part.mesh.duplicate() as ArrayMesh
		source.free()
		# 石面和苔斑各自保留原有材质槽。
		for surface in range(mesh.get_surface_count()):
			var slot := mesh.surface_get_material(surface).resource_name.trim_prefix("Mat_").get_slice(".", 0)
			var finish := _architecture["Mat_West_" + slot] as ShaderMaterial
			if (i < 6 or i == 7) and slot.begins_with("Stone"):
				finish = finish.duplicate() as ShaderMaterial
				finish.set_shader_parameter("street_stone", true)
			mesh.surface_set_material(surface, finish)
		_add_static_batch(holder, mesh, null, batches[i])

func _dress_qinglan_banks() -> void:
	var group := Node3D.new()
	group.name = "QinglanGroundCover"
	add_child(group)
	var data := terrain_3d.data
	var rng := RandomNumberGenerator.new()
	rng.seed = 1138
	var sedges: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	# Keep man-made surfaces and stair mouths open. Coordinates are XZ footprints.
	var pads := [
		Rect2(-25,-23,22,19), Rect2(-11,-4,13,25), Rect2(3.3,9.4,17.2,10.2),
		Rect2(-22,13.7,9,5.4), Rect2(18.4,15.3,6.9,4.9), Rect2(-16,19.6,7,4.4),
		Rect2(11.8,20.2,6,5), Rect2(-10.2,26,4.8,3.2), Rect2(4.2,26.5,8.4,3.7),
		Rect2(-11.8,38.15,4.6,6.23), Rect2(11,31.4,9.4,5.8),
		Rect2(11,46.9,5,5), Rect2(-1.2,34.5,5.3,2.2), Rect2(2,43.2,5,3.8)
	]
	for i in range(13900):
		var x := rng.randf_range(-38.0, 40.0)
		var z := rng.randf_range(-22.0, 62.0)
		var patch := sin(1.27*x+.47*z) + .8*cos(z*.96-x*.44) + .63*sin(x*2.2-z*1.58)
		if patch < -.26:
			continue
		var flowers_here := rng.randf() < .079
		for j in range(rng.randi_range(3, 9)):
			var p := Vector3(x+rng.randf_range(-.55,.55),0,z+rng.randf_range(-.39,.39))
			var flat := Vector2(p.x,p.z)
			var excluded := false
			for rect: Rect2 in pads:
				if rect.has_point(flat):
					excluded = true
					break
			if excluded or _sd_seg2(p.x,p.z,-7.88,35.08,-8.78,38.70).x < 1.50 or not data.get_control_auto(p):
				continue
			p.y = data.get_height(p)
			if not is_finite(p.y) or p.y < -8.02 or data.get_normal(p).y < .86:
				continue
			var sc := rng.randf_range(.57,1.03) * (1.0 + patch*.15)
			var pose := Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*sc),p)
			if flowers_here and j%2 == 0:
				flowers.append(pose)
			else:
				sedges.append(pose)
	# Fractured stone at the waterline and the feet of steep banks.
	for i in range(790):
		var gx := rng.randf_range(-34.0, 35.0)
		var gz := rng.randf_range(-18.0, 18.0)
		var bank := i < 288
		if bank:
			var side := -1.0 if i%2 == 0 else 1.0
			gz = _v2_river_z(gx) + side * (_v2_river_hw(gx) + rng.randf_range(-.58,.07))
			if absf(gx - (1.55 if side < 0 else 4.5)) < 2.55 or (side < 0 and (absf(gx+9.5)<2.6 or absf(gx-16.2)<5.5)):
				continue
		elif (gx > -12.0 and gx < 3.5 and gz > -6.0) or (gx > -25.0 and gx < -2.5 and gz < -3.5) or gz > 9.0:
			continue
		var p := Vector3(gx,0,gz)
		p.y = data.get_height(p)
		if not is_finite(p.y) or p.y < -9.06 or (not bank and data.get_normal(p).y > .64):
			continue
		var scale_x := rng.randf_range(.38,1.12) if bank else rng.randf_range(.78,1.63)
		var shape := Vector3(scale_x,scale_x * (.71 if bank else 1.23),scale_x*.87)
		# Sink the stone skirt against the low, downhill edge of its footprint.
		var low := p.y
		for dir in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
			low = minf(low,data.get_height(p+dir*scale_x*.42))
		p.y = lerpf(p.y, low, .28) - shape.y*(.26 if bank else .37)
		stones.append(Transform3D(Basis(Vector3.UP, rng.randf()*TAU).scaled_local(shape),p))
	var palette := preload("res://scripts/pixel_palette.gd").new()
	for layer in [["sedge",sedges,palette.qinglan_foliage(1)],["bloom",flowers,palette.qinglan_foliage(2)],["scree",stones,mat_granite_facet]]:
		var prototype := (load("res://assets/models/qinglan_%s.glb" % layer[0]) as PackedScene).instantiate()
		var part := prototype.find_children("*","MeshInstance3D")[0] as MeshInstance3D
		_add_static_batch(group,part.mesh,layer[2],layer[1])
		prototype.free()

func _bind_v2_trees_and_shrubs() -> void:
	var g_trees := get_node_or_null("HeroTrees")
	if g_trees != null:
		for ch in g_trees.get_children():
			if not (ch is Node3D):
				continue
			var tn := ch as Node3D
			var sc := tn.scale.x
			var fp := _sample_ground_footprint(tn.position, 0.85 * sc)
			if fp["hit"]:
				tn.position.y = lerpf(fp["y_center"], fp["y_min"], 0.35) - 0.05 * sc
			_apply_pbr_overrides(tn, false)
			if tn.name == "Willow_EastMill":
				# Small green tree on the mill bank, retaining the original scene anchor.
				for part: MeshInstance3D in tn.find_children("*","MeshInstance3D"):
					if part.get_surface_override_material(0) == mat_maple_leaves:
						part.set_surface_override_material(0, mat_mill_maple_leaves)
			if tn.name.begins_with("CenturyCamphor"):
				var body := StaticBody3D.new()
				body.name = "CamphorTrunkCollider"
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 1.68
				cyl.height = 3.20
				cs.shape = cyl
				cs.position = Vector3(0.0, 1.50, 0.0)
				body.add_child(cs)
				tn.add_child(body)
			elif tn.name.begins_with("Pine_"):
				var body := StaticBody3D.new()
				body.name = "PineTrunkCollider"
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.54
				cyl.height = 3.20
				cs.shape = cyl
				cs.position = Vector3(0.0, 1.55, 0.0)
				body.add_child(cs)
				tn.add_child(body)
			elif tn.name.begins_with("Maple_"):
				var body := StaticBody3D.new()
				body.name = "MapleTrunkCollider"
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.56
				cyl.height = 3.00
				cs.shape = cyl
				cs.position = Vector3(0.0, 1.45, 0.0)
				body.add_child(cs)
				tn.add_child(body)
			elif tn.name.begins_with("Willow_"):
				var body := StaticBody3D.new()
				body.name = "WillowTrunkCollider"
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.52
				cyl.height = 3.00
				cs.shape = cyl
				cs.position = Vector3(0.0, 1.45, 0.0)
				body.add_child(cs)
				tn.add_child(body)

	var g_shrubs := get_node_or_null("VolumetricShrubs")
	if g_shrubs != null:
		for ch in g_shrubs.get_children():
			if not (ch is Node3D):
				continue
			var sn := ch as Node3D
			var fp := _sample_ground_point(sn.position.x, sn.position.z, sn.position.y)
			if fp["hit"]:
				sn.position.y = fp["y"] - 0.05
			_apply_pbr_overrides(sn, false)

# ==============================================================================
# LIVE GODOT 4.7 EDITOR MCP TERRAIN3D SCULPTING & PAINTING TOOLS
# Invoked directly inside the running Godot Editor via godot-mcp `execute_editor_script`!
# ==============================================================================

static func _sstep(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / maxf(1e-6, e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _sd_seg2(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> Vector2:
	var vx := bx - ax
	var vz := bz - az
	var wx := px - ax
	var wz := pz - az
	var l2 := maxf(1e-6, vx * vx + vz * vz)
	var t := clampf((wx * vx + wz * vz) / l2, 0.0, 1.0)
	return Vector2(Vector2(px - (ax + vx * t), pz - (az + vz * t)).length(), t)

static func _v2_river_z(gx: float) -> float:
	return 43.0 - 0.30 * (gx - 3.0) - 2.6 * cos((gx - 3.0) * 0.11)

static func _v2_river_hw(gx: float) -> float:
	var bp := -0.55 * exp(-pow((gx - 3.0) / 4.2, 2.0))
	var cv :=  1.85 * exp(-pow((gx + 11.5) / 5.5, 2.0))
	var cn := -0.60 * exp(-pow((gx - 16.5) / 5.0, 2.0))
	return 4.15 + bp + cv + cn

static func _v2_sculpt_height(gx: float, gz: float) -> float:
	# Authentic stepped terraced Xianxia topography (matched 1:1 to world_v2_overview_concept.jpg & valley concept!)
	# 1. Base valley & town elevation + dramatic sculpted NW massif & forested northern mountain ridges!
	var h := -6.40
	# Offset the contour, keeping the shelf tops level and breaking up parallel tiers.
	var cleft := 1.26 * sin(gx * .54 + gz * .28) + .85 * sin(gz * .94 - gx * .38) + .39 * cos(gx * 1.85 + gz * .6)
	var nw_d := Vector2((gx + 17.5) * 0.85, (gz + 15.5) * 0.90).length() + cleft
	# Terraced cliff stepping function: flattens grassy shelves & sharpens vertical rock cliff faces!
	var raw_nw := 13.8 * (1.0 - _sstep(11.5, 31.5, nw_d))
	# North & NE dramatic craggy cliff ridge behind Zuiyunju Inn (leaves curving NE dirt trail valley around X≈25!)
	var trail_valley := 1.0 - 0.82 * exp(-pow((gx - (25.5 - 0.08 * gz)) / 4.6, 2.0)) * _sstep(-14.0, 4.0, gz)
	var n_ridge_mask := (1.0 - _sstep(-12.0, 11.8, gz + 0.15 * gx + cleft * 1.5)) * trail_valley
	var ridge_undul := 14.4 + 3.2 * sin(gx * 0.11 + 0.7) + 2.2 * cos(gx * 0.24 - 0.5) + 1.1 * sin(gx * 0.45 + gz * 0.32)
	var mtn_h := maxf(raw_nw, n_ridge_mask * ridge_undul)

	# Quantize mountain slope into natural stepped rocky cliff tiers (3.6m vertical ledges with organic grassy benches!)
	var step_h := 3.55
	var tier_f := mtn_h / step_h
	var tier_i := floorf(tier_f)
	var tier_frac := tier_f - tier_i
	var stepped_mtn := (tier_i + _sstep(0.27, 0.73, tier_frac)) * step_h
	h += lerpf(mtn_h, stepped_mtn, 0.73)
	# Subtle natural hillside crag undulation
	h += (0.42 * sin(gx * 0.13 + gz * 0.11) + 0.24 * cos(gx * 0.29 - gz * 0.23)) * _sstep(0.0, 1.5, mtn_h)

	# 2. NW Asking-the-Dao Peak Plateau (-14, -12, +28 deg) tucked cleanly below Peak Plaza deck (+5.40)
	var ca := cos(deg_to_rad(28.0))
	var sa := sin(deg_to_rad(28.0))
	var lx := (gx + 14.0) * ca - (gz + 12.0) * sa
	var lz := (gx + 14.0) * sa + (gz + 12.0) * ca
	var peak_box := maxf(absf(lx) - 8.2, absf(lz) - 7.6)
	var w_peak := 1.0 - _sstep(0.0, 3.6, peak_box)
	h = lerpf(h, 5.10, w_peak)

	# 3. Mid-Cliff Pine Viewing Deck pad (-2.5, +1.4)
	var d_mid := Vector2(gx + 2.5, gz - 1.4).length()
	var w_mid := 1.0 - _sstep(4.52, 6.86, d_mid)
	h = lerpf(h, 1.48, w_mid)

	# 4. Qinglan Town Lower Flat Main Terrace (Y = -6.40)
	var town_z_ctr := 24.8 + 0.10 * gx
	var town_edge := maxf(absf(gx - 2.0) - 22.5, absf(gz - town_z_ctr) - 9.2)
	var w_town := 1.0 - _sstep(0.0, 3.8, town_edge)
	h = lerpf(h, -6.40, w_town)

	# 5. Upper Town Terraces (NE Zuiyunju Inn & NW Mountain Gate)
	var inn_d := maxf(absf(gx - 12.2) - 8.6, absf(gz - 14.6) - 4.6)
	h = lerpf(h, -5.24, 1.0 - _sstep(0.0, 2.2, inn_d))
	var gate_d := maxf(absf(gx + 9.0) - 6.0, absf(gz - 18.2) - 3.2)
	h = lerpf(h, -5.24, 1.0 - _sstep(0.0, 2.2, gate_d))

	# 6. West Meadow Natural Stepped Grassy Plateaus (matching left side of world_v2_overview_concept.jpg!)
	var west_l1 := Vector2((gx + 28.0) * 0.9, (gz - 16.0) * 1.1).length()
	h = lerpf(h, -4.95, (1.0 - _sstep(5.5, 8.2, west_l1)) * (1.0 - w_town))
	var west_l2 := Vector2((gx + 31.0) * 0.71, (gz - 35.0) * 1.0).length() + cleft * .44
	h += (1.55 * (1.0 - _sstep(6.2, 7.7, west_l2)) + 1.38 * (1.0 - _sstep(2.5, 4.1, west_l2))) * (1.0 - w_town)
	var east_lobe := Vector2((gx - 37.0) * .77, gz - 22.8).length() + .48 * cleft
	h += 1.68 * (1.0 - _sstep(6.5, 7.75, east_lobe)) + 1.7 * (1.0 - _sstep(3.6, 5.1, east_lobe))
	var west_l3 := Vector2((gx + 26.5) * 0.95, (gz - 51.0) * 1.1).length()
	h = lerpf(h, -6.55, 1.0 - _sstep(4.5, 6.8, west_l3))

	# 7. Uneven grassy banks, a broad walkable saddle from the plaza and a cove at the mill.
	var rz := _v2_river_z(gx)
	var dist := rz - gz
	var shoulder := 8.35 + .8 * sin(gx * .64) + .3 * sin(gx * 1.45)
	var edge := _sstep(shoulder - 1.85, shoulder + 1.85, dist)
	var approach := _sd_seg2(gx, gz, .2, 31.4, 1.50, 35.35)
	edge = lerpf(1.0 - approach.y, edge, _sstep(1.7, 4.8, approach.x))
	var w_val := 1.0 - edge
	var val_y := -7.98
	# East Waterwheel Canyon terraced rocky shoulder (X > +19.5)
	var east_canyon := 3.4 * _sstep(19.5, 29.5, gx) * (1.0 - _sstep(44.0, 58.0, gz))
	var east_step := floorf(east_canyon / 1.55) * 1.55 + _sstep(0.25, 0.75, fmod(east_canyon, 1.55) / 1.55) * 1.55
	val_y += lerpf(east_canyon, east_step, 0.55)
	# Gentle far-south rolling foreground bank (Z > 56)
	val_y += 0.65 * _sstep(56.0, 74.0, gz) * (0.5 + 0.5 * sin(gx * 0.14 + 0.6))
	h = lerpf(h, val_y, w_val)
	# Leave a broad shoulder for the rider to reach the western dock.
	var ferry := _sd_seg2(gx, gz, -9.95, 37.6, -9.40, 39.9).x
	h = lerpf(h, -7.98, 1.0 - _sstep(1.55, 3.10, ferry))
	# Grade both verges to the ferry staircase, leaving space beneath its smooth collider.
	var dock_delta := Vector2(gx+9.4,gz-41.2).rotated(deg_to_rad(-14.0))
	var uphill := -dock_delta.y
	if uphill > 2.4 and uphill < 7.95:
		var width := absf(dock_delta.x)
		var blend := (1.0 - _sstep(1.50, 3.25, width)) * _sstep(2.4,3.3,uphill) * (1.0-_sstep(6.15,7.95,uphill))
		var slope := clampf((uphill-2.8)/3.25,0.0,1.0)
		var verge := -7.98 + 1.58*slope - .18 + .18*_sstep(.95,1.48,width)
		h = lerpf(h,verge,blend)
	var terrace := _sstep(31.0, 34.0, gz) * (1.0 - _sstep(35.0, 37.0, gz))
	h += .72 * terrace * (1.0 - _sstep(1.80, 3.28, absf(gx - 7.78)))

	# 8. Razor-Sharp S-Bend Jade Stream Cut (Water Y = -8.65, Streambed Y = -9.60)
	var r_hw := _v2_river_hw(gx)
	var fringe := .37 * sin(gx * .89) + .17 * sin(2.25 * gx) + .10 * cos(gx * 3.2 + gz)
	r_hw += fringe * _sstep(3.25, 6.8, absf(gx - 3.0)) * _sstep(1.6, 3.4, ferry)
	if gz < rz:
		r_hw += .70 * (1.0 - _sstep(1.2, 3.4, absf(gx - 16.9)))
	else:
		r_hw -= .70 * (1.0 - _sstep(0.6, 2.3, absf(gx - 10.1)))
	var r_dist := absf(gz - rz)
	var w_riv := 1.0 - _sstep(r_hw - 0.75, r_hw + 0.35, r_dist)
	h = lerpf(h, -9.60, w_riv)

	# 9. Clean Recessed Stair Corridors (-0.65m wide recess so ZERO Terrain3D rock ever blocks mountain staircases!)
	var stair_segs := [
		[Vector3(-10.62, 5.40, -5.64), Vector3(-5.00,  1.80, -0.95), 3.3],
		[Vector3( -4.85, 1.80,  5.10), Vector3(-7.80, -1.70,  9.20), 3.1],
		[Vector3( -8.45,-1.70, 12.15), Vector3(-8.50, -5.20, 17.20), 3.1],
		[Vector3( -8.00,-5.20, 20.85), Vector3(-6.80, -6.40, 23.20), 2.8],
		[Vector3(  9.80,-5.20, 18.80), Vector3( 8.80, -6.40, 22.00), 2.9],
	]
	for seg in stair_segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var hw: float = seg[2]
		var st := _sd_seg2(gx, gz, a.x, a.z, b.x, b.z)
		var end_fade := 1.0 if is_equal_approx(minf(a.y, b.y), -1.70) else _sstep(0.02, 0.16, st.y) * (1.0 - _sstep(0.84, 0.98, st.y))
		if st.x < hw + 2.4 and end_fade > 0.001:
			var ws := (1.0 - _sstep(hw * 0.78, hw + 2.2, st.x)) * end_fade
			var target_y := lerpf(a.y, b.y, st.y) - 0.65
			h = lerpf(h, minf(h, target_y), ws)
	# The two stairs terminate on a shared stone landing. Keep terrain below the entire deck.
	var landing := maxf(absf(gx + 8.4) - 2.2, absf(gz - 10.6) - 1.62)
	h = lerpf(minf(h,-1.95), h, _sstep(0.0, 1.24, landing))
	return h

static func _v2_paint_slot(gx: float, gz: float, gy: float) -> Dictionary:
	# Returns {"base": int, "over": int, "blend": float, "auto": bool} for native Terrain3D Control Map!
	var wob := 0.26 * sin(gx * 0.85 + gz * 0.75) + 0.16 * cos(gx * 1.9 - gz * 1.5)
	# Cobblestone Plaza, Old Street & Bridgehead Aprons (Slot 1 = Cobblestone!)
	if gy < -5.80 and gy > -8.15:
		var d_plaza := Vector2(gx + 2.0, gz - 25.4).length() - 6.06
		var d_wst   := _sd_seg2(gx, gz, -15.2, 23.6, -2.0, 25.4).x - 2.90
		var d_est   := _sd_seg2(gx, gz,  -2.0, 25.4, 17.5, 26.6).x - 2.74
		var d_inn   := _sd_seg2(gx, gz,   8.8, 22.0,  9.2, 25.8).x - 2.45
		var d_gate  := _sd_seg2(gx, gz,  -6.8, 23.2, -4.6, 25.2).x - 2.35
		var d_sexit := _sd_seg2(gx, gz,  -0.5, 29.5,  1.44, 35.6).x - 1.20
		var d_brn   := _sd_seg2(gx, gz,   1.38, 34.8,  2.15, 37.2).x - 1.85
		var d_brs   := _sd_seg2(gx, gz,   4.40, 44.8,  11.0, 60.4).x - 1.47 + .18 * sin(gz * .59) + 1.68 * _sstep(52.0, 61.0, gz)
		var d_pav   := _sd_seg2(gx, gz,   6.10, 48.5, 12.60, 50.6).x - 1.05
		var d_pav_all := minf(
			minf(minf(d_plaza, d_wst), minf(d_est, d_inn)),
			minf(minf(d_gate, d_sexit), minf(minf(d_brn, d_brs), d_pav))
		) + wob * 0.45
		if d_pav_all < 0.96:
			var apron := _sstep(29.0, 32.2, gz)
			if d_pav_all < .18 and apron > .2:
				return {"base": 3, "over": 1, "blend": 1.0 - _sstep(-.74, .22, d_pav_all), "auto": false}
			if apron > .2:
				return {"base": 0, "over": 3, "blend": 1.0 - _sstep(.18, .94, d_pav_all), "auto": false}
			return {"base": 0, "over": 1, "blend": 1.0 - _sstep(-.40, .42, d_pav_all), "auto": false}

	# Organic Country Dirt Footpaths (Slot 3 = Warm Ochre Dirt Trail!)
	if gy > -8.12:
		var d_pier := minf(_sd_seg2(gx, gz, .4, 33.8, -4.4, 33.18).x, _sd_seg2(gx, gz, -4.4, 33.18, -8.08, 35.6).x) - 1.04
		var d_wout := _sd_seg2(gx, gz, -15.0, 23.6, -34.0, 28.5).x - 1.55
		var d_ne   := minf(_sd_seg2(gx, gz, 17.5, 26.6, 26.2, 21.0).x, _sd_seg2(gx, gz, 26.2, 21.0, 24.5, -10.0).x) - 1.50
		var d_mill := _sd_seg2(gx, gz, 8.2, 28.5, 13.7, 32.2).x - .86
		var d_sw   := minf(_sd_seg2(gx, gz, 4.4, 46.2, -2.65, 51.13).x, _sd_seg2(gx, gz, -2.65, 51.13, -18.0, 58.4).x) - 1.04
		var d_se   := _sd_seg2(gx, gz, 6.6, 51.4, 14.8, 69.0).x - 1.13
		var d_dirt := minf(minf(minf(d_pier, d_wout), minf(d_ne, d_mill)), minf(d_sw, d_se)) + wob * 0.72
		# Keep immediate grass lip along stream bank clean away from bridge & pier
		var rz := _v2_river_z(gx)
		var r_hw := _v2_river_hw(gx)
		var b_dist := absf(gz - rz) - r_hw
		var near_bank := (b_dist > -0.35 and b_dist < 0.72 and absf(gx - 3.0) > 2.8 and absf(gx + 9.4) > 3.2)
		if d_dirt < 0.64 and not near_bank:
			var bw := 1.0 - _sstep(-0.56, 0.64, d_dirt)
			return {"base": 0, "over": 3, "blend": bw, "auto": false}

	# Default: Slot 0 Meadow Grass with auto-slope enabled (steep sculpted slopes auto-paint Slot 2 Stratified Cliff Stone!)
	return {"base": 0, "over": 2, "blend": 0.0, "auto": true}

func mcp_build_terrain3d_and_preview() -> Dictionary:
	# 1. Remove old monolithic/cake-layer Blender terrain nodes cleanly from world_v2.tscn!
	var removed := 0
	var g_base := get_node_or_null("BaseGround")
	if g_base != null:
		for nm in ["ValleyStreamBed", "TownTerraceGround"]:
			var old_n := g_base.get_node_or_null(nm)
			if old_n != null:
				old_n.get_parent().remove_child(old_n)
				old_n.queue_free()
				removed += 1
	var g_cliffs := get_node_or_null("SteppedCliffTerraces")
	if g_cliffs != null:
		for ch in g_cliffs.get_children():
			if ch.name != "CliffCrags":
				g_cliffs.remove_child(ch)
				ch.queue_free()
				removed += 1

	# 2. Reuse existing native Terrain3D node if present (or create fresh if missing)!
	var t3d := get_node_or_null("Terrain3D") as Terrain3D
	var created_fresh := false
	if t3d == null:
		t3d = Terrain3D.new()
		t3d.name = "Terrain3D"
		add_child(t3d)
		move_child(t3d, 0)
		t3d.owner = self
		created_fresh = true
	t3d.vertex_spacing = 0.5
	if created_fresh:
		t3d.change_region_size(256)
	t3d.collision_mode = 3
	t3d.collision_layer = 1
	t3d.collision_mask = 1

	# 3. Configure Terrain3DAssets with our 4 Nano Banana 3 decomposed seamless 16-bit textures (only if empty)!
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/terrain_v2"))
	if created_fresh or t3d.assets == null or t3d.assets.get_texture_count() < 4:
		var assets := Terrain3DAssets.new()
		var tex_specs := [
			[0, "Meadow Grass",       "res://assets/terrain_v2/textures/tex_0_meadow", 0.42, Color(1.00, 1.00, 1.00)],
			[1, "Cobblestone Plaza",  "res://assets/terrain_v2/textures/tex_1_cobble", 0.58, Color(0.97, 0.96, 0.93)],
			[2, "Stratified Cliff",   "res://assets/terrain_v2/textures/tex_2_cliff",  0.46, Color(0.98, 0.98, 0.96)],
			[3, "Country Dirt Trail", "res://assets/terrain_v2/textures/tex_3_dirt",   0.46, Color(1.00, 0.98, 0.94)],
		]
		for sp in tex_specs:
			var ta := Terrain3DTextureAsset.new()
			ta.name = sp[1]
			ta.id = sp[0]
			ta.albedo_texture = load(sp[2] + "_albedo.png")
			ta.normal_texture = load(sp[2] + "_normal.png")
			ta.uv_scale = sp[3]
			ta.albedo_color = sp[4]
			ta.roughness = 0.92
			ta.normal_depth = 0.65
			assets.set_texture_asset(sp[0], ta)
		assets.update_texture_list()
		assets.save("res://assets/terrain_v2/terrain_assets.tres")
		t3d.assets = load("res://assets/terrain_v2/terrain_assets.tres")

	# 4. Configure Terrain3DMaterial with our HD-2D Pixel Shader Override (only if empty)!
	if created_fresh or t3d.material == null:
		var mat := Terrain3DMaterial.new()
		mat.world_background = Terrain3DMaterial.FLAT
		mat.texture_filtering = Terrain3DMaterial.NEAREST
		mat.auto_shader_enabled = true
		mat.macro_variation_enabled = false
		mat.projection_enabled = true
		mat.shader_override_enabled = true
		mat.shader_override = load("res://shaders/terrain3d_hd2d_pixel.gdshader")
		mat.set_shader_param("ground_level", -7.98)
		mat.set_shader_param("auto_slope", 2.65)
		mat.set_shader_param("auto_base_texture", 0)
		mat.set_shader_param("auto_overlay_texture", 2)
		mat.set_shader_param("pixel_snap_density", 28.0)
		mat.save("res://assets/terrain_v2/terrain_material.tres")
		t3d.material = load("res://assets/terrain_v2/terrain_material.tres")

	# Keep the original four regions as an untouched fallback.
	const REGIONS := "res://assets/terrain_v2/qinglan"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REGIONS))
	if t3d.data_directory != REGIONS:
		t3d.data_directory = REGIONS
	var data := t3d.data
	for reg_loc in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		if not data.has_region(reg_loc):
			data.add_region_blank(reg_loc, false)

	# 6. Sculpt 2.0 Asymmetric Topography & Paint Real Control Map across playable 180x180m core (0.5m resolution!)
	var step := 0.5
	var x0 := -86.0
	var x1 := 92.0
	var z0 := -68.0
	var z1 := 96.0
	var nx := int(round((x1 - x0) / step))
	var nz := int(round((z1 - z0) / step))
	for iz in range(nz + 1):
		var gz := z0 + float(iz) * step
		for ix in range(nx + 1):
			var gx := x0 + float(ix) * step
			var gy := _v2_sculpt_height(gx, gz)
			var p := Vector3(gx, 0.0, gz)
			data.set_height(p, gy)
			var paint := _v2_paint_slot(gx, gz, gy)
			if paint["auto"]:
				data.set_control_auto(p, true)
			else:
				data.set_control_auto(p, false)
				data.set_control_base_id(p, paint["base"])
				data.set_control_overlay_id(p, paint["over"])
				data.set_control_blend(p, paint["blend"])
			data.set_color(p, Color(1.0, 1.0, 1.0, 0.5))

	data.calc_height_range(true)
	data.update_maps(Terrain3DRegion.TYPE_MAX, true, true)
	data.save_directory(REGIONS)
	terrain_3d = t3d

	# 7. Apply curated visual-composition refinements directly on authored nodes in scenes/world_v2.tscn!
	var move_map := {
		# Keep Peak Plaza & Stairs_MtnLeg1 100% clear of rock crags & foreground pine overlap!
		"SteppedCliffTerraces/CliffCrags/Crag_NWPeak_1": Vector3(-26.5, 0.0, -16.5),
		"SteppedCliffTerraces/CliffCrags/Crag_NWPeak_2": Vector3(-28.8, 0.0,  -8.5),
		"SteppedCliffTerraces/CliffCrags/Crag_NWPeak_3": Vector3(  2.2, 0.0,  -9.8),
		"HeroTrees/Pine_PeakRimE":                       Vector3( -2.2, 0.0, -15.8),
		"HeroTrees/Pine_WestShoulder":                   Vector3(-21.8, 0.0,   5.8),
		"HeroTrees/Pine_MidCliffHero":                   Vector3( -6.8, 0.0,   2.2),
		# Unobstructed framing of West Pier + Black-Awning Boat & East Rotating Waterwheel + Crimson Maple!
		"ValleyLandmarks/V2WestFerryPier":               Vector3( -9.4, -7.98, 41.2),
		"ValleyLandmarks/BlackAwningBoat":               Vector3(-10.98, -8.56, 46.09),
		"ValleyLandmarks/V2RoadsidePavilion":            Vector3(13.45, -7.98, 49.45),
		"ValleyLandmarks/V2WaymarkerStele":              Vector3(18.75, -7.98, 51.4),
		"HeroTrees/Willow_WestCovePier":                 Vector3(-17.35, -6.52, 40.2),
		"HeroTrees/Willow_SWBridgehead":                 Vector3(-4.72, -8.06, 49.68),
		"HeroTrees/Maple_EastBank":                      Vector3(9.75, -8.06, 44.60),
	}
	for npath in move_map.keys():
		var nd := get_node_or_null(npath) as Node3D
		if nd != null:
			nd.position = move_map[npath]

	var g_stone := get_node_or_null("StoneTerracesAndStairs")
	if g_stone != null:
		# Align Stairs_PeakToPav dead-centered on the +28-deg Pavilion front-door axis!
		var spav := g_stone.get_node_or_null("Stairs_PeakToPav") as Node3D
		if spav != null:
			var p_top := Vector3(-14.75218, 6.68, -11.820176)
			var p_bot := Vector3(-13.61156, 5.40, -9.67461)
			var dx := p_bot.x - p_top.x
			var dz := p_bot.z - p_top.z
			spav.position = p_top
			spav.rotation = Vector3(0.0, atan2(dx, dz), 0.0)
			spav.scale = Vector3(3.30 / 3.8, (p_top.y - p_bot.y) / 1.35, sqrt(dx * dx + dz * dz) / 3.20)

	# Add extra hillside pines & shrubs framing upper NE/W hills (only if not already added!)
	var g_trees_add := get_node_or_null("HeroTrees")
	if g_trees_add != null:
		var pine_ps := load("res://assets/models/huangshan_pine.glb") as PackedScene
		var extra_pines := [
			["Pine_HillNE_A", Vector3( 31.5, 0.0,  11.0),  35.0, 1.08],
			["Pine_HillNE_B", Vector3( 42.0, 0.0,  15.5), -42.0, 1.12],
			["Pine_HillNE_C", Vector3( 38.5, 0.0,  24.0),  68.0, 1.06],
			["Pine_HillW_A",  Vector3(-25.5, 0.0,   6.5), -24.0, 1.05],
			["Pine_HillW_B",  Vector3(-32.0, 0.0,  18.5),  48.0, 1.10],
			["Pine_HillW_C",  Vector3(-29.0, 0.0,  36.0), -64.0, 1.06],
			["Pine_HillMidN", Vector3(  6.2, 0.0,  -4.5),  18.0, 1.06],
		]
		for ep in extra_pines:
			if g_trees_add.get_node_or_null(ep[0]) == null and pine_ps != null:
				var pi := pine_ps.instantiate() as Node3D
				pi.name = ep[0]
				pi.position = ep[1]
				pi.rotation = Vector3(0.0, deg_to_rad(float(ep[2])), 0.0)
				pi.scale = Vector3.ONE * float(ep[3])
				g_trees_add.add_child(pi)
				pi.owner = self

	# 8. Snap authored HeroTrees, VolumetricShrubs & CliffCrags directly onto sculpted Terrain3D surface!
	var snapped := 0
	var g_trees := get_node_or_null("HeroTrees")
	if g_trees != null:
		for ch in g_trees.get_children():
			if ch is Node3D and ch.name != "CenturyCamphor":
				var tn := ch as Node3D
				var h := data.get_height(tn.position)
				if not is_nan(h):
					tn.position.y = h - 0.08 * tn.scale.x
					snapped += 1
	var g_shrubs := get_node_or_null("VolumetricShrubs")
	if g_shrubs != null:
		for ch in g_shrubs.get_children():
			if ch is Node3D:
				var sn := ch as Node3D
				var h := data.get_height(sn.position)
				if not is_nan(h):
					sn.position.y = h - 0.05
					snapped += 1
	var g_crags := get_node_or_null("SteppedCliffTerraces/CliffCrags")
	if g_crags != null:
		for ch in g_crags.get_children():
			if ch is Node3D:
				var cn := ch as Node3D
				var h := data.get_height(cn.position)
				if not is_nan(h):
					cn.position.y = h - 0.45
					snapped += 1

	# 8. Apply live HD-2D pixel materials in the Godot Editor viewport (visual only, zero physics nodes added!)
	mcp_apply_editor_materials()
	return {
		"ok": true,
		"removed_old_nodes": removed,
		"regions": data.get_region_count(),
		"height_range": str(data.get_height_range()),
		"snapped_props": snapped,
	}

func mcp_apply_editor_materials() -> String:
	_init_materials()
	_install_v2_decomposed_materials()
	for grp_nm in ["BaseGround", "SteppedCliffTerraces", "StoneTerracesAndStairs", "PeakLandmarks", "QinglanTown", "ValleyLandmarks", "HeroTrees", "VolumetricShrubs"]:
		var g := get_node_or_null(grp_nm)
		if g != null:
			_apply_pbr_overrides(g, false)
	return "APPLIED_EDITOR_HD2D_MATERIALS_OK"
