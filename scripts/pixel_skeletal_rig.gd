extends Node
class_name PixelSkeletalRig

# Real-Time 165Hz 2D Modular Skeletal + Physics Pixel Rig (Godot SubViewport -> HD-2D 3D Billboard)
# Replaces discrete frame-only animation with continuous skeletal gait, bending knees/elbows,
# 2nd-order spring physics celadon hair ribbon & coat hems, natural eye blinking, landing squash,
# and snappy turn transitions — rasterized onto a crisp 96x96 nearest-neighbor pixel grid so
# existing 3D sunlight, 360° shadow proxy, X-ray occlusion & 1px ink outline work 100% seamlessly!

const CANVAS_SIZE := 96
const FOOT_BASELINE_Y := 89.0

var character_id: String = "hero_ws"
var viewport: SubViewport = null
var rig_root: Node2D = null
var body_pivot: Node2D = null # Anchored at foot baseline (48, 89) for true grounded squash & stretch!

# Active view state ("front", "side", "back") + mirror flip for West-facing side view
var active_view: String = "side"
var flip_h: bool = false
var _last_view_key: String = ""

# View containers & part mesh handles
var view_nodes: Dictionary = {}   # view_name -> Node2D
var part_meshes: Dictionary = {}  # view_name -> { part_name -> { node, base_verts, pivot, w, h, rows } }
var eye_overlays: Dictionary = {} # view_name -> Node2D (blinking eyelid covers)

# Continuous 60-165Hz animation & physics state
var _time := 0.0
var _stride_phase := 0.0
var _walk_blend := 0.0
var _flight_blend := 0.0
var _air_blend := 0.0
var _cast_blend := 0.0
var _prev_on_floor := true
var _land_squash := 0.0
var _turn_squash := 0.0

# 2nd-order spring physics for multi-segment celadon hair ribbon & coat hem!
var _ribbon_angle := 0.0
var _ribbon_vel := 0.0
var _robe_angle := 0.0
var _robe_vel := 0.0
var _head_nod := 0.0
var _head_nod_vel := 0.0

# Natural periodic eye blinking
var _blink_cooldown := 2.6
var _blink_timer := 0.0

static func has_rig_pack(cid: String) -> bool:
	if cid.strip_edges() == "" or cid == "spirit_orb":
		return false
	return (
		ResourceLoader.exists("res://assets/sprites/%s_rig/side/head.png" % cid) and
		ResourceLoader.exists("res://assets/sprites/%s_rig/front/head.png" % cid) and
		ResourceLoader.exists("res://assets/sprites/%s_rig/back/head.png" % cid)
	)

func setup(cid: String) -> bool:
	character_id = cid
	# Dedicated headless server NEVER allocates a SubViewport (keeps ECS RAM < 60MB)
	if DisplayServer.get_name() == "headless":
		return false
	if not has_rig_pack(cid):
		return false

	viewport = SubViewport.new()
	viewport.name = "PixelRigViewport"
	viewport.size = Vector2i(CANVAS_SIZE, CANVAS_SIZE)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	add_child(viewport)

	rig_root = Node2D.new()
	rig_root.name = "RigRoot"
	viewport.add_child(rig_root)

	# Body pivot sits right on the hero's boots at (48, 89) so squash/stretch/turn keep feet 100% glued to floor!
	body_pivot = Node2D.new()
	body_pivot.name = "BodyPivot"
	body_pivot.position = Vector2(48.0, FOOT_BASELINE_Y)
	rig_root.add_child(body_pivot)

	_build_view_side()
	_build_view_front()
	_build_view_back()
	_apply_view_visibility("side", false, true)
	return true

func get_viewport_texture() -> Texture2D:
	return viewport.get_texture() if viewport != null else null

func _load_part(view: String, part_name: String) -> Texture2D:
	return load("res://assets/sprites/%s_rig/%s/%s.png" % [character_id, view, part_name]) as Texture2D

