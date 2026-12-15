extends Node3D
class_name RemoteCultivator

# Full HD-2D visual representation of a connected friend (shared pixel art,
# 360°-stable sun shadow proxy, 1:1 hovering jade spirit sword, crescent slash trail & Daoist nameplate!)
const SWORD_ATTACK_DUR := 0.44
const MAX_TRAIL_POINTS := 26

static var _cached_loaded := false
static var _cached_idle: Array[Texture2D] = []
static var _cached_walk: Array = []
static var _cached_cmd: Array[Texture2D] = []
static var _cached_sword_scene: PackedScene = null
static var _cached_hero_shader: Shader = null
static var _cached_contact_shader: Shader = null
static var _cached_appearance_script: Script = null

static func _app() -> Script:
	if _cached_appearance_script == null:
		_cached_appearance_script = load("res://scripts/character_appearance.gd")
	return _cached_appearance_script

var peer_id: int = 0
var dao_name: String = "同门道友"
var character_id: String = "hero_ws"
var orb_color_hex: String = "#66e6ff"
var is_orb_character: bool = false
var _local_idle: Array[Texture2D] = []
var _local_walk: Array = []
var _local_cmd: Array[Texture2D] = []
var _local_atk: Array = []
var _local_jump: Array = []
var cast_elapsed: float = 0.0
var _rig_script: Script = null
var skeletal_rig: Node = null
var use_skeletal_rig: bool = false

# Network target state (smoothly interpolated at 60~165Hz)
var target_pos: Vector3 = Vector3(2.2, 0.02, 0.8)
var target_yaw: float = deg_to_rad(132.0)
var is_flying: bool = false
var is_on_floor_net: bool = true
var walk_frame_idx: int = -1
var is_walking: bool = false
var velocity_est: Vector3 = Vector3.ZERO

var hero_yaw: float = deg_to_rad(132.0)
var anim_timer: float = 0.0
var cast_anim_timer: float = 0.0
var last_tex_key: String = ""

var hero_quad: MeshInstance3D
var hero_shadow_caster: MeshInstance3D
var hero_mat: ShaderMaterial
var spirit_orb_visual: Node3D
var contact_shadow: MeshInstance3D
var contact_shadow_mat: ShaderMaterial
var name_label: Label3D
var chat_bubble_label: Label3D
var chat_bubble_timer: float = 0.0
var key_sun_light: DirectionalLight3D

enum SwordState { FOLLOW, ATTACK, FLIGHT }
var sword_state: SwordState = SwordState.FOLLOW
var sword_root: Node3D
var sword_visual: Node3D
var sword_blade_mat: StandardMaterial3D
var sword_orb_mat: StandardMaterial3D
var sword_aura_ring: Node3D
var sword_light: OmniLight3D
var sword_attack_t: float = 0.0
var sword_attack_origin: Vector3 = Vector3.ZERO
var sword_attack_fwd: Vector3 = Vector3.FORWARD
var sword_attack_right: Vector3 = Vector3.RIGHT
var sword_attack_sign: float = -1.0

var trail_mesh_inst: MeshInstance3D
var trail_mesh: ImmediateMesh
var trail_points: Array[Vector3] = []

static func _ensure_shared_assets() -> void:
	if _cached_loaded:
		return
	_cached_loaded = true
	_cached_idle.clear()
	_cached_walk.clear()
	_cached_cmd.clear()
	for d in range(8):
		var it: Texture2D = load("res://assets/sprites/hero_ws/idle_d%d.png" % d)
		_cached_idle.append(it)
		var wf: Array[Texture2D] = []
		for f in range(6):
			var t: Texture2D = load("res://assets/sprites/hero_ws/walk_d%d_f%d.png" % [d, f])
			wf.append(t if t != null else it)
		_cached_walk.append(wf)
		var ct: Texture2D = load("res://assets/sprites/hero_ws/cmd_d%d.png" % d)
		_cached_cmd.append(ct if ct != null else it)
	_cached_sword_scene = load("res://assets/models/flying_spirit_sword.glb")
	_cached_hero_shader = load("res://shaders/hd2d_pixel_hero.gdshader")
	_cached_contact_shader = load("res://shaders/contact_shadow.gdshader")

