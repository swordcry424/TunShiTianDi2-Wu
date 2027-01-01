extends RefCounted
## 日版 $CB1B 的 54 处剧情选择，按对白号查找分支。
## ask 的第 3、4 项分别为“是”和“否”。字符串取原卡分支，数组保留剧情专用动作。
static var data: Dictionary = preload("res://data/story/story_choices.json").data


static func answer(question: Array, index: int) -> Array:
	var side = question[2 + index]
	if side is Array:
		return side
	var record: Dictionary = data[side]
	var key := "yes" if index == 0 else "no"
	var actions := []
	for page in record[key]:
		actions.append(["say", page])
	if record.has(key + "Battle"):
		actions.append(["battle", int(record[key + "Battle"])])
	if record.get("repeat", "") == key:
		actions.append(question)
	return actions


# 普通对白独立结束，信物与材料的使用等下一次主动交谈。
# 原卡对白本身调用 $CB1B 的问答（如 #5BF 索酒）不走这里。
static func item_on_revisit(party, heard: String, line: String, item: Variant, accept: Array) -> Array:
	if not party.s.flags.get(heard, false):
		return [["say", line], ["flag", heard]]
	var items: Array = item if item is Array else [item]
	for id in items:
		if not party.carries(id):
			return [["say", line]]
	return [["use", item, accept]]


## $801B 编入队伍，$D277 说加入对白，$ECD7 在末页播放庆祝曲。
## 陈登重新归队和廖化放人各有自己的动作，仍从相同记录读取分支。
static func recruit(key: String, title: String, after: Array = []) -> Array:
	var event: Dictionary = data[key]
	var who := int(event.join)
	var line: String = event.yes[0]
	return ["ask", title, [["join", who], ["say", line, true]] + after, key]
