extends CanvasLayer
class_name CombatHUD

## 极简实时对战 HUD（凡人期仅展示气血 + 左键出拳 / Shift 闪避；后续踏入仙途或装备秘籍时自动展开灵力与招式槽）
const GOLD := Color("#e7c68b")
const PAPER := Color("#f2ecdc")
const JADE := Color("#6de6cc")
const CRIMSON := Color("#cf4338")
const INK_BG := Color(0.08, 0.11, 0.12, 0.84)

const HERO_PORTRAIT_PATH := "res://assets/ui/hero_portrait_front.jpg"
const BLADE_HUD_DESIGN_SIZE := Vector2(352.0, 96.0)
const BLADE_HUD_DISPLAY_SIZE := Vector2(462.0, 126.0)

var player: CultivatorPlayer = null
var in_martial_hall: bool = false
var _tracked_puppet: SparringPuppet = null

var _root: Control
var _status_blade_rect: ColorRect
var _status_blade_mat: ShaderMaterial
var _hp_ratio: float = 1.0
var _hp_trail_ratio: float = 1.0
var _hp_trail_delay: float = 0.0
var _qi_ratio: float = 0.0
var _qi_unlocked: bool = false
var _last_hp: int = -1
var _hit_flash: float = 0.0
var _hud_anim_t: float = 0.0

var _slot_panels: Array[PanelContainer] = []
var _slot_title_lbls: Array[Label] = []
var _slot_sub_lbls: Array[Label] = []
var _hall_hint_lbl: Label

var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_timer: float = 0.0
var _interact_root: Control
var _interact_glass: ColorRect
var _interact_glass_mat: ShaderMaterial
var _interact_content: MarginContainer
var _interact_lbl: Label
var _interact_active: bool = false
var _interact_has_anchor: bool = false
var _interact_world_anchor: Vector3 = Vector3.ZERO
var _interact_side_offset_m: float = 0.85
var _interact_side_sign: float = 1.0
var _interact_last_size: Vector2 = Vector2.ZERO
var _interact_anim_t: float = 0.0

func _ready() -> void:
	name = "CombatHUD"
	layer = 10
	_build_ui()

func bind_player(p: CultivatorPlayer) -> void:
	player = p
	if player != null and player.combat_profile != null:
		if not player.combat_profile.vitals_changed.is_connected(_on_vitals_changed):
			player.combat_profile.vitals_changed.connect(_on_vitals_changed)
		if not player.combat_profile.style_changed.is_connected(_on_style_changed):
			player.combat_profile.style_changed.connect(_on_style_changed)
		if not player.combat_profile.realm_changed.is_connected(_on_realm_changed):
			player.combat_profile.realm_changed.connect(_on_realm_changed)
		_on_style_changed(player.combat_profile.get_equipped_style())
		_on_realm_changed(player.combat_profile.realm_name, player.combat_profile.has_qi())
		_on_vitals_changed(
			player.combat_profile.hp,
			player.combat_profile.max_hp,
			player.combat_profile.qi,
			player.combat_profile.max_qi
		)
	_refresh_portrait_for_player()

func set_hero_portrait(tex: Texture2D) -> void:
	if _status_blade_mat != null and tex != null:
		_status_blade_mat.set_shader_parameter("portrait_tex", tex)

func _load_portrait_texture(res_path: String) -> Texture2D:
	var loaded: Texture2D = null
	if ResourceLoader.exists(res_path):
		loaded = load(res_path) as Texture2D
	var img: Image = loaded.get_image() if loaded != null else null
	if img == null or img.is_empty():
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			img = Image.load_from_file(abs_path)
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		if not img.has_mipmaps():
			img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return loaded

func _refresh_portrait_for_player() -> void:
	var tex := _load_portrait_texture(HERO_PORTRAIT_PATH)
	if tex != null:
		set_hero_portrait(tex)

func set_martial_hall_context(active: bool, puppet: SparringPuppet = null) -> void:
	in_martial_hall = active
	_tracked_puppet = puppet if active else null
	if _hall_hint_lbl != null:
		_hall_hint_lbl.visible = active
		_hall_hint_lbl.text = "[B] 武傀开战/待机   [R] 重置   [E] 碑前/门前返回" if active else ""

