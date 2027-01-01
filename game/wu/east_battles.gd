extends RefCounted
## 武将表为姓名、造型、武力、智力、速度、带兵数。各场共用造型，数值各自独立。
const DATA = preload("res://data/story/east_battles.json")
const LOOT = preload("res://data/story/east_loot.json")
const TROOPS := {"步兵":"guard","亲兵":"guard","骑兵":"outrider","水军":"marines","弓兵":"archer","医官":"hunter"}
const DODGE := [36,0,0,0,0,0]
# 原表前四类依次是火、水、木石、回复。阵型和辅助计各有用途，不按编号升阶。
const FIRE := 5
const WATER := 10
const STONE := 15
const RECOVERY := 20
const HIGHEST := [FIRE, WATER, STONE, RECOVERY]
const PLAN := [FIRE,WATER,36,31,0,0]
const HEAL := [RECOVERY,0,0,0,0,0]

# 巡逻队和旧将共用前六章的资料，升阶只作用于这场战斗的六个计策槽。
static func patrol_skills(army, skills: Array) -> Array:
	var result := skills.duplicate()
	for i in result.size():
		var k: int = result[i]
		if k > 0 and k <= RECOVERY:
			result[i] = HIGHEST[army.spell(k).kind]
	return result

static func prepare(cast, data: Dictionary):
	var east_stats := {}
	var loot: Dictionary = cast.Army.integers(LOOT.data.duplicate(true))
	for key in data.officers:
		var row: Array = data.officers[key]
		east_stats[key] = stats(row.slice(2))
		if key != row[1]:
			var hero: Dictionary = cast.officers[row[1]].duplicate(true)
			hero.name = row[0]
			hero.costume = row[1]
			cast.officers[key] = hero.merged(east_stats[key], true)
	# 每阵只指定阵容、背景、攻城参照组和阵型。郡兵在建业沿用同一阵。
	for key in data.waves:
		var row: Array = data.waves[key]
		var wave := {"form":row[3], "scene":row[1], "east":true, "units":[],
			"near_water":row[1] == 3, "near_trees":key in ["n2","n3","n5"], "ambush":key in ["wu","n14"]}
		if row[2]:
			wave.siege = row[2]
		for id in row[0].split(" "):
			var troop := TROOPS.has(id)
			var name: String = id if troop else cast.officers[id].name
			var skills := [0,0,0,0,0,0]
			if id == "医官":
				skills = HEAL
			elif not troop:
				if east_stats[id].iq >= 200:
					skills = PLAN
				elif wave.units.is_empty():
					skills = DODGE
			if key in ["n17","n18"]:
				skills = {"yu":[FIRE,0,31,0,0,0],"lu":[36,31,WATER,0,0,0],"su":HEAL,
					"meng":[36,0,0,0,0,0],"sun":[31,36,0,0,0,0]}.get(id,skills)
			# 只使用本阵的空槽。火船在水战优先于水龙，保留同系旧招。
			if not troop:
				skills = skills.duplicate()
				var extra: int = {"甘宁":41, "周泰":58, "太史慈":55, "孙策":55,
					"吕蒙":57, "周瑜":57, "鲁肃":45, "陆逊":54, "孙权":40,
					"朱然":53, "黄盖":41, "凌统":41}.get(name, 0)
				if extra and key not in ["n1","n2","n3"]:
					skills[4] = extra
				if wave.near_water and (name in ["周瑜","陆逊","黄盖"] or (key == "n16" and name == "徐盛")):
					skills[5] = skills[1]
					skills[1] = 56
				if name in ["程普", "鲁肃", "吕蒙", "周瑜", "蒋钦"] and key not in ["n1","n2","n3"]:
					skills[5] = 60
				if name == "孙权" and key in ["n17","n18"]:
					skills[5] = 61
			var loadout: Dictionary = stats(data.troops[id]) if troop else east_stats[id].duplicate()
			if id in data.gear.get(key, {}):
				loadout.gear = data.gear[key][id]
			elif key == "n5":
				loadout.gear = (cast.companies[TROOPS[id]] if troop else cast.officers[id]).gear.duplicate()
				loadout.gear[0] = 70 if id == "弓兵" else 65
			elif troop and key in cast.Army.Deployment.East.COUNTIES:
				loadout.gear = [70 if id == "弓兵" else 32,40,48,54,0,0]
			if key == "n18":
				loadout.hp = 9999
				loadout.max_hp = 9999
			wave.units.append({"loadout":loadout, "id":TROOPS.get(id,id),"name":name,"enemyMagic":skills,
				"drops": (loot.final if key in ["n17","n18"] else loot.regular)[name],
				"enemyTP":32 if key in ["n17","n18"] else (24 if 40 in skills else 16)})
		cast.waves[key] = wave

static func stats(values: Array) -> Dictionary:
	return {"strength":values[0], "iq":values[1], "speed":values[2], "hp":values[3], "max_hp":values[3]}
