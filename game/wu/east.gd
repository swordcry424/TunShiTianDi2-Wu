extends "res://game/wu/east_council.gd"
## 共用战斗、柜台及对话框。
const State = preload("res://game/wu/east_state.gd")
const Residents = preload("res://game/wu/east_residents.gd")
const Lines = preload("res://data/story/east_lines.json")
var lines: Dictionary = Lines.data
var s: Dictionary:
	get: return ui.field.s
var p: Dictionary:
	get: return s.flags.east
var at: String:
	get: return State.stage(s)
var army:
	get: return ui.field.army
var roster:
	get: return ui.campaign.roster
var code: String:
	get: return ui.campaign.code

func goal() -> String:
	if at and (p.has("council") or hall_pending()):
		return "往殿前走"
	if at == "meet" and "xiangyang" in p.won:
		return "进襄阳大殿分兵"
	if at == "raid" and boat.riding:
		return "沿江东进"
	if at == "raft" and "n13" in p.won:
		return "江夏城南登船破水寨"
	if at == "counties" and p.taken.size() == State.COUNTIES.size():
		return "进城找军士回师新野"
	if at == "camp" and p.water:
		return "回夷陵城下入夜"
	return State.GOALS.get(at, "")

func say(key: String, next := Callable()):
	wu.speak(lines[key], next)

func move(site: String, cell: Vector2i, back := Vector2i.ZERO):
	host.history.clear()
	if back != Vector2i.ZERO:
		host.history.append([host.by_code["00"], wu.center(back), Vector2.DOWN])
	host.open_map(host.by_code[site], true)
	host.pos = wu.center(cell)
	host.place_party(Vector2.UP)
	host.refresh()

func refresh():
	ui.field.update_walk()
	host.people.reset(host, host.maps[host.index])
	host.refresh()

func hall_pending() -> bool:
	match code:
		"9A": return at == "court"
		"96": return parent()=="80" and at in ["capital","alarm"]
		"34": return at == "meet" and "xiangyang" in p.won
		"5B": return at == "strategy"
		"50": return at in ["split","dock"]
		"3A": return at == "palace" and "n18" not in p.won
	return false

# 转到另一军的视角时也从门内起步。待议之事入档，读档后由玩家继续走。
func council(key: String, site: String, city: String, door: Vector2i, world: Vector2i):
	p.council = key
	var start := Vector2i(23 if site == "34" else 7,12 if site == "3F" else 27)
	ui.campaign.transfer_party([site,start,city,door,world])
	host.place_party(Vector2.UP)
	host.refresh()

func hall_step() -> bool:
	if not p.has("council") and not hall_pending():
		return false
	var middle := 23 if code in ["34","50"] else 7
	if pos.y > (9 if code == "3F" else 10) or absi(pos.x-middle)>2:
		return false
	var key: String = p.get("council",at)
	p.erase("council")
	host.facing[0] = Vector2.UP
	if key in PRESIDING:
		preside(PRESIDING[key],military_council.bind(key))
		return true
	match key:
		"capital":
			p.stage = "office"
			ui.field.show_walkers([8])
			wu.speak(lines.audience.slice(0,1), welcome)
		"alarm":
			ui.field.show_walkers([8])
			wu.speak(lines.alarm.slice(0,2), urgent)
		"palace": challenge("n18")
		"home":
			ui.field.show_walkers([8])
			wu.speak(lines.home.slice(0,1),reunion)
		_: return false
	return true

func military_council(key: String):
	match key:
		"court": report(lines.report,zhang_arrives)
		"mai_in": summon(475,13,-1,2,summon.bind(476,7,1,2,mai_meeting))
		"refuse": summon(476,7,-1,2,summon.bind(478,9,1,2,report.bind(lines.refuse.slice(0,2),receive_guest)))
		"night": summon(476,7,0,2,night_orders)
		"relief_in": summon(477,5,1,2,summon.bind(476,171,0,4,say.bind("rescue",dismiss_relief)))
		"reunion": summon(476,2,0,3,say.bind("reunion",exit_actor.bind(476,adjourn.bind(refresh))))
		"meet": summon(476,171,1,2,report.bind(lines.guard,exit_actor.bind(476,adjourn.bind(guard))))
		"strategy": summon(476,2,0,3,say.bind("strategy",decide_route))
		"assemble": summon(476,2,-1,3,summon.bind(477,171,1,3,say.bind("assemble",dismiss_relief)))
		"dock": summon(476,2,-1,2,report.bind(lines.dock + lines.raft,exit_actor.bind(476,adjourn.bind(ready_fleet))))
		"defense": report(lines.defense.slice(0,5),report.bind(lines.defense.slice(5),adjourn.bind(refresh)), "探马")
		"split": summon(476,2,0,3,say.bind("split",exit_actor.bind(476,adjourn.bind(split))))