func show_toast(msg: String, dur: float = 2.2) -> void:
	if _toast_panel == null or _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	_toast_timer = dur

func set_interact_prompt(text: String, world_anchor: Vector3 = Vector3.ZERO, has_anchor: bool = false, side_offset_m: float = 0.85) -> void:
	if _interact_root == null or _interact_lbl == null:
		return
	var clean := text.strip_edges()
	var show := clean != ""
	var was_active := _interact_active
	_interact_active = show
	_interact_has_anchor = has_anchor
	_interact_world_anchor = world_anchor
	_interact_side_offset_m = side_offset_m
	if not show:
		_interact_root.visible = false
		return
	if _interact_lbl.text != clean or not was_active:
		_interact_lbl.text = clean
		_sync_interact_pill_size(true)
	_update_interact_prompt_position(0.0)

func _sync_interact_pill_size(force: bool = false) -> void:
	if _interact_root == null or _interact_content == null:
		return
	var min_sz := _interact_content.get_combined_minimum_size()
	min_sz.y = maxf(min_sz.y, 38.0)
	if not force and _interact_last_size.distance_squared_to(min_sz) <= 0.25:
		return
	_interact_last_size = min_sz
	_interact_root.size = min_sz
	_interact_content.size = min_sz
	if _interact_glass_mat != null:
		_interact_glass_mat.set_shader_parameter("pill_size", min_sz)
		_interact_glass_mat.set_shader_parameter("corner_radius", min_sz.y * 0.5)

func _update_interact_prompt_position(delta: float) -> void:
	if _interact_root == null or not _interact_active:
		return
	_interact_anim_t += delta
	if _interact_glass_mat != null:
		_interact_glass_mat.set_shader_parameter("anim_time", _interact_anim_t)
	_sync_interact_pill_size(false)
	var vp := get_viewport().get_visible_rect().size
	var sz := _interact_root.size
	if not _interact_has_anchor:
		_interact_root.position = Vector2((vp.x - sz.x) * 0.5, vp.y - sz.y - 44.0)
		_interact_root.visible = true
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(_interact_world_anchor):
		_interact_root.visible = false
		return
	var sp := cam.unproject_position(_interact_world_anchor)
	if player != null and not cam.is_position_behind(player.global_position):
		var pp := cam.unproject_position(player.global_position)
		if pp.x > sp.x + 22.0:
			_interact_side_sign = -1.0
		elif pp.x < sp.x - 22.0:
			_interact_side_sign = 1.0
	var right_p := _interact_world_anchor + cam.global_basis.x * _interact_side_offset_m
	var left_p := _interact_world_anchor - cam.global_basis.x * _interact_side_offset_m
	var right_x := cam.unproject_position(right_p).x if not cam.is_position_behind(right_p) else (sp.x + 64.0)
	var left_x := cam.unproject_position(left_p).x if not cam.is_position_behind(left_p) else (sp.x - 64.0)
	var place_right := _interact_side_sign > 0.0
	var tx := right_x if place_right else (left_x - sz.x)
	if place_right and tx + sz.x > vp.x - 16.0:
		tx = left_x - sz.x
	elif not place_right and tx < 16.0:
		tx = right_x
	var ty := sp.y - sz.y * 0.5 + sin(_interact_anim_t * 2.2) * 1.5
	_interact_root.position = Vector2(
		clampf(tx, 16.0, maxf(16.0, vp.x - sz.x - 16.0)),
		clampf(ty, 16.0, maxf(16.0, vp.y - sz.y - 16.0))
	)
	_interact_root.visible = true

