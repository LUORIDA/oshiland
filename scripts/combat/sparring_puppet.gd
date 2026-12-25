extends CharacterBody3D
class_name SparringPuppet

## 演武堂陪练武傀（实时对战 AI，清晰前摇红区预警，可受击/硬直/破招/击退，无自动掉落秘籍）
enum State { IDLE, APPROACH, STRAFE, TELEGRAPH, ATTACK, RECOVER, HITSTUN, DEFEATED }
enum AttackType { SWEEP, LUNGE }

@export var display_name: String = "演武武傀"
@export var max_hp: int = 180
@export var move_speed: float = 3.15
@export var arena_half_extents := Vector2(13.2, 11.2)

var hp: int = 180
var state: State = State.IDLE
var sparring_active: bool = false
var target_player: CultivatorPlayer = null
var combat_feel: CombatFeel = null
var spawn_pos: Vector3 = Vector3(0.0, 0.0, -3.2)

var _facing_yaw: float = 0.0
var _state_timer: float = 0.0
var _attack_type: AttackType = AttackType.SWEEP
var _attack_dir: Vector3 = Vector3.BACK
var _attack_hit_done: bool = false
var _attack_cooldown: float = 0.0
var _lunge_cooldown: float = 0.0
var _strafe_sign: float = 1.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _flash_timer: float = 0.0
var _flash_col: Color = Color(1.0, 0.95, 0.84)
var _anim_clock: float = 0.0
var _walk_phase: float = 0.0
var _hit_anim_elapsed: float = 0.0
var _current_dir_idx: int = 0
var _last_tex_key: String = ""

const PUPPET_SPRITE_DIR := "res://assets/animations/mh_puppet_v1/"
const PUPPET_CELL_PX := 176.0
const PUPPET_ANCHOR_Y := 160.5
const PUPPET_CLIPS := {
	"idle": 8,
	"walk": 8,
	"recover": 8,
	"telegraph_sweep": 8,
	"telegraph_lunge": 8,
	"sweep": 8,
	"lunge": 8,
	"hit": 4,
	"defeated": 4,
}
static var _sheet_cache: Dictionary = {}

var _visual_root: Node3D
var _sprite_quad: MeshInstance3D
var _sprite_mat: ShaderMaterial
var _shadow_caster: MeshInstance3D
var _contact_shadow: MeshInstance3D
var _contact_shadow_mat: ShaderMaterial
var _key_sun_light: DirectionalLight3D
var _label: Label3D
var _sweep_telegraph: MeshInstance3D
var _sweep_mat: StandardMaterial3D
var _lunge_telegraph: MeshInstance3D
var _lunge_mat: StandardMaterial3D

signal hp_changed(cur_hp: int, cap_hp: int, active: bool)
signal state_notice(text: String)
signal puppet_defeated()

func _ready() -> void:
	add_to_group("combat_actor")
	hp = max_hp
	spawn_pos = global_position
	_build_collision()
	_ensure_sprite_cache()
	_build_visuals()
	_build_telegraphs()
	_update_pixel_visuals(0.0, true)
	_refresh_overhead_label()

func bind_arena(p: CultivatorPlayer, feel: CombatFeel, origin: Vector3) -> void:
	target_player = p
	combat_feel = feel
	spawn_pos = origin
	global_position = origin
	_refresh_overhead_label()

func set_sparring_active(active: bool, announce: bool = true) -> void:
	if state == State.DEFEATED:
		reset_puppet()
	sparring_active = active
	if active:
		state = State.APPROACH
		_state_timer = 0.0
		_attack_cooldown = 0.75
		if announce and combat_feel != null:
			combat_feel.spawn_status_popup(global_position, "演武武傀 · 开战！", Color(1.0, 0.84, 0.44))
		state_notice.emit("武傀进入主动切磋状态")
	else:
		state = State.IDLE
		_hide_telegraphs()
		velocity = Vector3.ZERO
		if announce and combat_feel != null:
			combat_feel.spawn_status_popup(global_position, "演武武傀 · 待机", Color(0.76, 0.92, 0.86))
		state_notice.emit("武傀已切回待机模式")
	_refresh_overhead_label()
	hp_changed.emit(hp, max_hp, sparring_active)

