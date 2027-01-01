extends RefCounted
## 日版 $9E01 柜台、$89=8/9 的往返行军和 $9E9A 训练演出。
const March = preload("res://game/world/field_march.gd")
const Fade = preload("res://game/rendering/screen_fade.gd")
const Clock = preload("res://game/ui/service_clock.gd")
const WALK_FRAMES := 20 * 16
const TRAINING_ROOM := "P41-20"

var field
var host
var ui
var army
var line := 0
var frame := -1
var fraction := 0.
var ready := false
var returning := false
var _outdoors := false
var pending: Array = []
var _body := ""
var _start := 0
var _confirm := false
var _second := false
var _printing := Clock.new()
var _walk_data: Dictionary = Clock.db.walk


func begin(menu, outdoors := false):
	_outdoors = outdoors
	field = menu
	host = menu.host
	ui = menu.ui
	army = menu.army
	pending.clear()
	fraction = 0.
	field.go("train", "训练场", [], answer, {"cancel": answer.bind(1, false), "cash": field.s.gold})
	host.refresh()
	host.sfx.play(0x2c)
	var cost := str(int(field.location.train))
	var offer: String = ui.campaign.text_all["98"].replace("{training}", cost)
	if field.location.goal >= 48 and field.s.flags.has("east"):
		offer = offer.replace("这里是训练所。", "可练至%d级。" % field.location.goal)
	_say(
		0x98,
		offer,
		"train" + str(clampi(cost.length(), 3, 5)),
		false
	)


func answer(choice: int, confirm := true):
	if line != 0x98 or not ready:
		return
	field.current.pos = choice
	fraction = 0.
	var result: int = 0x41 if choice else army.training_offer(field.location)
	if _outdoors:
		# 随军教头在岸边，原地结算，不进训练所的往返和黑屏流程。
		if choice:
			_leave()
			return
		if result == 0x99:
			field.s.gold -= field.location.train
			army.training_xp(field.location)
			host.sfx.play(0x21)
			_prepare_level()
			_next_result()
			return
		if result == 0x9d:
			_say(result, "已练至%d级，无须再练了。" % field.location.goal, "", confirm)
			return
	_say(result, "", "", confirm)


func _say(id: int, body := "", key := "", confirm := true):
	ui.dialogue_hold.new_page()
	var prior := line
	line = id
	frame = -1
	ready = false
	field.current.rows = []
	field.queue_redraw()
	ui.box.arrow.hide()
	_second = key in ["9ab", "9db"]
	_body = ui.campaign.text_all["%x" % id] if body.is_empty() else body
	if line in [0x9a, 0x9d]:
		_body = _body.get_slice("\f", int(_second))
	if id in [0x2b, 0xa0, 0x7d]:
		_printing.result(prior == 0x2a)
	else:
		_printing.select(key if key != "" else "%x" % id)
	_start = 0 if line in [0x98, 0x9b] else _printing.start
	_confirm = confirm
	# 加速文字仍按帧演完两段练武声，不把打击音挤在同一帧。
	var quick: bool = (field.fast_text and line != 0x9a) or (_outdoors and line != 0x98)
	if quick or _start == 0:
		_present()
	if quick:
		if _confirm:
			host.sfx.play(0x2c)
		if line == 0x2a:
			host.bgm.training_level()
		_reveal()


func _present():
	if line == 0x99:
		field.s.gold -= field.location.train
	ui.box.present(_body, "", null)
	ui.box.show()


func _reveal():
	ready = true
	if line == 0x99:
		army.training_xp(field.location)
	# $9EBB 在上页末字落定时已写入新等级；$7D 的数值也在上一页末写入。
	if (line == 0x9a and _second) or line in [0x2a, 0x2b, 0xa0, 0x7d]:
		if pending.is_empty():
			_prepare_level()
		if not pending.is_empty() and pending[0][0] == 0x7d:
			army.grow_tp()
			pending[0][3] = field.s.tp
			pending[0][1] = ui.campaign.text_all["7d"].replace("{value}", str(field.s.tp))
	if line == 0x98:
		ui.box.offer_choice()
		field.current.rows = ["是", "否"]
		field.current.pos = 0
		field.queue_redraw()
	else:
		ui.box.reveal()


func _type():
	if _confirm and frame == 1:
		host.sfx.play(0x2c)
	if frame == _start and _start:
		_present()
	if _printing.tick(frame, host, ui.box, field.fast_text):
		_reveal()


