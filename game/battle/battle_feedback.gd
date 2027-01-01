extends RefCounted
## 一个行动内的显示记录。结算已经完成，只在战报抵达前读取旧状态。
const Stratagems = preload("res://game/battle/stratagems.gd")
const CRITICAL := ["", "会心一击 I", "会心一击 II", "会心一击 III", "会心一击 IV", "无双一击"]
const UNIT_TAGS := [36, 37, 38, 39, 41, 46, 54, 55, 58, 60]
const TEAM_TAGS := [31, 32, 33, 50, 42, 40, 53, 57]
const LABELS := {
	31: "减策", 32: "免击", 33: "免策", 34: "解策", 36: "疑心", 37: "离间",
	38: "叛离", 39: "缚杀", 41: "嘲骂", 42: "伪退", 44: "心乱", 46: "策返",
	48: "解阵", 50: "烟遁", 40: "排击", 45: "智复", 53: "减击",
	54: "伏兵", 55: "倍击", 57: "截粮", 58: "反击", 60: "定心", 61: "破甲"
}
const NOTICE_TICKS := 40
var before := {}
var team_before := {}
var recovery_at := -1
var armor_slots := 0
var reflect_slots := 0
var reflect_at := -1
var blocked := ""
var notices: Array[Notice] = []


class Notice:
	var slots: int
	var start: int
	var length: int
	var label: String

	func covers(slot: int, tick: int) -> bool:
		return bool(slots & (1 << slot)) and tick >= start and tick < start + length

	func progress(tick: int) -> float:
		return float(tick - start) / maxi(1, length - 1)


func clear():
	before.clear()
	team_before.clear()
	recovery_at = -1
	armor_slots = 0
	reflect_slots = 0
	reflect_at = -1
	blocked = ""
	notices.clear()


static func bit(unit: Dictionary) -> int:
	return 1 << (unit.side * 5 + unit.slot)


func remember(unit: Dictionary):
	var key: int = unit.side * 5 + unit.slot
	if not before.has(key):
		before[key] = unit.status.duplicate()


func remember_team(side: int, buffs: Dictionary):
	if not team_before.has(side):
		team_before[side] = buffs.duplicate()


func reflect(unit: Dictionary):
	remember(unit)
	reflect_slots |= bit(unit)


func shown(unit: Dictionary, slot: int, tick: int, changed: int) -> Dictionary:
	if tick >= 0 and before.has(slot):
		var at := recovery_at if recovery_at >= 0 else changed
		if reflect_slots & (1 << slot):
			at = reflect_at
		if tick < at or unit.hp == 0:
			return before[slot]
	return unit.status


# 回合末才到期，施计这一轮也算在内。战场和调查共用读数。
static func unit_label(status: Dictionary, key: int, round_no: int, brief := false) -> String:
	var label: String = LABELS[key]
	if key in Stratagems.TIMED_UNIT:
		var rounds: int = status[key] - round_no + 1
		label += (" %d" if brief else "%d轮") % rounds
	return label


# 控制叠加时使用与 Stratagems.control 相同的优先级；策返、嘲骂独立显示。
static func control_pose(status: Dictionary) -> int:
	for key in [38, 37, 39, 36]:
		if status.has(key):
			return key
	return 0


func army_active(b, side: int, key: int, tick: int) -> bool:
	# 伪退记录在施计方，失去城防的是对面。
	var source := 1 - side if key == 42 else side
	if tick >= 0:
		if team_before.has(source) and tick < b.playback.change_at:
			return team_before[source].has(key)
		for expiry in b.playback.lapses:
			if expiry[1] == source and expiry[2] == key and tick < expiry[0]:
				return true
	return b.buffs[source].has(key)


func add(slots: int, tick: int, label: String, length := NOTICE_TICKS):
	if not slots or label.is_empty():
		return
	var event := Notice.new()
	event.slots = slots
	event.start = tick
	event.length = length
	event.label = label
	notices.append(event)


func applied(b, key: int, tick: int):
	if key == 61:
		add(armor_slots, tick, LABELS[key])
		return
	if not LABELS.has(key):
		return
	var unit: Dictionary = b.spell_target if key in UNIT_TAGS or key in [44, 57] else b.actor
	if not unit.is_empty():
		add(bit(unit), tick, LABELS[key])


func ward(b, start: int, length: int):
	var defended: int = 1 - b.actor.side
	var target: Dictionary = b.spell_target
	if target.get("side", -1) != defended:
		var team: Array = b.live(defended)
		if team.is_empty():
			return
		target = team[0]
	add(bit(target), start, "免策", length)
