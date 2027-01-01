extends "res://tests/east.gd"
## 逐格走引擎当前剧情页。只加速时间、跳过对白，战斗结算复用事件测试。
var steps := 0
var skip := false

func step_to(direction: Vector2):
	if failures:
		return
	h.gate_delay = 0
	h.walk(direction,h.step_seconds(),1)
	steps += 1
	for tick in 50:
		if ui.mode != ui.Mode.SAIL:
			break
		ui.campaign.advance_ferry(.5,ui.campaign.ferry.ashore)
	read_all()
	for i in 5:
		if failures or ui.mode != ui.Mode.ENCOUNTER:
			break
		win(ui.wu.wave)

func walk_to(x: int,y: int, sea := false):
	if failures:
		return
	var end := Vector2i(x,y)
	var first: Vector2i = e.pos
	var open := [first]
	var seen := {first:Vector2i.ZERO}
	var idx := 0
	var origin := Vector2i(h.people.origin)
	while idx < open.size() and not seen.has(end):
		var a: Vector2i = open[idx]
		idx += 1
		for d in [Vector2i.DOWN,Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT]:
			var c: Vector2i = a+d
			if c in seen:
				continue
			if c != end:
				if h.tile_flag(c) not in ([10] if sea else range(8)):
					continue
				if h.people.occupied(ui.wu.center(c)) or h.doors.has(origin+c):
					continue
			seen[c] = d
			open.append(c)
	if not end in seen:
		check(false,"不通 "+str([e.at,e.code,first,end]))
		return
	var path := []
	var point := end
	while point != first:
		path.push_front(seen[point])
		point -= seen[point]
	var previous: String = e.code
	for d in path:
		if failures:
			return
		var foot: Vector2i = e.pos
		step_to(Vector2(d))
		if previous != e.code or e.at=="done":
			return
		if e.pos != foot+d:
			if foot+d != end and not failures:
				step_to(Vector2(d))
				check(e.pos == foot+d,"未前进 "+str([e.at,e.code,foot,d,end,ui.mode]))
			else:
				return

func leave():
	if failures:
		return
	var site: String = e.code
	var g: Vector2i = h.grid.get_size()
	for y in range(g.y if site in ["S41-2","S41-6","92","34","50","96","9A","5B","3A"] else g.y-1,0,-1):
		for x in range(1,g.x-1):
			if h.tile_flag(Vector2i(x,y)) in [-1,9] and h.tile_flag(Vector2i(x,y-1)) in range(8):
				walk_to(x,y-1)
				step_to(Vector2.DOWN)
				check(site!=e.code,"出门 "+site+" "+str(e.pos))
				return
	check(false,"缺出口 "+site)

func verify(at:String):
	if not failures:
		check(e.at==at,"应到 "+at+" 实际 "+str([e.at,e.code,e.pos,ui.mode]))
		print(steps," ",e.at," ",e.code," ",e.pos)

func interact(x: int, y: int):
	if failures:
		return
	walk_to(x,y)
	h.place_party(Vector2.UP)
	ui.field_action(KEY_Z)
	read_all()

func agree():
	if failures:
		return
	check(ui.field.current.get("id")=="confirm","未询问 "+str([e.at,e.code,e.pos,ui.mode]))
	if not failures:
		ui.field.current.ok.call(0)
		read_all()

func audience_walk(site: String):
	if failures:
		return
	check(e.code == site and e.pos.y >= 12 and ui.mode == ui.Mode.FIELD, "殿门交回操作 "+str([site,e.code,e.pos,e.at,ui.mode]))
	if failures:
		return
	if e.p.has("council"):
		roundtrip("进殿 "+e.p.council)
		ui.wu.from_slot()
		check(ui.mode == ui.Mode.FIELD and e.pos.y >= 12, "读档后仍可走动")
	var x := 23 if site in ["34","50"] else 7
	var y := 9 if site=="3F" else 10
	walk_to(x,y+1)
	check(e.pos == Vector2i(x,y+1) and ui.mode==ui.Mode.FIELD, "走近殿前仍可操作 "+site)
	step_to(Vector2.UP)

