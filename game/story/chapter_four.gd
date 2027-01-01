extends RefCounted
const Changban = preload("res://game/story/changban.gd")
const Choices = preload("res://game/story/story_choices.gd")
const Paths = preload("res://game/world/story_paths.gd")
## 当阳与赤壁。原卡 stage-3 后半（兵力表 3）：刘表病亡、刘琦让权、江夏安置、
## 柴桑三难、渡海求风、借箭与连环计。阶段编号写入 flags.chapter_four。
enum Step { DEATH, YIELD, SEEK, TASKS, WIND, POWDER, ARROWS, CHAIN, RED, HUARONG, LAW, COMPLETE }

const GOALS := [
	"荆州大殿 · 探病刘表",
	"新野大殿 · 寻孔明",
	"江夏 · 夺船结鲁肃",
	"柴桑宫 · 与众臣商议",
	"柴桑码头 · 渡海求风",
	"柴桑 · 找硝石和老树枝",
	"襄阳二楼 · 取箭回柴桑",
	"柴桑 · 连环计",
	"柴桑渡口 · 出海迎战",
	"华容道 · 义释曹操",
	"江夏 · 军法还营",
	"江夏 · 回营"
]

# 《三国演义》第四十三回。沿用柴桑宫原来的初谈、复谈及三难编号。
# 每项一页。没有出场立绘的辩士保留行首署名，不借用殿内其他人的头像。
const CHAISANG_TALKS := {
	"238":
	[
		"鲁肃：先生，张昭等人力主降曹。\n待会儿见了我家主公，\n千万别提曹操兵多！",
		"鲁肃引诸葛亮到堂前。\n两旁坐着二十余位谋士。\n茶还未上，张昭先开了口。",
		"张昭：先生自比管仲、乐毅，\n刘豫州三顾才请动尊驾，\n怎么倒把荆州让给了曹操？",
		"诸葛亮：刘表尸骨未寒，我主不忍\n趁丧夺取同宗的基业。\n开城降曹的，是蔡瑁。",
		"张昭：那新野呢？\n先生未至，刘豫州尚有一城。\n如今，城在哪里？",
		"诸葛亮：新野城小粮薄，岂宜困守？\n留得博望坡破曹的兵马，\n何愁取不回一座城？",
		"虞翻：好大的口气！\n既不怕曹操，先生何必\n过江来求救？",
		"诸葛亮：我主退守江夏，尚思再战。\n诸公兵精粮足，却先议降。\n今日究竟是谁怕曹操？",
		"步骘：先生也想学苏秦、张仪，\n凭三寸舌说动江东么？",
		"诸葛亮：苏秦凭三寸舌，合六国抗秦。\n诸公凭三寸舌，\n却要劝吴侯献出六郡？",
		"薛综：曹公已得天下三分之二。\n汉家气数将尽，这是天意！",
		"诸葛亮：足下也是汉臣。天子受制，\n正盼臣下相救，足下倒劝\n天子听天由命么？",
		"陆绩：曹公乃汉相曹参之后。\n刘备织席卖鞋出身，\n怎配与曹公争天下？",
		"诸葛亮：可是当年怀橘的陆郎？\n足下藏橘奉母，传为美谈。\n我主织席奉母，何耻之有？",
		"严畯：敢问先生，平日治何经？",
		"诸葛亮：当年张良为高祖运筹帷幄，\n高祖可曾先考他一篇经义？",
		"程秉：先生这般轻看儒生，\n不怕天下读书人耻笑么？",
		"诸葛亮：君子读书，为的是济世安民。\n平日下笔千言，临敌只写得\n一个“降”字，那才可笑！",
		"黄盖：够了！曹军就在江北！\n诸公满腹经纶，不思退敌，\n倒用来为难客人！",
		"黄盖、鲁肃引诸葛亮入内。\n孙权降阶相迎。",
		"孙权：先生与曹军交过手，\n曹操果真有百万大军？",
		"诸葛亮：何止百万！亮只说百万，\n还是怕惊了江东诸公。",
		"鲁肃在旁连使眼色，\n诸葛亮只作不见。",
		"孙权：如此，孤该战，还是降？",
		"诸葛亮：若要战，便即日与曹操决裂。\n若不能，何不依众人之议，\n早早北面称臣？",
		"孙权：那刘备为何不降？",
		"诸葛亮：我主是汉室宗亲，\n纵然事有不成，\n岂肯向曹贼屈膝！",
		"孙权勃然变色，拂袖入内。\n鲁肃赶忙追了上去。",
		"鲁肃：主公，臣若降曹，\n尚可回乡做个郡守。\n主公若降，去哪里安身？",
		"鲁肃：方才您问了曹兵有多少，\n却还没问先生，\n这百万曹兵该怎么破呀！",
		"孙权沉吟片刻，忽然大笑，\n亲自出堂来请诸葛亮。",
		"孙权：原来先生是在激我！\n孤一时动怒，险些误事。\n请先生教我破曹。",
		"诸葛亮：曹军远来，已是强弩之末。\n北兵不习水战，荆州降卒\n又有几人肯为曹操卖命？",
		"诸葛亮：将军自柴桑出兵，\n我主从江夏接应。\n两家并力，何愁曹军不退？",
		"孙权：好！孤与刘使君共破曹！\n军中尚有三桩难事，\n请与周瑜、张昭、吕蒙细议。"
	],
	"239": ["孙权：先生，军中三桩难事，\n可与周瑜、张昭、吕蒙\n商议过了？"],
	"23a":
	["周瑜：一把火便可破曹军水寨。\n只是这把火，谁敢点？", "诸葛亮：眼下刮的是西北风。\n都督怕火船掉头，\n先烧了自家的战船吧？", "周瑜：正是！可这隆冬时节，\n上哪儿去借一场东南风？"],
	"23b":
	[
		"张昭：老夫掌管江东粮械。\n请问先生，水上交锋，\n当以何物为先？",
		"诸葛亮：自然是弓箭。",
		"张昭：我军还缺一百万支箭。\n等工匠赶制出来，\n曹军早已过江了！",
		"诸葛亮：江南来不及造，\n江北倒有现成的。\n这百万支箭，亮去取来。"
	],
	"23c": ["吕蒙：北兵不习水战，我不怕。\n曹营里，我只怕一个人！", "诸葛亮：可是荆州的蔡瑁？", "吕蒙：正是！他如今替曹操\n操练水军。此人一日不除，\n咱们就少一分胜算。"]
}


