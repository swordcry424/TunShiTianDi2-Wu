extends RefCounted
## 特殊战斗有各自的结束方式。先处理剧情分流，再记录战败复归或胜利后续。
const Chapter = preload("res://game/story/chapter_one.gd")
const Step = Chapter.Step
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
const RETRY_FLAGS := {53: "ambush_retry", 60: "zhang_retry", 72: "pass_retry", 109: "cao_retry"}


static func resolve(story, group: int, outcome: String) -> void:
	if group == 28:
		story.ferry.chibi = false
	if story.step < 0:
		return

	# 赤壁追击和关羽获准放行均按胜利接续。
	if (
		story.chapter == 4 and group == 28 and outcome == "pursuit"
		or story.chapter == 2 and group == 14 and outcome == "passage"
	):
		outcome = "win"
	if _special_outcome(story, group, outcome):
		return
	if outcome != "win":
		_mark_retry(story.field.s.flags, group)
	if story.chapter >= 2 and (outcome != "win" or group < 0):
		story.actions.clear()
		if outcome == "lose":
			if group in [70, 71]:
				story.field.s.flags.pass_retry_group = 73 if group == 70 else 72
			story.return_after_defeat(group)
		return
	if outcome == "lose":
		story.return_after_defeat(group)
		return

	var flags: Dictionary = story.field.s.flags
	if flags.get("resume_fight", -2) == group:
		flags.erase("resume_fight")
	if story.chapter >= 2:
		flags["done_%d" % group] = true
	_follow_up(story, group, outcome)


static func _special_outcome(story, group: int, outcome: String) -> bool:
	var field = story.field
	match story.chapter:
		2:
			if group == 15 and outcome == "petition":
				field.s.flags.done_15 = true
				field.s.flags.beat_zhou_cang = true
				if field.s.members.has("12"):
					story.set_stage(Two.reunion_stage(field.s.members))
				story.run([])
				return true
			if story.step == Two.Step.AUDIENCE and group == 8 and outcome in ["baima", "win"]:
				if outcome == "win":
					# 原卡 $6341 的第 7 位记录首战获胜，与客将是否在本战阵亡分开判定。
					field.s.flags.done_8 = true
					if not field.baima_challenge():
						field.s.flags.baima_guest_down_at_win = true
				else:
					story.baima_retreat()
				return true
		4:
			if group in [28, 29, 30, 31] and outcome != "win":
				story.roster.recall_wu(false)
				field.update_walk()
				if group == 31:
					field.s.flags.chapter_four = Four.Step.RED
				field.s.flags.erase("chibi_started")
		5:
			return _southern_retreat(story, group, outcome)
		6:
			return _northern_retreat(story, group, outcome)
	return false


static func _mark_retry(flags: Dictionary, group: int) -> void:
	if RETRY_FLAGS.has(group):
		flags[RETRY_FLAGS[group]] = true
	# 火药壶已用过，重返绵竹关时直接续战。其余城门重新按坐标判断。
	if group == 80:
		flags.resume_fight = group


static func _southern_retreat(story, group: int, outcome: String) -> bool:
	var roster = story.roster
	var field = story.field
	if group == 48 or (group == 40 and outcome != "win"):
		roster.recall_lu()
		field.update_walk()
		if group == 40:
			roster.reset_nan()
	if group == 41 and outcome == "escape":
		story.actions.clear()
		field.s.flags.done_41 = true
		story.run([["say", "2f5"], ["stage", Five.Step.JINNANG]])
		return true
	if group in [42, 43] and outcome == "lure":
		story.actions.clear()
		story.run(Five.lure(group))
		return true
	if group == 44 and outcome != "win":
		story.host.people.cue = ""
		_reset_fancheng(story.host)
	return false


static func _reset_fancheng(host) -> void:
	host.pos = Vector2(241.5, 231.5) * 16
	host.form_up(Vector2.UP, true)
	host.refresh()


static func _northern_retreat(story, group: int, outcome: String) -> bool:
	var host = story.host
	var field = story.field
	if group in [115, 116] and outcome in ["thunder", "lure"]:
		_resolve_thunder(story, group, outcome)
		return true
	if group == 62:
		host.people.cue = ""
	if group == 78 and outcome != "win":
		# 李严战失败后再次到达南门时，重新核实先锋并播放开门对话。
		field.s.flags.erase("jiang_gate")
	if group == 82:
		# $B6AA 只撤回决斗时的屏幕偏移，地图坐标和跟队者从未移动。
		host.spots[0] = host.pos
		for actor in host.people.active:
			if actor.id == 10:
				actor.cell = actor.home
				actor.at = actor.home
				actor.goal = actor.home
	if group >= 101 and group <= 105 and outcome != "lose" and field.fight.jieting_steps > 0:
		# $9B5D 失败也写入返回位置。撤退失败后全歼守军，仍保留胜利标志。
		if outcome == "win":
			field.s.flags["done_%d" % group] = true
		story.actions.clear()
		story.walk_scene.start()
		story.walk_scene.party = "D".repeat(field.fight.jieting_steps)
		story.walk_scene.end_tick = 8 * field.fight.jieting_steps
		story.ui.change(story.ui.Mode.APPROACH)
		return true
	if group == 117:
		host.people.cue = ""
		if outcome == "win":
			field.s.flags.done_116 = true
	return false


