extends CharacterBody3D
class_name CultivatorPlayer

@export var walk_speed := 4.25
@export var jump_velocity := 9.2
@export var flight_speed := 16.5
@export var vertical_flight_speed := 9.5
@export var gravity_force := 25.0

enum SwordState { FOLLOW, ATTACK, FLIGHT }

const ATTACK_ANIM_DUR := 0.34
const ATTACK_PLANT_DUR := 0.15

var is_flying := false
var coyote_timer := 0.0
var jump_buffer_timer := 0.0
var jump_stretch_timer := 0.0
var anim_timer := 0.0
var walk_anim_time := 0.0
var walk_frame_idx := 0
var cast_anim_timer := 0.0
var cast_elapsed := 0.0
var attack_plant_timer := 0.0
var jump_anim_idx := -1
var diag_hold_timer := 0.0
var diag_hold_yaw := 0.0
var walk_stop_timer := 1.0
var walk_start_half := 0
const GROUND_LOCKED_YAW := deg_to_rad(0.0)
const GROUND_LOCKED_PITCH := deg_to_rad(23.5)
const GROUND_PEEK_YAW_MAX := deg_to_rad(12.0)
const GROUND_PEEK_PITCH_MIN := deg_to_rad(-4.5)
const GROUND_PEEK_PITCH_MAX := deg_to_rad(6.5)
const GROUND_FOV := 25.0
const FLIGHT_FOV := 32.5

var cam_yaw := GROUND_LOCKED_YAW
var cam_pitch := GROUND_LOCKED_PITCH
var cam_dist := 19.2
var ground_cam_dist := 19.2
var flight_cam_dist := 28.5
var ground_peek_yaw := 0.0
var ground_peek_pitch := 0.0
var flight_cam_yaw := GROUND_LOCKED_YAW
var flight_cam_pitch := deg_to_rad(19.5)
var rotating_cam := false

# Hero's true 3D world facing angle (default +132° = iconic 45° cliff overlook gaze!)
var hero_yaw := deg_to_rad(132.0)
var current_dir_idx := -1
var last_tex_key := ""

var hero_quad: MeshInstance3D
var hero_xray_quad: MeshInstance3D
var hero_shadow_caster: MeshInstance3D
var hero_mat: ShaderMaterial
var hero_xray_mat: ShaderMaterial
var spirit_orb_visual: Node3D
var chat_bubble_label: Label3D
var chat_bubble_timer := 0.0
var character_id: String = "hero_ws"
var orb_color_hex: String = "#66e6ff"
var is_orb_character := false
var _appearance_script: Script = null
var _rig_script: Script = null
var skeletal_rig: Node = null
var use_skeletal_rig := false
var key_sun_light: DirectionalLight3D

func _app() -> Script:
	if _appearance_script == null:
		_appearance_script = load("res://scripts/character_appearance.gd")
	return _appearance_script
var contact_shadow: MeshInstance3D
var contact_shadow_mat: ShaderMaterial
var camera_pivot: Node3D
var camera: Camera3D
var cam_attributes: CameraAttributesPractical

# 8 directions x (1 idle + 6 alternating walk + 4 sword-seal attack + 2 jump + 1 flight cmd) = 112 dot-art sprites!
var idle_frames: Array[Texture2D] = []
var walk_frames: Array = [] # [dir 0..7][frame 0..5]
var cmd_frames: Array[Texture2D] = []
var atk_frames: Array = []  # [dir 0..7][frame 0..3]
var jump_frames: Array = [] # [dir 0..7][frame 0..1]

# =========================================================================
# INDEPENDENT AUTONOMOUS HOVERING JADE SPIRIT SWORD (护体悬空飞剑)
# - Always floats smoothly behind the hero's back-shoulder during idle/walk
# - Press F: Hero points sword-seal; sword launches out in a lethal crescent slash arc & returns!
# - Press Space: Sword swoops beneath hero's boots to carry him in 御剑飞行!
# =========================================================================
var sword_state: SwordState = SwordState.FOLLOW
var sword_root: Node3D
var sword_visual: Node3D
var sword_blade_mat: StandardMaterial3D
var sword_orb_mat: StandardMaterial3D
var sword_light: OmniLight3D
var sword_aura_ring: Node3D
var sword_attack_t := 0.0
const SWORD_ATTACK_DUR := 0.44
var sword_attack_origin := Vector3.ZERO
var sword_attack_fwd := Vector3.FORWARD
var sword_attack_right := Vector3.RIGHT
var sword_attack_sign := -1.0

# Glowing cyan-gold sword-qi ribbon trail attached to the hovering flying sword!
var trail_mesh_inst: MeshInstance3D
var trail_mesh: ImmediateMesh
var trail_points: Array[Vector3] = []
const MAX_TRAIL_POINTS := 26

var cast_cooldown := 0.0
var ui_input_blocked := false
var look_sensitivity := 1.0
var invert_look_y := false

signal flight_state_changed(flying: bool)
signal sword_attack_triggered(origin: Vector3, yaw: float)
signal jump_triggered()

func _ready() -> void:
	_load_ws_hero_sprites()
	_setup_pixel_hero()
	_setup_hovering_spirit_sword()
	_setup_camera()
	_setup_trail()
	set_character_appearance(character_id, orb_color_hex)
	_update_hero_sprite(true)

func set_character_appearance(cid: String, orb_hex: String = "#66e6ff") -> void:
	character_id = cid if cid.strip_edges() != "" else "hero_ws"
	orb_color_hex = orb_hex if orb_hex.strip_edges() != "" else "#66e6ff"
	var app := _app()
	var pack: Dictionary = app.load_sprite_pack(character_id)
	is_orb_character = bool(pack.get("is_orb", false))
	var tint: Color = app.parse_hex_color(orb_color_hex)

	if spirit_orb_visual == null:
		spirit_orb_visual = app.create_spirit_orb(tint)
		add_child(spirit_orb_visual)
	else:
		app.update_spirit_orb_color(spirit_orb_visual, tint)

	if is_orb_character:
		use_skeletal_rig = false
		if skeletal_rig != null and is_instance_valid(skeletal_rig):
			skeletal_rig.queue_free()
			skeletal_rig = null
		spirit_orb_visual.visible = true
		if hero_quad: hero_quad.visible = false
		if hero_xray_quad: hero_xray_quad.visible = false
		if hero_shadow_caster: hero_shadow_caster.visible = false
	else:
		spirit_orb_visual.visible = false
		idle_frames = pack["idle"]
		walk_frames = pack["walk"]
		cmd_frames = pack["cmd"]
		atk_frames = pack.get("atk", [])
		jump_frames = pack.get("jump", [])
		_setup_skeletal_rig_if_available(character_id)
		if hero_quad: hero_quad.visible = true
		if hero_xray_quad: hero_xray_quad.visible = true
		if hero_shadow_caster: hero_shadow_caster.visible = true
		last_tex_key = ""
		_update_hero_sprite(true)