func reset_puppet() -> void:
	hp = max_hp
	state = State.APPROACH if sparring_active else State.IDLE
	_state_timer = 0.0
	_attack_cooldown = 0.85
	_lunge_cooldown = 1.5
	_knockback_vel = Vector3.ZERO
	_flash_timer = 0.0
	_walk_phase = 0.0
	_hit_anim_elapsed = 0.0
	velocity = Vector3.ZERO
	global_position = spawn_pos
	_facing_yaw = 0.0
	if _sprite_quad != null:
		_sprite_quad.scale = Vector3.ONE
	if _sprite_mat != null:
		_sprite_mat.set_shader_parameter("flash_amount", 0.0)
	_hide_telegraphs()
	_update_pixel_visuals(0.0, true)
	_refresh_overhead_label()
	hp_changed.emit(hp, max_hp, sparring_active)

func _build_collision() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

static func _load_png_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded := load(res_path) as Texture2D
		if loaded != null:
			return loaded
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

static func _ensure_sprite_cache() -> void:
	if not _sheet_cache.is_empty():
		return
	for clip_name: String in PUPPET_CLIPS.keys():
		for d: int in range(8):
			var key := "%s_d%d" % [clip_name, d]
			var albedo := _load_png_tex(PUPPET_SPRITE_DIR + key + ".png")
			var normal := _load_png_tex(PUPPET_SPRITE_DIR + key + "_normal.png")
			if albedo != null:
				_sheet_cache[key] = {"albedo": albedo, "normal": normal}

func _build_visuals() -> void:
	_visual_root = Node3D.new()
	add_child(_visual_root)

	# 1:1 对齐主角 oshi_base_v1 像素颗粒度（1.48m / 131px）与脚底地面锚点 (88, 160.5)
	var pixel := 1.48 / 131.0
	var qm := QuadMesh.new()
	qm.size = Vector2(PUPPET_CELL_PX, PUPPET_CELL_PX) * pixel
	qm.center_offset = Vector3.UP * ((PUPPET_ANCHOR_Y - PUPPET_CELL_PX * 0.5) * pixel)
	qm.subdivide_depth = 24

	_sprite_mat = ShaderMaterial.new()
	_sprite_mat.shader = load("res://shaders/hd2d_pixel_hero.gdshader")
	_sprite_mat.set_shader_parameter("foot_depth_scale", 1.0)
	_sprite_mat.set_shader_parameter("wind_amount", 0.0012)
	_sprite_mat.set_shader_parameter("wind_speed", 2.2)
	_sprite_mat.set_shader_parameter("normal_strength", 0.62)
	_sprite_mat.set_shader_parameter("flash_amount", 0.0)
	_sprite_mat.set_shader_parameter("sprite_region", Vector4(0.0, 0.0, 0.25, 0.5))

	_sprite_quad = MeshInstance3D.new()
	_sprite_quad.mesh = qm
	_sprite_quad.extra_cull_margin = 0.5
	_sprite_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite_quad.material_override = _sprite_mat
	_visual_root.add_child(_sprite_quad)

	# 独立日光朝向阴影代理（SHADOWS_ONLY），与主角共用同款零断影像素剪影投影
	_shadow_caster = MeshInstance3D.new()
	_shadow_caster.mesh = qm
	_shadow_caster.extra_cull_margin = 0.5
	_shadow_caster.position = Vector3(0.0, 0.025, 0.0)
	_shadow_caster.material_override = _sprite_mat
	_shadow_caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow_caster.set_instance_shader_parameter("is_shadow_proxy", 1.0)
	add_child(_shadow_caster)

	# 地面柔和接触阴影（紧贴地面 6mm，微偏日光投影侧，不染黑双靴）
	_contact_shadow = MeshInstance3D.new()
	var sp := PlaneMesh.new()
	sp.size = Vector2(0.84, 0.62)
	_contact_shadow.mesh = sp
	_contact_shadow.position = Vector3(0.0, 0.006, 0.0)
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact_shadow_mat = ShaderMaterial.new()
	_contact_shadow_mat.shader = load("res://shaders/contact_shadow.gdshader")
	_contact_shadow_mat.set_shader_parameter("shadow_opacity", 0.36)
	_contact_shadow.material_override = _contact_shadow_mat
	add_child(_contact_shadow)

	# 头顶状态与血条文字
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 26
	_label.pixel_size = 0.0056
	_label.outline_size = 8
	_label.outline_modulate = Color(0.07, 0.06, 0.06, 0.96)
	_label.position = Vector3(0.0, 2.08, 0.0)
	add_child(_label)

