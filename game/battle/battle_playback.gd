extends RefCounted
## 只记录当前出手的演出。战斗逻辑不等界面计时，也不为动画再次抽取随机数。
const Items = preload("res://game/battle/combat_items.gd")
const Formation = preload("res://game/battle/formation_rules.gd")
const TextSpeed = preload("res://game/ui/text_speed.gd")
const Feedback = preload("res://game/battle/battle_feedback.gd")
var feedback := Feedback.new()
var miss_slots := 0
var miss_at := -1
var moves: Dictionary = {}
var timeline: Array = []
var sounds: Array = []
var pages: Array = []
var next_sound := 0
var ticks := 0
var effect_begin := -1
var effect_end := -1
var spell_impact := -1
var scripted := false
var change_at := -1
var is_item := false
var item_out := -1
var item_back := -1
var previous := {}
var restoring := false
var stationary := false
var lapses: Array = []
# 每击记录挥击、命中、扣兵、武器动作帧数和伏兵扣兵时点。未触发伏兵时末项为 -1。
var swings: Array = []
const AMBUSH_DELAY := 27
const CRITICAL_WAIT := 30
# 日版 $A9FE–$AA49，$AB33–$AB42。背景卷轴与精灵同步移动，单位是 FC 像素。
const HIT_SHIFT := [Vector2i(-3, 0), Vector2i(-3, 3), Vector2i(0, 3), Vector2i.ZERO]
const RECOIL_TICKS := 8
const SHAKE_AFTER_HIT := 17 + RECOIL_TICKS
var _shake_ticks := PackedInt32Array()
# 战报、音效和特效始终引用原卡帧号。正常战速用分段时钟缩短动作和普攻等待。
const MOTION_STEP := 4
var _motions: Array[Vector3i] = []
var saved_ticks := 0
var _rush_marks: Array[Vector2i] = []


func mark_miss(target: Dictionary):
	miss_slots |= Feedback.bit(target)


func miss_progress(slot: int, tick: int, missed_swing: bool, swing_progress: float) -> float:
	if (miss_slots & (1 << slot)) == 0:
		return -1.
	if missed_swing:
		return swing_progress
	if miss_at < 0 or tick < miss_at or tick >= miss_at + Feedback.NOTICE_TICKS:
		return -1.
	return float(tick - miss_at) / (Feedback.NOTICE_TICKS - 1)


func clear():
	miss_slots = 0
	miss_at = -1
	feedback.clear()
	moves.clear()
	lapses.clear()
	swings.clear()
	_shake_ticks.clear()
	_motions.clear()
	_rush_marks.clear()
	saved_ticks = 0
	timeline.clear()
	previous.clear()
	sounds.clear()
	pages.clear()
	ticks = 0
	effect_begin = -1
	effect_end = -1
	spell_impact = -1
	scripted = false
	change_at = -1
	is_item = false
	item_out = -1
	item_back = -1
	restoring = false
	stationary = false
	next_sound = 0


# 按顺序登记互不重叠的动作。每满 4 帧用 3 帧播完，零头留在该段，避免影响下一段。
func _motion(first: int, end: int) -> void:
	var groups := (end - first) / MOTION_STEP
	_shorten(first, first + groups * MOTION_STEP, groups * (MOTION_STEP - 1))


# 每段只改变播放用时，保留首尾时点。战斗判定、音效和兵力显示共用映射后的同一帧。
func _shorten(first: int, end: int, duration: int) -> void:
	var saved := end - first - duration
	if saved > 0:
		_motions.append(Vector3i(first, saved, duration))
		saved_ticks += saved


func normal_tick(elapsed: int) -> int:
	for motion in _motions:
		if elapsed <= motion.x:
			break
		elapsed += mini(motion.y, ((elapsed - motion.x) * motion.y + motion.z / 2) / motion.z)
	return elapsed


