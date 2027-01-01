extends RefCounted
const Choices = preload("res://game/story/story_choices.gd")
const Paths = preload("res://game/world/story_paths.gd")
# 日版 $AC56、$AC97 只检查和收走西洞的剧情弓。同名武器的编号是 $46。
const OFFERING_BOW := 0x78
## 平定荆襄。原卡 stage-4（兵力表 3 沿用，$6010=4）：彝陵、襄阳、兵符、南郡破曹仁、
## 樊城吕布与锦囊之计、零陵桂阳武陵长沙四郡、吕布叛亡、新野会盟收马良马谡。
## 阶段编号写入 flags.chapter_five。
enum Step {
	TALLY,
	XIANGYANG,
	NANJUN,
	FANCHENG,
	JINNANG,
	LINGLING,
	GUIYANG,
	WULING,
	CHANGSHA,
	REBEL,
	ALLIANCE,
	COMPLETE
}

const GOALS := [
	"荆州 · 查访陈矫的兵符",
	"襄阳 · 夏侯惇",
	"南郡 · 击破曹仁",
	"樊城 · 吕布据城",
	"南郡 · 锦囊定计",
	"零陵 · 刘度归降",
	"桂阳 · 赵范设宴",
	"武陵 · 放下吊桥",
	"长沙 · 黄忠魏延",
	"马良庄 · 复命",
	"新野 · 马良兄弟入盟"
]


# $6344 的外城战与内城守将分开记。荆州、襄阳、夷陵可以按任意顺序攻略。
static func has_fallen(f: Dictionary, city: String) -> bool:
	if f.get("done_34", false) or f.get("done_38", false) or f.get("done_40", false):
		return true
	match city:
		"39":
			return f.get("done_39", false) or f.get("done_35", false)
		"41":
			return f.get("done_33", false) or f.get("done_36", false)
	return f.get("done_37", false)


static func isolated(f: Dictionary) -> bool:
	return has_fallen(f, "1C") and has_fallen(f, "39") and has_fallen(f, "41")


# $8C60 取四郡并收黄忠后才有马良家的报信人。目标只指引下一站，不限制四郡的攻略顺序。
static func south_goal(f: Dictionary) -> int:
	if not f.get("done_46", false):
		return Step.LINGLING
	if not f.get("done_48", false):
		return Step.GUIYANG
	if not f.get("done_49", false):
		return Step.WULING
	if not f.get("done_51", false) or not f.get("huangzhong_done", false):
		return Step.CHANGSHA
	return Step.REBEL


static func goal(step: int, f: Dictionary, has_tally: bool, has_bow: bool) -> String:
	if step <= Step.NANJUN:
		if not has_fallen(f, "1C"):
			return "荆州 · 击破陈矫"
		if not has_tally and not isolated(f):
			return "荆州大殿 · 调查宝座前"
		if not has_fallen(f, "39"):
			return GOALS[Step.XIANGYANG]
		if not has_fallen(f, "41"):
			return "夷陵 · 击破曹昂"
		return GOALS[Step.NANJUN]
	if step == Step.JINNANG:
		if f.get("jinnang_done", false):
			return "樊城 · 临战开锦囊"
		return "南郡城内 · 访庞统取锦囊"
	if step == Step.WULING and not f.get("gong_pledged", false):
		return "武陵东南海岸 · 访巩志"
	if step == Step.CHANGSHA and f.get("done_51", false):
		if f.get("bow_requested", false) and not has_bow:
			return "长沙西洞 · 寻养由弓"
		return "长沙城内 · 拜访黄忠"
	if step == Step.REBEL:
		if f.get("done_52", false):
			return "零陵 · 追击吕布"
		if f.get("lv_rebel", false):
			return "桂阳 · 平定吕布之乱"
	return GOALS[step] if step < GOALS.size() else ""


static func jinnang() -> Array:
	# $A4CE 交付成功后才有邀贤两句。不重播同一段锦囊原文。
	return [["say", "300"], ["gift", "300", [["flag", "jinnang_done"]]]]


