extends RefCounted
## 一个名字一个编号，按章收录我方武将和可战胜的具名敌将。
const Rules = preload("res://game/state/deployment.gd")
const Rift = preload("res://game/story/time_rift.gd")
# 只列剧情中确实可以入队的武将，赤壁、樊城沿用出阵名单。夫人不参战。
const ALLIES := [
	[1, 2, 3, 201, 240, 7],
	[32, 33, 12, 11, 9],
	[preload("res://game/state/xu_shu.gd").ID, 8],
	[238] + Rules.WU,
	Rules.LU + [13, 69, 70, 16, 17],
	[230, 15, 75, 87, 123, 124, 82, 86, 83, 102, 79, 4, 6, 18, 5]
]
const Gear = preload("res://game/state/enemy_gear.gd")
const PAGE := 8
const SCRIPTED := [4, 8, 16, 29, 30, 31]
# 按章依次列出可战胜的战役编组和野外巡逻队。编号不随存档的胜利顺序改变。
const GROUPS := [[0, 5], [6, 18], [19, 23], [24, 31], [33, 55], [56, 123]]
const STATS := ["max_hp", "strength", "iq", "speed", "ap", "ac"]


static func recruitable(id: int, entry = null) -> bool:
	if entry is Dictionary and entry.get("surrendered") == true:
		return named(id)
	if id in Rift.LETTERS:
		return true
	for chapter in ALLIES:
		if id in chapter:
			return true
	return false


static func named(id: int) -> bool:
	# 白马坡神秘将军、古城零兵张飞、大蛇和蛇，以及夫人、普通兵种不在收录范围。
	return id > 0 and id < 249 and id not in [3, 14, 29, 35, 231]


static func record(fight, place: String, track := -1, publish := true) -> Array:
	# 徐州围城、白马坡和赤壁追击的脚本退兵不作战胜。长沙鸣金和奉令放行亦不记。
	if fight.done or fight.ended != "win" or fight.fixed in SCRIPTED:
		return []
	if not fight.live(1).is_empty():
		return []
	var army = fight.army
	var state: Dictionary = army.state
	var book: Array = state.get("enemy_book", [])
	var seen := {}
	var recent := []
	for u in fight.sides[1]:
		if u.has("wu_id") or not named(u.id) or u.max_hp <= 0 or u.title.is_empty() or seen.has(u.title):
			continue
		seen[u.title] = true
		var wins := 1
		for i in book.size():
			if army.who(book[i].id) == u.title:
				wins += book.pop_at(i).wins
				break
		var entry := {"id": u.id, "wins": wins, "place": place, "chapter": state.chapter}
		# 只记录选曲号。相同武将有多场战斗时，曲目与兵力沿用同一场胜利。
		if u.has("former_chapter"):
			entry.postwar = true
		if track >= 0:
			entry.battle_music = track
		for k in STATS:
			entry[k] = u[k]
		recent.append(entry)
	if not recent.is_empty():
		state.enemy_book = recent + book
		if publish:
			army.collection_changed.emit(recent)
	return recent


static func units(army) -> Array:
	var result := []
	for row in army.state.get("enemy_book", []):
		var unit: Dictionary = row.duplicate()
		# 黄邵、何仪、龚都、刘辟只在江夏平乱三战出场。图鉴统一按战役地点显示，
		# 不让收录时的底图名称出现在人物介绍里。
		if row.chapter == 3 and row.id in [242, 243, 244, 245]:
			unit.place = "江夏村落"
		unit.side = 1
		unit.hp = row.max_hp
		unit.sp = army.officer(row.id).enemyTP
		unit.gear = (
			army.OldGenerals.gear(army, row.id) if row.get("postwar", false)
			else Gear.slots(row.id, row.chapter)
		)
		result.append(unit)
	return result


