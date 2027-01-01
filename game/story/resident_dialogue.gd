extends RefCounted
## 进屋时按驻场顺序更新对白。后来的人可能改写前面的对白，因此低字节、分组和复谈位分开处理。
const Rift = preload("res://game/story/time_rift.gd")
const One = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
const Residents = preload("res://game/story/resident_rules.gd")
const REPEAT := 0x1000  # $05D0 的 bit 6 左移六位，和对白编号共用一个整数。
const MEMORY := 16  # 最后一个元素保存 $6360 和 $6400 两个字节。
var placement := preload("res://game/story/resident_placement.gd").new()
var db: Dictionary = preload("res://data/dialogue/resident_dialogue.json").data.duplicate(true)


func _init():
	db.followup = db.followup.map(func(i): return int(i))


func position(x: int, offset: int) -> int:
	return x + offset if offset <= 0 else offset


func value(arg, x: int, lines: Array, state: Dictionary) -> int:
	if not arg is Array:
		return int(arg)
	var op: String = arg[0]
	match op:
		"slot":
			return x
		"ram":
			return int(state.ram.get(str(int(arg[1])), 0))
		"event":
			var event := int(arg[1])
			if state.has("events"):
				return int(event in state.events)
			return int(state.ram.get(str(0x6300 + (event >> 3)), 0)) & (128 >> (event & 7))
		"page", "active":
			return int(state[op].get(position(x, int(arg[1])), 0))
		"item":
			return int(int(arg[1]) in state.items)
		"seen":
			return int(lines[MEMORY]) & 255
		"lo":
			return int(lines[position(x, int(arg[1]))]) & 255
		"bank":
			return (int(lines[position(x, int(arg[1]))]) >> 6) & 0x5c
		"table":
			var n := 2 + x - int(arg[1])
			return int(arg[n]) if n >= 2 and n < arg.size() else int(lines[x]) & 255
	var a := value(arg[1], x, lines, state)
	var b := value(arg[2], x, lines, state)
	match op:
		"&":
			return a & b
		"|":
			return a | b
		"^":
			return a ^ b
		"<<":
			return (a << b) & 255
		">>":
			return a >> b
		"+":
			return (a + b) & 255
		"-":
			return (a - b) & 255
		"=":
			return int(a == b)
		">=":
			return int(a >= b)
	push_error("未知的居民对白条件 " + op)
	return 0


func apply_rule(key: String, x: int, lines: Array, state: Dictionary):
	if key == "":
		return
	var rule: Array = db.rules[key]
	while not rule.is_empty() and rule[0] is String:
		rule = rule[2 if value(rule[1], x, lines, state) else 3]
	if rule.is_empty():
		return
	# 所有项都以本次回调开始时的值为输入。
	var before := lines.duplicate()
	for write in rule:
		var j := position(x, int(write[0]))
		var v := value(write[2], x, before, state)
		match write[1]:
			"seen":
				lines[MEMORY] = (int(lines[MEMORY]) & 0xff00) | v
			"lo":
				lines[j] = (int(lines[j]) & ~255) | v
			"bank":
				lines[j] = (int(lines[j]) & 255) | ((v & 0x5c) << 6)


# 这些是重制版存档名到原卡事件号的对应关系。触发条件和替换后的
# 对白编号由 ROM 给出。可跳过的剧情以存档为准，不用章节初值猜测。
const FLAGS := {
	0x02: "hu_lodged",
	0x03: "hu_letter",
	0x0d: "guan_ping_adopted",
	0x0e: "yuan_permission",
	0x13: "xinye_given",
	0x15: "death_done",
	0x17: "lu_su_found",
	0x18: "sun_referred",
	0x19: "lu_spoke",
	0x1a: "powder_done",
	0x1b: "pangtong_done",
	0x1c: "ship_reported",
	0x1d: "witch_done",
	0x1f: "chain_done",
	0x24: "tally_hint",
	0x29: "met_ma",
	0x2d: "bow_requested",
	0x2e: "lv_rebel",
	0x2f: "huangzhong_done",
	0x33: "done_55",
	0x35: "wine_received",
	0x36: "wine_given",
	0x37: "invitation",
	0x3a: "tomb_mark",
	0x3b: "ma_letter",
	0x3c: "wang_done",
	0x3d: "yang_invited",
	0x46: "jiang_rescued",
	0x4a: "zixu_met",
	0x55: "chengdu_rest",
	0x56: "liu_surrender",
	0x57: "cao_done",
	0x58: "hanzhong_returned",
	0x59: "north_done",
	0x5a: "doctor_letter",
	0x5b: "doctor_arrived",
	0x5c: "mother_counsel",
	0x5f: "mother_done",
	0x60: "tianshui_entered",
	0x61: "pass_hint",
	0x64: "done_100",
	0x69: "lu_audience",
	0x6b: "tea1",
	0x6c: "tea_received",
	0x6d: "tea2",
	0x6e: "spring_water",
	0x6f: "tea3",
	0x70: "tea_last",
	0x71: "spell_done",
	0x74: "bagua_done",
	0x75: "halberd",
}


