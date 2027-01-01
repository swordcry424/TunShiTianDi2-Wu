extends RefCounted
## 标题、战斗和行军界面共用同一语言和字库。像素字在原生 16 点栅格上排版。
const Chinese = preload("res://game/ui/chinese.gd")
const Difficulty = preload("res://game/battle/difficulty.gd")
const PIXEL_SIZE := Chinese.GRID
const TEXT_SCALE := float(Chinese.BODY) / PIXEL_SIZE
const WHITE := Color("fffbf8")
const DIM := Color("c8c4c6")
const GOLD := Color("f8da9d")
const RULE := Color("575659")
const RED := Color("ff9888")
const INK_EDGE := Color("15122599")
var ui
var army
var s: Dictionary
var p: Dictionary
var config: Dictionary
var icons := {}
var chinese: Chinese
var bars := {}
var bar_source: Image
## 资料页在方屏上展开行距。只调整坐标，头像与字形始终等比。
var row_spacing := 1.
var choice_scale := 1.


func page_y(y: float) -> float:
	return 360. + (y - 360.) * row_spacing


func setup(control):
	ui = control
	chinese = ui.chinese
	army = ui.army
	config = ui.host.game_data.table("ui")
	setup_icons()
	bar_source = preload("res://assets/ui/hp_bar.png").duplicate() as Image
	bar_source.convert(Image.FORMAT_RGBA8)


func setup_icons() -> void:
	icons.Board = preload("res://assets/ui/board.png")
	icons.PortraitBoard = preload("res://assets/ui/portrait_board.png")
	icons.BattleTarget = preload("res://assets/ui/battle_target.png")
	# 原游标朝下，翻转和旋转只改副本。
	var arrow := preload("res://assets/ui/cursor.png").duplicate() as Image
	icons.Cursor = ImageTexture.create_from_image(arrow)
	var up := arrow.duplicate() as Image
	up.flip_y()
	icons.up = ImageTexture.create_from_image(up)
	arrow.rotate_90(CLOCKWISE)
	icons.left = ImageTexture.create_from_image(arrow)
	arrow.flip_x()
	icons.right = ImageTexture.create_from_image(arrow)


func text(x: float, y: float, w: float, value, pt := 30, color := WHITE, align := 0, offset_y := 0):
	draw_label(x, y, w, chinese.display(str(value)), pt, color, align, offset_y)


func draw_label(
	x: float,
	y: float,
	w: float,
	label: String,
	pt := 30,
	color := WHITE,
	align := 0,
	offset_y := 0,
	visible_count := -1
):
	if label.is_empty() or visible_count == 0:
		return
	y = page_y(y)
	var type_scale := maxf(choice_scale, minf(row_spacing, 1.25))
	# 按全文确定字号，避免长句逐字显示时中途缩放。
	var ink := label if visible_count < 0 else label.left(visible_count)
	if not ui.pixel:
		var system_font: Font = ui.get_theme_default_font()
		pt = roundi(pt * type_scale)
		var points := clampi(
			floori(pt * w / maxf(1., system_font.get_string_size(label, 0, -1, pt).x)), 1, pt
		)
		var baseline := roundf(y + (system_font.get_ascent(points) - system_font.get_descent(points)) * .5)
		ui.draw_string(system_font, Vector2(x, baseline + offset_y), ink, align, w, points, color)
		return
	var ratio: float = ui.get_global_transform().get_scale().x
	var view: Vector2 = ui.get_viewport_rect().size
	var run := chinese.pixel_run(
		PackedStringArray([label]), w, ratio, roundi(Chinese.BODY * type_scale), view.x <= view.y * 1.6
	)
	var top := roundf((y + offset_y - run.points * run.scale * .5) * ratio) / ratio
	var left := roundf((x + (w - run.width) * align * .5) * ratio) / ratio
	ui.draw_set_transform(Vector2(left, top), 0, Vector2.ONE * run.scale)
	ui.draw_string(run.font, Vector2(0, run.font.get_ascent(run.points)), ink, 0, -1, run.points, color)
	ui.draw_set_transform(Vector2.ZERO)


func frame(x: float, y: float, w: float, h: float, portrait := false):
	y = page_y(y)
	h *= row_spacing
	var tex: Texture2D = icons.PortraitBoard if portrait else icons.Board
	var border := 10 if portrait else 11
	var scale := 1.5 if portrait else 18. / 11.
	var edges := Vector2.ONE * border
	ui.draw_set_transform(Vector2(x, y), 0, Vector2.ONE * scale)
	RenderingServer.canvas_item_add_nine_patch(
		ui.get_canvas_item(),
		Rect2(0, 0, w / scale, h / scale),
		Rect2(Vector2.ZERO, tex.get_size()),
		tex.get_rid(),
		edges,
		edges,
		RenderingServer.NINE_PATCH_STRETCH,
		RenderingServer.NINE_PATCH_STRETCH,
		true,
		Color.WHITE
	)
	ui.draw_set_transform(Vector2.ZERO)


func cursor(x: float, y: float, dir := "right", w := 12, h := 21):
	ui.draw_texture_rect(icons[dir], Rect2(roundf(x), roundf(page_y(y) - h * .5), w, h), false)


func face(x: float, y: float, id: int, width: float, framed := false, enemy := false):
	portrait(x, y, army.face(id), width, framed, enemy)


func portrait(x: float, y: float, tex: Texture2D, width: float, framed: bool, on_right: bool):
	if not tex:
		return
	var flip := preload("res://game/ui/dialogue_metrics.gd").flip_face(tex, on_right)
	var top := page_y(y + width * .5) - width * .5
	ui.draw_texture_rect(tex, Rect2(x, top, -width if flip else width, width), false)
	if framed:
		frame(x, y, width, width, true)