func _build_telegraphs() -> void:
	# 1. 横扫重拳扇形红区 (130°, R=2.75m)
	_sweep_telegraph = MeshInstance3D.new()
	_sweep_telegraph.mesh = _build_sector_disc_mesh(2.75, deg_to_rad(132.0), 18)
	_sweep_telegraph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sweep_mat = _make_telegraph_mat(Color(0.98, 0.24, 0.18, 0.36))
	_sweep_telegraph.material_override = _sweep_mat
	_sweep_telegraph.position = Vector3(0.0, 0.045, 0.0)
	_sweep_telegraph.visible = false
	add_child(_sweep_telegraph)

	# 2. 突进铁山靠直线红区 (1.6m x 5.8m)
	_lunge_telegraph = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.60, 5.80)
	pm.center_offset = Vector3(0.0, 0.0, 2.90)
	_lunge_telegraph.mesh = pm
	_lunge_telegraph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lunge_mat = _make_telegraph_mat(Color(1.0, 0.32, 0.16, 0.36))
	_lunge_telegraph.material_override = _lunge_mat
	_lunge_telegraph.position = Vector3(0.0, 0.045, 0.0)
	_lunge_telegraph.visible = false
	add_child(_lunge_telegraph)

func _make_telegraph_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	return m

func _build_sector_disc_mesh(radius: float, arc_rad: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := arc_rad * 0.5
	for i in range(segs):
		var a0 := lerpf(-half, half, float(i) / float(segs))
		var a1 := lerpf(-half, half, float(i + 1) / float(segs))
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(sin(a0) * radius, 0.0, cos(a0) * radius))
		st.add_vertex(Vector3(sin(a1) * radius, 0.0, cos(a1) * radius))
	return st.commit()

func _hide_telegraphs() -> void:
	if _sweep_telegraph != null:
		_sweep_telegraph.visible = false
	if _lunge_telegraph != null:
		_lunge_telegraph.visible = false

