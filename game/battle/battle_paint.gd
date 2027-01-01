extends "res://game/ui/interface_skin.gd"
const Guide = preload("res://game/battle/strategy_guide.gd")
const Feedback = preload("res://game/battle/battle_feedback.gd")
const Rift = preload("res://game/story/time_rift.gd")
## 沿用一代 BattleView 坐标。原来 256×240 的中心在 (640,360)，宽屏左右对称展开。
const SCALE_STEPS = [10, 40, 100, 200, 300, 400]
# 保留原版 8 个图块的 64 格。外端与数字对齐，只从靠近中线的一端缩短。
const GAUGE_MARKS := 8 * 8
const GAUGE_UNIT := 4
const GAUGE_WIDTH := GAUGE_MARKS * GAUGE_UNIT
const GAUGE_HEIGHT := 21
const GAUGE_OFFSET := 3
const GAUGE_EDGE := 3
const GAUGE_LEFT := 312
const GAUGE_GAP := 1280 - 2 * (GAUGE_LEFT + GAUGE_WIDTH)
const LABEL_WIDTH := 144
const LABEL_GAP := 9
const DOCK_Y = 543
const DOCK_H = 162
const ALL_TARGETS := Rect2(1125, DOCK_Y, 135, 75)
const PORTRAIT_SIZE := 156.
const REPORT_STEP := 38.
const DAMAGE_INK := Color("ff5252")
const TAUNT_INK := Color("ff9166")
const WARD_INK := Color("87e9ff")
const REFLECT_INK := Color("ffdf75")
const RECOVERY_INK := Color("53ed82")
const DialogueMetrics = preload("res://game/ui/dialogue_metrics.gd")
const TextSpeed = preload("res://game/ui/text_speed.gd")
const TermInk = preload("res://game/ui/term_ink.gd")
const MarkedText = preload("res://game/ui/marked_text.gd")
var terms := TermInk.new()
var dialogue_rect := Rect2()
var _dialogue_rows := PackedStringArray()
var _dialogue_page: MarkedText
var _dialogue_font: Font
var _dialogue_run: Chinese.PixelRun
var _dialogue_scale := 1.
var _dialogue_origin := Vector2.ZERO
var _dialogue_ratio := 0.
var _dialogue_x := 0.
var _dialogue_handheld := false
var _report_text := ""
var _report_language := ""
var _report_story := false
var _report_rows := PackedStringArray()


# 只有对白、调查和战报正文使用词名标记，菜单继续按原有选中状态着色。
func setup(control):
	super.setup(control)
	terms.setup(army)


# 日版 $A0BF、$A164。双方共用我军出战武将的最高兵力上限决定刻度。
static func gauge_tier(allies: Array) -> int:
	var peak := 0
	for ally in allies:
		peak = maxi(peak, ally.max_hp)
	var tier := 0
	for limit in [500, 2001, 5001, 10001, 15001]:
		if peak >= limit:
			tier += 1
	return tier


# $E3AE 先向上取整再填 8 个图块，每块 8 格。超过整条容量时仍显示满条。
static func gauge_steps(hp: int, tier: int) -> int:
	var step: int = SCALE_STEPS[tier]
	return clampi((hp + step - 1) / step, 0, GAUGE_MARKS)


func battle_label(x: int, y: int, value, pt: int, ink: Color, align: int, room: int):
	var offset := 3 if ui.pixel else 1
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		text(x + d.x * offset, y + d.y * offset, room, value, pt, INK_EDGE, align)
	text(x, y, room, value, pt, ink, align)


const BATTLE_SLOTS_PER_SIDE := 5
const NUMBER_OUTLINE := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]


# 同一帧内两军共享一套时钟。只记录显示进度，实际兵力由战斗结算维护。
class BattleFrame:
	var action := false
	var scene := false
	var inspecting := false
	var effect := 0
	var effect_progress := -1.
	var advance := 0.
	var event_tick := -1
	var tier := 0
	var tick := 0
	var occupied := 0
	var hits := 0
	var feet := PackedVector2Array()


var _battle_frame := BattleFrame.new()


func battle() -> void:
	var combat = ui.fight
	var stage = ui.ui.battlefield
	var siege = ui.ui.siege
	var view := _battle_frame
	_sample_action(view, combat, siege)
	var opening: bool = (
		siege.part == siege.Part.OPENING or (p.id == "battle_text" and p.extra.get("event", "") == "opening")
	)
	stage.update_scene(combat, ui.clock, opening, 1. - view.advance if view.action else -1.)
	stage.weather.play_sounds(stage, combat, ui.host.sfx)
	var swing = stage.strike
	swing.sample(combat, view.action, 1. - view.advance, view.event_tick, ui.on_front_line, ui.timer)
	if siege.empty_field or combat.fixed == 32:
		stage.show_units(0)
		stage.fire.present(view.feet, 0, 0., false)
		stage.tactics.hide()
		if p.id == "battle_text":
			narration(combat)
		return
	var target: Dictionary = p.extra.units[p.pos] if p.id == "target" else {}
	var chosen: Dictionary = (
		combat.pending() if p.id not in ["play", "result", "battle_text", "inn_battle"] else {}
	)
	for side in 2:
		_draw_side(view, side, chosen, target)
	stage.show_units(view.occupied)
	if view.effect_progress < 0.:
		view.effect_progress = 1. - view.advance
	stage.fire.present(
		view.feet,
		view.hits if view.effect in [1, 2] else 0,
		view.effect_progress,
		combat.large_fire,
		combat.fixed == 0x17 and combat.actor.is_empty()
	)
	stage.tactics.present(view.feet, view.hits, view.effect_progress, view.effect)
	if view.effect:
		combat.tactics_feet = view.feet
	_draw_battle_panel(view, chosen, target)