# Builds a crisp deformable vertical-strip Polygon2D mesh (supports true knee/elbow/ribbon/skirt bending!)
func _create_deformable_part(parent: Node2D, view: String, part_name: String, pos: Vector2, pivot_uv: Vector2, rows: int, z_ord: int) -> Dictionary:
	var tex := _load_part(view, part_name)
	if tex == null:
		return {}
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var px := w * pivot_uv.x
	var py := h * pivot_uv.y

	var poly := Polygon2D.new()
	poly.name = part_name
	poly.texture = tex
	poly.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	poly.position = pos
	poly.z_index = z_ord

	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var polys: Array = []
	for r in range(rows + 1):
		var v := float(r) / float(rows)
		var y_local := v * h - py
		verts.append(Vector2(-px, y_local))
		verts.append(Vector2(w - px, y_local))
		uvs.append(Vector2(0.0, v * h))
		uvs.append(Vector2(w, v * h))
	for r in range(rows):
		var i0 := r * 2
		polys.append(PackedInt32Array([i0, i0 + 1, i0 + 3, i0 + 2]))

	poly.polygon = verts
	poly.uv = uvs
	poly.polygons = polys
	parent.add_child(poly)

	var rec := {
		"node": poly,
		"base_pos": pos,
		"base_verts": verts.duplicate(),
		"w": w,
		"h": h,
		"px": px,
		"py": py,
		"rows": rows,
	}
	if not part_meshes.has(view):
		part_meshes[view] = {}
	part_meshes[view][part_name] = rec
	return rec

# Deforms a vertical-strip Polygon2D smoothly along a 2-joint / curved chain (zero stiff peg-leg look!)
func _deform_strip(rec: Dictionary, top_ang: float, mid_bend: float, tip_bend: float, flare_x: float = 0.0, pos_offset: Vector2 = Vector2.ZERO) -> void:
	if rec.is_empty():
		return
	var poly: Polygon2D = rec["node"]
	poly.position = rec["base_pos"] + pos_offset
	var base_verts: PackedVector2Array = rec["base_verts"]
	var rows: int = rec["rows"]
	var h: float = rec["h"]
	var py: float = rec["py"]
	var out := PackedVector2Array()
	out.resize(base_verts.size())

	# Build progressive spine curve down from pivot (v=0 -> v=1)
	var cur_ang := top_ang
	var prev_y := -py
	var spine_x := 0.0
	var spine_y := -py
	for r in range(rows + 1):
		var v := float(r) / float(rows)
		var y_local := v * h - py
		var seg_dy := y_local - prev_y
		if r > 0:
			# Progressive curvature: upper segment uses top_ang, lower segments accumulate mid_bend + tip_bend
			var bend_t := clampf((v - 0.35) / 0.65, 0.0, 1.0)
			cur_ang = top_ang + mid_bend * bend_t + tip_bend * bend_t * bend_t
			# Rotate downward segment vector (0, seg_dy) by cur_ang
			spine_x += -sin(cur_ang) * seg_dy
			spine_y += cos(cur_ang) * seg_dy
		prev_y = y_local

		var cos_a := cos(cur_ang)
		var sin_a := sin(cur_ang)
		var i_l := r * 2
		var i_r := i_l + 1
		var lx := base_verts[i_l].x * (1.0 + flare_x * v)
		var rx := base_verts[i_r].x * (1.0 + flare_x * v)
		# Local horizontal offset perpendicular to spine tangent
		out[i_l] = Vector2(spine_x + lx * cos_a, spine_y + lx * sin_a)
		out[i_r] = Vector2(spine_x + rx * cos_a, spine_y + rx * sin_a)

	# Re-anchor pivot row (closest to y=0) cleanly at origin (0,0) so hip/shoulder stays 100% locked!
	var pivot_v := clampf(py / maxf(1.0, h), 0.0, 1.0)
	var pr := clampi(roundi(pivot_v * float(rows)), 0, rows)
	var anchor := (out[pr * 2] + out[pr * 2 + 1]) * 0.5
	var base_anchor := (base_verts[pr * 2] + base_verts[pr * 2 + 1]) * 0.5
	var fix := base_anchor - anchor
	for i in range(out.size()):
		out[i] += fix
	poly.polygon = out

