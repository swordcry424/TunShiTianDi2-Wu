extends RefCounted
## 只给战斗中的兵士分配职务。原编号仍决定兵力、经验、战利品和剧情残兵。
const Changban = preload("res://game/state/changban_party.gd")
const SHEETS := {
	"步兵":"infantry", "亲兵":"guards", "水军":"marines", "骑兵":"cavalry",
	"枪兵":"pikeman", "弓兵":"archer", "医官":"medic"
}
# 从队尾向前列出特种兵。队首的主将和其余普通兵位不动。
const DETAILS := {
	# 徐州、白马坡营地、过五关和黄河渡口。
	0:["枪兵"], 1:["亲兵"], 3:["亲兵"], 6:["骑兵"], 7:["枪兵"],
	9:["枪兵"], 10:["弓兵"], 11:["弓兵","枪兵"], 13:["水军"],
	17:["骑兵"], 18:["弓兵","亲兵"],
	# 新野、博望坡、荆州和长坂。城里用步卒，出城后才见追骑。
	22:["骑兵","枪兵"], 23:["弓兵"], 24:["亲兵"], 25:["弓兵"],
	Changban.WEST:["枪兵"], Changban.EAST:["弓兵","枪兵"],
	Changban.BRIDGE:["弓兵","枪兵","骑兵","骑兵"],
	# 荆襄城防和荆南四郡。吕布部下留一队骑兵。
	33:["枪兵"], 35:["弓兵","枪兵"], 36:["亲兵"], 37:["弓兵","亲兵"],
	38:["弓兵","枪兵"], 39:["亲兵","枪兵"], 45:["枪兵"], 46:["亲兵"],
	47:["弓兵"], 49:["弓兵","枪兵"], 52:["骑兵","亲兵"], 53:["骑兵"],
	# 葭萌关西凉骑军、入蜀山道和关隘。落凤坡伏兵持弓。
	57:["枪兵","骑兵","骑兵"], 58:["弓兵"], 59:["枪兵"],
	64:["枪兵"], 65:["弓兵"], 66:["弓兵"], 67:["亲兵"], 68:["弓兵"],
	69:["枪兵"], 70:["弓兵"], 72:["枪兵"], 73:["弓兵"],
	74:["亲兵","枪兵"], 76:["弓兵","枪兵"], 79:["弓兵","枪兵","枪兵"],
	# 北伐。水战配舟师，林地设弓，关隘用枪兵，魏都留亲兵。
	88:["弓兵"], 89:["枪兵"], 91:["骑兵"], 93:["骑兵"],
	94:["弓兵","枪兵"], 96:["弓兵","亲兵"], 99:["弓兵","水军","水军"],
	100:["骑兵"], 106:["弓兵","枪兵"], 108:["枪兵"], 111:["弓兵","枪兵"],
	113:["骑兵"], 116:["亲兵"], 117:["亲兵"], 119:["弓兵","水军","水军"],
	120:["枪兵"], 121:["亲兵"], 122:["弓兵"], 124:["亲兵"]
}
# 兵力表档位不等于章节号。弓每次射两箭，按原剑约一半的单击威力配备。
const BOW := [0, 23, 24, 24, 25, 294, 314]
const SPEAR := [0, 310, 311, 312, 283, 313, 284]


static func role(group: int, terrain: int, area: Dictionary, slot: int, count: int) -> String:
	var rear := count - slot - 1
	if group != -1:
		var row: Array = DETAILS.get(group, [])
		return row[rear] if rear < row.size() else ""
	# 普通巡逻不另掷随机数。两人小队保留原编制。
	if count < 3:
		return ""
	if area.get("aboard", false) or terrain == 3:
		return "水军"
	if rear == 0:
		if terrain in [1, 2, 4]:
			return "弓兵"
		return "骑兵" if terrain == 0 and area.get("site", 0) == 0 else "枪兵"
	return "枪兵" if count == 5 and rear == 1 else ""


static func dress(unit: Dictionary, name: String):
	unit.name = name
	unit.title = name
	unit.battle_label = name
	unit.troop_sheet = SHEETS[name]


static func deploy(battle, unit: Dictionary, count: int):
	var area: Dictionary = battle.patrol_area
	if area.has("region"):
		# 伐吴巡兵已经按地区配好武器，保留原装备和计策，归队旧将不走此分支。
		if unit.weapon == 4:
			dress(unit, "弓兵")
		elif area.get("aboard", false) or unit.id == 255:
			dress(unit, "水军")
		elif unit.weapon == 3:
			dress(unit, "骑兵" if battle.terrain == 0 else "枪兵")
		return
	if unit.id != 252:
		return
	var name := role(battle.fixed, battle.terrain, area, unit.slot, count)
	if name.is_empty():
		return
	dress(unit, name)
	if name in ["弓兵", "枪兵", "骑兵"]:
		var chapter: int = battle.soldier_chapter(unit.slot)
		unit.weaponId = BOW[chapter] if name == "弓兵" else SPEAR[chapter]
		unit.gear[0] = unit.weaponId
		unit.weapon = battle.army.item(unit.weaponId).type
		unit.merge(battle.army.equipped_stats(unit, unit.gear), true)
