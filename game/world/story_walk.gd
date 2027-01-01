extends RefCounted
## 原卡的并行行走。每帧先移动引路人，队伍仍走行军队列，结束才把控制交回剧情。
const Tables = preload("res://game/story/field_tables.gd")
const Paths = preload("res://game/world/story_paths.gd")
const Exit = preload("res://game/world/story_exit.gd")
const March = preload("res://game/world/field_march.gd")
const Fade = preload("res://game/rendering/screen_fade.gd")
const DIR := {"U": Vector2.UP, "D": Vector2.DOWN, "L": Vector2.LEFT, "R": Vector2.RIGHT}
var active := false
var ticks := 0
var fraction := 0.
var end_tick := 0
var party := ""
var party_frames := 8
var leaping := false
var escort := -1
var delay := 0
var paths: Array = []
var transition := ""
var quiet := false
var blink_slot := -1
var duel_step := Vector2.ZERO
var flotilla := false
var shake := false
var shade_frames := 0


func start():
	active = true
	fraction = 0.
	ticks = 0
	end_tick = 0
	party = ""
	party_frames = 8
	leaping = false
	escort = -1
	delay = 0
	transition = ""
	quiet = false
	blink_slot = -1
	duel_step = Vector2.ZERO
	flotilla = false
	shake = false
	shade_frames = 0
	paths.clear()


func add_person(actor, steps: String, wait := 0, speed := 2, exit := false, gait_extra := -1):
	if not actor:
		return
	paths.append([actor, steps, wait, speed, exit, gait_extra])
	end_tick = maxi(end_tick, wait + steps.length() * 16 / speed)


func march(host, orders: Array, departing := false):
	for path in orders:
		move_slot(
			host,
			path[0],
			path[1],
			path[2],
			path[3] if path.size() > 3 else 0,
			path[4] if path.size() > 4 else 2,
			path[5] if path.size() > 5 else -1
		)
	if departing:
		for walk in paths:
			var actor = walk[0]
			actor.passing = true
			walk[1] = Exit.extend(host, actor, walk[1])
			end_tick = maxi(end_tick, walk[2] + walk[1].length() * 16 / walk[3])


func depart(actor, steps: String, wait := 0, speed := 2, gait_extra := -1):
	actor.passing = true
	actor.exiting = true
	add_person(actor, steps, wait, speed, true, gait_extra)


func passage(host, orders: Array, entering := false):
	for order in orders:
		var actor = host.people.by_slot(order[0])
		if not actor:
			continue
		var steps := Exit.plan(host, actor, order[1], order[2], entering)
		if steps.is_empty():
			continue
		var wait: int = order[3] if order.size() > 3 else 0
		var speed: int = order[4] if order.size() > 4 else 2
		if entering:
			actor.passing = true
			move_slot(host, actor.id, steps, true, wait, speed)
		else:
			depart(actor, steps, wait, speed)


func move_slot(host, slot: int, command, from_outside: bool, wait := 0, speed := 2, gait_extra := -1):
	var actor = host.people.by_slot(slot)
	if not actor:
		return
	var steps: String
	if command is String:
		steps = command
	else:
		var plan := Paths.actor_plan(host, actor, command, from_outside)
		steps = Paths.steps(plan)
		speed = int(plan[0][1])
	if from_outside:
		# 候场记录在人物录中使用到达格。从脚本反推起点，原站位仍用于剧情判定。
		var start_at: Vector2 = actor.home
		for letter in steps:
			start_at -= DIR[letter] * 16
		actor.at = start_at
		actor.cell = start_at
		actor.goal = start_at
	add_person(actor, steps, wait, speed, false, gait_extra)


# $89 的脚本索引决定移动速度，不能沿用手动行军的赤兔马位。
func auto_party(key: String):
	start()
	party = Tables.route(key)
	party_frames = 16 / int(Tables.data.party[key].speed)
	end_tick = party.length() * party_frames


func tanxi(crossing: bool):
	start()
	leaping = crossing
	party = "LLL" if crossing else "DDLL"
	end_tick = party.length() * party_frames


func lead(host, part: int):
	start()
	escort = part
	var leg: Dictionary = Tables.data.escort.walks[part]
	delay = int(leg.wait)
	party = leg.party
	var speed := int(Tables.data.party[leg.order].speed)
	party_frames = 16 / speed
	end_tick = delay + party.length() * party_frames
	add_person(host.people.by_role(270 if part == 2 else 158), leg.guide, int(leg.lead), speed, leg.exit, 0)


