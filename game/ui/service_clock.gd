extends RefCounted
## 保留开窗、练武、升级的演出时点。出字与翻页按未翻译的原文页计算。
const TextSpeed = preload("res://game/ui/text_speed.gd")
static var db: Dictionary = preload("res://data/world/services.json").data
var start := 0
var _wait_until := 0
var _effects: Array = []
var _effect := 0


func select(key: String):
	var page: Dictionary = db.clocks[key]
	start = int(page.ink[0])
	# 两段练武声要演完才能翻页。普通问话和升级明细在末字出现后立即可操作。
	_wait_until = int(page.ready) if key in ["9a", "9ab"] else 0
	_effects = page.fx
	_effect = 0


func result(first: bool):
	start = 16 if first else 23
	_wait_until = 0
	_effects = []
	_effect = 0


func tick(t: int, host, box, instant := false) -> bool:
	while _effect < _effects.size() and int(_effects[_effect][0]) <= t:
		var sound := int(_effects[_effect][1])
		if sound == 0x17:
			host.bgm.training_level()
		elif sound != 0x29:
			host.sfx.play(sound)
		_effect += 1
	if t < start:
		return false
	if not box.complete:
		var line: String = box.source_line
		var count := line.length() if instant else TextSpeed.at_frame(line, t - start + 1)
		box.print_to(count, null if instant else host.sfx)
	return box.complete and t >= _wait_until
