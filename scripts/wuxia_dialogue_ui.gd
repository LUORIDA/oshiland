extends CanvasLayer

# Authentic 《逸剑风云决》 HD-2D Wuxia NPC Interaction & Dialogue UI.
# Loaded dynamically ONLY in interactive client builds (never on headless dedicated server).
var player: Node3D
var network_manager: Node

var prompt_panel: Control
var prompt_glass: ColorRect
var prompt_glass_mat: ShaderMaterial
var prompt_content: MarginContainer
var prompt_label: Label
var _prompt_anim_t: float = 0.0
var _prompt_side_sign: float = 1.0
var _prompt_last_size: Vector2 = Vector2.ZERO
var dialogue_root: Control
var portrait_rect: TextureRect
var speaker_title_lbl: Label
var speaker_name_lbl: Label
var body_label: Label
var hint_label: Label
var choices_box: VBoxContainer
var toast_panel: PanelContainer
var toast_label: Label
var fade_rect: ColorRect

var nearest_npc: Node = null
var active_npc: Node = null
var current_pages: Array = []
var current_page_idx: int = 0
var active_choices: Array = []
var showing_choices: bool = false
var _full_text: String = ""
var _shown_chars: float = 0.0
var _toast_timer: float = 0.0
var _is_resting: bool = false

func _ready() -> void:
	layer = 14
	_build_ui()

func bind_context(p: Node3D, nm: Node) -> void:
	player = p
	network_manager = nm

func is_dialogue_open() -> bool:
	return active_npc != null or _is_resting