func temple():
	start()
	transition = "temple"
	end_tick = int(Tables.data.escort.length)


func guards(host):
	start()
	var slots := {}
	for actor in host.people.active:
		if actor.id in [64, 90]:
			slots[3] = actor.id
		if actor.id in [65, 91]:
			slots[4] = actor.id
	march(host, Paths.orders(0x72ae1, slots))
	march(host, Paths.orders(0x72b00, slots, [], int(Paths.loop_at(0x72ae1).frames)))


func duel(host):
	start()
	var action := Paths.loop_at(0x736ca)
	var leg: Array = action.legs[0]
	assert(int(leg[0]) == 0)
	duel_step = Vector2(Paths.FACES[int(leg[2])]) * int(leg[3])
	end_tick = int(action.frames)
	march(host, Paths.orders(0x736ca, {5: 10}))


func sail_to_battle(site: int):
	start()
	flotilla = true
	end_tick = Paths.duration(site)


func messenger(host):
	start()
	# $992B 接着淡入时的位置上行五格、右行一格。
	move_slot(host, host.people.GUAN_PING_MESSENGER, 0x75905, false)


func chen(host, enter: bool):
	start()
	var messenger_slot := 98
	if enter:
		# $9742 进门后向北至 Y=$6B，再向西到 X=$90。
		host.people.cue = "letter"
		host.people.sync_story(host, host.maps[host.index].code)
	for actor in host.people.active:
		if actor.id != messenger_slot:
			continue
		if enter:
			move_slot(host, actor.id, 0x75726, true)
		else:
			var path := Paths.steps(Paths.actor_plan(host, actor, 0x75735, false))
			actor.passing = true
			actor.exiting = true
			add_person(actor, Exit.extend(host, actor, path), 0, 2, true)
		break


func fade(host, kind: String, interval := 0):
	start()
	transition = kind
	shade_frames = interval
	end_tick = 4 * interval if interval else (311 if kind == "out" else 80)
	# 上一条指令可能刚撤下黑底字幕，淡入的起始帧也要遮住新场景。
	_paint_fade(host)


func _paint_fade(host) -> void:
	var time := ticks + fraction
	var alpha: float
	if transition == "temple":
		alpha = Fade.palette(time, Tables.data.escort.door)
	elif transition == "in":
		alpha = 1. - Fade.rise(time, 0., end_tick)
	elif shade_frames:
		alpha = Fade.rise(time, 0., end_tick)
	else:
		# 长转场在第 97 帧开始变暗，第 157 帧全黑，余下时间留给过场。
		alpha = Fade.rise(time, 96., 157.)
	Fade.cover(host.front.field.curtain, alpha)


func npc_frame(host, path: Array):
	var actor = path[0]
	var steps: String = path[1]
	var speed: int = path[3]
	var n: int = ticks - path[2]
	var frames := 16 / speed
	if escort >= 0:
		# $975A 首格后有一帧等候。最后的 $FE 到下一次读指令才让卞喜退场。
		var pause := int(Tables.data.escort.walks[escort].rest)
		actor.gait = March.advance_gait(actor.gait, false)
		if n >= frames:
			if n < frames + pause:
				return
			n -= pause
		if n == steps.length() * frames and path[4]:
			host.people.remove_actor(actor)
	if n < 0 or n >= steps.length() * frames:
		return
	if n % frames == 0:
		actor.face = DIR[steps[n / frames]]
		actor.goal = actor.cell + actor.face * 16.
		if path[5] < 0:
			actor.gait = March.begin_walking_step(actor.gait)
	# $C9D2 每次显示加一。直接 INC 坐标不会像 $ED12 那样额外加三。
	if path[5] < 0:
		actor.gait = March.advance_gait(actor.gait, true, 2 if speed == 2 else 0)
	elif escort < 0:
		actor.gait = March.advance_gait(actor.gait, path[5] > 0, 0)
	actor.at = actor.at.move_toward(actor.goal, speed)
	if actor.at == actor.goal:
		actor.cell = actor.goal
		if n + 1 == steps.length() * frames:
			if actor.passing:
				actor.passing = false
				actor.flat.material.set_shader_parameter("door_edge", 0.)
				# 多人先后奉命离开，保留原槽直到换掉本段人物表，避免原位重生。
				actor.offstage = not path[4] and actor.cell != actor.home
			if path[4] and escort < 0:
				host.people.remove_actor(actor)
			elif actor.id in [64, 65, 90, 91]:
				actor.face = Vector2.DOWN
			elif actor.id in [135, 151, 152, 256, 257]:
				actor.face = Vector2.RIGHT if actor.id == 151 else Vector2.LEFT


