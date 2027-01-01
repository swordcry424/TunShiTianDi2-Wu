extends RefCounted
## 先写临时文件，复读验证，再替换。按地图编号存回程栈，地图目录重新排序后也可读。
const Difficulty = preload("res://game/battle/difficulty.gd")
const Army = preload("res://game/state/army.gd")
const EnemyBook = preload("res://game/state/enemy_book.gd")
const Migration = preload("res://game/state/save_migration.gd")
const CHAPTERS = [
	preload("res://game/story/chapter_one.gd"),
	preload("res://game/story/chapter_two.gd"),
	preload("res://game/story/chapter_three.gd"),
	preload("res://game/story/chapter_four.gd"),
	preload("res://game/story/chapter_five.gd"),
	preload("res://game/story/chapter_six.gd"),
]
# 旧存档用字符串武将编号作键，不能把 "07" 与 "7" 当作同一份行装。
const DETACHED_MEMBERS := [
	"201",
	"240",
	"2",
	"3",
	"7",
	"8",
	"15",
	"32",
	"33",
	"67",
	"57",
	"58",
	"59",
	"61",
	"238",
	"237",
	"228",
	"233",
	"229",
	"235"
]
const SavePaths = preload("res://game/state/save_paths.gd")
const COUNT := SavePaths.SLOT_COUNT
const RescueParty = preload("res://game/state/changban_party.gd")
const SCHEMA := 1
# 存档列表展示的信息与标题预载所需的章节条件。实际进游戏仍由 read() 取完整进度。
const SUMMARY_FIELDS := [
	"chapter", "flags", "level", "xp", "gold", "tp", "spent", "seconds", "advisor", "order", "members"
]
const MAX_FILE_BYTES := 1024 * 1024
var _verified := {}
var _collection_preview := {}
var folder := "user://fc2/records":
	set(value):
		if folder != value:
			_verified.clear()
			_collection_preview = {}
			folder = value
var save_error := ""
var host
var army
var shared := preload("res://game/state/shared_book.gd").new()


func setup(app, party, collect := true):
	host = app
	army = party
	if collect:
		army.collection_changed.connect(on_collection_changed)


func on_collection_changed(recent: Array):
	shared.capture(self, recent)


func path(slot: int) -> String:
	return SavePaths.slot_path(folder, slot)


func point(index: int, pos: Vector2, dir: Vector2) -> Array:
	return [host.maps[index].code, int(pos.x), int(pos.y), int(dir.x), int(dir.y)]


func waiting_in_fushui(code: String) -> bool:
	var s: Dictionary = army.state
	return (
		code == "93"
		and s.chapter == 6
		and s.flags.get("chapter_six", -1) == army.Deployment.Six.Step.LUOFENG
		and army.Deployment.Six.relief_due(s.flags)
	)


func snapshot() -> Dictionary:
	var trail := []
	for row in host.history:
		trail.append(point(row[0], row[1], row[2]))
	var record := {
		"version": SCHEMA,
		"difficulty": host.front.field.fight.difficulty,
		"maze_origin": 176,
		"at": point(host.index, host.pos, host.facing[0]),
		"trail": trail,
		"late": host.bgm.late_chapter,
		"state": army.state,
		"time": Time.get_datetime_string_from_system(false, true)
	}
	# 双向门另存踏入方向。旧档仍按原来的回程格和门表还原。
	for i in range(host.history.size() - 1, -1, -1):
		var step: Array = host.history[i]
		if step[0] >= 2:
			continue
		if step.size() > 3:
			var shift: Vector2 = (step[3] - step[1]) / 16.
			record.retreat = [i, int(shift.x), int(shift.y)]
		break
	var canal = host.front.campaign.ferry.canal
	if canal.active:
		record.canal = canal.save_data()
	# 门童只在这次访问中让路。重进房间照常问话，存读档则保留本次站位。
	if army.state.chapter == 5 and record.at[0] in ["R47-8", "42"]:
		record.students_aside = host.people.cue in ["ma_open", "pang_open"]
	var visit := _current_visit(record.at[0])
	if not visit.is_empty():
		record.visit = visit
	# 涪水追兵战胜败两条路线都进入殿内会合，记录刚归队者将要出现的两格。
	if waiting_in_fushui(record.at[0]) and host.spots.size() == 3 and host.pos == host.spots[0]:
		var line := []
		for i in [1, 2]:
			var delta: Vector2 = host.spots[i] - host.spots[i - 1]
			line.append([int(delta.x), int(delta.y), int(host.facing[i].x), int(host.facing[i].y)])
		record.followers = line
	return record


