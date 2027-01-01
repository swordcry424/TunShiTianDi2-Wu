extends Sprite2D
## 船停在码头外一格。上船至靠岸期间由剧情独占输入，不把水面坐标存进行军记录。
const WATERLINE := .46
const Frames = preload("res://game/world/boat_frames.gd")
const March = preload("res://game/world/field_march.gd")
const Fade = preload("res://game/rendering/screen_fade.gd")
var frames: Array[Texture2D] = []
var captain_id := -1
var sailing := false
var canal := preload("res://game/world/canal.gd").new()
const BAIMA := Vector2i(307, 86)
const MENGJIN := Vector2i(280, 91)
const HEBEI := Vector2i(286, 72)
const PORTS := [Vector2i(304, 218), Vector2i(58, 330)]
const JIANGXIA := Vector2i(245, 209)
const XIANGYANG := Vector2i(163, 180)
const FAN := Vector2i(200, 207)
const JIE := Vector2i(175, 102)
const WEST := Vector2i(242, 76)
const EAST := Vector2i(258, 84)
var db: Dictionary = preload("res://data/maps/ferries.json").data.duplicate(true)
var outward: Dictionary = {}
var waiting := false
var walking_off := false
var embarking := false
var approach_tick := 0
var portal_left := 0
var sea_pixels := 0
var berth_delay := 0
var restore_left := 0
var frames_left := 0.
var route: Array[Vector2] = []
var transfers: Dictionary = {}
var direction := Vector2.UP
var ashore := Vector2.UP
var dock: Vector2
var berth: Vector2
var landing: Vector2
var chibi := false
var number := 0


func tile(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]), int(pair[1]))


func center(cell: Array) -> Vector2:
	return Vector2(tile(cell)) * 16 + Vector2(8, 8)


func setup(data: Dictionary):
	walking_off = false
	embarking = false
	frames_left = 0.
	ashore = Vector2.UP
	sailing = false
	waiting = false
	chibi = false
	number = 0
	route.clear()
	transfers.clear()
	for i in db.shore.size():
		outward[tile(db.shore[i])] = Vector2(tile(db.berths[i]) - tile(db.shore[i]))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	offset = Vector2(0, -8)
	dock = center(data.boat)
	berth = center(data.berth)
	landing = center(data.landing)
	hide()


func source(id: int) -> Vector2i:
	return tile(db.shore[int(db.routes[str(id)].start)])


func destination(id: int) -> Vector2i:
	return tile(db.shore[int(db.routes[str(id)].end)])


# $8339 的脚本在上船格开始，遇到海域分屏门时接着执行原来未走完的格数。
# $8A5B 设过连环计后，在同一条出海航线上途经赤壁直接开战。
func sail(host, id: int, attack := false, stop_at := Vector2.INF):
	number = id
	var data: Dictionary = db.routes[str(id)]
	var dst := int(data.end)
	begin_crossing(
		host, int(data.start), center(db.berths[dst]), center(db.shore[dst]), int(data.adjust), data.path
	)
	chibi = attack
	if chibi:
		route.assign([center(db.chibi)])
		transfers.clear()
	elif stop_at != Vector2.INF:
		route[-1] = stop_at


func _destination(mooring: Vector2, shore: Vector2, delay: int):
	sailing = true
	waiting = false
	walking_off = false
	embarking = false
	chibi = false
	frames_left = 0.
	approach_tick = 0
	portal_left = 0
	sea_pixels = 0
	berth_delay = delay
	berth = mooring
	landing = shore
	ashore = (shore - mooring) / 16.
	route.clear()
	transfers.clear()


# 船路表和剧情追加航线采用相同的 [格 X, 格 Y, 海域门]。末站未写入时补上靠岸格。
func begin_crossing(host, port: int, mooring: Vector2, shore: Vector2, delay := 0, path := []):
	_destination(mooring, shore, delay)
	for leg in path:
		if leg[2]:
			transfers[route.back()] = center(leg)
		else:
			route.append(center(leg))
	if route.is_empty() or route.back() != berth:
		route.append(berth)
	direction = outward[tile(db.shore[port])]
	dock = center(db.berths[port])
	embarking = true
	host.front.pending_field_key = 0
	host.facing[0] = direction
	host.begin_party_step(dock)


# 航行途中接回战斗和读档，保留当前水格，不重新执行登船。
func resume_at_sea(host, id: int, heading: Vector2):
	var dst := int(db.routes[str(id)].end)
	_destination(center(db.berths[dst]), center(db.shore[dst]), 0)
	direction = heading
	host.bgm.set_aboard(true)


func board(host):
	sail(host, 1)


func aboard() -> bool:
	return canal.riding or ((sailing or chibi) and not embarking and not walking_off)


func joining(point: Vector2) -> bool:
	return embarking and point == dock


# $E78A、$E7EA。先让队首走上船，再依次把余下两人带到队首刚走过的位置。
# 即使同行不足三人，两个循环仍各执行 16 帧。最后一人上船后才切船曲。
func collect(host):
	approach_tick += 1
	var step := int(db.timing.step)
	host.gait = March.advance_gait(host.gait, true, 0)
	host.move_party(1)
	if approach_tick % step:
		return
	if approach_tick == step:
		onboard_step(host)
	if approach_tick < step * (1 + int(db.timing.gather)):
		host.begin_party_step(dock)
		return
	embarking = false
	host.front.field.s.steps = 0
	host.bgm.set_aboard(true)


