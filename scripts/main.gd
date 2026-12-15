extends Node3D

var world_builder: XianxiaWorldBuilder
var player: CultivatorPlayer
var network_manager: XianxiaNetworkManager
var dialogue_ui: Node = null
var shared_cam_attr: CameraAttributesPractical

func _ready() -> void:
	var user_args := OS.get_cmdline_user_args()
	var run_server := false
	var run_bot := false
	var run_mp_test := false
	var run_offline := false
	var srv_port := XianxiaNetworkManager.DEFAULT_PORT
	var srv_max_players := XianxiaNetworkManager.DEFAULT_MAX_PLAYERS
	var srv_data_dir := ""
	var connect_addr := ""
	var cli_login := ""

	for a in user_args:
		if a == "--server":
			run_server = true
		elif a == "--bot":
			run_bot = true
		elif a == "--test-multiplayer":
			run_mp_test = true
		elif a == "--offline":
			run_offline = true
		elif a.begins_with("--port="):
			srv_port = maxi(1, int(a.substr("--port=".length())))
		elif a.begins_with("--max-players="):
			srv_max_players = clampi(int(a.substr("--max-players=".length())), 2, 64)
		elif a.begins_with("--data-dir="):
			srv_data_dir = a.substr("--data-dir=".length())
		elif a.begins_with("--connect="):
			connect_addr = a.substr("--connect=".length())
		elif a.begins_with("--login="):
			cli_login = a.substr("--login=".length())

	# 1. Pure Dedicated Headless Server Mode (for Alibaba Cloud Ubuntu 24.04 ECS: ZERO 3D/textures/audio, <60MB RAM!)
	if run_server:
		network_manager = XianxiaNetworkManager.new()
		add_child(network_manager)
		var err := network_manager.start_dedicated_server(srv_port, srv_max_players, srv_data_dir)
		if err != OK:
			get_tree().quit(1)
		return

	# 2. Headless Automated Bot Client (for real UDP multi-process E2E verification!)
	if run_bot:
		network_manager = XianxiaNetworkManager.new()
		network_manager.is_headless_bot = true
		network_manager.persistence_enabled = true
		add_child(network_manager)
		var parsed := _parse_host_port(connect_addr if connect_addr != "" else XianxiaNetworkManager.DEFAULT_SERVER_HOST, srv_port)
		var cred := _parse_login_arg(cli_login, "oshidi", "123456")
		network_manager.login_with_password(parsed["host"], parsed["port"], cred["user"], cred["pass"])
		_run_headless_bot_script()
		return

	_setup_environment()
	_setup_lighting()
	_setup_hd2d_vignette()
	var is_auto_test := run_mp_test or _has_automated_test_arg(user_args)

	world_builder = XianxiaWorldBuilder.new()
	add_child(world_builder)
	world_builder.build_world()


	# Place hero cleanly on the symmetrical 0° Wudang Taiji Courtyard right wing!
	player = CultivatorPlayer.new()
	player.position = Vector3(3.60, 0.02, 0.90)
	player.cam_yaw = CultivatorPlayer.GROUND_LOCKED_YAW
	player.cam_pitch = CultivatorPlayer.GROUND_LOCKED_PITCH
	player.cam_dist = 19.2
	player.ground_cam_dist = 19.2
	player.cam_attributes = shared_cam_attr
	add_child(player)
	player.add_to_group("market_visitor")

	network_manager = XianxiaNetworkManager.new()
	network_manager.persistence_enabled = not is_auto_test
	add_child(network_manager)
	network_manager.attach_scene_context(player, self)
	if DisplayServer.get_name() != "headless":
		var dlg_script := load("res://scripts/wuxia_dialogue_ui.gd") as GDScript
		if dlg_script != null and dlg_script.can_instantiate():
			dialogue_ui = dlg_script.new()
			dialogue_ui.name = "WuxiaDialogueUI"
			add_child(dialogue_ui)
			dialogue_ui.bind_context(player, network_manager)
			network_manager.dialogue_ui = dialogue_ui
	if not is_auto_test and DisplayServer.get_name() != "headless":
		network_manager.install_settings()
	if network_manager.persistence_enabled and cli_login == "":
		# Restore exact last logout position & character right on Frame 0 (zero flash!)
		network_manager.apply_local_save_to_player(player)

	if run_mp_test:
		var parsed := _parse_host_port(connect_addr if connect_addr != "" else XianxiaNetworkManager.DEFAULT_SERVER_HOST, srv_port)
		var cred := _parse_login_arg(cli_login, "oshimei", "123456")
		_run_multiplayer_e2e_test(parsed["host"], parsed["port"], cred["user"], cred["pass"])
		return
	elif connect_addr != "":
		var parsed := _parse_host_port(connect_addr, srv_port)
		network_manager.saved_host = parsed["host"]
		network_manager.saved_port = parsed["port"]
		var cred := _parse_login_arg(cli_login, "", "")
		network_manager.start_client_auth_flow(cred["user"], cred["pass"])
	elif not run_offline and not is_auto_test:
		# Private invite-only account login (auto-relogin if saved session token exists, otherwise shows Xianxia Login Panel!)
		var cred := _parse_login_arg(cli_login, "", "")
		network_manager.start_client_auth_flow(cred["user"], cred["pass"])

	_check_screenshot_arg()

func _parse_login_arg(raw: String, fallback_user: String, fallback_pass: String) -> Dictionary:
	var s := raw.strip_edges()
	if s == "":
		return {"user": fallback_user, "pass": fallback_pass}
	var colon := s.find(":")
	if colon > 0:
		return {"user": s.substr(0, colon), "pass": s.substr(colon + 1)}
	return {"user": s, "pass": fallback_pass}

func _has_automated_test_arg(args: PackedStringArray) -> bool:
	for a in args:
		if (
			a.begins_with("--screenshot=") or
			a.begins_with("--hero-closeup=") or
			a.begins_with("--attack-closeup=") or
			a.begins_with("--flight-closeup=") or
			a.begins_with("--cliff-side=") or
			a.begins_with("--shadow-perp=") or
			a.begins_with("--test-")
		):
			return true
	return false

