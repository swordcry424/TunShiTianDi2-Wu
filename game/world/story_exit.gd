extends RefCounted
## 只给确实要离场的剧情人物计算路线。队伍和门表不参与移动，抵达门外也不切换地图。
const DELTA := {"D": Vector2i.DOWN, "U": Vector2i.UP, "R": Vector2i.RIGHT, "L": Vector2i.LEFT}
const OPPOSITE := {"D": "U", "U": "D", "L": "R", "R": "L"}


static func _route(host, actor, origin: Vector2i, gate: Vector2i, allow_tail: bool, heading := "") -> String:
	if origin == gate and not heading:
		return ""
	# 军议时队伍已隐藏，原地只是镜头中心，不能挡住进殿和下阶的路。
	var blocked := {}
	if host.walk_count > 0:
		blocked[Vector2i(host.pos / 16.)] = true
	if not allow_tail:
		for i in range(1, host.spots.size()):
			if host.party_member_visible(i):
				blocked[Vector2i(host.spots[i] / 16.)] = true
	for other in host.people.active:
		if other != actor and not other.exiting and not other.offstage:
			blocked[Vector2i(other.cell / 16.)] = true
			blocked[Vector2i(other.goal / 16.)] = true
	var queue: Array[Vector2i] = [origin]
	var previous := {origin: ""}
	var index := 0
	var order := DELTA.keys()
	if heading:
		order.erase(heading)
		order.push_front(heading)
		order.erase(OPPOSITE[heading])
		order.append(OPPOSITE[heading])
	var bottom: int = host.grid.get_height() - 1
	while index < queue.size() and index < 2048:
		var here := queue[index]
		index += 1
		for step in order:
			var next: Vector2i = here + DELTA[step]
			if previous.has(next) or blocked.has(next):
				continue
			var valid: bool = host.valid(Vector2(next) * 16. + Vector2(8, 8))
			var door: bool = host.interior_view and next.y == bottom and step == "D"
			if (not heading and next == gate) or (heading and valid and (door or outside(host, next))):
				var path: String = step
				while here != origin:
					var letter: String = previous[here]
					path = letter + path
					here -= DELTA[letter]
				return path + ("DD" if heading and door else "")
			if valid:
				previous[next] = step
				queue.append(next)
	return ""


## 原脚本以 FC 画幅为准。走完最后一格后若仍在镜头内，再沿通路走到画幅外。
static func extend(host, actor, steps: String) -> String:
	if steps.is_empty():
		return steps
	var at := Vector2i(actor.cell / 16.)
	for letter in steps:
		at += DELTA[letter]
	if outside(host, at):
		return steps
	var last := steps.right(1)
	var bottom: int = host.grid.get_height() - 1
	if last == "D" and at.y >= bottom:
		return steps + "D".repeat(maxi(0, bottom + 2 - at.y))
	var more := _route(host, actor, at, at, false, last)
	if more.is_empty():
		more = _route(host, actor, at, at, true, last)
	if more.is_empty():
		push_warning("剧情人物没有找到可见区域外的通路：%s %s" % [actor.id, at])
	return steps + more


# 计算与当前绘制相同的脚点，留出完整头身、描边及投影，不能只检查中心点。
static func outside(host, cell: Vector2i) -> bool:
	var size: Vector2 = host.get_viewport_rect().size
	var foot: Vector2 = host.actor_foot(Vector2(cell) * 16. + Vector2(8, 8))
	var view: Vector2
	var scale: float
	if host.use_perspective() and host.layer_view == 0 and not host.overview and host.paper.zoom > 0.:
		view = host.paper.project(foot / 16.)
		scale = host.paper.ratio(foot / 16.)
	else:
		var rel: Vector2 = foot - host.pos
		var lens: Vector4 = host.lens
		var factor := 1. / maxf(.22, 1. - lens.z * rel.y * host.zoom / size.y)
		view = host.map_anchor(size) + rel * Vector2(lens.x, lens.y) * host.zoom * factor
		scale = host.zoom * factor * 16. * (1. + .2 * lens.z)
	return not Rect2(Vector2.ZERO, size).grow(scale * 1.5).has_point(view)


## 只走到村内等候格，不向屏幕外延伸。优先绕过随队武将。
static func to_cell(host, actor, target: Vector2i) -> String:
	var start := Vector2i(actor.cell / 16.)
	var steps := _route(host, actor, start, target, false)
	if steps.is_empty() and start != target:
		steps = _route(host, actor, start, target, true)
	return steps


static func plan(host, actor, gate: Vector2i, direction: String, entering := false) -> String:
	var start := Vector2i(actor.cell / 16.)
	var steps := to_cell(host, actor, gate)
	if start != gate and steps.is_empty():
		# 门口恰好被队首挡住，沿相邻的通道接近门槛。
		var near: Vector2i = gate - DELTA[direction]
		steps = _route(host, actor, start, near, true)
		if not steps.is_empty() or start == near:
			steps += direction
		else:
			push_warning("剧情人物找不到出口：%s %s → %s" % [actor.id, start, gate])
			return ""
	# 大殿出口可能离镜头还有十几格。人物已经完全走出画面时不用空等。
	var cell := start
	for i in steps.length():
		cell += DELTA[steps[i]]
		if host.interior_view and host.grid.get_height() > 15 and outside(host, cell):
			steps = steps.left(i + 1)
			gate = cell
			break
	var end := gate
	# 小地图越过边界后仍要走出镜头。宽屏能看到更远，若原方向碰到障碍再绕行。
	for i in 64:
		if outside(host, end):
			break
		if host.interior_view and not host.in_bounds(Vector2(end - DELTA[direction]) * 16. + Vector2(8, 8)):
			break
		var next: Vector2i = end + DELTA[direction]
		var point := Vector2(next) * 16. + Vector2(8, 8)
		if not host.interior_view and host.in_bounds(point) and not host.valid(point):
			var detour := _route(host, actor, end, end, false, direction)
			if detour.is_empty():
				detour = _route(host, actor, end, end, true, direction)
			steps += detour
			break
		end = next
		steps += direction
	if not entering:
		return steps
	var reverse := ""
	for letter in steps:
		reverse = OPPOSITE[letter] + reverse
	return reverse
