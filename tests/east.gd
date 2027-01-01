extends SceneTree
const State = preload("res://game/wu/east_state.gd")
var h
var ui
var e
var army
var s: Dictionary:
	get: return army.state
var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _init():
	call_deferred("run")

func fresh(lv := 48):
	army.reset(true)
	s.chapter = 6
	s.level = lv
	s.xp = army.db.xp[lv - 1]
	s.tp = 180
	army.rng.seed = 9061
	s.flags = {"red_hare_received":true,"chapter_six":10,"north_done":true,"cao_done":true,"done_49":true,"recovery":4}
	for id in [8,11,18,5,70,123,2,9,230,12]:
		e.roster.join(id)
		army.replenish(id)
	e.roster.arrange([8,11,18,5,70,123],false)
	ui.change(ui.Mode.FIELD)
	e.move("00", Vector2i(287,122))

func read_all():
	for i in 48:
		if ui.mode == ui.Mode.APPROACH:
			ui.campaign.advance_approach(12.)
			continue
		if ui.mode != ui.Mode.TALK:
			return
		ui.end_talk()
	check(false,"对白未结束")

func hall():
	h.place_test(23 if e.code in ["34","50"] else 7,9 if e.code=="3F" else 10)
	check(e.landed(), "走到殿前 "+e.code+" "+e.at)
	read_all()

func prologue(path: int):
	fresh()
	if path:
		s.flags.rift_letter = true
		s.flags.rift_join_171 = true
		e.roster.join(171)
		army.member(171).bag = [[84,3,false]]
		if path == 2:
			e.roster.transfer(171,false)
	ui.campaign.set_stage(11)
	check(e.at == "inn","平魏")
	ui.campaign.inn_morning(140)
	e.move("9A", Vector2i(7,9))
	check(not e.arrived(true),"洛阳进门不自动觐见")
	hall()
	read_all()
	check(e.at == "edict" and (s.order+s.reserve).count(171)==1,"张辽唯一")
	ui.campaign.transfer_party(["96",Vector2i(7,9),"80",Vector2i(22,7),Vector2i(225,91)])
	e.p.stage = "capital"
	check(not tally().has(army.TWIN_SWORDS),"尚未封侯")
	check(not e.arrived(true),"长安进门自由走动")
	hall()
	read_all()
	check(s.armory.has([army.TWIN_SWORDS,1,false]),"封侯赐双剑入辎重")
	army.equip_stock(8,army.TWIN_SWORDS,4)
	army.equip_set(8,true)
	check(army.worn(8,4)==army.TWIN_SWORDS,"最强装备保留已选双剑")
	roundtrip("受剑后")
	army.grant_twin_swords()
	check(army.worn(8,4)==army.TWIN_SWORDS and tally()[army.TWIN_SWORDS]==1,"重读后不重领")
	ui.campaign.transfer_party(["S41-2",Vector2i(8,7),"80",Vector2i(25,16),Vector2i(225,91)])
	e.talk(42)
	read_all()
	check(e.at == "alarm" and 171 in s.reserve and army.bag(171).is_empty(),"改编")
	check(ui.field.current.id == "shop","编成所开门")
	ui.field.close()
	ui.campaign.transfer_party(["96",Vector2i(7,9),"80",Vector2i(22,7),Vector2i(225,91)])
	e.arrived(true)
	hall()
	check([171,5].all(func(k):return s.order.count(k)==1 and k not in s.reserve),"两人请战入队")
	check(e.at=="depart" and not s.flags.has("end_done"),"告急")
	e.depart()
	read_all()
	check(ui.mode==ui.Mode.FIELD and e.at=="fan","自由行动")
	check(s.order == State.JING and army.officer(7).school == 5,"关羽开场")
	check(ui.field.records.valid(ui.field.records.snapshot()),"樊城存档")


func roundtrip(label: String):
	var rec = ui.field.records
	var before: Dictionary = e.p.duplicate(true)
	var order = s.order.duplicate()
	check(rec.write(15),label+" 写入 "+rec.save_error)
	check(rec.restore(15),label+" 还原")
	if before != e.p or order != s.order: print(label,before,e.p,order,s.order)
	check(before == e.p and order == s.order,label+" 队列和剧情")
	ui.change(ui.Mode.FIELD)

