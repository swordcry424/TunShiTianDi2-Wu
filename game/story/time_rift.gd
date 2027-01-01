extends RefCounted
## “无限信”彩蛋。只在本档登记出示信的资格，袁绍照常收走原件。
## 林克斯的演出号独立于二代的居民表、武将号和图鉴。
const LIN := 0x1000
const VISITS := 10
const ALPHA := 0.62
const SIDES := [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]
const GUEST := {
	"id": LIN,
	"rom": -1,
	"name": "林克斯",
	"face": LIN,
	"dir": 1,
	"wander": false,
	"counter": false,
	"lines": [],
	"site": 0x1e
}
const XU_SHU := preload("res://game/state/xu_shu.gd").ID
const MAP_CHEST := Vector2i(24, 4)
const LIAO_POST := Vector2i(242, 77)
const CHAISANG := [239, 236, 234]
const THRONE := Vector2i(7, 5)
const SEAL_CELL := THRONE + Vector2i.RIGHT


static func present(c) -> bool:
	return c.step >= 0 and not c.field.s.flags.has("east") and c.field.s.flags.get("zheng_visits", 0) >= VISITS


static func visiting(c, code: String) -> bool:
	if code == "1E":
		return present(c)
	# 前后两次洛阳共用 9A。过五关时独立出现，不要求见过郑玄身边的林克斯。
	return (
		code == "9A"
		and c.chapter == 2
		and c.view == "guan"
		and c.step >= c.Two.Step.GUAN_LEAVE
		and c.step <= c.Two.Step.FERRY
	)


static func entrust_seal(c) -> Array:
	var army = c.field.army
	if army.has_imperial_seal():
		return [["rift_line", "林克斯：那方玉玺，就拜托将军了。"]]
	return [
		["rift_line", "林克斯：我好像在哪儿见过你……\n算了，这不重要。"],
		["rift_line", "林克斯：我本是来取传国玉玺的。\n可这里的洛阳，\n竟没遭那场大灾。"],
		["rift_line", "林克斯：你我有缘，这方玉玺\n就交给将军保管吧。"],
		["give_item", army.IMPERIAL_SEAL, [["rift_line", "获得了「传国玉玺」！\n战利品掉落率变为原来的两倍。"]]]
	]


static func visit(c):
	var f: Dictionary = c.field.s.flags
	f.zheng_visits = mini(VISITS, int(f.get("zheng_visits", 0)) + 1)
	if f.zheng_visits != VISITS:
		return
	var zheng = c.host.people.by_role(0x104)
	if not zheng:
		return
	for i in SIDES.size():
		var point: Vector2 = zheng.home + SIDES[i] * 16.
		if point != c.host.pos and point not in c.host.spots:
			f.rift_side = i
			break
	c.host.people.sync_story(c.host, c.code)
	c.host.refresh()
	c.actions.push_front(["rift_line", "郑玄：老夫只写了一封信，\n怎会有两道影子？"])


static func greeting(c) -> Array:
	if c.code == "9A":
		return entrust_seal(c)
	var hints := []
	if c.chapter <= 4:
		hints.append(["rift_line", "林克斯：柴桑三难一解，\n先别上船。找孙权递信，\n记得一共能递三回。"])
	hints.append(["rift_line", "林克斯：赤壁之后，去江夏大殿，\n在西边的病榻前递信。\n新野也有位故人等着呢。"])
	hints.append(["rift_line", "林克斯：新野旧殿去正中案前，\n重建后在正座前退一步。\n南郡得手后，去看空王座。"])
	if c.chapter <= 5:
		hints.append(["rift_line", "林克斯：桂阳，要趁吕布还在。\n武陵吊桥放下后，问问巩志，\n再到殿里看看空王座。"])
	elif not recruited(c.field.s.flags, 56):
		hints.append(["rift_line", "林克斯：去武陵桥头问问巩志，\n他也有话想说。"])
	hints.append(["rift_line", "林克斯：西蜀地图交给刘备后，\n再去洞里找那只旧箱子。\n涪水援军到后，去看空王座。"])
	hints.append(["rift_line", "林克斯：破了涪水伏兵，去汉中。\n平定成都，也去殿里递信。\n座上有人，就退一步再试。"])
	hints.append(["rift_line", "林克斯：往洛阳去的渡口，\n打完别急着上船。\n朝张辽站过的地方再递封信。"])
	if c.field.s.flags.get("rift_letter", false):
		return hints
	var original := "原信照旧交给袁绍。" if c.roster.carries(0x64) else "袁绍收走的信，我有副本。"
	return (
		[
			["rift_line", "林克斯：屏幕前那位，手指歇歇。\n对，说的就是你。\n刘备可没按过十次确认。\f林克斯：我在上一代的洛阳，\n都听见郑先生问了十遍\n「见到袁绍了吗？」"],
			[
				"rift_line",
				"林克斯：还在找那封无限信？\n这回不用把行囊塞满了。\n我替你留一份。\f林克斯：" + original + "\n别在冀州等回信。\n到了我说的地方，按确认。"
			],
			["flag", "rift_letter"],
			["rift_line", "获得「修正时空补偿」！\n郑玄的信可反复出示。", true]
		]
		+ hints
	)