func _sample_action(view: BattleFrame, combat, siege) -> void:
	view.scene = p.id in ["siege", "retreat"]
	view.inspecting = p.extra.get("inspect", false)
	view.action = p.id == "play"
	view.effect = combat.effect_id() if view.action else 0
	view.feet = PackedVector2Array()
	if view.effect:
		view.feet.resize(2 * BATTLE_SLOTS_PER_SIDE)
	view.hits = 0
	view.occupied = 0
	view.tier = gauge_tier(combat.sides[0])
	view.tick = int(ui.clock * (10. if view.action else 5.)) % 2
	view.advance = clampf(ui.timer / ui.action_duration(), 0., 1.) if view.action else 0.
	view.event_tick = ui.playback_tick() if view.action else -1
	view.effect_progress = -1.
	if view.action and combat.playback.scripted:
		if combat.playback.effect_begin >= 0:
			if (
				view.event_tick < combat.playback.effect_begin
				or view.event_tick >= combat.playback.effect_end
			):
				view.effect = 0
			else:
				view.effect_progress = combat.playback.phase(view.event_tick, 0.)
		if combat.playback.change_at >= 0:
			var elapsed: int = view.event_tick - combat.playback.change_at
			view.advance = clampf(.549 - float(elapsed) / 48., 0., 1.)
	elif (
		view.action
		and combat.playback.ticks
		and (not combat.strikes.is_empty() or not combat.changes.is_empty())
	):
		view.advance = clampf((ui.timer - ui.playback_duration()) / ui.basic_duration(), 0., 1.)


# 日版 $A1E0–$A25F：胜方存活者朝向正面，120 帧内每 8 帧同步换步。
# 不阻塞确认键。提前翻页或播完后停在最后一帧，升级、掉落页不重播。
func _victory_pose(side: int) -> int:
	if p.id != "result" or p.extra.get("victor", -1) != side:
		return -1
	if p.extra.first > 1:
		return 1
	if p.has("text_length"):
		return -1
	var ticks := clampi(floori((ui.clock - p.extra.cheer_start) * 60. + .00001), 0, 120)
	return (ticks / 8) & 1


func _draw_side(view: BattleFrame, side: int, chosen: Dictionary, target: Dictionary) -> void:
	var victory_pose := _victory_pose(side)
	var combat = ui.fight
	var stage = ui.ui.battlefield
	var siege = ui.ui.siege
	var swing = stage.strike
	var enemy := side == 1
	var direction := -1 if enemy else 1
	var advance_row: float = siege.charge_progress(enemy) if view.scene else 0.
	if view.action and enemy and p.extra.has("ambush"):
		advance_row = clampf((ui.ambush_tick() - p.extra.ambush[1]) / 12., 0., 1.)
	var show_side: bool = combat.playback.shown(side, combat.buffs[side].form, view.event_tick)
	var feedback = combat.playback.feedback
	var show_status: bool = not view.scene and p.id not in ["result", "battle_text", "inn_battle"]
	if show_status:
		_draw_army_status(view, side)
	# 出招、阴影、计策和触点均使用本排的脚点。
	var extra: int = stage.head_extra
	for unit in combat.sides[side]:
		var y: int = stage.row_y(unit.slot)
		var slot: int = side * BATTLE_SLOTS_PER_SIDE + unit.slot
		var attacker: bool = view.action and not combat.story_page and is_same(unit, combat.actor)
		var struck: bool = swing.active and is_same(unit, combat.victim)
		var x := _unit_x(view, unit, side, slot, is_same(chosen, unit), attacker, advance_row)
		var footing: int = unit.get("fallen_x", x)
		if unit.has("fallen_span") and unit.fallen_span != stage.span:
			# 倒地后切换窗口比例时，保留相对战场中心的位置，不反复取整。
			footing = 616 + roundi((footing - 616.) * stage.span / unit.fallen_span)
		if (
			not combat.fielded(unit)
			or (view.action and view.advance > .55 and combat.changes.get(slot, 0) > 0)
		):
			x = footing
		# 身体中心取未抖动的脚点，伤害、回复和未命中均从同一位置弹出。
		var center := x + 24
		var middle: int = y + 24 - extra / 2
		if view.action and combat.cue == 0x25 and is_same(unit, combat.victim):
			swing.position = Vector2(x + 24, y)
			swing.hit_frame(false, mini(13, int((1. - view.advance) * 14.)), enemy)
		if struck:
			# 总攻时受击动作与命中图同时出现，命中图留在落点。
			swing.position = Vector2(x + 24, y)
			x += swing.recoil * 3
		elif view.action and combat.playback.spell_impact >= 0 and combat.changes.get(slot, 0) < 0:
			# 全体计策只采样一次抖动，所有实际失兵的阵位同时响应。
			x += swing.recoil * 3
		_mark_effect(view, combat, unit, slot, x, y)
		var hp: int = unit.hp
		if view.action and combat.changes.has(slot):
			var delta: int = combat.changes[slot]
			if struck:
				hp += swing.pending_loss
				delta = -swing.damage
			elif view.advance > .55:
				hp -= delta
			if (struck and delta != 0) or (not struck and view.advance < .55):
				if not struck and combat.playback.spell_impact < 0 and delta < 0 and view.advance > .24:
					x -= direction * 6
				var progress: float = swing.number_progress if struck else 1. - view.advance / .55
				if not struck and combat.playback.scripted and combat.playback.change_at >= 0:
					progress = (view.event_tick - combat.playback.change_at) / 30.
				var label := "伏兵%d" % swing.damage if struck and swing.ambush_hit else ""
				_draw_damage_number(center, middle, delta, progress, label)
		if view.action and show_side:
			_draw_notices(view, combat, slot, center, middle, attacker)
		var standing: bool = (
			hp > 0
			or unit.get("zero_active", false)
			or (struck and swing.pending_hit and combat.changes.get(slot, 1) == 0)
		)
		var status: Dictionary = {}
		if standing and show_status:
			status = feedback.shown(unit, slot, view.event_tick, combat.playback.change_at)
		_draw_unit_status(view, unit, y, hp, enemy, standing, is_same(unit, target), status)
		# 以画面已结算的兵力驱动姿势。连击的最后一击落下才倒地，复活同样跟随读数。
		# 记录倒地时的脚点，排除瞬时受击抖动。退出总攻、变阵和选中复活目标均不挪动。
		if not standing:
			if not unit.has("fallen_x"):
				unit.fallen_x = footing
				unit.fallen_span = stage.span
			x = footing
		elif unit.has("fallen_x"):
			unit.erase("fallen_x")
			unit.erase("fallen_span")
		if show_side:
			view.occupied |= 1 << slot
		var cheering: bool = victory_pose >= 0 and hp > 0
		var control := Feedback.control_pose(status)
		var pose := 4 if control in [36, 39] else 4 + view.tick
		var turned: bool = control in [37, 38] or (view.scene and siege.turned(slot))
		stage.place(
			slot,
			_unit_sheet(unit),
			Vector2(x + 24, y + 48),
			victory_pose if cheering else pose,
			attacker,
			-1 if standing else unit.id,
			not enemy if cheering else turned,
			false,
			control,
			status.has(46)
		)
		if p.id == "target":
			_draw_target_marker(unit, target, side, x, y, standing)


