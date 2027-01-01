extends RefCounted
## 编辑和游玩共用同一套坐标。三个位置依次为方向盘、原 A 位、原 B 位。
## 交换 A/B 只换动作与字母，不改变两处手指落点的尺寸。

const NAMES := ["pad", "upper", "lower"]
const DESIGN := 400.0
const PAD_SCALE := 1.35
const PHONE_PAD_SCALE := 1.23
const PAD_RADIUS := 178.0
const PAD_REACH := PAD_RADIUS * 1.12
const KEY_RADIUS := 86.0
const KEY_REACH := KEY_RADIUS * 1.22
const VISUAL_SCALE := 0.9
const MIN_SCALE := 0.60
const MAX_SCALE := 1.50
const BAR_BOTTOM := 96.0
const Layout = preload("res://game/ui/view_layout.gd")

var safe: Rect2
var unit: float
var centers: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var units: Array[float] = [1., 1., 1.]
var radii: Array[float] = [1., 1., 1.]


static func safe_area(window: Vector2i) -> Rect2:
	var margin := Vector2i.ZERO
	if OS.has_feature("android"):
		var area := DisplayServer.get_display_safe_area().intersection(Rect2i(Vector2i.ZERO, window))
		if area.has_area():
			margin = area.position.max(window - area.end).min(window / 4)
	return Rect2(margin, window - 2 * margin)


# 配置只存改动过的键。x、y 为安全区内的比例，z 相对本机默认尺寸。
static func read(value: Variant) -> Dictionary:
	var result := {}
	if value is Dictionary:
		for key in NAMES:
			var entry = value.get(key)
			if entry is Vector3 and entry.is_finite():
				result[key] = Vector3(
					clampf(entry.x, 0., 1.), clampf(entry.y, 0., 1.), clampf(entry.z, MIN_SCALE, MAX_SCALE)
				)
	return result


func ui_scale() -> float:
	return minf(safe.size.x / 1280., safe.size.y / 720.)


func handheld() -> bool:
	return safe.has_area() and safe.size.x <= safe.size.y * 1.6


func arrange(area: Rect2, phone: bool, custom: Dictionary) -> void:
	safe = area
	var span := minf(area.size.x * .17, area.size.y * .37)
	if phone:
		span = minf(area.size.x * .255, area.size.y * .46)
	unit = span / DESIGN
	var pad_scale := PHONE_PAD_SCALE if phone else PAD_SCALE
	units[0] = unit * pad_scale
	units[1] = unit
	units[2] = unit
	var y := area.position.y + area.size.y * .684
	var inset := span * .56 + span * (pad_scale - 1.) * .5
	centers[0] = Vector2(area.position.x + inset, minf(y, area.end.y - inset))
	centers[1] = Vector2(area.end.x, y) + Vector2(-.34, -.18) * span
	centers[2] = Vector2(area.end.x, y) + Vector2(-.80, .18) * span
	if handheld():
		_fit_handheld()
	for i in 3:
		if custom.has(NAMES[i]):
			var entry: Vector3 = custom[NAMES[i]]
			centers[i] = area.position + Vector2(entry.x, entry.y) * area.size
			units[i] *= entry.z
		radii[i] = (PAD_REACH if i == 0 else KEY_REACH) * units[i]
	if not custom.is_empty():
		_fit_custom()


# 窄屏使用兵力栏外侧的空隙，方向盘和 A/B 与底部指令框分开。
# 位置跟随底边，各页面共用同一组触点，已有自定义位置由 arrange 覆盖。
func _fit_handheld() -> void:
	var scale := ui_scale()
	var radius := unit * KEY_REACH
	var spacing := radius * 2. + 16. * scale
	# 战斗指令与底边相距 177 个战场单位。A/B 的整个热区留在它的上方。
	var bottom := safe.end.y - maxf(268. * scale, 177. * Layout.fc_scale(safe.size) + radius + 8. * scale)
	units[0] = 84. * scale / PAD_REACH
	centers[0] = Vector2(safe.position.x + 92. * scale, bottom - spacing * .5)
	centers[1] = Vector2(safe.end.x - radius - 6. * scale, bottom - spacing)
	centers[2] = Vector2(safe.end.x - maxf(radius + 8. * scale, 90. * scale), bottom)


# 手机行军总览和设置共用按键间的空白。只读取实际绘制范围，不挪动摇杆或改变热区。
func menu_space(view: Vector2) -> Rect2:
	if not phone_view() or not safe.has_area() or handheld():
		return Rect2()
	var left := centers[0].x + units[0] * PAD_RADIUS * VISUAL_SCALE
	var right := minf(
		centers[1].x - units[1] * KEY_RADIUS * VISUAL_SCALE,
		centers[2].x - units[2] * KEY_RADIUS * VISUAL_SCALE
	)
	# 自定义键可拖到任意位置。两侧不再构成空白时，沿用安全区，不能把菜单挤成一条。
	if right - left < view.y * .65 or left > view.x * .48 or right < view.x * .52:
		return safe
	return Rect2(left, safe.position.y, right - left, safe.size.y)


func _fit_custom() -> void:
	var bounds := safe.grow_individual(0., -BAR_BOTTOM * ui_scale(), 0., 0.)
	for i in 3:
		var limit := bounds.grow(-radii[i] - 1.)
		centers[i] = centers[i].clamp(limit.position, limit.end)
		# 放大、换屏或拖动后相碰时，沿相邻键的外圈找最近的空位。
		if not _fits(i, centers[i]):
			centers[i] = _nearest_free(i, limit)


func _fits(index: int, point: Vector2) -> bool:
	for j in index:
		if point.distance_to(centers[j]) < radii[index] + radii[j] + 2.:
			return false
	return true


func _nearest_free(index: int, limit: Rect2) -> Vector2:
	var point := centers[index]
	var best := point
	var distance := INF
	for j in index:
		var reach := radii[index] + radii[j] + 3.
		var angle := (point - centers[j]).angle()
		for step in 32:
			var candidate := centers[j] + Vector2.from_angle(angle + step * TAU / 32.) * reach
			candidate = candidate.clamp(limit.position, limit.end)
			var delta := candidate.distance_squared_to(point)
			if delta < distance and _fits(index, candidate):
				best = candidate
				distance = delta
	return best


static func phone_view() -> bool:
	return OS.has_feature("android") or (OS.is_debug_build() and "--phone-view" in OS.get_cmdline_user_args())