# 总攻不加时。每击独立把报招和扣兵前的等待让给挥击、命中和数字。
# 横坐标是原有总攻进度，纵坐标是演出帧。音效、战报和画面共用同一时点。
func _rush_swing(start: int, swing: int, impact: int, change: int, dodge: bool, armed: bool, ambush: int):
	var end := impact + 62 if dodge else change + 52
	if ambush >= 0:
		end = ambush + 24
	var span := end - start
	_rush_marks.append(Vector2i(start, start))
	_rush_marks.append(Vector2i(start + roundi(span * .12), swing))
	if dodge:
		_rush_marks.append(Vector2i(start + roundi(span * .72), impact))
	else:
		_rush_marks.append(Vector2i(start + roundi(span * (.48 if armed else .17)), impact))
		if ambush >= 0:
			_rush_marks.append(Vector2i(start + roundi(span * .62), change))
			_rush_marks.append(Vector2i(start + roundi(span * .80), ambush))
			_rush_marks.append(Vector2i(start + roundi(span * .98), ambush + 20))
		else:
			_rush_marks.append(Vector2i(start + roundi(span * (.72 if armed else .56)), impact + 14))
			_rush_marks.append(Vector2i(start + roundi(span * (.78 if armed else .64)), change))
			_rush_marks.append(Vector2i(start + roundi(span * .96), change + 20))
	_rush_marks.append(Vector2i(end, end))


func rush_tick(elapsed: int) -> int:
	var prev := Vector2i.ZERO
	for mark in _rush_marks:
		if elapsed < mark.x:
			return prev.y + (elapsed - prev.x) * (mark.y - prev.y) / (mark.x - prev.x)
		prev = mark
	return elapsed


# $3C:BAE3 20 到 2 帧，$28:AF38 1 到 19 帧。切换的只是 $0506 每个精灵的最高位。
# 再次布静寂阵时先完整现身。回合结束失效和战斗中散阵共用现身序列。
func formation(side: int, old: int, now: int, expiry := false, caster := -1):
	if old == now and caster < 0:
		return
	if not previous.has(side):
		previous[side] = old
	var start := ticks
	if old == 8:
		restoring = true
		var delay := 24 if caster >= 0 else 2
		if expiry:
			delay = 12 if timeline.is_empty() else 0
		timeline.append([side, start + delay, false])
		start += Items.data.appear.size()
	if caster >= 0:
		# $A82E 出列，$BAA6 报阵名，$BACE 每位独立行进。散开阵的报阵窗口短一帧。
		var walk := Formation.duration(old, now, caster)
		var reset: int = start + (73 if now == 0 else 74)
		moves[side] = {"old": old, "now": now, "caster": caster, "advance": ticks + 16, "reset": reset}
		ticks = reset + walk + 42 + maxi(0, (walk - 1) / 8)
		if now == 8:
			timeline.append([side, reset + walk, true])
			ticks += Items.data.vanish.size()
	elif now == 8:
		timeline.append([side, start + 82, true])
		ticks = start + 82 + Items.data.vanish.size() + 42
	elif old == 8:
		ticks = start + ((136 if timeline.size() == 1 else 123) if expiry else 84)
	elif old != now:
		moves[side] = {"old": old, "now": now, "caster": -1, "advance": start, "reset": start}
		ticks = start + Formation.duration(old, now, -1) + 42


func position(side: int, form: int, slot: int, tick: int) -> int:
	if tick < 0 or not moves.has(side):
		return Formation.origin(form, slot)
	var move: Dictionary = moves[side]
	if tick < move.reset:
		var base := Formation.origin(move.old, slot)
		if slot != move.caster:
			return base
		return Formation.shift(base, Formation.origin(move.old, slot, true), tick - move.advance + 1)
	return Formation.position(move.old, move.now, move.caster, slot, tick - move.reset + 1)


