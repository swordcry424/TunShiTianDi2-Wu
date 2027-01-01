extends ColorRect
## 徐州围城、战前对白、两军入场与撤退。以日版 $9535、$E2C4 为准。
## 计时分别从遇敌消隐结束或关闭战前对白起算。
enum Part { IDLE, GATE, OPENING, MUSTER, RETREAT }
const Battle = preload("res://game/battle/battle.gd")
const Fade = preload("res://game/rendering/screen_fade.gd")
const Dialogue = preload("res://game/battle/battle_dialogue.gd")
const TextSpeed = preload("res://game/ui/text_speed.gd")
static var rules: Dictionary = Dialogue.source.muster
static var leaders := PackedInt32Array(rules.leaders)
# 黑幕合拢后立即亮起；战前对白结束时只用极短的暗转让两军入场。
const REVEAL := 9
const INTRO := REVEAL + 1
const CHANGE := 4
var appear := PackedInt32Array()
var music_frame := 0
var clear_frame := 0
var order_frame := 0
var portrait_frame := -1
var charge_frame := -1
var rush_faces := Vector2i(-1, -1)
var first_move := -1
var ambush := PackedInt32Array()
var blackout := 0
var spoken := false
var at_inn := false
var show_leader: bool:
	get:
		return (
			part == Part.RETREAT or (part == Part.MUSTER and portrait_frame >= 0 and frame >= portrait_frame)
		)
const TURN_START := 63
const TURN_GAP := 6
var ui
var field
var host
var part := Part.IDLE
var ticks := 0.
var frame: int:
	get:
		return floori(ticks + .00001)
var turns: Array[int] = []
var return_frame := 0
var siege_return := false
var messages := PackedStringArray()
var empty_field: bool:
	get:
		return part == Part.OPENING or (part == Part.MUSTER and not at_inn and frame <= blackout)


func setup(front):
	ui = front
	field = ui.field
	host = ui.host
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()


func start(next: Part):
	part = next
	ticks = 0.
	Fade.cover(self, 0.)
	if next == Part.GATE:
		ui.change(ui.Mode.SIEGE)
	elif next != Part.IDLE:
		field.pages.clear()
		field.go("retreat" if next == Part.RETREAT and not siege_return else "siege", "", [], Callable())


func leave_city():
	start(Part.GATE)
	host.refresh()


# 赤壁船队追击时沿用剧情战曲，华容道只有阵前对话，沿用地图曲。
# $C740 遇到同曲不会重新起奏。其他战斗仍等列阵后再起战斗曲。
func pause_music(group: int):
	if ui.campaign.chapter == 4 and group in [29, 32] and ui.campaign.battle_allowed(group):
		return
	host.bgm.stop()


func opening():
	# 有对白先显战场背景；无对白直接进入列阵，只淡入一次。
	pause_music(field.fight.fixed)
	ui.battlefield.show_units(0)
	start(Part.OPENING)
	Fade.cover(self, 1.)
	# 没有战前对白时原卡一直黑屏到两军淡入，不闪出空战场。
	# 东征共用战号 127，阵前对白由该场的剧本给出，不查主线的战号表。
	if not ui.wu.is_event(field.fight.fixed) and ui.campaign.battle_keys(field.fight.fixed, "opening").is_empty():
		field.open_battle()


func track() -> int:
	var g: int = field.fight.fixed
	# 灭吴诸战共用一个组号，建业城门和宫门用决战曲。
	if ui.wu.is_event(g):
		return int(rules.chief) if ui.wu.wave in ["n17","n18"] else host.bgm.WU_BATTLE
	if g in leaders:
		return int(rules.chief)
	if g >= 0:
		return int(rules.fixed)
	return int(rules.officer if field.fight.sides[1][0].id < rules.troops else rules.patrol)


