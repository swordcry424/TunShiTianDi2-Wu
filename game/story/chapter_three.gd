extends RefCounted
const Army = preload("res://game/state/army.gd")
const Xu = preload("res://game/story/xu_shu_story.gd")
const Paths = preload("res://game/world/story_paths.gd")
## 荆州三顾与博望。原卡 F9 4823 过渡后自冀州转场：讨平三寨（组 19–21 进寨
## 自动战）、刘表赠新野、夜袭出逃、水镜留宿、徐庶荐贤、三顾茅庐、博望坡火战。
## 阶段编号写入存档 flags.chapter_three；三章全程刘备单视角，无换队。
enum Step { REBELS, HE_YI, GONG_DU, XINYE, RAID, SIMA1, SIMA2, SHAN_FU, VISIT, BOWANG, COMPLETE }

const DILU_MEETING := "军士：主公，寨里有匹白额马，\n名唤的卢，谁也牵不走它。\f" + "刘备：咦，我才一伸手，\n它倒把头凑过来了。\n好马，往后就随我吧！"

# 出密道向南两格、西行两格到东岸。的卢越过两格溪水，在西岸落地。
const TUNNEL_EXIT := Vector2i(234, 158)
const TANXI_BANK := Vector2i(232, 160)
const TANXI_LANDING := Vector2i(229, 160)
const TANXI := (
	"刘备逃出密道，赶到檀溪边。\n身后忽然传来一阵马蹄声，\n回头一望，满山都是火把。\f"
	+ "刘备勒住缰绳。\n胯下这匹白额马，名唤的卢，\n正是平定龚都、刘辟时所得。\f"
	+ "眼前溪水暴涨，浊浪翻滚。\n两岸相隔数丈，\n连一座小桥也没有！\f"
	+ "身后有人高喊，\n“休教刘备走了！”\n刘备一咬牙，纵马直入溪中。\f"
	+ "谁知的卢前蹄一陷，\n越挣扎，陷得越深。\n转眼溪水已漫过马鞍。\f"
	+ "刘备：的卢，的卢！\n今日妨吾！\f"
	+ "的卢忽然昂首长嘶，\n后蹄一蹬，腾空跃出三丈，\n稳稳落在了对岸！\f"
	+ "追兵赶到溪边，纷纷勒马。\n刘备回过神来，\n俯身轻轻拍了拍的卢的脖颈。\f"
	+ "刘备：好马！好马！\n是我错怪了你！\f"
	+ "隔岸的喊声渐渐远了。\n刘备想起伊籍的嘱咐，\n拨马向西，去寻那间草庐。"
)

# 水镜只点醒刘备求贤。徐庶辞行折返后，才第一次说出孔明的姓名和住处。
const WATER_MIRROR := (
	"刘备：备也曾四处访贤，\n只恨无缘得见。\f" + "司马徽：使君肯礼贤下士，\n何愁无人相助？\f" + "司马徽：夜深了，追兵已散。\n使君且在寒舍歇息一宿，\n明早再走不迟。"
)
const MORNING := "刘备：多谢先生留宿。\n备这就告辞了。\f" + "司马徽：使君且回新野，\n莫让城中将士挂念。\f" + "司马徽：若在市井间遇见高人，\n可别当面错过了。"
const FIRST_VISIT := (
	"刘备：新野刘备，\n特来拜见孔明先生。\f" + "诸葛均：在下诸葛均，乃孔明之弟。\n家兄今早随崔州平出游，\n不知何时才回。\f" + "刘备：是备来得不巧。\n烦请转告令兄，备改日再来。"
)
const SECOND_VISIT := (
	"刘备再访隆中，\n听见草庐里有人吟诗。\f"
	+ "刘备：今日可得见令兄了？\f"
	+ "诸葛均：又劳皇叔远来。\n家兄赴友人之约，尚未归来。\f"
	+ "刘备：请借纸笔一用。\n备留一封书信，烦请转交。\f"
	+ "诸葛均：家兄一回来，\n我就把信交给他。\f"
	+ "刘备：待过些时日，\n备再来拜访。"
)

