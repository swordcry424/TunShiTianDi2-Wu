extends RefCounted
## 日版 $8E9E、$8F13。柜台和答复各自从按键帧计时，借宿直入熄灯。
const March = preload("res://game/world/field_march.gd")
const Fade = preload("res://game/rendering/screen_fade.gd")
const Clock = preload("res://game/ui/service_clock.gd")
const Dialogue = preload("res://game/battle/battle_dialogue.gd")
static var FIRE_TEXT: Array = Dialogue.pages["156"].map(func(row): return row[2])
const OFFER := 0x40
const REFUSE := 0x41
const SHORT := 0x42
const NIGHT := 0x43
const MORNING := 0x44
const FIRE := 0x156
const LODGING := -1

var field
var host
var ui
var line := 0
var active: bool:
	get:
		return line != 0
var counter := false
var price := 0
var frame := -1
var ready := false
var burning := false
var _closing := -1
var _fraction := 0.
var _body := ""
var _printing := Clock.new()
var _rest: Dictionary = Clock.db.rest
var _origin := 0
var _start := 0
var _confirm := false
var _fire: Sprite2D

var _service := ""
var _town := -1


func lodge(menu, service := ""):
	# 借宿直入 $8F13。借宿没有价钱、问候或客栈应答。
	field = menu
	ui = field.ui
	host = field.host
	field.start()
	field.go("inn", "", [], answer)
	_service = service
	line = LODGING
	burning = false
	counter = false
	ready = false
	_closing = -1
	_fraction = 0.
	_confirm = false
	frame = 50
	ui.box.hide()


func begin(menu):
	_service = ""
	field = menu
	ui = field.ui
	host = field.host
	_town = host.people.town
	# 柜台查在队标志而非战斗人数。夫人占一份房费，阵亡者不占。
	price = field.location.inn * field.army.inn_guests().size()
	burning = ui.campaign.inn_ambush()
	field.go("inn", "客栈", [], answer, {"cash": field.s.gold, "cancel": answer.bind(1, false)})
	_closing = -1
	_fraction = 0.
	frame = -1
	counter = false
	_confirm = true
	_say(OFFER, 6)
	host.refresh()
	if field.fast_text:
		_show_box()
		_reveal()


func answer(choice: int, confirm := true):
	if line != OFFER or not ready:
		return
	field.current.pos = choice if confirm else field.current.pos
	field.current.rows = []
	field.queue_redraw()
	frame = -1
	_fraction = 0.
	_confirm = confirm
	_say(REFUSE if choice else (SHORT if price > field.s.gold else NIGHT), int(_rest.charge))


func _say(id: int, start: int, origin := 0):
	ui.dialogue_hold.new_page()
	line = id
	ready = false
	_origin = origin
	_start = start
	var key := "%x" % id
	if line == OFFER:
		key = "inn" + str(clampi(str(price).length(), 1, 3))
	if line == FIRE:
		_body = FIRE_TEXT[int(origin > 0)]
		if origin:
			key += "b"
	else:
		_body = ui.campaign.text_all["%x" % id].replace("{inn}", str(price))
	_printing.select(key)


func _show_box():
	ui.box.present(_body, "", null)
	ui.box.show()


func _reveal():
	ready = true
	if line == MORNING:
		ui.campaign.inn_morning(_town)
	if line == OFFER:
		ui.box.offer_choice()
		field.current.rows = ["是", "否"]
		field.current.pos = 0
		counter = true
		field.queue_redraw()
	elif line == NIGHT:
		ui.box.offer_choice()  # 自动熄灯，不显示翻页标记。
	else:
		ui.box.reveal()


func _type():
	if ready:
		return
	var local := frame - _origin
	if (
		local >= _start
		and (field.fast_text or ui.dialogue_hold.active or _printing.tick(local, host, ui.box))
	):
		_reveal()


func handle(read_page: bool, cancel: bool) -> bool:
	if _closing >= 0 or line in [NIGHT, LODGING]:
		return true
	if not ready:
		if read_page and line == OFFER:
			_show_box()
			_reveal()
		return true
	if line == OFFER:
		if cancel:
			answer(1, false)
			return true
		return false
	if read_page:
		_continue_line()
	return true


func _continue_line():
	ui.box.arrow.hide()
	_fraction = 0.
	if line == FIRE and not _origin:
		# $0156 的 $FD 要求另一次确认，然后才显示最后一句。
		_say(FIRE, 36, frame + 1)
		_confirm = true
	else:
		_closing = 0


func _paint_fade():
	if line in [NIGHT, LODGING]:
		Fade.cover(field.curtain, Fade.palette(frame + _fraction, _rest.fade))
	elif line == FIRE:
		if _closing < 0:
			Fade.cover(field.curtain, 1. - Fade.rise(frame + _fraction, 138., 160.))
		else:
			# _close 在处理当前帧前先递增计数。
			var time := _closing - 1 + _fraction
			Fade.cover(field.curtain, Fade.blackout(time, 8., 21., 63., 83.))


