extends RefCounted
## 日版 $9B47–$9C81 的原画和过场保持原时点，中文字速与游戏内对白一致。
const TextSpeed = preload("res://game/ui/text_speed.gd")
const BLOCKS := ["b2", "b3", "b5", "b6", "b7", "b8"]
const FRAME := Vector2(128, 80)
# 三幅底画和两幅挥击。透明通道只标记每个原像素在四级显色中的可见时刻。
const PEAK := [3, 7, 8, 15, 16]
var texture: Texture2D
const DialogueBox = preload("res://game/ui/dialogue_box.gd")
var picture: Sprite2D
var dialogue: DialogueBox
var text: Dictionary
var schedule: Dictionary
var entry: Dictionary
var row := 0
var block := 0
var page := 0
var image := -1:
	set(value):
		if image == value:
			return
		image = value
		if picture:
			picture.visible = image >= 0
			if image >= 0:
				var pose := image / 4
				picture.region_rect = Rect2(0, pose * FRAME.y, FRAME.x, FRAME.y)
				picture.material.set_shader_parameter("level", absi(PEAK[pose] - image))
var moving := false
var ticks := 0.
var body := ""
var revealed := 0:
	set(value):
		revealed = value
		if not dialogue:
			return
		dialogue.print_to(value)
		if value >= body.length() and entry.get("arrow", false):
			dialogue.reveal()
		else:
			dialogue.arrow.hide()
var host
var fast_text: bool
var on_finish: Callable
var _confirmed := false
var hold := preload("res://game/ui/dialogue_hold.gd").new()


func prepare():
	if texture == null:
		texture = preload("res://assets/title/prologue.png")
		text = preload("res://data/title/prologue.json").data
		schedule = preload("res://data/title/prologue_timing.json").data


# 插画的着色器只作用于原图，字框与正文仍由菜单绘制。
func attach(surface: Control, box: DialogueBox = null) -> void:
	if picture == null:
		picture = Sprite2D.new()
		picture.centered = false
		picture.region_enabled = true
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		picture.texture = texture
		picture.scale = Vector2(4, 4)
		picture.material = ShaderMaterial.new()
		picture.material.shader = preload("res://game/title/prologue.gdshader")
		picture.hide()
		surface.add_child(picture)
	elif picture.get_parent() != surface:
		picture.reparent(surface, false)
	surface.move_child(picture, 0)
	# 主场景就绪后使用游戏内的同一个对话框，保留正在显示的字数和箭头相位。
	var blink := dialogue.blink if dialogue else 0.
	if box:
		dialogue = box
	else:
		dialogue = DialogueBox.new()
		surface.add_child(dialogue)
		surface.move_child(dialogue, 1)
		dialogue.setup_skin(surface.ink)
	dialogue.show()
	fit_picture()
	if not body.is_empty():
		dialogue.present(body, "", null)
		dialogue.print_to(0 if moving else revealed)
		if not moving and revealed >= body.length() and entry.arrow:
			dialogue.blink = blink
			dialogue.tick(0.)


func fit_picture() -> void:
	if not picture:
		return
	# 宽屏保持原有落位，窄屏把插画放在屏顶和对白上沿之间。插画倍率不变。
	var surface: Control = picture.get_parent()
	var ratio := surface.get_global_transform().get_scale().y
	var top := surface.get_global_transform().origin.y
	var space := dialogue.panel_rect().position.y - FRAME.y * picture.scale.y
	var center_y := (space - top / ratio) * .5
	picture.position = Vector2(384., clampf(center_y, 68., 68. + top / ratio))


func start(app, instant: bool, done: Callable):
	host = app
	fast_text = instant
	on_finish = done
	prepare()
	body = ""
	if app is Control:
		attach(app)
	else:
		attach(app.front.title_screen, app.front.box)
	row = 0
	image = -1
	_confirmed = false
	hold.reset()
	host.bgm.audition(0x0e)
	begin_page()


func begin_page():
	hold.new_page()
	ticks = 0.
	moving = true
	dialogue.print_to(0)
	dialogue.arrow.hide()
	if row >= schedule.pages.size():
		return
	entry = schedule.pages[row]
	block = BLOCKS.find(entry.key)
	page = int(entry.page)
	body = text[entry.key][page]
	dialogue.present(body, "", null)
	revealed = 0
	if not entry.intro:
		present()


func present():
	moving = false
	if fast_text or hold.active:
		revealed = body.length()


func advance(dt: float, held := false):
	if not moving and revealed >= body.length() and entry.arrow:
		dialogue.tick(dt)
	# 驱动首次创建材质时可能晚交一帧。不用这段等待追赶整段动画或连续翻页。
	_confirmed = false
	hold.update(dt, held)
	ticks += minf(dt, 1. / 15.) * 60.
	if moving:
		if row >= schedule.pages.size():
			if ticks >= schedule.exit:
				finish()
			return
		for change in entry.steps:
			if ticks < change[0]:
				break
			image = int(change[1])
		if ticks < entry.intro:
			return
		ticks -= entry.intro
		present()
	if hold.active:
		if revealed < body.length():
			present()
		elif hold.should_turn(dt, body.length()):
			confirm()
		return
	if revealed >= body.length():
		return
	var before := revealed
	revealed = TextSpeed.at_frame(body, ticks)
	TextSpeed.type_sound(host.sfx, body, before, revealed)


func confirm():
	if moving or _confirmed:
		return
	_confirmed = true
	hold.new_page()
	if revealed < body.length():
		revealed = body.length()
		return
	if entry.arrow:
		host.sfx.play(host.sfx.CONFIRM)
	row += 1
	begin_page()


func finish():
	if dialogue:
		dialogue.hide()
	if picture:
		picture.hide()
	moving = false
	on_finish.call()