# 进寨自动战（原卡 $F7DE 战表按村触发）。
const AUTO := {Step.REBELS: [19, ["23"]], Step.HE_YI: [20, ["24"]], Step.GONG_DU: [21, ["25"]]}
const CAMPS := {"23": Step.REBELS, "24": Step.HE_YI, "25": Step.GONG_DU}
const REPORT := [
	["cue", "revolt"],
	["march", [[135, 0x7488e, true]]],
	["say", "199"],
	["walk_off", [[135, Vector2i(24, 29), "D"]]],
	["cue", ""],
	["flag", "revolt_reported"]
]
const SUMMON := [
	["cue", "liu_qi"],
	["march", [[16, 0x74a00, true]]],
	["say", "1b3"],
	["march_out", [[16, 0x74a0f, false]]],
	["flag", "liu_qi_summon"],
	["cue", ""]
]
# $9B01 / $9B1D：急使从 (7,13) 入殿，回程先下到第 11 行再向左转。
const COUNCIL := [
	["xinye"],
	["say", "200", true],
	["cue", "orders"],
	["march", [[256, 0x75a90, true]]],
	["say", "201"],
	["march_out", [[256, 0x75aa4, false]]],
	["cue", ""],
	["say", "202"],
	["march_out", [[253, 0x75ab3, false]]],
	["say", "203"],
	["march_out", [[254, 0x75ac2, false]]],
	["say", "204"],
	["march_out", [[255, 0x75ad1, false]]],
	["say", "205"],
	["flag", "sword_seal"]
]


static func visiting_cottage(step: int, flags: Dictionary) -> bool:
	return (
		step == Step.VISIT
		and not flags.get("kongming_back", false)
		and (flags.get("xu_recommended", false) or flags.get("visit_once", false))
	)


# 只在真正离开草庐时推进拜访次数。同室复谈、保存和读档都不算再访。
static func leave_cottage(flags: Dictionary):
	if flags.get("kongming_letter", false):
		flags.kongming_back = true
	elif flags.get("kongming_first", false):
		flags.kongming_second = true


static func cleared(step: int, code: String, flags: Dictionary) -> bool:
	# 早期顺序档有的只存了下一寨的阶段号。
	var target: int = CAMPS[code]
	return step > target or flags.get("done_%d" % AUTO[target][0], false)


static func camp(step: int, code: String, flags: Dictionary) -> Array:
	if not CAMPS.has(code) or cleared(step, code, flags):
		return []
	match code:
		"23":
			return [["march", [[142, 0x748bb, false, 30]]], ["say", "1a4"], ["battle", 19]]
		"24":
			return [["march", [[146, 0x748ea, false, 30]]], ["say", "1aa"], ["battle", 20]]
		"25":
			return [
				["march", Paths.orders(0x74909, {3: 151, 4: 152}, [], 30)], ["say", "1af"], ["battle", 21]
			]
	return []


# 对白战：博望坡组 22 吕旷吕翔、组 23 曹仁（伏兵依次在战中入队）。

const GOALS := [
	"荆州城东南的村子 · 讨黄邵",
	"东边的村子 · 破何仪",
	"最东边的村子 · 破龚都",
	"荆州大殿 · 领新野",
	"夜袭 · 密道出逃",
	"檀溪以西 · 拜访水镜先生",
	"水镜庄 · 向司马徽辞行",
	"新野城内 · 寻访街头吟歌之人",
	"隆中 · 三顾茅庐",
	"博望坡 · 火攻曹仁",
	"博望大捷 · 军师守城"
]


# $9BDC → $9C22。使者从门口 (7,13) 走到屏幕 $AB，再向右至 $A0、
# 向上至 $5B、向左至 $90。北侧靠近卷屏边界时，第二次转弯提前一格。
static func messenger(leader: Vector2i) -> Vector2i:
	return leader + Vector2i(1, -2 if leader.y == 5 else -1)


static func street_guest(c, code: String) -> bool:
	if code != "1D" or not c.field or c.chapter != 3 or c.step not in [Step.SHAN_FU, Step.VISIT]:
		return false
	var flags: Dictionary = c.field.s.flags
	return not (
		flags.get("yiji_report", false)
		or flags.get("done_22", false)
		or flags.get("xu_left", false)
		or c.field.s.members.has(str(Xu.ID))
	)


