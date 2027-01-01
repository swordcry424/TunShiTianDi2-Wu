extends RefCounted
## 落脚事件按格检查，入室事件只在跨图时检查。返回 true 表示剧情已接管输入。
const Chapter = preload("res://game/story/chapter_one.gd")
const Step = Chapter.Step
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")


static func on_enter(story) -> bool:
	match story.chapter:
		2:
			return _enter_hebei(story)
		3:
			return _enter_jingzhou(story)
		4:
			return _enter_chibi(story)
		5:
			return _enter_southern_city(story)
		6:
			return _enter_final_chapter(story)
	return _xuzhou(story)


static func hebei_tile(story, previous: String, travel: bool) -> bool:
	var ui = story.ui
	var field = story.field
	var host = story.host
	var roster = story.roster
	var flags: Dictionary = field.s.flags
	var tile := Vector2i(host.pos / 16)
	if travel and previous == "10" and story.code != "10":
		flags.erase("ji_gate_open")
	if (
		story.step == Two.Step.LUO_PASS
		and story.code == "P37-5"
		and tile == Vector2i(23, 28)
		and not flags.get("temple_invited", false)
	):
		story.spread_party(Vector2.UP)
		story.run(Two.invitation())
		return true
	if (
		story.step == Two.Step.XINGYANG
		and story.code == "1B"
		and not flags.get("hu_invited", false)
		and not Two.won(flags, 12)
	):
		if roster.carries(0x70):
			flags.hu_letter = true
		if tile == Vector2i(5, 22):
			story.spread_party(Vector2.UP)
			story.run(Two.welcome_hu())
			return true
		if tile == Vector2i(5, 5):
			story.run(Two.hu_at_inn())
			return true
	# $87D8 在大地图截击。即便重新读档或战败，也绝不能从袁绍的对话直接开战。
	if (
		story.step == Two.Step.ESCAPE
		and story.code == "00"
		and story.view == "liu"
		and field.s.members.has("9")
		and not Two.won(flags, 18)
	):
		flags.recovery = maxi(5, int(flags.get("recovery", 2)))
		ui.encounter(18)
		return true
	if (
		story.step == Two.Step.COMPLETE
		and previous == "09"
		and story.code == "00"
		and flags.get("guanding_wait", false)
		and not Two.awaiting(flags, 2)
		and not Two.awaiting(flags, 3)
	):
		# $87F9 → $881A，出关定村后行三格，随后转荆州大殿。
		story.run([["south"], ["fade", "out"], ["title", "197"], ["title", "198"], ["jingzhou"]])
		return true
	return false


static func northern_tile(story) -> bool:
	var ui = story.ui
	var field = story.field
	var host = story.host
	var flags: Dictionary = field.s.flags
	var tile := Vector2i(host.pos / 16)
	if story.code == "32" and tile == Vector2i(7, 33) and not flags.get("pass_retreated", false):
		if not host.history.is_empty():
			host.history[-1][1].y = 203.5 * 16
		story.run([["say", "48f"], ["flag", "pass_retreated"]])
		return true
	if story.code in ["00", "01"]:
		# $944B–$94BB 祁山关和葫芦谷隔着山路。首战在第 45 行，传令后再通行。
		if tile.x >= 192 and tile.x < 208:
			if tile.y == 45:
				if story.step == Six.Step.JIETING and not flags.get("done_112", false):
					ui.encounter(112)
					return true
				if (
					story.step == Six.Step.WEI
					and flags.get("lu_dispatch", false)
					and not flags.get("lu_report", false)
				):
					story.lu_report()
					return true
			if (
				tile.y == 49
				and story.step == Six.Step.WEI
				and flags.get("lu_audience", false)
				and not flags.get("done_113", false)
			):
				ui.encounter(113)
				return true
		if (
			story.step == Six.Step.WEI
			and flags.get("spell_done", false)
			and not flags.get("lure_planned", false)
		):
			story.run([["say", "764"], ["say", "765"], ["flag", "lure_planned"]])
			return true
	# 日版 $956F 指向 $95A6 的 07 5D 06 01。鲁城大殿外的落脚格，
	# 出殿时关索就迎上来，不能让玩家先走两格再判定。
	if (
		story.code == "90"
		and tile == Vector2i(6, 7)
		and story.step == Six.Step.WEI
		and flags.get("lu_audience", false)
		and not flags.get("suo_done", false)
	):
		story.run([["march", [[438, 0x7557f, false]]]] + Six.guan_suo())
		return true
	return false


