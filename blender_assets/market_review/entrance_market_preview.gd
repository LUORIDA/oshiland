extends SceneTree

const OUTPUT = "C:/Users/Administrator/.codex/visualizations/2026/12/08/01a254ae-ad6f-7963-8f27-088a0ca8e938/"

func _initialize() -> void:
	call_deferred("_review")

func _review() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var player: CultivatorPlayer = main.player
	player.set_physics_process(false)
	await physics_frame
	for stall_name in ["EntranceTeaStall", "EntranceProduceStall"]:
		var stall := main.world_builder.get_node(stall_name) as Node3D
		var space := stall.get_world_3d().direct_space_state
		var feet := 0
		for x in [-1.47, 1.47]:
			for z in [-0.85, 0.88]:
				var from := stall.to_global(Vector3(x, 0.22, z))
				var to := from - Vector3.UP * 0.62
				var body := stall.get_node("StallCollider") as StaticBody3D
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [body.get_rid()]))
				feet += int(not hit.is_empty())
		var front := stall.to_global(Vector3(-0.35, 0.52, 1.45))
		var counter := stall.to_global(Vector3(-0.35, 0.52, 0.40))
		var collider := space.intersect_ray(PhysicsRayQueryParameters3D.create(front, counter))
		var blocked: bool = not collider.is_empty() and collider["collider"].get_parent() == stall
		print(stall_name, " position=", stall.position, " yaw=", stall.rotation_degrees.y, " supported_feet=", feet, "/4 collider=", blocked)
	var walk_test := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.55
	walk_test.shape = capsule
	walk_test.exclude = [player.get_rid()]
	var road_start := Vector3(-0.39, -5.69, 21.84)
	var road_end := Vector3(5.20, -5.69, 29.00)
	var roadway_clear := 0
	var space := player.get_world_3d().direct_space_state
	for i in range(1, 20):
		var t := float(i) / 20.0
		var point := road_start.lerp(road_end, t)
		point.x += 1.15 * sin(t * PI)
		walk_test.transform = Transform3D(Basis.IDENTITY, point)
		roadway_clear += int(space.intersect_shape(walk_test, 1).is_empty())
	print("MARKET_ROAD_POINTS_CLEAR=", roadway_clear, "/19")
	player.global_position = Vector3(3.85, -6.48, 26.5)
	player.hero_yaw = deg_to_rad(85.0)
	player._update_hero_sprite(true)
	player.sword_root.global_position = player._get_follow_sword_pos()
	await _shot(player, "entrance_market.png", Vector3(5.15, -5.3, 23.75), -16.0, 29.0, 35.0)
	await _shot(player, "entrance_market_front.png", Vector3(7.12, -5.4, 24.1), -45.0, 25.0, 27.0)
	quit()

func _shot(player: CultivatorPlayer, file: String, pivot: Vector3, yaw: float, pitch: float, distance: float) -> void:
	player.cam_yaw = deg_to_rad(yaw)
	player.cam_pitch = deg_to_rad(pitch)
	player.cam_dist = distance
	player.camera_pivot.position = pivot
	player._apply_camera_offset(true)
	for i in range(48):
		await process_frame
	var result := root.get_texture().get_image().save_png(OUTPUT + file)
	print("MARKET_SCREENSHOT ", file, " error=", result)