func shown(side: int, form: int, tick: int) -> bool:
	if tick < 0 or not previous.has(side):
		return form != 8
	var state: bool = previous[side] != 8
	for segment in timeline:
		if segment[0] != side:
			continue
		var index: int = tick - segment[1]
		if index < 0:
			break
		var values: Array = Items.data.vanish if segment[2] else Items.data.appear
		state = bool(int(values[mini(index, values.size() - 1)]))
	return state


# $B6DC 在出列结束后检查免策。上层叫用时已确定成败和实际目标，不再取随机数。
# $A9B8 的特效帧与 $A9BE 后的受击和战报帧是三个阶段，不能拉伸同一段动画。
const Stratagems = preload("res://game/battle/stratagems.gd")
const CLIP_TICKS = [0, 49, 49, 79, 79, 79, 47, 47, 44, 44, 44, 39, 39, 35, 35, 35]


# $D297 以日版页号取当前项目的中文词条。保留报招、成败、战果的次序。
# 计算结果不从中文文本反推，动作变化也不影响随机数。
func report(b, at_tick: int, id: int, item := 0, keep := false, skill := 0, amount := -1, custom := ""):
	var text: String = preload("res://game/story/field_dialogue.gd").system["%x" % id]
	var caster: String = b.actor.get("title", "")
	var enemy: String = b.sides[1][0].title
	var v: Dictionary = b.spell_target if id == 0xdb else b.victim
	var target: String = v.get("title", "")
	var value := 0
	if not v.is_empty() and v.has("slot"):
		value = absi(b.changes.get(v.slot + 5 * v.side, 0))
	if id in [0xa5, 0xb0, 0xde, 0xe3]:
		caster = enemy
	if id == 0xc2:
		target = enemy
	if b.group_spell:
		match id:
			0x27, 0x2c:
				target = "我军" if v.side == 0 else "敌军"
				value = b.group_spell.totals[v.side]
			0x37, 0x38:
				text = b.group_spell.summary(false, v.side)
			0x39, 0x3a:
				text = b.group_spell.losses()
			0xdb:
				if b.spell_reflections > 1:
					target = ("我军" if v.side == 0 else "敌军") + "%d人" % b.spell_reflections
	if amount >= 0:
		value = amount
	if id == 0x7c:
		text = caster + text
	# 疑心、离间、叛离、缚杀的命中页成对排列，双方统一报出受计者和计名。
	elif id >= 0xc6 and id <= 0xcd:
		skill = 36 + (id - 0xc6) / 2
		text = "{target}中了{spell}。"
	if custom:
		text = custom
	if not skill:
		skill = b.tactic
	text = text.format(
		{
			"actor": caster,
			"target": target,
			"item": b.army.item(item).name if item else "",
			"spell": b.army.spell(skill).name if skill > 0 and skill < b.army.db.spells.size() else "",
			"value": value
		}
	)
	var lines := PackedStringArray()
	if keep and not pages.is_empty():
		lines = String(pages.back()[1]).split("　", false)
	# 预留一行容纳五位兵力和长武将名。战报始终使用同一个三行框。
	var added := text.length()
	for part in text.split("\n"):
		while part.length() > 14:
			added += 1
			lines.append(part.left(14))
			part = part.substr(14)
		lines.append(part)
	while lines.size() > 3:
		lines.remove_at(0)
	var body := "　".join(lines)
	# 前几行已经显示过。第三行上滚后也只逐字显示这次追加的内容。
	pages.append([at_tick, body, id, maxi(0, body.length() - added)])


func announce(b, k: int):
	var side: int = b.actor.side
	var delay: int = Items.data.appear.size() if previous.get(side, 0) == 8 else 0
	pages.append([0, ""])
	report(b, delay + 24, 0xa4 + side if k == 21 else 0xa2)
	if not b.spell_success:
		scripted = true
		item_out = 16
		# $BA67 先结束旧静寂阵。等到出列完毕才开始现身，随后才查五人条件。
		for segment in timeline:
			segment[1] = 24
		ticks = delay + (173 if delay else 172)
		item_back = ticks - 18
		report(b, delay + 74, 0xa9, 0, true)


