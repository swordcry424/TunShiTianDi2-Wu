extends RefCounted
## 河北·关羽脱曹。前半段随关羽护嫂过五关（bank E 队），投书过关后
## $EC42/$ECF1 视角切回刘备（bank F 队）。规则返回顺序指令，不持有节点。
## 阶段编号写入存档 flags.chapter_two；视角存 flags.chapter_two_view。
## 关口按 $F7DE 查目标格。古城的 16 号事件只对话，蔡阳和郭图分别在城外迎战。
enum Step {
	AUDIENCE,
	GUAN_LEAVE,
	SLUICE,
	DONG_LING,
	LUO_PASS,
	XINGYANG,
	QIN_QI,
	FERRY,
	BANDITS,
	GUCHENG,
	GUANDING,
	REUNION,
	CAI_YANG,
	ESCAPE,
	COMPLETE
}

# $8186 的前两条换队记录。坐标是扣除分屏原点后的格子，回程在门外一格落脚。
# 沿用 AUDIENCE，插入枚举会使所有后续存档错位。
const Tables = preload("res://game/story/field_tables.gd")
const Choices = preload("res://game/story/story_choices.gd")
static var BAIMA := {Tables.at(6): 6, Tables.at(7): 7, Tables.at(8): 8}
const LADY := 0xfa
const GUAN_ROOM := ["19", Vector2i(5, 7), "17", Vector2i(25, 5), Vector2i(253, 86)]
const LIU_ROOM := ["20", Vector2i(7, 4), "10", Vector2i(23, 22), Vector2i(319, 20)]
const AUTO := {
	Step.AUDIENCE: [8, []],
	Step.SLUICE: [9, []],
	Step.DONG_LING: [10, []],
	Step.XINGYANG: [12, []],
	Step.QIN_QI: [13, []],
	Step.BANDITS: [15, []]
}
# $F7DE 先查大地图目标格，再处理门表。入口上的战斗不可在房内补触发。
static var GATES := {
	Step.SLUICE: Tables.at(9),
	Step.DONG_LING: Tables.at(10),
	Step.QIN_QI: Tables.at(13),
	Step.BANDITS: Tables.at(15)
}
static var GUCHENG := Tables.at(16)
const BATTLES := {Step.LUO_PASS: 11, Step.GUCHENG: 17, Step.CAI_YANG: 17, Step.ESCAPE: 18}

const AFTER_WIN := {
	9: Step.DONG_LING,
	10: Step.LUO_PASS,
	11: Step.XINGYANG,
	12: Step.QIN_QI,
	13: Step.FERRY,
	14: Step.BANDITS,
	17: Step.ESCAPE,
	18: Step.COMPLETE
}

const GOALS := [
	"冀州大殿 · 面见袁绍",
	"关羽房 · 接夫人同行",
	"泗水关 · 孔秀",
	"东岭关 · 韩福",
	"镇国寺 · 卞喜赴宴",
	"荥阳 · 王植举火",
	"孟津渡口 · 秦琪拦河",
	"渡河 · 夏侯惇追至",
	"阳城山 · 周仓",
	"古城 · 见张飞",
	"关定庄 · 拜访关定",
	"冀州 · 关平送信",
	"古城西 · 迎战蔡阳",
	"冀州大殿 · 向袁绍辞行",
	"关定庄 · 兄弟重逢"
]


static func won(flags: Dictionary, group: int) -> bool:
	if flags.get("done_%d" % group, false):
		return true
	return (
		(group == 15 and flags.get("beat_zhou_cang", false))
		or (group == 16 and flags.get("beat_zhang_fei", false))
	)


# $ABFD 同时放开阳城山与古城。关定 $AC80 才要求张飞、赵云、周仓三人齐备。
static func gucheng_open(step: int) -> bool:
	return step in [Step.BANDITS, Step.GUCHENG]


static func reunion_stage(members: Dictionary) -> int:
	if not members.has("12"):
		return Step.BANDITS
	return Step.GUANDING if members.has("3") and members.has("11") else Step.GUCHENG


