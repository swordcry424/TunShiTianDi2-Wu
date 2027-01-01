extends RefCounted
## 只向正在等待确认的对白提供翻页时机，不向菜单发送按键，也不改变剧情时钟。
const HOLD_SECONDS := .32
var _down := 0.
var _shown := 0.
var active: bool:
	get:
		return _down >= HOLD_SECONDS


static func pressed(touch, mapping: Array, pad: Array) -> bool:
	if touch.held(4) or Input.is_key_pressed(mapping[4]):
		return true
	for key in [KEY_ENTER, KEY_KP_ENTER, KEY_J, KEY_SPACE]:
		if Input.is_key_pressed(key):
			return true
	for device in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(device, pad[4]):
			return true
	return false


func reset():
	_down = 0.
	new_page()


func new_page():
	_shown = 0.


func inherit_press(previous) -> void:
	# 同一次长按跨过序章时，只继承按住的时长，新台词从头计时。
	_down = previous._down
	new_page()


func update(dt: float, held: bool):
	if not held:
		reset()
	else:
		_down = minf(HOLD_SECONDS, _down + minf(dt, .1))


func should_turn(dt: float, length: int) -> bool:
	if not active:
		return false
	# 连续整页显示，按字数留出阅读时间。卡顿后的首帧不能把整页时间吃完。
	_shown += minf(dt, .1)
	if _shown < clampf(.45 + length / 30., .8, 2.):
		return false
	new_page()
	return true
