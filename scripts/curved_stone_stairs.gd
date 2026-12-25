@tool
extends Path3D
class_name CurvedStoneStairs

# 《欧世兰德传奇 2.0》 Real-Time Curved Stone Staircase Generator (Godot 4.7 Path3D @tool)
# Drop into `scenes/world_v2.tscn` under `StoneTerracesAndStairs`, drag Bezier points & handles
# in the 3D Editor viewport, and get real-time curved carved stone treads, curved side cheek walls,
# deep cliff-hugging masonry foundations, finial posts, and smooth walkable collision ramps!

@export_range(1.2, 6.0, 0.05) var stair_width: float = 3.20:
	set(v):
		stair_width = v
		_queue_rebuild()

@export var spread_turn := false:
	set(value):
		spread_turn = value
		_queue_rebuild()

@export_range(4, 48, 1) var step_count: int = 16:
	set(v):
		step_count = maxi(2, v)
		_queue_rebuild()

@export_range(0.18, 0.65, 0.02) var cheek_width: float = 0.34:
	set(v):
		cheek_width = v
		_queue_rebuild()

@export_range(0.20, 0.90, 0.02) var cheek_height: float = 0.44:
	set(v):
		cheek_height = v
		_queue_rebuild()

@export_range(0.6, 8.0, 0.1) var skirt_depth: float = 4.20:
	set(v):
		skirt_depth = v
		_queue_rebuild()

@export var end_finials: bool = true:
	set(v):
		end_finials = v
		_queue_rebuild()

@export_range(4, 24, 1) var ramp_segments: int = 10:
	set(v):
		ramp_segments = maxi(2, v)
		_queue_rebuild()

static var _cached_tread_mat: Material = null
static var _cached_cheek_mat: Material = null

var _rebuild_pending := false
var _built_runtime_collision := false

func _enter_tree() -> void:
	if not curve_changed.is_connected(_on_curve_changed):
		curve_changed.connect(_on_curve_changed)
	if curve == null:
		curve = Curve3D.new()
		curve.add_point(Vector3(0.0, 0.0, 0.0), Vector3.ZERO, Vector3(0.0, -0.8, 1.8))
		curve.add_point(Vector3(1.5, -3.5, 5.5), Vector3(-1.8, 0.8, 0.0), Vector3.ZERO)
	_queue_rebuild()

func _ready() -> void:
	if not curve_changed.is_connected(_on_curve_changed):
		curve_changed.connect(_on_curve_changed)
	rebuild(not Engine.is_editor_hint())

func _on_curve_changed() -> void:
	_queue_rebuild()

func _queue_rebuild() -> void:
	if not is_inside_tree():
		return
	if _rebuild_pending:
		return
	_rebuild_pending = true
	call_deferred("_flush_rebuild")

func _flush_rebuild() -> void:
	_rebuild_pending = false
	if not is_inside_tree():
		return
	rebuild(not Engine.is_editor_hint() or _built_runtime_collision)

static func _ensure_materials() -> void:
	if _cached_tread_mat != null and _cached_cheek_mat != null:
		return
	var pal_script := load("res://scripts/pixel_palette.gd") as GDScript
	if pal_script != null:
		var pal = pal_script.new()
		var arch: Dictionary = pal.architecture_v2()
		_cached_tread_mat = arch.get("Mat_HillTread")
		_cached_cheek_mat = arch.get("Mat_HillStone")

