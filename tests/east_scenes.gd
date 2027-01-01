extends "res://tests/east.gd"
## 两套点阵字库逐字检查。只查本篇增加的显示文案和角色名。
const Chinese = preload("res://game/ui/chinese.gd")
const BattleData = preload("res://data/story/east_battles.json")

func glyphs():
	var source := JSON.stringify(e.lines) + JSON.stringify(State.GOALS)
	source += JSON.stringify(BattleData.data.officers)
	source += JSON.stringify(e.Residents.Book.data)
	source += JSON.stringify(h.people.FieldDialogue.Variants.data)
	var strings := RegEx.new()
	strings.compile('"([^"]*)"')
	for file in ["east","east_walk","east_state"]:
		var script := FileAccess.get_file_as_string("res://game/wu/%s.gd" % file)
		for match_text in strings.search_all(script):
			source += " " + match_text.get_string(1)
	var lang := Chinese.new()
	for key in ["hans","hant"]:
		lang.select(key)
		var supported: String = lang.pixel_font().get_supported_chars()
		var missing := ""
		for ch in lang.display(source):
			if ch.unicode_at(0) > 127 and ch not in supported and ch not in missing:
				missing += ch
		check(missing == "",key+" 字库缺字 "+missing)
		print("FONT ",key," missing=",missing.length()," length=",source.length())

func alarm_scene():
	fresh(48)
	ui.campaign.set_stage(11)
	e.p.stage = "alarm"
	e.roster.join(171)
	e.roster.join(17)
	e.roster.join(16)
	e.roster.transfer(5,false)
	e.roster.arrange([8,18,11,70,123,16,17],false)
	s.advisor = 17
	army.member(16).bag = [[87,3,false]]
	var stock := tally()
	ui.campaign.transfer_party(["96",Vector2i(7,29),"80",Vector2i(22,7),Vector2i(225,91)])
	check(not e.arrived(true) and e.pos==Vector2i(7,29) and ui.mode==ui.Mode.FIELD,"进长安大殿由玩家走")
	h.place_test(7,16)
	roundtrip("殿中存读")
	ui.wu.from_slot()
	check(e.pos==Vector2i(7,16) and ui.mode==ui.Mode.FIELD and e.at=="alarm","读档不跳到殿中")
	h.place_test(7,10)
	check(e.landed(),"殿前触发告急")
	var guests := []
	var message := false
	for i in 55:
		if ui.mode==ui.Mode.APPROACH:
			var walk=ui.campaign.walk_scene
			for path in walk.paths:
				var actor = path[0]
				if not actor.passing or actor.exiting:
					continue
				guests.append(actor.data.name)
				var start = actor.at
				check(start != actor.home and (e.Routes.outside(h,Vector2i(start/16.)) or not h.in_bounds(start)),"画外起步 "+actor.data.name)
				if actor.data.name == "急使":
					check(actor.sheet.flat == h.people.frame_set(int(h.people.cast[479].sheet)).flat and actor.sheet.flat != army.sheet(2).flat,"急使为兵士")
				ui.campaign.advance_approach(.25)
				check(actor.at != start and actor.at != actor.home and ui.mode==ui.Mode.APPROACH,"逐帧进殿 "+actor.data.name)
			ui.campaign.advance_approach(10.)
		elif ui.mode==ui.Mode.TALK:
			if "加入队伍" in "".join(ui.pages):
				message = true
				check(171 in s.order and 5 in s.order,"提示时已入队")
			ui.end_talk()
		else:
			break
	check(guests==["急使","张辽","关索"] and message,"依次入殿请战 "+str(guests))
	check(s.advisor==17 and s.order.size()==7 and 16 in s.reserve and army.bag(16).is_empty() and stock==tally(),"满队保军师及辎重")
	check(e.at=="depart" and e.goal()=="与刘备交谈，救援荆州","目标文字")
	roundtrip("请战后")
	check([171,5].all(func(k):return s.order.count(k)==1 and k not in s.reserve) and tally()==stock,"两将存读唯一")
	for id in State.JING:
		e.roster.join(id)
	var departing: Array = s.order.duplicate()
	for id in departing:
		army.member(id).wear = [[43,1,true],[73,1,true]]
	army.loadout(8).append(army.wear_row(army.RED_HARE,5))
	army.member(8).bag = [[87,3,false]]
	stock = tally()
	roundtrip("长安出兵前")
	check(army.RED_HARE in army.gear(8),"确认出兵前不卸装")
	e.depart()
	read_all()
	check(departing.size()==7 and departing==e.p.main.order and departing.all(func(id):return army.loadout(id).is_empty()),"长安七将卸装保留队列")
	check(stock==tally() and army.bag(8)==[[87,3,false]],"长安交接物品守恒，药品留队")
	army.equip_stock(2,army.RED_HARE)
	roundtrip("樊城接装")
	check(army.RED_HARE in army.gear(2) and tally()==stock,"关羽可用孔明的赤兔马且存读不重复")
	check(171 in e.p.main.order and 5 in e.p.main.order,"切线主力保留两将")

func run():
	if OS.get_user_data_dir().get_file() != "FC2-Wu-Rewrite-Test":
		quit(2)
		return
	h=load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui=h.front
	e=ui.wu.east
	army=ui.field.army
	ui.field.records.folder="user://east-scenes"
	glyphs()
	alarm_scene()
	print("SCENES CHECKS ",checks," FAILURES ",failures)
	quit(int(failures>0))
