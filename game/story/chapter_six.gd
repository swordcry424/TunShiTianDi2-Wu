extends RefCounted
const Choices = preload("res://game/story/story_choices.gd")
## 取西川与定中原（终章）。原卡 $6010=5 全程、645 处理器中盘直写 6（@736D7），
## 水位 19–29：庞统入队、张松献图、涪水关与马超、落凤坡、巴城严颜、绵竹雒城、
## 汉中和刘璋、北伐收姜维、街亭葫芦谷、五丈原破落雷计、八卦阵与洛阳、洛阳大团圆。
## 阶段编号写入 flags.chapter_six。
enum Step {PANGTONG, XISHU, SHU, LUOFENG, YAN, MIANZHU, HANZHONG, BEIFA, JIETING, WEI, LAST, EPILOG, COMPLETE}

const GOALS := [
	"新野 · 水镜荐凤雏",
	"襄阳 · 张松献地图",
	"涪水关 · 收服马超",
	"落凤坡 · 凤雏殒命",
	"巴城 · 严颜老将军归顺",
	"绵竹雒城 · 张任殉节",
	"汉中成都 · 刘璋归降",
	"北伐 · 姜维归汉",
	"街亭 · 迎战曹军",
	"渭水五丈原 · 破落雷计",
	"石阵 · 前往长安",
	"洛阳大殿 · 拜见刘备",
	"洛阳 · 天下太平"
]


static func liao_offer() -> Array:
	# $B27A 否则重问 #5CC。廖化答应放人，三人依次前来致谢再下山。
	return [
		"ask",
		"收下廖化吗",
		[
			["join", 230],
			["cue", "captives"],
			["say", "5cd", true],
			["march", [[177, 0x772c4, false, 32]]],
			["say", "5d0"],
			["march_out", [[177, 0x772d1, false]]],
			["cue", "second_captive"],
			["march", [[178, 0x772dd, false, 16]]],
			["say", "5d1"],
			["march_out", [[178, 0x772ec, false]]],
			["cue", "last_captive"],
			["march", [[179, 0x772f8, false, 16]]],
			["say", "5d2"],
			["march_out", [[179, 0x77307, false]]],
			["cue", ""],
			["flag", "liao_done"]
		],
		"5cc"
	]


# $B0B9 用庞统已离开、孔明未归队作出场条件。第 67 战无论胜败，均能接上会合。
static func relief_due(flags: Dictionary) -> bool:
	return (flags.get("done_66", false) or flags.get("done_67", false)) and not flags.get("rein_done", false)


static func meng_offer() -> Array:
	return Choices.recruit("5eb", "收下孟达吗", [["flag", "meng_done"]])


static func ma_offer(id: int) -> Array:
	var chao := id == 123
	return Choices.recruit("426" if chao else "429", "收下马超吗" if chao else "收下马岱吗", [["ma_joined"]])


static func open_hanzhong() -> Array:
	# $8EDD 杨松开城门，张鲁赶到。只在首次开门时演出，战败后城外接第 63 战。
	return [
		["cue", "hanzhong_open"],
		["march", [[334, {"callsite": 0x74ee8, "at": Vector2i(128, 219)}, false, 30]]],
		["say", "441"],
		["march", [[335, {"callsite": 0x74ef9, "at": Vector2i(112, 219)}, false]]],
		["turn", 335, Vector2.RIGHT],
		["say", "442"],
		["say", "443"],
		["say", "444"],
		["say", "445"],
		["wait", 66, 334],
		["flag", "yang_song_fell"],
		["cue", "hanzhong_duel"],
		["march", [[335, 0x74f47, false, 16]]],
		["turn", 335, Vector2.DOWN],
		["say", "446"],
		["battle", 62]
	]


static func yang_invites() -> Array:
	return [["cue", "yang_huai"], ["march", [[8, 0x74fd0, true]]], ["say", "44c"], yang_offer()]


static func yang_offer() -> Array:
	return [
		"ask",
		"赴涪水城之约吗",
		[["say", "44d"], ["march_out", [[8, 0x733c5, false]]], ["cue", ""], ["flag", "yang_invited"]],
		"44c"
	]