static func recruited(f: Dictionary, id: int) -> bool:
	return f.get("rift_letter", false) and f.get("rift_join_%d" % id, false)


static func left_hall(f: Dictionary, code: String, role: int) -> bool:
	if (code == "3A" and role in CHAISANG) or (code == "47" and role == 56):
		return recruited(f, role)
	if code == "9E" and role == 278:
		return recruited(f, 67)
	return false


# 玩家主动确认才读信。只在已有剧情结束后开放相应地点，行走、开门和胜利都不自动招募。
static func candidate(c, role: int) -> int:
	var s: Dictionary = c.field.s
	var f: Dictionary = s.flags
	if not f.get("rift_letter", false) or c.step < 0:
		return 0
	if f.has("pursuit") or f.has("vanguard") or f.has("changban") or c.host.people.cue != "":
		return 0
	var at := Vector2i(c.host.pos / 16)
	var facing := Vector2i(c.host.facing[0])
	if f.has("east"):
		if f.east.stage in preload("res://game/wu/east_state.gd").SIX:
			return 0
		if facing != Vector2i.UP or at != THRONE + Vector2i.DOWN:
			return 0
		if c.code == "96" and c.ui.wu.east.parent() == "80":
			return 135
		return 177 if c.code == "9A" else 0
	if role >= 0:
		return _talk(c, role, at, facing)
	# 原位交谈和拾取地上的物品优先。退回原站位时仍能再次投信。
	if s.has("dropped") and s.dropped[0] == c.field.search_key(c.host.pos):
		return 0
	return _inspect(c, at, facing)


static func _talk(c, role: int, at: Vector2i, facing: Vector2i) -> int:
	var f: Dictionary = c.field.s.flags
	if c.code == "47" and role == 56:
		# 巩志放桥后站在武陵北岸。西边岬角的旧交谈仍由第五章处理。
		return 56 if c.chapter >= 5 and f.get("done_49", false) else 0
	if facing != Vector2i.UP or at != THRONE + Vector2i.DOWN:
		return 0
	if c.code == "3A" and role == 231 and c.chapter == 4 and c.step == c.Four.Step.RED:
		if f.get("chain_done", false) and not f.get("chibi_started", false):
			for id in CHAISANG:
				if not recruited(f, id) and not c.field.s.members.has(str(id)):
					return id
	if c.code == "9E" and role == 278 and c.chapter == 5:
		if f.get("done_48", false) and f.get("banquet_done", false) and not f.get("lv_rebel", false) and not f.get("done_52", false):
			return 67
	return 0


static func _inspect(c, at: Vector2i, facing: Vector2i) -> int:
	var f: Dictionary = c.field.s.flags
	var target := at + facing
	match c.code:
		"00", "01":
			# 长安 118 战后张辽还须守渡。119 战结束、守将离开后才可再向原格递信。
			if c.chapter == 6 and f.get("done_119", false) and target == LIAO_POST:
				return 171
			return 0
		"P125-18":
			# 必须先在新野交图并听完法正来意，调查才可能由取图变为读信。
			if c.chapter == 6 and f.get("map_done", false) and f.get("env_done", false):
				if at == MAP_CHEST or (target == MAP_CHEST and facing == Vector2i.UP):
					return 74
			return 0
	if facing != Vector2i.UP:
		return 0
	match c.code:
		"50":
			# 刘琦的病榻占两格，远离江夏主座和会审队列。
			return 45 if c.chapter >= 5 and target.y == 4 and target.x in [10, 11] else 0
		"3F", "92":
			# 旧案前和重建后的殿中都站在 (7,7)，向前再走一格仍能面见刘备。
			return XU_SHU if c.chapter >= 5 and at == Vector2i(7, 7) else 0
		"5B":
			# 六座城共用这间大殿，只按回程栈中实际的城门分派。
			if target != THRONE or c.host.history.is_empty() or _occupied(c):
				return 0
			var town: String = c.host.maps[c.host.history.back()[0]].code
			if town == "42" and c.chapter >= 5 and (f.get("done_40", false) or f.get("fan_taken", false)):
				return 10
			if town == "47" and c.chapter == 5 and f.get("done_49", false):
				return 55
		"93", "94", "86":
			if c.chapter != 6:
				return 0
			# 刘备在座时，紧邻王座的一格留给主线，退一步读信。涪水仍只认空座。
			var occupied := _occupied(c)
			if target != (THRONE + Vector2i.DOWN if occupied else THRONE):
				return 0
			if c.code == "93" and not occupied and f.get("done_67", false) and f.get("rein_done", false):
				return 15
			if c.code == "94" and f.get("zhanglu_done", false) and f.get("done_64", false):
				return 119
			if c.code == "86" and f.get("done_82", false) and f.get("done_83", false) and f.get("liu_surrender", false):
				return 81
	return 0


