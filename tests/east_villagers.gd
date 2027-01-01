extends "res://tests/east.gd"
const Residents = preload("res://game/wu/east_residents.gd")
const Text = preload("res://game/story/field_dialogue.gd")
var visited := {}
var seen := {}
var talks := 0

func survey(site: String):
	e.move(site, Vector2i(4,4))
	var bodies := {}
	for actor in h.people.active.duplicate():
		if actor.data.counter or (actor.id==e.SOLDIER and e.has_guide(site)):
			continue
		var id: int = actor.id
		var tag := "%s/%s/%d" % [e.at,site,id]
		var words := Residents.line(id, s.flags)
		check(not words.is_empty(), tag+" 缺对白 "+actor.data.name)
		if words.is_empty():
			continue
		check(words[1] not in bodies,tag+" 同地重复")
		bodies[words[1]] = true
		var sheet := int(actor.data.sheet)
		match words[0]:
			"兵士","军士","城门军士","伤兵": check(sheet == 13,tag+" 兵士造型")
			"老人","老翁": check(sheet == 20,tag+" 老人造型")
			"老兵","老汉": check(sheet == 49,tag+" 老兵造型")
			"姑娘","妇人": check(sheet in [9,17,43,50],tag+" 女子造型")
			"小童": check(sheet in [48,76],tag+" 小童造型")
			"少年","书童": check(sheet in [40,51],tag+" 少年造型")
			"": check(sheet in [90,91],tag+" 动物")
		if sheet in [90,91]:
			check(not words[0] and words[1].length()<=6,tag+" 动物不说人话")
		if Residents.scene(id,e.at):
			check(actor.sheet.flat == h.people.frame_set(sheet).flat,tag+" 实际行走图")
		ui.talking = id
		check(ui.campaign.talk(id) and ui.mode==ui.Mode.TALK,tag+" 交谈入口")
		var body: String = "".join(ui.pages).replace("\n","")
		check(words[1] in body and body != "军士："+e.goal(),tag+" 实际对白 "+body)
		read_all()
		check(ui.mode==ui.Mode.FIELD,tag+" 交还操作")
		visited[site] = true
		seen[id] = true
		talks += 1

func street_input():
	e.move("8C",Vector2i(24,43),Vector2i(287,121))
	for id in range(412,419):
		var a = h.people.by_slot(id)
		var cell := Vector2i(a.cell/16.)
		for dir in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var spot: Vector2i = cell-dir
			if h.tile_flag(spot) not in range(8) or h.people.occupied(ui.wu.center(spot)):
				continue
			h.place_test(spot.x,spot.y)
			h.place_party(Vector2(dir))
			ui.field_action(KEY_Z)
			break
		check(ui.mode==ui.Mode.TALK and Residents.line(id,s.flags)[1] in "".join(ui.pages).replace("\n",""),"洛阳当面交谈 "+str(id))
		read_all()

func variants():
	var entries := {}
	for id in Residents.Book.data.street:
		var body: String = Residents.Book.data.street[id][1]
		check(body and not entries.has(body),id+" 常驻对白唯一")
		entries[body] = true
	for slot in Text.Variants.data:
		var options: Dictionary = Text.Variants.data[slot]
		for key in options:
			check(Text.has(key) and Text.resident(int(slot),key,Text.text(key)) == options[key],slot+" 原版同号分词 "+key)
		check(Text.resident(int(slot),"other","保留")=="保留",slot+" 不变动其他事件")
	check(h.people.text_for(156)!=h.people.text_for(157) and h.people.text_for(157)!=h.people.text_for(158),"柴桑东村三人")
	check(h.people.text_for(80)!=h.people.text_for(81),"马家门前")
	check(h.people.text_for(199)!=h.people.text_for(200),"守军惊觉")
	ui.talking = 200
	ui.campaign.run([["say","4c8"],["flag","after_guard"]])
	check("快关门" in "".join(ui.pages),"共用剧情编号按开口的守军换词")
	read_all()
	check(s.flags.get("after_guard",false),"对白后继续执行原事件")
	s.flags.erase("after_guard")

