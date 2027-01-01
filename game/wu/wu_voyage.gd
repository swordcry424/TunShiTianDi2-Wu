extends "res://game/wu/wu_stages.gd".Part
## 平魏后只接受逐格操船。渡口是上下船的位置，不提供目的地跳转。
const Ferry = preload("res://game/world/ferry.gd")
# 原航线有两格宽。航行跨图后停在传送格前的水面，读档和反向航行用同一个落点。
const MAINLAND := Vector2i(425, 147)
const ISLAND := Vector2i(58, 335)
const STRAITS := [Vector2i(424, 148), Vector2i(425, 148), Vector2i(58, 336), Vector2i(59, 336)]
const HARBORS := {
	"洛阳孟津": Vector2i(280, 90),
	"徐州": Vector2i(318, 118),
	"青州": Vector2i(337, 49),
	"宛城": Vector2i(253, 82),
	"祁山": Vector2i(169, 25),
	"五丈原": Vector2i(218, 83),
	"成都": Vector2i(55, 148),
	"涪水": Vector2i(123, 161),
	"巴城": Vector2i(169, 199),
	"河坝": Vector2i(106, 122),
	"越隽": Vector2i(87, 161),
	"街亭": Vector2i(172, 104),
	"长安": Vector2i(225, 94),
	"陈仓": Vector2i(217, 105),
	"夷陵": Ferry.FAN + Vector2i.UP,  # 复用主线襄阳往返的南岸渡口
	"南郡": Vector2i(247, 225),
	"樊城": Vector2i(241, 225),
	"新野": Vector2i(233, 144),
	"江夏": Vector2i(245, 210),
	"柴桑": Vector2i(304, 217),
	"桂阳": Vector2i(297, 295),
	"长沙": Vector2i(210, 288),
	"武陵": Vector2i(261, 302),
	"襄阳": Vector2i(202, 169),
	"邪马台": Vector2i(58, 331)
}
# 东侧芦苇渡。
const REED_PORT := Vector2i(309, 214)
var ferry:
	get:
		return ui.campaign.ferry


func reset():
	ferry.setup(ui.campaign.data)


func restore_mooring():
	var shore: Array = ui.field.s.flags.get("moored", [])
	if shore.size() == 2 and shore[0] is int and shore[1] is int:
		var water := Vector2i(shore[0], shore[1])
		# 旧档可能在普通河岸留船。水上读档仍由 Canal.restore 按脚下水格恢复。
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if at_dock(water + d, water):
				ferry.canal.moored = wu.center(water)
				break


# 船在水格，队伍在相邻的可行走岸格。原版渡口沿用原岸线方向。
func at_dock(shore: Vector2i, water: Vector2i) -> bool:
	if (
		(shore - water).length_squared() != 1
		or host.tile_flag(shore) not in range(8)
		or host.tile_flag(water) != 10
	):
		return false
	if host.island_view:
		return water == HARBORS["邪马台"]
	if water == HARBORS["邪马台"] or (wu.east.at and water == HARBORS["洛阳孟津"]):
		return false
	if water == REED_PORT:
		return shore == REED_PORT + Vector2i.RIGHT
	return HARBORS.values().has(water) or ferry.outward.get(shore, Vector2.ZERO) == Vector2(water - shore)


func steer(d: Vector2) -> bool:
	var canal = ferry.canal
	if not canal.open_sea:
		return false
	var pos := Vector2i(host.pos / 16.)
	var at := pos + Vector2i(d)
	var dest: Vector2 = wu.center(at)
	if canal.riding:
		var overseas: bool = host.island_view
		if at in STRAITS and overseas == host.YAMATAI_AREA.has_point(at):
			if host.first_contact(d):
				_cross_strait()
			return true
		# 邪马台和大陆共用底图。只有海峡能换海域，撞到其他边界时保持原位。
		if not host.in_bounds(dest) or (overseas and not host.YAMATAI_AREA.has_point(at)):
			if host.first_contact(d):
				wu.quote("船家｜前方已是远海。\n再往前就迷航了，掉头吧。")
			return true
		if host.tile_flag(at) != 10:
			if not at_dock(at, pos):
				return true
	elif host.tile_flag(at) == 10:
		if not at_dock(pos, at):
			return true
		canal.moored = dest
	return false


func action() -> bool:
	var canal = ferry.canal
	if not canal.open_sea:
		return false
	var d: Vector2 = host.facing[0]
	var at := Vector2i(host.pos / 16.) + Vector2i(d)
	if canal.riding:
		ui.field.open_commands()
		return true
	if not at_dock(Vector2i(host.pos / 16.), at) or host.people.occupied(wu.center(at)):
		return false
	canal.moored = wu.center(at)
	canal.orientation = d
	host.begin_party_step(canal.moored)
	host.refresh()
	return true


# 沿原卡两端的海峡过图，仍在船上，方向朝向水道内侧。
func _cross_strait():
	var island: bool = not host.island_view
	ui.field.s.flags.overseas = island
	host.pos = wu.center(ISLAND if island else MAINLAND)
	host.sync_world_view()
	host.people.reset(host, host.maps[host.index])
	ferry.canal.moored = host.pos
	host.form_up(Vector2.UP, true)
	host.facing.fill(Vector2.UP)
	ui.field.s.steps = 0
	ui.pending_field_key = 0
	host.blocked_direction = Vector2.ZERO
	host.gate_delay = .18
	host.sfx.play(host.sfx.TRAVEL)
	ui.soften_travel()
	host.refresh()