func dismiss_relief():
	exit_actor(476,exit_actor.bind(477,adjourn.bind(refresh)))

func night_orders():
	wu.speak(lines.night.slice(0,5),func():
		summon(475,12,-2,3,summon.bind(477,13,2,3,func():
			wu.speak(lines.night.slice(5,8),summon.bind(478,9,0,4,
				wu.speak.bind(lines.night.slice(8),scene_change.bind(forest))))
		))
	)

func zhang_arrives():
	var known: bool = s.members.has("171")
	roster.join(171)
	army.member(171).erase("surrendered")
	summon(476,171,-1,3,func():
		var greeting: Array = lines.known if known else lines.new
		wu.speak(greeting + lines.edict.slice(0,2),edict)
	)

func edict():
	p.stage = "edict"
	summon(479,"传令兵",2,3,wu.speak.bind(lines.edict.slice(2),exit_actor.bind(476,adjourn.bind(refresh))))

func muster(row: Dictionary):
	var letters := false
	for id in roster.Rules.Rift.LETTERS:
		if s.members.has(str(id)) and s.flags.get("rift_join_%d" % id, false):
			letters = true
			break
	if letters:
		say("office", reform.bind(row, true))
	else:
		reform(row, false)

func reform(row: Dictionary, letters: bool):
	if at != "office":
		return
	p.stage = "alarm"
	for id in roster.Rules.Rift.LETTERS:
		if not s.members.has(str(id)) or (id != 171 and not s.flags.get("rift_join_%d" % id, false)):
			continue
		if id in s.order:
			roster.transfer(id, false)
		else:
			roster._return_gear(id)
		army.member(id).east_growth = true
		army.replenish(id)
	roster.sync_story()
	ui.field.update_walk()
	wu.speak(lines.muster + (lines.notice if letters else []), ui.field.service.bind(row))

func parent() -> String:
	return "" if host.history.is_empty() else host.maps[host.history.back()[0]].code

func arrived(travel: bool) -> bool:
	if not travel:
		return landed()
	if code == "3F" and at == "mai" and not p.has("council"):
		p.council = "refuse"
	return false

func welcome():
	step_forward(475,Vector2i(7,8),func():
		wu.speak(lines.audience.slice(1,5),func():
			enter(476,171,Vector2i(9,9),wu.speak.bind(lines.audience.slice(5),receive_swords))
		)
	)

func receive_swords():
	army.grant_twin_swords()
	say("honours",dismiss_audience)

func dismiss_audience():
	exit_actor(476,step_forward.bind(475,Vector2i(7,5),refresh))

func urgent():
	host.bgm.stop()
	enter(476,"急使",Vector2i(9,9),wu.speak.bind(lines.alarm.slice(2,9),alarm))

func alarm():
	step_forward(475,Vector2i(7,8),wu.speak.bind(lines.alarm.slice(9,13),vanguard))

func vanguard():
	exit_actor(476,enter.bind(477,171,Vector2i(6,9),func():
		wu.speak(lines.alarm.slice(13,14),func():
			enter(478,5,Vector2i(8,9),wu.speak.bind(lines.alarm.slice(14,16),join_vanguard))
		)
	))

func join_vanguard():
	p.stage = "depart"
	s.flags.chapter_six = ui.campaign.Six.Step.COMPLETE
	for id in [171,5]:
		roster.join(id)
	# 与读档共用固定随军规则。已在队的保留装备，满队优先保留军师。
	roster.sync_story()
	wu.speak(lines.alarm.slice(16),func():
		exit_actor(477,exit_actor.bind(478,step_forward.bind(475,Vector2i(7,5),chapter_break)))
	)

func chapter_break():
	refresh()
	host.bgm.return_to_map()
	ui.campaign.run([["title_east","第六章　完"]])

