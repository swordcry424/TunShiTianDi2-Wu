extends RefCounted
## 一代 HdScenery 的高度条带。二代按图集缓存，采样时再用地图坐标定位，
## 大地图不用常驻一张 7168 × 5760 的高度图。
enum Surface {
	GROUND,
	LEAVES,
	ROOF,
	WALL,
	BRIDGE,
	RIDGE,
	STONE,
	FURNITURE,
	CANVAS,
	PILLAR,
	RAMPART,
	HALL_PROP,
	CHEST,
	CITY_WALL,
	WALL_WALK,
	HALL_SCREEN,
	BRAZIER,
}

var cache: Dictionary[String,ImageTexture] = {}
var atlas: Image


func texture(entry: Dictionary, layers: Image) -> ImageTexture:
	var key := "%s/%d/%d" % [entry.layers, entry.kind, entry.bank]
	if cache.has(key):
		return cache[key]
	cache[key] = ImageTexture.create_from_image(bake(entry, layers))
	return cache[key]


# 每次烘焙使用独立实例，不在工作线程接触渲染服务器。
func bake(entry: Dictionary, layers: Image) -> Image:
	var kind := int(entry.kind)
	var bank := int(entry.bank)
	assert(layers.get_format() == Image.FORMAT_RGB8 and layers.get_size() == Vector2i(256, 256))
	var mask := layers.get_data()
	atlas = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	for id in 256:
		# 每块的前景共享脚线。零脚线也可能是台地或室内墙体。
		var start := ((id >> 4) * 4096 + (id & 15) * 16) * 3
		var sample := -1
		for y in 16:
			for x in 16:
				var at := start + 3 * (y * 256 + x)
				if mask[at + 2] > 0:
					sample = at
					break
			if sample >= 0:
				break
		if sample >= 0:
			_profile(kind, bank, id, mask[sample], mask[sample + 2])
	# 用前景轮廓裁掉泥地、器物间隙、宝箱空边等。保留原图的细小镂空。
	var rgba := atlas.get_data()
	for i in 65536:
		if mask[i * 3 + 2] == 0:
			rgba[i * 4 + 3] = 0
	atlas.set_data(256, 256, false, Image.FORMAT_RGBA8, rgba)
	# 桥面不抬高精灵，但可接收投影。它与台地过渡格都不依赖立面遮罩。
	var bridges: Array = []
	if kind == 0:
		bridges = [0x40, 0x41]
	if kind == 1:
		bridges = [0x60, 0x61, 0x68, 0x69]
	if bank == 8:
		bridges = [0x8a, 0xc9]
	for id: int in bridges:
		_strip(id, Surface.BRIDGE, .12, .12)
	if bank == 7:
		for id in [0xd6, 0xd7]:
			_strip(id, Surface.RAMPART, .64, .64)
	if bank in [8, 11]:
		# 82 横竖共用，83、84 是砖面，85 开始已是画在泥地上的旧影。
		_strip(0x82, Surface.WALL_WALK, 1.5, 1.5)
		for id in [0x83, 0x84]:
			_city_wall(id, 1)
	return atlas


func _strip(id: int, surface: int, north: float, south: float, first := 0, end := 16) -> void:
	# 与一代 canvas_height 的编码一致，A 的低四位（减一后）是条带起始行。
	var slope := (south - north) * 16. / (end - first)
	var ink := Color(surface / 255., north * .25, .5 + slope / 8., (first + 1) / 255.)
	atlas.fill_rect(Rect2i((id & 15) * 16, (id >> 4) * 16 + first, 16, end - first), ink)


func _city_wall(id: int, rows: int) -> void:
	if rows == 2:
		_strip(id, Surface.CITY_WALL, 1.5, 1.5, 0, 8)
		_strip(id, Surface.CITY_WALL, 1.5, 1., 8)
	else:
		_strip(id, Surface.CITY_WALL, 1., 0.)


