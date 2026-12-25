extends Resource
class_name SkillMove

## 单个武学招式配置（Resource 数据驱动，后续新增剑法/刀法/拳法秘籍可直接做 .tres）
enum HitShape { SECTOR, LINE, CIRCLE }
enum VfxKind { FIST_JAB, FIST_HOOK, FIST_HEAVY, FIST_DASH, FIST_BURST, SWORD_SLASH }

@export var move_id: StringName = &"fist_jab"
@export var display_name: String = "左直拳"
@export var hit_shape: HitShape = HitShape.SECTOR
@export var vfx_kind: VfxKind = VfxKind.FIST_JAB

@export var damage: int = 12
@export var qi_cost: float = 0.0
@export var qi_gain_on_hit: float = 10.0
@export var cooldown: float = 0.0

@export var hit_range: float = 2.05
@export var arc_deg: float = 110.0
@export var line_width: float = 1.35

@export var startup_sec: float = 0.06
@export var active_sec: float = 0.08
@export var recovery_sec: float = 0.16
@export var combo_cancel_sec: float = 0.15

@export var lunge_speed: float = 3.2
@export var knockback_force: float = 3.0
@export var hit_stun_sec: float = 0.22
@export var hit_stop_sec: float = 0.032
@export var shake_trauma: float = 0.15
@export var is_heavy: bool = false
@export var anim_tag: StringName = &"punch_1"

func total_duration() -> float:
	return startup_sec + active_sec + recovery_sec
