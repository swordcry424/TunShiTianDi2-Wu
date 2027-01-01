extends RefCounted
## $E985 依次装入场景表。位 7 决定占槽，后面的记录还能隐藏已入槽的前一个人。
## 这里在临时内存中计算。读图、预览和查看人物绝不改变玩家的剧情进度。
const Rift = preload("res://game/story/time_rift.gd")
const One = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
var data: Dictionary = preload("res://data/world/resident_placement.json").data.duplicate(true)


func load_room(
	reader, site: int, ram: Dictionary, items: Array, entered: Dictionary = {}, effects: Dictionary = {}
) -> Dictionary:
	var slots := {}
	var active := {}
	var pages := {}
	var state := {"ram": ram.duplicate(), "items": items, "active": active, "page": pages}
	var x := 3
	for row in data.sites.get(str(site), []):
		slots[x] = int(row[0])
		if slots[x] >= 0:
			entered[slots[x]] = x
		var gate := int(row[1])
		active[x] = 128 if not gate or int(state.ram.get(str(gate), 0)) == 128 else 0
		pages[x] = int(row[2])
		apply_entry(reader, row[3], x, state, effects)
		if int(active[x]) & 128:
			x += 1
	var result := {}
	for i in slots:
		if slots[i] >= 0 and int(active[i]) & 128:
			result[slots[i]] = [i, pages[i]]
	return result


func apply_entry(reader, key: String, x: int, state: Dictionary, effects: Dictionary):
	var rule: Array = data.rules.get(key, [])
	while rule and rule[0] is String:
		rule = rule[2 if reader.value(rule[1], x, [], state) else 3]
	if rule:
		var values := []
		for write in rule:
			values.append(reader.value(write[2], x, [], state))
		for k in rule.size():
			var write: Array = rule[k]
			var j: int = reader.position(x, int(write[0]))
			if write[1] == "ram":
				state.ram[str(j)] = values[k]
				effects[j] = values[k]
			else:
				state[write[1]][j] = values[k]


func set_bit(ram: Dictionary, k: int, present := true):
	var addr := str(0x6300 + (k >> 3))
	var mask := 128 >> (k & 7)
	var old := int(ram.get(addr, 0))
	ram[addr] = (old | mask) if present else (old & ~mask)


func project(c, state: Dictionary = {}) -> Dictionary:
	if state.is_empty():
		state = c.resident_dialogue.snapshot(c)
	var ram: Dictionary = data.initial[state.preset].duplicate()
	ram.merge(state.ram, true)
	var s: Dictionary = c.field.s
	var f: Dictionary = s.flags
	for event in state.events:
		set_bit(ram, event)
	for id in s.members:
		var role := int(id)
		# 彩蛋不向原卡写入 C0，防止覆盖同号角色的入场脚本。
		if Rift.recruited(f, role):
			continue
		if role > 0 and role < 256 and not state.ram.has(str(0x6200 + role)):
			ram[str(0x6200 + role)] = 192
	for group in 128:
		if f.get("done_%d" % group, false):
			set_bit(ram, 0x200 + group)
	events(c, ram)
	return {"ram": ram, "items": state.items}


# 把读档时可恢复的事件和临时留守者还原到卡带字段。成员表中也保留
# 被派走、留守或等待合队者的装备，不能统一用是否拥有成员判断 $62xx。
func status(ram: Dictionary, roles: Array, v: int):
	for role in roles:
		ram[str((0x6200 if role < 256 else 0x63c0) + int(role))] = v


func events(campaign, ram: Dictionary) -> void:
	var chapter: int = campaign.chapter
	var step: int = campaign.step
	var flags: Dictionary = campaign.field.s.flags
	# 第二章仍沿用徐州的离场记录，先应用两章共用的条件。
	if chapter < 3:
		_xuzhou(ram, chapter, step)
	if chapter >= 4 and not flags.get("chen_returned", false):
		status(ram, [7], 128)
	match chapter:
		2:
			_hebei(ram, step, flags)
		3:
			_xinye(campaign, ram, step, flags)
		4:
			if flags.get("done_24", false):
				status(ram, [49], 0)
			if step >= Four.Step.LAW:
				status(ram, [297, 238], 0)
		5:
			_jingnan(ram, flags)
		6:
			western(campaign, ram, step, flags)


func _xuzhou(ram: Dictionary, chapter: int, step: int) -> void:
	if chapter == 2 or step >= One.Step.YUAN_YIN:
		status(ram, [25], 0)
	if chapter == 1 and step == One.Step.YUAN_YIN:
		status(ram, [23], 128)
	elif chapter > 1 or step >= One.Step.YUAN_SHU:
		status(ram, [23], 0)
	if chapter == 1 and step == One.Step.YUAN_SHU:
		status(ram, [19], 128)
	elif chapter > 1 or step >= One.Step.RETURN:
		status(ram, [19], 0)
	if chapter == 2 or step >= One.Step.CHE_ZHOU:
		status(ram, [257, 258, 259, 265, 279, 201, 240], 1)
		if chapter == 1 and step <= One.Step.CHEN_DENG:
			status(ram, [7], 128)
	if chapter > 1 or step >= One.Step.LETTER:
		status(ram, [260], 128)