func _physics_process(delta: float) -> void:
	_anim_clock += delta
	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if _lunge_cooldown > 0.0:
		_lunge_cooldown = maxf(0.0, _lunge_cooldown - delta)
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
	if _sprite_mat != null:
		var f := clampf(_flash_timer / 0.14, 0.0, 1.0)
		_sprite_mat.set_shader_parameter("flash_color", _flash_col)
		_sprite_mat.set_shader_parameter("flash_amount", f * 0.92)

	if _sprite_quad != null:
		_sprite_quad.scale = _sprite_quad.scale.lerp(Vector3.ONE, minf(1.0, delta * 14.0))

	match state:
		State.IDLE:
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 12.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 12.0))
			if target_player != null and is_instance_valid(target_player):
				var to_p := target_player.global_position - global_position
				to_p.y = 0.0
				if to_p.length_squared() > 0.04:
					_facing_yaw = lerp_angle(_facing_yaw, atan2(to_p.x, to_p.z), minf(1.0, delta * 4.0))
			_set_eye_color(Color(0.40, 0.94, 0.82))

		State.HITSTUN:
			_state_timer -= delta
			_hit_anim_elapsed += delta
			velocity.x = _knockback_vel.x
			velocity.z = _knockback_vel.z
			_knockback_vel = _knockback_vel.move_toward(Vector3.ZERO, 22.0 * delta)
			if _state_timer <= 0.0:
				state = State.APPROACH if sparring_active else State.IDLE
				_state_timer = 0.0

		State.DEFEATED:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 10.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 10.0))
			if _state_timer <= 0.0:
				sparring_active = false
				reset_puppet()
				if combat_feel != null:
					combat_feel.spawn_status_popup(global_position, "武傀已复原", Color(0.74, 0.96, 0.88))

		State.APPROACH:
			_set_eye_color(Color(1.0, 0.68, 0.28))
			if not _has_live_target():
				state = State.IDLE
				velocity = Vector3.ZERO
			else:
				var to_p := target_player.global_position - global_position
				to_p.y = 0.0
				var dist := to_p.length()
				if dist > 0.05:
					_facing_yaw = lerp_angle(_facing_yaw, atan2(to_p.x, to_p.z), minf(1.0, delta * 9.0))
				if _attack_cooldown <= 0.0 and dist <= 2.55:
					_begin_telegraph(AttackType.SWEEP, to_p)
				elif _attack_cooldown <= 0.0 and _lunge_cooldown <= 0.0 and dist >= 3.4 and dist <= 6.8:
					_begin_telegraph(AttackType.LUNGE, to_p)
				elif dist <= 2.35:
					state = State.STRAFE
					_state_timer = randf_range(0.55, 0.95)
					_strafe_sign = -_strafe_sign
				else:
					var dir := to_p.normalized()
					velocity.x = lerpf(velocity.x, dir.x * move_speed, minf(1.0, delta * 10.0))
					velocity.z = lerpf(velocity.z, dir.z * move_speed, minf(1.0, delta * 10.0))

		State.STRAFE:
			_set_eye_color(Color(1.0, 0.68, 0.28))
			_state_timer -= delta
			if not _has_live_target():
				state = State.IDLE
			else:
				var to_p := target_player.global_position - global_position
				to_p.y = 0.0
				var dist := to_p.length()
				var fwd := to_p.normalized() if dist > 0.05 else Vector3.BACK
				var right := Vector3(fwd.z, 0.0, -fwd.x)
				_facing_yaw = lerp_angle(_facing_yaw, atan2(fwd.x, fwd.z), minf(1.0, delta * 10.0))
				var sdir := (right * _strafe_sign + fwd * (0.35 if dist > 2.6 else -0.25)).normalized()
				velocity.x = lerpf(velocity.x, sdir.x * (move_speed * 0.68), minf(1.0, delta * 10.0))
				velocity.z = lerpf(velocity.z, sdir.z * (move_speed * 0.68), minf(1.0, delta * 10.0))
				if _attack_cooldown <= 0.0 and dist <= 2.75:
					_begin_telegraph(AttackType.SWEEP, to_p)
				elif _state_timer <= 0.0 or dist > 3.5:
					state = State.APPROACH

		State.TELEGRAPH:
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 16.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 16.0))
			_state_timer -= delta
			var dur := 0.62 if _attack_type == AttackType.SWEEP else 0.72
			var prog := 1.0 - clampf(_state_timer / dur, 0.0, 1.0)
			if _attack_type == AttackType.SWEEP and _sweep_mat != null:
				_sweep_mat.albedo_color.a = lerpf(0.24, 0.68, prog)
			elif _attack_type == AttackType.LUNGE and _lunge_mat != null:
				_lunge_mat.albedo_color.a = lerpf(0.24, 0.68, prog)
			if _state_timer <= 0.0:
				_begin_attack_strike()

		State.ATTACK:
			_state_timer -= delta
			if _attack_type == AttackType.LUNGE:
				velocity.x = _attack_dir.x * 16.5
				velocity.z = _attack_dir.z * 16.5
				if not _attack_hit_done:
					_check_lunge_hit()
			else:
				velocity.x = lerpf(velocity.x, _attack_dir.x * 3.0, minf(1.0, delta * 14.0))
				velocity.z = lerpf(velocity.z, _attack_dir.z * 3.0, minf(1.0, delta * 14.0))
				if not _attack_hit_done:
					_check_sweep_hit()
			if _state_timer <= 0.0:
				state = State.RECOVER
				_state_timer = 0.80 if _attack_type == AttackType.SWEEP else 0.98
				_attack_cooldown = 1.35 if _attack_type == AttackType.SWEEP else 1.75

		State.RECOVER:
			_set_eye_color(Color(0.88, 0.76, 0.44))
			velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 14.0))
			velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 14.0))
			_state_timer -= delta
			if _state_timer <= 0.0:
				state = State.APPROACH if sparring_active else State.IDLE

	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = -0.2

	move_and_slide()
	# Keep puppet inside courtyard stone ring boundaries
	global_position.x = clampf(global_position.x, -arena_half_extents.x, arena_half_extents.x)
	global_position.z = clampf(global_position.z, -arena_half_extents.y, arena_half_extents.y)

	_update_pixel_visuals(delta, false)

