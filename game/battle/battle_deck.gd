extends Node2D
## 仅限赤壁固定战 $1C。远处船阵、倒影和近处朱栏都以水面全景为坐标基准。
const Fleet = preload("res://game/paper/fleet.gd")
# 地平线上船舷的脚点、原格像素倍率、原卡帆面。原有船阵仅在赤壁战斗中分层。
const SHIPS = [
	[46, 57, 1, 0xcb],
	[161, 55, 1, 0xca],
	[187, 56, 1, 0xcb],
	[455, 57, 1, 0xca],
	[478, 57, 1, 0xcb],
	[726, 56, 1, 0xca],
	[895, 57, 1, 0xca],
	[1064, 57, 1, 0xcb],
	[1089, 57, 1, 0xca],
	[211, 66, 2, 0xca],
	[438, 65, 2, 0xcb],
	[620, 68, 3, 0xd2],
	[1026, 66, 2, 0xca],
	[1149, 65, 2, 0xcb]
]

var boards: ImageTexture
var rail: Sprite2D
var sill: Sprite2D
var stays: Node2D
var ships: Node2D
var shade: Sprite2D
var equipment: Node2D
var crests: Array[Sprite2D] = []


# 07/$20 是原版室内的横铺地板，00/$38 是木栏。只替换调色板及背景透明度。
func recolor(atlas: Image, id: int, palette: Dictionary) -> Image:
	var tile := atlas.get_region(Rect2i(0, id * 16, 16, 16))
	tile.convert(Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var original := tile.get_pixel(x, y).r8
			tile.set_pixel(x, y, palette[original])
	return tile


# 营帐 0E 的两组兵器架。按地图内原有顺序取出整件家具，沿用图集透明通道。
func rack_texture(grid: Image, paint: Image, area: Rect2i) -> Texture2D:
	var sprite := Image.create_empty(area.size.x * 16, area.size.y * 16, false, paint.get_format())
	for y in area.size.y:
		for x in area.size.x:
			var id := grid.get_pixelv(area.position + Vector2i(x, y)).r8
			sprite.blit_rect(paint, Rect2i((id % 16) * 16, (id >> 4) * 16, 16, 16), Vector2i(x, y) * 16)
	var cut := sprite.get_region(sprite.get_used_rect())
	# 保留营帐原帧的明暗，给逆光的枪杆降亮度，银尖在水面前仍能辨认。
	for y in range(4, 12):
		for x in cut.get_width():
			var c := cut.get_pixel(x, y)
			if c.a > 0. and (y < 8 or c.b8 > 150):
				cut.set_pixel(x, y, c * Color("654435"))
	return ImageTexture.create_from_image(cut)


func place_rack(tex: Texture2D, x: int, foot: int, zoom: int):
	for cast in [true, false]:
		var prop := Sprite2D.new()
		prop.texture = tex
		prop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		prop.centered = false
		prop.offset = Vector2(-floori(tex.get_width() * .5), -tex.get_height())
		prop.position = Vector2(x, foot)
		prop.scale = Vector2.ONE * zoom
		if cast:
			prop.scale.y *= -.22
			prop.modulate = Color("200f1b77")
		else:
			# 以原图透明通道做短投影，枪尖不和后方浪花混色。
			var edge := prop.duplicate() as Sprite2D
			edge.position += Vector2(2, 1)
			edge.modulate = Color("111529c0")
			equipment.add_child(edge)
		equipment.add_child(prop)


func prepare() -> void:
	if boards:
		return
	var parts: Image = preload("res://assets/battle/deck.png")
	var floor_tile := recolor(parts, 0, {0: Color("ad7952"), 1: Color("be9062"), 2: Color("c39867")})
	boards = ImageTexture.create_from_image(floor_tile)
	_prepare_ships()
	_prepare_rail(parts)
	_prepare_equipment()


func _prepare_ships() -> void:
	ships = Node2D.new()
	add_child(ships)
	var tiles := {}
	for id in Fleet.SHIPS:
		tiles[id] = Fleet.tile(id)
	var chain := Fleet.tile(0xc8)
	for row in SHIPS:
		for mirror in [true, false]:
			var hull := Sprite2D.new()
			hull.texture = tiles[row[3]]
			hull.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			hull.offset = Vector2(0, -8)
			hull.position = Vector2(row[0], row[1])
			var zoom: float = row[2]
			hull.scale = Vector2(zoom, zoom * (-.30 if mirror else 1.))
			hull.modulate = (
				Color("93cada66") if mirror else (Color("91abbabc") if zoom == 1. else Color("d7d7ccee"))
			)
			ships.add_child(hull)
	_prepare_stays(chain)


func _prepare_stays(chain: Texture2D) -> void:
	# 舷侧斜索取自赤壁水阵的连船链，末节压在上横档后面。
	stays = Node2D.new()
	add_child(stays)
	for side in [-1, 1]:
		for distance in [390, 565]:
			var line := Sprite2D.new()
			line.texture = chain
			line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			line.region_enabled = true
			line.region_rect = Rect2(0, 0, 16, 48)
			line.offset.y = -24
			line.position = Vector2(640 + side * distance, 72)
			line.scale = Vector2.ONE * 2
			line.rotation = side * .49
			stays.add_child(line)


func _prepare_rail(wood: Image) -> void:
	# 桥板 $40 的整条包边在最下一档后方接住甲板。
	var edging := recolor(wood, 1, {0: Color("491e21"), 1: Color("973523"), 2: Color("d6723d")})
	sill = Sprite2D.new()
	sill.texture = ImageTexture.create_from_image(edging.get_region(Rect2i(0, 0, 16, 4)))
	sill.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sill.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sill.region_enabled = true
	sill.scale = Vector2.ONE * 3
	sill.position = Vector2(640, 105)
	add_child(sill)
	var section := _rail_section(wood)
	rail = sill.duplicate() as Sprite2D
	rail.texture = ImageTexture.create_from_image(section)
	rail.position = Vector2(640, 84)
	add_child(rail)
	# 船栏和投影共享同一原帧，光从远景照向甲板。
	shade = rail.duplicate() as Sprite2D
	shade.flip_v = true
	shade.position = Vector2(640, 120)
	shade.scale.y = 1.
	shade.modulate = Color("20112350")
	add_child(shade)


func _rail_section(wood: Image) -> Image:
	var fence := recolor(
		wood, 2, {0: Color("411b23"), 1: Color("a33624"), 2: Color("ec8444"), 3: Color.TRANSPARENT}
	)
	var brass := recolor(
		wood, 2, {0: Color("aa642c"), 1: Color("fbb640"), 2: Color("fff2a4"), 3: Color.TRANSPARENT}
	)
	# 金顶、柱箍与铜脚只换色。中间多接一档完整的榫头、横木和空隙。
	var section := Image.create_empty(80, 18, false, Image.FORMAT_RGBA8)
	for x in range(0, 80, 4):
		var sx := 0 if x == 0 else 4
		section.blit_rect(fence, Rect2i(sx, 3, 4, 6), Vector2i(x, 0))
		section.blit_rect(fence, Rect2i(sx, 4, 4, 5), Vector2i(x, 6))
		section.blit_rect(fence, Rect2i(sx, 9, 4, 7), Vector2i(x, 11))
	section.blit_rect(brass, Rect2i(0, 3, 4, 3), Vector2i.ZERO)
	section.blit_rect(brass, Rect2i(0, 13, 4, 2), Vector2i(0, 15))
	for y in [3, 14]:
		for x in 4:
			section.set_pixel(x, y, section.get_pixel(x, y) * Color("77616a"))
	return section


func _prepare_equipment() -> void:
	equipment = Node2D.new()
	add_child(equipment)
	var grid: Image = preload("res://assets/maps/grids/0e.png")
	var tent: Image = preload("res://assets/maps/tiles/0e.png")
	var short_rack := rack_texture(grid, tent, Rect2i(2, 4, 2, 2))
	var long_rack := rack_texture(grid, tent, Rect2i(11, 6, 3, 2))
	place_rack(long_rack, 354, 116, 3)
	place_rack(short_rack, 952, 116, 3)


func fit(extent: float):
	# 只沿水平方向重复原栏杆，任意宽度都在中线对齐。
	var width := ceilf(extent / rail.scale.x) + 2.
	sill.region_rect = Rect2(-width, 0., width * 2., sill.texture.get_height())
	rail.region_rect = Rect2(42. - width, 0., width * 2., rail.texture.get_height())
	shade.region_rect = rail.region_rect


func illuminate(fire_phase: int, warmth: float):
	equipment.modulate = Color.WHITE.lerp(Color("ffaa74"), warmth)
	ships.modulate = Color.WHITE.lerp(Color("e48e58"), warmth)
	stays.modulate = Color.WHITE.lerp(Color("ffad7a"), warmth)
	var hot := Color(1.15, .73, .48).darkened([.11, 0., .05][fire_phase]) if fire_phase >= 0 else Color.WHITE
	rail.modulate = Color.WHITE.lerp(hot, warmth)
	sill.modulate = rail.modulate


# 原水计 $08 的十六个浪头帧接在船阵与栏杆之间。船体和倒影使用同一条水线。
func wind(age: float, power: float, clip: Dictionary):
	modulate = Color.WHITE.lerp(Color(.69, .94, 1.19), power)
	shade.modulate.a = lerpf(.314, .55, power)
	for i in SHIPS.size():
		var row: Array = SHIPS[i]
		var y: float = row[1] + roundf(sin(age * 4. + float(row[0]) * .021) * power * row[2])
		ships.get_child(2 * i).position.y = y
		ships.get_child(2 * i + 1).position.y = y
	if power > 0. and crests.is_empty():
		for i in 8:
			var wave := Sprite2D.new()
			wave.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			wave.scale = Vector2.ONE * (1 + i % 2)
			add_child(wave)
			move_child(wave, stays.get_index())
			crests.append(wave)
	for i in crests.size():
		var wave := crests[i]
		wave.visible = power > 0.
		if not wave.visible:
			continue
		var t := fposmod(age + .63 * i, float(clip.ticks) / 60.)
		var frame := (floori(t * 60.) + 1) / int(clip.step)
		wave.texture = clip.frames[0][frame]
		wave.position = Vector2(103 + i * 157 - roundf(t * 33.), 62 + i % 3 * 3)
		wave.modulate = Color(
			1.2, 1.25, 1., power * .84 * smoothstep(0., .2, t) * (1. - smoothstep(1., 1.31, t))
		)