func _unit_sheet(unit: Dictionary) -> Dictionary:
	if unit.has("troop_sheet"):
		return ui.ui.wu.cast.sheet(unit.troop_sheet)
	if unit.has("wu_id"):
		return ui.ui.wu.cast.sheet(unit.wu_id)
	if unit.id == Rift.LIN:
		return ui.host.people.rift_sheet(ui.host)
	return army.sheet(unit.id)


func _unit_x(
	view: BattleFrame,
	unit: Dictionary,
	side: int,
	slot: int,
	chosen: bool,
	attacker: bool,
	advance_row: float
) -> int:
	var combat = ui.fight
	var siege = ui.ui.siege
	var stage = ui.ui.battlefield
	var swing = stage.strike
	var enemy := side == 1
	var x: int = combat.playback.position(side, combat.buffs[side].form, unit.slot, view.event_tick)
	if chosen:
		x += siege.leader_offset() if view.scene else 16
	# FC 总攻左右 OAM 起点为 104、136，脚点中心为 112、144。
	# 按 256 宽的相对位置展开到 1280 宽。致命一击显示前也留在前线。
	var keep_front: bool = ui.result_at_front and (
		(p.id == "result" and p.extra.has("victor"))
		or (p.id == "battle_text" and p.extra.get("event") in ["victory", "loss"])
	)
	var rushing: bool = (
		((ui.on_front_line and view.action) or keep_front)
		and (combat.fielded(unit) or combat.changes.get(slot, 0) < 0)
		and not (enemy and combat.fixed == 29)
	)
	var stride: float = (swing.stride if swing.active else sin(PI * view.advance)) if attacker else 0.
	if attacker and combat.playback.moves.get(side, {}).get("caster", -1) == unit.slot:
		stride = 0.
	elif attacker and combat.playback.scripted:
		stride = combat.playback.item_stride(view.event_tick)
	var front := 640 + roundi((roundi(8 * stride) - 16) * stage.span / 256.) - 24
	if rushing:
		x = front
	else:
		var oam := x + roundi(32 * stride)
		# 散开阵前排原点为 80、160；脚点取 16 像素画格的中点。
		var fc_x: float = 640. + (oam + 8 - 128) * stage.span / 256. - 24.
		x = roundi(lerpf((oam - 23) * 3 + 256, fc_x, stage.compact)) - stage.rank_offset
		if advance_row > 0.:
			x = roundi(lerpf(x, front, advance_row))
	if enemy:
		x = 1280 - 48 - x
	return x


func _mark_effect(view: BattleFrame, combat, unit: Dictionary, slot: int, x: int, y: int) -> void:
	if view.feet.is_empty():
		return
	var delta: int = combat.changes.get(slot, 0)
	var affected := delta > 0 if view.effect in [5, 7] else delta < 0
	# 事件火攻的目标来自当前阵位。赤壁前一波打空的位置仍要播放下一波。
	var scripted_hit: bool = view.effect == 2 and combat.actor.is_empty() and is_same(unit, combat.victim)
	if view.effect == 5 and combat.playback.scripted:
		# 满兵的在场武将也参与全体恢复演出，退场者不参与。
		if combat.group_spell:
			scripted_hit = combat.group_spell.targets.has(slot)
		else:
			scripted_hit = is_same(unit, combat.victim)
	if affected or scripted_hit:
		view.feet[slot] = Vector2(x + 24, y + 48)
		view.hits |= 1 << slot