func _setup_skeletal_rig_if_available(cid: String) -> void:
	if skeletal_rig != null and is_instance_valid(skeletal_rig):
		skeletal_rig.queue_free()
		skeletal_rig = null
	use_skeletal_rig = false
	if DisplayServer.get_name() == "headless":
		return
	if _rig_script == null:
		_rig_script = load("res://scripts/pixel_skeletal_rig.gd")
	if _rig_script == null:
		return
	var rig: Node = _rig_script.new()
	add_child(rig)
	if rig.setup(cid):
		skeletal_rig = rig
		use_skeletal_rig = true
		var vtex: Texture2D = rig.get_viewport_texture()
		if vtex != null and hero_mat != null:
			hero_mat.set_shader_parameter("sprite_tex", vtex)
			hero_mat.set_shader_parameter("wind_amount", 0.0)
			if hero_xray_mat != null:
				hero_xray_mat.set_shader_parameter("sprite_tex", vtex)
				hero_xray_mat.set_shader_parameter("wind_amount", 0.0)
	else:
		rig.queue_free()

func show_chat_bubble(msg: String) -> void:
	if chat_bubble_label == null:
		return
	chat_bubble_label.text = _app().format_bubble_text(msg)
	chat_bubble_label.visible = true
	chat_bubble_label.modulate.a = 1.0
	chat_bubble_label.outline_modulate.a = 0.96
	chat_bubble_timer = 5.5

func _load_ws_hero_sprites() -> void:
	idle_frames.clear()
	walk_frames.clear()
	cmd_frames.clear()
	for d in range(8):
		var it: Texture2D = load("res://assets/sprites/hero_ws/idle_d%d.png" % d)
		idle_frames.append(it)

		var wf: Array[Texture2D] = []
		for f in range(6):
			var t: Texture2D = load("res://assets/sprites/hero_ws/walk_d%d_f%d.png" % [d, f])
			wf.append(t if t != null else it)
		walk_frames.append(wf)

		var ct: Texture2D = load("res://assets/sprites/hero_ws/cmd_d%d.png" % d)
		cmd_frames.append(ct if ct != null else it)

func _setup_pixel_hero() -> void:
	# Smooth staircase & slope climbing config (zero speed slowdown, zero downhill bounce, zero wall-snag!)
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35
	floor_stop_on_slope = true
	floor_constant_speed = true

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.55
	col.shape = cap
	col.position.y = 0.775
	add_child(col)

	# Authentic 《逸剑风云决》 96x96 Dot-Art Billboard (1.88m x 1.88m -> ~1.35m visible height, crystal-clear HD-2D scale!)
	# Visible quad faces Camera with cast_shadow OFF; dedicated invisible sun-facing proxy casts a full 360°-stable shadow!
	hero_quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.88, 1.88)
	qm.center_offset = Vector3(0.0, 0.80, 0.0) # Exact millimeter footing match with all 5 Town/Summit NPCs!
	hero_quad.mesh = qm
	hero_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	hero_mat = ShaderMaterial.new()
	hero_mat.shader = load("res://shaders/hd2d_pixel_hero.gdshader")
	if idle_frames.size() == 8 and idle_frames[3] != null:
		hero_mat.set_shader_parameter("sprite_tex", idle_frames[3])
	hero_quad.material_override = hero_mat
	add_child(hero_quad)

	# Reverse-Z Occlusion Silhouette Reveal (glows ONLY when hero is hidden behind maple leaves, pillars, or stele!)
	hero_xray_quad = MeshInstance3D.new()
	hero_xray_quad.mesh = qm
	hero_xray_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero_xray_mat = ShaderMaterial.new()
	hero_xray_mat.shader = load("res://shaders/hd2d_hero_xray.gdshader")
	hero_xray_mat.render_priority = 2
	if idle_frames.size() == 8 and idle_frames[3] != null:
		hero_xray_mat.set_shader_parameter("sprite_tex", idle_frames[3])
	hero_xray_quad.material_override = hero_xray_mat
	add_child(hero_xray_quad)

	# Dedicated Sun-Facing Shadow Proxy (SHADOWS_ONLY):
	# Always turns perpendicular to the DirectionalLight3D sun rays & shifts strictly along the 3D sun ray by 0.36m
	# -> 1) Shadow NEVER thins out or disappears at ANY 360° camera angle!
	# -> 2) 0.00mm ground-projection drift (exact parallel ray projection)!
	# -> 3) 0% self-shadow split line on the visible hero_quad!
	# -> 4) Shares hero_mat so shadow silhouette animates live with all 64 walk/idle/sword-seal frames at 0 extra cost!
	hero_shadow_caster = MeshInstance3D.new()
	hero_shadow_caster.mesh = qm
	hero_shadow_caster.material_override = hero_mat
	hero_shadow_caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(hero_shadow_caster)

	# Soft ground contact shadow disc right under the hero's boots (top_level so jumping keeps shadow grounded on floor!)
	contact_shadow = MeshInstance3D.new()
	contact_shadow.top_level = true
	var cplane := PlaneMesh.new()
	cplane.size = Vector2(0.74, 0.66)
	contact_shadow.mesh = cplane
	contact_shadow.position = Vector3(0.0, 0.02, 0.0)
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow_mat = ShaderMaterial.new()
	contact_shadow_mat.shader = load("res://shaders/contact_shadow.gdshader")
	contact_shadow.material_override = contact_shadow_mat
	add_child(contact_shadow)

	chat_bubble_label = _app().create_chat_bubble()
	add_child(chat_bubble_label)

