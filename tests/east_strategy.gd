extends "res://tests/east.gd"
const Guide = preload("res://game/battle/strategy_guide.gd")
const Chinese = preload("res://game/ui/chinese.gd")
const Feedback = preload("res://game/battle/battle_feedback.gd")
var b
var u: Dictionary
var v: Dictionary

func start(group := 123):
	fresh(60)
	s.advisor = 8
	b.difficulty = 2
	b.start(army,group,0)
	u = b.live(0)[0]
	v = b.live(1)[0]

func execute(who: Dictionary, action: String, target: Dictionary, k := 0):
	b._clear_action()
	b._execute_order({"unit":who, "cmd":b.choice(action,target,k)})

func learning():
	var levels := []
	for k in range(1,army.db.spells.size()):
		if k != 21:
			levels.append(army.spell(k).level)
	levels.sort()
	check(levels == range(1,61), "每级一项")
	var names := {}
	for id in range(1,257):
		var name: String = army.officer(id).get("name","")
		if not army.PERSONAL.data.has(name):
			continue
		names[name] = true
		var known: Array = army.skills(id, false, 60)
		check((30 in known) == (name in ["诸葛亮","庞统","徐庶"]),name+" 八卦")
		check((59 in known) == (name in ["诸葛亮","庞统","司马懿"]),name+" 落雷")
		check(not army.skills(id,true,60).any(func(k): return k in [40,45] or k > 52),name+" 行军")
		for level in range(1,61):
			s.level = level
			var new_skill: int = army.learned_at_level(id)
			var skills: Array = army.skills(id)
			var prior: Array = army.skills(id,false,level-1) if level>1 else [21]
			check(skills.filter(func(k):return k not in prior) == ([new_skill] if new_skill else []),name+str(level))
	check(names.size()==33,"33人")
	check(54 in army.skills(8,false,24) and 55 not in army.skills(8) and 55 in army.skills(256,false,35),"伏兵与倍击")
	for row in [[159,0],[160,10],[175,9],[180,8],[195,6],[205,5],[235,3],[240,4],[245,2],[254,2],[255,1]]:
		var school: int = army.OldGenerals.school(army.db,row[0])
		var skills: Array = army.skills_for_school(school,false,60)
		check(school==row[1] and (60 in skills)==(row[0]>=160) and 30 not in skills and 59 not in skills, "降将"+str(row[0]))
	var lang := Chinese.new()
	for key in ["hans","hant"]:
		lang.select(key)
		var supported: String = lang.pixel_font().get_supported_chars()
		var labels := Feedback.CRITICAL.duplicate()
		labels.append("伏兵再伤")
		labels.append_array(Guide.LABELS.values())
		labels.append_array(Feedback.LABELS.values())
		for k in range(1,army.db.spells.size()):
			labels.append(army.spell(k).name)
		for label in labels:
			var missing := ""
			for ch in lang.display(label):
				if ch.unicode_at(0)>127 and ch not in supported and ch not in missing:
					missing += ch
			check(missing.is_empty(), key+" "+label+" 缺字 "+missing)
	s.level=48
	s.form=9
	ui.field.records._restore_army(s.duplicate(true))
	check(s.form==0 and 30 not in army.skills(8),"旧档清除越级八卦")
	army.gain_exp(army.db.xp[57]-s.xp)
	check(29 in army.skills(8) and 30 not in army.skills(8),"58级静寂")
	army.gain_exp(army.db.xp[58]-s.xp)
	check(61 in army.skills(8) and 30 not in army.skills(8),"59级破甲")
	army.gain_exp(army.db.xp[59]-s.xp)
	check(30 in army.skills(8),"60级八卦")

