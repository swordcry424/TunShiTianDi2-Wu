extends RefCounted
## 只管居民实例、行走和台词，是否出场由剧情规则决定。
const Changban = preload("res://game/story/changban.gd")
var visitors: Dictionary = {}
const LETTER_WRITER := 0x2000
const Cues = preload("res://game/story/resident_cues.gd")
const Rift = preload("res://game/story/time_rift.gd")
const Chapter = preload("res://game/story/chapter_one.gd")
const Names = preload("res://game/state/officer_names.gd")
const Outline = preload("res://game/paper/actor_outline.gd")
const March = preload("res://game/world/field_march.gd")
const DIRS := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
const OFFSET := Vector2(8, 8)
const GUAN_PING_MESSENGER := 133
const Palette = preload("res://game/rendering/actor_palette.gd")
const FieldDialogue = preload("res://game/story/field_dialogue.gd")
enum Costume { STANDARD, EMPEROR }


class Resident:
	var id: int
	var data: Dictionary
	var home: Vector2
	var cell: Vector2
	var at: Vector2
	var goal: Vector2
	var face: Vector2
	var gait := 0
	var delay: int
	var exiting := false
	var passing := false
	var offstage := false
	var resting := false
	var bed_costume := false
	var rng := RandomNumberGenerator.new()
	var flat: Sprite2D
	var body: Sprite2D
	var shadow: Sprite2D
	var sheet: Dictionary


var book: Dictionary
var cast: Array
var active: Array[Resident] = []
var reserved_homes: Dictionary = {}
var atlas: Image
var faces: Image
var portraits := {}
var by_name := {}
var town := 2
var army
var sheets := {}
# 水镜庄的卧姿号 $10C 是临时场景槽，不能按同名对白查刘表。
const BED_ALIASES := {0x2d: 0x129, 0x11b: 0x145, 0x110: 8, 0x115: 8}
var bed_roles: Dictionary = {}
const BED_CENTER := Vector2(8, 8)
const UNCOVERED := 11
var clock := 0.
var speaker: Resident
var origin: Vector2
var alternate_id := -1
var cue := ""
var xu_stop := Vector2i(-1, -1)
var summons_stop := Vector2i(-1, -1)
var guests_entered := 0


func setup(host):
	book = host.game_data.table("people")
	cast = book.cast
	atlas = preload("res://assets/characters/walk/people.png")
	faces = preload("res://assets/characters/portraits/people.png")
	load_bed_art()
	for i in cast.size():
		var row: Dictionary = cast[i]
		if int(row.rom) == 0x69439:
			row.name = "胡华"
		if int(row.id) in Names.TEXT_ONLY:
			row.face = -1
		if row.name != "居民" and (not by_name.has(row.name) or int(row.face) >= 0):
			by_name[row.name] = i
	# 长坂临时居民不向卡带人物录追加条目。夫人沿用二代护送时的原记录。
	visitors[Changban.Xu.GUEST] = cast[97].merged({"name": "徐庶", "id": Changban.Xu.ID}, true)
	by_name["徐庶"] = Changban.Xu.GUEST
	visitors[Changban.WEN] = cast[98].merged({"name": "文聘", "id": 46}, true)
	visitors[Changban.GAN] = cast[97].merged({"name": "甘夫人"}, true)
	visitors[Changban.MI] = cast[97].merged({"name": "糜夫人"}, true)
	# 陈家村和蒋家村的小童（角色 $15B，图号 $80）。少主留在夫人身边，不继承闲逛。
	visitors[Changban.CHILD] = cast[60].merged({"name": "少主", "id": Changban.CHILD, "wander": false}, true)
	by_name[Rift.GUEST.name] = Rift.LIN
	# 一代复刻的 portrait_lin_ke_si 和 walk_lin_ke_si 原文件，独立于二代图集。
	portraits[Rift.LIN] = ImageTexture.create_from_image(
		preload("res://assets/characters/portraits/lin_ke_si.png")
	)
	portraits[Rift.LIN].set_meta("faces_right", true)


func row_for(id: int) -> Dictionary:
	if visitors.has(id):
		return visitors[id]
	return Rift.GUEST if id == Rift.LIN else cast[id]


