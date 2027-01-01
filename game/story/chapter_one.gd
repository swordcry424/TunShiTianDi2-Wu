extends RefCounted
## 徐州沉浮。规则只读取阶段和事件参数，返回顺序执行的指令，不持有界面或地图节点。
## 阶段编号会写入存档。-1 留给地图目录和旧版自由探索记录。
enum Step {
	AUDIENCE,
	PALACE,
	CITY,
	JI_LING,
	YUAN_YIN,
	YUAN_SHU,
	RETURN,
	CHE_ZHOU,
	CHEN_DENG,
	SIEGE,
	LETTER,
	FERRY,
	COMPLETE
}

const MAP := 0x6e
const LETTER := 0x64
const BATTLES := {Step.JI_LING: 0, Step.YUAN_YIN: 1, Step.YUAN_SHU: 2, Step.CHE_ZHOU: 3, Step.SIEGE: 4}
const AFTER_WIN := [Step.YUAN_YIN, Step.YUAN_SHU, Step.RETURN, Step.CHEN_DENG]
const GOALS := [
	"前往宫门会合关羽",
	"前往宫门会合关羽",
	"出宫会合张飞",
	"徐州东南 · 纪灵",
	"沿路向北 · 袁胤",
	"徐州山洞 · 袁术",
	"返回徐州",
	"徐州城中 · 车胄",
	"与陈登交谈",
	"出城突围",
	"东北村中拜访郑玄",
	"穿过徐州山洞，北上渡河",
	"第一章完 · 已渡河至河北"
]


static func visible(step: int, code: String, id: int, escorts: bool) -> bool:
	if step < 0:
		return true
	match code:
		"00", "01":
			return (
				id == 327 or (id == 0x19 and step == Step.JI_LING) or (id == 0x17 and step == Step.YUAN_YIN)
			)
		"0D":
			if id in [201, 240]:
				return step <= Step.RETURN and not escorts
			return step <= Step.RETURN
		"02":
			match id:
				3:
					return step == Step.CITY
				0x101:
					return step <= Step.RETURN
				7:
					return step == Step.CHE_ZHOU or step == Step.CHEN_DENG
				0xf1:
					return step == Step.CHE_ZHOU
		"04":
			if id == 0x13:
				return step == Step.YUAN_SHU
		"1E":
			# $EABC 只显示 $64C4 == $80 的郑玄，$B998 在徐州撤退后写入。
			if id == 0x104:
				return step >= Step.LETTER
		"20":
			if id == 0x09:
				return false  # 后续章节的关平候场位
	return true


static func recruit(id: int, step := Step.AUDIENCE) -> Array:
	match id:
		0x109:
			return [
				["say", "102"],
				[
					"ask",
					"让朱灵、路昭同行？",
					[["join", 201], ["join", 240], ["stage", maxi(step, Step.PALACE)], ["say", "104"]],
					"102"
				]
			]
		2:
			return [
				["say", "10a"],
				["ask", "让关羽担任先锋？", [["join", 2], ["stage", Step.CITY], ["say", "10b"]], "10a"]
			]
		3:
			return [
				["say", "107"],
				["ask", "让张飞一同出征？", [["join", 3], ["stage", Step.JI_LING], ["say", "108"]], "107"]
			]
		7:
			return [
				["say", "11b"],
				["ask", "收下陈登？", [["join", 7, 201], ["stage", Step.SIEGE], ["say", "11d"]], "11b"]
			]
	return []


static func guard(id: int) -> Array:
	match id:
		0x19:
			return [["say", "113"], ["battle", 0]]
		0x17:
			return [["say", "114"], ["battle", 1]]
		0x13:
			return [["say", "115"], ["battle", 2]]
	return []


static func speak(step: int, code: String, id: int, flags: Dictionary, has_map: bool, escorts: bool) -> Array:
	match code:
		"0D":
			if id == 0x109:
				if step <= Step.RETURN and not escorts:
					return recruit(id, step)
				return [["say", "103"]]
		"02":
			match id:
				3:
					return recruit(3)
				0x101:
					if flags.get("dong_cheng", false):
						return [["say", "112"]]
					return [["flag", "dong_cheng"], ["say", "111"]]
				0xf1:
					return [["say", "11a"], ["battle", 3]]
				7:
					if step == Step.CHEN_DENG:
						return recruit(7)
					return [["say", "119"]]
		"00", "01", "04":
			return guard(id)
		"1E":
			if id == 0x104:
				if step >= Step.FERRY:
					return [["say", "124"]]
				if step < Step.LETTER:
					return []
				if not has_map:
					if flags.get("asked_map", false):
						return [["say", "1e2"]]
					return [["flag", "asked_map"], ["say", "1e1"]]
				# 日版 $AA13 查地图宝箱位。$123 写信后由 $AA26 交付，地图一直留在队伍中。
				return [["say", "123"], ["gift", "123", [["stage", Step.FERRY]]]]
	return []


static func return_to_city(escorts: bool) -> Array:
	# $85B6 从 $62C9 判断朱灵是否同行。未入队时直接跳至 $8614。
	var events := (
		[["say", "118"], ["leave", [201, 240]], ["depart", 0x102], ["depart", 0x103]] if escorts else []
	)
	return events + [["stage", Step.CHE_ZHOU]]


static func after_battle(step: int, group: int, outcome: String) -> Array:
	if group < 0 or BATTLES.get(step, -1) != group:
		return []
	if group == 4:
		# 突围时打散包围军也会与关张失散。回攻徐州仍由第 5 战单独判定。
		if outcome not in ["escape", "win"]:
			return []
		return [["leave", [2, 3]], ["look_around"], ["say", "126"], ["stage", Step.LETTER]]
	if outcome != "win":
		return []
	return [["stage", AFTER_WIN[group]]]


static func valid_party(state: Dictionary) -> bool:
	if not state.flags.has("chapter_one"):
		return true
	var step = state.flags.chapter_one
	if not step is int or step < 0 or step > Step.COMPLETE:
		return false
	# 旧版在渡河北岸就切到兵表 2。兼容这些通关记录，载入时还原为原卡的兵表 1。
	if state.chapter != 1 and (step != Step.COMPLETE or state.chapter != 2):
		return false
	var ids: Array = state.order + state.reserve
	var expected := [1]
	# PALACE 是宫门前已接受援军的旧存档阶段。遇关羽后以实际队伍为准。
	if step == Step.PALACE or (step >= Step.CITY and step <= Step.RETURN and 201 in ids):
		expected.append_array([201, 240])
	if step >= Step.CITY and step < Step.LETTER:
		expected.append(2)
	if step >= Step.JI_LING and step < Step.LETTER:
		expected.append(3)
	if step >= Step.SIEGE:
		expected.append(7)
	return ids.size() == expected.size() and expected.all(func(id): return ids.has(id))