# $9F8C 先报免策、免击失效，再进入 $A041 的静寂阵倒计时。
func lapse(side: int, k: int):
	lapses.append([ticks + 18, side, k])
	ticks += 127 if k == 33 else 128


func restrained(b, recovered: int):
	scripted = true
	stationary = true
	item_out = -1
	ticks = 26
	pages.append([0, ""])
	if recovered:
		feedback.recovery_at = 15
		feedback.add(Feedback.bit(b.actor), 15, "恢复")
		report(b, 15, 0xaf, 0, false, recovered)
		ticks = 135


func expired(b):
	pages.append([0, ""])
	for e in lapses:
		report(b, e[0], 0xb0 if e[1] else 0xb1, 0, false, e[2])
	if not lapses.is_empty() and timeline.is_empty():
		ticks += 12
	for i in timeline.size():
		var part: Array = timeline[i]
		report(b, part[1] + (205 if i == 0 else 204), 0xa4 + part[0])


# $9D43 → $A8AB。武器动作、伤害写回、战报与退场各走自己的时点。
# 每击引用一次战斗结果。没有触发的攻击（免击和八卦闭门）不播放动作和音效。
static var poses: Array = preload("res://data/battle/attack.json").data.poses


func lost(b, at_tick: int):
	var side: int = b.actor.side
	if side:
		sounds.append([at_tick - 5, 0x3a])
	report(b, at_tick, 0x39 + side, 0, true)


func physical(b, attempts: Array, critical_item: bool, follow: bool, redirected: bool, counter := false):
	var u: Dictionary = b.actor
	var ranged: bool = b.army.officer(u.id).weapon == 4
	const XuShu = preload("res://game/state/xu_shu.gd")
	var frames: int = int(poses[XuShu.BASE if u.id == XuShu.ID else u.id]) * 10 if u.side or u.weaponId else 0
	var more: bool = not b.queue.is_empty() and b.queue[0].get("cmd", {}).get("action", "") == "strike_next"
	var caster_down: bool = not b.fielded(u)
	scripted = true
	is_item = critical_item
	item_out = -1 if follow else (65 if is_item else 64)
	var page := 0 if follow else 15
	_shorten(0, page, 3)
	for j in attempts.size():
		var index: int = attempts[j]
		var second: bool = j != 0 or follow
		var hit: Vector2i = b.strikes[index] if index >= 0 else Vector2i.ZERO
		var dodge := hit.x == 0x3d
		var crit: bool = b.is_critical(hit.x)
		var last := j == attempts.size() - 1 and not more
		if is_item and not second:
			report(b, page, 0xe, b.tactic)
		else:
			var label := "{actor}发起反击！" if counter else ""
			if b.pursuing:
				label = "雌雄双剑！{actor}追击！"
			report(b, page, 0x32, 0, false, 0, -1, label)
		var swing := page + (50 if second else (65 if is_item else 58))
		if dodge:
			swing -= 1
		elif redirected and index >= 0:
			swing += 1
		# 报招后直接出列。连击时已经站在前排，只需衔接下一击。
		if second:
			_shorten(page, swing, 8)
		else:
			_shorten(page, item_out, 12 if is_item else 8)
			_motion(item_out, item_out + 8)
		if index < 0:
			feedback.add(Feedback.bit(b.victim), swing, feedback.blocked, 20)
			page = swing + 7
			ticks = swing + 20
			continue
		var impact := swing + (frames if frames else 2)
		_motion(swing, impact)
		var change := impact + 63
		var detail: Vector2i = b.strike_details[index]
		# 在原战报等待内分两次扣兵。会心的 30 帧等待在普通速度下缩为 1 帧。
		var ambush := -1
		if detail.y:
			ambush = change + AMBUSH_DELAY + (CRITICAL_WAIT - 1 if crit else 0)
		swings.append([swing, impact, change, frames, ambush])
		_rush_swing(page, swing, impact, change, dodge, frames > 0, ambush)
		if dodge:
			sounds.append([swing, 0x3d])
			report(b, swing, 0x33, 0, true)
			page = swing + 85 + frames
			ticks = swing + 99 + frames
			_shorten(impact + 2, ticks - 18 if last and not caster_down else page, 18)
			continue
		sounds.append([swing, 0x25 if ranged else hit.x])
		sounds.append([impact, 0x26 if ranged else 0x27])
		# 命中图和武将的八步抖动结束后才震屏。按出手方判断，八卦反击也沿用该方向。
		_motion(impact, impact + 17)
		if u.side == 1:
			_shake_ticks.append(impact + SHAKE_AFTER_HIT)
		_shorten(impact + SHAKE_AFTER_HIT, change, 1)
		var result_tick := change + (20 + CRITICAL_WAIT if crit else 1)
		if crit:
			report(b, change, 0x34 + int(u.side), 0, true, 0, -1, Feedback.CRITICAL[detail.x])
			_shorten(change + 20, result_tick, 1)
		var damage_id := 0x37 + int(u.side)
		var number_end := result_tick + 19
		if ambush >= 0:
			report(b, change, damage_id, 0, true, 0, hit.y - detail.y, "{target}损失{value}兵")
			report(b, ambush, damage_id, 0, true, 0, detail.y, "伏兵再伤{value}兵")
			number_end = ambush + 20
		else:
			report(b, result_tick, damage_id, 0, true, 0, hit.y)
		var fallen: bool = j == attempts.size() - 1 and not b.fielded(b.victim)
		if fallen:
			lost(b, result_tick + 60)
			_shorten(number_end + 1, result_tick + 60, 4)
			_shorten(result_tick + 60, result_tick + 110, 24)
		page = result_tick + (117 if fallen else 60)
		ticks = result_tick + (130 if fallen else 73)
		if not fallen:
			# 普通命中留满 20 帧伤害数字，下一击和换人都从战报后接手。
			_shorten(number_end, ticks - 18 if last and not caster_down else page, 1)
		if fallen and not previous.is_empty():
			collapse(b, result_tick + 110, last)
			page = ticks
		if caster_down:
			ticks -= 8
	if more:
		ticks = page
	elif not caster_down:
		item_back = ticks - 18
		_motion(item_back, item_back + 8)
		_shorten(item_back + 8, ticks, 2)


