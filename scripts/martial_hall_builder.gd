extends Node3D
class_name MartialHallBuilder

## 独立「演武堂」训练营场景控制器（与 world_v2.tscn 完全隔离，绝不覆盖主世界地编与共用模型）
const ARENA_W := 32.0
const ARENA_D := 25.6
## 独立高空坐标层：与青岚主世界完全空间隔离，彻底杜绝任何残留地形/建筑碰撞体穿透地板
const HALL_WORLD_OFFSET := Vector3(0.0, 260.0, 0.0)
const SPAWN_POS := Vector3(0.0, 0.06, 7.2)
const SPAWN_YAW := PI
const EXIT_GATE_POS := Vector3(0.0, 0.0, 11.4)
const NORTH_STELE_POS := Vector3(0.0, 0.66, -10.8)
const PUPPET_ORIGIN := Vector3(0.0, 0.0, -3.2)
const RING_CENTER := Vector3(0.0, 0.0, -1.0)
const RING_APOTHEM := 6.22

const MH_ROOT := "res://assets/models/martial_hall/"
const TEX_ROOT := "res://assets/textures/pixel/"
const MH_COLORS := preload("res://scripts/martial_hall_colors.gd")
const WEST_SHADER := preload("res://shaders/west_cottage.gdshader")

var training_dummies: Array[TrainingDummy] = []
var sparring_puppet: SparringPuppet = null
var _built := false

var _mat_mh: Dictionary = {}
var _mat_mh_wall_foot: Dictionary = {}
var _mat_mh_ring_stone: Dictionary = {}
var _mat_architecture: Dictionary = {}
var _mat_pine_leaves: ShaderMaterial
var _mat_maple_leaves: ShaderMaterial
var _mat_bamboo_leaves: ShaderMaterial
var _mat_bamboo_culm: ShaderMaterial
var _mat_bark_pine: ShaderMaterial
var _mat_bark_maple: ShaderMaterial
var _mat_dragon_stele: ShaderMaterial
var _mat_lantern: ShaderMaterial
var _glb_cache: Dictionary = {}

func _ready() -> void:
	if not _built:
		build_hall()

func build_hall() -> void:
	if _built:
		return
	_built = true
	name = "MartialHallArena"
	_init_materials()
	_build_courtyard_floor_and_pavers()
	_build_central_octagonal_ring()
	_build_perimeter_walls_gate_and_lanterns()
	_build_north_shrine_and_martial_props()
	_build_outer_landscape_and_trees()
	_build_training_actors()

func bind_combat_context(player: CultivatorPlayer, feel: CombatFeel) -> void:
	if sparring_puppet != null:
		sparring_puppet.bind_arena(player, feel, to_global(PUPPET_ORIGIN))

func get_spawn_position() -> Vector3:
	return to_global(SPAWN_POS)

func get_spawn_yaw() -> float:
	return SPAWN_YAW

func is_near_exit_gate(pos: Vector3) -> bool:
	return not get_near_exit_info(pos).is_empty()

func get_near_exit_info(pos: Vector3) -> Dictionary:
	var local := to_local(pos)
	var d_gate := Vector2(local.x - EXIT_GATE_POS.x, local.z - EXIT_GATE_POS.z)
	if d_gate.length() <= 3.2:
		return {"anchor": to_global(EXIT_GATE_POS + Vector3(0.0, 1.75, 0.4)), "offset_m": 1.05}
	var d_stele := Vector2(local.x - NORTH_STELE_POS.x, local.z - NORTH_STELE_POS.z)
	if d_stele.length() <= 2.4:
		return {"anchor": to_global(NORTH_STELE_POS + Vector3(0.0, 1.65, 0.0)), "offset_m": 0.95}
	return {}

func reset_arena(player: CultivatorPlayer = null) -> void:
	for d in training_dummies:
		if is_instance_valid(d):
			d.reset_dummy()
	if sparring_puppet != null and is_instance_valid(sparring_puppet):
		sparring_puppet.reset_puppet()
	if player != null and is_instance_valid(player):
		player.reset_combat_state(true)
		player.apply_saved_transform(get_spawn_position(), SPAWN_YAW, false)

func toggle_puppet_sparring() -> bool:
	if sparring_puppet == null or not is_instance_valid(sparring_puppet):
		return false
	var next := not sparring_puppet.sparring_active
	sparring_puppet.set_sparring_active(next, true)
	return next

func _load_texture_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var t := load(res_path) as Texture2D
		if t != null:
			return t
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null

func _instantiate_mh_glb(fname: String) -> Node3D:
	var res_path := MH_ROOT + fname
	if ResourceLoader.exists(res_path):
		if not _glb_cache.has(res_path):
			_glb_cache[res_path] = load(res_path) as PackedScene
		var ps: PackedScene = _glb_cache[res_path]
		if ps != null:
			return ps.instantiate() as Node3D
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_path, st) == OK:
			return doc.generate_scene(st) as Node3D
	return null