func attack_rules():
	start()
	for group in b.jp.noControl:
		b.fixed=group
		check(not b.battle_blocks_spell(41) and b.battle_blocks_spell(42) and b.battle_blocks_spell(38) and b.battle_blocks_spell(39),"嘲骂开放"+str(group))
	for group in b.jp.noSpell:
		b.fixed=group
		check(b.battle_blocks_spell(41) and b.battle_blocks_spell(53),"禁计"+str(group))
	b.fixed=123
	v.ac=255
	u.ap=220
	check(41 not in b.rules.halfHit and 42 in b.rules.halfHit,"嘲骂无额外拦截")
	var normal: int = b.physical(u,v,16,0)
	b.magic(u,v,41,true)
	b.magic(u,v,41,true)
	var weakened: int = b.physical(u,v,16,0)
	check(b.combat_defense(v)==178 and v.ac==255 and weakened>normal,"减防不叠加")
	b.magic(u,v,42,true)
	var base: int = b.physical(u,v,16,0)
	check(base>weakened,"保留城防")
	b.fixed=-1
	check(b.physical(u,v,16,0)==base and b.combat_defense(v)==178,"野战减防")
	b.magic(u,{},40,true)
	check(b.physical(u,v,16,0)==base*3/2,"排击")
	b.magic(u,u,55,true)
	check(b.physical(u,v,16,0)==base*2,"倍击取高")
	var feedback = b.playback.feedback
	check(55 not in feedback.shown(u,u.slot,9,10) and 55 in feedback.shown(u,u.slot,10,10),"倍击到落点才显示")
	check(Feedback.unit_label(u.status,55,b.round_no,true)=="倍击 3","施计轮计入倍击")
	check(ui.field.paint._unit_effect_list(u)=="倍击3轮","部将详情显示剩余回合")
	b.magic(v,{},53,true)
	check(b.physical(u,v,16,0)==base,"减击")
	b.magic(u,v,54,true)
	b.magic(v,u,54,true)
	check(ui.field.paint._unit_effect_list(u)=="伏兵3轮　倍击3轮","同人正负状态并列")
	b.magic(v,u,57,true)
	b.magic(u,{},34,true)
	check(u.status.has(55) and not u.status.has(54) and v.status.has(54) and not b.buffs[1].has(53) and not b.buffs[0].has(57),"解策方向")
	b.round_no=2
	b.end_effects()
	check(u.status.has(55) and b.buffs[0].has(40),"第二轮保留")
	check(ui.field.paint._unit_effect_list(u)=="倍击2轮","解策后只显示保留的个人状态")
	b.magic(u,{},40,true)
	b.round_no=3
	b.end_effects()
	check(not u.status.has(55) and b.buffs[0].has(40) and not v.status.has(54),"第三轮末与刷新")
	check(ui.field.paint._unit_effect_list(u).is_empty(),"第三轮末个人状态消失")

func critical():
	start()
	var snap = b.retry_snapshot()
	u.weaponId=0x3b
	u.ap=140
	v.max_hp=60000
	for item in [88,91]:
		for tier in 6:
			u.crit=tier
			v.hp=v.max_hp
			army.member(u.id).bag=[[item,1,false]]
			execute(u,"item",v,item)
			check(u.crit==mini(5,tier+1) and b.strikes.size()==2 and b.strike_details[0].x==u.crit,"升档"+str([item,tier]))
			check(Feedback.CRITICAL[u.crit] in str(b.playback.pages),"会心战报")
	b.buffs[1][32]=true
	u.crit=2
	b.strike(u,v,1)
	check(u.crit==2,"免击")
	b.buffs[1].erase(32)
	b.buffs[1].form=9
	b.buffs[1].gate=2
	b.strike(u,v,1)
	check(u.crit==2,"闭门")
	b.buffs[1].gate=4
	u.ac=255
	var old_hp: int = u.hp
	b.strike(u,v,1)
	check(u.hp < old_hp and u.crit==3,"八卦反击沿用实际受击者")
	u.crit=2
	b.buffs[1].form=0
	v.hp=1
	army.member(u.id).bag=[[88,1,false]]
	execute(u,"item",v,88)
	check(b.queue.size()==1 and b.step() and u.crit==3,"转向继承")
	var kept := 0
	for i in 512:
		u.crit=5
		b._roll_critical(u)
		kept+=int(u.crit==5)
	check(kept>205 and kept<307,"自然五档有升有落")
	b.set_hp(u,0,true)
	check(u.crit==0,"阵亡清零")
	b.set_hp(u,400)
	check(u.crit==0,"复活从零开始")
	b.restart_attempt(snap)
	check(b.live(0)[0].crit==0,"重试清零")
	start()
	u.ap=200
	u.weaponId=0x3b
	v.max_hp=60000
	v.hp=60000
	b.magic(v,v,58,true)
	b.magic(u,u,58,true)
	b.magic(u,v,54,true)
	army.member(u.id).bag=[[88,1,false]]
	execute(u,"item",v,88)
	check(b.strike_details.size()==2 and b.strike_details.all(func(x): return x.y > 0),"伏兵逐击")
	ambush_frames(60000)
	check(b.queue.size()==1 and b.step() and b.actor==v and b.queue.is_empty() and b.strikes.size()==1,"双击只反击一次")

