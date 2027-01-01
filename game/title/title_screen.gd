extends "res://game/title/menu.gd"
## 标题下的主菜单、待机列传和开场。所有输入已由行军菜单的按键表转换。
const Roll = preload("res://game/title/officer_roll.gd")
const Fade = preload("res://game/rendering/screen_fade.gd")
# 主菜单沿用原卡的待机时长。
const IDLE_TICKS := 1750.
const FADE_TICKS := 31
var opening := preload("res://game/title/prologue.gd").new()
var ui
var host
var field
var return_cursor := 0
var pixel: bool:
	get:
		return field.pixel


func setup(front):
	ui = front
	host = ui.host
	field = ui.field
	picker_controls = ui.touch
	ui.touch.setting_tapped.connect(_tap_difficulty)
	size = ui.screen.size
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ink.ui = self
	ink.army = field.army
	ink.icons = field.paint.icons
	ink.chinese = field.chinese
	hide()


func enter(mode: int):
	ticks = 0.
	cursor = 0
	if mode == ui.Mode.MENU:
		petal_time = 0.
		set_rows(field.records.has_saves())
	elif petals and mode != ui.Mode.ATTRACT:
		petals.hide()
	modulate = Color.WHITE
	visible = mode in [ui.Mode.MENU, ui.Mode.ATTRACT, ui.Mode.PROLOGUE]
	if visible:
		queue_redraw()


func pick_difficulty(level := -1):
	difficulty_cursor = field.fight.difficulty if level < 0 else level
	ticks = 0.
	ui.refresh_touch()
	queue_redraw()


func _tap_difficulty(point: Vector2):
	if ui.mode == ui.Mode.MENU and difficulty_tap(point):
		choose_menu()


func start_game():
	ui.change(ui.Mode.PROLOGUE)
	opening.start(host, field.fast_text, finish_opening)


func finish_opening() -> void:
	ui.campaign.new_game()
	if ui.confirm_held():
		ui.dialogue_hold.inherit_press(opening.hold)
	ui.talk()


func finish_roll():
	var selected := rows[return_cursor]
	ui.home()
	cursor = maxi(0, rows.find(selected))


func choose_menu(sound := true):
	if sound:
		host.sfx.play(ui.Effects.CONFIRM)
	match rows[cursor]:
		"开始游戏":
			if difficulty_cursor >= 0:
				field.set_difficulty(difficulty_cursor)
				difficulty_cursor = -1
				start_game()
			elif host.grid:
				field.start(true)
				field.confirm("重新开始游戏？", pick_difficulty)
			else:
				pick_difficulty()
		"读取记录":
			field.record_panel(false, true)
		"删除存档":
			field.delete_panel()
		"武将图鉴":
			field.open_enemy_book()
		"游戏设置":
			field.open_settings(true)
		"退出游戏":
			field.start(true)
			var question := "退出游戏？未保存的进度将丢失。" if host.grid else "退出游戏？"
			field.confirm(question, _quit_game, "退出")
			field.current.extra.home_item = "退出游戏"


func _quit_game() -> void:
	# 和窗口关闭走同一条预载收尾路径。这里只退出，不自动覆盖存档。
	host.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()


func advance(dt: float):
	ticks += dt * 60.
	if ui.mode == ui.Mode.MENU and difficulty_cursor < 0 and ticks >= IDLE_TICKS:
		var elapsed := ticks - IDLE_TICKS
		return_cursor = cursor
		ui.change(ui.Mode.ATTRACT)
		ticks = elapsed
		host.bgm.audition(HOME_TRACK)
	match ui.mode:
		ui.Mode.ATTRACT:
			if petals and ticks >= FADE_TICKS:
				petals.hide()
			if ticks >= Roll.DURATION:
				finish_roll()
				return
			# 黑底菜单整体调暗。逐层降低透明度会让剑身透过副标题的黑色字影。
			var light := fade_alpha()
			modulate = Color(light, light, light) if ticks < FADE_TICKS else Color(1., 1., 1., light)
		ui.Mode.MENU:
			petal_time += dt
		ui.Mode.PROLOGUE:
			opening.advance(dt, ui.confirm_held())
		_:
			return
	queue_redraw()


func fade_alpha() -> float:
	if ticks < FADE_TICKS:
		return 1. - Fade.rise(ticks, 0., FADE_TICKS)
	return Roll.alpha(ticks)


func input_event(event: InputEvent):
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.keycode
	var confirm: bool = key in ui.ACCEPT or key == KEY_SPACE
	if ui.mode == ui.Mode.PROLOGUE:
		if confirm:
			opening.confirm()
		queue_redraw()
		return
	if ui.mode == ui.Mode.ATTRACT:
		finish_roll()
		return
	apply_menu_action(menu_action(event))


func apply_menu_action(action: Action, sound := true) -> void:
	match action:
		Action.BACK:
			host.sfx.play(ui.Effects.CURSOR)
			if difficulty_cursor >= 0:
				difficulty_cursor = -1
				ticks = 0.
				ui.refresh_touch()
			elif host.grid:
				ui.resume_game()
			else:
				ui.title()
		Action.LOAD:
			field.record_panel(false, true)
		Action.BOOK:
			ui.open_book()
		Action.MOVE:
			host.sfx.play(ui.Effects.CURSOR)
		Action.SELECT:
			choose_menu(sound)
	queue_redraw()


func _draw():
	if ui.mode == ui.Mode.ATTRACT and ticks >= FADE_TICKS:
		Roll.paint(self, ink, floori(ticks))
		return
	match ui.mode:
		ui.Mode.MENU, ui.Mode.ATTRACT:
			paint_menu(ui.art, return_cursor if ui.mode == ui.Mode.ATTRACT else cursor)