func _extract_first_mesh(fname: String, apply_wall_foot: bool = false, use_ring_stone: bool = false) -> Mesh:
	var node := _instantiate_mh_glb(fname)
	if node == null:
		return null
	var found: Mesh = null
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var src_mesh: Mesh = (n as MeshInstance3D).mesh.duplicate() as Mesh
			for si in range(src_mesh.get_surface_count()):
				var sm := (n as MeshInstance3D).get_active_material(si)
				if sm != null:
					var mname := sm.resource_name.get_slice(".", 0)
					var rep := _resolve_mh_mat(mname, apply_wall_foot, use_ring_stone)
					if rep != null:
						src_mesh.surface_set_material(si, rep)
			found = src_mesh
			break
		for ch in n.get_children():
			stack.append(ch)
	node.free()
	return found

func _resolve_mh_mat(mname: String, wall_foot: bool = false, ring_stone: bool = false) -> Material:
	if wall_foot and _mat_mh_wall_foot.has(mname):
		return _mat_mh_wall_foot[mname]
	if ring_stone and _mat_mh_ring_stone.has(mname):
		return _mat_mh_ring_stone[mname]
	if _mat_mh.has(mname):
		return _mat_mh[mname]
	return null

func _apply_mh_materials(root: Node, cast_shadows: bool = true, wall_foot: bool = false, ring_stone: bool = false) -> void:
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
					var rep := _resolve_mh_mat(mname, wall_foot, ring_stone)
					if rep != null:
						mi.set_surface_override_material(si, rep)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in n.get_children():
			stack.append(ch)

func _place_mh(fname: String, pos: Vector3, yaw: float = 0.0, cast_shadows: bool = true, wall_foot: bool = false, scale_v: Vector3 = Vector3.ONE) -> Node3D:
	var node := _instantiate_mh_glb(fname)
	if node == null:
		return null
	node.position = pos
	node.rotation.y = yaw
	node.scale = scale_v
	_apply_mh_materials(node, cast_shadows, wall_foot)
	add_child(node)
	return node

func _mh_albedo_scale(slot: String) -> Vector3:
	# 对齐青岚镇主街青石在 2.65 日光下的明度，压实石砖、粉墙与青铜反光，保留层次不发白
	match slot:
		"Mat_MH_Stone0", "Mat_MH_Stone1", "Mat_MH_Stone3":
			return Vector3(0.46, 0.49, 0.53)
		"Mat_MH_Stone2":
			return Vector3(0.47, 0.47, 0.45)
		"Mat_MH_Lime":
			return Vector3(0.54, 0.55, 0.56)
		"Mat_MH_Bronze", "Mat_MH_Brass":
			return Vector3(0.62, 0.60, 0.56)
		"Mat_MH_Hemp", "Mat_MH_HempDark", "Mat_MH_BannerCloth", "Mat_MH_Waxwood":
			return Vector3(0.68, 0.68, 0.67)
		"Mat_MH_DarkCedar", "Mat_MH_Joinery", "Mat_MH_Walnut":
			return Vector3(0.84, 0.84, 0.84)
		"Mat_MH_TileRoof", "Mat_MH_RoofRidge", "Mat_MH_Vermilion", "Mat_MH_CliffRock":
			return Vector3(0.88, 0.88, 0.89)
		"Mat_MH_Steel":
			return Vector3(0.76, 0.78, 0.80)
		_:
			return Vector3.ONE