func setup(p_id: int, p_name: String, start_pos: Vector3, start_yaw: float, p_char_id: String = "hero_ws", p_orb_hex: String = "#66e6ff") -> void:
	peer_id = p_id
	dao_name = p_name if p_name.strip_edges() != "" else ("道友#%d" % (p_id % 1000))
	character_id = p_char_id if p_char_id.strip_edges() != "" else "hero_ws"
	orb_color_hex = p_orb_hex if p_orb_hex.strip_edges() != "" else "#66e6ff"
	target_pos = start_pos
	target_yaw = start_yaw
	hero_yaw = start_yaw
	position = start_pos

func _ready() -> void:
	_ensure_shared_assets()
	_build_hero_visual()
	_build_nameplate()
	_build_hovering_sword()
	_build_trail()
	set_character_appearance(character_id, orb_color_hex)
	_update_sprite(true)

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
		if hero_shadow_caster: hero_shadow_caster.visible = false
		if name_label:
			name_label.modulate = tint.lerp(Color(1.0, 0.98, 0.92), 0.55)
	else:
		spirit_orb_visual.visible = false
		_local_idle = pack["idle"]
		_local_walk = pack["walk"]
		_local_cmd = pack["cmd"]
		_local_atk = pack.get("atk", [])
		_local_jump = pack.get("jump", [])
		_setup_skeletal_rig_if_available(character_id)
		if hero_quad: hero_quad.visible = true
		if hero_shadow_caster: hero_shadow_caster.visible = true
		if name_label:
			name_label.modulate = Color(0.96, 0.95, 0.86, 0.95)
		last_tex_key = ""
		_update_sprite(true)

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

func _exit_tree() -> void:
	if is_instance_valid(sword_root):
		sword_root.queue_free()
	if is_instance_valid(contact_shadow):
		contact_shadow.queue_free()
	if is_instance_valid(trail_mesh_inst):
		trail_mesh_inst.queue_free()

func set_display_name(p_name: String) -> void:
	dao_name = p_name
	if name_label != null:
		name_label.text = dao_name

func apply_network_state(pos: Vector3, yaw: float, flying: bool, on_floor: bool, wframe: int, walking: bool) -> void:
	if global_position.distance_to(pos) > 12.0:
		global_position = pos
		if sword_root != null:
			sword_root.global_position = _get_follow_sword_pos()
	target_pos = pos
	target_yaw = yaw
	if is_flying != flying:
		is_flying = flying
		if sword_state != SwordState.ATTACK:
			sword_state = SwordState.FLIGHT if is_flying else SwordState.FOLLOW
	is_on_floor_net = on_floor
	walk_frame_idx = wframe
	is_walking = walking

func trigger_remote_sword_attack(origin: Vector3, yaw: float) -> void:
	hero_yaw = yaw
	target_yaw = yaw
	cast_anim_timer = 0.34
	cast_elapsed = 0.0
	sword_state = SwordState.ATTACK
	sword_attack_t = 0.0
	sword_attack_sign = -sword_attack_sign
	sword_attack_origin = origin
	sword_attack_fwd = Vector3(sin(yaw), 0.0, cos(yaw)).normalized()
	sword_attack_right = Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()
	trail_points.clear()

func trigger_remote_flight(flying: bool) -> void:
	is_flying = flying
	if sword_state != SwordState.ATTACK:
		sword_state = SwordState.FLIGHT if is_flying else SwordState.FOLLOW