# 只在标题图鉴中试听。旧图鉴只存最后一次兵力和地点，按同一套战役表找代表战。
func gallery_track(unit: Dictionary) -> int:
	if unit.has("wu_id"):
		# 江东武将借用原有动作，不能按借来的武将编号找战役。
		return int(rules.chief) if unit.wu_id == "sun" or unit.get("palace_battle", false) else host.bgm.WU_BATTLE
	var foe: Dictionary = unit.get("defeated", unit)
	var recorded = foe.get("battle_music")
	if recorded is int and recorded in host.bgm.BATTLE_TRACKS:
		return recorded
	var id: int = foe.id
	var battles: Array = field.army.db.battles
	for group in leaders:
		if id in battles[group]:
			return int(rules.chief)
	for group in battles.size():
		if group != 16 and id in battles[group]:
			return int(rules.fixed)
	return int(rules.officer)


func muster(inn := false, scripted_opening := -1):
	# $E11F 对所有已填的槽置 $80。追击中 $67B0 交回的兵力可能为零，
	# 不会把下一名将领的报到截掉。只有相邻同名兵种才合为一条。
	var b = field.fight
	spoken = field.current.get("id") in ["battle_text", "confirm"]
	at_inn = inn
	messages.clear()
	var prior := ""
	for u in b.sides[1]:
		if u.title != prior:
			messages.append(ui.campaign.text_all[rules.notice].replace("{actor}", u.title))
		prior = u.title
	# 固定战按日版逐组读取。白马坡两次开场不同，馆驿此前已处理 #156 和淡入。
	var tag: String = "8-wen" if b.fixed == 8 and spoken else str(b.fixed)
	var row: Dictionary = rules.timing.get(tag, {})
	if row and (row.lines.size() != messages.size() or (not inn and (row.blackout > 0) != spoken)):
		row = {}
	var patrol: bool = b.fixed == Battle.RANDOM_ENCOUNTER and not at_inn
	blackout = CHANGE if spoken and not at_inn else 0
	music_frame = 0 if at_inn else blackout + REVEAL
	appear.clear()
	for i in messages.size():
		var offset := 5 + i * 49 + 19 * int(i / rules.lines)
		if row:
			offset = int(row.lines[i])
		# 普通遭遇合并同名敌军。按中文字数留出完整报到时间，翻页前多留半行。
		if patrol:
			offset = 2 if i == 0 else appear[-1] - music_frame + maxi(12, messages[i - 1].length() * 2 + 3)
			if i == int(rules.lines):
				offset += 9
		appear.append(music_frame + offset)
	var finish := (
		music_frame + int(row.done) if row else appear[-1] + 49 + 19 * int(messages.size() == rules.lines)
	)
	if patrol:
		finish = appear[-1] + maxi(17, messages[-1].length() * 2 + 6)
	clear_frame = finish + (4 if patrol else (int(row.clear) if row else 21))
	if scripted_opening >= 0:
		first_move = scripted_opening
	else:
		first_move = b.opening(b.rand(64)) if not b.ended else Battle.Opening.NORMAL
	portrait_frame = -1
	charge_frame = -1
	rush_faces = Vector2i(-1, -1)
	ambush.clear()
	match first_move:
		Battle.Opening.ENEMIES:
			ambush = (
				PackedInt32Array(row.ambush) if row and row.ambush else PackedInt32Array([27, 78, 129, 139])
			)
			order_frame = finish + ambush[0]
		Battle.Opening.RUSH, Battle.Opening.PURSUIT:
			charge_frame = finish + (int(row.auto[0]) if row and row.auto else 23)
			order_frame = (
				finish
				+ (
					int(row.auto[1])
					if row and row.auto
					else (47 if first_move == Battle.Opening.PURSUIT else 65)
				)
			)
			if row and row.auto and row.auto[2]:
				rush_faces = Vector2i(finish + int(row.auto[2]), finish + int(row.auto[3]))
		_:
			if not b.ended:
				portrait_frame = (
					finish + (4 if patrol else (int(row.portrait) if row and row.portrait else 33))
				)
			order_frame = finish + (12 if patrol else (int(row.menu) if row and row.menu else 44))
	start(Part.MUSTER)
	if at_inn:
		host.bgm.enter_battle(track())
	elif not spoken:
		Fade.cover(self, 1.)