static func meet_pang() -> Array:
	# $B19E 先回新野，兵士和张松先后入殿，信由玩家随后向刘备领取。
	return [
		["say", "5d8"],
		["fade", "out", 16],
		["join", 15],
		["flag", "pang_done"],
		["stage", Step.XISHU],
		["pang_return"],
		["fade", "in", 16],
		["say", "5d9"],
		["cue", "shu_guard"],
		["march", [[464, 0x7716c, true]]],
		["turn", 464, Vector2.RIGHT],
		["say", "5da"],
		["say", "5db"],
		["say", "5dc"],
		["march_out", [[464, 0x7717b, false]]],
		["cue", "zhang_song"],
		["march", [[455, {"callsite": 0x7716c, "at": Vector2i(112, 235)}, true, 64]]],
		["turn", 455, Vector2.RIGHT],
		["say", "5dd"],
		["say", "5df"],
		["say", "5e0"],
		["say", "5e1"],
		["say", "5e2"],
		["march_out", [[455, 0x7717b, false]]],
		["cue", ""]
	]


static func send_to_shu(side: bool) -> Array:
	# $AF88–$B15C 按交谈列选择上殿路线。法正先回西南渡口候船。
	# $B163 首次调用从屏幕 Y=$DB 出发。$B172 退到 $EB 后换装，第二次多走一格。
	var up := 0x76fba if side else 0x7716c
	var down := 0x76ff7 if side else 0x7717b
	var second := {"callsite": 0x7701f if side else 0x7716c, "at": Vector2i(112, 251 if side else 235)}
	var facing := Vector2.UP if side else Vector2.RIGHT
	return [
		["flag", "map_done"],
		["say", "5ef"],
		["cue", "shu_guard"],
		["march", [[464, up, true]]],
		["turn", 464, facing],
		["say", "5f1"],
		["say", "5f2"],
		["say", "5f3"],
		["say", "5f4"],
		["say", "5dc"],
		["march_out", [[464, down, false]]],
		["cue", "fa_zheng"],
		["march", [[7, second, true, 64]]],
		["turn", 7, facing],
		["say", "5f5"],
		["say", "5f6"],
		["say", "5f7"],
		["march_out", [[7, 0x7704c if side else 0x7717b, false]]],
		["cue", ""],
		["say", "400"],
		["say", "401"],
		["say", "402"],
		["fade", "out", 16],
		["flag", "env_done"],
		["shu_dispatch"],
		["fade", "in", 16],
		["say", "403"],
		["gift", "5ef", [["flag", "map_done"]]]
	]


static func jiangwei_offer() -> Array:
	# $B77A 否则重问 6CE，不让交接留在野外。
	return [
		"ask",
		"请姜维代理军师，收下他？",
		[["say", "6cf", true], ["join", 18], ["flag", "jiangwei_done"], ["stage", Step.JIETING]],
		"6cd"
	]


static func lu_audience(hero: Vector2i) -> Array:
	# $BB28–BBCC 两次奏报是同一位使者。第二次退出，刘备才调关兴回汉中。
	return [
		["say", "72a"],
		["cue", "lu"],
		["march", [[473, 0x73b8d, true]]],
		["say", "72b"],
		["march", [[473, 0x73b9e, false]]],
		["march", [[473, 0x73bac, false, 20]]],
		["say", "72c"],
		["march_out", [[473, 0x73bbd, false]]],
		["cue", ""],
		["say", "730"],
		["flag", "lu_audience"],
		["cue", "xing"],
		["say", "731"],
		["march_out", [[474, 0x73bed, false]]],
		["cue", ""],
		["say", "732"]
	]


static func guan_suo() -> Array:
	return [
		["say", "733"], ["ask", "收下关索吗", [["join", 5], ["say", "735", true], ["flag", "suo_done"]], "733"]
	]


