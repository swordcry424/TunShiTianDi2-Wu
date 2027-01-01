extends Node2D
## 赤壁的原图格仍负责定位。把随船的水色剥离，船、链、倒影共用同一个吃水点。
const March = preload("res://game/world/field_march.gd")
const Paths = preload("res://game/world/story_paths.gd")
const Frames = preload("res://game/world/boat_frames.gd")
const WATERLINE := .42
const SEA = 0xc9
const SHIPS = [0xca, 0xcb, 0xd2]
const CHAINS = [0xc8, 0xd0, 0xd1]
const SHIP_SHADER = preload("fleet.gdshader")

var moored := {}
var chains := {}
var player: Sprite2D
var wings: Array[Sprite2D] = []
var escort_images := []
var frames: Array[Texture2D] = []
var metal: ShaderMaterial
var paint: ShaderMaterial
var reflection: ShaderMaterial
var captain_id := -1


static func tile(id: int) -> Texture2D:
	var cut := Frames.painted(Frames.ANCHORED, (SHIPS + CHAINS).find(id))
	return ImageTexture.create_from_image(cut)


func sailing_frames(host):
	var leader: int = Frames.captain(host)
	if not frames.is_empty() and leader == captain_id:
		return
	captain_id = leader
	frames = Frames.load_frames(true, false, leader)


func make_ship() -> Sprite2D:
	var s := Sprite2D.new()
	s.offset = Vector2(0, -8)
	s.material = paint
	add_child(s)
	var mirror := Sprite2D.new()
	mirror.material = reflection
	mirror.z_as_relative = false
	mirror.z_index = 2
	s.add_child(mirror)
	return s


func build(host):
	for part in get_children():
		part.free()
	moored.clear()
	chains.clear()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	metal = host.paper.make_material(SHIP_SHADER)
	metal.set_shader_parameter("chain", true)
	paint = host.paper.make_material(SHIP_SHADER)
	reflection = host.paper.make_material(SHIP_SHADER)
	reflection.set_shader_parameter("mirror", true)
	var textures := {}
	for id in SHIPS + CHAINS:
		textures[id] = tile(id)
	for y in host.grid.get_height():
		for x in host.grid.get_width():
			var cell := Vector2i(x, y)
			var id: int = host.grid.get_pixelv(cell).r8
			if id in SHIPS:
				var s := make_ship()
				s.texture = textures[id]
				moored[cell] = s
			elif id in CHAINS:
				var link := Sprite2D.new()
				link.texture = textures[id]
				link.material = metal
				link.z_index = 4
				add_child(link)
				chains[cell] = link
	frames.clear()
	sailing_frames(host)
	player = make_ship()
	wings.clear()
	escort_images.clear()
	for row in Paths.direct.arrival.wings:
		var ship := make_ship()
		ship.hide()
		wings.append(ship)
		escort_images.append(Frames.load_frames(false, false, 1, row[2]))