func _has_live_target() -> bool:
	return (
		target_player != null
		and is_instance_valid(target_player)
		and target_player.is_combat_targetable()
	)

func _begin_telegraph(kind: AttackType, to_player: Vector3) -> void:
	_attack_type = kind
	_attack_hit_done = false
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	_attack_dir = flat.normalized() if flat.length_squared() > 0.01 else Vector3(sin(_facing_yaw), 0.0, cos(_facing_yaw))
	_facing_yaw = atan2(_attack_dir.x, _attack_dir.z)
	state = State.TELEGRAPH
	_state_timer = 0.62 if kind == AttackType.SWEEP else 0.72
	_hide_telegraphs()
	if kind == AttackType.SWEEP and _sweep_telegraph != null:
		_sweep_telegraph.rotation.y = _facing_yaw
		_sweep_telegraph.visible = true
	elif kind == AttackType.LUNGE and _lunge_telegraph != null:
		_lunge_telegraph.rotation.y = _facing_yaw
		_lunge_telegraph.visible = true
		_lunge_cooldown = 4.6

func _begin_attack_strike() -> void:
	_hide_telegraphs()
	state = State.ATTACK
	_state_timer = 0.14 if _attack_type == AttackType.SWEEP else 0.28
	if _sprite_quad != null:
		_sprite_quad.scale = Vector3(1.10, 0.93, 1.0)
	if combat_feel != null:
		var kind := SkillMove.VfxKind.FIST_HEAVY if _attack_type == AttackType.SWEEP else SkillMove.VfxKind.FIST_DASH
		combat_feel.spawn_fist_vfx(global_position, _facing_yaw, kind)

func _check_sweep_hit() -> void:
	if not _has_live_target():
		return
	var delta_v := target_player.global_position - global_position
	if absf(delta_v.y) > 1.8:
		return
	var flat := Vector3(delta_v.x, 0.0, delta_v.z)
	var dist := flat.length()
	if dist > 2.75 + target_player.get_combat_radius():
		return
	if dist > 0.75 and flat.normalized().dot(_attack_dir) < cos(deg_to_rad(68.0)):
		return
	_attack_hit_done = true
	var ev := CombatHitEvent.new()
	ev.attacker = self
	ev.attacker_team = &"enemy"
	ev.move_id = &"puppet_sweep"
	ev.move_name = "横扫重拳"
	ev.damage = 16
	ev.is_heavy = false
	ev.hit_direction = flat.normalized() if dist > 0.05 else _attack_dir
	ev.knockback_vel = ev.hit_direction * 6.2
	ev.hit_stun_sec = 0.22
	ev.hit_stop_sec = 0.045
	ev.shake_trauma = 0.28
	ev.hit_point = target_player.get_combat_center()
	target_player.receive_combat_hit(ev)

func _check_lunge_hit() -> void:
	if not _has_live_target():
		return
	var delta_v := target_player.global_position - global_position
	if absf(delta_v.y) > 1.8:
		return
	var flat := Vector3(delta_v.x, 0.0, delta_v.z)
	if flat.length() > 1.25 + target_player.get_combat_radius():
		return
	_attack_hit_done = true
	var ev := CombatHitEvent.new()
	ev.attacker = self
	ev.attacker_team = &"enemy"
	ev.move_id = &"puppet_lunge"
	ev.move_name = "突进铁山靠"
	ev.damage = 22
	ev.is_heavy = true
	ev.hit_direction = _attack_dir
	ev.knockback_vel = _attack_dir * 9.2
	ev.hit_stun_sec = 0.30
	ev.hit_stop_sec = 0.065
	ev.shake_trauma = 0.42
	ev.hit_point = target_player.get_combat_center()
	target_player.receive_combat_hit(ev)

func _set_eye_color(_c: Color) -> void:
	# 灵瞳色相已烘焙进各状态像素图集（待机青/行走琥珀/蓄力攻击赤红/击倒熄灭）
	pass

func _find_key_sun() -> DirectionalLight3D:
	if _key_sun_light != null and is_instance_valid(_key_sun_light):
		return _key_sun_light
	var root := get_tree().current_scene
	if root == null:
		root = get_parent()
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is DirectionalLight3D and (n as DirectionalLight3D).shadow_enabled:
			_key_sun_light = n as DirectionalLight3D
			return _key_sun_light
		for c in n.get_children():
			stack.append(c)
	return null

