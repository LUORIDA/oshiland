extends StaticBody3D

# Unified local interactive 《逸剑风云决》 HD-2D Town & Summit NPC.
# Purely client-side visual & dialogue actor (zero networking/account overhead).
# Minds their own daily routine by default; ONLY turns to face the player during active E-key dialogue!
var sprite_pack_id: String = "market_grower"
var npc_id: String = "grower"
var display_name: String = "阿莲姑娘"
var title_tag: String = "青岚果蔬"
var interact_radius: float = 2.85
var facing: float = 0.0
var dialogue_pages: Array = []
var choices: Array = []

var frames: Array[Texture2D] = []
var figure: MeshInstance3D
var cloth := ShaderMaterial.new()
var name_label: Label3D
var direction := -1
var visitor: Node3D
var talking_target: Node3D = null
var turn := 0.0
var _hover_t := 0.0
var _is_highlighted := false

# Autonomous daily-life state machine (independent of passing player!)
var _routine_steps: Array = [] # [{offset_deg: float, dur: float, busy: bool}]
var _routine_idx := 0
var _routine_timer := 0.0

func _ready() -> void:
	add_to_group("interactive_npc")
	var app := load("res://scripts/character_appearance.gd")
	var pack: Dictionary = app.load_sprite_pack(sprite_pack_id)
	if bool(pack.get("is_orb", true)) or not pack.has("idle") or (pack["idle"] as Array).is_empty():
		pack = app.load_sprite_pack("market_grower")
	frames = pack["idle"]
	_init_autonomous_routine()

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.38
	capsule.radius = 0.24
	shape.shape = capsule
	shape.position.y = 0.69
	add_child(shape)

	# Unified readable 《逸剑风云决》 HD-2D scale (1.88m quad -> ~1.35m visible height, exact y=89 boot footing at Y=0.00m)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.88, 1.88)
	quad.center_offset.y = 0.80
	cloth.shader = load("res://shaders/hd2d_pixel_hero.gdshader")
	cloth.set_shader_parameter("sprite_tex", frames[0])
	cloth.set_shader_parameter("breath", 0.011)
	figure = MeshInstance3D.new()
	figure.mesh = quad
	figure.material_override = cloth
	figure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(figure)

	var proxy := MeshInstance3D.new()
	proxy.mesh = quad
	proxy.material_override = cloth
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(proxy)
	for light in get_tree().current_scene.find_children("*", "DirectionalLight3D", true, false):
		if light.shadow_enabled:
			var ray: Vector3 = -light.global_basis.z
			proxy.position = ray * 0.36
			proxy.rotation.y = atan2(-ray.x, -ray.z)
			break

	var shadow := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(0.72, 0.64)
	shadow.mesh = disc
	shadow.position.y = 0.016
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var contact := ShaderMaterial.new()
	contact.shader = load("res://shaders/contact_shadow.gdshader")
	shadow.material_override = contact
	add_child(shadow)

	# Subtle proximity floating nameplate (fades in smoothly ONLY when player approaches within ~4.2m!)
	name_label = Label3D.new()
	name_label.name = "NpcNameplate"
	name_label.text = display_name
	name_label.position = Vector3(0.0, 2.14, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.pixel_size = 0.0044
	name_label.font_size = 34
	name_label.outline_size = 11
	name_label.modulate = Color(1.0, 0.94, 0.78, 0.0)
	name_label.outline_modulate = Color(0.08, 0.06, 0.05, 0.0)
	name_label.no_depth_test = true
	name_label.render_priority = 6
	add_child(name_label)

func _init_autonomous_routine() -> void:
	match npc_id:
		"blacksmith":
			# Tends the glowing forge & anvil, inspects tools, occasionally glances out at the street
			_routine_steps = [
				{"offset_deg": -145.0, "dur": 5.4, "busy": true},
				{"offset_deg": 120.0,  "dur": 3.8, "busy": true},
				{"offset_deg": -10.0,  "dur": 3.4, "busy": false},
				{"offset_deg": -155.0, "dur": 6.2, "busy": true},
				{"offset_deg": 32.0,   "dur": 2.9, "busy": false},
			]
		"grower":
			# Arranges mountain tangerines & produce baskets, gazes briefly across the camphor square
			_routine_steps = [
				{"offset_deg": -128.0, "dur": 4.8, "busy": true},
				{"offset_deg": -36.0,  "dur": 4.2, "busy": false},
				{"offset_deg": 122.0,  "dur": 4.6, "busy": true},
				{"offset_deg": 14.0,   "dur": 3.8, "busy": false},
			]
		"innkeeper":
			# Checks doorway & guest ledger, looks down the bustling main street & camphor plaza
			_routine_steps = [
				{"offset_deg": -78.0,  "dur": 4.4, "busy": true},
				{"offset_deg": -12.0,  "dur": 5.2, "busy": false},
				{"offset_deg": 52.0,   "dur": 3.9, "busy": false},
				{"offset_deg": -125.0, "dur": 4.1, "busy": true},
				{"offset_deg": -42.0,  "dur": 4.5, "busy": false},
			]
		"teahost":
			# Brews mountain tea at his indigo stall counter, glances at tea tables & ancient camphor shade
			_routine_steps = [
				{"offset_deg": 96.0,   "dur": 5.6, "busy": true},
				{"offset_deg": -24.0,  "dur": 4.4, "busy": false},
				{"offset_deg": -78.0,  "dur": 4.9, "busy": false},
				{"offset_deg": 115.0,  "dur": 4.2, "busy": true},
			]
		"elder":
			# Serene Daoist contemplation over the Taiji courtyard, mountain clouds, and armillary pavilion
			_routine_steps = [
				{"offset_deg": 10.0,   "dur": 7.5, "busy": false},
				{"offset_deg": -42.0,  "dur": 6.4, "busy": false},
				{"offset_deg": -152.0, "dur": 6.8, "busy": false},
				{"offset_deg": 48.0,   "dur": 5.8, "busy": false},
			]
		"fisherman":
			# Calmly seated on the wooden ferry pier facing South (+Z) watching his fishing float!
			_routine_steps = [
				{"offset_deg": 0.0,    "dur": 9.5, "busy": true},
				{"offset_deg": -6.0,   "dur": 6.0, "busy": false},
				{"offset_deg": 6.0,    "dur": 7.0, "busy": true},
			]
		_:
			_routine_steps = [
				{"offset_deg": 0.0,    "dur": 5.0, "busy": false},
				{"offset_deg": -45.0,  "dur": 4.2, "busy": false},
				{"offset_deg": 45.0,   "dur": 4.2, "busy": false},
			]
	# Desynchronize initial phase per NPC so town feels organically alive right on load!
	var seed_val := absi(npc_id.hash())
	_routine_idx = seed_val % _routine_steps.size()
	_routine_timer = float(seed_val % 25) * 0.1
	turn = deg_to_rad(float(_routine_steps[_routine_idx]["offset_deg"]))

func get_portrait_texture() -> Texture2D:
	return frames[0] if not frames.is_empty() else null

func set_highlighted(active: bool) -> void:
	_is_highlighted = active

func set_talking_to(target: Node3D) -> void:
	talking_target = target

func _process(delta: float) -> void:
	_hover_t += delta
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var offset := camera.global_position - global_position
	figure.rotation.y = atan2(offset.x, offset.z)

	if visitor == null:
		visitor = get_tree().get_first_node_in_group("market_visitor") as Node3D

	var dist_sq := 999.0
	var dy := 99.0
	if visitor:
		var to_player := visitor.global_position - global_position
		dist_sq = to_player.length_squared()
		dy = absf(to_player.y)

	# Autonomous daily routine by default; ONLY turns to face player when actively conversing (E-key dialogue)!
	var desired := turn
	var busy_work := false
	if talking_target != null and is_instance_valid(talking_target):
		var to_talk := talking_target.global_position - global_position
		desired = wrapf(atan2(to_talk.x, to_talk.z) - facing, -PI, PI)
	elif not _routine_steps.is_empty():
		var cur_step: Dictionary = _routine_steps[_routine_idx]
		desired = deg_to_rad(float(cur_step["offset_deg"]))
		busy_work = bool(cur_step.get("busy", false))
		_routine_timer += delta
		if _routine_timer >= float(cur_step["dur"]):
			_routine_timer = 0.0
			_routine_idx = (_routine_idx + 1) % _routine_steps.size()

	# Subtle tactile work motion when tending forge / tea / baskets (stops cleanly when talking!)
	var work_bob := 0.0
	if busy_work and talking_target == null:
		var freq := 5.2 if npc_id == "blacksmith" else 2.8
		var amp := 0.016 if npc_id == "blacksmith" else 0.008
		work_bob = maxf(0.0, sin(_hover_t * freq)) * amp
	cloth.set_shader_parameter("hover_bob", work_bob)

	# Smooth subtle proximity nameplate fade (stays 100% hidden in distant shots & market tours!)
	if name_label:
		var target_alpha := 0.0
		if _is_highlighted:
			target_alpha = 1.0
			name_label.text = "◆ " + display_name
			name_label.position.y = 2.16 + sin(_hover_t * 3.4) * 0.025
		elif dist_sq < 16.0 and dy < 1.8:
			target_alpha = clampf((4.0 - sqrt(dist_sq)) / 1.5, 0.0, 0.85)
			name_label.text = display_name
			name_label.position.y = 2.12
		var cur_a := move_toward(name_label.modulate.a, target_alpha, delta * 5.0)
		name_label.visible = cur_a > 0.01
		name_label.modulate = Color(1.0, 0.93, 0.72, cur_a) if _is_highlighted else Color(0.95, 0.91, 0.82, cur_a)
		name_label.outline_modulate = Color(0.10, 0.07, 0.05, cur_a * 0.96)

	var turn_speed := 5.2 if talking_target != null else 2.2
	turn = lerp_angle(turn, desired, minf(1.0, turn_speed * delta))
	var angle := wrapf(facing + turn - camera.global_rotation.y, -PI, PI)
	var sector := TAU / 8.0
	if direction >= 0 and absf(wrapf(angle - direction * sector, -PI, PI)) < sector * 0.5 + deg_to_rad(5.0):
		return
	direction = posmod(roundi(angle / sector), 8)
	cloth.set_shader_parameter("sprite_tex", frames[direction])
