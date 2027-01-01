extends ColorRect
## 战场在界面下方。远景、地面及近景只处理光照和焦距，武将仍按菜单的 1280×720 坐标落位。
const Outline = preload("res://game/paper/actor_outline.gd")
const MapStage = preload("res://game/paper/stage.gd")
const Paint = preload("res://game/battle/battle_paint.gd")
const Layout = preload("res://game/ui/view_layout.gd")
# 战斗画格的局部坐标每个原图像素占 3 个单位，屏幕倍率与行军地图共用。
const CARD_PIXEL := 3.
const Changban = preload("res://game/state/changban_party.gd")
const PLAINS = 0
const CHIBI = 8
const WATER = 3
const MOUNTAIN_PASS = 4
const CITY = 5
const HILLS = 1
const NAMES := ["Plains", "Hills", "Forest", "Water", "MountainPass", "City", "FortifiedCamp", "Cave"]
# 地形编号与原版战场表一致。赤壁的甲板覆盖在水面上，单独绘制。
const BACKGROUNDS := [
	preload("res://assets/battle/backgrounds/plains.png"),
	preload("res://assets/battle/backgrounds/hills.png"),
	preload("res://assets/battle/backgrounds/forest.png"),
	preload("res://assets/battle/backgrounds/water.png"),
	preload("res://assets/battle/backgrounds/mountain_pass.png"),
	preload("res://assets/battle/backgrounds/city.png"),
	preload("res://assets/battle/backgrounds/fortified_camp.png"),
	preload("res://assets/battle/backgrounds/cave.png"),
]
const HORIZONS = [35, 36, 33, 34, 36, 36, 36, 34]
# 光源横坐标以全景中心为零。山地、大营对齐原画中太阳的中心。
const SUN_X = [-81., -44.5, -64., -76., -80., 68., 33.5, 37.]
const SUN = ["ffedae", "ffb366", "fff6ae", "fff2cd", "ffd590", "ffe6ac", "ffad60", "86dfff"]
const RAYS = [.82, .39, 1.26, .85, .45, .45, .32, 0.]
var kind := -1
var light := ShaderMaterial.new()
var formation := Node2D.new()
# 相对于 48 高的常规站姿，窄屏最后一行的头顶可能高出原命中区。
var head_extra := 0
var span := 1280.
var inset := 0.
var compact := 0.
var gauge_left := float(Paint.GAUGE_LEFT)
var gauge_width := float(Paint.GAUGE_WIDTH)
var label_gap := Paint.LABEL_GAP
var foot_gap := 0
var rank_offset := 0
var _first_heel := 165.
var _row_pitch := 84.
var _formation_origin := Vector2.ZERO
var _hit_shift := Vector2.ZERO
var strike := preload("res://game/battle/battle_strike.gd").new()
var deck := preload("res://game/battle/battle_deck.gd").new()
var burning := preload("res://game/battle/battle_burning.gd").new()
var weather := preload("res://game/battle/battle_weather.gd").new()
var rain_drops := preload("res://game/battle/battle_rain.gd").new()
var fire := preload("res://game/battle/battle_fire.gd").new()
var tactics := preload("res://game/battle/battle_tactics.gd").new()
var contacts: Array[ColorRect] = []
var units: Array[ColorRect] = []
var outlined := true
var fire_phase := -1
var _fire_group := -2
var fire_started := 0.
var _last_fire_clock := 0.
var _rain_at := -1.
var _douse_at := -1.
# 仅控制显示，所有时间相对于火场第一帧。翻页和出手均不等待光影结束。
const KINDLE := .90
const DOUSE := 1.05
const CLEAR_SKY := 1.75
var fire_progress := 0.
var rain_strength := 0.
var scenario := ""


