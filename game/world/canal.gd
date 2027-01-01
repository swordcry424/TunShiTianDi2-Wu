extends RefCounted
## 柴桑水道 $27。$E81E 只认第 3 槽的船，$E845 在离船的最后一格泊船。
## $837D 收拢两位随从后用普通行军控制船。不走大地图的自动航线，也不切船曲。
const March = preload("res://game/world/field_march.gd")
const NORTH := Vector2i(10, 4)
const SOUTH := Vector2i(58, 58)
var active := false
var open_sea := false
var riding := false
var moored := Vector2.ZERO
var orientation := Vector2.DOWN
var gathering := 0
var clock := 0.


func reset(code: String, free := false):
	open_sea = free and code in ["00", "01"]
	active = open_sea or code == "27"
	riding = false
	gathering = 0
	clock = 0.
	if open_sea:
		moored = Vector2(280.5, 90.5) * 16.
		orientation = Vector2.UP
	elif active:
		dock(false)


func dock(south: bool):
	moored = Vector2(SOUTH if south else NORTH) * 16 + Vector2(8, 8)
	orientation = Vector2.UP if south else Vector2.DOWN


func can_enter(point: Vector2, ground: int) -> bool:
	return active and ground == 10 and (riding or moored == point)


func disembark(host, d: Vector2):
	moored = host.pos
	if open_sea:
		host.front.field.s.flags.moored = [int(moored.x / 16), int(moored.y / 16)]
		host.bgm.set_aboard(false)
	riding = false
	host.form_up(d, true)


func collect(host):
	gathering = 2
	clock = 0.
	host.front.pending_field_key = 0
	host.begin_party_step(host.pos)
	host.front.change(host.front.Mode.SAIL)


func advance(host, dt: float):
	host.elapsed += dt
	clock += dt * March.NTSC_FRAMES_PER_SECOND
	while clock >= 1. - 1.e-9 and gathering > 0:
		clock -= 1.
		host.gait = March.advance_gait(host.gait, true, host.PLAYER_MARCH_FLAGS)
		host.move_party(March.pixels_per_frame(host.PLAYER_MARCH_FLAGS))
		if host.spots == host.goals:
			gathering -= 1
			if gathering > 0:
				host.begin_party_step(host.pos)
			else:
				riding = true
				if open_sea:
					host.bgm.set_aboard(true)
				host.form_up(host.facing[0], true)
				host.front.field.s.steps = 0
				host.front.change(host.front.Mode.FIELD)
	host.refresh()


func save_data() -> Array:
	return [int(moored.x / 16), int(moored.y / 16), int(orientation.y)]


func restore(host, row):
	# 在水上保存时从脚下恢复船；陆地上的记录另存泊位，包含可停靠的中央小岛。
	if open_sea:
		host.sync_world_view()
		riding = host.tile_flag(Vector2i(host.pos / 16.)) == 10
		if riding:
			moored = host.pos
			host.bgm.set_aboard(true)
		return
	dock(host.pos.y >= 59 * 16.)
	if row is Array and row.size() == 3 and row[0] is int and row[1] is int and row[2] in [-1, 1]:
		var q := Vector2i(row[0], row[1])
		if Rect2i(Vector2i.ZERO, host.grid.get_size()).has_point(q) and host.grid.get_pixelv(q).g8 == 10:
			moored = Vector2(q) * 16 + Vector2(8, 8)
			orientation = Vector2(0, row[2])
	riding = host.grid.get_pixelv(Vector2i(host.pos / 16)).g8 == 10
