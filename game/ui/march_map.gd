extends RefCounted
## 日版 $8120 两件地图。白框按 16×15 分屏定位，红箭头只在已开放的城池间移动。
const Progress = preload("res://game/story/story_progress.gd")
const Three = Progress.Three
const Six = Progress.Six
const WORLD := 0x6e
const SHU := 0x6f
const SHEET := Vector2i(192, 176)
const ORIGIN := Vector2(92, 112)
const MISSING := Vector2i(-1, -1)
const INK := Color("241912")
const ROSE := Color("ce1845")
const PAPER := [
	INK,
	Color("ed9945"),
	Color("ffdfab"),
	Color("77dbff"),
	INK,
	Color("ffdfab"),
	Color("ed9945"),
	Color("77dbff")
]
var table: Dictionary = preload("res://game/state/army.gd").integers(
	preload("res://data/maps/march_maps.json").data
)
var textures := {}
var sheets := []
var item := WORLD
var places := []
var here := MISSING
var terrain: Image
var player: Texture2D
var marked := false
var tiles: Image
var local: Texture2D
var selected := 0


func owned(ui, k: int) -> bool:
	var state: Dictionary = ui.s
	var key: String = ui.ui.campaign.data.map_key if k == WORLD else "312,1879"
	if (
		state.found.has(key)
		or (k == SHU and (state.flags.get("map_done", false) or state.flags.get("tomb_mark", false)))
	):
		return true
	return ui.ui.campaign.roster.carries(k)


func available(ui) -> Array:
	var out := []
	for k in [WORLD, SHU]:
		if owned(ui, k):
			out.append(k)
	return out


func world_pos(host) -> Vector2i:
	if host.maps[host.index].key == "00":
		return Vector2i(host.pos / 16)
	for i in range(host.history.size() - 1, -1, -1):
		var step: Array = host.history[i]
		if host.maps[step[0]].key == "00":
			return Vector2i(step[1] / 16)
	# 复归点和跳过回程栈的剧情传送只在入口唯一时定位。
	var town: String = host.maps[host.index].code
	if not host.history.is_empty():
		town = host.maps[host.history.front()[0]].code
	if town in ["3B", "3C"]:
		town = "1D"
	var found := MISSING
	for loc in host.doors:
		if loc.y >= 1020 and loc.y < 1365 and host.doors[loc][2] == town:
			if found != MISSING:
				return MISSING
			found = loc - Vector2i(0, 1020)
	return found


func located() -> bool:
	return here != MISSING


func marker(cell: Vector2i) -> Array:
	if cell == MISSING:
		return []
	return table.pages.get(str(cell.y / 15 * 32 + cell.x / 16), [])


func open(ui, requested := 0):
	sheets = available(ui)
	if sheets.is_empty():
		return
	var host = ui.host
	here = world_pos(host)
	# 原卡两件卷轴都不含邪马台。跳页后的坐标不能用于大陆定位。
	var on_island: bool = ui.s.flags.get("overseas", false) if ui.ui.wu.unlocked else host.YAMATAI_AREA.has_point(here)
	if on_island:
		here = MISSING
	var region := marker(here)
	var preferred := SHU if region and region[2] else WORLD
	if requested:
		preferred = requested
	item = preferred if preferred in sheets else sheets[0]
	# 卷轴只显示平面图。共用图集的透明度还要给城楼、关隘和村庄做立面。
	if tiles == null:
		tiles = preload("res://assets/maps/tiles/00.png").duplicate() as Image
		tiles.convert(Image.FORMAT_RGB8)
	player = ui.army.sheet(ui.army.leader()).flat
	marked = ui.s.flags.get("tomb_mark", false)
	ui.go("march_map", ui.army.item(item).name, [], Callable())
	select_sheet(ui, item)


static func progress(state: Dictionary) -> int:
	return Progress.cartridge_chapter(state)


func select_sheet(ui, k: int):
	item = k
	ui.current.title = ui.army.item(item).name
	# 在室内查图也按入口定位，仅读取原图与剧情分屏，不触发切图或遭遇。
	var host = ui.host
	if host.maps[host.index].key == "00" and not host.island_view:
		terrain = host.visual_grid
	else:
		terrain = host.scenery_grid(preload("res://assets/maps/grids/00.png"), "00")
		host.story_pages.apply_to(terrain, "00", host.story_pages.mask(ui.ui.campaign, "00"))
	# $8168–$81A3 分段叠加天下图。第 4、5 阶段共用一张，西蜀图单独读取。
	var phase := progress(ui.s)
	places = (
		table.places.slice(0, int(table.limits[phase - 1]) + 1) if k == WORLD else table.places.slice(24)
	)
	selected = 0
	local = preview(here if located() else town(0))
	var page: int = 5 if k == SHU else [0, 1, 2, 3, 3, 4][phase - 1]
	var id: int = page
	if not textures.has(id):
		var bytes := FileAccess.get_file_as_bytes("res://data/maps/march_maps.scroll")
		var area := SHEET.x * SHEET.y
		textures[id] = decode(bytes, page * area, SHEET, PAPER)
		var offset := area * 6
		textures.box = decode(bytes, offset, Vector2i(16, 16), [Color.TRANSPARENT, Color.WHITE])
		textures.arrow = decode(bytes, offset + 256, Vector2i(8, 8), [Color.TRANSPARENT, ROSE, ROSE, ROSE])
		textures.tomb = decode(bytes, offset + 320, Vector2i(8, 8), [Color.TRANSPARENT, ROSE, ROSE, ROSE])
	textures.current = textures[id]
	ui.queue_redraw()