func snapshot(campaign) -> Dictionary:
	var state: Dictionary = campaign.field.s
	var flags: Dictionary = state.flags
	var chapter: int = campaign.chapter
	var step: int = campaign.step
	var north := not Residents.before_north(chapter, step, flags)
	var preset := _dialogue_preset(chapter, step, north)
	var ram: Dictionary = db.presets[preset].duplicate()
	var events := _dialogue_events(campaign, flags, chapter, step, north)
	_write_resident_state(campaign, ram, chapter, step)
	for group in range(48, 72):
		if flags.get("done_%d" % group, false):
			var addr := str(0x6340 + (group >> 3))
			ram[addr] = int(ram.get(addr, 0)) | (128 >> (group & 7))
	ram[str(0x630f)] = 128 if flags.get("luoyang_rest", false) else 0
	# 日版 $AE5C/$AEA8 看 $650B 的最低位（第 11 组第 8 箱）。
	# 旧档若已交出地图也能确认曾开箱。招募孟达并不等于取得地图。
	ram[str(0x650b)] = int(state.found.has("312,1879") or flags.get("map_done", false))
	ram[str(0x63f0)] = int(flags.get("lu_report", false))
	ram[str(0x6617)] = int(8 in state.order and campaign.field.army.standing(8))
	for i in mini(7, state.order.size()):
		ram[str(0x6621 + i)] = state.order[i]
	var items: Array = []
	for id in [0x6b, 0x6c, 0x6d, 0x6f, 0x75, 0x78, 0x7b]:
		if campaign.roster.carries(id):
			items.append(id)
	return {"ram": ram, "events": events, "items": items, "preset": preset}


func _dialogue_preset(chapter: int, step: int, north: bool) -> int:
	match chapter:
		3:
			return 2 if step >= Three.Step.SIMA2 else 1
		4:
			return 2
		5:
			return 3
		6:
			return 5 if north else 4
	return 0


func _dialogue_events(campaign, flags: Dictionary, chapter: int, step: int, north: bool) -> Array:
	var events: Array = []
	for event in FLAGS:
		if flags.get(FLAGS[event], false):
			events.append(event)
	if chapter > 2 or (chapter == 2 and step >= Two.Step.BANDITS):
		events.append(9)
	if chapter > 3 or (chapter == 3 and step >= Three.Step.COMPLETE):
		events.append(0x14)
	if chapter > 4 or (chapter == 4 and step >= Four.Step.SEEK):
		events.append(0x16)
	if chapter == 4 and step >= Four.Step.TASKS:
		events.append_array([0x17, 0x19])
	# $9FFC 查筹箭进度。击败蔡瑁只影响吕蒙的 $6228，仍需上楼取箭。
	if chapter == 4 and (step >= Four.Step.CHAIN or campaign.roster.carries(0x75)):
		events.append(0x1e)
	# $9E41 以连环计完成位调入会审队列。早期存档可能只有出航后的章节进度。
	if chapter == 4 and step >= Four.Step.RED and 0x1f not in events:
		events.append(0x1f)
	if chapter >= 5:
		events.append_array([0x15, 0x17, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e, 0x1f])
	if flags.get("done_55", false):
		events.append_array([0x2e, 0x2f])
	if chapter >= 6:
		events.append_array([0x29, 0x2d, 0x2e, 0x2f, 0x33])
	if flags.get("wine_given", false):
		events.append(0x35)
	if flags.get("hu_letter", false) or flags.get("hu_letter_used", false):
		events.append_array([2, 3])
	if north:
		events.append_array([0x3a, 0x55, 0x56, 0x57])
	if flags.get("pass_hint", false):
		events.append(0x60)
	if flags.get("tea2", false) or campaign.roster.carries(0x6b):
		events.append(0x6c)
	if flags.get("spell_done", false) or campaign.roster.carries(0x6d):
		events.append(0x70)
	return events