func setup():
	light.shader = preload("res://game/battle/canvas_battlefield.gdshader")
	light.set_shader_parameter("cloud_noise", preload("res://game/rendering/cloud_noise.tres"))
	light.set_shader_parameter("fire_strip", preload("res://assets/battle/burning.png"))
	light.set_shader_parameter("fire_hills", BACKGROUNDS[HILLS])
	light.set_shader_parameter("panorama_motion", preload("res://assets/battle/panorama_motion.png"))
	material = light
	add_child(formation)
	deck.hide()
	formation.add_child(deck)
	formation.add_child(burning)
	weather.hide()
	formation.add_child(weather)
	rain_drops.hide()
	formation.add_child(rain_drops)
	# 脚影共用材质，全部画在武将下方，近身时不会压住对手的描边。
	var contact_material := ShaderMaterial.new()
	contact_material.shader = preload("res://game/battle/battle_contact.gdshader")
	for i in 10:
		var shadow := ColorRect.new()
		shadow.material = contact_material
		shadow.hide()
		formation.add_child(shadow)
		contacts.append(shadow)
	for i in 10:
		var card := ColorRect.new()
		card.size = Vector2(168, 96)
		card.material = ShaderMaterial.new()
		card.material.shader = preload("res://game/battle/battle_unit.gdshader")
		card.material.set_shader_parameter("facing", -1. if i < 5 else 1.)
		card.hide()
		formation.add_child(card)
		units.append(card)
	formation.add_child(strike)
	formation.add_child(fire)
	formation.add_child(tactics)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(fit)
	fit()
	hide()


func _fit_columns() -> void:
	span = Layout.span(size)
	inset = (1280. - span) * .5
	# 原卡每侧 64/256。3:2 及更窄按四分之一屏宽绘制，两军中间留出描边。
	# 从 3:2 到 16:9 平滑过渡至宽屏布局，不改变每格代表的兵力。
	compact = smoothstep(0., 200., 1280. - span)
	gauge_width = roundf(lerpf(Paint.GAUGE_WIDTH, span * .25, compact))
	gauge_left = roundf(lerpf(Paint.GAUGE_LEFT, 640. - gauge_width - 9., compact))
	label_gap = Paint.LABEL_GAP + roundi(9. * compact)
	# 出列后两军最近只有 32 个 FC 像素。为 16 像素的选将手标和两侧轮廓让位。
	rank_offset = roundi(compact * clampf(60. - span / 16., 4., 12.))


func row_y(slot: int) -> int:
	# 只在最终落位时取整，避免五排逐行积累误差。
	return roundi(_first_heel + _row_pitch * slot) - 48


func _fit_rows(ratio: float, pixel: float) -> void:
	# 城墙与栏杆占原画顶部 36/240。战斗指令贴底，地平线下方到指令栏
	# 之间扣除五排人物和兵力条后，将余量均分给首尾及四个行间。
	var head := 17. * pixel
	head_extra = maxi(0, ceili(head - 17. * CARD_PIXEL))
	var top := (size.y * 36. / 240. - _formation_origin.y) / ratio
	var bottom := Paint.DOCK_Y - Paint.GAUGE_EDGE
	var below := Paint.GAUGE_OFFSET + Paint.GAUGE_HEIGHT + Paint.GAUGE_EDGE
	var rows := Paint.BATTLE_SLOTS_PER_SIDE
	var gap := (bottom - top - rows * (head + below)) / (rows + 1.)
	_first_heel = top + gap + head
	_row_pitch = head + below + gap
	# 将行间余量分给血条上下两边，不改变行距和底栏。
	foot_gap = roundi(compact * minf(8., gap * .5))


func fit():
	if size.y <= 0 or size.x <= 0:
		return
	light.set_shader_parameter("span", Vector2(size.x * 240. / size.y, 240.))
	var scale_ui := Layout.fc_scale(size)
	formation.scale = Vector2.ONE * scale_ui
	_formation_origin = Layout.bottom(size, scale_ui)
	_fit_columns()
	formation.position = _formation_origin + _hit_shift
	light.set_shader_parameter("hit_uv", _hit_shift / size)
	# 只围绕脚点缩放武将和脚影。地图的手动缩放不带进战斗。
	var unit_scale := Vector2.ONE * (MapStage.field_scale(minf(size.x, size.y)) / (CARD_PIXEL * scale_ui))
	_fit_rows(scale_ui, unit_scale.y * CARD_PIXEL)
	for i in units.size():
		units[i].scale = unit_scale
		contacts[i].scale = unit_scale
	# 命中图案在 48×32 原帧的下半格。只移动中心跟随躯干，保留特效的尺寸。
	strike.offset.y = 8. * (1. - unit_scale.y)
	# 原景按窗口高度取景，船和火线须跟全景而非菜单等比缩放。
	burning.scale = Vector2.ONE * (size.y / 720.) / scale_ui
	burning.extent = size.x * 360. / size.y
	burning.position = (
		(size * Vector2(.5, 0.) - _formation_origin) / scale_ui - Vector2(640., 0.) * burning.scale
	)
	weather.transform = burning.transform
	weather.extent = burning.extent
	rain_drops.transform = burning.transform
	rain_drops.extent = burning.extent
	if deck.visible:
		deck.transform = burning.transform
		deck.fit(burning.extent)