func touch(cell: Vector2i, target := "", cue := ""):
	var here = e.pos
	e.before(cell,Vector2(cell-here),[] if not target else [0,0,target,0,0,0])
	if cue:
		check(ui.mode==ui.Mode.TALK and cue in "".join(ui.pages).replace("\n","") and ui.wu.wave.is_empty(),"开战前说明"+cue)
	read_all()

func march(site: String, cell: Vector2i, back := Vector2i.ZERO):
	e.move(site,cell,back)
	e.arrived(true)
	read_all()

func win(key: String, retry := false):
	read_all()
	check(ui.wu.wave == key,"战斗触发 "+key+" 实际 "+ui.wu.wave+" "+e.at)
	if ui.wu.wave != key:
		return
	var b = ui.field.fight
	ui.wu.deploy()
	check(b.sides[1].size()==5 and b.east_key == key, "列阵 "+key)
	if key in ["n1","n3","n9","n10","n13"]:
		check(b.sides[0].map(func(u):return u.id)==army.Deployment.battle_ids(s,127),key+" 出战按手排和军师规则")
	var factor: int = {"n1":179,"xiangyang":76,"n8":76,"n12":76,"n17":51,"n18":51}.get(key,255)
	if key in State.COUNTIES:
		factor = 51 if e.at=="gate" else 102
	check(b.city_siege==(factor!=255) and b.rules.siege[127]==factor and army.db.rules.siege[127]==255,"城防 "+key+" "+e.at)
	if b.city_siege:
		var u = b.sides[0][0]
		var v = b.sides[1][0]
		var ordinary = b.physical_work(u,v,0,0,220,160)
		b.buffs[0][42] = true
		check(b.physical_work(u,v,0,0,220,160) > ordinary, "伪退计 "+key)
		b.buffs[0].erase(42)
	if key == "n1":
		var hp = b.sides[0][0].hp
		b._finish_round()
		check(b.sides[0][0].hp == hp-hp/20,"南郡逃散5%")
	if key == "n3":
		check(b.forced_critical(2,0) and b.sides[0].size()==3,"临沮奋战")
		b._finish_round()
		check(b.sides[0].size()==3,"二回合")
		b._finish_round()
		check(b.sides[0].size()==5 and b.sides[0][3].id == 171,"三回合")
		b.round_arrivals()
		check(b.sides[0].size()==5,"援军一次")
	if key == "n5":
		var hp = b.sides[0][0].hp
		for i in 15:
			if b.round_no > 1:
				break
			b._finish_round()
		check(b.sides[0][0].hp < hp and b.field_fire != e.p.water,"首轮火攻")
	if key == "n6":
		check(not b.field_fire and b.scripted_fire<0,"火攻解除")
	if retry:
		var saved = b.retry_snapshot()
		var xp = s.xp
		var previous = e.p.won.duplicate()
		var hp = b.sides[0][0].hp
		b.set_hp(b.sides[0][0],0)
		b.ended = "lose"
		b.finish()
		b.restart_attempt(saved)
		check(b.rules.siege[127]==factor and b.city_siege==(factor!=255),key+" 重试城防")
		check(s.order==saved.state.order and b.sides[0]==saved.sides[0],key+" 重试不重排")
		check(b.sides[0][0].hp==hp and b.east_key==key and e.p.won==previous and s.xp==xp,"重试 "+key)
	if key == "n18":
		check(b.sides[1].all(func(u):return u.hp == 9999 and u.max_hp == 9999),"宫门五将各9999")
	if key in ["n17","n18"]:
		var names = b.sides[1].map(func(u):return u.name)
		check(names == (["孙权","周瑜","鲁肃","吕蒙","陆逊"] if key=="n17" else ["孙坚","孙策","孙权","周瑜","太史慈"]),"决战阵容")
	if key == "n9":
		check(ui.wu.first_move()==b.Opening.ALLIES,"八百先攻")
	if key in ["n14","wu"]:
		check(ui.wu.first_move()==b.Opening.ENEMIES,"伏兵先攻")
	for u in b.sides[1]:
		b.set_hp(u,0)
	b._check_defeat()
	b.finish()
	var xp = s.xp
	b.finish()
	check(s.xp==xp,"奖励幂等")
	# 随机战利品已入账。只比较转场前后的实物，战前总数不含本阵掉落。
	var rewarded := tally()
	ui.change(ui.Mode.FIELD)
	ui.wu.after_battle()
	read_all()
	if key in ["n9","n10"] or key in State.COUNTIES:
		check(rewarded==tally(),key+" 战后转场物品守恒")
	check(key in e.p.won,"战胜 "+key)