static func cai_leaves(hero: Vector2i, right: bool) -> Array:
	# $9CF4。$B0 和 $9B 分别在队首右方、下方三格，先到 (18,5)，再从第 9 行向东退场。
	return [
		["say", "210"],
		["march_out", [[139, [0x75d28, 0x75d39, 0x75d40], false]]],
		["cue", ""],
		["say", "211"]
	]


static func liu_qi_offer() -> Array:
	return [
		["say", "213"],
		[
			"ask",
			"代领荆州军务？",
			[
				["say", "214"],
				["fade", "out", 16],
				["stage", Step.SEEK],
				["audience", Vector2i(23, 6)],
				["fade", "in", 16],
				["say", "292"]
			],
			"213"
		]
	]


static func chain_offer(hero_x: int, repeat := false) -> Array:
	# $A123 庞统从第 11 列走到屏幕 X=$F0（左边缘外一格），从侧面搭话时步数也不同。
	var agree := [["say", "26b"], ["walk_off", [[130, Vector2i(5, 14), "D"]]], ["flag", "chain_done"]]
	if repeat:
		return [["say", "26c"], ["ask", "当真要作罢吗？", "26c", agree]]
	return [["say", "26a"], ["ask", "应允庞统？", agree, [["chain_repeat"]]]]