func scene_for(entry: Dictionary, fight) -> int:
	# 救主三战使用独立编组。新野城内、长坂桥头不随九格搜索到的树木和河水换景。
	# 仅决定远景，水火、木石计和阵形仍读实际地形。
	match fight.fixed:
		Changban.WEST, Changban.EAST:
			return CITY
		Changban.BRIDGE:
			return PLAINS
	# $A1AF 的低五位选择固定战原景，特殊地形归入一代复刻已有的八种全景。
	# 荥阳馆驿失火后在关外迎战王植。05 仍交给战斗逻辑判定火攻。
	if fight.fixed == 0x0c:
		return MOUNTAIN_PASS
	# 大地图手动操船遇敌时只借用赤壁原甲板。水面判定、火攻和剧情仍按本次野战处理。
	if fight.fixed == 0x1c or (fight.fixed == -1 and fight.patrol_area.get("aboard", false)):
		return CHIBI
	if fight.terrain > 0:
		return [0, 1, 2, 3, 1, 2, 4, CITY, CITY, 3, 7, 6, 7, 3, 7, 7, 7, 7, 7, 7, 1, 1, 1][fight.terrain]
	match int(entry.kind):
		1, 2, 3:
			return CITY
		4, 8:
			return 7
		6:
			return 6
		9:
			return MOUNTAIN_PASS
		12:
			return 1
	return 0


# 只移动取景坐标。底图始终铺满窗口，原生精灵层和低分辨率底图移动同样多的屏幕像素。
func set_hit_shift(pixels: Vector2) -> void:
	if _hit_shift == pixels:
		return
	_hit_shift = pixels
	formation.position = _formation_origin + pixels
	if size.x > 0. and size.y > 0.:
		light.set_shader_parameter("hit_uv", pixels / size)


func clear_field_fire():
	_fire_group = -2
	_rain_at = -1.
	_douse_at = -1.
	burning.hide()
	rain_drops.hide()
	light.set_shader_parameter("bowang_fire", false)
	set_fire_light(-1, 0., 0., 0.)


func set_fire_light(phase: int, progress: float, rain: float, glint: float):
	fire_phase = phase
	fire_progress = progress
	rain_strength = rain
	light.set_shader_parameter("fire_phase", phase)
	light.set_shader_parameter("fire_progress", progress)
	light.set_shader_parameter("rain_strength", rain)
	light.set_shader_parameter("cloud_glint", glint)
	var warmth := smoothstep(.08, .94, progress) * (1. - .56 * rain)
	if deck.visible:
		deck.illuminate(phase, warmth)
	var bounce: float = warmth * [.80, 1., .91][phase] if phase >= 0 else 0.
	for card in units:
		card.material.set_shader_parameter("fire_light", bounce)