# $9AC6 和 $9ADA 是强攻时常驻的主将头像。追击和偷袭只移动一侧，没有这对头像。
func rush_face(side: int) -> bool:
	return part == Part.MUSTER and rush_faces[side] >= 0 and frame >= rush_faces[side]


func charge_progress(enemy: bool) -> float:
	if part != Part.MUSTER or charge_frame < 0 or (enemy and field.fight.fixed == 29):
		return 0.
	return clampf((frame - charge_frame) / 12., 0., 1.)


func retreat(from_siege: bool):
	# $9BC1 按当前出阵顺序逐个清除横向翻转位。阵亡槽保留倒地帧，不占六帧。
	siege_return = from_siege
	turns.clear()
	for u in field.fight.live(0):
		turns.append(u.slot)
	return_frame = TURN_START + turns.size() * TURN_GAP
	start(Part.RETREAT)


func turned(slot: int) -> bool:
	if part != Part.RETREAT:
		return false
	var i := turns.find(slot)
	return i >= 0 and frame >= TURN_START + i * TURN_GAP


func leader_offset() -> int:
	if part == Part.RETREAT:
		return maxi(0, 16 - frame * 2)
	if part == Part.MUSTER and portrait_frame >= 0:
		return clampi(2 * (frame - portrait_frame), 0, 16)
	return 0


func reveal(line: String, elapsed: int) -> String:
	if field.fast_text:
		return line
	return line.left(TextSpeed.at_frame(line, elapsed))


func lines() -> PackedStringArray:
	var page := PackedStringArray()
	if part == Part.RETREAT and frame >= 13:
		page.append(reveal(field.chinese.display(field.fight.result), frame - 13))
	elif part == Part.MUSTER and frame >= music_frame and frame < clear_frame:
		var start_at := 0
		if messages.size() > rules.lines and frame >= appear[int(rules.lines)]:
			start_at = int(rules.lines)
		for i in range(start_at, messages.size()):
			if frame < appear[i]:
				break
			page.append(reveal(field.chinese.display(messages[i]), frame - appear[i]))
	return page


func advance(dt: float):
	var previous := frame
	ticks += dt * 60.
	match part:
		Part.GATE:
			# $BE5D 切图。按原门表回到城门，$8652 至 $951C 停留 26 帧。
			Fade.cover(self, Fade.blackout(ticks, 0., 14., 66., 82.))
			if previous < 14 and frame >= 14:
				host.arrive()
				host.bgm.stop()
				host.refresh()
			if previous < 82 and frame >= 82:
				host.bgm.return_to_map()
			if frame >= 108:
				start(Part.IDLE)
				ui.change(ui.Mode.FIELD)
				ui.campaign.arrived("02", true)
		Part.OPENING:
			Fade.cover(self, 1. - Fade.rise(ticks, 0., REVEAL))
			if previous < INTRO and frame >= INTRO:
				field.open_battle()
		Part.MUSTER:
			if not at_inn:
				Fade.cover(self, Fade.blackout(ticks, 0., blackout, blackout, music_frame))
				if previous < music_frame and frame >= music_frame:
					host.bgm.enter_battle(track())
			if frame >= order_frame:
				start(Part.IDLE)
				field.opening_turn(first_move, ambush)
		Part.RETREAT:
			# $B940 → $A291 → $D0A4。地图曲先恢复，徐州城门亮起后才执行 $F245。
			var elapsed := frame - return_frame
			if siege_return:
				Fade.cover(self, Fade.blackout(ticks - return_frame, -9., 3., 30., 42.))
			if elapsed < 3:
				return
			if not siege_return:
				start(Part.IDLE)
				host.bgm.return_to_map()
				field.end_combat()
				return
			if previous < return_frame + 3:
				ui.change(ui.Mode.SIEGE)
				host.form_up(Vector2.DOWN, true)
				host.gait = 0x80
				host.refresh()
			if previous < return_frame + 10 and elapsed >= 10:
				host.bgm.return_to_map()
			if elapsed >= 44:
				var extra := ticks - return_frame - 44.
				start(Part.IDLE)
				field.end_combat()
				if extra > 0. and ui.campaign.motion.looking:
					ui.campaign.advance_approach(extra / 60.)