func _parse_host_port(raw: String, fallback_port: int) -> Dictionary:
	var s := raw.strip_edges()
	if s == "":
		return {"host": "127.0.0.1", "port": fallback_port}
	var colon := s.rfind(":")
	if colon > 0 and colon < s.length() - 1:
		return {"host": s.substr(0, colon), "port": maxi(1, int(s.substr(colon + 1)))}
	return {"host": s, "port": fallback_port}

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	# Warm Golden Sunrise Sky with Cool Azure High-Altitude Shadows (《逸剑风云决》 HD-2D Harmony!)
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.39, 0.60)
	sky_mat.sky_horizon_color = Color(0.99, 0.82, 0.58)
	sky_mat.ground_horizon_color = Color(0.76, 0.84, 0.90)
	sky_mat.ground_bottom_color = Color(0.38, 0.52, 0.68)
	sky_mat.sun_angle_max = 16.0
	sky_mat.sun_curve = 0.048
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.44
	env.ambient_light_sky_contribution = 0.92

	# 1. AgX Cinematic Tonemapping + cohesive 《逸剑风云决》 warm-sun vs deep-cool-shadow film grading
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.06
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.18
	env.adjustment_saturation = 1.16

	# 2. Silky Painterly SSAO (deep crisp grounding shadows under every balustrade, boulder & tree!)
	env.ssao_enabled = true
	env.ssao_radius = 1.38
	env.ssao_intensity = 1.28
	env.ssao_power = 1.38
	env.ssao_detail = 0.06
	env.ssao_horizon = 0.14
	env.ssao_sharpness = 0.72
	env.ssao_light_affect = 0.22
	env.ssil_enabled = false
	env.sdfgi_enabled = false

	# 3. Warm HD-2D Sunrise Halation & Bloom (lanterns, Taiji gold lines, jade flying sword glow!)
	env.glow_enabled = true
	env.glow_intensity = 0.48
	env.glow_strength = 0.84
	env.glow_bloom = 0.14
	env.glow_hdr_threshold = 1.02

	# 4. Crisp Cool-Mist Mountain Valley Haze
	env.fog_enabled = true
	env.fog_light_color = Color("#b4cdd1")
	env.fog_light_energy = 0.86
	env.fog_density = 0.00145
	env.fog_sky_affect = 0.26
	env.fog_height = -12.0
	env.fog_height_density = 0.012

	we.environment = env

	# Authentic 《逸剑风云决》 Strong Dual-Sided Tilt-Shift Miniature Depth-of-Field
	shared_cam_attr = CameraAttributesPractical.new()
	shared_cam_attr.dof_blur_near_enabled = true
	shared_cam_attr.dof_blur_near_distance = 12.2
	shared_cam_attr.dof_blur_near_transition = 6.0
	shared_cam_attr.dof_blur_far_enabled = true
	shared_cam_attr.dof_blur_far_distance = 32.7
	shared_cam_attr.dof_blur_far_transition = 14.0
	shared_cam_attr.dof_blur_amount = 0.044
	we.camera_attributes = shared_cam_attr

	add_child(we)

func _setup_lighting() -> void:
	# 4-Split 4096px PCF13 Key Sun -> silky zero-sawtooth shadows across every stair tread & balustrade!
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#ffe0a4")
	sun.light_energy = 2.52
	sun.light_angular_distance = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 48.0
	sun.directional_shadow_split_1 = 0.14
	sun.directional_shadow_split_2 = 0.32
	sun.directional_shadow_split_3 = 0.60
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.015
	sun.shadow_normal_bias = 0.32
	sun.shadow_blur = 1.25
	sun.rotation_degrees = Vector3(-19.0, -34.0, 0.0)
	add_child(sun)

	# Zero-cost unshadowed cool-azure sky fill bounce (classic Wandering-Sword warm/cool contrast)
	var bounce := DirectionalLight3D.new()
	bounce.light_color = Color("#7daee0")
	bounce.light_energy = 0.42
	bounce.shadow_enabled = false
	bounce.rotation_degrees = Vector3(-52.0, 145.0, 0.0)
	add_child(bounce)

func _setup_hd2d_vignette() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vig_layer := CanvasLayer.new()
	vig_layer.name = "HD2DVignetteLayer"
	vig_layer.layer = 1
	var rect := ColorRect.new()
	rect.name = "VignetteOverlay"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vmat := ShaderMaterial.new()
	vmat.shader = load("res://shaders/hd2d_vignette.gdshader")
	vmat.set_shader_parameter("strength", 0.24)
	vmat.set_shader_parameter("softness", 0.52)
	rect.material = vmat
	vig_layer.add_child(rect)
	add_child(vig_layer)

func _check_screenshot_arg() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_capture_cam(arg.substr("--screenshot=".length()), Vector3(-1.2, 2.8, 0.2), -14.0, 20.0, 31.0)
			return
		elif arg.begins_with("--hero-closeup="):
			if player:
				player.position = Vector3(1.8, 0.02, 1.3)
				player.hero_yaw = deg_to_rad(42.0)
				player.walk_frame_idx = 1
				player._update_hero_sprite(true)
				if player.sword_root:
					player.sword_root.global_position = player._get_follow_sword_pos()
					player.sword_root.rotation = Vector3(deg_to_rad(-46.0), player.hero_yaw + deg_to_rad(28.0), deg_to_rad(56.0))
					player.sword_root.scale = Vector3.ONE * 0.96
			_capture_cam(arg.substr("--hero-closeup=".length()), Vector3(1.75, 0.25, 1.3), -12.0, 18.0, 7.6)
			return
		elif arg.begins_with("--attack-closeup="):
			if player:
				player.position = Vector3(0.6, 0.02, 1.2)
				player.hero_yaw = deg_to_rad(78.0)
				player._trigger_flying_sword_attack()
				# Advance to peak mid-slash crescent arc (hero pointing sword-seal + 1:1 lotus sword + cyan-gold ribbon ALL in frame!)
				for k in range(14):
					player._update_hovering_sword(0.022)
					player._update_trail()
				player._update_hero_sprite(true)
			_capture_cam(arg.substr("--attack-closeup=".length()), Vector3(2.85, 0.35, 1.2), -14.0, 20.0, 11.8)
			return
		elif arg.begins_with("--flight-closeup="):
			if player:
				player.is_flying = true
				player.sword_state = CultivatorPlayer.SwordState.FLIGHT
				player.position = Vector3(4.6, 1.35, 0.3)
				player.hero_yaw = deg_to_rad(108.0)
				player._animate_hero(0.016, 0.0)
				if player.sword_root:
					var fwd_f := Vector3(sin(player.hero_yaw), 0.0, cos(player.hero_yaw))
					var hover_y := 0.24 + sin(player.anim_timer * 3.4) * 0.08
					player.sword_root.global_position = player.position - fwd_f * 0.26 + Vector3(0.0, hover_y - 0.03, 0.0)
					player.sword_root.rotation = Vector3(deg_to_rad(-3.0), player.hero_yaw, 0.0)
					player.sword_root.scale = Vector3.ONE * 1.28
					player.sword_aura_ring.visible = true
			_capture_cam(arg.substr("--flight-closeup=".length()), Vector3(4.5, 1.45, 0.3), -16.0, 16.0, 7.6)
			return
		elif arg.begins_with("--cliff-side="):
			_capture_cam(arg.substr("--cliff-side=".length()), Vector3(1.4, 1.0, 0.0), 58.0, 20.0, 28.0)
			return
		elif arg.begins_with("--shadow-perp="):
			# Exact worst-case 90° camera-to-sun angle (sun yaw = -34° -> cam yaw = +56°): proves shadow NEVER vanishes!
			if player:
				player.position = Vector3(1.5, 0.02, 1.0)
				player.hero_yaw = deg_to_rad(132.0)
				player.walk_frame_idx = 2
				player._update_hero_sprite(true)
				if player.sword_root:
					player.sword_root.global_position = player._get_follow_sword_pos()
					player.sword_root.rotation = Vector3(deg_to_rad(-46.0), player.hero_yaw + deg_to_rad(28.0), deg_to_rad(56.0))
					player.sword_root.scale = Vector3.ONE * 0.96
			_capture_cam(arg.substr("--shadow-perp=".length()), Vector3(1.8, 0.25, 0.8), 56.0, 22.0, 9.2)
			return
		elif arg == "--test-stairs-jump":
			_run_stairs_and_jump_test()
			return
		elif arg == "--test-plan-b":
			_run_plan_b_camera_test()
			return
		elif arg == "--test-market-tour":
			_run_market_tour()
			return
		elif arg == "--test-summit-tour":
			_run_summit_tour()
			return
		elif arg == "--test-npc-tour":
			_run_npc_tour()
			return
		elif arg == "--test-south-tour":
			_run_south_suburb_tour()
			return
		elif arg == "--test-clearing":
			_run_clearing_expansion_test()
			return
		elif arg.begins_with("--test-occlusion="):
			# Place hero tucked behind left red maple leaves & pavilion stairs to verify Reverse-Z jade silhouette reveal!
			if player:
				player.position = Vector3(-4.1, 1.32, -2.55)
				player.hero_yaw = deg_to_rad(132.0)
				player.walk_frame_idx = 1
				player._update_hero_sprite(true)
				if player.sword_root:
					player.sword_root.global_position = player._get_follow_sword_pos()
					player.sword_root.rotation = Vector3(deg_to_rad(-46.0), player.hero_yaw + deg_to_rad(28.0), deg_to_rad(56.0))
					player.sword_root.scale = Vector3.ONE * 0.96
			_capture_cam(arg.substr("--test-occlusion=".length()), Vector3(-4.2, 1.25, -2.4), -16.0, 21.0, 11.2)
			return

