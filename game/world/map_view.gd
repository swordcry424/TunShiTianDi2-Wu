extends RefCounted
## 把地图格转换为显示层。碰撞格、门和宝箱的修改始终由游戏主线程负责。
const Images = preload("map_images.gd")
const SHOP_SIGNS := {
	"S41-6": 0,
	"S41-2": 1,
	"S41-4": 2,
	"P41-20": 3,
	"V08-12-41": 4,
	"S41-10": 5,
	"R50-30": 0,
	"R53-12": 0,
	"R53-10": 1,
	"R53-16": 4,
	"R53-14": 5
}
const Fleet = preload("res://game/paper/fleet.gd")
const RIMS := ["65", "66", "68"]
const ART_MAP := {"S41-8": "0E", "R103-14": "81"}

var empty_region := false


static func shop_signs(entry: Dictionary, raw: Image, doors: Array) -> Dictionary:
	var signs := {}
	if int(entry.kind) not in [1, 6]:
		return signs
	var origin := Vector2i(entry.origin[0], entry.origin[1])
	var bounds := Rect2i(Vector2i.ZERO, raw.get_size())
	for door in doors:
		if not SHOP_SIGNS.has(door[2]):
			continue
		var at := Vector2i(door[0], door[1]) - origin
		if at.y < 1 or not bounds.has_point(at) or raw.get_pixelv(at).r8 not in [0x1a, 0x4f]:
			continue
		if raw.get_pixelv(at + Vector2i.UP).r8 in [0x11, 0x14, 0x51, 0x8d]:
			signs[at] = int(SHOP_SIGNS[door[2]])
	return signs


static func scenery(images: Images, raw: Image, key: String) -> Image:
	var size := raw.get_size()
	var mask := images.terrain(key + ".scenery", size, Image.FORMAT_RGBA8)
	if mask == null:
		return raw
	var patch := mask.duplicate() as Image
	patch.convert(raw.get_format())
	var result := raw.duplicate() as Image
	result.blit_rect_mask(patch, mask, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	return result


func display(images: Images, raw: Image, kind: int, key: String, island: bool) -> Image:
	empty_region = false
	if key in ["00", "05"]:
		return scenery(images, raw, "00_isle" if island and key == "00" else key)
	if key == "0C":
		# 船阵与海水在同一格，显示层只保留海面，船仍按原格提取。
		var sea := raw.duplicate() as Image
		sea.fill(Color8(Fleet.SEA, 10, 0))
		return sea
	if key in RIMS or kind not in [2, 3, 5, 12]:
		return raw
	# 只标记从外缘连通的空格，保留封闭房间内部的空地。
	var shape := raw.get_size()
	var area := Rect2i(Vector2i.ZERO, shape)
	var pending: Array[Vector2i] = []
	for x in shape.x:
		pending.append(Vector2i(x, 0))
		pending.append(Vector2i(x, shape.y - 1))
	for y in shape.y:
		pending.append(Vector2i(0, y))
		pending.append(Vector2i(shape.x - 1, y))
	var blanks := 0
	var visual := raw.duplicate() as Image
	while not pending.is_empty():
		var at: Vector2i = pending.pop_back()
		var tile := visual.get_pixelv(at)
		if tile.r8 != 8 or tile.g8 != 9 or tile.b8 == 255:
			continue
		blanks += 1
		tile.b8 = 255
		visual.set_pixelv(at, tile)
		for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if area.has_point(at + direction):
				pending.append(at + direction)
	empty_region = blanks == shape.x * shape.y
	return raw if empty_region else visual
