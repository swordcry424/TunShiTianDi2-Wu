extends RefCounted
## 露天山道在正俯视中保留原格。63 同图集的湖使用正常视角。
const PATHS := ["36", "62", "65", "66", "68"]


static func rock_origin(id: int) -> Vector2i:
	return Vector2i(id % 16, id >> 4) * 16


static func rock_layers(layers: Image, raw: Image):
	# 28、56 是同堆碎石的明土版和阴影版。两图相同的石色与墨线才归前景，
	# 共有底色从本图集取样，避免把其它山道的同号调色板当成黄土。
	var lit := rock_origin(0x28)
	var shade := rock_origin(0x56)
	for y in 16:
		for x in 16:
			var p := Vector2i(x, y)
			var c := raw.get_pixelv(lit + p)
			var solid := (c.r8 & 32) != 0
			var part := Color8(1, 2, 8) if solid else Color8(0, 2, 0)
			layers.set_pixelv(lit + p, part)
			layers.set_pixelv(shade + p, part)


# 山道不使用 G 的高位图块号。这里标记真彩可透出的底图，不占新纹理，
# R 脚线、B 高度保持不变。
const TRUE_COLOR := 0x80
const SKY := 0x20
const BRIDGE_WALL := {
	0x29: 0x1f,
	0x2a: 0x0f,
	0x2b: 0x0e,
	0x33: 0x30,
	0x34: 0x31,
	0x35: 0x32,
}
const FALL_WALL := {0x0c: 0x09, 0x0d: 0x0a, 0x3a: 0x09, 0x3b: 0x0a}


static func _cut(layers: Image, at: Vector2i, under: int):
	layers.set_pixelv(at, Color8(0, TRUE_COLOR | under, 0))


static func _outside(layers: Image, raw: Image, tile: int, direction: Vector2i, limit: int, source := -1):
	# 只从指定的外侧走到第一处有色像素。山石内部的墨线和栈板间的通长缝保留。
	var origin := rock_origin(tile)
	var along := Vector2i(abs(direction.y), abs(direction.x))
	var read_at := rock_origin(source) - origin if source >= 0 else Vector2i.ZERO
	var first := origin + direction.min(Vector2i.ZERO) * -15
	for i in 16:
		var at := first + i * along
		var count := 0
		while count < 16 and (raw.get_pixelv(read_at + at + count * direction).r8 & 2) == 0:
			count += 1
		if count == 16:
			continue
		# 崖顶下沿的黑色连着正面石壁。外层透天，较深处露出同侧的原岩。
		for j in mini(limit, count):
			_cut(layers, at + j * direction, SKY)
		if tile in [0x1a, 0x1b] and i >= 12:
			for j in range(limit, count):
				_cut(layers, at + j * direction, 0x26 if tile == 0x1a else 0x27)


static func _expose_wall(layers: Image, raw: Image, tile: int, wall: int, rows: int):
	var origin := rock_origin(tile)
	var back := rock_origin(wall)
	for y in rows:
		for x in 16:
			var p := Vector2i(x, y)
			if (raw.get_pixelv(origin + p).r8 & 2) == 0 and (raw.get_pixelv(back + p).r8 & 2) != 0:
				_cut(layers, origin + p, wall)


# 临路崖脚只候选最下两行连通的底黑。贴着另一块岩壁时仍画完整原格。
static func _foot(layers: Image, raw: Image, tile: int):
	var origin := rock_origin(tile)
	for x in 16:
		for y in [15, 14]:
			var p := origin + Vector2i(x, y)
			if (raw.get_pixelv(p).r8 & 2) != 0:
				break
			_cut(layers, p, 0x02)


static func path_layers(layers: Image, raw: Image):
	rock_layers(layers, raw)
	for id in [0x09, 0x0a, 0x0e, 0x0f, 0x1c, 0x1f, 0x22, 0x23, 0x24, 0x25, 0x27, 0x30, 0x31, 0x32]:
		_foot(layers, raw, id)
	# 12、13 上半格自带旧版方影。14、15 是左右对应的明土原图，下半格完全一致。
	for side in 2:
		var corner := Rect2i(rock_origin(0x12 + side), Vector2i(16, 8))
		layers.fill_rect(corner, Color8(0, TRUE_COLOR | (0x14 + side), 0))
		var inward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
		_outside(layers, raw, 0x12 + side, inward, 2, 0x14 + side)
	for id: int in BRIDGE_WALL:
		_expose_wall(layers, raw, id, BRIDGE_WALL[id], 8)
	for id: int in FALL_WALL:
		_expose_wall(layers, raw, id, FALL_WALL[id], 16)
	for id in [0x14, 0x16, 0x1a]:
		_outside(layers, raw, id, Vector2i.RIGHT, 2)
	for id in [0x15, 0x17, 0x1b, 0x6f, 0x70]:
		_outside(layers, raw, id, Vector2i.LEFT, 2)
	_outside(layers, raw, 0x26, Vector2i.RIGHT, 1)
	_outside(layers, raw, 0x27, Vector2i.LEFT, 1)
	for id in [0x07, 0x09, 0x0a, 0x0f, 0x1e, 0x1f, 0x30]:
		_outside(layers, raw, id, Vector2i.RIGHT, 1)
		_outside(layers, raw, id, Vector2i.LEFT, 1)
	for id in [0x3e, 0x54]:
		_outside(layers, raw, id, Vector2i.DOWN, 2)
	for id in [0x3f, 0x55]:
		_outside(layers, raw, id, Vector2i.UP, 2)
