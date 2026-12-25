extends SceneTree

const Finish := preload("res://scripts/willow_finish.gd")

func _initialize() -> void:
	call_deferred("render")

func render() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("eee7d7")
	env.background_energy_multiplier = 1.26
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ecefed")
	env.ambient_light_energy = .39
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.04
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.16
	env.adjustment_saturation = .90
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 2.65
	sun.light_color = Color("fff6e6")
	sun.rotation_degrees = Vector3(-36,-53,0)
	sun.shadow_enabled = true
	sun.shadow_bias = .015
	sun.shadow_normal_bias = .30
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 7.02
	cam.position = Vector3(0,0,14)
	cam.environment = env
	root.add_child(cam)
	var scene := load("res://assets/models/qinglan_willow.glb") as PackedScene
	var wood := Finish.create(false,true)
	var sprays := Finish.create(true,true)
	for view: Array in [[-2.31,-.06,1.0,13.,-20.], [3.25,1.63,.505,4.,70.],[3.25,-1.62,.52,90.,-20.]]:
		var tree := scene.instantiate() as Node3D
		root.add_child(tree)
		var rot := Basis(Vector3.RIGHT,deg_to_rad(view[3])) * Basis(Vector3.UP,deg_to_rad(view[4]))
		tree.basis = rot.scaled(Vector3.ONE * float(view[2]))
		tree.position = Vector3(view[0],view[1],0.) - tree.basis * Vector3(0,3.055,0)
		for mi: MeshInstance3D in tree.find_children("*","MeshInstance3D",true,false):
			if mi.name.contains("CanopyShadowProxy"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			elif mi.mesh.surface_get_material(0).resource_name == "Mat_WillowSprays":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.material_override = sprays
			else:
				mi.material_override = wood
	for i in range(16):
		await RenderingServer.frame_post_draw
	var output := root.get_texture().get_image()
	var error := output.save_png("res://blender_assets/verification/willow_model.png")
	print("WILLOW_STUDIO ",output.get_size()," ",error_string(error))
	quit(error)