func line(x: float, y: float, w: float):
	ui.draw_rect(Rect2(x, page_y(y), w, 2), RULE)


# 开始游戏时只允许点左边的三行。文字说明不接收触摸，避免误开新档。
const PICKER := Rect2(280, 304, 720, 344)


static func difficulty_row(i: int, starting: bool, area := PICKER) -> Rect2:
	if starting:
		var width := clampf(roundf(area.size.x * .275), 160., 198.)
		return Rect2(area.position.x + 15, 378 + i * 85, width - 30, 85)
	return Rect2(296, 256 + i * 66, 688, 66)


static func difficulty_at(point: Vector2, starting: bool, area := PICKER) -> int:
	for i in Difficulty.NAMES.size():
		if difficulty_row(i, starting, area).has_point(point):
			return i
	return -1


func difficulty_panel(selected: int, current := -1, hint := "", area := PICKER) -> void:
	if current < 0:
		var left := area.position.x
		var list_width := difficulty_row(0, true, area).size.x + 30
		var panel := left + list_width + 14
		var width := area.end.x - panel
		frame(left, 304, list_width, 344)
		frame(panel, 304, width, 344)
		text(left + 15, 345, list_width - 30, "选择难度", 31, GOLD, 1)
		text(panel + 25, 345, 80, "说明", 31, GOLD)
		text(panel + 100, 345, width - 125, "可在设置中更改", 25, DIM, 2)
		line(left + 20, 378, list_width - 40)
		line(panel + 25, 378, width - 50)
		for i in Difficulty.NAMES.size():
			var y := difficulty_row(i, true, area).get_center().y
			if i == selected:
				cursor(left + list_width * .5 - 63., y)
			text(left + 24, y, list_width - 34, Difficulty.NAMES[i], 32, GOLD if selected == i else WHITE, 1)
		var details: Array = Difficulty.DESCRIPTIONS[selected]
		for i in details.size():
			text(panel + 25, 439 + i * 53, width - 50, details[i], 29, WHITE)
		line(panel + 25, 551, width - 50)
		text(panel + 25, 598, width - 50, "随机野战均按原版规则出招", 25, DIM, 1)
		return
	frame(280, 184, 720, 352)
	text(312, 223, 184, "选择难度", 32, GOLD)
	text(504, 223, 462, "当前难度　" + Difficulty.NAMES[current], 25, DIM, 2)
	line(306, 254, 668)
	for i in Difficulty.NAMES.size():
		var center := difficulty_row(i, false).get_center().y
		var active := selected == i
		if active:
			cursor(311, center)
		text(338, center, 80, Difficulty.NAMES[i], 31, GOLD if active else WHITE, 1)
		text(446, center, 526, Difficulty.HELP[i], 26, WHITE if active else DIM)
	line(306, 456, 668)
	text(309, 494, 662, hint if hint else "随机野战均按原版规则出招", 25, GOLD if hint else DIM, 1)


func gauge(rect: Rect2, fraction: float, ink: Color, enemy := false, edge := 0., marks := 0):
	if fraction <= 0:
		return
	# 兵力条 每格占 3 像素，白刻度间隔 4 格。战斗截取完整 64 格，装备页仍取半幅。
	var width := marks * 3 if marks else bar_source.get_width() / 2
	var key := [ink, enemy, width]
	if not bars.has(key):
		var img := bar_source.get_region(
			Rect2i(0 if enemy else bar_source.get_width() - width, 3, width, bar_source.get_height() - 3)
		)
		img.flip_x()
		for y in img.get_height():
			for x in width:
				var c := img.get_pixel(x, y)
				if c.a > 0 and c.g8 < 192:
					img.set_pixel(x, y, ink)
		bars[key] = ImageTexture.create_from_image(img)
	var tex: Texture2D = bars[key]
	var frac := clampf(fraction, 0., 1.)
	var source := Rect2(Vector2.ZERO, tex.get_size())
	if enemy:
		rect.position.x += rect.size.x * (1. - frac)
		source.position.x += source.size.x * (1. - frac)
	rect.size.x *= frac
	source.size.x *= frac
	# 描边跟随实际剩余长度，在原图外侧绘制，不吞掉最后一格或内部白刻度。
	if edge > 0.:
		ui.draw_rect(rect.grow(edge), INK_EDGE)
	ui.draw_texture_rect_region(tex, rect, source)


func row(bounds: Rect2, i: int, count: int) -> Rect2:
	var h := bounds.size.y / count
	return Rect2(bounds.position.x, bounds.position.y + i * h, bounds.size.x, h)


func choices(bounds: Rect2, rows: Array, selected: int, active := true, cap := 8, pt := 30, pinned := false):
	frame(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y)
	if rows.is_empty():
		return
	var count := mini(cap, rows.size())
	var first := clampi(selected - count + 1, 0, rows.size() - count)
	var inner := bounds.grow(-13)
	for i in range(first, first + count):
		var r := row(inner, i - first, count)
		if i == selected and (active or pinned):
			cursor(r.position.x, r.get_center().y)
		var ink := GOLD if i == selected and not active and not pinned else WHITE
		text(r.position.x + 13, r.get_center().y, r.size.x - 26, rows[i], pt, ink, 1)
	if first + count < rows.size():
		cursor(bounds.get_center().x - 9, bounds.end.y - 12, "Cursor", 18, 10)


func msg(label: String, y := 631):
	frame(284, y, 712, 66)
	text(305, y + 33, 670, label, 27, GOLD, 1)