func _build_hero_visual() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(1.88, 1.88)
	qm.center_offset = Vector3(0.0, 0.80, 0.0)

	hero_quad = MeshInstance3D.new()
	hero_quad.mesh = qm
	hero_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero_mat = ShaderMaterial.new()
	hero_mat.shader = _cached_hero_shader
	# Clean readable celadon garment nuance matching local hero clarity
	hero_mat.set_shader_parameter("mood_tint", Color(1.01, 1.05, 1.07, 1.0))
	if _cached_idle.size() == 8 and _cached_idle[3] != null:
		hero_mat.set_shader_parameter("sprite_tex", _cached_idle[3])
	hero_quad.material_override = hero_mat
	add_child(hero_quad)

	hero_shadow_caster = MeshInstance3D.new()
	hero_shadow_caster.mesh = qm
	hero_shadow_caster.material_override = hero_mat
	hero_shadow_caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(hero_shadow_caster)

	contact_shadow = MeshInstance3D.new()
	contact_shadow.top_level = true
	var cplane := PlaneMesh.new()
	cplane.size = Vector2(0.74, 0.66)
	contact_shadow.mesh = cplane
	contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact_shadow_mat = ShaderMaterial.new()
	contact_shadow_mat.shader = _cached_contact_shader
	contact_shadow.material_override = contact_shadow_mat
	add_child(contact_shadow)

func _build_nameplate() -> void:
	name_label = Label3D.new()
	name_label.text = dao_name
	name_label.position = Vector3(0.0, 2.08, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.pixel_size = 0.0046
	name_label.font_size = 38
	name_label.outline_size = 10
	name_label.modulate = Color(0.96, 0.95, 0.86, 0.95)
	name_label.outline_modulate = Color(0.09, 0.11, 0.14, 0.92)
	name_label.no_depth_test = false
	add_child(name_label)

	chat_bubble_label = _app().create_chat_bubble()
	add_child(chat_bubble_label)

func _build_hovering_sword() -> void:
	sword_root = Node3D.new()
	sword_root.top_level = true
	add_child(sword_root)

	if _cached_sword_scene != null:
		sword_visual = _cached_sword_scene.instantiate() as Node3D
		sword_visual.rotation.x = deg_to_rad(90.0)
		sword_root.add_child(sword_visual)
		_polish_sword_materials(sword_visual)

	sword_aura_ring = Node3D.new()
	var outer_ring := MeshInstance3D.new()
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 0.48; rmesh.outer_radius = 0.505; rmesh.rings = 28; rmesh.ring_segments = 8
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
	imesh.inner_radius = 0.30; imesh.outer_radius = 0.318; imesh.rings = 24; imesh.ring_segments = 8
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

	sword_light = OmniLight3D.new()
	sword_light.light_color = Color(0.36, 0.96, 0.86)
	sword_light.light_energy = 0.28
	sword_light.omni_range = 2.6
	sword_light.shadow_enabled = false
	sword_root.add_child(sword_light)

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
						jm.metallic = 0.16; jm.roughness = 0.40
						jm.emission_enabled = true; jm.emission = Color(0.20, 0.78, 0.66); jm.emission_energy_multiplier = 0.10
						sword_blade_mat = jm
						mi.set_surface_override_material(si, jm)
					elif src.resource_name.begins_with("Mat_SwordJadeOrb"):
						var om := StandardMaterial3D.new()
						om.albedo_color = Color(0.34, 0.70, 0.58)
						om.metallic = 0.10; om.roughness = 0.24
						om.emission_enabled = true; om.emission = Color(0.28, 0.90, 0.76); om.emission_energy_multiplier = 0.30
						sword_orb_mat = om
						mi.set_surface_override_material(si, om)
					elif src.resource_name.begins_with("Mat_SwordGoldTrim"):
						var gm := StandardMaterial3D.new()
						gm.albedo_color = Color(0.76, 0.58, 0.26)
						gm.metallic = 0.92; gm.roughness = 0.24
						mi.set_surface_override_material(si, gm)
					elif src.resource_name.begins_with("Mat_SwordDarkWood"):
						var wm := StandardMaterial3D.new()
						wm.albedo_color = Color(0.18, 0.11, 0.07); wm.roughness = 0.74
						mi.set_surface_override_material(si, wm)
					elif src.resource_name.begins_with("Mat_SwordSilkHilt"):
						var sm := StandardMaterial3D.new()
						sm.albedo_color = Color(0.12, 0.36, 0.28); sm.roughness = 0.78
						mi.set_surface_override_material(si, sm)
					elif src.resource_name.begins_with("Mat_SwordTassel"):
						var tm := StandardMaterial3D.new()
						tm.albedo_color = Color(0.34, 0.66, 0.56); tm.roughness = 0.68
						mi.set_surface_override_material(si, tm)
		for c in n.get_children():
			stack.append(c)

func _build_trail() -> void:
	trail_mesh = ImmediateMesh.new()
	trail_mesh_inst = MeshInstance3D.new()
	trail_mesh_inst.mesh = trail_mesh
	trail_mesh_inst.top_level = true
	trail_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_mesh_inst.material_override = mat
	add_child(trail_mesh_inst)

func _get_follow_sword_pos() -> Vector3:
	var fwd := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw))
	var right := Vector3(cos(hero_yaw), 0.0, -sin(hero_yaw))
	var bob := sin(anim_timer * 2.6) * 0.08
	return global_position - fwd * 0.42 + right * 0.46 + Vector3(0.0, 1.24 + bob, 0.0)

