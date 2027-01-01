extends Node2D
## 战斗火计的图块、翻转、偏移和帧序保存在 battle.fire。
const EffectFrames = preload("effect_frames.gd")
const INK = [Color(0., 0., 0., 0.), Color("ff4012"), Color("ff9e17"), Color("fff3a2")]
var frames: Array[ImageTexture] = []
var moves := PackedVector2Array()
var flips := PackedByteArray()
var fleck: ImageTexture
var rising_glow: ImageTexture
var flames: Array[Sprite2D] = []
var light := ShaderMaterial.new()


func prepare():
	if frames.is_empty():
		var data := EffectFrames.stream("res://data/battle/battle.fire")
		var id := data.get_u8()
		assert(id == 1)
		var sheet := EffectFrames.new(INK)
		var clip := sheet.read_clip(data)
		frames = clip.frames[0]
		moves = clip.moves[0]
		flips = clip.flip[0]
		assert(frames.size() == 26)
		# 火场余烬只取原版小火第九帧的一点，施计仍使用完整原帧。
		var pixel := sheet.originals[frames[8]].get_region(Rect2i(36, 29, 1, 1))
		assert(pixel.get_pixel(0, 0).a == 1.)
		pixel.set_pixel(0, 0, INK[3])
		fleck = ImageTexture.create_from_image(pixel)
		light.shader = preload("res://game/battle/battle_fire.gdshader")
		rising_glow = EffectFrames.bloom(sheet.sample(clip, 0, 9))
		light.set_shader_parameter("rising_glow", rising_glow)
		for i in 10:
			var flame := Sprite2D.new()
			flame.material = light
			flame.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			add_child(flame)
			flames.append(flame)
	hide()


static func seconds(large: bool) -> float:
	return (79. if large else 49.) / 60.


func present(feet: PackedVector2Array, hits: int, t: float, large: bool, _ambush := false):
	if hits == 0 or t < 0. or t >= 1.:
		hide()
		return
	show()
	var multiple := (hits & (hits - 1)) != 0
	light.set_shader_parameter("spread_gain", .72 if multiple else 1.)
	var size := 3. if large and multiple else 4.
	var count := 16 if large else 10
	var age := clampf(t, 0., .99999)
	# 原版首帧显示四次，其后每帧五次。所有目标同一时刻取同一张。
	var frame := (10 if large else 0) + int((age * (count * 5 - 1) + 1.000001) / 5.)
	for i in flames.size():
		var flame := flames[i]
		flame.visible = (hits & (1 << i)) != 0
		if not flame.visible:
			continue
		flame.texture = frames[frame]
		flame.self_modulate.r = 1. + moves[frame].y / 2.
		flame.flip_h = flips[frame] != 0
		flame.scale = Vector2(-size if i >= 5 else size, size)
		flame.position = feet[i] - Vector2(0, 16. * size)