static func awaiting(flags: Dictionary, id: int) -> bool:
	# $98E9 投书后关、张留在关定庄，分别带周仓、赵云归队。旧版已全员合队的档案没有此标记。
	return (
		flags.get("guanding_wait", false)
		and not flags.get("guan_returned" if id == 2 else "zhang_returned", false)
	)


static func visible(
	step: int, view: String, code: String, id: int, flags: Dictionary = {}, rom: int = 0
) -> bool:
	if step < 0:
		return true
	match code:
		"19", "S41-16":
			if id == LADY:
				return view == "guan" and step == Step.GUAN_LEAVE
		"16":
			if id == 264:
				return true  # $AA8A 只根据投书等进度换词
			if id == 33:
				return (
					view == "liu"
					and step == Step.AUDIENCE
					and flags.get("yan_fallen", false)
					and not flags.get("wen_joined", false)
				)
		"1A", "S41-18", "P37-5":
			if id in [158, 252]:
				return (
					view == "guan"
					and step == Step.LUO_PASS
					and (code != "P37-5") == flags.get("temple_invited", false)
				)
			if id == 281:
				return step > Step.LUO_PASS
		"1B":
			# 两个胡班槽位，$ABDC 对二者互斥处理。
			if id == 270:
				return (
					view == "guan"
					and step == Step.XINGYANG
					and (rom == 0x6938d) == flags.get("hu_invited", false)
				)
		"06":
			# $ABFD、$AC2D：渡河后开放，入口组15拦截。收将只撤走周仓。
			if id == 254:
				return step > Step.BANDITS or (view == "guan" and step == Step.BANDITS and won(flags, 15))
			if id == 12:
				return view == "guan" and step == Step.BANDITS and won(flags, 15)
		"18":
			if id in [252, 3, 11]:
				if step > Step.GUCHENG:
					return id == 252
				return view == "guan" and gucheng_open(step) and won(flags, 16) and won(flags, 17)
		"P37-1", "13", "S45-2":
			return step >= Step.BANDITS
		"S45-4":
			if id in [2, 3]:
				return step >= Step.REUNION and view == "liu" and awaiting(flags, id)
		"20":
			if id == 9:
				return view == "liu" and step == Step.REUNION
		"00", "01":
			if id == 327:
				return true
			if id == 248:
				return (
					not won(flags, 17)
					and (
						(view == "guan" and gucheng_open(step) and won(flags, 16))
						or (view == "liu" and step == Step.CAI_YANG)
					)
				)
			return false
	return true


# 冀州街坊 $AA26/$AA31，颜良、文丑阵亡后分别从 130/136 两组对白取词。
static func city_line(rom: int, flags: Dictionary) -> String:
	var index := [0x691da, 0x691e3, 0x691f5, 0x691fe, 0x69207, 0x691ec].find(rom)
	if index < 0 or not flags.get("yan_fallen", false):
		return ""
	return "%x" % ((0x136 if flags.get("wen_fallen", false) else 0x130) + index)


