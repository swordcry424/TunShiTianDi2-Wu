class_name MapAir
extends MultiMeshInstance2D
## 世界坐标使用原图像素。只在切图时选择天气和发射点，运动不占用游戏随机数。

# 前七项同时用于 drift.gdshader。
enum Effect {
	CLEAR, SNOW, DUST, CITY, COAST, EMBERS, CAVERN, FIELD, RIDGE, VILLAGE, PASS, CAMP, TOMB, FOREST, ASH
}
enum Site { CANOPY, BLOSSOM, LANTERN, BRAZIER, WALL_LAMP, TENT }
const Mountains = preload("mountains.gd")
const PERIOD := Vector2(1024, 768)
const MAX_SITES := 48
const PATH_SECTIONS := ["P49-18", "P61-10", "P65-5"]
const FOREST_SECTIONS := ["P32-9", "P61-3"]
const GATES := ["1B", "30", "31", "R56-12", "2E", "9D", "84", "85", "9C", "P61-28"]
const COASTS := ["27", "5E", "P25-16"]
# 每 96000 平方原图像素的投放量。风中碎屑和水面反光独立取位。
const DENSITY := {
	Effect.FIELD: 16,
	Effect.CITY: 7,
	Effect.VILLAGE: 6,
	Effect.RIDGE: 13,
	Effect.CAVERN: 12,
	Effect.TOMB: 10,
	Effect.PASS: 16,
	Effect.CAMP: 12,
	Effect.FOREST: 28,
	Effect.COAST: 10,
	Effect.ASH: 22,
}
const WATER_DENSITY := {
	Effect.CITY: 18,
	Effect.VILLAGE: 18,
	Effect.COAST: 34,
	Effect.FOREST: 19,
	Effect.PASS: 18,
	Effect.CAVERN: 14,
}
const WEATHER_COUNTS := [0, 0, 14, 8, 11, 26, 12]

# 12 片环境物在烘焙时按原图色层提取，保留轮廓和相对位置。
const CELL := Vector2i(10, 6)

var _weather := ShaderMaterial.new()
var _local := ShaderMaterial.new()
var shader_mat := _weather
var effect := Effect.CLEAR
var _ambient_count := 0
var _layout_id := 0
var _size := Vector2.ZERO
var _zoom := 0.
var _eye := Vector2.INF
var _pivot := Vector2.INF
var _lens := Vector3.INF
var _time := INF
var _evening := -1.


static func fragments() -> Texture2D:
	return preload("res://assets/world/air.png")


func _ready():
	texture = fragments()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_weather.shader = preload("drift.gdshader")
	_local.shader = preload("field_drift.gdshader")
	for mat: ShaderMaterial in [_weather, _local]:
		mat.set_shader_parameter("period", PERIOD)
	material = shader_mat
	multimesh = MultiMesh.new()
	multimesh.mesh = QuadMesh.new()


func _style(e: Dictionary) -> Effect:
	var code: String = e.code
	var kind := int(e.kind)
	if code == "32":
		return Effect.EMBERS
	if code in COASTS:
		return Effect.COAST
	if code == "67":
		return Effect.DUST
	if kind == 1:
		return Effect.CITY
	if kind in [4, 8]:
		return Effect.TOMB if e.bank == 19 else Effect.CAVERN
	if kind == 0:
		return Effect.FIELD
	if code in Mountains.PATHS or code in PATH_SECTIONS:
		return Effect.RIDGE
	if code in ["0C", "57", "63"]:
		return Effect.COAST
	if code == "4F":
		return Effect.ASH
	if code in GATES:
		return Effect.PASS
	if kind == 5 or code in FOREST_SECTIONS:
		return Effect.FOREST
	# R103-14 虽在村落图表中，实际使用 81 大营图集。
	if e.bank == 6 or code == "R103-14":
		return Effect.CAMP
	if kind == 6 or code == "28":
		return Effect.VILLAGE
	return Effect.CLEAR


func local_style() -> bool:
	return shader_mat == _local


static func _instances(density: int) -> int:
	return roundi(density * PERIOD.x * PERIOD.y / 96000.)


func select_map(e: Dictionary, grid: Texture2D, fires: PackedVector2Array, wall_mask := 0):
	effect = _style(e)
	var local := DENSITY.has(effect)
	var next := _local if local else _weather
	if next != shader_mat:
		material = next
		shader_mat = next
		_size = Vector2.ZERO
		_eye = Vector2.INF
		_pivot = Vector2.INF
		_lens = Vector3.INF
		_time = INF
	shader_mat.set_shader_parameter("kind", effect)
	_layout_id = 0
	if not local:
		_local.set_shader_parameter("grid", null)
		_set_count(_instances(WEATHER_COUNTS[effect]))
		return
	var free := _instances(DENSITY[effect])
	_ambient_count = free + _instances(WATER_DENSITY.get(effect, 0))
	_local.set_shader_parameter("grid", grid)
	_local.set_shader_parameter("map_kind", int(e.kind))
	_local.set_shader_parameter("bank", int(e.bank))
	_local.set_shader_parameter("cliff_map", e.code in Mountains.PATHS)
	_local.set_shader_parameter("water_start", free)
	_local.set_shader_parameter("ambient_count", _ambient_count)
	var sites := PackedVector4Array()
	if effect in [Effect.CAVERN, Effect.TOMB]:
		for i in fires.size():
			var at := fires[i]
			# 景帝陵一格有两盏壁灯。机关格没有灯位，不附加热气。
			if wall_mask & (1 << i):
				for dx in [-4., 4.]:
					sites.append(Vector4(at.x + dx, at.y, 0., Site.WALL_LAMP))
			else:
				sites.append(Vector4(at.x, at.y, 0., Site.BRAZIER))
	_bind_sites(sites)


