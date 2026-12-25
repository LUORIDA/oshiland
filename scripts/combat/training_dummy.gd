extends StaticBody3D
class_name TrainingDummy

## 演武堂木人桩：用于测试拳脚连招节奏、判定距离与伤害统计
@export var dummy_title: String = "木人桩"

const MH_COLORS := preload("res://scripts/martial_hall_colors.gd")
const WEST_SHADER := preload("res://shaders/west_cottage.gdshader")
const TEX_ROOT := "res://assets/textures/pixel/"
const DUMMY_BASE_GLB := "res://assets/models/martial_hall/mh_dummy_base.glb"
const DUMMY_BODY_GLB := "res://assets/models/martial_hall/mh_dummy_body.glb"

var _body_pivot: Node3D
var _label: Label3D
var _wood_mat: StandardMaterial3D
var _wrap_mat: StandardMaterial3D
var _flash_mats: Array[ShaderMaterial] = []

var _wobble_vel := Vector2.ZERO
var _wobble_ang := Vector2.ZERO
var _flash_timer := 0.0
var _combo_hits: int = 0
var _combo_damage: int = 0
var _combo_idle_timer: float = 0.0

func _ready() -> void:
	add_to_group("combat_actor")
	_build_visuals()
	_build_collision()

func _build_collision() -> void:
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.40
	cyl.height = 1.78
	col.shape = cyl
	col.position = Vector3(0.0, 0.89, 0.0)
	add_child(col)

func _load_glb(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path):
		var ps := load(res_path) as PackedScene
		if ps != null:
			return ps.instantiate() as Node3D
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_path, st) == OK:
			return doc.generate_scene(st) as Node3D
	return null

func _dummy_albedo_scale(mat_name: String) -> Vector3:
	match mat_name:
		"Mat_MH_Stone0", "Mat_MH_Stone1", "Mat_MH_Stone2", "Mat_MH_Stone3":
			return Vector3(0.49, 0.51, 0.53)
		"Mat_MH_Hemp", "Mat_MH_HempDark", "Mat_MH_Waxwood":
			return Vector3(0.68, 0.68, 0.67)
		"Mat_MH_Walnut", "Mat_MH_DarkCedar":
			return Vector3(0.84, 0.84, 0.84)
		"Mat_MH_Brass":
			return Vector3(0.66, 0.64, 0.60)
		_:
			return Vector3.ONE

func _make_mh_shader_mat(mat_name: String) -> ShaderMaterial:
	if not MH_COLORS.FINISHES.has(mat_name):
		return null
	var row: Array = MH_COLORS.FINISHES[mat_name]
	var tex_name: String = String(row[0])
	if tex_name.begins_with("DIRECT:"):
		return null
	var mat := ShaderMaterial.new()
	mat.shader = WEST_SHADER
	if tex_name != "":
		mat.set_shader_parameter("grain", load(TEX_ROOT + tex_name))
	mat.set_shader_parameter("glow", float(row[1]))
	var mul := _dummy_albedo_scale(mat_name)
	var src_tones: Array = row[2]
	var tones := PackedVector4Array()
	for v_any in src_tones:
		var v: Vector4 = v_any as Vector4
		tones.append(Vector4(v.x * mul.x, v.y * mul.y, v.z * mul.z, v.w))
	mat.set_shader_parameter("tone_count", tones.size())
	tones.resize(7)
	mat.set_shader_parameter("tones", tones)
	return mat

func _apply_mh_materials(root: Node, collect_flash: bool) -> void:
	var local_cache: Dictionary = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for si in range(mi.mesh.get_surface_count()):
					var src := mi.get_active_material(si)
					if src == null:
						continue
					var mname := src.resource_name.get_slice(".", 0)
					if not local_cache.has(mname):
						var sh := _make_mh_shader_mat(mname)
						local_cache[mname] = sh
						if collect_flash and sh != null:
							_flash_mats.append(sh)
					var target_mat: ShaderMaterial = local_cache[mname]
					if target_mat != null:
						mi.set_surface_override_material(si, target_mat)
		for ch in n.get_children():
			stack.append(ch)

