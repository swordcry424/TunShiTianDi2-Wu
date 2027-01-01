extends RefCounted
## 横墙和纵墙使用同一张原图格网和同一个高度。按墙脚行分段只为和人物排序。
const MobileSurface = preload("res://game/rendering/mobile_surface.gd")
var walls: Array[CanvasItem] = []
var feet: Array[int] = []
var clip_walls := MobileSurface.enabled()
var blocks: Array[Rect2] = []
var block_feet: Array[float] = []


# 手机保留屏幕分辨率。只提交确实能投到墙上的区域，空的街道不必逐像素追踪整张墙网。
class WallStrip:
	extends Node2D
	var runs: Array[Vector3i] = []
	var flat_runs: Array[Vector3i] = []
	var bands: Array[Rect2] = []
	var faces: ArrayMesh

	func collect(plan: Image, top: int, bottom: int):
		_collect_rows(plan, maxi(1, top), bottom, runs, false)
		_collect_rows(
			plan, maxi(0, top - 1), bottom if bottom == plan.get_height() else bottom - 1, flat_runs, true
		)

	func _collect_rows(plan: Image, top: int, bottom: int, spans: Array[Vector3i], flat: bool):
		for y in range(top, bottom):
			var start := -1
			for x in plan.get_width() + 1:
				var filled := false
				if x < plan.get_width():
					filled = plan.get_pixel(x, y).b8 > 0 if flat else plan.get_pixel(x, y - 1).r8 > 0
				if filled:
					if start < 0:
						start = x
				elif start >= 0:
					spans.append(Vector3i(start, x, y))
					start = -1

	func project(stage, screen: Vector2, rise: float, visible_blocks: Array[Rect2], ends: Array[float]):
		bands.clear()
		var start := visible_blocks.size()
		# 同一屏幕行的区间须合并；转角不能被半透明绘制两次。
		# 楼阁沿窄带提交，让梁柱周围的空白不必逐像素做两层求交。
		var pitch := maxf(6., roundf(stage.zoom * .125))
		var strips := {}
		for tile: Vector3i in runs if rise > 0. else flat_runs:
			var a: float = tile.z - stage.eye.y
			var b := a + 1.
			var near_scale: float = stage.zoom / maxf(.22, 1. - stage.k * a)
			var far_scale: float = stage.zoom / maxf(.22, 1. - stage.k * b)
			var top: float = stage.pivot.y + (a * stage.squash - rise) * near_scale
			var bottom: float = stage.pivot.y + b * stage.squash * far_scale
			if top > screen.y + 2. or bottom < -2.:
				continue
			var base_a: float = stage.pivot.x + (stage.angle * a - stage.eye.x) * near_scale
			var base_b: float = stage.pivot.x + (stage.angle * b - stage.eye.x) * far_scale
			var left := floorf(minf(base_a + tile.x * near_scale, base_b + tile.x * far_scale)) - 2.
			var right := ceilf(maxf(base_a + tile.y * near_scale, base_b + tile.y * far_scale)) + 2.
			if left >= screen.x or right <= 0.:
				continue
			var rect := Rect2(left, top - 2., right - left, bottom - top + 4.).intersection(
				Rect2(Vector2.ZERO, screen)
			)
			visible_blocks.append(rect)
			ends.append(b + stage.eye.y)
			if faces:
				continue
			for row in range(floori(rect.position.y / pitch), ceili(rect.end.y / pitch)):
				if not strips.has(row):
					strips[row] = []
				strips[row].append(Vector2(rect.position.x, rect.end.x))
		if faces:
			visible = visible_blocks.size() > start
			return
		for row: int in strips:
			var spans: Array = strips[row]
			spans.sort()
			var span: Vector2 = spans[0]
			for j in range(1, spans.size()):
				var next: Vector2 = spans[j]
				if next.x <= span.y:
					span.y = maxf(span.y, next.y)
				else:
					bands.append(Rect2(span.x, row * pitch, span.y - span.x, pitch))
					span = next
			bands.append(Rect2(span.x, row * pitch, span.y - span.x, pitch))
		visible = not bands.is_empty()
		queue_redraw()

	func _draw():
		if faces:
			draw_mesh(faces, null)
			return
		for rect in bands:
			draw_rect(rect, Color.WHITE)