func depart():
	p.main = snapshot()
	release_equipment()
	for id in State.JING + [5,8,171]:
		roster.join(id)
	p.stage = "fan"
	switch(State.JING, 7)
	for id in s.order:
		army.replenish(id)
	ui.campaign.transfer_party(["5B",Vector2i(7,10),"44",Vector2i(6,9),Vector2i(241,230)])
	host.walk_count = 0
	officer(CHAIR,seat(),2)
	host.refresh()
	wu.speak([["旁白","第七章　平定江东"]],fan_open)
	ui.black.show()

func fan_open():
	summon(475,13,-1,2,summon.bind(476,7,1,2,func():
		wu.speak(lines.fan.slice(0,7),report.bind(lines.fan.slice(7,13),fan_orders,"探马"))
	))

func fan_orders():
	wu.speak(lines.fan.slice(13,15),summon.bind(478,9,0,4,func():
		wu.speak(lines.fan.slice(15),scene_change.bind(fan_ready))
	))

func fan_ready():
	ui.field.update_walk()
	move("44", Vector2i(15,28), Vector2i(241,230))

func snapshot() -> Dictionary:
	return {"order":s.order.duplicate(),"advisor":s.advisor,"form":s.form}

# 长安出兵、麦城交接、切入和切出张辽守襄阳时只卸穿戴，随身药品留给原队。队列快照不保存装备。
func release_equipment():
	for id in s.order:
		army.equip_set(id, false)

# 切换阵容本身不动行装，合兵时另处理落选者。
func switch(ids: Array, advisor := 0, form := 0, demobilize := false):
	var active_ids: Array = s.order + p.get("main",{}).get("order",[]) + p.get("guan",{}).get("order",[])
	var pool: Array = s.order + s.reserve
	s.order = []
	for id in ids:
		if id in pool and s.order.size() < 7:
			s.order.append(id)
			pool.erase(id)
	s.reserve = pool
	if demobilize:
		# 合兵后落选的将领回编成所，两个镜头仍在切换时不动行装。
		for id in pool:
			if id in active_ids:
				roster._return_gear(id)
	s.erase("march_slots")
	s.advisor = advisor if advisor in s.order and army.standing(advisor) else 0
	s.form = form
	if army.active().is_empty():
		army.replenish(s.order[0])
	ui.field.update_walk()

func resident_look(slot: int) -> Dictionary:
	var look := Residents.costume(slot, at)
	if not look:
		return {}
	var model: Dictionary = host.people.cast[look.model]
	return {"id":model.id, "name":look.name, "sheet":model.sheet, "resting":false}

const COACH := 479
const COACH_CELL := Vector2i(303,219)


func place_coach():
	if State.training(s, State.DOCK, {}).is_empty():
		return
	# 牛渚报捷时队伍还在船上，教头始终使用陆地军士造型。
	soldier(COACH, COACH_CELL, "随军教头", true).face = Vector2.RIGHT


func coach_service() -> bool:
	var offer := State.training(s, State.DOCK, {})
	if boat.riding or offer.is_empty():
		return false
	ui.field.start()
	ui.field.location = offer
	ui.field.training.begin(ui.field, true)
	return true


func populate(site: String):
	cast.prepare()
	if site in ["00","01"]:
		host.people.clear_residents()
		wu.voyage.restore_mooring()
		place_coach()
		if at == "camp":
			if not p.water:
				soldier(218,CANAL,"老卒")
			soldier(353,Vector2i(189,262),"值营军士")
		elif at == "fire":
			wu.town.person(ZHU_RAN,CANAL,"朱然").face = Vector2.LEFT
		if at in DECK:
			var old_crossing: bool = at in ["raft","lock"] and "n13" not in p.won
			boat.moored = wu.center(FAN if old_crossing else (JIANYE if at == "palace" else XIA))
	elif has_guide(site):
		soldier(SOLDIER,GUIDES[site],"军士").face = Vector2.DOWN
	elif site in wu.residents.FORMER_HALLS or site in ["9A","3F","34","35","3A","69","05"]:
		host.people.clear_residents()
		if site == "9A" and at == "edict":
			soldier(479, Vector2i(9,8), "传令兵")
		if site == "96" and parent() == "80":
			officer(475,Vector2i(7,5),1)
		if site == "3A" and at == "palace":
			wu.town.person(475,Vector2i(7,5),"孙坚").face = Vector2.DOWN
			wu.town.person(476,Vector2i(6,7),"孙策").face = Vector2.RIGHT
			wu.town.person(477,Vector2i(7,8),"孙权").face = Vector2.UP
			wu.town.person(478,Vector2i(9,7),"周瑜").face = Vector2.LEFT
			wu.town.person(479,Vector2i(5,7),"太史慈").face = Vector2.RIGHT
	elif site == "8E":
		# 旧渡航书事件的替身使用刘璋造型，平魏后已经退场。
		wu.town.remove(431)
	elif site in ["3B","3C"] and (s.members.has("7") or at == "mai"):
		wu.town.remove(242 if site=="3B" else 250)
		if site=="3B" and at=="mai":
			soldier(242,Vector2i(15,27),"城门军士").face = Vector2.UP
	elif site == "R53-14":
		# 宛城的道具店是单独的房间，不随通用柜台生成店员。
		var counter: Array = wu.residents.SERVICES[site]
		if not host.people.by_slot(counter[0]):
			host.people.spawn(host, counter[0], wu.center(counter[1]), {"wander":false})
	elif site in ["S41-2","S41-4","S41-6","S41-10","V08-12-41","R50-30"]:
		for id in host.people.book.rooms[site]:
			var n := int(id)
			if not host.people.by_slot(n):
				host.people.spawn(host, n, host.people.home_point(host.people.cast[n]))

