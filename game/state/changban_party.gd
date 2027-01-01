extends RefCounted
## 只借用本档的赵云、张飞。随身物品始终只有一份，离队期间消耗的物品不回滚。
const ZHAO := 11
const ZHANG := 3
const WEST := -2
const EAST := -3
const BRIDGE := -4
const SPARE_SPEAR := 19  # 铜枪，只供救主小队空手上阵时在本战借用。
# 与随机遭遇及原版编组分开，文聘原有战役的胜利标记不受影响。
const FOES := {WEST: [252, 252, 252], EAST: [252, 252, 252, 252], BRIDGE: [46, 252, 252, 252, 252]}


static func active(s: Dictionary) -> bool:
	return s.chapter == 4 and s.flags.has("changban")


static func escorting(s: Dictionary) -> bool:
	if s.get("chapter", 0) != 4 or not s.flags.has("changban"):
		return false
	var r: Dictionary = s.flags.changban
	return r.get("holding", false) or r.get("crossed", false)


# 新增的殿后兵用第四章的兵力和装备，其余追兵沿用荆州表。文聘和野外巡逻不受影响。
static func soldier_chapter(s: Dictionary, group: int, slot: int) -> int:
	if group in FOES and active(s):
		return 4 if slot == FOES[group].size() - 1 else 3
	return s.chapter


static func lend_weapon(army, fighter: Dictionary, group: int) -> void:
	if group not in FOES or fighter.weaponId or not active(army.state):
		return
	# 不写入武将、装备槽或仓库。即使旧档把所有兵器卸给了留在本队的人也能作战。
	fighter.weaponId = SPARE_SPEAR
	fighter.ap += army.item(SPARE_SPEAR).power


static func remember_loss(battle) -> void:
	# 溃退后仍是同一股追兵。记录敌军战位的上下限，胜利才结算一次战利品。
	var rows := []
	for u in battle.sides[1]:
		rows.append([int(u.max_hp), int(u.hp)])
	var r: Dictionary = battle.army.state.flags.changban
	if not r.has("remnants"):
		r.remnants = {}
	r.remnants[str(battle.fixed)] = rows


static func resume_fight(battle) -> void:
	var state: Dictionary = battle.army.state
	if battle.fixed not in FOES or not active(state):
		return
	var r: Dictionary = state.flags.changban
	var rows: Array = r.get("remnants", {}).get(str(battle.fixed), [])
	for i in rows.size():
		var u: Dictionary = battle.sides[1][i]
		u.max_hp = rows[i][0]
		u.hp = rows[i][1]


static func valid_remnants(remnants) -> bool:
	if not remnants is Dictionary:
		return false
	for key in remnants:
		if not key is String or not key.is_valid_int() or int(key) not in FOES:
			return false
		var rows = remnants[key]
		if not rows is Array or rows.size() != FOES[int(key)].size():
			return false
		for row in rows:
			if not row is Array or row.size() != 2 or not row[0] is int or not row[1] is int:
				return false
			if row[0] <= 0 or row[0] > 65535 or row[1] < 0 or row[1] > row[0]:
				return false
	return true


static func begin(c) -> void:
	var s: Dictionary = c.field.s
	if active(s):
		return
	# 少数早期存档只保留了必需武将；缺员也沿用普通归队流程。
	for id in [ZHAO, ZHANG]:
		c.roster.join(id)
	var saved := {
		"order": s.order.duplicate(),
		"reserve": s.reserve.duplicate(),
		"form": s.form,
		"advisor": s.advisor,
		"spent": s.spent,
		"march_slots": c.field.army.March.slots(s).duplicate(),
		"troops": {},
		"gan": false,
		"child": false,
		"handed": false,
		"crossed": false
	}
	for id in [ZHAO, ZHANG]:
		var m: Dictionary = c.field.army.member(id)
		saved.troops[str(id)] = [m.hp, m.get("zero_active", false)]
	s.flags.changban = saved
	deploy(c, false)


static func deploy(c, pair: bool) -> void:
	var ids := [ZHAO, ZHANG] if pair else [ZHAO]
	# 普通临时编队会卸任军师。长坂会合和重整只换队员，留任仍在队的军师。
	var advisor: int = c.field.s.advisor
	for id in ids:
		c.field.army.replenish(id)
	c.roster.temporary_party(ids)
	if advisor in ids:
		c.field.s.advisor = advisor
	c.field.update_walk()


static func restore(c) -> void:
	var s: Dictionary = c.field.s
	if not active(s):
		return
	var saved: Dictionary = s.flags.changban
	s.flags.erase("changban")
	c.roster.return_leaving_gear(saved.order)
	s.order = saved.order
	s.reserve = saved.reserve
	s.march_slots = saved.march_slots
	for key in saved.troops:
		var row: Array = saved.troops[key]
		c.field.army.set_troops(int(key), row[0], row[1])
	s.advisor = saved.advisor
	s.form = saved.form
	s.spent = saved.spent
	c.roster.ensure_active()
	c.field.update_walk()


static func valid(s: Dictionary, code: String) -> bool:
	# 没有新标记的旧档绝不按章号猜测正在救主。
	if not s.flags.has("changban"):
		return true
	var saved = s.flags.changban
	if not active(s) or not saved is Dictionary or not s.flags.get("military_back", false):
		return false
	for k in ["gan", "child", "handed", "crossed"]:
		if not saved.get(k) is bool:
			return false
	if not valid_remnants(saved.get("remnants", {})):
		return false
	if saved.handed and not saved.child:
		return false
	if not saved.get("holding", false) is bool or not saved.get("paired", false) is bool:
		return false
	var paired: bool = saved.get("paired", false)
	if saved.get("holding", false) and not paired:
		return false
	if paired or saved.crossed:
		if paired and saved.crossed:
			return false
		if not (saved.gan and saved.child) or code not in ["00", "01", "38"] or (paired and code == "38"):
			return false
		if s.order not in [[ZHAO, ZHANG], [ZHANG, ZHAO]]:
			return false
	elif code not in ["3B", "00", "01"] or s.order != [ZHAO]:
		return false
	for k in ["order", "reserve", "march_slots"]:
		if not saved.get(k) is Array or not saved[k].all(func(id): return id is int):
			return false
	var pool: Array = saved.order + saved.reserve
	if saved.order.is_empty() or saved.order.size() > 7 or pool.size() != s.members.size():
		return false
	for k in s.members:
		if not int(k) in pool:
			return false
	if not saved.get("advisor") is int or (saved.advisor and saved.advisor not in saved.order):
		return false
	if not saved.get("form") is int or not saved.get("spent") is int:
		return false
	if saved.form < 0 or saved.form > 9 or saved.spent < 0:
		return false
	if not saved.get("troops") is Dictionary or saved.troops.size() != 2:
		return false
	for k in ["11", "3"]:
		var row = saved.troops.get(k)
		if not row is Array or row.size() != 2 or not row[0] is int or not row[1] is bool:
			return false
		if not s.members.has(k) or row[0] < 0:
			return false
	return true