func portrait(id: int) -> Texture2D:
	if id < 0:
		return null
	if id == Changban.Xu.GUEST:
		return army.face(Changban.Xu.ID)
	if id == Changban.WEN:
		return army.face(46)
	var slot := int(row_for(id).face)
	if slot < 0:
		return null
	if not portraits.has(slot):
		var area := Rect2i(slot % 8 * 96, slot / 8 * 96, 96, 96)
		var pic := faces.get_region(area)
		portraits[slot] = ImageTexture.create_from_image(pic)
	return portraits[slot]


# 日版 $DEBA 的卧姿与站姿使用同一人物行。六个图号已逐像素核对，直接复用真彩图。
func load_bed_art():
	for row in cast:
		if not row.get("resting", false):
			continue
		var number := int(row.sheet)
		bed_roles[int(row.id)] = number
	# 只有指向同一图组的具名出场记录才继承卧姿角色的配色。
	for role in BED_ALIASES:
		bed_roles[role] = bed_roles[BED_ALIASES[role]]


func bed_frame(number: int, mirrored: bool, resting: bool) -> Dictionary:
	var key := Vector2i(number, -2 - 2 * int(mirrored and resting) - 4 * int(resting))
	if not sheets.has(key):
		var strip := atlas.get_region(Rect2i(0, number * 16, 96, 16))
		if resting:
			strip = strip.get_region(Rect2i(0, 0, 16, 16))
			rotate_pose(strip, mirrored)
		var sheet := Outline.sheet(strip)
		if resting:
			# 只遮被面之下的部分，保留枕边的全部行和被沿上方的兵器。
			var exposed := strip.duplicate() as Image
			var start := UNCOVERED if mirrored else 0
			exposed.fill_rect(Rect2i(start, 2, 16 - UNCOVERED, 14), Color.TRANSPARENT)
			sheet.covered = Outline.sheet(exposed)
		sheets[key] = sheet
	return sheets[key]


func frame_set(number: int, costume := Costume.STANDARD) -> Dictionary:
	# 同一行走图可供多名角色使用，按服色单独缓存副本。
	var key := Vector2i(number, costume)
	if not sheets.has(key):
		var crop := Rect2i(0, number * 16, 96, 16)
		var strip := atlas.get_region(crop)
		if costume == Costume.EMPEROR:
			Palette.emperor(strip)
		sheets[key] = Outline.sheet(strip)
	return sheets[key]


func rift_sheet(host) -> Dictionary:
	if not sheets.has(Rift.LIN):
		sheets[Rift.LIN] = Outline.sheet(preload("res://assets/characters/walk/lin_ke_si.png"))
	return sheets[Rift.LIN]


# $EA6D → $28:803F / A867：正面首帧的四块 CHR 顺时针转置，保留 $0520 的左右翻转。
func rotate_pose(strip: Image, mirrored: bool):
	strip.rotate_90(CLOCKWISE)
	if mirrored:
		strip.flip_x()


func text_for(id: int, alternate := false) -> String:
	if id < 0:
		return FieldDialogue.system["0"]
	var lines: Array = cast[id].lines
	if lines.is_empty():
		return ""
	var second := alternate and lines.size() > 1
	var number := int(lines[1 if second else 0])
	# 图鉴不经过入城回调。汉中、成都的后期对白由 $73784、$736F2
	# 把原槽的 $4xx 切到 $6xx，否则居民会说出杨松、张鲁等人的台词。
	if second and int(cast[id].site) in [0x4c, 0x4e]:
		number |= 0x200
	var key := "%x" % number
	var text: String
	if FieldDialogue.system.has(key):
		text = FieldDialogue.system[key]
	elif FieldDialogue.has(key):
		text = FieldDialogue.resident(id, key, FieldDialogue.text(key, cast[id].name))
	else:
		text = book.text[str(number)]
	if text.contains("{self}"):
		text = FieldDialogue.with_leader(text, army.speaker_name() if army else "刘备")
	# 直接查阅共用店铺时按徐州三人队伍核价，走门进店时优先用来源城镇。
	if text.contains("{inn}"):
		var price := int(book.prices[town][0])
		text = text.replace(
			"{inn}",
			str((army.inn_guests().size() if army else 3) * (price if price > 1 else int(book.prices[2][0])))
		)
	if text.contains("{training}"):
		var price := int(book.prices[town][1])
		text = text.replace("{training}", str(price if price > 1 else int(book.prices[2][1])))
	return Names.dialogue(text)


