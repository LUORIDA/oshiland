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
var _cam_base_local_pos := Vector3.ZERO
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

# 凡人动作按实际移动距离推进，本机和联机共用帧号。
var _mortal_frames: SpriteFrames
var _mortal_normals: Dictionary = {}
var _mortal_phase := 0.0
var _mortal_next_start := 0.0
var _mortal_running := false
var _mortal_jump := -1
var _running_jump := false
var _landing_time := 0.0
var _using_mortal_size := false
var _base_size: Vector2
var _base_center: Vector3
var _stair_foot_lift := 0.0

var hero_quad: MeshInstance3D
var hero_xray_quad: MeshInstance3D
var hero_shadow_caster: MeshInstance3D
var hero_mat: ShaderMaterial
var hero_xray_mat: ShaderMaterial
var spirit_orb_visual: Node3D
var chat_bubble_label: Label3D
var chat_bubble_timer := 0.0
var character_id: String = "oshi_base_v1"
var orb_color_hex: String = "#66e6ff"
var is_orb_character := false
var has_normal_maps := false
var _appearance_script: Script = null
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
var _focus_depth := 0.0

# 8 directions x (1 idle + 8/16 walk + 4 sword-seal attack + 2 jump + 1 flight cmd) + optional 2D tangent-space normal maps!
var idle_frames: Array[Texture2D] = []
var idle_normal_frames: Array[Texture2D] = []
var walk_frames: Array = [] # [dir 0..7][frame]
var walk_normal_frames: Array = []
var cmd_frames: Array[Texture2D] = []
var cmd_normal_frames: Array[Texture2D] = []
var atk_frames: Array = []  # [dir 0..7][frame 0..3]
var atk_normal_frames: Array = []
var jump_frames: Array = [] # [dir 0..7][frame 0..1]
var jump_normal_frames: Array = []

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

# =========================================================================
# REAL-TIME MARTIAL COMBAT STATE (开局仅「基础拳脚」，秘籍体系可无缝扩展)
# =========================================================================
var combat_profile: PlayerCombatProfile
var combat_feel: CombatFeel
var active_style: MartialStyle
var current_move: SkillMove = null
var move_elapsed: float = 0.0
var move_vfx_fired: bool = false
var move_hit_ids: Dictionary = {}
var combo_step: int = 0
var combo_reset_timer: float = 0.0
var attack_buffer_timer: float = 0.0
var attack_buffer_aim_mouse: bool = false
var skill1_cooldown: float = 0.0
var skill2_cooldown: float = 0.0
var dodge_cooldown: float = 0.0
var dodge_timer: float = 0.0
var dodge_iframe_timer: float = 0.0
var dodge_dir: Vector3 = Vector3.FORWARD
var dodge_afterimage_accum: float = 0.0
var hit_stun_timer: float = 0.0
var knockback_vel: Vector3 = Vector3.ZERO
var flash_timer: float = 0.0
var flash_max_dur: float = 0.14
var flash_tint: Color = Color(1.0, 0.96, 0.88)
var punch_pop_timer: float = 0.0
var perfect_dodge_triggered_this_dash: bool = false
var camera_bounds_min := Vector2(-34.0, -24.0)
var camera_bounds_max := Vector2(38.0, 82.0)

const DODGE_DURATION := 0.24
const DODGE_IFRAME_DURATION := 0.22
const DODGE_SPEED := 11.8
const DODGE_COOLDOWN := 0.72
const COMBO_RESET_WINDOW := 0.65
const ATTACK_BUFFER_WINDOW := 0.22

signal flight_state_changed(flying: bool)
signal sword_attack_triggered(origin: Vector3, yaw: float)
signal jump_triggered()
signal combat_move_started(move: SkillMove, combo_idx: int)
signal combat_hit_landed(target: Node, damage: int, is_crit: bool, move: SkillMove)
signal combat_perfect_dodge(qi_restored: float)
signal player_defeated()

func _ready() -> void:
	add_to_group("combat_actor")
	_init_combat_profile()
	_load_ws_hero_sprites()
	_setup_pixel_hero()
	_setup_hovering_spirit_sword()
	_setup_camera()
	_setup_trail()
	set_character_appearance(character_id, orb_color_hex)
	_sync_ground_weapon_visibility()
	_update_hero_sprite(true)

func _init_combat_profile() -> void:
	if combat_profile == null:
		combat_profile = PlayerCombatProfile.new()
	active_style = combat_profile.get_equipped_style()
	if not combat_profile.style_changed.is_connected(_on_combat_style_changed):
		combat_profile.style_changed.connect(_on_combat_style_changed)

func _on_combat_style_changed(new_style: MartialStyle) -> void:
	active_style = new_style
	_cancel_active_move()
	_sync_ground_weapon_visibility()

## 后续获取秘籍后调用此接口即可习得/切换流派（当前开局保持仅「基础拳脚」）
func learn_martial_style(style_id: StringName, auto_equip: bool = false) -> bool:
	if combat_profile == null:
		_init_combat_profile()
	return combat_profile.learn_style(style_id, auto_equip)

func equip_martial_style(style_id: StringName) -> bool:
	if combat_profile == null:
		_init_combat_profile()
	return combat_profile.equip_style(style_id)

func _has_ground_sword_visual() -> bool:
	return active_style != null and active_style.weapon_visual == MartialStyle.WeaponVisual.FLYING_SWORD

func _sync_ground_weapon_visibility() -> void:
	if sword_root == null:
		return
	var show_sword := is_flying or _has_ground_sword_visual()
	sword_root.visible = show_sword
	if sword_light != null:
		sword_light.visible = show_sword
	if not show_sword:
		trail_points.clear()
		if trail_mesh != null:
			trail_mesh.clear_surfaces()
	if trail_mesh_inst != null:
		trail_mesh_inst.visible = show_sword

func _cancel_active_move() -> void:
	current_move = null
	move_elapsed = 0.0
	move_vfx_fired = false
	move_hit_ids.clear()
	attack_plant_timer = 0.0
	cast_anim_timer = 0.0

func set_camera_bounds(min_xz: Vector2, max_xz: Vector2) -> void:
	camera_bounds_min = min_xz
	camera_bounds_max = max_xz

func reset_combat_state(full_qi: bool = false) -> void:
	_cancel_active_move()
	combo_step = 0
	combo_reset_timer = 0.0
	attack_buffer_timer = 0.0
	skill1_cooldown = 0.0
	skill2_cooldown = 0.0
	dodge_cooldown = 0.0
	dodge_timer = 0.0
	dodge_iframe_timer = 0.0
	hit_stun_timer = 0.0
	knockback_vel = Vector3.ZERO
	flash_timer = 0.0
	punch_pop_timer = 0.0
	if combat_profile != null:
		combat_profile.restore_full(combat_profile.max_qi if full_qi else maxf(combat_profile.qi, 40.0))

