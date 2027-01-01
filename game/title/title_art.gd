extends Node2D
## 开场和菜单共用原卡的五层题字、一把完整的剑及落定时的副标题。
const SCREEN_SIZE := Vector2(1280, 720)
const Layout = preload("res://game/ui/view_layout.gd")
const LOGO := Rect2(256, 64, 768, 216)
const LOGO_SIZE := Vector2(256, 72)
const SHEET := Vector2i(204, 134)
const SWORD := Rect2(0, 0, 204, 17)
const REST := Vector2(28, 49)
const CAPTION := Rect2(0, 17, 104, 21)
const CAPTION_POS := Vector2(72, 40)
# 每种原色只存一层透明蒙版，按各自的非空行紧排在副标题下方。
const BANDS := [
	Rect2(50, 1, 155, 29),
	Rect2(50, 20, 155, 12),
	Rect2(50, 23, 155, 19),
	Rect2(50, 24, 155, 18),
	Rect2(50, 24, 155, 18),
]
const DRAW_TICK := 395 - 353
const TURN_TICK := DRAW_TICK + 25
const SWORD_TICK := 431 - 353
const MENU_TICK := SWORD_TICK + 1
static var _sheet: ImageTexture
static var _inks: Array[PackedColorArray] = []
var ticks := 0.


func setup() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	if _sheet != null:
		return
	var image: Image = preload("res://assets/title/logo.png")
	# 副标题右侧是从原卡第 353、363、373、383 帧取出的四级调色板。
	for layer in BANDS.size():
		var colors := PackedColorArray()
		for key in 4:
			colors.append(image.get_pixel(int(CAPTION.end.x) + key, int(CAPTION.position.y) + layer))
		_inks.append(colors)
	_sheet = ImageTexture.create_from_image(image)


func fit(view: Vector2) -> void:
	var ratio := Layout.fc_scale(view)
	var zoom := LOGO.size.x / LOGO_SIZE.x * ratio
	# 方屏直接保留原版标题占屏比例，避免 2.81 倍被截成 2 倍。
	var phone := preload("res://game/ui/touch_layout.gd").phone_view()
	scale = Vector2.ONE * (floorf(zoom) if not phone and zoom >= 1. and view.x >= 1.6 * view.y else zoom)
	var center := (view - SCREEN_SIZE * ratio) * .5 + LOGO.get_center() * ratio
	position = (center - LOGO_SIZE * scale * .5).round()


func start() -> void:
	show()
	seek(0.)


func advance(dt: float) -> void:
	seek(ticks + dt * 60.)


# 首次启动即使读盘卡顿也走完飞剑动作。游戏内重看标题仍沿用原本的计时。
func advance_intro(dt: float) -> void:
	var next := ticks + dt * 60.
	if ticks < 30.:
		next = minf(next, ticks + 10.)
	elif ticks < DRAW_TICK:
		next = minf(next, DRAW_TICK)
	else:
		next = minf(next, ticks + 1.)
	seek(next)


func seek(frame_tick: float) -> void:
	ticks = frame_tick
	queue_redraw()


# 原卡每帧向左 16 像素，折返时向右 24 像素，越过落点一帧再回到 28。
# 只去掉旧画面的左右遮挡。直接绘制整把剑，保留题字范围之外的部分。
static func sword_x(time: float) -> float:
	var frame := floori(time)
	if frame <= TURN_TICK:
		return 236 - 16 * (frame - DRAW_TICK)
	if frame < SWORD_TICK - 1:
		return -164 + 24 * (frame - TURN_TICK)
	return REST.x


func _paint(canvas: CanvasItem, time: float) -> void:
	var fade := minf(time / 10., 3.)
	var key := mini(floori(fade), 2)
	var y := CAPTION.end.y
	for layer in BANDS.size():
		var band: Rect2 = BANDS[layer]
		var ink := _inks[layer][key].lerp(_inks[layer][key + 1], fade - key)
		canvas.draw_texture_rect_region(_sheet, band, Rect2(0, y, band.size.x, band.size.y), ink)
		y += band.size.y
	if time < DRAW_TICK:
		return
	var pos := Vector2(sword_x(time), REST.y)
	canvas.draw_texture_rect_region(_sheet, Rect2(pos, SWORD.size), SWORD)
	if time >= SWORD_TICK:
		canvas.draw_texture_rect_region(_sheet, Rect2(CAPTION_POS, CAPTION.size), CAPTION)


func paint_menu_logo(canvas: CanvasItem) -> void:
	# 跳过开场时也直接显示落定状态。按屏幕像素对齐，菜单布局独立缩放。
	canvas.draw_set_transform_matrix(canvas.get_global_transform().affine_inverse() * get_global_transform())
	_paint(canvas, SWORD_TICK)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw() -> void:
	_paint(self, ticks)