func _setup_hovering_spirit_sword() -> void:
	# Independent top-level Node3D so the spirit sword glides with organic spring inertia behind hero!
	sword_root = Node3D.new()
	sword_root.top_level = true
	add_child(sword_root)

	var packed: PackedScene = load("res://assets/models/flying_spirit_sword.glb")
	if packed != null:
		sword_visual = packed.instantiate() as Node3D
		# Blender +Z tip exports to Godot +Y -> rotate +90° around X so blade points cleanly along Godot +Z (forward)!
		sword_visual.rotation.x = deg_to_rad(90.0)
		sword_root.add_child(sword_visual)
		_polish_sword_materials(sword_visual)

	# Sleek ethereal jade-cyan & antique-gold dual lotus aura rings (visible during 御剑飞行!)
	sword_aura_ring = Node3D.new()
	var outer_ring := MeshInstance3D.new()
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 0.48; rmesh.outer_radius = 0.505; rmesh.rings = 32; rmesh.ring_segments = 8
	outer_ring.mesh = rmesh
	outer_ring.scale = Vector3(0.86, 0.05, 1.48)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.36, 0.96, 0.86, 0.42)
	rmat.emission_enabled = true
	rmat.emission = Color(0.26, 0.95, 0.84)
	rmat.emission_energy_multiplier = 2.6
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_ring.material_override = rmat
	sword_aura_ring.add_child(outer_ring)

	var inner_ring := MeshInstance3D.new()
	var imesh := TorusMesh.new()
	imesh.inner_radius = 0.30; imesh.outer_radius = 0.318; imesh.rings = 28; imesh.ring_segments = 8
	inner_ring.mesh = imesh
	inner_ring.scale = Vector3(0.76, 0.05, 1.24)
	var imat := StandardMaterial3D.new()
	imat.albedo_color = Color(0.96, 0.84, 0.44, 0.46)
	imat.emission_enabled = true
	imat.emission = Color(0.98, 0.82, 0.38)
	imat.emission_energy_multiplier = 2.4
	imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	imat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_ring.material_override = imat
	sword_aura_ring.add_child(inner_ring)

	sword_aura_ring.position = Vector3(0.0, -0.02, 0.24)
	sword_aura_ring.visible = false
	sword_root.add_child(sword_aura_ring)

	# Subtle jade qi point light on the flying sword (NO shadow for 120+ FPS; soft rim in idle, vibrant on attack/flight!)
	sword_light = OmniLight3D.new()
	sword_light.light_color = Color(0.36, 0.96, 0.86)
	sword_light.light_energy = 0.28
	sword_light.omni_range = 2.6
	sword_light.shadow_enabled = false
	sword_root.add_child(sword_light)

	# Snap initial sword position & calm diagonal guard pose behind hero shoulder (restrained antique jade in town!)
	sword_root.global_position = _get_follow_sword_pos()
	sword_root.rotation = Vector3(deg_to_rad(-46.0), hero_yaw + deg_to_rad(28.0), deg_to_rad(56.0))
	sword_root.scale = Vector3.ONE * 0.78

func _polish_sword_materials(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if mi.mesh:
				for si in range(mi.mesh.get_surface_count()):
					var src := mi.get_active_material(si)
					if src == null:
						continue
					if src.resource_name.begins_with("Mat_SwordJadeBlade"):
						var jm := StandardMaterial3D.new()
						jm.albedo_color = Color(0.24, 0.48, 0.42)
						jm.metallic = 0.16
						jm.roughness = 0.40
						jm.emission_enabled = true
						jm.emission = Color(0.20, 0.78, 0.66)
						jm.emission_energy_multiplier = 0.10
						sword_blade_mat = jm
						mi.set_surface_override_material(si, jm)
					elif src.resource_name.begins_with("Mat_SwordJadeOrb"):
						var om := StandardMaterial3D.new()
						om.albedo_color = Color(0.34, 0.70, 0.58)
						om.metallic = 0.10
						om.roughness = 0.24
						om.emission_enabled = true
						om.emission = Color(0.28, 0.90, 0.76)
						om.emission_energy_multiplier = 0.30
						sword_orb_mat = om
						mi.set_surface_override_material(si, om)
					elif src.resource_name.begins_with("Mat_SwordGoldTrim"):
						var gm := StandardMaterial3D.new()
						gm.albedo_color = Color(0.76, 0.58, 0.26)
						gm.metallic = 0.85
						gm.roughness = 0.34
						mi.set_surface_override_material(si, gm)
					elif src.resource_name.begins_with("Mat_SwordDarkWood"):
						var wm := StandardMaterial3D.new()
						wm.albedo_color = Color(0.18, 0.11, 0.07)
						wm.metallic = 0.0
						wm.roughness = 0.74
						mi.set_surface_override_material(si, wm)
					elif src.resource_name.begins_with("Mat_SwordSilkHilt"):
						var sm := StandardMaterial3D.new()
						sm.albedo_color = Color(0.12, 0.36, 0.28)
						sm.metallic = 0.0
						sm.roughness = 0.78
						mi.set_surface_override_material(si, sm)
					elif src.resource_name.begins_with("Mat_SwordTassel"):
						var tm := StandardMaterial3D.new()
						tm.albedo_color = Color(0.34, 0.66, 0.56)
						tm.metallic = 0.0
						tm.roughness = 0.68
						mi.set_surface_override_material(si, tm)
		for c in n.get_children():
			stack.append(c)

func _get_follow_sword_pos() -> Vector3:
	# Floating gracefully & compactly behind the hero's shoulder (restrained antique-jade guard sword!)
	var fwd := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw))
	var right := Vector3(cos(hero_yaw), 0.0, -sin(hero_yaw))
	var bob := sin(anim_timer * 2.4) * 0.055
	return global_position - fwd * 0.60 + right * 0.34 + Vector3(0.0, 1.12 + bob, 0.0)

func _setup_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.top_level = true
	camera_pivot.position = global_position + Vector3(0, 1.2, 0)
	add_child(camera_pivot)

	# Authentic 《逸剑风云决》 Telephoto Miniature HD-2D Lens (FOV = 25° + Near/Far Tilt-Shift Bokeh!)
	camera = Camera3D.new()
	camera.fov = 25.0
	camera.far = 420.0
	camera_pivot.add_child(camera)
	_apply_camera_offset(true)

func _apply_camera_offset(snap: bool) -> void:
	var cy := sin(cam_pitch) * cam_dist
	var cz := cos(cam_pitch) * cam_dist
	var desired := Vector3(0, cy, cz)
	if snap:
		camera.position = desired
		camera_pivot.rotation.y = cam_yaw
	else:
		camera.position = camera.position.lerp(desired, 0.14)
	camera.look_at(camera_pivot.position + Vector3(0, 0.82, 0), Vector3.UP)
	_update_dynamic_tilt_shift_dof()
	_update_hero_sprite(false)

func _update_dynamic_tilt_shift_dof() -> void:
	if cam_attributes == null or camera == null:
		return
	var focus_d := camera.global_position.distance_to(global_position + Vector3(0.0, 0.8, 0.0))
	if is_flying:
		# Wide airy immortal vista DoF while soaring over the cloud sea!
		cam_attributes.dof_blur_near_distance = maxf(2.0, focus_d - 10.5)
		cam_attributes.dof_blur_near_transition = 7.0
		cam_attributes.dof_blur_far_distance = focus_d + 24.0
		cam_attributes.dof_blur_far_transition = 22.0
		cam_attributes.dof_blur_amount = lerpf(cam_attributes.dof_blur_amount, 0.022, 0.08)
	else:
		# Crisp 《逸剑风云决》 tilt-shift diorama bokeh: wide razor-sharp mid-plane keeps hero AND nearby town NPCs crystal clear!
		cam_attributes.dof_blur_near_distance = maxf(2.0, focus_d - 7.0)
		cam_attributes.dof_blur_near_transition = 6.0
		cam_attributes.dof_blur_far_distance = focus_d + 13.5
		cam_attributes.dof_blur_far_transition = 14.0
		cam_attributes.dof_blur_amount = lerpf(cam_attributes.dof_blur_amount, 0.044, 0.08)

