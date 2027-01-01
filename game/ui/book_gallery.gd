extends RefCounted
## 图鉴只读既有战绩和图帧，不创建战斗，不掷随机数。
const Battle = preload("res://game/battle/battle.gd")
const ZOOM := 4
# 按 6 帧行军、完整出招和倒地逐像素归组。曹仁 103/104、张鲁 110 至 118 各共用一套。
const LOOKS := [
	[2, 14], [25, 105], [36, 153], [41, 148], [42, 216], [43, 233], [44, 69],
	[46, 190], [50, 222], [51, 204], [60, 174], [65, 168], [66, 169], [70, 106],
	[72, 199], [103, 107, 138], [108, 136], [110, 119], [127, 195]
]


static func styles(unit: Dictionary) -> Array:
	var variants := [unit]
	if unit.has("wu_id"):
		return variants
	var first: int = unit.id
	if first == 104:
		first = 103
	if first in range(111, 119):
		first = 110
	for group in LOOKS:
		if first in group:
			for id in group:
				if id != first:
					variants.append({"id": id, "side": unit.side})
			break
	return variants


static func change_page(page: Dictionary):
	var unit: Dictionary = page.extra.units[page.pos]
	var count := styles(unit).size() + 1
	page.extra.art_page = (int(page.extra.get("art_page", 0)) + 1) % count


# 我军归队后保留实际战胜过的敌方资料，避免把我军默认的掉落编号误当作战利品。
static func drops(army, unit: Dictionary) -> Dictionary:
	var record: Dictionary = unit if unit.side else unit.get("defeated", {})
	if record.is_empty():
		return {}
	if record.has("east_drops"):
		return Battle.ordinary_drops(army.db.rules,record.east_drops).items
	var index: int = record.loot if record.has("loot") else army.officer(record.id).loot
	return Battle.ordinary_drops(army.db.rules, army.db.rules.drops[index]).items


static func summary(skin, unit: Dictionary):
	var items := drops(skin.army, unit)
	var names := PackedStringArray()
	for item in items:
		names.append(skin.army.item(item).name)
	var label := "　".join(names)
	if names.is_empty():
		label = "无敌军战绩" if unit.side == 0 else "无"
	elif label.length() > 16:
		label = "　".join(names.slice(0, 2)) + " 等%d种" % names.size()
	skin.text(466, 487, 128, "掉落", 26, skin.DIM)
	skin.text(608, 487, 545, label, 26, skin.WHITE)
	var raw: Dictionary = unit if unit.has("enemyMagic") else skin.army.officer(unit.id)
	var skills: Array = raw.enemyMagic if unit.side else unit.skills
	var unique := PackedStringArray()
	for spell_id in skills:
		if spell_id > 0 and spell_id < skin.army.db.spells.size():
			var spell_name: String = skin.army.spell(spell_id).name
			if spell_name not in unique:
				unique.append(spell_name)
	var arts := " ".join(unique) if unique.size() else "无"
	if unique.size() > 4:
		arts = " ".join(unique.slice(0, 3)) + " 等%d项" % unique.size()
	skin.text(466, 548, 128, "计策阵法", 25, skin.DIM)
	skin.text(608, 548, 545, arts, 26, skin.WHITE)


static func draw_loot(skin, unit: Dictionary):
	var items := drops(skin.army, unit)
	skin.text(845, 76, 335, "基础掉落", 28, skin.GOLD, 1)
	skin.line(850, 104, 326)
	if items.is_empty():
		skin.text(848, 218, 329, "无敌军战绩" if not unit.side else "无掉落", 26, skin.DIM, 1)
		return
	var i := 0
	for k in items:
		var y := 134 + i * 40
		skin.text(856, y, 178, skin.army.item(k).name, 26, skin.WHITE)
		skin.text(1035, y, 132, skin._drop_percent(items[k]), 26, skin.GOLD, 2)
		i += 1


# 行军图以原图 (8,16) 为脚点，战斗图以 (24,32) 为脚点。
# 两排都占 134，保留完整上举空间。伸出的兵器不影响同排人物的站位。
const ART_TOP := 384
const ROW_HEIGHT := 134


static func frame(skin, texture: Texture2D, cell: Rect2, x: int, center: int, flip := false):
	var size := cell.size * ZOOM
	var heel: float = roundf(skin.page_y(center)) + 8 * ZOOM
	var dst := Rect2(x - size.x * .5, heel - size.y, size.x, size.y)
	if flip:
		dst.size.x *= -1.
	skin.ui.draw_texture_rect_region(texture, dst, cell)


static func artwork(skin, unit: Dictionary, index: int, total: int):
	var sheet: Dictionary = skin._unit_sheet(unit)
	var strike = skin.ui.ui.battlefield.strike
	if not strike.texture:
		strike.prepare()
	var private_sheet := sheet.has("poses")
	var atlas: Texture2D = sheet.poses if private_sheet else strike.texture
	var count: int = 2 if private_sheet else strike.info.poses[unit.id]
	var id: int = unit.id
	var walk := ART_TOP + ROW_HEIGHT / 2
	var attack := walk + ROW_HEIGHT
	skin.frame(79, ART_TOP, 1121, 320)
	skin.text(107, walk, 86, "行军", 26, skin.GOLD)
	# 正面、背面、侧面各两步。另一个侧面只有镜像，不重复。
	for column in 3:
		for step in 2:
			var src := Rect2(16 * (2 * column + step), 0, 16, 16)
			frame(skin, sheet.flat, src, 294 + column * 327 + step * 111, walk, column == 2 and not unit.side)
	skin.text(107, attack, 86, "出招", 26, skin.GOLD)
	if count == 0:
		skin.text(222, attack, 656, "无出招动作", 26, skin.DIM, 1)
	for pose in count:
		var origin: Vector2i = Vector2i(pose * 48, 0) if private_sheet else strike.actor_frame(id, pose)
		var cx := 537 + (2 * pose - count + 1) * 113
		frame(skin, atlas, Rect2(origin, Vector2i(48, 32)), cx, attack, not unit.side)
	var down: Vector2i = Vector2i(96, 0) if private_sheet else strike.fallen_origin(id)
	skin.text(929, attack, 85, "倒地", 26, skin.DIM)
	frame(skin, atlas, Rect2(down, Vector2i(48, 32)), 1094, attack, not unit.side)
	skin.line(105, ART_TOP + ROW_HEIGHT * 2, 1068)
	var caption := "武将动作"
	if total > 1:
		caption = "造型 %d/%d" % [index + 1, total]
		if id == 14:
			caption += "　白马坡"
	skin.text(111, 676, 388, caption, 25, skin.GOLD)
	skin.text(517, 676, 653, ("确定换造型" if index + 1 < total else "确定看计策") + "　左右换将　取消返回", 25, skin.DIM, 2)


static func detail(skin, unit: Dictionary, raw: Dictionary):
	var page: Dictionary = skin.p
	var looks := styles(unit)
	var index := int(page.extra.get("art_page", 0)) % (looks.size() + 1)
	draw_loot(skin, unit)
	if index == looks.size():
		skin._detail_skills(unit.id, unit, raw, unit.side == 1, true)
		skin.text(139, 696, 1002, "确定看动作　左右换将　取消返回", 25, skin.DIM, 1)
	else:
		artwork(skin, looks[index], index, looks.size())
		if page.rows.size() > 1:
			skin.cursor(57, 360, "left", 12, 21)
			skin.cursor(1209, 360)
