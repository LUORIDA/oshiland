extends Node
class_name CombatFeel

## 打击感中枢：
## - 真实时时钟顿帧（Time.get_ticks_usec()，退出场景自动恢复 Engine.time_scale = 1.0）
## - Trauma 平方衰减震屏偏移（不覆盖相机主跟随）
## - 3D 像素风飘字（伤害 / 暴击 / 化劲 / 招式提示）
## - 徒手拳风、震地气环、击中火花、轻功残影（零外部贴图依赖）

const HIT_STOP_SCALE := 0.05
const TRAUMA_DECAY := 2.4

var trauma: float = 0.0
var shake_offset: Vector3 = Vector3.ZERO

var _hit_stop_end_usec: int = 0
var _hit_stop_active: bool = false
var _shake_clock: float = 0.0
var _vfx_root: Node3D = null

func _ready() -> void:
	name = "CombatFeel"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_vfx_root = Node3D.new()
	_vfx_root.name = "CombatVfxRoot"
	add_child(_vfx_root)

func _exit_tree() -> void:
	if _hit_stop_active or not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0
		_hit_stop_active = false

func trigger_hit_stop(duration_sec: float) -> void:
	if duration_sec <= 0.002:
		return
	var now := Time.get_ticks_usec()
	var target_end := now + int(duration_sec * 1_000_000.0)
	_hit_stop_end_usec = maxi(_hit_stop_end_usec, target_end)
	if not _hit_stop_active:
		_hit_stop_active = true
		Engine.time_scale = HIT_STOP_SCALE

func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _hit_stop_active and now >= _hit_stop_end_usec:
		_hit_stop_active = false
		Engine.time_scale = 1.0

	# Use unscaled delta for trauma decay so screen shake vibrates cleanly during hit-stop!
	var real_dt := minf(0.05, delta / maxf(Engine.time_scale, 0.01))
	_shake_clock += real_dt
	if trauma > 0.001:
		trauma = maxf(0.0, trauma - TRAUMA_DECAY * real_dt)
		var mag := trauma * trauma
		var sx := sin(_shake_clock * 67.0) * 0.24 + cos(_shake_clock * 113.0) * 0.10
		var sy := cos(_shake_clock * 79.0) * 0.20 + sin(_shake_clock * 97.0) * 0.08
		shake_offset = Vector3(sx, sy, 0.0) * mag
	else:
		trauma = 0.0
		shake_offset = Vector3.ZERO

func clear_vfx() -> void:
	if _vfx_root == null:
		return
	for ch in _vfx_root.get_children():
		ch.queue_free()

func spawn_damage_number(world_pos: Vector3, amount: int, is_crit: bool = false, is_player_hit: bool = false) -> void:
	if _vfx_root == null or DisplayServer.get_name() == "headless":
		return
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 12
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.08, 0.06, 0.05, 0.96)
	if is_player_hit:
		lbl.text = "-%d" % amount
		lbl.font_size = 38
		lbl.modulate = Color(1.0, 0.36, 0.32)
	elif is_crit:
		lbl.text = "会心 %d!" % amount
		lbl.font_size = 46
		lbl.modulate = Color(1.0, 0.86, 0.32)
	else:
		lbl.text = "%d" % amount
		lbl.font_size = 36
		lbl.modulate = Color(0.98, 0.95, 0.86)
	lbl.pixel_size = 0.0065
	_vfx_root.add_child(lbl)
	var jitter := Vector3(randf_range(-0.26, 0.26), randf_range(0.05, 0.22), randf_range(-0.18, 0.18))
	lbl.global_position = world_pos + Vector3(0.0, 0.35, 0.0) + jitter
	lbl.scale = Vector3.ONE * (1.35 if is_crit else 1.15)

	var tw := lbl.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + (0.95 if is_crit else 0.72), 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "scale", Vector3.ONE * 0.92, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.24).set_delay(0.36)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, 0.24).set_delay(0.36)
	tw.chain().tween_callback(lbl.queue_free)

