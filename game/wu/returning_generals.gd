extends RefCounted
## 接诏后按旧战场所属的大地图地区抽将。沿用现有野战入口，不占居民槽。
const Events = preload("res://game/story/field_tables.gd")
const Gear = preload("res://game/state/enemy_gear.gd")
const Regions = preload("res://game/wu/wu_regions.gd")
const WEAPONS := [0, 56, 279, 66, 299, 35]
const DEFENSE := [42, 72, 75]
# 原卡 $F7DE 表只登记部分城外战。殿内、山寨、关口及过场战补到对应的出入口。
const SITES := {
	0: Vector2i(340, 143), 1: Vector2i(356, 101), 2: Vector2i(356, 93), 3: Vector2i(321, 118),
	4: Vector2i(321, 118), 11: Vector2i(274, 123), 12: Vector2i(279, 108), 14: Vector2i(296, 48),
	17: Vector2i(350, 36), 18: Vector2i(319, 20),
	19: Vector2i(252, 167), 20: Vector2i(268, 173), 21: Vector2i(280, 179),
	22: Vector2i(217, 161), 23: Vector2i(217, 162),
	28: Vector2i(304, 180), 29: Vector2i(297, 170), 30: Vector2i(268, 164), 31: Vector2i(263, 160),
	35: Vector2i(203, 168), 36: Vector2i(189, 262), 40: Vector2i(241, 230),
	43: Vector2i(241, 230), 44: Vector2i(241, 230), 47: Vector2i(297, 283), 48: Vector2i(297, 283),
	49: Vector2i(261, 294), 50: Vector2i(217, 288), 56: Vector2i(169, 159), 57: Vector2i(119, 123),
	62: Vector2i(119, 82), 64: Vector2i(119, 161), 69: Vector2i(134, 204), 70: Vector2i(134, 204),
	71: Vector2i(134, 204), 72: Vector2i(134, 204), 73: Vector2i(134, 204), 76: Vector2i(68, 197),
	78: Vector2i(87, 185), 80: Vector2i(72, 148), 82: Vector2i(54, 146), 94: Vector2i(161, 138),
	96: Vector2i(161, 138), 99: Vector2i(182, 112), 112: Vector2i(200, 45), 113: Vector2i(199, 49),
	117: Vector2i(209, 78), 119: Vector2i(274, 123)
}
# 只在第六章野外表中的王粲、丁斐、文聘。沿用关中一带的原编号和武将资料。
const PATROL_ONLY := {148: Vector2i(173, 63), 162: Vector2i(225, 91), 190: Vector2i(209, 78)}
static var _sites: Array = []
static var _by_region := {}
static var _classes := {}


static func eligible(id: int) -> bool:
	# 古城张飞、白马坡的关羽分身、大蛇与蛇都不是独立的敌将。
	return id > 0 and id < 249 and id not in [3, 14, 29, 35, 231]


static func chapter(group: int) -> int:
	for i in 5:
		if group <= [5, 18, 23, 32, 55][i]:
			return i + 1
	return 6


static func sites(db: Dictionary) -> Array:
	if not _sites.is_empty():
		return _sites
	var built := []
	for group in db.battles.size():
		var ids: Array = db.battles[group].filter(eligible)
		if ids.is_empty():
			continue
		var at: Vector2i = SITES[group] if SITES.has(group) else Events.at(group)
		built.append([at, ids, chapter(group)])
	for id in PATROL_ONLY:
		built.append([PATROL_ONLY[id], [id], 6])
	for post in built:
		var zone := Regions.region(post[0], false, false)
		if not _by_region.has(zone):
			_by_region[zone] = []
		_by_region[zone].append(post)
	_sites = built
	return _sites


static func serving(army, id: int) -> bool:
	var name: String = army.who(id)
	for key in army.state.members:
		if army.who(int(key)) == name:
			return true
	return false


# 船上仍用水军兵表，旧将则取船所在的地界。洞窟传入进洞处的大地图坐标。
# 区内任意可遇敌格的名单相同。距离只用于同一武将的多个战役版本择一，不限制出现范围。
static func regional(army, at: Vector2i) -> Array:
	if _sites.is_empty():
		sites(army.db)
	var zone := Regions.region(at, false, false)
	var found := {}
	for post in _by_region.get(zone, []):
		var distance: int = (post[0] - at).length_squared()
		for id in post[1]:
			var name: String = army.who(id)
			if army.state.flags.has("east") and name in ["曹操","司马懿","张辽"]:
				continue
			if found.has(name) and found[name].distance <= distance:
				continue
			found[name] = {"id": id, "chapter": post[2], "distance": distance}
	if not found.is_empty():
		for key in army.state.members:
			found.erase(army.who(int(key)))
	return found.values()


# 一代后期：领队 1/2，之后每位 1/4。杂兵一旦入列，后排仍按当地兵种生成。
# 仅使用本次编队已有的随机种子，空地区和命中杂兵时不改动原编队。
static func mix(army, area: Dictionary, team: Array, roll: int) -> Array:
	if not area.has("old_battle") or not army.state.flags.has("east") or (roll & 1) != 0:
		return team
	var base_hp := int(team[0].max_hp)
	var choices := regional(army, area.old_battle)
	var rng := RandomNumberGenerator.new()
	rng.seed = roll
	for i in team.size():
		if choices.is_empty() or (i > 0 and rng.randi_range(0, 3) != 0):
			break
		var pick: Dictionary = choices.pop_at(rng.randi_range(0, choices.size() - 1))
		team[i] = officer(army, pick.id, pick.chapter, base_hp)
	return team


# 沿用本人的武力、智力、速度与计策。只抬高敌方兵力和装备下限，不改动原始武将表。
static func gear(army, id: int) -> Array:
	var slots := Gear.slots(id, 6)
	var best: int = WEAPONS[army.officer(id).weapon]
	if not slots[0] or army.item(slots[0]).power < army.item(best).power:
		slots[0] = best
	for i in 3:
		if not slots[i + 1] or army.item(slots[i + 1]).power < army.item(DEFENSE[i]).power:
			slots[i + 1] = DEFENSE[i]
	return slots


static func officer(army, id: int, origin: int, troops: int) -> Dictionary:
	var source: Dictionary = army.officer(id)
	var hp := maxi(troops, int(army.db.soldiers[source.enemy & 127]))
	return {"id": id, "hp": hp, "max_hp": hp, "gear": gear(army, id), "former_chapter": origin}


# 原有我方成长档优先。没有我方档的旧将，按三项基础属性匹配最接近的同类武将。
static func growth(army, id: int) -> int:
	var raw: Dictionary = army.officer(id)
	if raw.army >= 128:
		return raw.army & 127
	if _classes.has(id):
		return _classes[id]
	var rank := 0
	var score := INF
	for unit in army.db.generals:
		if unit.get("army", 0) < 128:
			continue
		var delta := Vector3(raw.strength - unit.strength, raw.iq - unit.iq, raw.speed - unit.speed)
		var cost := delta.length_squared() + (0. if raw.weapon == unit.weapon else 2500.)
		if cost < score:
			score = cost
			rank = unit.army & 127
	_classes[id] = rank
	return rank

# 降将按当前智力向下取我方学习表，原有队员仍使用本人的表。
# 同值的 200、175、160 分别以刘备、黄忠、关索为准，避免加智力后反而降档。
const MENTORS := [8, 15, 18, 16, 17, 87, 1, 102, 13, 2, 70, 124, 5]


static func school(db: Dictionary, iq: int) -> int:
	for id in MENTORS:
		var mentor: Dictionary = db.generals[id]
		if iq >= mentor.iq:
			return mentor.school
	return 0
