extends RefCounted
class_name CharacterAppearance

# Shared HD-2D Character Appearance + Ethereal Spirit Orb + 3D Overhead Chat Bubble Builder
# Used by BOTH CultivatorPlayer (local) and RemoteCultivator (friends)!
# - Any account with character_id == "spirit_orb" (or a not-yet-drawn custom sprite folder)
#   renders as an ethereal glowing Xianxia spirit orb (灵体光球) with custom orb_color!
# - Any account with a complete eight-direction idle set under res://assets/sprites/<character_id>/
#   automatically loads its bespoke pixel character!
static var _sprite_pack_cache: Dictionary = {}

static func parse_hex_color(hex_str: String, fallback: Color = Color(0.45, 0.92, 0.88)) -> Color:
	var s := hex_str.strip_edges()
	if s == "":
		return fallback
	if Color.html_is_valid(s):
		return Color.html(s)
	return fallback

static func load_sprite_pack(character_id: String) -> Dictionary:
	var cid := character_id.strip_edges()
	if cid == "" or cid == "spirit_orb":
		return {"is_orb": true}
	if _sprite_pack_cache.has(cid):
		return _sprite_pack_cache[cid]

	var first_path := "res://assets/sprites/%s/idle_d0.png" % cid
	if not ResourceLoader.exists(first_path):
		var orb_fallback := {"is_orb": true}
		_sprite_pack_cache[cid] = orb_fallback
		return orb_fallback

	var idle_arr: Array[Texture2D] = []
	var walk_arr: Array = []
	var cmd_arr: Array[Texture2D] = []
	var atk_arr: Array = []
	var jump_arr: Array = []
	# Auto-detect walk cycle length (supports 16-frame silky walk, 8-frame, or legacy 6-frame packs!)
	var walk_len := 6
	if ResourceLoader.exists("res://assets/sprites/%s/walk_d0_f15.png" % cid):
		walk_len = 16
	elif ResourceLoader.exists("res://assets/sprites/%s/walk_d0_f7.png" % cid):
		walk_len = 8
	for d in range(8):
		var it: Texture2D = load("res://assets/sprites/%s/idle_d%d.png" % [cid, d])
		idle_arr.append(it)
		var wf: Array[Texture2D] = []
		for f in range(walk_len):
			var p := "res://assets/sprites/%s/walk_d%d_f%d.png" % [cid, d, f]
			var t: Texture2D = load(p) if ResourceLoader.exists(p) else it
			wf.append(t if t != null else it)
		walk_arr.append(wf)
		var cp := "res://assets/sprites/%s/cmd_d%d.png" % [cid, d]
		var ct: Texture2D = load(cp) if ResourceLoader.exists(cp) else it
		cmd_arr.append(ct if ct != null else it)
		var af: Array[Texture2D] = []
		for f in range(4):
			var ap := "res://assets/sprites/%s/atk_d%d_f%d.png" % [cid, d, f]
			var at: Texture2D = load(ap) if ResourceLoader.exists(ap) else ct
			af.append(at if at != null else ct)
		atk_arr.append(af)
		var jf: Array[Texture2D] = []
		for f in range(2):
			var jp := "res://assets/sprites/%s/jump_d%d_f%d.png" % [cid, d, f]
			var fallback_j: Texture2D = wf[2] if f == 0 else wf[0]
			var jt: Texture2D = load(jp) if ResourceLoader.exists(jp) else fallback_j
			jf.append(jt if jt != null else fallback_j)
		jump_arr.append(jf)

	var pack := {
		"is_orb": false,
		"idle": idle_arr,
		"walk": walk_arr,
		"cmd": cmd_arr,
		"atk": atk_arr,
		"jump": jump_arr,
	}
	_sprite_pack_cache[cid] = pack
	return pack