func _profile(kind: int, bank: int, id: int, rows: int, height: int) -> void:
	if id == 0:
		_strip(id, Surface.CHEST, .47, .32)
	elif kind == 0:
		if rows == 7:
			if height <= 6:
				_strip(id, Surface.RIDGE, .38, .05)
			else:
				_strip(id, Surface.RIDGE, 1.15, .08)
		elif rows == 8:
			_strip(id, Surface.LEAVES, .74, .08)
		elif rows == 2:
			_strip(id, Surface.ROOF, 1.55, .88)
		else:
			_strip(id, Surface.WALL, .88 if id in [0x18, 0x19, 0x1a] else .70, .06)
	elif kind == 2 or kind == 3:
		if bank == 3 and id in [0x68, 0x69]:
			if rows == 2:
				_strip(id, Surface.PILLAR, 1.86, .98)
			else:
				_strip(id, Surface.PILLAR, .98, .04)
		elif bank == 3 and id in [0x6c, 0x6d, 0x6e]:
			_strip(id, Surface.HALL_SCREEN, 1., .64)
		elif rows == 0:
			_strip(id, Surface.STONE, 1., 1.)
		elif bank == 3:
			_strip(id, Surface.HALL_PROP, .50, .07)
		else:
			_strip(id, Surface.FURNITURE, .55, .12)
	elif bank == 4 and ((kind == 4 and id in [0x20, 0x28, 0x29]) or (kind == 8 and id in [0x47, 0x4e, 0x4f])):
		# 火焰不参与方向光投影，火架的接触影由火光着色器按脚点计算。
		_strip(id, Surface.BRAZIER, .5, .02)
	elif bank == 17 and id in [0x28, 0x56]:
		_strip(id, Surface.STONE, .47, .03)
	elif kind == 4 or kind == 8:
		_strip(id, Surface.STONE, .15 if height <= 4 else .50, .02)
	elif kind == 5:
		# 连续树冠等高。陆地、临水树根均按镂空后的轮廓落到地面。
		if id == 0x59:
			_strip(id, Surface.STONE, 1.16, .62)
		elif id in [0x5a, 0x5b]:
			_strip(id, Surface.STONE, .62, .04)
		elif id in [0x0c, 0x0d, 0x0e, 0x0f, 0x50, 0x51]:
			_strip(id, Surface.LEAVES, 1.08, .035)
		else:
			_strip(id, Surface.LEAVES, 1.28, 1.28)
	elif kind == 1 and id == 0x1f:
		_strip(id, Surface.FURNITURE, .57, .05)
	elif kind == 1 and id in [0x06, 0x07, 0x0f, 0x97]:
		_strip(id, Surface.WALL_WALK, 1.5, 1.5)
	elif kind == 1 and id in [2, 3, 4, 5, 0x0b, 0x0c, 0x0d]:
		_city_wall(id, rows)
	elif bank in [7, 8, 11] and id == 0x2d:
		_strip(id, Surface.FURNITURE, .49, .06)
	elif bank == 6 and (id in [0x2c, 0x2d, 0x2e, 0x2f] or (id >= 0xc0 and id <= 0xc8)):
		_strip(id, Surface.FURNITURE, .48, .04)
	elif bank == 7 and (id in [0xd4, 0xd5, 0xdb, 0xdc] or (id >= 0x69 and id <= 0x6e)):
		_strip(id, Surface.FURNITURE, .42, .04)
	elif bank == 8 and id in [0x2e, 0x2f, 0xcd, 0xce, 0xd3]:
		_strip(id, Surface.FURNITURE, .48, .04)
	elif bank == 8 and id >= 0x20 and id <= 0x2f and id != 0x27:
		_city_wall(id, rows)
	elif bank == 8 and id >= 0x82 and id <= 0x85:
		return
	elif rows == 0 or (bank == 8 and height == 11):
		_strip(id, Surface.RAMPART, .64, .64)
	elif bank == 6 and id in [0x35, 0x36]:
		if rows == 2:
			_strip(id, Surface.PILLAR, 1.68, .9)
		else:
			_strip(id, Surface.PILLAR, .9, .08)
	elif bank == 6 and id >= 0x20 and id <= 0x2b and id != 0x27:
		if rows == 2:
			_strip(id, Surface.CANVAS, 1.55, .88)
		else:
			_strip(id, Surface.CANVAS, .88 if id >= 0x28 else .69, .05)
	elif _tree(kind, id, rows):
		_strip(id, Surface.LEAVES, .94, .86, 0, 6)
		_strip(id, Surface.LEAVES, .86, .10, 6)
	elif bank == 11:
		if id < 0x58:
			_strip(id, Surface.WALL, .72, .42)
		else:
			_strip(id, Surface.WALL, .42, .05)
	elif bank == 13 and id in [0x98, 0x99]:
		_strip(id, Surface.FURNITURE, .54, .06)
	elif bank == 15 and id in [0xb5, 0xbf]:
		_strip(id, Surface.ROOF, 2.205, 1.93, 8)
	else:
		# 一、二层屋檐和墙身按同一条脚线分段，不能在每格重置高度。
		match rows:
			4:
				_strip(id, Surface.ROOF, 3.30, 2.75)
			3:
				_strip(id, Surface.WALL, 2.75, 1.94)
			2:
				_strip(id, Surface.ROOF, 1.94 if height == 21 else 1.93, 1.38)
			1:
				_strip(id, Surface.WALL, 1.38, .04)


func _tree(kind: int, id: int, rows: int) -> bool:
	if kind == 1:
		return id == 0x0a or (id >= 0x43 and id <= 0x5f)
	if kind not in [6, 9]:
		return false
	if rows != 1:
		return false
	return (
		id
		in [
			7,
			0x27,
			0x34,
			0x38,
			0x39,
			0x3c,
			0x3d,
			0x40,
			0x41,
			0x42,
			0x49,
			0x4a,
			0x4b,
			0x4c,
			0x4d,
			0x69,
			0x6a,
			0x8e,
			0x93,
			0x94,
			0x95,
			0x96,
			0xab,
			0xac,
			0xad,
			0xae,
			0xaf,
			0xb3,
			0xb4,
			0xb5,
			0xb6,
			0xb7,
			0xba
		]
	)