func update_scene(b, clock: float, opening: bool, action_t: float):
	# 画面只读取战斗状态。夷陵实战的回合末火攻由战斗逻辑结算。
	if scenario == "07B":
		if _rain_at < 0.:
			_rain_at = clock
		var wet := maxf(0., clock - _rain_at)
		var rain := smoothstep(0., .85, wet)
		set_fire_light(-1, 0., rain, smoothstep(.12, .31, wet) * (1. - smoothstep(.31, .63, wet)))
		rain_drops.advance(wet, rain)
		light.set_shader_parameter("storm_drift", wet * 22.)
		return
	if _fire_group != b.fixed:
		var group: int = {"01": 0x70, "04": 0x1c}.get(scenario, b.fixed)
		_fire_group = b.fixed
		# 关隘与谷口从两翼合围。赤壁顺东南风从右侧船阵开始延烧。
		burning.flanks = group in [0x0c, 0x70, 0x75]
		burning.origin_x = {0x17: .36, 0x1c: .81, 0x43: .24, 0x47: .22, 0x50: .7, 0x5f: .89}.get(group, .5)
		light.set_shader_parameter("fire_flanks", burning.flanks)
		light.set_shader_parameter("fire_origin", burning.origin_x)
	var burning_now := weather.read_event(b, clock, opening, action_t)
	# 东征先亮出战场。夷陵等陆逊下令，赤壁等第二通鼓，战胜后原地熄火。
	# 只管显示时机，首轮下令前实战的火计标志已经就绪。
	if scenario in ["01", "04", "n5"]:
		var cue := 2 if scenario == "01" else 1
		burning_now = (scenario == "04" or b.field_fire) and (not opening or b.scenery_page.get("index", -1) >= cue)
		if b.done and b.ended == "win":
			burning_now = false
	update_field_fire(burning_now, clock, b.fixed == 0x17, b.rain_summoned)
	weather.advance(self)


func update_field_fire(active: bool, clock: float, bowang := false, rain_summoned := false):
	if fire_phase < 0:
		if not active:
			return
		fire_started = clock
		light.set_shader_parameter("bowang_fire", bowang)
	elif clock < _last_fire_clock:
		# 切换计时起点时，色板、火帧和过渡一起延续。
		fire_started += clock - _last_fire_clock
	_last_fire_clock = clock
	var elapsed := maxf(0., clock - fire_started)
	if rain_summoned and _rain_at < 0.:
		_rain_at = elapsed
	if not active and _douse_at < 0.:
		# 连按翻页也要先见到天色变暗。此时战斗逻辑已解除火攻。
		_douse_at = maxf(elapsed, _rain_at + .42)
	var wet := maxf(0., elapsed - _rain_at) if _rain_at >= 0. else 0.
	var cooling := maxf(0., elapsed - _douse_at) if _douse_at >= 0. else 0.
	if cooling >= (CLEAR_SKY if rain_summoned else DOUSE):
		clear_field_fire()
		return
	var rise := clampf((elapsed - cooling) / KINDLE, 0., 1.)
	var progress := rise * (1. - clampf(cooling / DOUSE, 0., 1.))
	var rain := smoothstep(0., .72, wet) * (1. - smoothstep(.70, CLEAR_SKY, cooling))
	var glint := smoothstep(.12, .31, wet) * (1. - smoothstep(.31, .63, wet))
	var phase := floori(elapsed * 60. / 16. + .000001) % 3
	if phase != fire_phase or progress != fire_progress or rain != rain_strength:
		set_fire_light(phase, progress, rain, glint)
	if progress > 0. or active:
		burning.advance(kind, elapsed, bowang, progress, rain)
	else:
		burning.hide()
	if rain_summoned:
		rain_drops.advance(wet, rain)
		# 原景云层顺风加速，退雨时减速到原来的漂移速度，避免云朵瞬移回起点。
		light.set_shader_parameter("storm_drift", 22. * (wet - .5 * cooling * cooling / CLEAR_SKY))


func set_hdr(enabled: bool):
	light.set_shader_parameter("fire_hdr", enabled)
	fire.light.set_shader_parameter("hdr", enabled)
	burning.effect.set_shader_parameter("hdr", enabled)
	tactics.light.set_shader_parameter("hdr", enabled)