func _compute_dir_idx(cam: Camera3D) -> int:
	if cam == null:
		return _current_dir_idx
	var cam_fwd_xz := Vector2(-cam.global_transform.basis.z.x, -cam.global_transform.basis.z.z)
	if cam_fwd_xz.length_squared() < 0.0001:
		return _current_dir_idx
	cam_fwd_xz = cam_fwd_xz.normalized()
	var cam_right_xz := Vector2(cam.global_transform.basis.x.x, cam.global_transform.basis.x.z).normalized()
	var to_cam_xz := -cam_fwd_xz
	var puppet_fwd_xz := Vector2(sin(_facing_yaw), cos(_facing_yaw))
	var rel_ang := atan2(puppet_fwd_xz.dot(cam_right_xz), puppet_fwd_xz.dot(to_cam_xz))
	var sector := TAU / 8.0
	if _current_dir_idx >= 0 and _current_dir_idx < 8:
		var cur_center := float(_current_dir_idx) * sector
		var diff := absf(wrapf(rel_ang - cur_center, -PI, PI))
		if diff < (sector * 0.5 + deg_to_rad(5.0)):
			return _current_dir_idx
	return posmod(int(round(rel_ang / sector)), 8)

func _update_sun_shadow_proxy() -> void:
	if _shadow_caster == null:
		return
	var sun := _find_key_sun()
	var light_ray_dir := Vector3(0.532, -0.309, -0.788).normalized()
	if sun != null:
		light_ray_dir = (-sun.global_transform.basis.z).normalized()
	var to_sun_hz := Vector3(-light_ray_dir.x, 0.0, -light_ray_dir.z)
	if to_sun_hz.length_squared() > 0.0001:
		var ray_hz_len := Vector2(light_ray_dir.x, light_ray_dir.z).length()
		to_sun_hz = to_sun_hz.normalized()
		_shadow_caster.global_rotation = Vector3(0.0, atan2(to_sun_hz.x, to_sun_hz.z), 0.0)
		if _sprite_mat != null:
			_sprite_mat.set_shader_parameter("shadow_ray_yz", Vector2(-ray_hz_len, light_ray_dir.y))
		if _contact_shadow != null:
			var shadow_hz := -to_sun_hz
			_contact_shadow.position = Vector3(shadow_hz.x * 0.04, 0.006, shadow_hz.z * 0.04)

