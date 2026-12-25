extends RefCounted

static func create(leaves: bool, studio := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/willow.gdshader")
	mat.set_shader_parameter("foliage", leaves)
	mat.set_shader_parameter("studio", studio)
	if leaves:
		mat.set_shader_parameter("sprigs", preload("res://assets/textures/pixel/ws_sprig_willow.png"))
	else:
		mat.set_shader_parameter("bark", preload("res://assets/textures/pixel/bark.png"))
	return mat
