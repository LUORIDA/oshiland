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

static func _load_tex_opt(path: String, fallback: Texture2D = null) -> Texture2D:
	if ResourceLoader.exists(path):
		var t: Texture2D = load(path)
		if t != null:
			return t
	return fallback

static func load_mortal_set(version: String) -> Dictionary:
	var folder := "res://assets/animations/%s/" % version
	var frames := load(folder + version + ".tres") as SpriteFrames
	var normals := {}
	if frames != null:
		for clip in frames.get_animation_names():
			normals[clip] = load(folder + "%s_normal.png" % clip)
	return {"frames": frames, "normals": normals}

static func load_sprite_pack(character_id: String) -> Dictionary:
	var cid := character_id.strip_edges()
	if cid == "" or cid == "spirit_orb":
		return {"is_orb": true}
	# Automatically upgrade legacy hero_ws / hero_ot2 accounts to the authentic Wandering Sword hero_yj pack!
	if (cid == "hero_ws" or cid == "hero_ot2") and ResourceLoader.exists("res://assets/sprites/hero_yj/idle_d0.png"):
		cid = "hero_yj"
	if _sprite_pack_cache.has(cid):
		return _sprite_pack_cache[cid]
	if cid == "oshi_base_v1":
		# 御剑和施法继续用兼容帧。独立字典避免修改其他账号的缓存。
		var base := load_sprite_pack("hero_yj").duplicate()
		# 保留账号和联机外观标识，本机与远端共用修订后的站姿与侧脸。
		base.merge(load_mortal_set("oshi_stance_v2"))
		_sprite_pack_cache[cid] = base
		return base

	var first_path := "res://assets/sprites/%s/idle_d0.png" % cid
	if not ResourceLoader.exists(first_path):
		var orb_fallback := {"is_orb": true}
		_sprite_pack_cache[cid] = orb_fallback
		return orb_fallback

	var idle_arr: Array[Texture2D] = []
	var idle_n_arr: Array[Texture2D] = []
	var walk_arr: Array = []
	var walk_n_arr: Array = []
	var cmd_arr: Array[Texture2D] = []
	var cmd_n_arr: Array[Texture2D] = []
	var atk_arr: Array = []
	var atk_n_arr: Array = []
	var jump_arr: Array = []
	var jump_n_arr: Array = []
	var has_normals := ResourceLoader.exists("res://assets/sprites/%s/idle_d0_normal.png" % cid)
	# Auto-detect walk cycle length (supports 16-frame, crisp 8-frame Octopath, or legacy 6-frame packs!)
	var walk_len := 6
	if ResourceLoader.exists("res://assets/sprites/%s/walk_d0_f15.png" % cid):
		walk_len = 16
	elif ResourceLoader.exists("res://assets/sprites/%s/walk_d0_f7.png" % cid):
		walk_len = 8
	for d in range(8):
		var it: Texture2D = load("res://assets/sprites/%s/idle_d%d.png" % [cid, d])
		var it_n: Texture2D = _load_tex_opt("res://assets/sprites/%s/idle_d%d_normal.png" % [cid, d], null) if has_normals else null
		idle_arr.append(it)
		idle_n_arr.append(it_n)

		var wf: Array[Texture2D] = []
		var wf_n: Array[Texture2D] = []
		for f in range(walk_len):
			var p := "res://assets/sprites/%s/walk_d%d_f%d.png" % [cid, d, f]
			var pn := "res://assets/sprites/%s/walk_d%d_f%d_normal.png" % [cid, d, f]
			var t: Texture2D = _load_tex_opt(p, it)
			var tn: Texture2D = _load_tex_opt(pn, it_n) if has_normals else null
			wf.append(t)
			wf_n.append(tn)
		walk_arr.append(wf)
		walk_n_arr.append(wf_n)

		var cp := "res://assets/sprites/%s/cmd_d%d.png" % [cid, d]
		var cpn := "res://assets/sprites/%s/cmd_d%d_normal.png" % [cid, d]
		var ct: Texture2D = _load_tex_opt(cp, it)
		var ctn: Texture2D = _load_tex_opt(cpn, it_n) if has_normals else null
		cmd_arr.append(ct)
		cmd_n_arr.append(ctn)

		var af: Array[Texture2D] = []
		var af_n: Array[Texture2D] = []
		for f in range(4):
			var ap := "res://assets/sprites/%s/atk_d%d_f%d.png" % [cid, d, f]
			var apn := "res://assets/sprites/%s/atk_d%d_f%d_normal.png" % [cid, d, f]
			var at: Texture2D = _load_tex_opt(ap, ct)
			var atn: Texture2D = _load_tex_opt(apn, ctn) if has_normals else null
			af.append(at)
			af_n.append(atn)
		atk_arr.append(af)
		atk_n_arr.append(af_n)

		var jf: Array[Texture2D] = []
		var jf_n: Array[Texture2D] = []
		for f in range(2):
			var jp := "res://assets/sprites/%s/jump_d%d_f%d.png" % [cid, d, f]
			var jpn := "res://assets/sprites/%s/jump_d%d_f%d_normal.png" % [cid, d, f]
			var fallback_j: Texture2D = wf[2] if f == 0 else wf[0]
			var fallback_jn: Texture2D = wf_n[2] if f == 0 else wf_n[0]
			var jt: Texture2D = _load_tex_opt(jp, fallback_j)
			var jtn: Texture2D = _load_tex_opt(jpn, fallback_jn) if has_normals else null
			jf.append(jt)
			jf_n.append(jtn)
		jump_arr.append(jf)
		jump_n_arr.append(jf_n)

	# Auto-compute world QuadMesh size & exact boot-sole grounding offset from palette.json metadata (or fallback by texture size)!
	var quad_size := Vector2(1.88, 1.88)
	var quad_center_y := 0.80
	var pal_path := "res://assets/sprites/%s/palette.json" % cid
	var loaded_meta := false
	if FileAccess.file_exists(pal_path):
		var f := FileAccess.open(pal_path, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(parsed) == TYPE_DICTIONARY:
				var meta := parsed as Dictionary
				var mw := float(meta.get("w", 96))
				var mh := float(meta.get("h", 96))
				var mchar_h := float(meta.get("charH", 86))
				var mfoot_y := float(meta.get("footY", 91))
				var mworld_h := float(meta.get("worldHeight", 1.48))
				if mw > 0.0 and mh > 0.0 and mchar_h > 0.0:
					var px_m := mworld_h / mchar_h
					var qh := mh * px_m
					var qw := mw * px_m
					var bot_pad_m := (mh - (mfoot_y + 0.5)) * px_m
					quad_size = Vector2(qw, qh)
					quad_center_y = qh * 0.5 - bot_pad_m
					loaded_meta = true
	if not loaded_meta and idle_arr.size() > 0 and idle_arr[0] != null:
		var tw := idle_arr[0].get_width()
		var th := idle_arr[0].get_height()
		if tw == 64 and th == 64:
			quad_size = Vector2(1.97, 1.97)
			quad_center_y = 0.877
		elif tw == 64 and th == 80:
			quad_size = Vector2(1.73, 2.16)
			quad_center_y = 0.985

	var pack := {
		"is_orb": false,
		"has_normals": has_normals,
		"quad_size": quad_size,
		"quad_center_y": quad_center_y,
		"idle": idle_arr,
		"idle_normal": idle_n_arr,
		"walk": walk_arr,
		"walk_normal": walk_n_arr,
		"cmd": cmd_arr,
		"cmd_normal": cmd_n_arr,
		"atk": atk_arr,
		"atk_normal": atk_n_arr,
		"jump": jump_arr,
		"jump_normal": jump_n_arr,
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
