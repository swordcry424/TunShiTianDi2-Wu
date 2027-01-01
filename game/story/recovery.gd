extends RefCounted
## FC $6075 是上次登记的复归点。各城会覆盖旧值，只有 $EC6B 两处取较大值。
## 不从剧情目标猜门口。日版 $9998 的 16 字节同时决定落脚点、房门和城门。
const One = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
var db: Dictionary = preload("res://data/story/recovery.json").data.duplicate(true)


func _init():
	db.revive = db.revive.map(func(id): return int(id))


# 旧记录没有 $6075。只在首次导入时按已发生事件、所在地点及回程栈还原。
func legacy(c) -> int:
	var f: Dictionary = c.field.s.flags
	var stage: int = c.step
	match c.chapter:
		1:
			return int(stage >= One.Step.LETTER)
		2:
			if c.view == "guan":
				return 3
			if stage == Two.Step.COMPLETE or f.get("done_18", false):
				return 5
			return 2
		3:
			if stage >= Three.Step.BOWANG:
				return 8
			return 7 if stage >= Three.Step.RAID else 6
		4:
			if stage >= Four.Step.CHAIN:
				return 11
			if stage >= Four.Step.TASKS:
				return 10
			return 9 if stage >= Four.Step.SEEK else 8
		5:
			if not f.get("done_40", false) and stage <= Five.Step.FANCHENG:
				return 9
			return [9, 9, 9, 9, 13, 15, 16, 17, 18, 18, 19, 19][clampi(stage, 0, 11)]
		6:
			if f.get("luoyang_rest", false) or f.get("end_done", false):
				return 4
			if stage >= Six.Step.LAST:
				return 29
			if stage == Six.Step.WEI:
				return 28 if f.get("tea1", false) or f.get("spell_done", false) else 27
			if f.get("lu_reached", false):
				return 27
			if f.get("tianshui_entered", false):
				return 26
			if f.get("mother_counsel", false):
				return 25
			if f.get("doctor_letter", false):
				return 24
			if stage >= Six.Step.BEIFA:
				return 22
			if f.get("liu_surrender", false):
				return 23
			if f.get("zhanglu_done", false):
				return 22
			if stage >= Six.Step.YAN:
				return 21
			if f.get("liu_done", false) or stage == Six.Step.LUOFENG:
				return 20
			return 19
	return 0


func restore(c, record: Dictionary):
	var f: Dictionary = c.field.s.flags
	if int(f.get("recovery", -1)) >= 0 and int(f.recovery) < db.points.size():
		return
	f.recovery = legacy(c)
	if c.chapter == 6 and f.recovery >= 20:
		f.visited_fu = true
	for parent in record.trail:
		visit(c, parent[0])
	visit(c, record.at[0])


func visit(c, code: String):
	if c.step < 0:
		return
	var f: Dictionary = c.field.s.flags
	if not f.has("recovery"):
		f.recovery = legacy(c)
	if not c.host.by_code.has(code):
		return
	var site := int(c.host.maps[c.host.by_code[code]].source)
	var roles = c.resident_dialogue.placement
	var writes: Dictionary = roles.arrival(c, site)
	if db.redirect.has(code):
		f.recovery = int(db.redirect[code])
	if writes.has(0x6075):
		f.recovery = int(writes[0x6075])
	if code == "4B":
		f.visited_fu = true
	if code == "4E":
		f.visited_chengdu = true
	# 关卡共用同一条船。按卡带的高优先级事件选择这一刻的停靠岸。
	var port: int = roles.port_effect(writes)
	if c.chapter == 4 and port in [4, 5, 6]:
		f.wu_shore = port == 5
		f.xia_shore = port == 4
		f.island_shore = port == 6
	if c.chapter == 5 and port in [7, 8]:
		f.ferry_fan = port == 8
	if c.chapter == 6:
		if port in [11, 12]:
			f.ferry_jie = port == 12
		if writes.has(0x630e):
			# 日版 $B9D3 天水以第 99 战决定街亭南岸，事件 $64 只清东渡口。
			if int(writes[0x630e]) & 3:
				f.erase("ferry_east_off")
				f.ferry_east = port == 14
			elif f.get("halberd", false):
				f.ferry_east_off = true
				f.erase("ferry_east")
	overrides(c)