func ambush_frames(before: int):
	var fx = ui.battlefield.strike
	fx.prepare()
	var play = b.playback
	for j in b.strikes.size():
		var swing: Array = play.swings[j]
		var direct: int = b.strikes[j].y - b.strike_details[j].y
		var extra: int = b.strike_details[j].y
		var first: int = swing[2]
		var second: int = swing[4]
		check(extra == mini(direct/2, before-direct) and extra>0,"伏兵按剩余兵力截断")
		fx.sample(b,true,0.,first-1)
		check(v.hp+fx.pending_loss==before and fx.damage==0,"出手前兵力")
		fx.sample(b,true,0.,first)
		before-=direct
		check(v.hp+fx.pending_loss==before and fx.damage==direct and not fx.ambush_hit,"首段扣兵与飘字")
		var line := "损失%d兵" % direct
		var report: String = play.text_at(first,"")
		check(line in report and "伏兵再伤" not in report,"首段只报本击")
		fx.sample(b,true,0.,second-1)
		check(v.hp+fx.pending_loss==before and fx.damage==0,"伏兵前短暂停顿")
		fx.sample(b,true,0.,second)
		before-=extra
		check(v.hp+fx.pending_loss==before and fx.damage==extra and fx.ambush_hit,"伏兵扣兵与飘字")
		report=play.text_at(second,"")
		check(line in report and "伏兵再伤%d兵" % extra in report,"两段战报同屏")
		var duration: float = (play.ticks-play.saved_ticks)/60. / ui.field.NORMAL_ACTION_SPEED
		var gap: float = play._event_time(second,duration,true,false)-play._event_time(first,duration,true,false)
		check(absf(gap-.5)<.02,"普通战速两段间隔 "+str(gap))
	check(before==v.hp,"逐段兵力与战果一致")