func _make_style(bg: Color, border: Color, bw: int = 1, radius: int = 6, pad_x: int = 10, pad_y: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _make_bar_fill(col: Color, radius: int = 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	return sb

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 1. 左上角：纯图形圆形正脸头像 + 唐横刀刀刃气血条 + 凡人上锁灵力短锋（无文字）
	_status_blade_rect = ColorRect.new()
	_status_blade_rect.name = "HeroBladeStatusHUD"
	_status_blade_rect.position = Vector2(22, 16)
	_status_blade_rect.size = BLADE_HUD_DISPLAY_SIZE
	_status_blade_rect.color = Color.WHITE
	_status_blade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_blade_mat = ShaderMaterial.new()
	_status_blade_mat.shader = load("res://shaders/hero_blade_hud.gdshader")
	_status_blade_mat.set_shader_parameter("widget_size", BLADE_HUD_DESIGN_SIZE)
	_status_blade_rect.material = _status_blade_mat
	_root.add_child(_status_blade_rect)
	_refresh_portrait_for_player()
	_push_blade_hud_uniforms()

	# 2. 底部居中：隐藏基础普攻/闪避提示槽，仅在后续秘籍带主动技时自动显现槽位
	var bottom_wrap := VBoxContainer.new()
	bottom_wrap.anchor_left = 0.5
	bottom_wrap.anchor_right = 0.5
	bottom_wrap.anchor_top = 1.0
	bottom_wrap.anchor_bottom = 1.0
	bottom_wrap.offset_left = -290
	bottom_wrap.offset_right = 290
	bottom_wrap.offset_top = -96
	bottom_wrap.offset_bottom = -14
	bottom_wrap.alignment = BoxContainer.ALIGNMENT_END
	bottom_wrap.add_theme_constant_override("separation", 5)
	bottom_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom_wrap)

	var slot_row := HBoxContainer.new()
	slot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	slot_row.add_theme_constant_override("separation", 10)
	slot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_wrap.add_child(slot_row)

	var defaults: Array = [
		["左键 / J", "拳脚三连", ""],
		["Shift", "闪避", ""],
		["K", "", ""],
		["Q", "", ""],
	]
	_slot_panels.clear()
	_slot_title_lbls.clear()
	_slot_sub_lbls.clear()
	for i in range(defaults.size()):
		var spec: Array = defaults[i]
		var sp := PanelContainer.new()
		sp.custom_minimum_size = Vector2(132, 52)
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sp.visible = false
		sp.add_theme_stylebox_override("panel", _make_style(INK_BG, Color(0.46, 0.42, 0.31, 0.85), 1, 6, 9, 5))
		slot_row.add_child(sp)

		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 2)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sp.add_child(vb)

		var top_line := HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(top_line)

		var key_l := Label.new()
		key_l.text = "[%s]" % String(spec[0])
		key_l.add_theme_font_size_override("font_size", 12)
		key_l.add_theme_color_override("font_color", GOLD)
		top_line.add_child(key_l)

		var sub_l := Label.new()
		sub_l.text = String(spec[2])
		sub_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sub_l.add_theme_font_size_override("font_size", 12)
		sub_l.add_theme_color_override("font_color", Color(0.84, 0.88, 0.84))
		top_line.add_child(sub_l)

		var title_l := Label.new()
		title_l.text = String(spec[1])
		title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_l.add_theme_font_size_override("font_size", 14)
		title_l.add_theme_color_override("font_color", PAPER)
		vb.add_child(title_l)

		_slot_panels.append(sp)
		_slot_title_lbls.append(title_l)
		_slot_sub_lbls.append(sub_l)

	_hall_hint_lbl = Label.new()
	_hall_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hall_hint_lbl.text = ""
	_hall_hint_lbl.visible = false
	_hall_hint_lbl.add_theme_font_size_override("font_size", 13)
	_hall_hint_lbl.add_theme_color_override("font_color", Color(0.92, 0.90, 0.80, 0.88))
	_hall_hint_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.07, 0.92))
	_hall_hint_lbl.add_theme_constant_override("outline_size", 4)
	bottom_wrap.add_child(_hall_hint_lbl)

	# 3.5 交互物旁液态玻璃提示胶囊（靠近龙碑 / 演武堂出入口 / 演武武傀时贴旁显现）
	_interact_root = Control.new()
	_interact_root.name = "LiquidGlassInteractPrompt"
	_interact_root.visible = false
	_interact_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_interact_root)

	_interact_glass = ColorRect.new()
	_interact_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_interact_glass.offset_left = -8
	_interact_glass.offset_top = -8
	_interact_glass.offset_right = 8
	_interact_glass.offset_bottom = 8
	_interact_glass.color = Color.WHITE
	_interact_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_glass_mat = ShaderMaterial.new()
	_interact_glass_mat.shader = load("res://shaders/liquid_glass_pill.gdshader")
	_interact_glass.material = _interact_glass_mat
	_interact_root.add_child(_interact_glass)

	_interact_content = MarginContainer.new()
	_interact_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	_interact_content.add_theme_constant_override("margin_left", 9)
	_interact_content.add_theme_constant_override("margin_right", 14)
	_interact_content.add_theme_constant_override("margin_top", 6)
	_interact_content.add_theme_constant_override("margin_bottom", 6)
	_interact_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_root.add_child(_interact_content)

	var i_row := HBoxContainer.new()
	i_row.alignment = BoxContainer.ALIGNMENT_CENTER
	i_row.add_theme_constant_override("separation", 8)
	i_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_content.add_child(i_row)

	var key_badge := PanelContainer.new()
	key_badge.custom_minimum_size = Vector2(24, 24)
	key_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_badge.add_theme_stylebox_override("panel", _make_style(
		Color(1.0, 1.0, 1.0, 0.22),
		Color(1.0, 0.98, 0.92, 0.78),
		1, 12, 6, 1
	))
	i_row.add_child(key_badge)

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

	_interact_lbl = Label.new()
	_interact_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_interact_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_interact_lbl.add_theme_font_size_override("font_size", 15)
	_interact_lbl.add_theme_color_override("font_color", Color(0.99, 0.98, 0.95))
	_interact_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.07, 0.09, 0.55))
	_interact_lbl.add_theme_constant_override("outline_size", 2)
	_interact_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	_interact_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_interact_lbl.add_theme_constant_override("shadow_offset_y", 1)
	i_row.add_child(_interact_lbl)

	# 4. 顶部轻提示横幅
	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.offset_left = -220
	_toast_panel.offset_right = 220
	_toast_panel.offset_top = 24
	_toast_panel.offset_bottom = 66
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", _make_style(Color(0.09, 0.12, 0.13, 0.92), GOLD, 2, 7, 14, 7))
	_root.add_child(_toast_panel)

	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 16)
	_toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76))
	_toast_panel.add_child(_toast_lbl)