func _hebei(ram: Dictionary, step: int, flags: Dictionary) -> void:
	if flags.get("yan_fallen", false) or flags.get("wen_fallen", false) or step > Two.Step.AUDIENCE:
		status(ram, [32], 0)
	if (
		flags.get("yan_fallen", false)
		and step == Two.Step.AUDIENCE
		and not (flags.get("wen_joined", false) or flags.get("wen_fallen", false))
	):
		status(ram, [33], 128)
	if flags.get("hu_invited", false):
		set_bit(ram, 6)
	if step >= Two.Step.XINGYANG:
		status(ram, [158], 0)
	if step >= Two.Step.QIN_QI:
		status(ram, [270], 0)
	if step < Two.Step.BANDITS:
		status(ram, [3], 192)
	if step == Two.Step.BANDITS:
		status(ram, [12], 128)
	if step == Two.Step.REUNION:
		status(ram, [9], 128)
	if step >= Two.Step.ESCAPE:
		for role in [2, 3]:
			if Two.awaiting(flags, role):
				status(ram, [role], 128)
	if (step == Two.Step.CAI_YANG or flags.get("done_16", false)) and not flags.get("done_17", false):
		status(ram, [248], 128)


func _xinye(campaign, ram: Dictionary, step: int, flags: Dictionary) -> void:
	var home: bool = flags.get("kongming_back", false) or step >= Three.Step.BOWANG
	if step < Three.Step.SIMA2 and flags.get("liu_qi_summon", false):
		set_bit(ram, 0x10)
	if step == Three.Step.XINYE and flags.get("xinye_given", false):
		status(ram, [45], 128)
	for i in 3:
		if flags.get("done_%d" % (19 + i), false) or step >= Three.Step.XINYE:
			status(ram, [[242], [243], [244, 245]][i], 0)
	if campaign.host.people.cue == "night":
		status(ram, [268], 128)
	# 孔明归家后保留原卡第 4 槽的占位，$ADA1 会撤该槽并留下第 5 槽的睡姿。
	if not home:
		status(ram, [269], 128 if Three.visiting_cottage(step, flags) else 0)
	# 22 与草庐共用诸葛均的出场位。大殿保留伊籍，避免 $AD85 清掉同格的报信人。
	var reporting: bool = (
		step in [Three.Step.SHAN_FU, Three.Step.VISIT]
		or (step == Three.Step.BOWANG and not flags.get("done_22", false))
	)
	if reporting:
		status(ram, [13], 128)
		ram[str(0x637d)] = 3
	if not home:
		status(ram, [8], 0)
	# 旧档可先得孔明再补伊籍报信。只恢复新野的复访位及吕氏兄弟，保留孔明在队状态。
	if not home or (step == Three.Step.BOWANG and not flags.get("done_22", false)):
		if not reporting:
			ram[str(0x637d)] = 0
		status(
			ram,
			[182, 183],
			0 if flags.get("done_22", false) else (128 if flags.get("yiji_report", false) else 1)
		)
	if step == Three.Step.BOWANG and flags.get("done_22", false):
		status(ram, [1], 128)
		if not flags.get("done_23", false):
			status(ram, [2, 3, 9], 0 if flags.get("sword_seal", false) else 128)
	status(
		ram, [138, 145, 167], 128 if flags.get("sword_seal", false) and not flags.get("done_23", false) else 0
	)


func _jingnan(ram: Dictionary, flags: Dictionary) -> void:
	if flags.get("done_35", false) or flags.get("done_39", false):
		status(ram, [108], 0)
	if flags.get("done_33", false) or flags.get("done_36", false):
		status(ram, [180], 0)
	if flags.get("done_37", false):
		status(ram, [149], 0)
	if flags.get("jinnang_done", false):
		set_bit(ram, 0x28)
	if flags.get("done_44", false):
		set_bit(ram, 0x2b)
	if flags.get("gong_pledged", false):
		set_bit(ram, 0x2c)
	if flags.get("done_48", false):
		status(ram, [52, 53, 54], 0)
	if flags.get("done_49", false):
		status(ram, [55], 0)
	if flags.get("done_50", false):
		set_bit(ram, 0x32)
	if flags.get("done_52", false):
		set_bit(ram, 0x2e)
	if flags.get("met_liang", false):
		status(ram, [16], 1)
	if flags.get("met_su", false):
		status(ram, [17], 1)
	if flags.get("alliance_done", false):
		status(ram, [8], 0)