func prologue(_path: int):
	fresh(58)
	s.advisor = 8
	s.gold = 300000
	ui.field.fast_text = true
	ui.campaign.after_battle(124,"win")
	ui.campaign.after_battle(123,"win")
	ui.change(ui.Mode.FIELD)
	read_all()
	walk_to(287,121)
	verify("inn")
	walk_to(27,35)
	interact(10,5)
	var inn = ui.field.inn
	check(inn.active,"洛阳柜台 "+str([e.code,e.pos]))
	if not inn.active:
		return
	inn.answer(0)
	for i in 600:
		inn.advance(1./60.)
		if inn.line == inn.MORNING and inn.ready:
			inn.handle(true,false)
		if not inn.active:
			break
	read_all()
	verify("court")
	leave()
	walk_to(23,9)
	audience_walk("9A")
	verify("edict")
	interact(9,9)
	agree()
	verify("capital")
	walk_to(22,7)
	audience_walk("96")
	verify("office")
	leave()
	walk_to(25,16)
	interact(8,7)
	verify("alarm")
	if failures:
		return
	check(ui.field.current.get("id")=="shop","改编直开柜台")
	ui.field.close()
	leave()
	walk_to(22,7)
	audience_walk("96")
	verify("depart")
	interact(7,6)
	agree()
	verify("fan")
	check(ui.mode == ui.Mode.FIELD and e.code == "44", "樊城对白结束即可走动")