func _push_blade_hud_uniforms() -> void:
	if _status_blade_mat == null:
		return
	_status_blade_mat.set_shader_parameter("hp_ratio", _hp_ratio)
	_status_blade_mat.set_shader_parameter("hp_trail", _hp_trail_ratio)
	_status_blade_mat.set_shader_parameter("qi_ratio", _qi_ratio)
	_status_blade_mat.set_shader_parameter("qi_unlocked", 1.0 if _qi_unlocked else 0.0)
	_status_blade_mat.set_shader_parameter("hit_flash", _hit_flash)
	_status_blade_mat.set_shader_parameter("anim_time", _hud_anim_t)

func _on_realm_changed(_realm: String, unlocked_qi: bool) -> void:
	_qi_unlocked = unlocked_qi
	if not _qi_unlocked:
		_qi_ratio = 0.0
	_push_blade_hud_uniforms()

func _on_vitals_changed(cur_hp: int, cap_hp: int, cur_qi: float, cap_qi: float) -> void:
	var next_hp := clampf(float(cur_hp) / maxf(1.0, float(cap_hp)), 0.0, 1.0)
	if _last_hp >= 0 and cur_hp < _last_hp:
		_hit_flash = 1.0
		_hp_trail_delay = 0.28
	if _last_hp < 0 or next_hp > _hp_trail_ratio:
		_hp_trail_ratio = next_hp
	_hp_ratio = next_hp
	_last_hp = cur_hp
	_qi_unlocked = player != null and player.combat_profile != null and player.combat_profile.has_qi()
	_qi_ratio = clampf(cur_qi / maxf(1.0, cap_qi), 0.0, 1.0) if (_qi_unlocked and cap_qi > 0.0) else 0.0
	_push_blade_hud_uniforms()

