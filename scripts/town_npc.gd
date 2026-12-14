extends StaticBody3D

# Unified local interactive 《逸剑风云决》 HD-2D Town & Summit NPC.
# Purely client-side visual & dialogue actor (zero networking/account overhead).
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
var turn := 0.0
var _hover_t := 0.0
var _is_highlighted := false

func _ready() -> void:
	add_to_group("interactive_npc")
	var app := load("res://scripts/character_appearance.gd")
	var pack: Dictionary = app.load_sprite_pack(sprite_pack_id)
	if bool(pack.get("is_orb", true)) or not pack.has("idle") or (pack["idle"] as Array).is_empty():
		pack = app.load_sprite_pack("market_grower")
	frames = pack["idle"]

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

	# Subtle proximity floating nameplate (fades in smoothly ONLY when player approaches within ~4.2m!)
	name_label = Label3D.new()
	name_label.name = "NpcNameplate"
	name_label.text = display_name
	name_label.position = Vector3(0.0, 1.88, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.pixel_size = 0.0042
	name_label.font_size = 32
	name_label.outline_size = 11
	name_label.modulate = Color(1.0, 0.94, 0.78, 0.0)
	name_label.outline_modulate = Color(0.08, 0.06, 0.05, 0.0)
	name_label.no_depth_test = true
	name_label.render_priority = 6
	add_child(name_label)

func get_portrait_texture() -> Texture2D:
	return frames[0] if not frames.is_empty() else null

func set_highlighted(active: bool) -> void:
	_is_highlighted = active

func _process(delta: float) -> void:
	_hover_t += delta
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var offset := camera.global_position - global_position
	figure.rotation.y = atan2(offset.x, offset.z)

	if visitor == null:
		visitor = get_tree().get_first_node_in_group("market_visitor") as Node3D

	var desired := 0.0
	var dist_sq := 999.0
	var dy := 99.0
	if visitor:
		var to_player := visitor.global_position - global_position
		dist_sq = to_player.length_squared()
		dy = absf(to_player.y)
		if dist_sq < 11.5 and dy < 1.6:
			var relative := wrapf(atan2(to_player.x, to_player.z) - facing, -PI, PI)
			if absf(relative) < PI * 0.62:
				desired = clampf(relative, -PI * 0.45, PI * 0.45)

	# Smooth subtle proximity nameplate fade (stays 100% hidden in distant shots & market tours!)
	if name_label:
		var target_alpha := 0.0
		if _is_highlighted:
			target_alpha = 1.0
			name_label.text = "◆ " + display_name
			name_label.position.y = 1.90 + sin(_hover_t * 3.4) * 0.025
		elif dist_sq < 16.0 and dy < 1.8:
			target_alpha = clampf((4.0 - sqrt(dist_sq)) / 1.5, 0.0, 0.85)
			name_label.text = display_name
			name_label.position.y = 1.86
		var cur_a := move_toward(name_label.modulate.a, target_alpha, delta * 5.0)
		name_label.visible = cur_a > 0.01
		name_label.modulate = Color(1.0, 0.93, 0.72, cur_a) if _is_highlighted else Color(0.95, 0.91, 0.82, cur_a)
		name_label.outline_modulate = Color(0.10, 0.07, 0.05, cur_a * 0.96)

	turn = move_toward(turn, desired, 3.6 * delta)
	var angle := wrapf(facing + turn - camera.global_rotation.y, -PI, PI)
	var sector := TAU / 8.0
	if direction >= 0 and absf(wrapf(angle - direction * sector, -PI, PI)) < sector * 0.5 + deg_to_rad(5.0):
		return
	direction = posmod(roundi(angle / sector), 8)
	cloth.set_shader_parameter("sprite_tex", frames[direction])
