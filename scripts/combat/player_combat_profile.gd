extends Resource
class_name PlayerCombatProfile

## 主角战斗档案：开局为「凡人」（无灵力、无仙法秘籍，仅凭基础拳脚与闪避）；预留踏入仙途与灵宠回合制扩展位
enum BattleMode { EXPLORE, REALTIME_COMBAT, PET_TURN_BATTLE }

@export var realm_name: String = "凡人"
@export var is_cultivator: bool = false

@export var max_hp: int = 100
@export var hp: int = 100
@export var max_qi: float = 0.0
@export var qi: float = 0.0
@export var qi_passive_regen: float = 0.0

## 已习得秘籍列表：初始仅有基础拳脚
@export var learned_style_ids: Array[StringName] = [&"basic_fists"]
@export var equipped_style_id: StringName = &"basic_fists"

## 预留：战斗模式与灵宠列表（灵宠回合制对战后续直接挂接此处）
@export var battle_mode: BattleMode = BattleMode.EXPLORE
@export var spirit_pets: Array[Resource] = []

signal vitals_changed(cur_hp: int, cap_hp: int, cur_qi: float, cap_qi: float)
signal style_changed(new_style: MartialStyle)
signal style_learned(style_id: StringName)
signal realm_changed(new_realm: String, unlocked_qi: bool)

func has_qi() -> bool:
	return is_cultivator and max_qi > 0.0

## 后续触发「引气入体」踏入修仙之路时调用此接口即可解锁灵力体系
func awaken_cultivation(new_realm: String = "炼气一层", cap_qi: float = 100.0, regen: float = 2.5) -> void:
	is_cultivator = true
	realm_name = new_realm
	max_qi = maxf(1.0, cap_qi)
	qi = max_qi
	qi_passive_regen = maxf(0.0, regen)
	realm_changed.emit(realm_name, has_qi())
	vitals_changed.emit(hp, max_hp, qi, max_qi)

func get_equipped_style() -> MartialStyle:
	if not learned_style_ids.has(equipped_style_id):
		equipped_style_id = &"basic_fists"
	return MartialStyle.get_style(equipped_style_id)

func has_learned_style(id: StringName) -> bool:
	return learned_style_ids.has(id)

## 未来获得秘籍后调用此接口即可学会新流派
func learn_style(id: StringName, auto_equip: bool = false) -> bool:
	if id == &"":
		return false
	var added := false
	if not learned_style_ids.has(id):
		learned_style_ids.append(id)
		added = true
		style_learned.emit(id)
	if auto_equip:
		equip_style(id)
	return added

func equip_style(id: StringName) -> bool:
	if not learned_style_ids.has(id):
		return false
	if equipped_style_id == id:
		return true
	equipped_style_id = id
	style_changed.emit(get_equipped_style())
	return true

func spend_qi(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if not has_qi() or qi < amount - 0.001:
		return false
	qi = maxf(0.0, qi - amount)
	vitals_changed.emit(hp, max_hp, qi, max_qi)
	return true

func add_qi(amount: float) -> void:
	if not has_qi() or amount <= 0.0:
		return
	var next_qi := minf(max_qi, qi + amount)
	if not is_equal_approx(next_qi, qi):
		qi = next_qi
		vitals_changed.emit(hp, max_hp, qi, max_qi)

func apply_damage(amount: int) -> int:
	var dmg := maxi(0, amount)
	if dmg == 0:
		return 0
	hp = maxi(0, hp - dmg)
	vitals_changed.emit(hp, max_hp, qi, max_qi)
	return dmg

func restore_full(qi_fill: float = -1.0) -> void:
	hp = max_hp
	if has_qi():
		qi = max_qi if qi_fill < 0.0 else clampf(qi_fill, 0.0, max_qi)
	else:
		qi = 0.0
	vitals_changed.emit(hp, max_hp, qi, max_qi)
