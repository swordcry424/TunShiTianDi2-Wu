extends RefCounted
## 景帝陵。机关的触发点与地面装饰分别从卡带的行军代码和驻场表提取。
var data: Dictionary = preload("res://data/world/tomb.json").data.duplicate(true)
var turns: Dictionary = {}
var marks: Array[Sprite2D] = []
var _sheet: ImageTexture
const WALL := 0
const BOWL := 1
const TURN := 2
const ROCK_RISE := .54  # 与 terrain_hit.gdshaderinc 的岩面高度一致


func _init():
	for row in data.turns:
		turns[Vector2i(row[0], row[1])] = int(row[2])


# $9187..$921D。前两个点匹配完整坐标，八条横线只匹配所在分屏与行。
func next_floor(tile: Vector2i, bits: int) -> int:
	for row in data.plates:
		if tile == Vector2i(row[0], row[1]):
			return bits | 1
	for row in data.walls:
		if tile.x >> 4 == int(row[0]) and tile.y == int(row[1]):
			var bit := int(row[2])
			return bits | bit if bit > 0 else bits & ~(-bit)
	return bits


func wall_event(c, tile: Vector2i):
	var f: Dictionary = c.field.s.flags
	var before := int(f.get("tomb_floor", 0))
	var after := next_floor(tile, before)
	if before == after:
		return
	f.tomb_floor = after
	c.host.sfx.play(int(data.wall_sound))
	c.host.update_story_pages()


# $9122..$9186，$84C5..$84D0。按入射方向异或后强制行进一格。
# 在当前格结束时直接确定下一个目标，松键、连按和提前按确认都不能中断。
func redirect(host) -> bool:
	var tile := Vector2i(host.pos / 16)
	if not turns.has(tile):
		return false
	var d: int = host.DOOR_FACING.find(host.facing[0])
	if d < 0:
		return false
	host.front.pending_field_key = 0
	host.start_step(host.DOOR_FACING[d ^ turns[tile]])
	if host.pos == host.dest:
		return false
	# $F4FC 清 $84 的快走位。下一次普通起步恢复项目的行军速度。
	host.step_flags = 0
	return true


# 只给驻场表里点亮的灯座加光。$160 是一对壁灯，$161 是落地火盆，$162 只是转向格。
func append_lights(code: String, centers: PackedVector2Array) -> int:
	var wall_mask := 0
	for row in data.objects.get(code, []):
		var kind := int(row[2])
		if kind == TURN:
			continue
		if kind == WALL:
			wall_mask |= 1 << centers.size()
		centers.append(Vector2(row[0] * 16. + 8., row[1] * 16. + (8. if kind == WALL else 4.)))
	return wall_mask


func sheet_for() -> Texture2D:
	if _sheet == null:
		_sheet = ImageTexture.create_from_image(preload("res://assets/world/tomb.png"))
	return _sheet


# 盆口在原图第 4 行，壁灯在第 8 行。两种火焰的底沿分别在 CHR 第 10、12 行。
func flame_transform(paper, at: Vector2, kind: int) -> Transform2D:
	var foot := at + Vector2.DOWN * .5 if kind == BOWL else at
	var lift: float = 14. / 16. if kind == BOWL else ROCK_RISE * paper.stair_lift() + 4. / 16.
	return Transform2D(0., Vector2.ONE * paper.ratio(foot) / 16., 0., paper.project(foot, -lift))


func append_halos(paper, view: Rect2, points: PackedVector2Array):
	for row in data.objects.get(paper.key, []):
		var kind := int(row[2])
		if kind == TURN:
			continue
		var pose := flame_transform(paper, Vector2(row[0] + .5, row[1] + .5), kind)
		if not view.has_point(pose.origin):
			continue
		if kind == WALL:
			for offset in [-4, 4]:
				points.append(pose * Vector2(offset, 1))
		else:
			points.append(pose * Vector2(0, -2))


func display(host, code: String, stage: bool, origin: Vector2, scale_factor: float):
	var objects: Array = data.objects.get(code, [])
	var count := objects.size() if not host.overview and not host.layer_view else 0
	var sheet := sheet_for() if count > 0 else null
	while marks.size() < count:
		var sprite := Sprite2D.new()
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.hframes = 2
		sprite.vframes = 3
		host.add_world(sprite)
		marks.append(sprite)
	var frame := int(host.elapsed * 60.) >> 5 & 1
	for i in marks.size():
		var sprite := marks[i]
		sprite.visible = i < count
		if not sprite.visible:
			continue
		var row: Array = objects[i]
		var at := Vector2(row[0] + .5, row[1] + .5)
		var kind := int(row[2])
		sprite.texture = sheet
		sprite.frame = kind * 2 + frame
		if stage:
			var paper = host.paper
			if kind == TURN:
				# 原版图案的中心在 CHR 第 12 行，锚在地面交叉点，队伍从上面经过。
				var p: Vector2 = paper.project(at)
				var dx: Vector2 = (paper.project(at + Vector2.RIGHT) - p) / 16.
				var dy: Vector2 = (paper.project(at + Vector2.DOWN) - paper.project(at + Vector2.UP)) / 32.
				sprite.transform = Transform2D(dx, dy, p - dy * 4.)
				sprite.z_index = paper.order(at.y) - 2
			else:
				sprite.transform = flame_transform(paper, at, kind)
				sprite.z_index = paper.order(at.y + .5) + 3
		else:
			var offset := Vector2(0, 6 if kind == BOWL else 4)
			sprite.transform = Transform2D(
				0., Vector2.ONE * scale_factor, 0., (origin + (at * 16. - offset) * scale_factor).round()
			)
			sprite.z_index = (
				1 if kind == TURN else clampi(roundi(at.y * 16. - host.pos.y) * 3 + 108, 1, 220)
			)