static func speak(step: int, code: String, id: int, party, hero := Vector2i.ZERO) -> Array:
	var flags: Dictionary = party.s.flags
	match code:
		"21":
			if id == 266 and step == Step.DEATH:
				# $9CB1 蔡瑁调入，站在床右边谈话时落脚列另移一格。
				var right: bool = hero.x == 11
				return [
					["say", "28e"],
					["say", "28f"],
					["cue", "cai_right" if right else "cai"],
					["march", [[139, 0x75cf8, true]]],
					["say", "20f"],
					["line", "刘备：景升兄！景升兄……\f刘备伏在榻前，泣不成声。"],
					["fade", "out", 12],
					["flag", "death_done"],
					["stage", Step.YIELD],
					["fade", "in", 12],
					["line", "众人已将刘表移至后堂停灵。"]
				]
		"3F":
			if id == 272 and step == Step.YIELD and not flags.get("military_back", false):
				return (
					[["say", "290"], ["join", 8], ["flag", "military_back"], ["say", "291", true]]
					+ Changban.departure(flags)
				)
			if id == 320 and step == Step.SEEK and flags.get("done_24", false):
				# $9C4A 第一段到 (8,11)，第二段到 (7,11)，最后一段以离屏结束。
				return [
					["say", "22a"],
					["march_out", [[259, [0x75c79, 0x75c88, 0x75c8f], false]]],
					["flag", "lu_su_found"]
				]
		"33", "S45-8":
			if (
				id == 267
				and step == Step.CHAIN
				and flags.get("sun_referred", false)
				and not flags.get("pangtong_done", false)
			):
				return [["say", "267"], ["say", "268"], ["flag", "pangtong_done"]]
		"V1F-6-45":
			if id == 15 and step == Step.CHAIN and not flags.get("chain_done", false):
				return chain_offer(hero.x)
		"50":
			if id == 297:
				if step == Step.YIELD and flags.get("military_back", false):
					return liu_qi_offer()
				return [["say", "22f"]]
			if id == 273 and step == Step.SEEK:
				if not flags.get("lu_su_found", false):
					return [["say", "293"]]
				if not flags.get("lu_spoke", false):
					return [["say", "22b"]]
				if not flags.get("done_25", false):
					return [["say", "230"]]
				return [["say", "235"]]
			if id == 273 and step >= Step.TASKS:
				return [["say", "236"]]
			if id == 238 and step == Step.SEEK:
				# $9EA1 检查 $6230（蔡仲）。救出鲁肃与取得船只是两个独立条件。
				var offer: Array = [["say", "22c"], ["flag", "lu_spoke"]]
				if not flags.get("done_25", false):
					return offer + [["say", "22d"]]
				return offer + [["join", 238], ["say", "237", true], ["stage", Step.TASKS]]
		"3A":
			if id == 231:
				if step == Step.CHAIN:
					if flags.get("chain_done", false):
						return [["say", "266"], ["stage", Step.RED]]
					if flags.get("sun_referred", false):
						return [["say", "295"]]
					return [["say", "294"], ["say", "296"], ["say", "297"], ["flag", "sun_referred"]]
				return [["say", "238"]]
			if id == 239:
				return [["say", "256" if flags.get("witch_done", false) else "23a"]]
			if id == 234:
				return [["say", "260" if flags.get("done_26", false) else "23c"]]
			if id == 236:
				# $9FFC 把张昭的普通对白设为 #23B。议事时已听过筹箭的请求，
				# 取回箭后就是复谈。#242 是城中居民的线索。
				if step == Step.ARROWS and flags.get("done_26", false):
					return Choices.item_on_revisit(
						party,
						"arrows_heard",
						"23b",
						0x75,
						[["say", "262"], ["take", 0x75], ["say", "263"], ["stage", Step.CHAIN]]
					)
				if step >= Step.CHAIN:
					return [["say", "263"]]
				return [["say", "23b"], ["flag", "arrows_heard"]]
		"37":
			if id == 322 and step == Step.POWDER:
				return Choices.item_on_revisit(
					party,
					"powder_heard",
					"258",
					[0x72, 0x73],
					[["gift", "258", [["flag", "powder_done"], ["stage", Step.ARROWS]]]]
				)
			if id == 322 and flags.get("powder_done", false):
				return [["say", "25a"]]
	return []


