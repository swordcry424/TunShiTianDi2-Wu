extends RefCounted

# FC2 的 0117 皇帝与华佗、司马徽共用图案 86。只对皇帝副本中的三种原色分区换色。
const YELLOW := 0xfcf467ff
const INK := 0x600018ff
const SKIN := 0xffd8a0ff


static func emperor(strip: Image):
	for y in 16:
		for col in 96:
			var src := strip.get_pixel(col, y).to_rgba32()
			if src not in [YELLOW, INK, SKIN]:
				continue
			var x := col % 16
			var color := _imperial_color(src, col / 16, x, y)
			# 在原帧袍袖的实色边缘压暗背光侧，不改变透明像素。
			if (
				src == YELLOW
				and y >= 7
				and y <= 13
				and x >= 10
				and (x == 15 or strip.get_pixel(col + 1, y).a == 0.)
			):
				color = Color("c55415") if y >= 10 else Color("eb8c16")
			strip.set_pixel(col, y, color)


static func _imperial_color(src: int, frame: int, x: int, y: int) -> Color:
	var side := frame >= 4
	var back := frame in [2, 3]
	# 冠板、垂旒与下缘。保留原图间隔、竖线与两侧的悬珠。
	if y <= 3:
		if y == 3:
			return Color("831724")
		if src == INK:
			return Color("201727")
		if y == 2 and not side and x in [2, 13]:
			return Color("78ebce")
		return [Color("fff394"), Color("ffb222"), Color("ffe159")][y]
	# 脸、耳朵与鬓发。侧脸左侧的垂旒仍沿用冠上的金色。
	if src == SKIN:
		if y == 15:
			return Color("9e4728")
		if y == 7 or x in [4, 11]:
			return Color("f79868")
		return Color("ffdab0")
	if y <= 6:
		if src == INK:
			return Color("171323")
		if side:
			if x == 2:
				return Color("ffdf58")
			if x in [5, 7]:
				return Color("f6ad77")
			return Color("30233a")
		if back or x in [3, 12]:
			return Color("30233a")
		return Color("ef975c") if y == 4 else Color("ffbd83")
	# 沿原帧下巴的深色线分出须髯、领口及两侧的袍袖。
	if src == INK:
		if y == 9 and not side and not back and x in [7, 8]:
			return Color("c73530")
		if y == 13:
			return Color("5d152b")
		return Color("211627")
	if not side and not back and ((y in [8, 9] and x >= 5 and x <= 10) or (y == 10 and x >= 6 and x <= 9)):
		return [Color("68404a"), Color("473044"), Color("36263a")][y - 8]
	if side and ((y in [8, 9] and x < 6) or (y == 10 and x < 5)):
		return Color("493146")
	if back and y <= 8 and x >= 4 and x <= 11:
		return Color("39273a")
	if y >= 14:
		return Color("c52a28")
	if y >= 12:
		return Color("e17812")
	if y >= 10:
		return Color("ffb21a")
	return Color("ffe662")