static func _resolve_thunder(story, group: int, outcome: String) -> void:
	var field = story.field
	var host = story.host
	story.actions.clear()
	var flags: Dictionary = field.s.flags
	if outcome == "thunder":
		# 日版 $BE67 先复活同行槽，再由 $B23B 补足兵力，清 $676D。
		# 只在落雷败退时恢复。反咒成功则将原有兵力和消耗带到追击战。
		for id in field.s.order:
			if id != Two.LADY:
				field.army.replenish(id)
		field.s.spent = 0
		field.update_walk()
		flags.done_115 = true
		flags.wei_done = true
		flags.recovery = 28
		# $8186(8) 唤醒时坐在西侧床上。以后普通败战才按 $998C 的表站在仙人面前。
		story.transfer_party(["6F", Vector2i(2, 6), "R34-6", Vector2i(23, 8), Vector2i(215, 23)])
		flags.ferry_jie = true
		host.refresh()
		if group == 115:
			story.run([["say", "749"]])
	else:
		# $B845 司马懿北上一格，再向右绕到队伍侧面，从玩家右边转向西开战。
		story.run(
			[
				["cue", "sima"],
				["withdraw"],
				["say", "768"],
				["march", [[14, 0x77830, false]]],
				["turn", 14, Vector2.LEFT],
				["battle", 117]
			]
		)


static func _follow_up(story, group: int, outcome: String) -> void:
	var field = story.field
	match story.chapter:
		2:
			story.run(Two.after_battle(story.step, group, outcome))
		3:
			if group == 23:
				story.roster.arrange([8, 11, 2, 3, 9, 12], false)
				field.update_walk()
			story.run(Three.after_battle(story.step, group, outcome, field.s.flags))
		4:
			_chibi_pursuit(story, group, outcome)
		5:
			_southern_victory(story, group, outcome)
		6:
			_western_victory(story, group, outcome)
		_:
			if group == 5 and story.step in [Step.LETTER, Step.FERRY] and outcome == "win":
				field.s.flags.retook_city = true
				return
			story.run(Chapter.after_battle(story.step, group, outcome))


# 只暂调我方出战队伍。敌军剩余兵力跟随追击剧情，不能按新遭遇战补满。
static func _chibi_pursuit(story, group: int, outcome: String) -> void:
	var roster = story.roster
	var field = story.field
	match group:
		28:
			roster.deploy_wu()
		29:
			roster.temporary_party([11])
		30:
			roster.temporary_party([3])
	if group in [28, 30] and field.s.flags.has("pursuit"):
		field.s.flags.pursuit.enemy_hp = field.fight.sides[1].map(func(u): return u.hp)
	if group in [28, 29, 30, 31]:
		field.update_walk()
	story.run(Four.after_battle(story.step, group, outcome))


static func _southern_victory(story, group: int, outcome: String) -> void:
	var field = story.field
	var roster = story.roster
	var host = story.host
	if group == 38:
		field.s.flags.done_34 = true
	if group == 44:
		roster.remove_item(0x77)
		field.s.flags.done_42 = true
		_reset_fancheng(host)
	story.run(
		Five.after_battle(
			story.step, group, outcome, field.s.flags, host.people.feast_guests(host).size() > 1
		)
	)


static func _western_victory(story, group: int, outcome: String) -> void:
	var field = story.field
	var host = story.host
	# $924F–$9299 外攻前已写 $6349 的 $02，$A15B 胜利再置 $04。
	# 与蒋琬开门后打赢内城同为 $06，不再触发李严，也不补做蒋琬的入队事件。
	if group == 77:
		field.s.flags.done_78 = true
	if group in [70, 71, 72, 73]:
		field.s.flags.erase("pass_retry_group")
	if group == 93 and field.s.flags.get("done_95", false):
		# 先破伏兵再进安定，补上通常在第 95 战开场写入的吉平复归点。
		field.s.flags.recovery = 24
		field.s.flags.ji_done = true
	if group == 99:
		# $A881 先战辛毗，胜利返回 $A886 才交出渡航书。战败重试仍需此书。
		story.roster.remove_item(0x7f)
	if group == 80:
		host.update_story_pages()
	if group in [62, 63] and story.code == "4C":
		field.s.flags.recovery = 22
	if group in [60, 61, 63]:
		story.run(Six.after_battle(story.step, group, outcome) + Six.yang_invites())
		return
	if group == 112:
		story.run(Six.after_battle(story.step, group, outcome))
		story.lu_report()
		return
	if group == 71 and story.code == "R56-12":
		# $90AE 火起，出门指向燃烧的巴关 (343,858)。
		field.s.flags.pass_burned = true
		if not host.history.is_empty():
			host.history[-1] = [host.by_code["32"], Vector2(7.5, 33.5) * 16, Vector2.UP]
	story.run(Six.after_battle(story.step, group, outcome))
