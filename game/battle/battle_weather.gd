extends Node2D
## 只读战役、对白记录和用书阵位。所有演出随战场时钟采样，不占行动，不掷骰。
const CHIBI := 0x1c
const VALLEY := 0x70
const ENCIRCLEMENT := 0x75
const CAST_TIME := .74
const FLIGHT := 1.18
var extent := 640.
var spray: Array[Texture2D] = []
var arrow: Texture2D
var glints: Array = []
var spark: Texture2D
var seconds := 0.
var last_clock := -1.
var cast_at := -1.
var wind_at := -1.
var volley_at := -1.
var volley := ""
var caster := -1
var target := -1
var hand := Vector2.ZERO
var impact := Vector2.ZERO
var arrow_t := -1.
var gust := 0.
var drift := 0.
var flash := 0.
var cast := 0.
var landings := 0.
var flames: Array = []
var flame_moves := PackedVector2Array()
var flame_flips := PackedByteArray()
var fleet: Array = []
var second_salvo := -1.
var storm := false
var heard := {}


func reset(stage):
	hide()
	heard.clear()
	seconds = 0.
	last_clock = -1.
	cast_at = -1.
	wind_at = -1.
	volley_at = -1.
	volley = ""
	caster = -1
	target = -1
	gust = 0.
	drift = 0.
	flash = 0.
	cast = 0.
	landings = 0.
	second_salvo = -1.
	storm = false
	stage.light.set_shader_parameter("east_wind", Vector3.ZERO)
	stage.light.set_shader_parameter("book_light", Vector3.ZERO)
	stage.light.set_shader_parameter("kindle_light", 0.)
	if stage.deck.ships:
		stage.deck.wind(0., 0., {})
	for card in stage.units:
		card.material.set_shader_parameter("wind_light", 0.)


func prepare(stage):
	if arrow:
		return
	arrow = stage.strike.arrow
	spray = stage.tactics.spray
	glints = stage.tactics.clips[5].frames[0]
	spark = stage.fire.fleck
	flames = stage.fire.frames
	flame_moves = stage.fire.moves
	flame_flips = stage.fire.flips
	fleet = stage.deck.SHIPS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func read_event(b, clock: float, opening: bool, action_t: float) -> bool:
	if last_clock >= 0.:
		seconds += maxf(0., clock - last_clock)
	last_clock = clock
	var code: String = b.scenery_page.get("key", "")
	var page: int = b.scenery_page.get("index", -1)
	if b.book_slot >= 0 and cast_at < 0.:
		caster = b.book_slot
		cast_at = seconds
	if b.fixed == VALLEY and (b.rain_summoned or cast_at >= 0.):
		storm = true
	# $273 先借东南风，周瑜下令才发射。$274 是吕蒙截击，不能复用点火事件。
	if b.fixed == CHIBI and code == "273":
		if wind_at < 0.:
			wind_at = seconds
		if page >= 3:
			launch(code)
	if b.fixed == CHIBI and code == "274" and page >= 5:
		launch(code)
	target = -1
	if (
		b.fixed == CHIBI
		and b.cue == 0x25
		and b.actor.is_empty()
		and not b.victim.is_empty()
		and action_t >= 0.
	):
		target = 5 + b.victim.slot
		arrow_t = action_t
	# 涪水 $A4AC → $A3DA → $E29E，首轮的单次火攻和军师援军对白在换景之前。
	if (
		b.fixed == 0x43
		and ((b.round_no == 1 and action_t >= 0.) or b.reinforcement_page or (b.story_page and code == "476"))
	):
		return false
	# $E2A1 在开战对白后装入火场。允许画面从对白内的号令起过渡，跳过对白时直接随入场播放。
	if b.field_fire and opening:
		match b.fixed:
			VALLEY:
				if code == "720" and page >= 1:
					launch(code)
					if page >= 2 and second_salvo < 0.:
						# 号令后还有齐射页。快翻时让同一波箭落完，慢读时追加第二排。
						second_salvo = seconds if seconds - volley_at > FLIGHT else volley_at
				return code == "720" and page >= 3
			ENCIRCLEMENT:
				return (code == "769" and page >= 3) or code == "76a"
			0x47:
				return code == "48d" and page >= 1
			0x5f:
				return code == "69a" and page >= 1
	return b.field_fire


func launch(code: String):
	if volley == code:
		return
	volley = code
	volley_at = seconds