# y 是对应武将头顶。以单次命中为起点，不开新计时器，也不推迟下一击。
static func number_height(delta: int, progress: float) -> float:
	var t := clampf(progress, 0., 1.)
	if delta > 0:
		return 6. + 41. * (1. - (1. - t) * (1. - .45 * t))
	if delta == 0:
		return 15.
	# 前四成弹到顶点，落下后保留一次短促触地回弹。
	var flight := t / .8 if t < .8 else (t - .8) / .2
	var peak := 32. if t < .8 else 6.
	return 9. + peak * 4. * flight * (1. - flight)


func _draw_notices(view: BattleFrame, combat, slot: int, center: int, middle: int, attacker: bool):
	var play = combat.playback
	for event in play.feedback.notices:
		if event.covers(slot, view.event_tick):
			_draw_damage_number(center, middle, 0, event.progress(view.event_tick), event.label)
			return
	if attacker and combat.cue == 0x24 and combat.actor.get("guard", false):
		_draw_damage_number(center, middle, 0, 1. - view.advance, "防御")
	elif play.miss_slots:
		var swing = ui.ui.battlefield.strike
		var miss: float = play.miss_progress(slot, view.event_tick, swing.missed, swing.number_progress)
		if miss >= 0.:
			_draw_damage_number(center, middle, 0, miss, "未命中")


func _draw_damage_number(x: int, middle: int, delta: int, progress: float, notice := "") -> void:
	if progress > 1.:
		return
	var number := notice if notice else ("+" if delta > 0 else "") + str(absi(delta))
	# 保留原字号和描边，只收短上下行程，避免盖住上一排的兵力条。
	var height := middle + (18. - number_height(-1 if notice else delta, progress)) * .5
	var number_ink := RECOVERY_INK if delta > 0 else (DAMAGE_INK if delta < 0 else WHITE)
	if notice in ["防御", "免击", "免策", "减策", "八卦", "烟遁"]:
		number_ink = WARD_INK
	elif notice in ["嘲骂", "伪退", "心乱", "离间", "疑心", "叛离", "缚杀", "解阵"]:
		number_ink = TAUNT_INK
	elif notice in ["解策", "恢复", "策返"]:
		number_ink = REFLECT_INK
	# 在浅色水面和火光前保留一格深色轮廓，红字与绿色加号都用原字库。
	var opacity := 1. - smoothstep(.78, 1., progress) if delta > 0 else 1.
	number_ink.a = opacity
	for offset in NUMBER_OUTLINE:
		text(x - 62 + offset.x * 3., height + offset.y * 3., 124, number, 24, Color(.09,.07,.15,.9 * opacity), 1)
	text(x - 62, height, 124, number, 24, number_ink, 1)


# 全军状态每侧只画一次。阵眼继续保密，全部使用原战斗字号。
func _draw_army_status(view: BattleFrame, side: int):
	var b = ui.fight
	var play = b.playback
	var tick := view.event_tick
	var form: int = b.buffs[side].form
	if tick >= 0 and play.previous.has(side):
		var move: Dictionary = play.moves.get(side, {})
		if tick < move.get("reset", play.ticks):
			form = play.previous[side]
	var tags: Array[int] = []
	for key in Feedback.TEAM_TAGS:
		if play.feedback.army_active(b, side, key, tick):
			tags.append(key)
	if not form and tags.is_empty():
		return
	var half: int = roundi(ui.ui.battlefield.span * .5)
	var center: int = 640 + (1 if side else -1) * (half / 2)
	var total := tags.size() * 72 + (104 if form else 0)
	var wrap := total > half - 16
	var x := center - (tags.size() * 36 if wrap else total / 2)
	var y := mini(72 if wrap else 55, ui.ui.battlefield.row_y(0) - ui.ui.battlefield.head_extra - 32)
	if form:
		battle_label(center - 54 if wrap else x, y - 42 if wrap else y, army.spell(21 + form).name, 24, GOLD, 1, 106)
		if not wrap:
			x += 104
	for key in tags:
		var label: String = "失防" if key == 42 else Feedback.LABELS[key]
		battle_label(x, y, label, 24, TAUNT_INK if key in [42, 57] else WARD_INK, 1, 72)
		x += 72