# 旧档没有脚印时沿用原来的叠队。只接收相邻整格，坐标始终由队首推导。
func restore_followers(line):
	if not line is Array or line.size() != 2:
		return
	var tiles := [host.pos]
	for row in line:
		if (
			not row is Array
			or row.size() != 4
			or not row.all(func(n): return n is int and n >= -16 and n <= 16)
		):
			return
		var delta := Vector2(row[0], row[1])
		if delta != Vector2.ZERO and delta / 16. not in host.DOOR_FACING:
			return
		if Vector2(row[2], row[3]) not in host.DOOR_FACING:
			return
		var point_at: Vector2 = tiles[-1] + delta
		if not host.in_bounds(point_at) or host.people.occupied(point_at):
			return
		tiles.append(point_at)
	for i in [1, 2]:
		host.spots[i] = tiles[i]
		host.goals[i] = tiles[i]
		host.facing[i] = Vector2(line[i - 1][2], line[i - 1][3])


func valid_point(row) -> bool:
	if not row is Array or row.size() != 5 or not row[0] is String or not host.by_code.has(row[0]):
		return false
	for i in range(1, 5):
		if not row[i] is int:
			return false
	return (
		row[1] >= 8
		and row[2] >= 8
		and row[1] % 16 == 8
		and row[2] % 16 == 8
		and absi(row[3]) + absi(row[4]) == 1
	)


# 传国玉玺只进重要物品栏。扩展编号里仅双剑可随身、穿戴或存入辎重。
static func _inventory_id(k: int) -> bool:
	return (k >= 8 and k <= 127) or k == Army.TWIN_SWORDS


func valid_bag(list, limit: int, id: int) -> bool:
	if not list is Array or list.size() > limit:
		return false
	var slots := []
	var treasures := []
	for r in list:
		if not r is Array or r.size() not in [3, 4] or not r[0] is int or not r[1] is int or not r[2] is bool:
			return false
		if not _inventory_id(r[0]) or r[1] < 1 or r[1] > 9:
			return false
		if army.important(r[0]):
			return false
		if not r[2]:
			if r.size() != 3:
				return false
			continue
		if not id or not army.compatible(id, r[0]):
			return false
		var target: int = army.slot(r[0])
		if target == army.TREASURE:
			if r[0] in treasures:
				return false
			treasures.append(r[0])
			if (
				r.size() != 4
				or not r[3] is int
				or r[3] < army.TREASURE
				or r[3] >= army.WEAR_LIMIT
				or r[1] != 1
			):
				return false
			target = r[3]
		elif r.size() != 3:
			return false
		if target in slots:
			return false
		slots.append(target)
	return true


func valid_wear(rows, id: int) -> bool:
	if not valid_bag(rows, army.WEAR_LIMIT, id):
		return false
	for row in rows:
		if not row[2] or row[1] != 1:
			return false
	return true


func valid_inventory(m, id: int) -> bool:
	if not m is Dictionary or not valid_bag(m.get("bag"), army.LIMIT, 0):
		return false
	if not m.has("wear"):
		return true
	if not valid_wear(m.wear, id):
		return false
	var used: int = m.bag.size()
	for row in m.wear:
		if row.size() == 4:
			used += 1
	return used <= army.LIMIT