func get_combat_team() -> StringName:
	return &"player"

func get_combat_center() -> Vector3:
	return global_position + Vector3(0.0, 0.90, 0.0)

func get_combat_radius() -> float:
	return 0.42

func is_combat_targetable() -> bool:
	return not is_flying and (combat_profile == null or combat_profile.hp > 0)

func receive_combat_hit(event: CombatHitEvent) -> Dictionary:
	if is_flying or (combat_profile != null and combat_profile.hp <= 0):
		return {"result": &"ignored", "damage": 0, "perfect_dodge": false}
	# 闪避无敌帧 -> 触发精准闪避（凡人不产生灵力，后续踏入仙途才额外回灵）
	if dodge_iframe_timer > 0.0:
		if not perfect_dodge_triggered_this_dash:
			perfect_dodge_triggered_this_dash = true
			var qi_gain := 25.0 if (combat_profile != null and combat_profile.has_qi()) else 0.0
			if qi_gain > 0.0:
				combat_profile.add_qi(qi_gain)
			_trigger_flash(Color(0.96, 0.94, 0.86), 0.12)
			if combat_feel != null:
				combat_feel.trigger_hit_stop(0.045)
				combat_feel.add_trauma(0.12)
				var pop_txt := "闪避 +%d灵力" % int(qi_gain) if qi_gain > 0.0 else "闪避！"
				var pop_col := Color(0.56, 1.0, 0.86) if qi_gain > 0.0 else Color(0.98, 0.94, 0.80)
				combat_feel.spawn_status_popup(global_position, pop_txt, pop_col)
			combat_perfect_dodge.emit(qi_gain)
		return {"result": &"evaded", "damage": 0, "perfect_dodge": true}

	var dmg := event.damage
	if combat_profile != null:
		dmg = combat_profile.apply_damage(dmg)
	_cancel_active_move()
	hit_stun_timer = maxf(hit_stun_timer, event.hit_stun_sec)
	knockback_vel = event.knockback_vel
	_trigger_flash(Color(1.0, 0.42, 0.36), 0.16)
	if combat_feel != null:
		combat_feel.trigger_hit_stop(maxf(0.03, event.hit_stop_sec))
		combat_feel.add_trauma(maxf(0.24, event.shake_trauma))
		combat_feel.spawn_damage_number(get_combat_center(), dmg, event.is_crit, true)
		combat_feel.spawn_hit_sparks(get_combat_center(), event.hit_direction, event.is_heavy)
	if combat_profile != null and combat_profile.hp <= 0:
		player_defeated.emit()
	return {"result": &"hit", "damage": dmg, "perfect_dodge": false}

func _trigger_flash(col: Color, dur: float) -> void:
	flash_tint = col
	flash_max_dur = maxf(0.04, dur)
	flash_timer = flash_max_dur

func network_walk_frame() -> int:
	if character_id == "oshi_base_v1":
		# 复用动作帧字段，16–31 原地跳，32–47 跑跳，包含落地缓冲。
		if _mortal_jump >= 0 and not is_flying:
			return (32 if _running_jump else 16) + _mortal_jump
		if walk_frame_idx >= 0:
			return int(_mortal_phase)
	return walk_frame_idx

func set_character_appearance(cid: String, orb_hex: String = "#66e6ff") -> void:
	character_id = cid if cid.strip_edges() != "" else "hero_yj"
	orb_color_hex = orb_hex if orb_hex.strip_edges() != "" else "#66e6ff"
	var app := _app()
	var pack: Dictionary = app.load_sprite_pack(character_id)
	var mortal := pack
	if character_id in ["hero_yj", "hero_ws", "hero_ot2"]:
		mortal = app.load_mortal_set("mortal_09")
	_mortal_frames = mortal.get("frames")
	_mortal_normals = mortal.get("normals", {})
	_running_jump = false
	_mortal_jump = -1
	_landing_time = 0.0
	is_orb_character = bool(pack.get("is_orb", false))
	var tint: Color = app.parse_hex_color(orb_color_hex)

	if spirit_orb_visual == null:
		spirit_orb_visual = app.create_spirit_orb(tint)
		add_child(spirit_orb_visual)
	else:
		app.update_spirit_orb_color(spirit_orb_visual, tint)

	if is_orb_character:
		spirit_orb_visual.visible = true
		if hero_quad: hero_quad.visible = false
		if hero_xray_quad: hero_xray_quad.visible = false
		if hero_shadow_caster: hero_shadow_caster.visible = false
	else:
		spirit_orb_visual.visible = false
		has_normal_maps = bool(pack.get("has_normals", false))
		idle_frames = pack["idle"]
		idle_normal_frames = pack.get("idle_normal", [])
		walk_frames = pack["walk"]
		walk_normal_frames = pack.get("walk_normal", [])
		cmd_frames = pack["cmd"]
		cmd_normal_frames = pack.get("cmd_normal", [])
		atk_frames = pack.get("atk", [])
		atk_normal_frames = pack.get("atk_normal", [])
		jump_frames = pack.get("jump", [])
		jump_normal_frames = pack.get("jump_normal", [])
		# Sync QuadMesh dimensions & millimeter boot-sole grounding to the loaded sprite pack!
		if hero_quad != null and hero_quad.mesh is QuadMesh:
			var qm := hero_quad.mesh as QuadMesh
			qm.size = pack.get("quad_size", Vector2(1.88, 1.88))
			qm.center_offset = Vector3(0.0, float(pack.get("quad_center_y", 0.80)), 0.0)
			_base_size = qm.size
			_base_center = qm.center_offset
			_using_mortal_size = false
		if hero_mat != null:
			hero_mat.set_shader_parameter("use_normal_map", has_normal_maps)
		if hero_quad: hero_quad.visible = true
		if hero_xray_quad: hero_xray_quad.visible = true
		if hero_shadow_caster: hero_shadow_caster.visible = true
		last_tex_key = ""
		_update_hero_sprite(true)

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
	var wlen := 16 if ResourceLoader.exists("res://assets/sprites/hero_ws/walk_d0_f15.png") else 6
	for d in range(8):
		var it: Texture2D = load("res://assets/sprites/hero_ws/idle_d%d.png" % d)
		idle_frames.append(it)

		var wf: Array[Texture2D] = []
		for f in range(wlen):
			var p := "res://assets/sprites/hero_ws/walk_d%d_f%d.png" % [d, f]
			var t: Texture2D = load(p) if ResourceLoader.exists(p) else it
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

	# 外观加载后按当前动作的画布大小和脚底锚点调整尺寸。
	# Visible quad faces Camera with cast_shadow OFF; dedicated invisible sun-facing proxy casts a full 360°-stable shadow!
	hero_quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.88, 1.88)
	qm.center_offset = Vector3(0.0, 0.80, 0.0) # Exact millimeter footing match with all 5 Town/Summit NPCs!
	qm.subdivide_depth = 24
	hero_quad.mesh = qm
	hero_quad.extra_cull_margin = 0.5
	hero_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	hero_mat = ShaderMaterial.new()
	hero_mat.shader = load("res://shaders/hd2d_pixel_hero.gdshader")
	hero_mat.set_shader_parameter("foot_depth_scale", 1.0)
	if idle_frames.size() == 8 and idle_frames[3] != null:
		hero_mat.set_shader_parameter("sprite_tex", idle_frames[3])
	hero_quad.material_override = hero_mat
	add_child(hero_quad)

	# Reverse-Z Occlusion Silhouette Reveal (glows ONLY when hero is hidden behind maple leaves, pillars, or stele!)
	hero_xray_quad = MeshInstance3D.new()
	hero_xray_quad.mesh = qm
	hero_xray_quad.extra_cull_margin = 0.5
	hero_xray_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hero_xray_mat = ShaderMaterial.new()
	hero_xray_mat.shader = load("res://shaders/hd2d_hero_xray.gdshader")
	hero_xray_mat.set_shader_parameter("foot_depth_scale", 1.0)
	hero_xray_mat.render_priority = 2
	if idle_frames.size() == 8 and idle_frames[3] != null:
		hero_xray_mat.set_shader_parameter("sprite_tex", idle_frames[3])
	hero_xray_quad.material_override = hero_xray_mat
	add_child(hero_xray_quad)

	# Dedicated Sun-Facing Shadow Proxy (SHADOWS_ONLY):
	# Foot base stays right at ground level while upper body shears strictly along the 3D sun ray
	# -> 1) Shadow connects directly to the feet with zero gap!
	# -> 2) 0% self-shadow split line on visible hero_quad across all 360° camera angles!
	# -> 3) Shares hero_mat so shadow silhouette animates live with every clip/frame at 0 extra cost!
	hero_shadow_caster = MeshInstance3D.new()
	hero_shadow_caster.mesh = qm
	hero_shadow_caster.extra_cull_margin = 0.5
	hero_shadow_caster.material_override = hero_mat
	hero_shadow_caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	hero_shadow_caster.set_instance_shader_parameter("is_shadow_proxy", 1.0)
	add_child(hero_shadow_caster)

	# Soft ground contact shadow disc right under the hero's boots (top_level so jumping keeps shadow grounded on floor!)
	contact_shadow = MeshInstance3D.new()
	contact_shadow.top_level = true
	var cplane := PlaneMesh.new()
	cplane.size = Vector2(0.58, 0.44)
	contact_shadow.mesh = cplane
	contact_shadow.position = Vector3(0.0, 0.006, 0.0)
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
	# Floating gracefully & compactly behind the hero's shoulder (fitted to 1.48m sturdy Wandering Sword hero!)
	var fwd := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw))
	var right := Vector3(cos(hero_yaw), 0.0, -sin(hero_yaw))
	var bob := sin(anim_timer * 2.4) * 0.055
	return global_position - fwd * 0.60 + right * 0.35 + Vector3(0.0, 1.18 + bob, 0.0)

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

