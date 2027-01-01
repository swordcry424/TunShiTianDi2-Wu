extends RefCounted
## 按回合调用原战斗命令，保留战斗内的判定、消耗和敌方决策。
const State = preload("res://game/wu/east_state.gd")
var auto := preload("res://game/battle/auto_retry.gd").new()
var chosen: Dictionary
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")

var a: Army
var b: Battle
func _init(army, battle):
	a = army
	b = battle

func plan(action: String, to: Dictionary, k: int):
	b.plans[chosen.slot] = b.choice(action,to,k)

func fight(key: String, attempt: int):
	var first: bool = key == "n9"
	# 未引水的夷陵试完一轮常规打法，建业城门试完两轮后，改由高智将优先防火神计。
	var ward_fire: bool = (key == "n5" and attempt > 3 and not a.state.flags.east.water
			or key == "n17" and attempt > 6)
	var surprise: bool = key in ["wu","n14"]
	b.initiative_bonus = first
	auto.attempts = attempt
	while not b.ended and b.round_no <= 80:
		if not surprise:
			for u in b.live(0):
				chosen = u
				var fallen = b.sides[0].filter(func(v):return v.hp==0)
				var supplies = a.bag(u.id).map(func(row):return row[0])
				if fallen and 98 in supplies and not b.plans.values().any(func(cmd):return cmd.k==98):
					plan("item",fallen[0],98)
				elif a.available() + 40 <= a.capacity() and 45 in b.tactics() and not b.buffs[0].has(45) and not b.plans.values().any(func(cmd):return cmd.k == 45):
					plan("spell",{},45)
				elif a.available() < 26 and 95 in supplies and not b.plans.values().any(func(cmd):return cmd.k==95):
					plan("item",u,95)
				elif key in ["n17", "n18"] and attempt > 3 and u.iq >= 200 and 31 in b.tactics() and b.available_tp() >= a.spell(31).cost and not b.buffs[0].has(31) and not b.plans.values().any(func(cmd):return cmd.k == 31):
					plan("spell",{},31)
				elif (ward_fire and u.iq >= 190 and not b.buffs[0].has(33) and 33 in b.tactics()
						and b.available_tp() >= a.spell(33).cost and not b.plans.values().any(func(cmd):return cmd.k == 33)):
					plan("spell",{},33)
				elif key not in State.COUNTIES and 30 not in b.tactics() and opening_plan(u,attempt):
					continue
				elif key not in State.COUNTIES and b.round_no <= 2 and u == b.live(0)[0] and b.live(0).size()==5 and 30 in b.tactics() and b.buffs[0].form != 9 and b.available_tp()>=48:
					plan("spell",b.live(0).back(),30)
				elif b.city_siege and key not in State.COUNTIES and u.iq >= 190 and not b.buffs[0].has(42) and 42 in b.tactics() and b.available_tp() >= 8 and not b.plans.values().any(func(cmd):return cmd.k == 42):
					plan("spell",b.default_spell_target(42),42)
				elif key in State.COUNTIES and u.hp*2 < u.max_hp and 87 in supplies:
					plan("item",u,87)
				elif key in State.COUNTIES:
					plan("hit",b.live(1)[0],0)
				else:
					auto._order(self,b)
		b.turn(surprise)
		surprise = false
		for step in 128:
			if not b.step():
				break

# 尚未学会八卦时先稳住阵脚。每次只使用当前军师已经学会、足以支付的计策。
func opening_plan(u: Dictionary, attempt: int) -> bool:
	var skills := b.tactics()
	var own: Dictionary = b.buffs[0]
	var used := b.plans.values().map(func(cmd):return cmd.k)
	var foes := b.live(1)
	if b.scripted_fire >= 0 and 31 in skills and not own.has(31) and not 31 in used and b.available_tp() >= a.spell(31).cost and u.iq >= 160:
		plan("spell", {}, 31)
		return true
	if foes.size() < 2:
		return false
	var wards := [53,33,32] if attempt % 2 else [33,32,53]
	for k in wards:
		if k in skills and not own.has(k) and not k in used and b.available_tp() >= a.spell(k).cost:
			if (k==53 or u.iq >= 180) and (k!=32 or not own.has(53)):
				plan("spell", {}, k)
				return true
	if b.round_no == 1 and b.live(0).size()==5 and not own.form and 25 in skills and not 25 in used and b.available_tp()>=a.spell(25).cost:
		plan("spell",{},25)
		return true
	if attempt % 3 == 0 or u.iq < 135 or (b.east_key == "n5" and attempt > 3):
		return false
	foes.sort_custom(func(x,y):return x.iq > y.iq)
	for k in [56,5,10,15]:
		if k in skills and b.eligible(k) and b.available_tp() >= a.spell(k).cost:
			plan("spell",foes[0],k)
			return true
	return false