func _build_quantized_mat(row: Array, mul_rgb: Vector3, wall_foot: bool = false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WEST_SHADER
	var tex_spec: String = String(row[0])
	if tex_spec != "":
		mat.set_shader_parameter("grain", load(TEX_ROOT + tex_spec))
	mat.set_shader_parameter("glow", float(row[1]))
	if wall_foot:
		mat.set_shader_parameter("wall_foot", true)
	var src_tones: Array = row[2]
	var scaled: PackedVector4Array = PackedVector4Array()
	for v_any in src_tones:
		var v: Vector4 = v_any as Vector4
		scaled.append(Vector4(v.x * mul_rgb.x, v.y * mul_rgb.y, v.z * mul_rgb.z, v.w))
	mat.set_shader_parameter("tone_count", scaled.size())
	scaled.resize(7)
	mat.set_shader_parameter("tones", scaled)
	return mat

func _init_materials() -> void:
	var pal := preload("res://scripts/pixel_palette.gd").new()
	_mat_architecture = pal.architecture_v2()

	# 1. 演武堂全套独立量化材质（与青岚镇西坡民居着色器同源，按实机日光校平明度）
	_mat_mh.clear()
	for slot in MH_COLORS.FINISHES:
		var row: Array = MH_COLORS.FINISHES[slot]
		var tex_spec: String = String(row[0])
		if tex_spec.begins_with("DIRECT:"):
			var sm := StandardMaterial3D.new()
			var tex := _load_texture_safe(TEX_ROOT + tex_spec.substr("DIRECT:".length()))
			sm.albedo_texture = tex
			sm.albedo_color = Color(0.86, 0.86, 0.84)
			sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			sm.roughness = 0.88
			sm.metallic_specular = 0.08
			_mat_mh[slot] = sm
		else:
			_mat_mh[slot] = _build_quantized_mat(row, _mh_albedo_scale(String(slot)), false)

	# 墙基/北台基专用石材（略沉稳且带墙脚积灰潮斑）
	_mat_mh_wall_foot.clear()
	_mat_mh_ring_stone.clear()
	for s_key: String in ["Mat_MH_Stone0", "Mat_MH_Stone1", "Mat_MH_Stone2", "Mat_MH_Stone3"]:
		if MH_COLORS.FINISHES.has(s_key):
			var row: Array = MH_COLORS.FINISHES[s_key]
			_mat_mh_wall_foot[s_key] = _build_quantized_mat(row, Vector3(0.49, 0.51, 0.53), true)
			# 中央擂台石面略暖 8%，在压暗后的青石院中自然成为视线焦点而不刺眼
			_mat_mh_ring_stone[s_key] = _build_quantized_mat(row, Vector3(0.55, 0.55, 0.53), false)

	# 2. 共用植被/龙碑材质（仅读取，不改动共用资源）
	var craft_sh: Shader = load("res://shaders/pixel_craft.gdshader")
	var fol_sh: Shader = load("res://shaders/pixel_foliage_cluster.gdshader")
	_mat_pine_leaves = ShaderMaterial.new()
	_mat_pine_leaves.shader = fol_sh
	_mat_pine_leaves.set_shader_parameter("sprig", load(TEX_ROOT + "ws_atlas_pine.png"))
	_mat_pine_leaves.set_shader_parameter("sprig_normal", load(TEX_ROOT + "ws_atlas_pine_normal.png"))
	_mat_pine_leaves.set_shader_parameter("use_normal_map", true)
	_mat_pine_leaves.set_shader_parameter("normal_strength", 0.70)
	_mat_pine_leaves.set_shader_parameter("per_cluster_sway", true)
	_mat_pine_leaves.set_shader_parameter("tint", Color("#ebf2e8"))
	_mat_pine_leaves.set_shader_parameter("sway", 0.026)

	_mat_maple_leaves = ShaderMaterial.new()
	_mat_maple_leaves.shader = fol_sh
	_mat_maple_leaves.set_shader_parameter("sprig", load(TEX_ROOT + "ws_atlas_maple.png"))
	_mat_maple_leaves.set_shader_parameter("sprig_normal", load(TEX_ROOT + "ws_atlas_maple_normal.png"))
	_mat_maple_leaves.set_shader_parameter("use_normal_map", true)
	_mat_maple_leaves.set_shader_parameter("normal_strength", 0.72)
	_mat_maple_leaves.set_shader_parameter("per_cluster_sway", true)
	_mat_maple_leaves.set_shader_parameter("tint", Color("#f2e2d4"))
	_mat_maple_leaves.set_shader_parameter("sway", 0.044)

	_mat_bamboo_leaves = ShaderMaterial.new()
	_mat_bamboo_leaves.shader = fol_sh
	_mat_bamboo_leaves.set_shader_parameter("sprig", load(TEX_ROOT + "ws_sprig_bamboo.png"))
	_mat_bamboo_leaves.set_shader_parameter("tint", Color("#cadac0"))
	_mat_bamboo_leaves.set_shader_parameter("sway", 0.034)

	var sh_atlas: Shader = load("res://shaders/pixel_town_atlas.gdshader")
	_mat_bamboo_culm = ShaderMaterial.new()
	_mat_bamboo_culm.shader = sh_atlas
	_mat_bamboo_culm.set_shader_parameter("atlas", load(TEX_ROOT + "ws_bamboo_culm.png"))
	_mat_bamboo_culm.set_shader_parameter("tint", Color("#8ea66e"))
	_mat_bamboo_culm.set_shader_parameter("rough", 0.86)
	_mat_bamboo_culm.set_shader_parameter("spec", 0.08)
	_mat_bamboo_culm.set_shader_parameter("edge_ink", 0.20)

	_mat_bark_pine = ShaderMaterial.new()
	_mat_bark_pine.shader = craft_sh
	_mat_bark_pine.set_shader_parameter("paint", load(TEX_ROOT + "bark.png"))
	_mat_bark_pine.set_shader_parameter("dye", Color("8f877f"))
	_mat_bark_pine.set_shader_parameter("repeats", 0.38)
	_mat_bark_pine.set_shader_parameter("bark", true)

	_mat_bark_maple = ShaderMaterial.new()
	_mat_bark_maple.shader = craft_sh
	_mat_bark_maple.set_shader_parameter("paint", load(TEX_ROOT + "bark.png"))
	_mat_bark_maple.set_shader_parameter("dye", Color("967b72"))
	_mat_bark_maple.set_shader_parameter("repeats", 0.40)
	_mat_bark_maple.set_shader_parameter("bark", true)

	_mat_dragon_stele = ShaderMaterial.new()
	_mat_dragon_stele.shader = sh_atlas
	_mat_dragon_stele.set_shader_parameter("atlas", load(TEX_ROOT + "dragon_stele_pixel.png"))
	_mat_dragon_stele.set_shader_parameter("stone_shade", true)
	_mat_dragon_stele.set_shader_parameter("rough", 0.90)
	_mat_dragon_stele.set_shader_parameter("spec", 0.07)
	_mat_dragon_stele.set_shader_parameter("edge_ink", 0.20)

	_mat_lantern = _mat_architecture.get("Mat_LanternPaper", null) as ShaderMaterial

func _add_multimesh_batch(batch_name: String, mesh: Mesh, xforms: Array[Transform3D], cast_shadows: bool = false) -> void:
	if mesh == null or xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = batch_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _build_courtyard_floor_and_pavers() -> void:
	# 1. 平顺连续主地面碰撞体 + 暗泥灰缝底垫（避免实体石砖之间漏空，保留丝滑走跑与击退手感）
	var floor_body := StaticBody3D.new()
	floor_body.name = "CourtyardFloor"
	add_child(floor_body)

	var mortar_mi := MeshInstance3D.new()
	var mm_box := BoxMesh.new()
	mm_box.size = Vector3(ARENA_W + 0.8, 1.4, ARENA_D + 0.8)
	mortar_mi.mesh = mm_box
	mortar_mi.position = Vector3(0.0, -0.725, 0.0)
	mortar_mi.material_override = _mat_mh.get("Mat_MH_Mortar", null)
	mortar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	floor_body.add_child(mortar_mi)

	var floor_col := CollisionShape3D.new()
	var fbs := BoxShape3D.new()
	fbs.size = Vector3(ARENA_W + 1.2, 1.4, ARENA_D + 1.2)
	floor_col.shape = fbs
	floor_col.position = Vector3(0.0, -0.70, 0.0)
	floor_body.add_child(floor_col)

	# 2. 外围自然山坡草地底垫（沉在院基下方，配合墙外山石与松枫竹形成山中武馆纵深）
	var outer_mi := MeshInstance3D.new()
	var om := PlaneMesh.new()
	om.size = Vector2(180.0, 180.0)
	outer_mi.mesh = om
	outer_mi.position = Vector3(0.0, -0.42, 0.0)
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/pixel_craft.gdshader")
	grass_mat.set_shader_parameter("paint", load(TEX_ROOT + "v2_meadow_turf.png"))
	grass_mat.set_shader_parameter("dye", Color("b8c49e"))
	grass_mat.set_shader_parameter("repeats", 0.16)
	outer_mi.material_override = grass_mat
	add_child(outer_mi)

	# 3. 按砖型 4 组 MultiMesh 批量铺设厚实有倒角、磨损与色差的实体石砖（全院仅 4 次绘制调用！）
	var paver_meshes: Array[Mesh] = [
		_extract_first_mesh("mh_paver_a.glb"),
		_extract_first_mesh("mh_paver_b.glb"),
		_extract_first_mesh("mh_paver_c.glb"),
		_extract_first_mesh("mh_paver_d.glb"),
	]
	var buckets: Array = [[], [], [], []]
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	for iz in range(-23, 24):
		var gz := float(iz) * 0.56
		for ix in range(-19, 20):
			var gx := float(ix) * 0.84 + (0.42 if (iz & 1) != 0 else 0.0)
			if absf(gx) > 15.85 or absf(gz) > 12.65:
				continue
			var dx := absf(gx - RING_CENTER.x)
			var dz := absf(gz - RING_CENTER.z)
			var oct_d := maxf(maxf(dx, dz), (dx + dz) * 0.70710678)
			# 紧贴八角擂台外沿的砖块自然压入八角锁边石底下，杜绝任何黑缝缺口
			if oct_d < RING_APOTHEM - 0.12:
				continue
			if absf(gx) < 5.70 and gz < -8.85:
				continue
			var near_wall := absf(gx) > 14.0 or absf(gz) > 11.0
			var b_idx := 3 if (near_wall and rng.randf() < 0.45) else rng.randi_range(0, 2)
			# 砖厚 0.095m，顶面严格齐平于 y = 0.000..+0.005m 物理碰撞面，彻底杜绝脚掌穿模
			var py := rng.randf_range(-0.095, -0.090)
			if oct_d < RING_APOTHEM + 0.52:
				py -= 0.008
			var yaw := (PI if rng.randi_range(0, 1) == 1 else 0.0) + rng.randf_range(-0.016, 0.016)
			var basis := Basis.from_euler(Vector3(rng.randf_range(-0.008, 0.008), yaw, rng.randf_range(-0.008, 0.008)))
			(buckets[b_idx] as Array).append(Transform3D(basis, Vector3(gx, py, gz)))

	for i in range(4):
		var typed_arr: Array[Transform3D] = []
		for xf in buckets[i]:
			typed_arr.append(xf as Transform3D)
		_add_multimesh_batch("CourtyardPavers_%d" % i, paver_meshes[i], typed_arr, false)

	# 4. 西侧木人桩练功石席压边条石（顶面齐平 y = +0.008m，绝不吞脚）
	var curb_mesh := _extract_first_mesh("mh_curb_edge.glb")
	var curb_xfs: Array[Transform3D] = []
	for k in range(7):
		curb_xfs.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-10.2, -0.107, 3.5 - float(k) * 1.20)))
	for k in range(3):
		curb_xfs.append(Transform3D(Basis.IDENTITY, Vector3(-9.4 + float(k) * 1.15, -0.107, 4.1)))
		curb_xfs.append(Transform3D(Basis.IDENTITY, Vector3(-9.4 + float(k) * 1.15, -0.107, -4.3)))
	_add_multimesh_batch("TrainingBayCurbs", curb_mesh, curb_xfs, false)

	# 5. 墙根石缝小草与东/北院角落枫叶（严格收在边缘角落，绝不干扰战斗视线）
	var grass_mesh := _extract_first_mesh("mh_seam_grass.glb")
	var grass_pts: Array[Vector3] = [
		Vector3(-15.1, 0.0, -11.9), Vector3(-13.4, 0.0, -12.1), Vector3(-6.4, 0.0, -11.9),
		Vector3(6.6, 0.0, -11.9), Vector3(14.8, 0.0, -11.8), Vector3(15.0, 0.0, -6.2),
		Vector3(-15.0, 0.0, 4.6), Vector3(-14.9, 0.0, 11.7), Vector3(14.8, 0.0, 11.6),
		Vector3(-10.1, 0.0, 4.15), Vector3(-10.1, 0.0, -4.25), Vector3(-5.85, 0.0, -8.85),
		Vector3(5.85, 0.0, -8.85),
	]
	var grass_xfs: Array[Transform3D] = []
	for gp in grass_pts:
		var sc := rng.randf_range(0.82, 1.18)
		grass_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc, sc)), gp))
	_add_multimesh_batch("WallFootingGrass", grass_mesh, grass_xfs, false)

	var leaf_mesh := _extract_first_mesh("mh_maple_leaves.glb")
	var leaf_pts: Array[Vector3] = [
		Vector3(14.4, 0.004, -4.2), Vector3(14.1, 0.004, -2.6), Vector3(14.5, 0.004, 8.8),
		Vector3(13.8, 0.004, 10.6), Vector3(-14.2, 0.004, -10.4), Vector3(-13.4, 0.004, -11.4),
	]
	var leaf_xfs: Array[Transform3D] = []
	for lp in leaf_pts:
		leaf_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), lp))
	_add_multimesh_batch("CornerFallenLeaves", leaf_mesh, leaf_xfs, false)