static func speak(
	step: int, code: String, id: int, flags: Dictionary, party = null, hero := Vector2i.ZERO
) -> Array:
	match code:
		# 野外、庞统与入蜀
		"00", "01":
			return _world_dialogue(step, id, flags, party)
		"33", "S45-8":
			if id == 267:
				if flags.get("wine_given", false) or party.carries(0x79) or step > Step.PANGTONG:
					return [["say", "5b3"]]
				return [["say", "5b2"], ["gift", "5b2", [["flag", "wine_received"]]]]
		"92":
			return _xinye_hall(step, id, flags, party, hero)
		"R47-12":
			return _pang_tong_inn(step, id, flags, party)
		"P125-18":
			return _meng_da_pass(step, id, flags, party, hero)
		"2C":
			return _liao_hua_camp(step, id, flags)
		"S45-26":
			return _pang_yi_key(step, id, hero)
		# 涪水关至成都
		"93":
			return _fushui_hall(step, id, flags)
		"S45-24":
			return _li_hui_letter(step, id, flags, party)
		"9F":
			return _wang_ping_offer(step, id, flags)
		"4B":
			if id == 82 and flags.get("done_64", false) and not flags.get("lan_done", false):
				return [["say", "459"], Choices.recruit("459", "收下吴兰？", [["flag", "lan_done"]])]
		"9C":
			return _jiameng_pass(step, id, flags)
		"48":
			return _invite_yan_yan(step, id, flags)
		"4D":
			return _invite_lei_tong(step, id, flags)
		"R56-12":
			# $B4FF/$B57C。在关外等待后守兵才会出现。
			if id == 252 and flags.get("pass_fire", false) and not flags.get("pass_warned", false):
				return [
					["say", "492"],
					[
						"ask",
						"听听守兵的来意？",
						[["say", "493"], ["march_out", [[203, 0x735cd, false]]], ["flag", "pass_warned"]],
						"492"
					]
				]
		"P61-16":
			if id == 252 and step in [Step.YAN, Step.MIANZHU]:
				return [["say", "49e"], ["march_out", [[175, 0x735f7, false]]], ["flag", "camp_retreat"]]
		"2D":
			if id == 85 and step in [Step.YAN, Step.MIANZHU] and not flags.get("done_76", false):
				return [["say", "4ac"], ["battle", 76]]
		"S45-22":
			if id == 325 and flags.get("done_76", false) and not flags.get("jiang_rescued", false):
				return [
					["say", "4ad"],
					["say", "4ae"],
					["flag", "jiang_rescued"],
					["fade", "out", 16],
					["jiang_home"],
					["fade", "in", 16]
				]
		"R47-14":
			return _jiang_wan_home(id, flags)
		"49":
			return _yuejun(step, id, flags, party)
		"40":
			return _powder_clue(id, flags)
		"86":
			return _chengdu_hall(id, flags)
		# 汉中称王与北伐
		"94":
			return _hanzhong_hall(id, flags, hero)
		"4C":
			return _invite_sons(step, id, flags)
		"R47-28":
			if id == 293 and flags.get("ji_done", false) and not flags.get("doctor_letter", false):
				return doctor_offer()
		"91":
			if id == 205 and flags.get("doctor_letter", false) and not flags.get("fu_done", false):
				# $B810 是答应退下，按否则与守军开战。
				return [["say", "6b3"], ["ask", "听从守军劝阻吗", "6b3", "6b3"]]
		"R47-6":
			return _call_doctor(id, flags, party)
		"R47-18":
			if id == 325 and flags.get("doctor_arrived", false):
				if flags.get("mother_counsel", false):
					return [["say", "6bb"]]
				return [["say", "6ba"], ["flag", "mother_counsel"]]
		"97":
			return _anding_hall(step, flags)
		"98":
			return _tianshui_hall(step, id, flags)
		"99":
			if id == 1 and flags.get("lu_report", false):
				return [["say", "732"]] if flags.get("lu_audience", false) else lu_audience(hero)
		"90":
			if (
				id == 5
				and step == Step.WEI
				and flags.get("lu_audience", false)
				and not flags.get("suo_done", false)
			):
				return guan_suo()
		# 五丈原至洛阳
		"6F":
			return _huang_shigong(id, flags, party)
		"R47-4":
			return _collect_tea(id, flags, party)
		"6A":
			return _tea_merchant(id, flags, party)
		"85":
			return _buy_medicine(step, id, flags, party)
		"6E":
			return _chi_songzi(step, id, flags, party)
		"80":
			return _receive_halberd(step, id, flags)
	return []


static func _world_dialogue(step: int, id: int, flags: Dictionary, party) -> Array:
	if id == 84 and step == Step.SHU and flags.get("yang_invited", false) and not flags.get("done_64", false):
		return [["say", "458"], ["battle", 64]]
	if id == 87 and flags.get("env_done", false) and not flags.get("sent_done", false):
		return [["say", "40a"], Choices.recruit("40a", "让法正随军吗", [["flag", "sent_done"]])]
	if id == 290 and step == Step.LAST and flags.get("halberd", false) and not flags.get("done_119", false):
		return [["say", "790"], ["battle", 119]]
	if id == 202 and step == Step.JIETING and not flags.get("done_99", false):
		return Choices.item_on_revisit(party, "xin_pi_heard", "6e3", 0x7f, [["say", "6e4"], ["battle", 99]])
	return []