static func speak(
	step: int, code: String, id: int, flags: Dictionary, leader := Vector2i(6, 6), advisor := 0
) -> Array:
	match code:
		"21":
			if id == 266 and step == Step.XINYE:
				if not flags.get("xinye_given", false):
					# $2D1D：赠新野（事件位 $13）。
					return [["say", "19c"], ["flag", "xinye_given"]]
				if flags.get("liu_qi_summon", false) and not flags.get("orphan_done", false):
					# 托孤 1BD（$6381&$20 病重态），蔡瑁暗喜 1BF。
					return [["say", "1bd"], ["flag", "orphan_done"], ["stage", Step.RAID]]
				return [["say", "19d"]]
			if id == 266 and step == Step.RAID:
				return [["say", "1be"]]
			if id == 40 and step == Step.RAID:
				return [["say", "1bf"]]
		"00", "01":
			if id == 45 and step == Step.XINYE and flags.get("xinye_given", false):
				# $74A00：刘琦急召（事件位 $10）。
				if flags.get("liu_qi_summon", false):
					return []
				return SUMMON
		"33", "S45-8":
			if id == 267:
				# 借宿后原地醒来，次晨仍须主动辞行。
				if step == Step.SIMA1:
					return [
						["say", "1c2"],
						["line", WATER_MIRROR],
						["fade", "out"],
						["cue", "night"],
						["bed"],
						["fade", "in"],
						["cue", ""],
						["stage", Step.SIMA2]
					]
				if step == Step.SIMA2:
					return [["line", MORNING], ["stage", Step.SHAN_FU]]
				if step >= Step.SHAN_FU:
					return [["line", "司马徽：使君，求贤贵在诚心。"]]
		"S45-6":
			if id == 269 and step == Step.VISIT:
				if flags.get("kongming_letter", false):
					return [["line", "诸葛均：皇叔放心，\n这封信我一定亲手交给家兄。"]]
				if flags.get("kongming_second", false):
					return [["line", SECOND_VISIT], ["flag", "kongming_letter"]]
				if flags.get("kongming_first", false):
					return [["line", "诸葛均：家兄尚未回来，\n请皇叔改日再来。"]]
				return [["line", FIRST_VISIT], ["flag", "kongming_first"]]
			if id == 8 and step == Step.VISIT:
				# $ADBE 唤醒时交换睡卧、站立两条记录。
				var wait_for_kongming := [
					["quiet"], ["flag", "kongming_awake"], ["say", "1d7"], ["say", "1d8"]
				]
				if flags.get("xu_recommended", false):
					wait_for_kongming.append(["line", "刘备：难怪元直临别时，\n还要拨马回来，\n嘱我亲自来请先生！"])
				wait_for_kongming += [
					["say", "1d9"],
					["join", 8],
					["celebrate"],
					["fade", "out"],
					["title", "1db"],
					["stage", Step.BOWANG],
					["xinye"],
					["fade", "in"],
				]
				var answer := wait_for_kongming + COUNCIL.slice(1)
				return [["say", "1d5"], ["ask", "要叫醒他吗", "1d5", answer]]
		"3F":
			if (
				id == 1
				and step == Step.BOWANG
				and flags.get("sword_seal", false)
				and not flags.get("done_23", false)
			):
				return [["line", "刘备：军师，新野有我照应。\n请与子龙同往城西南的博望坡，\n迎战曹仁！"]]
			if id == 1 and step == Step.BOWANG and flags.get("done_23", false):
				return [
					["say", "20a"],
					["cue", "summons"],
					["march", [[257, 0x75c0a, true]]],
					["say", "20b"],
					["report_bowang"],
					["say", "20d"]
				]
		"22":
			if id == 13 and step in [Step.SHAN_FU, Step.VISIT, Step.BOWANG]:
				if step == Step.VISIT and flags.get("done_22", false):
					return Xu.farewell(flags, advisor)
				if step != Step.BOWANG:
					if flags.get("yiji_report", false):
						return [["say", "1cf"]]
					return [["line", "伊籍：主公，城南客舍东边，\n有位先生正在吟歌。\n此人谈吐不凡，您不妨去会会。"]]
				return [["say", "1ce"], ["flag", "yiji_report"]]
		"05":
			match id:
				182, 183:
					if (
						step not in [Step.VISIT, Step.BOWANG]
						or not flags.get("yiji_report", false)
						or flags.get("done_22", false)
					):
						return []
					# $2D55：吕旷吕翔出战 → 组 22。
					return [["say", "1d0"], ["battle", 22]]
				138, 145, 167:
					if step != Step.BOWANG or not flags.get("sword_seal", false):
						return []
					if flags.get("done_23", false):
						return []
					# $5B24：曹仁总攻 → 组 23（火战）。
					return [["say", "206"], ["battle", 23]]
	return []


static func after_battle(step: int, group: int, outcome: String, flags: Dictionary = {}) -> Array:
	if outcome != "win" or group < 0:
		return []
	if group in [19, 20, 21]:
		var commands := []
		# 三寨可任意顺序攻打。此时已标记破寨，另用领马标记兼容旧档。
		if group == 21 and step <= Step.GONG_DU and not flags.get("dilu_received", false):
			commands = [
				["line", DILU_MEETING],
				["give_item", Army.DILU, [["flag", "dilu_received"], ["line", "获得的卢马，已放入辎重。"]]]
			]
		for code in CAMPS:
			var entry: int = CAMPS[code]
			if AUTO[entry][0] != group and not cleared(step, code, flags):
				return commands + [["stage", entry]]
		return commands + [["stage", Step.XINYE]]
	match group:
		22:
			return [["flag", "done_22"]]
		# $9B2C 只恢复博望坡，28C 在战斗内结算前播放。回新野见刘备才报捷。
	return []


static func valid_party(state: Dictionary) -> bool:
	if not state.flags.has("chapter_three"):
		return true
	var step = state.flags.chapter_three
	if not step is int or step < 0 or step > Step.COMPLETE:
		return false
	if state.chapter != 3:
		return false
	return 1 in state.order + state.reserve
