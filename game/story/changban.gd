extends RefCounted
## 长坂只使用新野中期、城东双格桥和江夏。救援顺序自由，城门仍走普通门表。
const Party = preload("res://game/state/changban_party.gd")
const Xu = preload("res://game/story/xu_shu_story.gd")
const XINYE := Vector2i(233, 140)
const BRIDGE := Vector2i(240, 140)
const JIANGXIA := Vector2i(247, 202)
const GAN := 0x1002
const MI := 0x1003
const CHILD := 0x1004
const WELL = preload("res://game/world/xinye_well.gd")
const MI_AT := WELL.CELL + Vector2i.DOWN
const CHILD_AT := MI_AT + Vector2i.RIGHT
const SCOUT := 78
const ZHANG := 254
const WEN := 0x1005
const EAST_BANK := Vector2i(243, 140)
const LIU := 252
const START := (
	"刘备：百姓相随，怎能弃他们\n独自逃命？云长，速去江夏\n请刘琦公子出兵接应。\f" + "刘备：翼德守住新野东桥。\n子龙，家眷就托付给你了。\n咱们在江夏城相会！\f" + "赵云：主公放心！"
)
const DISPERSED := (
	"天还未亮，曹军已追入新野。\n车翻马惊，哭声四起。\n赵云拨转马头，冲回城中。\f"
	+ "赵云：糟了！两位夫人和少主\n都冲散了！\f"
	+ "军士：甘夫人往西南客舍去了。\n糜夫人抱着小公子，\n往城东南的井边去了！"
)


static func goal(r: Dictionary) -> String:
	if r.crossed:
		return "江夏城南 · 与刘备会合"
	if not r.gan and not r.child:
		return "新野 · 寻两位夫人和少主"
	if not r.gan:
		return "新野西南客舍 · 寻甘夫人"
	if not r.child:
		return "新野东南井边 · 寻糜夫人和少主"
	return "新野东桥 · 会合张飞"


static func actors(c, code: String, cue: String) -> Dictionary:
	if cue == "shan_fu":
		return {Xu.GUEST: c.host.people.xu_stop}
	if c.Three.street_guest(c, code):
		return {Xu.GUEST: Xu.STREET}
	if not c.field or not Party.active(c.field.s):
		return {}
	var r: Dictionary = c.field.s.flags.changban
	var slots := {}
	if code == "3B":
		slots[SCOUT] = Vector2i(16, 14)
		if not r.gan:
			slots[GAN] = Vector2i(8, 23)
		if not r.child:
			if not r.get("at_well", false):
				slots[MI] = MI_AT
			slots[CHILD] = CHILD_AT
	elif code in ["00", "01"]:
		if not r.crossed and Party.ZHANG not in c.field.s.order:
			slots[ZHANG] = BRIDGE
		if cue == "pursuers":
			slots[98] = Vector2i(238, 140)
			slots[101] = Vector2i(237, 139)
			slots[102] = Vector2i(237, 141)
	elif code == "38" and r.crossed:
		slots[LIU] = Vector2i(15, 23)
		slots[GAN] = Vector2i(14, 23)
		if r.handed and not r.get("carried", false):
			slots[CHILD] = Vector2i(13, 23)
	return slots


static func departure(flags: Dictionary) -> Array:
	return (
		Xu.envoy(flags)
		+ [["line", START], ["fade", "out", 8], ["changban", "start"], ["fade", "in", 8], ["line", DISPERSED]]
	)


static func start(c) -> void:
	Party.begin(c)
	if not c.field.army.worn(Party.ZHAO, 0):
		# 淡入结束后再提示，无装备旧档也不需要返回编成所。
		c.actions.append(["line", "军士：将军，接枪！\n您若没有兵器，交战时\n就先用咱们的铜枪！"])
	var host = c.host
	# 即使旧档直接从殿内读入，也补齐新野回程所需的唯一一层历史。
	host.history.clear()
	host.history.append([host.by_code["00"], Vector2(XINYE) * 16 + Vector2(8, 8), Vector2.DOWN])
	host.open_map(host.by_code["3B"], true)
	host.pos = Vector2(14.5, 10.5) * 16
	host.form_up(Vector2.DOWN, true)
	host.refresh()