func _write_resident_state(campaign, ram: Dictionary, chapter: int, step: int) -> void:
	var state: Dictionary = campaign.field.s
	var flags: Dictionary = state.flags
	if chapter == 4 or (chapter == 3 and step >= Three.Step.BOWANG):
		ram[str(0x6010)] = 3
	# 开档、换队及传送先装载地图再排纵队，此时还没有首位朝向。
	ram[str(0x87)] = (
		0 if campaign.host.facing.is_empty() else campaign.host.DOOR_FACING.find(campaign.host.facing[0])
	)
	# 常规状态 80 在野，C0 已加入，00 退场。进军和留守可以同时占有存档武将。
	for id in [1, 2, 3, 8, 9, 11, 12, 15, 32, 33, 75, 230]:
		if state.members.has(str(id)) and not Rift.recruited(flags, id):
			ram[str(0x6200 + id)] = 0xc0
	if chapter == 2:
		if campaign.view == "guan":
			ram[str(0x6201)] = 0x80
		if flags.get("yan_fallen", false):
			ram[str(0x6220)] = 0
		if flags.get("wen_fallen", false):
			ram[str(0x6221)] = 0
	if chapter == 6 and flags.get("sent_done", false):
		ram[str(0x6202)] = 0 if not flags.get("rein_done", false) else 192
		ram[str(0x6208)] = 0 if not flags.get("rein_done", false) else 192
		if flags.get("done_66", false):
			ram[str(0x620f)] = 0
	if chapter == 1:
		if step == One.Step.CHE_ZHOU:
			ram[str(0x62f1)] = 0x80
		if step >= One.Step.CHEN_DENG:
			ram[str(0x62f1)] = 0
		if step >= One.Step.FERRY:
			ram[str(0x6300)] = 128
		ram[str(0x6500)] = 2 if campaign.has_map() else 0
	if chapter == 3 and step >= Three.Step.XINYE:
		for id in [242, 243, 244]:
			ram[str(0x6200 + id)] = 0
	if chapter == 3 and step < Three.Step.COMPLETE:
		ram[str(0x628a)] = 0 if flags.get("done_23", false) else 128
	if chapter == 4:
		if flags.get("done_25", false) or step >= Four.Step.TASKS:
			ram[str(0x6230)] = 0
		if flags.get("done_26", false):
			ram[str(0x6228)] = 0
	if flags.get("done_64", false):
		ram[str(0x6254)] = 0
	if flags.get("done_99", false):
		ram[str(0x62ca)] = 0


func second_page(c, site: int) -> bool:
	var f: Dictionary = c.field.s.flags
	match site:
		0x02:
			return c.chapter > 1 or c.step >= One.Step.RETURN
		0x1d:
			return c.chapter == 3 and c.step >= Three.Step.SHAN_FU and not f.get("done_22", false)
		0x33:
			return c.chapter > 3 or (c.chapter == 3 and c.step >= Three.Step.SIMA2)
		0x3c:
			return c.chapter == 6
		0x4c:
			return not Residents.before_north(c.chapter, c.step, f)
		0x4e:
			return f.get("chengdu_rest", false) or not Residents.before_north(c.chapter, c.step, f)
		0x82:
			return f.get("bo_done", false)
		0x8c:
			return f.get("done_119", false)
		0x90:
			return f.get("lu_report", false)
	return false


# 由重制版的剧情标志补老存档的复谈位。新存档按 $806D 的压缩槽记录。
func has_spoken(c, id: int) -> bool:
	var f: Dictionary = c.field.s.flags
	match id:
		23:
			return f.get("dong_cheng", false)
		56:
			return c.has_escorts()
		75:
			return c.chapter > 3 or (c.chapter == 3 and f.get("kongming_first", false))
		122:
			return c.chapter > 1 or c.step >= One.Step.FERRY
		136:
			return f.get("orphan_done", false) and c.chapter == 3
		140:
			return f.get("yiji_report", false)
		205:
			return (
				f.get("pangtong_done", false)
				if f.get("sun_referred", false)
				else c.chapter > 3 or c.step >= Three.Step.SHAN_FU
			)
		208:
			return f.get("wine_received", false) or f.get("wine_given", false)
		231:
			return f.get("sun_referred", false) and not f.get("chain_done", false)
		233:
			return c.chapter > 4 or (c.chapter == 4 and c.step >= Four.Step.CHAIN)
	return false