static func _xuzhou(story) -> bool:
	var ui = story.ui
	var host = story.host
	var tile := Vector2i(host.pos / 16)
	if story.code == "0D" and story.step in [Step.AUDIENCE, Step.PALACE] and tile.y == story.data.palace_row:
		host.people.meet_at_gate(host)
		story.run([["approach", 2]] + Chapter.recruit(2))
	elif (
		story.code == "02"
		and story.step == Step.CITY
		and tile == Vector2i(story.data.zhang_fei[0], story.data.zhang_fei[1])
	):
		story.run([["approach", 3]] + Chapter.recruit(3))
	elif story.step == Step.SIEGE and story.at_city_gate(tile):
		story.run([["battle", 4]])
	return ui.busy()


static func _enter_hebei(story) -> bool:
	var ui = story.ui
	var field = story.field
	var host = story.host
	if (
		story.step == Two.Step.LUO_PASS
		and story.code in ["1A", "S41-18"]
		and Vector2i(host.pos / 16) == Vector2i(7, 14)
	):
		field.s.flags.temple_invited = true
		host.people.sync_story(host, story.code)
		story.spread_party(Vector2.UP)
		story.run([["lead", 1]] + Two.banquet())
		return true
	if story.step == Two.Step.REUNION:
		story.run(Two.reunion(story.view == "liu", Two.won(field.s.flags, 17)))
		return ui.busy()
	var auto: Array = Two.AUTO.get(story.step, [])
	if auto.size() == 2 and story.code in auto[1] and not field.s.flags.get("done_%d" % auto[0], false):
		ui.encounter(auto[0])
		return true
	return false


static func _enter_jingzhou(story) -> bool:
	var ui = story.ui
	var field = story.field
	if (
		story.step == Three.Step.REBELS
		and story.code == "21"
		and not field.s.flags.get("revolt_reported", false)
	):
		story.at_council(Vector2i(23, 6), Vector2.UP, true)
		story.run(Three.REPORT)
		return true
	# $9A38 到 $9AE9 授剑印。早版存档仍可由 22 转入 3F。
	if (
		story.step == Three.Step.BOWANG
		and story.code in ["22", "3F"]
		and field.s.flags.get("done_22", false)
		and not field.s.flags.get("sword_seal", false)
	):
		story.run(Three.COUNCIL)
		return ui.busy()
	var camp := Three.camp(story.step, story.code, field.s.flags)
	if not camp.is_empty():
		story.run(camp)
		return true
	return false


static func _enter_chibi(story) -> bool:
	var ui = story.ui
	var field = story.field
	var flags: Dictionary = field.s.flags
	# 病榻、让印、军师归队与结盟都由当面交谈触发。
	# $74B3E：军法饶关、曹操北遁收束本章。
	if story.step == Four.Step.LAW and story.code == "50" and not flags.get("law_done", false):
		story.run(Four.trial())  # 兼容旧版停在 LAW 的存档
		return ui.busy()
	return false


static func _enter_southern_city(story) -> bool:
	var field = story.field
	var host = story.host
	var scene := Five.enter(
		story.code, Vector2i(host.pos / 16), field.s.flags, field.s.order, field.army.active()
	)
	if scene.is_empty():
		return false
	story.run(scene)
	return true


static func _enter_final_chapter(story) -> bool:
	var ui = story.ui
	var field = story.field
	var flags: Dictionary = field.s.flags
	if story.step == Six.Step.SHU:
		if (
			story.code == "4C"
			and flags.get("wang_done", false)
			and not flags.get("zhanglu_done", false)
			and not flags.get("yang_song_fell", false)
		):
			story.run(Six.open_hanzhong())
			return true
		# $8F7E 首次回到大地图，杨怀从南面迎来。接下来的埋伏在涪水城门。
		if (
			story.code in ["00", "01"]
			and flags.get("zhanglu_done", false)
			and not flags.get("yang_invited", false)
		):
			story.run(Six.yang_invites())
			return true
	# $92A0 由蒋琬打头阵，城内李严上前，吴懿仍需另行交谈。
	if (
		story.step == Six.Step.MIANZHU
		and story.code == "49"
		and flags.get("jiang_gate", false)
		and not flags.get("done_78", false)
		and Six.jiang_leads(story.roster)
	):
		story.run([["march", [[314, 0x752b8, false, 30]]], ["say", "4b6"], ["battle", 78]])
		return true
	# $937E 见过康复的姜母，回大地图时才有姜维拦路。旧版在求医前已打完组 96。
	if (
		story.step == Six.Step.BEIFA
		and story.code in ["00", "01"]
		and flags.get("mother_counsel", false)
		and not flags.get("mother_done", false)
	):
		if flags.get("done_96", false):
			story.run(Six.after_battle(story.step, 96, "win"))
		else:
			ui.encounter(96)
		return true
	if story.step == Six.Step.JIETING and story.code == "90" and not flags.get("lu_reached", false):
		story.run([["flag", "lu_reached"]])
	# 街亭撤兵、鲁城奏报、洛阳终幕均有各自的接谈位，进城只登记复归点。
	return false