static func speak(step: int, view: String, code: String, id: int, party, rom := 0) -> Array:
	var flags: Dictionary = party.s.flags
	match code:
		"19", "S41-16":
			# 141 的事件尾 $974C 把当前人物 $FA 编入队列，并发放未装备的赤兔马。
			if id == LADY and view == "guan" and step == Step.GUAN_LEAVE:
				return [["say", "141"], ["escort"], ["stage", Step.SLUICE]]
		"17":
			if (
				id == 323
				and view == "guan"
				and step == Step.SLUICE
				and not flags.get("guan_gate_open", false)
			):
				return [["say", "143"], ["guards"], ["flag", "guan_gate_open"], ["cue", "passage"]]
		"R45-20":
			if id == 260 and view == "guan":
				if flags.get("hu_letter", false):
					return [["say", "146"]]
				if not flags.get("hu_lodged", false):
					return [["say", "144"], ["lodge"], ["flag", "hu_lodged"]]
				return [["say", "145"], ["gift", "145", [["flag", "hu_letter"]]]]
		"10":
			if rom in [0x691c8, 0x691d1] and step >= Step.BANDITS:
				if not flags.get("yuan_permission", false) and not won(flags, 18) and step != Step.COMPLETE:
					return [["say", "180"]]
				if flags.get("ji_gate_open", false):
					return [["say", "182"]]
				return [["say", "182"], ["guards"], ["flag", "ji_gate_open"], ["cue", "passage"]]
		"16":
			match id:
				264:
					if view != "liu":
						return []
					if step in [Step.ESCAPE, Step.COMPLETE]:
						return [["say", "181"], ["flag", "yuan_permission"]]
					if step != Step.AUDIENCE:
						return []
					# $96A6 取 NPC 槽 4 的颜良。$800F 从队伍槽 3 找空位。
					if not flags.get("yan_joined", false):
						return Choices.item_on_revisit(
							party,
							"yuan_heard",
							"128",
							0x64,
							[
								["take", 0x64],
								["say", "129"],
								["join", 32, 240],
								["flag", "yan_joined"],
								["celebrate"]
							]
						)
					if not flags.get("yan_fallen", false):
						return [["say", "12a"]]
					if not flags.get("wen_joined", false):
						return [["say", "12c"]]
					if not flags.get("wen_fallen", false):
						return [["say", "12f"]]
					# $56D9：投书 → $EC42 快照刘备队、$ECF1 换关羽队（bank E）。
					return [
						["say", "13c"],
						["fade", "out"],
						["title", "13f"],
						["swap"],
						["stage", Step.GUAN_LEAVE],
						["fade", "in"],
						["chen_arrive"],
						["say", "140"],
						["chen_leave"],
						["cue", ""]
					]
				33:
					if not flags.get("yan_fallen", false) or flags.get("wen_joined", false):
						return []
					return [["say", "12d"], question(33)]
		"P37-5":
			if id == 158 and step == Step.LUO_PASS:
				return invitation()
		"1A", "S41-18":
			if id == 158 and step == Step.LUO_PASS:
				return banquet()
			if id == 281 and step > Step.LUO_PASS:
				return [["say", "14f"], ["ask", "在此借宿？", [["lodge"]], "14f"]]
		"1B":
			if id == 270 and step == Step.XINGYANG:
				if won(flags, 12):
					return [["say", "155"], ["stage", Step.QIN_QI]]
				if flags.get("hu_letter_used", false):
					return [["say", "155"]]
				if not flags.get("hu_invited", false):
					return welcome_hu()
				# $A62F 交信只获准出关。留在馆驿仍可选择住宿，触发王植火攻。
				return Choices.item_on_revisit(
					party,
					"hu_invited",
					"153",
					0x70,
					[["take", 0x70], ["say", "154"], ["flag", "hu_letter_used"]]
				)
		"06":
			if id == 12 and view == "guan" and step == Step.BANDITS and won(flags, 15):
				return offer_zhou()
			# 其余三条由原始记录分别取 16C、16D、16E。
			if id == 254 and step > Step.BANDITS:
				return [["say", "16f"]]
		"18":
			if view != "guan" or not gucheng_open(step) or not won(flags, 16) or not won(flags, 17):
				return []
			if id in [3, 11]:
				return [["say", "173" if id == 3 else "18e"], question(id)]
		"S45-4":
			if id in [2, 3] and awaiting(flags, id):
				return [["say", "187" if id == 2 else "184"], question(20 + id)]
		"13", "S45-2":
			if id == 320:
				if view == "guan":
					if step != Step.GUANDING:
						return [["say", "17c"]]
					return [["say", "17d"], ["stage", Step.REUNION]] + reunion(false, true)
				if awaiting(flags, 2) or awaiting(flags, 3):
					return [["say", "183"]]
				if flags.get("guan_ping_adopted", false):
					return [["say", "18d"]]
				return [["say", "18a"], question(9)]
		"00", "01":
			match id:
				248:
					if (
						not won(flags, 17)
						and (step == Step.CAI_YANG or (gucheng_open(step) and won(flags, 16)))
					):  # $5875：蔡阳索命 → 组 17。
						return [["say", "172"], ["battle", 17]]
	return []