# 一次指令共用一次出列、施展、受击和收手。各槽位从同一个 change_at 读取兵力。
func spell(combat, spell_id: int, item := 0) -> void:
	scripted = true
	is_item = item != 0
	var crossbow := item == Items.CROSSBOW
	var start := _spell_intro(combat, spell_id, item, crossbow)
	if spell_id == 29:
		_formation_spell(combat, start)
		return

	# 只到施计者出列站定。报成败、策返、序列动画和兵力变化均按原节奏播放。
	var intro := 15 if is_item else start
	_motion(0, intro)
	_motion(intro, item_out)
	_motion(item_out, item_out + 8)
	if not crossbow:
		var label := "雌雄双剑！再施{spell}！" if combat.pursuing else ""
		report(combat, start, 0x7c, 0, false, 0, -1, label)
		start += 58 if not is_item else 50

	# 免策、复活、落空的处理顺序与战斗结算一致。恢复计只在成功时显示补兵。
	var formation_ticks := ticks
	if combat.spell_gate == Stratagems.Gate.BLOCKED:
		ticks = start + (21 if is_item and not crossbow else (20 if crossbow else 19))
		feedback.ward(combat, start, ticks - start)
	elif spell_id == 52:
		_revive(combat, start)
	elif not combat.spell_success:
		_failed_spell(combat, start)
	elif spell_id >= 16 and spell_id <= 20:
		_heal(combat, start)
	else:
		sounds.append([start, 0x34])
		report(combat, start, 0xa8, 0, true)
		if spell_id > 20 and spell_id not in [47, 56, 59]:
			_status_spell(combat, spell_id, start, formation_ticks)
		else:
			_damage_spell(combat, spell_id, start, crossbow, formation_ticks)

	# 成功撤退时不会再显示道具收回。
	if spell_id != 43 or not combat.spell_success:
		if not combat.actor.is_empty() and not combat.fielded(combat.actor):
			ticks -= 8
		else:
			item_back = ticks - 18
			_motion(item_back, item_back + 8)