static func _xinye_hall(step: int, id: int, flags: Dictionary, party, hero: Vector2i) -> Array:
	if id == 273:
		if step == Step.PANGTONG:
			return [["say", "5b4"]]
		if step == Step.XISHU:
			if not flags.get("invitation", false):
				return [["say", "5e3"], ["gift", "5e3", [["flag", "invitation"]]]]
			if not party.carries(0x6f):
				return [["say", "5e6"]]
			# $AED2、$AEF0 检查得图状态，入蜀后地图仍随队。
			return send_to_shu(hero.y == 5)
		return [["say", "406"]]
	if id == 277:
		if step == Step.PANGTONG:
			return [["say", "5b5"]]
		if step == Step.XISHU:
			if not flags.get("invitation", false):
				return [["say", "5e4"], ["say", "5e5"]]
			return [["say", "5f0" if party.carries(0x6f) or flags.get("map_done", false) else "5e5"]]
		return [["say", "407"]]
	return []


static func _pang_tong_inn(step: int, id: int, flags: Dictionary, party) -> Array:
	if id in [15, 346] and step == Step.PANGTONG:
		if id == 15 and (flags.get("liao_done", false) or party.s.members.has("230")):
			return meet_pang()
		if flags.get("wine_given", false):
			return [["say", "5c4"]]
		if not party.carries(0x79):
			return [["say", "5be"]]
		# #5BF 自带 $AFE9 的第一个问答，#5C1 再问是否救人。都答应才交酒。
		return [
			["say", "5bf"],
			[
				"use",
				0x79,
				[
					["say", "5c1"],
					["ask", "去解救被抢走的人吗", [["say", "5c2"], ["take", 0x79], ["flag", "wine_given"]], "5c1"]
				],
				"5bf"
			]
		]
	return []


static func _meng_da_pass(step: int, id: int, flags: Dictionary, party, hero: Vector2i) -> Array:
	if id == 75 and step >= Step.XISHU:
		if not flags.get("invitation", false):
			return [["say", "5e7"], ["flag", "meng_heard"]]
		if not party.carries(0x6f) and not flags.get("map_done", false):
			if flags.get("meng_pass", false):
				return [["say", "5e8"]]
			# $A74B 左行至屏幕 X=$70。孟达用每格 16 帧的步速，再朝下。
			return Choices.item_on_revisit(
				party,
				"meng_heard",
				"5e7",
				0x7a,
				[
					["take", 0x7a],
					["say", "5e8"],
					["march", [[372, 0x72762, false]]],
					["turn", 372, Vector2.DOWN],
					["cue", "meng_west" if hero.x == 22 else ""],
					["flag", "meng_pass"]
				]
			)
		if not flags.get("meng_done", false):
			return [["say", "5eb"], meng_offer()]
	return []


static func _liao_hua_camp(step: int, id: int, flags: Dictionary) -> Array:
	if id == 230 and not flags.get("liao_done", false):
		if flags.get("released", false) or flags.get("done_56", false):
			return [
				["say", "5c8"], ["say", "5c9"], ["say", "5ca"], ["say", "5cb"], ["say", "5cc"], liao_offer()
			]
		if step != Step.PANGTONG or not flags.get("wine_given", false):
			return []
		return [["say", "5c5"], ["ask", "知道这是廖化的山寨吗", "5c5", "5c5"]]
	return []


static func _pang_yi_key(step: int, id: int, hero: Vector2i) -> Array:
	if id == 95 and step == Step.LUOFENG:
		# 日版 $B407–$B42A 面向左时让至 $60，否则向右走到 $A0。停下后保留 $468 复谈。
		var face := Vector2(hero - Vector2i(7, 3))
		return [
			["say", "465"],
			[
				"ask",
				"请告诉我们钥匙在哪里",
				[
					["say", "466"],
					["march", [[508, 0x73417, false]]],
					["turn", 508, face],
					["cue", "pang_yi"],
					["flag", "pang_yi_met"]
				],
				"465"
			]
		]
	return []


static func _fushui_hall(step: int, id: int, flags: Dictionary) -> Array:
	if id == 78 and step == Step.SHU and not flags.get("yang_invited", false):
		if flags.get("liu_done", false):
			return [["say", "40f"]]
		return [["say", "40e"], ["flag", "liu_done"]]
	if id == 277 and step == Step.LUOFENG and relief_due(flags):
		return [["say", "47c"], ["fushui_relief"], ["say", "47f"], ["stage", Step.YAN]]
	return []