static func _occupied(c) -> bool:
	return c.host.people.occupied(Vector2(THRONE) * 16. + Vector2(8, 8))


# 问答前先让本人回信。称谓、来意和应允各有一套，原卡 #129 只留给冀州。
const LETTERS := {
	135: ["曹操：郑公有书，邀孤同行？","曹操：好，且随军一行。"],
	177: ["司马懿：郑公之书，竟送到了此处。","司马懿：愿随丞相用兵。"],
	239: ["孙权：火攻在即，\n此信便交公瑾一阅。\f周瑜：先生托我相助。\n可愿与我共掌这江上风火？", "周瑜：江上起风之时，\n便是你我破曹之日！"],
	236: ["孙权：又是郑公的信？\n子布，你来看看。\f张昭：公瑾善用兵，\n粮草军书，可肯托付老夫？", "张昭：将军只管临阵。\n军中诸事，昭自当尽力。"],
	234: ["孙权：子明，且慢！\n这封信你自己读。\f吕蒙：主公常劝我读书。\n读罢此信，我倒想随军。\n将军肯带上我吗？", "吕蒙：待我再读几卷兵书，\n定教诸位刮目相看！"],
	67: ["吕布：郑公要我随你出征？\n我若走了，谁守桂阳？\f林克斯：这封信只借走此刻的他。\n要请吕布同行吗？", "吕布：好！取我画戟来！\n今日便让你见识见识。"],
	55: ["信笺落在空座上。\n纸上隐约浮出一行字。\f金旋：那一箭飞来时，\n我才知武陵人心已去。\n将军可肯容我戴罪立功？", "金旋：这回过桥，\n我替将军走在头一个。"],
	15: ["空座上，信纸翻了一面。\n背后竟画着一条绕山小路。\f庞统：谁说凤雏必落在那坡上？\n这回我绕了条路。\n军中还留着我的位子吗？", "庞统：替我把地图摊开。\n咱们再议一回取蜀之策！"],
	XU_SHU: [
		"案上压着一封家书。\n信尾多了两行新墨。\f徐庶：当年走得太急，\n回马只说了孔明的住处。\n今日，可容元直再回一趟新野？",
		"徐庶：这次不必备马了。\n我留下，与孔明同看军图！"
	],
	45: [
		"榻边的药碗已经空了。\n枕下露出半封信。\f刘琦：叔父接印那日，\n我连起身相送都不能。\n如今病好了，带我回荆州吧！",
		"刘琦：江夏的水路我最熟。\n让我在船头为诸位领路！"
	],
	10: [
		"一名少年捧着回信，\n站在南郡堂前。\f刘封：父亲总说我年少。\n南郡既下，下一程，\n可否让我也举一回军旗？",
		"刘封：旗交给我！\n诸位看着旗号跟上便是！"
	],
	56: [
		"巩志：那天一箭射出，\n我只盼能放下这座吊桥。\n如今百姓总算能安心过桥了。\f巩志：我也想过桥去，\n为别处百姓出一份力。\n将军可愿带上我？",
		"巩志：弓箭都备好了。\n这回，我随将军一道走。"
	],
	74: [
		"空箱里响起纸页翻动的声音。\n箱底竟还留着一封信。\f张松：当初只画了山川关口，\n却忘了画出蜀人的心意。\n这趟可要我亲自带路？",
		"张松：地图由诸位收好。\n没画在图上的小路，我还记得！"
	],
	119: [
		"一袋米压住了回信的边角。\f张鲁：汉中城下，我已败过。\n如今再向将军讨一件差事，\n可肯让我照管军粮？",
		"张鲁：兵要吃饭，百姓也要。\n开仓的账，由我来记。"
	],
	81: [
		"纸上现出一座金雁桥。\n桥上的人，手中长枪尚在。\f张任：那一战，我不曾负主。\n如今成都已定，\n将军肯让我再守一次蜀道吗？",
		"张任：好！这回，\n桥头由我来守。"
	],
	171: [
		"水面漂来一封湿透的信。\n落款是“雁门张文远”。\f张辽：那日守渡，各为其主。\n如今渡船就在眼前，\n可还缺一个押阵的人？",
		"张辽：好！这回我断后。\n诸位只管放心渡江！"
	]
}


static func offer(c, role: int) -> bool:
	var id := candidate(c, role)
	if not id or recruited(c.field.s.flags, id) or c.field.s.members.has(str(id)):
		return false
	# 60～63 战共用 119 号张鲁。旧档同名的其他战斗编号也不能再招一人。
	if id == 119:
		for other in range(110, 119):
			if c.field.s.members.has(str(other)) or recruited(c.field.s.flags, other):
				return false
	var who: String = c.field.army.who(id)
	var accept := [
		["rift_reply", id, 1], ["flag", "rift_join_%d" % id], ["join", id], ["rift_report", id]
	]
	var decline := [["rift_line", "收起了郑玄的信。\n仍可再来相邀。"]]
	c.run([["rift_reply", id, 0], ["ask", "邀请%s加入吗？" % who, accept, decline]])
	return true