func _frame_at(s: float, total_len: float) -> Dictionary:
	var sc := clampf(s, 0.0, total_len)
	var p := curve.sample_baked(sc)
	var eps := minf(0.08, total_len * 0.02)
	var p_a := curve.sample_baked(maxf(0.0, sc - eps))
	var p_b := curve.sample_baked(minf(total_len, sc + eps))
	var dp := p_b - p_a
	var fwd := Vector3(dp.x, 0.0, dp.z)
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.BACK
	else:
		fwd = fwd.normalized()
	# 折返平台上方的急弯若逐级取瞬时切线，内侧相邻踏步会挤在一起。
	# 将转角沿全段分摊，首尾仍对齐平台，踏步、侧墙、碰撞共用同一截面。
	if spread_turn and curve.point_count == 2:
		var start := curve.get_point_out(0)
		var end := -curve.get_point_in(1)
		start.y = 0.0
		end.y = 0.0
		if not start.is_zero_approx() and not end.is_zero_approx():
			fwd = start.normalized().slerp(end.normalized(), sc / total_len)
	var right := Vector3(fwd.z, 0.0, -fwd.x).normalized()
	return {"p": p, "fwd": fwd, "right": right}

func _add_quad(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	expected_n: Vector3,
	uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, uv_d: Vector2
) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot(expected_n) < 0.0:
		var tb := b; b = d; d = tb
		var tu := uv_b; uv_b = uv_d; uv_d = tu
		n = (c - a).cross(b - a)
	var fn := n.normalized()
	st.set_normal(fn)
	st.set_uv(uv_a); st.add_vertex(a)
	st.set_uv(uv_b); st.add_vertex(b)
	st.set_uv(uv_c); st.add_vertex(c)
	st.set_uv(uv_a); st.add_vertex(a)
	st.set_uv(uv_c); st.add_vertex(c)
	st.set_uv(uv_d); st.add_vertex(d)

func _add_prism_box(st: SurfaceTool, center: Vector3, right: Vector3, fwd: Vector3, sx: float, sy: float, sz: float) -> void:
	var hx := right * (sx * 0.5)
	var hy := Vector3.UP * (sy * 0.5)
	var hz := fwd * (sz * 0.5)
	var t0 := center - hx + hy - hz
	var t1 := center + hx + hy - hz
	var t2 := center + hx + hy + hz
	var t3 := center - hx + hy + hz
	var b0 := center - hx - hy - hz
	var b1 := center + hx - hy - hz
	var b2 := center + hx - hy + hz
	var b3 := center - hx - hy + hz
	_add_quad(st, t0, t1, t2, t3, Vector3.UP, Vector2(0, 0), Vector2(sx, 0), Vector2(sx, sz), Vector2(0, sz))
	_add_quad(st, b3, b2, b1, b0, Vector3.DOWN, Vector2(0, 0), Vector2(sx, 0), Vector2(sx, sz), Vector2(0, sz))
	_add_quad(st, b0, b1, t1, t0, -fwd, Vector2(0, 0), Vector2(sx, 0), Vector2(sx, sy), Vector2(0, sy))
	_add_quad(st, b2, b3, t3, t2, fwd, Vector2(0, 0), Vector2(sx, 0), Vector2(sx, sy), Vector2(0, sy))
	_add_quad(st, b3, b0, t0, t3, -right, Vector2(0, 0), Vector2(sz, 0), Vector2(sz, sy), Vector2(0, sy))
	_add_quad(st, b1, b2, t2, t1, right, Vector2(0, 0), Vector2(sz, 0), Vector2(sz, sy), Vector2(0, sy))

func _add_finial(st: SurfaceTool, base_p: Vector3, right: Vector3, fwd: Vector3, w: float) -> void:
	var h := 0.72
	_add_prism_box(st, base_p + Vector3.UP * (h * 0.5 - 0.15), right, fwd, w, h + 0.30, w)
	_add_prism_box(st, base_p + Vector3.UP * (h + 0.05), right, fwd, w * 1.24, 0.10, w * 1.24)
	# Carved faceted stone lotus knob cap on top of finial pillar
	var cap_w := w * 0.68
	_add_prism_box(st, base_p + Vector3.UP * (h + 0.18), right, fwd, cap_w, 0.16, cap_w)
	_add_prism_box(st, base_p + Vector3.UP * (h + 0.29), right, fwd, cap_w * 0.58, 0.08, cap_w * 0.58)