func _build_visuals() -> void:
	_flash_mats.clear()
	_body_pivot = Node3D.new()
	_body_pivot.position = Vector3(0.0, 0.22, 0.0)

	var base_node := _load_glb(DUMMY_BASE_GLB)
	var body_node := _load_glb(DUMMY_BODY_GLB)
	if base_node != null and body_node != null:
		base_node.name = "DummyStoneBase"
		_apply_mh_materials(base_node, false)
		add_child(base_node)

		add_child(_body_pivot)
		body_node.name = "DummyWoodBody"
		_apply_mh_materials(body_node, true)
		_body_pivot.add_child(body_node)
	else:
		if base_node != null:
			base_node.queue_free()
		if body_node != null:
			body_node.queue_free()
		_build_fallback_primitives()

	# 头顶连击与伤害统计牌
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.text = dummy_title
	_label.font_size = 26
	_label.pixel_size = 0.0056
	_label.modulate = Color(0.95, 0.90, 0.74)
	_label.outline_size = 8
	_label.outline_modulate = Color(0.08, 0.07, 0.06, 0.94)
	_label.position = Vector3(0.0, 2.28, 0.0)
	add_child(_label)

func _build_fallback_primitives() -> void:
	var base := MeshInstance3D.new()
	var base_m := CylinderMesh.new()
	base_m.top_radius = 0.46
	base_m.bottom_radius = 0.54
	base_m.height = 0.24
	base_m.radial_segments = 8
	base.mesh = base_m
	base.position = Vector3(0.0, 0.12, 0.0)
	var stone_m := StandardMaterial3D.new()
	stone_m.albedo_color = Color(0.54, 0.55, 0.52)
	stone_m.roughness = 0.92
	base.material_override = stone_m
	add_child(base)

	add_child(_body_pivot)
	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color(0.50, 0.34, 0.20)
	_wood_mat.roughness = 0.86
	_wood_mat.emission_enabled = true
	_wood_mat.emission = Color(1.0, 0.94, 0.78)
	_wood_mat.emission_energy_multiplier = 0.0

	_wrap_mat = StandardMaterial3D.new()
	_wrap_mat.albedo_color = Color(0.76, 0.67, 0.48)
	_wrap_mat.roughness = 0.94
	_wrap_mat.emission_enabled = true
	_wrap_mat.emission = Color(1.0, 0.94, 0.78)
	_wrap_mat.emission_energy_multiplier = 0.0

	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.20
	tm.bottom_radius = 0.23
	tm.height = 1.56
	tm.radial_segments = 10
	trunk.mesh = tm
	trunk.position = Vector3(0.0, 0.78, 0.0)
	trunk.material_override = _wood_mat
	_body_pivot.add_child(trunk)

func _process(delta: float) -> void:
	# 弹簧受击回弹摇摆
	var stiffness := 135.0
	var damping := 11.5
	var acc := -_wobble_ang * stiffness - _wobble_vel * damping
	_wobble_vel += acc * delta
	_wobble_ang += _wobble_vel * delta
	if _body_pivot != null:
		_body_pivot.rotation.x = clampf(_wobble_ang.y, -0.45, 0.45)
		_body_pivot.rotation.z = clampf(-_wobble_ang.x, -0.45, 0.45)
		_body_pivot.scale = _body_pivot.scale.lerp(Vector3.ONE, minf(1.0, delta * 18.0))

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		var f := clampf(_flash_timer / 0.12, 0.0, 1.0)
		for sh in _flash_mats:
			sh.set_shader_parameter("glow", f * 1.15)
		if _wood_mat != null:
			_wood_mat.emission_energy_multiplier = f * 1.4
		if _wrap_mat != null:
			_wrap_mat.emission_energy_multiplier = f * 1.5

	if _combo_hits > 0:
		_combo_idle_timer += delta
		if _combo_idle_timer >= 2.8:
			reset_dummy()

func reset_dummy() -> void:
	_combo_hits = 0
	_combo_damage = 0
	_combo_idle_timer = 0.0
	if _label != null:
		_label.text = dummy_title
		_label.modulate = Color(0.95, 0.90, 0.74)

func get_combat_team() -> StringName:
	return &"training"

func get_combat_center() -> Vector3:
	return global_position + Vector3(0.0, 1.05, 0.0)

func get_combat_radius() -> float:
	return 0.48

func is_combat_targetable() -> bool:
	return true

func receive_combat_hit(event: CombatHitEvent) -> Dictionary:
	_combo_hits += 1
	_combo_damage += event.damage
	_combo_idle_timer = 0.0
	_flash_timer = 0.12
	var impulse := (3.8 if event.is_heavy else 2.2)
	_wobble_vel += Vector2(event.hit_direction.x, event.hit_direction.z) * impulse
	if _body_pivot != null:
		_body_pivot.scale = Vector3(1.14, 0.88, 1.14) if event.is_heavy else Vector3(1.08, 0.94, 1.08)
	if _label != null:
		_label.text = "%s\n%d连击 · %d伤" % [dummy_title, _combo_hits, _combo_damage]
		_label.modulate = Color(1.0, 0.88, 0.46)
	return {"result": &"hit", "damage": event.damage, "perfect_dodge": false}