func ambush_timing():
	var normal_loss := 0
	var ticks := 0
	for mode in ["plain","both","finish","one"]:
		start()
		u.ap=200
		u.weaponId=1
		v.max_hp=60000
		v.hp=60000 if mode in ["plain","both"] else (normal_loss+1 if mode=="finish" else 1)
		if mode!="plain":
			v.status[54]=true
		var before: int=v.hp
		b._clear_action()
		b.actor=u
		b.victim=v
		b.strike(u,v,0,false,false,true)
		check(b.strikes.size()==1 and b.strikes[0].y==before-v.hp and v.hp<before,"单击 "+mode)
		if mode=="plain":
			normal_loss=before-v.hp
			ticks=b.playback.ticks
		elif mode=="both":
			ambush_frames(before)
			check(before-v.hp==normal_loss+normal_loss/2,"伏兵不改变总伤")
			check(b.playback.ticks==ticks,"加速和总攻不增加演出帧")
			var f=ui.field
			var was_fast: bool=f.fast
			f.combat=true
			f.go("play","",[],Callable())
			for fast in [false,true]:
				for rush in [false,true]:
					f.fast=fast
					f.rush=rush
					var duration: float=f.action_duration()
					if fast or rush:
						var scale_time := (.23/4. if rush else .23) if fast else .36/2.
						check(is_equal_approx(duration,ticks/60.*scale_time),"加速或总攻用时不变")
					var hits := []
					var fx=ui.battlefield.strike
					for frame in ceili(duration*60.):
						f.timer=duration-frame/60.
						fx.sample(b,true,0.,f.playback_tick(),rush,f.timer)
						if fx.damage and fx.ambush_hit not in hits:
							hits.append(fx.ambush_hit)
					check(hits==[false,true],"战速分段 "+str([fast,rush]))
					f.timer=duration
					f.advance(1./60.)
					var scale := 1. if fast or rush else .9
					check(is_equal_approx((duration-f.timer)*60.,scale),"战速 "+str([fast,rush]))
			f.pages.pop_back()
			f.combat=false
			f.rush=false
			f.fast=was_fast
			f.timer=0.
		elif mode=="finish":
			ambush_frames(before)
			check(v.hp==0 and b.strike_details[0].y==1 and b.playback.pages.back()[0]>b.playback.swings[0][4],"伏兵最后一兵才退场")
		else:
			check(b.strike_details[0].y==0 and "伏兵再伤" not in str(b.playback.pages),"直接击退不再追伤")

func forced():
	start()
	s.flags.east = {"stage":"forest"}
	s.order = [2,9,7]
	s.advisor=7
	for id in s.order:
		if not str(id) in s.members:
			e.roster.join(id)
		army.replenish(id)
	ui.wu.cast.prepare()
	ui.wu.cast.deploy(b,army,"n3")
	var guan: Dictionary = b.live(0).filter(func(z):return z.id==2)[0]
	army.member(2).bag=[[88,1,false]]
	execute(guan,"item",b.live(1)[0],88)
	check(guan.crit==5,"临沮剧情五档")
	s.flags.east.stage="meet"
	ui.wu.cast.deploy(b,army,"n4")
	check(b.live(0)[0].crit==0 and not b.forced_critical(2,0),"下阵取消奋战")


func magic_rules():
	start()
	check(b.tactical_damage(59,255,8,0,0)==7969,"落雷")
	check(b.tactical_damage(56,255,8,0,0,2)==2590,"火船侧翼")
	b.near_water=false
	check(not b.eligible(56) and b.eligible(59),"地形")
	b.near_water=true
	for unit in b.live(1):
		unit.max_hp=60000
		unit.hp=60000
	b.magic(u,b.sides[1][1],56,true)
	check(b.group_spell.targets==[5,6,7],"火船三位")
	b.magic(u,v,56,true)
	check(b.group_spell.targets==[5,6],"火船边位")
	b.set_hp(b.sides[1][1],0)
	b.magic(u,v,56,true)
	check(b.group_spell.targets==[5],"空位不补")
	v.status[46]=true
	b.magic(u,v,59,true)
	check(b.spell_reflections==1 and b.victim==u,"落雷策返")
	start()
	s.spent=0
	check(Guide.order_notice(b,45)!="","满谋略")
	s.spent=56
	execute(u,"spell",{},45)
	check(s.spent==16 and "恢复40" in str(b.playback.pages),"智复战报")
	b.magic(u,{},45)
	check(s.spent==16 and Guide.order_notice(b,45)!="","一阵一次")
	var amount: int = b.heal_amount(20,u,1)
	b.magic(v,{},57,true)
	check(b.heal_amount(20,u,1)==amount/4 and b.heal_amount(52,u,1)==400,"截粮")
	b.set_hp(u,1)
	army.member(u.id).bag=[[84,1,false]]
	b.use_bag(u,u,84)
	check(u.hp==1+b.Items.amount(84)/4,"截粮药品")
	s.spent=army.capacity()-11
	check(Guide.order_notice(b,20)!="" and b.rules.enemySP[20]==12,"金仙11点不足")
	s.spent-=1
	b.magic(u,u,20)
	check(army.available()==0,"金仙扣12")
	v.sp=11
	b.magic(v,v,20)
	check(v.sp==11,"敌军不足")
	v.sp=12
	b.magic(v,v,20)
	check(v.sp==0,"敌军金仙扣12")
	s.spent=0
	b.magic(u,{"all":true,"side":0},20)
	check(s.spent==12,"全军金仙只扣一次")
	b.start(army,124,0)
	check(s.spent==12 and not b.restore_notice(),"下阵重置智复次数")
	for unit in b.live(1):
		unit.status[46]=true
	b.buffs[1][33]=true
	b.magic(b.live(0)[0],b.live(1)[0],59,false,false,true)
	check(not b.spell_success and not b.spell_reflections,"免策先于策返")
	check(b.tactical_damage(59,255,8,0,0,1,true)==3985,"减策减落雷")
	check(b.tactical_damage(14,255,8,0,0,1,false,0,true)==1634,"原剧情火攻独立威力")

