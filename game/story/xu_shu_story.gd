extends RefCounted
## 在新野街头结识单福。辞行、折返荐贤和后来示警仍在殿内演出。
const XuShu = preload("res://game/state/xu_shu.gd")
const ID := XuShu.ID
const GUEST := 0x1001
const STREET := Vector2i(16, 19)
const HALL_DOOR := [[GUEST, Vector2i(7, 14), "D"]]
const MEET := (
	"只听那人高声吟道：\n“丈夫处世兮立功名，\n立功名兮慰平生……”\f"
	+ "刘备：先生好志向！\n敢问尊姓大名？\f"
	+ "单福：在下单福，颇识些马。\n使君这匹的卢，眼下有泪槽，\n只怕日后要妨主人哪。\f"
	+ "刘备：它在檀溪救过我的命。\n先生可有破解之法？\f"
	+ "单福：使君可有仇人？\n先将此马送他，待他遭了殃，\n再骑回来，岂不两全？"
)
const HORSE_QUESTION := "把的卢送给仇人吗？"
const AGREE := "刘备：那就依先生之言……\f" + "单福：倘若旁人也把这样的马\n送给使君呢？\f" + "刘备：是备一时失言！\n的卢救过我，怎能拿它害人？\n这马，我自己骑。"
const REFUSE := "刘备：不可！\n我正想请教安民之道，\n先生怎教我害人！"
const PLEDGE := "单福整衣下拜。\f" + "徐庶：方才特意试探使君。\n某姓徐，名庶，字元直。\n愿为使君效犬马之劳！"
const ORDERS := (
	"徐庶：庶来时探得，吕旷、吕翔\n正领一万曹兵，直奔新野。\f"
	+ "刘备：新野城小，\n先生有何退敌之策？\f"
	+ "徐庶：城西南有个博望坡。\n二吕贪功，正好诱他们深入。\f"
	+ "徐庶：子龙当先，迎住吕旷。\n翼德从侧面杀出，\n云长截住归路！\f"
	+ "刘备：就依先生之计，\n往博望坡迎敌！"
)
const LETTER := (
	"新野军民出城迎接得胜之师。\n徐庶却捧着一封信，\n在阶下站了许久。\f"
	+ "刘备：元直，何事如此伤心？\f"
	+ "徐庶：老母落在曹操手中，\n捎来亲笔书信，催我往许都。\n庶若不去，恐累及母亲！\f"
	+ "刘备：令堂安危要紧。\n快备马！我送先生一程。\f"
	+ "徐庶：蒙使君以国士待我，\n此去纵在曹营，\n庶也决不为曹操献一计！"
)
const RECOMMEND := (
	"徐庶：主公，方才只顾拜别，\n险些忘了举荐一位奇才！\f"
	+ "刘备：能让元直如此称许的，\n究竟是何人？\f"
	+ "徐庶：此人姓诸葛，名亮，\n字孔明，号卧龙。\n庶的才学，远不及他。\f"
	+ "刘备：先生能替我请他来么？\f"
	+ "徐庶：此人只可往见，\n不可屈致。\n还请主公亲往隆中。\f"
	+ "徐庶：从荆州城往东，\n入村后再往北走，\n便是孔明的草庐。\f"
	+ "刘备：多谢元直指点。\n备这就亲自登门求教！"
)
const WARNING := (
	"徐庶：那封家书是伪造的。\n待我到了许都，才知中计。\n如今曹操又命我来劝降。\f"
	+ "刘备：元直，你我相知，\n就不必再提一个降字了。\f"
	+ "徐庶：所以庶只带来一句话。\n曹军轻骑日夜兼程，\n主公若要走，今夜便走！\f"
	+ "徐庶：今日一别，后会难期。\n孔明，主公就托付给你了。"
)


static func meeting(army) -> Array:
	var s: Dictionary = army.state
	var actions := [
		["xu_face"],
		["line", MEET],
		["ask", HORSE_QUESTION, [["line", AGREE]], [["line", REFUSE]]],
		["line", PLEDGE],
		["line", "刘备：备得先生，何幸如之！"],
		["line", ORDERS]
	]
	if 7 in s.order and army.standing(7):
		var request := "陈登：主公，新野城墙低矮，\n一旦曹兵来攻，百姓何处安身？\f陈登：今有徐先生随军，\n请容我留下督修城墙。"
		if s.advisor == 7:
			request += "\f陈登：我留在城中，\n军师一职，还请主公另择贤能。"
		actions.append(["line", request + "\f刘备：好！我与元直出城迎敌，\n新野就托付给元龙了！\f陈登：主公放心！"])
	elif s.members.has("7"):
		actions.append(["line", "刘备：传令陈登，留守新野，\n督修城墙，安顿百姓。\n元直，请随我出战。"])
	return actions + [["xu_join"], ["flag", "yiji_report"], ["line", "徐庶加入了队伍！", true]]