func spawn_status_popup(world_pos: Vector3, text: String, tint: Color = Color(0.55, 0.98, 0.86)) -> void:
	if _vfx_root == null or DisplayServer.get_name() == "headless":
		return
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 13
	lbl.text = text
	lbl.font_size = 34
	lbl.pixel_size = 0.0062
	lbl.modulate = tint
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0.06, 0.08, 0.10, 0.96)
	_vfx_root.add_child(lbl)
	lbl.global_position = world_pos + Vector3(0.0, 1.55, 0.0)

	var tw := lbl.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 0.82, 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.28).set_delay(0.50)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, 0.28).set_delay(0.50)
	tw.chain().tween_callback(lbl.queue_free)

func spawn_hit_sparks(world_pos: Vector3, dir_xz: Vector3, is_heavy: bool = false) -> void:
	if _vfx_root == null or DisplayServer.get_name() == "headless":
		return
	var core := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22 if is_heavy else 0.14
	sph.height = sph.radius * 2.0
	sph.radial_segments = 10
	sph.rings = 6
	core.mesh = sph
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cmat := _make_vfx_mat(Color(1.0, 0.92, 0.62, 0.92) if is_heavy else Color(0.98, 0.96, 0.88, 0.88), true)
	core.material_override = cmat
	_vfx_root.add_child(core)
	core.global_position = world_pos

	var tw := core.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(core, "scale", Vector3.ONE * (2.6 if is_heavy else 1.8), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(cmat, "albedo_color:a", 0.0, 0.16)
	tw.chain().tween_callback(core.queue_free)

	# Directional shock ring
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.20
	tm.outer_radius = 0.29 if is_heavy else 0.25
	tm.rings = 16
	tm.ring_segments = 6
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rmat := _make_vfx_mat(Color(0.98, 0.90, 0.72, 0.80) if is_heavy else Color(0.95, 0.94, 0.88, 0.72), true)
	ring.material_override = rmat
	_vfx_root.add_child(ring)
	ring.global_position = world_pos
	var fdir := Vector3(dir_xz.x, 0.0, dir_xz.z)
	if fdir.length_squared() > 0.001:
		ring.look_at(world_pos + fdir.normalized(), Vector3.UP)
		ring.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	ring.scale = Vector3(0.4, 0.22, 0.4)

	var rtw := ring.create_tween()
	rtw.set_ignore_time_scale(true)
	rtw.set_parallel(true)
	var end_s := 3.1 if is_heavy else 2.1
	rtw.tween_property(ring, "scale", Vector3(end_s, 0.16, end_s), 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	rtw.tween_property(rmat, "albedo_color:a", 0.0, 0.20)
	rtw.chain().tween_callback(ring.queue_free)

func spawn_fist_vfx(origin: Vector3, yaw: float, kind: SkillMove.VfxKind) -> void:
	if _vfx_root == null or DisplayServer.get_name() == "headless":
		return
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw)).normalized()
	var right := Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()

	match kind:
		SkillMove.VfxKind.FIST_JAB, SkillMove.VfxKind.FIST_HOOK, SkillMove.VfxKind.FIST_HEAVY:
			# 凡人基础拳脚直接使用角色自身出拳动画，不叠加白色弧线/气锥特效。
			return

		SkillMove.VfxKind.FIST_DASH:
			# 寸劲冲拳：双层破风气锥 + 气劲光带
			_spawn_punch_cone(origin + Vector3(0.0, 0.95, 0.0) + fwd * 0.45, fwd, right, Color(0.54, 0.98, 0.88, 0.88), 2.10)
			_spawn_punch_cone(origin + Vector3(0.0, 0.95, 0.0) + fwd * 0.95, fwd, right, Color(1.0, 0.88, 0.48, 0.82), 1.55)

		SkillMove.VfxKind.FIST_BURST:
			# 震地气劲：地面金色+青玉双层扩扩散冲击波环
			for layer_idx: int in range(2):
				var ring := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 0.72
				tm.outer_radius = 0.94 if layer_idx == 0 else 0.84
				tm.rings = 30
				tm.ring_segments = 6
				ring.mesh = tm
				ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var col := Color(1.0, 0.84, 0.40, 0.88) if layer_idx == 0 else Color(0.46, 0.96, 0.86, 0.82)
				var mat := _make_vfx_mat(col, true)
				ring.material_override = mat
				_vfx_root.add_child(ring)
				ring.global_position = origin + Vector3(0.0, 0.12 + float(layer_idx) * 0.22, 0.0)
				ring.scale = Vector3(0.35, 0.24, 0.35)
				var tw := ring.create_tween()
				tw.set_ignore_time_scale(true)
				tw.set_parallel(true)
				var max_r := 3.65 if layer_idx == 0 else 2.85
				tw.tween_property(ring, "scale", Vector3(max_r, 0.14, max_r), 0.28 + float(layer_idx) * 0.06).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				tw.tween_property(mat, "albedo_color:a", 0.0, 0.24).set_delay(0.08)
				tw.chain().tween_callback(ring.queue_free)