func formation_terrain():
	start(79)
	for form in 10:
		b.buffs[0].form=form
		for other in 10:
			b.buffs[1].form=other
			for slot in 5:
				var fighter=b.sides[0][slot]
				fighter.speed=180
				var preview:=Guide.factors(b.rules,form,slot,other)
				var speed:=Guide.Form.turn_speed(b.rules,form,slot,180)
				var outgoing:=roundi(preview.x*65536)
				var incoming:=roundi(preview.y*65536)
				var enemy:=Guide.factors(b.rules,other,slot,form)
				var expected: int=b.mul(outgoing,roundi(enemy.y*256))
				var reverse: int=b.mul(incoming,roundi(enemy.x*256))
				for land in [0,1,3,6,11,31]:
					b.terrain=land
					check(b.formation_damage(65536,0,slot,slot)==expected and b.formation_damage(65536,1,slot,slot)==reverse
						and (form!=4 or speed==180) and b.initiative(fighter,2)==mini(255,b.mul(speed,b.rules.tempo[0][2])),
						"双方阵形与预览一致 "+str([form,other,slot,land]))

func sword_fight(wear := true):
	start(79)
	army.grant_twin_swords()
	if wear:
		army.equip_stock(u.id,army.TWIN_SWORDS,5)
	u.weaponId=33
	u.strength=240
	u.ap=200
	u.iq=255
	army.member(u.id).bag=[[88,2,false]]
	for enemy in b.live(1):
		enemy.hp=1
		enemy.iq=1
	army.rng.seed=111
	b.buffs[0].form=5