func _bind_sites(sites: PackedVector4Array, lamps := PackedVector2Array()):
	# 给街灯留位，其余按空间顺序均匀抽样，避免密林只覆盖北边几排树冠。
	var limit := maxi(0, MAX_SITES - lamps.size())
	if sites.size() > limit:
		for i in limit:
			sites[i] = sites[int((i + .5) * sites.size() / limit)]
		sites.resize(limit)
	for lamp: Vector2 in lamps:
		sites.append(Vector4(lamp.x * 16., lamp.y * 16., 0., Site.LANTERN))
	var count := mini(sites.size(), MAX_SITES)
	var per_site := 1 if effect in [Effect.CAVERN, Effect.TOMB] else 2
	_set_count(_ambient_count + count * per_site)
	_local.set_shader_parameter("site_count", count)
	sites.resize(MAX_SITES)
	_local.set_shader_parameter("sites", sites)


# 树冠可能是一整行拼在一起的。按该行的实际长度取点，花树也只在自己的枝下落瓣。
func bind_layout(layout: RefCounted):
	if not local_style() or effect not in [Effect.CITY, Effect.VILLAGE, Effect.CAMP]:
		return
	if _layout_id == layout.get_instance_id():
		return
	_layout_id = layout.get_instance_id()
	var sites := PackedVector4Array()
	for piece: Dictionary in layout.pieces:
		var foot: Vector2 = piece.at * 16.
		var span: Vector2 = piece.size * 16.
		if effect == Effect.CAMP:
			if piece.kind == "tent":
				sites.append(Vector4(foot.x, foot.y, span.x, Site.TENT))
			continue
		if piece.kind != "tree":
			continue
		var segments := maxi(1, ceili(span.x / 40.))
		var width := span.x / segments
		for i in segments:
			var x := foot.x - span.x * .5 + (i + .5) * width
			var tile := Vector2i(floori(x / 16.), floori(piece.at.y - .75))
			var flower: bool = layout.bank == 15
			if layout.bank == 7 and layout.inside(tile):
				flower = layout.crown_source(layout.grid.get_pixelv(tile).r8) == 0xba
			var source := Site.BLOSSOM if flower else Site.CANOPY
			sites.append(Vector4(x, foot.y - span.y * .62, width, source))
	_bind_sites(sites, PackedVector2Array(layout.lamps) if effect == Effect.CITY else PackedVector2Array())


func set_evening(value: float) -> void:
	if _evening != value:
		_evening = value
		_local.set_shader_parameter("evening", value)


func _set_count(count: int):
	if count > multimesh.instance_count:
		multimesh.instance_count = count
		for i in count:
			multimesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
	multimesh.visible_instance_count = count


func update_view(
	size: Vector2,
	zoom: float,
	focus: Vector2,
	seconds: float,
	enabled: bool,
	stage = null,
	flat_origin := Vector2.INF
):
	var shown := enabled and effect != Effect.CLEAR
	if visible != shown:
		visible = shown
	if not shown:
		return
	if size != _size or zoom != _zoom:
		_size = size
		_zoom = zoom
		scale = Vector2.ONE * zoom
		var extent := size / zoom
		multimesh.custom_aabb = AABB(Vector3(-40, -40, -1), Vector3(extent.x + 80, extent.y + 80, 2))
		shader_mat.set_shader_parameter("extent", extent)
	if focus != _eye:
		_eye = focus
		shader_mat.set_shader_parameter("eye", focus)
	var pivot: Vector2 = stage.pivot / zoom if stage else size / zoom * .5
	if not stage and local_style() and flat_origin.is_finite():
		pivot = flat_origin / zoom
	if pivot != _pivot:
		_pivot = pivot
		shader_mat.set_shader_parameter("pivot", pivot)
	var lens := Vector3(stage.squash, stage.angle, stage.k / 16.) if stage else Vector3.RIGHT
	if lens != _lens:
		_lens = lens
		shader_mat.set_shader_parameter("squash", lens.x)
		shader_mat.set_shader_parameter("tilt", lens.y)
		shader_mat.set_shader_parameter("falloff", lens.z)
	# 平时由着色器时钟驱动。只有定帧截图或退出定帧才需更新此参数。
	if seconds != _time:
		_time = seconds
		shader_mat.set_shader_parameter("seconds", seconds)