func _make_wuxia_box_style(bg: Color, border: Color, bw: int = 2, radius: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb

func _build_ui() -> void:
	# 1. Warm ambient screen fade overlay (for Inn Rest transition)
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.08, 0.05, 0.03, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.visible = false
	add_child(fade_rect)

	# 2. 交互物旁液态玻璃提示胶囊（贴在最近 NPC 身旁）
	prompt_panel = Control.new()
	prompt_panel.name = "NpcLiquidGlassPrompt"
	prompt_panel.visible = false
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(prompt_panel)

	prompt_glass = ColorRect.new()
	prompt_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	prompt_glass.offset_left = -8
	prompt_glass.offset_top = -8
	prompt_glass.offset_right = 8
	prompt_glass.offset_bottom = 8
	prompt_glass.color = Color.WHITE
	prompt_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_glass_mat = ShaderMaterial.new()
	prompt_glass_mat.shader = load("res://shaders/liquid_glass_pill.gdshader")
	prompt_glass.material = prompt_glass_mat
	prompt_panel.add_child(prompt_glass)

	prompt_content = MarginContainer.new()
	prompt_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	prompt_content.add_theme_constant_override("margin_left", 9)
	prompt_content.add_theme_constant_override("margin_right", 14)
	prompt_content.add_theme_constant_override("margin_top", 6)
	prompt_content.add_theme_constant_override("margin_bottom", 6)
	prompt_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.add_child(prompt_content)

	var p_row := HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_CENTER
	p_row.add_theme_constant_override("separation", 8)
	p_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_content.add_child(p_row)

	var key_badge := PanelContainer.new()
	key_badge.custom_minimum_size = Vector2(24, 24)
	key_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key_sb := StyleBoxFlat.new()
	key_sb.bg_color = Color(1.0, 1.0, 1.0, 0.22)
	key_sb.border_color = Color(1.0, 0.98, 0.92, 0.78)
	key_sb.set_border_width_all(1)
	key_sb.set_corner_radius_all(12)
	key_sb.content_margin_left = 6
	key_sb.content_margin_right = 6
	key_sb.content_margin_top = 1
	key_sb.content_margin_bottom = 1
	key_badge.add_theme_stylebox_override("panel", key_sb)
	p_row.add_child(key_badge)

	var key_lbl := Label.new()
	key_lbl.text = "E"
	key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_lbl.add_theme_font_size_override("font_size", 14)
	key_lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.94))
	key_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.48))
	key_lbl.add_theme_constant_override("shadow_offset_x", 0)
	key_lbl.add_theme_constant_override("shadow_offset_y", 1)
	key_badge.add_child(key_lbl)

	prompt_label = Label.new()
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 15)
	prompt_label.add_theme_color_override("font_color", Color(0.99, 0.98, 0.95))
	prompt_label.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.09, 0.55))
	prompt_label.add_theme_constant_override("outline_size", 2)
	prompt_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	prompt_label.add_theme_constant_override("shadow_offset_x", 0)
	prompt_label.add_theme_constant_override("shadow_offset_y", 1)
	p_row.add_child(prompt_label)

	# 3. Brief atmospheric wuxia toast banner (after tea/inn rest/forge chat)
	toast_panel = PanelContainer.new()
	toast_panel.visible = false
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.add_theme_stylebox_override("panel", _make_wuxia_box_style(
		Color(0.12, 0.09, 0.07, 0.92),
		Color(0.85, 0.69, 0.38, 0.95),
		2, 6
	))
	toast_panel.anchor_left = 0.5
	toast_panel.anchor_right = 0.5
	toast_panel.anchor_top = 0.14
	toast_panel.anchor_bottom = 0.14
	toast_panel.offset_left = -290
	toast_panel.offset_right = 290
	toast_panel.offset_top = 0
	toast_panel.offset_bottom = 52
	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 18)
	toast_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76))
	toast_panel.add_child(toast_label)
	add_child(toast_panel)

	# 4. Main 《逸剑风云决》 Classic Wuxia Bottom Dialogue Panel
	dialogue_root = Control.new()
	dialogue_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	dialogue_root.visible = false
	add_child(dialogue_root)

	# Choice stack neatly floating right above the right edge of the dialogue box
	choices_box = VBoxContainer.new()
	choices_box.anchor_left = 0.5
	choices_box.anchor_right = 0.5
	choices_box.anchor_top = 1.0
	choices_box.anchor_bottom = 1.0
	choices_box.offset_left = 40
	choices_box.offset_right = 445
	choices_box.offset_top = -382
	choices_box.offset_bottom = -228
	choices_box.alignment = BoxContainer.ALIGNMENT_END
	choices_box.add_theme_constant_override("separation", 8)
	dialogue_root.add_child(choices_box)

	var main_box := PanelContainer.new()
	main_box.anchor_left = 0.5
	main_box.anchor_right = 0.5
	main_box.anchor_top = 1.0
	main_box.anchor_bottom = 1.0
	main_box.offset_left = -460
	main_box.offset_right = 460
	main_box.offset_top = -216
	main_box.offset_bottom = -30
	main_box.add_theme_stylebox_override("panel", _make_wuxia_box_style(
		Color(0.11, 0.09, 0.08, 0.94),
		Color(0.76, 0.60, 0.34, 0.96),
		2, 7
	))
	main_box.gui_input.connect(_on_dialogue_box_click)
	dialogue_root.add_child(main_box)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	main_box.add_child(hbox)

	# Left: Crisp 16-bit Pixel Portrait Frame
	var p_frame := PanelContainer.new()
	p_frame.custom_minimum_size = Vector2(142, 148)
	p_frame.add_theme_stylebox_override("panel", _make_wuxia_box_style(
		Color(0.17, 0.14, 0.11, 0.96),
		Color(0.68, 0.54, 0.30, 0.90),
		2, 4
	))
	portrait_rect = TextureRect.new()
	portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_rect.custom_minimum_size = Vector2(114, 122)
	p_frame.add_child(portrait_rect)
	hbox.add_child(p_frame)

	# Right: Speaker Title + Name + Dialogue Text + Advance Hint
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 8)
	hbox.add_child(right_col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	right_col.add_child(header)

	var tag_panel := PanelContainer.new()
	var tag_sb := _make_wuxia_box_style(Color(0.46, 0.15, 0.11, 0.96), Color(0.84, 0.66, 0.36, 0.90), 1, 3)
	tag_sb.content_margin_left = 8
	tag_sb.content_margin_right = 8
	tag_sb.content_margin_top = 2
	tag_sb.content_margin_bottom = 2
	tag_sb.shadow_size = 0
	tag_panel.add_theme_stylebox_override("panel", tag_sb)
	speaker_title_lbl = Label.new()
	speaker_title_lbl.add_theme_font_size_override("font_size", 14)
	speaker_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.91, 0.72))
	tag_panel.add_child(speaker_title_lbl)
	header.add_child(tag_panel)

	speaker_name_lbl = Label.new()
	speaker_name_lbl.add_theme_font_size_override("font_size", 22)
	speaker_name_lbl.add_theme_color_override("font_color", Color(0.99, 0.88, 0.58))
	header.add_child(speaker_name_lbl)

	body_label = Label.new()
	body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	body_label.add_theme_font_size_override("font_size", 19)
	body_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.86))
	body_label.add_theme_constant_override("line_spacing", 6)
	right_col.add_child(body_label)

	hint_label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.add_theme_font_size_override("font_size", 14)
	hint_label.add_theme_color_override("font_color", Color(0.78, 0.70, 0.54, 0.92))
	right_col.add_child(hint_label)

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_panel.visible = false

	# Typewriter reveal
	if active_npc != null and _shown_chars < float(_full_text.length()):
		_shown_chars = minf(float(_full_text.length()), _shown_chars + delta * 46.0)
		body_label.text = _full_text.substr(0, int(_shown_chars))
		if int(_shown_chars) >= _full_text.length():
			_on_page_reveal_complete()

	if player == null:
		return

	# Scan nearest ground interactive NPC when not talking and not flying
	var best_npc: Node = null
	var can_prompt := (active_npc == null and not _is_resting and not bool(player.get("is_flying")) and not bool(player.get("ui_input_blocked")))
	if can_prompt:
		var best_d2 := 999.0
		for n in get_tree().get_nodes_in_group("interactive_npc"):
			if not (n is Node3D):
				continue
			var n3 := n as Node3D
			var d := n3.global_position - player.global_position
			var rad: float = float(n.get("interact_radius"))
			if absf(d.y) < 1.55 and d.length_squared() < rad * rad and d.length_squared() < best_d2:
				best_d2 = d.length_squared()
				best_npc = n

	if nearest_npc != best_npc:
		if is_instance_valid(nearest_npc) and nearest_npc.has_method("set_highlighted"):
			nearest_npc.set_highlighted(false)
		nearest_npc = best_npc
		if is_instance_valid(nearest_npc) and nearest_npc.has_method("set_highlighted"):
			nearest_npc.set_highlighted(true)

	if nearest_npc != null and can_prompt and nearest_npc is Node3D:
		var txt := "与 %s 交谈" % String(nearest_npc.get("display_name"))
		var text_changed := prompt_label.text != txt
		if text_changed:
			prompt_label.text = txt
		var min_sz := prompt_content.get_combined_minimum_size()
		min_sz.y = maxf(min_sz.y, 38.0)
		if text_changed or _prompt_last_size.distance_squared_to(min_sz) > 0.25:
			_prompt_last_size = min_sz
			prompt_panel.size = min_sz
			prompt_content.size = min_sz
			if prompt_glass_mat != null:
				prompt_glass_mat.set_shader_parameter("pill_size", min_sz)
				prompt_glass_mat.set_shader_parameter("corner_radius", min_sz.y * 0.5)
		_prompt_anim_t += delta
		if prompt_glass_mat != null:
			prompt_glass_mat.set_shader_parameter("anim_time", _prompt_anim_t)
		var cam := get_viewport().get_camera_3d()
		var anchor := (nearest_npc as Node3D).global_position + Vector3(0.0, 1.35, 0.0)
		if cam != null and not cam.is_position_behind(anchor):
			var sp := cam.unproject_position(anchor)
			var vp := get_viewport().get_visible_rect().size
			var sz := prompt_panel.size
			if not cam.is_position_behind(player.global_position):
				var pp := cam.unproject_position(player.global_position)
				if pp.x > sp.x + 22.0:
					_prompt_side_sign = -1.0
				elif pp.x < sp.x - 22.0:
					_prompt_side_sign = 1.0
			var offset_m := 0.58
			var right_p := anchor + cam.global_basis.x * offset_m
			var left_p := anchor - cam.global_basis.x * offset_m
			var right_x := cam.unproject_position(right_p).x if not cam.is_position_behind(right_p) else (sp.x + 48.0)
			var left_x := cam.unproject_position(left_p).x if not cam.is_position_behind(left_p) else (sp.x - 48.0)
			var place_right := _prompt_side_sign > 0.0
			var tx := right_x if place_right else (left_x - sz.x)
			if place_right and tx + sz.x > vp.x - 16.0:
				tx = left_x - sz.x
			elif not place_right and tx < 16.0:
				tx = right_x
			var ty := sp.y - sz.y * 0.5 + sin(_prompt_anim_t * 2.2) * 1.5
			prompt_panel.position = Vector2(
				clampf(tx, 16.0, maxf(16.0, vp.x - sz.x - 16.0)),
				clampf(ty, 16.0, maxf(16.0, vp.y - sz.y - 16.0))
			)
			prompt_panel.visible = true
		else:
			prompt_panel.visible = false
	else:
		prompt_panel.visible = false