func talk(slot: int) -> bool:
	if slot < 0:
		return false
	var actor = host.people.by_slot(slot)
	if not actor:
		return false
	if slot == SOLDIER and has_guide(code):
		if at == "ships":
			say("ships",scene_change.bind(enter_fan_hall,hall_step))
		else:
			var question := "回师新野？余下郡兵将增援建业。" if p.taken.size() < State.COUNTIES.size() else "回师新野？"
			wu.ask(question,to_xinye)
		return true
	if code in ["00","01"] and slot == COACH and at == "gate":
		return coach_service()
	if code in ["00","01"] and slot == ZHU_RAN and at == "fire":
		say("n5",enter_battle.bind("n5"))
		return true
	var row: Dictionary = actor.data
	if ui.campaign.Rift.offer(ui.campaign,int(row.id)):
		return true
	if code in ["00","01"] and at == "camp":
		if slot == 218:
			divert()
		else:
			nightfall()
		return true
	if hall_pending():
		return hall_step()
	elif code == "9A" and at == "edict" and slot == 479:
		wu.ask("班师长安？", func():
			p.stage = "capital"
			say("west", scene_change.bind(move.bind("80",Vector2i(23,39),Vector2i(225,91)))))
	elif code == "96" and parent() == "80" and at == "depart":
		wu.ask("出兵救援荆州？", depart)
	elif row.counter:
		var service := int(row.lines[0])
		if service == 0x56 and parent() == "80" and at == "office":
			muster(row)
		elif service in [0x56,0x98] and at in ["fan","fan_battle","mai","forest"]:
			wu.quote("军士｜军情紧急，暂不受理。")
		else:
			ui.field.service(row)
	else:
		var words := Residents.line(slot, s.flags)
		if words.is_empty():
			return false
		wu.speak([words])
	return true

# 军士在城门内侧，留出一列通道。中途回师无需穿洞折返。
const GUIDES := {"44":Vector2i(15,26),"43":Vector2i(11,26),"46":Vector2i(14,26),
	"47":Vector2i(13,42),"45":Vector2i(7,26)}

func has_guide(site: String) -> bool:
	return (site == "44" and at in ["ships","counties"]) or (
		at == "counties" and site in GATES and GATES[site] in p.taken)

const FAN := Vector2i(241,225)
const XIA := Vector2i(245,210)
const JIANYE := Vector2i(304,217)
const Ferry = preload("res://game/world/ferry.gd")
const FORD := Ferry.XIANGYANG
const CROSSING := ["yiling","camp","fire","relief","nan","retake","ships","strategy","counties","done"]
const PORTS := [FAN,XIA,JIANYE,Vector2i(225,94)]
const ZHU_RAN := 478
const CANAL := Vector2i(197,259)
const GATES := {"43":"ling","46":"gui","47":"wu","45":"sha"}
const STOPS := {"41":"n6","42":"n7","44":"n8","38":"n12","1C":"n13","37":"n17"}
const DECK := ["raft","lock","xia","split","jing","raid","water","niu","gate","palace"]
var pos: Vector2i:
	get: return Vector2i(host.pos / 16.)
var boat:
	get: return ui.campaign.ferry.canal

func enter_battle(key: String):
	if key in p.won:
		return
	wu.wave = key
	wu.encounter()