# 《三国演义》第四十八回。以曹营夜宴作插叙，船阵停在原来的祈祷位置。
const CHIBI_ODE := (
	"数日前，曹军水寨。\n月上中天，曹操在楼船上\n大宴文武。\f"
	+ "江上忽传来几声鸦鸣。\n一群乌鹊掠过桅头，\n直往南岸飞去。\f"
	+ "曹操：夜已深了，怎么还有鸟飞？\f"
	+ "左右答道，今晚月色太明，\n乌鹊只当是天亮了。\f"
	+ "曹操大笑，斟酒祭江，\n随即横槊立在船头。\f"
	+ "曹操：孤凭这杆槊，先擒吕布，\n再破袁绍，直打到塞外。\n如今只隔这一江水了！\f"
	+ "曹操：今夜孤来作歌，诸公和我！\f"
	+ "曹操：对酒当歌，人生几何？\f"
	+ "曹操：月明星稀，乌鹊南飞。\n绕树三匝，无枝可依。\f"
	+ "满座击节相和。\n唯有扬州刺史刘馥离席，\n向曹操深施一礼。\f"
	+ "刘馥：两军交锋在即，\n丞相怎说出这等不吉的话？\f"
	+ "曹操：孤哪一句不吉？\f"
	+ "刘馥：乌鹊飞过江去，\n竟连个栖身的地方也寻不着。\n这兆头……\f"
	+ "曹操：好个刘馥，敢来扫孤的兴！\f"
	+ "曹操挺槊刺死了刘馥。\n方才还在唱和的楼船上，\n只听得江水拍舷。\f"
	+ "次日酒醒，曹操痛悔不已，\n命人以三公之礼厚葬刘馥。\f"
	+ "转眼已是交兵之日。\n江南战船驶向赤壁，\n船头传来一阵祈祷声。"
)


static func approach_chibi(ode_seen := false) -> Array:
	var src: Dictionary = Paths.direct.arrival
	var banquet := [] if ode_seen else [["line", CHIBI_ODE], ["flag", "chibi_ode_seen"]]
	# 日版 $B93A → $B98F 实测黑场载图 19 帧，$C796 先准备 2 帧再渐亮。
	return (
		[
			["flag", "chibi_started"],
			["fade", "out", int(src.fade_out)],
			["chibi_squad"],
			["wait", 19 + 2],
			["fade", "in", int(src.fade_in)],
			["chibi_sail", 0x77994]
		]
		+ banquet
		+ [["say", src.say], ["chibi_sail", 0x779a1], ["battle", int(src.battle)]]
	)