func _build_view_side() -> void:
	var root := Node2D.new()
	root.name = "ViewSide"
	body_pivot.add_child(root)
	view_nodes["side"] = root

	# All positions relative to body_pivot at (48, 89) -> boots touch local y = 0.0!
	# Carefully layered Z-order: far limbs behind -> ribbon -> near leg -> robe skirt -> torso (belt overlaps skirt!) -> near arm -> head!
	_create_deformable_part(root, "side", "arm_far",  Vector2(3.5, -31.0), Vector2(0.50, 0.17), 3, 1)
	_create_deformable_part(root, "side", "leg_far",  Vector2(2.0, -19.5), Vector2(0.50, 0.14), 3, 2)
	_create_deformable_part(root, "side", "ribbon",   Vector2(-7.5, -55.0), Vector2(0.55, 0.08), 4, 3)
	_create_deformable_part(root, "side", "leg_near", Vector2(-1.5, -19.5), Vector2(0.50, 0.14), 3, 4)
	_create_deformable_part(root, "side", "robe",     Vector2(-3.0, -21.5), Vector2(0.55, 0.14), 3, 5)
	_create_deformable_part(root, "side", "torso",    Vector2(0.0, -25.0), Vector2(0.50, 0.52), 2, 6)
	_create_deformable_part(root, "side", "arm_near", Vector2(-1.5, -31.5), Vector2(0.50, 0.17), 3, 7)
	var head_rec := _create_deformable_part(root, "side", "head", Vector2(0.0, -35.0), Vector2(0.50, 0.88), 1, 8)

	# Crisp pixel eyelid blink overlay attached directly to the Side Head!
	if not head_rec.is_empty():
		var blink := Node2D.new()
		blink.name = "BlinkSide"
		blink.visible = false
		blink.z_index = 9
		# Side profile single vertical eye sits near front-right of face
		var skin := ColorRect.new()
		skin.color = Color(0.96, 0.80, 0.65, 1.0)
		skin.position = Vector2(7.0, -14.0)
		skin.size = Vector2(3.0, 6.0)
		blink.add_child(skin)
		var lash := ColorRect.new()
		lash.color = Color(0.20, 0.11, 0.14, 1.0)
		lash.position = Vector2(7.0, -10.0)
		lash.size = Vector2(3.0, 1.5)
		blink.add_child(lash)
		(head_rec["node"] as Node2D).add_child(blink)
		eye_overlays["side"] = blink

func _build_view_front() -> void:
	var root := Node2D.new()
	root.name = "ViewFront"
	body_pivot.add_child(root)
	view_nodes["front"] = root

	_create_deformable_part(root, "front", "leg_l",  Vector2(-3.5, -19.5), Vector2(0.50, 0.14), 3, 2)
	_create_deformable_part(root, "front", "leg_r",  Vector2(3.5, -19.5),  Vector2(0.50, 0.14), 3, 2)
	_create_deformable_part(root, "front", "robe_l", Vector2(-5.0, -21.5), Vector2(0.65, 0.14), 3, 4)
	_create_deformable_part(root, "front", "robe_r", Vector2(5.0, -21.5),  Vector2(0.35, 0.14), 3, 4)
	_create_deformable_part(root, "front", "arm_l",  Vector2(-6.8, -31.5), Vector2(0.65, 0.17), 3, 5)
	_create_deformable_part(root, "front", "arm_r",  Vector2(6.8, -31.5),  Vector2(0.35, 0.17), 3, 5)
	_create_deformable_part(root, "front", "torso",  Vector2(0.0, -25.0),  Vector2(0.50, 0.52), 2, 6)
	var head_rec := _create_deformable_part(root, "front", "head", Vector2(0.0, -35.0), Vector2(0.50, 0.88), 1, 8)

	# Crisp twin pixel eyelid blink overlay attached directly to the Front Head!
	if not head_rec.is_empty():
		var blink := Node2D.new()
		blink.name = "BlinkFront"
		blink.visible = false
		blink.z_index = 9
		for ex in [-5.5, 2.5]:
			var skin := ColorRect.new()
			skin.color = Color(0.96, 0.80, 0.65, 1.0)
			skin.position = Vector2(ex, -14.0)
			skin.size = Vector2(3.0, 6.0)
			blink.add_child(skin)
			var lash := ColorRect.new()
			lash.color = Color(0.20, 0.11, 0.14, 1.0)
			lash.position = Vector2(ex, -10.0)
			lash.size = Vector2(3.0, 1.5)
			blink.add_child(lash)
		(head_rec["node"] as Node2D).add_child(blink)
		eye_overlays["front"] = blink

func _build_view_back() -> void:
	var root := Node2D.new()
	root.name = "ViewBack"
	body_pivot.add_child(root)
	view_nodes["back"] = root

	_create_deformable_part(root, "back", "leg_l",  Vector2(-3.5, -19.5), Vector2(0.50, 0.14), 3, 2)
	_create_deformable_part(root, "back", "leg_r",  Vector2(3.5, -19.5),  Vector2(0.50, 0.14), 3, 2)
	_create_deformable_part(root, "back", "arm_l",  Vector2(-6.6, -31.5), Vector2(0.65, 0.17), 3, 4)
	_create_deformable_part(root, "back", "arm_r",  Vector2(6.6, -31.5),  Vector2(0.35, 0.17), 3, 4)
	_create_deformable_part(root, "back", "robe",   Vector2(0.0, -21.5),  Vector2(0.50, 0.14), 3, 5)
	_create_deformable_part(root, "back", "torso",  Vector2(0.0, -25.0),  Vector2(0.50, 0.52), 2, 6)
	_create_deformable_part(root, "back", "head",   Vector2(0.0, -35.0),  Vector2(0.50, 0.88), 1, 7)
	_create_deformable_part(root, "back", "ribbon", Vector2(0.0, -56.5),  Vector2(0.50, 0.14), 4, 9)