func _input(event: InputEvent) -> void:
	if _is_resting:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	var kc := ke.keycode

	if active_npc != null:
		if kc == KEY_ESCAPE:
			close_dialogue()
			get_viewport().set_input_as_handled()
			return
		if showing_choices:
			var idx := -1
			if kc == KEY_1 or kc == KEY_KP_1: idx = 0
			elif kc == KEY_2 or kc == KEY_KP_2: idx = 1
			elif kc == KEY_3 or kc == KEY_KP_3: idx = 2
			if idx >= 0 and idx < active_choices.size():
				_select_choice(idx)
				get_viewport().set_input_as_handled()
				return
		if kc == KEY_E or kc == KEY_SPACE or kc == KEY_ENTER or kc == KEY_KP_ENTER:
			if not showing_choices:
				_advance_dialogue()
			get_viewport().set_input_as_handled()
			return
		return

	# Open dialogue when pressing E near an NPC on the ground!
	if kc == KEY_E and nearest_npc != null and player != null:
		if not bool(player.get("is_flying")) and not bool(player.get("ui_input_blocked")):
			open_dialogue_with_npc(nearest_npc)
			get_viewport().set_input_as_handled()

func _on_dialogue_box_click(event: InputEvent) -> void:
	if active_npc == null or showing_choices:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_advance_dialogue()