# 跟随首次实际显示的起风、齐射、起火和落雨。停在同一页、重画或缩放窗口都不重播。
# 战场整片起火与按武将结算的命中分开，赤壁第一轮火攻已有命中声。
func play_sounds(stage, b, fx):
	if wind_at >= 0. and not heard.has("wind"):
		heard.wind = true
		fx.play(fx.WATER)
		fx.drum_accent()
	if volley != "" and not heard.has(volley):
		heard[volley] = true
		fx.play(fx.ARROW)
	if second_salvo > volley_at and not heard.has("second"):
		heard.second = true
		fx.play(fx.ARROW, -3.)
	if stage.fire_phase >= 0 and not heard.has("fire"):
		heard.fire = true
		if b.cue != fx.FIRE:
			fx.play(fx.FIRE)
		fx.drum_accent(true)
	if (b.rain_summoned or stage.scenario == "07B") and not heard.has("rain"):
		heard.rain = true
		fx.play(fx.WATER)
	if b.rain_summoned and not b.field_fire and not heard.has("douse"):
		heard.douse = true
		fx.play(fx.WATER, -4., .85)


func advance(stage):
	var active: bool = wind_at >= 0. or stage.fire_phase >= 0 or (volley_at >= 0. and not storm)
	if not active and not visible and (cast_at < 0. or seconds - cast_at >= CAST_TIME):
		return
	var age := seconds - wind_at
	var flight := seconds - volley_at
	var use_time := seconds - cast_at
	var progress: float = stage.fire_progress
	var wet: float = stage.rain_strength
	cast = sin(PI * clampf(use_time / CAST_TIME, 0., 1.)) if cast_at >= 0. and use_time < CAST_TIME else 0.
	if wind_at >= 0.:
		# 风从江面右后方往左，云、水和倒影共享连续的位移。火起后风仍挟着火星。
		var run := maxf(0., age - .23)
		drift = run * 13. + 14. * (1. - exp(-run * 2.))
		var sweep := fposmod(age, 2.35) / 2.35
		var was_windy := gust > 0.
		gust = (
			smoothstep(0., .43, age) * (.77 + .23 * sin(PI * sweep)) * (1. - smoothstep(.08, 1., progress))
		)
		stage.light.set_shader_parameter("east_wind", Vector3(gust, 1.27 - 1.6 * sweep, drift))
		if gust > 0. or was_windy:
			stage.deck.wind(age, gust, stage.tactics.clips[8])
			for card in stage.units:
				card.material.set_shader_parameter("wind_light", gust)
	# 箭先落在远船，火光延续到 $AD35 重载火场，不在玩家停下来读对白时熄灭。
	landings = (
		smoothstep(.32, 1.2, flight) * (1. - smoothstep(.06, .74, progress))
		if volley in ["273", "720"] and not storm
		else 0.
	)
	var volley_glow := 0.
	if volley_at >= 0. and volley != "274" and not storm:
		volley_glow = smoothstep(.24, .69, flight) * (1. - smoothstep(.72, 1.52, flight))
		volley_glow = maxf(volley_glow, landings * .62)
	flash = maxf(
		volley_glow, smoothstep(.03, .39, progress) * (1. - smoothstep(.39, .98, progress)) * (1. - wet)
	)
	stage.light.set_shader_parameter("kindle_light", flash)
	if cast == 0.:
		stage.light.set_shader_parameter("book_light", Vector3.ZERO)
	visible = (
		cast > 0.
		or gust > 0.
		or landings > 0.
		or (volley_at >= 0. and seconds - maxf(volley_at, second_salvo) < FLIGHT)
		or target >= 0
	)
	if visible:
		prepare(stage)
		queue_redraw()


func locate(stage, slot: int, heel: Vector2):
	if slot == caster and cast > 0.:
		hand = transform.affine_inverse() * (heel + Vector2(15, -23) * stage.units[slot].scale)
		var p := (hand - Vector2(640, 0)) / 3.
		stage.light.set_shader_parameter("book_light", Vector3(p.x, p.y, -cast if storm else cast))
	if slot == target:
		impact = transform.affine_inverse() * (heel - Vector2(0, 23) * stage.units[slot].scale)


func _draw():
	if landings > 0.:
		draw_landings(seconds - volley_at)
	if gust > 0.:
		draw_gust(seconds - wind_at)
	if cast > 0.:
		# 原版 $05 三帧星光，随出列和归阵移动，不覆盖武将和文字。
		var frame := mini(2, int((seconds - cast_at) * 3. / CAST_TIME))
		var glow := Color(.48, 1.35, 4.5) if storm else Color("fffbd6")
		draw_texture_rect(
			glints[frame], Rect2(hand - Vector2(96, 105), Vector2(192, 192)), false, Color(glow, cast)
		)
	var fired := maxf(second_salvo, volley_at)
	if fired >= 0. and seconds - fired < FLIGHT:
		draw_volley(seconds - fired)
	if target >= 0:
		# $AD90 逐将受击。原 $0A 命中帧仍在人物前面播放。
		for i in 3:
			var t := arrow_t * 2.7 - i * .19
			if t < 0. or t >= 1.:
				continue
			var at := impact + Vector2(12. * (i - 1), 0.) - Vector2.ONE * (1. - t) * (238. + i * 24.)
			draw_shaft(at, 3., true, false, .9)


