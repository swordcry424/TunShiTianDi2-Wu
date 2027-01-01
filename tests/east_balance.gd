extends SceneTree
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
const Cast = preload("res://game/wu/wu_cast.gd")
const State = preload("res://game/wu/east_state.gd")
var a := Army.new()
var b := Battle.new()
var r := preload("res://game/state/party_roster.gd").new(a)
var cast := Cast.new()
var pilot := preload("res://tests/east_pilot.gd").new(a,b)
var low := false
var complete := 0
var trained := "--trained" in OS.get_cmdline_user_args()
var trial_seed := 7357
var direct_wins := 0
var s: Dictionary:
	get: return a.state

func party(ids: Array, advisor: int):
	for id in ids + [171,5]:
		r.join(id)
	s.order = ids.duplicate()
	s.reserve = s.members.keys().map(func(k):return int(k)).filter(func(i):return not i in ids)
	s.advisor = advisor
	for id in ids + [171,5]:
		var weapons := [0,56,58,65,70,35] if low else [0,33,62,67,71,60]
		var wear := [weapons[a.officer(id).weapon],42,72,75] if low else [weapons[a.officer(id).weapon],43,73,74]
		a.member(id).bag = [[95,3,false],[87,4,false],[98,2,false]]
		a.member(id).wear = wear.map(func(i):return [i,1,true])
		a.replenish(id)

func simulate(lv: int, difficulty: int, skip: bool):
	a.reset(true)
	a.rng.seed = trial_seed
	b.difficulty = difficulty
	s.chapter = 6
	s.flags = {"chapter_six":12,"east":{"stage":"fan_battle","water":not skip}}
	s.tp = 180
	if trained:
		s.gold = 340000
		s.flags.east.won = []
	s.level = lv
	s.xp = a.db.xp[lv-1]
	var keys := []
	for key in State.MAIN:
		if key == ("n17" if skip else "n9"):
			keys.append_array(State.COUNTIES)
		keys.append(key)
	var result := [lv,difficulty,low,skip]
	var failures := []
	var consumed := [0,0,0]
	var used := 0
	var chain := false
	for key in keys:
		s.flags.east.stage = {"n1":"fan_battle","n3":"forest","n17":"gate","n18":"palace"}.get(key,"meet")
		if key in State.COUNTIES:
			s.flags.east.stage = "gate" if skip else "counties"
		var courses := {"xiangyang":0x3c, "n9" if skip else "ling":0x44,
			"n11":0x38, "ling" if skip else "n17":State.DOCK}
		if trained and key in courses:
			var site: int = courses[key]
			if site == State.DOCK:
				s.flags.east.stage = "gate"
			var town = State.training(s, site, {} if site == State.DOCK else a.db.town[site])
			if s.level < town.goal:
				if a.training_offer(town) != 0x99:
					printerr("FAIL training ",site," ",s.gold," ",s.level)
					return
				s.gold -= town.train
				a.training_xp(town)
				while a.training_level():
					a.grow_tp()
		if not chain:
			s.spent = 0
			match key:
				"n1": party(State.JING,7)
				"xiangyang": party([2,171,11,18,8] if low else [2,171,11,18,123,8],8)
				"n3": party([2,9,7],7)
				"n2": party([171,5,11,18,8] if low else [171,5,11,18,123,8],8)
				"n9","n10": party([171,11,18,123,8] if low else [171,11,18,123,70,8],8)
				_: party([2,11,18,123,8] if low else [2,11,18,123,70,8],8)
		if key in ["n3","xiangyang","n4","n8","n12","n16","n17","n18"]:
			result.append([key,s.level,a.available(),s.order.map(func(i):return a.member(i).hp).reduce(func(x,y):return x+y)])
		cast.deploy(b,a,key)
		var before := stock()
		var spent: int = s.spent
		var snap := b.retry_snapshot()
		var tries := 0
		while tries < 10:
			if tries:
				b.restart_attempt(snap)
			pilot.fight(key,tries+1)
			if b.ended == "win":
				break
			tries += 1
		if tries:
			failures.append(key+"x"+str(tries))
		if b.ended != "win":
			break
		var now := stock()
		for i in 3:
			consumed[i] += before[i]-now[i]
		used += s.spent - spent + 30 * (before[0]-now[0])
		b.finish()
		if trained:
			s.flags.east.won.append(key)
		if key == "n18":
			complete += 1
		chain = skip and key in State.COUNTIES
	if trained:
		print("TRAINED ", trial_seed, " skip=", skip, " won=", s.flags.east.won.size(), " lv=", s.level, " gold=", s.gold, " retries=", failures)
		return
	print("RUN ",result," retries ",failures," XP ",s.xp-a.db.xp[lv-1]," SP ",used," items ",consumed)

func stock() -> Array:
	var out := [0,0,0]
	for id in s.members:
		for row in a.bag(int(id)):
			var i := [95,87,98].find(row[0])
			if i >= 0:
				out[i] += row[1]
	return out

func direct(diff: int, weak: bool):
	low = weak
	b.difficulty = diff
	var wins := 0
	var turns := 0
	var spent := 0
	for i in 30:
		a.reset(true)
		a.rng.seed = 3900 + i
		s.chapter = 6
		s.flags = {"chapter_six":12,"east":{"stage":"palace"}}
		s.tp = 180
		s.level = 60
		s.xp = a.db.xp[59]
		party([2,11,18,123,8] if low else [2,11,18,123,70,8],8)
		cast.deploy(b,a,"n18")
		assert(b.city_siege and b.sides[1].size()==5 and b.sides[1].all(func(u):return u.hp==9999 and u.max_hp==9999))
		pilot.fight("n18",1+i%3)
		if b.ended == "win":
			wins += 1
			turns += b.round_no
			spent += s.spent
	print("PALACE 60 diff=",diff," low=",weak," won=",wins,"/30 turns=",float(turns)/maxi(1,wins)," spent=",float(spent)/maxi(1,wins))
	direct_wins += wins

func _init():
	a.setup()
	cast.prepare()
	if trained:
		for i in 3:
			trial_seed = 7357+i
			for skip in [false,true]:
				simulate(48,2,skip)
		print("TRAINED COMPLETED ",complete,"/6")
		quit(int(complete != 6))
		return
	for lv in [58,48,50]:
		for diff in [0,2]:
			for weak in [false,true]:
				low = weak
				for skip in [false,true]:
					simulate(lv,diff,skip)
	for diff in [0,2]:
		for weak in [false,true]:
			direct(diff,weak)
	print("COMPLETED ",complete,"/24")
	quit(int(direct_wins==0))