func _setup_trail() -> void:
	trail_mesh = ImmediateMesh.new()
	trail_mesh_inst = MeshInstance3D.new()
	trail_mesh_inst.top_level = true
	trail_mesh_inst.mesh = trail_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	trail_mesh_inst.material_override = mat
	add_child(trail_mesh_inst)

func _unhandled_input(event: InputEvent) -> void:
	if ui_input_blocked:
		rotating_cam = false
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			rotating_cam = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			if is_flying:
				flight_cam_dist = clampf(flight_cam_dist - 2.0, 11.5, 46.0)
			else:
				ground_cam_dist = clampf(ground_cam_dist - 1.5, 13.5, 29.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if is_flying:
				flight_cam_dist = clampf(flight_cam_dist + 2.0, 11.5, 46.0)
			else:
				ground_cam_dist = clampf(ground_cam_dist + 1.5, 13.5, 29.0)
	elif event is InputEventMouseMotion and rotating_cam:
		var motion: Vector2 = event.relative * look_sensitivity
		if invert_look_y:
			motion.y = -motion.y
		if is_flying:
			# Sword-Flight Mode: Full 360° free orbit to admire the mountain peak & cloud sea!
			flight_cam_yaw -= motion.x * 0.0055
			flight_cam_pitch = clampf(flight_cam_pitch + motion.y * 0.0045, deg_to_rad(8.0), deg_to_rad(60.0))
		else:
			# Ground 《逸剑风云决》 Locked Diorama Mode: Subtle ±12° 3D parallax peek (springs cleanly back on release!)
			ground_peek_yaw = clampf(ground_peek_yaw - motion.x * 0.0032, -GROUND_PEEK_YAW_MAX, GROUND_PEEK_YAW_MAX)
			ground_peek_pitch = clampf(ground_peek_pitch + motion.y * 0.0025, GROUND_PEEK_PITCH_MIN, GROUND_PEEK_PITCH_MAX)

func _physics_process(delta: float) -> void:
	if cast_cooldown > 0.0:
		cast_cooldown -= delta
	if cast_anim_timer > 0.0:
		cast_anim_timer = maxf(0.0, cast_anim_timer - delta)
		cast_elapsed += delta
	if attack_plant_timer > 0.0:
		attack_plant_timer = maxf(0.0, attack_plant_timer - delta)
	if jump_stretch_timer > 0.0:
		jump_stretch_timer -= delta

	# F: Toggle 御剑飞行 (Hovering sword swoops under hero's boots & unlocks 360° panorama camera!)
	if not ui_input_blocked and Input.is_action_just_pressed("toggle_flight"):
		is_flying = not is_flying
		if is_flying:
			velocity.y = maxf(velocity.y, 4.8)
			sword_state = SwordState.FLIGHT
			attack_plant_timer = 0.0
			cast_anim_timer = 0.0
			flight_cam_yaw = cam_yaw
			flight_cam_pitch = clampf(cam_pitch, deg_to_rad(10.0), deg_to_rad(56.0))
		else:
			sword_state = SwordState.FOLLOW
			ground_peek_yaw = 0.0
			ground_peek_pitch = 0.0
		flight_state_changed.emit(is_flying)

	# Left Mouse Click / J: Command the hovering spirit sword to launch a sweeping crescent slash!
	if not ui_input_blocked and Input.is_action_just_pressed("cast_sword_qi") and cast_cooldown <= 0.0 and not is_flying:
		_trigger_flying_sword_attack(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))

	# Space: Crisp Xianxia Jump (with 0.12s Coyote Time + 0.12s Jump Buffering + variable jump cut!)
	if not ui_input_blocked and Input.is_action_just_pressed("jump") and not is_flying:
		jump_buffer_timer = 0.12
	elif jump_buffer_timer > 0.0:
		jump_buffer_timer -= delta

	var input_x := 0.0 if ui_input_blocked else Input.get_axis("move_left", "move_right")
	var input_z := 0.0 if ui_input_blocked else Input.get_axis("move_forward", "move_back")
	# On ground: WASD strictly follows locked diorama axes (never disorients during temporary RMB peek!)
	# In flight: WASD follows active free-orbit camera direction!
	var move_ref_yaw := flight_cam_yaw if is_flying else GROUND_LOCKED_YAW
	var basis_yaw := Basis(Vector3.UP, move_ref_yaw)
	var move_dir := (basis_yaw * Vector3(input_x, 0, input_z)).normalized()

	var is_diag_input := absf(input_x) > 0.1 and absf(input_z) > 0.1
	if is_diag_input:
		diag_hold_timer = 0.06
		diag_hold_yaw = atan2(move_dir.x, move_dir.z)
	elif diag_hold_timer > 0.0:
		diag_hold_timer = maxf(0.0, diag_hold_timer - delta)

	if is_flying:
		if move_dir.length() > 0.05:
			var target_yaw := atan2(move_dir.x, move_dir.z)
			hero_yaw = lerp_angle(hero_yaw, target_yaw, delta * 12.0)
	elif attack_plant_timer <= 0.0 and move_dir.length() > 0.05:
		# Crisp immediate 8-direction ground turn + 60ms diagonal-release debounce (ZERO stop-snap flicker!)
		if is_diag_input:
			hero_yaw = diag_hold_yaw
		elif diag_hold_timer > 0.0:
			hero_yaw = diag_hold_yaw
		else:
			hero_yaw = atan2(move_dir.x, move_dir.z)
		# Moving after the brief 0.15s sword-seal commit smoothly glides into walking ("剑飞人行")!
		if cast_anim_timer > 0.0:
			cast_anim_timer = 0.0

	if is_flying:
		coyote_timer = 0.0
		jump_buffer_timer = 0.0
		var target_vel := move_dir * flight_speed
		var vy := 0.0
		if not ui_input_blocked and Input.is_action_pressed("fly_up"):
			vy += vertical_flight_speed
		if not ui_input_blocked and Input.is_action_pressed("fly_down"):
			vy -= vertical_flight_speed
		target_vel.y = vy
		velocity = velocity.lerp(target_vel, delta * 5.5)
	else:
		if attack_plant_timer > 0.0 and is_on_floor():
			# Clean brief sword-seal stance commit (ZERO sideways ice-drift AND ZERO jerky forward lunge!)
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 24.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 24.0))
		else:
			var has_input := move_dir.length() > 0.05
			if is_on_floor():
				# Crisp zero-ice HD-2D ground traction: snappy start & immediate planted stop!
				var rate := 44.0 if has_input else 68.0
				var cur_h := Vector2(velocity.x, velocity.z)
				var tgt_h := Vector2(move_dir.x, move_dir.z) * walk_speed
				var next_h := cur_h.move_toward(tgt_h, rate * delta)
				velocity.x = next_h.x
				velocity.z = next_h.y
			else:
				var air_rate := 8.5 if has_input else 3.5
				velocity.x = lerpf(velocity.x, move_dir.x * walk_speed, minf(1.0, delta * air_rate))
				velocity.z = lerpf(velocity.z, move_dir.z * walk_speed, minf(1.0, delta * air_rate))

		if is_on_floor():
			coyote_timer = 0.12
			if velocity.y < 0.0:
				velocity.y = -0.2
		else:
			coyote_timer = maxf(0.0, coyote_timer - delta)
			# Snappy Xianxia gravity (slightly brisker descent for crisp, non-floaty landings!)
			var grav_mult := 1.22 if velocity.y < 0.0 else 1.0
			velocity.y -= gravity_force * grav_mult * delta
			# Variable jump height: tapping Space gives a nimble hop, holding Space gives full light-footed leap!
			if not ui_input_blocked and Input.is_action_just_released("jump") and velocity.y > jump_velocity * 0.42:
				velocity.y *= 0.56

		if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
			velocity.y = jump_velocity
			coyote_timer = 0.0
			jump_buffer_timer = 0.0
			attack_plant_timer = 0.0
			cast_anim_timer = 0.0
			jump_stretch_timer = 0.16
			jump_triggered.emit()

	move_and_slide()

	if global_position.y < -18.5 and not is_flying:
		is_flying = true
		sword_state = SwordState.FLIGHT
		flight_cam_yaw = cam_yaw
		flight_cam_pitch = clampf(cam_pitch, deg_to_rad(10.0), deg_to_rad(56.0))
		velocity.y = 9.0
		flight_state_changed.emit(true)

	_animate_hero(delta, move_dir.length())
	_update_hovering_sword(delta)
	_update_camera(delta)
	_update_trail()

