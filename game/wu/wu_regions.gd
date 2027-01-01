extends RefCounted
## 统一后按实际地界征集巡逻队。洞窟继承进洞处的地区，水面单用舟师。
enum { HEBEI, CENTRAL, WEST, SHU, JING, SOUTH, WU, SEA, ISLAND }
# 区域巡兵沿用原编号，战场兵种另按水陆和兵器区分。每区依次为队首和两种随从。
enum Column { ID, WEAPON, LOOT, SPELL }
const PATROLS := [
	[[252, 65, 25, 36], [251, 58, 23, 19], [253, 298, 27, 0]],  # 河北
	[[252, 56, 26, 37], [253, 35, 23, 0], [254, 299, 27, 0]],  # 中原
	[[252, 287, 25, 40], [252, 65, 28, 0], [254, 58, 26, 0]],  # 关西
	[[254, 279, 24, 34], [254, 58, 24, 0], [253, 299, 27, 0]],  # 巴蜀
	[[252, 301, 26, 19], [253, 65, 25, 0], [254, 58, 23, 0]],  # 荆州
	[[254, 279, 30, 36], [253, 34, 23, 0], [252, 299, 27, 0]],  # 四郡
	[[252, 287, 30, 31], [252, 35, 25, 0], [254, 299, 27, 0]],  # 江东
	[[255, 301, 29, 10], [255, 65, 28, 0], [255, 298, 29, 0]],  # 水上
	[[255, 287, 29, 10], [255, 35, 28, 0], [254, 299, 27, 0]]  # 海岛
]
# 原商店行号，各城保留原来的住宿、训练价格和店铺种类。
const GOODS := {
	0x02: [18, 32],
	0x10: [21, 34],
	0x17: [19, 31],
	0x18: [21, 34],
	0x8c: [20, 37],
	0x1c: [18, 31],
	0x3c: [19, 33],
	0x39: [18, 33],
	0x44: [21, 37],
	0x38: [19, 31],
	0x37: [20, 34],
	0x41: [18, 31],
	0x42: [21, 32],
	0x43: [20, 31],
	0x45: [19, 32],
	0x46: [21, 31],
	0x47: [21, 33],
	0x48: [18, 33],
	0x49: [21, 31],
	0x4a: [20, 34],
	0x4b: [19, 31],
	0x4c: [21, 34],
	0x4d: [18, 32],
	0x4e: [18, 33],
	0x28: [19, 34],
	0x26: [20, 33]
}


static func market(town: Dictionary, site: int) -> Dictionary:
	if site not in GOODS:
		return town
	var offers := {"arms": GOODS[site][0], "goods": GOODS[site][1]}
	if site == 0x17:
		offers.inn = 10  # 宛城的旧柜台原来没有房价，沿用相邻洛阳的价钱。
	return town.merged(offers, true)


static func region(at: Vector2i, island: bool, aboard: bool) -> int:
	if island:
		return ISLAND
	if aboard:
		return SEA
	if at.x < 148 or (at.x <= 170 and at.y >= 180 and at.y <= 223):
		return SHU
	if at.x < 249 and at.y < 150 and not (at.x > 220 and at.y >= 127):
		return WEST
	if at.y < 75 and at.x >= 282:
		return HEBEI
	if at.y < 150:
		return CENTRAL
	if at.x >= 300 or (at.x >= 275 and at.y in range(190, 228)):
		return WU
	if (at.y >= 253 and at.x >= 253) or at.y >= 274:
		return SOUTH
	return JING


static func patrol(db: Dictionary, area: int, roll: int) -> Array:
	var choices: Array = PATROLS[area]
	var team := []
	var count := clampi(int(db.rules.numbers[(roll >> 8) & 15]), 2, 5)
	for i in count:
		var kind := 0 if i == 0 else 1 + ((roll >> (i * 2)) & 1)
		var row: Array = choices[kind]
		var hp := (7600 if i == 0 else 5100) + 300 * ((roll >> (i * 3 + 16)) & 3)
		var spell: int = row[Column.SPELL]
		var group := {
			"id": row[Column.ID],
			"hp": hp,
			"max_hp": hp,
			"loot": row[Column.LOOT],
			"strength": 202 if not i else 165,
			"iq": 186 if not i else 108,
			"speed": 172 if area in [HEBEI, WEST] else 148,
			"gear": [row[Column.WEAPON], 42 if not i else 41, 72, 75 if not i else 55, 0, 0],
			"enemyMagic": [spell, 0, 0, 0, 0, 0],
			"enemyTP": 24 if spell else 0
		}
		team.append(group)
	return team
