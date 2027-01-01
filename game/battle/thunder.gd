extends RefCounted
## 日版 $BC0F 号令后的停顿，$BC14 夺权，$BD45 读孔明、第二随军槽与 $BDC5。
## 独立使用 60Hz 的输入计时，战斗加速、连发确认都不能替玩家输入咒语。
enum Phase { IDLE, BETRAYAL, CHANT, LIGHTNING, DARK, ORDERS }
const Tables = preload("res://game/story/field_tables.gd")
const Fade = preload("res://game/rendering/screen_fade.gd")
static var timing: Dictionary = Tables.data.thunder
static var WORD: Array = timing.word
const DIRECTION := {KEY_UP: 8, KEY_DOWN: 4, KEY_LEFT: 2, KEY_RIGHT: 1, KEY_W: 8, KEY_S: 4, KEY_A: 2, KEY_D: 1}
var phase := Phase.IDLE
var frames := 0.
var index := 0
var countered := false


func orders(f):
	# $F8 调用 $BC0F，收起上一句，保留曹丕头像等待 $C31A 返回。
	phase = Phase.ORDERS
	frames = 0.
	f.fight.message = ""
	f.queue_redraw()


func start(f):
	index = 0
	countered = false
	frames = 0.
	if f.fight.fixed == 115:
		phase = Phase.BETRAYAL
		f.host.sfx.play(int(timing.attack))
	elif (
		f.s.flags.get("spell_done", false) and 8 in f.s.order and f.army.standing(8) and f.s.order.size() > 1
	):
		phase = Phase.CHANT
		f.host.sfx.play(int(timing.lightning))
	else:
		lightning(f)


func lightning(f):
	phase = Phase.LIGHTNING
	frames = 0.
	# 原卡命令 $34 用于起咒。闪白瞬间使用宣传片对应的 $3B 落雷。
	f.host.sfx.play(f.host.sfx.THUNDER)


func press(f, key: int):
	if phase != Phase.CHANT:
		return
	if DIRECTION.get(key, 0) != WORD[index]:
		index = 0
		return
	index += 1
	if index == WORD.size():
		countered = true
		lightning(f)


func finish(f, success: bool):
	phase = Phase.IDLE
	f.curtain.hide()
	f.curtain.color = Color.BLACK
	f.fight.story_page = false
	f.fight.actor = {}
	f.fight.ended = "lure" if success else "thunder"
	f.end_combat()


func advance(f, dt: float):
	frames += dt * 60.
	var cover: ColorRect = f.curtain
	match phase:
		Phase.ORDERS:
			if frames >= timing.orderPause:
				phase = Phase.IDLE
				f.next_battle_text()
		Phase.BETRAYAL:
			Fade.cover(cover, Fade.rise(frames, 0., 60.))
			if frames >= timing.betrayal:
				cover.hide()
				cover.color = Color.BLACK
				phase = Phase.IDLE
				f.fight.sides[1][0].hp = 0
				f.battle_text("challenge", func(): lightning(f))
		Phase.CHANT:
			if frames >= timing.window:
				lightning(f)
		Phase.LIGHTNING:
			# 日版 $BDCD 共 60 帧。保留时长，用一次明暗过渡，避免高频全屏明暗闪烁。
			cover.show()
			cover.color = Color(
				1, 1, 1, sin(PI * minf(float(timing.flash), frames) / float(timing.flash)) * .78
			)
			if frames >= timing.flash:
				cover.hide()
				cover.color = Color.BLACK
				if countered:
					phase = Phase.IDLE
					f.battle_text("retreat", func(): finish(f, true))
				else:
					frames = 0.
					phase = Phase.DARK
		Phase.DARK:
			Fade.cover(cover, Fade.rise(frames, 0., 60.))
			if frames >= timing.dark:
				finish(f, false)