func challenge(key: String):
	if key in p.won:
		return
	if p.get("briefed","") == key or not lines.has(key):
		enter_battle(key)
		return
	p.briefed = key
	if key == "n17":
		report(lines.n17.slice(0,2),wu.speak.bind(lines.n17.slice(2),enter_battle.bind(key)))
	elif key == "n14":
		wu.speak(lines.n14.slice(0,2),report.bind(lines.n14.slice(2),enter_battle.bind(key)))
	else:
		say(key, enter_battle.bind(key))

func cap_party():
	for id in s.order:
		if army.member(id).hp > army.maximum(id):
			army.replenish(id)

func before(cell: Vector2i, direction: Vector2, link: Array) -> bool:
	var target: String = link[2] if link else ""
	if p.has("council") and (link or host.tile_flag(cell) in [-1,9]):
		if host.first_contact(direction):
			wu.quote("旁白｜往殿前走。")
		return true
	if code == "3B" and at == "mai" and not link and host.tile_flag(cell) in [-1,9]:
		if host.first_contact(direction):
			wu.speak([lines.mai_town.back()])
		return true
	if code == "69" and at == "forest" and (link or host.tile_flag(cell) in [-1,9]):
		return true
	if code == "05" and target == "00" and link[4] == 163:
		if at in ["rescue","feint","south"]:
			bowang_exit()
			return true
	if code not in ["00","01"]:
		return false
	if boat.riding or host.tile_flag(cell) == 10:
		return sail(cell,direction)
	if at == "sortie" and cell.x < 203 and cell.y >= 160:
		challenge("n9")
		return true
	if at == "ford" and cell == FORD:
		challenge("n10")
		return true
	if target == "39" and "xiangyang" not in p.won:
		if at == "meet":
			challenge("xiangyang")
			return true
		# 旧档若已分兵，仍可自由进出。会师前不能绕道提前进城。
		if at in State.SIX or at in ["fan","fan_battle","mai","rescue","feint","south","forest"]:
			if host.first_contact(direction):
				wu.quote("军士｜" + goal())
			return true
	if target == "42" and at in ["fan","fan_battle"]:
		p.stage = "fan_battle"
		cap_party()
		challenge("n1")
		return true
	if target == "41" and at == "camp":
		nightfall()
		return true
	if target in GATES and GATES[target] not in p.taken:
		if at == "counties":
			challenge(GATES[target])
			return true
		return at != "done"
	if target == "51" and at not in ["counties","done"]:
		return true
	var battle: String = {"yiling":"n4","relief":"n6","nan":"n7","retake":"n8","southbound":"n13","march_xia":"n12","xia":"n12","jing":"n13","gate":"n17"}.get(at,"")
	if target in STOPS and STOPS[target] not in p.won:
		if target == "44" and at in ["fan","fan_battle"]:
			return false
		if target == "41" and battle == "n4":
			challenge("n4")
		elif target == "37" and battle == "n17":
			gate()
		elif STOPS[target] == battle:
			challenge(battle)
		elif host.first_contact(direction):
			wu.quote("军士｜" + goal())
		return true
	return false

func bowang_exit():
	match at:
		"rescue":
			p.stage = "feint"
			wu.speak(lines.feint.slice(0,4),report.bind(lines.feint.slice(4)))
		"feint":
			challenge("n2")
		"south":
			report(lines.letter,scene_change.bind(return_mai),230)

# 固定渡船两岸都能召回。按队伍所在岸显示，旧档不依赖第五章留下的渡船标记。
func waiting_boat(tilted: bool) -> Vector2:
	# 孟津不设船。
	var moored: Vector2 = boat.moored if at in DECK or at == "done" else Vector2.ZERO
	if moored == wu.center(wu.voyage.HARBORS["洛阳孟津"]):
		moored = Vector2.ZERO
	if at in ["ships","strategy","counties"] and not host.island_view:
		moored = wu.center(FAN) + (Vector2.UP * 12. if tilted else Vector2.ZERO)
	if at in CROSSING and not host.island_view:
		var ferry = ui.campaign.ferry
		var shore := FORD if pos.distance_squared_to(FORD) <= pos.distance_squared_to(Ferry.FAN) else Ferry.FAN
		var outward: Vector2 = ferry.outward[shore]
		var point: Vector2 = wu.center(shore + Vector2i(outward))
		if moored == Vector2.ZERO or host.pos.distance_squared_to(point) < host.pos.distance_squared_to(moored):
			# 斜视时相邻两格投影会重叠，停船向水面让开队伍。登船仍按原水格。
			return point + outward * 12. if tilted else point
	return moored