func _build_central_octagonal_ring() -> void:
	# 中央八角青石嵌铜擂台：各件顶面精准压平至 y = +0.004..+0.016m，与 y=0 物理地面无缝贴合、踩边踩角绝不穿模吞脚！
	var ring_root := Node3D.new()
	ring_root.name = "CentralOctagonalRing"
	ring_root.position = RING_CENTER
	add_child(ring_root)

	var med := _instantiate_mh_glb("mh_ring_medallion.glb")
	if med != null:
		med.position = Vector3(0.0, -0.048, 0.0)
		med.scale = Vector3(1.0, 0.72, 1.0)
		_apply_mh_materials(med, false, false, true)
		ring_root.add_child(med)

	var wedge_m := _extract_first_mesh("mh_ring_wedge.glb", false, true)
	var curb_m := _extract_first_mesh("mh_ring_curb_seg.glb", true, false)
	var corner_m := _extract_first_mesh("mh_ring_corner_bronze.glb")

	var w_xfs: Array[Transform3D] = []
	var c_xfs: Array[Transform3D] = []
	var b_xfs: Array[Transform3D] = []
	for k in range(8):
		var ang := float(k) * PI * 0.25
		w_xfs.append(Transform3D(Basis(Vector3.UP, ang), RING_CENTER + Vector3(0.0, -0.048, 0.0)))
		c_xfs.append(Transform3D(Basis(Vector3.UP, ang).scaled(Vector3(1.0, 0.62, 1.0)), RING_CENTER + Vector3(0.0, -0.062, 0.0)))
		b_xfs.append(Transform3D(Basis(Vector3.UP, ang + PI * 0.125).scaled(Vector3(1.0, 0.62, 1.0)), RING_CENTER + Vector3(0.0, -0.070, 0.0)))

	_add_multimesh_batch("RingFloorWedges", wedge_m, w_xfs, false)
	_add_multimesh_batch("RingCurbSegments", curb_m, c_xfs, true)
	_add_multimesh_batch("RingBronzeCorners", corner_m, b_xfs, true)