func _spawn_punch_cone(start_pos: Vector3, fwd: Vector3, _right: Vector3, col: Color, length_m: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.52
	cm.height = length_m
	cm.radial_segments = 14
	cm.rings = 1
	mi.mesh = cm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := _make_vfx_mat(col, true)
	mi.material_override = mat
	_vfx_root.add_child(mi)
	mi.global_position = start_pos + fwd * (length_m * 0.35)
	mi.look_at(mi.global_position + fwd, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	mi.scale = Vector3(0.45, 0.55, 0.45)

	var tw := mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.22, 1.35, 1.22), 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "global_position", start_pos + fwd * (length_m * 1.15), 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.18).set_delay(0.04)
	tw.chain().tween_callback(mi.queue_free)

func spawn_afterimage(world_pos: Vector3, cam_rot_y: float, sprite_tex: Texture2D, quad_size: Vector2, quad_center_y: float, tint: Color = Color(0.88, 0.88, 0.86, 0.46), sprite_region: Vector4 = Vector4(0.0, 0.0, 1.0, 1.0)) -> void:
	if _vfx_root == null or sprite_tex == null or DisplayServer.get_name() == "headless":
		return
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = quad_size
	qm.center_offset = Vector3(0.0, quad_center_y, 0.0)
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = sprite_tex
	mat.albedo_color = tint
	if sprite_region.z < 0.999 or sprite_region.w < 0.999 or sprite_region.x > 0.001 or sprite_region.y > 0.001:
		var tsz := sprite_tex.get_size()
		var pad_x := (0.5 / tsz.x) if tsz.x > 0.0 else 0.0
		var pad_y := (0.5 / tsz.y) if tsz.y > 0.0 else 0.0
		mat.uv1_scale = Vector3(maxf(0.0001, sprite_region.z - pad_x * 2.0), maxf(0.0001, sprite_region.w - pad_y * 2.0), 1.0)
		mat.uv1_offset = Vector3(sprite_region.x + pad_x, sprite_region.y + pad_y, 0.0)
	mi.material_override = mat
	_vfx_root.add_child(mi)
	mi.global_position = world_pos
	mi.global_rotation = Vector3(0.0, cam_rot_y, 0.0)

	var tw := mi.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)

func _make_vfx_mat(col: Color, additive: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.albedo_color = col
	return mat

func _build_crescent_mesh(inner_r: float, outer_r: float, arc_rad: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := arc_rad * 0.5
	for i in range(segs):
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := lerpf(-half, half, t0)
		var a1 := lerpf(-half, half, t1)
		var w0 := sin(t0 * PI)
		var w1 := sin(t1 * PI)
		var r_in0 := lerpf(outer_r * 0.92, inner_r, w0)
		var r_in1 := lerpf(outer_r * 0.92, inner_r, w1)
		var p_in0 := Vector3(sin(a0) * r_in0, 0.0, cos(a0) * r_in0)
		var p_out0 := Vector3(sin(a0) * outer_r, 0.0, cos(a0) * outer_r)
		var p_in1 := Vector3(sin(a1) * r_in1, 0.0, cos(a1) * r_in1)
		var p_out1 := Vector3(sin(a1) * outer_r, 0.0, cos(a1) * outer_r)
		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p_in0)
		st.set_uv(Vector2(t0, 1.0)); st.add_vertex(p_out0)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p_out1)
		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p_in0)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p_out1)
		st.set_uv(Vector2(t1, 0.0)); st.add_vertex(p_in1)
	return st.commit()