func twin_swords():
	sword_fight(false)
	var huang: Dictionary=b.live(0).filter(func(unit):return unit.id==70).front()
	army.equip_stock(huang.id,army.TWIN_SWORDS,4)
	huang.weaponId=army.LI_GUANG_BOW
	huang.ap=army.item(huang.weaponId).power
	b.magic(huang,huang,58,true)
	execute(v,"hit",huang)
	check(b.queue.size()==1 and b.queue[0].cmd.action=="counter","黄忠受击发动反击")
	check(b.step() and b.actor==huang and not b.fielded(v) and b.strikes.size()==1,"黄忠反击一箭击破")
	check(b.live(1).size()==4 and b.queue.is_empty(),"反击击破不触发双剑")
	huang.crit=0
	army.member(huang.id).bag=[[88,1,false]]
	b.sides[1][2].hp=99999
	execute(huang,"item",b.sides[1][1],88)
	check(b.step() and b.pursuing and huang.crit==2,"反击后主动服丹仍可追击升档")
	check(b.step() and not b.pursuing and b.actor==huang and b.queue.is_empty(),"保留黄忠原本的第二箭")
	sword_fight(false)
	execute(u,"item",v,88)
	check(not b.fielded(v) and b.queue.is_empty(),"双剑在辎重不生效")
	sword_fight()
	execute(u,"hit",v)
	check(not b.fielded(v) and b.step() and b.pursuing and b.strikes.size()==1,"普通攻击击破追击")
	for tier in [0,3]:
		sword_fight()
		u.crit=tier
		var order := [3,4,0,1,2]
		b.queue=[{"unit":u,"cmd":b.choice("item",b.sides[1][3],88)}]
		for i in 5:
			check(b.step() and b.victim.slot==order[i] and not b.fielded(b.victim),"会心丹按阵位追击 "+str(i))
			check(u.crit==mini(5,tier+i+1) and b.strike_details[0].x==u.crit,"会心逐次升档 "+str(i))
			check(b.playback.is_item==(i==0) and ("雌雄双剑" in b.playback.pages[0][1])==(i>0),"只服一次丹，战报显示追击")
		check(b.ended=="win" and b.queue.is_empty() and army.bag(u.id)==[[88,1,false]],"第三至五档封顶，整轮只用一丹")
	sword_fight()
	b.sides[1][1].hp=0
	b.sides[1][2].hp=99999
	u.weaponId=0x3b
	execute(u,"item",v,88)
	check(b.step() and b.victim.slot==2 and u.crit==2 and b.strikes.size()==1,"略过空位，双击武器只追一次")
	check(b.step() and not b.pursuing and b.queue.is_empty(),"保留原武器第二击，未击破不续追")
	sword_fight()
	execute(u,"item",v,88)
	b.buffs[1][32]=true
	check(b.step() and b.queue.is_empty() and u.crit==1,"免击阻断，不升档")
	for k in [5,59]:
		sword_fight()
		b.queue=[{"unit":u,"cmd":b.choice("spell",v,k)}]
		for i in 5:
			check(b.step() and b.tactic==k and b.victim.slot==i and not b.fielded(b.victim),"单体原计追击 "+str(k)+" "+str(i))
			check(s.spent==army.spell(k).cost and b.pursuing==(i>0),"原计只扣一次谋略")
		check(b.ended=="win","计策追至全灭")
	sword_fight()
	b.sides[1][1].status[46]=true
	execute(u,"spell",v,5)
	check(b.step() and b.spell_reflections==1 and b.queue.is_empty(),"策返阻断追击")
	for k in [5,56]:
		sword_fight()
		b.near_water=true
		b.sides[1][4].hp=99999
		execute(u,"spell",v if k==56 else {"all":true,"side":1},k)
		check(not b.fielded(v) and b.live(1).size()>0 and b.queue.is_empty(),"群体计策不触发 "+str(k))
	sword_fight()
	b.magic(u,v,35,true)
	check(not b.fielded(v) and b.queue.front().cmd.k==35,"暗杀计追击沿用原计")

func run():
	if not "FC2-Wu-Rewrite-Test" in OS.get_user_data_dir():
		quit(2)
		return
	h=load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui=h.front
	e=ui.wu.east
	army=ui.field.army
	b=ui.field.fight
	ui.field.records.folder="user://east-strategy"
	start()
	learning()
	attack_rules()
	critical()
	twin_swords()
	formation_terrain()
	ambush_timing()
	forced()
	magic_rules()
	opponents()
	rally_rules()
	armor_rules()
	new_orders()
	print("STRATEGY CHECKS ",checks," FAILURES ",failures)
	quit(int(failures>0))

