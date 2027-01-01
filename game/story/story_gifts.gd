extends RefCounted
## 日版 $EBA0。收到道具才执行后续命令，包含消耗旧道具和写入事件位。
static var data: Dictionary = preload("res://data/story/story_gifts.json").data


static func steps(source: Array) -> Array:
	var result: Array = source.duplicate(true)
	for cmd in result:
		if cmd[0] in ["take", "pay"]:
			cmd[1] = int(cmd[1])
	return result


static func prepare(key: String, finish: Array) -> Array:
	var row: Dictionary = data[key]
	var item := int(row.item)
	var before := steps(row.before)
	var after := steps(row.after) + finish
	# $B12D 再次交付的西蜀地图始终保留在重要物品中，无需挪到庞统或张飞身上。
	# $B7EA 连弩即使放弃，也要继续 $6F4 和孔明归队。
	if row.always:
		return before + [["give_item", item, []]] + after
	return before + [["give_item", item, after]]