func _draw_unit_status(
	view: BattleFrame, unit: Dictionary, y: int, hp: int, enemy: bool, standing: bool, selected: bool, status: Dictionary
) -> void:
	var combat = ui.fight
	var stage = ui.ui.battlefield
	var left: int = roundi(stage.gauge_left)
	var width: int = roundi(stage.gauge_width)
	var bar_x := 1280 - left - width if enemy else left
	var gap: int = stage.label_gap
	var room := LABEL_WIDTH
	if ui.ui.touch.visible and ui.ui.touch.geometry.handheld():
		room = mini(room, floori(left - gap - stage.inset - stage.span * .128))
	var center: int = y + 24 - stage.head_extra / 2
	if not status.is_empty():
		# 只占用姓名和兵数外侧的余白，阵型移动、出招时也不遮挡人物。
		var available := left - gap - ceili(stage.inset) - 8
		var reserved := maxi(80, unit.battle_label.length() * 36)
		room = mini(room, mini(reserved, available - 66))
		_draw_unit_effects(status, enemy, center, left - gap - room - 10, available - room - 10)
	var label_x := 1280 - left + gap if enemy else left - room - gap
	var align := 0 if enemy else 2
	if unit.battle_label:
		var color := TAUNT_INK if status.has(41) else (WHITE if standing else DIM)
		if view.inspecting and selected:
			color = GOLD
		battle_label(label_x, center, unit.battle_label, 36, color, align, room)
	var digits := str(hp)
	var hp_ink := WARD_INK if standing and unit.get("guard", false) and p.id != "result" else WHITE
	battle_label(label_x, y + 61 + stage.foot_gap, digits, 30 if ui.pixel else 27, hp_ink, align, room)
	var ink: int = (0x21 if enemy else 0x25) + view.tier
	if unit.id != Rift.LIN and army.officer(unit.id).terrain == combat.terrain:
		ink = 0x28
	var marks := gauge_steps(hp, view.tier)
	gauge(
		Rect2(bar_x, y + 48 + GAUGE_OFFSET + stage.foot_gap, width, GAUGE_HEIGHT),
		marks / float(GAUGE_MARKS),
		Color(config.palette[ink]),
		enemy,
		GAUGE_EDGE if ui.pixel else 1.,
		GAUGE_MARKS
	)


func _draw_unit_effects(status: Dictionary, enemy: bool, center: int, edge: int, space: int):
	var tags: Array[int] = []
	for key in Feedback.UNIT_TAGS:
		if status.has(key):
			tags.append(key)
	# 每列两项。窄屏或重叠过多时，末格给出其余项数，调查仍显示全表。
	var cols := mini((tags.size() + 1) / 2, maxi(1, (space + 4) / 60))
	if not cols:
		return
	var width := mini(80, (space + 4) / cols - 4)
	var count := mini(tags.size(), cols * 2)
	for i in count:
		var key := tags[i]
		var more := i == count - 1 and count < tags.size()
		var label := "+%d" % (tags.size() - i) if more else Feedback.unit_label(status, key, ui.fight.round_no, true)
		var ink := TAUNT_INK
		if more:
			ink = WHITE
		elif key in [55, 58]:
			ink = REFLECT_INK
		elif key in [46, 60]:
			ink = WARD_INK
		var x := edge - width - (i / 2) * (width + 4)
		if enemy:
			x = 1280 - x - width
		var y := center + (i % 2) * 35
		ui.draw_rect(Rect2(x, y - 15, width, 31), Color("191725ed"))
		ui.draw_rect(Rect2(x, y - 15, width, 31), ink.darkened(.30), false, 1.)
		# 像素模式按可用宽度取字号，短标签也要留出与倒计时相同的上下边距。
		var text_width := mini(width - 8, 46 if label.length() == 2 else 69)
		text(x + (width - text_width) / 2, y, text_width, label, 22, ink, 1)


func _unit_effect_list(target: Dictionary) -> String:
	var effects := PackedStringArray()
	if ui.fight.fielded(target):
		for tag in Feedback.UNIT_TAGS:
			if target.status.has(tag):
				effects.append(Feedback.unit_label(target.status, tag, ui.fight.round_no))
	return "　".join(effects)


func _draw_target_marker(
	unit: Dictionary, target: Dictionary, side: int, x: int, y: int, standing: bool
) -> void:
	var enemy := side == 1
	var direction := -1 if enemy else 1
	var extra: int = ui.ui.battlefield.head_extra
	if is_same(unit, target) or (target.get("all", false) and target.side == side and standing):
		var reach := 72 if unit.get("troop_sheet") == "cavalry" else 57
		var marker := Rect2(x + (reach + extra / 2) * direction, y - extra / 2, 48 if enemy else -48, 48)
		ui.draw_texture_rect(icons.BattleTarget, marker, false)


func _portrait_left() -> int:
	return maxi(163, roundi(ui.ui.battlefield.inset) + 48)


func all_targets_rect() -> Rect2:
	var rect := ALL_TARGETS
	rect.position.x = minf(rect.position.x, 1280. - ui.ui.battlefield.inset - rect.size.x - 16.)
	return rect


