extends RefCounted
## 日版 $AC6C/$ACC7/$A311 调出的战斗事件。只在显示时补入队首、敌将或宣读锦囊的武将。
const Names = preload("res://game/state/officer_names.gd")
static var pages: Dictionary = preload("res://data/dialogue/battle_dialogue.json").data
static var source: Dictionary = preload("res://data/battle/battle_story.json").data


static func round_keys(group: int, counter: int) -> Array:
	return source.rounds.get(str(group), {}).get(str(counter), [])


static func render(
	key: String, index: int, army, enemy: int, round_call := false, first := 0, opening_name := ""
) -> Dictionary:
	var page: Array = pages[key][index]
	var side := int(page[0])
	var id := int(page[1])
	if round_call and source.round_face.has(key):
		id = int(source.round_face[key][1])
	if id == 0 and side == 1:
		id = enemy
	if id == 0 and side == 0:
		# $E9 读 $6078 队首。退兵建议 $A3F2 改为取仍可行动的第一人。
		if key == "2f4" and first:
			id = first
		elif key == "2f4" and not army.active().is_empty():
			id = army.active()[0]
		else:
			id = army.leader()
	var actor: Dictionary = {} if side < 0 else {"side": side, "id": id}
	var line: String = page[2]
	if line.contains("{self}"):
		var leader: String = opening_name if opening_name else army.speaker_name()
		# 落凤坡援军向开战时的领队喊话。只剩援将本人时，改向全军喊话。
		if side == 0 and id > 0 and army.who(id) == leader:
			line = line.replace("{self}将军", "诸位")
		line = line.replace("{self}", leader)
	if line.contains("{carrier}"):
		line = line.replace("{carrier}", army.who(first) if first else army.speaker_name())
	if line.begins_with("："):
		line = army.who(id) + line
	var result := {
		"actor": actor, "line": Names.dialogue(line).replace("\n", "　"), "key": key, "index": index
	}
	if source.order_pause.get(key, -1) == index:
		result.order_pause = true
	return result


static func record(
	key: String, army, enemy: int, round_call := false, first := 0, opening_name := ""
) -> Array:
	var lines := []
	for i in pages[key].size():
		lines.append(render(key, i, army, enemy, round_call, first, opening_name))
	return lines


static func event_keys(f, group: int, event: String) -> Array:
	var script: Dictionary = source.get(event, {})
	var key: String = script.get(str(group), "")
	var s: Dictionary = f.s
	match group:
		6, 7:
			if event == "victory":
				return ["127"]
		8:
			if event == "opening" and s.members.has("32"):
				return []
			if event == "baima":
				return ["12b" if s.members.has("32") else "135"]
		12:
			if s.flags.get("hu_warned", false):
				return []
		14:
			if event == "dispatch":
				return round_keys(group, 1)
			if event == "passage":
				return round_keys(group, 2)
		15:
			if event == "petition":
				return round_keys(group, 2)
		29, 30, 31:
			if event == "pursuit":
				return [{29: "279", 30: "27c", 31: "284"}[group]]
		32:
			# $BD4D → $EB75(32) → $BD61，关羽与曹操阵前相见。
			if event == "opening":
				return [key, "28a", "28b"]
		41:
			if event == "withdraw":
				return round_keys(group, 1)
		42:
			if event in ["307", "310", "311"]:
				return [event]
		50:
			if event == "recall":
				return round_keys(group, 2)
		66, 67, 69:
			if event == "relief" or event == "round":
				return round_keys(group, 1)
		115:
			if event == "opening":
				return [key, "741"]
			if event == "challenge":
				return ["745"]
		116:
			if event == "retreat":
				return ["767"]
		117:
			if event == "opening":
				return [key, "76a"]
	return [] if key.is_empty() else [key]
