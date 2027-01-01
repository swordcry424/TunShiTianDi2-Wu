extends RefCounted
## 与 furniture.gdshaderinc 的局部坐标相同，以 16 像素表示一格。图像按物品与方向缓存，
## 红通道为宽的环境暗部，绿通道为贴住落脚位置的接触影。相邻物件取最大值，避免叠黑。

# 自由折屏中片在脚线后 6.5 像素，顶沿厚约 1.55 像素。贴墙时让背面也留在墙外。
const SCREEN_CLEARANCE := 9


static func make(
	img: Image, kind: String, bank: int, direction: int, side_light := false
) -> PackedInt32Array:
	var result := PackedInt32Array()
	var half := img.get_width() / 2
	var h := float(img.get_height())
	var wide := img.get_height() > 16
	var radius := 5.4 if kind == "jar" else 4.5
	var rear := -24. if wide else -12.
	if kind in ["counter", "draped"]:
		rear = -15.
	if kind == "cabinet":
		rear = -13.
	var stool_x := -2.5 if bank in [2, 14] else -1.5
	var center := Vector2(-.5, -4.6) if kind == "jar" else Vector2(stool_x, -3.5)
	var shift := Vector2(4.6, 2.9) if side_light else Vector2(1.65 * direction, 1.1)
	var bounds := img.get_used_rect()
	var legs := PackedInt32Array()
	if kind in ["desk", "table", "tray", "counter"]:
		for i in img.get_width():
			if img.get_pixel(i, bounds.end.y - 2).a > .5:
				legs.append(i - half)
	for x in range(-half - 7, half + 8):
		var dx := maxf(0., absf(x + .5) - half + 1.)
		var leg := 20.
		for i in legs:
			leg = minf(leg, absf(x - i))
		var wing := 7. if bank == 14 else 8.
		var plane := -6.5 + 4.7 * clampf((absf(x + .5) - half + wing) / wing, 0., 1.)
		for y in range(-32 if wide else -19, 9):
			var q := Vector2(x + .5, y + .5)
			var ambient := 0.
			var contact := 0.
			if kind in ["jar", "stool"]:
				var cast := (q - center - shift) / Vector2(radius * 1.27, radius)
				var base := (q - center) / Vector2(radius, radius * .73)
				ambient = .85 * exp(-cast.length_squared())
				contact = exp(-base.length_squared())
			elif kind == "chair":
				var gap := maxf(0., absf(q.y + 6.) - 5.)
				ambient = .77 * exp(-dx * dx / 9. - gap * gap / 8.)
				contact = exp(-dx * dx / 4. - gap * gap / 3.)
			elif kind == "screen":
				var delta := q.y - plane
				ambient = .85 * exp(-dx * dx / 9. - pow(delta - 1., 2.) / 14.)
				contact = exp(-dx * dx / 5. - pow(delta - .5, 2.) / 4.5)
			elif kind == "bed":
				# 床架缩进到铺盖以内。将接触影贴在架底，在原有空角处收圆。
				var d := (q + Vector2(.5, h * .5)).abs() - Vector2(half - 1.1, h * .5 - 1.55)
				var edge := maxf(0., (d + Vector2(2., 2.)).max(Vector2.ZERO).length() - 2.)
				ambient = .74 * exp(-edge * edge / 5.5)
				contact = .82 * exp(-edge * edge / 2.1)
			elif kind in ["cabinet", "draped"]:
				var gap := maxf(0., maxf(rear - q.y, q.y + 1.))
				ambient = .89 * exp(-dx * dx / 8. - gap * gap / 10.)
				contact = exp(-dx * dx / 3. - gap * gap / 2.5)
			else:
				var gap := maxf(0., maxf(rear + 2. - q.y, q.y + 1.))
				ambient = .73 * exp(-dx * dx / 8. - gap * gap / 8.)
				var dy := (
					minf(absf(q.y + 2.75), absf(q.y - rear - 2.15))
					if kind == "counter"
					else minf(absf(q.y + 1.78), absf(q.y - rear - 1.6))
				)
				contact = .98 * exp(-leg * leg / 4.8 - dy * dy / 5.) + .22 * ambient
			if side_light and kind not in ["jar", "stool"]:
				# 沿真实家具宽度投影，保留接触影在原脚点。
				var reach := 6. if kind in ["cabinet", "screen", "counter"] else 4.
				var side := maxf(0., absf(q.x - reach) - half + 1.)
				var end := maxf(0., absf(q.y) - 2.)
				ambient = maxf(ambient, .86 * exp(-side * side / 12. - end * end / 9.))
			if ambient > .004:
				result.append_array(PackedInt32Array([x, y, -roundi(255. * ambient)]))
			if contact > .004:
				result.append_array(PackedInt32Array([x, y, mini(255, roundi(255. * contact))]))
	return result


# 屋墙和帐篷侧缘在原图里已经向后收进数像素，斜边不能压到正门那条水平线上。
# 按每列最下方的不透明点生成柔影，留出一圈透明边距供线性过滤。阴影跟首层等比投影。
const BASELINE := 18
const MARGIN := 16
# 不同地图可在不同线程同时烘焙。每张布局只准备自己用到的笔刷。
var pens: Dictionary = {}


func foundation(art: Image, grove := false) -> Image:
	var width := art.get_width()
	var height := art.get_height()
	var stride := width + 2 * MARGIN
	var pixels := PackedByteArray()
	pixels.resize(stride * (BASELINE + 9) * 4)
	pixels.fill(255)
	for i in range(3, pixels.size(), 4):
		pixels[i] = 0
	var reach := 0 if grove else (3 if height <= 16 else (7 if height >= 48 else 5))
	if not pens.has(reach):
		var brush := PackedInt32Array()
		for j in range(-8, 8):
			for i in range(-11, 16):
				# 接触影紧贴墙脚，较淡的投影向右散开。前沿柔和收窄，避免铺满道路。
				var contact := exp(-i * i / 5.5 - pow(j + .5, 2.) / 3.4)
				var cast := exp(-pow(maxf(0., maxf(-i, i - reach)), 2.) / 18. - pow(j + .55, 2.) / 11.)
				if grove:
					contact = exp(-pow(i - .5, 2.) / 6. - pow(j + .5, 2.) / 2.5)
					cast = exp(-pow(i - 2., 2.) / 40. - pow(j + .4, 2.) / 8.)
				var value := roundi(255. * (.46 * cast + .34 * contact))
				if value > 0:
					brush.append_array(PackedInt32Array([i, j, value]))
		pens[reach] = brush
	var dots: PackedInt32Array = pens[reach]
	# 林带按单株树干留影。两个树脚之间可以透光，长排不再被当成一面墙。
	for x in range(8 if grove else 0, width, 16 if grove else 1):
		var y := height - 1
		while y >= height - 10 and art.get_pixel(x, y).a < .5:
			y -= 1
		if y < height - 10:
			continue  # 只剩挑檐的列不产生地面接触影。
		var offset := (x + MARGIN + (BASELINE + y + 1 - height) * stride) * 4 + 3
		for j in range(0, dots.size(), 3):
			var a := offset + 4 * (dots[j] + dots[j + 1] * stride)
			pixels[a] = maxi(pixels[a], dots[j + 2])
	var img := Image.create_from_data(stride, BASELINE + 9, false, Image.FORMAT_RGBA8, pixels)
	img.generate_mipmaps()
	return img