func draw_gust(age: float):
	var span := 2. * extent + 96.
	# 三层原水花越过船舷。中央保留阵位，两侧较淡，水线的小水珠最密。
	for i in 145:
		var layer := i % 3
		var pace := float(426 + layer * 256 + i * 37 % 205)
		var path := fposmod(age * pace + 92. * (1. - cos(age * 2.68)) + span * fposmod(i * .618034, 1.), span)
		var x := 640. + span * .5 - path
		var v := fposmod(i * .42751, 1.)
		var y := 68. + v * 52. - path * .045 if layer == 0 else 117. + v * 471. - path * .095
		y += sin(age * 5. + i * 1.31) * (5. + layer * 6.)
		var source: Texture2D = spray[(i / 3 + layer) % 3]
		var dims := source.get_size() * (2. + layer)
		var fade := smoothstep(0., .23, age - path / 2600.)
		var shade := (
			1. - .72 * smoothstep(130., 233., absf(x - 640.)) * (1. - smoothstep(420., 515., absf(x - 640.)))
		)
		var alpha := gust * fade * shade * (.49 + .51 * v) * (1. - smoothstep(466., 548., y))
		draw_texture_rect(source, Rect2(Vector2(x, y).round(), dims), false, Color(1., 1., 1., alpha))


func destination(i: int) -> Vector2:
	if volley == "273":
		var ship: Array = fleet[(i * 5 + 7) % fleet.size()]
		return Vector2(ship[0], ship[1])
	var u := fposmod(i * .618034, 1.)
	var x := 640. + extent * ((.21 + .5 * u) if volley == "274" else (.64 - 1.46 * u))
	return Vector2(x, 121 + i * 37 % 298)


func draw_landings(age: float):
	# 只有箭落地后才显小火。赤壁按船舷脚点，谷中只留两翼，随后接远景火带。
	var chibi := volley == "273"
	for i in fleet.size() if chibi else 27:
		var dest := destination(i)
		if not chibi and absf(dest.x - 640.) < extent * .38:
			continue
		var local := age - .019 * i - (.49 + .04 * (i % 5))
		if local <= 0.:
			continue
		var t := fposmod(local + i * .163, 49. / 60.)
		var pose := (int(t * 60.) + 1) / 5
		var flame: Texture2D = flames[pose]
		var scale_px := float(mini(2, fleet[(i * 5 + 7) % fleet.size()][2])) if chibi else 2.
		var pos := dest + (flame_moves[pose] - Vector2(32, 48)) * scale_px
		var opacity := landings * smoothstep(0., .22, local) * (1. - smoothstep(.66, .81, t))
		draw_texture_rect(flame, Rect2(pos, _fire_size(pose) * scale_px), false, Color(1., 1., 1., opacity))


func _fire_size(pose: int) -> Vector2:
	return Vector2(-64 if flame_flips[pose] else 64, 64)


func draw_volley(age: float):
	var right := volley != "720"
	var hot := volley != "274"
	var sign_x := 1. if right else -1.
	for i in 27:
		var t := (age - .019 * i) / (.49 + .04 * (i % 5))
		if t < 0. or t > 1.:
			continue
		var length := 126. + i * 31 % 67 if volley == "273" else 296. + i * 41 % 154
		var at := destination(i) - Vector2(sign_x, 1.) * (1. - t) * length
		var opacity := smoothstep(.02, .24, t) * (1. - smoothstep(.94, 1., t))
		draw_shaft(at, 3. + i % 2, right, hot, opacity)
		if hot:
			var pose := mini(9, int(t * 10.))
			var flame: Texture2D = flames[pose]
			draw_texture_rect(
				flame,
				Rect2(at.round() + flame_moves[pose] - Vector2(32, 44), _fire_size(pose)),
				false,
				Color(1., 1., 1., opacity)
			)


func draw_shaft(at: Vector2, zoom: float, right: bool, hot: bool, alpha: float):
	var dx := -zoom if right else zoom
	var tint := Color(1.14, 1.43, 1.96, alpha) if not hot else Color(.72, .54, .38, alpha)
	var off := Vector2(dx, -zoom) * 7.
	draw_texture_rect(
		arrow, Rect2(at.round() + off.min(Vector2.ZERO), Vector2(dx * 7., -zoom * 7.)), false, tint
	)
	if hot:
		draw_texture_rect(
			spark,
			Rect2(at.round() - Vector2.ONE * zoom * .5, Vector2.ONE * zoom),
			false,
			Color(1., .74, .34, alpha)
		)
