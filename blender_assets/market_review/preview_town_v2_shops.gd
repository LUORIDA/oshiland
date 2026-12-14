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
					if mname == "Mat_True3D_Grass" or mname == "Mat_ParapetShrub":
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

func _add_warm_point_light(parent: Node3D, local_pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = local_pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = rng
	light.omni_attenuation = 1.65
	light.shadow_enabled = false
	parent.add_child(light)
	return light

func _build_stage(wb: XianxiaWorldBuilder) -> Node3D:
	var stage := Node3D.new()
	stage.name = "PixelReviewStage"
	stage.position = STAGE
	wb.add_child(stage)

	# Quiet sunlit pixel-meadow surround + warm bluestone review plinth (zero clutter)
	var meadow_mi := MeshInstance3D.new()
	var meadow_pm := PlaneMesh.new()
	meadow_pm.size = Vector2(96.0, 96.0)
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
	pad_bm.size = Vector3(18.0, 0.05, 13.0)
	pad_mi.mesh = pad_bm
	pad_mi.material_override = wb.mat_pavers
	pad_mi.position = Vector3(0.0, -0.025, 0.8)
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
	for child in main.find_children("*", "CanvasLayer", true, false):
		(child as CanvasLayer).visible = false

	var stage := _build_stage(wb)

	# 1. shop_blacksmith standalone Pixel Landscape close-up + full uncropped hero_ws
	var smith := _load_review_glb(wb, "shop_blacksmith.glb")
	stage.add_child(smith)
	# Warm zero-shadow firebox ember light + twin eave lantern bounce (matching live gameplay lighting)
	_add_warm_point_light(smith, Vector3(-1.55, 1.44, -0.05), Color(1.0, 0.44, 0.12), 3.1, 5.4)
	_add_warm_point_light(smith, Vector3(-2.16, 2.24, 1.98), Color(1.0, 0.72, 0.34), 1.15, 4.2)
	_add_warm_point_light(smith, Vector3(2.16, 2.24, 1.98), Color(1.0, 0.72, 0.34), 1.15, 4.2)
	_place_hero(player, STAGE + Vector3(-2.85, 0.0, 2.30), -14.0)
	await _shot(player, "shop_blacksmith_pixel_review.png", STAGE + Vector3(-0.22, 1.56, 0.45), -18.0, 20.0, 17.2)
	smith.queue_free()
	await process_frame

	# 2. shop_general standalone Pixel Landscape close-up + full uncropped hero_ws
	var gen := _load_review_glb(wb, "shop_general.glb")
	stage.add_child(gen)
	_add_warm_point_light(gen, Vector3(-1.96, 2.20, 1.98), Color(1.0, 0.72, 0.34), 1.25, 4.4)
	_add_warm_point_light(gen, Vector3(1.96, 2.20, 1.98), Color(1.0, 0.72, 0.34), 1.25, 4.4)
	_add_warm_point_light(gen, Vector3(0.0, 2.15, 0.25), Color(1.0, 0.80, 0.52), 0.75, 4.5)
	_place_hero(player, STAGE + Vector3(-2.70, 0.0, 2.30), -14.0)
	await _shot(player, "shop_general_pixel_review.png", STAGE + Vector3(-0.18, 1.56, 0.45), -18.0, 20.0, 16.6)
	gen.queue_free()
	await process_frame

	# 3. town_parapet_mid + town_parapet seamless 2-bay modular join + lantern pier + hero_ws
	var p_mid := _load_review_glb(wb, "town_parapet_mid.glb")
	var p_end := _load_review_glb(wb, "town_parapet.glb")
	p_mid.position = Vector3(-1.42, 0.0, 0.0)
	p_end.position = Vector3(1.42, 0.0, 0.0)
	stage.add_child(p_mid)
	stage.add_child(p_end)
	_add_warm_point_light(p_end, Vector3(1.42, 1.48, 0.0), Color(1.0, 0.70, 0.30), 1.6, 5.2)
	# Place hero directly behind the low 0.86m parapet (street side) to verify ZERO boot occlusion under 23° pitch!
	_place_hero(player, STAGE + Vector3(-0.65, 0.0, -1.25), 14.0)
	await _shot(player, "town_parapet_pixel_review.png", STAGE + Vector3(0.15, 0.72, -0.15), -20.0, 22.0, 11.4)
	p_mid.queue_free()
	p_end.queue_free()
	await process_frame

	# 4. Full Step-2 West Main Street Gameplay Composition (2 shops in back with cozy alley gap, 2-bay parapet in foreground, hero strolling street)
	var smith2 := _load_review_glb(wb, "shop_blacksmith.glb")
	var gen2 := _load_review_glb(wb, "shop_general.glb")
	var pm2 := _load_review_glb(wb, "town_parapet_mid.glb")
	var pe2 := _load_review_glb(wb, "town_parapet.glb")
	smith2.position = Vector3(-3.00, 0.0, -2.10)
	gen2.position = Vector3(2.90, 0.0, -2.10)
	pm2.position = Vector3(-2.00, 0.0, 3.60)
	pe2.position = Vector3(0.84, 0.0, 3.60)
	stage.add_child(smith2)
	stage.add_child(gen2)
	stage.add_child(pm2)
	stage.add_child(pe2)
	_add_warm_point_light(smith2, Vector3(-1.55, 1.44, -0.05), Color(1.0, 0.44, 0.12), 3.1, 5.4)
	_add_warm_point_light(smith2, Vector3(-2.16, 2.24, 1.98), Color(1.0, 0.72, 0.34), 1.15, 4.2)
	_add_warm_point_light(smith2, Vector3(2.16, 2.24, 1.98), Color(1.0, 0.72, 0.34), 1.15, 4.2)
	_add_warm_point_light(gen2, Vector3(-1.96, 2.20, 1.98), Color(1.0, 0.72, 0.34), 1.25, 4.4)
	_add_warm_point_light(gen2, Vector3(1.96, 2.20, 1.98), Color(1.0, 0.72, 0.34), 1.25, 4.4)
	_add_warm_point_light(pe2, Vector3(1.42, 1.48, 0.0), Color(1.0, 0.70, 0.30), 1.6, 5.2)
	_place_hero(player, STAGE + Vector3(-0.20, 0.0, 1.45), -16.0)
	await _shot(player, "town_v2_step2_trio_gameplay.png", STAGE + Vector3(0.0, 1.55, 0.45), -16.0, 23.0, 22.0)

	print("TOWN_V2_STEP2_PIXEL_REVIEW_COMPLETE")
	quit()