static func _li_hui_letter(step: int, id: int, flags: Dictionary, party) -> Array:
	if id == 98 and step == Step.SHU:
		if flags.get("ma_letter", false):
			return [["say", "424"]]
		# $B1C4 读到标记后才查血书。$B204 表明身份后查地图，两者均不消耗。
		if flags.get("tomb_mark", false):
			if not party.carries(0x7b):
				return [["say", "421"]]
			return [
				["say", "422"],
				["march", [[506, [0x73241, 0x73256, 0x7325d], false]]],
				["fade", "out", 16],
				["wait", 20],
				["home", 506],
				["audience", Vector2i(13, 4)],
				["fade", "in", 16],
				["say", "423"],
				["flag", "ma_letter"]
			]
		var map_check := []
		if party.carries(0x6f):
			map_check = [["say", "41e"], ["wait", 96], ["say", "41f"], ["flag", "tomb_mark"]]
		return [["say", "41b"], ["ask", "是刘皇叔的人吗", [["say", "41c"], ["say", "41d"]] + map_check, "41b"]]
	return []


static func _wang_ping_offer(step: int, id: int, flags: Dictionary) -> Array:
	# $B2B0 南郑关内王平献计。万金只换开门，不直接记张鲁败绩。
	if id == 252 and step == Step.SHU:
		if flags.get("wang_done", false) or flags.get("zhanglu_done", false):
			return [["say", "43e"]]
		return [
			["say", "439"],
			[
				"ask",
				"交给王平一万金吗",
				[
					["pay", 10000, "43b"],
					["say", "43a"],
					["march", [[507, 0x73322, false]]],
					["fade", "out", 16],
					["wait", 32],
					["fade", "in", 16],
					["march", [[507, 0x73342, false]]],
					["say", "43d"],
					["flag", "wang_done"]
				],
				"439"
			]
		]
	return []


static func _jiameng_pass(step: int, id: int, flags: Dictionary) -> Array:
	if id in [123, 124] and step == Step.SHU:
		if flags.get("done_57", false):
			return [["say", "426" if id == 123 else "429"], ma_offer(id)]
		if id == 123 and flags.get("ma_letter", false):
			return [["say", "425"], ["battle", 57]]
		return [["say", "419" if id == 123 else "41a"]]
	return []


static func _invite_yan_yan(step: int, id: int, flags: Dictionary) -> Array:
	if id == 86 and step == Step.YAN and not flags.get("yan_done", false):
		# $77496 巴城：严颜愿效力军前（CAND $56）。
		var invite := Choices.recruit("482", "严颜老将军愿效力军前，收下他？", [["flag", "yan_done"]])
		if not flags.get("done_68", false):
			return [["say", "482"], invite]
		# 第一次交谈连续播完礼释。交回行军控制，玩家再开口时才询问招募。
		if not flags.get("yan_released", false):
			return [["line", "军士：严老将军在这里。\n他怎么也不肯低头。"]] + release_yan()
		return [["line", "严颜：张将军，这一路的关隘，\n老夫都走熟了。\n可肯让老夫做个向导？"], invite]
	return []


static func _invite_lei_tong(step: int, id: int, flags: Dictionary) -> Array:
	if id == 83 and step >= Step.YAN and flags.get("done_75", false) and not flags.get("lei_done", false):
		# $774B8 建宁：雷同来投（CAND $53）。
		return [["say", "4a0"], Choices.recruit("4a0", "收下雷同吗", [["flag", "lei_done"]])]
	return []


static func _jiang_wan_home(id: int, flags: Dictionary) -> Array:
	if id == 102 and not flags.get("jiang_rescued", false):
		return [["say", "4ab"]]
	if id == 102 and flags.get("jiang_rescued", false) and not flags.get("jiang_joined", false):
		# $B51E 拒绝后立即重问。$4B2 是蒋母自己的对白。
		return [["say", "4af"], Choices.recruit("4af", "蒋琬愿往攻越隽，收下他？", [["flag", "jiang_joined"]])]
	return []


# 日版 $9265–$9274 读取行军第一格的状态和身份。第二格不能顶替阵亡的队首。
static func jiang_leads(party) -> bool:
	return (
		party != null
		and party.s.flags.get("jiang_joined", false)
		and not party.s.order.is_empty()
		and party.army.leader() == 102
		and party.army.standing(102)
	)


static func _yuejun(step: int, id: int, flags: Dictionary, party) -> Array:
	if id == 96 and step == Step.MIANZHU and not flags.get("done_78", false):
		if not flags.get("jiang_gate", false) or not jiang_leads(party):
			return [["say", "4b3"]]
		return [["say", "4b6"], ["battle", 78]]
	# $69CF3 无额外入场条件。吴懿战后仍在野，$B535 允许当面招募。
	if id == 79 and flags.get("done_78", false) and not flags.get("jiang_done", false):
		return [["say", "4b8"], Choices.recruit("4b8", "吴懿亦愿随征，收下他？", [["flag", "jiang_done"]])]
	return []


