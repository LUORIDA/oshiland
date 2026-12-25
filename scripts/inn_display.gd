@tool
extends "res://scripts/shop_display.gd"

func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	# 导出的形态键动画只有酒旗使用，保留旗杆静止。
	for player: AnimationPlayer in $Flagstand/WineFlag.find_children("*", "AnimationPlayer", true, false):
		for clip in player.get_animation_list():
			if clip != "RESET":
				player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
				player.play(clip)
				return
