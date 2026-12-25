extends RefCounted
class_name CombatHitEvent

## 统一受击事件载荷（本地演武堂与未来多人 PvP 服务端权威校验共用此结构）
var attacker: Node = null
var attacker_team: StringName = &"player"
var style_id: StringName = &"basic_fists"
var move_id: StringName = &""
var move_name: String = ""
var damage: int = 10
var is_crit: bool = false
var is_heavy: bool = false
var knockback_vel: Vector3 = Vector3.ZERO
var hit_stun_sec: float = 0.22
var hit_stop_sec: float = 0.035
var shake_trauma: float = 0.16
var hit_point: Vector3 = Vector3.ZERO
var hit_direction: Vector3 = Vector3.FORWARD

static func from_move(
	src_attacker: Node,
	src_team: StringName,
	src_style_id: StringName,
	move: SkillMove,
	dir_xz: Vector3,
	world_hit_pos: Vector3,
	crit: bool = false
) -> CombatHitEvent:
	var ev := CombatHitEvent.new()
	ev.attacker = src_attacker
	ev.attacker_team = src_team
	ev.style_id = src_style_id
	ev.move_id = move.move_id
	ev.move_name = move.display_name
	ev.is_crit = crit
	ev.damage = int(round(float(move.damage) * (1.45 if crit else 1.0)))
	ev.is_heavy = move.is_heavy or crit
	var flat_dir := Vector3(dir_xz.x, 0.0, dir_xz.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3.FORWARD
	else:
		flat_dir = flat_dir.normalized()
	ev.hit_direction = flat_dir
	ev.knockback_vel = flat_dir * move.knockback_force
	ev.hit_stun_sec = move.hit_stun_sec
	ev.hit_stop_sec = move.hit_stop_sec
	ev.shake_trauma = move.shake_trauma
	ev.hit_point = world_hit_pos
	return ev