func _apply_camera_offset(snap: bool, delta: float = 0.0) -> void:
	var cy := sin(cam_pitch) * cam_dist
	var cz := cos(cam_pitch) * cam_dist
	var desired := Vector3(0, cy, cz)
	var shake := combat_feel.shake_offset if combat_feel != null else Vector3.ZERO
	if snap:
		_cam_base_local_pos = desired
		camera.position = _cam_base_local_pos + shake
		camera_pivot.rotation.y = cam_yaw
	else:
		_cam_base_local_pos = _cam_base_local_pos.lerp(desired, 0.14)
		camera.position = _cam_base_local_pos + shake
	camera.look_at(camera_pivot.position + Vector3(0, 0.82, 0) + shake * 0.45, Vector3.UP)
	_update_dynamic_tilt_shift_dof(snap, delta)
	_update_hero_sprite(false)

func _update_dynamic_tilt_shift_dof(snap: bool = false, delta: float = 0.0) -> void:
	if cam_attributes == null or camera == null:
		return
	# 镜头跟随点会被地图边界挡住，焦距仍按人物胸口在镜头轴上的深度算。
	var chest_depth := -camera.to_local(global_position + Vector3.UP * 0.8).z
	if snap or delta <= 0.0 or _focus_depth <= 0.0:
		_focus_depth = chest_depth
	else:
		# 滤掉走路时的轻微起伏，快速拉近时让焦点及时跟上。
		_focus_depth = lerpf(_focus_depth, chest_depth, 1.0 - exp(-10.0 * delta))
		_focus_depth = clampf(_focus_depth, chest_depth - 0.65, chest_depth + 0.65)

	# 近侧留出半个树冠和摊棚的纵深。御剑时随视野拉宽，避免起落瞬间跳焦。
	var aerial := smoothstep(GROUND_FOV, FLIGHT_FOV, camera.fov)
	var near_band := lerpf(clampf(_focus_depth * 0.26, 4.6, 6.0), clampf(_focus_depth * 0.30, 5.5, 9.5), aerial)
	var far_band := lerpf(clampf(_focus_depth * 0.245, 4.35, 6.0), clampf(_focus_depth * 0.57, 11.0, 23.0), aerial)
	cam_attributes.dof_blur_near_distance = maxf(0.5, _focus_depth - near_band)
	cam_attributes.dof_blur_near_transition = lerpf(6.8, 9.0, aerial)
	cam_attributes.dof_blur_far_distance = _focus_depth + far_band
	cam_attributes.dof_blur_far_transition = lerpf(clampf(_focus_depth * 0.56, 9.5, 14.0), 26.0, aerial)
	cam_attributes.dof_blur_amount = lerpf(0.078, 0.042, aerial)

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
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			rotating_cam = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not is_flying:
			attack_buffer_timer = ATTACK_BUFFER_WINDOW
			attack_buffer_aim_mouse = true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if is_flying:
				flight_cam_dist = clampf(flight_cam_dist - 2.0, 11.5, 46.0)
			else:
				ground_cam_dist = clampf(ground_cam_dist - 1.5, 13.5, 29.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if is_flying:
				flight_cam_dist = clampf(flight_cam_dist + 2.0, 11.5, 46.0)
			else:
				ground_cam_dist = clampf(ground_cam_dist + 1.5, 13.5, 29.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if not is_flying and ke.physical_keycode == KEY_J:
			attack_buffer_timer = ATTACK_BUFFER_WINDOW
			attack_buffer_aim_mouse = false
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
		cast_cooldown = maxf(0.0, cast_cooldown - delta)
	if skill1_cooldown > 0.0:
		skill1_cooldown = maxf(0.0, skill1_cooldown - delta)
	if skill2_cooldown > 0.0:
		skill2_cooldown = maxf(0.0, skill2_cooldown - delta)
	if dodge_cooldown > 0.0:
		dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
	if dodge_iframe_timer > 0.0:
		dodge_iframe_timer = maxf(0.0, dodge_iframe_timer - delta)
	if attack_buffer_timer > 0.0:
		attack_buffer_timer = maxf(0.0, attack_buffer_timer - delta)
	if combo_reset_timer > 0.0 and current_move == null:
		combo_reset_timer -= delta
		if combo_reset_timer <= 0.0:
			combo_step = 0
	if cast_anim_timer > 0.0:
		cast_anim_timer = maxf(0.0, cast_anim_timer - delta)
		cast_elapsed += delta
	if attack_plant_timer > 0.0:
		attack_plant_timer = maxf(0.0, attack_plant_timer - delta)
	if jump_stretch_timer > 0.0:
		jump_stretch_timer = maxf(0.0, jump_stretch_timer - delta)
	if hit_stun_timer > 0.0:
		hit_stun_timer = maxf(0.0, hit_stun_timer - delta)
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
	if punch_pop_timer > 0.0:
		punch_pop_timer = maxf(0.0, punch_pop_timer - delta)

	# 仅踏入仙途后才会自然回灵（开局凡人不回灵）
	if combat_profile != null and combat_profile.hp > 0 and combat_profile.has_qi():
		combat_profile.add_qi(combat_profile.qi_passive_regen * delta)

	# F: Toggle 御剑飞行 (保留御剑飞行，降落后徒手流派自动收起飞剑)
	if not ui_input_blocked and Input.is_action_just_pressed("toggle_flight") and hit_stun_timer <= 0.0:
		is_flying = not is_flying
		if is_flying:
			velocity.y = maxf(velocity.y, 4.8)
			sword_state = SwordState.FLIGHT
			_cancel_active_move()
			dodge_timer = 0.0
			dodge_iframe_timer = 0.0
			flight_cam_yaw = cam_yaw
			flight_cam_pitch = clampf(cam_pitch, deg_to_rad(10.0), deg_to_rad(56.0))
			if sword_root != null:
				var fwd_f := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw))
				sword_root.global_position = global_position - fwd_f * 0.26 + Vector3(0.0, 0.21, 0.0)
				sword_root.rotation = Vector3(deg_to_rad(-3.0), hero_yaw, 0.0)
		else:
			sword_state = SwordState.FOLLOW
			ground_peek_yaw = 0.0
			ground_peek_pitch = 0.0
		_sync_ground_weapon_visibility()
		flight_state_changed.emit(is_flying)

	var input_x := 0.0 if ui_input_blocked else Input.get_axis("move_left", "move_right")
	var input_z := 0.0 if ui_input_blocked else Input.get_axis("move_forward", "move_back")
	# On ground: WASD strictly follows locked diorama axes (never disorients during temporary RMB peek!)
	# In flight: WASD follows active free-orbit camera direction!
	var move_ref_yaw := flight_cam_yaw if is_flying else GROUND_LOCKED_YAW
	var basis_yaw := Basis(Vector3.UP, move_ref_yaw)
	var move_dir := (basis_yaw * Vector3(input_x, 0, input_z)).normalized()

	# Ground Real-Time Combat Inputs (开局凡人仅有左键/J出拳 + Shift闪避；后续流派若有主动技才响应)
	if not ui_input_blocked and not is_flying and hit_stun_timer <= 0.0:
		if Input.is_action_just_pressed("combat_dodge") and dodge_cooldown <= 0.0 and dodge_timer <= 0.0:
			_start_dodge(move_dir)
		elif dodge_timer <= 0.0:
			if active_style != null and active_style.skill_1 != null and InputMap.has_action("combat_skill_1") and Input.is_action_just_pressed("combat_skill_1"):
				_try_cast_skill(1, move_dir)
			elif active_style != null and active_style.skill_2 != null and InputMap.has_action("combat_skill_2") and Input.is_action_just_pressed("combat_skill_2"):
				_try_cast_skill(2, move_dir)
			elif attack_buffer_timer > 0.0 and _can_start_combo_attack():
				attack_buffer_timer = 0.0
				_start_basic_combo_attack(attack_buffer_aim_mouse, move_dir)

	# Space: Crisp Xianxia Jump (with 0.12s Coyote Time + 0.12s Jump Buffering + variable jump cut!)
	if not ui_input_blocked and Input.is_action_just_pressed("jump") and not is_flying and hit_stun_timer <= 0.0 and dodge_timer <= 0.0:
		jump_buffer_timer = 0.12
	elif jump_buffer_timer > 0.0:
		jump_buffer_timer -= delta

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
	elif current_move == null and dodge_timer <= 0.0 and hit_stun_timer <= 0.0 and attack_plant_timer <= 0.0 and move_dir.length() > 0.05:
		# Crisp immediate 8-direction ground turn + 60ms diagonal-release debounce (ZERO stop-snap flicker!)
		if is_diag_input:
			hero_yaw = diag_hold_yaw
		elif diag_hold_timer > 0.0:
			hero_yaw = diag_hold_yaw
		else:
			hero_yaw = atan2(move_dir.x, move_dir.z)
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
		_tick_active_combat_move(delta)
		if hit_stun_timer > 0.0:
			velocity.x = knockback_vel.x
			velocity.z = knockback_vel.z
			knockback_vel = knockback_vel.move_toward(Vector3.ZERO, 24.0 * delta)
		elif dodge_timer > 0.0:
			dodge_timer = maxf(0.0, dodge_timer - delta)
			var dash_t := clampf(dodge_timer / DODGE_DURATION, 0.0, 1.0)
			var spd := DODGE_SPEED * (0.45 + 0.55 * dash_t)
			velocity.x = dodge_dir.x * spd
			velocity.z = dodge_dir.z * spd
			dodge_afterimage_accum += delta
			if dodge_afterimage_accum >= 0.055:
				dodge_afterimage_accum = 0.0
				_spawn_dodge_afterimage()
		elif current_move != null:
			var move_fwd := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw)).normalized()
			if move_elapsed < current_move.startup_sec + current_move.active_sec * 0.85:
				velocity.x = move_fwd.x * current_move.lunge_speed
				velocity.z = move_fwd.z * current_move.lunge_speed
			else:
				velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 22.0))
				velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 22.0))
		elif attack_plant_timer > 0.0 and is_on_floor():
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 24.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 24.0))
		else:
			var has_input := move_dir.length() > 0.05
			var ground_speed := walk_speed
			if _mortal_frames != null and Input.is_key_pressed(KEY_CTRL):
				ground_speed = 1.2
			if is_on_floor():
				# Crisp zero-ice HD-2D ground traction: snappy start & immediate planted stop!
				var rate := 44.0 if has_input else 68.0
				var cur_h := Vector2(velocity.x, velocity.z)
				var tgt_h := Vector2(move_dir.x, move_dir.z) * ground_speed
				var next_h := cur_h.move_toward(tgt_h, rate * delta)
				velocity.x = next_h.x
				velocity.z = next_h.y
			else:
				var air_rate := 8.5 if has_input else 3.5
				velocity.x = lerpf(velocity.x, move_dir.x * ground_speed, minf(1.0, delta * air_rate))
				velocity.z = lerpf(velocity.z, move_dir.z * ground_speed, minf(1.0, delta * air_rate))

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

		if jump_buffer_timer > 0.0 and coyote_timer > 0.0 and current_move == null:
			velocity.y = jump_velocity
			coyote_timer = 0.0
			jump_buffer_timer = 0.0
			attack_plant_timer = 0.0
			cast_anim_timer = 0.0
			jump_stretch_timer = 0.16
			_landing_time = 0.0
			# 离地时锁定动作，空中松开方向键不切换姿势。
			_running_jump = character_id == "oshi_base_v1" and Vector2(velocity.x, velocity.z).length() > 1.8
			jump_triggered.emit()

	move_and_slide()

	if global_position.y < -18.5 and not is_flying:
		is_flying = true
		sword_state = SwordState.FLIGHT
		_sync_ground_weapon_visibility()
		flight_cam_yaw = cam_yaw
		flight_cam_pitch = clampf(cam_pitch, deg_to_rad(10.0), deg_to_rad(56.0))
		velocity.y = 9.0
		flight_state_changed.emit(true)

	_animate_hero(delta, move_dir.length())
	_update_hovering_sword(delta)
	_update_camera(delta)
	_update_trail()

