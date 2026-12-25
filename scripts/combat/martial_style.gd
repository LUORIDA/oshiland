extends Resource
class_name MartialStyle

## 一套完整武学/秘籍流派（开局为凡人，仅有基础徒手拳脚，无任何主动绝技/灵力招式；后续秘籍由策划接入）
enum WeaponVisual { NONE, FLYING_SWORD, BLADE, SPEAR }

@export var style_id: StringName = &"basic_fists"
@export var display_name: String = "基础拳脚"
@export var description: String = "凡人最朴素的徒手拳脚，全凭身法与出拳节奏周旋。"
@export var weapon_visual: WeaponVisual = WeaponVisual.NONE
## 预留后续不同武器的角色贴图动作前缀（空字符串表示复用徒手动作）
@export var anim_prefix: String = ""

@export var combo_moves: Array[SkillMove] = []
## 预留秘籍主动招式槽位（开局凡人均为 null，习得秘籍后才会激活）
@export var skill_1: SkillMove = null
@export var skill_2: SkillMove = null

static var _builtin_cache: Dictionary = {}

static func get_style(id: StringName) -> MartialStyle:
	if _builtin_cache.has(id):
		return _builtin_cache[id] as MartialStyle
	if id == &"basic_fists":
		var s := create_basic_fists()
		_builtin_cache[id] = s
		return s
	# 预留自定义秘籍资源目录：res://assets/data/martial_styles/<id>.tres
	var tres_path := "res://assets/data/martial_styles/%s.tres" % String(id)
	if ResourceLoader.exists(tres_path):
		var loaded := load(tres_path) as MartialStyle
		if loaded != null:
			_builtin_cache[id] = loaded
			return loaded
	return get_style(&"basic_fists")

static func register_runtime_style(style: MartialStyle) -> void:
	if style != null and style.style_id != &"":
		_builtin_cache[style.style_id] = style

static func create_basic_fists() -> MartialStyle:
	var style := MartialStyle.new()
	style.style_id = &"basic_fists"
	style.display_name = "基础拳脚"
	style.description = "凡人徒手搏击：三连挥拳，朴实直接，不带半点灵气。"
	style.weapon_visual = WeaponVisual.NONE
	style.anim_prefix = ""

	# 普攻一：左直拳
	var m1 := SkillMove.new()
	m1.move_id = &"fist_jab"
	m1.display_name = "左直拳"
	m1.hit_shape = SkillMove.HitShape.SECTOR
	m1.vfx_kind = SkillMove.VfxKind.FIST_JAB
	m1.damage = 10
	m1.qi_cost = 0.0
	m1.qi_gain_on_hit = 0.0
	m1.hit_range = 2.00
	m1.arc_deg = 108.0
	m1.startup_sec = 0.055
	m1.active_sec = 0.085
	m1.recovery_sec = 0.165
	m1.combo_cancel_sec = 0.145
	m1.lunge_speed = 3.0
	m1.knockback_force = 2.6
	m1.hit_stun_sec = 0.22
	m1.hit_stop_sec = 0.032
	m1.shake_trauma = 0.14
	m1.is_heavy = false
	m1.anim_tag = &"punch_1"

	# 普攻二：右勾拳
	var m2 := SkillMove.new()
	m2.move_id = &"fist_hook"
	m2.display_name = "右勾拳"
	m2.hit_shape = SkillMove.HitShape.SECTOR
	m2.vfx_kind = SkillMove.VfxKind.FIST_HOOK
	m2.damage = 14
	m2.qi_cost = 0.0
	m2.qi_gain_on_hit = 0.0
	m2.hit_range = 2.12
	m2.arc_deg = 124.0
	m2.startup_sec = 0.065
	m2.active_sec = 0.090
	m2.recovery_sec = 0.180
	m2.combo_cancel_sec = 0.160
	m2.lunge_speed = 3.6
	m2.knockback_force = 3.6
	m2.hit_stun_sec = 0.26
	m2.hit_stop_sec = 0.044
	m2.shake_trauma = 0.20
	m2.is_heavy = false
	m2.anim_tag = &"punch_2"

	# 普攻三：重拳
	var m3 := SkillMove.new()
	m3.move_id = &"fist_heavy"
	m3.display_name = "重拳"
	m3.hit_shape = SkillMove.HitShape.SECTOR
	m3.vfx_kind = SkillMove.VfxKind.FIST_HEAVY
	m3.damage = 24
	m3.qi_cost = 0.0
	m3.qi_gain_on_hit = 0.0
	m3.hit_range = 2.38
	m3.arc_deg = 132.0
	m3.startup_sec = 0.105
	m3.active_sec = 0.105
	m3.recovery_sec = 0.250
	m3.combo_cancel_sec = 0.42
	m3.lunge_speed = 5.0
	m3.knockback_force = 7.2
	m3.hit_stun_sec = 0.40
	m3.hit_stop_sec = 0.068
	m3.shake_trauma = 0.38
	m3.is_heavy = true
	m3.anim_tag = &"punch_3"

	style.combo_moves = [m1, m2, m3]
	style.skill_1 = null
	style.skill_2 = null
	return style
