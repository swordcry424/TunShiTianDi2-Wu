extends "res://tests/east_walk.gd"
## 真正逐回合打完 23 场。测试队伍初始配装，切线与会师后用辎重换装，从包里用药和扎营。
var pilot
var retried := false

func prologue(path: int):
	super.prologue(path)
	pilot = preload("res://tests/east_pilot.gd").new(army,ui.field.fight)
	army.rng.seed = 7357
	s.level = 58
	s.xp = army.db.xp[57]
	for member in s.members:
		var id := int(member)
		var weapon: int = [0,33,62,67,71,60][army.officer(id).weapon]
		army.member(id).wear = [weapon,43,73,74].map(func(k):return [k,1,true])
		army.member(id).bag = [[95,9,false],[87,9,false],[98,6,false],[93,7,false]]
		army.replenish(id)
	skip = not "--counties" in OS.get_cmdline_user_args()
	ui.field.fight.difficulty = 0
	ui.field.xp_mult = 1
	ui.field.fast_text = true

func verify(at: String):
	super.verify(at)
	if failures or at not in ["rescue","forest","meet","sortie","southbound"]:
		return
	# 模拟玩家在重新取得操作权后使用「最强装备」，只取现有辎重。
	var stock := tally()
	for id in s.order:
		army.equip_set(id,true)
	check(stock==tally(),at+" 换装前后物品守恒")

func use_supply(item: int, target: int):
	for id in army.active():
		var j = army.bag(id).find_custom(func(row):return row[0]==item)
		if j >= 0:
			army.use_item(id,j,target,true)
			return
	check(false,"物资用尽 "+str(item))

func win(key: String, _retry := false):
	var f = ui.field
	var b = f.fight
	if not e.mid_chain():
		for id in s.order:
			if not army.standing(id):
				use_supply(98,id)
		if key=="n18":
			army.rest()
		elif key not in ["n1","n2","n3"]:
			use_supply(93,s.order[0])
		s.advisor = 8 if 8 in s.order else (7 if 7 in s.order else 18)
	var previous = e.p.won.duplicate()
	var xp = s.xp
	f.begin_combat(127)
	check(key == b.east_key and b.live(1).size()==5,"实战阵容 "+key)
	var snap = b.retry_snapshot()
	if e.mid_chain() and not retried:
		f.opening_turn(ui.wu.first_move())
		for u in b.sides[0]:
			b.set_hp(u,0)
		b.ended = "lose"
		f.settle()
		f.end_combat()
		check(f.combat and not b.ended and b.east_key==key and s.xp==xp and previous==e.p.won,"中阵败退续战")
		check(b.sides==snap.sides and s.spent==snap.state.spent,"续战双方兵力与策略点")
		retried = true
	var tries := 0
	while tries < 10:
		if tries:
			b.restart_attempt(snap)
		tries += 1
		pilot.fight(key, tries)
		if b.ended=="win":
			break
	print("FIGHT ",key," lv ",s.level," hp ",b.live(0).map(func(u):return u.hp)," turns ",b.round_no," attempts ",tries," result ",b.ended)
	check(b.ended=="win","未胜 "+key)
	if failures:
		return
	f.settle()
	f.end_combat()
	read_all()
	check(key in e.p.won and s.xp>xp,"实战结算 "+key)