func _can_start_combo_attack() -> bool:
	if active_style == null or active_style.combo_moves.is_empty():
		return false
	if current_move == null:
		return true
	return move_elapsed >= current_move.combo_cancel_sec

func _aim_hero_for_attack(aim_to_mouse: bool, move_dir: Vector3) -> void:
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
				return
	if move_dir.length_squared() > 0.02:
		hero_yaw = atan2(move_dir.x, move_dir.z)
		return
	# 键盘 J/K/Q 出招未按方向时，轻微朝向 3.6m 内最近的敌人/木人桩，手感更跟手！
	var best_dir := Vector3.ZERO
	var best_d2 := 3.6 * 3.6
	for n in get_tree().get_nodes_in_group("combat_actor"):
		if n == self or not (n is Node3D):
			continue
		if n.has_method("get_combat_team") and n.get_combat_team() == &"player":
			continue
		if n.has_method("is_combat_targetable") and not bool(n.is_combat_targetable()):
			continue
		var d: Vector3 = (n as Node3D).global_position - global_position
		d.y = 0.0
		var d2 := d.length_squared()
		if d2 > 0.01 and d2 < best_d2:
			best_d2 = d2
			best_dir = d
	if best_dir.length_squared() > 0.01:
		hero_yaw = atan2(best_dir.x, best_dir.z)

