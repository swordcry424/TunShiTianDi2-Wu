extends RefCounted
## 存档兼容规则集中在这里。迁移只操作本次读取的副本，保存时仍使用同一版本号。
const TILE_SIZE := 16
const HU_LETTER := 0x70


# 在切换当前队伍之前校验整条路线，避免读到一半才发现地图坐标不合法。
# 存档列表、轮换备份和写入时只校验，正式读取时才把旧坐标写回副本。
static func prepare_route(host, record: Dictionary, apply := true) -> bool:
	var previous := ""
	for point in record.trail + [record.at]:
		# 只改从陈仓进入的大殿。南安和长安仍然共用 $96。
		var code: String = "95" if previous == "8F" and point[0] == "96" else point[0]
		previous = code
		var entry: Dictionary = host.maps[host.by_code[code]]
		var x: int = point[1]
		if code == "67":
			var old_origin = record.get("maze_origin", 224)
			if not old_origin is int or old_origin not in [176, 224]:
				return false
			x += (old_origin - int(entry.origin[0])) * TILE_SIZE
		var shape: Vector2i = host.map_library.images.image(entry.grid).get_size()
		if x < 8 or x >= shape.x * TILE_SIZE or point[2] >= shape.y * TILE_SIZE:
			return false
		if apply:
			point[0] = code
			point[1] = x
	return true


# 旧版记录门前一格。只有反推到通往同一房间的门，才把返回点移到门上。
static func history_entry(host, point: Array, next_code: String, index: int, retreat: Array) -> Array:
	var map_index: int = host.by_code[point[0]]
	var origin: Array = host.maps[map_index].origin
	var position := Vector2(point[1], point[2])
	var facing := Vector2(point[3], point[4])
	var world := Vector2i(position / TILE_SIZE) + Vector2i(origin[0], origin[1])
	var on_door: bool = host.doors.has(world)
	var link: Array = host.doors.get(world - Vector2i(facing), [])
	if not on_door and not link.is_empty() and link[2] == next_code and int(link[5]) == 0:
		position -= facing * TILE_SIZE
	var entry := [map_index, position, facing]
	if map_index < 2 and not on_door:
		_append_retreat(host, entry, world, next_code, index, retreat)
	return entry


# 有多个相邻出入口时只能使用存档中明确记录的撤退方向。
static func _append_retreat(
	host, entry: Array, world: Vector2i, next_code: String, index: int, retreat: Array
) -> void:
	var positions := []
	for direction: Vector2 in host.DOOR_FACING:
		if not retreat.is_empty() and retreat[0] == index and direction != Vector2(retreat[1], retreat[2]):
			continue
		var door: Array = host.doors.get(world + Vector2i(direction), [])
		if not door.is_empty() and int(door[5]) != 0 and door[2] == next_code:
			positions.append(entry[1] + direction * TILE_SIZE)
	if positions.size() == 1:
		entry.append(positions.front())


# 返回 true 时应从关羽离府前的房间续接。保留进度修正前的阶段来判定关口朝向。
static func restore_story(army, story, record: Dictionary, stage: int) -> bool:
	var flags: Dictionary = army.state.flags
	var restart_room := false
	if army.state.chapter <= 2 and flags.has("chapter_one") and not flags.has("chapter_two"):
		army.state.chapter = 1
	if army.state.chapter == 2:
		_restore_chen_deng(army.state, story, stage)
		restart_room = _restore_escort(story, flags, stage, record.at)
	army.remember_gifts()
	# 平魏前保留关羽离府的旧档补发。通关记录若确实没领过赤兔马，留给天水支线。
	if not flags.get("end_done", false) and (
		army.state.chapter > 2 or (army.state.chapter == 2 and stage >= story.Two.Step.SLUICE)
	):
		army.grant_red_hare()
	if army.state.chapter == 2:
		_restore_passes(army.state, story, stage, record.at[0])
	# 旧版只凭 bow_found 也能交弓。若只留下开箱记录，允许回西洞重取，
	# 绝不把同名武器转成信物，也不在招募完成后补发。
	if (
		army.state.chapter == 5
		and flags.get("bow_found", false)
		and not flags.get("huangzhong_done", false)
		and not army.state.members.has("70")
		and not story.roster.carries(story.Five.OFFERING_BOW)
	):
		army.state.found.erase("258,1609")
	# 越隽开门与入城是同一段演出。旧档战败后残留的开门标志不能绕过新一轮先锋判定。
	if army.state.chapter == 6 and record.at[0] in ["00", "01"] and not flags.get("done_78", false):
		flags.erase("jiang_gate")
	if flags.get("pass_received", false):
		army.state.found["490,713@22"] = true
	return restart_room


# 旧版进入冀州殿时把陈登随关张撤走。必须有留下的行装，才可判定为误撤。
static func _restore_chen_deng(state: Dictionary, story, stage: int) -> void:
	if stage != story.Two.Step.AUDIENCE or story.view != "liu":
		return
	if state.members.has("7") or not state.flags.get("left_gear", {}).has("7"):
		return
	story.roster.join(7)
	var order: Array = state.order
	if 7 in order:
		order.erase(7)
		order.insert(order.find(1) + 1, 7)


static func _restore_escort(story, flags: Dictionary, stage: int, point: Array) -> bool:
	if flags.get("chapter_two_view", "") != "guan" or flags.get("guan_room_started", false):
		return false
	flags.guan_room_started = true
	if stage == story.Two.Step.GUAN_LEAVE:
		return true
	if stage >= story.Two.Step.SLUICE and stage <= story.Two.Step.GUANDING:
		story.roster.join(story.Two.LADY)
		if stage == story.Two.Step.FERRY and point[0] == "00" and point[2] < 80 * TILE_SIZE:
			flags.mengjin_crossed = true
		if story.roster.carries(HU_LETTER):
			flags.hu_letter = true
	return false


static func _restore_passes(state: Dictionary, story, stage: int, code: String) -> void:
	var flags: Dictionary = state.flags
	# 寺内的旧档不会重新触发邀请入室的事件。
	if stage == story.Two.Step.LUO_PASS and code in ["1A", "S41-18"]:
		flags.temple_invited = true
	# 馆驿起火和交信各自存档。读档不根据战果交信或改变出关进度。
	if story.roster.carries(HU_LETTER):
		flags.hu_letter = true
	if story.Two.won(flags, 18) or stage == story.Two.Step.COMPLETE:
		flags.yuan_permission = true
		if stage == story.Two.Step.ESCAPE:
			flags.chapter_two = story.Two.Step.COMPLETE
	if stage == story.Two.Step.GUANDING and not state.members.has("3") and story.Two.won(flags, 17):
		flags.chapter_two = story.Two.Step.GUCHENG
	if code != "10":
		flags.erase("ji_gate_open")


# 第四、五章旧档可能在地图洞的守将背后，只把实际被封住的队伍移回门外。
static func move_out_of_sealed_room(host, chapter: int) -> void:
	var cell := Vector2i(host.pos / TILE_SIZE)
	var guard = host.people.by_role(75)
	if chapter < 6 and guard and guard.id == 372 and cell.x >= 20 and cell.x <= 25 and cell.y <= 7:
		host.pos = Vector2(23.5, 8.5) * TILE_SIZE