func run():
	if not "FC2-Wu-Rewrite-Test" in OS.get_user_data_dir():
		quit(2)
		return
	h=load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui=h.front
	e=ui.wu.east
	army=ui.field.army
	ui.field.encounters=false
	ui.field.records.folder="user://east-walk"
	prologue(0)
	leave()
	check(e.code == "00" and e.at == "fan" and ui.mode == ui.Mode.FIELD, "出樊城不自动开战")
	walk_to(247,247)
	verify("mai")
	audience_walk("3F")
	leave()
	step_to(Vector2.DOWN)
	walk_to(14,9)
	audience_walk("3F")
	audience_walk("92")
	verify("rescue")
	leave()
	leave()
	walk_to(217,161)
	walk_to(5,60)
	audience_walk("3F")
	verify("forest")
	walk_to(3,23)
	if e.at=="forest":
		walk_to(10,25)
	verify("meet")
	audience_walk("92")
	leave()
	leave()
	walk_to(217,161)
	walk_to(5,60)
	walk_to(203,168)
	if not failures:
		check(e.code=="00" and e.p.won==["n1","n2","n3","xiangyang"] and 171 in s.order,"攻下襄阳仍在城外")
	walk_to(203,168)
	if not failures:
		check(e.code=="39" and e.at=="meet" and 171 in s.order,"自行进城后再分兵")
	walk_to(8,20)
	audience_walk("34")
	verify("yiling")
	leave()
	# 襄阳向东出城
	walk_to(30,14)
	step_to(Vector2.RIGHT)
	walk_to(163,180)
	if failures:
		quit(1)
		return
	check_ferry(Vector2i(163,181),"襄阳出发")
	step_to(Vector2.DOWN)
	check_ferry(Vector2i(200,206),"夷陵下船")
	roundtrip("夷陵渡")
	check_ferry(Vector2i(200,206),"夷陵重读")
	step_to(Vector2.UP)
	check(e.pos==Vector2i(163,180),"返航到襄阳")
	check_ferry(Vector2i(163,181),"襄阳下船")
	step_to(Vector2.DOWN)
	if not failures:
		check(e.pos==Vector2i(200,207),"襄阳渡 "+str(e.pos))
	walk_to(189,262)
	verify("camp")
	walk_to(197,259)
	if not failures:
		ui.field_action(KEY_Z)
		read_all()
		check(e.p.water,"老卒交谈")
	walk_to(189,262)
	if not failures and ui.field.current.has("ok"):
		ui.field.current.ok.call(0)
		read_all()
	verify("fire")
	walk_to(197,259)
	if not failures:
		check(e.at=="fire" and ui.mode==ui.Mode.FIELD and e.pos.distance_squared_to(e.CANAL)==1,"靠近朱然仍可操作")
		ui.field_action(KEY_Z)
		check(ui.mode==ui.Mode.TALK and ui.wu.wave.is_empty(),"确认键交谈后才开战")
		read_all()
		win("n5")
		verify("relief")
	walk_to(189,262)
	verify("nan")
	leave()
	walk_to(247,247)
	walk_to(247,247)
	leave()
	walk_to(241,230)
	verify("ships")
	walk_to(241,226)
	if not failures:
		check(h.grid.get_pixelv(e.pos).r8==0x41 and h.visual_grid.get_pixelv(e.pos).r8==0x41,"樊城北渡口图块")
		for y in [227,228]:
			check(h.grid.get_pixel(241,y).r8==1 and h.visual_grid.get_pixel(241,y).r8==1 and h.tile_flag(Vector2i(241,y))==1,"樊城至渡口平地")
		check(h.grid.get_pixel(240,228).r8==0x26,"保留侧面山地")
		check_ferry(e.FAN,"旧部船只")
		roundtrip("樊城渡")
		check_ferry(e.FAN,"樊城渡重读")
		h.place_party(Vector2.UP)
		ui.field_action(KEY_Z)
		check(ui.mode==ui.Mode.TALK and "樊城渡" in "".join(ui.pages),"询问渡船")
		read_all()
		check(e.at=="ships" and not e.boat.riding,"渡口不触发军议")
	walk_to(241,230)
	if not failures:
		check(e.code=="44" and e.pos==Vector2i(15,28),"进樊城")
		roundtrip("樊城军士")
	interact(15,27)
	if not failures:
		check(e.code=="5B" and ui.field.current.get("rows",[])==["先平四郡","直取建业"],"樊城军议")
		if not failures:
			if skip:
				ui.field.move_cursor(1)
			ui.field.accept()
			read_all()
	if not skip:
		verify("counties")
		leave()
		leave()
		walk_to(260,233)
		walk_to(48,17)
		for city in [[297,256],[297,283],[261,294],[217,288]]:
			walk_to(city[0],city[1])
		if not failures:
			check(e.p.taken.size()==4,"四郡行军")
	verify("sortie")
	audience_walk("34")
	leave()
	walk_to(30,14)
	step_to(Vector2.RIGHT)
	walk_to(163,180)
	verify("southbound")
	audience_walk("92")
	leave()
	leave()
	walk_to(237,159)
	verify("march_xia")
	walk_to(247,202)
	verify("dock")
	walk_to(247,202)
	walk_to(14,14)
	audience_walk("50")
	verify("raft")
	leave()
	leave()
	walk_to(245,209)
	if not failures:
		check_ferry(e.XIA,"樊城船至江夏")
	step_to(Vector2.DOWN)
	step_to(Vector2.DOWN)
	verify("lock")
	if not failures:
		e.inspect()
		read_all()
		win("n11")
	verify("raid")
	walk_to(304,217,true)
	verify("gate")
	step_to(Vector2.DOWN)
	walk_to(311,228)
	verify("palace")
	walk_to(22,8)
	audience_walk("3A")
	audience_walk("96")
	verify("done")
	if not failures:
		check(e.p.won.size()==23 and e.p.won.filter(func(k):return k not in State.COUNTIES)==State.MAIN and ui.mode==ui.Mode.ENDING,"全战")
		ui.ending.advance(600.)
		check(ui.mode==ui.Mode.FIELD and e.code=="96" and e.at=="done","字幕后回长安")
		roundtrip("结局重读")
	print("WALK ",steps," CHECKS ",checks," FAILURES ",failures)
	quit(int(failures>0))
