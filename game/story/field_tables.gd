extends RefCounted
## 日版 $F7DE 固定战斗的四列坐标和章节顺序。相同位置可有多个编组。
## 城内和城外独立索引，剧情仍决定哪些组的战斗位已置位。
static var data: Dictionary = preload("res://data/story/field_events.json").data
static var by_cell: Dictionary = positions()


static func at(group: int) -> Vector2i:
	var row: Array = data.points[str(group)]
	return Vector2i(row[1], row[2])


static func positions() -> Dictionary:
	var out: Dictionary = {}
	for chapter in range(1, 7):
		for key in data.order[str(chapter)]:
			var group := int(key)
			if data.points[str(group)][0] != "00":
				continue
			var p := at(group)
			if not out.has(p):
				out[p] = []
			out[p].append(group)
	return out


static func world_after_red_cliff() -> Dictionary:
	var out: Dictionary = {}
	for p in by_cell:
		for group in by_cell[p]:
			if group > 32 and group != 67:
				out[group] = p  # 涪水追兵由城门剧情发起。
	return out


static func route(key: String) -> String:
	var text := ""
	for pair in data.party[key].legs:
		var direction: String = {1: "R", 2: "L", 4: "D", 8: "U", 15: "."}[int(pair[0])]
		text += direction.repeat(int(pair[1]))
	return text