func _draw_battle_panel(view: BattleFrame, chosen: Dictionary, target: Dictionary) -> void:
	var combat = ui.fight
	var siege = ui.ui.siege
	# 荥阳馆驿的淡入由住宿事件控制，开战对白结束后才轮到选将下令。
	if p.id == "inn_battle":
		return
	if view.scene:
		siege_messages(siege, chosen)
		if siege.rush_face(0):
			show_captains(combat, siege.rush_face(1))
		return
	if view.action and not combat.story_page:
		if ui.on_front_line and combat.fixed == 40:
			show_captains(combat, true)
			return
		if (
			(ui.on_front_line and combat.fixed == 29)
			or (p.extra.has("ambush") and not combat.actor.is_empty() and combat.tactic == 0)
		):
			return
	if p.id in ["play", "result", "battle_text"]:
		narration(combat)
		return
	if view.inspecting:
		frame(349, DOCK_Y, 582, DOCK_H)
		text(360, 584, 560, ("敌军" if target.side else "我军") + "　" + target.title, 32, GOLD, 1)
		text(360, 620, 560, _unit_effect_list(target), 22, GOLD, 1)
		text(360, 655, 560, "上下选将　左右换边　确定查看", 26, WHITE, 1)
		return
	var stage = ui.ui.battlefield
	var menu: Dictionary = ui.pages[-2] if p.id == "target" else p
	var group: bool = p.id == "target" and p.extra.units.back().get("all", false)
	var targeting: int = p.extra.get("spell_id", 0) if p.id=="target" else 0
	if targeting:
		Guide.selection(self, targeting, target)
	elif menu.id in ["battle", "action"]:
		var has_hint: bool = not ui.info.is_empty()
		var crowded: bool = has_hint and stage.span < 1120.
		if not crowded:
			face(_portrait_left(), DOCK_Y, chosen.id, PORTRAIT_SIZE, true)
		var edge := command_box(menu, crowded)
		if has_hint:
			var width := mini(438, 1280 - ceili(stage.inset) - 16 - edge)
			frame(edge, DOCK_Y, width, DOCK_H)
			text(edge + 22, DOCK_Y + 81, width - 44, ui.info, 26, GOLD, 1)
	else:
		# 选定计策后，窄屏把列表让给施计者头像与「全体」，保留消耗及说明。
		var selected: bool = group and stage.span < 1272.
		if selected:
			face(mini(_portrait_left(), 272), DOCK_Y, chosen.id, PORTRAIT_SIZE, true)
		elif stage.span >= 1000.:
			face(maxi(163, ceili(stage.inset) + 12), DOCK_Y, chosen.id, PORTRAIT_SIZE, true)
		battle_list(menu, selected)
	if group:
		var all_rect := all_targets_rect()
		frame(all_rect.position.x, all_rect.position.y, all_rect.size.x, all_rect.size.y)
		text(all_rect.position.x + 9, all_rect.get_center().y, all_rect.size.x - 18,
			"全体", 27, GOLD if target.get("all", false) else WHITE, 1)


func unit_face(x: float, y: float, unit: Dictionary, edge: float, framed := true):
	var tex: Texture2D
	if unit.has("wu_id"):
		tex = ui.ui.wu.cast.portrait(unit.wu_id)
	elif unit.id == Rift.LIN:
		tex = ui.host.people.portrait(unit.id)
	else:
		tex = army.face(unit.id)
	portrait(x, y, tex, edge, framed, unit.side == 1)


func show_captains(b, both: bool):
	face(_portrait_left(), DOCK_Y, b.sides[0][0].id, PORTRAIT_SIZE, true)
	if both:
		unit_face(1280 - _portrait_left() - PORTRAIT_SIZE, DOCK_Y, b.sides[1][0], PORTRAIT_SIZE)


func siege_messages(siege, chosen: Dictionary):
	# $030 逐行报将，撤退时保留当前出令者头像。这两个窗口都自动消失。
	var show_face: bool = not chosen.is_empty() and siege.show_leader
	if show_face:
		var ratio: float = ui.ui.screen.scale.x
		var corner := DialogueMetrics.snap(Vector2(_portrait_left(), DOCK_Y), ratio)
		face(corner.x, corner.y, chosen.id, roundf(PORTRAIT_SIZE * ratio) / ratio, true)
	var rows: PackedStringArray = siege.lines()
	if rows.is_empty():
		return
	draw_dialogue_rows(rows, -1, maxf(0., _portrait_left() + PORTRAIT_SIZE + 16. - 392.) if show_face else 0.)


func draw_dialogue_rows(rows: PackedStringArray, visible_count := -1, offset_x := 0.):
	if rows.is_empty():
		return
	var font: Font = chinese.pixel_font() if ui.pixel else ui.get_theme_default_font()
	var ratio: float = ui.ui.screen.scale.x
	var density := minf(ratio, 1.)
	var points := PIXEL_SIZE if ui.pixel else maxi(1, roundi(30. * density))
	var handheld: bool = ui.ui.battlefield.span <= 1152.
	if (
		_dialogue_font != font
		or rows != _dialogue_rows
		or _dialogue_ratio != ratio
		or _dialogue_x != offset_x
		or handheld != _dialogue_handheld
	):
		_dialogue_handheld = handheld
		_dialogue_x = offset_x
		_dialogue_ratio = ratio
		_dialogue_font = font
		_dialogue_rows = rows.duplicate()
		_dialogue_page = terms.page(rows)
		var measure := _dialogue_page.measure
		_dialogue_run = (
			chinese.pixel_run(measure, DialogueMetrics.CONTENT_WIDTH, ratio, Chinese.BODY, handheld)
			if ui.pixel
			else null
		)
		if _dialogue_run:
			font = _dialogue_run.font
			points = _dialogue_run.points
			_dialogue_scale = _dialogue_run.scale
		else:
			_dialogue_scale = 1. / density
			for line in measure:
				var width := font.get_string_size(line, 0, -1, points).x
				if width > 0.:
					_dialogue_scale = minf(_dialogue_scale, DialogueMetrics.CONTENT_WIDTH / width)
		var ink := DialogueMetrics.bounds(
			font, points, _dialogue_scale, REPORT_STEP, _dialogue_page.labels, ratio, _dialogue_page.marked
		)
		var panel := DialogueMetrics.snap(Vector2(DialogueMetrics.SIZE.x, PORTRAIT_SIZE), ratio)
		dialogue_rect = Rect2(
			DialogueMetrics.snap(Vector2(640. + offset_x - panel.x * .5, DOCK_Y), ratio), panel
		)
		_dialogue_origin = dialogue_rect.position + DialogueMetrics.text_origin(ink, ratio)
	elif _dialogue_run:
		font = _dialogue_run.font
		points = _dialogue_run.points
	frame(dialogue_rect.position.x, dialogue_rect.position.y, dialogue_rect.size.x, dialogue_rect.size.y)
	ui.draw_set_transform(_dialogue_origin, 0, Vector2.ONE * _dialogue_scale)
	var inks := {}
	for row in rows:
		var tier := Feedback.CRITICAL.find(row)
		if tier > 0:
			inks[row] = [WHITE, WHITE, Color("fff68a"), Color("ffa045"), RED, GOLD][tier]
	_dialogue_page.draw(ui, font, points, REPORT_STEP / _dialogue_scale, WHITE, visible_count, inks)
	ui.draw_set_transform(Vector2.ZERO)