func _on_style_changed(style: MartialStyle) -> void:
	if style == null or _slot_panels.size() < 4:
		return
	_slot_title_lbls[0].text = "拳脚三连" if style.style_id == &"basic_fists" else "普攻连招"
	_slot_panels[2].visible = (style.skill_1 != null)
	if style.skill_1 != null:
		_slot_title_lbls[2].text = style.skill_1.display_name
	_slot_panels[3].visible = (style.skill_2 != null)
	if style.skill_2 != null:
		_slot_title_lbls[3].text = style.skill_2.display_name

func _process(delta: float) -> void:
	if _root == null:
		return
	var hide_hud := player == null or player.ui_input_blocked
	_root.visible = not hide_hud
	if hide_hud:
		return

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
		elif _toast_timer < 0.45:
			_toast_panel.modulate.a = clampf(_toast_timer / 0.45, 0.0, 1.0)

	if _interact_active:
		_update_interact_prompt_position(delta)

	_hud_anim_t += delta
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 3.2)
	if _hp_trail_ratio > _hp_ratio:
		if _hp_trail_delay > 0.0:
			_hp_trail_delay = maxf(0.0, _hp_trail_delay - delta)
		else:
			_hp_trail_ratio = move_toward(_hp_trail_ratio, _hp_ratio, delta * 0.55)
	_push_blade_hud_uniforms()

	if player.active_style == null or _slot_panels.size() < 4:
		return

	var style := player.active_style
	var qi := player.combat_profile.qi if player.combat_profile != null else 0.0

	# 槽位 0：左键 / J 拳脚三连
	if player.current_move != null and style.combo_moves.has(player.current_move):
		_slot_title_lbls[0].text = player.current_move.display_name
		_slot_panels[0].modulate = Color(1.08, 1.04, 0.92, 1.0)
	else:
		_slot_title_lbls[0].text = "拳脚三连" if style.style_id == &"basic_fists" else "普攻连招"
		_slot_panels[0].modulate = Color(0.62, 0.66, 0.68, 0.72) if player.is_flying else Color.WHITE

	# 槽位 1：Shift 闪避
	if player.dodge_cooldown > 0.0:
		_slot_sub_lbls[1].text = "%.1fs" % player.dodge_cooldown
		_slot_panels[1].modulate = Color(0.58, 0.62, 0.66, 0.78)
	else:
		_slot_sub_lbls[1].text = ""
		_slot_panels[1].modulate = Color(0.62, 0.66, 0.68, 0.72) if player.is_flying else Color.WHITE

	# 槽位 2/3：仅当后续装备的秘籍自带主动技时显示
	if style.skill_1 != null:
		_refresh_skill_slot(2, style.skill_1, player.skill1_cooldown, qi, player.is_flying)
	if style.skill_2 != null:
		_refresh_skill_slot(3, style.skill_2, player.skill2_cooldown, qi, player.is_flying)

func _refresh_skill_slot(idx: int, mv: SkillMove, cd: float, cur_qi: float, flying: bool) -> void:
	if mv == null:
		return
	if cd > 0.0:
		_slot_sub_lbls[idx].text = "%.1fs" % cd
		_slot_panels[idx].modulate = Color(0.55, 0.58, 0.62, 0.78)
	elif mv.qi_cost > 0.0 and cur_qi < mv.qi_cost:
		_slot_sub_lbls[idx].text = "%d灵" % int(mv.qi_cost)
		_slot_panels[idx].modulate = Color(0.64, 0.68, 0.76, 0.78)
	else:
		_slot_sub_lbls[idx].text = ("%d灵" % int(mv.qi_cost)) if mv.qi_cost > 0.0 else ""
		_slot_panels[idx].modulate = Color(0.62, 0.66, 0.68, 0.72) if flying else Color.WHITE
