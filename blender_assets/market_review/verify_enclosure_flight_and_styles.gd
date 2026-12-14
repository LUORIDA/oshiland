extends SceneTree

const OUT_DIR := "d:/project/XianxiaHD2D/blender_assets/verification/"

func _initialize() -> void:
	call_deferred("_run")

func _shot(player: CultivatorPlayer, file: String, pivot: Vector3, yaw_deg: float, pitch_deg: float, dist: float) -> void:
	player.cam_yaw = deg_to_rad(yaw_deg)
	player.cam_pitch = deg_to_rad(pitch_deg)
	player.cam_dist = dist
	player.camera_pivot.position = pivot
	player._apply_camera_offset(true)
	for _i in range(18):
		await process_frame
	var img := root.get_texture().get_image()
	var err := img.save_png(OUT_DIR + file)
	print("FLIGHT_BACKSIDE_SHOT file=%s err=%d" % [file, err])

func _run() -> void:
	root.size = Vector2i(1600, 900)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.set_pixel_style(true)
	var player: CultivatorPlayer = main.player
	player.set_physics_process(false)
	player.set_process(false)
	if main.shared_cam_attr != null:
		main.shared_cam_attr.dof_blur_far_enabled = false
		main.shared_cam_attr.dof_blur_near_enabled = false
	for child in main.find_children("*", "CanvasLayer", true, false):
		(child as CanvasLayer).visible = false

	# Sword-flight elevated rear-east angle looking across the backs of Cottage, Woodshed, Inn & Walls!
	await _shot(player, "market_enclosure_flight_back.png", Vector3(17.5, -5.0, 26.5), 118.0, 28.0, 21.5)
	# Also test live style toggle -> Original Realistic mode on market_lane angle to verify dual-style intact!
	main.set_pixel_style(false)
	player.global_position = Vector3(7.28, -6.48, 30.45)
	player.hero_yaw = deg_to_rad(-16.0)
	player._update_hero_sprite(true)
	await _shot(player, "market_lane_realistic_check.png", Vector3(7.28, -5.1, 30.45), -16.0, 23.0, 23.0)
	quit()
