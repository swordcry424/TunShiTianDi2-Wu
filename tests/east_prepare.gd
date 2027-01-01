extends "res://tests/east.gd"

func drill(town: String, door: Vector2i, goal: int, cost: int):
	var f = ui.field
	if town == "00":
		e.move("00", door)
		h.place_party(Vector2.LEFT)
		check(h.people.by_slot(e.COACH) != null and h.tile_flag(e.COACH_CELL) in range(8), "教头在岸边")
	else:
		ui.campaign.transfer_party(["P41-20", Vector2i(27,5), town, door, Vector2i(225,91)])
		h.place_party(Vector2.UP)
	h.gate_delay = 0
	ui.field_action(KEY_Z)
	check(f.current.get("id") == "train", town + " 柜台")
	if f.current.get("id") != "train":
		return
	var tr = f.training
	check(f.location.goal == goal and f.location.train == cost, town + " 训练档")
	check(("%d级" % goal) in tr._body and str(cost) in tr._body, town + " 显示等级和费用")
	var gold = s.gold
	s.gold = cost - 1
	check(army.training_offer(f.location) == 0x9c, town + " 金钱不足")
	if town == "00":
		var before = [s.level,s.xp,s.tp]
		f.accept()
		check(tr.line==0x9c and tr.ready,"岸边军资不足直接提示")
		tr.handle(true,false)
		check(ui.mode==ui.Mode.FIELD and s.gold==cost-1 and before==[s.level,s.xp,s.tp],"钱不够不扣款不升级")
		s.gold = gold
		h.gate_delay=0
		ui.field_action(KEY_Z)
		tr.handle(false,true)
		check(ui.mode==ui.Mode.FIELD and s.gold==gold and before==[s.level,s.xp,s.tp],"取消原地离开不扣款")
		f.fast_text=false
		h.gate_delay=0
		ui.field_action(KEY_Z)
		tr.handle(true,false)
	s.gold = gold
	var hp = army.member(s.order[0]).hp
	var origin = h.pos
	var facing = h.facing[0]
	var level = s.level
	var result_only := true
	var levels := []
	var sound_slot = h.sfx._turn
	f.accept()
	if town == "00":
		f.fast_text=true
		check(h.sfx.players[sound_slot].stream==h.sfx.clip(0x21) and h.sfx._turn!=sound_slot,"当场播放练武声")
		check(tr.ready and tr.line==0x2a and s.level==level+1 and h.bgm.training,"渡口确认后立即升级")
	else:
		check(tr.line==0x99 and "请进" in tr._body,town+" 城里照常进场")
	for i in 4000:
		if f.current.get("id") != "train":
			break
		if town == "00":
			result_only = result_only and tr.line in [0x2a,0x2b,0xa0,0x7d] and not ui.black.visible and h.pos==origin
			if tr.ready and tr.line==0x2a:
				levels.append(s.level)
				check(("%d级" % s.level) in tr._body,"逐级显示等级 "+str(s.level))
		if tr.ready:
			tr.handle(true,false)
		else:
			tr.advance(1./60.)
	check(ui.mode == ui.Mode.FIELD, town + " 训练结束")
	check(s.gold == gold - cost and s.level == goal and s.xp == army.db.xp[goal-1], town + " 扣款和经验")
	check(army.member(s.order[0]).hp == hp, town + " 保留当前兵力")
	check(army.training_offer(f.location) == 0x9d, town + " 达标不重复收费")
	if town == "00":
		check(result_only and levels==range(level+1,goal+1),"渡口只报逐级结果，无进场、黑屏和往返")
		check(h.pos==origin and h.facing[0]==facing and not h.bgm.training and h.bgm.current_track==h.bgm.field_track(),"读完留在教头面前，恢复行军曲")
		h.gate_delay=0
		ui.field_action(KEY_Z)
		f.accept()
		check(tr.line==0x9d and "训练所" not in tr._body,"满级不再指向训练所")
		tr.handle(true,false)
		check(ui.mode==ui.Mode.FIELD and s.gold==gold-cost,"满级一页退回且不收费")
	print("TRAIN ", town, " ", s.level, " ", s.gold, " ", s.xp)
	roundtrip(town + " 训练后")