var height: int
var dais_span := Vector2.ZERO
var tent := false
var town_wall := false
var plan_tex: ImageTexture
var cap_stride := Vector2i.ZERO
var upper_wall := Vector4.ZERO


func bind_plan(mat: ShaderMaterial):
	mat.set_shader_parameter("plan", plan_tex)
	mat.set_shader_parameter("cap_stride", cap_stride)
	mat.set_shader_parameter("town_wall", town_wall)
	mat.set_shader_parameter("tent", tent)
	mat.set_shader_parameter("upper_wall", upper_wall)


# 根据素材库区分砖墙、室内隔墙和关隘墙。同一编号在不同库中含义不同。
# R 墙顶，G 墙脚所在行的正面，B 原俯视图，A 同组的侧面砖。
static func wall_plan(grid: Image, bank: int) -> Image:
	var caps: Array
	var faces: Array
	var side: int
	match bank:
		1, 13:
			caps = [2, 3, 4, 5, 6, 7, 0x97]
			faces = [0x0b, 0x0c, 0x0d, 0x0f]
			side = 0x0b
		2, 3, 10:
			caps = [2, 3]
			faces = [4, 5, 6]
			if bank == 2:
				faces.append_array([7, 0x27, 0x29, 0xd8, 0xd9])
			if bank == 10:
				faces.append(0x2f)
			if bank == 3:
				faces.append_array([0x44, 0x45, 0x4c, 0x4d, 0x53, 0x54, 0x5b, 0x5c])
			side = 4
		14:
			# 邪马台民房的外圈是 B0，营帐使用另一套布面图块。
			caps = [0xb0]
			faces = [0xb8, 0xb9, 0xba, 0xbb]
			side = 0xba
			# 帐门、布顶与两侧帐壁也按同一标高接合，保留实际开口。
			for x in grid.get_width():
				if grid.get_pixel(x, 1).r8 == 0x7b:
					caps = [0x7b, 0x7c, 0x7d, 0x76, 0x77, 0x93, 0x9b, 0xa0, 0xa1]
					faces = []
					side = 0x76
					break
				if grid.get_pixel(x, 0).r8 == 0xb1:
					caps = [0xb1]
					faces = [0xa8, 0xa9, 0xaa, 0xab]
					side = 0xa9
					break
		6:
			# 分区内的 02 也可能是营墙压顶。只有下接 A8/A9 的图才有这套砖墙。
			var masonry := false
			for y in range(1, grid.get_height()):
				for x in grid.get_width():
					if grid.get_pixel(x, y).r8 in [0xa8, 0xa9] and grid.get_pixel(x, y - 1).r8 == 2:
						masonry = true
						break
				if masonry:
					break
			if not masonry:
				return null
			caps = [2]
			faces = [0xa8, 0xa9]
			side = 0xa9
		8, 11:
			caps = [0x82]
			faces = [0x83, 0x84]
			side = 0x83
			if bank == 11:
				# 巴关的门顶 46 与 E1 同图，门洞 E4 和火场 EC 两种事件格共用墙脚。
				caps.append_array([0xe0, 0xe1, 0x46])
				faces.append_array([0xe8, 0xe9, 0xe4, 0xec])
		_:
			return null
	# 仓库和部分民居用浅土墙代替砖墙。同图集的地面不能按颜色判为墙。
	if bank == 10:
		for x in grid.get_width():
			if grid.get_pixel(x, 0).r8 in [0x30, 0x31, 0x39]:
				caps = [0x30, 0x31, 0x39]
				faces = [0x2f, 0x36, 0x37, 0x3a, 0x3c, 0x3d, 0x3e, 0x3f]
				side = 0x3a
				break
	var plan := Image.create_empty(grid.get_width(), grid.get_height(), false, Image.FORMAT_RGBA8)
	for x in grid.get_width():
		var prior_cap := false
		for y in grid.get_height():
			var id := grid.get_pixel(x, y).r8
			var cap := caps.has(id) and y + 1 < grid.get_height()
			var face := prior_cap and faces.has(id)
			var raw := id if cap or face else 0
			var flank := 0xe9 if bank == 11 and raw in [0xe0, 0xe1, 0x46, 0xe8, 0xe9, 0xe4, 0xec] else side
			plan.set_pixel(x, y, Color8(id if cap else 0, id if face else flank, raw, flank))
			prior_cap = cap
	return plan