# 走游戏队列菜单逐个点选，避免直接写 s.order 绕过队首规则。
func reorder(next: Array):
	var f = ui.field
	var old_advisor = s.advisor
	var stock := tally()
	f.open_commands()
	f.team(0)
	for id in next:
		var index: int = f.current.extra.waiting.find(id)
		check(index>=0, "可选队员 "+str(id))
		if index<0:
			return
		f.current.pos = index
		f.accept()
	f.accept()
	check(s.order==next and old_advisor==s.advisor and tally()==stock, e.at+" 手排队列和行装")
	roundtrip(e.at+" 手排")

func check_ferry(berth: Vector2i, label: String):
	var ferry = ui.campaign.ferry
	h.refresh()
	check(ferry.visible and ferry.texture != null, label+" 渡船可见")
	ferry.display(h,false,false,Vector2.ZERO,1.)
	check(ferry.visible and ferry.position==ui.wu.center(berth)+Vector2(0,8),label+" 停靠水格")
	h.refresh()

func rescue(wet: bool):
	prologue(1)
	if wet:
		reorder([9,12,230,2,13,7])
	march("00",Vector2i(247,248))
	touch(Vector2i(247,247),"42")
	win("n1",wet)
	hall()
	if wet:
		check(s.order==[9,12,2,13,7],"送信后仅移除廖化")
		reorder([9,2,7,13,12])
	check(e.at=="mai" and 230 not in s.order,"送信")
	var guan: Array = s.order.duplicate()
	for id in guan:
		army.member(id).wear = [[43,1,true],[73,1,true]]
	army.loadout(9).append(army.wear_row(army.RED_HARE,5))
	army.member(9).bag = [[84,3,false]]
	army.member(8).bag = [[87,2,false]]
	var stock = tally()
	roundtrip("麦城")
	e.arrived(true)
	hall()
	hall()
	read_all()
	check([171,5,8].all(func(id):return id in s.order),"援军")
	roundtrip("援军")
	check(guan.all(func(id):return army.loadout(id).is_empty()),"关羽全队卸装")
	check(army.bag(9)==[[84,3,false]] and stock==tally(),"切到援军保留关平药品，物品守恒")
	army.equip_stock(8,army.RED_HARE)
	check(army.RED_HARE in army.gear(8) and stock==tally(),"孔明可直接装备关平的赤兔马")
	var relief: Array = s.order.duplicate()
	for id in relief:
		army.equip_stock(id,43)

	march("05",Vector2i(20,12))
	e.landed()
	read_all()
	h.place_test(14,32)
	e.landed()
	win("n2")
	stock = tally()
	var supplies = army.bag(8).duplicate(true)
	e.bowang_exit()
	read_all()
	hall()
	if wet:
		check(s.order==[9,2,7],"切回关羽线保留麦城队列")
		reorder([9,7,2])
	roundtrip("临沮")
	check(relief.all(func(id):return army.loadout(id).is_empty()),"援军全队卸装")
	check(army.bag(8)==supplies and stock==tally(),"切回临沮保留孔明药品，物品守恒")
	army.equip_stock(2,army.RED_HARE)
	check(army.RED_HARE in army.gear(2) and stock==tally(),"关羽可再装备孔明交回的赤兔马")
	for i in 30:
		e.landed()
	win("n3")
	hall()
	check(e.at=="meet" and e.code=="92","会师")
	check(army.RED_HARE in army.gear(2) and tally().get(army.RED_HARE,0)==1,"会师保留关羽装备且不复制")
	check(e.goal()=="过博望坡攻取襄阳","会师后指向襄阳城门")
	var first_order: Array = s.order.duplicate()
	march("34",Vector2i(23,29))
	check(not e.hall_pending(),"旧档不能直接分兵")
	roundtrip("旧档襄阳殿内")
	ui.wu.from_slot()
	check(e.code=="00" and e.pos==Vector2i(204,168) and h.tile_flag(e.pos) in range(8) and s.order==first_order,"未分兵旧档回城外")
	roundtrip("襄阳城外")
	touch(Vector2i(203,168),"39")
	check(ui.wu.wave=="xiangyang" and 171 in s.order,"张辽随军攻城")
	ui.wu.deploy()
	ui.field.fight.ended="lose"
	ui.change(ui.Mode.FIELD)
	ui.wu.after_battle()
	check("xiangyang" not in e.p.won and e.code=="00" and e.at=="meet","败退未入城")
	touch(Vector2i(203,168),"39")
	win("xiangyang",true)
	check(e.goal()=="进襄阳大殿分兵" and 171 in s.order and s.order==first_order,"战胜保留行军顺序")
	roundtrip("襄阳胜后")
	check(not e.before(Vector2i(203,168),Vector2.LEFT,[0,0,"39",0,0,0]),"城门放行不重战")
	march("34",Vector2i(23,29))
	ui.wu.from_slot()
	check(e.code=="34" and e.hall_pending(),"战后读档仍在殿内")
	hall()
	check(171 in s.reserve,"张辽留守")
	e.p.won.erase("xiangyang")
	ui.wu.from_slot()
	check(e.at=="yiling" and e.code=="34","旧档已分兵不退回")
	march("00", Vector2i(280,91))
	check(not ui.campaign.ferry.visible and not e.inspect(),"洛阳北侧无船")
	check(not ui.wu.voyage.at_dock(e.pos,e.pos+Vector2i.UP),"重制路线不从孟津登船")
	march("00",Vector2i(204,168))
	check(not e.before(Vector2i(203,168),Vector2.LEFT,[0,0,"39",0,0,0]),"旧档已分兵免补战")
	e.p.won.insert(3,"xiangyang")
	march("00",Vector2i(189,263))
	touch(Vector2i(189,262),"41","出城迎战")
	win("n4")
	if wet:
		e.talk(218)
		read_all()
	e.talk(353)
	ui.field.current.ok.call(0)
	read_all()
	check(h.people.by_slot(e.ZHU_RAN)!=null,"入夜朱然到场")
	roundtrip("夷陵夜")
	var ran = h.people.at_cell(ui.wu.center(e.CANAL))
	check(ran!=null and ran.data.name=="朱然" and ran.sheet.flat==ui.wu.cast.sheet("ran").flat,"夜间读档保留朱然造型")
	check(not e.before(e.CANAL+Vector2i.LEFT,Vector2.RIGHT,[]) and ui.wu.wave.is_empty(),"走近朱然不接战")
	for attempt in 2:
		h.place_test(e.CANAL.x-1,e.CANAL.y)
		h.place_party(Vector2.RIGHT)
		ui.field_action(KEY_Z)
		check(ui.mode==ui.Mode.TALK and ui.wu.wave.is_empty() and "汉军后营" in "".join(ui.pages),"先与朱然对话")
		read_all()
		check(ui.wu.wave=="n5","对话结束开战")
		if attempt==0:
			ui.wu.deploy()
			ui.field.fight.ended="lose"
			ui.change(ui.Mode.FIELD)
			ui.wu.after_battle()
			check(e.at=="fire" and h.people.by_slot(e.ZHU_RAN)!=null,"我军败退后仍可与朱然交谈再战")
	win("n5",true)
	check(h.people.by_slot(e.ZHU_RAN)==null and e.at=="relief","战胜后朱然离场")
	touch(Vector2i(189,262),"41","城外列阵")
	win("n6")
	march("00",Vector2i(247,248))
	touch(Vector2i(247,247),"42","开门献城")
	win("n7")
	touch(Vector2i(241,230),"44")
	win("n8")
	check(e.at=="ships" and "进樊城" in e.goal(),"进城找军士")