static func yiji_offer() -> Array:
	return [["say", "570"], Choices.recruit("570", "收下伊籍吗", [["flag", "yiji_done"]])]


# $AE32 两人分别应召离殿，先后顺序不限。两人都见过后才转入水镜来使。
static func ma_brothers(id: int, flags: Dictionary) -> Array:
	var liang := id == 16
	var actions := [
		["say", "5a3" if liang else "5a4"],
		["march_out", [[453 if liang else 454, 0x76e3e, false]]],
		["flag", "met_liang" if liang else "met_su"]
	]
	if not flags.get("met_su" if liang else "met_liang", false):
		return actions
	return (
		actions
		+ [
			["fade", "out", 16],
			["join", 16],
			["join", 17],
			["audience", Vector2i(7, 6)],
			["fade", "in", 16],
			["say", "5a8"],
			["cue", "envoy"],
			["march", [[455, 0x7716c, true]]],
			["turn", 455, Vector2.RIGHT],
			["say", "5a9"],
			["march_out", [[455, 0x7717b, false]]],
			["cue", ""],
			["say", "5aa"],
			["leave", [8]],
			["flag", "alliance_done"],
			["say", "5ab"],
			["march", [[456, 0x76f6c, true]]],
			["stage", Step.COMPLETE]
		]
	)


static func weiyan_offer() -> Array:
	return Choices.recruit("372", "收下魏延吗", [["flag", "weiyan_done"]])


static func speak(
	step: int,
	code: String,
	id: int,
	flags: Dictionary,
	slot := -1,
	party: Array = [],
	face := Vector2.UP,
	hero_x := 28
) -> Array:
	match code:
		"92":
			if step == Step.ALLIANCE:
				if id == 273:
					return [["say", "5a2"]]
				if id in [16, 17]:
					return ma_brothers(id, flags)
		"50":
			if id == 273:
				return [["say", "2c1"]]
		"38":
			# $A18D/$A1BB 消息由江夏居民出售。未曾打听也可以攻打荆州。
			if slot == 220 and not flags.get("tally_hint", false):
				# $A1EC 从第 28 列走到屏幕 X=$E0，消息到手后才离场。
				return [
					["say", "2c7"],
					[
						"ask",
						"花五百金打听兵符吗",
						[
							["pay", 500, "6f"],
							["say", "2c8"],
							["march_out", [[220, 0x761f5, false]]],
							["flag", "tally_hint"]
						],
						"2c7"
					]
				]
			if slot >= 215 and slot <= 219:
				return [["say", ["2ca", "2c3", "2c5", "2c6", "2c4"][slot - 215]]]
		"1C":
			if slot == 113:
				return [["say", "2d4"], ["ask", "拿到兵符了吗", "2d4", "2d4"]]
			if slot >= 109 and slot <= 114:
				return [["say", ["2d0", "2d7", "2d2", "2d3", "2d4", "2d1"][slot - 109]]]
		"3B":
			if id == 13 and step < Step.ALLIANCE and not flags.get("yiji_done", false):
				return yiji_offer()
		"42":
			if slot == 267:
				if face != Vector2.UP or 8 not in party:
					return [["say", "2f7"]]
				return [
					["say", "2f7"],
					["say", "2f8"],
					["march", [[267, [0x7633d, 0x76344], false]]],
					["turn", 267, Vector2.LEFT],
					["cue", "pang_open"]
				]
		"R47-26":
			if id == 15 and step == Step.JINNANG and not flags.get("jinnang_done", false):
				return jinnang()
		"R47-8":
			if slot in [80, 81]:
				if flags.get("done_55", false):
					return [["say", "59d"]]
				var ready := step >= Step.REBEL
				if not ready and not flags.get("met_ma", false) and 13 not in party:
					return [["say", "31c"]]
				return [
					["say", "312" if ready or flags.get("met_ma", false) else "31d"],
					["march", Paths.orders(0x7659d, {4: 80, 5: 81})],
					["turn", 80, Vector2.DOWN],
					["turn", 81, Vector2.DOWN],
					["cue", "ma_open"]
				]
			if id == 16:
				if step >= Step.REBEL:
					return [["say", "587"]]
				if flags.get("met_ma", false):
					return [["say", "322"]]
				return [["say", "31e"], ["say", "31f"], ["say", "320"], ["flag", "met_ma"]]
			if id == 17:
				return [["say", "588" if step >= Step.REBEL else "321"]]
		"00", "01":
			# 鲍隆、黄忠作为守门人接受交谈，胜后才让出城门。
			if id == 53 and not flags.get("done_47", false):
				return [["say", "330"], ["battle", 47]]
			if id == 70 and not flags.get("done_50", false):
				return [["say", "36c"], ["say", "36d"], ["say", "36e"], ["battle", 50]]
		"P25-16", "V3D-16-25":
			if id == 56 and not flags.get("gong_pledged", false):
				# $AA41 从南面交谈到 $D0，东面交谈到 $C0，均先走五格。
				return [
					["say", "350"],
					[
						"ask",
						"是刘备军吗",
						[
							["say", "351"],
							["say", "352"],
							["march_out", [[251, [0x76a4e, 0x76a5b, 0x76a62], false]]],
							["flag", "gong_pledged"]
						],
						"350"
					]
				]
		"47":
			if id == 55 and flags.get("gong_pledged", false) and not flags.get("done_49", false):
				return [["say", "354"], ["battle", 49]]
		"43":
			if slot >= 276 and slot <= 278 and flags.get("done_55", false):
				return [["say", ["59c", "59b", "59a"][slot - 276]]]
		"46":
			if flags.get("lv_rebel", false):
				if slot == 292:
					return [["say", "590"]]
				if slot >= 297 and slot <= 299:
					return [["say", ["591", "592", "593"][slot - 297]]]
		"9E":
			if id == 278:
				return [["say", "342"]]
		"45":
			if id == 69 and not flags.get("weiyan_done", false):
				return [["say", "372"], weiyan_offer()]
	return []