func build(root: Node2D, area: RefCounted):
	var src: Image = area.wall_plan
	if src == null:
		return
	if area.loft != Vector4.ZERO:
		# 上层墙只包住木楼板。右侧隔间、前厅和门口仍为一层。
		var loft: Vector4 = area.loft
		upper_wall = Vector4(
			loft.x - 1., loft.y + 1., loft.w + .25, root.WALL_RISE / (root.LOFT_RISE + root.WALL_RISE)
		)
	build_plan(root, src, area.atlas, area.bank in [1, 13])
	if area.indoor:
		for entry in area.pieces:
			if entry.kind == "throne":
				dais_span = Vector2(entry.at.x - 4.5, entry.at.x + 4.5)


# 土墙的 3A/3B 和 3C/3D 是一幅上下两格的墙面。后墙保持原有进深，
# 隔断与入口向前延伸至砖脚。渲染、遮挡和地面阴影共用处理后的墙脚。
static func prepare_loft(plan: Image, grid: Image):
	for y in range(2, grid.get_height()):
		for x in grid.get_width():
			var end := grid.get_pixel(x, y).r8
			if end not in [0x3b, 0x3d]:
				continue
			var top := plan.get_pixel(x, y - 2)
			var body := plan.get_pixel(x, y - 1)
			if top.r8 == 0 or body.g8 != end - 1:
				continue
			if y == 2:
				plan.set_pixel(x, y, Color8(0, body.a8, end, body.a8))
				continue
			if plan.get_pixel(x, y - 3).r8 == 0:
				plan.set_pixel(x, y - 2, Color8(0, top.g8, top.b8, top.a8))
			plan.set_pixel(x, y - 1, Color8(top.r8, body.g8, body.b8, body.a8))
			plan.set_pixel(x, y, Color8(0, body.g8, end, body.a8))


# 对应 wall_trace.cap。手机在切图时展开原图中城墙的半格、帐篷的四分之一格，
# 以免每一条视线都要反复查询左右邻格。G、B、A 仍是同一格原始正面、俯视图及侧面编号。
func _projected_plan(src: Image) -> Image:
	cap_stride = Vector2i(2, 4) if tent else Vector2i(1, 2 if town_wall else 1)
	var bounds := src.get_size()
	var cells := Image.create_empty(
		bounds.x * cap_stride.x, bounds.y * cap_stride.y, false, Image.FORMAT_RGBA8
	)
	for y in bounds.y:
		for x in bounds.x:
			var face := src.get_pixel(x, y)
			var lid := src.get_pixel(x, y - 1).r8 if y > 0 else 0
			var at := Vector2i(x, y) * cap_stride
			face.r8 = lid
			if town_wall:
				cells.set_pixelv(at + Vector2i.DOWN, face)
				if lid != 0:
					var prior := src.get_pixel(x, y - 2).r8 if y > 1 else 0
					if prior == 6:
						face.r8 = 6
					elif lid != 6:
						face.r8 = 0
					elif prior == 0:
						for side in [x - 1, x + 1]:
							if side >= 0 and side < bounds.x and src.get_pixel(side, y - 1).r8 not in [0, 6]:
								face.r8 = 0
				cells.set_pixelv(at, face)
			elif tent:
				face.r8 = 0
				cells.set_pixelv(at, face)
				if lid == 0:
					continue
				for dx in 2:
					if lid in ([118, 123, 160] if dx == 0 else [119, 125, 161]):
						continue
					face.r8 = lid
					for strip in 4:
						if lid in [118, 119] or strip == (3 if y == 2 else 0):
							cells.set_pixelv(at + Vector2i(dx, strip), face)
			else:
				cells.set_pixelv(at, face)
	return cells


