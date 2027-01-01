extends RefCounted
## 四个方向分别占一位，组合键按原卡的优先级取一个方向。
const RIGHT := 1
const LEFT := 2
const DOWN := 4
const UP := 8
const DIRECTIONS := [-1, 1, 3, -1, 2, 2, 2, -1, 0, 0, 0, -1, -1, -1, -1, -1]


static func direction(held_buttons: int) -> int:
	return DIRECTIONS[held_buttons & 15]


const NTSC_FRAMES_PER_SECOND: float = 60.0


static func pixels_per_frame(original_movement_flags: int) -> int:
	# $F3A9 / $E660 根据步幅标志选择每帧移动 1 或 2 像素。
	return 2 if (original_movement_flags & 2) != 0 else 1


static func begin_walking_step(gait_counter: int) -> int:
	return gait_counter & 0x80


static func gait_frame(gait_counter: int) -> int:
	return (gait_counter >> 7) & 1


static func advance_gait(
	gait_counter: int, moving: bool, original_movement_flags: int = 2, frozen: bool = false
) -> int:
	if frozen:
		return gait_counter
	# 站立时计数加 1，移动时再加 1 或 3。第 7 位选取左右脚。
	var count: int = (
		(gait_counter & 0x1F) + ((4 if (original_movement_flags & 2) != 0 else 2) if moving else 1)
	)
	return (gait_counter ^ 0x80) & 0x80 if count >= 0x20 else (gait_counter & 0x80) | count


var _previous_field_delta := 0.0


func motion_delta(delta: float) -> float:
	# 切回地图的耗时可能在下一帧才上报。丢弃突发卡顿，持续低帧率仍按实际时间走。
	var previous := _previous_field_delta
	_previous_field_delta = minf(delta, 1.0 / 15.0)
	if previous == 0.0:
		return minf(delta, 1.0 / 60.0)
	var normal := maxf(previous, 1.0 / 60.0)
	return normal if delta > normal * 2.0 else _previous_field_delta