func sail(cell: Vector2i, direction: Vector2) -> bool:
	if at in CROSSING and not boat.riding:
		var ferry = ui.campaign.ferry
		if pos in [FORD,Ferry.FAN] and direction == ferry.outward.get(pos,Vector2.ZERO):
			ferry.sail(host,14 if pos == FORD else 15)
			ui.change(ui.Mode.SAIL)
			return true
	if at == "done":
		return wu.voyage.steer(direction)
	if boat.riding and at == "lock" and pos.distance_squared_to(Vector2i(245,213)) <= 9 and cell.distance_squared_to(Vector2i(245,213)) > 9:
		if host.first_contact(direction):
			wu.quote("旁白｜按确定放木排。")
		return true
	if at not in DECK:
		return true
	var port := pos if boat.riding else cell
	if not boat.riding or host.tile_flag(cell) != 10:
		if port not in PORTS or (port == JIANYE and not "n16" in p.won):
			return true
		if "n11" not in p.won and port != (XIA if "n13" in p.won else FAN):
			return true
	if boat.riding:
		var blocked: bool = cell.x > 256 and cell.y > 180 and not ("n13" in p.won and "n11" in p.won)
		if blocked or cell in wu.voyage.STRAITS:
			return true
	return wu.voyage.steer(direction)

func inspect() -> bool:
	if ui.campaign.Rift.offer(ui.campaign,-1):
		return true
	if code not in ["00","01"]:
		return false
	var cell := pos + Vector2i(host.facing[0])
	if cell == FAN and not boat.riding and at in ["ships","strategy","counties"]:
		wu.quote("军士｜这里是樊城渡。弟兄们进城迎接君侯去了。" if at == "ships" else "军士｜船都备好了，只等君侯一声令下！")
		return true
	if at == "gate" and cell == COACH_CELL and host.people.by_slot(COACH):
		return coach_service()
	if at == "lock" and boat.riding and pos.distance_squared_to(Vector2i(245,213)) <= 9:
		challenge("n11")
		return true
	if at == "camp" and cell == CANAL and not p.water:
		divert()
		return true
	if at == "camp" and cell == Vector2i(189,262):
		nightfall()
		return true
	if at == "done" and not boat.riding and host.tile_flag(cell)==10:
		return wu.voyage.action()
	if cell in PORTS and not boat.riding:
		if not sail(cell,host.facing[0]):
			return wu.voyage.action()
		return true
	return false

func landed() -> bool:
	if hall_step():
		return true
	if code == "05":
		if (at == "rescue" and pos.x <= 32) or (at == "feint" and pos.y >= 31):
			bowang_exit()
			return true
	if code == "69" and at == "forest":
		p.steps += 1
		if p.steps >= 30:
			challenge("n3")
			return true
	if code not in ["00","01"]:
		return false
	if boat.riding:
		if at == "raft" and pos.distance_squared_to(Vector2i(245,213)) <= 9:
			p.stage = "lock"
			say("lock",wu.quote.bind("旁白｜按确定放木排。"))
		elif at == "raid" and pos.x >= 263 and pos.y >= 190:
			p.ship = [pos.x,pos.y]
			scene_change(move.bind("0E",Vector2i(7,9)),challenge.bind("n14"))
		elif at == "water" and pos.x >= 281 and pos.y >= 190:
			challenge("n15")
		elif at == "niu" and pos.x >= 301 and pos.y >= 190:
			challenge("n16")
		else:
			return false
		return true
	return false

func retreat_mai():
	p.stage = "mai"
	cap_party()
	council("mai_in","3F","3B",Vector2i(14,9),Vector2i(233,140))

func mai_meeting():
	wu.speak(lines.mai.slice(0,3),func():
		summon(477,230,-1,4,func():
			wu.speak(lines.mai.slice(3,4),func():
				summon(478,9,1,4,wu.speak.bind(lines.mai.slice(4,6),messenger))
			)
		)
	)

func messenger():
	roster.transfer(230,false)
	exit_actor(477,exit_actor.bind(478,wu.speak.bind(lines.mai.slice(6),func():
		exit_actor(475,exit_actor.bind(476,adjourn.bind(refresh)))
	)))