func _night():
	var times: Array = _rest.fade
	if frame == times[3] + 4:
		counter = false
		host.people.finish()
		ui.box.hide()
		field.queue_redraw()
	if burning:
		# $8F39 在宿屋曲、全员恢复之前转往荥阳城外。
		if frame == _rest.ambush:
			ui.campaign.leave_burning_inn()
		if frame == 138:
			_say(FIRE, 166)
			ui.black.show()
			_show_fire()
		return
	if frame == _rest.music[0]:
		host.bgm.audition(0x0c)
	if frame == _rest.heal:
		field.army.rest(_service == "doctor")
		if _service == "doctor":
			field.update_walk()
		elif _service == "chengdu":
			ui.campaign.wake_in_chengdu()
	if frame == _rest.music[1]:
		Fade.cover(field.curtain, 0.)
		host.bgm.return_to_map()
		if line == LODGING:
			line = 0
			field.close()
			ui.campaign.run([])
			return
		_say(MORNING, int(_rest.morning))
		_show_box()


func _show_fire():
	if not is_instance_valid(_fire):
		# $E5D0 的 256×24 火场，三帧按 $E489 的调色板排列。
		_fire = Sprite2D.new()
		_fire.texture = preload("res://assets/battle/burning.png")
		_fire.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_fire.vframes = 3
		# 火场保持原位，底部对白在前景覆盖火焰。
		_fire.position = Vector2(640, 636)
		_fire.scale = Vector2(3, 3)
		ui.screen.add_child(_fire)
		ui.screen.move_child(_fire, ui.box.get_index())
	_fire.frame = 0
	_fire.show()


func _close():
	var t := _closing
	_closing += 1
	if line == FIRE:
		if t == 8:
			ui.box.hide()
		if t == 21:
			_fire.hide()
		if t == 63:
			field.begin_combat(12, true)
		if t == 91:
			Fade.cover(field.curtain, 0.)
			line = 0
			field.open_battle()
		return
	# $CF9E 逆序收起小窗与消息窗，等待绘制队列完成再放开行军。
	if t == 2 and counter:
		counter = false
		field.queue_redraw()
	if t >= 4 and t < 10:
		ui.box.unfold([182., 144., 144., 96., 48., 48.][t - 4] / 222.)
	if t == 10:
		ui.box.hide()
	if t == 24:
		line = 0
		host.people.finish()
		field.close()
		if _town == 0x8c and field.s.flags.get("east",{}).get("stage") == "court" and not field.s.flags.get("east_edict",false):
			field.s.flags.east_edict = true
			ui.wu.quote("军士｜长安诏命已到，请丞相往大殿听诏！")


func _tick():
	frame += 1
	if line == LODGING:
		_night()
		return
	if line == FIRE and _fire.visible and frame >= 145 and (frame - 145) % 16 == 0:
		# $E489 字窗刷新中跳过调色板轮换，第二页延时相对翻页键计算。
		if frame not in [193, 241, 273] and (not _origin or frame - _origin not in range(48, 64)):
			_fire.frame = (_fire.frame + 1) % 3
	if _closing >= 0:
		_close()
		return
	if _confirm and frame - _origin == 1:
		host.sfx.play(0x2c)
	if line == OFFER and not ready and frame == 1:
		_show_box()
	if line in [REFUSE, SHORT, NIGHT]:
		# $CB1B 将三行问话以半行上卷，随后才处理扣金与回复。
		if frame in [2, 5, 8, 12, 15, 18]:
			ui.words.position.y -= ui.box.BODY_ROW * .5
		if frame == _rest.charge:
			if line == NIGHT:
				field.s.gold -= price
			_show_box()
		if line == NIGHT:
			_night()
	if line == FIRE:
		if frame == 161 or (_origin and frame - _origin == 36):
			_show_box()
	var opening: int = {OFFER: 1, MORNING: int(_rest.music[1]), FIRE: 161}.get(line, -10)
	if not ready and frame >= opening and frame <= opening + 5:
		ui.box.unfold([48., 96., 144., 144., 182., 222.][frame - opening] / 222.)
	_type()


func advance(dt: float):
	# 续读服务对白，选择、演出和逐条升级结果仍走原时钟。
	var dialogue := _closing < 0 and line in [SHORT, REFUSE, MORNING, FIRE]
	ui.dialogue_hold.update(dt, dialogue and ui.confirm_held())
	_fraction += dt * March.NTSC_FRAMES_PER_SECOND
	var count := floori(_fraction + 1.e-8)
	_fraction = maxf(0., _fraction - count)
	for i in count:
		_tick()
		if not active:
			return
	_paint_fade()
	if ready and _closing < 0 and line not in [NIGHT, OFFER]:
		ui.box.tick(dt)
		if dialogue and ui.dialogue_hold.should_turn(dt, _body.length()):
			_continue_line()