func command_box(menu: Dictionary, crowded: bool) -> int:
	var stage = ui.ui.battlefield
	var width := roundi(lerpf(321., 384., stage.compact))
	var left := maxi(roundi(638.5 - width * .5), _portrait_left() + 192)
	if crowded:
		left = ceili(stage.inset) + 16
	frame(left, DOCK_Y, width, DOCK_H)
	var col := (width - 57) / 2
	for i in menu.rows.size():
		var x: int = left + 24 + col * (i % 2)
		var y: int = 552 + 48 * (i / 2)
		var enabled: bool = ui.MenuInput.grid_enabled(ui, menu, i)
		if i == menu.pos and p.id != "target":
			cursor(x + 18, y + 25)
		var ink := GOLD if i == menu.pos and p.id == "target" else WHITE
		text(x, y + 24, col, menu.rows[i], 27, ink if enabled else DIM, 1)
	return left + width + 12


func battle_list(menu: Dictionary, selected: bool):
	# 最下排的将领、兵力条和手标会伸到 y=530，说明与提示只在指令栏内排版。
	var spells: bool = menu.id == "spell"
	var stage = ui.ui.battlefield
	var margin := ceili(stage.inset) + 12
	var left := maxi(331, margin + 168) if stage.span >= 1000. else margin
	var room := clampi(roundi(stage.span) - 697, 400, 514) if spells else 396
	if spells and p.id == "spell" and menu.extra.spells[menu.pos] in range(21,31):
		ui.cover_window(Color(0.,0.,0.,.64))
		Guide.formation_page(self, menu.extra.spells[menu.pos], 268, 20, true)
	var width := mini(374 if spells else 510, 1280 - margin - left - 12 - room)
	if not selected:
		_draw_battle_list(menu, left, width)
	var x := 440 if selected else left + width + 12
	_draw_battle_hint(menu, spells, x, room)


func _draw_battle_list(menu: Dictionary, left: int, width: int) -> void:
	frame(left, DOCK_Y, width, DOCK_H)
	var book: bool = menu.id == "spell" and menu.extra.has("page_size")
	var first: int = menu.pos / 6 * 6 if book else maxi(0, menu.pos / 2 - 2) * 2
	for i in range(first, mini(first + 6, menu.rows.size())):
		if not ui.MenuInput.grid_enabled(ui, menu, i):
			continue
		var pos := row(Rect2(left + 13, 552, width - 26, 144), (i - first) / 2, 3)
		pos.size.x /= 2
		pos.position.x += (i % 2) * pos.size.x
		var active: bool = i == menu.pos
		var blocked: bool = (
			menu.id == "spell" and menu.extra.spells[i] and not Guide.order_notice(ui.fight, menu.extra.spells[i]).is_empty()
		)
		if active and p.id != "target":
			cursor(pos.position.x + 8, pos.get_center().y)
		text(
			pos.position.x + 26,
			pos.get_center().y,
			pos.size.x - 36,
			menu.rows[i],
			27,
			DIM if blocked else (GOLD if active else WHITE),
			1
		)
	# 复用原菜单的上下箭头，不占指令格。道具栏仍然按行滚动。
	if book and first > 0:
		cursor(left + width / 2 - 10, DOCK_Y + 13, "up", 21, 12)
	if first + 6 < menu.rows.size():
		cursor(left + width / 2 - 10, DOCK_Y + DOCK_H - 13, "Cursor", 21, 12)


func _draw_battle_hint(menu: Dictionary, spells: bool, x: int, room: int) -> void:
	frame(x, DOCK_Y, room, DOCK_H)
	if spells:
		var selected_id: int = menu.extra.spells[menu.pos]
		if selected_id and selected_id not in range(21,31):
			Guide.hint(self, selected_id, x, room)
			return
	line(x + 21, DOCK_Y + 72, room - 42)
	var hint := ""
	if spells:
		var k: int = menu.extra.spells[menu.pos]
		var tp: int = ui.fight.available_tp()
		text(x + 21, DOCK_Y + 39, 98, "策略点", 27, DIM)
		text(x + 123, DOCK_Y + 39, 56, tp, 27, WHITE, 2)
		hint = ui.fight.formation_notice(k)
		if hint:
			text(x + 204, DOCK_Y + 39, 173, menu.rows[menu.pos], 27, GOLD, 2)
		elif k:
			var cost: int = army.spell(k).cost
			text(x + 215, DOCK_Y + 39, 84, "消耗", 27, DIM)
			text(x + 307, DOCK_Y + 39, 70, cost, 27, RED if cost > tp else WHITE, 2)
			hint = Guide.order_notice(ui.fight, k)
			if not hint:
				hint = combat_spell_hint(k, ui.chosen)
		else:
			text(x + 204, DOCK_Y + 39, 173, menu.rows[menu.pos], 27, GOLD, 2)
			if menu.extra.has("books") and menu.pos >= 4:
				var known: int = menu.extra.books[menu.pos - 4]
				hint = "已习得 %d 种" % known if known else "尚未习得"
	else:
		var k: int = menu.extra.items[menu.pos][0]
		text(x + 21, DOCK_Y + 39, room - 42, army.item(k).name, 27, GOLD)
		hint = _combat_item_hint(k)
	var note: String = ui.info if ui.info else hint
	if note:
		text(x + 21, DOCK_Y + 111, room - 42, note, 26, GOLD if ui.info else WHITE, 1)