func open_dialogue_with_npc(npc: Node, instant_reveal: bool = false) -> void:
	if npc == null:
		return
	if is_instance_valid(active_npc) and active_npc.has_method("set_talking_to"):
		active_npc.set_talking_to(null)
	active_npc = npc
	if active_npc.has_method("set_talking_to"):
		active_npc.set_talking_to(player)
	showing_choices = false
	_clear_choices()
	prompt_panel.visible = false
	speaker_title_lbl.text = String(npc.get("title_tag"))
	speaker_name_lbl.text = String(npc.get("display_name"))
	if npc.has_method("get_portrait_texture"):
		var raw_tex: Texture2D = npc.get_portrait_texture()
		if raw_tex != null:
			var crop := AtlasTexture.new()
			crop.atlas = raw_tex
			crop.region = Rect2(18, 14, 60, 76)
			portrait_rect.texture = crop
		else:
			portrait_rect.texture = null
	current_pages = (npc.get("dialogue_pages") as Array).duplicate()
	active_choices = (npc.get("choices") as Array).duplicate()
	if current_pages.is_empty():
		current_pages = ["少侠今日气色甚佳，青岚镇风和日丽，正宜游历江湖。"]
	current_page_idx = 0
	dialogue_root.visible = true
	_sync_player_block()
	_show_page(0, instant_reveal)

func close_dialogue() -> void:
	if is_instance_valid(active_npc) and active_npc.has_method("set_talking_to"):
		active_npc.set_talking_to(null)
	active_npc = null
	showing_choices = false
	_clear_choices()
	dialogue_root.visible = false
	_sync_player_block()

