extends SceneTree

const REVIEW_DIR := "d:/project/XianxiaHD2D/blender_assets/market_review/"
const STAGE := Vector3(120.0, 2.0, 120.0)

func _initialize() -> void:
	call_deferred("_run")

func _apply_pixel_materials(wb: XianxiaWorldBuilder, root_node: Node) -> void:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for si in range(mi.mesh.get_surface_count()):
					var src := mi.mesh.surface_get_material(si)
					var mname := src.resource_name if src != null else ""
					var resolved: Material = wb._resolve_material(mname, mi.name)
					if resolved != null:
						mi.set_surface_override_material(si, resolved)
					else:
						push_warning("UNMAPPED_MAT mesh=%s mat=%s" % [mi.name, mname])
					if mname == "Mat_True3D_Grass":
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for c in n.get_children():
			stack.append(c)

func _load_review_glb(wb: XianxiaWorldBuilder, filename: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(REVIEW_DIR + filename, state)
	if err != OK:
		push_error("Failed to load review GLB %s err=%d" % [filename, err])
		return null
	var scene := doc.generate_scene(state) as Node3D
	if scene != null:
		_apply_pixel_materials(wb, scene)
	return scene

func _build_stage(wb: XianxiaWorldBuilder) -> Node3D:
	var stage := Node3D.new()
	stage.name = "PixelReviewStage"
	stage.position = STAGE
	wb.add_child(stage)

	# Quiet sunlit pixel-meadow surround + warm bluestone review plinth (zero clutter!)
	var meadow_mi := MeshInstance3D.new()
	var meadow_pm := PlaneMesh.new()
	meadow_pm.size = Vector2(90.0, 90.0)
	meadow_mi.mesh = meadow_pm
	var meadow_mat := ShaderMaterial.new()
	meadow_mat.shader = load("res://shaders/pixel_craft.gdshader")
	meadow_mat.set_shader_parameter("paint", load("res://assets/textures/pixel/meadow.png"))
	meadow_mat.set_shader_parameter("dye", Color("d2dfb8"))
	meadow_mat.set_shader_parameter("repeats", 0.22)
	meadow_mi.material_override = meadow_mat
	meadow_mi.position = Vector3(0.0, -0.02, 0.0)
	stage.add_child(meadow_mi)

	var pad_mi := MeshInstance3D.new()
	var pad_bm := BoxMesh.new()
	pad_bm.size = Vector3(16.0, 0.05, 11.0)
	pad_mi.mesh = pad_bm
	pad_mi.material_override = wb.mat_pavers
	pad_mi.position = Vector3(0.0, -0.025, 0.5)
	stage.add_child(pad_mi)
	return stage

func _shot(player: CultivatorPlayer, file: String, pivot: Vector3, yaw_deg: float, pitch_deg: float, dist: float) -> void:
	player.cam_yaw = deg_to_rad(yaw_deg)
	player.cam_pitch = deg_to_rad(pitch_deg)
	player.cam_dist = dist
	player.camera_pivot.position = pivot
	player._apply_camera_offset(true)
	for _i in range(18):
		await process_frame
	var img := root.get_texture().get_image()
	var err := img.save_png(REVIEW_DIR + file)
	print("PIXEL_REVIEW_SHOT file=%s err=%d size=%dx%d" % [file, err, img.get_width(), img.get_height()])

func _place_hero(player: CultivatorPlayer, pos: Vector3, facing_deg: float = 0.0) -> void:
	player.global_position = pos
	player.hero_yaw = deg_to_rad(facing_deg)
	player._update_hero_sprite(true)
	if player.sword_root != null:
		player.sword_root.global_position = player._get_follow_sword_pos()

func _run() -> void:
	# Ensure crisp 1600x900 native game resolution
	root.size = Vector2i(1600, 900)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame

	# Force Pixel Landscape style ON + crisp no-blur review camera
	main.set_pixel_style(true)
	var wb: XianxiaWorldBuilder = main.world_builder
	var player: CultivatorPlayer = main.player
	player.set_physics_process(false)
	player.set_process(false)
	if main.shared_cam_attr != null:
		main.shared_cam_attr.dof_blur_far_enabled = false
		main.shared_cam_attr.dof_blur_near_enabled = false
	# Hide any CanvasLayer UI cleanly for pure art review
	for child in main.find_children("*", "CanvasLayer", true, false):
		(child as CanvasLayer).visible = false

	var stage := _build_stage(wb)

	# 1. Courtyard Wall standalone Pixel Landscape review (full asset + full hero head-to-boots!)
	var wall := _load_review_glb(wb, "market_courtyard_wall.glb")
	stage.add_child(wall)
	_place_hero(player, STAGE + Vector3(-2.30, 0.0, 1.05), -18.0)
	await _shot(player, "market_courtyard_wall_pixel_review.png", STAGE + Vector3(-0.35, 0.90, 0.25), -20.0, 22.0, 12.2)
	wall.queue_free()
	await process_frame

	# 2. Woodshed standalone Pixel Landscape review
	var shed := _load_review_glb(wb, "market_woodshed.glb")
	stage.add_child(shed)
	_place_hero(player, STAGE + Vector3(-1.95, 0.0, 0.95), -18.0)
	await _shot(player, "market_woodshed_pixel_review.png", STAGE + Vector3(-0.25, 1.02, 0.20), -22.0, 21.0, 11.4)
	shed.queue_free()
	await process_frame

	# 3. Rear Cottage standalone Pixel Landscape review
	var cottage := _load_review_glb(wb, "market_cottage.glb")
	stage.add_child(cottage)
	_place_hero(player, STAGE + Vector3(-2.70, 0.0, 2.55), -14.0)
	await _shot(player, "market_cottage_pixel_review.png", STAGE + Vector3(-0.15, 1.72, 0.45), -20.0, 23.0, 17.5)
	cottage.queue_free()
	await process_frame

	# 4. Full Trio Lineup at actual gameplay distance (pitch=23 deg, yaw=-16 deg) with hero_ws scale reference
	var w2 := _load_review_glb(wb, "market_courtyard_wall.glb")
	var s2 := _load_review_glb(wb, "market_woodshed.glb")
	var c2 := _load_review_glb(wb, "market_cottage.glb")
	w2.position = Vector3(-4.6, 0.0, 0.8)
	s2.position = Vector3(-0.8, 0.0, 0.6)
	c2.position = Vector3(3.8, 0.0, -0.3)
	stage.add_child(w2)
	stage.add_child(s2)
	stage.add_child(c2)
	_place_hero(player, STAGE + Vector3(-0.8, 0.0, 2.75), -16.0)
	await _shot(player, "enclosure_trio_pixel_gameplay.png", STAGE + Vector3(0.0, 1.65, 0.45), -16.0, 23.0, 21.5)

	print("PIXEL_REVIEW_COMPLETE")
	quit()
