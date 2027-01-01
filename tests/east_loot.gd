extends "res://tests/east.gd"
const Gallery = preload("res://game/ui/book_gallery.gd")
const ROLLS := 10000

func count_gear() -> int:
	var total := 0
	for row in s.armory:
		total += row[1]
	for id in s.members:
		for row in army.bag(int(id)) + army.loadout(int(id)):
			total += row[1]
	return total

func run():
	if not "FC2-Wu-Rewrite-Test" in OS.get_user_data_dir():
		quit(2)
		return
	h=load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui=h.front
	e=ui.wu.east
	army=ui.field.army
	fresh(58)
	ui.campaign.set_stage(11)
	e.p.stage="gate"
	var b = ui.field.fight
	army.rng.seed = 13869
	var base := {}
	var equipment := {}
	var actual := [0,0]
	var gear_count := [0,0]
	ui.wu.cast.prepare()
	var waves := preload("res://data/story/east_battles.json").data.waves
	for key in waves:
		ui.wu.cast.deploy(b,army,key)
		b.ended = "win"
		for u in b.sides[1]:
			var label: String = key+" "+u.name
			check(u.hp==u.max_hp and (u.hp>=8000 if u.has("wu_id") else u.hp in range(3500,5001)),label+" 兵力")
			check(u.strength%5==0 and u.iq%5==0 and u.speed%5==0,label+" 武智速整五")
			if key=="n1":
				check(u.hp==[8600,8600,9000,8800,8800][u.slot],label+" 南郡初始兵力")
			check(u.east_drops.size()==6 and u.east_drops.all(func(i):return not i or (i<128 and not army.important(i) and army.item(i).name!="")),key+u.name)
			if u.has("wu_id") and not u.wu_id in e.p.seen:
				e.p.seen.append(u.wu_id)
		e.p.won.append(key)
		var current := []
		ui.wu.add_to_book(current)
		for u in b.sides[1]:
			if not u.has("wu_id"):
				continue
			var i := current.find_custom(func(v):return v.get("wu_id","")==u.wu_id)
			check(i>=0 and current[i].enemyMagic==u.enemyMagic and current[i].sp==u.sp,key+u.name+" 图鉴与实战计策一致")
			check(i>=0 and ["max_hp","strength","iq","speed","ap","ac"].all(func(stat):return current[i][stat]==u[stat]),key+u.name+" 图鉴与实战一致")
		for mode in 2:
			s.key_items = [] if not mode else [army.IMPERIAL_SEAL]
			var preview = b.preview_drops()
			var items := {}
			var chance := 0.
			var gear := 0.
			for row in preview.by_slot:
				for item in row.items:
					chance += row.items[item]
					items[item] = true
					if army.slot(item)>=0:
						gear += row.items[item]
			if not mode:
				base[key] = chance
				equipment[key] = gear
			check(chance<1. and is_equal_approx(chance,base[key]*(mode+1)) and is_equal_approx(gear,equipment[key]*(mode+1)),"玉玺 "+key)
			if key in ["n17","n18"]:
				check(is_equal_approx(chance,gear),"终阵只掉装备")
			var hits := 0
			var equips := 0
			for i in ROLLS:
				var item = b._roll_drop_item()
				if item:
					if not item in items:
						check(false,"表外掉落")
						break
					hits += 1
					if army.slot(item)>=0:
						equips += 1
			check(absf(hits/float(ROLLS)-chance)<.025 and absf(equips/float(ROLLS)-gear)<.025,"实测概率 "+key)
			actual[mode] += hits
			gear_count[mode] += equips
			print("LOOT ",key," seal=",mode," total=%.5f gear=%.5f rolls=%d hits=%d equips=%d"%[chance,gear,ROLLS,hits,equips])
	var entries := []
	ui.wu.add_to_book(entries)
	for unit in entries:
		if unit:
			check(unit.has("east_drops") and not Gallery.drops(army,unit).is_empty(),unit.name+"图鉴")
			if unit.name=="孙权":
				check(unit.max_hp==9999 and unit.east_drops==b.sides[1][2].east_drops,"宫门图鉴")
	var snap = b.retry_snapshot()
	var before := count_gear()
	for i in 50:
		b.restart_attempt(snap)
		b.ended="win"
		b.finish()
		if b.dropped_item:
			b.finish()
			check(count_gear()==before+1,"胜场只领一件")
			break
	check(b.dropped_item>0,"有装备")
	b.restart_attempt(snap)
	check(before==count_gear(),"重试收回战利品")
	b.ended="lose"
	b.finish()
	check(before==count_gear(),"败战无战利品")
	print("DROPS ",ROLLS*waves.size()," each / hits ",actual," gear ",gear_count," CHECKS ",checks," FAILURES ",failures)
	quit(int(failures>0))