func onboard_step(host):
	# $F543 和 $F572 在航行中照常倒数。途中不触发随机遇敌。
	host.front.field.step_effects(true)


func transfer(host):
	# 日版两处海域门留在同一张大地图。黑屏时改位置，不多算一步。
	var at := int(db.timing.portal) - portal_left + 1
	var front = host.front
	if at == 1:
		if front.shade_tween:
			front.shade_tween.kill()
		host.bgm.stop()
		host.sfx.play(host.sfx.TRAVEL)
	if at == 12:
		host.pos = transfers[host.pos]
		host.spots[0] = host.pos
		front.field.s.steps = 0
	portal_left -= 1
	if portal_left == 0:
		front.shade.color.a = 0.
		host.bgm.return_to_map()


func sail_tick(host):
	if portal_left:
		transfer(host)
		return
	if route.is_empty():
		if berth_delay:
			berth_delay -= 1
		if not berth_delay:
			waiting = true
		return
	var goal := route[0]
	direction = (goal - host.pos).normalized()
	host.pos = host.pos.move_toward(goal, 2.)
	host.spots[0] = host.pos
	sea_pixels += 2
	if host.pos == goal:
		route.pop_front()
		if transfers.has(goal):
			portal_left = int(db.timing.portal)
	if sea_pixels == 16:
		sea_pixels = 0
		onboard_step(host)
	if not route and not berth_delay:
		waiting = true


func leave_ship(host):
	# $82AB 收起船上的队形，$82D6 把原来按住的方向交给行军循环。
	if restore_left:
		restore_left -= 1
		if not restore_left:
			host.front.field.s.steps = 0
			host.bgm.set_aboard(false)
			host.begin_party_step(landing)
		return
	if host.pos != landing:
		host.gait = March.advance_gait(host.gait, true, 0)
		host.move_party(1)
		if host.pos != landing:
			return
		onboard_step(host)
		if host.front.mode != host.front.Mode.SAIL:
			return
	walking_off = false
	sailing = false
	host.gate_delay = 0.


func advance(host, dt: float, walk_direction: Vector2) -> bool:
	host.elapsed += dt
	if waiting:
		if walk_direction != ashore:
			host.refresh()
			return false
		waiting = false
		walking_off = true
		restore_left = int(db.timing.restore)
		host.form_up(ashore, true)
	frames_left += dt * March.NTSC_FRAMES_PER_SECOND
	while frames_left >= 1. - 1.e-9:
		frames_left = maxf(frames_left - 1., 0.)
		if walking_off:
			leave_ship(host)
			if not sailing:
				return true
		elif embarking:
			collect(host)
		else:
			sail_tick(host)
		if host.front.mode != host.front.Mode.SAIL:
			frames_left = 0.
			break
		if waiting:
			if chibi:
				waiting = false
				sailing = false
				# 进连环船阵时仍用船曲。
				return true
			frames_left = 0.
			break
	if portal_left:
		var time := int(db.timing.portal) - portal_left + frames_left
		host.front.shade.color.a = Fade.blackout(time, 1., 12., 69., 80.)
	host.refresh()
	return false


func display(host, completed: bool, tilted: bool, origin: Vector2, scale_factor: float):
	var point: Vector2 = host.pos if sailing or chibi else (berth if completed else dock)
	var waiting_east: bool = canal.open_sea and not sailing and not canal.riding and host.front.wu.east.at != ""
	if waiting_east:
		point = host.front.wu.east.waiting_boat(tilted)
		if point == Vector2.ZERO:
			hide()
			return
	elif canal.active and not sailing:
		point = host.pos if canal.riding else canal.moored
	if embarking:
		point = dock
	if walking_off:
		point = berth
	if not sailing and not chibi and host.front.campaign.has_sea_route():
		var port: int = host.front.campaign.moored_port()
		if port < 0:
			hide()
			return
		point = center(db.berths[port])
	if not in_view(point, host.pos):
		hide()
		return
	var leader: int = 0 if waiting_east else Frames.captain(host)
	if frames.is_empty() or captain_id != leader:
		captain_id = leader
		frames = Frames.load_frames(true, false, leader)
	var d := direction if sailing or chibi else (Vector2.DOWN if completed else Vector2.UP)
	if waiting_east:
		d = Vector2.LEFT
	elif canal.active and not sailing:
		d = host.facing[0] if canal.riding else canal.orientation
	texture = frames[(4 if d.x else (2 if d.y < 0 else 0)) + (int(host.elapsed * 5.) & 1)]
	flip_h = d.x > 0
	place_ship(self, host, point, tilted, origin, scale_factor)
	show()


static func in_view(point: Vector2, camera: Vector2) -> bool:
	return absf(point.x - camera.x) <= 640. and absf(point.y - camera.y) <= 400.


static func place_ship(ship: Sprite2D, host, point: Vector2, tilted: bool, origin: Vector2, ratio: float):
	ship.z_index = 10 + roundi(point.y / 4.)
	if tilted:
		var foot := point / 16. + Vector2(0, WATERLINE)
		ship.position = host.paper.project(foot)
		ship.scale = Vector2.ONE * host.paper.ratio(foot) / 16.
	else:
		ship.position = origin + (point + Vector2(0, 8)) * ratio
		ship.scale = Vector2.ONE * ratio