func decide(direct: bool, cancel := false):
	for id in s.order:
		army.member(id).wear = [[43,1,true],[73,1,true]]
	army.loadout(2).append(army.wear_row(army.RED_HARE,5))
	army.member(2).bag = [[87,2,false]]
	var order = s.order.duplicate()
	var stock = tally()
	march("44",Vector2i(15,27),Vector2i(241,230))
	check(e.talk(e.SOLDIER),"城内军士")
	read_all()
	check(e.at=="strategy" and e.code=="5B" and ui.field.current.get("rows",[])==["先平四郡","直取建业"],"进殿议事")
	if cancel:
		ui.field.back()
		read_all()
		check(e.at=="strategy" and ui.mode==ui.Mode.FIELD,"取消军议不出发")
		roundtrip("樊城议事前")
		h.place_test(7,10)
		e.landed()
		read_all()
	if direct:
		ui.field.move_cursor(1)
	ui.field.accept()
	read_all()
	check(stock==tally(),"军议不改变行装")
	if direct:
		check(e.at=="sortie" and e.p.main.order==order,"直取建业转张辽")
	else:
		check(e.at=="counties" and s.order==order and not e.p.has("main") and 171 in s.reserve,"全军同取四郡，张辽仍守襄阳")

func river():
	var main = e.p.main.order.duplicate()
	var stock = tally()
	check(main.all(func(id):return army.loadout(id).is_empty()),"转守襄阳，原队全员穿戴归辎重")
	check(stock.get(army.RED_HARE)==1 and army.bag(2)==[[87,2,false]],"转张辽药品留队，赤兔唯一")
	roundtrip("襄阳")
	hall()
	army.equip_stock(171,army.RED_HARE)
	for id in s.order:
		army.equip_stock(id,43)
	check(army.RED_HARE in army.gear(171) and tally()==stock,"张辽从辎重接赤兔")
	var defense: Array = s.order.duplicate()
	defense.append(defense.pop_front())
	reorder(defense)
	march("00",Vector2i(203,168))
	touch(Vector2i(202,168))
	win("n9",true)
	check(s.order==defense and s.order.front()!=171,"追到渡口仍为手排")
	stock = tally()
	roundtrip("逍遥津前")
	check(army.RED_HARE in army.gear(171) and tally()==stock,"守城两战间和重读不卸装")
	touch(e.FORD)
	win("n10")
	stock = tally()
	check(defense.all(func(id):return army.loadout(id).is_empty()) and stock.get(army.RED_HARE)==1,"归新野守军全员卸装")
	check(army.bag(2)==[[87,2,false]],"会师药品留队")
	army.equip_stock(2,army.RED_HARE)
	check(army.RED_HARE in army.gear(2) and tally()==stock,"新野关羽可取回赤兔")
	check(s.order==main and e.code=="92" and e.at=="southbound","新野会师恢复原队列")
	roundtrip("新野会师")
	hall()
	march("00",Vector2i(237,160))
	touch(Vector2i(247,202),"38")
	check(ui.wu.wave.is_empty(),"不能越过荆州取江夏")
	touch(Vector2i(237,159),"1C","出城接应")
	win("n13",true)
	check(s.order==main and not e.p.has("main") and e.at=="march_xia","不分兵南下")
	roundtrip("荆州城下")
	march("00",Vector2i(247,203))
	touch(Vector2i(247,202),"38","我来守城")
	win("n12")
	march("50",Vector2i(23,29))
	hall()
	check(e.at=="raft" and "江夏城南" in e.goal(),"船到江夏")
	march("00",Vector2i(245,213))
	e.boat.restore(h,[])
	e.landed()
	read_all()
	roundtrip("水寨放排前")
	check(e.inspect(),"放筏")
	win("n11")
	roundtrip("水寨")
	check(e.boat.riding and e.at=="raid","船上读档东进")
	for x in [263,281,301]:
		h.place_test(x,215)
		e.boat.restore(h,[])
		e.landed()
		win({263:"n14",281:"n15",301:"n16"}[x])
		check(e.boat.riding and e.pos==Vector2i(x,215),"还船 "+str(x))
	march("00",Vector2i(311,229))
	roundtrip("建业战前")