func display(host, size: Vector2, scale_factor: float, focus: Vector2):
	var stage = host.paper
	if player == null:
		build(host)
	else:
		sailing_frames(host)
	var tilted: bool = stage.visible
	var lit: bool = not host.unlit and not host.overview and host.layer_view == 0
	var time: float = host.elapsed if host.capture_time < 0. else host.capture_time
	for mat in [paint, reflection, metal]:
		if tilted or lit:
			stage.set_projection(mat)
		mat.set_shader_parameter("tilted", tilted or lit)
		mat.set_shader_parameter("fx", float(lit))
		mat.set_shader_parameter("time_s", time)
		mat.set_shader_parameter("evening", stage.evening if lit or tilted else 0.)
	var origin: Vector2 = host.map_anchor(size) - focus * scale_factor
	var unit := 16. * scale_factor
	player.visible = not host.fly and not host.overview and host.layer_view == 0
	var d: Vector2 = host.facing[0]
	player.flip_h = d.x > 0
	player.texture = frames[(4 if d.x else (2 if d.y < 0 else 0)) + March.gait_frame(host.gait)]
	var leader: Vector2 = host.pos / 16.
	place(player, leader, stage, tilted, origin, unit, time, lit)
	# $B976 只在柴桑出发的开战演出启用两翼。查看地图、战后追击不沿用船阵。
	var arrival: bool = player.visible and host.front.campaign.ferry.chibi
	var phase: int = (host.gait & 31) + ((host.gait >> 7) & 1) * 32
	for i in wings.size():
		var escort := wings[i]
		escort.visible = arrival
		if arrival:
			var row: Array = Paths.direct.arrival.wings[i]
			escort.texture = escort_images[i][2 + (((phase + 63) >> 5) & 1)]
			place(escort, leader + Vector2(row[0], row[1]) / 16., stage, tilted, origin, unit, time, lit)
	for cell: Vector2i in moored:
		var boat: Sprite2D = moored[cell]
		var pos := Vector2(cell) + Vector2(.5, .5)
		place(boat, pos, stage, tilted, origin, unit, time, lit)
		# 穿墙调试允许同格。在我方船驶过时只淡出相交的船，不改动原版格网。
		boat.modulate.a = smoothstep(.05, .91, leader.distance_to(pos)) if player.visible else 1.
	for cell: Vector2i in chains:
		var link: Sprite2D = chains[cell]
		if not tilted:
			link.transform = Transform2D(
				0., Vector2.ONE * scale_factor, 0., origin + (Vector2(cell) + Vector2(.5, .5)) * unit
			)
			continue
		var vertical: bool = host.grid.get_pixelv(cell).r8 == 0xc8
		var step := Vector2i.DOWN if vertical else Vector2i.RIGHT
		var a: Sprite2D = moored[cell - step]
		var b: Sprite2D = moored[cell + step]
		# 端点跟随两艘船的实际船舷。纵链从前一艘船底伸到下一艘船帆后面。
		var start := a.position
		var end := b.position
		var width: float = (a.scale.x + b.scale.x) * .5
		if vertical:
			start.y -= 2. * a.scale.y
			end.y -= 7. * b.scale.y
			var across := (end - start).orthogonal().normalized() * width * .75
			link.transform = Transform2D(across, (end - start) / 16., (start + end) * .5)
		else:
			# CB 的帆和甲板比 CA、D2 高一行。两种横链的首尾也相差一行。
			var dy := .5 if host.grid.get_pixelv(cell).r8 == 0xd0 else -.5
			start += Vector2(7., -7.5 + dy - float(host.grid.get_pixelv(cell - step).r8 == 0xcb)) * a.scale
			end += Vector2(-7., -7.5 + dy - float(host.grid.get_pixelv(cell + step).r8 == 0xcb)) * b.scale
			var axis := Vector2(0., width * .84)
			link.transform = Transform2D((end - start) / 16., axis, (start + end) * .5 - axis)


func place(
	s: Sprite2D, point: Vector2, stage, tilted: bool, origin: Vector2, unit: float, t: float, lit: bool
):
	var mirror: Sprite2D = s.get_child(0)
	mirror.texture = s.texture
	mirror.flip_h = s.flip_h
	mirror.visible = lit
	s.z_index = 10 + roundi(point.y * 4.) + int(s == player)
	if tilted:
		var anchor := point + Vector2(0., WATERLINE)
		var heave: float = .022 * sin(t * 2.25 + point.dot(Vector2(1., .57))) if lit else 0.
		s.position = stage.project(anchor, heave)
		# 深处两排船之间仍要能看见纵链。等比投影整船，不单独压缩船帆。
		var size: float = stage.ratio(anchor)
		var spacing: float = 2. * stage.squash * size / stage.zoom
		var scale_boat := clampf(spacing * .79, .79, .91)
		# 行军船与陆上队长共用基准格宽。停泊的船仍按各自的纵深和链条间距投影。
		s.scale = Vector2.ONE * (stage.zoom if s == player or s in wings else size * scale_boat) / 16.
	else:
		s.position = origin + (point + Vector2(0., .5)) * unit
		s.scale = Vector2.ONE * unit / 16.