func receive_guest():
	summon(475,232,0,4,func():
		wu.speak(lines.refuse.slice(2,16),exit_actor.bind(475,func():
			wu.speak(lines.refuse.slice(16),scene_change.bind(rescue))
		))
	)

func rescue():
	p.guan = snapshot()
	release_equipment()
	p.stage = "rescue"
	switch([8,171,5]+p.main.order,p.main.advisor,p.main.form)
	council("relief_in","92","3C",Vector2i(23,11),Vector2i(233,140))

func return_mai():
	# 援军最终名单确定后，原北伐队被挤到编成所的将领才交还行装。
	for id in p.main.order:
		if id in s.reserve:
			roster._return_gear(id)
	p.main = snapshot()
	release_equipment()
	p.stage = "mai"
	switch(p.guan.order,p.guan.advisor,p.guan.form)
	council("night","3F","3B",Vector2i(14,9),Vector2i(233,140))

func forest():
	p.stage = "forest"
	for id in [12,13]:
		roster.transfer(id,false)
	# 麦城的留队者沿用玩家排定的先后，不随剧情重排。
	switch(s.order.duplicate(),s.advisor)
	move("69",Vector2i(1,5))

func reunite():
	p.stage = "meet"
	switch([8,2,171]+p.main.order,p.main.advisor,p.main.form,true)
	for id in State.JING:
		army.replenish(id)
	p.erase("guan")
	p.erase("main")
	council("reunion","92","3C",Vector2i(23,11),Vector2i(233,140))

func restore_xiangyang():
	# 旧版会师后可以直接进城。只把尚未分兵的城内队伍放回东门外，不补发战果。
	if at != "meet" or "xiangyang" in p.won:
		return
	if code in ["39","34"] or host.history.any(func(row): return host.maps[row[0]].code=="39"):
		move("00",Vector2i(204,168))
		host.place_party(Vector2.LEFT)
		host.refresh()

func guard():
	p.stage = "yiling"
	roster.transfer(171,false)
	switch(s.order.duplicate(),s.advisor,s.form)
	refresh()

func divert():
	if at == "camp" and not p.water:
		p.water = true
		wu.town.remove(218)
		say("canal")

func nightfall():
	wu.ask("入夜？", func():
		p.stage = "fire"
		p.camp = [pos.x,pos.y]
		scene_change(move.bind("0E",Vector2i(7,9)),say.bind("camp",func():
			scene_change(move.bind("00",Vector2i(p.camp[0],p.camp[1])),report.bind(lines.flames))
		)))

func enter_fan_hall():
	p.stage = "strategy"
	ui.campaign.transfer_party(["5B",Vector2i(7,10),"44",Vector2i(6,9),Vector2i(241,230)])
	host.place_party(Vector2.UP)

func decide_route():
	var field = ui.field
	field.story_question("大军如何进兵？",func(choice):
		if choice == 0:
			say("southern",exit_actor.bind(476,adjourn.bind(open_counties)))
		else:
			say("direct",to_xinye)
	)
	field.current.rows = ["先平四郡","直取建业"]
	field.current.extra.choice_width = 227.
	# 返回只散议，可再走到殿前商议，避免按返回误选直取建业。
	field.current.extra.cancel = func():
		field.close()
		exit_actor(476,adjourn.bind(refresh))

func open_counties():
	p.stage = "counties"
	refresh()

func to_xinye():
	scene_change(move.bind("3C",Vector2i(24,43),Vector2i(233,140)),
		report.bind(lines.xinye,scene_change.bind(sortie)))

func sortie():
	p.main = snapshot()
	release_equipment()
	p.stage = "sortie"
	switch([171] + s.order,s.advisor,s.form)
	army.replenish(171)
	council("defense","34","39",Vector2i(8,20),Vector2i(203,168))

func assemble():
	release_equipment()
	p.stage = "southbound"
	switch(p.main.order,p.main.advisor,p.main.form,true)
	p.erase("main")
	council("assemble","92","3C",Vector2i(23,11),Vector2i(233,140))

func ready_fleet():
	p.stage = "raft"
	refresh()

func split():
	p.main = snapshot()
	p.stage = "jing"
	var detachment: Array = s.order.filter(func(id):return id != 8)
	if 2 not in detachment:
		detachment.push_front(2)
	switch(detachment,0,s.form)
	refresh()