func _apply_view_visibility(view: String, mirror: bool, snap: bool = false) -> void:
	active_view = view
	flip_h = mirror
	var key := "%s_%s" % [view, "L" if mirror else "R"]
	if key != _last_view_key:
		if _last_view_key != "" and not snap:
			_turn_squash = 1.0 # Crisp tactile turn cushion!
		_last_view_key = key
	for k in view_nodes.keys():
		(view_nodes[k] as Node2D).visible = (k == view)

# Main 60-165Hz continuous skeletal + physics update!
# rel_ang: hero facing angle relative to camera (+0=front/south, +PI/2=right/east, ±PI=back/north, -PI/2=left/west)
func update_rig(
	delta: float,
	rel_ang: float,
	hspeed: float,
	vy: float,
	on_floor: bool,
	is_flying: bool,
	cast_active: bool,
	cast_t: float, # 0.0..1.0 normalized attack progress
	snap: bool = false
) -> void:
	if viewport == null or body_pivot == null:
		return
	var dt := clampf(delta, 0.0005, 0.05)
	_time += dt

	# 1. Clean 4-way view selection with angular hysteresis (zero diagonal flicker!)
	var abs_a := absf(rel_ang)
	var next_view := active_view
	var next_flip := flip_h
	var hyst := deg_to_rad(6.0)
	if active_view == "front":
		if abs_a > deg_to_rad(44.0) + hyst:
			next_view = "back" if abs_a > deg_to_rad(136.0) else "side"
			next_flip = (rel_ang < 0.0) if next_view == "side" else false
	elif active_view == "back":
		if abs_a < deg_to_rad(136.0) - hyst:
			next_view = "front" if abs_a < deg_to_rad(44.0) else "side"
			next_flip = (rel_ang < 0.0) if next_view == "side" else false
	else: # side
		if abs_a < deg_to_rad(44.0) - hyst:
			next_view = "front"
			next_flip = false
		elif abs_a > deg_to_rad(136.0) + hyst:
			next_view = "back"
			next_flip = false
		else:
			if flip_h and rel_ang > deg_to_rad(12.0):
				next_flip = false
			elif (not flip_h) and rel_ang < -deg_to_rad(12.0):
				next_flip = true
	if snap:
		if abs_a <= deg_to_rad(44.0):
			next_view = "front"; next_flip = false
		elif abs_a >= deg_to_rad(136.0):
			next_view = "back"; next_flip = false
		else:
			next_view = "side"; next_flip = (rel_ang < 0.0)
	_apply_view_visibility(next_view, next_flip, snap)

	# 2. Landing cushion detection + smooth state crossfades (zero harsh snapping!)
	if (not _prev_on_floor) and on_floor and not is_flying and not snap:
		_land_squash = 1.0
		_head_nod_vel += 14.0
	_prev_on_floor = on_floor

	_land_squash = maxf(0.0, _land_squash - dt * 6.8)
	_turn_squash = maxf(0.0, _turn_squash - dt * 11.5)

	var is_walking := on_floor and (not is_flying) and (not cast_active) and hspeed > 0.35
	var blend_rate := 1.0 if snap else (1.0 - exp(-15.0 * dt))
	_walk_blend = lerpf(_walk_blend, clampf(hspeed / 3.8, 0.0, 1.0) if is_walking else 0.0, blend_rate)
	_flight_blend = lerpf(_flight_blend, 1.0 if is_flying else 0.0, 1.0 if snap else (1.0 - exp(-10.0 * dt)))
	_air_blend = lerpf(_air_blend, 1.0 if (not on_floor and not is_flying) else 0.0, 1.0 if snap else (1.0 - exp(-16.0 * dt)))
	_cast_blend = lerpf(_cast_blend, 1.0 if cast_active else 0.0, 1.0 if snap else (1.0 - exp(-22.0 * dt)))

	# 3. Distance-locked continuous stride phase (1 full L+R cycle per 1.88m -> ZERO foot slip at 165Hz!)
	if is_walking:
		_stride_phase = fmod(_stride_phase + (maxf(hspeed, 1.2) * dt) * (TAU / 1.88), TAU)
	elif _walk_blend < 0.03:
		# Softly return phase near neutral when fully stopped
		_stride_phase = lerp_angle(_stride_phase, 0.0, dt * 6.0)

	# 4. 2nd-order spring physics for celadon hair ribbon, lower coat robe, and subtle head nod!
	var breeze := sin(_time * 2.4) * 0.11 + sin(_time * 4.1) * 0.04
	var speed_norm := clampf(hspeed / 4.25, 0.0, 3.2)
	var ribbon_target := breeze
	var robe_target := breeze * 0.45
	if is_flying:
		ribbon_target += 0.62 + speed_norm * 0.24 + sin(_time * 13.0) * 0.16
		robe_target += 0.34 + speed_norm * 0.12 + sin(_time * 11.0) * 0.08
	elif not on_floor:
		ribbon_target += clampf(vy * 0.08, -0.45, 0.55) + speed_norm * 0.22
		robe_target += clampf(vy * 0.045, -0.25, 0.35) + speed_norm * 0.14
	else:
		ribbon_target += speed_norm * 0.36 + absf(sin(_stride_phase)) * 0.12 * _walk_blend
		robe_target += speed_norm * 0.22 + sin(_stride_phase * 2.0) * 0.07 * _walk_blend
	if cast_active:
		var qi_pulse := sin(clampf(cast_t, 0.0, 1.0) * PI)
		ribbon_target += qi_pulse * 0.52
		robe_target += qi_pulse * 0.30

	# Critically-underdamped spring integration (lively silk follow-through!)
	var r_acc := (ribbon_target - _ribbon_angle) * 68.0 - _ribbon_vel * 8.5
	_ribbon_vel += r_acc * dt
	_ribbon_angle = clampf(_ribbon_angle + _ribbon_vel * dt, -0.85, 1.25)

	var c_acc := (robe_target - _robe_angle) * 58.0 - _robe_vel * 9.0
	_robe_vel += c_acc * dt
	_robe_angle = clampf(_robe_angle + _robe_vel * dt, -0.45, 0.68)

	var head_acc := (0.0 - _head_nod) * 95.0 - _head_nod_vel * 11.0
	_head_nod_vel += head_acc * dt
	_head_nod = clampf(_head_nod + _head_nod_vel * dt, -0.25, 0.25)

	# 5. Natural periodic blinking (every 3.2 .. 5.6s, crisp 0.11s blink)
	_blink_cooldown -= dt
	if _blink_cooldown <= 0.0:
		_blink_timer = 0.11
		_blink_cooldown = 3.2 + fmod(absf(sin(_time * 17.3)) * 2.4, 2.4)
	if _blink_timer > 0.0:
		_blink_timer = maxf(0.0, _blink_timer - dt)
	var is_blinking := (_blink_timer > 0.0) and (not cast_active)
	for ek in eye_overlays.keys():
		(eye_overlays[ek] as Node2D).visible = is_blinking

	# 6. Body squash & stretch + turn cushion + idle breathing
	var sq_land := sin(_land_squash * PI) * 0.11
	var sq_air := clampf(vy / 11.0, -0.07, 0.09) * _air_blend
	var sq_turn := sin(_turn_squash * PI) * 0.24
	var sx := (1.0 + sq_land - sq_air * 0.65) * (1.0 - sq_turn)
	var sy := (1.0 - sq_land + sq_air)
	var sign_x := -1.0 if flip_h else 1.0
	body_pivot.scale = Vector2(sign_x * sx, sy)

	# 7. Animate active view's skeletal parts at full 165Hz!
	var breath := sin(_time * 2.5) * 0.75 * (1.0 - _walk_blend * 0.65)
	var step_bob := -absf(sin(_stride_phase)) * 2.1 * _walk_blend # Crisp vertical stride apex!
	var torso_bob := breath + step_bob

	if active_view == "side":
		_animate_side(torso_bob, vy, cast_t)
	elif active_view == "front":
		_animate_front(torso_bob, vy, cast_t)
	else:
		_animate_back(torso_bob, vy, cast_t)