func _trigger_flying_sword_attack(aim_to_mouse: bool = false) -> void:
	if aim_to_mouse and camera != null and get_viewport() != null:
		var mpos := get_viewport().get_mouse_position()
		var ray_o := camera.project_ray_origin(mpos)
		var ray_d := camera.project_ray_normal(mpos)
		var hit = Plane(Vector3.UP, global_position.y).intersects_ray(ray_o, ray_d)
		if hit != null:
			var aim_v: Vector3 = (hit as Vector3) - global_position
			aim_v.y = 0.0
			if aim_v.length_squared() > 0.04:
				hero_yaw = atan2(aim_v.x, aim_v.z)
	cast_anim_timer = ATTACK_ANIM_DUR
	cast_elapsed = 0.0
	attack_plant_timer = ATTACK_PLANT_DUR
	cast_cooldown = 0.42
	sword_state = SwordState.ATTACK
	sword_attack_t = 0.0
	sword_attack_sign = -sword_attack_sign
	sword_attack_origin = global_position + Vector3(0.0, 1.02, 0.0)
	sword_attack_fwd = Vector3(sin(hero_yaw), 0.0, cos(hero_yaw)).normalized()
	sword_attack_right = Vector3(cos(hero_yaw), 0.0, -sin(hero_yaw)).normalized()
	trail_points.clear()
	sword_attack_triggered.emit(sword_attack_origin, hero_yaw)

func _eval_sword_arc(t: float, home: Vector3, live_origin: Vector3) -> Vector3:
	var u := pow(clampf(t, 0.0, 1.0), 0.78)
	var theta := u * TAU
	var loop_env := sin(u * PI)
	var fwd_d := 0.5 * (1.0 - cos(theta)) * 4.35
	var side_d := sin(theta) * 1.38 * sword_attack_sign * (0.40 + 0.60 * loop_env)
	var up_d := loop_env * 0.16
	var base_p := home.lerp(live_origin, loop_env)
	return base_p + sword_attack_fwd * fwd_d + sword_attack_right * side_d + Vector3(0.0, up_d, 0.0)