func temple_frame(host):
	var timing: Dictionary = Tables.data.escort
	var t := ticks + 1
	if t == timing.silence:
		host.bgm.stop()
		host.sfx.play(int(timing.travel))
	if t == timing.door[3]:
		var story = host.front.campaign
		var key := Vector2i(host.pos / 16) + Vector2i(host.people.origin)
		host.pending = host.doors[key]
		host.arrive(true)
		story.spread_party(Vector2.UP)
	if t == timing.resume:
		host.bgm.return_to_map()


func frame(host):
	if leaping:
		# 镜头沿河面水平移动。只有角色的显示位置抬高，落地时清掉水面上的队尾脚印。
		var t := (ticks + 1.) / end_tick
		host.pos += Vector2.LEFT * March.pixels_per_frame(host.PLAYER_MARCH_FLAGS)
		host.spots[0] = host.pos + Vector2.UP * roundf(4. * 12. * t * (1. - t))
		host.gait = March.advance_gait(host.gait, true, host.PLAYER_MARCH_FLAGS)
		if ticks + 1 == end_tick:
			host.form_up(Vector2.LEFT, true)
		return
	if transition == "temple":
		temple_frame(host)
		return
	if shake:
		host.position.x = 4 * host.zoom if (ticks / 2) & 1 else 0.
		return
	if transition:
		return
	# $B695 只写队首和张任的屏幕 Y。双方各靠近 16 像素，镜头与队列保持不动。
	if duel_step != Vector2.ZERO:
		host.spots[0] = host.pos + duel_step * (ticks + 1)
	if flotilla:
		# $BE1C 这里每帧只移动一像素，保持三船屏幕坐标不变，不经过行军判定。
		host.pos += Vector2.UP
		host.spots[0] = host.pos
		host.gait = March.advance_gait(host.gait, false)
		return
	# $C9D2 在赵云、张飞、斥候和关羽上前时也推进曹操的原地步态。
	# 跟镜头移动时由 npc_frame 的独立步态处理，不能重复累加。
	if party.is_empty() and host.people.cue in ["wulin", "provisions", "hulu", "road", "huarong", "release"]:
		var cao = host.people.by_slot(56)
		if cao:
			cao.gait = March.advance_gait(cao.gait, false)
	for path in paths:
		npc_frame(host, path)
	var index := ticks - delay
	if escort >= 0 and index < 0:
		host.gait = March.advance_gait(host.gait, false)
	if index >= 0 and index < party.length() * party_frames:
		# 赴宴时镜头跟随孔明。留守队伍的地图格及步态不跟着滚动。
		if host.people.cue in ["invitation", "departing"]:
			host.pos += DIR[party[index / 8]] * March.pixels_per_frame(host.PLAYER_MARCH_FLAGS)
			return
		if index % party_frames == 0:
			host.facing[0] = DIR[party[index / party_frames]]
			host.begin_party_step(host.pos + host.facing[0] * 16)
		host.gait = March.advance_gait(host.gait, true, 0 if party_frames == 16 else host.PLAYER_MARCH_FLAGS)
		host.move_party(16 / party_frames)


func advance(host, dt: float) -> bool:
	fraction += dt * March.NTSC_FRAMES_PER_SECOND
	# 与行军和渡船相同，144 Hz 的 5/12 帧累加到整数时消除浮点尾差。
	while fraction >= 1. - 1.e-9 and ticks < end_tick:
		frame(host)
		ticks += 1
		fraction = maxf(0., fraction - 1.)
	host.elapsed += minf(dt, .1)
	active = ticks < end_tick
	if transition:
		_paint_fade(host)
	if not active:
		paths.clear()
		if escort == 1:
			host.facing[1] = host.facing[0]
		if shake:
			host.position.x = 0.
		# 定长淡出后保留黑场，直到配对的淡入。中间会有等候和换位。
		if transition == "out" and not shade_frames:
			Fade.cover(host.front.field.curtain, 0.)
	host.refresh()
	return not active
