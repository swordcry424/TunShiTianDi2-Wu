extends RefCounted
## 巴关使用 ROM 的七帧调色板轮换。原图中每个火色对应一个亮度索引，
## 零值保留草地和地面散点。投影与火光都从同一帧取像素。
const HEIGHT := .49
const Field = preload("wildfire_frames.gd")
var field: Field
var lines: Array[ColorRect] = []
var runs: Array[Rect2i] = []
var count := 0
var current := -1


func build(stage: Node2D, _entry: Dictionary):
	for node in lines:
		node.free()
	lines.clear()
	current = -1
	field = stage.city.fire_frames
	count = field.count if field else 0
	if field:
		runs = field.runs
	else:
		runs = []
	for run in runs:
		var line := ColorRect.new()
		var mat: ShaderMaterial = stage.make_material(preload("wildfire.gdshader"), false)
		mat.set_shader_parameter("plan_grid", stage.terrain.get_texture())
		mat.set_shader_parameter("row", float(run.position.y))
		mat.set_shader_parameter("field", field.texture)
		if stage.walls.clip_walls:
			mat.set_shader_parameter("clear_run", _clear_run(stage.city, run))
		line.material = mat
		line.hide()
		stage.add_child(line)
		lines.append(line)
	bind_receiver(stage.backdrop.material)
	for actor in stage.actors:
		bind_receiver(actor.material)
	for wall in stage.walls.walls:
		bind_receiver(wall.material)


# 火场中间离岩壁很远。在原图上找出连续的无崖区域，视线两端都落在其中才能省去逐格求交。
func _clear_run(city, run: Rect2i) -> Vector3:
	var map: Image = city.floor_grid
	var left := maxi(0, run.position.x - 1)
	var right := mini(map.get_width(), run.end.x + 1)
	var bottom := mini(map.get_height(), run.position.y + 4)
	var best := Vector3.ZERO
	var start := left
	for x in range(left, right):
		for y in range(run.position.y, bottom):
			var tile := map.get_pixel(x, y)
			if tile.r8 in city.PASS_CLIFF_TILES or tile.b8 == 255:
				start = x + 1
				break
		if x + 1 - start > best.y - best.x:
			best = Vector3(start, x + 1, bottom)
	return best


func cast_offset(at: Vector2) -> Vector2:
	var daylight := Vector2(.079, -.025)
	if not count:
		return daylight
	var strength := field.source
	var center := Vector2i(at.floor())
	var total := .0
	var away := Vector2.ZERO
	for y in range(maxi(0, center.y - 2), mini(strength.get_height(), center.y + 3)):
		for x in range(maxi(0, center.x - 2), mini(strength.get_width(), center.x + 3)):
			var d := at - Vector2(x + .5, y + .5)
			var weight := strength.get_pixel(x, y).r * maxf(0., 1. - d.length_squared() / 6.25)
			total += weight
			away += d * weight
	return daylight / (1. + total) + (away * Vector2(.17, .105)).limit_length(.19)


func bind_receiver(mat: ShaderMaterial):
	mat.set_shader_parameter("fire_lit", count > 0)
	mat.set_shader_parameter("fire_field", field.texture if count else null)


func select(phase: int):
	if count and phase != current:
		current = phase
		field.select(phase)


func display(stage: Node2D, size: Vector2):
	if not count:
		return
	var rise: float = HEIGHT * stage.wall_height() / stage.WALL_RISE
	for i in lines.size():
		var line := lines[i]
		var run := runs[i]
		var a: Vector2 = stage.project(Vector2(run.position), -rise)
		var b: Vector2 = stage.project(Vector2(run.end))
		var c: Vector2 = stage.project(Vector2(run.end.x, run.position.y), -rise)
		var d: Vector2 = stage.project(Vector2(run.position.x, run.end.y))
		var bounds := Rect2(a, Vector2.ZERO).expand(b).expand(c).expand(d).grow(1.)
		line.visible = stage.light and bounds.intersects(Rect2(Vector2.ZERO, size))
		if not line.visible:
			continue
		line.position = bounds.position
		line.size = bounds.size
		line.z_index = stage.order(run.end.y) - 3
		var mat: ShaderMaterial = line.material
		stage.set_projection(mat)
		mat.set_shader_parameter("rise", rise)
		mat.set_shader_parameter("cliff_rise", stage.wall_height())
		mat.set_shader_parameter("party", stage.spots)
		mat.set_shader_parameter("walking", not stage.fly)