func _update_hovering_sword(delta: float) -> void:
	if sword_root == null:
		return

	if sword_state == SwordState.ATTACK:
		sword_attack_t += delta / SWORD_ATTACK_DUR
		if sword_attack_t >= 1.0:
			sword_state = SwordState.FLIGHT if is_flying else SwordState.FOLLOW
			sword_attack_t = 0.0
		else:
			# Crisp live-anchored Xianxia piercing-crescent slash ("人剑合一", alternates left/right on combos!):
			var t := sword_attack_t
			var home := _get_follow_sword_pos()
			var live_origin := global_position + Vector3(0.0, 1.02, 0.0)
			var p := _eval_sword_arc(t, home, live_origin)
			var p2 := _eval_sword_arc(minf(1.0, t + 0.006), home, live_origin)
			var tangent := (p2 - p).normalized()

			sword_root.global_position = p
			if tangent.length_squared() > 0.001:
				sword_root.look_at(p + tangent, Vector3.UP)
				sword_root.rotate_object_local(Vector3.UP, PI) # Blade points along +Z local
				sword_root.rotate_object_local(Vector3.FORWARD, deg_to_rad(14.0 * sword_attack_sign))
			sword_root.scale = Vector3.ONE * 1.12
			sword_aura_ring.visible = false
			if sword_blade_mat: sword_blade_mat.emission_energy_multiplier = 1.45
			if sword_orb_mat: sword_orb_mat.emission_energy_multiplier = 2.60
			sword_light.omni_range = 3.8
			sword_light.light_energy = 1.90
			return

	if sword_state == SwordState.FLIGHT or is_flying:
		# Sword locks cleanly directly beneath hero's boots with gentle banking into flight momentum!
		var hover_y := 0.24 + sin(anim_timer * 3.4) * 0.08
		var fwd_f := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw))
		var right_f := Vector3(cos(hero_yaw), 0.0, -sin(hero_yaw))
		var target_p := global_position - fwd_f * 0.26 + Vector3(0.0, hover_y - 0.03, 0.0)
		sword_root.global_position = sword_root.global_position.lerp(target_p, delta * 14.0)
		var fwd_spd := velocity.dot(fwd_f)
		var side_spd := velocity.dot(right_f)
		var pitch_tilt := deg_to_rad(-3.0 + clampf(fwd_spd * 0.45, -4.0, 6.0) - clampf(velocity.y * 1.4, -10.0, 10.0))
		var roll_bank := deg_to_rad(clampf(-side_spd * 1.6, -14.0, 14.0))
		sword_root.rotation.y = lerp_angle(sword_root.rotation.y, hero_yaw, delta * 12.0)
		sword_root.rotation.x = lerpf(sword_root.rotation.x, pitch_tilt, delta * 8.0)
		sword_root.rotation.z = lerpf(sword_root.rotation.z, roll_bank, delta * 8.0)
		sword_root.scale = sword_root.scale.lerp(Vector3.ONE * 1.24, delta * 8.0)
		sword_aura_ring.visible = true
		sword_aura_ring.rotation.y = anim_timer * 2.2
		if sword_blade_mat: sword_blade_mat.emission_energy_multiplier = lerpf(sword_blade_mat.emission_energy_multiplier, 1.05, delta * 8.0)
		if sword_orb_mat: sword_orb_mat.emission_energy_multiplier = lerpf(sword_orb_mat.emission_energy_multiplier, 2.15, delta * 8.0)
		sword_light.omni_range = 4.0
		sword_light.light_energy = 1.35 + sin(anim_timer * 4.2) * 0.20
	else:
		# FOLLOW: Calm restrained antique-jade sword floating compactly behind shoulder (zero neon glare in town!)
		var target_p := _get_follow_sword_pos()
		sword_root.global_position = sword_root.global_position.lerp(target_p, delta * 7.5)
		sword_root.rotation.y = lerp_angle(sword_root.rotation.y, hero_yaw + deg_to_rad(28.0), delta * 7.0)
		sword_root.rotation.x = lerpf(sword_root.rotation.x, deg_to_rad(-46.0) + sin(anim_timer * 2.0) * 0.04, delta * 7.0)
		sword_root.rotation.z = lerpf(sword_root.rotation.z, deg_to_rad(56.0), delta * 7.0)
		sword_root.scale = sword_root.scale.lerp(Vector3.ONE * 0.78, delta * 8.0)
		sword_aura_ring.visible = false
		if sword_blade_mat: sword_blade_mat.emission_energy_multiplier = lerpf(sword_blade_mat.emission_energy_multiplier, 0.10, delta * 6.0)
		if sword_orb_mat: sword_orb_mat.emission_energy_multiplier = lerpf(sword_orb_mat.emission_energy_multiplier, 0.30, delta * 6.0)
		sword_light.omni_range = 2.0
		sword_light.light_energy = 0.04

func _compute_rel_camera_angle() -> float:
	if camera == null:
		return deg_to_rad(132.0)
	var cam_fwd_xz := Vector2(-camera.global_transform.basis.z.x, -camera.global_transform.basis.z.z)
	if cam_fwd_xz.length() < 0.001:
		return deg_to_rad(132.0)
	cam_fwd_xz = cam_fwd_xz.normalized()
	var cam_right_xz := Vector2(camera.global_transform.basis.x.x, camera.global_transform.basis.x.z).normalized()
	var to_cam_xz := -cam_fwd_xz
	var hero_fwd_xz := Vector2(sin(hero_yaw), cos(hero_yaw))
	return atan2(hero_fwd_xz.dot(cam_right_xz), hero_fwd_xz.dot(to_cam_xz))

func _compute_dir_idx() -> int:
	if camera == null:
		return 3
	var rel_ang := _compute_rel_camera_angle()
	var sector := TAU / 8.0
	if current_dir_idx >= 0 and current_dir_idx < 8:
		var cur_center := float(current_dir_idx) * sector
		var diff := absf(wrapf(rel_ang - cur_center, -PI, PI))
		# 5° angular hysteresis prevents edge flicker between neighboring 45° sprite directions!
		if diff < (sector * 0.5 + deg_to_rad(5.0)):
			return current_dir_idx
	return posmod(int(round(rel_ang / sector)), 8)

func _find_key_sun() -> DirectionalLight3D:
	if key_sun_light != null and is_instance_valid(key_sun_light):
		return key_sun_light
	var root := get_tree().current_scene
	if root == null:
		root = get_parent()
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is DirectionalLight3D and (n as DirectionalLight3D).shadow_enabled:
			key_sun_light = n as DirectionalLight3D
			return key_sun_light
		for c in n.get_children():
			stack.append(c)
	return null

func _update_sun_shadow_proxy() -> void:
	if hero_shadow_caster == null:
		return
	var sun := _find_key_sun()
	var light_ray_dir := Vector3(0.532, -0.309, -0.788).normalized()
	if sun != null:
		light_ray_dir = (-sun.global_transform.basis.z).normalized()
	var to_sun_hz := Vector3(-light_ray_dir.x, 0.0, -light_ray_dir.z)
	if to_sun_hz.length_squared() > 0.0001:
		to_sun_hz = to_sun_hz.normalized()
		hero_shadow_caster.global_rotation = Vector3(0.0, atan2(to_sun_hz.x, to_sun_hz.z), 0.0)
		# Shift strictly downstream along 3D sun ray so visible hero_quad is 100% upstream (0% self-shadow!)
		# while keeping 0.00mm parallel-projection error on ground/stairs/walls!
		hero_shadow_caster.global_position = global_position + light_ray_dir * 0.36
		if contact_shadow != null:
			var shadow_hz := -to_sun_hz
			var ground_y := global_position.y
			var air_h := 0.0
			if not is_on_floor() and not is_flying and get_world_3d() != null:
				var q := PhysicsRayQueryParameters3D.create(
					global_position + Vector3(0.0, 0.35, 0.0),
					global_position + Vector3(0.0, -14.0, 0.0)
				)
				q.exclude = [get_rid()]
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				if not hit.is_empty():
					ground_y = hit.position.y
					air_h = maxf(0.0, global_position.y - ground_y)
			contact_shadow.global_position = Vector3(global_position.x, ground_y + 0.025, global_position.z) + shadow_hz * 0.14
			contact_shadow.global_rotation = Vector3(0.0, atan2(shadow_hz.x, shadow_hz.z), 0.0)
			var air_t := clampf(air_h / 3.2, 0.0, 1.0)
			contact_shadow.scale = Vector3.ONE * lerpf(1.0, 0.58, air_t)
			if not is_flying and contact_shadow_mat != null and air_h > 0.05:
				contact_shadow_mat.set_shader_parameter("shadow_opacity", lerpf(0.45, 0.16, air_t))

