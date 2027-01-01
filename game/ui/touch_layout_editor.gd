extends Control
## 临时编辑层。按键仍由 TouchControls 显示，只有点下保存才把草稿交给设置页。
signal changed(refresh_cache: bool)
signal finished(save: bool)

const Geometry = preload("res://game/ui/touch_layout.gd")
const Ink = preload("res://game/ui/interface_skin.gd")
const STEP := .05
enum Action { NONE, MOVE, RESIZE, PICK, SMALLER, SLIDER, LARGER, RESET, CANCEL, SAVE }
const BAR := Rect2(20, 12, 766, 76)
const TRACK := Rect2(296, 47, 244, 6)
const BUTTONS := {
	Action.PICK: Rect2(20, 12, 178, 76),
	Action.SMALLER: Rect2(198, 12, 80, 76),
	Action.SLIDER: Rect2(278, 12, 280, 76),
	Action.LARGER: Rect2(558, 12, 80, 76),
	Action.RESET: Rect2(798, 12, 188, 76),
	Action.CANCEL: Rect2(998, 12, 124, 76),
	Action.SAVE: Rect2(1134, 12, 126, 76),
}
var field
var geometry: Geometry
var draft: Dictionary
var selected := 0
var pixel: bool:
	get:
		return field.pixel
var _ink := Ink.new()
var _action := Action.NONE
var _points: Dictionary[int, Vector2] = {}
var _offset := Vector2.ZERO
var _pinch_distance := 0.
var _pinch_scale := 1.


func setup(owner_field, layout: Geometry) -> void:
	field = owner_field
	geometry = layout
	draft = field.touch_layout.duplicate()
	theme = field.ui.screen.theme
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ink.ui = self
	_ink.icons = field.paint.icons
	_ink.chinese = field.chinese


func fit() -> void:
	release()
	scale = Vector2.ONE * geometry.ui_scale()
	position = Vector2(geometry.safe.get_center().x - 640. * scale.x, geometry.safe.position.y).round()
	size = Vector2(1280., 720.)


func factor() -> float:
	return draft.get(Geometry.NAMES[selected], Vector3.ONE).z


func _set_key(center: Vector2, amount: float) -> void:
	var ratio := (center - geometry.safe.position) / geometry.safe.size
	var zoom := clampf(snappedf(amount, .01), Geometry.MIN_SCALE, Geometry.MAX_SCALE)
	var key: String = Geometry.NAMES[selected]
	draft[key] = Vector3(ratio.x, ratio.y, zoom)
	changed.emit(_action == Action.NONE)
	# 到达边界后只保留可见位置，换屏时也不会跳到屏外。
	ratio = (geometry.centers[selected] - geometry.safe.position) / geometry.safe.size
	draft[key] = Vector3(ratio.x, ratio.y, zoom)


func _resize_key(amount: float) -> void:
	_set_key(geometry.centers[selected], amount)


func _slide(point: Vector2) -> void:
	var local := get_global_transform().affine_inverse() * point
	var percent := clampf((local.x - TRACK.position.x) / TRACK.size.x, 0., 1.)
	_resize_key(lerpf(Geometry.MIN_SCALE, Geometry.MAX_SCALE, percent))


func _key_at(point: Vector2) -> int:
	for i in 3:
		if point.distance_to(geometry.centers[i]) <= geometry.radii[i]:
			return i
	return -1


func _button_at(point: Vector2) -> Action:
	var local := get_global_transform().affine_inverse() * point
	for action in BUTTONS:
		if BUTTONS[action].has_point(local):
			return action
	return Action.NONE


func _activate(action: Action) -> void:
	match action:
		Action.PICK:
			selected = (selected + 1) % 3
		Action.SMALLER:
			_resize_key(factor() - STEP)
		Action.LARGER:
			_resize_key(factor() + STEP)
		Action.RESET:
			draft.clear()
			changed.emit(true)
		Action.CANCEL, Action.SAVE:
			finished.emit(action == Action.SAVE)
			return
	queue_redraw()