func build_plan(root: Node2D, src: Image, atlas: Image, town := false):
	tent = src.get_pixel(0, 0).a8 == 0x76
	town_wall = town
	var plan := _projected_plan(src) if clip_walls else src
	plan_tex = ImageTexture.create_from_image(plan)
	# 侧墙接近平行于视线时，一个屏幕像素能覆盖多块砖。只给墙面用的副本建缩小层。
	var wall_art := atlas
	if clip_walls and not atlas.has_mipmaps():
		wall_art = atlas.duplicate()
		wall_art.generate_mipmaps()
	var art := ImageTexture.create_from_image(wall_art)
	height = src.get_height()
	for y in height - 1:
		for x in src.get_width():
			if src.get_pixel(x, y).r8 > 0 and src.get_pixel(x, y + 1).r8 == 0:
				feet.append(y + 2)
				break
	for i in feet.size():
		var foot := feet[i]
		var wall: CanvasItem
		var shader := preload("walls.gdshader")
		if clip_walls:
			var strip := WallStrip.new()
			var top := foot - 1 if i > 0 else 0
			var bottom := feet[i + 1] - 1 if i + 1 < feet.size() else height
			strip.collect(src, top, bottom)
			# 二层楼板需要分两段求交。普通墙只画原图的外表面，人物遮挡仍查同一张墙图。
			if upper_wall.w == 0.:
				strip.faces = preload("wall_faces.gd").new().build(plan, cap_stride, top, bottom)
				if strip.faces:
					shader = preload("phone_walls.gdshader")
			elif root.city.indoor and cap_stride == Vector2i.ONE:
				shader = MobileSurface.LOFT
			wall = strip
		else:
			wall = ColorRect.new()
		var mat: ShaderMaterial = root.make_material(shader)
		bind_plan(mat)
		mat.set_shader_parameter("masonry", art)
		wall.material = mat
		wall.z_index = root.order(foot) - 1
		wall.hide()
		root.add_child(wall)
		walls.append(wall)


func hide():
	for wall in walls:
		wall.hide()


func intersects(area: Rect2, foot_y := -INF) -> bool:
	for i in blocks.size():
		if block_feet[i] > foot_y and blocks[i].intersects(area):
			return true
	return false


func display(scene: Node2D, size: Vector2):
	blocks.clear()
	block_feet.clear()
	var rise: float = scene.wall_height()
	var offset := 1 if rise > 0. else 2
	for i in walls.size():
		var wall = walls[i]
		var end := feet[i + 1] - offset if i + 1 < feet.size() else height
		var rows := Vector2(feet[i] - offset if i > 0 else 0, end)
		var a: float = rows.x - scene.eye.y
		var b: float = rows.y - scene.eye.y
		var wall_top: float = (
			scene.pivot.y + scene.zoom * (a * scene.squash - rise) / maxf(.22, 1. - scene.k * a)
		)
		var wall_bottom: float = scene.pivot.y + scene.zoom * b * scene.squash / maxf(.22, 1. - scene.k * b)
		var top := maxf(0., floorf(wall_top) - 1.)
		var bottom := minf(size.y, ceilf(wall_bottom) + 1.)
		wall.visible = bottom > top
		if not wall.visible:
			continue
		wall.z_index = scene.order(feet[i]) - 1
		if clip_walls:
			wall.project(scene, size, rise, blocks, block_feet)
			if not wall.visible:
				continue
		else:
			wall.position = Vector2(0., top)
			wall.size = Vector2(size.x, bottom - top)
		var mat: ShaderMaterial = wall.material
		scene.set_projection(mat)
		mat.set_shader_parameter("rise", rise)
		mat.set_shader_parameter("rows", rows)
		var loft: Vector4 = scene.city.loft
		mat.set_shader_parameter("platform", scene.dais_height() if dais_span.y > 0. or loft.y > 0. else 0.)
		mat.set_shader_parameter("dais_span", dais_span)
		mat.set_shader_parameter("behind", scene.actors[0].visible and wall.z_index > scene.actors[0].z_index)
		mat.set_shader_parameter("hero_xy", scene.actors[0].position)