func _update_hero_sprite(force: bool) -> void:
	if hero_mat == null or idle_frames.size() < 8:
		return
	# Upright Y-billboard via MODEL_MATRIX + independent sun-facing shadow proxy + Reverse-Z occlusion silhouette!
	if camera != null and hero_quad != null:
		var to_cam := camera.global_position - global_position
		to_cam.y = 0.0
		if to_cam.length_squared() > 0.0001:
			var rot_y := Vector3(0.0, atan2(to_cam.x, to_cam.z), 0.0)
			hero_quad.global_rotation = rot_y
			if hero_xray_quad != null:
				hero_xray_quad.global_rotation = rot_y
	_update_sun_shadow_proxy()

	var dir_idx := _compute_dir_idx()
	current_dir_idx = dir_idx

	# When real-time 2D Skeletal Pixel Rig is active, bind live SubViewport texture & skip discrete PNG swaps!
	if use_skeletal_rig and skeletal_rig != null and is_instance_valid(skeletal_rig):
		if force:
			var vtex: Texture2D = skeletal_rig.get_viewport_texture()
			if vtex != null:
				hero_mat.set_shader_parameter("sprite_tex", vtex)
				if hero_xray_mat != null:
					hero_xray_mat.set_shader_parameter("sprite_tex", vtex)
			var hspd0 := Vector2(velocity.x, velocity.z).length()
			skeletal_rig.update_rig(0.016, _compute_rel_camera_angle(), hspd0, velocity.y, is_on_floor(), is_flying, cast_anim_timer > 0.0, clampf(cast_elapsed / ATTACK_ANIM_DUR, 0.0, 1.0), true)
		return

	var state_tag := "idle"
	var tex: Texture2D = idle_frames[dir_idx]
	if is_flying:
		state_tag = "cmd"
		tex = cmd_frames[dir_idx]
	elif cast_anim_timer > 0.0 and atk_frames.size() == 8:
		var af := 0
		if cast_elapsed >= 0.24:
			af = 3
		elif cast_elapsed >= 0.14:
			af = 2
		elif cast_elapsed >= 0.06:
			af = 1
		state_tag = "atk_%d" % af
		tex = atk_frames[dir_idx][af]
	elif cast_anim_timer > 0.0:
		state_tag = "cmd"
		tex = cmd_frames[dir_idx]
	elif jump_anim_idx >= 0 and jump_frames.size() == 8:
		state_tag = "jump_%d" % jump_anim_idx
		tex = jump_frames[dir_idx][jump_anim_idx]
	elif walk_frame_idx >= 0:
		state_tag = "walk_%d" % walk_frame_idx
		tex = walk_frames[dir_idx][walk_frame_idx]

	var key := "%s_%d" % [state_tag, dir_idx]
	if force or key != last_tex_key:
		last_tex_key = key
		if tex != null:
			hero_mat.set_shader_parameter("sprite_tex", tex)
			if hero_xray_mat != null:
				hero_xray_mat.set_shader_parameter("sprite_tex", tex)

func _animate_hero(delta: float, move_amt: float) -> void:
	anim_timer += delta
	var hover := 0.0
	jump_anim_idx = -1
	var hspeed := Vector2(velocity.x, velocity.z).length()

	if is_flying:
		walk_frame_idx = -1
		hover = 0.24 + sin(anim_timer * 3.4) * 0.08
		hero_mat.set_shader_parameter("wind_amount", 0.011)
		hero_mat.set_shader_parameter("wind_speed", 5.2)
		contact_shadow.visible = false
	elif not is_on_floor():
		walk_frame_idx = -1
		jump_anim_idx = 0 if velocity.y >= -0.6 else 1
		hover = 0.0
		hero_mat.set_shader_parameter("wind_amount", 0.010)
		hero_mat.set_shader_parameter("wind_speed", 5.8)
		contact_shadow.visible = true
	elif cast_anim_timer > 0.0:
		walk_frame_idx = -1
		hover = 0.0
		hero_mat.set_shader_parameter("wind_amount", 0.008)
		hero_mat.set_shader_parameter("wind_speed", 4.6)
		contact_shadow.visible = true
		contact_shadow_mat.set_shader_parameter("shadow_opacity", 0.45)
	elif move_amt > 0.08 or hspeed > 1.35:
		# TRUE 6-FRAME DISTANCE-LOCKED WALK CYCLE (ContactA -> SettleA -> KneeLiftA -> ContactB -> SettleB -> KneeLiftB):
		# Advances strictly by real horizontal meters traveled (0.34m/frame -> 12.5 FPS silky stride, zero foot-slip!).
		if walk_frame_idx < 0:
			if walk_stop_timer < 0.35:
				walk_start_half = 3 - walk_start_half
			else:
				walk_start_half = 0
			walk_anim_time = float(walk_start_half)
		walk_stop_timer = 0.0
		walk_anim_time += (maxf(hspeed, 1.4) * delta) / 0.34
		walk_frame_idx = int(floor(walk_anim_time)) % 6
		# Keep boots firmly planted on flagstones (vertical stride arc lives strictly on the pixel grid!)
		hover = 0.0
		hero_mat.set_shader_parameter("wind_amount", 0.004)
		hero_mat.set_shader_parameter("wind_speed", 3.6)
		contact_shadow.visible = true
		contact_shadow_mat.set_shader_parameter("shadow_opacity", 0.46)
	else:
		walk_stop_timer += delta
		walk_anim_time = 0.0
		walk_frame_idx = -1
		hover = 0.0
		hero_mat.set_shader_parameter("wind_amount", 0.004)
		hero_mat.set_shader_parameter("wind_speed", 2.2)
		contact_shadow.visible = true
		contact_shadow_mat.set_shader_parameter("shadow_opacity", 0.48)

	hero_mat.set_shader_parameter("hover_bob", hover)
	if use_skeletal_rig and skeletal_rig != null and is_instance_valid(skeletal_rig):
		# Real-time 165Hz continuous 2D skeletal gait + physics ribbon & coat hem (disable legacy UV shear!)
		hero_mat.set_shader_parameter("wind_amount", 0.0)
		skeletal_rig.update_rig(
			delta,
			_compute_rel_camera_angle(),
			hspeed,
			velocity.y,
			is_on_floor(),
			is_flying,
			cast_anim_timer > 0.0,
			clampf(cast_elapsed / ATTACK_ANIM_DUR, 0.0, 1.0),
			false
		)
	if hero_xray_mat != null:
		hero_xray_mat.set_shader_parameter("hover_bob", hover)
		hero_xray_mat.set_shader_parameter("wind_amount", hero_mat.get_shader_parameter("wind_amount"))
		hero_xray_mat.set_shader_parameter("wind_speed", hero_mat.get_shader_parameter("wind_speed"))
	if is_orb_character and spirit_orb_visual != null:
		_app().animate_spirit_orb(spirit_orb_visual, anim_timer, is_flying, hover)
	if chat_bubble_label != null and chat_bubble_label.visible:
		chat_bubble_label.position.y = (1.88 if is_orb_character else 2.30) + hover
		chat_bubble_timer -= delta
		if chat_bubble_timer <= 0.0:
			chat_bubble_label.visible = false
		elif chat_bubble_timer < 1.0:
			var a := clampf(chat_bubble_timer, 0.0, 1.0)
			chat_bubble_label.modulate.a = a
			chat_bubble_label.outline_modulate.a = a * 0.96
	_update_hero_sprite(false)