func handle(read_page: bool, cancel: bool) -> bool:
	if line == 0:
		return true
	if not ready:
		# 演出中只在翻页箭头出现后接收新按键。连按不会吞字或连跳几页。
		if line == 0x98 and read_page:
			_reveal()
		return true
	if line == 0x98:
		if cancel:
			answer(1, false)
			return true
		return false
	if read_page:
		_continue_line()
	return true


func _continue_line():
	match line:
		0x99:
			_walk(false)
		0x9a:
			if _second:
				_next_result()
			else:
				_say(0x9a, "", "9ab")
		0x9d:
			if not _outdoors and not _second:
				_say(0x9d, "", "9db")
			else:
				_leave()
		0x2a, 0x2b, 0xa0, 0x7d:
			_next_result()
		_:
			_leave()


func _leave():
	host.people.finish()
	ui.box.hide()
	field.close()


func _prepare_level():
	if not army.training_level():
		return
	pending.append_array(ui.campaign.FieldDialogue.level_notices(army))
	if field.s.tp < 255:
		pending.append([0x7d, "", 0, 0])


func _next_result():
	if pending.is_empty():
		if _outdoors:
			host.bgm.return_to_map()
			_leave()
		else:
			_walk(true)
		return
	var row: Array = pending.pop_front()
	if _outdoors and row[0] == 0x2a:
		_say(0x2a, "刘备军升至%d级！" % field.s.level, "", false)
	else:
		_say(row[0], row[1])


func _walk(back: bool):
	returning = back
	line = 0
	frame = -1
	fraction = 0.
	ready = false
	ui.box.hide()
	field.queue_redraw()
	if back:
		Fade.cover(field.curtain, 1.)
		ui.black.hide()
	else:
		host.people.finish()


func _step(t: int):
	# 下二、左十八，原路返回。每帧一像素，队尾沿用真实行军的脚印。
	if host.maps[host.index].code != TRAINING_ROOM:
		return
	if t % 16 == 0:
		var d := Vector2.DOWN if t < 32 else Vector2.LEFT
		if returning:
			d = Vector2.RIGHT if t < 288 else Vector2.UP
		host.facing[0] = d
		host.begin_party_step(host.pos + d * 16)
	host.gait = March.advance_gait(host.gait, true, 0)
	host.move_party(1)


func _motion():
	var start := int(_walk_data.back if returning else _walk_data.out)
	if frame >= start and frame < start + WALK_FRAMES:
		_step(frame - start)
	if returning:
		if frame == int(_walk_data.music) - 2:
			host.form_up(Vector2.DOWN, true)
		if frame == int(_walk_data.music):
			host.bgm.return_to_map()
		if frame == int(_walk_data.thanks):
			Fade.cover(field.curtain, 0.)
			_say(0x9b, "", "", false)
			frame = 0
	elif frame == int(_walk_data.first):
		ui.black.show()
		Fade.cover(field.curtain, 0.)
		_say(0x9a, "", "", false)
		frame = 0
		_type()


func advance(dt: float):
	# 续读服务对白，选择、演出和逐条升级结果仍走原时钟。
	var dialogue := line in [0x41, 0x42, 0x99, 0x9a, 0x9b, 0x9d]
	ui.dialogue_hold.update(dt, dialogue and ui.confirm_held())
	fraction += dt * March.NTSC_FRAMES_PER_SECOND
	var count := floori(fraction + 1.e-8)
	fraction = maxf(0., fraction - count)
	if ready:
		if line != 0x98:
			ui.box.tick(dt)
			if dialogue and ui.dialogue_hold.should_turn(dt, _body.length()):
				_continue_line()
		return
	var moving := line == 0
	for tick in count:
		frame += 1
		if line == 0:
			_motion()
		else:
			_type()
		if ready:
			break
	if dialogue and ui.dialogue_hold.active and frame >= _start:
		# 仅补全文字，练武的声音和动作仍由 _type 按原时点触发。
		ui.box.print_to(ui.box.source_line.length())
	if line == 0:
		var start := int(_walk_data.music) if returning else int(_walk_data.out) + WALK_FRAMES
		var amount := Fade.rise(frame + fraction, start, start + 1 + 3 * int(_walk_data.fade))
		Fade.cover(field.curtain, 1. - amount if returning else amount)
	if moving and count:
		host.elapsed += dt
		host.people.advance(host, dt, true)
		host.refresh()