static func after_battle(_step: int, group: int, outcome: String) -> Array:
	if outcome != "win" or group < 0:
		return []
	match group:
		28:
			# 镜头跳转沿用 $BFED / $BFE5 的四级明暗，每级五帧。
			# $B9AD–$BAA5：逃船先上行 16 帧，传令时另两船出发。西行 24 格后换到追击镜头。
			return [
				["chibi_view", "naval_start", Vector2i(312, 178)],
				["pan", "naval_start", "", int(Paths.loop_at(0x779de).frames)],
				["say", "276"],
				["pan", "naval_escape", "", int(Paths.loop_at(0x779f8).frames)],
				["say", "277"],
				["pan", "naval_west", "L".repeat(Paths.tiles(0x77a30))],
				["fade", "out", 5],
				["chibi_view", "naval_close", Vector2i(326, 170)],
				["fade", "in", 5],
				["pan", "naval_close", "L".repeat(Paths.tiles(0x77a88) + Paths.tiles(0x77aa2))],
				["battle", 29]
			]
		29:
			# $BAD1、$BB13 乌林。曹军靠岸，赵云在鼓响之后由左至右冲出。
			return [
				["pan", "naval_land", "", int(Paths.loop_at(0x77ae7).frames)],
				["fade", "out", 5],
				["chibi_view", "wulin_ready", Vector2i(268, 164)],
				["fade", "in", 5],
				["say", "27d"],
				["cue", "wulin"],
				["march", [[95, 0x77b4a, false]]],
				["say", "27e"],
				["battle", 30]
			]
		30:
			# $BB5D–$BCBC：曹操南行，进村遇许褚、徐晃，再次西行。$BCBD 是地图 24，非大地图。
			return [
				["chibi_view", "flee", Vector2i(268, 164)],
				["turn", 95, Vector2.RIGHT],
				["pan", "flee", "D".repeat(Paths.tiles(0x77b7c))],
				["say", "27f"],
				["pan", "flee", "D".repeat(Paths.tiles(0x77b89))],
				["fade", "out", 5],
				["chibi_view", "provisions", Vector2i(21, 44)],
				["fade", "in", 5],
				["march", Paths.orders(0x77be7, {4: 92, 5: 93})],
				["say", "280"],
				["pan", "provisions", "D".repeat(Paths.tiles(0x77c10))],
				["fade", "out", 5],
				["chibi_view", "camp", Vector2i(268, 173)],
				["fade", "in", 5],
				["say", "281"],
				["pan", "camp", "L".repeat(Paths.tiles(0x77c47))],
				["fade", "out", 5],
				["chibi_view", "hulu_ready", Vector2i(263, 160)],
				["fade", "in", 5],
				["say", "282"],
				["cue", "hulu"],
				["march", [[18, 0x77caf, false]]],
				["say", "283"],
				["stage", Step.HUARONG],
				["battle", 31]
			]
		31:
			# $BD1E、$BD41：斥候停在曹操下方。关羽由北向南，转身向右，32 号对白不可操作。
			return [
				["chibi_view", "road", Vector2i(256, 153)],
				["march", [[63, 0x77d20, false]]],
				["say", "285"],
				["fade", "out", 5],
				["chibi_view", "huarong_ready", Vector2i(251, 145)],
				["fade", "in", 5],
				["say", "286"],
				["cue", "huarong"],
				["march", [[59, 0x77d47, false]]],
				["turn", 59, Vector2.RIGHT],
				["battle", 32]
			]
		32:
			var result := [["chibi_recall"], ["chibi_view", "release", Vector2i(251, 145)]]
			# $BDC9 张辽上前六格，每格停五帧。
			var escort := Paths.loop_at(0x77dce)
			for i in int(escort.count):
				result.append_array([["march", Paths.orders(0x77dce, {5: 15})], ["wait", int(escort.pause)]])
			# $BDE6 张辽走完最后一格后关羽才转身。
			return result + [["turn", 59, Vector2.UP], ["say", "288"], ["chibi_trial"]] + trial()
	return []


static func trial() -> Array:
	# $8B74–$8BE9。$ED12 的 A 高位为慢走，位置 $FB 到 $7B 相差 128 像素。
	return [
		["cue", "trial"],
		["say", "2a8"],
		["march", [[367, 0x74b82, false]]],
		["say", "2a9"],
		["say", "2ac"],
		["say", "2af"],
		["say", "2b2"],
		["say", "2b3"],
		["march_out", [[367, 0x74b93, false]]],
		["march_out", [[364, 0x74b9c, false]]],
		["march_out", [[365, 0x74ba5, false]]],
		["cue", "trial_close"],
		["say", "2b6"],
		["say", "2b7"],
		["say", "2ba"],
		["say", "2bc"],
		["leave", [238]],
		["flag", "law_done"],
		["cue", "trial_report"],
		["march", [[366, 0x74bb6, false]]],
		["say", "2be"],
		["march", [[366, 0x74bc7, false]]],
		["wait", 32],
		["march", [[366, 0x74bd5, false]]],
		["say", "2bf"],
		["march_out", [[366, 0x74be6, false]]],
		["say", "2c0"],
		["chibi_end"]
	]


static func valid_party(state: Dictionary) -> bool:
	if not state.flags.has("chapter_four"):
		return true
	var step = state.flags.chapter_four
	if not step is int or step < 0 or step > Step.COMPLETE:
		return false
	if state.chapter != 4:
		return false
	return 1 in state.order + state.reserve