func _spell_intro(combat, spell_id: int, item: int, crossbow: bool) -> int:
	item_out = 66 if is_item and spell_id == 10 else 65
	if not is_item:
		return 16
	report(combat, 15, 0xe, item)
	sounds.append([item_out + 8, 0x2c])
	return 98 if crossbow or spell_id == 10 else 97


func _formation_spell(combat, start: int) -> void:
	var reveal: int = Items.data.appear.size() if previous.get(combat.actor.side, 0) == 8 else 0
	if combat.spell_success:
		for segment in timeline:
			segment[1] += 73
		for move in moves.values():
			move.advance += 49
			move.reset += 73
		ticks += 73
	else:
		for segment in timeline:
			segment[1] = start
		ticks = 246 + reveal
		item_back = ticks - 18
	report(combat, start + reveal, 0xa2)
	if not combat.spell_success:
		report(combat, start + reveal + 50, 0xa9, 0, true)


func _revive(combat, start: int) -> void:
	sounds.append([start, 0x34])
	if combat.spell_success:
		sounds.append([start + 1, 0x37])
		report(combat, start + 71, 0x28, 0, true)
		report(combat, start + 178, 0xe6, 0, true)
		effect_begin = start + 120
		effect_end = effect_begin + 47
		change_at = start + 175
	ticks = start + (247 if combat.spell_success else 22)


func _failed_spell(combat, start: int) -> void:
	if miss_slots:
		miss_at = start
	if combat.spell_gate == Stratagems.Gate.TEST:
		sounds.append([start, 0x34])
	report(combat, start, 0xa9, 0, true, 0, -1, combat.strategy_result)
	ticks = start + (99 if is_item else 98)


func _heal(combat, start: int) -> void:
	sounds.append([start + 1, 0x33])
	change_at = start + 3
	var full: bool = combat.victim.hp == combat.victim.max_hp
	if combat.group_spell:
		full = combat.group_spell.full
	report(combat, start + (13 if full else 12), 0x2c if full else 0x27, 0, true)
	effect_begin = start + 64
	effect_end = effect_begin + 14
	ticks = start + (104 if is_item else 105)


const STATUS_TICKS := {34: 121, 35: 126, 43: 100, 44: 121, 46: 121}


func _status_spell(combat, spell_id: int, start: int, formation_ticks: int) -> void:
	if spell_id in Stratagems.EXPANDED:
		report(combat, start + 50, 0xa8, 0, true, spell_id, -1, combat.strategy_result)
	else:
		report(combat, start + 50, 0xbc + 2 * (spell_id - 31) + int(combat.actor.get("side", 0)), 0, true)
	change_at = start + 50
	feedback.applied(combat, spell_id, change_at)
	ticks = start + int(STATUS_TICKS.get(spell_id, 120))
	if spell_id == 35 and formation_ticks:
		collapse(combat, start + 106, true)
	if spell_id == 48:
		for segment in timeline:
			segment[1] = start + 100
			ticks += Items.data.appear.size()
		for move in moves.values():
			move.reset = start + 100
			ticks += Formation.duration(move.old, move.now, -1)


