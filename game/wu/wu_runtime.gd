extends RefCounted
## 灭魏后的江东故事。队伍、钱粮、地图栈、随机数和存读档完全沿用主游戏。
const Cast = preload("res://game/wu/wu_cast.gd")
const Battle = preload("res://game/battle/battle.gd")
const FRIENDS := {"张辽":171, "关平":9, "周仓":12, "伊籍":13, "廖化":230, "陈登":7, "关索":5, "马超":123, "黄忠":70, "诸葛瑾":232, "刘备": 1, "诸葛亮": 8, "关羽": 2, "张飞": 3, "赵云": 11, "姜维": 18}
var ui
var east := preload("res://game/wu/east.gd").new()
var host
var field
var cast := Cast.new()
var enlist := preload("res://game/wu/enlistment.gd").new()
var voyage := preload("res://game/wu/wu_voyage.gd").new()
var residents := preload("res://game/wu/wu_residents.gd").new()
var town := preload("res://game/wu/wu_town.gd").new()
var unlocked: bool:
	get:
		return field != null and field.s.flags.has("east") and ui.mode != ui.Mode.ENDING
var recruiting: bool:
	get:
		return (field != null and field.s.flags.has("east") and east.at not in east.State.SIX and east.at not in ["fan","fan_battle","mai","forest","rescue","feint","south"])
var wave := ""
var _speakers := []
var _after := Callable()
var speaking: bool:
	get:
		return not _speakers.is_empty()


func setup(front):
	ui = front
	host = ui.host
	field = ui.field
	for part in [east, town, voyage, residents, enlist]:
		part.ui = front


func reset_visit():
	east.after_walk = Callable()
	enlist.waiting.clear()
	wave = ""
	_speakers.clear()
	_after = Callable()
	voyage.reset()


func from_slot():
	if east.at:
		east.restore_xiangyang()


static func center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * 16. + Vector2(8, 8)


func quote(pair: String, next := Callable()):
	speak([[pair.get_slice("｜", 0), pair.get_slice("｜", 1)]], next)


func speak(rows: Array, next := Callable()):
	ui.talking = -1
	_speakers.clear()
	_after = next
	var pages := PackedStringArray()
	for page in _dialogue_pages(rows):
		pages.append(page.line.replace("　", "\n"))
		_speakers.append(page.speaker)
	if pages.is_empty():
		after_talk()
		return
	ui.begin_pages(pages)


# 地图和战场共用说话人和断行规则。战场由 battle_text 接手翻页。
func _dialogue_pages(rows: Array) -> Array:
	var pages := []
	for index in rows.size():
		var row: Array = rows[index]
		var mark: String = row[0]
		var who: String = mark.split(" · ")[-1]
		var content: String = row[1]
		var enemy: bool = who in cast.names
		var image: Texture2D
		var actor := {}
		if row.size() > 2 and row[2] is int:
			enemy = true
			image = field.army.face(row[2])
			actor = {"side": 1, "id": row[2]}
		elif enemy:
			var person: String = cast.names[who]
			image = cast.portrait(person)
			actor = {"side": 1, "wu_id": person}
			if who != cast.officers[cast.names[who]].name:
				content = who + "：" + content
		elif who in FRIENDS:
			image = field.army.face(FRIENDS[who])
			actor = {"side": 0, "id": FRIENDS[who]}
		if not image and who not in ["", "旁白"]:
			content = who + "：" + content
		for body in ui.dialogue_pages(content, true):
			var page := {
				"speaker": [who, image, enemy, mark],
				"actor": actor,
				"index": index,
				"line": body.replace("\n", "　")
			}
			if "通鼓" in mark:
				page.sfx = 0x2f
			pages.append(page)
	return pages


func present_page():
	var who: Array = _speakers[ui.page]
	var cue: int = 0x2f if "通鼓" in who[3] else host.sfx.CONFIRM
	ui.present_dialogue(ui.pages[ui.page], who[0], who[1], who[2], cue)


func after_talk():
	ui.box.right_side = false
	_speakers.clear()
	var next := _after
	_after = Callable()
	if next.is_valid():
		next.call()


func ask(question: String, yes: Callable, no := Callable()):
	ui.field.story_question(
		question,
		func(i):
			var reply := yes if i == 0 else no
			if reply.is_valid():
				reply.call()
	)


func encounter():
	ui.encounter(Cast.GROUP)


func is_event(group: int) -> bool:
	return group == Cast.GROUP and not wave.is_empty()


func deploy() -> int:
	cast.prepare()
	cast.deploy(field.fight, field.army, wave)
	return ui.battlefield.CITY if field.fight.city_siege else cast.waves[wave].scene


func first_move() -> int:
	if wave == "n9":
		return Battle.Opening.ALLIES
	return Battle.Opening.ENEMIES if wave in ["n14","wu"] else Battle.Opening.NORMAL


func battle_result():
	if not field.fight.done:
		field.show_result()


func after_battle():
	var key := wave
	wave = ""
	east.finish(key)


func add_to_book(entries: Array):
	# 只从普通进度中汇总，避免借用动作的江东武将写成袁术、张勋等人。
	var seen := {}
	var campaigns := []
	if field.s.flags.has("east"):
		campaigns.append(east.p)
	for record in field.slots:
		if record.has("state") and record.state.flags.has("east"):
			campaigns.append(record.state.flags.east)
	var ranks := {}
	for saved in campaigns:
		# 同将多次交手时，图鉴以已击败的最高阶段为准。
		for key in saved.get("won",[]):
			var rank: int = 1 + east.State.MAIN.find("n8" if key in east.State.COUNTIES else key)
			cast.prepare()
			for row in cast.waves[key].units:
				if rank > ranks.get(row.id,{}).get("rank",0):
					ranks[row.id] = {"rank":rank,"row":row}
		for id in saved.seen:
			seen[id] = seen.get(id, false) or saved.get("palace_" + id, false)
	if seen.is_empty():
		return
	cast.prepare()
	for key in cast.book:
		var row: Dictionary = ranks.get(key,{}).get("row",{})
		var entry: Dictionary = cast.collected(key, field.army, row.get("loadout",{})) if key in seen else {}
		if row and entry:
			entry.east_drops = row.drops
			# 使用最近击败的阵次配置。
			entry.enemyMagic = row.enemyMagic
			entry.skills = entry.enemyMagic
			entry.sp = row.enemyTP
		if seen.get(key, false):
			entry.palace_battle = true
		entries.append(entry)
