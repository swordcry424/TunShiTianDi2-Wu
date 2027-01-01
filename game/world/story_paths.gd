extends RefCounted
## $ED12 按相对屏幕的坐标判断终点。目标位置是八位数，允许从 $00
## 向左继续到 $F0。$EDD0 在各段之间不重置角色位置。
static var book: Dictionary = preload("res://data/story/story_paths.json").data
const LETTERS := "UDLR"
const FACES := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]


static func read(expr, input: Dictionary) -> int:
	if expr is String:
		return int(input[expr])
	if not expr is Array:
		return int(expr)
	var a := read(expr[1], input)
	if expr[0] == "if":
		return read(expr[2 if a else 3], input)
	var b := read(expr[2], input)
	match expr[0]:
		"=":
			return int(a == b)
		">=":
			return int(a >= b)
		"+":
			return (a + b) & 255
		"-":
			return (a - b) & 255
		"*":
			return (a * b) & 255
		"|":
			return a | b
	push_error("未知的移动条件 " + str(expr))
	return 0


static func segments(
	calls, screen: Vector2i, hero := Vector2i.ZERO, face := 0, slot := 3, base_y := 107
) -> Array:
	var input := {"x": hero.x & 15, "y": posmod(hero.y, 15), "face": face, "slot": slot}
	var plan := []
	for site in calls if calls is Array else [calls]:
		for seg in book["%x" % int(site)]:
			var command := read(seg[0], input)
			var target := read(seg[1], input)
			var dir := command & 3
			var speed := 1 if command & 128 else 2
			var sign_dir := 1 if dir & 1 else -1
			var start := screen.x if dir >= 2 else screen.y
			var distance := ((target - start) * sign_dir) & 255
			if distance == 0 or distance % 16 != 0:
				# $EDC5/$FBF4 走完一格才检查。起点已等于目标，或 $F0 等目标
				# 不在这一行的十六像素网格上时，走到原机裁剪区之外为止。
				var delta := start - (128 if dir >= 2 else base_y)
				distance = maxi(16, 160 - sign_dir * delta)
			var count := distance / 16
			screen += FACES[dir] * distance
			screen = Vector2i(screen.x & 255, screen.y & 255)
			plan.append([dir, speed, count, screen.x, screen.y, target])
	return plan


static func steps(plan: Array) -> String:
	var path := ""
	for leg in plan:
		path += LETTERS[leg[0]].repeat(leg[2])
	return path


static func relative(
	calls, offset: Vector2i, world := false, hero := Vector2i.ZERO, face := 0, slot := 3
) -> String:
	var base_y := 111 if world else 107
	var screen := Vector2i(128, base_y) + offset * 16
	return steps(segments(calls, Vector2i(screen.x & 255, screen.y & 255), hero, face, slot, base_y))


# $ECF1 / $FCBE 读取原始出场页的低位，横向每页 16 格，纵向每页
# 15 格。连续行动沿用原先的屏幕坐标，不再重复做分屏换算。
static func entry(delta: Vector2i, world: bool) -> Vector2i:
	return Vector2i((128 + delta.x * 16) & 255, (posmod(delta.y + 7, 15) * 16 - (1 if world else 5)) & 255)


static func actor_plan(host, actor, command, entering: bool) -> Array:
	var map: Dictionary = host.maps[host.index]
	var world := int(map.source) == 0
	var base_y := 111 if world else 107
	var leader := Vector2i(host.pos / 16) + Vector2i(map.origin[0], map.origin[1])
	var face: int = host.DOOR_FACING.find(host.facing[0])
	var delta := Vector2i((actor.at - host.pos) / 16)
	var point := Vector2i((128 + delta.x * 16) & 255, (base_y + delta.y * 16) & 255)
	if entering:
		# $ECF1 前的坐标写入优先于人物表。杨怀在汉中迎军和涪水伏击共用
		# 一个形象，不能拿他下一场伏击的起点来计算本次移动。
		var start_at := Vector2i(actor.data.x, actor.data.y)
		if command is int and direct.spawn.has("%x" % command):
			start_at = spawn_point(command)
		point = entry(start_at - leader, world)
	var slot := 3
	if command is Dictionary:
		slot = int(command.get("slot", 3))
		if command.has("at"):
			point = command.at
		if command.has("face"):
			face = int(command.face)
		command = command.callsite
	return segments(command, point, leader, face, slot, base_y)


# 另有一批演出直接改 $0540/$0550，并不调用上面的行走例程。
# legs 单项为原卡槽、延时、方向、每帧像素、格数。gait 另记 INC $05A0 的次数。
static var direct: Dictionary = preload("res://data/story/story_loops.json").data


static func spawn_point(site: int) -> Vector2i:
	var row: Array = direct.spawn["%x" % site]
	return Vector2i(row[1], row[2])


static func world_spawn(site: int) -> Vector2i:
	return spawn_point(site) - Vector2i(0, 1020)  # 大地图从第 68 屏开始，每屏高 15 格。


static func loop_at(site: int) -> Dictionary:
	return direct.loops["%x" % site]


static func pan(site: int) -> Array:
	return direct.pans["%x" % site]


static func tiles(site: int) -> int:
	return int(pan(site)[0])


static func duration(site: int) -> int:
	return int(pan(site)[1]) * tiles(site)


static func orders(site: int, actors: Dictionary, outside := [], delay_frames := 0) -> Array:
	var source := loop_at(site)
	var moves := []
	for leg in source.legs:
		var slot := int(leg[0])
		if not actors.has(slot):
			continue
		var actor_id: int = actors[slot]
		var steps_str := LETTERS[int(leg[2])].repeat(int(leg[4]))
		moves.append(
			[
				actor_id,
				steps_str,
				slot in outside,
				delay_frames + int(leg[1]),
				int(leg[3]),
				int(source.gait.get(str(slot), 0))
			]
		)
	return moves