func _start_basic_combo_attack(aim_to_mouse: bool, move_dir: Vector3) -> void:
	if active_style == null or active_style.combo_moves.is_empty():
		return
	var idx := combo_step % active_style.combo_moves.size()
	var mv := active_style.combo_moves[idx]
	combo_step = (idx + 1) % active_style.combo_moves.size()
	combo_reset_timer = COMBO_RESET_WINDOW
	_begin_combat_move(mv, idx, aim_to_mouse, move_dir)

func _try_cast_skill(slot: int, move_dir: Vector3) -> void:
	if active_style == null:
		return
	var mv: SkillMove = active_style.skill_1 if slot == 1 else active_style.skill_2
	if mv == null:
		return
	var cd := skill1_cooldown if slot == 1 else skill2_cooldown
	if cd > 0.0:
		return
	if current_move != null and move_elapsed < current_move.combo_cancel_sec * 0.75:
		return
	if combat_profile != null and not combat_profile.spend_qi(mv.qi_cost):
		if combat_feel != null:
			combat_feel.spawn_status_popup(global_position, "灵力不足", Color(0.74, 0.88, 1.0))
		return
	if slot == 1:
		skill1_cooldown = mv.cooldown
	else:
		skill2_cooldown = mv.cooldown
	combo_step = 0
	combo_reset_timer = 0.0
	_begin_combat_move(mv, -slot, false, move_dir)

func _begin_combat_move(mv: SkillMove, combo_idx: int, aim_to_mouse: bool, move_dir: Vector3) -> void:
	_aim_hero_for_attack(aim_to_mouse, move_dir)
	current_move = mv
	move_elapsed = 0.0
	move_vfx_fired = false
	move_hit_ids.clear()
	cast_anim_timer = mv.total_duration()
	cast_elapsed = 0.0
	attack_plant_timer = mv.startup_sec + mv.active_sec
	punch_pop_timer = 0.14
	if _has_ground_sword_visual():
		_trigger_flying_sword_attack(false)
	combat_move_started.emit(mv, combo_idx)

func _start_dodge(move_dir: Vector3) -> void:
	_cancel_active_move()
	if move_dir.length_squared() > 0.02:
		dodge_dir = move_dir.normalized()
		hero_yaw = atan2(dodge_dir.x, dodge_dir.z)
	else:
		dodge_dir = Vector3(sin(hero_yaw), 0.0, cos(hero_yaw)).normalized()
	dodge_timer = DODGE_DURATION
	dodge_iframe_timer = DODGE_IFRAME_DURATION
	dodge_cooldown = DODGE_COOLDOWN
	dodge_afterimage_accum = 0.06
	perfect_dodge_triggered_this_dash = false
	_trigger_flash(Color(0.92, 0.91, 0.88), 0.09)
	_spawn_dodge_afterimage()

func _spawn_dodge_afterimage() -> void:
	if combat_feel == null or hero_quad == null or hero_mat == null:
		return
	var tex: Texture2D = hero_mat.get_shader_parameter("sprite_tex") as Texture2D
	if tex == null:
		return
	var region_v = hero_mat.get_shader_parameter("sprite_region")
	var region: Vector4 = region_v if (region_v is Vector4) else Vector4(0.0, 0.0, 1.0, 1.0)
	var qsize := Vector2(1.88, 1.88)
	var qcy := 0.80
	if hero_quad.mesh is QuadMesh:
		var qm := hero_quad.mesh as QuadMesh
		qsize = qm.size
		qcy = qm.center_offset.y
	combat_feel.spawn_afterimage(global_position, hero_quad.global_rotation.y, tex, qsize, qcy, Color(0.88, 0.88, 0.86, 0.46), region)