func _run_market_tour() -> void:
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# 1. Sweep the player's capsule from the Mountain Archway past both sides of the centered Camphor Tree (3.40, 33.40) to South Town Gate.
	for side in [-1, 1]:
		var path := PackedVector2Array([Vector2(1.40, 24.40), Vector2(1.60, 28.00)])
		if side < 0:
			path.append_array(PackedVector2Array([Vector2(1.10, 31.20), Vector2(1.10, 35.00), Vector2(2.60, 37.00)]))
		else:
			path.append_array(PackedVector2Array([Vector2(4.80, 29.80), Vector2(5.80, 33.20), Vector2(5.60, 35.80)]))
		path.append_array(PackedVector2Array([Vector2(3.80, 37.40), Vector2(3.60, 41.20)]))
		for i in range(1, path.size()):
			var origin := Vector3(path[i - 1].x, -6.44, path[i - 1].y)
			var target := Vector3(path[i].x, -6.44, path[i].y)
			var collision := KinematicCollision3D.new()
			if player.test_move(Transform3D(Basis.IDENTITY, origin), target - origin, collision):
				push_error("Market lane %d section %d blocked by %s" % [side, i, collision.get_collider().get_path()])
				get_tree().quit(1)
				return
		print("MARKET_LANE side=", side, " clear=true")
	# 2. Sweep the entire 38m East-West Ancient Town Main Street end-to-end!
	var main_street := PackedVector2Array([
		Vector2(-14.0, 33.4), Vector2(-4.0, 33.4), Vector2(0.4, 35.6),
		Vector2(5.8, 35.6), Vector2(8.6, 33.4), Vector2(12.6, 32.6), Vector2(22.0, 32.6),
	])
	for i in range(1, main_street.size()):
		var origin := Vector3(main_street[i - 1].x, -6.44, main_street[i - 1].y)
		var target := Vector3(main_street[i].x, -6.44, main_street[i].y)
		var collision := KinematicCollision3D.new()
		if player.test_move(Transform3D(Basis.IDENTITY, origin), target - origin, collision):
			push_error("Main street section %d blocked by %s" % [i, collision.get_collider().get_path()])
			get_tree().quit(1)
			return
	print("TOWN_MAINSTREET clear=true")
	if not world_builder.market_inn:
		get_tree().quit(1)
		return
	var inn_walk_ok := await _walk_inn_threshold()
	var inn := world_builder.market_inn
	for probe in [
		[Vector3(0, 0.37, 1.85), Vector3(0, 0, -1.30), "tea table"],
		[Vector3(-2.2, 0.37, 0.08), Vector3(-1.0, 0, 0), "tea shelf"],
		[Vector3(0, 0.37, -0.95), Vector3(0, 0, -2.0), "rear wall"],
		[Vector3(2.6, 0.06, 3.12), Vector3(0, 0, -1.6), "window sill"],
		[Vector3(0, 9, 0), Vector3(0, -2.5, 0), "roof"],
	]:
		var start := Transform3D(Basis.IDENTITY, inn.to_global(probe[0]))
		var hit := KinematicCollision3D.new()
		if not player.test_move(start, inn.global_basis * probe[1], hit) or not inn.is_ancestor_of(hit.get_collider()):
			push_error("Inn collision missing at %s" % probe[2])
			inn_walk_ok = false
		else:
			print("INN_SOLID ", probe[2])
	# Strict 0° orthogonal Wandering-Sword ground camera + high overview & rear check.
	for shot in [
		["inn", Vector3(12.6, -6.48, 30.8), 0.0, 22.0, 23.0],
		["hall", world_builder.market_inn.to_global(Vector3(0, 0.37, 1.85)), 0.0, 23.5, 23.0],
		["inside", world_builder.market_inn.to_global(Vector3(-1.49, 0.37, -0.6)), 0.0, 23.5, 15.0],
		["rear", Vector3(14.0, -6.4, 21.0), 152.0, 27.0, 29.0],
		["lane", Vector3(7.4, -6.48, 33.8), 0.0, 23.5, 25.0],
		["tea", Vector3(13.0, -6.48, 34.0), 0.0, 23.5, 18.0],
		["west", Vector3(-6.8, -6.48, 33.2), 0.0, 23.5, 22.0],
		["square", Vector3(4.8, -6.48, 31.2), 0.0, 44.0, 48.0],
		["fruit", Vector3(7.5, -6.48, 30.8), 0.0, 21.0, 11.0],
		["east", Vector3(14.2, -6.48, 31.8), 0.0, 23.5, 22.0],
		["gate", Vector3(4.2, -6.48, 38.2), 0.0, 23.5, 25.0],
	]:
		player.global_position = shot[1]
		player.camera_pivot.position = player.global_position + Vector3.UP * 1.2
		if shot[0] == "inn" or shot[0] == "rear":
			player.camera_pivot.position = world_builder.market_inn.to_global(Vector3(0, 2.58, 0))
		if shot[0] == "fruit":
			player.camera_pivot.position += Vector3(0.47, -1.17, -0.55)
		player.hero_yaw = deg_to_rad(132.0)
		player.cam_yaw = deg_to_rad(shot[2])
		player.cam_pitch = deg_to_rad(shot[3])
		player.cam_dist = shot[4]
		player._apply_camera_offset(true)
		player.sword_root.global_position = player._get_follow_sword_pos()
		for frame in range(12):
			await RenderingServer.frame_post_draw
		var indoors: bool = shot[0] == "hall" or shot[0] == "inside"
		if world_builder._inn_cutaway != indoors:
			push_error("Inn cutaway mismatch at %s" % shot[0])
			inn_walk_ok = false
		_save_verification("market_%s.png" % shot[0])
		print("MARKET_SHOT ", shot[0])
	get_tree().quit(0 if inn_walk_ok else 1)

func _walk_inn_threshold() -> bool:
	var inn := world_builder.market_inn
	if not inn:
		return false
	player.global_position = inn.to_global(Vector3(0, 0.12, 10.4))
	for goal in [1.82, 10.4]:
		for tick in range(165):
			await get_tree().physics_frame
			var local := inn.to_local(player.global_position)
			var distance: float = goal - local.z
			if absf(distance) < 0.09 and player.is_on_floor():
				break
			player.velocity = inn.global_basis.z * signf(distance) * player.walk_speed
			player.velocity.y = -2.5
			player.move_and_slide()
			if tick == 160 and player.get_slide_collision_count() > 0:
				for k in player.get_slide_collision_count():
					print("INN_BLOCKER ", player.get_slide_collision(k).get_collider().get_path())
		var reached := inn.to_local(player.global_position)
		print("INN_WALK goal=", goal, " reached=", reached, " floor=", player.is_on_floor())
		if absf(reached.z - goal) > 0.1 or not player.is_on_floor():
			return false
	player.velocity = Vector3.ZERO
	return true

