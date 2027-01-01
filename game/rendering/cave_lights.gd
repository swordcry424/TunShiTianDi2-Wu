extends RefCounted
## 俯视和低透视共用光源、遮挡与人物受光方向。地面用同一张岩墙图做逐像素软影。
var centers := PackedVector2Array()
var walls: Image


func configure(pixels: PackedVector2Array, ground: Image, mask: Image) -> ImageTexture:
	centers.clear()
	walls = null
	if pixels.is_empty():
		return null
	walls = Image.create_empty(ground.get_width(), ground.get_height(), false, Image.FORMAT_R8)
	for y in ground.get_height():
		for x in ground.get_width():
			var tile := ground.get_pixel(x, y)
			if tile.g8 != 13 or tile.r8 == 8:
				continue
			# 盆架与岩墙都是不可通行格，原分层中标有地面替换的支架和镂空部分不挡光。
			var layer := mask.get_pixel((tile.r8 % 16) * 16 + 8, (tile.r8 >> 4) * 16 + 8)
			if layer.r8 == 0 and layer.g8 == 0:
				walls.set_pixel(x, y, Color.WHITE)
	for point in pixels:
		var at := point / 16.
		centers.append(at)
		# 壁灯在岩墙上，灯座所在格允许向外发光。
		walls.set_pixelv(Vector2i(at), Color.BLACK)
	return ImageTexture.create_from_image(walls)


# xy 为指向光源的加权方向，z 为总亮度。两侧都有火时，人物两边一起受光，脚影收回脚下。
func incident(at: Vector2, time: float) -> Vector3:
	var sum := Vector3.ZERO
	for source in centers:
		var d := source - at
		var r2 := d.length_squared()
		if r2 >= 12.:
			continue
		var seed := source.dot(Vector2(4.37, 6.59))
		var pulse := 1. + .095 * sin(time * 5.9 + seed) + .08 * sin(time * 10.7 - seed)
		var power := pulse * exp(-r2 * .34) * (1. - smoothstep(7., 12., r2))
		for i in range(1, 7):
			var p := Vector2i((source - d * (i / 7.)).floor())
			if not Rect2i(Vector2i.ZERO, walls.get_size()).has_point(p) or walls.get_pixelv(p).r8 > 0:
				power *= .15
				break
		var dir := d / maxf(.85, d.length())
		sum += Vector3(dir.x, dir.y, 1.) * power
	return sum / maxf(1., sum.z)
