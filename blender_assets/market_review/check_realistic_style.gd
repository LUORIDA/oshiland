extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1600, 900)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.set_pixel_style(false)
	var player: CultivatorPlayer = main.player
	player.set_physics_process(false)
	player.set_process(false)
	for child in main.find_children("*", "CanvasLayer", true, false):
		(child as CanvasLayer).visible = false
	player.global_position = Vector3(-5.80, -6.50, 32.80)
	player.hero_yaw = deg_to_rad(-16.0)
	player._update_hero_sprite(true)
	player.cam_yaw = deg_to_rad(-16.0)
	player.cam_pitch = deg_to_rad(23.0)
	player.cam_dist = 20.5
	player.camera_pivot.position = Vector3(-5.80, -4.75, 32.40)
	player._apply_camera_offset(true)
	for _i in range(18):
		await process_frame
	var err := root.get_texture().get_image().save_png("d:/project/XianxiaHD2D/blender_assets/verification/market_west_realistic.png")
	print("REALISTIC_CHECK_SHOT err=%d" % err)
	quit()