func remove_actor(a: Resident):
	active.erase(a)
	if speaker == a:
		speaker = null
	a.body.free()
	a.shadow.free()
	a.flat.free()


func home_point(row: Dictionary) -> Vector2:
	# x 保留卡带初值。部分候场位由读图脚本调入当前横向分屏。
	return (Vector2(row.get("field_x", row.x), row.get("field_y", row.y)) - origin) * 16 + OFFSET


func clear_residents():
	for a in active.duplicate():
		remove_actor(a)
	speaker = null


func reset(host, e: Dictionary, priority := -1):
	cue = ""
	summons_stop = Vector2i(-1, -1)
	xu_stop = Vector2i(-1, -1)
	clear_residents()
	clock = 0.
	origin = Vector2(e.origin[0], e.origin[1])
	town = int(e.source)
	if not host.history.is_empty():
		town = int(host.maps[host.history.back()[0]].source)
	if priority != alternate_id:
		alternate_id = -1
	var slots: Array = book.rooms.get(e.code, []).duplicate()
	var loaded := layout(host, e.code)
	reserved_homes.clear()
	for slot in slots:
		var row: Dictionary = cast[int(slot)]
		reserved_homes[home_point(row)] = true
	if priority >= 0 and slots.has(float(priority)):
		slots.erase(float(priority))
		slots.push_front(priority)
	for entry in slots:
		var id := int(entry)
		var data: Dictionary = cast[id]
		if not eligible(host, e.code, data, id, loaded):
			continue
		# 人物录默认看江夏早期布置。点选会审的关羽时才使用移到御座前的站位。
		if host.front.campaign.step < 0 and int(data.rom) == 0x69f63 and priority != id:
			continue
		var point := home_point(data)
		# 同一格的剧情替换角色只显示一位。可从人物录点选另一位。
		if occupied(point):
			continue
		var look := {}
		if host.front.field.s.flags.has("east"):
			look = host.front.wu.east.resident_look(id)
		spawn(host, id, point, look)
	place_guest(host, e.code)
	if host.front.field.s.flags.has("east"):
		host.front.wu.east.populate(e.code)
	var story = host.front.campaign
	if story.field and (Changban.Party.active(story.field.s) or story.Three.street_guest(story, e.code)):
		sync_story(host, e.code)


func place_guest(host, code: String):
	if not Rift.visiting(host.front.campaign, code) or by_role(Rift.LIN):
		return
	if code == "9A":
		var seat := Vector2(Rift.SEAL_CELL) * 16. + OFFSET
		if not occupied(seat):
			spawn(host, Rift.LIN, seat)
		return
	var zheng := by_role(0x104)
	if not zheng:
		return
	# 读档时先开图再放回队伍。沿用初次现身的方位，避免用上张图的队形判空。
	var side := clampi(host.front.field.s.flags.get("rift_side", 0), 0, Rift.SIDES.size() - 1)
	var point: Vector2 = zheng.home + Rift.SIDES[side] * 16.
	if not occupied(point):
		spawn(host, Rift.LIN, point)


func layout(host, code: String) -> Dictionary:
	var story = host.front.campaign
	if story.step < 0 or not host.by_code.has(code):
		return {}
	var site := int(host.maps[host.by_code[code]].source)
	var loaded: Dictionary = story.resident_dialogue.placement.room(story, site)
	# $ADD9 唤醒孔明时只将床上分身换成站姿。持请帖的孟达让路后，
	# 此次在屋内仍占用原槽。其余调入的临时角色由 Cues 单独安排。
	var f: Dictionary = story.field.s.flags
	if code == "S45-6" and f.get("kongming_awake", false) and loaded.has(76):
		loaded[77] = loaded[76]
		loaded.erase(76)
	if code == "P125-18" and f.get("meng_pass", false) and loaded.has(372):
		loaded[371] = loaded[372]
		loaded.erase(372)
	return loaded


func eligible(host, code: String, row: Dictionary, slot := -1, loaded: Dictionary = {}) -> bool:
	var story = host.front.campaign
	if story.step < 0:
		return true
	if slot < 0:
		slot = cast.find(row)
		loaded = layout(host, code)
	# 先执行 $E985 装载判定。共享房间的居民有时由 $0590,X 移出本分屏。
	if not loaded.has(slot):
		return false
	if row.has("field_x") and slot != GUAN_PING_MESSENGER and int(loaded[slot][1]) != (int(row.field_x) >> 4):
		return false
	return story.visible(story.step, code, int(row.id), story.has_escorts(), int(row.rom))


