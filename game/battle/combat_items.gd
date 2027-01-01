extends RefCounted
## 日版 $38:A26A 道具入口、$3C:9948 选人方式及 $38:A5CE 的兵法书三张表。
## jp_items.json 每项依次为 [计策号, 目标槽及全体标志]。
static var data: Dictionary = preload("res://data/battle/jp_items.json").data

const CROSSBOW := 0x3f
const MANUAL := 0x69
const RAIN_BOOK := 0x6a
const SECRET_BOOK := 0x71
const STRATAGEM_BAG := 0x77
const STORY_ITEMS := [RAIN_BOOK, SECRET_BOOK, STRATAGEM_BAG]


static func is_cast(k: int) -> bool:
	return data.casts.has(str(k))


static func route(k: int, roll: int) -> Vector2i:
	var rows: Array = data.casts[str(k)]
	var row: Array = rows[roll & 7 if k == MANUAL else 0]
	return Vector2i(int(row[0]), int(row[1]))


# -1 不允许，0 不选人，1 选我方，128 选敌方。两本剧情书另查战役和使用者。
static func target(k: int) -> int:
	if is_cast(k) or k in [0x5e, 0x5f, 0x60, 0x61]:
		return 0
	return int(data.targets.get(str(k), -1))


static func amount(k: int) -> int:
	return int(data.heal[str(k)])


static func consume(k: int, rng: RandomNumberGenerator) -> bool:
	if k == CROSSBOW:
		return false
	var period := int(data.uses.get(str(k), 1))
	return period == 1 or rng.randi() % period == 0


static func begin(b, u: Dictionary, item: int, roll: int) -> String:
	var move := route(item, roll)
	var side := int((move.y & 127) >= 5)
	var group: bool = bool(move.y & 128)
	var targets: Array = b.live(side)
	if targets.is_empty():
		return "没有可选的目标"
	# 只抽一次计策。全体路由与普通施计共用命中、策返和同步演出。
	var target: Dictionary = {"side": side, "all": true} if group else targets[0]
	var result: String = b.magic(u, target, move.x, false, false, true)
	# $9D 仅连弩置位。沿用 5 号计策的判定与伤害，但跳过报计名和火焰。
	if item == CROSSBOW:
		b.cue = 0
		var label: String = u.title + "使用了" + b.army.item(item).name
		result = label + result.substr(result.find("　"))
	elif move.x == 47:
		b.cue = 0
	b.playback.spell(b, move.x, item)
	return result