static func _powder_clue(id: int, flags: Dictionary) -> Array:
	# $B566 只给线索。火药壶在洞内另一层的宝箱里。
	if id == 322:
		if flags.get("zixu_met", false):
			return [["say", "4c7"]]
		return [
			["say", "4c2"], ["ask", "是刘备军吗", [["say", "4c3"], ["say", "4c6"], ["flag", "zixu_met"]], "4c2"]
		]
	return []


static func _chengdu_hall(id: int, flags: Dictionary) -> Array:
	if id == 1 and flags.get("done_83", false):
		if not flags.get("liu_surrender", false):
			return [["say", "4e1"], ["lodge", "chengdu"]]
		if not flags.get("cao_done", false):
			return [["say", "645"], ["flag", "cao_done"]]
		return [["say", "646"]]
	return []


static func _hanzhong_hall(id: int, flags: Dictionary, hero: Vector2i) -> Array:
	if id == 1 and flags.get("hanzhong_returned", false):
		if flags.get("north_done", false):
			return [["say", "674"]]
		return coronation(flags, hero)
	return []


static func _invite_sons(step: int, id: int, flags: Dictionary) -> Array:
	if (
		id == 4
		and step == Step.BEIFA
		and flags.get("north_done", false)
		and not flags.get("xing_done", false)
	):
		return [["say", "675"], ["offer_son", 4]]
	if id == 6 and step == Step.BEIFA and flags.get("north_done", false) and not flags.get("bao_done", false):
		return [["say", "679"], ["offer_son", 6]]
	return []


static func _call_doctor(id: int, flags: Dictionary, party) -> Array:
	if id == 294 and not flags.get("doctor_arrived", false):
		if not flags.get("doctor_letter", false):
			# $B7E2 先让在队武将复生，宿屋恢复后重排行军队列。两条答复都到 #68C。
			return [
				["say", "68a"], ["ask", "就医吗", [["say", "68b"], ["lodge", "doctor"], ["say", "68c"]], "68a"]
			]
		if not flags.get("fu_done", false):
			return [["say", "6b6"]]
		return (
			Choices
			. item_on_revisit(
				party,
				"doctor_thanked",
				"6b6",
				0x7e,
				[
					["take", 0x7e],
					["say", "6b7"],
					# 原机向下走到屏幕边缘。宽屏上还看得到墙和门，华佗须绕开队首从门口离开。
					["walk_off", [[125, Vector2i(9, 14), "D"]]],
					["flag", "doctor_arrived"]
				]
			)
		)
	return []


static func _anding_hall(step: int, flags: Dictionary) -> Array:
	# 已在殿里的旧档可以继续交接。姜维入队后孔明可再下令。
	if step == Step.BEIFA and flags.get("mother_done", false):
		if flags.get("jiangwei_done", false):
			return [["stage", Step.JIETING]]
		return [["say", "6cd"], jiangwei_offer()]
	return []


static func _tianshui_hall(step: int, id: int, flags: Dictionary) -> Array:
	if id == 8 and step == Step.JIETING and not flags.get("bo_done", false):
		# $B7A7–B80B。守住街亭或在撤退途中败北，都须回天水交接。
		if flags.get("done_100", false):
			return [
				["say", "6f1"],
				["jiang_stays"],
				["cue", "boyue"],
				["march_out", [[471, 0x777c4, false]]],
				["cue", ""],
				["gift", "6f1", [["return_from_tianshui"]]]
			]
		return [["say", "6da" if flags.get("pass_hint", false) else "6d9"], ["flag", "pass_hint"]]
	return []


static func _huang_shigong(id: int, flags: Dictionary, party) -> Array:
	if id == 295 and flags.get("wei_done", false):
		if flags.get("spell_done", false):
			return [["say", "761"]]
		if not flags.get("tea1", false):
			return [["say", "74a"], ["say", "74f"], ["flag", "tea1"]]
		if not flags.get("tea2", false):
			if not party.carries(0x6b):
				return [["say", "751"]]
			return [["use", 0x6b, [["say", "755"], ["gift", "755", [["flag", "tea2"]]]]]]
		if not flags.get("tea3", false):
			if not flags.get("spring_water", false):
				return [["say", "756"]]
			return [["use", 0x6c, [["say", "759"], ["take", 0x6c], ["flag", "tea3"]]]]
		if not party.carries(0x6d):
			return [["say", "75a"]]
		if 8 not in party.s.order or not party.army.standing(8):
			return [["say", "763"]]
		return [["use", 0x6d, [["say", "760"], ["take", 0x6d], ["flag", "spell_done"]]]]
	return []