func _run_plan_b_camera_test() -> void:
	player.set_physics_process(false)
	await get_tree().physics_frame
	# 1. Ground Mode: simulate brief RMB peek (+10°) then release -> verify auto spring-back to locked -16° & diorama framing!
	player.position = Vector3(1.8, 0.02, 0.9)
	player.hero_yaw = deg_to_rad(132.0)
	player.ground_peek_yaw = deg_to_rad(10.0)
	player.rotating_cam = false
	for i in range(60):
		player._update_hovering_sword(1.0 / 60.0)
		player._update_camera(1.0 / 60.0)
		await get_tree().process_frame
	_save_verification("verify_planb_ground.png")
	print("PLANB_GROUND yaw_deg=", snappedf(rad_to_deg(player.cam_yaw), 0.1), " pitch_deg=", snappedf(rad_to_deg(player.cam_pitch), 0.1), " fov=", snappedf(player.camera.fov, 0.1), " dist=", snappedf(player.cam_dist, 0.1))

	# 2. Flight Mode (F): soar up & orbit freely to +46° overlooking whole peak & cloud sea!
	player.is_flying = true
	player.sword_state = CultivatorPlayer.SwordState.FLIGHT
	player.position = Vector3(4.5, 4.2, 2.2)
	player.flight_cam_yaw = deg_to_rad(46.0)
	player.flight_cam_pitch = deg_to_rad(22.0)
	for i in range(70):
		player._animate_hero(1.0 / 60.0, 0.0)
		player._update_hovering_sword(1.0 / 60.0)
		player._update_camera(1.0 / 60.0)
		await get_tree().process_frame
	_save_verification("verify_planb_flight.png")
	print("PLANB_FLIGHT yaw_deg=", snappedf(rad_to_deg(player.cam_yaw), 0.1), " pitch_deg=", snappedf(rad_to_deg(player.cam_pitch), 0.1), " fov=", snappedf(player.camera.fov, 0.1), " dist=", snappedf(player.cam_dist, 0.1))
	get_tree().quit()

func _run_summit_tour() -> void:
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var shots := [
		["summit_ground",        Vector3(3.60, 0.02, 0.90),   Vector3(1.40, 1.35, -1.60),  0.0, 23.5, 24.5, 25.0],
		["summit_stairs_closeup",Vector3(3.60, 0.02, 0.90),   Vector3(1.40, 0.72, -3.95),  0.0, 24.5,  8.6, 25.0],
		["summit_pavilion",      Vector3(1.40, 1.32, -5.55),  Vector3(1.40, 3.60, -9.80),  0.0, 19.5, 18.5, 25.0],
		["summit_stele",         Vector3(4.35, 0.02, -2.05),  Vector3(5.65, 1.45, -3.45),  0.0, 18.5, 11.0, 25.0],
		["summit_cliff_stairs",  Vector3(1.40, -3.52, 15.15), Vector3(1.40, -2.20, 13.80), 0.0, 24.5, 22.5, 25.0],
		["summit_flight",        Vector3(7.40, 5.20, 3.40),   Vector3(1.40, 1.80, -3.50), 36.0, 24.0, 30.0, 32.5],
	]
	for sh in shots:
		var is_fly: bool = sh[0] == "summit_flight"
		player.is_flying = is_fly
		player.sword_state = CultivatorPlayer.SwordState.FLIGHT if is_fly else CultivatorPlayer.SwordState.FOLLOW
		player.global_position = sh[1]
		player.hero_yaw = deg_to_rad(132.0)
		player.walk_frame_idx = -1
		player._animate_hero(0.016, 0.0)
		player.camera.fov = sh[6]
		player.cam_yaw = deg_to_rad(sh[3])
		player.cam_pitch = deg_to_rad(sh[4])
		player.cam_dist = sh[5]
		player.camera_pivot.position = sh[2]
		player._apply_camera_offset(true)
		if player.sword_root:
			player.sword_root.global_position = player._get_follow_sword_pos()
		for _f in range(28):
			player._update_dynamic_tilt_shift_dof()
			await RenderingServer.frame_post_draw
		_save_verification("%s.png" % sh[0])
		print("SUMMIT_SHOT ", sh[0])
	get_tree().quit(0)

func _run_npc_tour() -> void:
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var npc_count := get_tree().get_nodes_in_group("interactive_npc").size()
	print("NPC_TOUR_COUNT=", npc_count)
	var shots := [
		["npc_summit_elder",     Vector3(1.85, 0.02, 0.65),   Vector3(0.60, 1.20, -1.00),  0.0, 23.0, 20.5, 25.0, ""],
		["npc_west_shops_signs", Vector3(-7.60, -6.48, 31.8), Vector3(-7.20, -4.75, 28.4), 0.0, 22.0, 21.5, 25.0, ""],
		["npc_plaza_life",       Vector3(7.40, -6.48, 34.4),  Vector3(6.80, -4.60, 31.4),  0.0, 23.0, 26.5, 25.0, ""],
		["npc_inn_dialogue",     Vector3(13.80, -6.48, 31.0), Vector3(13.10, -4.65, 27.9), 0.0, 22.5, 19.5, 25.0, "TownInnkeeper"],
	]
	for sh in shots:
		player.global_position = sh[1]
		player.velocity = Vector3(0.0, -3.5, 0.0)
		for _s in range(4):
			player.move_and_slide()
			await get_tree().physics_frame
		player.velocity = Vector3.ZERO
		player.hero_yaw = deg_to_rad(180.0 if sh[7] != "" else 132.0)
		player.walk_frame_idx = -1
		player._animate_hero(0.016, 0.0)
		player._update_hero_sprite(true)
		player.camera.fov = sh[6]
		player.cam_yaw = deg_to_rad(sh[3])
		player.cam_pitch = deg_to_rad(sh[4])
		player.cam_dist = sh[5]
		player.camera_pivot.position = sh[2]
		player._apply_camera_offset(true)
		if player.sword_root:
			player.sword_root.global_position = player._get_follow_sword_pos()
			player._update_hovering_sword(0.016)
		if dialogue_ui:
			if String(sh[7]) != "":
				var tgt := world_builder.get_node_or_null(String(sh[7]))
				if tgt:
					dialogue_ui.open_dialogue_with_npc(tgt, true)
					# Advance directly to last page so interactive choices are visible in the screenshot!
					var pages: Array = tgt.get("dialogue_pages")
					if pages.size() > 1:
						dialogue_ui._show_page(pages.size() - 1, true)
			else:
				dialogue_ui.close_dialogue()
		for _f in range(14):
			player._update_dynamic_tilt_shift_dof()
			await RenderingServer.frame_post_draw
		_save_verification("%s.png" % sh[0])
		print("NPC_SHOT ", sh[0])
	get_tree().quit(0)