func rebuild(with_collision: bool = false) -> void:
	_built_runtime_collision = with_collision
	var old := get_node_or_null("_GenCurvedStairs")
	if old != null:
		remove_child(old)
		old.queue_free()
	if curve == null or curve.point_count < 2:
		return
	var total_len := curve.get_baked_length()
	if total_len < 0.25:
		return

	_ensure_materials()

	# Transient container (owner = null -> ZERO baked mesh/collider bloat saved into .tscn!)
	var container := Node3D.new()
	container.name = "_GenCurvedStairs"
	add_child(container)

	var p_start := curve.sample_baked(0.0)
	var p_end := curve.sample_baked(total_len)
	var descending := p_start.y >= p_end.y
	var hw := stair_width * 0.5
	var hw_out := hw + cheek_width

	# 1. Curved Wedge Step Treads (each tread is strictly level left-to-right and wedges smoothly around curves!)
	var st_t := SurfaceTool.new()
	st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ds := total_len / float(step_count)
	var overlap := minf(0.045, ds * 0.22)
	for i in range(step_count):
		var s0 := float(i) * ds
		var s1 := float(i + 1) * ds
		if descending:
			s0 = maxf(0.0, s0 - (overlap if i > 0 else 0.0))
		else:
			s1 = minf(total_len, s1 + (overlap if i < step_count - 1 else 0.0))
		var f0 := _frame_at(s0, total_len)
		var f1 := _frame_at(s1, total_len)
		var p0: Vector3 = f0["p"]
		var p1: Vector3 = f1["p"]
		var r0: Vector3 = f0["right"]
		var r1: Vector3 = f1["right"]
		var top_y := p0.y if descending else p1.y
		var bot_y := minf(p0.y, p1.y) - 0.46
		var tl0 := Vector3(p0.x - r0.x * hw, top_y, p0.z - r0.z * hw)
		var tr0 := Vector3(p0.x + r0.x * hw, top_y, p0.z + r0.z * hw)
		var tr1 := Vector3(p1.x + r1.x * hw, top_y, p1.z + r1.z * hw)
		var tl1 := Vector3(p1.x - r1.x * hw, top_y, p1.z - r1.z * hw)
		var bl0 := Vector3(tl0.x, bot_y, tl0.z)
		var br0 := Vector3(tr0.x, bot_y, tr0.z)
		var br1 := Vector3(tr1.x, bot_y, tr1.z)
		var bl1 := Vector3(tl1.x, bot_y, tl1.z)
		var seg_d := s1 - s0
		var seg_h := top_y - bot_y
		var fwd_mid: Vector3 = ((f0["fwd"] as Vector3) + (f1["fwd"] as Vector3)).normalized()
		# 外沿磨出窄斜面，踏步的碰撞仍由整条坡面承担。
		var lip := minf(0.022 + 0.004 * (i % 3), seg_d * 0.12)
		var inset := lip / seg_d
		var l := tl1.lerp(tl0, inset) if descending else tl0.lerp(tl1, inset)
		var r := tr1.lerp(tr0, inset) if descending else tr0.lerp(tr1, inset)
		var outer_l := (tl1 if descending else tl0) - Vector3.UP * lip
		var outer_r := (tr1 if descending else tr0) - Vector3.UP * lip
		var across := Vector2(stair_width, 0)
		var along := Vector2(0, seg_d)
		_add_quad(st_t, tl0 if descending else l, tr0 if descending else r, r if descending else tr1, l if descending else tl1, Vector3.UP, Vector2.ZERO, across, across + along, along)
		_add_quad(st_t, l, r, outer_r, outer_l, Vector3.UP, Vector2.ZERO, across, across + Vector2(0, lip), Vector2(0, lip))
		if descending:
			tl1 = outer_l
			tr1 = outer_r
		else:
			tl0 = outer_l
			tr0 = outer_r
		_add_quad(st_t, bl1, br1, tr1, tl1, fwd_mid, Vector2.ZERO, across, Vector2(stair_width, seg_h), Vector2(0, seg_h))
		_add_quad(st_t, br0, bl0, tl0, tr0, -fwd_mid, Vector2.ZERO, across, Vector2(stair_width, seg_h), Vector2(0, seg_h))
		# Left & right ends (tucked cleanly into cheek walls)
		_add_quad(st_t, bl0, bl1, tl1, tl0, -r0, Vector2(0, 0), Vector2(seg_d, 0), Vector2(seg_d, seg_h), Vector2(0, seg_h))
		_add_quad(st_t, br1, br0, tr0, tr1, r0, Vector2(0, 0), Vector2(seg_d, 0), Vector2(seg_d, seg_h), Vector2(0, seg_h))

	var mi_treads := MeshInstance3D.new()
	mi_treads.name = "MtnStairV2_Step_Treads"
	mi_treads.mesh = st_t.commit()
	if _cached_tread_mat != null:
		mi_treads.set_surface_override_material(0, _cached_tread_mat)
		mi_treads.set_instance_shader_parameter("curve_width", stair_width)
		mi_treads.set_instance_shader_parameter("top_tread_y", maxf(p_start.y, p_end.y))
	container.add_child(mi_treads)

	# 2. Curved Carved Stone Cheek Walls + Deep Solid Foundation Core + End Finials
	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slices := maxi(step_count, 16)
	var frames: Array = []
	for k in range(slices + 1):
		frames.append(_frame_at(total_len * float(k) / float(slices), total_len))

	for sgn: float in [-1.0, 1.0]:
		var x_a: float = sgn * hw
		var x_b: float = sgn * hw_out
		var x_in := minf(x_a, x_b)
		var x_out := maxf(x_a, x_b)
		for k in range(slices):
			var fa: Dictionary = frames[k]
			var fb: Dictionary = frames[k + 1]
			var pa: Vector3 = fa["p"]
			var pb: Vector3 = fb["p"]
			var ra: Vector3 = fa["right"]
			var rb: Vector3 = fb["right"]
			var seg_l := pa.distance_to(pb)
			var a_ti := Vector3(pa.x + ra.x * x_in,  pa.y + cheek_height, pa.z + ra.z * x_in)
			var a_to := Vector3(pa.x + ra.x * x_out, pa.y + cheek_height, pa.z + ra.z * x_out)
			var b_ti := Vector3(pb.x + rb.x * x_in,  pb.y + cheek_height, pb.z + rb.z * x_in)
			var b_to := Vector3(pb.x + rb.x * x_out, pb.y + cheek_height, pb.z + rb.z * x_out)
			var a_bi := Vector3(a_ti.x, pa.y - skirt_depth, a_ti.z)
			var a_bo := Vector3(a_to.x, pa.y - skirt_depth, a_to.z)
			var b_bi := Vector3(b_ti.x, pb.y - skirt_depth, b_ti.z)
			var b_bo := Vector3(b_to.x, pb.y - skirt_depth, b_to.z)
			var r_mid := (ra + rb).normalized()
			var h_wall := cheek_height + skirt_depth
			# Top coping along curved cheek
			_add_quad(st_c, a_ti, a_to, b_to, b_ti, Vector3.UP, Vector2(0, 0), Vector2(cheek_width, 0), Vector2(cheek_width, seg_l), Vector2(0, seg_l))
			# Side faces (+r_mid faces out of x_out, -r_mid faces out of x_in)
			_add_quad(st_c, a_bo, b_bo, b_to, a_to, r_mid, Vector2(0, 0), Vector2(seg_l, 0), Vector2(seg_l, h_wall), Vector2(0, h_wall))
			_add_quad(st_c, b_bi, a_bi, a_ti, b_ti, -r_mid, Vector2(0, 0), Vector2(seg_l, 0), Vector2(seg_l, h_wall), Vector2(0, h_wall))
			# End caps
			if k == 0:
				_add_quad(st_c, a_bo, a_bi, a_ti, a_to, -(fa["fwd"] as Vector3), Vector2(0, 0), Vector2(cheek_width, 0), Vector2(cheek_width, h_wall), Vector2(0, h_wall))
			if k == slices - 1:
				_add_quad(st_c, b_bi, b_bo, b_to, b_ti, fb["fwd"] as Vector3, Vector2(0, 0), Vector2(cheek_width, 0), Vector2(cheek_width, h_wall), Vector2(0, h_wall))

	# Solid curved under-stair masonry foundation core so steep cliff sides are 100% solid stone
	for k in range(slices):
		var fa: Dictionary = frames[k]
		var fb: Dictionary = frames[k + 1]
		var pa: Vector3 = fa["p"]
		var pb: Vector3 = fb["p"]
		var ra: Vector3 = fa["right"]
		var rb: Vector3 = fb["right"]
		var a_tl := Vector3(pa.x - ra.x * hw, pa.y - 0.16, pa.z - ra.z * hw)
		var a_tr := Vector3(pa.x + ra.x * hw, pa.y - 0.16, pa.z + ra.z * hw)
		var b_tl := Vector3(pb.x - rb.x * hw, pb.y - 0.16, pb.z - rb.z * hw)
		var b_tr := Vector3(pb.x + rb.x * hw, pb.y - 0.16, pb.z + rb.z * hw)
		var a_bl := Vector3(a_tl.x, pa.y - skirt_depth, a_tl.z)
		var a_br := Vector3(a_tr.x, pa.y - skirt_depth, a_tr.z)
		var b_bl := Vector3(b_tl.x, pb.y - skirt_depth, b_tl.z)
		var b_br := Vector3(b_tr.x, pb.y - skirt_depth, b_tr.z)
		if k == 0:
			_add_quad(st_c, a_br, a_bl, a_tl, a_tr, -(fa["fwd"] as Vector3), Vector2(0, 0), Vector2(stair_width, 0), Vector2(stair_width, skirt_depth), Vector2(0, skirt_depth))
		if k == slices - 1:
			_add_quad(st_c, b_bl, b_br, b_tr, b_tl, fb["fwd"] as Vector3, Vector2(0, 0), Vector2(stair_width, 0), Vector2(stair_width, skirt_depth), Vector2(0, skirt_depth))
		_add_quad(st_c, b_bl, b_br, a_br, a_bl, Vector3.DOWN, Vector2(0, 0), Vector2(stair_width, 0), Vector2(stair_width, 1.0), Vector2(0, 1.0))

	if end_finials:
		var fin_w: float = cheek_width * 1.18
		for end_idx: int in [0, slices]:
			var fe: Dictionary = frames[end_idx]
			var pe: Vector3 = fe["p"]
			var re: Vector3 = fe["right"]
			var fwde: Vector3 = fe["fwd"]
			for sgn: float in [-1.0, 1.0]:
				var post_p: Vector3 = pe + re * (sgn * (hw + cheek_width * 0.5))
				_add_finial(st_c, post_p, re, fwde, fin_w)

	var mi_cheeks := MeshInstance3D.new()
	mi_cheeks.name = "Kit_StairCheeks_SOLID"
	mi_cheeks.mesh = st_c.commit()
	if _cached_cheek_mat != null:
		mi_cheeks.set_surface_override_material(0, _cached_cheek_mat)
	container.add_child(mi_cheeks)

	if with_collision:
		mi_cheeks.create_trimesh_collision()
		add_walk_surface(container, walk_strip())