func decode(data: PackedByteArray, offset: int, size: Vector2i, palette: Array) -> Texture2D:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			image.set_pixel(x, y, palette[data[offset + y * size.x + x]])
	return ImageTexture.create_from_image(image)


func town(i: int) -> Vector2i:
	return Vector2i(places[i][3], places[i][4])


func pin(i: int) -> Vector2:
	return ORIGIN + Vector2(places[i][1], places[i][2]) * 3.


# 仅显示队伍脚下的 13×9 格。队伍在卷外时预览已开放的城门。
func preview(center: Vector2i) -> Texture2D:
	var canvas := Image.create_empty(208, 144, false, Image.FORMAT_RGB8)
	var src := Rect2i(0, 0, 16, 16)
	for y in 9:
		for x in 13:
			var cell := (center + Vector2i(x - 6, y - 4)).clamp(
				Vector2i.ZERO, terrain.get_size() - Vector2i.ONE
			)
			var id := terrain.get_pixelv(cell).r8
			src.position = Vector2i(id % 16, id / 16) * 16
			canvas.blit_rect(tiles, src, Vector2i(x, y) * 16)
	return ImageTexture.create_from_image(canvas)


func choose(ui, index: int):
	selected = wrapi(index, 0, places.size())
	if not located():
		local = preview(town(selected))
	ui.queue_redraw()
	ui.host.sfx.play(0x1a)


func flip(ui, delta: int):
	if sheets.size() < 2:
		return
	select_sheet(ui, sheets[wrapi(sheets.find(item) + delta, 0, sheets.size())])
	ui.host.sfx.play(0x1a)


func handle(ui, event: InputEventKey):
	var key := event.keycode
	if key in ui.ui.BACK or key in ui.ui.ACCEPT:
		if not event.is_echo():
			ui.back()
			ui.host.sfx.play(0x1a)
		return
	if key in [KEY_LEFT, KEY_A]:
		choose(ui, selected - 1)
	elif key in [KEY_RIGHT, KEY_D]:
		choose(ui, selected + 1)
	elif key in [KEY_UP, KEY_W]:
		flip(ui, -1)
	elif key in [KEY_DOWN, KEY_S]:
		flip(ui, 1)


func hero(ui, center: Vector2):
	ui.draw_texture_rect_region(
		player, Rect2(center.round() - Vector2(16, 16), Vector2(32, 32)), Rect2(0, 0, 16, 16)
	)


func draw(ui, skin):
	skin.frame(54, 32, 652, 650)
	skin.frame(728, 32, 498, 650)
	skin.text(140, 72, 480, ui.current.title, 34, skin.GOLD, 1)
	if sheets.size() > 1:
		skin.cursor(96, 72, "left")
		skin.cursor(651, 72)
	ui.draw_texture_rect(textures.current, Rect2(ORIGIN, Vector2(SHEET) * 3), false)
	var region := marker(here)
	if located() and region and bool(region[2]) == (item == SHU):
		var pos := ORIGIN + Vector2(region[0] - 8, region[1] - 7) * 3.
		ui.draw_texture_rect(textures.box, Rect2(pos, Vector2(48, 48)), false)
	if item == SHU and marked:
		ui.draw_texture_rect(textures.tomb, Rect2(ORIGIN + Vector2(122, 43) * 3, Vector2(24, 24)), false)
	ui.draw_texture_rect(textures.arrow, Rect2(pin(selected), Vector2(24, 24)), false)
	skin.text(764, 72, 426, "队伍位置" if located() else "城池位置", 30, skin.WHITE, 1)
	ui.draw_texture_rect(local, Rect2(769, 112, 416, 288), false)
	if located():
		hero(ui, Vector2(977, 256))
	skin.line(767, 427, 420)
	if places.size() > 1:
		skin.cursor(783, 482, "left")
		skin.cursor(1160, 482)
	skin.text(812, 482, 330, places[selected][0], 36, skin.GOLD, 1)
	var hint := "左右选城" if places.size() > 1 else ""
	if sheets.size() > 1:
		hint += ("　" if hint else "") + "上下换图"
	skin.text(754, 537, 446, hint, 24, skin.DIM, 1)
	skin.line(767, 568, 420)
	skin.text(748, 622, 458, "确认 / 取消　返回", 26, skin.DIM, 1)