static func collection(army, live = null, shared := false) -> Array:
	var known := {}
	for u in units(army):
		known[army.who(u.id)] = u
	var friends := allies(army)
	if shared:
		for u in friends:
			u.status = "收录"
			u.shared = true
	if live:
		friends.append_array(allies(live))
	for u in friends:
		var title: String = army.who(u.id)
		if known.has(title):
			var prior: Dictionary = known[title]
			if prior.side == 1:
				u.defeated = prior
			elif prior.has("defeated"):
				u.defeated = prior.defeated
		known[title] = u
	var slots := {}
	for i in GROUPS.size():
		for id in ALLIES[i]:
			var name: String = army.who(id)
			if not slots.has(name):
				slots[name] = known.get(name, {})
		var span: Array = GROUPS[i]
		var teams := []
		for group in range(span[0], span[1] + 1):
			# 34 由 38 替代，84 至 87 为空组。神秘将军、退兵演出等不列入收藏。
			if group in SCRIPTED or group == 34 or group in range(84, 88):
				continue
			teams.append(army.db.battles[group])
		teams.append(army.db.patrols[i + 1])
		for team in teams:
			for id in team:
				if not named(id) or army.db.soldiers[army.officer(id).enemy & 127] <= 0:
					continue
				var title: String = army.who(id)
				if title.is_empty() or slots.has(title):
					continue
				slots[title] = known.get(title, {})
	# 有敌将或原队条目的沿用原位。书信独有的同伴只在收录后追加。
	for id in Rift.LETTERS:
		var name: String = army.who(id)
		if known.has(name) and not slots.has(name):
			slots[name] = known[name]
	return slots.values()


static func valid(book) -> bool:
	if not book is Array or book.size() > 255:
		return false
	var ids := {}
	for row in book:
		if not row is Dictionary or not row.get("place") is String:
			return false
		for k in ["id", "chapter", "wins"] + STATS:
			if not row.get(k) is int or row[k] < 0:
				return false
		if (
			not named(row.id)
			or ids.has(row.id)
			or row.chapter < 1
			or row.chapter > 6
			or row.wins < 1
			or row.max_hp < 1
		):
			return false
		ids[row.id] = true
	return true


# 在队武将直接读现有数据。离队前另存装备副本，不占用行囊、辎重或剧情物品槽。
static func archive(army, id: int):
	if not recruitable(id, army.state.members.get(str(id))):
		return
	var s: Dictionary = army.state
	if not s.has("ally_book"):
		s.ally_book = {}
	s.ally_book[str(id)] = {
		"level": s.level,
		"tp": s.tp,
		"wear": army.loadout(id).duplicate(true),
		"guest": id in Rules.LU and s.flags.has("vanguard")
	}
	if army.surrendered(id):
		s.ally_book[str(id)].surrendered = true


static func allies(army) -> Array:
	var s: Dictionary = army.state
	var past: Dictionary = s.get("ally_book", {})
	var waiting: Dictionary = s.flags.get("chapter_two_liu", {}).get("members", {})
	# 同一武将再入队后以实时数据为准，关羽视角下仍可查阅暂留冀州的刘备。
	var entries := past.merged(waiting, true).merged(s.members, true)
	var result := []
	for key in entries:
		var id := int(key)
		if not recruitable(id, entries[key]):
			continue
		var active: bool = s.members.has(key)
		var entry: Dictionary = entries[key]
		if entry.is_empty():
			continue
		var wear: Array = entry.get("wear", [])
		var u: Dictionary = army.stats(id, wear)
		var level: int = entry.get("level", s.level)
		var hp: int = army.maximum(id, level, entry)
		var status := "随队" if id in s.order else ("预备" if active else "离队")
		if not active and waiting.has(key):
			status = "暂离"
		if (
			not active
			and (
				(id == 32 and s.flags.get("yan_fallen", false))
				or (id == 33 and s.flags.get("wen_fallen", false))
			)
		):
			status = "阵亡"
		var gear: Array = army.gear_slots(wear)
		u.merge(
			{
				"id": id,
				"side": 0,
				"status": status,
				"level": level,
				"hp": entry.get("hp", 0),
				"max_hp": hp,
				"sp": 1 + u.iq * int(entry.get("tp", s.tp)) / 256,
				"gear": gear,
				"wear": wear,
				"skills": army.skills(id, false, level)
			}
		)
		result.append(u)
	return result