func _build_perimeter_walls_gate_and_lanterns() -> void:
	# 1. 四周精确闭环青岚风粉墙黛瓦漏窗院墙（X=±16.00 共10段，Z=±12.80 共8段，零缝咬合！）
	var wall_s_mesh := _extract_first_mesh("mh_wall_straight.glb", true)
	var wall_w_mesh := _extract_first_mesh("mh_wall_window.glb", true)
	var s_xfs: Array[Transform3D] = []
	var w_xfs: Array[Transform3D] = []

	# 北墙（z = -12.80）：碑亭背后 4 段用实墙作沉稳照壁，左右对称漏花窗
	for i in range(10):
		var wx := -16.0 + float(i) * 3.20
		var xf := Transform3D(Basis.IDENTITY, Vector3(wx, 0.0, -12.80))
		if i in [0, 2, 7, 9]:
			w_xfs.append(xf)
		else:
			s_xfs.append(xf)
	# 南墙（z = +12.80）：西4段 + 中央 6.40m 山门 + 东4段
	for i in [0, 1, 2, 3, 6, 7, 8, 9]:
		var wx := -16.0 + float(i) * 3.20
		var xf := Transform3D(Basis.IDENTITY, Vector3(wx, 0.0, 12.80))
		if i in [1, 8]:
			w_xfs.append(xf)
		else:
			s_xfs.append(xf)
	# 西墙（x = -16.00）与东墙（x = +16.00）：各 8 段
	for j in range(8):
		var gz_w := 12.80 - float(j) * 3.20
		var gz_e := -12.80 + float(j) * 3.20
		var xf_w := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-16.00, 0.0, gz_w))
		var xf_e := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(16.00, 0.0, gz_e))
		if j in [1, 3, 5, 6]:
			w_xfs.append(xf_w)
			w_xfs.append(xf_e)
		else:
			s_xfs.append(xf_w)
			s_xfs.append(xf_e)

	_add_multimesh_batch("PerimeterWallStraight", wall_s_mesh, s_xfs, true)
	_add_multimesh_batch("PerimeterWallWindow", wall_w_mesh, w_xfs, true)

	# 四角瓦顶压角望柱
	for cp: Vector3 in [
		Vector3(-16.00, 0.0, -12.80), Vector3(16.00, 0.0, -12.80),
		Vector3(-16.00, 0.0, 12.80), Vector3(16.00, 0.0, 12.80),
	]:
		_place_mh("mh_wall_pier.glb", cp, 0.0, true, true)

	# 南侧返程山门（6.40m 总宽无缝对接南墙）
	_place_mh("mh_south_gate.glb", Vector3(0.0, 0.0, 12.80), 0.0, true, true)
	for sx: float in [-1.38, 1.38]:
		_add_warm_light(Vector3(sx, 2.58, 12.18), 1.35, 7.2)

	# 四角青石础小瓦檐挑梁木灯柱
	var lamp_specs: Array = [
		[Vector3(-10.2, 0.0, -9.2), 0.0],
		[Vector3(10.2, 0.0, -9.2), PI],
		[Vector3(-10.2, 0.0, 8.8), 0.0],
		[Vector3(10.2, 0.0, 8.8), PI],
	]
	for ls in lamp_specs:
		var lp: Vector3 = ls[0] as Vector3
		var lyaw: float = float(ls[1])
		_place_mh("mh_lantern_post.glb", lp, lyaw, true)
		var local_bulb := Basis(Vector3.UP, lyaw) * Vector3(0.46, 2.26, 0.0)
		_add_warm_light(lp + local_bulb, 1.55, 8.2)

	# 四角灯柱石础实体碰撞（防主角或武傀穿柱）
	var lamp_col := StaticBody3D.new()
	lamp_col.name = "LanternPostCollisions"
	add_child(lamp_col)
	for ls in lamp_specs:
		var lp: Vector3 = ls[0] as Vector3
		_add_box_col(lamp_col, lp + Vector3(0.0, 1.4, 0.0), Vector3(0.46, 2.8, 0.46))

	# 1. 四周围墙内侧地面碰撞（贴紧粉墙内沿，防止走路/闪避/击退穿入墙体）
	var walls := StaticBody3D.new()
	walls.name = "ArenaBoundaryWalls"
	add_child(walls)
	var wall_specs: Array = [
		[Vector3(0.0, 1.5, -12.60), Vector3(32.6, 3.0, 0.7)],
		[Vector3(-9.6, 1.5, 12.60), Vector3(13.2, 3.0, 0.7)],
		[Vector3(9.6, 1.5, 12.60), Vector3(13.2, 3.0, 0.7)],
		[Vector3(0.0, 1.5, 13.15), Vector3(6.4, 3.0, 0.7)],
		[Vector3(-15.75, 1.5, 0.0), Vector3(0.7, 3.0, 26.2)],
		[Vector3(15.75, 1.5, 0.0), Vector3(0.7, 3.0, 26.2)],
	]
	for ws in wall_specs:
		_add_box_col(walls, ws[0] as Vector3, ws[1] as Vector3)

	# 2. 围墙之外全高封闭空气墙 + 顶部防飞出天棚（拦截跳跃、南门外穿与按 F 御剑飞出围墙外）
	var air_walls := StaticBody3D.new()
	air_walls.name = "OuterAirWalls"
	add_child(air_walls)
	var air_specs: Array = [
		[Vector3(0.0, 20.0, -13.65), Vector3(36.0, 44.0, 1.4)],
		[Vector3(0.0, 20.0, 13.65), Vector3(36.0, 44.0, 1.4)],
		[Vector3(-16.85, 20.0, 0.0), Vector3(1.4, 44.0, 29.0)],
		[Vector3(16.85, 20.0, 0.0), Vector3(1.4, 44.0, 29.0)],
		[Vector3(0.0, 26.0, 0.0), Vector3(36.0, 1.0, 29.0)],
	]
	for aws in air_specs:
		_add_box_col(air_walls, aws[0] as Vector3, aws[1] as Vector3)