func valid(record) -> bool:
	if not record is Dictionary or record.get("version") != SCHEMA:
		return false
	if not record.get("time") is String or not record.get("late") is bool:
		return false
	if not _valid_route(record) or not Migration.prepare_route(host, record, false):
		return false
	var state = record.get("state")
	if not state is Dictionary:
		return false
	if not _valid_state(state):
		return false
	var east = state.flags.get("east")
	if east is Dictionary and east.has("council"):
		var scene: Array = Army.Deployment.East.COUNCILS.get(east.council, [])
		if scene.is_empty() or scene[1] != record.at[0]:
			return false
	return (
		_valid_members(state, record.at[0])
		and Army.Deployment.East.valid(state)
		and RescueParty.valid(state, record.at[0])
		and _valid_detached_gear(state.flags)
		and _valid_allies(state.get("ally_book", {}))
		and _valid_important_items(state.get("key_items"))
		and _valid_armory(state.get("armory"))
	)


func _valid_route(record: Dictionary) -> bool:
	if not valid_point(record.get("at")) or not record.get("trail") is Array:
		return false
	if record.has("students_aside") and not record.students_aside is bool:
		return false
	for point in record.trail:
		if not valid_point(point):
			return false
	if not record.has("retreat"):
		return true
	var retreat = record.retreat
	if not retreat is Array or retreat.size() != 3 or not retreat.all(func(n): return n is int):
		return false
	var index: int = retreat[0]
	if index < 0 or index >= record.trail.size() or record.trail[index][0] not in ["00", "01"]:
		return false
	return Vector2(retreat[1], retreat[2]) in host.DOOR_FACING


func _valid_state(state: Dictionary) -> bool:
	if not state.get("order") is Array or not state.get("reserve") is Array:
		return false
	if (
		not state.get("members") is Dictionary
		or not state.get("found") is Dictionary
		or not state.get("flags") is Dictionary
	):
		return false
	if state.has("dropped"):
		var row = state.dropped
		if (
			not row is Array
			or row.size() != 2
			or not row[0] is String
			or row[0].is_empty()
			or not row[1] is int
			or row[1] < 8
			or row[1] > 127
			or army.important(row[1])
			or row[1] in range(0x66, 0x6a)
		):
			return false
	if not EnemyBook.valid(state.get("enemy_book", [])):
		return false
	if state.order.is_empty() or state.order.size() > 8 or not valid_bag(state.get("store"), 64, 0):
		return false
	for key in [
		"level",
		"gold",
		"xp",
		"tp",
		"spent",
		"form",
		"advisor",
		"chapter",
		"steps",
		"smoke",
		"antidote",
		"seconds"
	]:
		if not state.get(key) is int or state[key] < 0:
			return false
	if (
		state.level < 1
		or state.level > 99
		or state.tp > 255
		or state.gold > army.GOLD_MAX
		or state.form > 9
		or state.chapter < 1
		or state.chapter > 6
	):
		return false
	if state.advisor and not state.advisor in state.order:
		return false
	if state.has("smoke_source") and state.smoke_source not in [50, 0x5e]:
		return false
	if (
		state.has("march_slots")
		and (not state.march_slots is Array or not state.march_slots.all(func(id): return id is int))
	):
		return false
	return true


func _valid_allies(allies) -> bool:
	if not allies is Dictionary:
		return false
	for key in allies:
		if not key is String or not key.is_valid_int() or not EnemyBook.recruitable(int(key), allies[key]):
			return false
		var entry = allies[key]
		if not entry is Dictionary or not entry.get("level") is int or entry.level < 1 or entry.level > 99:
			return false
		if not entry.get("tp") is int or entry.tp < 0 or entry.tp > 255:
			return false
		if not valid_wear(entry.get("wear"), int(key)):
			return false
		if not entry.get("guest") is bool:
			return false
	return true


func _valid_important_items(items) -> bool:
	if not items is Array:
		return false
	var seen := {}
	for item_id in items:
		if not item_id is int or seen.has(item_id):
			return false
		if not army.important(item_id):
			return false
		seen[item_id] = true
	return true