static func farewell(flags: Dictionary, advisor: int) -> Array:
	if flags.get("xu_recommended", false):
		return [["line", "伊籍：主公此去隆中，\n愿能请得贤才归来。"]]
	var letter := LETTER
	if advisor == ID:
		letter += "\f徐庶：我这一走，\n军中不可无人出谋划策。\n还请主公另选军师。\f刘备：元直只管安心奉母，\n军中之事，备自会安排。"
	return [
		["line", "伊籍：主公，许都送来一封家书。\n徐先生看过信，正要向您辞行。"],
		["xu_leave"],
		["xu_approach", true],
		["line", letter],
		["walk_off", HALL_DOOR],
		["cue", ""],
		["line", "徐庶辞别刘备，往许都去了。"],
		["line", "伊籍：主公，徐先生又拨马回来了！"],
		["xu_approach"],
		["line", "徐庶：主公，庶还有一事！"],
		["line", RECOMMEND],
		["walk_off", HALL_DOOR],
		["cue", ""],
		["flag", "xu_recommended"]
	]


static func envoy(flags: Dictionary) -> Array:
	var intro := (
		"军士：报！曹营来使，\n是徐元直先生！" if flags.get("xu_left", false) else ("诸葛亮：主公，来使是亮的故友\n徐庶。他为了一封家书，\n只身投奔了曹营。")
	)
	return [["line", intro], ["xu_approach"], ["line", WARNING], ["walk_off", HALL_DOOR], ["cue", ""]]


# 上前叙话时以队首的实际站位为准。优先并肩，不站在伊籍、孔明、队尾或御座上。
static func approach(story, from_party: bool) -> void:
	var host = story.host
	var people = host.people
	var walk = story.walk_scene
	var hero := Vector2i(host.pos / 16.)
	var best := 1000
	var spot := hero
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]:
		var cell: Vector2i = hero + d
		var point := Vector2(cell) * 16. + Vector2(8, 8)
		if not host.valid(point) or people.occupied(point):
			continue
		var tail: int = host.spots.find(point)
		var cost := absi(cell.x - 7) + (4 if d.y else 0)
		if tail >= 0 and host.party_member_visible(tail):
			cost += 10
		if cost < best:
			best = cost
			spot = cell
	people.finish()
	people.xu_stop = spot
	people.cue = "shan_fu"
	people.sync_story(host, story.code)
	walk.start()
	if from_party:
		# 辞行时刚从队列退出，走到队首旁；回马荐贤才从大门进来。
		if spot != hero:
			walk.move_slot(host, GUEST, walk.DIR.find_key(Vector2(spot - hero)), true)
	else:
		walk.passage(host, HALL_DOOR, true)
	story.actions.push_front(["xu_face"])


static func face_leader(story) -> void:
	var host = story.host
	var guest = host.people.by_role(ID)
	if guest:
		guest.face = (host.pos - guest.at).normalized()
		host.facing[0] = -guest.face
		host.refresh()


static func join_party(story) -> void:
	var field = story.field
	var s: Dictionary = field.s
	if s.members.has(str(ID)) or s.flags.get("xu_left", false):
		return
	# 在同一次对话中交接。此前陈登仍可施计，交接后留守至新野建成。
	var row: Array = s.order.duplicate()
	s.flags.xu_post = true
	story.roster.join(ID)
	if 7 in row:
		# 一次换位，避免五人队被短暂当成四人队。军师只随本人，不随位置。
		row[row.find(7)] = ID
		story.roster.arrange(row, false)
	field.update_walk()


static func leave_party(story) -> void:
	var field = story.field
	var s: Dictionary = field.s
	if ID in s.order:
		s.flags.xinye_slot = s.order.find(ID)
	if s.members.has(str(ID)):
		story.roster.return_guest(ID)
	s.flags.erase("xu_post")
	s.flags.xu_left = true
	field.update_walk()
