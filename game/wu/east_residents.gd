extends RefCounted
## 平魏后的街谈按人物槽取词。三处军情仍用原稿，站在门边的人负责指路。
const Book = preload("res://data/story/east_residents.json")
const Lines = preload("res://data/story/east_lines.json")
const FAN := {279:3, 281:0, 283:2, 285:1}
const MAI := {238:0, 239:1, 240:2, 241:3, 242:4}
const RESCUE := {244:0, 245:4, 246:2, 247:3, 248:1}


static func scene(slot: int, stage: String) -> Array:
	if stage in ["fan", "fan_battle"] and slot in FAN:
		return Lines.data.fan_town[FAN[slot]]
	if stage == "mai" and slot in MAI:
		return Lines.data.mai_town[MAI[slot]]
	if stage == "rescue" and slot in RESCUE:
		return Lines.data.rescue_town[RESCUE[slot]]
	return []


# 只换本场的行走图和称呼，保留站位、朝向和移动方式。离城重进时按阶段重新装载。
static func costume(slot: int, stage: String) -> Dictionary:
	var row := scene(slot, stage)
	if row.is_empty() or row[0] == "百姓":
		return {}
	var model := 479
	match row[0]:
		"老人": model = 244
		"老兵": model = 283
	return {"model":model, "name":row[0]}


static func line(slot: int, flags: Dictionary) -> Array:
	var p: Dictionary = flags.east
	var stage: String = p.stage
	var special := scene(slot, stage)
	if special:
		return special
	var data: Dictionary = Book.data
	var key := str(slot)
	if stage == "done" and data.peace.has(key):
		return data.peace[key]
	if slot == 387 and not flags.get("halberd", false) and not flags.get("done_119", false):
		return data.events[key]
	if slot == 262 and p.water and stage != "done":
		return data.events[key]
	if (slot == 214 and stage == "split") or (slot == 217 and stage == "jing"):
		return data.events[key]
	if slot in range(209, 214) and stage == "palace":
		return data.events[key]
	if data.after.has(key):
		var welcome := ["inn", "court", "edict"] if slot >= 412 else ["capital", "office", "alarm"]
		if stage not in welcome:
			return data.after[key]
	return data.street.get(key, [])
