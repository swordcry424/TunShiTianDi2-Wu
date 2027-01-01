extends Node2D
## 高清花瓣单独使用线性采样。标题、剑、光标与文字仍由原菜单按像素绘制。
static var _art: Array[ImageTexture] = []
var _paths := PackedVector4Array()
var seconds := 0.


func _init():
	show_behind_parent = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var local := RandomNumberGenerator.new()
	local.seed = 381427
	for i in 18:
		_paths.append(Vector4(local.randf(), local.randf(), local.randf(), local.randf() * TAU))


static func _prepare():
	if not _art.is_empty():
		return
	var sheet: Image = load("res://assets/title/petals.png")
	var cell := sheet.get_size() / 2
	for i in 4:
		var piece := sheet.get_region(Rect2i(Vector2i(i % 2, i / 2) * cell, cell))
		piece.fix_alpha_edges()
		piece.generate_mipmaps()
		_art.append(ImageTexture.create_from_image(piece))


func _draw():
	var area := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	draw_rect(area.grow(1.), Color.BLACK)
	if seconds <= 0.:
		return
	_prepare()
	if _art.is_empty():
		return
	var count := clampi(roundi(area.size.x * area.size.y / 80000.), 7, _paths.size())
	for i in count:
		var path := _paths[i]
		var layer := path.z
		var phase := path.w
		var age := fposmod(path.y + seconds * (35. + 40. * layer) / (area.size.y + 70.), 1.)
		var sway := sin(phase + seconds * (.76 + layer * .62))
		var x := (i + path.x) / float(count) * area.size.x + 23. * sway + (age - .5) * (142. + 176. * layer)
		var y := (area.size.y + 70.) * age - 35. + 5.8 * cos(phase + seconds * 1.9)
		var pos := area.position + Vector2(fposmod(x + 35., area.size.x + 70.) - 35., y)
		var tilt := phase + .72 * sway + (1. if i % 2 else -1.) * seconds * (.14 + layer * .23)
		var bright := .8 + .2 * cos(phase + seconds * 1.54)
		var alpha := (.60 + .37 * layer) * smoothstep(0., .8, seconds - path.x * .9)
		var size := Vector2.ONE * (20. + 16. * layer)
		draw_set_transform(pos, tilt)
		draw_texture_rect(_art[i % 4], Rect2(-size * .5, size), false, Color(1.,bright,bright,alpha))
	draw_set_transform_matrix(Transform2D.IDENTITY)
