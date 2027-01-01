extends "res://game/world/officer_art.gd"
## 共享武将造型与装备，战役只从平定江东阵表生成。
const Army = preload("res://game/state/army.gd")
const Troops = preload("res://game/battle/troop_roles.gd")
# 原表末尾没有追击、单挑、驻军或脚本伤害。只取它的普通固定战规则，不写主线敌将表。
const GROUP := 127
var officers: Dictionary
var companies: Dictionary
var waves: Dictionary
var names := {}
var book := {}


func _init():
	super("res://assets/characters/wu")


func prepare():
	if not waves.is_empty():
		return
	var data: Dictionary = Army.integers(preload("res://data/story/east_cast.json").data.duplicate(true))
	officers = data.officers
	companies = data.companies
	waves = {}
	const East = preload("res://game/wu/east_battles.gd")
	East.prepare(self, Army.integers(East.DATA.data.duplicate(true)))
	for key in East.DATA.data.officers:
		names[officers[key].name] = key
	# 按首次出场排序。计策合并各场实际使用的种类。
	for wave in waves.values():
		for row in wave.units:
			var key: String = row.id
			if key in companies:
				continue
			names[row.name] = key
			if not book.has(key):
				var hero: Dictionary = officers[key]
				book[key] = hero.merged({"side": 1, "wu_id": key, "max_hp": hero.hp, "skills": []})
			var skills: Array = book[key].skills
			for skill in row.enemyMagic:
				if skill and not skill in skills:
					skills.append(skill)


# 战斗专用兵种每帧 48×32，依次为预备、出击、倒地、两步行进。
func sheet(key: String) -> Dictionary:
	if key not in ["infantry", "cavalry", "guards", "marines", "pikeman"]:
		return super(key)
	if not _sheets.has(key):
		var strip := image("troops", key)
		_sheets[key] = {"battle_only":true, "poses":ImageTexture.create_from_image(strip)}
	return _sheets[key]


func image(key: String, pose: String) -> Image:
	if officers.get(key,{}).has("costume"):
		# 沿用已有帧布局，按独立武将号区分衣甲色相，原图不变。
		var result: Image = super(officers[key].costume, pose).duplicate()
		# 保留既有配色序号，裁掉未使用的造型不改变新武将颜色。
		var turn := float(1 + (officers.keys().find(key) + 1) % 15) / 16.
		for y in result.get_height():
			for x in result.get_width():
				var ink := result.get_pixel(x,y)
				if ink.a > 0. and ink.s > .25 and (ink.h > .15 or ink.v < .63):
					result.set_pixel(x,y,Color.from_hsv(fposmod(ink.h + turn,1.),ink.s,ink.v,ink.a))
		return result
	return super(key, pose)


func officer(key: String, army) -> Dictionary:
	var hero: Dictionary = officers[key]
	var pose: String = hero.get("gearKey", hero.battleKey)
	return {
		"id": pose.hex_to_int(),
		"wu_id": key,
		"name": hero.name,
		"title": hero.name,
		"battle_label": hero.name,
		"strength": hero.strength,
		"iq": hero.iq,
		"speed": hero.speed,
		"weapon": army.item(hero.gear[0]).type,
		"gear": hero.gear.duplicate(),
		"terrain": hero.terrain,
		"loot": hero.loot,
		"hp": hero.hp,
		"max_hp": hero.hp
	}


func collected(key: String, army, loadout := {}) -> Dictionary:
	var unit := officer(key, army)
	unit.merge(loadout, true)
	unit.weapon = army.item(unit.gear[0]).type
	unit.merge(army.equipped_stats(unit, unit.gear), true)
	unit.side = 1
	unit.sp = officers[key].sp
	unit.enemyMagic = book[key].skills
	unit.skills = book[key].skills
	return unit


func deploy(fight, party, key: String):
	var wave: Dictionary = waves[key]
	var setup := {
		"units": [], "form": wave.form, "near_water": wave.near_water, "near_trees": wave.near_trees
	}
	if key == "n5":
		setup.fire = 0x70
	if wave.has("siege"):
		# 郡兵到建业后守同一道城门，原郡的阵容、掉落和城防表不变。
		var at_gate := key in Army.Deployment.East.COUNTIES and Army.Deployment.East.stage(party.state) == "gate"
		setup.siege = waves.n17.siege if at_gate else wave.siege
	elif wave.has("defense"):
		setup.defense = wave.defense
	for row in wave.units:
		var unit: Dictionary
		if companies.has(row.id):
			# 兵种只换战斗图，不赋予武将头像和个人图鉴。
			unit = companies[row.id].duplicate(true)
			if row.name in Troops.SHEETS:
				unit.troop_sheet = Troops.SHEETS[row.name]
			elif row.id in ["archer", "marines", "outrider"]:
				unit.troop_sheet = "cavalry" if row.id == "outrider" else row.id
			unit.max_hp = unit.hp
		else:
			unit = officer(row.id, party)
		unit.battle_label = row.name
		unit.merge(row.loadout.duplicate(true), true)
		unit.east_drops = row.drops
		unit.title = row.name
		unit.name = row.name
		unit.enemyTP = row.enemyTP
		unit.enemyMagic = row.enemyMagic.duplicate()
		setup.units.append(unit)
	# 守军不足五人时，与普通战斗一样不能维持原来的阵法。
	if setup.units.size() < 5:
		setup.form = 0
	fight.start(party, GROUP, 0, {}, setup)
	fight.east_key = key
	if wave.near_water:
		fight.terrain = 3