func return_xia():
	p.stage = "raid"
	switch(p.main.order,p.main.advisor,p.main.form,true)
	p.erase("main")
	scene_change(func():
		move("00",XIA+Vector2i.UP)
		ui.field.show_walkers([8])
	,report.bind(lines.win13,ui.field.update_walk,171))

func resume_ship():
	move("00",Vector2i(p.ship[0],p.ship[1]))
	boat.restore(host,[])
	host.refresh()

func mid_chain() -> bool:
	return at == "gate" and p.has("queue") and p.queue[0] in p.won

func gate():
	if not p.has("queue"):
		wu.town.remove(COACH)
		p.queue = State.gate_queue(p.taken)
		if p.queue.size() > 1:
			report(lines.reinforcements,gate)
			return
	for key in p.queue:
		if key not in p.won:
			challenge(key)
			return

func finish(key: String):
	var fight = ui.field.fight
	if fight.ended != "win":
		if fight.ended == "lose":
			for id in s.order:
				army.replenish(id)
			s.spent = 0
		if key == "n14":
			resume_ship()
		if key == "n18":
			move("37",Vector2i(24,43),Vector2i(311,228))
		if key == "n3":
			p.steps = 28
		refresh()
		return
	if key in p.won:
		return
	p.won.append(key)
	for u in fight.sides[1]:
		if u.has("wu_id"):
			if u.wu_id not in p.seen:
				p.seen.append(u.wu_id)
			if key == "n18":
				p["palace_"+u.wu_id] = true
	match key:
		"n1": say("win1",scene_change.bind(retreat_mai))
		"n2":
			p.stage = "south"
			say("win2")
		"n3":
			var rows: Array = lines.win3.duplicate()
			if fight.round_no < 3:
				rows = lines.help + rows
			wu.speak(rows,scene_change.bind(reunite))
		"xiangyang": say("win_xiangyang")
		"n4":
			p.stage = "camp"
			refresh()
			wu.speak(lines.win4.slice(0,3),report.bind(lines.win4.slice(3)))
		"n5":
			p.stage = "relief"
			wu.town.remove(ZHU_RAN)
			say("win5")
		"n6":
			p.stage = "nan"
			scene_change(move.bind("41",Vector2i(9,28),Vector2i(189,262)),
				report.bind(lines.win6 + (lines.wet if p.water else lines.dry)))
		"n7":
			p.stage = "retake"
			say("win7")
		"n8":
			p.stage = "ships"
			host.refresh()
		"n9":
			p.stage = "ford"
			say("win9")
		"n10": wu.speak(lines.win10.slice(0,1),report.bind(lines.win10.slice(1),scene_change.bind(assemble)))
		"n11":
			if "n13" in p.won:
				p.stage = "raid"
				say("win13")
			else:
				p.stage = "xia"
		"n12": p.stage = "dock" if "n13" in p.won else "split"
		"n13":
			# 已在旧版江夏分兵的存档仍按旧线合兵，不补战、不补发奖励。
			if at == "jing":
				return_xia()
			else:
				p.stage = "march_xia"
				say("jing_won")
		"n14":
			p.stage = "water"
			say("win14",scene_change.bind(resume_ship))
		"n15":
			p.stage = "niu"
			wu.speak(lines.win15.slice(0,3),report.bind(lines.win15.slice(3),Callable(),"探马"))
		"n16":
			p.stage = "gate"
			place_coach()
		"n17":
			p.stage = "palace"
			scene_change(move.bind("37",Vector2i(24,43),Vector2i(311,228)),say.bind("win17"))
		"n18": wu.speak(lines.reject.slice(0,2),surrender)
		_:
			if at == "counties":
				p.taken.append(key)
				if p.taken.size() == State.COUNTIES.size():
					report(lines.recall,to_xinye)
			else:
				gate()

func surrender():
	step_forward(477,Vector2i(7,9),func():
		host.people.by_slot(477).face = Vector2.DOWN
		wu.speak(lines.reject.slice(2,6),arrest)
	)

func arrest():
	enter(469,"军士",Vector2i(6,9),enter.bind(471,"军士",Vector2i(8,9),
		wu.speak.bind(lines.reject.slice(6),scene_change.bind(home))))

func home():
	council("home","96","80",Vector2i(22,7),Vector2i(225,91))

func reunion():
	enter(476,2,Vector2i(8,8),func():
		step_forward(475,Vector2i(7,8),func():
			p.stage = "done"
			s.flags.end_done = true
			wu.speak(lines.home.slice(1),ui.ending.start)
		)
	)