static func offer_zhou() -> Array:
	# $166、$167 的 F9 均指向 $9814。战后拒绝保留寨内的再谈位。
	return [["say", "167"], ["ask", "收周仓为步卒？", [["join", 12], ["say", "168", true], ["city_party"]], "167"]]


static func invitation() -> Array:
	return [["say", "14a"], ["lead", 0], ["temple"], ["lead", 1]] + banquet()


static func banquet() -> Array:
	return [["say", "14b"], drink(3)]


static func drink(left: int) -> Array:
	# $97DA 每饮一杯，现有兵力右移一位。三杯后中计或中途识破，均接 11 组。
	var accept := [["drink"]]
	if left > 1:
		accept += [["say", "14c"], drink(left - 1)]
	else:
		accept += [["say", "14d"], ["battle", 11]]
	return ["ask", "饮酒？", accept, "14b"]


static func welcome_hu() -> Array:
	return [["say", "152"], ["lead", 2]] + hu_at_inn()


static func hu_at_inn() -> Array:
	# $8765 换为馆驿前的胡班并转身。#153 结束就交还行军控制。
	return [["flag", "hu_invited"], ["face_hu"], ["say", "153"]]


static func question(role: int) -> Array:
	# $96BC、$988E、$98A6、$9935、$9965、$ACB7 的否分支只重问，不重复入队和开场白。
	match role:
		33:
			return [
				"ask", "让文丑随军出战白马坡？", [["join", 33, 32], ["flag", "wen_joined"], ["say", "12e", true]], "12d"
			]
		3, 11:
			return [
				"ask",
				"让张飞同行？" if role == 3 else "让赵云同行？",
				[
					["join", 3] if role == 3 else ["join", 11],
					["say", "175" if role == 3 else "190", true],
					["city_party"]
				],
				"174" if role == 3 else "18e"
			]
		22, 23:
			return [
				"ask",
				"关羽、周仓归队？" if role == 22 else "张飞、赵云归队？",
				[["rejoin", role - 20], ["say", "189" if role == 22 else "186", true]],
				"187" if role == 22 else "184"
			]
		9:
			return ["ask", "收关平为义子？", [["say", "18c"], ["lodge"], ["flag", "guan_ping_adopted"]], "18a"]
	return []


static func reunion(in_room: bool, cai_defeated: bool) -> Array:
	var scene := []
	if not in_room:
		scene = [["fade", "out"], ["title", "17e"], ["handover"], ["swap"], ["fade", "in"]]
	return (
		scene
		+ [
			["messenger"],
			["say", "17f"],
			["join", 7],
			["join", 9, LADY],
			["deploy", [1, 7, 9], false],
			["celebrate"],
			["stage", Step.ESCAPE if cai_defeated else Step.CAI_YANG]
		]
	)


static func after_battle(step: int, group: int, outcome: String) -> Array:
	if outcome != "win" or group < 0:
		return []
	if (
		AUTO.get(step, [0, []])[0] == group
		or BATTLES.get(step, -1) == group
		or (step == Step.FERRY and group == 14)
	):
		if group == 17 and step == Step.GUCHENG:
			return []
		if AFTER_WIN.has(group):
			return [["stage", AFTER_WIN[group]]]
		# 提前全歼时不触发第二回合的 $166。周仓仍在寨内等候。
		match group:
			15:
				return [["flag", "beat_zhou_cang"]]
	return []


static func valid_party(state: Dictionary) -> bool:
	if not state.flags.has("chapter_two"):
		return true
	var step = state.flags.chapter_two
	if not step is int or step < 0 or step > Step.COMPLETE:
		return false
	var view = state.flags.get("chapter_two_view", "guan")
	if state.chapter != 2 and step != Step.COMPLETE:
		return false
	if step == Step.COMPLETE:
		return view == "liu"
	var ids: Array = state.order + state.reserve
	# 白马至古城随关羽队；REUNION 合队后回刘备队。
	if view == "guan":
		return 2 in ids and not 1 in ids
	return 1 in ids
