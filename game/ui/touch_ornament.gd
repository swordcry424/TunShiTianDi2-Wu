@tool
class_name TouchOrnament
extends Control
## 方向键和 A/B 的边框。两种方向键复用同一组箭头和按下反馈。

@export var direction_pad := false:
	set(value):
		direction_pad = value
		queue_redraw()

var cross := false:
	set(value):
		if cross != value:
			cross = value
			queue_redraw()

const INK := Color(0.075, 0.05, 0.035, 0.40)
const GOLD := Color(1.0, 0.85, 0.55, 0.62)
const FINE := Color(1.0, 0.85, 0.55, 0.44)
const RADIUS := 174.0
const ARM := 60.0
const GAP := PI / 10.0

# 手机按实际显示尺寸缓存原有的卷云与边框。箭头、字母、触摸坐标仍在原控件上。
var _surface: SubViewport
var _drawing: TouchOrnament


func cache_border() -> void:
	if scale.x <= 0. or scale.y <= 0.:
		return
	if not _surface:
		_surface = SubViewport.new()
		_surface.transparent_bg = true
		_surface.disable_3d = true
		_surface.gui_disable_input = true
		_surface.gui_snap_controls_to_pixels = false
		add_child(_surface, false, Node.INTERNAL_MODE_BACK)
		_drawing = TouchOrnament.new()
		_drawing.direction_pad = direction_pad
		_surface.add_child(_drawing)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://game/ui/touch_cache.gdshader")
		material = mat
	elif (
		_drawing.scale == scale
		and _drawing.size == size
		and _drawing.cross == cross
		and _drawing.modulate == modulate
	):
		return
	_surface.size = Vector2i((size * scale).ceil())
	_drawing.size = size
	_drawing.scale = scale
	_drawing.cross = cross
	_drawing.modulate = modulate
	_surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _notification(what: int) -> void:
	# 安卓回到前台时可能重建渲染目标，重新提交一次静态边框。
	if what == NOTIFICATION_APPLICATION_RESUMED and _surface:
		_surface.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	if _surface:
		# 缩放预览沿用缓存的局部尺寸，边框和字母一起跟随控件缩放。
		var cached_size := Vector2(_surface.size) / _drawing.scale
		draw_texture_rect(_surface.get_texture(), Rect2(Vector2.ZERO, cached_size), false)
		return
	var count := 4 if direction_pad else 2
	var step := TAU / count
	var origin := size * 0.5
	var scale_factor := size.x / 400.0
	var width := 3.4 if direction_pad else 6.5
	if direction_pad and cross:
		draw_set_transform(origin, 0.0, Vector2.ONE * scale_factor)
		var border := _cross_border(0.0)
		draw_colored_polygon(border, INK)
		_stroke(border, width)
		draw_polyline(_cross_border(9.0), FINE, width * 0.58, true)
		draw_set_transform(Vector2.ZERO)
		return
	for i in count:
		var angle := i * step + (PI * 0.25 if direction_pad else 0.0)
		draw_set_transform(origin, angle, Vector2.ONE * scale_factor)
		var start := -PI * 0.5 + GAP
		var end := -PI * 0.5 + step - GAP
		draw_arc(Vector2.ZERO, RADIUS, start, end, 44, INK, width * 2.15, true)
		draw_arc(Vector2.ZERO, RADIUS, start, end, 44, GOLD, width, true)
		draw_arc(Vector2.ZERO, RADIUS - 11, start + 0.025, end - 0.025, 44, FINE, width * 0.58, true)
		_cloud(width)
		if direction_pad:
			draw_set_transform(origin, angle + step * 0.5, Vector2.ONE * scale_factor)
			_fret()
	draw_set_transform(Vector2.ZERO)


## 四个键臂连成一块，中心不叠色。内外两圈与圆盘共用描边。
static func _cross_border(inset: float) -> PackedVector2Array:
	var half := ARM - inset
	var tip := RADIUS - inset
	var points := PackedVector2Array()
	for i in 4:
		var rotation := Transform2D(i * PI * 0.5, Vector2.ZERO)
		for point in [
			Vector2(-half, -half - 6),
			Vector2(-half, -tip + 10),
			Vector2(-half + 10, -tip),
			Vector2(half - 10, -tip),
			Vector2(half, -tip + 10),
			Vector2(half, -half - 6)
		]:
			points.append(rotation * point)
	points.append(points[0])
	return points


func _stroke(line: PackedVector2Array, width: float) -> void:
	draw_polyline(line, INK, width * 2.0, true)
	draw_polyline(line, GOLD, width, true)


## 对称卷云，云尾与外圈相接。
func _cloud(width: float) -> void:
	for side in [-1.0, 1.0]:
		var line := PackedVector2Array([Vector2(0, -191)])
		_curve(line, Vector2(17, -191), Vector2(20, -174), Vector2(12, -165))
		_curve(line, Vector2(10, -150), Vector2(34, -146), Vector2(35, -160))
		_curve(line, Vector2(36, -170), Vector2(20, -171), Vector2(24, -161))
		var tail := PackedVector2Array([Vector2(16, -178)])
		_curve(tail, Vector2(42, -191), Vector2(40, -165), Vector2(54, -165.5))
		for points in [line, tail]:
			for k in points.size():
				points[k].x *= side
			_stroke(points, width)
	draw_colored_polygon(
		PackedVector2Array([Vector2(0, -182), Vector2(6, -174), Vector2(0, -164), Vector2(-6, -174)]), GOLD
	)


static func _curve(line: PackedVector2Array, a: Vector2, b: Vector2, end: Vector2) -> void:
	var start := line[-1]
	for n in range(1, 11):
		line.append(start.bezier_interpolate(a, b, end, n / 10.0))


func _fret() -> void:
	_stroke(
		PackedVector2Array(
			[
				Vector2(-35, -160),
				Vector2(-35, -150),
				Vector2(-14, -150),
				Vector2(-14, -164),
				Vector2(-26, -164),
				Vector2(-26, -157)
			]
		),
		3.0
	)
	_stroke(
		PackedVector2Array(
			[
				Vector2(35, -160),
				Vector2(35, -150),
				Vector2(14, -150),
				Vector2(14, -164),
				Vector2(26, -164),
				Vector2(26, -157)
			]
		),
		3.0
	)
	_stroke(
		PackedVector2Array(
			[Vector2(0, -180), Vector2(9, -169), Vector2(0, -158), Vector2(-9, -169), Vector2(0, -180)]
		),
		3.2
	)