# 不改敌方技能或分数，按真实战役六槽进入极难敌将的出手入口。
func opponents():
	var cases := [[109,"许褚",41],[34,"曹仁",53],[18,"田丰",54],[59,"庞德",55],
		[100,"曹真",40],["n16","徐盛",56],["n17","吕蒙",57],[115,"司马师",45],
		[114,"典满",58],[115,"司马懿",59]]
	var tested := 0
	for row in cases:
		start()
		if row[2]==41:
			s.order=[8,12,18,5,70,123]
			army.replenish(12)
		for id in s.order:
			army.member(id).wear=[[65,1,true],[43,1,true],[73,1,true],[74,1,true]]
		if row[0] is String:
			ui.wu.cast.prepare()
			ui.wu.cast.deploy(b,army,row[0])
		else:
			b.start(army,row[0],0)
		var actor: Dictionary = b.live(1).filter(func(z):return z.title==row[1])[0]
		var k: int = row[2]
		var target: Dictionary = b.live(0)[0]
		match k:
			41:
				# 残兵普攻乏力，选择低智高防目标为队友破防。
				actor.hp=actor.max_hp/4
				target=b.live(0).filter(func(z):return z.id==12)[0]
			45:
				for ally in b.live(1):
					ally.sp=0
			57:
				for ally in b.live(0):
					ally.hp=ally.max_hp*2/3
				b.buffs[0][32]=true
				b.enemy_squad.healer=target.slot
			58:
				b.enemy_squad.weapons=1.
				b.enemy_squad.pressed=actor.slot
		var label: String = row[1]+army.spell(k).name
		var before: int = actor.sp
		execute(actor,"enemy",{})
		tested+=1
		print("EXPERT ",row[0]," ",label," -> ",b.tactic," ",b.message)
		check(b.tactic==k and k in actor.enemyMagic,label+" 极难出招")
		if k==45:
			var total := 0
			for ally in b.live(1):
				total+=ally.sp
			check(total==40 and b.buffs[1].has(45) and b.opponent(actor).k!=45,"敌军智复共40")
		else:
			check(before-actor.sp==b.rules.enemySP[k],label+" 扣费")
		if k==41:
			check(b.spell_target==target,"嘲骂选择智低目标")
			b.magic(actor,target,41,true)
			check(b.combat_defense(target)==target.ac*7/10,"敌军嘲骂实际减防")
			for ally in b.live(0):
				ally.status[41]=true
			check(b.opponent(actor).action=="hit","不重复减防")
			target.status.erase(41)
			actor.sp=3
			check(b.opponent(actor).action=="hit","不足4点改普攻")
		elif k==56:
			b.near_water=false
			actor.sp=before
			check(b.opponent(actor).k!=56,"陆战不用火船")
		elif k==59:
			for ally in b.live(0):
				ally.status[46]=true
			check(b.opponent(actor).k!=59,"回避策返")
		if k!=45:
			b.buffs[0][33]=true
			actor.sp=before
			check(b.opponent(actor).k!=k,label+" 不撞免策")
	check(tested==10,"十项极难出招")

func rally_rules():
	start()
	var ally: Dictionary = b.live(0)[1]
	ally.status={36:true,37:true}
	s.spent=0
	b.queue=[{"unit":u,"cmd":b.choice("spell",ally,60)},{"unit":ally,"cmd":b.choice("guard")}]
	check(b.step() and b.spell_success and "定心" in str(b.playback.pages),"定心战报")
	check(ally.status=={60:3} and s.spent==6 and b.step() and ally.guard,"解疑心离间，保留未执行的指令")
	for k in [36,37]:
		check(Guide.preview(b,u,k,ally).value==0.,"定心免疫预览")
		b.magic(v,ally,k,true)
		check(not b.spell_success and not ally.status.has(k),"定心实际阻挡"+str(k))
	for k in [38,39]:
		b.magic(v,ally,k,true)
		b.magic(u,ally,60,true)
		check(ally.status.has(k),"不解不挡"+str(k))
		ally.status.erase(k)
	b.magic(u,{},34,true)
	check(ally.status.has(60),"己方解策保留定心")
	b.magic(v,{},34,true)
	check(not ally.status.has(60),"对方解策清定心")
	b.magic(u,u,60)
	check(u.status.has(60),"可提前定心自己")
	b.round_no=2
	b.magic(u,u,60)
	for turn in [2,3,4]:
		b.round_no=turn
		b.end_effects()
		check(u.status.has(60)==(turn<4),"刷新三回合"+str(turn))
	b.magic(v,u,36,true)
	check(u.status.has(36),"到期可以再中疑心")
	b.queue.clear()
	b.magic(ally,u,60,true)
	check(b.queue.is_empty(),"已行动不追加行动")
	b.buffs[1][33]=true
	b.magic(u,ally,60)
	check(not b.spell_success,"免策挡定心")
	b.buffs[1].erase(33)
	b.buffs[0].form=8
	b.magic(u,ally,60)
	check(not b.spell_success,"静寂阻止定心")
	b.buffs[0].form=0
	s.spent=army.capacity()-5
	b.magic(u,ally,60)
	check(army.available()==5 and not b.spell_success,"5点不能定心")
	check(60 not in army.skills(8,false,15) and 60 in army.skills(8,false,16),"紧接疑心习得定心")
	for id in [15,87,174]:
		check(60 not in army.skills(id,false,60),"保留进攻型军师差异"+str(id))