func _update_camera(delta: float) -> void:
	if is_flying:
		# PLAN B — FLIGHT MODE: Smoothly pull back, widen FOV, lift bounds, unlock full 360° orbit!
		cam_yaw = lerp_angle(cam_yaw, flight_cam_yaw, delta * 9.0)
		cam_pitch = lerpf(cam_pitch, flight_cam_pitch, delta * 8.0)
		cam_dist = lerpf(cam_dist, flight_cam_dist, delta * 5.0)
		if camera:
			camera.fov = lerpf(camera.fov, FLIGHT_FOV, delta * 4.5)
		var target_pivot := global_position + Vector3(0.0, 1.45, 0.0)
		camera_pivot.position = camera_pivot.position.lerp(target_pivot, delta * 6.5)
	else:
		# PLAN B — GROUND MODE: Authentic 《逸剑风云决》 Semi-Locked HD-2D Diorama Camera!
		# Gently spring RMB parallax peek back to 0 when mouse button is released
		if not rotating_cam:
			ground_peek_yaw = lerpf(ground_peek_yaw, 0.0, delta * 6.2)
			ground_peek_pitch = lerpf(ground_peek_pitch, 0.0, delta * 6.2)
		var target_yaw := GROUND_LOCKED_YAW + ground_peek_yaw
		var target_pitch := GROUND_LOCKED_PITCH + ground_peek_pitch
		cam_yaw = lerp_angle(cam_yaw, target_yaw, delta * 6.8)
		cam_pitch = lerpf(cam_pitch, target_pitch, delta * 6.8)
		cam_dist = lerpf(cam_dist, ground_cam_dist, delta * 5.5)
		if camera:
			camera.fov = lerpf(camera.fov, GROUND_FOV, delta * 5.0)

		# Crisp, responsive diorama follow centered tightly on the hero (eliminates camera-lag drift feel!)
		var desired_p := global_position + Vector3(0.0, 1.05, -0.35)
		desired_p.x = clampf(desired_p.x, -26.0, 34.0)
		desired_p.z = clampf(desired_p.z, -12.0, 46.0)
		camera_pivot.position = camera_pivot.position.lerp(desired_p, 1.0 - exp(-11.5 * delta))

	camera_pivot.rotation.y = cam_yaw
	_apply_camera_offset(false)

func _update_trail() -> void:
	trail_mesh.clear_surfaces()
	var active_trail := (sword_state == SwordState.ATTACK) or (is_flying and velocity.length() > 0.6)
	if active_trail and sword_root != null:
		var pt := sword_root.global_position
		if trail_points.is_empty() or trail_points[trail_points.size() - 1].distance_to(pt) > 0.14:
			trail_points.append(pt)
			if trail_points.size() > MAX_TRAIL_POINTS:
				trail_points.pop_front()
	elif trail_points.size() > 0:
		trail_points.pop_front()

	if trail_points.size() < 2:
		return

	# Horizontal crescent slash-plane sword-qi ribbon (authentic painted Xianxia arc, NOT a vertical wall!)
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var count := trail_points.size()
	var base_w := 0.34 if sword_state == SwordState.ATTACK else 0.18
	for i in range(count):
		var t := float(i) / float(count - 1)
		var env_t := sin(t * PI) * 0.35 + t * 0.65
		var width := base_w * env_t
		var p := trail_points[i]
		var prev_p := trail_points[maxi(0, i - 1)]
		var next_p := trail_points[mini(count - 1, i + 1)]
		var dir := (next_p - prev_p)
		dir.y = 0.0
		var side := Vector3(0.0, 1.0, 0.0).cross(dir.normalized()) if dir.length_squared() > 0.0001 else Vector3.RIGHT
		var col_outer := Color(0.28, 0.96, 0.86, t * t * 0.72)
		var col_gold := Color(0.98, 0.88, 0.48, t * t * 0.78)
		trail_mesh.surface_set_color(col_outer)
		trail_mesh.surface_add_vertex(p + side * (width * 0.55) + Vector3(0.0, 0.03, 0.0))
		trail_mesh.surface_set_color(col_gold)
		trail_mesh.surface_add_vertex(p - side * (width * 0.45) - Vector3(0.0, 0.03, 0.0))
	trail_mesh.surface_end()

func apply_saved_transform(pos: Vector3, yaw: float, flying: bool) -> void:
	global_position = pos
	hero_yaw = yaw
	velocity = Vector3.ZERO
	is_flying = flying
	sword_state = SwordState.FLIGHT if flying else SwordState.FOLLOW
	ground_peek_yaw = 0.0
	ground_peek_pitch = 0.0
	trail_points.clear()
	if flying:
		cam_yaw = GROUND_LOCKED_YAW
		flight_cam_yaw = GROUND_LOCKED_YAW
		cam_pitch = flight_cam_pitch
		cam_dist = flight_cam_dist
		if camera:
			camera.fov = FLIGHT_FOV
	else:
		cam_yaw = GROUND_LOCKED_YAW
		cam_pitch = GROUND_LOCKED_PITCH
		cam_dist = ground_cam_dist
		if camera:
			camera.fov = GROUND_FOV
	if camera_pivot != null:
		if flying:
			camera_pivot.position = global_position + Vector3(0.0, 1.45, 0.0)
		else:
			var dp := global_position + Vector3(0.0, 1.05, -0.35)
			dp.x = clampf(dp.x, -26.0, 34.0)
			dp.z = clampf(dp.z, -12.0, 46.0)
			camera_pivot.position = dp
		_apply_camera_offset(true)
	if sword_root != null:
		if flying:
			var fwd_f := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw))
			sword_root.global_position = global_position - fwd_f * 0.26 + Vector3(0.0, 0.21, 0.0)
			sword_root.rotation = Vector3(deg_to_rad(-3.0), hero_yaw, 0.0)
			sword_root.scale = Vector3.ONE * 1.28
			if sword_aura_ring != null:
				sword_aura_ring.visible = true
		else:
			sword_root.global_position = _get_follow_sword_pos()
			sword_root.rotation = Vector3(deg_to_rad(-46.0), hero_yaw + deg_to_rad(28.0), deg_to_rad(56.0))
			sword_root.scale = Vector3.ONE * 0.96
			if sword_aura_ring != null:
				sword_aura_ring.visible = false
	_update_hero_sprite(true)