func courses():
	fresh(48)
	var towns = army.db.town.duplicate(true)
	s.gold = 340000
	ui.field.fast_text = true
	check(State.training(s,0x80,towns[128]) == towns[128], "旧线训练不变")
	ui.campaign.set_stage(11)
	e.p.stage = "office"
	check(State.training(s,0x80,towns[128]) == towns[128] and towns[128].goal == 48 and towns[128].train == 60000, "改编前")
	e.p.stage = "alarm"
	check(State.training(s,0x80,towns[128]).goal==48, "长安仍练至48")
	e.p.stage = "meet"
	check(State.training(s,0x3c,towns[60]) == towns[60], "救援前")
	e.p.won = ["n1","n2","n3"]
	drill("3C",Vector2i(9,9),50,70000)
	e.p.stage = "ships"
	check(State.training(s,0x44,towns[68]) == towns[68], "樊城收复前")
	e.p.won.append("n8")
	drill("44",Vector2i(19,7),53,80000)
	e.p.stage = "raid"
	e.p.won.append("n12")
	check(State.training(s,0x38,towns[56]) == towns[56], "复荆州前")
	e.p.won.append("n13")
	drill("38",Vector2i(25,11),56,90000)
	e.p.stage = "gate"
	check(State.training(s,State.DOCK,{}).is_empty(),"牛渚前")
	e.p.won.append("n16")
	drill("00",Vector2i(304,219),60,100000)
	e.p.queue = State.gate_queue([])
	check(not e.coach_service(),"连战不可训练")
	check(s.gold == 0 and towns == army.db.town, "不修改城镇表")

func preparation():
	prologue(0)
	var f = ui.field
	var id = s.order[0]
	f.open_commands()
	f.dispatch(2)
	check(f.current.id == "members", "行军直接挑选武将")
	army.equip_set(id,false)
	army.stash(42)
	army.stash(43,6)
	army.stash(army.RED_HARE)
	army.stash(73,6)
	army.member(id).bag = [[73,1,false]]
	var stock = tally()
	f.accept()
	check(f.current.id == "equip" and f.current.extra.id == id, "个人配装")
	f.switch_wearer(1)
	check(f.current.extra.id == s.order[1], "切换武将")
	f.switch_wearer(-1)
	f.current.pos = 2 + army.slot(42)
	f.accept()
	var target = f.current.extra.refs.find_custom(func(i):return army.equipment_options(id)[i][0]==42)
	check(target >= 0, "手动选择护甲")
	f.current.pos = target
	f.accept()
	f.current.pos = 2 + army.TREASURE + 1
	f.accept()
	# 封侯后双剑也在辎重，按物品编号找赤兔马。
	var horse = f.current.extra.refs.find_custom(func(i):return army.equipment_options(id)[i][0]==army.RED_HARE)
	check(horse>=0,"赤兔马可选")
	f.current.pos = maxi(0,horse)
	f.accept()
	check(army.gear(id)[5] == army.RED_HARE, "自选第二宝物槽")
	f.back()
	f.back()
	f.back()
	var gear = s.order.map(func(k):return army.gear(k))
	check(42 in army.gear(id) and stock == tally(), "换装归入辎重")
	check(ui.mode == ui.Mode.FIELD and e.at == "fan", "整备后留在樊城")
	roundtrip("个人配装")
	check(stock == tally() and gear == s.order.map(func(k):return army.gear(k)), "存读保留配装")

func run():
	if OS.get_user_data_dir().get_file() != "FC2-Wu-Rewrite-Test":
		quit(2)
		return
	h = load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui = h.front
	e = ui.wu.east
	army = ui.field.army
	ui.field.records.folder="user://east-prepare"
	courses()
	preparation()
	print("PREPARE CHECKS ", checks, " FAILURES ", failures)
	quit(int(failures > 0))