func _animate_side(torso_bob: float, vy: float, cast_t: float) -> void:
	var pm: Dictionary = part_meshes.get("side", {})
	if pm.is_empty():
		return
	var s := sin(_stride_phase)
	var c := cos(_stride_phase)

	# Leg A (near) & Leg B (far): true opposite sinusoidal swing + asymmetric knee lift on forward pass!
	var leg_near_hip := s * 0.62 * _walk_blend
	var leg_far_hip  := -s * 0.62 * _walk_blend
	# Knee bends cleanly backward & lifts during SWING-FORWARD phase (-c > 0 on near leg, +c > 0 on far leg)!
	var leg_near_knee := maxf(0.0, -c) * 0.62 * _walk_blend
	var leg_far_knee  := maxf(0.0,  c) * 0.62 * _walk_blend
	var leg_near_lift := -maxf(0.0, -c) * 2.8 * _walk_blend
	var leg_far_lift  := -maxf(0.0,  c) * 2.8 * _walk_blend

	# Jump tuck pose (nimble light-footed martial leap!)
	if _air_blend > 0.01:
		var rise := clampf((vy + 2.0) / 10.0, 0.0, 1.0)
		leg_near_hip = lerpf(leg_near_hip, -0.42 - rise * 0.22, _air_blend)
		leg_near_knee = lerpf(leg_near_knee, 0.78 + rise * 0.20, _air_blend)
		leg_near_lift = lerpf(leg_near_lift, -3.5, _air_blend)
		leg_far_hip = lerpf(leg_far_hip, 0.28, _air_blend)
		leg_far_knee = lerpf(leg_far_knee, 0.36, _air_blend)
		leg_far_lift = lerpf(leg_far_lift, -1.5, _air_blend)

	# Sword-flight poised martial stance!
	if _flight_blend > 0.01:
		leg_near_hip = lerpf(leg_near_hip, -0.18, _flight_blend)
		leg_near_knee = lerpf(leg_near_knee, 0.16, _flight_blend)
		leg_far_hip = lerpf(leg_far_hip, 0.22, _flight_blend)
		leg_far_knee = lerpf(leg_far_knee, 0.12, _flight_blend)

	# Arms: strict opposite to legs! Forearm bends naturally forward when swinging forward (s > 0 on near arm)!
	var arm_near_sh := -s * 0.56 * _walk_blend
	var arm_far_sh  := s * 0.56 * _walk_blend
	var arm_near_el := -maxf(0.0, s) * 0.48 * _walk_blend - 0.14 * _walk_blend
	var arm_far_el  := -maxf(0.0, -s) * 0.48 * _walk_blend - 0.14 * _walk_blend

	# Jump arm grace
	if _air_blend > 0.01:
		arm_near_sh = lerpf(arm_near_sh, -0.68, _air_blend)
		arm_near_el = lerpf(arm_near_el, -0.45, _air_blend)
		arm_far_sh = lerpf(arm_far_sh, 0.55, _air_blend)

	# Sword-Flight command arm (poised Daoist sword-command!)
	if _flight_blend > 0.01:
		arm_near_sh = lerpf(arm_near_sh, -0.92 + sin(_time * 2.8) * 0.06, _flight_blend)
		arm_near_el = lerpf(arm_near_el, -0.35, _flight_blend)
		arm_far_sh = lerpf(arm_far_sh, 0.42, _flight_blend)

	# Sword-Seal Attack (LMB / J): snappy anticipation -> forward sword-seal thrust -> recovery!
	var cast_lean := 0.0
	if _cast_blend > 0.01:
		var thrust := 0.0
		if cast_t < 0.18:
			thrust = -cast_t / 0.18 * 0.35 # Anticipation draw-back
		elif cast_t < 0.48:
			thrust = lerpf(-0.35, 1.0, (cast_t - 0.18) / 0.30) # Snappy forward thrust!
		else:
			thrust = lerpf(1.0, 0.55, (cast_t - 0.48) / 0.52) # Poised sword-seal hold
		arm_near_sh = lerpf(arm_near_sh, -1.28 * thrust - 0.25, _cast_blend)
		arm_near_el = lerpf(arm_near_el, -0.22 * thrust, _cast_blend)
		arm_far_sh = lerpf(arm_far_sh, 0.52 * maxf(0.0, thrust), _cast_blend)
		cast_lean = 0.11 * maxf(0.0, thrust) * _cast_blend

	var torso_lean := 0.08 * _walk_blend + 0.10 * _flight_blend + cast_lean
	var head_ang := -torso_lean * 0.45 + _head_nod * 0.6 + sin(_time * 2.5 - 0.4) * 0.025

	# Apply smooth 165Hz vertex deformations!
	_deform_strip(pm.get("leg_far", {}),  leg_far_hip,  leg_far_knee,  0.0, 0.0, Vector2(0.0, leg_far_lift + torso_bob * 0.25))
	_deform_strip(pm.get("leg_near", {}), leg_near_hip, leg_near_knee, 0.0, 0.0, Vector2(0.0, leg_near_lift + torso_bob * 0.25))
	_deform_strip(pm.get("robe", {}),     _robe_angle + torso_lean * 0.5, _robe_angle * 0.55, _robe_angle * 0.35, 0.14 * _walk_blend + 0.22 * _flight_blend, Vector2(0.0, torso_bob * 0.85))
	_deform_strip(pm.get("torso", {}),    torso_lean, 0.0, 0.0, 0.0, Vector2(0.0, torso_bob))
	_deform_strip(pm.get("arm_far", {}),  arm_far_sh + torso_lean * 0.4, arm_far_el, 0.0, 0.0, Vector2(0.0, torso_bob))
	_deform_strip(pm.get("arm_near", {}), arm_near_sh + torso_lean * 0.4, arm_near_el, 0.0, 0.0, Vector2(0.0, torso_bob))
	_deform_strip(pm.get("head", {}),     head_ang, 0.0, 0.0, 0.0, Vector2(torso_lean * 4.0, torso_bob * 1.08))
	# Multi-segment silk celadon hair ribbon: root follows head, mid & tip whip into fluid S-curve!
	var rib_wave := sin(_time * (8.5 if _flight_blend > 0.3 else 4.2)) * (0.18 + 0.22 * _walk_blend + 0.35 * _flight_blend)
	_deform_strip(pm.get("ribbon", {}),   _ribbon_angle, _ribbon_angle * 0.65 + rib_wave, rib_wave * 0.85, 0.08 * _flight_blend, Vector2(torso_lean * 3.5, torso_bob * 1.12))

