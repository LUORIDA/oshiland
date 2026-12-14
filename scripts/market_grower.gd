extends StaticBody3D

# A local ambient character. No account, networking, prompts or dialogue.
# Minds her own produce stall autonomously without tracking passersby.
var frames: Array[Texture2D]
var figure: MeshInstance3D
var cloth := ShaderMaterial.new()
var direction := -1
var facing := 0.0
var turn := 0.0
var _t := 0.0
var _step_idx := 0
var _step_timer := 0.0
const _STEPS := [
	{"offset_deg": -125.0, "dur": 4.8, "busy": true},
	{"offset_deg": -35.0,  "dur": 4.2, "busy": false},
	{"offset_deg": 120.0,  "dur": 4.6, "busy": true},
	{"offset_deg": 12.0,   "dur": 3.8, "busy": false},
]

func _ready() -> void:
	frames = CharacterAppearance.load_sprite_pack("market_grower")["idle"]
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.38
	capsule.radius = 0.24
	shape.shape = capsule
	shape.position.y = 0.69
	add_child(shape)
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

func _process(delta: float) -> void:
	_t += delta
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var offset := camera.global_position - global_position
	figure.rotation.y = atan2(offset.x, offset.z)
	var cur: Dictionary = _STEPS[_step_idx]
	_step_timer += delta
	if _step_timer >= float(cur["dur"]):
		_step_timer = 0.0
		_step_idx = (_step_idx + 1) % _STEPS.size()
		cur = _STEPS[_step_idx]
	var desired := deg_to_rad(float(cur["offset_deg"]))
	turn = lerp_angle(turn, desired, minf(1.0, 2.2 * delta))
	cloth.set_shader_parameter("hover_bob", maxf(0.0, sin(_t * 2.8)) * 0.008 if bool(cur["busy"]) else 0.0)
	var angle := wrapf(facing + turn - camera.global_rotation.y, -PI, PI)
	var sector := TAU / 8.0
	if direction >= 0 and absf(wrapf(angle - direction * sector, -PI, PI)) < sector * 0.5 + deg_to_rad(5.0):
		return
	direction = posmod(roundi(angle / sector), 8)
	cloth.set_shader_parameter("sprite_tex", frames[direction])