func _damage_spell(combat, spell_id: int, start: int, crossbow: bool, formation_ticks: int) -> void:
	var reflected: bool = combat.spell_reflections > 0
	var fallen: bool = not combat.victim.is_empty() and not combat.fielded(combat.victim)
	if combat.group_spell:
		fallen = combat.group_spell.fallen[0] + combat.group_spell.fallen[1] > 0
	sounds.append([start + 49, 0x1f + int(combat.actor.get("side", 0))])
	if reflected:
		feedback.reflect_at = start + 50
		feedback.add(feedback.reflect_slots, feedback.reflect_at, "策返")
		report(combat, start + 50, 0xdb, 0, true)
	var offset := 0
	if reflected:
		offset = 118 if is_item and not crossbow else 117
	var impact := start + 50 + offset
	var clip: int = {56: 5, 59: 15}.get(spell_id, spell_id)
	if not crossbow and clip <= 15:
		sounds.append([impact, combat.cue])
		effect_begin = impact + 1
		effect_end = effect_begin + int(CLIP_TICKS[clip])
		impact = effect_end + 1 + (2 if clip in [11, 12] else int(clip >= 13))
	# 只有命中的伤害计走 $A9BE。群体同屏演出共用一次震动，策返仍看施计方。
	spell_impact = impact
	if combat.actor.get("side", 0) == 1:
		_shake_ticks.append(impact + RECOIL_TICKS)
	change_at = impact + 44
	if miss_slots:
		miss_at = change_at
	report(combat, impact + 45, 0x37 + int(combat.actor.get("side", 0)), 0, true)
	# $AA84 阵亡另有退场和报告。名字长度和画面刷新会让下一页的等待相差一两帧。
	var tail := 73
	if (spell_id in [6, 7] or (spell_id == 47 and not is_item)) and not reflected:
		tail = 74
	if fallen:
		tail += 58
	if reflected:
		tail += 6
	ticks = impact + 45 + tail
	# 反弹击退施术者时，多出的六帧在退场页之前。
	if fallen:
		lost(combat, impact + 105 + (6 if reflected else 0))
	if formation_ticks:
		collapse(combat, impact + 155 + (6 if reflected else 0), true)


# $9E33 / $9E71 在受击退场之后检查人数。先播现身或报散阵，再让健在者归位。
# 解阵计 $B9F2 有自己的等待和战报，不经过这里。
func collapse(b, at_tick: int, last: bool):
	if previous.is_empty():
		return
	# 同一击可能因策返造成两军同时散阵，归位和现身都从这次受击结束时开始。
	var finish := 0
	for side in previous:
		var old: int = previous[side]
		if old == 8:
			for segment in timeline:
				if segment[0] == side:
					segment[1] = at_tick + 2
			finish = maxi(finish, at_tick + 273)
		else:
			moves[side].reset = at_tick + 66
			var walk := 0
			for u in b.live(side):
				walk = maxi(walk, absi(Formation.origin(old, u.slot) - Formation.origin(0, u.slot)) / 2)
			finish = maxi(finish, at_tick + 84 + walk)
	# 先报普通散阵，再报静寂阵现身。同一帧的两条报告保留在同一页。
	for veil in [false, true]:
		for side in previous:
			if (previous[side] == 8) == veil:
				var when := at_tick + (207 if veil else 17)
				report(b, when, 0xa4 + side, 0, not pages.is_empty() and pages.back()[0] == when)
	ticks = finish if last else finish - 12


func supplies(b, item: int, spent: int, cue: int):
	scripted = true
	is_item = true
	item_out = 65
	report(b, 15, 0xe, item)
	match item:
		0x5e:
			ticks = 102
			if not b.jp_orders:
				sounds.append([73, 0x34])
		0x5f, 0x60, 0x61:
			ticks = 164
			if not b.jp_orders:
				sounds.append([83, 0x33])
			report(b, 83, 0xe9 if spent < 30 else 0xe8, 0, true)
		_:
			if not cue:
				ticks = 152
				report(b, 73, 0xf, 0, true)
			elif item == 0x62:
				sounds.append([73, 0x37])
				report(b, 143, 0x28, 0, true)
				effect_begin = 192
				effect_end = 239
				change_at = 247
				ticks = 280
			else:
				sounds.append([73, 0x33])
				report(b, 85, 0x2c if b.victim.hp == b.victim.max_hp else 0x27, 0, true)
				change_at = 75
				effect_begin = 136
				effect_end = 150
				ticks = 185
	item_back = ticks - 18