func siege(mask: int):
	var saved = s.duplicate(true)
	var expected := []
	decide(mask==0,mask==1)
	var last := ""
	for i in [2,0,3,1]:
		if mask & (1<<i):
			var key = State.COUNTIES[i]
			last = e.GATES.keys()[i]
			march("00",Vector2i(241,231))
			touch([Vector2i(297,256),Vector2i(297,283),Vector2i(261,294),Vector2i(217,288)][i],e.GATES.keys()[i])
			win(key)
			touch([Vector2i(297,256),Vector2i(297,283),Vector2i(261,294),Vector2i(217,288)][i],e.GATES.keys()[i])
			check(ui.wu.wave=="","重复进城")
	for i in 4:
		if not mask & (1<<i):
			expected.append(State.COUNTIES[i])
	if mask not in [0,15]:
		march(last,e.GUIDES[last]+Vector2i.DOWN)
		roundtrip("郡内回师")
		e.talk(e.SOLDIER)
		ui.field.back()
		check(e.at=="counties","可继续进军")
		e.talk(e.SOLDIER)
		ui.field.accept()
		read_all()
	check(e.at=="sortie" and e.code=="34","集合转张辽 "+str(mask))
	river()
	touch(Vector2i(311,228),"37")
	for key in expected:
		win(key,true)
	win("n17",true)
	check(e.p.won.slice(-5).filter(func(k):return k in State.COUNTIES or k=="n17").size()>=expected.size()+1,"城门阵数")
	check(e.p.queue==expected+["n17"] and e.at=="palace","郡兵身份 "+str(mask))
	roundtrip("宫门")
	march("3A",Vector2i(7,29))
	hall()
	win("n18")
	hall()
	check(e.at=="done" and s.flags.end_done and ui.mode==ui.Mode.ENDING,"通关")
	check(e.p.won.size()==23 and e.p.won.filter(func(k):return k not in State.COUNTIES)==State.MAIN,"主线19场和四郡")
	ui.ending.finish()
	roundtrip("通关")
	army.state = saved
	march("00",Vector2i(241,226))

