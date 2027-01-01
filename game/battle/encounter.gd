extends Control
## $9358 原版遇敌。保留原来两轮交错消隐的格序。战斗紧接着淡入，不额外停黑。
const Fade = preload("res://game/rendering/screen_fade.gd")
const CLOSE_TICKS := 12.
const DIM_TICKS := 2.
var _story_only := false
var _sample := 0.
var film: Dictionary
var ticks := 0.
var frame := -1
var group := -1
var hide_actors: bool:
	get:
		return visible and frame >= film.hide


func setup():
	hide()
	film = preload("res://data/battle/encounter.json").data.duplicate(true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func start(index: int, story_only := false):
	_story_only = story_only
	_sample = 0.
	group = index
	frame = 0
	ticks = 0.
	show()
	queue_redraw()


func advance(dt: float) -> bool:
	ticks += dt * 60.
	if _story_only:
		_sample = ticks
	elif ticks < DIM_TICKS:
		_sample = film.hide * ticks / DIM_TICKS
	else:
		_sample = lerpf(film.hide, film.frames, (ticks - DIM_TICKS) / (CLOSE_TICKS - DIM_TICKS))
	if _sample + .0001 >= film.frames:
		hide()
		return true
	frame = floori(_sample + .0001)
	queue_redraw()
	return false


func _draw():
	# 先轻微压暗，再随方格合拢。取消开头逐帧明暗交替。
	var alpha := .065 * Fade.rise(_sample, 0., film.hide)
	alpha = lerpf(alpha, 1., Fade.rise(_sample, film.hide, film.shade[-1]))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, alpha))
	if frame < film.hide:
		return
	var pitch := size / Vector2(32, 30)
	for i in film.cells.size():
		if frame < film.cells[i]:
			continue
		var xy := Vector2(i % 32, i / 32)
		var p := (pitch * xy).round()
		draw_rect(Rect2(p, (pitch * (xy + Vector2.ONE)).round() - p), Color.BLACK)
