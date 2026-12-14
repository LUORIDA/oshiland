extends SceneTree

const OUT_DIR = "d:/project/XianxiaHD2D/blender_assets/market_review/"

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var player: CultivatorPlayer = main.player
	player.set_physics_process(false)
	await physics_frame
	await physics_frame

	var wb: Node3D = main.world_builder
	var space := player.get_world_3d().direct_space_state

	# 1. Verify all 5 stalls: 4/4 grounded feet + solid interior collider
	for stall_name in ["EntranceTeaStall", "EntranceProduceStall", "MarketSnackStall", "MarketBlacksmithStall", "MarketGoodsStall"]:
		var stall := wb.get_node_or_null(stall_name) as Node3D
		if stall == null:
			print("ERROR_MISSING_NODE: ", stall_name)
			continue
		var body := stall.get_node("StallCollider") as StaticBody3D
		var feet := 0
		for x in [-1.47, 1.47]:
			for z in [-0.85, 0.88]:
				var from := stall.to_global(Vector3(x, 0.25, z))
				var to := from - Vector3.UP * 0.65
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [body.get_rid()]))
				feet += int(not hit.is_empty())
		var front := stall.to_global(Vector3(-0.35, 0.55, 1.45))
		var inside := stall.to_global(Vector3(-0.35, 0.55, 0.25))
		var col := space.intersect_ray(PhysicsRayQueryParameters3D.create(front, inside))
		var blocked: bool = (not col.is_empty()) and (col["collider"].get_parent() == stall)
		print("STALL_CHECK ", stall_name, " pos=", stall.position.snapped(Vector3(0.01,0.01,0.01)),
			  " yaw=", snappedf(stall.rotation_degrees.y, 0.1), " feet=", feet, "/4 solid=", blocked)

	# 2. Verify Archway center pass-through AND Camphor Tree plaza ring walkability!
	var walk_test := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.55
	walk_test.shape = cap
	walk_test.exclude = [player.get_rid()]

	var arch := wb.get_node_or_null("MarketEntranceArchway") as Node3D
	var arch_clear := false
	if arch != null:
		walk_test.transform = Transform3D(Basis.IDENTITY, arch.to_global(Vector3(0.0, 0.90, 0.0)))
		arch_clear = space.intersect_shape(walk_test, 1).is_empty()
	print("ARCHWAY_CENTER_WALKABLE=", arch_clear)

	var ring_clear := 0
	for k in range(12):
		var a := float(k) * (TAU / 12.0)
		var pt := Vector3(4.15 + cos(a) * 3.10, -5.60, 31.65 + sin(a) * 3.10)
		walk_test.transform = Transform3D(Basis.IDENTITY, pt)
		ring_clear += int(space.intersect_shape(walk_test, 1).is_empty())
	print("CAMPHOR_PLAZA_RING_CLEAR=", ring_clear, "/12")

	# Check roadway from P2 -> through Archway -> North Plaza edge -> SE Departure Gate
	var waypoints := [
		Vector3(-0.20, -5.60, 22.10),
		Vector3( 0.65, -5.60, 23.10),
		Vector3( 1.25, -5.60, 23.95), # dead center under archway!
		Vector3( 2.35, -5.60, 25.80),
		Vector3( 3.20, -5.60, 27.60),
		Vector3( 0.60, -5.60, 30.80), # west plaza -> craft alley
		Vector3(-1.80, -5.60, 31.20),
		Vector3( 7.20, -5.60, 29.50), # east plaza -> food street
		Vector3( 6.80, -5.60, 35.80), # south plaza -> SE departure gate
		Vector3( 7.80, -5.60, 38.80), # open SE exit gap!
	]
	var wp_ok := 0
	for wp in waypoints:
		walk_test.transform = Transform3D(Basis.IDENTITY, wp)
		var free := space.intersect_shape(walk_test, 1).is_empty()
		wp_ok += int(free)
		if not free:
			print("BLOCKED_WAYPOINT: ", wp)
	print("MARKET_WAYPOINTS_CLEAR=", wp_ok, "/", waypoints.size())

	# 3. Position hero in plaza & capture 6 multi-angle HD-2D screenshots + live FPS!
	player.global_position = Vector3(3.10, -6.48, 28.25)
	player.hero_yaw = deg_to_rad(15.0)
	player._update_hero_sprite(true)
	player.sword_root.global_position = player._get_follow_sword_pos()

	# Warm up frames & measure FPS
	for i in range(40):
		await process_frame
	print("MARKET_LIVE_FPS=", Engine.get_frames_per_second())

	# Shot 1: Wide Market Overview (Archway + Century Camphor + East Food Street + West Craft Alley + South Rim)
	await _shot(player, "ingame_overview.png", Vector3(3.6, -5.4, 30.2), -12.0, 38.0, 44.0)
	# Shot 2: Century Camphor Plaza Hero View
	await _shot(player, "ingame_camphor_plaza.png", Vector3(3.6, -4.8, 30.6), -8.0, 24.0, 22.0)
	# Shot 3: Archway Entrance + Notice Board + Tea Stall View (unobstructed!)
	player.global_position = Vector3(1.25, -6.48, 23.95)
	player._update_hero_sprite(true)
	player.sword_root.global_position = player._get_follow_sword_pos()
	await _shot(player, "ingame_archway_entry.png", Vector3(1.6, -4.6, 24.8), -12.0, 22.0, 19.5)
	# Shot 4: East Food Street (Tea + Produce + Baozi/Noodle + Outdoor Tea Tables)
	player.global_position = Vector3(8.20, -6.48, 29.60)
	player._update_hero_sprite(true)
	player.sword_root.global_position = player._get_follow_sword_pos()
	await _shot(player, "ingame_east_food_street.png", Vector3(9.6, -5.1, 29.6), -35.0, 24.0, 20.5)
	# Shot 5: West Craft Alley (Notice Board + Blacksmith Forge + Cloth & Umbrella Goods Stall)
	player.global_position = Vector3(-1.85, -6.48, 31.60)
	player._update_hero_sprite(true)
	player.sword_root.global_position = player._get_follow_sword_pos()
	await _shot(player, "ingame_west_craft_alley.png", Vector3(-3.0, -5.0, 31.2), 38.0, 24.0, 20.5)
	# Shot 6: Real Live Gameplay Camera behind hero on South Plaza checking zero sightline obstruction!
	player.global_position = Vector3(4.10, -6.48, 34.40)
	player.hero_yaw = deg_to_rad(180.0)
	player._update_hero_sprite(true)
	player.sword_root.global_position = player._get_follow_sword_pos()
	await _shot(player, "ingame_gameplay_cam.png", Vector3(4.10, -5.10, 33.40), 0.0, 30.0, 24.0)
	# Shot 7: Macro Camphor Foliage Closeup (inspect individual veined waxy leaves & depth!)
	await _shot(player, "ingame_camphor_leaves_closeup.png", Vector3(4.15, -2.55, 31.65), -14.0, 24.0, 12.5)
	# Shot 8: South Fence & SE Departure Gate Check (exact angle matching user's screenshot!)
	player.global_position = Vector3(7.10, -6.48, 36.85)
	player.hero_yaw = deg_to_rad(0.0)
	player._update_hero_sprite(true)
	player.sword_root.global_position = player._get_follow_sword_pos()
	await _shot(player, "ingame_south_fence_check.png", Vector3(6.40, -5.60, 35.40), 0.0, 26.0, 22.0)

	print("MORTAL_MARKET_VERIFY_DONE")
	quit()

func _shot(player: CultivatorPlayer, file: String, pivot: Vector3, yaw: float, pitch: float, distance: float) -> void:
	player.cam_yaw = deg_to_rad(yaw)
	player.cam_pitch = deg_to_rad(pitch)
	player.cam_dist = distance
	player.camera_pivot.position = pivot
	player._apply_camera_offset(true)
	for i in range(24):
		await process_frame
	var err := root.get_texture().get_image().save_png(OUT_DIR + file)
	print("SHOT ", file, " err=", err, " fps=", Engine.get_frames_per_second())