# $8D1A/$8D49 站在入口才演出城内迎击，不会在从商店出来时重触发。
static func enter(code: String, cell: Vector2i, f: Dictionary, party: Array, living: Array) -> Array:
	if code == "39" and cell == Vector2i(30, 14) and not has_fallen(f, code):
		return [["march", [[223, 0x74d30, false, 30]]], ["say", "2d8"], ["battle", 35]]
	if code == "41" and cell == Vector2i(9, 28) and not has_fallen(f, code):
		return [["march", [[261, 0x74d5f, false, 30]]], ["say", "2df"], ["battle", 36]]
	if (
		code == "46"
		and cell == Vector2i(14, 28)
		and f.get("done_47", false)
		and not f.get("done_48", false)
		and 8 in party
	):
		# $8CA7 查孔明是否随军。$A728 单独查第二个编队槽的兵力状态。
		return feast(party.size() > 1 and party[1] in living)
	return []


# $8CA0/$A728→$A878。先在桂阳城外击退鲍隆，进城赴宴时只打一场解围战。
static func feast(has_company: bool) -> Array:
	var answer := [["say", "333"], ["say", "334"], ["say", "335"]] if has_company else []
	return (
		[["cue", "welcome"], ["march", [[501, 0x74cf4, true, 30]]], ["say", "332"]]
		+ answer
		+ [
			["cue", "invitation"],
			["turn", 501, Vector2.UP],
			["escort_feast", 296, Paths.tiles(0x76769)],
			["cue", "departing"],
			["escort_feast", 296, Paths.tiles(0x76777)],
			["fade", "out", 3],
			["feast_hall"],
			["cue", "feast"],
			["fade", "in", 3],
			["escort_feast", 500, Paths.tiles(0x767e4)],
			["turn", 501, Vector2.DOWN],
			["wait", 30],
			["say", "336"],
			["cue", "ambush"],
			["march", Paths.orders(0x7680f, {5: 502, 6: 503}, [5, 6])],
			["turn", 502, Vector2.RIGHT],
			["turn", 503, Vector2.LEFT],
			["say", "337"],
			["cue", "rescue"],
			["march", Paths.orders(0x7684d, {7: 504}, [7])],
			["say", "338"],
			["feast_party"],
			["battle", 48]
		]
	)


