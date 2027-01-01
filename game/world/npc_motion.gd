extends RefCounted
## 徐州会合与辞行。目标使用地图坐标，视角、窗口大小不影响步速。
const March = preload("res://game/world/field_march.gd")
const Paths = preload("res://game/world/story_paths.gd")
const Exit = preload("res://game/world/story_exit.gd")
var actor
var route: Array[Vector2] = []
var ticks := 0.

var looking := false
var departing := false
# $85FF/$860D 均以 A=1 调用 $ED12。两人沿城门所在列向南离开。
# 原卡 X 始终为 $80，Y 从 $6F 走至 $FF，下一格置离屏位。
var exit_hide_frame := 0
var exit_end_frame := 0
var exit_speed := 0


func approach(host, role: int) -> bool:
	actor = host.people.by_role(role)
	if not actor:
		return false
	route.clear()
	ticks = 0.
	if role not in [2, 3]:
		return false
	var point: Vector2 = actor.cell
	for leg in Paths.actor_plan(host, actor, 0x74546 if role == 2 else 0x74587, false):
		point += Vector2(Paths.FACES[leg[0]]) * int(leg[2]) * 16.
		route.append(point)
	return not route.is_empty()


func depart(host, role: int) -> bool:
	# $85F0/$8606 把两个临时角色依次放在徐州门格，$ED12 向南每帧走两像素。
	for i in host.people.cast.size():
		var row: Dictionary = host.people.cast[i]
		if int(row.site) != 0 or int(row.id) != role:
			continue
		actor = host.people.spawn(host, i, host.pos)
		actor.exiting = true
		var address := 0x74603 if role == 258 else 0x74611
		var leg: Array = Paths.segments(address, Vector2i(128, 111), Vector2i.ZERO, 0, role - 254, 111)[0]
		actor.face = Vector2(Paths.FACES[leg[0]])
		exit_speed = int(leg[1])
		exit_end_frame = int(leg[2]) * 16 / exit_speed
		exit_hide_frame = exit_end_frame - 16 / exit_speed
		# 保留原来两人的行走速度和交接间隔。只有宽视野还能看见时才需要多走。
		var gate := Vector2i(host.pos / 16.)
		for step in 64:
			var last := gate + Vector2i(actor.face) * (exit_hide_frame * exit_speed / 16)
			if Exit.outside(host, last):
				break
			exit_hide_frame += 16 / exit_speed
			exit_end_frame += 16 / exit_speed
		actor.goal = host.pos + actor.face * exit_end_frame * exit_speed
		ticks = 0.
		departing = true
		host.refresh()
		return true
	return false


func advance_departure(host, dt: float) -> bool:
	var previous := floori(ticks + .00001)
	ticks += dt * March.NTSC_FRAMES_PER_SECOND
	var frame := floori(ticks + .00001)
	if actor:
		# $FBF4 置离屏位。最后一格仍计时，走完才轮到下一人或进城。
		if frame >= exit_hide_frame:
			host.people.remove_actor(actor)
			actor = null
		else:
			for i in range(previous, frame):
				actor.gait = March.advance_gait(actor.gait, true)
			actor.cell = actor.home + actor.face * (frame * exit_speed / 16) * 16
			actor.at = actor.home + actor.face * frame * exit_speed
	departing = frame < exit_end_frame
	host.elapsed += minf(dt, .1)
	host.refresh()
	return not departing


func look_around(host):
	# $F245 撤下关、张两个槽耗时 30 帧。随后 $B96A 再停 30 帧，左、右各看 10 帧。
	host.facing[0] = Vector2.DOWN
	host.gait = 0x80
	looking = true
	ticks = 0.
	host.refresh()


func face_leader(host):
	actor.face = (host.pos - actor.at).normalized()
	host.facing[0] = -actor.face
	actor = null


func advance(host, dt: float) -> bool:
	if departing:
		return advance_departure(host, dt)
	ticks += dt * March.NTSC_FRAMES_PER_SECOND
	if looking:
		var frame := floori(ticks + .00001)
		if frame >= 60:
			host.gait = 0
			host.facing[0] = Vector2.LEFT
		if frame >= 70:
			host.facing[0] = Vector2.RIGHT
		if frame >= 80:
			host.facing[0] = Vector2.DOWN
		looking = frame < 80
		host.refresh()
		return not looking
	while ticks >= 1. and not route.is_empty():
		ticks -= 1.
		var next := route[0]
		if actor.goal != next:
			actor.gait = March.begin_walking_step(actor.gait)
			actor.goal = next
			actor.face = (next - actor.cell).normalized()
		actor.gait = March.advance_gait(actor.gait, true)
		actor.at = actor.at.move_toward(next, March.pixels_per_frame(2))
		if actor.at == next:
			actor.cell = next
			route.pop_front()
	if route.is_empty():
		face_leader(host)
	host.elapsed += minf(dt, .1)
	host.refresh()
	return route.is_empty()