static func talk(c, slot: int) -> Array:
	var r: Dictionary = c.field.s.flags.changban
	if c.code in ["00", "01"]:
		if slot == ZHANG and not r.crossed:
			return at_bridge(r)
	if c.code == "38" and r.crossed:
		if slot == LIU:
			return reunion(r)
		if slot in [GAN, CHILD]:
			return [["line", "甘夫人：子龙，翼德，\n夫君正等着你们呢。"]]
	if c.code != "3B":
		return []
	match slot:
		SCOUT:
			if r.gan and r.child:
				return [["line", "军士：张将军还在城东桥上，\n将军快去与他会合！"]]
			if r.child:
				return [["line", "军士：甘夫人还在西南客舍门外，\n将军快去！"]]
			if r.gan:
				return [["line", "军士：城东南的空地上有口井，\n我听见井边有孩子的哭声！"]]
			return [["line", "军士：甘夫人在西南客舍外。\n糜夫人抱着少主，\n往城东南的井边去了。"]]
		GAN:
			return [["line", "甘夫人：子龙，快走！\n巷口有一队曹兵！\f赵云：夫人且退到我马后！"], ["battle", Party.WEST]]
		MI, CHILD:
			return [
				["line", "空地上传来一声儿啼。\n赵云循声望去，只见糜夫人\n抱着阿斗，倚在一口枯井旁。\f曹兵：围住那白马将！\f赵云：常山赵子龙在此！"],
				["battle", Party.EAST]
			]
	return []


static func at_bridge(r: Dictionary) -> Array:
	if not r.child:
		if r.gan:
			return [["line", "张飞：甘嫂嫂已过去了。\n她说糜嫂嫂抱着阿斗，\n往城东南井边去了。快去！"]]
		return [
			[
				"line",
				"张飞：子龙！有人说你投曹去了，\n你又回来做甚？\f赵云：两位夫人和少主失散，\n云正要回城去寻！\f张飞：是俺错怪了你！\n快去西南客舍和东南井边找。\n这座桥，俺替你守着！"
			]
		]
	if not r.gan:
		if r.handed:
			return [["line", "张飞：阿斗已送往江夏了。\n快回新野西南客舍，\n甘嫂嫂还等着你呢！"]]
		return [
			["line", "赵云：翼德，我还得回去寻甘夫人。"],
			[
				"ask",
				"先托张飞护送少主吗？",
				[["line", "张飞：俺叫亲兵护送阿斗去江夏。\n城西南客舍还有人没走，\n你往那里找！"], ["changban", "handed"]],
				[]
			]
		]
	var report := "赵云：甘夫人已经脱险！" if r.handed else "赵云：甘夫人已经脱险，\n少主也在我怀里！"
	if r.get("remnants", {}).has(str(Party.BRIDGE)):
		report = "赵云：翼德，追兵又来了！"
	return [
		["line", report + "\f张飞：子龙，掉转马头，\n同俺挡他们一阵！\f文聘：前面就是长坂桥！\n休走了刘备！"],
		["changban", "pair"],
		["battle", Party.BRIDGE]
	]


## 实机宣传片“当阳长坂”的追兵、过桥、回身、喝退与断桥。全部按逻辑帧演出。
static func stand_fast() -> Array:
	return [
		["changban", "hold"],
		["cue", "pursuers"],
		["march", [[98, "RR", true], [101, "RR", true], [102, "RR", true]]],
		["caption", "张飞：子龙先过桥！\n且看俺吓退他们！", 89],
		["cross_bridge"],
		["changban", "look_back"],
		["turn", 98, Vector2.RIGHT],
		["caption", "张飞：我乃燕人张翼德也！\n谁敢与我决一死战！", 144, 0x2f],
		[
			"walk_off",
			[
				[98, Vector2i(230, 140), "L", 0, 4],
				[101, Vector2i(229, 139), "L", 0, 4],
				[102, Vector2i(229, 141), "L", 0, 4]
			]
		],
		["cue", ""],
		["caption", "张飞：快拆了桥！", 57],
		["changban", "crossed"],
		["break_bridge"],
		["caption", "张飞：子龙，走！\n往南去江夏，找俺大哥！", 108]
	]


static func before_step(c, cell: Vector2i, link: Array) -> bool:
	var r: Dictionary = c.field.s.flags.changban
	if c.code == "38":
		if link.is_empty():
			return false
		c.say("赵云：先回城南见过主公，\n再去别处吧。")
		return true
	if c.code == "3B":
		# 西、东、南出口一律放行。军乱期间，客舍和大殿的正常事件暂停。
		if link.is_empty():
			return false
		c.say("赵云：顾不得进屋了，\n先去东桥与翼德会合！" if r.gan and r.child else "赵云：屋里已经没人了。\n到街上去找！")
		return true
	if c.code not in ["00", "01"]:
		return false
	if not r.crossed and cell in [BRIDGE, BRIDGE + Vector2i.RIGHT]:
		return true
	if link.is_empty() or cell == (JIANGXIA if r.crossed else XINYE):
		return false
	c.say("张飞：大哥在江夏等咱们！" if r.crossed else "赵云：翼德还在新野东桥等我，\n不能从这里绕走。")
	return true