func sync_story(host, code: String):
	if host.front.field.s.flags.has("east"):
		return
	var pending: Dictionary = {}
	var homes: Dictionary = {}
	# 过场使用原人物记录和脚本坐标，优先于在同格候场的普通角色。
	var third_column := int(host.spots[2].x / 16) if host.spots.size() > 2 else -1
	var loaded := layout(host, code)
	var guests := Cues.actors(cue, code, Vector2i(host.pos / 16), third_column)
	# 使者只在进场时相对队首定位。之后换将、读档都不能让他跟着队首移动。
	if cue == "summons" and guests.has(257):
		if summons_stop.x < 0:
			summons_stop = guests[257]
		guests[257] = summons_stop
	guests.merge(Changban.actors(host.front.campaign, code, cue))
	var rescue := code == "3B" and Changban.Party.active(host.front.field.s)
	if cue == "reunion":
		for i in range(mini(guests_entered, feast_guests(host).size()), 3):
			guests.erase(501 + i)
	for slot in guests:
		var place := Vector2(guests[slot]) * 16 + OFFSET
		homes[place] = true
		pending[slot] = place
	for slot in book.rooms.get(code, []):
		if cue in ["jin_xuan", "archer", "gong"]:
			continue
		if rescue or Cues.only_scripted(cue) or guests.has(int(slot)):
			continue
		var row: Dictionary = cast[int(slot)]
		if not eligible(host, code, row, int(slot), loaded):
			continue
		var point := home_point(row)
		if cue == "meng_west" and int(slot) == 371:
			point.x -= 16
		if homes.has(point):
			continue
		homes[point] = true
		pending[int(slot)] = point
	for a in active.duplicate():
		if a.exiting:
			pending.erase(a.id)
			continue
		if a.id == Rift.LIN and Rift.visiting(host.front.campaign, code):
			continue
		if pending.has(a.id) and pending[a.id] == a.home:
			pending.erase(a.id)
		else:
			remove_actor(a)
	for slot in pending:
		if not occupied(pending[slot]):
			spawn(host, slot, pending[slot])
	place_guest(host, code)


func feast_guests(host) -> Array:
	# $A90B 从已重新编入孔明的备份里依次找三位健在者，不跳过第 08 号。
	# 若此前只剩一名同伴，$05F5 仍有第二人，$A978 走长对白。
	return host.front.field.army.active().slice(0, 3)


func spawn(host, id: int, point: Vector2, overrides := {}, costume_sheet := {}) -> Resident:
	var data := row_for(id)
	if not overrides.is_empty():
		data = data.merged(overrides, true)
	var a := Resident.new()
	a.id = id
	a.data = data
	a.home = point
	# 冀州送信的 home 是人物录和剧情同步用的送达格。房间淡入前就从原卡门口格候场。
	if id == GUAN_PING_MESSENGER and host.front.campaign.step >= 0:
		point = (Vector2(data.x, data.y) - origin) * 16 + OFFSET
	a.cell = point
	a.at = point
	a.goal = point
	a.resting = data.get("resting", false)
	a.face = Vector2.DOWN if a.resting else DIRS[int(data.dir)]
	if id == Changban.Xu.GUEST:
		a.face = Vector2.RIGHT if host.front.campaign.code == "22" else Vector2.LEFT
	if (
		id in [Changban.ZHANG, Changban.SCOUT]
		and Changban.Party.active(host.front.field.s)
		and host.front.campaign.code in ["00", "01"]
	):
		a.face = Vector2.LEFT
	a.rng.seed = int(data.rom)
	a.delay = a.rng.randi_range(85, 240)
	var costume := Costume.EMPEROR if int(data.id) == 0x117 else Costume.STANDARD
	# $DEBA 临时换将时同时使用武将本人的姓名和六帧。原图人物表不能被改写。
	var general := Cues.officer(cue, id)
	if cue == "reunion" and id >= 501 and id <= 503:
		general = feast_guests(host)[id - 501]
	if not costume_sheet.is_empty():
		a.sheet = costume_sheet
		a.face = Vector2.DOWN
	elif id == Changban.Xu.GUEST:
		a.sheet = army.sheet(Changban.Xu.ID)
	elif id == Changban.WEN:
		a.sheet = army.sheet(46)
		a.face = Vector2.RIGHT
	elif id == Rift.LIN:
		a.sheet = rift_sheet(host)
	elif general:
		a.sheet = host.front.field.army.sheet(general)
		a.data = data.merged({"id": general, "name": host.front.field.army.who(general)}, true)
		if Cues.only_scripted(cue):
			a.face = Vector2.DOWN
	elif (
		a.resting
		or (
			not overrides.has("resting")
			and int(data.id) not in [0x145, 0x146]
			and bed_roles.get(int(data.id), -1) == int(data.sheet)
		)
	):
		a.bed_costume = true
		a.sheet = bed_frame(int(data.sheet), int(data.dir) == 3, a.resting)
	else:
		a.sheet = frame_set(int(data.sheet), costume)
	a.flat = Sprite2D.new()
	a.flat.hframes = 1 if a.resting else 6
	a.flat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	a.flat.material = host.party[0].material.duplicate()
	host.sync_flat_sheet(a.flat, a.sheet)
	host.add_world(a.flat)
	a.body = host.paper.create_piece(a.sheet.outlined, "actor")
	a.body.hframes = a.flat.hframes
	a.body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	a.body.material.set_shader_parameter("dims", Vector2(0, 1))
	if id == Rift.LIN:
		a.flat.self_modulate.a = Rift.ALPHA
		a.body.material.set_shader_parameter("actor_opacity", Rift.ALPHA)
	a.shadow = Sprite2D.new()
	a.shadow.texture = a.sheet.plain if a.resting else host.paper.feet[0].texture
	a.shadow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	host.paper.add_child(a.shadow)
	active.append(a)
	return a