func handle(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.canceled:
			release()
		elif event.pressed:
			_press(event.index, event.position)
		else:
			_lift(event.index, event.position)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif (event is InputEventKey or event is InputEventJoypadButton) and event.pressed:
		_key(event)


func _key(event: InputEvent) -> void:
	var mapped: InputEvent = field.mapped_key(event)
	if mapped is InputEventKey:
		var key: Key = mapped.keycode
		if key in field.ui.BACK:
			finished.emit(false)
		elif key in field.ui.ACCEPT and not mapped.echo:
			finished.emit(true)
		elif key == KEY_TAB and not mapped.echo:
			_activate(Action.PICK)
		elif key in [KEY_MINUS, KEY_KP_SUBTRACT]:
			_activate(Action.SMALLER)
		elif key in [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD]:
			_activate(Action.LARGER)
		elif key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			var delta := Vector2(
				int(key == KEY_RIGHT) - int(key == KEY_LEFT), int(key == KEY_DOWN) - int(key == KEY_UP)
			)
			_set_key(geometry.centers[selected] + delta * (6. * scale.x), factor())
	elif mapped is InputEventJoypadButton:
		match mapped.button_index:
			JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER:
				_activate(Action.PICK)
			JOY_BUTTON_X:
				_activate(Action.SMALLER)
			JOY_BUTTON_Y:
				_activate(Action.LARGER)


func _press(id: int, point: Vector2) -> void:
	if not _points.is_empty():
		if _action == Action.MOVE and _points.size() == 1 and not _points.has(id):
			_pinch_distance = maxf(1., point.distance_to(_points.values()[0]))
			_pinch_scale = factor()
			_points[id] = point
		return
	_action = _button_at(point)
	if _action == Action.NONE:
		var target := _key_at(point)
		if (target == -1 or target == selected) and _on_corner(point):
			_action = Action.RESIZE
			_offset = geometry.centers[selected]
			_pinch_distance = maxf(1., point.distance_to(_offset))
			_pinch_scale = factor()
		elif target >= 0:
			selected = target
			_action = Action.MOVE
			_offset = geometry.centers[selected] - point
		else:
			return
	elif _action == Action.SLIDER:
		_slide(point)
	_points[id] = point
	queue_redraw()


func _drag(id: int, point: Vector2) -> void:
	if not _points.has(id):
		return
	_points[id] = point
	if _action == Action.SLIDER:
		_slide(point)
	elif _action == Action.RESIZE:
		_set_key(_offset, _pinch_scale * point.distance_to(_offset) / _pinch_distance)
	elif _points.size() == 2:
		var fingers := _points.values()
		_resize_key(_pinch_scale * fingers[0].distance_to(fingers[1]) / _pinch_distance)
	elif _action == Action.MOVE:
		_set_key(point + _offset, factor())


func _lift(id: int, point: Vector2) -> void:
	if not _points.has(id):
		return
	if point != _points[id]:
		_drag(id, point)
	_points.erase(id)
	if not _points.is_empty():
		# 双指缩放松开一指，另一指可接着移动，按键中心保持连续。
		_offset = geometry.centers[selected] - _points.values()[0]
		return
	var action := _action
	release()
	if action in [Action.MOVE, Action.RESIZE, Action.SLIDER]:
		# 拖动期间只缩放已有纹理，松手再按实际尺寸缓存一次。
		changed.emit(true)
	elif action != Action.NONE and action == _button_at(point):
		_activate(action)


func release() -> void:
	_points.clear()
	_action = Action.NONE
	queue_redraw()


func _draw() -> void:
	var screen := get_global_transform().affine_inverse() * get_viewport_rect()
	draw_rect(screen, Color(0., 0., 0., .53))
	_selection()
	_ink.frame(BAR.position.x, BAR.position.y, BAR.size.x, BAR.size.y)
	var name_text := "方向键"
	if selected != 0:
		name_text = "A 键" if selected == field.ui.touch.slot_for(field.ui.touch.A) else "B 键"
	_ink.cursor(45, 50)
	_ink.text(65, 50, 119, name_text, 29, Ink.GOLD, 1)
	draw_rect(Rect2(196, 30, 2, 40), Ink.RULE)
	_ink.text(204, 50, 68, "−", 36, Ink.GOLD if _action == Action.SMALLER else Ink.WHITE, 1)
	_ink.text(564, 50, 68, "+", 36, Ink.GOLD if _action == Action.LARGER else Ink.WHITE, 1)
	var fraction := inverse_lerp(Geometry.MIN_SCALE, Geometry.MAX_SCALE, factor())
	var span := roundf(TRACK.size.x * fraction)
	draw_rect(TRACK, Ink.RULE)
	draw_rect(Rect2(TRACK.position, Vector2(span, TRACK.size.y)), Ink.GOLD)
	draw_rect(
		Rect2(TRACK.position.x + span - 8, 34, 16, 32), Ink.GOLD if _action == Action.SLIDER else Ink.WHITE
	)
	_ink.text(636, 50, 125, "%d%%" % roundi(100 * factor()), 29, Ink.GOLD, 1)
	_button(Action.RESET, "恢复默认")
	_button(Action.CANCEL, "取消")
	_button(Action.SAVE, "保存")
	if _points.is_empty():
		var hint := "拖动按键调整位置　双指缩放"
		_ink.text(272, 133, 740, hint, 26, Color.BLACK, 1)
		_ink.text(270, 131, 740, hint, 26, Ink.WHITE, 1)


func _selection_rect() -> Rect2:
	var center := get_global_transform().affine_inverse() * geometry.centers[selected]
	var half := geometry.radii[selected] * .86 / scale.x
	return Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.).grow(6.)


func _on_corner(point: Vector2) -> bool:
	var rect := _selection_rect()
	var offset := (get_global_transform().affine_inverse() * point - rect.get_center()).abs()
	var delta := (offset - rect.size * .5).abs()
	return maxf(delta.x, delta.y) <= minf(28., rect.size.x * .18)


func _selection() -> void:
	var rect := _selection_rect()
	var length := minf(24., rect.size.x * .2)
	for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		var p: Vector2 = (rect.position + rect.size * corner).round()
		var arm: Vector2 = (Vector2.ONE - corner * 2.) * length
		draw_polyline(PackedVector2Array([p + Vector2(arm.x, 0.), p, p + Vector2(0., arm.y)]), Ink.GOLD, 3.)


func _button(action: Action, label: String) -> void:
	var rect: Rect2 = BUTTONS[action]
	_ink.frame(rect.position.x, rect.position.y, rect.size.x, rect.size.y)
	if _action == action:
		draw_rect(rect.grow(-8.), Color(1., .82, .45, .22))
	var color := Ink.GOLD if action == Action.SAVE else Ink.WHITE
	_ink.text(rect.position.x + 12, rect.get_center().y, rect.size.x - 24, label, 28, color, 1)
