extends Control
## 洛阳 $BE00 → $F386 → 第 $2A 组 $BA03。镜头只替换显示用的队伍，不改武将、道具和可返回的门。
const AUTHOR := "林克斯"
const March = preload("res://game/world/field_march.gd")
const Fade = preload("res://game/rendering/screen_fade.gd")
const DIR := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
const FADE := 80
const HOLD := 240
var data: Dictionary = preload("res://data/story/ending.json").data.duplicate(true)
var ui
var host
var portraits: Array[TextureRect] = [TextureRect.new(), TextureRect.new()]
var role := Label.new()
var author := Label.new()
var title := Label.new()
var saved: Dictionary = {}
var frame := 0
var fraction := 0.
var sequence := -1
var shot: Dictionary = {}
var direction := Vector2.UP
var return_to_title := false


func setup(front):
	ui = front
	host = ui.host
	size = ui.screen.size
	for rect in portraits:
		ui.picture(self, rect, Rect2(0, 232, 192, 192))
	ui.label(self, title, "全剧终", Rect2(0, 164, 1280, 110), 70, ui.GOLD)
	ui.label(self, role, "", Rect2(0, 112, 1280, 72), 40, ui.GOLD)
	ui.label(self, author, AUTHOR, Rect2(0, 474, 1280, 86), 52, ui.PAPER)
	hide()


func start(final_return := false):
	return_to_title = final_return
	saved = {
		index = host.index,
		pos = host.pos,
		spots = host.spots.duplicate(),
		facing = host.facing.duplicate(),
		gait = host.gait,
		direction = ui.campaign.ferry.direction
	}
	ui.change(ui.Mode.ENDING)
	if ui.shade_tween:
		ui.shade_tween.kill()
	ui.shade.color = Color(0, 0, 0, 0)
	host.bgm.finale = true
	host.bgm.return_to_map()
	frame = -int(data.wait)
	fraction = 0.
	sequence = -1
	shot = {}
	hide()


func show_map():
	sequence += 1
	shot = data.scenes[sequence]
	if shot.code == "9A" and ui.field.s.flags.has("east"):
		shot = shot.merged({"code":"96","party":[8,2,11]},true)
	hide()
	ui.shade.color.a = 1.
	var boat: bool = int(shot.party[0]) == 0x6d
	direction = DIR[int(shot.direction)]
	var ferry = ui.campaign.ferry
	ferry.sailing = boat
	ferry.direction = direction
	host.open_map(host.by_code[shot.code], true, -1, true)
	if shot.code != "9A":
		host.people.clear_residents()
	if shot.code == "96" and ui.field.s.flags.has("east"):
		ui.wu.east.officer(475,Vector2i(7,5),1)
	if shot.code == "S45-6":
		# $AD85 草庐。保留卧姿原帧，不能让他在已出山的存档中缺席。
		host.people.spawn(host, 76, host.people.home_point(host.people.cast[76]))
	if not boat:
		ui.field.show_walkers(shot.party)
	host.pos = Vector2(shot.x + .5, shot.y + .5) * 16
	host.form_up(direction, true)
	for i in 3:
		host.spots[i] = host.pos - direction * (i * 16)
		host.goals[i] = host.spots[i]
	host.refresh()


func show_card():
	ui.shade.color.a = 1.
	title.visible = sequence == data.scenes.size() - 1
	for i in 2:
		var rect := portraits[i]
		rect.visible = i < shot.faces.size()
		if rect.visible:
			rect.texture = ui.field.army.face(int(shot.faces[i]))
			rect.position.x = 544 if shot.faces.size() == 1 else 344 + 400 * i
	role.text = ui.field.chinese.display(shot.role)
	role.position.y = 112 if not shot.faces.is_empty() else (340 if title.visible else 248)
	author.position.y = 474 if not shot.faces.is_empty() else (439 if title.visible else 364)
	show()


func finish():
	hide()
	ui.campaign.ferry.sailing = false
	ui.campaign.ferry.direction = saved.direction
	ui.field.update_walk()
	host.open_map(saved.index, true, -1, true)
	host.pos = saved.pos
	host.form_up(saved.facing[0], true)
	host.spots.assign(saved.spots)
	host.goals.assign(saved.spots)
	host.facing.assign(saved.facing)
	host.gait = saved.gait
	host.gate_delay = .12
	saved.clear()
	ui.shade.color.a = 0.
	host.bgm.finale = false
	if return_to_title:
		return_to_title = false
		ui.title()
		return
	ui.change(ui.Mode.FIELD)
	if ui.wu.east.at:
		host.people.reset(host, host.maps[host.index])
		host.refresh()
	host.bgm.return_to_map()


func advance(dt: float):
	fraction += dt * March.NTSC_FRAMES_PER_SECOND
	var count := floori(fraction + 1.e-9)
	fraction = maxf(0., fraction - count)
	for n in count:
		frame += 1
		if frame >= data.end:
			finish()
			return
		tick()
	_paint_fade(frame + fraction)
	if not visible and ui.shade.color.a < 1. and count > 0:
		host.refresh()


# 地图和字幕交替显现。字幕页期间地图一直被黑幕盖住。
func _paint_fade(time: float):
	if sequence < 0:
		ui.shade.color.a = Fade.rise(time, 0., 120.)
	elif visible:
		var hold := int(shot.hold)
		modulate.a = Fade.blackout(time, hold - FADE, hold, hold + HOLD, hold + HOLD + FADE)
	elif time >= shot.out - 1.:
		ui.shade.color.a = Fade.rise(time, shot.out - 1., shot.out - 1. + FADE)
	else:
		ui.shade.color.a = 1. - Fade.rise(time, shot.lit - FADE, shot.lit)


func tick():
	if sequence + 1 < data.scenes.size() and frame == data.scenes[sequence + 1].enter:
		show_map()
	if sequence < 0:
		return
	if frame >= shot.hold - FADE:
		if not visible:
			show_card()
		return
	host.elapsed += 1. / March.NTSC_FRAMES_PER_SECOND
	var elapsed := frame - int(shot.depart)
	# $BAE5→$F751。洞内和洛阳殿有停帧，船每格首帧滚动 2 像素。
	var pixels := int(shot.stride[elapsed]) if elapsed >= 0 and elapsed < shot.stride.size() else 0
	if pixels > 0 and host.pos == host.dest:
		host.begin_party_step(host.pos + direction * 16)
	host.gait = March.advance_gait(host.gait, pixels > 0, 2 if pixels == 2 else 0)
	if pixels:
		host.move_party(pixels)
