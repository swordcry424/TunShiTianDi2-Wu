extends RefCounted
## 日版 $F857 的遇敌判定与 $B2AF 的巡逻编队。每次调用从本局的随机源取四字节。
## 只在一次判定或编队内复现卡带的寄存器运算，行军帧率不会固定随机结果。

const FCRandom = preload("res://game/battle/fc_random.gd")


static func threshold(rules: Dictionary, site: int, ground: int, steps: int) -> int:
	if steps < 8 or ground < 0 or ground >= 16 or not (int(rules.encounters[site]) & 0x80):
		return 0
	if site in [0x27, 0x69] and ground == 2:
		return 0
	var scale := int(rules.ground[ground])
	if not scale:
		return 0
	return (int(rules.chance[mini(steps, 64) >> 3]) >> 2) << (scale - 1)


static func hit(limit: int, roll: int) -> bool:
	# $F8A0 先更新 $AD，再加到 $AC。相等不触发。
	return ((roll + (roll >> 8) + (roll >> 16)) & 255) < limit


# $B2C2 按右下到正上的顺序找水、山或树。地图强制的战场背景最后才覆盖，
# 不能提前把洞窟编号拿来选兵种。
static func landscape(tiles: Array) -> int:
	for tile in tiles:
		if tile in [3, 10, 12]:
			return 3 if tile == 10 else 1
	return int(tiles[4]) if tiles[4] in [2, 4] else 0


static func choose(
	db: Dictionary, phase: int, site: int, at: Vector2i, land: int, tile: int, roll: int, after_vanguard: bool
) -> Array:
	var r := FCRandom.unpack(roll)
	var soldier := 0xfe if land == 1 else 0xff
	if land not in [1, 3]:
		# $B2EA SBC 继承 CPY 的进位。
		r[3] = (r[3] - r[0] - int(tile < 4 and tile != 2)) & 255
		soldier = 0xfc + (int(r[3]) & 1)
	if phase == 1 and soldier == 0xfc:
		soldier = 0xfb
	elif phase >= 5:
		soldier = 0xfc
	r[1] = (r[1] + r[2]) & 255
	var count := int(db.rules.numbers[r[1] & 15])
	FCRandom.advance(r)
	# $B339 邪马台圣山和西南角只遇贼兵，不抽武将。at 为原卡的全局格坐标。
	var south := site == 0 and at.y >= 85 * 15
	if site == 0x36 or (south and at.x < 128):
		var bandits := []
		bandits.resize(count)
		bandits.fill(0xfd if soldier == 0xfc else soldier)
		return bandits
	var carry := int(south or site > 0x36)
	var ids := []
	var pool: Array = db.patrols[phase]
	for i in count:
		var j: int = i & 3
		r[j] = (r[j] + r[3] + carry) & 255
		carry = 0
		if (r[j] & 3) or pool.is_empty():
			break
		if i == 0:
			pool = pool.duplicate()
			pool.reverse()
			# $A4BA 吕布夺城后这四名部将的在野位已经清除。
			if phase == 4 and after_vanguard:
				for id in [57, 58, 59, 61]:
					pool.erase(id)
			if pool.is_empty():
				break
		var next_carry := FCRandom.advance(r)
		var sum: int = r[0] + next_carry
		for k in range(1, 4):
			sum = (sum & 255) + r[k] + (sum >> 8)
		# $B374 计数从一开始，零要绕完 256 次。选过的武将不能再出战。
		ids.append(pool.pop_at(((sum - 1) & 255) % pool.size()))
	if not ids.is_empty():
		soldier = 0xfc
	while ids.size() < count:
		ids.append(soldier)
	return ids