func _run_stairs_and_jump_test() -> void:
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# 1. REAL PHYSICS STAIR-CLIMB TEST: Walk straight North (0°) along X=+1.40 from Courtyard (Y=0.0) -> Terrace (Y=1.30) -> Inside Pavilion (Y=2.205)!
	var up_dir := Vector3(0.0, 0.0, -1.0)
	player.global_position = Vector3(1.40, 0.08, -2.10)
	player.hero_yaw = atan2(up_dir.x, up_dir.z)
	player.velocity = Vector3.ZERO
	# Settle onto floor first
	for k in range(8):
		player.velocity.y = -3.0
		player.move_and_slide()
		await get_tree().physics_frame
	print("STAIR_START pos=", player.global_position, " on_floor=", player.is_on_floor())

	var mid_saved := false
	for step in range(110):
		player.velocity.x = up_dir.x * player.walk_speed
		player.velocity.z = up_dir.z * player.walk_speed
		if not player.is_on_floor():
			player.velocity.y -= player.gravity_force * (1.0 / 60.0)
		else:
			player.velocity.y = -0.2
		player.move_and_slide()
		player._animate_hero(1.0 / 60.0, 1.0)
		player._update_hovering_sword(1.0 / 60.0)
		await get_tree().physics_frame
		if step in [18, 36, 54, 72, 94, 109]:
			print("STAIR_TICK=", step, " pos=", player.global_position, " on_floor=", player.is_on_floor())
		if step == 24 and not mid_saved:
			mid_saved = true
			player.cam_yaw = deg_to_rad(0.0)
			player.cam_pitch = deg_to_rad(20.0)
			player.cam_dist = 10.5
			player.camera_pivot.position = player.global_position + Vector3(0.0, 0.25, 0.0)
			player._apply_camera_offset(true)
			for f in range(4):
				await get_tree().process_frame
			_save_verification("verify_stairs_walk.png")
			print("SAVED_STAIRS_SHOT at Y=", snappedf(player.global_position.y, 0.01))

	# 2. REAL PHYSICS JUMP TEST: Trigger Space Jump on Courtyard & capture airborne leap + grounded shadow!
	player.global_position = Vector3(2.8, 0.05, 1.0)
	player.hero_yaw = deg_to_rad(68.0)
	player.velocity = Vector3(3.6, player.jump_velocity, 0.2)
	var max_y := 0.0
	for j in range(16):
		player.velocity.y -= player.gravity_force * (1.0 / 60.0)
		player.move_and_slide()
		player._animate_hero(1.0 / 60.0, 1.0)
		player._update_hovering_sword(1.0 / 60.0)
		max_y = maxf(max_y, player.global_position.y)
		await get_tree().physics_frame
	player.cam_yaw = deg_to_rad(0.0)
	player.cam_pitch = deg_to_rad(18.0)
	player.cam_dist = 8.4
	player.camera_pivot.position = Vector3(player.global_position.x, 0.55, player.global_position.z)
	player._apply_camera_offset(true)
	for f in range(4):
		await get_tree().process_frame
	_save_verification("verify_jump.png")
	print("JUMP_PEAK_Y=", snappedf(max_y, 0.02), " cur_y=", snappedf(player.global_position.y, 0.02), " shadow_y=", snappedf(player.contact_shadow.global_position.y, 0.02))
	get_tree().quit()

func _save_verification(filename: String) -> String:
	var path := filename
	if filename.get_base_dir().is_empty():
		path = "res://blender_assets/verification".path_join(filename)
	path = ProjectSettings.globalize_path(path)
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err == OK:
		err = get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		push_error("Could not save %s (%s)" % [path, error_string(err)])
		get_tree().quit(1)
		return ""
	return path

# Sample completed frames only. Keep image readback outside the timed interval.
func _measure_view_fps() -> float:
	if not OS.get_cmdline_user_args().has("--compare-tree-lod"):
		return await _sample_rendered_frames()
	# Alternate order to reduce clock drift across separate game launches.
	var trees := get_tree().get_nodes_in_group("pine_maple_lod")
	var original := 0.0
	var adjusted := 0.0
	for bias: float in [1.0, 0.30, 0.30, 1.0]:
		for mesh: GeometryInstance3D in trees:
			mesh.lod_bias = bias
		var fps := await _sample_rendered_frames()
		if bias == 1.0:
			original += 1.0 / fps
		else:
			adjusted += 1.0 / fps
	for mesh: GeometryInstance3D in trees:
		mesh.lod_bias = 1.0
	for frame in range(24):
		await RenderingServer.frame_post_draw
	print("TREE_LOD meshes=", trees.size(), " default_fps=", snappedf(2.0 / original, 0.1),
		" adjusted_fps=", snappedf(2.0 / adjusted, 0.1))
	return 2.0 / original