# $AD00 关羽先行 64 帧，吕布随后追 96 帧。$AD57 对白后吕布回头奔向樊城。
static func lure(group: int) -> Array:
	if group == 42:
		return [
			["fade", "out", 3],
			["field_pos", 241, 232, Vector2.UP],
			["cue", "lure_run"],
			["turn", 367, Vector2.DOWN],
			["fade", "in", 3],
			["march", Paths.orders(0x76d29, {3: 367})],
			["cue", "lure_chase"],
			["march", Paths.orders(0x76d3d, {3: 367, 4: 504}, [4])],
			["battle", 43]
		]
	return [
		["cue", "lure_return"],
		["turn", 367, Vector2.DOWN],
		["march", Paths.orders(0x76d91, {4: 504})],
		["battle", 44]
	]


static func welcome_lu(full_party: bool) -> Array:
	# $A978 检查第二位赶到的将领。吕布请命留守桂阳，不占玩家队伍名额。
	var reply := (
		[
			["say", "33a"],
			["say", "33b"],
			["say", "33c"],
			["say", "33d"],
			["say", "33e"],
			["say", "33f"],
			["say", "340"]
		]
		if full_party
		else [["say", "34f"]]
	)
	return (
		[["feast_guests"]]
		+ reply
		+ [
			["say", "341"],
			["fade", "out", 10],
			["cue", ""],
			["audience", Vector2i(7, 6)],
			["fade", "in", 10],
			["flag", "banquet_done"],
			["south_goal"]
		]
	)


static func after_battle(
	step: int, group: int, outcome: String, flags: Dictionary = {}, full_party := true
) -> Array:
	if outcome != "win" or group < 0:
		return []
	match group:
		33, 35, 36, 37, 39:
			return [["stage", Step.NANJUN if isolated(flags) else Step.XIANGYANG]]
		34, 38:
			# $A352 曹仁退往樊城。镜头先跟曹仁，再换吕布五将夺城。
			return [
				["stage", Step.FANCHENG],
				["fade", "out", 3],
				["field_pos", 247, 248, Vector2.UP],
				["cue", "ren_leaves"],
				["fade", "in", 3],
				["march", [[5, 0x763d7, false]]],
				["fade", "out", 3],
				["cue", ""],
				["deploy_lu"],
				["field_pos", 241, 230, Vector2.DOWN],
				["cue", "ren_arrives"],
				["fade", "in", 3],
				["march", [[5, 0x76474, false]]],
				["battle", 40]
			]
		40:
			return [
				["fade", "out", 3],
				["cue", ""],
				["recall_lu"],
				["field_pos", 247, 248, Vector2.UP],
				["fade", "in", 3]
			]
		41, 42, 44:
			# 正面攻下或用计夺城都要解锁通往四郡的洞口。
			return [["cue", ""], ["flag", "fan_taken"], ["south_goal"]]
		45, 46, 47, 50, 51:
			return [["south_goal"]]
		48:
			return welcome_lu(full_party)
		49:
			# $AAA7..$AB97 金旋逃到吊桥前。巩志现身后放桥，队伍恢复在南岸。
			return [
				["cue", "jin_xuan"],
				["wuling_view", true],
				["march", [[307, 0x76ae5, false]]],
				["say", "356"],
				["wait", 120],
				["say", "357"],
				["say", "358"],
				["cue", "archer"],
				["turn", 307, Vector2.UP],
				["say", "359"],
				["say", "35a"],
				["say", "35b"],
				["say", "35c"],
				["cue", "gong"],
				["say", "35d"],
				["wuling_view", false],
				["cue", ""],
				["say", "35e"],
				["bridge"],
				["south_goal"]
			]
		55:
			return [["stage", Step.ALLIANCE]]
	return []


static func valid_party(state: Dictionary) -> bool:
	if not state.flags.has("chapter_five"):
		return true
	var step = state.flags.chapter_five
	if not step is int or step < 0 or step > Step.COMPLETE:
		return false
	if state.chapter != 5:
		return false
	return 1 in state.order + state.reserve