func _build_north_shrine_and_martial_props() -> void:
	# 1. 北侧两级青石须弥台基 + 中轴三步石阶（可自然走上台基参悟龙碑）
	_place_mh("mh_north_dais.glb", Vector3(0.0, 0.0, -10.8), 0.0, true, true)

	var dais_col := StaticBody3D.new()
	dais_col.name = "NorthDaisCollision"
	add_child(dais_col)
	# 台基顶面实体碰撞（y = 0.66）
	_add_box_col(dais_col, Vector3(0.0, 0.33, -10.8), Vector3(11.5, 0.66, 3.96))
	# 中轴平滑上台坡道碰撞（覆盖 3 级石阶 z ∈ [-8.80, -7.64]，坡角 ~28° 丝滑登阶不卡脚）
	var ramp_col := CollisionShape3D.new()
	var ramp_box := BoxShape3D.new()
	ramp_box.size = Vector3(2.86, 0.24, 1.48)
	ramp_col.shape = ramp_box
	ramp_col.position = Vector3(0.0, 0.24, -8.28)
	ramp_col.rotation.x = deg_to_rad(28.5)
	dais_col.add_child(ramp_col)
	# 左右次间寻杖矮栏与前排四根廊柱碰撞（保留中央 3.3m 进出通道完全敞开）
	_add_box_col(dais_col, Vector3(-3.12, 1.12, -9.50), Vector3(2.55, 0.90, 0.22))
	_add_box_col(dais_col, Vector3(3.12, 1.12, -9.50), Vector3(2.55, 0.90, 0.22))
	for px: float in [-4.50, -1.75, 1.75, 4.50]:
		_add_box_col(dais_col, Vector3(px, 2.20, -9.50), Vector3(0.44, 3.10, 0.44))

	# 2. 北侧三开间曲檐「演武堂」木构碑亭（含实体黑木金字匾额 + 檐下双暖灯）
	_place_mh("mh_north_pavilion.glb", Vector3(0.0, 0.66, -10.8), 0.0, true)
	for lx: float in [-4.42, 4.42]:
		_add_warm_light(Vector3(lx, 3.56, -9.02), 1.65, 9.0)

	# 3. 复用现有盘龙石碑（只读引用，绝不修改原共用模型），居碑亭中开间正轴
	var stele_scene := load("res://assets/models/dragon_stele.glb") as PackedScene
	if stele_scene != null:
		var stele := stele_scene.instantiate() as Node3D
		stele.name = "HallDragonStele"
		stele.position = Vector3(0.0, 0.66, -10.8)
		stele.scale = Vector3.ONE * 1.12
		_tint_prop_glb(stele)
		add_child(stele)
	_add_box_col(dais_col, Vector3(0.0, 2.05, -10.8), Vector3(1.18, 2.75, 0.76))

	# 4. 左右次间三足青铜香炉 + 武馆挂幡
	for sx: float in [-3.15, 3.15]:
		_place_mh("mh_incense_brazier.glb", Vector3(sx, 0.66, -10.8), 0.0, true)
		_place_mh("mh_martial_banner.glb", Vector3(sx, 3.68, -11.9), 0.0, true)

	# 5. 东侧榫卯实木兵器架 + 4 件独立兵器模型（刀、剑、枪、棍）+ 石锁 + 演武立鼓
	var rack_pos := Vector3(9.4, 0.0, -5.2)
	var rack_yaw := deg_to_rad(-24.0)
	_place_mh("mh_weapon_rack.glb", rack_pos, rack_yaw, true)
	var rack_basis := Basis(Vector3.UP, rack_yaw)
	var weapon_specs: Array = [
		["mh_weapon_dao.glb", -0.60, 0.21, 0.06],
		["mh_weapon_jian.glb", -0.20, 0.25, 0.05],
		["mh_weapon_spear.glb", 0.20, 0.21, 0.04],
		["mh_weapon_staff.glb", 0.60, 0.21, 0.05],
	]
	for ws in weapon_specs:
		var wp := rack_pos + rack_basis * Vector3(float(ws[1]), float(ws[2]), -0.02)
		var wn := _place_mh(String(ws[0]), wp, rack_yaw, true)
		if wn != null:
			wn.rotation.x = float(ws[3])

	_place_mh("mh_stone_lock.glb", Vector3(7.4, 0.0, -8.8), deg_to_rad(16.0), true)
	_place_mh("mh_stone_lock.glb", Vector3(8.4, 0.0, -8.6), deg_to_rad(-12.0), true)
	_place_mh("mh_war_drum.glb", Vector3(12.2, 0.0, -8.2), deg_to_rad(-34.0), true)

	# 东侧道具防穿模碰撞
	var props_col := StaticBody3D.new()
	props_col.name = "MartialPropsCollision"
	add_child(props_col)
	var rc := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	rb.size = Vector3(2.30, 1.55, 0.68)
	rc.shape = rb
	rc.position = rack_pos + Vector3(0.0, 0.78, 0.0)
	rc.rotation.y = rack_yaw
	props_col.add_child(rc)
	_add_box_col(props_col, Vector3(12.2, 0.65, -8.2), Vector3(1.05, 1.30, 0.92))
	_add_box_col(props_col, Vector3(7.9, 0.22, -8.7), Vector3(1.65, 0.44, 0.65))