func select(c, id: int, remember := false) -> int:
	var cast: Array = c.host.people.cast
	var site := int(c.host.maps[c.host.index].source)
	var rows: Array = db.sites.get(str(site), [])
	if rows.is_empty() or c.step < 0:
		return -1
	var state := snapshot(c)
	var flags: Dictionary = c.field.s.flags
	var seen: Dictionary = flags.get("npc_spoken", {})
	var lines: Array = []
	lines.resize(MEMORY + 1)
	lines.fill(0)
	lines[MEMORY] = int(seen.get(str(site), 0))
	var alt := int(second_page(c, site))
	# $E985 先试用当前槽，再决定是否递增。离屏角色、停泊的船和在后面
	# 回调才被隐藏的人都可能占槽。复谈位必须取装载时的 X。
	var entered := {}
	var active := placement.room(c, site, entered, state)
	var x := 3
	if site == 0 and not seen.has("0") and (c.chapter >= 5 or flags.get("witch_done", false)):
		lines[MEMORY] = 1 << 4
	var slot := -1
	for entry in rows:
		var index := int(entry[0])
		if not entered.has(index):
			continue
		x = int(entered[index])
		var row: Dictionary = cast[index]
		var current := int(row.slots[alt])
		if x >= MEMORY:
			break
		lines[x] = current | (REPEAT if current in db.followup else 0)
		apply_rule(entry[1], x, lines, state)
		if index == id:
			# 演出调入的临时分身没有常驻槽，沿用事件指令指定的对话。
			if not active.has(id):
				return -1
			slot = x
	if slot < 0:
		return -1
	var line := int(lines[slot]) & 0x7ff
	if (int(lines[slot]) & REPEAT) != 0:
		var mask := 1 << slot
		var previous := int(lines[MEMORY])
		if (previous & mask) != 0 or has_spoken(c, id):
			line = (line & 0x700) | ((line + 1) & 255)
		if remember:
			var acknowledged := previous | mask
			var after: Array = db.after.get(str(line), [])
			if not after.is_empty() and int(after[0]) == site:
				acknowledged &= int(after[1]) | 0xff00
			seen[str(site)] = acknowledged
			flags.npc_spoken = seen
	return line


# 只替换由入场程序决定的对白。招募、选择、战斗和手动出示道具仍由剧情指令执行。
func commands_for(c, id: int, commands: Array) -> Array:
	var line := select(c, id, true)
	if line < 0:
		return commands
	var key := "%x" % line
	var f: Dictionary = c.field.s.flags
	if id == 123 and line == 0x144:
		return [["say", key], ["lodge"], ["flag", "hu_lodged"]]
	if id == 123 and line == 0x145:
		return [["say", key], ["gift", "145", [["flag", "hu_letter"]]]]
	if id == 100 and line == 0x14f and commands.is_empty():
		return [["say", key], ["ask", "在此借宿？", [["lodge"]], "14f"]]
	if id == 123 and line in [0x792, 0x793]:
		# $BDB4 直入 $8F08，醒来后只改本次在屋里的 $05E0。
		if c.host.people.cue == "hu_guest":
			return [["say", "794"]]
		return [["say", key], ["lodge"], ["cue", "hu_guest"]]
	if id == 361 and c.chapter == 4 and line == 0x235 and c.step >= Four.Step.TASKS:
		return [["say", "235"], ["say", "236"], ["flag", "ship_reported"]]
	if id == 140 and line == 0x1cf and f.get("yiji_report", false) and not f.get("done_22", false):
		return [["say", key]]
	if id == 456 and c.chapter == 6 and line == 0x5e4:
		if c.host.people.cue == "shu_advice":
			return [["say", "5e5"]]
		return [["say", key], ["say", "5e5"], ["cue", "shu_advice"]]
	# 合并基础对白、当前分屏切换和复谈，不切掉后面的互动。
	if not commands.is_empty():
		if (
			commands.size() == 1
			and commands[0][0] == "say"
			and id in [231, 232, 233, 234, 452, 456]
			and c.has_field_line(key)
		):
			return [["say", key]]
		return commands
	var row: Dictionary = c.host.people.cast[id]
	if line == int(row.slots[0]) or not c.has_field_line(key):
		return []
	return [["say", key]]
