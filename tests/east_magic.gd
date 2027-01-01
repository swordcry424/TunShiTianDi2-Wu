extends "res://tests/east.gd"
const EastBattles = preload("res://game/wu/east_battles.gd")
const Battle = preload("res://game/battle/battle.gd")
const Regions = preload("res://game/wu/wu_regions.gd")
const TOP := [5,10,15,20]

func top_only(k: int) -> bool:
	return k == 0 or k > 20 or k in TOP

func earlier_battles():
	fresh(50)
	var b = ui.field.fight
	var groups := 0
	var seen := {}
	for group in Battle.Troops.DETAILS:
		# 独立预览不带阶段标记，直接选兵力表档位。
		s.chapter = 1
		for threshold in [18,22,33,57,88]:
			if group >= threshold:
				s.chapter+=1
		if group < 0:
			s.chapter=4
			s.flags.changban = {}
		else:
			s.flags.erase("changban")
		var original: Array = Battle.Changban.FOES[group] if group < 0 else army.db.battles[group]
		b.start(army,group,0)
		var team: Array = b.sides[1]
		check(team.map(func(u):return u.id)==original.filter(func(id):return id!=0),"保留武将与阵位 "+str(group))
		var roles := []
		for u in team:
			if not u.has("troop_sheet"):
				continue
			var look: Dictionary = ui.field.paint._unit_sheet(u)
			roles.push_front(u.title)
			seen[u.title] = true
			var base: int = army.item(army.EnemyGear.slots(252,b.soldier_chapter(u.slot))[0]).power
			var damage: int = u.ap*b.hit_count(u)
			check(u.id==252 and u.title==u.battle_label and u.gear[0]==u.weaponId, "兵种资料 "+str(group))
			check(u.weapon==army.item(u.weaponId).type and damage<=base and damage*5>=base*4,"兵器分档 "+str(group)+u.title)
			check(look.poses.get_height()==32,"出招帧 "+u.title)
		check(roles==Battle.Troops.DETAILS[group],"队尾分兵 "+str(group))
		var saved: Dictionary=b.retry_snapshot()
		var enemy: Dictionary=team.back()
		b._clear_action()
		b._execute_order({"unit":enemy,"cmd":b.choice("hit",b.sides[0][0])})
		check(enemy.title in b.message and not b.strikes.is_empty(),"真实出招 "+str(group))
		b.restart_attempt(saved)
		check(b.sides[1].back().troop_sheet==enemy.troop_sheet,"重试造型 "+str(group))
		groups+=1
	check(seen.has_all(["骑兵","枪兵","弓兵","亲兵","水军"]),"陆战和水战兵种")
	check(Battle.Troops.role(-1,0,{},4,5)=="骑兵" and Battle.Troops.role(-1,2,{},4,5)=="弓兵"
		and Battle.Troops.role(-1,0,{"aboard":true},4,5)=="水军","巡逻地形")
	print("EARLY groups=",groups," roles=",seen.keys())

func run():
	if not "FC2-Wu-Rewrite-Test" in OS.get_user_data_dir():
		quit(2)
		return
	h=load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui=h.front
	e=ui.wu.east
	army=ui.field.army
	earlier_battles()
	fresh(58)
	ui.campaign.set_stage(11)
	e.p.stage="gate"
	var cast = ui.wu.cast
	cast.prepare()
	var b = ui.field.fight
	var old_skills := [1,9,13,16,36,31]
	check(EastBattles.patrol_skills(army,old_skills)==[5,10,15,20,36,31] and old_skills==[1,9,13,16,36,31],"野战升阶不改原表")
	var base = army.db.generals.duplicate(true)
	for key in EastBattles.DATA.data.waves:
		cast.deploy(b,army,key)
		for u in b.sides[1]:
			var look: String = {"弓兵":"archer","医官":"medic","步兵":"infantry","水军":"marines","亲兵":"guards","骑兵":"cavalry"}.get(u.name,"")
			check(u.get("troop_sheet","")==look,key+u.name+" 兵种造型")
			if look:
				var sheet: Dictionary = ui.field.paint._unit_sheet(u)
				check(is_same(sheet,cast.sheet(look)) and not u.has("wu_id"),key+u.name+" 独立兵种帧")
				if sheet.has("battle_only"):
					check(sheet.poses.get_size()==Vector2(240,32),key+u.name+" 五帧战斗图")
				else:
					check(sheet.flat.get_size()==Vector2(96,16) and sheet.poses.get_size()==Vector2(144,32),key+u.name+" 行走、攻击、倒地")
			var spells: Array = u.enemyMagic
			check(spells.size()==6 and spells.all(top_only),key+u.name+" 六槽计策")
			if u.name in ["徐盛","全琮"]:
				check(5 in spells and 10 in spells and u.sp>=b.rules.enemySP[10],key+u.name+" 火水")
			if u.name=="医官" or key=="n17" and u.name=="鲁肃":
				check(20 in spells,key+u.name+" 金仙")
	check(cast.waves.size()==23,"战役表只含新版二十三战")
	var area := {"region":Regions.JING}
	b.start(army,Battle.RANDOM_ENCOUNTER,0,area)
	check(b.sides[1][0].enemyMagic[0]==20,"荆州巡兵")
	area.old_battle=Vector2i(252,167)
	var veterans := 0
	for i in 32:
		b.start(army,Battle.RANDOM_ENCOUNTER,0,area)
		for u in b.sides[1]:
			if u.has("former_chapter"):
				veterans+=1
				check(u.enemyMagic.all(top_only),"旧将 "+u.title)
	check(veterans>0 and army.db.generals==base,"旧将原始计策不变")
	# 由引擎正常下令和扣费，确认地形、伤兵和难度下的实招。
	for level in 3:
		b.difficulty=level
		var seen := {}
		for key in ["n1","n15","sha"]:
			for i in 24:
				for id in s.order:
					army.replenish(id)
				cast.deploy(b,army,key)
				# 我方已施免击计，敌人须在计策和防御中选择。
				b.buffs[0][32]=2
				# 火攻先试满兵，随后模拟残兵，覆盖敌方优先补刀的选招路径。
				if key=="n1" and i >= 12:
					b.set_hp(b.live(0)[0], 500)
				if key=="sha":
					b.sides[1][0].hp=500
					b.sides[1][1].hp=500
				b.turn(true)
				while b.step():
					if b.actor.get("side")==1 and b.tactic in range(1,21):
						check(top_only(b.tactic) and b.tactic in b.actor.enemyMagic,key+" 敌方实招")
						seen[b.tactic]=true
				if seen.has({"n1":5,"n15":10,"sha":20}[key]):
					break
		print("CAST ",level," ",seen)
		check(seen.has_all([5,10,20]),"实战火神、水龙、金仙 "+str(level))
	s.flags.erase("east")
	b.start(army,Battle.RANDOM_ENCOUNTER,0,{"region":Regions.JING})
	check(b.sides[1][0].enemyMagic[0]==19,"非第七章巡兵不变")
	print("MAGIC CHECKS ",checks," FAILURES ",failures)
	quit(int(failures>0))