static func reunion(r: Dictionary) -> Array:
	var child := (
		"甘夫人：翼德的亲兵送来了阿斗。\n子龙，你看，他睡得正香呢。"
		if r.handed
		else "赵云解开胸前的战袍，\n只道少主凶多吉少。\n低头一看，阿斗睡得正熟。\f赵云：幸得少主无恙！\f刘备接过阿斗，往地下一掷。\n赵云抢前一步，抱在怀里。"
	)
	return [
		["line", "刘备：子龙、翼德，平安到了就好！"],
		["line", "赵云：云未能救出糜夫人，\n请主公治罪！\f" + child],
		[
			"line",
			"刘备：为这孺子，\n几乎折了我一员大将！\f赵云：云虽肝脑涂地，\n不能报也！\f张飞：哥哥放心，俺把桥拆了。\n曹军一时半会儿过不来！\f刘备：翼德，你若留着桥，\n他们还疑有伏兵。如今断桥，\n倒叫人知道咱们兵少了。\f军士：报！追兵已拆屋取木，\n正在重搭东桥！\f刘备：先去大殿拜见刘琦公子，\n再商议如何退敌。"
		],
		["turn", GAN, Vector2.LEFT if r.handed else Vector2.RIGHT],
		["line", "甘夫人俯身抱起阿斗。" if r.handed else "甘夫人从赵云怀里接过阿斗。"],
		["changban", "carried"],
		["walk_off", [[GAN, Vector2i(31, 17), "R"]]],
		["changban", "rejoin"]
	]


static func change(c, op: String) -> void:
	if op == "start":
		start(c)
		return
	var r: Dictionary = c.field.s.flags.changban
	match op:
		"pair":
			r.paired = true
			Party.deploy(c, true)
		"hold":
			r.holding = true
			c.field.update_walk()
		"look_back":
			c.host.facing[1] = Vector2.LEFT
		"crossed":
			r.erase("paired")
			r.erase("holding")
			r.crossed = true
			c.host.update_story_pages()
		"rejoin":
			Party.restore(c)
			c.host.form_up(Vector2.UP, true)
		"gan", "child", "handed", "at_well", "carried":
			r[op] = true
			if op == "child":
				r.erase("at_well")
	c.host.people.sync_story(c.host, c.code)
	c.host.refresh()


static func after_battle(c, group: int, outcome: String) -> void:
	var r: Dictionary = c.field.s.flags.changban
	c.actions.clear()
	if outcome != "win":
		if outcome == "lose":
			Party.remember_loss(c.field.fight)
		r.erase("paired")
		Party.deploy(c, false)
		c.run([["line", "张飞：子龙，歇口气再来！\n俺替你守着桥！" if group == Party.BRIDGE else "赵云：且避其锋，再杀回去！"]])
		return
	r.get("remnants", {}).erase(str(group))
	match group:
		Party.WEST:
			var words := (
				"赵云：少主已由翼德派人护送，\n夫人请随军士先往江夏！"
				if r.handed
				else (
					"赵云：少主在此，夫人放心。\n请随军士先往江夏！"
					if r.child
					else "甘夫人：糜夫人抱着阿斗，\n往东南的井边去了！\f赵云：请夫人随军士先过东桥。\n云这就去寻少主！"
				)
			)
			c.run([["line", words], ["walk_off", [[GAN, Vector2i(15, 29), "D"]]], ["changban", "gan"]])
		Party.EAST:
			c.run(
				[
					["line", "赵云：请夫人上马，云步行护送！\f糜夫人：我腿上受了重伤，\n再带上我，谁也走不脱。\n阿斗就托付给将军了！\f赵云回身去牵马。"],
					["march", [[MI, "U", false, 0, 1]]],
					["changban", "at_well"],
					["line", "身后忽然一声响。\n糜夫人已投井而死。"],
					["turn", CHILD, Vector2.LEFT],
					["changban", "child"],
					[
						"line",
						"赵云推倒土墙，掩住枯井，\n解开战袍，把阿斗裹在怀中。\f" + ("赵云：往东桥去，找翼德！" if r.gan else "赵云：还得去西南客舍，\n寻甘夫人！")
					]
				]
			)
		Party.BRIDGE:
			c.run(stand_fast())
