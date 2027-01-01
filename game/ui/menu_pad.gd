extends RefCounted
## 启动页和行军菜单共用手柄方向。只生成界面按键，不向 Input 注入行军动作。
const PRESS := 0.58
const RELEASE := 0.34
const TURN_MARGIN := 0.16
const FIRST_DELAY := 0.36
const NEXT_DELAY := 0.10
var _stick := Vector2.ZERO
var _axis_key := KEY_NONE
var _device := -1
var _repeat := KEY_NONE
var _delay := 0.


func stop():
	_repeat = KEY_NONE


func clear():
	stop()
	_device = -1
	_axis_key = KEY_NONE
	_stick = Vector2.ZERO


func _direction() -> Key:
	# 对角线附近保留刚才的方向。回中阈值低于起动阈值，避免边缘抖动。
	var x := absf(_stick.x)
	var y := absf(_stick.y)
	var horizontal := KEY_LEFT if _stick.x < 0 else KEY_RIGHT
	var vertical := KEY_UP if _stick.y < 0 else KEY_DOWN
	if _axis_key == horizontal and x > RELEASE and y < x + TURN_MARGIN:
		return horizontal
	if _axis_key == vertical and y > RELEASE and x < y + TURN_MARGIN:
		return vertical
	if maxf(x, y) < PRESS:
		return KEY_NONE
	return horizontal if x > y else vertical


func motion(event: InputEventJoypadMotion) -> InputEventKey:
	if event.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		return null
	if event.device != _device:
		if absf(event.axis_value) < PRESS:
			return null
		clear()
		_device = event.device
	_stick[event.axis] = event.axis_value
	var next := _direction()
	if next == _axis_key:
		return null
	if _repeat == _axis_key:
		stop()
	_axis_key = next
	if next == KEY_NONE:
		return null
	var key := InputEventKey.new()
	key.device = event.device
	key.pressed = true
	key.keycode = next
	return key


func track(event: InputEventKey):
	if event.pressed:
		stop()
		if event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			_repeat = event.keycode
			_delay = FIRST_DELAY
	elif _repeat == event.keycode:
		stop()


func advance(delta: float) -> Key:
	if _repeat == KEY_NONE:
		return KEY_NONE
	_delay -= delta
	if _delay > 0.:
		return KEY_NONE
	_delay = NEXT_DELAY
	return _repeat
