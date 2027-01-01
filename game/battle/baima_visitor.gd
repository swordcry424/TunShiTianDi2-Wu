extends RefCounted
## 白马坡取胜后的加战。访客只参与本场演出，不写入武将表、图鉴和战利品。
const Rift = preload("res://game/story/time_rift.gd")
const FIRST := [6, 1, 13]  # 水途、炼火、落石
const NEXT := [10, 5, 15]  # 水龙、火神、激石


static func begin(f) -> bool:
	var guest := 32 if f.s.members.has("32") else 33
	# 只向本次取胜时健在的客将施计，不复活阵亡者，也不换成其他目标。
	if not f.s.members.has(str(guest)) or not f.army.standing(guest):
		return false
	f.start(false, true)
	f.rush = false
	f.stopping_rush = false
	var b = f.fight
	b.start(f.army, 8, 0)
	var index: int = b.sides[0].find_custom(func(u): return u.id == guest)
	if index < 0:
		# 兼容客将被旧档留在出战席外的情况。仅在本场把他放到末席。
		index = mini(4, b.sides[0].size())
		b.sides[0].resize(index + 1)
		b.sides[0][index] = b.unit(guest, 0, index)
	var target: Dictionary = b.sides[0][index]
	var visitor := {
		"id": Rift.LIN,
		"side": 1,
		"slot": 0,
		"title": "神秘人",
		"battle_label": "神秘人",
		"hp": 9999,
		"max_hp": 9999,
		"iq": 255,
		"status": {},
		"guard": false,
	}
	b.sides[1] = [visitor]
	b.ended = ""
	b.done = true
	var stage = f.ui.battlefield
	stage.present(f.host, stage.scene_for(f.host.maps[f.host.index], b))
	f.host.bgm.enter_battle(f.ui.siege.track())
	var line := "神秘人：%s，且慢！" % target.title
	f.go(
		"battle_text",
		"",
		[],
		func(): _strike(f, target),
		{"lines": [{"actor": visitor, "line": line}], "event": "baima_visitor"}
	)
	f.next_battle_text()
	return true


static func _strike(f, target: Dictionary) -> void:
	f.pages.clear()
	f.hit_pause = 0.
	f.go("play", "", [], Callable(), {"baima_target": target, "casts": 0})
	f.play_action()


static func cast_next(f) -> void:
	var b = f.fight
	var extra: Dictionary = f.current.extra
	var target: Dictionary = extra.baima_target
	var turn: int = extra.casts
	var spell: int = FIRST[turn] if turn < FIRST.size() else NEXT[turn % NEXT.size()]
	extra.casts += 1
	b._clear_action()
	b.actor = b.sides[1][0]
	# 单体命中，沿用计策的兵力扣减、动画、字样和音效。只在目标倒下后结束。
	b.message = b.magic(b.actor, target, spell, true)
	if not b.fielded(target):
		b.ended = "baima"


static func withdraw(f) -> void:
	var name: String = f.current.extra.baima_target.title
	f.battle_text_line("%s中了神秘人的计策，　力战身亡。　刘备收兵，退回冀州。" % name, f.end_combat)