func _tick_active_combat_move(delta: float) -> void:
	if current_move == null:
		return
	move_elapsed += delta
	var in_active := move_elapsed >= current_move.startup_sec and move_elapsed <= (current_move.startup_sec + current_move.active_sec)
	if in_active:
		if not move_vfx_fired:
			move_vfx_fired = true
			punch_pop_timer = 0.13
			if combat_feel != null:
				combat_feel.spawn_fist_vfx(global_position, hero_yaw, current_move.vfx_kind)
				if current_move.vfx_kind == SkillMove.VfxKind.FIST_BURST:
					combat_feel.add_trauma(0.26)
		_evaluate_move_hits(current_move)
	if move_elapsed >= current_move.total_duration():
		current_move = null
		move_elapsed = 0.0
		move_vfx_fired = false
		move_hit_ids.clear()
		cast_anim_timer = 0.0
		cast_elapsed = 0.0

func _evaluate_move_hits(mv: SkillMove) -> void:
	var fwd := Vector3(sin(hero_yaw), 0.0, cos(hero_yaw)).normalized()
	var right := Vector3(cos(hero_yaw), 0.0, -sin(hero_yaw)).normalized()
	var half_cos := cos(deg_to_rad(mv.arc_deg * 0.5))

	for n in get_tree().get_nodes_in_group("combat_actor"):
		if n == self or not (n is Node3D):
			continue
		var iid := n.get_instance_id()
		if move_hit_ids.has(iid):
			continue
		if n.has_method("get_combat_team") and n.get_combat_team() == &"player":
			continue
		if n.has_method("is_combat_targetable") and not bool(n.is_combat_targetable()):
			continue
		if not n.has_method("receive_combat_hit"):
			continue

		var t_pos: Vector3 = (n as Node3D).global_position
		var t_rad: float = float(n.get_combat_radius()) if n.has_method("get_combat_radius") else 0.45
		var delta_v := t_pos - global_position
		if absf(delta_v.y) > 2.0:
			continue
		var flat := Vector3(delta_v.x, 0.0, delta_v.z)
		var dist := flat.length()
		var hit_ok := false
		match mv.hit_shape:
			SkillMove.HitShape.CIRCLE:
				hit_ok = dist <= (mv.hit_range + t_rad)
			SkillMove.HitShape.LINE:
				var along := flat.dot(fwd)
				var side := absf(flat.dot(right))
				hit_ok = along >= -0.35 and along <= (mv.hit_range + t_rad) and side <= (mv.line_width * 0.5 + t_rad)
			SkillMove.HitShape.SECTOR:
				if dist <= (mv.hit_range + t_rad):
					if dist <= 0.72 + t_rad:
						hit_ok = true
					else:
						hit_ok = flat.normalized().dot(fwd) >= half_cos

		if not hit_ok:
			continue

		move_hit_ids[iid] = true
		var is_crit := randf() < (0.22 if mv.is_heavy else 0.12)
		var hit_dir := flat.normalized() if dist > 0.05 else fwd
		var hit_center: Vector3 = n.get_combat_center() if n.has_method("get_combat_center") else (t_pos + Vector3(0.0, 0.9, 0.0))
		var ev := CombatHitEvent.from_move(self, &"player", active_style.style_id if active_style != null else &"basic_fists", mv, hit_dir, hit_center, is_crit)
		var res: Dictionary = n.receive_combat_hit(ev)
		if res.get("result", &"ignored") == &"hit":
			if combat_profile != null and mv.qi_gain_on_hit > 0.0:
				combat_profile.add_qi(mv.qi_gain_on_hit)
			if combat_feel != null:
				combat_feel.trigger_hit_stop(ev.hit_stop_sec * (1.25 if is_crit else 1.0))
				combat_feel.add_trauma(ev.shake_trauma * (1.25 if is_crit else 1.0))
				combat_feel.spawn_damage_number(hit_center, int(res.get("damage", ev.damage)), is_crit, false)
				combat_feel.spawn_hit_sparks(hit_center, hit_dir, ev.is_heavy)
			combat_hit_landed.emit(n, int(res.get("damage", ev.damage)), is_crit, mv)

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
	var show_sword := is_flying or _has_ground_sword_visual()
	if not show_sword:
		sword_root.visible = false
		if sword_light != null:
			sword_light.visible = false
		return
	sword_root.visible = true
	if sword_light != null:
		sword_light.visible = true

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
		var ray_hz_len := Vector2(light_ray_dir.x, light_ray_dir.z).length()
		to_sun_hz = to_sun_hz.normalized()
		hero_shadow_caster.global_rotation = Vector3(0.0, atan2(to_sun_hz.x, to_sun_hz.z), 0.0)
		# 阴影代理立足点贴近地面，中上部在着色器里沿太阳射线后移，脚底阴影直接连到鞋底且不自遮挡。
		hero_shadow_caster.global_position = global_position + Vector3(0.0, 0.025, 0.0)
		if hero_mat != null:
			hero_mat.set_shader_parameter("shadow_ray_yz", Vector2(-ray_hz_len, light_ray_dir.y))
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
			# 长投影由日光代理负责，接触阴影紧贴地面（6mm）处于角色脚尖深度之后，避免把脚面染黑。
			var shadow_offset := 0.025 if _using_mortal_size else 0.14
			var up_n := get_floor_normal().normalized() if (is_on_floor() and not is_flying) else Vector3.UP
			if up_n.y < 0.5:
				up_n = Vector3.UP
			var fwd_n := shadow_hz - up_n * shadow_hz.dot(up_n)
			fwd_n = fwd_n.normalized() if fwd_n.length_squared() > 0.0001 else Vector3.BACK
			var right_n := up_n.cross(fwd_n).normalized()
			fwd_n = right_n.cross(up_n).normalized()
			contact_shadow.global_position = Vector3(global_position.x, ground_y, global_position.z) + up_n * 0.006 + fwd_n * shadow_offset
			contact_shadow.global_basis = Basis(right_n, up_n, fwd_n)
			var air_t := clampf(air_h / 3.2, 0.0, 1.0)
			contact_shadow.scale = Vector3.ONE * lerpf(1.0, 0.58, air_t)
			if not is_flying and contact_shadow_mat != null and air_h > 0.05:
				contact_shadow_mat.set_shader_parameter("shadow_opacity", lerpf(0.32, 0.12, air_t))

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

	var state_tag := "idle"
	var tex: Texture2D = idle_frames[dir_idx]
	var ntex: Texture2D = idle_normal_frames[dir_idx] if (has_normal_maps and idle_normal_frames.size() == 8) else null
	var mortal_punch_clip := ""
	if current_move != null:
		match current_move.anim_tag:
			&"punch_1": mortal_punch_clip = "punch1"
			&"punch_2": mortal_punch_clip = "punch2"
			&"punch_3": mortal_punch_clip = "punch3"
	var use_mortal_punch := (
		_mortal_frames != null
		and mortal_punch_clip != ""
		and _mortal_frames.has_animation(StringName("%s_d%d" % [mortal_punch_clip, dir_idx]))
	)
	var use_legacy_cast := cast_anim_timer > 0.0 and (sword_state == SwordState.ATTACK or (current_move != null and not use_mortal_punch))
	if _mortal_frames != null and not is_flying and not use_legacy_cast:
		var clip := "idle"
		var frame := int(anim_timer * 8.0) % 16
		if use_mortal_punch and current_move != null:
			clip = mortal_punch_clip
			if character_id == "oshi_base_v1":
				# 按判定窗口选帧。第 5 帧接触，第 8 帧回收并衔接下招。
				var contact := current_move.startup_sec
				var release := contact + current_move.active_sec
				if move_elapsed < contact:
					frame = int(5.0 * move_elapsed / contact)
				elif move_elapsed < release:
					frame = 5 + int(3.0 * (move_elapsed - contact) / current_move.active_sec)
				else:
					frame = mini(15, 8 + int(8.0 * (move_elapsed - release) / maxf(current_move.recovery_sec, 0.001)))
			else:
				var prog := clampf(move_elapsed / maxf(current_move.total_duration(), 0.05), 0.0, 0.999)
				frame = clampi(int(floor(prog * 16.0)), 0, 15)
		elif _mortal_jump >= 0:
			clip = "run_jump" if _running_jump else "jump"
			frame = _mortal_jump
		elif walk_frame_idx >= 0:
			clip = "run" if _mortal_running else "walk"
			frame = int(_mortal_phase)
		state_tag = "mortal_%s_%d" % [clip, frame]
		var clip_name := StringName("%s_d%d" % [clip, dir_idx])
		tex = _mortal_frames.get_frame_texture(clip_name, frame)
		ntex = _mortal_normals.get(clip_name, null)
	elif is_flying:
		state_tag = "cmd"
		tex = cmd_frames[dir_idx]
		ntex = cmd_normal_frames[dir_idx] if (has_normal_maps and cmd_normal_frames.size() == 8) else ntex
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
		ntex = atk_normal_frames[dir_idx][af] if (has_normal_maps and atk_normal_frames.size() == 8) else ntex
	elif cast_anim_timer > 0.0:
		state_tag = "cmd"
		tex = cmd_frames[dir_idx]
		ntex = cmd_normal_frames[dir_idx] if (has_normal_maps and cmd_normal_frames.size() == 8) else ntex
	elif jump_anim_idx >= 0 and jump_frames.size() == 8:
		state_tag = "jump_%d" % jump_anim_idx
		tex = jump_frames[dir_idx][jump_anim_idx]
		ntex = jump_normal_frames[dir_idx][jump_anim_idx] if (has_normal_maps and jump_normal_frames.size() == 8) else ntex
	elif walk_frame_idx >= 0 and walk_frames.size() == 8 and (walk_frames[dir_idx] as Array).size() > 0:
		var wf_arr: Array = walk_frames[dir_idx]
		var wf_i: int = walk_frame_idx % wf_arr.size()
		state_tag = "walk_%d" % wf_i
		tex = wf_arr[wf_i]
		if has_normal_maps and walk_normal_frames.size() == 8:
			var wn_arr: Array = walk_normal_frames[dir_idx]
			if wn_arr.size() > wf_i:
				ntex = wn_arr[wf_i]

	var key := "%s_%d" % [state_tag, dir_idx]
	if force or key != last_tex_key:
		last_tex_key = key
		if tex != null:
			# ShaderMaterial 需要底图和子区域分开传递。主角、遮挡轮廓与投影共用脚底锚点。
			var region := Vector4(0, 0, 1, 1)
			var qm := hero_quad.mesh as QuadMesh
			if tex is AtlasTexture:
				var tile := tex as AtlasTexture
				tex = tile.atlas
				var start := tile.region.position / tex.get_size()
				var span := tile.region.size / tex.get_size()
				region = Vector4(start.x, start.y, span.x, span.y)
				# 以脚下地面原点为锚，俯视时近侧鞋尖可以投影到锚点下方。
				if not _using_mortal_size:
					var pixel := 1.48 / 131.0
					qm.size = tile.region.size * pixel
					qm.center_offset = Vector3.UP * ((144.5 - tile.region.size.y * 0.5) * pixel)
					_using_mortal_size = true
			elif _using_mortal_size:
				qm.size = _base_size
				qm.center_offset = _base_center
				_using_mortal_size = false
			hero_mat.set_shader_parameter("sprite_region", region)
			hero_mat.set_shader_parameter("sprite_tex", tex)
			hero_mat.set_shader_parameter("use_normal_map", ntex != null)
			if ntex != null:
				hero_mat.set_shader_parameter("normal_tex", ntex)
			if hero_xray_mat != null:
				hero_xray_mat.set_shader_parameter("sprite_region", region)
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
		contact_shadow_mat.set_shader_parameter("shadow_opacity", 0.32)
	elif move_amt > 0.08 or hspeed > 1.35:
		# DISTANCE-LOCKED SILKY WALK CYCLE (auto-adapts to 16-frame / 8-frame / 6-frame sprite packs!):
		# Full Left+Right stride cycle = 2.40m (16 frames -> 0.15m/frame ~24-28 FPS cinema-grade fluidity, ZERO foot slip!).
		var cycle_len: int = (walk_frames[0] as Array).size() if (walk_frames.size() > 0 and (walk_frames[0] as Array).size() > 0) else 6
		var half_len: int = maxi(1, cycle_len / 2)
		var meters_per_cycle: float = 2.56 if cycle_len >= 12 else 2.04
		var meters_per_frame: float = meters_per_cycle / float(cycle_len)
		if walk_frame_idx < 0:
			# 只在重新起步时轮换支撑脚，走跑互切不重置相位。
			if character_id == "oshi_base_v1":
				_mortal_phase = _mortal_next_start
				_mortal_next_start = 8.0 - _mortal_next_start
			if walk_stop_timer < 0.35:
				walk_start_half = half_len - walk_start_half
			else:
				walk_start_half = 0
			walk_anim_time = float(walk_start_half)
		walk_stop_timer = 0.0
		walk_anim_time += (maxf(hspeed, 1.4) * delta) / meters_per_frame
		walk_frame_idx = int(floor(walk_anim_time)) % cycle_len
		hover = 0.0
		hero_mat.set_shader_parameter("wind_amount", 0.004)
		hero_mat.set_shader_parameter("wind_speed", 3.6)
		contact_shadow.visible = true
		contact_shadow_mat.set_shader_parameter("shadow_opacity", 0.32)
	else:
		walk_stop_timer += delta
		walk_anim_time = 0.0
		walk_frame_idx = -1
		hover = 0.0
		hero_mat.set_shader_parameter("wind_amount", 0.004)
		hero_mat.set_shader_parameter("wind_speed", 2.2)
		contact_shadow.visible = true
		contact_shadow_mat.set_shader_parameter("shadow_opacity", 0.34)

	if _mortal_frames != null:
		# 两套步态的左右脚触地帧相同，切换速度时延续相位。
		_mortal_running = hspeed > (1.8 if _mortal_running else 2.4)
		if walk_frame_idx >= 0:
			# 对齐各母版支撑脚每帧后移的距离。第九版仍按原步幅播放。
			var run_step := 8.0 if character_id == "oshi_base_v1" else 8.8
			var stride := (run_step if _mortal_running else 3.45) * 16.0 * 1.48 / 85.0
			_mortal_phase = fmod(_mortal_phase + hspeed * delta * 16.0 / stride, 16.0)
		else:
			_mortal_phase = 0.0
		if character_id == "oshi_base_v1":
			_update_jump_pose(delta)
		elif jump_anim_idx >= 0:
			var ascent := clampf(velocity.y / jump_velocity, -1.0, 1.0)
			_mortal_jump = roundi(8.0 - 4.0 * ascent)
			_landing_time = 0.12
		elif _landing_time > 0.0 and not is_flying and walk_frame_idx < 0:
			_mortal_jump = clampi(16 - ceili(_landing_time / 0.04), 13, 15)
			_landing_time -= delta
		else:
			_mortal_jump = -1
			_landing_time = 0.0
	var target_lift := 0.0
	if not is_flying and is_on_floor():
		target_lift = (1.0 - smoothstep(0.86, 0.992, get_floor_normal().y)) * 0.08
	_stair_foot_lift = lerpf(_stair_foot_lift, target_lift, minf(1.0, delta * 16.0))
	var foot_depth_scale := 0.0 if is_flying else 1.0
	hero_mat.set_shader_parameter("foot_depth_scale", foot_depth_scale)
	hero_mat.set_shader_parameter("stair_foot_lift", _stair_foot_lift)
	hero_mat.set_shader_parameter("hover_bob", hover)
	var fl_amt := clampf(flash_timer / maxf(flash_max_dur, 0.04), 0.0, 1.0)
	hero_mat.set_shader_parameter("flash_amount", fl_amt * 0.85)
	hero_mat.set_shader_parameter("flash_color", flash_tint)
	if hero_quad != null:
		var target_qscale := Vector3.ONE
		if punch_pop_timer > 0.0:
			var pt := clampf(punch_pop_timer / 0.14, 0.0, 1.0)
			var pop_x := 0.05 if _using_mortal_size else 0.12
			var pop_y := 0.03 if _using_mortal_size else 0.07
			target_qscale = Vector3(1.0 + pop_x * pt, 1.0 - pop_y * pt, 1.0)
		elif dodge_timer > 0.0:
			target_qscale = Vector3(1.06, 0.95, 1.0) if _using_mortal_size else Vector3(1.10, 0.92, 1.0)
		hero_quad.scale = hero_quad.scale.lerp(target_qscale, minf(1.0, delta * 24.0))
	if hero_xray_mat != null:
		hero_xray_mat.set_shader_parameter("foot_depth_scale", foot_depth_scale)
		hero_xray_mat.set_shader_parameter("stair_foot_lift", _stair_foot_lift)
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