func _animate_front(torso_bob: float, vy: float, cast_t: float) -> void:
	var pm: Dictionary = part_meshes.get("front", {})
	if pm.is_empty():
		return
	var s := sin(_stride_phase)
	var c := cos(_stride_phase)

	# Front view gait: alternating leg lift/compression + natural hip shift + opposite arm swing!
	var leg_l_lift := -maxf(0.0, s) * 3.8 * _walk_blend
	var leg_r_lift := -maxf(0.0, -s) * 3.8 * _walk_blend
	var leg_l_ang  := -maxf(0.0, s) * 0.14 * _walk_blend
	var leg_r_ang  := maxf(0.0, -s) * 0.14 * _walk_blend
	var body_sway_x := c * 0.9 * _walk_blend
	var body_tilt   := -s * 0.045 * _walk_blend

	if _air_blend > 0.01:
		leg_l_lift = lerpf(leg_l_lift, -3.2, _air_blend)
		leg_r_lift = lerpf(leg_r_lift, -1.4, _air_blend)
		leg_l_ang = lerpf(leg_l_ang, -0.18, _air_blend)
		leg_r_ang = lerpf(leg_r_ang, 0.15, _air_blend)

	var arm_l_ang := 0.06 + s * 0.26 * _walk_blend
	var arm_r_ang := -0.06 + s * 0.26 * _walk_blend
	var arm_l_y := torso_bob - maxf(0.0, -s) * 1.4 * _walk_blend
	var arm_r_y := torso_bob - maxf(0.0, s) * 1.4 * _walk_blend

	if _air_blend > 0.01:
		arm_l_ang = lerpf(arm_l_ang, 0.34, _air_blend)
		arm_r_ang = lerpf(arm_r_ang, -0.34, _air_blend)
	if _flight_blend > 0.01:
		arm_l_ang = lerpf(arm_l_ang, 0.24 + sin(_time * 2.8) * 0.05, _flight_blend)
		arm_r_ang = lerpf(arm_r_ang, -0.44 - sin(_time * 2.8) * 0.05, _flight_blend)
	if _cast_blend > 0.01:
		var thrust := sin(clampf(cast_t, 0.0, 1.0) * PI)
		arm_l_ang = lerpf(arm_l_ang, 0.45 * thrust, _cast_blend)
		arm_r_ang = lerpf(arm_r_ang, -0.95 * thrust, _cast_blend)
		arm_r_y -= 2.4 * thrust * _cast_blend

	var robe_flare := 0.12 * _walk_blend + 0.28 * _flight_blend + 0.20 * _air_blend
	var r_sway := _robe_angle * 0.65

	_deform_strip(pm.get("leg_l", {}),  leg_l_ang, 0.0, 0.0, 0.0, Vector2(body_sway_x * 0.4, leg_l_lift))
	_deform_strip(pm.get("leg_r", {}),  leg_r_ang, 0.0, 0.0, 0.0, Vector2(body_sway_x * 0.4, leg_r_lift))
	_deform_strip(pm.get("robe_l", {}), 0.14 * robe_flare + r_sway * 0.5 + maxf(0.0, s) * 0.18 * _walk_blend, 0.10 * robe_flare, 0.0, robe_flare * 0.5, Vector2(body_sway_x, torso_bob * 0.85))
	_deform_strip(pm.get("robe_r", {}), -0.14 * robe_flare - r_sway * 0.5 - maxf(0.0, -s) * 0.18 * _walk_blend, -0.10 * robe_flare, 0.0, robe_flare * 0.5, Vector2(body_sway_x, torso_bob * 0.85))
	_deform_strip(pm.get("torso", {}),  body_tilt, 0.0, 0.0, 0.0, Vector2(body_sway_x, torso_bob))
	_deform_strip(pm.get("arm_l", {}),  arm_l_ang, 0.0, 0.0, 0.0, Vector2(body_sway_x, arm_l_y))
	_deform_strip(pm.get("arm_r", {}),  arm_r_ang, 0.0, 0.0, 0.0, Vector2(body_sway_x, arm_r_y))
	_deform_strip(pm.get("head", {}),   -body_tilt * 0.5 + _head_nod * 0.5, 0.0, 0.0, 0.0, Vector2(body_sway_x * 0.7, torso_bob * 1.08))