func armor_rules():
	start()
	var defenders: Array = b.live(1)
	b.set_hp(defenders[0],0)
	var second: Dictionary = defenders[1]
	second.ac=255
	b.magic(u,second,41,true)
	check(Guide.summary(b,u,61).value>0,"敌首退场仍可破甲")
	b.magic(u,{},61,true)
	check(b.spell_success and b.live(1).all(func(z):return z.status.has(41)),"全体破甲")
	check(not defenders[0].status.has(41) and b.combat_defense(second)==178,"退场不补，嘲骂不叠加")
	b.magic(u,second,41,true)
	check(b.combat_defense(second)==178 and not b.buffs[0].has(42),"破甲后再嘲骂仍有城防")
	b.magic(second,{},34,true)
	check(not b.live(1).any(func(z):return z.status.has(41)),"解策清破甲")
	b.buffs[1][33]=true
	b.magic(u,{},61,false,false,true)
	check(not b.spell_success,"免策挡破甲")
	b.buffs[1].erase(33)
	for foe in b.live(1):
		foe.iq=180
	u.iq=180
	var partial := false
	for i in 12:
		s.spent=0
		execute(u,"spell",{},61)
		var hit: int=b.live(1).filter(func(z):return z.status.has(41)).size()
		if hit>0 and hit<b.live(1).size():
			partial=true
			check(s.spent==24 and "防御降低三成" in str(b.playback.pages),"破甲逐将命中只扣一次")
			break
		b.magic(second,{},34,true)
	check(partial,"破甲独立判定")

func new_orders():
	start(43)
	var lu: Dictionary = b.live(1)[0]
	var helper: Dictionary = b.live(1).filter(func(z):return z.id==59).front()
	lu.status[36]=true
	execute(helper,"enemy",{})
	check(b.tactic==60 and lu.status.has(60) and not b.controlled(lu),"极难张济解救吕布")
	b.live(1)[1].status[36]=true
	b.live(1)[2].status[37]=true
	check(b.opponent(helper).k==34,"多人中计优先解策")
	for z in b.live(1):
		z.status.clear()
	lu.status[39]=true
	check(b.opponent(helper).k!=60,"缚杀不浪费定心")
	lu.status.clear()
	for z in b.live(0):
		z.status[60]=3
	check(b.opponent(helper).k!=37,"敌人回避定心者")
	start(43)
	helper=b.live(1).filter(func(z):return z.id==57).front()
	for k in [36,37]:
		b.enemy_squad.observe_player(u,b.choice("spell",v,k),v,{},b.round_no)
	var cmd: Dictionary = b.opponent(helper)
	check(cmd.k==60 and cmd.target.id==67,"李傕观察连续控制后提前保护吕布")
	start(100)
	var general: Dictionary = b.live(1).filter(func(z):return z.id==179).front()
	for z in b.live(0):
		z.ac=235
		z.iq=80
	for z in b.live(1):
		z.hp=z.max_hp
	b.buffs[1][40]=3
	var before: int=general.sp
	execute(general,"enemy",{})
	check(b.tactic==61 and general.sp==before-24,"极难曹真用破甲")
	for z in b.live(0):
		z.status[41]=true
	check(b.opponent(general).k!=61,"敌人不重复破甲")
