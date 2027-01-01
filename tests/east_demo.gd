extends "res://tests/east.gd"
## 仅在内存建立试用队伍，玩家可自行保存到隔离档。等级与补给均不写入剧情。
func equip_team():
	for key in s.members:
		var id := int(key)
		var weapon: int = [0,33,62,67,71,60][army.officer(id).weapon]
		if not weapon:
			continue
		army.member(id).wear = [weapon,43,73,74].map(func(i):return [i,1,true])
		army.member(id).bag = [[95,6,false],[87,6,false],[98,4,false],[93,5,false]]
		army.replenish(id)
	s.gold = 300000

func scenario(name: String):
	fresh(48 if name == "start" else 60)
	s.flags.rift_letter = true
	s.flags.red_hare_received = true
	s.flags.bagua_done = true
	s.flags.done_122 = true
	s.flags.pass_burned = true
	s.flags.dam_open = true
	s.flags.done_123 = true
	s.flags.done_124 = true
	s.advisor = 8
	ui.campaign.set_stage(11)
	equip_team()
	if name in ["luoyang", "start"]:
		for id in State.JING:
			if not s.members.has(str(id)):
				for k in [[0,33,62,67,71,60][army.officer(id).weapon],43,73,74]:
					army.stash(k)
		army.stash(army.RED_HARE)
		e.move("8C",Vector2i(24,43),Vector2i(287,121))
		return
	army.grant_twin_swords()
	e.roster.join(171)
	army.member(171).east_growth = true
	s.flags.chapter_six = 12
	s.flags.luoyang_rest = true
	e.p.stage = "depart"
	e.depart()
	if name == "fan":
		equip_team()
		army.stash(army.RED_HARE)
		army.stash(42)
		return
	read_all()
	e.p.erase("main")
	if name=="xiangyang":
		e.p.stage="meet"
		e.p.won=State.MAIN.slice(0,3)
		e.switch([2,171,11,18,123,8],8)
		equip_team()
		e.move("00",Vector2i(204,168))
		h.place_party(Vector2.LEFT)
		h.refresh()
		return
	if name=="retake":
		e.p.stage="ships"
		e.p.won=State.MAIN.slice(0,State.MAIN.find("n9"))
		e.switch([2,11,18,123,70,8],8)
		equip_team()
		e.move("00",Vector2i(241,231))
		return
	e.p.stage = "gate"
	e.switch([2,11,18,123,70,8],8)
	equip_team()
	e.p.won=State.MAIN.slice(0,State.MAIN.find("n17"))
	if name == "gate":
		e.move("00",Vector2i(311,229))
		return
	e.p.won.append_array(State.COUNTIES+["n17"])
	e.p.queue = State.gate_queue([])
	e.p.stage = "palace"
	e.move("37",Vector2i(22,9),Vector2i(311,228))

func run():
	if OS.get_user_data_dir().get_file() not in ["FC2-Wu-Rewrite-Test", "FC2-Wu-Playtest"]:
		quit(2)
		return
	h=load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui=h.front
	e=ui.wu.east
	army=ui.field.army
	var args := OS.get_cmdline_user_args()
	scenario(args[0] if args.size() else "fan")
	check(ui.field.records.valid(ui.field.records.snapshot()),"试玩存档")
	print("DEMO ",e.code," ",e.at," ",e.pos," level ",s.level," ",OS.get_user_data_dir())
	if "--check" in args:
		quit(failures)
		return
	if "--capture" in args:
		await capture()

func shot(label: String):
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(OS.get_user_data_dir()+"/"+label+".png")

func capture():
	if e.at == "ships":
		ui.field.fast_text = true
		await shot("fan_north")
		e.move("44",Vector2i(15,27),Vector2i(241,230))
		await shot("fan_guide")
		ui.field_action(KEY_Z)
		await shot("fan_greeting")
		read_all()
		check(e.at=="strategy" and ui.field.current.get("rows",[])==["先平四郡","直取建业"],"樊城进殿议事")
		await shot("fan_choice")
		quit(failures)
		return
	if e.at == "meet":
		await shot("xiangyang_gate")
		h.gate_delay=0
		h.walk(Vector2.LEFT,h.step_seconds(),1)
		await shot("xiangyang_words")
		read_all()
		for i in 500:
			if ui.field.current.get("id")=="battle":
				break
			await process_frame
		var b=ui.field.fight
		check(b.city_siege and b.east_key=="xiangyang","襄阳实机攻城")
		await shot("xiangyang_battle")
		print("XIANGYANG ",b.city_siege," ",b.sides[1].map(func(u):return [u.name,u.hp]))
		quit(failures)
		return
	if e.at == "fan":
		read_all()
		check(ui.mode == ui.Mode.FIELD, "樊城自由行动")
		await shot("fan")
		ui.field.open_commands()
		ui.field.current.pos = 2
		ui.field.accept()
		ui.field.accept()
		await shot("personal")
		quit(failures)
		return
	await shot("city")
	e.move("3A",Vector2i(7,10))
	e.arrived(true)
	ui.reveal()
	await shot("palace")
	e.landed()
	read_all()
	for i in 400:
		if ui.field.current.get("id") == "battle":
			break
		await process_frame
	await shot("combat")
	print("SCREEN ",ui.field.current.get("id")," ",ui.field.fight.sides[1].map(func(u):return [u.title,u.hp]))
	quit(failures)