static func create_spirit_orb(tint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "SpiritOrbVisual"
	root.position = Vector3(0.0, 0.90, 0.0)

	# 1. Luminous pearl-white inner core tinted with player's spirit color
	var core := MeshInstance3D.new()
	core.name = "OrbCore"
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.25
	core_mesh.height = 0.50
	core_mesh.radial_segments = 24
	core_mesh.rings = 14
	core.mesh = core_mesh
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = tint.lerp(Color.WHITE, 0.58)
	core_mat.roughness = 0.14
	core_mat.emission_enabled = true
	core_mat.emission = tint.lerp(Color.WHITE, 0.42)
	core_mat.emission_energy_multiplier = 2.35
	core.material_override = core_mat
	root.add_child(core)

	# 2. Translucent glowing outer spirit halo shell
	var halo := MeshInstance3D.new()
	halo.name = "OrbHalo"
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 0.39
	halo_mesh.height = 0.78
	halo_mesh.radial_segments = 24
	halo_mesh.rings = 14
	halo.mesh = halo_mesh
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.26)
	halo_mat.emission_enabled = true
	halo_mat.emission = tint
	halo_mat.emission_energy_multiplier = 1.45
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.cull_mode = BaseMaterial3D.CULL_BACK
	halo.material_override = halo_mat
	root.add_child(halo)

	# 3. Twin slender tilted golden-spirit orbital rings
	var ring_a := MeshInstance3D.new()
	ring_a.name = "OrbRingA"
	var ra_mesh := TorusMesh.new()
	ra_mesh.inner_radius = 0.44
	ra_mesh.outer_radius = 0.462
	ra_mesh.rings = 28
	ra_mesh.ring_segments = 8
	ring_a.mesh = ra_mesh
	ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ra_mat := StandardMaterial3D.new()
	ra_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.65)
	ra_mat.emission_enabled = true
	ra_mat.emission = tint.lerp(Color(1.0, 0.90, 0.55), 0.35)
	ra_mat.emission_energy_multiplier = 2.1
	ra_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ra_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ra_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_a.material_override = ra_mat
	ring_a.rotation = Vector3(deg_to_rad(62.0), 0.0, deg_to_rad(18.0))
	root.add_child(ring_a)

	var ring_b := MeshInstance3D.new()
	ring_b.name = "OrbRingB"
	var rb_mesh := TorusMesh.new()
	rb_mesh.inner_radius = 0.35
	rb_mesh.outer_radius = 0.368
	rb_mesh.rings = 24
	rb_mesh.ring_segments = 8
	ring_b.mesh = rb_mesh
	ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rb_mat := StandardMaterial3D.new()
	rb_mat.albedo_color = Color(1.0, 0.90, 0.58, 0.58)
	rb_mat.emission_enabled = true
	rb_mat.emission = Color(1.0, 0.86, 0.48)
	rb_mat.emission_energy_multiplier = 2.0
	rb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_b.material_override = rb_mat
	ring_b.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(45.0), deg_to_rad(-24.0))
	root.add_child(ring_b)

	# 4. Three tiny orbiting celestial spirit motes
	var motes_pivot := Node3D.new()
	motes_pivot.name = "OrbMotes"
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.045
	mote_mesh.height = 0.09
	mote_mesh.radial_segments = 10
	mote_mesh.rings = 6
	for k in range(3):
		var m := MeshInstance3D.new()
		m.mesh = mote_mesh
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.material_override = ra_mat
		var a := float(k) * (TAU / 3.0)
		m.position = Vector3(cos(a) * 0.54, sin(a * 2.0) * 0.14, sin(a) * 0.54)
		motes_pivot.add_child(m)
	root.add_child(motes_pivot)

	# 5. Soft shadowless Xianxia glow lighting surrounding stones (0 FPS overhead!)
	var light := OmniLight3D.new()
	light.name = "OrbLight"
	light.light_color = tint
	light.light_energy = 0.95
	light.omni_range = 3.4
	light.shadow_enabled = false
	root.add_child(light)

	return root

static func update_spirit_orb_color(orb_root: Node3D, tint: Color) -> void:
	if orb_root == null:
		return
	var core := orb_root.get_node_or_null("OrbCore") as MeshInstance3D
	if core and core.material_override is StandardMaterial3D:
		var m := core.material_override as StandardMaterial3D
		m.albedo_color = tint.lerp(Color.WHITE, 0.58)
		m.emission = tint.lerp(Color.WHITE, 0.42)
	var halo := orb_root.get_node_or_null("OrbHalo") as MeshInstance3D
	if halo and halo.material_override is StandardMaterial3D:
		var hm := halo.material_override as StandardMaterial3D
		hm.albedo_color = Color(tint.r, tint.g, tint.b, 0.26)
		hm.emission = tint
	var ring_a := orb_root.get_node_or_null("OrbRingA") as MeshInstance3D
	if ring_a and ring_a.material_override is StandardMaterial3D:
		var rm := ring_a.material_override as StandardMaterial3D
		rm.albedo_color = Color(tint.r, tint.g, tint.b, 0.65)
		rm.emission = tint.lerp(Color(1.0, 0.90, 0.55), 0.35)
	var light := orb_root.get_node_or_null("OrbLight") as OmniLight3D
	if light:
		light.light_color = tint

static func animate_spirit_orb(orb_root: Node3D, t: float, is_flying: bool, hover: float) -> void:
	if orb_root == null or not orb_root.visible:
		return
	var bob := sin(t * 2.8) * 0.085
	orb_root.position.y = 0.90 + hover + bob
	var pulse := (1.06 if is_flying else 1.0) + sin(t * 3.6) * 0.045
	orb_root.scale = Vector3.ONE * pulse
	var ring_a := orb_root.get_node_or_null("OrbRingA") as Node3D
	if ring_a:
		ring_a.rotation.y = t * (2.2 if is_flying else 1.25)
		ring_a.rotation.z = deg_to_rad(18.0) + sin(t * 1.4) * 0.22
	var ring_b := orb_root.get_node_or_null("OrbRingB") as Node3D
	if ring_b:
		ring_b.rotation.y = -t * (2.6 if is_flying else 1.55)
		ring_b.rotation.x = deg_to_rad(-55.0) + cos(t * 1.2) * 0.18
	var motes := orb_root.get_node_or_null("OrbMotes") as Node3D
	if motes:
		motes.rotation.y = t * (3.1 if is_flying else 1.7)
		motes.rotation.x = sin(t * 1.1) * 0.25
	var light := orb_root.get_node_or_null("OrbLight") as OmniLight3D
	if light:
		light.light_energy = (1.35 if is_flying else 0.92) + sin(t * 3.6) * 0.14

static func create_chat_bubble() -> Label3D:
	var lbl := Label3D.new()
	lbl.name = "OverheadChatBubble"
	lbl.text = ""
	lbl.visible = false
	lbl.position = Vector3(0.0, 2.22, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.pixel_size = 0.0044
	lbl.font_size = 36
	lbl.outline_size = 12
	lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	lbl.width = 460.0
	lbl.modulate = Color(1.0, 0.98, 0.90, 1.0)
	lbl.outline_modulate = Color(0.06, 0.09, 0.11, 0.96)
	lbl.no_depth_test = true
	lbl.render_priority = 8
	return lbl

static func format_bubble_text(raw: String) -> String:
	var s := raw.strip_edges()
	if s.length() > 48:
		s = s.substr(0, 48) + "…"
	return "「" + s + "」"