func _sync_player_block() -> void:
	if network_manager and network_manager.has_method("_refresh_input_block"):
		network_manager._refresh_input_block()
	elif player != null:
		player.set("ui_input_blocked", is_dialogue_open())

func _show_page(idx: int, instant_reveal: bool = false) -> void:
	current_page_idx = idx
	_full_text = String(current_pages[idx])
	if instant_reveal:
		_shown_chars = float(_full_text.length())
		body_label.text = _full_text
		_on_page_reveal_complete()
	else:
		_shown_chars = 0.0
		body_label.text = ""
		hint_label.text = "按 E / 点击 跳过"

func _on_page_reveal_complete() -> void:
	if current_page_idx >= current_pages.size() - 1 and not active_choices.is_empty():
		_present_choices()
	elif current_page_idx >= current_pages.size() - 1:
		hint_label.text = "按 E / Esc 告别  ▼"
	else:
		hint_label.text = "按 E / 点击 继续  ▼"

func _advance_dialogue() -> void:
	if int(_shown_chars) < _full_text.length():
		_shown_chars = float(_full_text.length())
		body_label.text = _full_text
		_on_page_reveal_complete()
		return
	if current_page_idx + 1 < current_pages.size():
		_show_page(current_page_idx + 1)
	elif not active_choices.is_empty():
		_present_choices()
	else:
		close_dialogue()

func _clear_choices() -> void:
	for c in choices_box.get_children():
		c.queue_free()

func _present_choices() -> void:
	if showing_choices:
		return
	showing_choices = true
	_clear_choices()
	hint_label.text = "点击选项或按 1-%d 选择 ｜ Esc 告别" % active_choices.size()
	for i in range(active_choices.size()):
		var ch: Dictionary = active_choices[i]
		var btn := Button.new()
		btn.text = " %d. %s " % [i + 1, String(ch.get("label", "继续"))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 17)
		btn.add_theme_color_override("font_color", Color(0.98, 0.93, 0.80))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.72))
		btn.add_theme_stylebox_override("normal", _make_wuxia_box_style(Color(0.14, 0.11, 0.09, 0.94), Color(0.68, 0.54, 0.30, 0.92), 2, 5))
		btn.add_theme_stylebox_override("hover",  _make_wuxia_box_style(Color(0.24, 0.17, 0.11, 0.98), Color(0.96, 0.78, 0.42, 1.00), 2, 5))
		btn.add_theme_stylebox_override("pressed",_make_wuxia_box_style(Color(0.32, 0.21, 0.12, 0.98), Color(1.00, 0.84, 0.48, 1.00), 2, 5))
		var ci := i
		btn.pressed.connect(func(): _select_choice(ci))
		choices_box.add_child(btn)

func _select_choice(idx: int) -> void:
	if idx < 0 or idx >= active_choices.size():
		return
	var ch: Dictionary = active_choices[idx]
	var action: String = String(ch.get("action", "reply"))
	showing_choices = false
	_clear_choices()
	if action == "close":
		close_dialogue()
		return
	if action == "inn_rest":
		close_dialogue()
		_play_inn_rest_sequence(String(ch.get("toast", "你在醉云居雅座品茗小憩片刻，听檐下风铃轻响，精神焕发！")))
		return
	var reply_pages: Array = ch.get("reply", [])
	var toast_txt: String = String(ch.get("toast", ""))
	if toast_txt != "":
		show_toast(toast_txt)
	if reply_pages.is_empty():
		close_dialogue()
		return
	current_pages = reply_pages.duplicate()
	active_choices = []
	_show_page(0)

func show_toast(msg: String, duration: float = 4.2) -> void:
	toast_label.text = msg
	toast_panel.visible = true
	_toast_timer = duration

func _play_inn_rest_sequence(toast_msg: String) -> void:
	_is_resting = true
	_sync_player_block()
	fade_rect.visible = true
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 0.86, 0.45)
	tw.tween_interval(0.55)
	tw.tween_callback(func(): show_toast(toast_msg, 4.8))
	tw.tween_property(fade_rect, "color:a", 0.0, 0.55)
	tw.tween_callback(func():
		fade_rect.visible = false
		_is_resting = false
		_sync_player_block()
	)