func _build_outer_landscape_and_trees() -> void:
	# 1. 院墙外围层叠花岗山石，彻底打破死板平面草地
	var rock_specs: Array = [
		["mh_outer_rock_a.glb", Vector3(-12.2, -0.35, -16.2), 0.35, Vector3(1.15, 1.15, 1.15)],
		["mh_outer_rock_b.glb", Vector3(-7.4, -0.40, -17.4), -0.60, Vector3(1.05, 0.95, 1.05)],
		["mh_outer_rock_b.glb", Vector3(11.6, -0.35, -16.4), -0.45, Vector3(1.20, 1.18, 1.20)],
		["mh_outer_rock_a.glb", Vector3(7.2, -0.40, -17.6), 0.80, Vector3(0.95, 0.92, 0.95)],
		["mh_outer_rock_a.glb", Vector3(-19.2, -0.35, -8.2), 1.15, Vector3(1.18, 1.22, 1.18)],
		["mh_outer_rock_b.glb", Vector3(-19.6, -0.40, 2.5), -0.30, Vector3(1.10, 1.05, 1.10)],
		["mh_outer_rock_b.glb", Vector3(19.2, -0.35, -7.0), -1.10, Vector3(1.22, 1.15, 1.22)],
		["mh_outer_rock_a.glb", Vector3(19.4, -0.40, 4.2), 0.55, Vector3(1.08, 1.05, 1.08)],
	]
	for rs in rock_specs:
		_place_mh(String(rs[0]), rs[1] as Vector3, float(rs[2]), true, false, rs[3] as Vector3)

	# 2. 院墙外青松、红枫、翠竹多层次围合（只读实例化共用树木，不改原 GLB）
	var pine := load("res://assets/models/huangshan_pine.glb") as PackedScene
	var maple := load("res://assets/models/maple_tree.glb") as PackedScene
	var bamboo := load("res://assets/models/bamboo_clump.glb") as PackedScene
	var flora_specs: Array = [
		[pine,   Vector3(-16.2, -0.40, -15.4), 1.12, 0.4],
		[maple,  Vector3(-8.4, -0.40, -15.2),  1.02, 1.6],
		[pine,   Vector3(8.6, -0.40, -15.8),   1.08, 2.3],
		[pine,   Vector3(16.8, -0.40, -15.0),  1.16, 1.1],
		[bamboo, Vector3(13.2, -0.40, -15.2),  1.12, 0.7],
		[bamboo, Vector3(-18.2, -0.40, -3.6),  1.10, 0.4],
		[maple,  Vector3(-18.4, -0.40, 4.8),   1.00, 1.2],
		[maple,  Vector3(18.2, -0.40, -2.4),   1.08, 2.8],
		[bamboo, Vector3(18.0, -0.40, 7.6),    1.05, 1.9],
		[pine,   Vector3(-18.2, -0.40, 11.4),  1.05, 0.9],
		[pine,   Vector3(18.4, -0.40, 11.6),   1.02, 2.4],
	]
	for fs in flora_specs:
		var ps := fs[0] as PackedScene
		if ps == null:
			continue
		var node := ps.instantiate() as Node3D
		node.position = fs[1] as Vector3
		node.scale = Vector3.ONE * float(fs[2])
		node.rotation.y = float(fs[3])
		_tint_prop_glb(node)
		add_child(node)

