extends Node2D
## FC2 计策原帧。按原始色号着色，透明边距只供当前帧的亮部扩散。
const EffectFrames = preload("effect_frames.gd")
const SIZE = 64
const INK = {
	3: [Color.TRANSPARENT, Color("69301d"), Color("d8862f"), Color("ffe58a")],
	5: [Color.TRANSPARENT, Color("e35f1d"), Color("ffb52c"), Color("fff9ac")],
	6: [Color.TRANSPARENT, Color("3b4057"), Color("929bb2"), Color("fff7df")],
	7: [Color.TRANSPARENT, Color("f5ab33"), Color("ffdb62"), Color("ffffeb")],
	8: [Color.TRANSPARENT, Color("183780"), Color("219fe8"), Color("c6faff")],
	9: [Color.TRANSPARENT, Color("183780"), Color("219fe8"), Color("c6faff")]
}
const GAIN = {3: .22, 5: .62, 6: .18, 7: .48, 8: .38, 9: .33}
var clips := {}
var sprites: Array[Sprite2D] = []
var light := ShaderMaterial.new()
var _opposite := ShaderMaterial.new()

var spray: Array[Texture2D] = []
var _source: StreamPeerBuffer
var _last_bounds := Vector4.ZERO


# 标题每次只展开一组计策。若玩家提早开战，从当前游标继续读完余下的组。
func prepare_next() -> bool:
	if not sprites.is_empty():
		return true
	if _source == null:
		_source = EffectFrames.stream("res://data/battle/battle.tactics")
	_read_clip(_source)
	if _source.get_position() < _source.get_size():
		return false
	_source = null
	light.shader = preload("res://game/battle/battle_tactics.gdshader")
	_opposite.shader = light.shader
	for i in 10:
		var sprite := Sprite2D.new()
		sprite.material = light if i < 5 else _opposite
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.scale = Vector2(3, 3)
		add_child(sprite)
		sprites.append(sprite)
	hide()
	return true


func prepare():
	while not prepare_next():
		pass
	hide()


func _read_clip(file: StreamPeerBuffer):
	var id := file.get_u8()
	var sheet := EffectFrames.new(INK[id])
	var clip := sheet.read_clip(file)
	clip.regions = []
	clip.bloom = []
	for side in 2:
		var regions: Array[Rect2i] = []
		var lights: Array[ImageTexture] = []
		var cache := {}
		for i in clip.frames[side].size():
			var pose: ImageTexture = clip.frames[side][i]
			var delta: Vector2 = clip.moves[side][i]
			# 双方均按 8 像素对齐时，整组平移与泛光缩图同相，直接平移精灵。
			var paired := Vector2i(clip.moves[1 - side][i])
			if (
				delta == Vector2.ZERO
				or (Vector2i(delta) % 8 == Vector2i.ZERO and paired % 8 == Vector2i.ZERO)
			):
				regions.append(_glow_bounds(sheet.originals[pose]))
				lights.append(null)
				continue
			var shifted := sheet.sample(clip, side, i)
			if clip.flip[side][i]:
				shifted.flip_x()
			regions.append(_glow_bounds(shifted))
			var key := [pose, delta, clip.flip[side][i]]
			if not cache.has(key):
				cache[key] = EffectFrames.bloom(shifted)
			lights.append(cache[key])
		clip.regions.append(regions)
		clip.bloom.append(lights)
	clips[id] = clip
	# 东风的三片水花来自水计。趁原帧仍在内存中取样，免去战斗中从显卡读回。
	if id == 8:
		_cut_spray(sheet.sample(clip, 1, 7), Rect2i(29, 25, 6, 3))
	elif id == 9:
		var water := sheet.sample(clip, 1, 13)
		_cut_spray(water, Rect2i(25, 31, 1, 2))
		_cut_spray(water, Rect2i(41, 29, 1, 1))


func _cut_spray(image: Image, rect: Rect2i):
	var cut := image.get_region(rect)
	for y in cut.get_height():
		for x in cut.get_width():
			var c := cut.get_pixel(x, y)
			if c.a > 0.:
				cut.set_pixel(x, y, Color("dbffff") if c.g > .5 else Color("88cbea"))
	spray.append(ImageTexture.create_from_image(cut))


# 最远的泛光采样是 LOD 2.45，覆盖到第三级缩图。向外对齐 8 像素，
# 再为双线性采样和浮点边界留出半格加一像素。绘制坐标和 UV 不变。
static func _glow_bounds(image: Image) -> Rect2i:
	var used := image.get_used_rect()
	var first := used.position / 8 * 8
	var last := (used.end + Vector2i(7, 7)) / 8 * 8
	return Rect2i(first, last - first).grow(5).intersection(Rect2i(0, 0, SIZE, SIZE))


# 反射或混合命中时取两个方向的并集。
func _set_bounds(clip: Dictionary, frame: int, hits: int):
	var area: Rect2i = clip.regions[0 if hits & 31 else 1][frame]
	if hits & 31 and hits & 992:
		area = area.merge(clip.regions[1][frame])
	var bounds := Vector4(area.position.x, area.position.y, area.end.x, area.end.y) / SIZE
	if bounds != _last_bounds:
		light.set_shader_parameter("glow_bounds", bounds)
		_opposite.set_shader_parameter("glow_bounds", bounds)
		_last_bounds = bounds


func seconds(id: int) -> float:
	return clips[id].ticks / 60.


func present(feet: PackedVector2Array, hits: int, t: float, id: int):
	if hits == 0 or t >= 1. or not clips.has(id):
		hide()
		return
	var clip: Dictionary = clips[id]
	# 原播放器先自增计时器，第一帧少一次。快战与总攻按出手进度采样。
	var tick := clampi(floori(t * clip.ticks + .000001), 0, clip.ticks - 1)
	var frame: int = (tick + 1) / int(clip.step)
	_set_bounds(clip, frame, hits)
	var multiple := (hits & (hits - 1)) != 0
	var envelope := lerpf(.50, 1., smoothstep(0., .12, t)) * (1. - smoothstep(.80, 1., t))
	_opposite.set_shader_parameter("hdr", light.get_shader_parameter("hdr"))
	for side in 2:
		var mat := light if side == 0 else _opposite
		var move: Vector2 = clip.moves[side][frame] if clip.bloom[side][frame] else Vector2.ZERO
		if clip.flip[side][frame]:
			move.x = -move.x
		mat.set_shader_parameter("shift", move)
		mat.set_shader_parameter("glow", clip.bloom[side][frame])
		mat.set_shader_parameter("water", id in [8, 9])
		mat.set_shader_parameter("gain", float(GAIN[id]) * (.63 if multiple else 1.) * envelope)
	for i in sprites.size():
		var sprite := sprites[i]
		sprite.visible = (hits & (1 << i)) != 0
		if not sprite.visible:
			continue
		var side := i / 5
		sprite.texture = clip.frames[side][frame]
		sprite.offset = Vector2.ZERO if clip.bloom[side][frame] else clip.moves[side][frame]
		sprite.flip_h = clip.flip[side][frame] != 0
		sprite.position = feet[i] + clip.offset[side] * sprite.scale
	show()