static func _collect_tea(id: int, flags: Dictionary, party) -> Array:
	if id == 333 and flags.get("tea1", false):
		if flags.get("tea2", false) or party.carries(0x6b):
			return [["say", "754"]]
		return [["say", "752"], ["ask", "收下茶吗", [["gift", "752", [["flag", "tea_received"]]]], "752"]]
	return []


static func _tea_merchant(id: int, flags: Dictionary, party) -> Array:
	if id == 322 and flags.get("tea3", false):
		if flags.get("spell_done", false) or party.carries(0x6d):
			return [["say", "75d"]]
		return [["say", "75c"], ["gift", "75c", [["flag", "tea_last"]]]]
	return []


static func _buy_medicine(step: int, id: int, flags: Dictionary, party) -> Array:
	if (
		id == 333
		and step == Step.LAST
		and not flags.get("medicine_bought", false)
		and not party.carries(0x65)
	):
		return [
			["say", "778"],
			[
				"ask",
				"花一千金买药？",
				[
					[
						"gift",
						"778",
						[["walk_off", [[406, Vector2i(13, 14), "D"]]], ["flag", "medicine_bought"]]
					]
				],
				"778"
			]
		]
	return []


static func _chi_songzi(step: int, id: int, flags: Dictionary, party) -> Array:
	if id == 296 and step == Step.LAST:
		if flags.get("bagua_done", false):
			return [["say", "784"]]
		return Choices.item_on_revisit(
			party, "chi_songzi_heard", "780", 0x65, [["take", 0x65], ["say", "781"], ["flag", "bagua_done"]]
		)
	return []


static func _receive_halberd(step: int, id: int, flags: Dictionary) -> Array:
	if id == 322 and step == Step.LAST:
		if flags.get("halberd", false):
			return [["say", "78d"]]
		return [["say", "78c"], ["gift", "78c", [["flag", "halberd"]]]]
	return []


static func son_offer(id: int) -> Array:
	# $B741 / $B75C 拒绝后只重问末句。
	var xing := id == 4
	return [
		"ask",
		"收下关兴吗" if xing else "收下张苞吗",
		[
			["join", 4] if xing else ["join", 6],
			["say", "677" if xing else "67b", true],
			["flag", "xing_done" if xing else "bao_done"]
		],
		"675" if xing else "679"
	]


static func coronation(flags: Dictionary, hero: Vector2i) -> Array:
	# $B63E。急报、劝进、登基和留守是一段连续剧情。兼容旧档已登基尚未交接。
	var actions := []
	if not flags.get("king_done", false):
		actions = [
			["say", "660"],
			["cue", "king"],
			["march", [[464, 0x77662, true]]],
			["say", "661"],
			["say", "663"],
			["say", "664"],
			["say", "665"],
			["say", "666"],
			["say", "667"],
			["walk_off", [[464, Vector2i(6, 29), "D"]]],
			["cue", ""],
			["say", "66b"],
			["fade", "out", 20],
			["audience", Vector2i(7, 6)],
			["flag", "king_done"],
			["stage", Step.BEIFA],
			["fade", "in", 32]
		]
	# $B6D2–$B6D9 关张先退出行军队列，再分别在刘备左右领命。
	return (
		actions
		+ [
			["say", "66c"],
			["say", "66d"],
			["flag", "north_done"],
			["cue", "guan"],
			["say", "66f"],
			["march_out", [[465, 0x77706, false]]],
			["cue", "zhang"],
			["say", "670"],
			["march_out", [[466, 0x77724, false]]],
			["cue", ""],
			["say", "673"]
		]
	)


static func doctor_offer() -> Array:
	# $A216..$A255 复苏后请医，拒绝只重问末句；行囊满时仍可再找吉平。
	return [
		["say", "6a5"],
		["say", "6a7"],
		["say", "6a8"],
		["say", "6a9"],
		["say", "6aa"],
		["say", "6ab"],
		["ask", "是否去请华佗", [["gift", "6ab", [["flag", "doctor_letter"]]]], "6ab"]
	]