# $8C4D、$8E67 每次走格都执行。樊城前回江夏，初入蜀未到涪水时回新野。
func overrides(c):
	var f: Dictionary = c.field.s.flags
	if c.chapter == 5 and c.step <= Five.Step.FANCHENG and not f.get("done_40", false):
		f.recovery = 9
	if (
		c.chapter == 6
		and c.step <= Six.Step.SHU
		and not f.get("visited_fu", false)
		and not f.get("liu_done", false)
	):
		f.recovery = 19


func index(c, group: int) -> int:
	var f: Dictionary = c.field.s.flags
	if not f.has("recovery"):
		f.recovery = legacy(c)
	overrides(c)
	# $699/$69A 的 F9 回调 $B7D3 在开战对白中执行，先取安定才会被吉平救回。
	if c.chapter == 6 and group == 95 and f.get("done_93", false):
		f.recovery = 24
	if c.chapter == 2 and group == 18:
		f.recovery = maxi(5, int(f.recovery))
	return int(f.recovery)


func revive(c, group: int):
	var s: Dictionary = c.field.s
	# $A170 仅遍历七个同行槽，兵力上限来自各自的武将。留守和谋略值不变。
	for id in s.order:
		if id != Two.LADY and (group == int(db.revive_all) or id in db.revive):
			c.field.army.replenish(id)
	if c.chapter >= 3:
		c.roster.sync_story()
	# 极早旧档可将主将送去编成所。避免把全灭的小队锁在室内。
	if c.field.army.active().is_empty():
		for id in s.reserve:
			if id not in db.revive or c.roster.Rules.stationed(s, id):
				continue
			c.field.army.replenish(id)
			c.roster.arrange([id])
			break
	if c.field.army.active().is_empty():
		c.roster.ensure_active()
	c.field.update_walk()


# $A0EF–$A145 清除战败后要重置的战斗位。涪水的置位只结束追兵事件，不结算胜利。
func after_loss(c, group: int):
	var flags: Dictionary = c.field.s.flags
	var effect: Dictionary = db.defeat.get(str(group), {})
	for reset in effect.get("reset", []):
		flags.erase("done_%d" % int(reset))
	if group in effect.get("settle", []):
		flags.done_66 = true
		flags.erase("done_67")
		flags.erase("rein_done")


func cell(at: Array) -> Vector2:
	return Vector2(at[0], at[1]) * 16 + Vector2(8, 8)


func place(c, id: int, in_line := false):
	var host = c.host
	var row: Dictionary = db.points[id]
	# $95E7 会根据复归后的剧情旗重新布船，不能让渡船仍停在全灭那一侧。
	var f: Dictionary = c.field.s.flags
	match c.chapter:
		2:
			f.erase("baima_south")
		4:
			f.erase("island_shore")
			f.wu_shore = id == 10
			f.xia_shore = id != 10
			if id == 10 and f.get("witch_done", false) and c.step == Four.Step.WIND:
				c.set_stage(Four.Step.POWDER)
		5:
			f.ferry_fan = id in [12, 13, 14, 15, 16, 17, 18]
		6:
			f.fu_shore = id >= 20
			f.ba_shore = id >= 21 and c.step >= Six.Step.YAN
			f.ferry_jie = id in [27, 28, 29]
			f.erase("ferry_east")
	if f.get("end_done", false):
		f.overseas = false
		f.erase("moored")
	var world := cell(row.world)
	host.history.clear()
	host.history.append([host.by_code["01" if row.world[1] >= 180 else "00"], world, Vector2.DOWN])
	host.history.append([host.by_code[row.town], cell(row.door), Vector2.DOWN])
	host.open_map(host.by_code[row.room], true)
	host.pos = cell(row.at)
	host.place_party(Vector2.UP)
	if in_line:
		c.spread_party(Vector2.UP)
	host.gate_delay = .16
	host.refresh()
