extends "res://tests/east_balance.gd"
## 独立战局对照。固定初始等级、装备档与随机种子，不改变正式难度和掉落。
const Guide = preload("res://game/battle/strategy_guide.gd")
const TRIALS := 20
var physical_team := false
var casts := {}

func order(u: Dictionary):
	var foes := b.live(1)
	foes.sort_custom(func(x,y):return x.iq>y.iq)
	var target: Dictionary = foes[0]
	var allies := b.live(0)
	var used := b.plans.values().map(func(cmd):return cmd.k)
	var skills := b.tactics()
	var own: Dictionary = b.buffs[0]
	var other: Dictionary = b.buffs[1]
	var acts := [34,33,53,20,19,18]
	if physical_team:
		acts.append_array([42,40,55,54,41])
	else:
		acts.append_array([59,56,5,10,15,4,9,14])
	for k in acts:
		if k not in skills or Guide.order_notice(b,k) or (k>20 and k not in [56,59] and k in used):
			continue
		if k != 34 and other.has(33):
			continue
		var to := {}
		match k:
			34:
				if not other.has(32) and not other.has(33) and not allies.any(b.controlled):
					continue
			33,53:
				if own.has(k) or b.round_no>2:
					continue
			18,19,20:
				var hurt := allies.filter(func(z):return z.hp*2<z.max_hp)
				if not hurt or k in used:
					continue
				to = b.targets(0,"spell",k).units.back() if hurt.size()>1 else hurt[0]
			42:
				if not b.city_siege or own.has(42) or u.iq<165:
					continue
			40:
				if own.has(k) or allies.size()<3:
					continue
			55:
				if own.has(40):
					continue
				allies.sort_custom(func(x,y):return x.ap*x.strength*b.hit_count(x)>y.ap*y.strength*b.hit_count(y))
				to = allies[0]
				if to.status.has(k):
					continue
			54,41:
				if target.status.has(k) or u.iq<170 or target.hp<2500 or 54 in used:
					continue
				to = target
			_:
				if u.iq<160:
					continue
				to = target if k>20 else b.targets(1,"spell",k).units.back()
		b.plans[u.slot]=b.choice("spell",to,k)
		return
	b.plans[u.slot]=b.choice("hit",target)

func trial(site, level: int, seed_value: int) -> Vector4:
	a.reset(true)
	a.rng.seed=seed_value
	s.chapter=6
	s.level=level
	s.xp=a.db.xp[level-1]
	s.tp=180
	s.flags={"chapter_six":12}
	if site is String:
		s.flags.east={"stage":"gate","water":true}
	var advisor := (256 if level<48 else 18) if physical_team else 8
	var ids := [2,11,70,123,5] if physical_team else [11,16,17,87,7]
	ids.append(advisor)
	party(ids,advisor)
	if site is String:
		cast.deploy(b,a,site)
	else:
		b.start(a,site,0)
	while not b.ended and b.round_no<=40:
		for u in b.live(0):
			order(u)
		b.turn()
		while b.step():
			if b.actor.get("side")==0 and b.tactic:
				casts[b.tactic]=casts.get(b.tactic,0)+1
	return Vector4(int(b.ended=="win"),mini(40,b.round_no),s.spent,b.sides[0].size()-b.live(0).size())

func _init():
	a.setup()
	cast.prepare()
	b.difficulty=2
	for pair in [[64,35],[83,40],[123,48],["n15",56],["n16",56],["n17",60],["n18",60]]:
		for mode in [true,false]:
			physical_team=mode
			casts.clear()
			var totals := Vector4.ZERO
			for i in TRIALS:
				totals+=trial(pair[0],pair[1],5400+i)
			print(pair," ","物理" if mode else "计策"," ",totals/TRIALS," ",casts)

	# 洛阳两阵独立补满，用第七章同一混编试打脚本核对三个难度。
	for diff in 3:
		b.difficulty=diff
		for group in [124,123]:
			var victories:=0
			for n in 30:
				a.reset(true)
				s.chapter=6
				s.level=48
				s.flags={"chapter_six":10}
				s.xp=a.db.xp[47]
				s.tp=180
				a.rng.seed=4090+n
				party([2,11,18,123,70,8],8)
				b.start(a,group,0)
				pilot.fight("luoyang",1+n%3)
				if b.ended=="win":
					victories+=1
			print("LO ",diff," ",group," ",victories)
	quit()