func _update_jump_pose(delta: float) -> void:
	if is_flying:
		_landing_time = 0.0
	elif jump_anim_idx >= 0:
		# 前 0.1 秒压膝蹬伸与物理起跳同时开始，不延迟输入。
		if jump_stretch_timer > 0.06 and velocity.y > 0.0:
			_mortal_jump = clampi(int((0.16 - jump_stretch_timer) / 0.025), 0, 3)
		elif velocity.y > 0.0:
			var rise_speed := maxf(0.1, jump_velocity - gravity_force * 0.1)
			_mortal_jump = clampi(roundi(8.0 - 4.0 * velocity.y / rise_speed), 4, 8)
		else:
			# 下台阶不做空中提膝，也不因短暂离地反复触发落地蹲伏。
			if _mortal_jump < 0 or _mortal_jump >= 13:
				_running_jump = false
				_mortal_jump = 12
			else:
				_mortal_jump = maxi(_mortal_jump, clampi(roundi(8.0 - 4.0 * velocity.y / jump_velocity), 8, 12))
		if velocity.y < -3.4:
			_landing_time = 0.12
		return
	elif _landing_time > 0.0:
		var moving := walk_frame_idx >= 0
		_mortal_jump = clampi(16 - ceili(_landing_time / 0.04), 13, 15)
		_landing_time -= delta * (1.5 if moving else 1.0)
		if moving:
			# 跑跳末帧是左脚承重后的经过姿势，接回同侧步态。
			_mortal_phase = 2.0 if _running_jump else 0.0
		return
	_mortal_jump = -1
	_running_jump = false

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

		# Crisp, responsive diorama follow centered tightly on the hero (expanded for 2.0 NW Peak -> South Valley!)
		var desired_p := global_position + Vector3(0.0, 1.05, -0.35)
		desired_p.x = clampf(desired_p.x, camera_bounds_min.x, camera_bounds_max.x)
		desired_p.z = clampf(desired_p.z, camera_bounds_min.y, camera_bounds_max.y)
		camera_pivot.position = camera_pivot.position.lerp(desired_p, 1.0 - exp(-11.5 * delta))

	camera_pivot.rotation.y = cam_yaw
	_apply_camera_offset(false, delta)

func _update_trail() -> void:
	trail_mesh.clear_surfaces()
	var show_sword := is_flying or _has_ground_sword_visual()
	if not show_sword:
		trail_points.clear()
		return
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
			dp.x = clampf(dp.x, camera_bounds_min.x, camera_bounds_max.x)
			dp.z = clampf(dp.z, camera_bounds_min.y, camera_bounds_max.y)
			camera_pivot.position = dp
		_apply_camera_offset(true)
	_sync_ground_weapon_visibility()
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
