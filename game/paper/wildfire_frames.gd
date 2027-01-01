extends RefCounted
## 巴关的真彩地面由地图着色器调色。投影和泛光只保留一张当前亮度图。
## 火纹、七级亮度和每格的位置都来自原图，不在游戏中生成新的火焰。
const BURN_TILES := [0x47, 0x4e, 0x53, 0x54, 0x55, 0x5b, 0x5c, 0x5d, 0x6c, 0x6e, 0xba, 0xbb, 0xcb, 0xcd, 0xce]
var count := 0
var runs: Array[Rect2i] = []
var texture: ImageTexture
var source: Image
var phase := -1
var _size: Vector2i
var _tones: Array[PackedByteArray] = []
var _stamps: Dictionary[int, PackedByteArray] = {}
var _places := {}


func _init(grid: Image, motion: Image, phases: int):
	_size = grid.get_size()
	for y in _size.y:
		var left := _size.x
		var right := 0
		for x in _size.x:
			var id := grid.get_pixel(x, y).r8
			if id not in BURN_TILES:
				continue
			count += 1
			left = mini(left, x)
			right = maxi(right, x + 1)
			if not _places.has(id):
				_places[id] = []
				var at := Vector2i(id % 16, id / 16) * 16
				var stamp := PackedByteArray()
				for j in 16:
					for i in 16:
						var ink := motion.get_pixel(at.x + i, at.y + j).a8
						stamp.append(ink if ink < 255 else 0)
				_stamps[id] = stamp
			_places[id].append(Vector2i(x, y) * 16)
		if right > left:
			runs.append(Rect2i(left, y, right - left, 1))
	if not count:
		return
	# 调色表的 A 是该色在原版对应的光强。首项始终为无火的地面。
	for tick in phases:
		var ramp := PackedByteArray([0])
		for row in (motion.get_height() - 256) * 16:
			ramp.append(motion.get_pixel((row & 15) * 16 + tick, 256 + (row >> 4)).a8)
		_tones.append(ramp)


func upload() -> void:
	if count and texture == null:
		select(0)


func select(tick: int) -> void:
	if not count or phase == tick:
		return
	phase = tick
	var ramp := _tones[tick]
	var field := Image.create_empty(_size.x * 16, _size.y * 16, false, Image.FORMAT_R8)
	var pixels := PackedByteArray()
	pixels.resize(256)
	# 每 16 个逻辑帧只给 15 个原图块换一次亮度，同号地格直接引用同一块。
	for id in _stamps:
		var stamp := _stamps[id]
		for i in 256:
			pixels[i] = ramp[stamp[i]]
		var tile := Image.create_from_data(16, 16, false, Image.FORMAT_R8, pixels)
		for point: Vector2i in _places[id]:
			field.blit_rect(tile, Rect2i(0, 0, 16, 16), point)
	field.generate_mipmaps()
	if texture == null:
		texture = ImageTexture.create_from_image(field)
	else:
		texture.update(field)
	# 只有脚下投影读这张每格 1 像素的小图。
	source = field.duplicate()
	source.clear_mipmaps()
	source.resize(_size.x, _size.y, Image.INTERPOLATE_TRILINEAR)