# 同一张居民表里可能有多个角色重用相同武将编号。剧情走位用地图槽位定位。
func by_slot(slot: int) -> Resident:
	for actor in active:
		if actor.id == slot:
			return actor
	return null


func by_role(role: int) -> Resident:
	for a in active:
		if int(a.data.id) == role:
			return a
	return null


func meet_at_gate(host):
	# 关羽在表里的坐标位于大殿分屏外。门口事件令他从刘备身侧出现。
	var side := Vector2.RIGHT if host.pos.x < 8 * 16 else Vector2.LEFT
	for id in cast.size():
		if int(cast[id].site) == 0x0d and int(cast[id].id) == 2:
			spawn(host, id, host.pos + side * 16 + Vector2.UP * 144).face = Vector2.DOWN
			return


func at_cell(point: Vector2) -> Resident:
	for a in active:
		if not a.offstage and (point == a.cell or point == a.goal):
			return a
	return null


func occupied(point: Vector2) -> bool:
	return at_cell(point) != null


func look(host, at: Vector2, d: Vector2) -> Resident:
	var target := at_cell(at + d * 16)
	if target:
		return target
	# 柜台是一格不可通行的柜面，只能隔柜台和店员说话。
	var middle := at + d * 16
	if not host.in_bounds(middle):
		return null
	target = at_cell(at + d * 32)
	if not target:
		return null
	var tile: Color = host.grid.get_pixelv(Vector2i(middle / 16))
	if tile.g8 == 14 and target.data.counter:
		return target
	# 荥阳馆驿等室内用普通桌子代替柜台。只允许隔一张实心桌与店员或座上人交谈。
	var city = host.paper.city
	if tile.g8 >= 8 and city.indoor and city.profile(tile.r8) in ["table", "desk"]:
		var seat: Color = host.grid.get_pixelv(Vector2i(target.cell / 16))
		if target.data.counter or city.profile(seat.r8) in ["chair", "stool"]:
			return target
	return null


func begin(host) -> int:
	speaker = look(host, host.pos, host.facing[0])
	if not speaker:
		return -1
	# $8033 跳过 $A867 置位的卧姿。其余居民按 $804B 转向队首。
	if not speaker.resting:
		speaker.face = -host.facing[0]
	return speaker.id


# 刘封、张松没有同名的常驻人物。只在读信时借用武将头像，不改地图人物表和主线对话。
func letter_writer(officer: int) -> void:
	var who: String = army.who(officer)
	if by_name.has(who):
		return
	visitors[LETTER_WRITER] = {"name": who, "id": officer, "face": LETTER_WRITER}
	by_name[who] = LETTER_WRITER
	portraits[LETTER_WRITER] = army.face(officer)