func tally() -> Dictionary:
	var counts := {}
	var rows = s.armory.duplicate()
	for key in s.members:
		rows.append_array(army.loadout(int(key)))
		rows.append_array(army.bag(int(key)))
	for row in rows:
		counts[row[0]] = counts.get(row[0],0)+row[1]
	return counts

func detachments():
	fresh(58)
	s.flags.chen_returned = true
	s.flags.chapter_six = 7
	s.flags.erase("north_done")
	for id in State.JING:
		e.roster.join(id)
		army.member(id).wear = [[43,1,true]]
		army.member(id).bag = [[84,2,false],[98,1,false]]
	e.roster.arrange([8]+State.JING,false)
	var before = tally()
	s.flags.north_done = true
	e.roster.sync_story()
	for id in State.JING:
		check(id in s.reserve and army.bag(id).is_empty() and army.loadout(id).is_empty(),"荆州留守 "+str(id))
	check(before==tally(),"北伐物品")
	s.flags.rift_letter = true
	ui.campaign.set_stage(11)
	e.p.stage = "office"
	for id in [171,239,15]:
		e.roster.join(id)
		s.flags["rift_join_%d"%id] = true
		army.member(id).wear = [[73,1,true]]
		army.member(id).bag = [[87,3,false],[75,1,false]]
	e.roster.arrange([8,171,239,15,11,18,5],false)
	before = tally()
	e.muster(h.people.cast[42])
	read_all()
	ui.field.close()
	for id in [171,239,15]:
		check(id in s.reserve and army.bag(id).is_empty() and army.loadout(id).is_empty(),"信将改编 "+str(id))
		check(army.maximum(id,58)<army.maximum(id,60),"随等级成长 "+str(id))
	check(tally()==before,"改编物品")
	e.roster.sync_story()
	check(tally()==before,"重复同步")
	roundtrip("混合信将")
	check(tally()==before,"读档物品")

func old_river():
	var saved = s.duplicate(true)
	e.p.stage = "raft"
	e.p.won.append_array(["n9","n10"])
	march("00",e.FAN+Vector2i.DOWN)
	roundtrip("旧版樊城开船")
	check_ferry(e.FAN,"旧渡")
	march("00",Vector2i(245,213))
	e.boat.restore(h,[])
	e.landed()
	read_all()
	e.inspect()
	win("n11")
	check(e.at=="xia","旧版江夏登岸")
	march("00",Vector2i(247,203))
	touch(Vector2i(247,202),"38")
	win("n12")
	march("50",Vector2i(23,29))
	hall()
	check(2 in s.order and 8 not in s.order,"旧版保留北取荆州")
	roundtrip("旧版北取荆州")
	march("00",Vector2i(237,160))
	touch(Vector2i(237,159),"1C")
	win("n13")
	check(e.at=="raid" and s.order==saved.order and not e.p.has("main"),"旧版合兵继续东进")
	army.state = saved
	march("00",Vector2i(241,226))