func _build_training_actors() -> void:
	training_dummies.clear()
	var dummy_specs: Array = [
		["木人桩·甲", Vector3(-7.6, 0.0, 1.2), deg_to_rad(68.0)],
		["木人桩·乙", Vector3(-7.6, 0.0, -3.0), deg_to_rad(106.0)],
	]
	for ds in dummy_specs:
		var d := TrainingDummy.new()
		d.dummy_title = String(ds[0])
		d.position = ds[1] as Vector3
		d.rotation.y = float(ds[2])
		add_child(d)
		training_dummies.append(d)

	sparring_puppet = SparringPuppet.new()
	sparring_puppet.name = "SparringPuppet"
	sparring_puppet.position = PUPPET_ORIGIN
	add_child(sparring_puppet)

func _add_box_col(parent: StaticBody3D, pos: Vector3, sz: Vector3) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	c.shape = b
	c.position = pos
	parent.add_child(c)

func _add_warm_light(pos: Vector3, energy: float, rng_m: float) -> void:
	var pt := OmniLight3D.new()
	pt.light_color = Color(1.0, 0.78, 0.44)
	pt.light_energy = energy
	pt.omni_range = rng_m
	pt.shadow_enabled = false
	pt.position = pos
	add_child(pt)

func _tint_prop_glb(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.name.contains("CanopyShadowProxy"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				continue
			if mi.mesh != null:
				var cast_sh := true
				for si in range(mi.mesh.get_surface_count()):
					var src := mi.get_active_material(si)
					if src == null:
						continue
					var mname := src.resource_name.get_slice(".", 0)
					if mname.begins_with("Mat_True3D_Grass") or mname.begins_with("Mat_True3D_FallenMaple") or mname.begins_with("Mat_ParapetShrub"):
						mi.visible = false
						cast_sh = false
						continue
					if mname.begins_with("Mat_True3D_PineNeedles"):
						mi.set_surface_override_material(si, _mat_pine_leaves)
						cast_sh = false
					elif mname.begins_with("Mat_True3D_MapleLeaves"):
						mi.set_surface_override_material(si, _mat_maple_leaves)
						cast_sh = false
					elif mname.begins_with("Mat_True3D_BambooLeaves"):
						mi.set_surface_override_material(si, _mat_bamboo_leaves)
						cast_sh = false
					elif mname.begins_with("Mat_BambooCulm"):
						mi.set_surface_override_material(si, _mat_bamboo_culm)
					elif mname.begins_with("Mat_PineBark") or mname.begins_with("Mat_BarkPine"):
						mi.set_surface_override_material(si, _mat_bark_pine)
					elif mname.begins_with("Mat_MapleBark") or mname.begins_with("Mat_BarkMaple"):
						mi.set_surface_override_material(si, _mat_bark_maple)
					elif mname == "Mat_DragonStele":
						mi.set_surface_override_material(si, _mat_dragon_stele)
					elif mname == "Mat_LanternPaper" and _mat_lantern != null:
						mi.set_surface_override_material(si, _mat_lantern)
						cast_sh = false
					elif _mat_architecture.has(mname):
						mi.set_surface_override_material(si, _mat_architecture[mname])
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in n.get_children():
			stack.append(ch)