func _process(delta: float) -> void:
	anim_timer += delta
	if cast_anim_timer > 0.0:
		cast_anim_timer = maxf(0.0, cast_anim_timer - delta)
		cast_elapsed += delta

	var prev_pos := global_position
	var pos_alpha := 1.0 - exp(-14.0 * delta)
	var yaw_alpha := 1.0 - exp(-16.0 * delta)
	global_position = global_position.lerp(target_pos, pos_alpha)
	hero_yaw = lerp_angle(hero_yaw, target_yaw, yaw_alpha)
	velocity_est = (global_position - prev_pos) / maxf(0.001, delta)

	var hover := 0.0
	if is_flying:
		hover = 0.24 + sin(anim_timer * 3.4) * 0.08
		hero_mat.set_shader_parameter("wind_amount", 0.011)
		hero_mat.set_shader_parameter("wind_speed", 5.2)
		contact_shadow.visible = false
	elif not is_on_floor_net:
		hero_mat.set_shader_parameter("wind_amount", 0.010)
		hero_mat.set_shader_parameter("wind_speed", 5.8)
		contact_shadow.visible = true
	elif is_walking:
		hover = 0.0
		hero_mat.set_shader_parameter("wind_amount", 0.004)
		hero_mat.set_shader_parameter("wind_speed", 3.6)
		contact_shadow.visible = true
	else:
		hero_mat.set_shader_parameter("wind_amount", 0.003)
		hero_mat.set_shader_parameter("wind_speed", 2.0)
		contact_shadow.visible = true
	hero_mat.set_shader_parameter("hover_bob", hover)

	if name_label != null:
		name_label.position.y = (1.68 if is_orb_character else 2.08) + hover
	if is_orb_character and spirit_orb_visual != null:
		_app().animate_spirit_orb(spirit_orb_visual, anim_timer, is_flying, hover)
	if chat_bubble_label != null and chat_bubble_label.visible:
		chat_bubble_label.position.y = (2.10 if is_orb_character else 2.22) + hover
		chat_bubble_timer -= delta
		if chat_bubble_timer <= 0.0:
			chat_bubble_label.visible = false
		elif chat_bubble_timer < 1.0:
			var a := clampf(chat_bubble_timer, 0.0, 1.0)
			chat_bubble_label.modulate.a = a
			chat_bubble_label.outline_modulate.a = a * 0.96

	_update_sprite(false)
	_update_sword(delta)
	_update_trail()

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

