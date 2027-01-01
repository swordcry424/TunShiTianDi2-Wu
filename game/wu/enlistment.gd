extends "res://game/wu/wu_stages.gd".Part
## 战后按原战位逐人询问。只接受本次胜利的旧将，不借用主线入队事件和初始装备。
const Old = preload("res://game/wu/returning_generals.gd")
enum Response { REFUSE, FREE, GOLD }
var waiting := []
var army:
	get:
		return ui.field.army


static func response(value: int, seal_roll := -1) -> int:
	# 一代 $A443：3/16 拒降、3/16 无偿，其余索金。索马的四份改成索金。
	# 玉玺仍只免去 12/25 的要求，不改变拒降率。
	if (value & 15) < 3:
		return Response.REFUSE
	if (value & 15) < 6 or (seal_roll >= 0 and seal_roll < 12):
		return Response.FREE
	return Response.GOLD


static func price(raw: Dictionary, chapter: int) -> int:
	return 10 * chapter * chapter * maxi(raw.strength, raw.iq)


func after_battle(fight):
	if (
		not wu.recruiting or fight.fixed != fight.RANDOM_ENCOUNTER or fight.ended != "win"
		or not fight.done or not fight.live(1).is_empty() or not fight.patrol_area.has("old_battle")
		or fight.patrol_area.get("offered", false)
	):
		return
	fight.patrol_area.offered = true
	waiting.clear()
	for unit in fight.sides[1]:
		if unit.has("former_chapter") and unit.hp == 0:
			waiting.append([unit.id, unit.former_chapter])
	_next()


func _next():
	while not waiting.is_empty():
		var offer: Array = waiting.pop_front()
		var id: int = offer[0]
		if Old.serving(army, id):
			continue
		wu.ask("擒获%s，招降吗？" % army.who(id), _ask.bind(id, offer[1]), _next)
		return


func _ask(id: int, chapter: int):
	var roll: int = army.rng.randi()
	var favor := -1
	if (roll & 15) >= 6 and army.has_imperial_seal():
		favor = army.rng.randi_range(0, 24)
	match response(roll, favor):
		Response.REFUSE:
			wu.speak([[army.who(id), "败军之将，宁死不降！", id]], _next)
		Response.FREE:
			_accept(id, 0)
		Response.GOLD:
			var cost := price(army.officer(id), chapter)
			var question := "%s索金%d。\n现有%d金，答应吗？" % [army.who(id), cost, army.state.gold]
			wu.ask(question, _accept.bind(id, cost), _next)


func _accept(id: int, cost: int):
	var s: Dictionary = army.state
	if not wu.recruiting or Old.serving(army, id):
		_next()
		return
	if s.gold < cost:
		wu.quote("旁白｜金钱不足，%s离去了。" % army.who(id), _next)
		return
	var reserve: bool = s.order.size() >= army.Deployment.limit(s)
	if reserve and s.reserve.size() >= army.Deployment.office.capacity:
		wu.quote("旁白｜编成所已满，无法再收留武将。", _next)
		return
	var key := str(id)
	var member := {"hp": 1, "wear": [], "bag": [], "surrendered": true}
	s.members[key] = member
	member.hp = army.maximum(id)
	if reserve:
		s.reserve.append(id)
		member.waiting_bare = true
	else:
		s.order.append(id)
	s.gold -= cost
	army.collection_changed.emit([])
	ui.field.update_walk()
	host.refresh()
	host.bgm.celebrate()
	var result := "%s已到编成所待命。" if reserve else "%s加入了队伍。"
	wu.speak([[army.who(id), "愿为将军效力！", id], ["旁白", result % army.who(id)]], _next)