func finish():
	if visitors.has(LETTER_WRITER):
		by_name.erase(visitors[LETTER_WRITER].name)
		visitors.erase(LETTER_WRITER)
		portraits.erase(LETTER_WRITER)
	if speaker:
		# $D6AA 退出对白只关闭窗口，保留当前朝向，直到下一次移动或剧情转身。
		speaker.delay = maxi(speaker.delay, 85)
		speaker = null


func approach(host, id: int) -> bool:
	for a in active:
		if a.id != id:
			continue
		for distance in [2, 1] if a.data.counter else [1, 2]:
			for d: Vector2 in DIRS:
				var point: Vector2 = a.cell - d * 16 * distance
				if occupied(point) or not host.valid(point):
					continue
				if host.grid.get_pixelv(Vector2i(point / 16)).g8 >= 8:
					continue
				if host.doors.has(Vector2i(point / 16 + origin)):
					continue
				if look(host, point, d) != a:
					continue
				host.pos = point
				host.fly = false
				host.form_up(d)
				a.delay = 240
				return true
	return false


func roam(host, a: Resident):
	# 有活动标志的居民只在出生点附近的通路走动，保留出入口和队列占用格。
	a.delay = a.rng.randi_range(72, 200)
	var d: Vector2 = DIRS[a.rng.randi_range(0, 3)]
	var q := a.cell + d * 16
	if q != a.home and reserved_homes.has(q):
		return
	if q.distance_squared_to(a.home) > 48. * 48. or not host.valid(q) or occupied(q):
		return
	if host.grid.get_pixelv(Vector2i(q / 16)).g8 > 2 or host.doors.has(Vector2i(q / 16 + origin)):
		return
	if q == host.dest or q == host.step_from or q in host.goals:
		return
	for p: Vector2 in host.spots:
		if p.distance_squared_to(q) < 256.:
			return
	a.face = d
	a.goal = q
	a.gait = March.begin_walking_step(a.gait)


func advance(host, dt: float, dialogue := false):
	if active.is_empty():
		return
	# 剧情问答会先释放 speaker。选择期间继续让面前的谈话对象原地待机。
	var partner := speaker
	if dialogue and not partner:
		partner = look(host, host.pos, host.facing[0])
	clock += minf(dt, .067) * March.NTSC_FRAMES_PER_SECOND
	var ticks := floori(clock + 1e-8)
	clock -= ticks
	for a in active:
		if a.offstage or a.resting or a.at.distance_squared_to(host.pos) > 600. * 600.:
			continue
		for tick in ticks:
			if a == partner or (host.front.campaign.chapter == 2 and a.id in [50, 99, 107]):
				a.gait = March.advance_gait(a.gait, false)
				continue
			if a.data.wander and not a.data.counter and a.at == a.goal:
				a.delay -= 1
				if a.delay <= 0:
					roam(host, a)
			# 半途被叫住的居民，真正继续走时再面向剩下的路程。
			if a.at != a.goal:
				a.face = (a.goal - a.at).normalized()
			a.gait = March.advance_gait(a.gait, a.at != a.goal, 0)
			a.at = a.at.move_toward(a.goal, 1.)
			if a.at == a.goal:
				a.cell = a.goal


# 碰撞和交谈仍使用 a.cell。卧姿的头部靠枕芯，醒来后的站姿落在空着的床边。
func horizontal_bed(host, a: Resident) -> Rect2:
	if a.at != a.home or a.data.wander:
		return Rect2()
	var cell := Vector2i(a.at / 16)
	var paper = host.paper
	if paper.visible and paper.city and paper.key == host.maps[host.index].code:
		var bed: Rect2 = paper.city.bed_tiles.get(cell, Rect2())
		return bed if bed.size == Vector2(2, 1) else Rect2()
	# 平面模式可以直接读档进屋，未必初始化过透视场景。
	var bank := int(host.maps[host.index].bank)
	if bank not in [2, 3, 10] or not Rect2i(Vector2i.ZERO, host.grid.get_size()).has_point(cell):
		return Rect2()
	var head := 0x70 if bank == 3 else 0x2a
	if host.grid.get_pixelv(cell).r8 == head + 1:
		cell.x -= 1
	if cell.x < 0 or cell.x + 1 >= host.grid.get_width():
		return Rect2()
	if host.grid.get_pixelv(cell).r8 != head or host.grid.get_pixelv(cell + Vector2i.RIGHT).r8 != head + 1:
		return Rect2()
	return Rect2(Vector2(cell), Vector2(2, 1))