func _valid_armory(stock) -> bool:
	if not stock is Array:
		return false
	for row in stock:
		if (
			not row is Array
			or row.size() != 3
			or not row[0] is int
			or not _inventory_id(row[0])
			or not army.item(row[0]).name
			or army.important(row[0])
		):
			return false
		if not row[1] is int or row[1] < 1 or not row[2] is bool or row[2]:
			return false
	return true


func _valid_members(state: Dictionary, code: String) -> bool:
	var seen := {}
	var has_survivor := false
	for id in state.order + state.reserve:
		if not id is int or id <= 0 or id > army.XuShu.ID or id == 231 or seen.has(id):
			return false
		seen[id] = true
		var member = state.members.get(str(id))
		if not member is Dictionary or not member.get("hp") is int:
			return false
		if member.has("east_growth") and (not state.flags.has("east") or member.east_growth != true):
			return false
		if member.hp < 0 or member.hp > army.maximum(id, state.level, member) or not valid_inventory(member, id):
			return false
		if member.has("surrendered") and (
			not state.flags.has("east") or member.surrendered != true or not EnemyBook.named(id)
		):
			return false
		if member.has("waiting_bare") and (not member.has("surrendered") or member.waiting_bare != true):
			return false
		if member.has("zero_active") and (member.zero_active != true or member.hp != 0):
			return false
		if army.March.standing(member) and id in state.order:
			has_survivor = true
	if seen.size() != state.members.size() or not CHAPTERS[state.chapter - 1].valid_party(state):
		return false
	# 涪水殿的孔明单独打赢、尚未会合时，同行者允许全部为零兵。
	return (
		has_survivor
		or (code == "93" and not state.flags.get("rein_done", false) and army.Deployment.fushui_leader(state))
	)


func _valid_detached_gear(flags: Dictionary) -> bool:
	var waiting = flags.get("chapter_two_liu", {})
	if not waiting is Dictionary or not waiting.get("members", {}) is Dictionary:
		return false
	for key in waiting.get("members", {}):
		if key != "1" or not valid_inventory(waiting.members[key], 1):
			return false
	var left = flags.get("left_gear", {})
	if not left is Dictionary:
		return false
	for key in left:
		if key not in DETACHED_MEMBERS or not valid_bag(left[key], army.TOTAL_SLOTS, int(key)):
			return false
	return true


# 列表、共享图鉴和确认读档可能连续读取同一文件。每次仍校验磁盘正文，
# 只复用通过校验的解析结果；同秒替换、同长度损坏和 .bak 回退都能立即识别。
func parse(file: String, book := false, reuse := false) -> Dictionary:
	var data := _read_checked(file, book, reuse)
	return data.duplicate(true) if reuse else data