# 出列一次，连续处理目标时不反复退回。FC 的向前一步是 16 像素。
func item_stride(tick: int) -> float:
	if stationary:
		return 0.
	if item_out >= 0 and tick < item_out + 8:
		return clampf((tick - item_out + 1) / 16., 0., .5)
	if item_back >= 0 and tick >= item_back:
		return maxf(0., (item_back + 7 - tick) / 16.)
	return .5


func page_at(tick: int) -> int:
	for i in range(pages.size() - 1, -1, -1):
		if tick >= pages[i][0]:
			return i
	return -1


func text_at(tick: int, default_text: String) -> String:
	var index := page_at(tick)
	if index >= 0:
		return pages[index][1]
	return "" if not pages.is_empty() else default_text


# 从原卡帧号反查实际播放时间。战报和震屏共用同一套普通、总攻变速映射。
func _event_time(target: int, duration: float, normal: bool, rush: bool) -> float:
	var span := ticks - saved_ticks if normal else ticks
	if not span or not target:
		return 0.
	if not normal and (not rush or swings.is_empty()):
		return duration * target / span
	var low := 0
	var high := span
	while low < high:
		var mid := (low + high) / 2
		var mapped := normal_tick(mid) if normal else rush_tick(mid)
		if mapped < target:
			low = mid + 1
		else:
			high = mid
	return duration * low / span


func screen_shift(remaining: float, duration: float, normal: bool, rush: bool, fast: bool) -> Vector2i:
	if _shake_ticks.is_empty() or remaining <= 0. or duration <= 0.:
		return Vector2i.ZERO
	# 原版四个位置走两轮，普通每步四帧，总攻每步两帧。快速模式按一帧一步采样。
	# 用实际经过的时间取样，与扣兵、红字和归位并行，避免缩短攻击等待时把震屏一并跳过。
	var hold := 1 if fast else (2 if rush else 4)
	for i in range(_shake_ticks.size() - 1, -1, -1):
		var start := _event_time(_shake_ticks[i], duration, normal, rush)
		if rush:
			# 总攻末段的时间很短，允许与命中图或计策特效的尾段重合。
			var latest := duration - 8. * hold / 60.
			if start > latest:
				var earliest := (
					maxi(0, effect_begin) if swings.is_empty() else _shake_ticks[i] - SHAKE_AFTER_HIT
				)
				start = maxf(latest, _event_time(earliest, duration, normal, rush))
		var age := floori((duration - remaining - start) * 60. + .00001)
		if age >= 0:
			return HIT_SHIFT[(age / hold) % 4] if age < 8 * hold else Vector2i.ZERO
	return Vector2i.ZERO


func report_letters(index: int, elapsed: float, duration: float, normal := false, rush := false) -> int:
	var page: Array = pages[index]
	# 兵力变化和回复从结算帧起完整可见。
	if page.size() < 4 or page[2] in [0x27, 0x28, 0x2c, 0x37, 0x38]:
		return -1
	var start := _event_time(page[0], duration, normal, rush)
	var end := (
		_event_time(pages[index + 1][0], duration, normal, rush) if index + 1 < pages.size() else duration
	)
	return TextSpeed.timed(page[1], elapsed - start, end - elapsed, page[3])


func audio(tick: int, sfx):
	while next_sound < sounds.size() and sounds[next_sound][0] <= tick:
		sfx.play(sounds[next_sound][1])
		next_sound += 1


func phase(tick: int, ordinary: float) -> float:
	if not scripted or effect_begin < 0:
		return ordinary
	return clampf(float(tick - effect_begin) / maxi(1, effect_end - effect_begin), 0., 1.)