func _update_sprite(force: bool) -> void:
	if hero_mat == null or _cached_idle.size() < 8:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null and hero_quad != null:
		var to_cam := cam.global_position - global_position
		to_cam.y = 0.0
		if to_cam.length_squared() > 0.0001:
			hero_quad.global_rotation = Vector3(0.0, atan2(to_cam.x, to_cam.z), 0.0)

	# 360°-stable sun-facing shadow proxy + ground contact shadow
	var sun := _find_key_sun()
	var light_ray_dir := Vector3(0.532, -0.309, -0.788).normalized()
	if sun != null:
		light_ray_dir = (-sun.global_transform.basis.z).normalized()
	var to_sun_hz := Vector3(-light_ray_dir.x, 0.0, -light_ray_dir.z)
	if to_sun_hz.length_squared() > 0.0001:
		to_sun_hz = to_sun_hz.normalized()
		hero_shadow_caster.global_rotation = Vector3(0.0, atan2(to_sun_hz.x, to_sun_hz.z), 0.0)
		hero_shadow_caster.global_position = global_position + light_ray_dir * 0.36
		if contact_shadow != null and contact_shadow.visible:
			var shadow_hz := -to_sun_hz
			var ground_y := global_position.y
			var air_h := 0.0
			if not is_on_floor_net and not is_flying and get_world_3d() != null:
				var q := PhysicsRayQueryParameters3D.create(
					global_position + Vector3(0.0, 0.35, 0.0),
					global_position + Vector3(0.0, -14.0, 0.0)
				)
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				if not hit.is_empty():
					ground_y = hit.position.y
					air_h = maxf(0.0, global_position.y - ground_y)
			contact_shadow.global_position = Vector3(global_position.x, ground_y + 0.025, global_position.z) + shadow_hz * 0.14
			contact_shadow.global_rotation = Vector3(0.0, atan2(shadow_hz.x, shadow_hz.z), 0.0)
			var air_t := clampf(air_h / 3.2, 0.0, 1.0)
			contact_shadow.scale = Vector3.ONE * lerpf(1.0, 0.58, air_t)
			contact_shadow_mat.set_shader_parameter("shadow_opacity", lerpf(0.45, 0.16, air_t))

	var dir_idx := 3
	var rel_ang := deg_to_rad(132.0)
	if cam != null:
		var cam_fwd_xz := Vector2(-cam.global_transform.basis.z.x, -cam.global_transform.basis.z.z)
		if cam_fwd_xz.length() > 0.001:
			cam_fwd_xz = cam_fwd_xz.normalized()
			var cam_right_xz := Vector2(cam.global_transform.basis.x.x, cam.global_transform.basis.x.z).normalized()
			var to_cam_xz := -cam_fwd_xz
			var hero_fwd_xz := Vector2(sin(hero_yaw), cos(hero_yaw))
			rel_ang = atan2(hero_fwd_xz.dot(cam_right_xz), hero_fwd_xz.dot(to_cam_xz))
			dir_idx = posmod(int(round(rel_ang / (TAU / 8.0))), 8)

	if use_skeletal_rig and skeletal_rig != null and is_instance_valid(skeletal_rig):
		if force:
			var vtex: Texture2D = skeletal_rig.get_viewport_texture()
			if vtex != null:
				hero_mat.set_shader_parameter("sprite_tex", vtex)
		hero_mat.set_shader_parameter("wind_amount", 0.0)
		var est_hspd := Vector2(velocity_est.x, velocity_est.z).length()
		if is_walking and est_hspd < 1.8:
			est_hspd = 3.8
		skeletal_rig.update_rig(
			get_process_delta_time(),
			rel_ang,
			est_hspd if is_walking else 0.0,
			velocity_est.y,
			is_on_floor_net,
			is_flying,
			cast_anim_timer > 0.0,
			clampf(cast_elapsed / 0.34, 0.0, 1.0),
			force
		)
		return

	var idle_src: Array = _local_idle if _local_idle.size() == 8 else _cached_idle
	var walk_src: Array = _local_walk if _local_walk.size() == 8 else _cached_walk
	var cmd_src: Array = _local_cmd if _local_cmd.size() == 8 else _cached_cmd
	var state_tag := "idle"
	var tex: Texture2D = idle_src[dir_idx]
	if is_flying:
		state_tag = "cmd"
		tex = cmd_src[dir_idx]
	elif cast_anim_timer > 0.0 and _local_atk.size() == 8:
		var af := 0
		if cast_elapsed >= 0.24: af = 3
		elif cast_elapsed >= 0.14: af = 2
		elif cast_elapsed >= 0.06: af = 1
		state_tag = "atk_%d" % af
		tex = _local_atk[dir_idx][af]
	elif cast_anim_timer > 0.0:
		state_tag = "cmd"
		tex = cmd_src[dir_idx]
	elif not is_on_floor_net and _local_jump.size() == 8:
		var jf := 0 if velocity_est.y >= -0.6 else 1
		state_tag = "jump_%d" % jf
		tex = _local_jump[dir_idx][jf]
	elif walk_frame_idx >= 0 and walk_frame_idx < 6:
		state_tag = "walk_%d" % walk_frame_idx
		tex = walk_src[dir_idx][walk_frame_idx]

	var key := "%s_%d" % [state_tag, dir_idx]
	if force or key != last_tex_key:
		last_tex_key = key
		if tex != null:
			hero_mat.set_shader_parameter("sprite_tex", tex)

