extends RefCounted
## 纵栅的桩顶来自原纵排图，立面和横档来自同一图集的正面图。
## 这里只拆分原图和投影，地图格、通路、出口都保留原值。


static func origin(tile: int) -> Vector2i:
	return Vector2i(tile % 16, tile >> 4) * 16


# 河坝左端和角桩漏分层。CD 与 2E 的两根桩、两道横木共用轮廓。
static func river_layers(mask: Image):
	mask.blit_rect(mask, Rect2i(origin(0x2e), Vector2i(16, 16)), origin(0xcd))
	for tile in [0xce, 0xd3]:
		mask.fill_rect(Rect2i(origin(tile), Vector2i(16, 16)), Color8(0, 24, 0))
		mask.fill_rect(Rect2i(origin(tile), Vector2i(5, 16)), Color8(1, 24, 12))


static func river_alpha(atlas: Image, mask: Image):
	for tile in [0xcd, 0xce, 0xd3]:
		for y in 16:
			for x in 16:
				var at := origin(tile) + Vector2i(x, y)
				var c := atlas.get_pixelv(at)
				c.a = float(mask.get_pixelv(at).r8 == 1)
				atlas.set_pixelv(at, c)


static func post(bank: int, tile: int) -> int:
	match bank:
		6:
			if tile == 0xc0:
				return 0
			if tile == 0xc1:
				return 8
		7:
			if tile in [0xdb, 0xdc]:
				return 2
			if tile in [0xd4, 0xd5]:
				return 10
		8:
			if tile in [0xce, 0xd3]:
				return 0
	return -1


static func front(bank: int) -> int:
	return 0x6c if bank == 7 else (0x2c if bank == 6 else 0x2e)


static func corner(bank: int, tile: int) -> bool:
	return (
		(bank == 6 and tile in [0xc2, 0xc4])
		or (bank == 7 and tile in [0x69, 0x6a, 0x6e])
		or (bank == 8 and tile == 0xcd)
	)


# 栅栏纵向排列时，正面图中横坐标对应纵深。按原图的镂空和高度沿日光落影。
static func shadow(img: Image, column: int, bank: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var width := 4 if bank == 7 else 5
	var left := column - 8
	for y in 16:
		var x := y if bank != 7 else (y + 2) % 16
		var upright := y % 8 < width
		var end := 16 if upright else 13
		for row in end:
			if img.get_pixel(x, row).a8 == 0:
				continue
			var dx := roundi(.36 * (16 - row))
			var dy := roundi(.173 * (16 - row))
			for u in range(0 if upright else 1, width if upright else 3):
				result.append_array(PackedInt32Array([left + u + dx, y - 16 + dy, -255]))
		if upright:
			for u in width:
				result.append_array(PackedInt32Array([left + u, y - 16, 195]))
	return result
