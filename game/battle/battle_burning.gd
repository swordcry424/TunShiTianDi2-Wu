extends Node2D
## 火场前景。主火线在全景材质中，赤壁的船队与甲板由 battle_deck 负责。
# 坐标均为 1280×720 战斗视口内的脚点，火苗始终来自 10 或 16 帧图集。
const DECKS = [
	[1, 65, 1],
	[51, 60, 1],
	[83, 60, 2],
	[116, 66, 1],
	[211, 69, 1],
	[233, 68, 2],
	[282, 65, 1],
	[364, 65, 1],
	[440, 68, 2],
	[457, 59, 1],
	[476, 58, 2],
	[509, 63, 1],
	[598, 71, 1],
	[649, 72, 2],
	[698, 60, 1],
	[854, 64, 1],
	[893, 61, 1],
	[973, 71, 2],
	[985, 72, 1],
	[1056, 58, 2],
	[1085, 64, 1],
	[1193, 65, 1],
	[1265, 64, 2]
]
const BRUSH = [
	[5, 90, 2],
	[31, 93, 1],
	[69, 88, 1],
	[149, 92, 1],
	[167, 98, 2],
	[191, 89, 3],
	[204, 100, 1],
	[229, 90, 2],
	[264, 95, 1],
	[337, 92, 1],
	[355, 96, 2],
	[426, 93, 1],
	[527, 93, 2],
	[541, 96, 1],
	[695, 90, 1],
	[728, 95, 2],
	[752, 90, 3],
	[776, 91, 2],
	[803, 97, 1],
	[812, 93, 2],
	[838, 88, 1],
	[900, 93, 1],
	[956, 94, 2],
	[993, 94, 1],
	[1071, 88, 1],
	[1083, 98, 2],
	[1134, 92, 1],
	[1248, 96, 2],
	[1270, 96, 3]
]
var extent := 640.
var origin_x := .5
var flanks := false
var fires: Array[Sprite2D] = []
var effect := ShaderMaterial.new()
var bank: Node2D


func prepare(flame):
	if not bank:
		bank = flame
		effect.shader = preload("res://game/battle/battle_fire.gdshader")
		effect.set_shader_parameter("distant", true)
		effect.set_shader_parameter("rising_glow", bank.rising_glow)
		for i in maxi(BRUSH.size(), DECKS.size()):
			var sprite := Sprite2D.new()
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			sprite.material = effect
			add_child(sprite)
			fires.append(sprite)
	hide()


const WALL_HEIGHT := {4: 73, 5: 66, 6: 83}
var _kind := -1
var _bowang := false
var _extent := 0.
var _origin := 0.
var _flanks := false
var _wall_y := 0
var _duration := PackedInt32Array()
var _offset := PackedInt32Array()
var _delay := PackedFloat64Array()


# 火根贴着原图的甲板或垛口。只有战场、起火方向或窗口宽度改变才需重新排放。
func _arrange(kind: int, bowang: bool, places: Array):
	_kind = kind
	_bowang = bowang
	_extent = extent
	_origin = origin_x
	_flanks = flanks
	_wall_y = 99 if bowang else WALL_HEIGHT.get(kind, 0)
	_duration.resize(places.size())
	_offset.resize(places.size())
	_delay.resize(places.size())
	for i in fires.size():
		var sprite := fires[i]
		sprite.visible = i < places.size()
		if not sprite.visible:
			continue
		var row: Array = places[i]
		var large: bool = row[2] >= 2 and (i % 3 != 1 or row[2] == 3)
		_duration[i] = 79 if large else 49
		_offset[i] = i * 37 + int(row[0])
		var height: float = row[2]
		var foot: float = row[1]
		if _wall_y != 0:
			foot = _wall_y + (foot - 93.) * .5
			height = minf(height, 2.)
			if bowang:
				foot = maxf(97., foot)
		sprite.position = Vector2(row[0], foot - 16. * height)
		sprite.scale = Vector2(-height if i % 3 == 1 else height, height)
		var x := .5 + (sprite.position.x - 640.) / (2. * extent)
		var distance := (
			1. - absf(x - .5) * 2. if flanks else absf(x - origin_x) / maxf(origin_x, 1. - origin_x)
		)
		_delay[i] = .46 * clampf(distance, 0., 1.)


func advance(kind: int, t: float, bowang: bool, progress: float, rain: float):
	show()
	var river := kind == 3
	var places := DECKS if river else BRUSH
	if kind != _kind or bowang != _bowang or extent != _extent or origin_x != _origin or flanks != _flanks:
		_arrange(kind, bowang, places)
	var tick := floori(t * 60. + .000001)
	for i in places.size():
		var sprite := fires[i]
		var ticks := _duration[i]
		var age := (tick + _offset[i]) % ticks
		var frame := (10 if ticks == 79 else 0) + (age + 1) / 5
		var p := float(age) / ticks
		sprite.texture = bank.frames[frame]
		sprite.self_modulate.r = 1. + bank.moves[frame].y / 2.
		sprite.flip_h = bank.flips[frame] != 0
		var delay := _delay[i]
		var fade := smoothstep(delay, delay + .48, progress) * (1. - rain * .52)
		sprite.self_modulate.a = (
			fade * (.68 + .08 * (i % 4)) * smoothstep(.0, .16, p) * (1. - smoothstep(.66, 1., p))
		)