func _update_pixel_visuals(delta: float, force: bool) -> void:
	if _sprite_mat == null or _sprite_quad == null:
		return
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null:
		var to_cam := cam.global_position - global_position
		to_cam.y = 0.0
		if to_cam.length_squared() > 0.0001:
			_sprite_quad.global_rotation = Vector3(0.0, atan2(to_cam.x, to_cam.z), 0.0)
	_update_sun_shadow_proxy()

	var dir_idx := _compute_dir_idx(cam)
	_current_dir_idx = dir_idx

	var hspeed := Vector2(velocity.x, velocity.z).length()
	if (state == State.APPROACH or state == State.STRAFE) and hspeed > 0.35:
		# 步幅锁地：8 帧对应约 1.85m 步程，杜绝滑步
		_walk_phase = fmod(_walk_phase + hspeed * delta * (8.0 / 1.85), 8.0)
	else:
		_walk_phase = 0.0

	var clip := "idle"
	var frame := int(floor(_anim_clock * 6.0)) % 8
	match state:
		State.IDLE:
			clip = "idle"
			frame = int(floor(_anim_clock * 6.0)) % 8
		State.APPROACH, State.STRAFE:
			if hspeed > 0.35:
				clip = "walk"
				frame = int(floor(_walk_phase)) % 8
			else:
				clip = "idle"
				frame = int(floor(_anim_clock * 6.0)) % 8
		State.TELEGRAPH:
			var dur := 0.62 if _attack_type == AttackType.SWEEP else 0.72
			var prog := clampf(1.0 - _state_timer / dur, 0.0, 0.999)
			clip = "telegraph_sweep" if _attack_type == AttackType.SWEEP else "telegraph_lunge"
			frame = clampi(int(floor(prog * 8.0)), 0, 7)
		State.ATTACK:
			var dur := 0.14 if _attack_type == AttackType.SWEEP else 0.28
			var prog := clampf(1.0 - _state_timer / dur, 0.0, 0.999)
			clip = "sweep" if _attack_type == AttackType.SWEEP else "lunge"
			frame = clampi(int(floor(prog * 8.0)), 0, 7)
		State.RECOVER:
			clip = "recover"
			frame = int(floor(_anim_clock * 6.5)) % 8
		State.HITSTUN:
			var prog := clampf(_hit_anim_elapsed / 0.22, 0.0, 0.999)
			clip = "hit"
			frame = clampi(int(floor(prog * 4.0)), 0, 3)
		State.DEFEATED:
			var prog := clampf((3.5 - _state_timer) / 0.45, 0.0, 0.999)
			clip = "defeated"
			frame = clampi(int(floor(prog * 4.0)), 0, 3)

	var total_frames: int = int(PUPPET_CLIPS.get(clip, 8))
	var rows := maxi(1, int(ceil(float(total_frames) / 4.0)))
	var sheet_key := "%s_d%d" % [clip, dir_idx]
	var tex_key := "%s_%d" % [sheet_key, frame]
	if force or tex_key != _last_tex_key:
		_last_tex_key = tex_key
		var entry: Dictionary = _sheet_cache.get(sheet_key, {})
		var albedo := entry.get("albedo", null) as Texture2D
		var normal := entry.get("normal", null) as Texture2D
		if albedo != null:
			var col := frame % 4
			var row := frame >> 2
			var region := Vector4(float(col) * 0.25, float(row) / float(rows), 0.25, 1.0 / float(rows))
			_sprite_mat.set_shader_parameter("sprite_region", region)
			_sprite_mat.set_shader_parameter("sprite_tex", albedo)
			_sprite_mat.set_shader_parameter("use_normal_map", normal != null)
			if normal != null:
				_sprite_mat.set_shader_parameter("normal_tex", normal)

func _refresh_overhead_label() -> void:
	if _label == null:
		return
	if sparring_active:
		_label.text = "%s · 切磋中" % display_name
		_label.modulate = Color(1.0, 0.86, 0.54)
	else:
		_label.text = "%s [待机 · 攻击或按B开战]" % display_name
		_label.modulate = Color(0.84, 0.94, 0.88)

func get_combat_team() -> StringName:
	return &"enemy"

func get_combat_center() -> Vector3:
	return global_position + Vector3(0.0, 1.05, 0.0)

func get_combat_radius() -> float:
	return 0.48

func is_combat_targetable() -> bool:
	return state != State.DEFEATED

func receive_combat_hit(event: CombatHitEvent) -> Dictionary:
	if state == State.DEFEATED:
		return {"result": &"ignored", "damage": 0, "perfect_dodge": false}

	# 陪练武傀不设血量上限（持续承伤、硬直、打断与击退，便于无限连招与闪避演练）
	var dmg := maxi(1, event.damage)
	_flash_col = Color(1.0, 0.94, 0.78)
	_flash_timer = 0.14
	if _sprite_quad != null:
		_sprite_quad.scale = Vector3(1.13, 0.89, 1.0) if event.is_heavy else Vector3(1.07, 0.94, 1.0)

	# 首次受到攻击时自动唤醒切磋（无需繁琐菜单）
	if not sparring_active:
		sparring_active = true
		_attack_cooldown = 0.65
		state_notice.emit("武傀已被唤醒进入切磋！")

	# 前摇期间：轻拳维持霸体方便练 Shift 闪避；第三段重拳(is_heavy)命中可触发「打断」！
	var in_committed_attack := (state == State.TELEGRAPH or state == State.ATTACK)
	var guard_break := in_committed_attack and event.is_heavy
	if not in_committed_attack or guard_break:
		_hide_telegraphs()
		state = State.HITSTUN
		_hit_anim_elapsed = 0.0
		_state_timer = maxf(0.18, event.hit_stun_sec * (1.25 if guard_break else 1.0))
		_knockback_vel = event.knockback_vel * (1.15 if guard_break else 0.85)
		if guard_break and combat_feel != null:
			combat_feel.spawn_status_popup(global_position, "打断！", Color(1.0, 0.86, 0.44))

	_refresh_overhead_label()
	return {"result": &"hit", "damage": dmg, "perfect_dodge": false}