func _combat_item_hint(k: int) -> String:
	match k:
		0x58, 0x5b:
			return "首击会心升一档，最高五档"
		0x71:
			return "孔明在赤壁借东南风"
		0x6a:
			return "孔明在葫芦谷求雨灭火"
		0x77:
			return "樊城迎战吕布时打开"
		0x3f:
			return "攻击全体敌军，可重复使用"
		0x69:
			return "随机施展一种计策"
	if army.Items.is_cast(k):
		var spell: int = army.Items.route(k, 0).x
		return "对敌军全体施展" + army.spell(spell).name
	if army.Items.target(k) < 0:
		return "战斗中无法使用"
	return item_hint(k)


func item_hint(k: int) -> String:
	return army.item(k).name


func combat_spell_hint(k: int, u: Dictionary) -> String:
	# 恢复、招魂和布阵不经过命中判定。行军菜单也不受上一战影响。
	if (k <= 15 or (k > 30 and k != 52)) and ui.fight.battle_blocks_spell(k):
		return "此战该计策无效"
	if k == 42:
		if ui.fight.fixed < 0:
			return "敌军没有城防"
		if ui.fight.buffs[0].has(42):
			return "敌军已失去城防"
	return spell_hint(k, u)


func spell_hint(k: int, u: Dictionary) -> String:
	if k <= 15:
		var rule: String = Guide.TERRAIN_RULES[army.spell(k).kind] if ui.fight.on_world_map else ""
		return Guide.effect(k) + ("　" + rule if rule else "")
	if k <= 20:
		return "恢复最多 %d 兵力" % (army.spell(k).power * maxi(u.strength, u.iq) / 256)
	if k <= 30:
		return "解除当前阵型" if k == 21 else "布阵需要五人"
	return Guide.effect(k)


func narration(b):
	var result: bool = p.id == "result"
	var message: String = p.title if result else b.message
	var count: int = ui.visible_letters()
	if p.extra.has("ambush") and b.actor.is_empty():
		var tick: int = ui.ambush_tick()
		if tick >= p.extra.ambush[2]:
			return
		count = ui.ui.siege.reveal(message, tick - p.extra.ambush[0]).length()
	elif p.extra.has("notice_duration") and not ui.fast_text:
		count = TextSpeed.timed(message, p.extra.notice_duration - ui.timer, ui.timer)
	elif p.id == "play" and not b.story_page:
		if not b.playback.pages.is_empty():
			var tick: int = ui.playback_tick()
			var index: int = b.playback.page_at(tick)
			message = b.playback.pages[index][1] if index >= 0 else ""
			if index >= 0 and not ui.fast_text:
				count = ui.report_letters(index)
		elif not ui.fast_text and b.changes.is_empty() and not message.is_empty():
			count = TextSpeed.timed(message, ui.action_duration() - ui.timer, ui.timer)
	# 全角空格是原战报换行符。仅在换句、切换语言或分页方式时重新转换、分行。
	if _report_text != message or _report_language != chinese.language or _report_story != b.story_page:
		_report_text = message
		_report_language = chinese.language
		_report_story = b.story_page
		var body := chinese.display(message.replace("　", "\n")).replace("\n", "　")
		_report_rows = body.split("　", false, -1 if b.story_page else 2)
	var lines := _report_rows
	var shift := 0.
	if result and b.ended == "win" and p.extra.get("code") != 0x3b:
		var left := maxi(109, ceili(ui.ui.battlefield.inset) + 14)
		shift = maxf(0., left + 228. + 12. - 392.)
		frame(left, DOCK_Y, 228, 138)
		for i in 2:
			text(left + 20, DOCK_Y + 45 + i * 48, 72, ["金", "经验"][i], 26, DIM)
			text(left + 87, DOCK_Y + 45 + i * 48, 118, [s.gold, s.xp][i], 26, WHITE, 2)
	elif not result and not b.actor.is_empty():
		shift = maxf(0., ui.ui.battlefield.inset + 40. - 212.) * (-1. if b.actor.side else 1.)
	draw_dialogue_rows(lines, count, shift)
	if not result and not b.actor.is_empty() and not lines.is_empty():
		var enemy: bool = b.actor.side == 1
		var edge := dialogue_rect.size.y
		var x := dialogue_rect.end.x + 24. if enemy else dialogue_rect.position.x - 24. - edge
		unit_face(x, dialogue_rect.position.y, b.actor, edge)
	if count < 0 and (result or b.story_page) and not lines.is_empty():
		cursor(dialogue_rect.get_center().x - 10.5, dialogue_rect.end.y - 12, "Cursor", 21, 12)