func _sample_rendered_frames() -> float:
	const SAMPLE_FRAMES := 180
	for frame in range(24):
		await RenderingServer.frame_post_draw
	var durations := PackedInt64Array()
	durations.resize(SAMPLE_FRAMES)
	var start := Time.get_ticks_usec()
	var previous := start
	for frame in range(SAMPLE_FRAMES):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		durations[frame] = now - previous
		previous = now
	var elapsed := previous - start
	durations.sort()
	print("FRAME_MS p95=", durations[ceili(SAMPLE_FRAMES * 0.95) - 1] / 1000.0,
		" p99=", durations[ceili(SAMPLE_FRAMES * 0.99) - 1] / 1000.0)
	print("VIEW size=", get_viewport().size, " vsync=", DisplayServer.window_get_vsync_mode(),
		" draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" primitives=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	return SAMPLE_FRAMES * 1_000_000.0 / maxf(1.0, float(elapsed))

func _run_clearing_expansion_test() -> void:
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# 1. REAL BI-DIRECTIONAL ROUND-TRIP PHYSICS TEST:
	#    Walk ALL THE WAY UP from Mountain-Foot Clearing (Y=-6.50m) -> Lower Stairs -> Octagonal Lotus Platform (-3.55m)
	#    -> Upper Stairs -> FG Approach -> Taiji Courtyard (Y=0.00m) -> Pavilion Floor (Y=+2.205m)!
	var climb_wps := [
		Vector3(-0.39, -6.50, 21.84), # Bottom of Lower Mountain Stairs
		Vector3(-3.66, -3.55, 17.00), # Top lip of Lower Mountain Stairs
		Vector3(-4.90, -3.55, 14.64), # Center of Octagonal Lotus Platform
		Vector3(-4.60, -3.55, 12.08), # Bottom of Unified Upper Mountain Stairs
		Vector3(-3.74, -1.78,  8.12), # Midpoint of Unified Upper Mountain Stairs
		Vector3(-2.70,  0.00,  3.50), # Taiji Courtyard Floor (Y=0.00!)
		Vector3(-2.30,  0.00, -0.50), # Foot of Pavilion Stairs
		Vector3(-5.40,  2.20, -4.05), # Inside Pavilion Deck (Y=+2.205!)
	]
	player.global_position = Vector3(3.2, -6.42, 26.8)
	player.velocity = Vector3.ZERO
	for k in range(6):
		player.velocity.y = -3.0
		player.move_and_slide()
		await get_tree().physics_frame
	print("CLIMB_START pos=", player.global_position, " on_floor=", player.is_on_floor())

	var wp_idx := 0
	var stairs_shot := false
	for tick in range(520):
		if wp_idx >= climb_wps.size():
			break
		var tgt: Vector3 = climb_wps[wp_idx]
		var to_t := Vector3(tgt.x - player.global_position.x, 0.0, tgt.z - player.global_position.z)
		if to_t.length() < 0.72:
			print("CLIMB_WP_", wp_idx, " REACHED pos=", player.global_position, " on_floor=", player.is_on_floor())
			wp_idx += 1
			continue
		var dir := to_t.normalized()
		player.hero_yaw = atan2(dir.x, dir.z)
		player.velocity.x = dir.x * player.walk_speed
		player.velocity.z = dir.z * player.walk_speed
		player.velocity.y = -0.25 if player.is_on_floor() else (player.velocity.y - player.gravity_force * (1.0 / 60.0))
		player.move_and_slide()
		player._animate_hero(1.0 / 60.0, 1.0)
		player._update_hovering_sword(1.0 / 60.0)
		await get_tree().physics_frame

		# Capture EXACT comparison angle to user's uploaded screenshot right as hero walks cleanly onto the Octagonal Platform!
		if wp_idx == 2 and not stairs_shot:
			stairs_shot = true
			player.cam_yaw = deg_to_rad(-16.0)
			player.cam_pitch = deg_to_rad(25.0)
			player.cam_dist = 20.5
			player.camera_pivot.position = Vector3(-4.8, -3.4, 15.6)
			player._apply_camera_offset(true)
			for f in range(6): await get_tree().process_frame
			var fps_st := await _measure_view_fps()
			_save_verification("verify_mountain_stairs.png")
			print("SAVED_MTN_STAIRS pos=", player.global_position, " | REAL_FPS:", snappedf(fps_st, 0.1))

	print("CLIMB_FINAL pos=", player.global_position, " wp_reached=", wp_idx, "/", climb_wps.size(), " on_floor=", player.is_on_floor())

	# 1b. REAL TREE TRUNK, MOSSY BOULDER & SOLID RETAINING WALL COLLISION PHYSICS TESTS!
	# Walk straight into Clearing Pine at (3.4, -5.9, 15.8) from (6.0, -6.38, 15.8) -> must stop outside trunk radius!
	player.global_position = Vector3(6.0, -6.38, 15.8)
	player.velocity = Vector3.ZERO
	for k in range(36):
		player.velocity = Vector3(-player.walk_speed, -0.25 if player.is_on_floor() else -8.0, 0.0)
		player.move_and_slide()
		await get_tree().physics_frame
	var pine_dist := Vector2(player.global_position.x - 3.4, player.global_position.z - 15.8).length()
	print("PINE_COLLISION_CHECK final_x=", snappedf(player.global_position.x, 0.02), " dist_to_trunk=", snappedf(pine_dist, 0.02), " BLOCKED=", pine_dist > 0.72)

	# Walk straight into Clearing Boulder at (8.5, -6.5, 42.5) from (5.8, -6.4, 42.5) -> must stop or climb onto rock surface!
	player.global_position = Vector3(5.8, -6.42, 42.5)
	player.velocity = Vector3.ZERO
	for k in range(36):
		player.velocity = Vector3(player.walk_speed, -0.25 if player.is_on_floor() else -8.0, 0.0)
		player.move_and_slide()
		await get_tree().physics_frame
	var rock_dist := Vector2(player.global_position.x - 8.5, player.global_position.z - 42.5).length()
	print("BOULDER_COLLISION_CHECK final_pos=", player.global_position, " dist_to_rock=", snappedf(rock_dist, 0.02), " SOLID=", (rock_dist > 0.55 or player.global_position.y > -6.15))

	# Walk straight into Platform Dry-Stacked Stone Retaining Wall from (-6.6, -5.8, 19.6) toward center (-4.90, 14.64) -> MUST STAY BLOCKED OUTSIDE!
	player.global_position = Vector3(-6.6, -5.85, 19.6)
	player.velocity = Vector3.ZERO
	for k in range(55):
		var to_wall := Vector3(-4.90 - player.global_position.x, 0.0, 14.64 - player.global_position.z).normalized()
		player.hero_yaw = atan2(to_wall.x, to_wall.z)
		player.velocity = Vector3(to_wall.x * player.walk_speed, -0.25 if player.is_on_floor() else -8.0, to_wall.z * player.walk_speed)
		player.move_and_slide()
		player._animate_hero(1.0 / 60.0, 1.0)
		await get_tree().physics_frame
	var wall_dist := Vector2(player.global_position.x - (-4.90), player.global_position.z - 14.64).length()
	print("RETAINING_WALL_SOLID_CHECK final_pos=", player.global_position, " dist_to_center=", snappedf(wall_dist, 0.02), " SOLID=", wall_dist > 2.75)

	# Exact User-Image #3 Angle: Solid Retaining Wall Check (hero pushed against outer masonry, ZERO walk-through!)
	if player.sword_root:
		player.sword_root.global_position = player._get_follow_sword_pos()
	player.camera.fov = 25.0
	player.cam_yaw = deg_to_rad(-16.0)
	player.cam_pitch = deg_to_rad(25.0)
	player.cam_dist = 14.5
	player.camera_pivot.position = Vector3(-5.6, -4.8, 16.5)
	player._apply_camera_offset(true)
	for f in range(8): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_verification("verify_retaining_wall_solid.png")
	print("SAVED_RETAINING_WALL_SOLID")

	# Exact User-Image #1 Angle: Peak Left Maple & Cliff Flank (ZERO clipping / ZERO sharp rock shelf!)
	player.camera.fov = 25.0
	player.cam_yaw = deg_to_rad(-16.0)
	player.cam_pitch = deg_to_rad(24.0)
	player.cam_dist = 15.5
	player.camera_pivot.position = Vector3(-6.2, -0.4, 2.2)
	player._apply_camera_offset(true)
	for f in range(8): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_verification("verify_peak_left_clip_check.png")
	print("SAVED_PEAK_LEFT_CLIP_CHECK")

	# Exact User-Image #2 Angle: Unified Upper Stairs Joining Taiji Courtyard & Rail_SouthEast (0% gap, 0% kink!)
	player.global_position = Vector3(-3.3, -1.0, 6.2)
	player.walk_frame_idx = -1
	player.hero_yaw = deg_to_rad(180.0)
	player._animate_hero(0.016, 0.0)
	if player.sword_root:
		player.sword_root.global_position = player._get_follow_sword_pos()
	player.camera.fov = 25.0
	player.cam_yaw = deg_to_rad(-16.0)
	player.cam_pitch = deg_to_rad(25.0)
	player.cam_dist = 16.5
	player.camera_pivot.position = Vector3(-2.6, -0.4, 4.8)
	player._apply_camera_offset(true)
	for f in range(8): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_verification("verify_upper_stair_join_check.png")
	print("SAVED_UPPER_STAIR_JOIN_CHECK")

	# 1c. Exact Closeup of ALL 4 Stair-to-Platform Joints + Integrated Corner Lantern Pier!
	player.global_position = Vector3(-4.3, -3.54, 14.8)
	player.walk_frame_idx = -1
	player.hero_yaw = deg_to_rad(85.0)
	player._animate_hero(0.016, 0.0)
	if player.sword_root:
		player.sword_root.global_position = player._get_follow_sword_pos()
	player.camera.fov = 25.0
	player.cam_yaw = deg_to_rad(-16.0)
	player.cam_pitch = deg_to_rad(28.0)
	player.cam_dist = 15.2
	player.camera_pivot.position = Vector3(-5.0, -3.85, 14.7)
	player._apply_camera_offset(true)
	for f in range(8): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_verification("verify_platform_joints_closeup.png")
	print("SAVED_JOINTS_CLOSEUP")

	# 1d. Exact User-Angle Grounding Closeup (left pine roots, red maple base, hillside boulders+grass, clearing rocks!)
	player.global_position = Vector3(-9.6, -6.48, 22.6)
	player.walk_frame_idx = -1
	player.hero_yaw = deg_to_rad(180.0)
	player._animate_hero(0.016, 0.0)
	if player.sword_root:
		player.sword_root.global_position = player._get_follow_sword_pos()
	player.camera.fov = 25.0
	player.cam_yaw = CultivatorPlayer.GROUND_LOCKED_YAW
	player.cam_pitch = deg_to_rad(23.0)
	player.cam_dist = 22.5
	player.camera_pivot.position = Vector3(-9.6, -5.6, 20.6)
	player._apply_camera_offset(true)
	for f in range(8): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_verification("verify_grounding_closeup.png")
	print("SAVED_GROUNDING_CLOSEUP")

	# 1e. Pavilion Peak Trees & Boulders Grounding Check
	player.camera.fov = 26.0
	player.cam_yaw = deg_to_rad(-16.0)
	player.cam_pitch = deg_to_rad(22.0)
	player.cam_dist = 24.0
	player.camera_pivot.position = Vector3(-3.8, 0.6, -1.2)
	player._apply_camera_offset(true)
	for f in range(8): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_verification("verify_peak_grounding.png")
	print("SAVED_PEAK_GROUNDING")

	# 2. Capture Clearing Entry Showcase (showing Twin Stone Lanterns, Flagstone Road, Octagonal Platform & Open Clearing!)
	player.global_position = Vector3(1.8, -6.48, 25.6)
	player.walk_frame_idx = -1
	player.hero_yaw = deg_to_rad(152.0)
	player._animate_hero(0.016, 0.0)
	if player.sword_root:
		player.sword_root.global_position = player._get_follow_sword_pos()
	player.cam_yaw = CultivatorPlayer.GROUND_LOCKED_YAW
	player.cam_pitch = deg_to_rad(23.5)
	player.cam_dist = 25.5
	player.camera_pivot.position = Vector3(-1.2, -5.0, 21.5)
	player._apply_camera_offset(true)
	for f in range(8): await get_tree().process_frame
	var fps_clearing := await _measure_view_fps()
	_save_verification("verify_clearing_walk.png")
	print("SAVED_CLEARING_WALK | REAL_FPS:", snappedf(fps_clearing, 0.1))

	# 2b. Dedicated Mountain-Foot Market & Camphor Closeup (verifies zero shadow balls, aged linen, warm lantern & FPS!)
	player.global_position = Vector3(4.1, -6.48, 26.6)
	player.walk_frame_idx = -1
	player.hero_yaw = deg_to_rad(72.0)
	player._animate_hero(0.016, 0.0)
	if player.sword_root:
		player.sword_root.global_position = player._get_follow_sword_pos()
	player.camera.fov = 25.0
	player.cam_yaw = deg_to_rad(-30.0)
	player.cam_pitch = deg_to_rad(24.0)
	player.cam_dist = 25.5
	player.camera_pivot.position = Vector3(7.6, -5.2, 24.4)
	player._apply_camera_offset(true)
	for f in range(12): await get_tree().process_frame
	var fps_mkt := await _measure_view_fps()
	_save_verification("verify_market_closeup.png")
	print("SAVED_MARKET_CLOSEUP | REAL_FPS:", snappedf(fps_mkt, 0.1))

	# 3. Wide Elevated Overview showing Pavilion Peak + Beautified Winding Lotus Stairway + Wide Sunlit Clearing!
	player.camera.fov = 34.0
	player.cam_yaw = deg_to_rad(-22.0)
	player.cam_pitch = deg_to_rad(30.0)
	player.cam_dist = 56.0
	player.camera_pivot.position = Vector3(0.5, -3.2, 16.0)
	player._apply_camera_offset(true)
	for f in range(8): await get_tree().process_frame
	var fps_over := await _measure_view_fps()
	_save_verification("verify_overview_expanded.png")
	print("SAVED_OVERVIEW_EXPANDED | REAL_FPS:", snappedf(fps_over, 0.1))
	get_tree().quit()

func _capture_cam(out_path: String, pivot: Vector3, yaw_deg: float, pitch_deg: float, dist: float) -> void:
	if player:
		player.set_physics_process(false)
		player.cam_yaw = deg_to_rad(yaw_deg)
		player.cam_pitch = deg_to_rad(pitch_deg)
		player.cam_dist = dist
		player.camera_pivot.position = pivot
		player._apply_camera_offset(true)
	var real_fps := await _measure_view_fps()
	var saved_path := _save_verification(out_path)
	if not saved_path.is_empty():
		print("SCREENSHOT_SAVED:", saved_path, " | REAL_FPS:", snappedf(real_fps, 0.1))
		get_tree().quit()

func _run_headless_bot_script() -> void:
	# Wait up to 8s to connect to dedicated server over real UDP
	for _i in range(160):
		if multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			break
		await get_tree().create_timer(0.05).timeout
	if multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		printerr("[BOT] Failed to connect to server")
		get_tree().quit(1)
		return
	print("[BOT] Connected; waiting for visual client peer to join...")
	network_manager.set_bot_state(Vector3(0.4, 0.02, 1.5), deg_to_rad(105.0), false, true, -1, false)
	for _w in range(200):
		if network_manager.peer_join_events > 0:
			break
		await get_tree().create_timer(0.05).timeout
	print("[BOT] Peer detected! Starting ground walk -> flight -> crescent slash showcase...")
	# Phase 1: Walk smoothly across Taiji Courtyard beside local hero (0.0 -> 2.8s)
	var start_p := Vector3(0.4, 0.02, 1.55)
	var mid_p := Vector3(1.65, 0.02, 1.35)
	for step in range(56):
		var u := clampf(float(step) / 30.0, 0.0, 1.0)
		var pos := start_p.lerp(mid_p, u)
		var yaw := deg_to_rad(98.0)
		var walking := u < 0.99
		network_manager.set_bot_state(pos, yaw, false, true, (step / 3) % 6 if walking else -1, walking)
		await get_tree().create_timer(0.05).timeout
	# Phase 2: Take off in 御剑飞行 & hover gracefully above Taiji Courtyard, then unleash crescent sword slash!
	network_manager.send_bot_flight_toggle(true)
	for step in range(34):
		var u := clampf(float(step) / 22.0, 0.0, 1.0)
		var pos := mid_p.lerp(Vector3(1.55, 1.38, 0.90), u)
		network_manager.set_bot_state(pos, deg_to_rad(88.0), true, false, -1, false)
		await get_tree().create_timer(0.05).timeout
	network_manager.send_bot_sword_attack()
	for _step in range(80):
		await get_tree().create_timer(0.05).timeout
	network_manager.shutdown_network()
	get_tree().quit()

func _run_multiplayer_e2e_test(host: String, port: int, login_user: String, login_pass: String) -> void:
	player.set_physics_process(false)
	player.global_position = Vector3(3.4, 0.02, 1.45)
	player.hero_yaw = deg_to_rad(-82.0)
	player.walk_frame_idx = -1
	player._animate_hero(0.016, 0.0)
	if player.sword_root:
		player.sword_root.global_position = player._get_follow_sword_pos()

	network_manager.login_with_password(host, port, login_user, login_pass)

	# Wait up to 8s for remote friend to spawn over real UDP ENet
	var remote: RemoteCultivator = null
	for _i in range(160):
		if network_manager.remote_players.size() > 0:
			var first_id = network_manager.remote_players.keys()[0]
			remote = network_manager.remote_players[first_id] as RemoteCultivator
			break
		await get_tree().create_timer(0.05).timeout

	if remote == null:
		printerr("MP_E2E_FAIL: No remote peer spawned within 8s!")
		network_manager.shutdown_network()
		get_tree().quit(1)
		return

	# Wait 1.6s so bot finishes walking right beside local hero on Taiji Courtyard!
	await get_tree().create_timer(1.6).timeout
	player.camera.fov = 25.0
	player.cam_yaw = deg_to_rad(-16.0)
	player.cam_pitch = deg_to_rad(23.0)
	player.cam_dist = 19.5
	player.camera_pivot.position = Vector3(1.9, 0.9, 1.0)
	player._apply_camera_offset(true)
	for _f in range(12): await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	for _f in range(45): await get_tree().process_frame
	var fps_g := 45.0 / maxf(0.001, float(Time.get_ticks_usec() - t0) / 1000000.0)
	_save_verification("verify_mp_ground.png")
	print("MP_SHOT_GROUND remote_name=", remote.dao_name, " remote_pos=", remote.global_position, " | REAL_FPS:", snappedf(fps_g, 0.1))

	# Wait up to 6.5s (wall-clock, FPS-independent!) for bot to enter 御剑飞行 & launch crescent sword-qi slash over UDP!
	var saw_flight := false
	var saw_slash := false
	var deadline := Time.get_ticks_msec() + 6500
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(remote):
			if remote.is_flying:
				saw_flight = true
			if remote.sword_state == RemoteCultivator.SwordState.ATTACK and remote.sword_attack_t > 0.28:
				saw_slash = true
				break
		await get_tree().process_frame

	for _f in range(4): await get_tree().process_frame
	_save_verification("verify_mp_flight_slash.png")
	var r_name := remote.dao_name if is_instance_valid(remote) else "LEFT"
	var r_pos := remote.global_position if is_instance_valid(remote) else Vector3.ZERO
	print("MP_E2E_RESULT remote_count=", network_manager.remote_players.size(), " remote_name=", r_name, " saw_flight=", saw_flight, " saw_slash=", saw_slash, " remote_pos=", r_pos, " | REAL_FPS:", snappedf(fps_g, 0.1))

	network_manager.shutdown_network()
	get_tree().quit()

func _run_south_suburb_tour() -> void:
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# 1. Live physics walk test: South Gate (Z=38.2) -> Down 6-Step Stairs -> Over Stone Arch Bridge -> South Bank (Z=68.0)!
	player.global_position = Vector3(3.50, -6.48, 38.20)
	player.velocity = Vector3.ZERO
	player.hero_yaw = 0.0
	var min_y := 999.0
	var max_bridge_y := -999.0
	var reached_south := false
	for step in range(520):
		player.velocity = Vector3(0.0, -0.35 if player.is_on_floor() else -9.8, player.walk_speed)
		player.move_and_slide()
		await get_tree().physics_frame
		if player.global_position.z > 43.0 and player.global_position.z < 50.0:
			min_y = minf(min_y, player.global_position.y)
		if player.global_position.z > 55.5 and player.global_position.z < 59.5:
			max_bridge_y = maxf(max_bridge_y, player.global_position.y)
		if player.global_position.z >= 67.5:
			reached_south = true
			break
	print("SOUTH_WALK_CHECK reached_south=%s final_pos=%s valley_y=%.2f bridge_crown_y=%.2f" % [
		str(reached_south), str(player.global_position), min_y, max_bridge_y
	])
	# Also verify walking into the Roadside Rest Pavilion up its West 2-step ramp!
	player.global_position = Vector3(10.00, -7.96, 68.40)
	player.velocity = Vector3.ZERO
	for _s in range(60):
		player.velocity = Vector3(player.walk_speed, -0.35 if player.is_on_floor() else -9.8, 0.0)
		player.move_and_slide()
		await get_tree().physics_frame
	print("PAVILION_ENTRY_CHECK pos=%s entered=%s" % [str(player.global_position), str(player.global_position.x > 11.4 and player.global_position.y > -7.75)])

	# Helper to pose hero & shoot crisp verification frame
	var shoot := func(fname: String, hero_p: Vector3, hero_deg: float, piv: Vector3, pitch_deg: float, dist: float, yaw_deg: float = 0.0, fov_val: float = 25.0):
		player.global_position = hero_p
		player.hero_yaw = deg_to_rad(hero_deg)
		player.walk_frame_idx = -1
		player._animate_hero(0.016, 0.0)
		if player.sword_root:
			player.sword_root.global_position = player._get_follow_sword_pos()
			player.sword_root.rotation = Vector3(deg_to_rad(-46.0), player.hero_yaw + deg_to_rad(28.0), deg_to_rad(56.0))
			player.sword_root.scale = Vector3.ONE * 0.96
		player.camera.fov = fov_val
		player.cam_yaw = deg_to_rad(yaw_deg)
		player.cam_pitch = deg_to_rad(pitch_deg)
		player.cam_dist = dist
		player.camera_pivot.position = piv
		player._apply_camera_offset(true)
		for _f in range(10):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_save_verification(fname)
		print("SAVED_SOUTH_SHOT:", fname)

	# Shot 1: Wide Master Concept-Art Angle matching south_suburb_concept.png!
	await shoot.call("south_v2_overview.png", Vector3(3.50, -6.76, 57.50), 0.0, Vector3(3.50, -7.25, 58.60), 30.0, 45.5, 0.0, 27.0)
	# Shot 2: Real in-game camera scale right on the Stone Arch Bridge!
	await shoot.call("south_v2_bridge_hero.png", Vector3(3.50, -6.76, 57.50), 0.0, Vector3(3.50, -5.75, 57.15), 29.0, 19.2, 0.0, 25.0)
	# Shot 3: East Bank Waterwheel Timber Mill + Rotating Wheel + Aqueduct Waterfall + Splash!
	await shoot.call("south_v2_waterwheel.png", Vector3(11.80, -7.92, 52.40), 90.0, Vector3(14.80, -6.70, 52.20), 27.0, 20.5, 0.0, 25.0)
	# Shot 4: West Bank Wooden Ferry Pier + Black-Awning Boat + Seated Straw-Hat Angler!
	await shoot.call("south_v2_pier_angler.png", Vector3(-6.75, -7.94, 53.60), 0.0, Vector3(-8.40, -7.40, 54.00), 28.0, 19.8, 0.0, 25.0)
	# Shot 5: South Bank Emerald Bamboo Grove + Waymarker Stele + Roadside Rest Pavilion + Red Maple!
	await shoot.call("south_v2_bamboo_pavilion.png", Vector3(12.20, -7.62, 68.40), -90.0, Vector3(4.50, -7.10, 68.20), 29.0, 28.5, 0.0, 25.0)
	# Shot 6: Seamless South Gate Transition (Ancient Town Parapets -> 6-Step Bluestone Stairs -> Valley!)
	await shoot.call("south_v2_town_gate_link.png", Vector3(3.50, -7.25, 40.65), 0.0, Vector3(3.50, -6.50, 39.80), 29.0, 23.5, 0.0, 25.0)

	get_tree().quit()