func _animate_back(torso_bob: float, vy: float, cast_t: float) -> void:
	var pm: Dictionary = part_meshes.get("back", {})
	if pm.is_empty():
		return
	var s := sin(_stride_phase)
	var c := cos(_stride_phase)

	var leg_l_lift := -maxf(0.0, s) * 3.8 * _walk_blend
	var leg_r_lift := -maxf(0.0, -s) * 3.8 * _walk_blend
	var leg_l_ang  := -maxf(0.0, s) * 0.14 * _walk_blend
	var leg_r_ang  := maxf(0.0, -s) * 0.14 * _walk_blend
	var body_sway_x := c * 0.9 * _walk_blend
	var body_tilt   := -s * 0.045 * _walk_blend

	if _air_blend > 0.01:
		leg_l_lift = lerpf(leg_l_lift, -3.2, _air_blend)
		leg_r_lift = lerpf(leg_r_lift, -1.4, _air_blend)

	var arm_l_ang := 0.06 + s * 0.28 * _walk_blend
	var arm_r_ang := -0.06 + s * 0.28 * _walk_blend
	if _air_blend > 0.01:
		arm_l_ang = lerpf(arm_l_ang, 0.32, _air_blend)
		arm_r_ang = lerpf(arm_r_ang, -0.32, _air_blend)
	if _flight_blend > 0.01:
		arm_l_ang = lerpf(arm_l_ang, 0.24, _flight_blend)
		arm_r_ang = lerpf(arm_r_ang, -0.42, _flight_blend)
	if _cast_blend > 0.01:
		var thrust := sin(clampf(cast_t, 0.0, 1.0) * PI)
		arm_r_ang = lerpf(arm_r_ang, -0.92 * thrust, _cast_blend)

	var back_sway := sin(_time * (7.5 if _flight_blend > 0.3 else 3.4) + 0.5) * (0.14 + 0.20 * _walk_blend + 0.34 * _flight_blend)
	var rib_sway := sin(_time * (9.2 if _flight_blend > 0.3 else 3.8)) * (0.18 + 0.24 * _walk_blend + 0.42 * _flight_blend) - s * 0.16 * _walk_blend

	_deform_strip(pm.get("leg_l", {}),  leg_l_ang, 0.0, 0.0, 0.0, Vector2(body_sway_x * 0.4, leg_l_lift))
	_deform_strip(pm.get("leg_r", {}),  leg_r_ang, 0.0, 0.0, 0.0, Vector2(body_sway_x * 0.4, leg_r_lift))
	_deform_strip(pm.get("robe", {}),   back_sway * 0.35, back_sway * 0.45, back_sway * 0.35, 0.14 * _walk_blend + 0.24 * _flight_blend, Vector2(body_sway_x, torso_bob * 0.85))
	_deform_strip(pm.get("torso", {}),  body_tilt, 0.0, 0.0, 0.0, Vector2(body_sway_x, torso_bob))
	_deform_strip(pm.get("arm_l", {}),  arm_l_ang, 0.0, 0.0, 0.0, Vector2(body_sway_x, torso_bob))
	_deform_strip(pm.get("arm_r", {}),  arm_r_ang, 0.0, 0.0, 0.0, Vector2(body_sway_x, torso_bob))
	_deform_strip(pm.get("head", {}),   -body_tilt * 0.5 + _head_nod * 0.5, 0.0, 0.0, 0.0, Vector2(body_sway_x * 0.7, torso_bob * 1.08))
	_deform_strip(pm.get("ribbon", {}), rib_sway * 0.55, rib_sway * 0.75, rib_sway * 0.65, 0.12 * _flight_blend + 0.06 * _walk_blend, Vector2(body_sway_x * 0.7, torso_bob * 1.12))
