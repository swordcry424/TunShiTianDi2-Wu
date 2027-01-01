extends RefCounted
## 内部仍使用北伐末期的经验、兵力和金钱档。
const JING := [2, 9, 12, 230, 13, 7]
# 新增战役用独立键，保留旧档 n4 到 n18 的含义。
const MAIN := ["n1","n2","n3","xiangyang","n4","n5","n6","n7","n8","n9","n10","n13",
	"n12","n11","n14","n15","n16","n17","n18"]
const COUNTIES := ["ling", "gui", "wu", "sha"]
const SIX := ["inn", "court", "edict", "capital", "office", "alarm", "depart"]
const COUNCILS := {
	"mai_in":["mai","3F"], "refuse":["mai","3F"], "night":["mai","3F"],
	"relief_in":["rescue","92"], "reunion":["meet","92"],
	"defense":["sortie","34"], "assemble":["southbound","92"], "home":["palace","96"]
}
const GOALS := {
	"inn":"洛阳客栈休整", "court":"往洛阳大殿听诏", "edict":"找殿东传令兵班师",
	"capital":"长安大殿复命", "office":"往长安编成所整军", "alarm":"再入长安大殿",
	"depart":"与刘备交谈，救援荆州", "fan_battle":"再攻南郡城门", "fan":"南下救南郡", "mai":"回麦城大殿",
	"rescue":"新野西南入博望坡", "feint":"深入博望坡", "south":"从博望坡南口出",
	"forest":"沿临沮小路突围", "meet":"过博望坡攻取襄阳", "yiling":"襄阳西南渡江往夷陵",
	"camp":"东北问老卒或城下入夜", "fire":"往东北水边与朱然交谈", "relief":"回夷陵城下解围",
	"nan":"东进收复南郡", "retake":"北上夺樊城", "ships":"进樊城与门内军士交谈",
	"strategy":"到樊城大殿议事", "southbound":"出新野南下取荆州城",
	"march_xia":"南下攻取江夏城", "dock":"进江夏大殿议水战",
	"counties":"东洞取四郡或找军士回师", "sortie":"出襄阳西行破阵", "ford":"追至西南渡口",
	"raft":"樊城渡登船北行", "lock":"江夏渡外按确定放木排", "xia":"江夏渡登岸取江夏",
	"split":"江夏大殿分兵", "jing":"北取荆州城", "raid":"从江夏渡登船东下",
	"water":"东进夺取水门", "niu":"东进牛渚", "gate":"建业渡上岸，东南攻城",
	"palace":"建业城北过桥攻宫门", "done":"天下一统"
}

static func start(s: Dictionary):
	if not s.flags.has("east") and not s.flags.has("wu") and not s.flags.get("end_done", false):
		s.flags.east = {"stage":"court" if s.flags.get("luoyang_rest", false) else "inn",
			"taken":[], "won":[], "seen":[], "water":false, "steps":0}

static func stage(s: Dictionary) -> String:
	return s.get("flags", {}).get("east", {}).get("stage", "")

# 招魂丹、智复丹（商店用 97）、会心丹、野营帐、金仙丹。
const SUPPLIES := [98, 97, 88, 93, 87]

static func supplies(s: Dictionary, stock: Array) -> Array:
	var at := stage(s)
	if not at or at in SIX:
		return stock
	var result := stock.duplicate()
	for k in SUPPLIES:
		if k not in result:
			result.append(k)
	return result

# 建业渡是大地图服务点，无城镇行号。只在牛渚战后、城门首战前开放。
const DOCK := -1

static func training(s: Dictionary, site: int, town: Dictionary) -> Dictionary:
	var at := stage(s)
	if not at or at in ["inn", "court", "edict", "capital", "office"]:
		return town
	var progress: Dictionary = s.flags.east
	var won: Array = progress.get("won", [])
	match site:
		0x3c:
			if "n3" in won and not progress.has("main"):
				return town.merged({"train": 70000, "goal": 50}, true)
		0x44:
			if "n8" in won:
				return town.merged({"train": 80000, "goal": 53}, true)
		0x38:
			if "n12" in won and "n13" in won:
				return town.merged({"train": 90000, "goal": 56}, true)
		DOCK:
			if at == "gate" and "n16" in won and not progress.has("queue"):
				return {"train": 100000, "goal": 60}
	return town

static func gate_queue(taken: Array) -> Array:
	return COUNTIES.filter(func(key): return key not in taken) + ["n17"]

static func valid(s: Dictionary) -> bool:
	if s.flags.has("wu") or s.flags.has("deferred_wu"):
		return false
	if not s.flags.has("east"):
		return not s.flags.get("end_done", false) and s.flags.get("chapter_six", -1) != preload("res://game/story/chapter_six.gd").Step.COMPLETE
	var p = s.flags.east
	if s.chapter != 6 or not p is Dictionary or not p.get("stage") in GOALS:
		return false
	if not p.get("water") is bool or not p.get("steps") is int:
		return false
	for key in ["taken","won","seen"]:
		if not p.get(key) is Array:
			return false
		var used := {}
		for item in p[key]:
			if not item is String or used.has(item) or (key == "taken" and item not in COUNTIES):
				return false
			used[item] = true
	if p.has("council") and (not COUNCILS.has(p.council) or COUNCILS[p.council][0] != p.stage):
		return false
	if p.steps < 0 or not p.taken.all(func(k): return k in p.won):
		return false
	for battle in p.won:
		if battle not in COUNTIES and battle not in preload("res://data/story/east_battles.json").data.waves:
			return false
	if p.stage in ["fan","fan_battle","mai","rescue","feint","south","forest","sortie","ford","jing"] and not p.has("main"):
		return false
	if p.stage in ["rescue","feint","south"] and not p.has("guan"):
		return false
	if (p.stage == "done") != s.flags.get("end_done",false):
		return false
	for key in ["main","guan"]:
		if not p.has(key):
			continue
		var saved = p[key]
		if not saved is Dictionary or not saved.get("order") is Array or not saved.get("advisor") is int:
			return false
		if saved.order.is_empty() or saved.order.size() > 7 or not saved.get("form") is int:
			return false
		for id in saved.order:
			if not id is int or not s.members.has(str(id)) or saved.order.count(id) != 1:
				return false
	return p.get("queue", []) is Array and (not p.has("queue") or p.queue == gate_queue(p.taken))

static func fixed(at: String) -> Array:
	match at:
		"fan","fan_battle","mai","forest": return JING
		"depart","rescue","feint","south": return [8,171,5]
		"meet": return [8,171]
		"sortie","ford": return [171]
		"jing": return [2]
	return [8]

static func posted(at: String, id: int) -> bool:
	if id in [1,3,4]:
		return true
	if at in ["fan","fan_battle","mai","forest"]:
		return id not in JING
	if at in SIX or at in ["rescue","feint","south"]:
		return id in JING
	if at in ["yiling","camp","fire","relief","nan","retake","ships","strategy","counties"]:
		return id == 171
	return at == "jing" and id == 8

static func cap(at: String, id: int, normal: int) -> int:
	if id in JING:
		if at == "fan_battle":
			return maxi(1, normal * 4 / 5)
		if at in ["mai","forest"]:
			return maxi(1, normal * 2 / 5)
	return normal