func western(c, ram: Dictionary, st: int, f: Dictionary):
	var cue: String = c.host.people.cue
	if f.get("env_done", false) or f.get("sent_done", false) or f.get("liu_done", false):
		set_bit(ram, 0x34)
	if f.get("map_done", false):
		set_bit(ram, 0x38)
	if f.get("pang_yi_met", false):
		set_bit(ram, 0x3e)
	if f.get("done_64", false) or f.get("done_67", false):
		set_bit(ram, 0x3d)
	if f.get("done_66", false) or f.get("done_67", false):
		status(ram, [15], 0)
		if not f.get("rein_done", false):
			status(ram, [8], 0)
	if f.get("pass_fire", false):
		set_bit(ram, 0x41)
	if f.get("pass_warned", false) or f.get("pass_clear", false):
		set_bit(ram, 0x42)
	if f.get("camp_retreat", false) or f.get("jiang_rescued", false):
		set_bit(ram, 0x45)
	if f.get("done_78", false):
		status(ram, [96], 152)
	if f.get("done_82", false) or st >= Six.Step.HANZHONG:
		status(ram, [288], 0)
	if f.get("zhanglu_done", false) or f.get("king_done", false) or f.get("north_done", false):
		status(ram, [119, 122], 0)
	# 汉中初战四种派阵共用胜利掩码。夺城后原卡将 $6347 低四位一起置位。
	if (
		f.get("zhanglu_done", false)
		or f.get("done_62", false)
		or f.get("done_63", false)
		or f.get("done_90", false)
	):
		for group in range(60, 64):
			set_bit(ram, 0x200 + group)
	if (
		f.get("done_83", false)
		or f.get("king_done", false)
		or f.get("lu_reached", false)
		or f.get("lu_dispatch", false)
		or f.get("lu_report", false)
		or st >= Six.Step.EPILOG
	):
		status(ram, [1], 128)
	if f.get("north_done", false) and f.get("king_done", false):
		if not f.get("xing_done", false):
			status(ram, [4], 128)
		if not f.get("bao_done", false):
			status(ram, [6], 128)
		status(ram, [292], 128)
	if f.get("ji_done", false):
		set_bit(ram, 0x5d)
	if f.get("fu_done", false):
		status(ram, [205], 0)
	if f.get("doctor_arrived", false):
		set_bit(ram, 0x5a)
	if f.get("mother_done", false) or f.get("doctor_arrived", false):
		set_bit(ram, 0x5b)
	if f.get("mother_counsel", false) or f.get("mother_done", false):
		set_bit(ram, 0x5c)
		if not f.get("mother_done", false):
			status(ram, [282, 283], 128)
	if f.get("mother_done", false) and not f.get("bo_done", false):
		status(ram, [8], 128)
		if not f.get("jiangwei_done", false):
			status(ram, [18], 128)
	if f.get("pass_hint", false) and not f.get("done_99", false):
		status(ram, [202], 128)
	if f.get("lu_reached", false):
		set_bit(ram, 0x66)
	if f.get("lu_dispatch", false) and not f.get("lu_report", false):
		status(ram, [285], 128)
	if cue in ["lu", "xing"]:
		status(ram, [286], 128)
	if f.get("lu_audience", false) and not f.get("suo_done", false):
		status(ram, [5, 287], 128)
	if f.get("wei_done", false):
		set_bit(ram, 0x6a)
	if cue == "sima":
		status(ram, [289], 128)
	if f.get("medicine_bought", false):
		set_bit(ram, 0x73)
	if f.get("halberd", false) and not f.get("done_119", false):
		status(ram, [290], 128)
	if st >= Six.Step.EPILOG:
		for k in [0x55, 0x56, 0x57, 0x59]:
			set_bit(ram, k)
		status(ram, [2, 3], 128)


# 入城对复归点和渡船的影响。只有真正入城时由 recovery.visit 采纳，
# 门内查询、对话重读、读图预览都不会再次写入任务进度。
func arrival(c, site: int) -> Dictionary:
	var written := {}
	var state := project(c)
	load_room(c.resident_dialogue, site, state.ram, state.items, {}, written)
	return written


func port_effect(written: Dictionary) -> int:
	# $95E7 的优先级从高到低。只看这次入场重设的泊位，未重设就保留旧值。
	for pair in data.ports:
		var event := int(pair[0])
		var addr := 0x6300 + (event >> 3)
		if int(written.get(addr, 0)) & (128 >> (event & 7)):
			return int(pair[1])
	return -1


func room(c, site: int, entered: Dictionary = {}, source: Dictionary = {}) -> Dictionary:
	var state := project(c, source)
	# 草庐 $ADA1 原按吕翔已败撤下诸葛均。徐庶荐贤后才拜访时，只在这间屋
	# 的装载副本中保留原来的候场值，既不复活敌将，也不改写战果。
	if site == 0x13 and c.chapter == 3 and Three.visiting_cottage(c.step, c.field.s.flags):
		status(state.ram, [183], 1)
	return load_room(c.resident_dialogue, site, state.ram, state.items, entered)
