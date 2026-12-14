extends StaticBody3D

# A local ambient character. No account, networking, prompts or dialogue.
var frames: Array[Texture2D]
var figure: MeshInstance3D
var cloth := ShaderMaterial.new()
var direction := -1
var facing := 0.0
var visitor: Node3D
var turn := 0.0

func _ready() -> void:
	frames = CharacterAppearance.load_sprite_pack("market_grower")["idle"]
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.20
	capsule.radius = 0.21
	shape.shape = capsule
	shape.position.y = 0.60
	add_child(shape)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.58, 1.58)
	quad.center_offset.y = 0.67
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
	disc.size = Vector2(0.61, 0.54)
	shadow.mesh = disc
	shadow.position.y = 0.016
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var contact := ShaderMaterial.new()
	contact.shader = load("res://shaders/contact_shadow.gdshader")
	shadow.material_override = contact
	add_child(shadow)

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var offset := camera.global_position - global_position
	figure.rotation.y = atan2(offset.x, offset.z)
	# Only turn to visitors approaching the counter, never through the back wall.
	if visitor == null:
		visitor = get_tree().get_first_node_in_group("market_visitor") as Node3D
	var desired := 0.0
	if visitor:
		var to_player := visitor.global_position - global_position
		if to_player.length_squared() < 8.0 and absf(to_player.y) < 1.4:
			var relative := wrapf(atan2(to_player.x, to_player.z) - facing, -PI, PI)
			if absf(relative) < PI * 0.55:
				desired = clampf(relative, -PI * 0.42, PI * 0.42)
	turn = move_toward(turn, desired, 3.6 * delta)
	var angle := wrapf(facing + turn - camera.global_rotation.y, -PI, PI)
	var sector := TAU / 8.0
	if direction >= 0 and absf(wrapf(angle - direction * sector, -PI, PI)) < sector * 0.5 + deg_to_rad(5.0):
		return
	direction = posmod(roundi(angle / sector), 8)
	cloth.set_shader_parameter("sprite_tex", frames[direction])
