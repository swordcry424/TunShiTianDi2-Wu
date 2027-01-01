extends RefCounted
## 日版 $D297 地图对白。正文可以共用，索引末尾的 $F9 事件仍由原编号触发。
static var system: Dictionary = preload("res://data/dialogue/system_dialogue.json").data
static var book: Dictionary = preload("res://data/dialogue/field_dialogue.json").data


# 一句原文可能供多人共用。只在对应的人和对白编号同时命中时改正文。
const Variants = preload("res://data/dialogue/resident_variants.json")


static func resident(slot: int, key: String, body: String) -> String:
	return Variants.data.get(str(slot), {}).get(key, body)


static func has(key: String) -> bool:
	return book["keys"].has(key)


# 战后和训练共用 $B37A、$B3B9、$B3DE 的逐人顺序。只查七个在队位置，
# 不以本场是否出阵或存活筛选。保留武将、数值给训练场的逐字时钟。
static func level_notices(army) -> Array:
	var pages := [[0x2a, system["2a"], 0, 0]]
	for id in army.state.order:
		if id == army.LADY or (army.officer(id).army < 128 and not army.surrendered(id)):
			continue
		var hp: int = army.maximum(id)
		var line: String = system["2b"].replace("{actor}", army.who(id)).replace("{value}", str(hp))
		pages.append([0x2b, line, id, hp])
	for id in army.state.order:
		if id == army.LADY:
			continue
		var k: int = army.learned_at_level(id)
		if k:
			var line: String = system["a0"].replace("{actor}", army.who(id)).replace(
				"{spell}", army.spell(k).name
			)
			pages.append([0xa0, line, id, k])
	return pages


static func text(key: String, actor := "") -> String:
	var record: String = book["keys"][key]
	# 张飞向关羽、刘备道谢等共用原文的场合，优先取本次交谈的译文。
	var body: String = book.text[key] if book.text.has(key) else book.text[record]
	# $F7 读取本次接触/入队者，朱灵与路昭同用 #106。
	if body.contains("{join}"):
		var who: String = {"108": "张飞", "10b": "关羽"}.get(key, actor)
		if who:
			body = body.replace("{join}", who)
	return body


## 每页单独判断说话人，避免把下一页的物品归属也换成表字。
static func with_leader(line: String, leader: String) -> String:
	if not line.contains("{self}"):
		return line
	var pages := line.split("\f")
	for i in pages.size():
		var page := pages[i]
		var speaker := page.get_slice("：", 0)
		if book.address.has(speaker) and page.contains("{self}"):
			var name: String = book.address[speaker].get(leader, "")
			if speaker == leader:
				name = "诸位"
			if not name.is_empty():
				page = page.replace("{self}将军", name).replace("{self}", name)
		pages[i] = page.replace("{self}", leader)
	return "\f".join(pages)


static func waits(key: String) -> Dictionary:
	return book.wait.get(book["keys"].get(key, ""), {})
