extends RefCounted
## 原卡 $D971 以剧情进度切换地图分屏。图块和通行属性必须一起更新。
const Progress = preload("res://game/story/story_progress.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Well = preload("res://game/world/xinye_well.gd")
const FAN_DOCK := 1 << 29
const CELL_STRIDE := 5  # x、y、图块、地形、标记
var pages: Dictionary = preload("res://data/story/story_pages.json").data.duplicate(true)


func mask(campaign, key: String) -> int:
	return mask_for_state(campaign.field.s, key) if campaign.field else 0


func mask_for_state(state: Dictionary, key: String) -> int:
	var step := Progress.stage(state)
	if step < 0:
		return 0

	var bits := 0
	if key == "00" and state.flags.has("east"):
		bits |= FAN_DOCK
	for part in pages.get(key, []):
		var page := int(part[0])
		if _enabled(state.chapter, step, state.flags, page):
			bits |= 1 << page
	if key == "00" and state.chapter == 4 and state.flags.get("changban", {}).get("crossed", false):
		bits |= 1 << 28
	if key == "3B" and state.chapter == 4 and state.flags.has("changban"):
		bits |= Well.PAGE
	return bits


static func _enabled(chapter: int, step: int, flags: Dictionary, page: int) -> bool:
	match page:
		0, 1, 11, 12, 13, 14, 15:
			return flags.get("dam_open", false)
		2:
			return chapter > 4 or flags.get("powder_used", false)
		3:
			return flags.get("north_done", false)
		# 原图为水面。檀溪对白结束才启用第 5 页的两格桥面，旧档已过此段也保留桥。
		5:
			return chapter > 3 or (chapter == 3 and step >= Three.Step.SIMA1)
		6:
			return (
				flags.get("done_66", false)
				and not flags.get("cao_done", false)
				and not flags.get("king_done", false)
			)
		7:
			return flags.get("lu_audience", false)
		16, 17:
			# $88DE 再次从大地图入关才换分屏。交信后存读档或出入馆驿仍要保留门格。
			return (
				(flags.get("hu_letter_used", false) and (chapter > 2 or step >= Two.Step.QIN_QI))
				or flags.get("hu_warned", false)
				or flags.get("done_12", false)
			)
		18, 19, 20, 21:
			return flags.get("pass_burned", false)
		22, 23:
			return flags.get("done_80", false)
		24:
			return flags.get("done_49", false) or chapter > 5
		25, 26, 27:
			return (int(flags.get("tomb_floor", 0)) & (1 << (page - 25))) != 0
	return false


# 后台只接收选中的图块数据，不持有存档、队伍或场景树对象。
func changes(key: String, bits: int) -> Array:
	var patches := []
	# 樊城北岸复用夷陵渡的码头与泊船水格。前六章不变。
	if key == "00" and bits & FAN_DOCK:
		patches.append([241, 225, 0x50, 10, 0, 241, 226, 0x41, 0, 0,
			241, 227, 0x01, 1, 0, 241, 228, 0x01, 1, 0])
	# 长坂桥拆除后沿用桥上游一行的东西岸水面，包括不可通行属性。
	if key == "00" and bits & (1 << 28):
		patches.append([240, 140, 72, 10, 0, 241, 140, 80, 10, 0])
	if key == "3B" and bits & Well.PAGE:
		patches.append([Well.CELL.x, Well.CELL.y, Well.TILE, 12, 0])
	for part in pages.get(key, []):
		if bits & (1 << int(part[0])):
			patches.append(part[1])
	return patches


func apply_to(grid: Image, key: String, bits: int) -> void:
	if bits:
		apply_changes(grid, changes(key, bits))


static func apply_changes(grid: Image, patches: Array) -> void:
	for cells in patches:
		for i in range(0, cells.size(), CELL_STRIDE):
			var tile := Color8(int(cells[i + 2]), int(cells[i + 3]), int(cells[i + 4]))
			grid.set_pixel(int(cells[i]), int(cells[i + 1]), tile)


func art_key(code: String, bits: int) -> String:
	# $8824 复访仍使用第 $11 横页。首次失火退兵才移到第 $15 页。
	if bits and code == "31":
		return "32"
	if bits and code in ["1B", "30", "R56-12"]:
		return "4F"
	return code