func display_point(host, a: Resident) -> Vector2:
	# $BC0C 曹操离村时画面向下滚动，许褚、徐晃的屏幕坐标仍在 $5B。
	if cue == "provisions" and a.id in [92, 93]:
		return a.at + host.pos - Vector2(21.5, 44.5) * 16.
	# $BD77 在放行时写 $0544=$6B，比曹操的 $6F 高四像素。
	if cue == "release" and a.id == 59:
		return a.at + Vector2(0, -4)
	var bed := horizontal_bed(host, a)
	if not bed.has_area():
		return a.at
	if a.resting:
		return bed.position * 16. + BED_CENTER
	# 优先床尾的空地。床前紧贴隔墙，站在下方会挡住双脚。
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var spot := a.at + d * 16.
		if not host.valid(spot) or occupied(spot) or host.spots.has(spot):
			continue
		if host.grid.get_pixelv(Vector2i(spot / 16)).g8 < 8:
			return spot
	return a.at


func draw(host, size: Vector2, use_stage: bool):
	var paper = host.paper
	for a in active:
		var show_actor: bool = (
			not host.front.wipe.hide_actors
			and not host.overview
			and host.layer_view == 0
			and a.at.distance_squared_to(host.pos) < 900. * 900.
		)
		# $8F21 杨松每两帧切换一次显隐，共 33 次，其他武将不变。
		var walk = host.front.campaign.walk_scene
		if walk.active and a.id == walk.blink_slot and walk.ticks & 2:
			show_actor = false
		# 剧情退场者仍占用原槽，避免下一段调兵时又从原位出现。地图外不再绘制。
		if a.offstage or (not a.passing and a.at != a.home and not host.in_bounds(a.at)):
			show_actor = false
		# 大殿深处的驻防槽在 FC 视野外。放大可视范围也不让同一名吕布出现两次。
		if a.id == 505 and cue in ["feast", "ambush", "rescue", "reunion"]:
			show_actor = false
		# 刚穿过双向洞口时，同格只画队伍；离开后守卫仍在原格执勤。
		var member: int = host.spots.find(a.at)
		# 辞行时经过队尾格也要连续行走，不能恰好重叠一帧就消失。
		if (
			member >= 0
			and host.party_member_visible(member)
			and not (a.passing or (a.exiting and a.at != a.home))
		):
			show_actor = false
		var shown := a.sheet
		if a.resting and horizontal_bed(host, a).has_area():
			shown = a.sheet.covered
		var previous := a.flat.texture
		host.sync_flat_sheet(a.flat, shown)
		if previous != a.flat.texture:
			if a.resting:
				a.shadow.texture = shown.plain
		a.flat.visible = show_actor and not use_stage
		a.body.visible = show_actor and use_stage
		if a.body.visible:
			var anchor := display_point(host, a)
			var point: Vector2 = anchor / 16. if a.resting else host.actor_foot(anchor) / 16.
			a.body.texture = shown.outlined if paper.outlined else shown.plain
			paper.draw_actor(
				a.body, a.shadow, point, a.face, a.gait, paper.city.water(point), true, a.resting
			)
			if a.passing and host.interior_view:
				# 以房间的南门外沿作遮挡线，沿用台阶逐行遮挡，不能走到黑底上。
				var sill := Vector2(point.x, host.grid.get_height())
				a.body.material.set_shader_parameter("stair_lip", paper.project(sill).y)
				if point.y >= sill.y:
					a.shadow.hide()
			if a.id == Rift.LIN:
				a.shadow.hide()
		else:
			a.shadow.hide()
			if a.flat.visible:
				var anchor := display_point(host, a)
				if a.resting:
					anchor.y += 7.5 - (host.actor_foot(anchor).y - anchor.y)
				host.draw_flat_actor(a.flat, anchor, a.face, a.gait, size)
				if a.passing and host.interior_view:
					var edge: float = host.grid.get_height() * 16. - host.pos.y
					var lens: Vector4 = host.lens
					var limit: float = (
						host.map_anchor(size).y
						+ edge * lens.y * host.zoom / maxf(.22, 1. - lens.z * edge * host.zoom / size.y)
					)
					a.flat.material.set_shader_parameter("door_edge", limit)