# 每截左右端点共用，弯道内侧不会出现相邻碰撞盒的竖直端面；全段贴合视觉踏步高度，首尾加平顺过渡。
func walk_strip() -> PackedVector3Array:
	var strip := PackedVector3Array()
	var length := curve.get_baked_length()
	var count := maxi(ramp_segments, step_count)
	var ds := length / float(step_count)
	var descending := curve.sample_baked(0.0).y >= curve.sample_baked(length).y
	var step_offset := minf(ds * 0.78, 0.32)
	var top_break := minf(ds * 0.65, length * 0.5)
	var lead := minf(ds * 0.55, 0.22)
	var hw := stair_width * 0.5
	var f_start := _frame_at(0.0, length)
	var f_end := _frame_at(length, length)
	var p_start: Vector3 = f_start["p"]
	var fwd_start: Vector3 = f_start["fwd"]
	var right_start: Vector3 = f_start["right"]
	var p_end: Vector3 = f_end["p"]
	var fwd_end: Vector3 = f_end["fwd"]
	var right_end: Vector3 = f_end["right"]

	var rows: Array = []
	if descending:
		var top_y: float = p_start.y + 0.015
		var bot_y: float = p_end.y + 0.015
		rows.append([Vector3(p_start.x - fwd_start.x * 0.48, top_y, p_start.z - fwd_start.z * 0.48), right_start])
		rows.append([Vector3(p_start.x, top_y, p_start.z), right_start])
		var f_tb := _frame_at(top_break, length)
		var p_tb: Vector3 = f_tb["p"]
		rows.append([Vector3(p_tb.x, top_y, p_tb.z), f_tb["right"]])
		for i in range(1, count + 1):
			var s := length * float(i) / float(count)
			if s <= top_break + 0.02:
				continue
			var frame := _frame_at(s, length)
			var center: Vector3 = frame["p"]
			center.y = curve.sample_baked(clampf(s - step_offset, 0.0, length)).y + 0.015
			rows.append([center, frame["right"]])
		rows.append([Vector3(p_end.x + fwd_end.x * lead, bot_y, p_end.z + fwd_end.z * lead), right_end])
		rows.append([Vector3(p_end.x + fwd_end.x * 0.56, bot_y, p_end.z + fwd_end.z * 0.56), right_end])
	else:
		var bot_y: float = p_start.y + 0.015
		var top_y: float = p_end.y + 0.015
		rows.append([Vector3(p_start.x - fwd_start.x * 0.56, bot_y, p_start.z - fwd_start.z * 0.56), right_start])
		rows.append([Vector3(p_start.x - fwd_start.x * lead, bot_y, p_start.z - fwd_start.z * lead), right_start])
		for i in range(0, count):
			var s := length * float(i) / float(count)
			if s >= length - top_break - 0.02:
				continue
			var frame := _frame_at(s, length)
			var center: Vector3 = frame["p"]
			center.y = curve.sample_baked(clampf(s + step_offset, 0.0, length)).y + 0.015
			rows.append([center, frame["right"]])
		var f_tb := _frame_at(length - top_break, length)
		var p_tb: Vector3 = f_tb["p"]
		rows.append([Vector3(p_tb.x, top_y, p_tb.z), f_tb["right"]])
		rows.append([Vector3(p_end.x, top_y, p_end.z), right_end])
		rows.append([Vector3(p_end.x + fwd_end.x * 0.48, top_y, p_end.z + fwd_end.z * 0.48), right_end])

	for row in rows:
		var center: Vector3 = row[0]
		var side: Vector3 = (row[1] as Vector3) * hw
		strip.append(center - side)
		strip.append(center + side)
	return strip

static func add_walk_surface(parent: Node3D, strip: PackedVector3Array) -> void:
	var faces := PackedVector3Array()
	for k in range(0, strip.size() - 2, 2):
		faces.append_array(PackedVector3Array([strip[k], strip[k+1], strip[k+3],
			strip[k], strip[k+3], strip[k+2]]))
	var surface := ConcavePolygonShape3D.new()
	surface.set_faces(faces)
	var body := StaticBody3D.new()
	body.name = "StairWalkSurface"
	var collider := CollisionShape3D.new()
	collider.shape = surface
	body.add_child(collider)
	parent.add_child(body)