# 《三国演义》第六十三回。城外擒敌，入城后由玩家上前交谈。
const RELEASE_YAN := (
	"张飞：传令下去，进城的军士，\n谁敢惊扰百姓，俺砍他的头！\f"
	+ "刀斧手把严颜押到张飞面前。\n严颜昂首而立，任凭左右\n怎么按，也不肯屈膝。\f"
	+ "张飞：俺张飞亲自领兵到此，\n你为何闭城不降，还敢拒战？\f"
	+ "严颜：你们无故闯进我西川，\n倒来问我为何守城？\f"
	+ "严颜：我蜀中只有断头将军，\n没有投降将军！\f"
	+ "张飞：好！左右，推出去斩了！\f"
	+ "严颜：要砍便砍！\n你这般发怒做什么？\f"
	+ "刀已架在颈上，\n严颜连眼也没眨一下。\n张飞瞪着他，忽然大笑起来。\f"
	+ "张飞：且慢！都退下去！\n这绳子，俺自己来解！\f"
	+ "张飞大步下阶，亲解其缚，\n又给严颜披上战袍，\n扶他坐了上座，纳头便拜。\f"
	+ "张飞：老将军守的是自家城池，\n有何罪过？方才是俺无礼，\n请受张飞一拜！\f"
	+ "严颜：你……你快起来！\n老夫守了半辈子城，\n还没见过这样的对手！\f"
	+ "严颜伸手扶起张飞，\n将自己的佩刀双手奉上。\f"
	+ "严颜：这一回，老夫心服口服。\n将军若要入川，\n老夫愿在马前引路！"
)


static func release_yan() -> Array:
	return [["line", RELEASE_YAN], ["flag", "yan_released"]]


static func after_battle(step: int, group: int, outcome: String) -> Array:
	if outcome != "win" or group < 0:
		return []
	match group:
		56:
			return [["flag", "released"]]
		94:
			# 傅干败走，华佗可行（吉平书信与医治在安定进房段播）。
			return [["flag", "fu_done"]]
		60, 61, 62, 63:
			return [["flag", "zhanglu_done"]]
		64:
			return [["stage", Step.LUOFENG]]
		66:
			# $B448–B4DB 两段撤退行军。庞统中箭后，目标为涪水西一格。
			return [
				["leave", [15]],
				["join", 8],
				["fade", "out", 10],
				["field_pos", 87, 134, Vector2.UP],
				["fade", "in", 10],
				["walk_party", "18"],
				["fade", "out", 10],
				["field_pos", 102, 122, Vector2.DOWN, true],
				["fade", "in", 10],
				["walk_party", "23"],
				["fade", "out", 10],
				["field_pos", 118, 161, Vector2.RIGHT, true],
				["fade", "in", 10],
				["battle", 67]
			]
		67:
			return [["fushui"]]
		68:
			if step == Step.YAN:
				return [["line", "巴城外，严颜一刀劈来。\n张飞侧身让过，揪住甲带，\n竟将老将军生擒下马！\f军士：已将严颜押回巴城。\n将军请进城吧！"]]
		69, 72:
			# $B554–B579。停足 240 帧才会有人出现，按键可打断。
			# $B56C 屏幕 Y=$FB 到 $7B，分屏外的一行也要走满。
			return [
				["watch_pass"],
				["cue", "pass"],
				["march", [[204, 0x7359f, true]]],
				["cue", ""],
				["flag", "pass_fire"]
			]
		70, 73:
			return [["flag", "pass_clear"]]
		71:
			return [["flag", "pass_clear"], ["flag", "pass_burned"]]
		75:
			return [["stage", Step.MIANZHU]]
		82:
			return [["stage", Step.HANZHONG]]
		83:
			return [["say", "4e0"]]
		96:
			# $937E / $B936 / $B97C。战后姜维上前、姜母出城，随即调入安定大殿。
			return [
				["cue", "jiang"],
				["march", [[11, 0x753a4, true]]],
				["walk_party", "28"],
				["face", Vector2.DOWN],
				["say", "6c0"],
				["cue", "mother"],
				["march", [[17, 0x73948, false, 60]]],
				["say", "6c2"],
				["say", "6c3"],
				["say", "6c6"],
				["say", "6c7"],
				["cue", ""],
				["flag", "mother_done"],
				["anding"],
				["fade", "in", 5],
				["say", "6cd"],
				jiangwei_offer()
			]
		112:
			return [["flag", "lu_dispatch"], ["stage", Step.WEI]]
		117:
			return [["stage", Step.LAST]]
		124:
			# $F7DE 从 124 倒序查起。司马兄弟败后由 $BDCF 直接开战 123。
			return [["battle", 123]]
		123:
			return [["stage", Step.EPILOG]]
	return []


static func valid_party(state: Dictionary) -> bool:
	if not state.flags.has("chapter_six"):
		return true
	var step = state.flags.chapter_six
	if not step is int or step < 0 or step > Step.COMPLETE:
		return false
	if state.chapter != 6:
		return false
	return 1 in state.order + state.reserve
