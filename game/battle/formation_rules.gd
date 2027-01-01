extends RefCounted
## 日版 $28:97AB。每阵 20 字节，两方各五个普通站位，后十项为出列站位。
static var data: Dictionary = preload("res://data/battle/jp_formations.json").data.duplicate(true)

static var retreats := PackedInt32Array(data.retreat)


static func origin(form: int, slot: int, advanced := false) -> int:
	return int(data.positions[form][slot + (10 if advanced else 0)])


# $28:9721 每个活动武将沿自己的一行移动。已到位的不会跟着远处的武将变速。
static func shift(start: int, dest: int, frames: int) -> int:
	var reach := 2 * maxi(0, frames)
	return clampi(dest, start - reach, start + reach)


static func position(old: int, now: int, actor: int, slot: int, frames: int) -> int:
	return shift(origin(old, slot, actor == slot), origin(now, slot), frames)


static func duration(old: int, now: int, actor: int) -> int:
	var steps := 0
	for slot in 5:
		steps = maxi(steps, absi(origin(old, slot, actor == slot) - origin(now, slot)) / 2)
	return steps


# 日版 $B551 的地图号是 $47，非地图分类。一个地图号可分成多个本地分区。
static func allows_exit(source: int) -> bool:
	return source in retreats


# 预览和实际排队都只取阵形自身的站位修正。
static func turn_speed(rules: Dictionary, form: int, slot: int, base: int) -> int:
	var delta: int = rules.speed[form * 5 + slot]
	return clampi(base + (-delta if delta >= 128 else delta), 0, 255)