func supplies():
	var f = ui.field
	var old = army.db.shops.duplicate(true)
	var towns := []
	var longest := 0
	var purchases := 0
	var wanted := ["招魂丹","智复丹","会心丹","野营帐","金仙丹"]
	s.gold=800000
	for place in h.maps:
		if int(place.kind) not in [1,6]:
			continue
		e.move(place.code,Vector2i(4,4))
		var bounds := Rect2i(Vector2i(h.people.origin),h.grid.get_size())
		for d in h.doors:
			var dest: String = h.doors[d][2]
			if not bounds.has_point(d) or dest not in ["S41-10","R53-14"]:
				continue
			h.history.append([h.by_code[place.code],ui.wu.center(Vector2i(4,4)),Vector2.DOWN])
			h.open_map(h.by_code[dest],true)
			var seller = h.people.by_slot(39)
			check(seller!=null and seller.data.counter,place.code+" 店员")
			if not seller:
				continue
			check(e.talk(seller.id) and f.current.id=="offers",place.code+" 进入道具店")
			var list: Array = f.current.extra.goods
			var prior: Array = old[f.location.goods if f.location.goods else 1]
			check(list.slice(0,prior.size())==prior,place.code+" 保留原货")
			longest=maxi(longest,list.size())
			towns.append(place.code)
			var labels := list.map(func(k):return army.item(k).name)
			for label in wanted:
				check(labels.count(label)==1,place.code+" "+label)
				if label not in labels:
					continue
				f.current.pos=labels.find(label)
				var item: int=list[f.current.pos]
				var money: int=s.gold
				var prior_count:=supplied(item)
				f.accept()
				f.current.pos=s.order.size()
				f.accept()
				f.accept()
				check(s.gold==money-army.item(item).price and supplied(item)==prior_count+1,place.code+" 购入"+label)
				purchases+=1
				f.back()
			f.close()
			f.service({"lines":[0x49]})
			check(f.current.extra.goods==old[f.location.arms],place.code+" 兵器店不变")
			f.close()
			break
	check(longest<=6 and purchases==150,"道具店行数和成交数")
	check(towns.size()==30 and "17" in towns and "44" in towns and "37" in towns,"道具商覆盖")
	check(army.db.shops==old,"全局商品未改")
	check(State.supplies({},[84,98])==[84,98] and State.supplies({"flags":{"east":{"stage":"office"}}},[84])==[84],"前六章沿用原货")
	print("MARKET ",towns.size()," ",towns," max ",longest," purchases ",purchases)

func supplied(item: int) -> int:
	for stack in s.armory:
		if stack[0]==item:
			return stack[1]
	return 0

func run():
	if OS.get_user_data_dir().get_file() != "FC2-Wu-Rewrite-Test":
		quit(2)
		return
	h=load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui=h.front
	e=ui.wu.east
	army=ui.field.army
	ui.field.records.folder="user://east-villagers"
	fresh()
	ui.campaign.set_stage(11)
	variants()
	street_input()
	s.flags.lu_report = true
	survey("99")
	check(not h.people.by_slot(472),"旧档报捷后刘备不留在旧殿")
	for site in h.people.book.rooms:
		if h.by_code.has(site):
			survey(site)
	check(seen.size()>=240,"平魏后居民数量 "+str(seen.size()))
	var before := Residents.line(387,s.flags)
	s.flags.halberd = true
	check(before!=Residents.line(387,s.flags),"赠戟复谈")
	e.roster.join(7)
	var original := JSON.stringify(h.people.cast)
	for pair in [["capital","80"],["fan","44"],["fan_battle","44"],["mai","3B"],["rescue","3C"],["meet","3C"],["ships","44"],["split","38"],["jing","38"],["palace","37"]]:
		e.p.stage=pair[0]
		survey(pair[1])
		for id in {"44":[279,281,283,285],"3B":[238,239,240,241,242],"3C":[244,245,246,247,248,249]}.get(pair[1],[]):
			check(h.people.by_slot(id)!=null,"应出场 "+str(pair)+" "+str(id))
	e.p.stage="nan"
	var dry := Residents.line(262,s.flags)
	e.p.water=true
	check(dry!=Residents.line(262,s.flags),"夷陵水火两路")
	survey("41")
	e.p.stage="done"
	s.flags.end_done=true
	for site in h.people.book.rooms:
		if h.by_code.has(site):
			survey(site)
	check(JSON.stringify(h.people.cast)==original,"原人物表不变")
	supplies()
	print("VILLAGERS sites=",visited.size()," slots=",seen.size()," talks=",talks," CHECKS ",checks," FAILURES ",failures)
	quit(int(failures>0))