# 预读与正式读档使用同一套长度和正文校验。后台只接收路径，不接触队伍和图鉴对象。
static func _payload(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var input := FileAccess.open(file, FileAccess.READ)
	if not input or input.get_length() > MAX_FILE_BYTES:
		return {}
	var checksum := input.get_line()
	var body := input.get_buffer(input.get_length() - input.get_position()).get_string_from_utf8()
	input.close()
	if checksum != body.sha256_text():
		return {}
	return {"body": body, "checksum": checksum}


static func _decode_body(body: String) -> Dictionary:
	var data = Army.integers(JSON.parse_string(body))
	return data if data is Dictionary else {}


# 主档与共享图鉴使用相同的校验头，结构检查和版本迁移由各自的读档逻辑负责。
static func read_document(file: String) -> Dictionary:
	var payload := _payload(file)
	if payload.is_empty():
		return {}
	var data := _decode_body(payload.body)
	if data.is_empty():
		return {}
	return {"file": file, "checksum": payload.checksum, "data": data}


static func write_document(file: String, record: Dictionary) -> bool:
	var body := JSON.stringify(record)
	if body.to_utf8_buffer().size() + 65 > MAX_FILE_BYTES:
		return false
	var output := FileAccess.open(file, FileAccess.WRITE)
	if not output:
		return false
	output.store_line(body.sha256_text())
	output.store_string(body)
	var ok := output.get_error() == OK
	output.close()
	return ok


func collection_path() -> String:
	return folder.path_join(shared.FILE)


func accept_collection(preview: Dictionary) -> void:
	if shared.folder != folder and preview.get("file") == collection_path():
		_collection_preview = preview


func _decode_book(file: String, payload: Dictionary) -> Dictionary:
	# 只有本次磁盘校验和预读一致才接管结果。读取时仍执行完整的图鉴结构校验。
	var data
	if _collection_preview.get("file") == file:
		if _collection_preview.checksum == payload.checksum:
			data = _collection_preview.data
		_collection_preview = {}
	if data == null:
		data = _decode_body(payload.body)
	return data if shared.valid(data, self) else {}


# 共享缓存只在本类内借用。交给队伍、菜单或调用者前需要独立副本。
func _read_checked(file: String, book: bool, reuse: bool) -> Dictionary:
	var payload := _payload(file)
	if payload.is_empty():
		_verified.erase(file)
		return {}
	if book:
		return _decode_book(file, payload)
	if reuse and _verified.has(file) and _verified[file].checksum == payload.checksum:
		return _verified[file].data
	var data := _decode_body(payload.body)
	if not valid(data):
		return {}
	if reuse:
		_verified[file] = {"checksum": payload.checksum, "data": data}
	return data


func _verified_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > COUNT:
		return {}
	var file := path(slot)
	var record := _read_checked(file, false, true)
	if not record.is_empty():
		return record
	var backup := _read_checked(file + ".bak", false, true)
	if backup.is_empty():
		return {}
	return backup.merged({"from_backup": true})


func read_summary(slot: int) -> Dictionary:
	var record := _verified_slot(slot)
	if record.is_empty():
		return {}
	var state := {}
	for key in SUMMARY_FIELDS:
		state[key] = record.state[key]
	var summary := {
		"state": state, "at": record.at, "time": record.time, "difficulty": Difficulty.saved(record)
	}
	if record.get("from_backup", false):
		summary["from_backup"] = true
	return summary.duplicate(true)


func read(slot: int) -> Dictionary:
	return _verified_slot(slot).duplicate(true)


func exists(slot: int) -> bool:
	return SavePaths.slot_exists(folder, slot)


func has_saves() -> bool:
	return SavePaths.has_saves(folder)


func write(slot: int) -> bool:
	save_error = "当前位置无法存档"
	if slot < 1 or slot > COUNT or host.grid == null or host.pos != host.dest or host.fly:
		return false
	var record := snapshot()
	save_error = "存档数据校验失败"
	if not valid(record):
		return false
	shared.capture(self)
	return store_file(path(slot), record)


func store_file(file: String, record: Dictionary, book := false) -> bool:
	save_error = "无法写入存档目录"
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK:
		return false
	var temp := file + ".tmp"
	if not write_document(temp, record):
		return false
	save_error = "存档复读校验失败"
	if parse(temp, book).is_empty():
		return false
	save_error = "无法替换存档文件"
	var dir := DirAccess.open(folder)
	if not dir:
		return false
	var key := file.get_file()
	if dir.file_exists(key) and not parse(file, book).is_empty():
		if dir.file_exists(key + ".bak") and dir.remove(key + ".bak") != OK:
			return false
		if dir.rename(key, key + ".bak") != OK:
			return false
	if dir.rename(key + ".tmp", key) != OK:
		return false
	save_error = ""
	return true


func erase(slot: int) -> bool:
	if slot < 1 or slot > COUNT:
		return false
	shared.load_folder(self)
	if shared.dirty:
		return false
	var dir := DirAccess.open(folder)
	if not dir:
		return false
	for suffix in [".tmp", ".bak", ""]:
		_verified.erase(path(slot) + suffix)
		var key: String = path(slot).get_file() + suffix
		if dir.file_exists(key) and dir.remove(key) != OK:
			return false
	return true


func restore(slot: int) -> bool:
	var record := read(slot)
	if record.is_empty() or not Migration.prepare_route(host, record):
		return false

	# 只在完整校验成功、正式切换进度时采用存档难度。预读、取消和失败都保留当前设置。
	host.front.field.fight.difficulty = Difficulty.saved(record)
	host.front.wu.reset_visit()
	_restore_army(record.state)
	var story = host.front.campaign
	var old_stage: int = army.state.flags.get("chapter_two", -1)
	var restart_room := Migration.restore_story(army, story, record, old_stage)
	story.Residents.restore(army.state, story.step, record.at[0], story.roster)
	story.recovery.restore(story, record)
	story.roster.restore_story()
	# 旧档的 late 在赤壁后也可能为 false，进图前按已恢复的剧情重新选曲。
	story.sync_march_music()
	_restore_history(record)
	_restore_camera()

	if restart_room:
		story.transfer_party(story.Two.GUAN_ROOM)
		host.front.field.update_walk()
		host.refresh()
	else:
		_enter_map(record, old_stage)
	return true


func _restore_army(state: Dictionary) -> void:
	army.state = state
	# 切回刘备队后，留在冀州的快照与当前成员继续共用同一份行装。
	var waiting: Dictionary = state.flags.get("chapter_two_liu", {}).get("members", {})
	if waiting.has("1") and state.members.has("1"):
		waiting["1"] = state.members["1"]
	if state.advisor and not army.standing(state.advisor):
		state.advisor = 0
	# 旧版静寂、八卦等习得等级已调整，不能从旧档带入未学阵法。
	if state.form and not (21 + state.form) in army.skills(state.advisor):
		state.form = 0
	shared.capture(self)
	if state.chapter == 1:
		var story = host.front.campaign
		story.ferry.setup(story.data)


func _restore_history(record: Dictionary) -> void:
	host.history.clear()
	var trail: Array = record.trail
	var retreat: Array = record.get("retreat", [])
	for i in trail.size():
		var next_code: String = trail[i + 1][0] if i + 1 < trail.size() else record.at[0]
		host.history.append(Migration.history_entry(host, trail[i], next_code, i, retreat))


func _restore_camera() -> void:
	host.noclip = false
	host.layer_view = 0
	host.overview = false
	host.fly = false


func _enter_map(record: Dictionary, old_stage: int) -> void:
	var story = host.front.campaign
	var location: Array = record.at
	var code: String = location[0]
	# 原地读档只重建地图，保留存档里的遇敌步数。实际过门、换图仍从零起算。
	var saved_steps: int = army.state.steps
	host.open_map(host.by_code[code], true)
	army.state.steps = saved_steps
	host.pos = Vector2(location[1], location[2])
	_restore_visit(code, record.get("visit"))
	if code == "P125-18":
		story.map_guard()
		Migration.move_out_of_sealed_room(host, army.state.chapter)
	if story.ferry.canal.active:
		story.ferry.canal.restore(host, record.get("canal"))
	_restore_gates(code, old_stage)
	if army.state.chapter == 5 and code in ["R47-8", "42"]:
		_restore_students(code, record)
	host.place_party(Vector2(location[3], location[4]))
	if waiting_in_fushui(code):
		restore_followers(record.get("followers"))
	# 旧档可能停在原本不应停留的转向格。
	if code == "56" and army.state.chapter == 6:
		host.tomb.redirect(host)
	host.front.field.update_walk()
	host.gate_delay = 0.16
	host.refresh()


# 只记录已经交还操作权的本次访问。离屋重进仍由原版装载表重算，不重放演出或发放物品。
# 0 表示只用复谈标记或原脚本的固定站位。移动过的角色另存停下的格子和朝向。
func _visit_slot(code: String, cue: String) -> int:
	var story = host.front.campaign
	var flags: Dictionary = army.state.flags
	match cue:
		"summons":
			if code == "3F" and story.chapter == 3 and story.step == story.Three.Step.COMPLETE:
				return 257
		"cai", "cai_right":
			if (
				code == "21"
				and story.chapter == 4
				and story.step == story.Four.Step.YIELD
				and flags.get("death_done", false)
			):
				return 0
		"pang_yi":
			if (
				code == "S45-26"
				and story.chapter == 6
				and story.step == story.Six.Step.LUOFENG
				and flags.get("pang_yi_met", false)
			):
				return 508
		"meng_west":
			if (
				code == "P125-18"
				and story.chapter == 6
				and flags.get("meng_pass", false)
				and not flags.get("meng_done", false)
			):
				return 0
		"shu_advice":
			if code == "92" and story.chapter == 6:
				return 0
		"hu_guest":
			if code == "R45-20":
				return 0
	return -1


func _current_visit(code: String) -> Array:
	var cue: String = host.people.cue
	var slot := _visit_slot(code, cue)
	if slot == 0:
		return [cue]
	if slot > 0:
		var actor = host.people.by_slot(slot)
		if actor:
			var tile := Vector2i(actor.cell / 16)
			return [cue, tile.x, tile.y, host.people.DIRS.find(actor.face)]
	return []


func _restore_visit(code: String, visit) -> void:
	if not visit is Array or visit.is_empty() or not visit[0] is String:
		return
	var slot := _visit_slot(code, visit[0])
	if slot < 0 or (slot == 0 and visit.size() != 1):
		return
	var point := Vector2.ZERO
	if slot > 0:
		if visit.size() != 4 or not visit.slice(1).all(func(n): return n is int) or visit[3] not in range(4):
			return
		var tile := Vector2i(visit[1], visit[2])
		# $9C22 使者从刘备相邻格出发定位，$B417 彭义按交谈方向让到三处之一。
		if slot == 257 and tile not in [Vector2i(8, 6), Vector2i(7, 5), Vector2i(9, 5), Vector2i(8, 3)]:
			return
		if slot == 508 and (tile.y != 3 or tile.x not in [6, 8, 9]):
			return
		point = Vector2(tile) * 16 + host.people.OFFSET
		if point == host.pos or host.people.occupied(point):
			return
		if slot == 257:
			host.people.summons_stop = tile
	host.people.cue = visit[0]
	host.people.sync_story(host, code)
	if slot > 0:
		var actor = host.people.by_slot(slot)
		if actor:
			actor.cell = point
			actor.at = point
			actor.goal = point
			actor.face = host.people.DIRS[visit[3]]


func _restore_students(code: String, record: Dictionary) -> void:
	var ma := code == "R47-8"
	var hero := Vector2i(host.pos / 16)
	# 没有站位记录的旧档，只有在门槛上或已经走进门内时才补让路。
	var inside := hero.y <= 11 if ma else (hero.x == 25 and hero.y >= 5 and hero.y <= 10)
	if record.get("students_aside", inside) != true:
		return
	var steps := {80: Vector2i(7, 11), 81: Vector2i(10, 11)} if ma else {267: Vector2i(26, 7)}
	for actor in host.people.active:
		if not steps.has(actor.id):
			continue
		actor.cell = Vector2(steps[actor.id]) * 16 + Vector2(8, 8)
		actor.at = actor.cell
		actor.goal = actor.cell
		actor.face = Vector2.DOWN if ma else Vector2.LEFT
		host.people.cue = "ma_open" if ma else "pang_open"


func _restore_gates(code: String, stage: int) -> void:
	var flags: Dictionary = army.state.flags
	if code == "10" and flags.get("ji_gate_open", false):
		host.people.cue = "passage"
		host.people.sync_story(host, code)
	if army.state.chapter != 2 or not flags.get("guan_gate_open", false):
		return
	if code == "17" and stage == host.front.campaign.Two.Step.SLUICE:
		host.people.cue = "passage"
		host.people.sync_story(host, code)
	else:
		flags.erase("guan_gate_open")