func legacy():
	var rec = ui.field.records
	for kind in ["last","inn","court","old","wu","end"]:
		fresh(58)
		if kind == "last":
			s.flags.erase("red_hare_received")
		s.flags.chapter_six = 10 if kind == "last" else (11 if kind in ["inn","court"] else 12)
		if kind not in ["last","inn"]:
			s.flags.luoyang_rest = true
		if s.flags.chapter_six == 12:
			s.flags.end_done = true
		if kind in ["wu","end"]:
			s.flags.wu = {"seen":[]}
		if kind in ["old","wu","end"]:
			check(not rec.valid(rec.snapshot()),"不接受已废止的结局或东征记录 "+kind)
			var file = rec.path(13)
			check(rec.write_document(file,rec.snapshot()),"构造不支持的测试档")
			check(rec.write_document(file+".bak",rec.snapshot()),"构造不支持的回退档")
			check(not rec.restore(13) and rec.read_summary(13).is_empty(),"禁止恢复或预览 "+kind)
			check(rec.erase(13),"清理测试档")
			continue
		var xp = s.xp
		check(rec.write(14),kind+" 旧档写入 "+rec.save_error)
		check(rec.restore(14),kind+" 旧档读入")
		check(not s.flags.has("wu") and xp == s.xp,"保留进度 "+kind)
		check(e.at == (kind if kind in ["inn","court"] else ""),"衔接 "+kind)
		if kind == "last":
			check(tally().get(80,0)==1,"旧档赤兔马补发")
			check(rec.write(14) and rec.restore(14) and tally().get(80,0)==1,"赤兔马只补一次")
			ui.campaign.after_battle(124,"win")
			check(s.flags.get("done_124",false) and ui.campaign.step==10,"洛阳前军")
			ui.campaign.after_battle(123,"win")
			read_all()
			check(e.at=="inn" and s.flags.get("done_123",false),"司马懿战后")
		ui.change(ui.Mode.FIELD)

func recruit():
	const Old = preload("res://game/wu/returning_generals.gd")
	var names := {}
	for post in Old.sites(army.db):
		for row in Old.regional(army,post[0]):
			names[army.who(row.id)] = row.id
	for who in ["曹操","司马懿","张辽"]:
		check(not names.has(who),"不野招 "+who)
	for who in ["李典","乐进","郭嘉","贾诩","荀彧"]:
		check(names.has(who),"可野招 "+who)
	if names.has("李典"):
		var id: int = names["李典"]
		ui.wu.enlist._accept(id,0)
		read_all()
		ui.wu.enlist._accept(id,0)
		read_all()
		check(army.surrendered(id) and (s.order+s.reserve).count(id)==1,"降将去重")
	for id in [135,177]:
		var town := "80" if id == 135 else "8C"
		var hall := "96" if id == 135 else "9A"
		ui.campaign.transfer_party([hall,Vector2i(7,7),town,Vector2i(22,7),Vector2i(225,91)])
		h.place_party(Vector2.UP)
		check(not e.inspect(),"错位不招 "+str(id))
		h.place_test(7,6)
		h.place_party(Vector2.UP)
		check(e.inspect(),"递信 "+str(id))
		read_all()
		if ui.field.current.has("ok"):
			ui.field.current.ok.call(0)
			read_all()
		check(s.members.has(str(id)) and not e.inspect(),"凭信唯一 "+str(id))
	check(not e.roster.dismiss(171),"张辽不可解雇")
	roundtrip("魏将满队")
	check(army.member(171).get("east_growth",false),"张辽成长")
	march("00",Vector2i(241,226))

func run():
	if not "FC2-Wu-Rewrite-Test" in OS.get_user_data_dir():
		printerr("请从 tests/east.sh 进入隔离目录")
		quit(2)
		return
	h = load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui = h.front
	e = ui.wu.east
	army = ui.field.army
	ui.field.records.folder="user://east-regression"
	ui.field.encounters=false
	detachments()
	legacy()
	for i in 3:
		prologue(i)
	rescue(false)
	rescue(true)
	recruit()
	old_river()
	for mask in 16:
		siege(mask)
	print("CHECKS ", checks, " FAILURES ", failures)
	quit(int(failures > 0))