func _eval_sword_arc(t: float, home: Vector3, live_origin: Vector3) -> Vector3:
	var u := pow(clampf(t, 0.0, 1.0), 0.78)
	var theta := u * TAU
	var loop_env := sin(u * PI)
	var fwd_d := 0.5 * (1.0 - cos(theta)) * 4.35
	var side_d := sin(theta) * 1.38 * sword_attack_sign * (0.40 + 0.60 * loop_env)
	var up_d := loop_env * 0.16
	var base_p := home.lerp(live_origin, loop_env)
	return base_p + sword_attack_fwd * fwd_d + sword_attack_right * side_d + Vector3(0.0, up_d, 0.0)

func _update_sword(delta: float) -> void:
	if sword_root == null:
		return
	if sword_state == SwordState.ATTACK:
		sword_attack_t += delta / SWORD_ATTACK_DUR
		if sword_attack_t >= 1.0:
			sword_state = SwordState.FLIGHT if is_flying else SwordState.FOLLOW
			sword_attack_t = 0.0
		else:
			var t := sword_attack_t
			var home := _get_follow_sword_pos()
			var live_origin := global_position + Vector3(0.0, 1.02, 0.0)
			var p := _eval_sword_arc(t, home, live_origin)
			var p2 := _eval_sword_arc(minf(1.0, t + 0.006), home, live_origin)
			var tangent := (p2 - p).normalized()
			sword_root.global_position = p
			if tangent.length_squared() > 0.001:
				sword_root.look_at(p + tangent, Vector3.UP)
				sword_root.rotate_object_local(Vector3.UP, PI)
				sword_root.rotate_object_local(Vector3.FORWARD, deg_to_rad(14.0 * sword_attack_sign))
			sword_root.scale = Vector3.ONE * 1.12
			sword_aura_ring.visible = false
			if sword_blade_mat: sword_blade_mat.emission_energy_multiplier = 1.45
			if sword_orb_mat: sword_orb_mat.emission_energy_multiplier = 2.60
			sword_light.omni_range = 3.8
			sword_light.light_energy = 1.90
			return

	if sword_state == SwordState.FLIGHT or is_flying:
		var hover_y := 0.24 + sin(anim_timer * 3.4) * 0.08
		var fwd_f := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw))
		var target_p := global_position - fwd_f * 0.26 + Vector3(0.0, hover_y - 0.03, 0.0)
		sword_root.global_position = sword_root.global_position.lerp(target_p, delta * 14.0)
		sword_root.rotation.y = lerp_angle(sword_root.rotation.y, hero_yaw, delta * 12.0)
		sword_root.rotation.x = lerpf(sword_root.rotation.x, deg_to_rad(-3.0), delta * 10.0)
		sword_root.rotation.z = lerpf(sword_root.rotation.z, 0.0, delta * 10.0)
		sword_root.scale = sword_root.scale.lerp(Vector3.ONE * 1.24, delta * 8.0)
		sword_aura_ring.visible = true
		sword_aura_ring.rotation.y = anim_timer * 2.2
		if sword_blade_mat: sword_blade_mat.emission_energy_multiplier = lerpf(sword_blade_mat.emission_energy_multiplier, 1.05, delta * 8.0)
		if sword_orb_mat: sword_orb_mat.emission_energy_multiplier = lerpf(sword_orb_mat.emission_energy_multiplier, 2.15, delta * 8.0)
		sword_light.omni_range = 4.0
		sword_light.light_energy = 1.35 + sin(anim_timer * 4.2) * 0.20
	else:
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

func _update_trail() -> void:
	trail_mesh.clear_surfaces()
	var active_trail := (sword_state == SwordState.ATTACK) or (is_flying and velocity_est.length() > 0.6)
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