func present(host, scene: int, event := ""):
	fire.prepare()
	tactics.prepare()
	burning.prepare(fire)
	weather.reset(self)
	deck.visible = scene == CHIBI
	light.set_shader_parameter("on_deck", deck.visible)
	if deck.visible:
		deck.prepare()
		light.set_shader_parameter("boards", deck.boards)
		scene = WATER
	strike.prepare()
	scenario = event
	clear_field_fire()
	light.set_shader_parameter("storm_drift", 0.)
	set_hdr(host.hdr_enabled)
	kind = scene
	outlined = host.paper.outlined
	var c := Color(SUN[kind])
	var sun := Vector3(c.r, c.g, c.b)
	light.set_shader_parameter("panorama", BACKGROUNDS[kind])
	light.set_shader_parameter("terrain", kind)
	light.set_shader_parameter("horizon", float(HORIZONS[kind]))
	light.set_shader_parameter("sunlight", sun)
	light.set_shader_parameter("sun_x", SUN_X[kind])
	light.set_shader_parameter("beam_strength", RAYS[kind])
	light.set_shader_parameter("cloud_strength", 0. if kind == 7 else (.65 if kind == 2 else 1.))
	light.set_shader_parameter("dof", float(host.paper.dof))
	for card in units:
		card.material.set_shader_parameter("attack_sheet", strike.texture)
		card.material.set_shader_parameter("swing_outline", Outline.INK if outlined else Color.TRANSPARENT)
	fit()
	show()


func place(
	slot: int,
	sheet: Dictionary,
	heel: Vector2,
	pose: int,
	attacker := false,
	fallen_id := -1,
	turned := false,
	apparition := false,
	control := 0,
	reflecting := false
):
	var card := units[slot]
	if weather.visible:
		weather.locate(self, slot, heel)
	var mat: ShaderMaterial = card.material
	# 脚点在人物中心下方 8 像素，脚影中心相对脚点右移 2.5、上移 0.5 个原图像素。
	var shadow := contacts[slot]
	var extent := (Vector2(26, 8) if fallen_id >= 0 else Vector2(22, 10)) * CARD_PIXEL
	shadow.size = extent
	shadow.pivot_offset = extent * .5 - Vector2(2.5, -.5) * CARD_PIXEL
	shadow.position = heel - shadow.pivot_offset
	var direction := -1. if (slot < 5) != turned else 1.
	if mat.get_shader_parameter("facing") != direction:
		mat.set_shader_parameter("facing", direction)
	var cell := strike.origin if attacker else Vector2i(-1, -1)
	if fallen_id >= 0:
		cell = strike.fallen_origin(fallen_id)
	var marching := sheet.has("battle_only") and cell.x < 0
	if sheet.has("poses"):
		if mat.get_shader_parameter("attack_sheet") != sheet.poses:
			mat.set_shader_parameter("attack_sheet", sheet.poses)
		if cell.x >= 0:
			cell = Vector2i(96 if fallen_id >= 0 else cell.x % 144, 0)
		elif marching:
			cell = Vector2i(144 + (pose & 1) * 48, 0)
	if mat.get_shader_parameter("reflecting") != reflecting:
		mat.set_shader_parameter("reflecting", reflecting)
	var tone := 1 if control == 38 else (2 if control == 39 else 0)
	if mat.get_shader_parameter("control_tone") != tone:
		mat.set_shader_parameter("control_tone", tone)
	if mat.get_shader_parameter("apparition") != apparition:
		mat.set_shader_parameter("apparition", apparition)
	var raised := cell.x >= 0
	if mat.get_shader_parameter("swing") != cell:
		mat.set_shader_parameter("swing", cell)
		# 出招帧最高到脚线上方 32 格，刀背再预留一格描边。
		card.size.y = 141 if raised else 96
	if raised:
		var flipped := slot < 5 if fallen_id >= 0 else strike.mirrored
		mat.set_shader_parameter("swing_facing", direction if marching else (-1. if flipped else 1.))
	card.pivot_offset = Vector2(28, 33 if raised else 18) * CARD_PIXEL
	var next := heel - card.pivot_offset
	if card.position != next:
		card.position = next
	if sheet.has("battle_only"):
		return
	if mat.get_shader_parameter("silhouette") != sheet.plain:
		mat.set_shader_parameter("silhouette", sheet.plain)
	var costume: Texture2D = sheet.outlined if outlined else sheet.plain
	if mat.get_shader_parameter("costume") != costume:
		mat.set_shader_parameter("costume", costume)
	if mat.get_shader_parameter("pose") != pose:
		mat.set_shader_parameter("pose", pose)


func show_units(occupied: int):
	for i in units.size():
		var active := (occupied & (1 << i)) != 0
		units[i].visible = active
		contacts[i].visible = active
