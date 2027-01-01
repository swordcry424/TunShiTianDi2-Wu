extends "res://game/battle/battle_paint.gd"
const Gallery = preload("res://game/ui/book_gallery.gd")
const Layout = preload("res://game/ui/view_layout.gd")
## 行军页与一代的 1920×1080 设计坐标等比，二代无兵粮，资源栏只显示实际数值。
const RIGHT := Rect2(982, 60, 198, 373)
const TEAM := Rect2(767, 87, 173, 133)
const SHOP_TOP := 20
const SHOP_LIST_BOTTOM := SHOP_TOP + 469
const SHOP_HINT_TOP := SHOP_LIST_BOTTOM + 16
const SHOP_DIALOGUE := Rect2(100, SHOP_HINT_TOP + 81, 807, 113)
const SHOP_CHOICES := Rect2(922, SHOP_DIALOGUE.position.y, 258, SHOP_DIALOGUE.size.y)
const SHOP_CHOICE_ROWS := Rect2(SHOP_CHOICES.position + Vector2(13, 10), SHOP_CHOICES.size - Vector2(26, 21))
const Army = preload("res://game/state/army.gd")
const Battle = preload("res://game/battle/battle.gd")
const GEAR_NAMES = Army.GEAR
const RECORD_LABELS := ["经验", "谋略", "金钱", "用时", "难度"]
const RECORD_COLUMNS := [172, 390, 552, 762, 962, 1134]
const STORY_ITEM_HINTS := {
	Army.IMPERIAL_SEAL: "持有即生效，战利品掉落率变为原来的两倍",
	0x63: "一封未注明收信人的书信",
	0x64: "郑玄的荐书，拜见袁绍时出示",
	0x65: "送给赤松子，向他请教石阵走法",
	0x6a: "葫芦谷起火时，孔明可用它求雨",
	0x6b: "天水的好茶，带去送给黄石公",
	0x6c: "到高老庄为黄石公取一壶泉水",
	0x6d: "送给黄石公，求教破解落雷计之法",
	0x6e: "展开可查看中原各地和队伍位置",
	0x6f: "绘有蜀道，可请李恢标出景帝陵",
	0x70: "胡华托付的家书，交给荥阳的胡班",
	0x71: "赤壁之战中，孔明可用它借东南风",
	0x72: "配上老树枝，可以制成火药",
	0x73: "配上硝石，可以制成火药",
	0x74: "用来炸开挡路的巨石",
	0x75: "为东吴筹集的箭，带回柴桑交给张昭",
	0x76: "出示兵符，可通过襄阳、夷陵的关卡",
	0x77: "庞统所授，樊城迎战吕布时打开",
	0x78: "交给长沙的黄忠，随他的旧主安葬",
	0x79: "司马徽所赠，带去襄阳拜访庞统",
	0x7a: "张松的亲笔信，凭此向孟达取图",
	0x7b: "马腾等人的誓书，交给李恢劝降马超",
	0x7c: "用来打开涪水的水门",
	0x7d: "用来点燃绵竹关北门的柴草",
	0x7e: "吉平所写，请南安的华佗医治姜母",
	0x7f: "前往街亭的凭证，在渡口出示",
}
const HEALING_HINTS := {84: 100, 85: 500, 86: 1000, 87: 4500, 89: 1000, 90: 4500}

var compact_overview := false
var compact_settings := false
var phone_area := Rect2()
var phone_width := 0


func page_width(control, view: Vector2) -> float:
	compact_overview = false
	compact_settings = false
	phone_area = Rect2()
	phone_width = 0
	var page: Dictionary = control.current
	var controls = control.ui.touch
	if controls.visible and view.x > view.y * 1.6:
		var overview_page: bool = control.pages[0].id == "root" and (
			page.id in ["root", "team", "arts"] or (page.id == "members" and page.extra.ids == control.s.order)
		)
		var config_page: bool = page.id in ["config", "mapping", "settings", "difficulty"]
		if overview_page or config_page:
			phone_area = controls.geometry.menu_space(view)
			if phone_area.has_area():
				compact_overview = overview_page
				compact_settings = config_page
				phone_width = clampi(floori(phone_area.size.aspect() * 720.), 738, 903)
				return phone_width
	if view.x > view.y * 1.6:
		return Layout.DESIGN.x
	if page.extra.has("march_spell"):
		return 1120.
	if (
		control.pages[0].id == "root"
		and (
			page.id in ["root", "team", "arts"]
			or (page.id == "members" and page.extra.ids == control.s.order)
		)
	):
		compact_overview = true
		return Layout.FC_WIDTH
	if page.id == "difficulty":
		return Layout.FC_WIDTH
	if page.id in ["config", "mapping", "settings"]:
		compact_settings = true
		return 912.
	if page.id in ["inspect", "enemy_detail", "officer", "enemy_book"]:
		return 1184.
	if (
		page.id
		in ["order", "slots", "equip", "wear", "magic", "packs", "bag", "offers", "withdraw", "deposit"]
	):
		return 1120.
	if page.id in ["confirm", "notice"] and not page.extra.get("story", false) and not control.ui.box.visible:
		return 1120. if control.pages[0].id in ["slots", "market"] else Layout.FC_WIDTH
	return Layout.DESIGN.x


func render(control):
	s = army.state
	p = control.current
	if p.id in ["train", "inn"]:
		# 柜台应答时保留问价时的金钱和光标。客栈淡出后再收起两个小窗。
		var choosing: bool = not p.rows.is_empty()
		if ui.inn.counter if p.id == "inn" else (choosing or ui.training.line in [0x99, 0x41, 0x9c, 0x9d]):
			var bounds: Rect2 = ui.ui.box.choice_bounds()
			_dialogue_choices(bounds, ["是", "否"], choosing, 2, true)
			var x := bounds.end.x - 227.
			var y: float = bounds.position.y - ui.ui.box.cash_offset()
			frame(x, y, 227, 70)
			text(x + 20, y + 35, 54, "金", 27, DIM)
			text(x + 74, y + 35, 131, p.extra.cash, 27, WHITE, 2)
		return
	if p.extra.has("greeting"):
		# 编成所的第四、五项向上扩展，保留原字号和与对白对齐的底边。
		var bounds: Rect2 = ui.ui.box.choice_bounds(227.)
		if p.rows.size() > 3:
			bounds = bounds.grow_side(SIDE_TOP, 42. * (p.rows.size() - 3) * ui.ui.box.scale.x)
		_dialogue_choices(bounds, p.rows, true, maxi(4, p.rows.size()))
		return
	if p.extra.get("story", false) or p.extra.get("record_question", false):
		# 右侧选项框与对白框等高，保留说话人和整页台词。
		if ui.visible_letters() < 0:
			_dialogue_choices(ui.ui.box.choice_bounds(p.extra.get("choice_width", 0.)), p.rows)
		return
	if ui.combat:
		if p.id == "inspect":
			ui.ui.battlefield.show_units(0)
			ui.cover_window(Color.BLACK)
			detail(p.extra.units[p.pos].id, p.extra.units[p.pos])
		else:
			battle()
		return
	ui.cover_window(Color(0, 0, 0, .4))
	if ui.pages[0].id == "market":
		market()
		return
	if ui.counter_list():
		counter_list()
		return
	if p.extra.has("march_spell"):
		Guide.march_target(self, p.extra.march_spell)
		return
	if p.id == "march_map":
		ui.march_map.draw(ui, self)
		return
	if p.id == "enemy_book":
		enemy_book()
		return
	if p.id == "enemy_detail":
		var enemy: Dictionary = p.extra.units[p.pos]
		detail(enemy.id, enemy)
		return
	if p.id == "slots":
		records()
		return
	elif p.id == "officer":
		detail(p.extra.ids[p.pos])
	elif p.id in ["confirm", "notice"]:
		if ui.pages.size() > 1 and ui.pages[-2].id == "slots":
			var saved := p
			p = ui.pages[-2]
			records()
			p = saved
		ui.cover_window(Color(0, 0, 0, .52))
		frame(310, 205, 660, 105)
		text(340, 258, 600, ui.info if p.id == "notice" else p.title, 30, WHITE, 1)
		choices(Rect2(494, 327, 292, 67 * p.rows.size() + 28), p.rows, p.pos)
		return
	elif p.id == "difficulty":
		difficulty_panel(p.pos, ui.fight.difficulty, ui.info)
		return
	elif p.id in ["config", "settings", "mapping"]:
		if not ui.home_load and not compact_settings:
			commands()
		settings()
	elif (
		p.id in ["root", "team", "arts", "members", "order"]
		and (p.id != "members" or p.extra.ids == s.order)
		and ui.pages[0].id == "root"
	):
		overview()
	elif p.id in ["packs", "bag", "item", "pass_item", "item_count", "fit_item", "treasure_slot"]:
		inventory()
		return
	elif p.id == "magic" and p.extra.spells[p.pos] in range(21,31):
		Guide.march_menu(self)
	elif p.id in ["equip", "wear", "magic"]:
		commands()
		if p.id in ["equip", "wear"]:
			equipment()
		else:
			magic()
	else:
		facility()
	if ui.info and p.id not in ["equip", "wear", "magic"]:
		msg(ui.info, 648)


func _dialogue_choices(bounds: Rect2, rows: Array, active := true, cap := 8, pinned := false):
	choice_scale = ui.ui.box.scale.x
	choices(bounds, rows, p.pos, active, cap, 27 if cap in [4, 5] else 30, pinned)
	choice_scale = 1.


func resources():
	frame(982, 478, 198, 182)
	frame(1010, 449, 142, 58)
	text(1022, 478, 66, "历练", 26, DIM)
	text(1088, 478, 48, s.level, 26, WHITE, 2)
	for i in 2:
		text(994, 548 + i * 66, 60, ["经验", "金钱"][i], 26, DIM)
		text(1064, 548 + i * 66, 104, [s.xp, s.gold][i], 26, WHITE, 2)


func commands():
	var rows: Array = ui.pages[0].rows if ui.pages[0].id == "root" else ui.COMMANDS
	choices(
		RIGHT,
		rows,
		p.pos if p.id == "root" else ui.command,
		p.id == "root",
		rows.size(),
		28 if rows.size() > 9 else 30
	)
	resources()


func member_label(id: int) -> String:
	return army.who(id) + ("★" if id == s.advisor else "")


static func order_preview(order: Array, placed: Array) -> Array:
	# 夫人不出现在待选栏。排到她的固定位置时先列出同行位，下一名部将排在她之后。
	var slot := order.find(Army.LADY)
	if slot < 0 or slot > placed.size():
		return placed
	var preview := placed.duplicate()
	preview.insert(slot, Army.LADY)
	return preview


func order_column(x: int, title: String, ids: Array, selectable: bool):
	frame(x, 263, 395, 367)
	var count := maxi(8, s.order.size() + 1)
	for i in range(-1, ids.size()):
		var r := row(Rect2(x + 13, 276, 369, 341), i + 1, count)
		var y := r.get_center().y
		if i < 0:
			text(x + 36, y, 130, title, 26, DIM)
			text(x + 168, y, 207, "兵力", 26, DIM, 2)
			continue
		var id: int = ids[i]
		var hp: int = army.member(id).hp
		var tint := WHITE if army.standing(id) or id == army.LADY else DIM
		text(x + 36, y, 128, member_label(id), 28, tint)
		text(x + 168, y, 207, "同行" if id == army.LADY else "%d/%d" % [hp, army.maximum(id)], 28, tint, 2)
		if selectable and p.pos == i:
			cursor(x + 14, y)


const Progress = preload("res://game/story/story_progress.gd")


func place_name(state: Dictionary, entry: Dictionary) -> String:
	if state.flags.has("east") and state.flags.east.stage not in preload("res://game/wu/east_state.gd").SIX:
		if entry.code == "69":
			return "临沮小路"
		if state.flags.east.stage == "mai":
			return entry.name.replace("新野","麦城")
		return entry.name.replace("柴桑","建业")
	return entry.name


func chapter_label(state: Dictionary) -> String:
	const East = preload("res://game/wu/east_state.gd")
	var at := East.stage(state)
	if at:
		return "第六章" if at in East.SIX else "第七章"
	var n: int = clampi(state.chapter, 1, 6) - 1
	if n == 0 and not state.flags.has(Progress.STAGES[n]):
		return "自由探索"
	return chapter_number(n + 1)


func chapter_number(chapter: int) -> String:
	return "第" + "一二三四五六"[chapter - 1] + "章"


func stage_name(state: Dictionary) -> String:
	const East = preload("res://game/wu/east_state.gd")
	var at := East.stage(state)
	if at:
		return "平定中原" if at in East.SIX else ("天下一统" if at == "done" else "平定江东")
	# 每份存档独立读取本章阶段。只显示地名，不把将来发生的事写进菜单。
	var book = ui.ui.campaign
	var lists: Array = [
		book.Chapter.GOALS, book.Two.GOALS, book.Three.GOALS, book.Four.GOALS, book.Five.GOALS, book.Six.GOALS
	]
	var n: int = clampi(state.chapter, 1, 6) - 1
	var stage: int = state.flags.get(Progress.STAGES[n], -1)
	if stage < 0 or stage >= lists[n].size():
		return ""
	var label: String = lists[n][stage]
	return label.get_slice(" · ", 0) if label.contains(" · ") else ""


func overview():
	if compact_overview:
		_handheld_overview()
		return
	frame(100, 60, 867, 600)
	var id: int = army.leader()
	face(180, 108, id, 134)
	text(332, 143, 115, "大将", 30, DIM)
	text(332, 210, 230, member_label(id))
	if p.id == "order":
		commands()
		choices(TEAM, ui.pages[1].rows, 0, false)
		var done: bool = p.extra.waiting.is_empty()
		var placed: Array = s.order if done else order_preview(s.order, p.extra.placed)
		if done:
			frame(130, 263, 395, 367)
			text(150, 417, 355, "队列已排好", 30, GOLD, 1)
			text(150, 478, 355, "确认返回地图", 26, WHITE, 1)
		else:
			text(537, 143, 210, "选择第 %d 位" % (placed.size() + 1), 26, GOLD, 2)
			if not p.extra.placed.is_empty():
				text(555, 210, 192, "取消可撤回", 26, DIM, 2)
			elif s.form:
				text(555, 210, 192, army.formation(), 26, DIM, 2)
			order_column(130, "待选", p.extra.waiting, true)
		order_column(541, "已排", placed, false)
		return
	if p.id == "root":
		text(548, 144, 392, chapter_label(s) + " · " + place_name(s,ui.host.maps[ui.host.index]), 26, GOLD, 2)
		# 仅显示已有线索中的地点，避免把结局、未加入角色或隐藏物品写在菜单里。
		var clue: String = ui.ui.campaign.goal()
		if clue.contains(" · "):
			clue = clue.get_slice(" · ", 0)
		elif s.chapter != 1 and not s.flags.has("east"):
			clue = ""
		if clue:
			text(520, 208, 420, "线索　" + clue, 26, DIM, 2)
	frame(180, 276, 524, 354)
	for i in s.order.size():
		var k: int = s.order[i]
		var hp: int = army.member(k).hp
		var row_height := 326. / maxi(7, s.order.size())
		var y := 290 + roundi((i + .5) * row_height)
		var escort: bool = k == army.LADY
		text(
			233,
			y,
			188,
			("" if army.standing(k) or escort else "：") + member_label(k),
			30,
			WHITE if army.standing(k) or escort else DIM
		)
		var cap: int = army.maximum(k) if not escort else 1
		var ink := WHITE if escort or hp * 2 > cap else (RED if hp * 4 <= cap else GOLD)
		text(
			435,
			y,
			244,
			"同行" if escort else ("阵亡" if not army.standing(k) else "%d / %d" % [hp, cap]),
			30,
			ink,
			2
		)
		if p.id == "members" and p.pos == i:
			cursor(203, y)
	text(768, 293, 122, "军师", 30, DIM, 1)
	if s.advisor:
		face(763, 330, s.advisor, 134)
		text(716, 487, 226, army.who(s.advisor), 30, WHITE, 1)
	else:
		text(716, 397, 226, "未任命", 26, DIM, 1)
	text(723, 541, 44, "谋", 30, DIM)
	text(771, 541, 167, "%d/%d" % [army.available(), army.capacity()], 30, WHITE, 2)
	text(715, 596, 223, army.formation(), 30, WHITE, 2)
	commands()
	var team: bool = ui.pages.size() > 1 and ui.pages[1].id in ["team", "arts"]
	if team:
		var sub: Dictionary = ui.pages[1]
		choices(TEAM, sub.rows, sub.pos, p.id == sub.id)
	if p.id == "members":
		var title: String = {"部将": "查看部将", "装备": "为谁装备？"}.get(p.title, p.title)
		text(508, 174, 239 if team else 421, title, 26, GOLD, 2)


func _handheld_overview() -> void:
	var width := (phone_width if phone_width else roundi(Layout.span(ui.get_viewport_rect().size))) - 36
	var x := 640 - width / 2
	var right := x + width
	var leader: int = army.leader()
	frame(x, 18, width, 148)
	face(x + 19, 36, leader, 112)
	text(x + 152, 61, 160, "大将", 26, DIM)
	text(x + 152, 120, 180, member_label(leader))
	if ui.pages.size() > 1 and ui.pages[1].id in ["team", "arts"]:
		var sub: Dictionary = ui.pages[1]
		choices(Rect2(right - 211, 28, 196, 128), sub.rows, sub.pos, p.id == sub.id)
	elif p.id == "members":
		text(x + 333, 91, width - 361, p.title, 30, GOLD, 2)
	else:
		var chapter: String = chapter_label(s) + " · " + place_name(s,ui.host.maps[ui.host.index])
		var clue: String = ui.ui.campaign.goal()
		clue = clue.get_slice(" · ", 0) if clue.contains(" · ") or s.chapter == 1 or s.flags.has("east") else ""
		text(x + 333, 61, width - 360, chapter, 27, GOLD, 2)
		if not clue.is_empty():
			text(x + 333, 120, width - 360, "线索　" + clue, 25, DIM, 2)
	var side_space := ceili((width + 36.) * .132) - 18 if ui.ui.touch.visible and not phone_width else 0
	var commands_x := right - 174 - side_space
	var rows: Array = ui.pages[0].rows
	choices(
		Rect2(commands_x, 178, 174, 390),
		rows,
		p.pos if p.id == "root" else ui.command,
		p.id == "root",
		rows.size()
	)
	var list_x := x + side_space
	var list_width := commands_x - list_x - 12
	frame(list_x, 178, list_width, 390)
	var body := Rect2(list_x + 14, 191, list_width - 28, 364)
	var count := maxi(1, s.order.size())
	var name_width := mini(200, roundi(list_width * .39))
	for i in s.order.size():
		var k: int = s.order[i]
		var hp: int = army.member(k).hp
		var escort := k == Army.LADY
		var area := row(body, i, count)
		var y := area.get_center().y - (12. if count <= 5 else 0.)
		var cap: int = army.maximum(k) if not escort else 1
		var color := WHITE if escort or hp * 2 > cap else (RED if hp * 4 <= cap else GOLD)
		if p.id == "members" and p.pos == i:
			cursor(area.position.x + 5, y)
		text(list_x + 44, y, name_width, ("" if army.standing(k) or escort else "：") + member_label(k))
		text(
			list_x + 50 + name_width,
			y,
			list_width - name_width - 78,
			"同行" if escort else ("阵亡" if not hp else "%d / %d" % [hp, cap]),
			30,
			color,
			2
		)
		if count <= 5 and not escort:
			gauge(
				Rect2(list_x + 44, y + 24, list_width - 72, 11),
				float(hp) / maxi(cap, 1),
				Color(config.palette[0x25])
			)
	frame(x, 580, width, 124)
	var cell := (width - 44) / 3
	var advisor: String = army.who(s.advisor) if s.advisor else "未任命"
	var keys := ["军师", "谋略", "阵形", "历练", "经验", "金钱"]
	var values := [
		advisor, "%d/%d" % [army.available(), army.capacity()], army.formation(), s.level, s.xp, s.gold
	]
	for i in 6:
		var left := x + 22 + (i % 3) * cell
		var y := 616 + (i / 3) * 51
		text(left, y, 65, keys[i], 25, DIM)
		text(left + 70, y, cell - 84, values[i], 26, WHITE, 2)


func book_sprite(unit: Dictionary, x: int, y: int, scale: int):
	# 沿用战斗图，己方朝右，敌方朝左。
	var width := 16 * scale
	ui.draw_texture_rect_region(
		_unit_sheet(unit).flat, Rect2(x, y, width if unit.side else -width, width), Rect2(64, 0, 16, 16)
	)


const BOOK_ATTRIBUTES := ["strength", "ap", "iq", "ac", "speed", "sp"]
const BOOK_ATTRIBUTE_LABELS := ["武力", "攻击", "智力", "防御", "速度", "谋略"]
const BOOK_TERRAIN := ["平地", "山地", "森林", "水域", "无"]


func enemy_book() -> void:
	var units: Array = p.extra.units
	var count: int = ui.list_page_size()
	var page: int = p.pos / count
	var total := ceili(float(units.size()) / count)
	_draw_book_index(units, page, count, total)
	var unit: Dictionary = units[p.pos]
	frame(426, 56, 770, 608)
	if unit.is_empty():
		_draw_locked_unit()
		return
	_draw_book_header(unit)
	_draw_book_stats(unit)
	Gallery.summary(self, unit)
	line(466, 594, 687)
	var reply := "确认看动作与掉落"
	text(466, 627, 687, ("上下选择　　左右翻页　　" if total > 1 else "上下选择　　") + reply, 25, DIM, 1)


func _draw_book_index(units: Array, page: int, count: int, total: int) -> void:
	var found: int = p.extra.positions.size()
	frame(84, 56, 326, 608)
	text(110, 106, 146, p.title, 33, GOLD)
	text(258, 106, 126, "%d/%d" % [found, units.size()], 26, GOLD if found == units.size() else WHITE, 2)
	ui.draw_rect(Rect2(110, 145, 274, 4), RULE)
	if found:
		ui.draw_rect(Rect2(110, 145, 274. * found / units.size(), 4), GOLD)
	for i in range(page * count, mini((page + 1) * count, units.size())):
		var y := 187 + i % count * 54
		var selected: bool = i == p.pos
		if selected:
			ui.draw_rect(Rect2(107, y - 25, 280, 50), Color("484036"))
			cursor(114, y)
		var unlocked: bool = not units[i].is_empty()
		text(136, y, 54, "%03d" % (i + 1), 23, GOLD if selected else DIM, 1)
		if unlocked:
			book_sprite(units[i], 201, y - 23, 3)
		text(259, y, 120, p.rows[i], 28, GOLD if selected else (WHITE if unlocked else DIM))
	line(110, 594, 274)
	if total > 1:
		pager(247, 627, count, 138)
	else:
		text(160, 627, 174, "1 / 1", 25, DIM, 1)


func _draw_locked_unit() -> void:
	text(466, 202, 687, "第 %03d 号" % (p.pos + 1), 27, DIM, 1)
	text(466, 293, 687, "？？？", 52, GOLD, 1)
	line(683, 364, 256)
	text(466, 423, 687, "尚未收录", 30, WHITE, 1)
	text(466, 482, 687, p.extra.get("locked_hint", "武将入队或战胜敌将后收录。"), 26, DIM, 1)
	line(466, 594, 687)
	text(466, 627, 687, "上下选择　　左右翻页", 25, DIM, 1)


func _draw_book_header(unit: Dictionary) -> void:
	var ally: bool = unit.side == 0
	unit_face(466, 94, unit, 144, false)
	text(644, 119, 246, p.rows[p.pos], 36, GOLD)
	if ally:
		var state_text: String = "我军 · " + unit.status
		if unit.has("defeated"):
			state_text += "　战胜 %d 次" % unit.defeated.wins
		text(801, 119, 352, state_text, 26, DIM, 2)
		text(644, 173, 128, "历练", 24, DIM)
		if unit.has("defeated"):
			text(774, 173, 69, unit.level, 26, WHITE)
			text(846, 173, 307, "上次战胜于" + unit.defeated.place, 24, DIM, 2)
		else:
			text(774, 173, 379, unit.level, 26, WHITE, 2)
	elif unit.has("wu_id"):
		text(644, 173, 128, "战役", 24, DIM)
		text(774, 173, 379, "伐吴", 26, WHITE, 2)
	else:
		text(913, 119, 240, "战胜 %d 次" % unit.wins, 26, DIM, 2)
		text(644, 173, 128, "最近战胜", 24, DIM)
		text(774, 173, 379, chapter_number(unit.chapter) + " · " + unit.place, 26, WHITE, 2)
	text(644, 222, 128, "兵力上限" if ally else "初始兵力", 24, DIM)
	text(780, 222, 373, unit.max_hp, 30, WHITE, 2)
	line(466, 267, 687)


func _draw_book_stats(unit: Dictionary) -> void:
	for i in BOOK_ATTRIBUTES.size():
		var x := 466 + (i % 2) * 359
		var y := 306 + i / 2 * 50
		var value: int = unit[BOOK_ATTRIBUTES[i]]
		text(x, y, 66, BOOK_ATTRIBUTE_LABELS[i], 26, DIM)
		text(x + 68, y, 60, value, 26, WHITE, 2)
		ui.draw_rect(Rect2(x + 144, y - 6, 180, 12), RULE)
		ui.draw_rect(Rect2(x + 144, y - 6, 180 * minf(value / 255., 1.), 12), Color("e7a24a"))
	line(466, 445, 687)


# 显示下一次物理攻击命中后的会心概率。图鉴使用所展示的装备，不能读取上一战的阵法。
func critical_text(id: int, a: Dictionary) -> String:
	return critical_percent(critical_rate(id, a))


func critical_percent(rate: float) -> String:
	return ("%.2f" % (rate * 100.)).trim_suffix(".00") + "%"


func critical_rate(id: int, a: Dictionary) -> float:
	var side := int(a.get("side", 0))
	var live_battle: bool = ui.combat and a.has("weaponId")
	if (
		not live_battle
		and side == 0
		and id == 11
		and army.state.flags.has("changban")
		and not a.get("shared", false)
	):
		return 1.
	if ui.fight.forced_critical(id, side, live_battle):
		return 1.
	if live_battle:
		if a.crit > 0:
			return mini(8, army.db.rules.critChance[a.crit]) / 8.
		return ui.fight.first_critical_rolls(a) / 256.
	var weapon: int = a.gear[0] if a.has("gear") else army.worn(id, 0)
	var form := 0
	if (
		side == 0
		and not a.get("shared", false)
		and army.state.form == 7
		and id in army.Deployment.battle_ids(army.state, -1)
	):
		form = 7
	return ui.Battle.critical_rolls(a.speed, 0 if side else weapon, form) / 256.


func detail_values(stats: Dictionary, sp: int, inspecting: bool) -> Array:
	return [
		stats.strength,
		stats.iq,
		ui.fight.combat_speed(stats) if inspecting else stats.speed,
		ui.fight.combat_attack(stats) if inspecting else stats.ap,
		ui.fight.combat_defense(stats) if inspecting else stats.ac,
		sp
	]


func detail(id: int, unit := {}):
	var height: float = ui.get_viewport_rect().size.y / ui.get_global_transform().get_scale().y
	row_spacing = clampf(height / 720., 1., 1.5)
	var enemy: bool = not unit.is_empty() and unit.side == 1
	# 地方巡兵与东征将领沿用原动作，兵器类别和计策以出战时的配置为准。
	var raw: Dictionary = unit if enemy and unit.has("enemyMagic") and unit.has("weapon") else army.officer(id)
	var stats: Dictionary = army.stats(id) if unit.is_empty() else unit
	var hp: int = unit.hp if not unit.is_empty() else army.member(id).hp
	var maximum: int = unit.max_hp if not unit.is_empty() else army.maximum(id)
	frame(79, 43, 336, 326)
	frame(431, 43, 380, 326)
	frame(825, 43, 375, 326)
	if unit.has("wu_id"):
		unit_face(100, 64, unit, 140, false)
	else:
		face(100, 64, id, 140, false, enemy)
	text(252, 96, 150, unit.get("title", army.who(id)), 30, GOLD, 1)
	var subtitle: String = "敌军" if enemy else "历练 %d" % s.level
	var collected: bool = p.id == "enemy_detail"
	if collected:
		subtitle = "东征" if unit.has("wu_id") else (chapter_number(unit.chapter) if enemy else "历练 %d" % unit.level)
	elif enemy and p.id == "inspect":
		subtitle = "敌军 %d/%d" % [p.pos + 1, p.rows.size()]
	text(261, 169, 124, subtitle, 26, WHITE, 1)
	if p.id == "inspect":
		var effects := _unit_effect_list(unit)
		if not effects.is_empty():
			battle_label(80, 21, "状态　" + effects, 24, GOLD, 1, 1120)
	var archived: bool = collected and not enemy and unit.status in ["离队", "阵亡", "收录"]
	text(100, 235, 136, "兵力上限" if archived else "兵力", 26, DIM)
	text(215, 235, 179, str(maximum) if archived else "%d/%d" % [hp, maximum], 26, WHITE, 2)
	if collected:
		text(100, 280, 96, "地形", 26, DIM)
		text(207, 280, 187, BOOK_TERRAIN[raw.terrain], 26, WHITE, 2)
		text(100, 325, 96, "会心", 26, DIM)
		text(207, 325, 187, critical_text(id, stats), 26, WHITE, 2)
	else:
		text(100, 280, 155, "武器类型", 26, DIM)
		text(265, 280, 129, army.WEAPONS[raw.weapon], 26, WHITE, 2)
		if p.id == "inspect":
			var tier: int = 5 if ui.fight.forced_critical(id, unit.side) else unit.crit
			var factor: float = army.db.rules.critical[tier] / 256.
			var info := "会心%d档 %.2f倍 %s%s" % [tier, factor, "维持" if tier == 5 else "升档", critical_text(id, stats)]
			text(100, 325, 294, info, 20, GOLD if tier else WHITE, 1)
		else:
			text(100, 325, 100, "地形", 26, DIM)
			text(174, 325, 50, ["平", "山", "林", "水", "--"][raw.terrain], 26)
			text(230, 325, 64, "会心", 26, DIM)
			text(296, 325, 98, critical_text(id, stats), 24, WHITE, 2)
	var sp: int = unit.sp if enemy or collected else 1 + stats.iq * s.tp / 256
	var values := detail_values(stats, sp, p.id == "inspect")
	for i in values.size():
		var y := 87 + i * 47
		text(451, y, 65, ["武力", "智力", "速度", "攻击", "防御", "谋略"][i], 26, DIM)
		text(514, y, 65, values[i], 26, WHITE, 2)
		ui.draw_rect(Rect2(596, page_y(y) - 8, 195, 16), Color("4e4b4b"))
		ui.draw_rect(Rect2(596, page_y(y) - 8, 195 * minf(1., values[i] / 255.), 16), Color("e7a24a"))
	if collected:
		Gallery.detail(self, unit, raw)
	else:
		_detail_gear(id, unit, enemy)
		_detail_skills(id, unit, raw, enemy, false)
	row_spacing = 1.


func _detail_gear(id: int, unit: Dictionary, enemy: bool) -> void:
	text(845, 76, 335, "当前装备", 28, GOLD, 1)
	var slots: Array = unit.gear if enemy else army.gear(id)
	# 长坂坡临时借用的枪只存在于战斗单位上。
	if not enemy and p.id == "inspect":
		slots[0] = unit.weaponId
	for index in GEAR_NAMES.size():
		var item_id: int = slots[index]
		var y := 117 + index * 42
		text(846, y, 96, GEAR_NAMES[index], 24, DIM)
		text(948, y, 128, army.item(item_id).name if item_id else "无", 24)
		if not item_id:
			continue
		var bonus := _gear_bonus(slots, index, item_id)
		text(1083, y, 96, bonus, 24, DIM, 2)


func _gear_bonus(slots: Array, index: int, item_id: int) -> String:
	if index < Army.TREASURE:
		return ("防+" if index else "攻+") + str(army.item(item_id).power)
	if item_id in Army.MOUNT_SPEED:
		var speed: int = Army.MOUNT_SPEED[item_id]
		return "速+%d" % speed if speed == army.mount_speed(slots) else "不叠加"
	return _treasure_hint(item_id, true, "")


func _treasure_hint(item_id: int, compact: bool, fallback: String) -> String:
	match item_id:
		Army.MENGDE_BOOK:
			return "智+20" if compact else "宝物　智力 +20"
		Army.TWIN_SWORDS:
			return "追击" if compact else "宝物　单体击破后以原招连续追击，反击除外"
		Army.SPEED_BOOTS:
			return "速+20" if compact else "宝物　战斗速度 +20"
		Army.XIANG_YU_GLOVES:
			return ("攻+%d" if compact else "宝物　攻击 +%d") % Army.GLOVES_AP
	return fallback


func _detail_skills(id: int, unit: Dictionary, raw: Dictionary, enemy: bool, collected: bool) -> void:
	var skills := []
	var forms := []
	for spell_id in raw.enemyMagic if enemy else (unit.skills if collected else army.skills(id)):
		if spell_id == 0 or spell_id >= army.db.spells.size():
			continue
		var category := forms if spell_id >= 21 and spell_id <= 30 else skills
		var spell_name: String = army.spell(spell_id).name
		if not category.has(spell_name):
			category.append(spell_name)
	if enemy and p.id == "inspect":
		_enemy_lessons(79, 336, "习得计策", skills)
		_enemy_lessons(431, 380, "习得阵法", forms)
		_enemy_drops(p.extra.get("drops"), p.pos)
	else:
		lessons(79, 732, "习得计策", skills, 5)
		lessons(825, 375, "习得阵法", forms, 2)
	if p.rows.size() > 1:
		cursor(57, 360, "left", 12, 21)
		cursor(1209, 360)


func _enemy_column(x: int, width: int, caption: String) -> void:
	frame(x, 385, width, 291)
	text(x, 419, width, caption, 30, GOLD, 1)
	line(x + 23, 442, width - 46)


# 三栏都按同一组行距排版。每将最多六个法术位、六个普通掉落位。
func _enemy_row(index: int, count: int) -> int:
	var pitch := mini(52, 180 / maxi(1, count - 1))
	return 556 + (2 * index - count + 1) * pitch / 2


func _enemy_lessons(x: int, width: int, caption: String, entries: Array) -> void:
	_enemy_column(x, width, caption)
	if entries.is_empty():
		text(x, 556, width, "暂未习得", 26, DIM, 1)
	for i in entries.size():
		text(x, _enemy_row(i, entries.size()), width, entries[i], 26, WHITE, 1)


func _drop_percent(rate: float) -> String:
	return "%.2f%%" % (rate * 100.)


func _enemy_drops(preview: Battle.DropPreview, slot: int) -> void:
	_enemy_column(825, 375, "本将掉落（玉玺×2）" if preview and preview.seal_active else "本将掉落")
	if not preview or preview.by_slot.is_empty():
		text(825, 556, 375, "本战无掉落", 26, DIM, 1)
		return
	var items := preview.by_slot[slot].items
	if items.is_empty():
		text(825, 556, 375, "无", 26, DIM, 1)
	var index := 0
	for item in items:
		var y := _enemy_row(index, items.size())
		text(862, y, 180, army.item(item).name, 26)
		text(1053, y, 110, _drop_percent(items[item]), 26, GOLD, 2)
		index += 1

	# 北伐补判属于全队，列在三栏下方，不改变切换武将时的面板位置。
	if preview.late_rate > 0.:
		var margin := 50 if row_spacing > 1. else 0
		text(24 + margin, 697, 144, "全队额外掉落", 22, GOLD, 1)
		text(180 + margin, 697, 240, "普通掉落全空时才判定", 22, DIM, 1)
		text(430 + margin, 697, 120, "每件 " + _drop_percent(preview.late_rate), 22, GOLD, 1)
		var names := PackedStringArray()
		for item in Battle.LATE_GEAR:
			names.append(army.item(item).name)
		text(564 + margin, 697, 696 - 2 * margin, "　".join(names), 22, WHITE, 1)


func lessons(x: int, w: int, caption: String, entries: Array, columns: int):
	frame(x, 385, w, 291)
	text(x, 422, w, caption, 30, GOLD, 1)
	if entries.is_empty():
		text(x, 550, w, "暂未习得", 26, DIM, 1)
	var width: float = (w - 30.) / columns
	var pitch := mini(43, 184 / maxi(1, (entries.size() - 1) / columns))
	var single: bool = entries.size() <= columns
	var left: float = x + 15 + (columns - entries.size()) * width * .5 if single else x + 15
	for i in entries.size():
		text(
			left + width * (i % columns),
			550 if single else 463 + (i / columns) * pitch,
			width - 6,
			entries[i],
			26,
			WHITE,
			1
		)


func item_hint(item_id: int) -> String:
	var item: Dictionary = army.item(item_id)
	var slot: int = army.slot(item_id)
	if slot in [0, 1, 2, 3]:
		return item.name + "　基础" + ("攻击" if slot == 0 else "防御") + " +%d" % item.power
	if item_id == 0x6c and army.state.flags.get("spring_water", false):
		return item.name + "　已盛满高老庄的泉水，带回给黄石公"
	if item_id == Army.Items.RAIN_BOOK and army.state.flags.has("east"):
		return item.name
	if STORY_ITEM_HINTS.has(item_id):
		return item.name + "　" + STORY_ITEM_HINTS[item_id]
	if item_id in [0x58, 0x5b]:
		return "战斗中攻击，会心升一档，最高五档"
	if army.Items.is_cast(item_id):
		return "战斗中使用"
	if item_id in HEALING_HINTS:
		return "恢复 %d 兵力" % HEALING_HINTS[item_id]
	if item_id == 98:
		return "复活阵亡武将，恢复 400 兵力"
	if item_id in [95, 96, 97]:
		return "恢复 30 点谋略值"
	if item_id == 94:
		return "暂时避开野外敌军"
	if item_id in [92, 93]:
		return "在野外扎营休息"
	if item_id in army.MOUNT_SPEED:
		return "宝物　战斗速度 +%d　马匹加速只取最高值" % army.MOUNT_SPEED[item_id]
	return _treasure_hint(item_id, false, item.name)


func caption(label: String):
	frame(100, 593, 867, 67)
	text(127, 627, 813, ui.info if ui.info else label, 26, GOLD if ui.info else WHITE)


# 试穿时连同武器一起计算会心，不能取身上仍穿戴的武器。
func equipment_stats(id: int, rows: Array) -> Dictionary:
	var a: Dictionary = army.stats(id, rows)
	a.gear = army.gear_slots(rows)
	a.critical = critical_rate(id, a)
	return a


func equipment_profile(id: int, a: Dictionary, preview: Dictionary):
	text(128, 105, 144, army.who(id), 30, GOLD, 1)
	if ui.can_switch_wearer():
		cursor(121, 105, "left")
		cursor(267, 105)
	text(300, 105, 65, "擅长", 26, DIM)
	text(369, 105, 148, army.WEAPONS[army.officer(id).weapon] + "类", 26, WHITE, 2)
	face(128, 185, id, 144)
	var hp: int = army.member(id).hp
	var maximum: int = army.maximum(id)
	text(128, 383, 144, "兵力", 26, DIM, 1)
	text(112, 448, 176, "%d/%d" % [hp, maximum], 26, WHITE, 1)
	var bar := Rect2(128, 507, 144, 12)
	ui.draw_rect(bar, Color("525154"))
	gauge(bar, float(hp) / maxi(1, maximum), Color("fc5fac"))
	var keys := ["strength", "iq", "speed", "ap", "ac", "critical"]
	for i in keys.size():
		var y := 188 + 65 * i
		var key: String = keys[i]
		var before = a[key]
		var after = preview.get(key, before)
		var label := critical_percent(before) if key == "critical" else str(before)
		var tint := WHITE
		if before != after:
			label += "→" + (critical_percent(after) if key == "critical" else str(after))
			tint = RED if after < before else Color("86de94")
		text(300, y, 64, ["武力", "智力", "速度", "攻击", "防御", "会心"][i], 26, DIM)
		text(370, y, 147, label, 26, tint, 2)


func pager(center: int, y: int, count: int, reach := 113):
	var page: int = p.pos / count + 1
	var pages := ceili(float(p.rows.size()) / count)
	cursor(center - reach + 19, y, "left")
	cursor(center + reach - 31, y)
	text(center - 73, y, 146, "%d / %d" % [page, pages], 25, DIM, 1)


func equipment():
	var id: int = p.extra.id
	var a := equipment_stats(id, army.loadout(id))
	var slots: Array = a.gear
	var preview: Dictionary = {}
	var note := ""
	frame(100, 60, 867, 517)
	ui.draw_rect(Rect2(543, 82, 2, 473), RULE)
	line(128, 149, 389)
	line(571, 149, 368)
	var list := Rect2(559, 155, 391, 390)
	if p.id == "equip":
		ui.draw_rect(Rect2(754, 89, 2, 32), RULE)
		for i in 2:
			var x := 571 + i * 184
			if p.pos == i:
				cursor(x + 5, 105)
			text(x + 16, 105, 152, ["最强装备", "全部卸下"][i], 26, WHITE, 1)
		note = "穿戴最强的可用装备" if p.pos == 0 else "卸下这位武将的全部装备"
		for i in GEAR_NAMES.size():
			var bounds := row(list, i, GEAR_NAMES.size())
			var y := bounds.get_center().y
			var k: int = slots[i]
			if p.pos == i + 2:
				cursor(574, y)
				note = item_hint(k) if k else ("每格可装备一件宝物" if i >= army.TREASURE else "选择" + GEAR_NAMES[i])
				if k in army.MOUNT_SPEED and army.MOUNT_SPEED[k] < army.mount_speed(slots):
					note = "已装备更快的马，战斗速度不叠加"
			text(599, y, 101, GEAR_NAMES[i], 26, DIM)
			text(702, y, 227, army.item(k).name if k else "无", 26, WHITE, 2)
	else:
		var index: int = p.extra.slot
		var current: int = slots[index]
		text(577, 105, 108, GEAR_NAMES[index], 26, GOLD)
		text(686, 105, 243, army.item(current).name if current else "无", 26, WHITE, 2)
		var first: int = p.pos / ui.WEAR_PAGE * ui.WEAR_PAGE
		for j in range(first, mini(first + ui.WEAR_PAGE, p.rows.size())):
			var bounds := row(list, j - first, ui.WEAR_PAGE + 1)
			if j == p.pos:
				cursor(574, bounds.get_center().y)
			text(600, bounds.get_center().y, 329, p.rows[j], 26)
		if p.rows.size() > ui.WEAR_PAGE:
			pager(755, 513, ui.WEAR_PAGE)
		var items: Array = army.equipment_options(id)
		var item: Array = items[p.extra.refs[p.pos]]
		var key: int = item[0]
		note = item_hint(key)
		if (
			index >= army.TREASURE
			and not current
			and p.extra.refs[p.pos] < army.loadout(id).size() + s.armory.size()
			and army.used_slots(id) >= army.LIMIT
		):
			note = "随身道具已满，装备宝物需要一格"
		elif not army.compatible(id, key):
			note += "　　　无法装备"
		else:
			preview = equipment_stats(id, army.replacement(slots, index, 0 if item[2] else key))
	equipment_profile(id, a, preview)
	caption(note)


func inventory():
	var menu: Dictionary = ui.pages[1]
	var selling: bool = ui.pages[0].id == "market"
	var top := SHOP_TOP if selling else 60
	var dy := SHOP_LIST_BOTTOM - 577 if selling else 0
	var groups: Array = menu.extra.groups
	var group: Dictionary = groups[menu.pos]
	var focused: bool = p.id != "packs"
	var active: bool = p.id in ["packs", "bag"]
	var selection: int = ui.pages[2].pos if focused else ui.packs.selection(menu)
	var items: Array = group.items
	var page: int = selection / ui.packs.PAGE
	var first: int = page * ui.packs.PAGE
	var total: int = ceili(float(items.size()) / ui.packs.PAGE)
	_draw_inventory_groups(menu, top, dy, focused)
	var height := 577 + dy - top
	frame(373, top, 807, height)
	var list := Rect2(390, top + 21, 773, height - 42)
	var hint := _inventory_hint(group, selection, focused, selling)
	if items.is_empty():
		var empty := "没有随身道具和装备"
		if group.id <= 0:
			empty = "暂无重要物品" if group.id < 0 else "辎重已空"
		text(399, list.get_center().y, 754, empty, 26, DIM, 1)
	for i in range(first, mini(first + ui.packs.PAGE, items.size())):
		var entry: Dictionary = items[i]
		var rect := row(list, i - first, ui.packs.PAGE)
		var y := rect.get_center().y
		var selected := focused and i == selection
		if selected:
			ui.draw_rect(rect, Color("484036"))
			if active:
				cursor(395, y)
		inventory_line(group.id, entry, y, selected, selling)
	frame(373, 593 + dy, 807, 67)
	if p.extra.has("sale"):
		_sale_quantity(p.extra.sale, 627 + dy)
		return
	var start := 592 if total > 1 else 400
	var notice: bool = group.id >= 0 and not ui.info.is_empty()
	text(start, 627 + dy, 1153 - start, ui.info if notice else hint, 26, GOLD if notice else WHITE)
	if total > 1:
		# 行军与出售共用同一位置。翻页键跟页码放在栏首，避免与取消键重合。
		text(429, 627 + dy, 113, "%d / %d" % [page + 1, total], 25, DIM, 1)
		cursor(411, 627 + dy, "left", 10, 17)
		cursor(560, 627 + dy, "right", 10, 17)
	if not active and not selling:
		inventory_options()


func _sale_quantity(sale: Dictionary, y: int):
	text(400, y, 136, "卖出数量", 26, WHITE)
	if sale.limit > 1:
		cursor(552, y, "left", 10, 17)
		cursor(812, y, "right", 10, 17)
	text(573, y, 228, "%d / %d" % [sale.count, sale.limit], 26, GOLD, 1)
	var hint := "向左选最多" if sale.count == 1 else "左右调整"
	if sale.limit < sale.stock:
		hint = "受金钱上限限制"
	else:
		hint += "　长按快调"
	text(840, y, 313, hint, 24, DIM, 2)


func _draw_inventory_groups(menu: Dictionary, top: int, dy: int, focused: bool) -> void:
	var groups: Array = menu.extra.groups
	frame(100, top, 258, 660 + dy - top)
	text(129, top + 44, 112, "道具", 32, GOLD)
	text(235, top + 44, 95, "合计", 24, DIM, 2)
	line(127, top + 79, 204)
	var divider := 531 + dy
	var members := Rect2(115, top + 90, 228, divider - (top + 90) - 5)
	for i in groups.size():
		var group: Dictionary = groups[i]
		var person: bool = group.id > 0
		var rect := (
			row(members, i, maxi(7, s.order.size()))
			if person
			else Rect2(115, divider + 10 + (i - s.order.size()) * 48, 228, 48)
		)
		var y := rect.get_center().y
		var selected: bool = i == menu.pos
		if selected:
			ui.draw_rect(rect.grow(-1), Color("484036"))
			if not focused:
				cursor(121, y)
		text(143, y, 100 if person else 128, group.label, 27, GOLD if selected else WHITE)
		var count: String = army.inventory_count(group.id) if person else str(group.items.size())
		text(248, y, 80, count, 24, GOLD if selected else DIM, 2)
	line(127, divider, 204)


func _inventory_hint(group: Dictionary, selection: int, focused: bool, selling: bool) -> String:
	var items: Array = group.items
	if p.id == "item_count":
		var source := "本格" if group.id > 0 else "辎重"
		return "%s现有 %d，转交后剩余 %d" % [source, p.extra.count, p.extra.count - p.rows[p.pos]]
	var hint := "选择道具"
	if group.id < 0:
		hint = "剧情对话中会提示使用信物，地图可直接查看"
	elif group.id == 0:
		hint = "选择物品，可交给队员携带或直接装备"
	if selling:
		hint = "重要物品不能出售" if group.id < 0 else "选择要卖出的物品，右侧为每件售价"
	if focused and selection >= 0 and selection < items.size():
		var entry: Dictionary = items[selection]
		hint = item_hint(entry.k)
		if (
			entry.worn >= 0
			and entry.k in army.MOUNT_SPEED
			and army.MOUNT_SPEED[entry.k] < army.mount_speed(army.gear(entry.id))
		):
			hint = "已佩戴更快的马，战斗速度不叠加"
		if selling and group.id >= 0 and not army.sale_price(entry.k):
			hint = "此物品不能出售"
	if group.id < 0:
		if not focused and not items.is_empty():
			hint = item_hint(items[selection].k)
	elif p.id == "item":
		match p.rows[p.pos]:
			"转交":
				hint = "交给其他队员随身携带" if group.id > 0 else "交给队员随身携带"
			"卸下":
				hint = "卸下后由本人携带，随身已满则放入辎重"
			"放入辎重":
				hint = (
					"放入全队共用的辎重，腾出随身位置"
					if items[selection].worn < 0 and items[selection].count == 1
					else "放入全队共用的辎重"
				)
			"丢弃":
				hint = "最近丢下的一件可在原地调查找回"
			"装备":
				hint = "选择队员直接装备" if group.id == 0 else "由" + group.label + "装备"
	return hint


func inventory_line(group: int, e: Dictionary, y: float, selected: bool, selling: bool):
	# 穿戴只在名称前标 E，所有名称共用同一条左边线。
	if e.worn >= 0:
		text(419, y, 34, "E", 25, GOLD, 1)
	text(470, y, 256, army.item(e.k).name, 29, GOLD if selected else WHITE)
	if group < 0:
		return
	if e.worn < 0:
		var right := 948 if selling else 1147
		text(right - 256, y, 256, "×%d" % e.count, 26, DIM, 2)
	if selling:
		var price: int = army.sale_price(e.k)
		text(984, y, 163, "%d 金" % price if price else "不收购", 24, WHITE if price else DIM, 2)


func inventory_options(in_shop := false):
	if not in_shop:
		ui.draw_rect(Rect2(373, 60, 807, 517), Color(0, 0, 0, .33))
	if p.id == "item_count":
		_draw_transfer_count()
		return
	var target: bool = p.id in ["pass_item", "fit_item"]
	var width := 430 if target else (376 if p.id == "treasure_slot" else 274)
	var height: int = 85 + 49 * p.rows.size()
	var left := 1148 - width
	var top := (637 - height) / 2
	if in_shop:
		# 在选中武将的对比数据下方固定展示，不遮盖一半表格。
		left = 591
		width = 562
		top = 167
		height = 280
	else:
		frame(left, top, width, height)
	text(left + 25, top + 36, width - 50, p.title, 27, GOLD)
	line(left + 25, top + 67, width - 50)
	for i in p.rows.size():
		var r := row(Rect2(left + 13, top + 72, width - 26, height - 85), i, p.rows.size())
		var y := r.get_center().y
		if i == p.pos:
			ui.draw_rect(r, Color("484036"))
			cursor(left + 21, y)
		var color := RED if p.rows[i] == "丢弃" else WHITE
		text(left + 46, y, width - 67, p.rows[i], 26, color)
		if target:
			var id: int = p.extra.ids[i]
			var note: String = army.inventory_count(id)
			if p.extra.get("use", false):
				note = "%d/%d" % [army.member(id).hp, army.maximum(id)]
			elif p.id == "fit_item":
				var slot: int = army.slot(p.extra.k)
				var slots: Array = army.gear(id)
				note = "暂无装备" if not slots[slot] else army.item(slots[slot]).name
				if slot == army.TREASURE:
					if p.extra.k in slots:
						note = "已有此宝物"
					elif 0 in slots.slice(slot) and army.used_slots(id) < army.LIMIT:
						note = "可装备"
					elif slots.slice(slot) == [0, 0]:
						note = "已满"
					else:
						note = "需替换"
				if not army.compatible(id, p.extra.k):
					note = "无法装备"
			elif p.extra.get("count", 1) > 1:
				var capacity := mini(p.extra.count, army.carry_capacity(id, p.extra.k))
				note = "可收 %d 件" % capacity if capacity else "已满"
			elif not army.can_carry(id, p.extra.k):
				note = "已满，留在辎重" if ui.pages[2].extra.id == 0 else "已满，转入辎重"
			text(left + 176, y, width - 204, note, 24, RED if note in ["已满", "无法装备"] else DIM, 2)


func _draw_transfer_count():
	# 弹窗居中于道具栏，给横屏右侧的虚拟确认键留出空间。
	const LEFT := 540
	var to: int = p.extra.to
	var maximum: int = p.rows.size()
	frame(LEFT, 193, 472, 251)
	text(LEFT + 31, 235, 206, p.title, 28, GOLD)
	text(LEFT + 238, 235, 203, "交给" + army.who(to) if to else "放入辎重", 26, WHITE, 2)
	line(LEFT + 28, 269, 416)
	text(LEFT + 36, 313, 125, "数量", 28, WHITE)
	if maximum > 1:
		cursor(LEFT + 177, 313, "left", 15, 24)
		cursor(LEFT + 404, 313, "right", 15, 24)
	text(LEFT + 226, 313, 144, "%d / %d" % [p.rows[p.pos], maximum], 32, GOLD, 1)
	line(LEFT + 28, 354, 416)
	var confirm := Rect2(LEFT + 28, 365, 201, 57)
	var cancel := Rect2(LEFT + 243, 365, 201, 57)
	ui.draw_rect(confirm, Color("484036"))
	cursor(confirm.position.x + 36, confirm.get_center().y)
	text(confirm.position.x, confirm.get_center().y, confirm.size.x, "确定", 27, GOLD, 1)
	text(cancel.position.x, cancel.get_center().y, cancel.size.x, "取消", 27, WHITE, 1)


func magic():
	var list: Array = p.extra.spells
	frame(100, 60, 867, 450)
	var first: int = p.pos / ui.MAGIC_PAGE * ui.MAGIC_PAGE
	for i in range(first, mini(list.size(), first + ui.MAGIC_PAGE)):
		var spell: Dictionary = army.spell(list[i])
		var y := 106 + 59 * (i - first)
		if i == p.pos:
			cursor(156, y)
		var current := Army.same_formation(list[i], s.form)
		text(189, y, 400, spell.name, 30, DIM if current else WHITE)
		if current:
			text(667, y, 205, "当前阵型", 26, GOLD, 2)
		else:
			text(667, y, 161, "消耗", 26, DIM)
			text(806, y, 66, spell.cost, 26, WHITE, 2)
	frame(100, 525, 867, 135)
	text(135, 566, 580, "军师　" + army.who(s.advisor))
	text(653, 566, 277, "谋　%d/%d" % [army.available(), army.capacity()], 26, WHITE, 2)
	var paged: bool = list.size() > ui.MAGIC_PAGE
	if paged:
		pager(828, 618, ui.MAGIC_PAGE)
	var hint: String = ui.info
	if not hint:
		hint = (
			"无需重复布阵"
			if Army.same_formation(list[p.pos], s.form)
			else Guide.march_hint(self, list[p.pos])
		)
	text(
		135,
		618,
		568 if paged else 800,
		hint,
		26,
		GOLD if ui.info else DIM
	)


func facility():
	if p.id == "shop":
		var h: int = 62 * p.rows.size() + 30
		var top: int = (720 - h) / 2
		frame(381, top - 96, 518, 81)
		text(400, top - 55, 480, p.title, 30, GOLD, 1)
		choices(Rect2(493, top, 294, h), p.rows, p.pos)
		return
	var paged: bool = p.rows.size() > ui.FACILITY_PAGE
	var top := 116 if paged else 143
	var height := 720 - 2 * top
	frame(167, top, 442, height)
	if p.id == "members":
		var id: int = p.extra.ids[p.pos]
		text(200, 173, 370, p.title, 27, GOLD)
		face(218, 203, id, 135)
		text(385, 269, 183, army.who(id))
		text(216, 394, 347, "兵力　%d/%d" % [army.member(id).hp, army.maximum(id)])
		text(216, 483, 347, "道具合计　" + army.inventory_count(id))
	else:
		var k: int
		if p.id == "offers":
			k = p.extra.goods[p.pos]
		elif p.id == "deposit":
			k = army.bag(p.extra.id)[p.pos][0]
		elif p.id == "withdraw":
			k = s.store[p.pos][0]
		text(205, 202, 356, p.title, 30, GOLD)
		text(205, 279, 356, "金钱　%d" % s.gold, 27)
		line(205, 329, 355)
		if k:
			var hint := item_hint(k)
			if ui.pixel and hint.length() > 14:
				var cut := hint.find("，", 6) + 1
				if cut < 7 or cut > 13:
					cut = 11
				text(205, 371, 370, hint.left(cut), 26)
				text(205, 411, 370, hint.substr(cut), 26)
			else:
				text(205, 391, 370, hint, 26)
			text(205, 474, 359, army.item(k).name, 26, DIM)
	var box := Rect2(630, top, 483, height)
	if not paged:
		choices(box, p.rows, p.pos)
		return
	frame(630, top, 483, height)
	var first: int = p.pos / ui.FACILITY_PAGE * ui.FACILITY_PAGE
	var list := Rect2(646, top + 13, 451, height - 86)
	for i in range(first, mini(first + ui.FACILITY_PAGE, p.rows.size())):
		var bounds := row(list, i - first, ui.FACILITY_PAGE)
		if i == p.pos:
			cursor(658, bounds.get_center().y)
		text(685, bounds.get_center().y, 373, p.rows[i], 30, GOLD if i == p.pos else WHITE, 1)
	line(656, top + height - 67, 431)
	pager(872, top + height - 36, ui.FACILITY_PAGE)


func records():
	var count: int = ui.PAGE_SIZE
	var page: int = p.pos / count
	frame(112, 9, 1056, 702)
	text(161, 43, 422, ui.info if ui.info else p.title, 32, Color("ebcb86"))
	if not ui.info:
		line(341, 42, 258)
	text(682, 43, 294, "当前难度　" + Difficulty.NAMES[ui.fight.difficulty], 26, WHITE, 1)
	text(983, 43, 145, "%d / %d" % [page + 1, ui.slots.size() / count], 26, DIM, 2)
	cursor(626, 43, "up", 28, 17)
	line(154, 681, 445)
	line(681, 681, 445)
	cursor(626, 682, "Cursor", 28, 17)
	for i in count:
		var slot: int = page * count + i
		var y := 69 + 197 * i
		var rect := Rect2(127, y, 1026, 193)
		var chosen: bool = slot == p.pos
		var color := Color("ebcb86") if chosen else WHITE
		if chosen:
			ui.draw_rect(rect, Color("4b3b22d2"))
			cursor(139, y + 97, "right", 18, 30)
		if i > 0:
			line(148, y - 3, 984)
		var data: Dictionary = ui.slots[slot]
		var empty := data.is_empty()
		text(172, y + (99 if empty else 21), 128, "存档 %d" % (slot + 1), 30, color)
		if empty:
			text(318, y + 99, 807, "记录损坏" if ui.slot_files[slot] else "空记录", 30, DIM, 1)
			continue
		_draw_record(data, y)


func _draw_record(data: Dictionary, y: int) -> void:
	var state: Dictionary = data.state
	var entry = ui.host.maps[ui.host.by_code[data.at[0]]]
	text(307, y + 21, 126, "等级 %d" % state.level, 27)
	var chapter := chapter_label(state)
	var label: String = chapter + " · " + place_name(state,entry)
	if entry.code in ["00", "01"] and chapter != "自由探索":
		var region := stage_name(state)
		if region:
			label = chapter + " · " + region + " · " + ("北部" if entry.code == "00" else "南部")
	if data.get("from_backup", false):
		label += " [备份]"
	text(439, y + 21, 420, label, 24, GOLD if data.get("from_backup", false) else DIM)
	text(878, y + 21, 256, data.time.left(19), 26, DIM, 2)
	var stride := mini(132, 984 / state.order.size())
	for index in state.order.size():
		var id: int = state.order[index]
		var x: int = 150 + index * stride
		face(x + (stride - 84) / 2, y + 42, id, 84)
		text(x, y + 143, stride, army.who(id), 24, WHITE, 1)
	var elapsed := "%02d:%02d" % [state.seconds / 3600, state.seconds / 60 % 60]
	var level := Difficulty.saved(data)
	var values := [state.xp, _record_tp(state), state.gold, elapsed, Difficulty.NAMES[level]]
	for index in RECORD_LABELS.size():
		var x: int = RECORD_COLUMNS[index]
		var width: int = RECORD_COLUMNS[index + 1] - x
		text(x, y + 175, 66, RECORD_LABELS[index], 26, GOLD)
		text(x + 78, y + 175, width - 86, values[index], 26)


# 同一条记录只需计算一次军师谋略，只计入已穿戴的装备。
func _record_tp(state: Dictionary) -> int:
	if not state.advisor:
		return 0
	var advisor: Dictionary = state.members[str(state.advisor)]
	if not army.March.standing(advisor):
		return 0
	var iq: int = army.stats(state.advisor, advisor.get("wear", [])).iq
	return maxi(0, 1 + iq * state.tp / 256 - state.spent)


static func shop_question(page: Dictionary) -> String:
	match page.id:
		"offers":
			return "您想买点什么？"
		"packs":
			return "要卖谁的物品？"
		"bag":
			return "重要物品不能出售" if page.extra.id < 0 else "您要卖哪一件？"
	return page.title


func _counter_frames():
	frame(100, SHOP_TOP, 451, SHOP_LIST_BOTTOM - SHOP_TOP)
	frame(564, SHOP_TOP, 616, SHOP_LIST_BOTTOM - SHOP_TOP)
	line(126, SHOP_TOP + 64, 399)
	line(590, SHOP_TOP + 64, 564)


# 列表中的对白、状态和两行操作共用商店的固定位置，换页时只替换内容。
func _counter_bar(summary: String, question: String, options: Array, selected_index: int):
	var confirming: bool = p.id == "confirm"
	var choices_box := SHOP_CHOICES
	frame(choices_box.position.x, choices_box.position.y, choices_box.size.x, choices_box.size.y)
	for i in options.size():
		var r := row(SHOP_CHOICE_ROWS, i, options.size())
		var y := r.get_center().y
		var selected := i == selected_index
		if selected:
			ui.draw_rect(r, Color("524735"))
		if selected and confirming:
			cursor(r.position.x + 8, y)
		text(r.position.x, y, r.size.x, options[i], 27, GOLD if selected else DIM, 1)
	var box := SHOP_DIALOGUE
	frame(box.position.x, box.position.y, box.size.x, box.size.y)
	text(box.position.x + 25, box.position.y + 33, 200, ui.pages[0].title, 26, GOLD)
	text(box.end.x - 256, box.position.y + 33, 224, summary, 26, WHITE, 2)
	draw_label(
		box.position.x + 25,
		box.position.y + 79,
		box.size.x - 50,
		chinese.display(question),
		26,
		WHITE,
		0,
		0,
		ui.visible_letters()
	)


func counter_list():
	var shop: Dictionary = ui.pages[0]
	var office: bool = shop.extra.get("office", false)
	var dismissing: bool = p.extra.get("dismissal", false)
	var summary := "已存 %d/64" % s.store.size()
	var action := "寄存" if p.id == "deposit" else "取回"
	var title := "随身物品" if p.id == "deposit" else "寄存物品"
	if p.id == "members":
		title = "在队武将"
		if office:
			action = shop.rows[shop.pos]
			if dismissing:
				title = "降将名册"
				summary = "降将 %d 人" % p.rows.size()
			else:
				if shop.pos != 2:
					title = "待命武将"
				summary = "在队 %d/%d" % [s.order.size(), Army.Deployment.limit(s)]
		else:
			action = "选择物品" if shop.pos == 0 else "交给武将"
	_counter_frames()
	text(141, SHOP_TOP + 34, 150, title, 27, DIM)
	if p.rows.size() > ui.FACILITY_PAGE:
		pager(408, SHOP_TOP + 34, ui.FACILITY_PAGE)
	var first: int = p.pos / ui.FACILITY_PAGE * ui.FACILITY_PAGE
	for i in range(first, mini(first + ui.FACILITY_PAGE, p.rows.size())):
		var y := SHOP_TOP + 96 + 48 * (i - first)
		var rect := Rect2(116, y - 23, 419, 46)
		if i == p.pos:
			ui.draw_rect(rect, Color("484036"))
			cursor(123, y)
		text(148, y, 365, p.rows[i], 27, GOLD if i == p.pos else WHITE)
		if dismissing:
			var member_id: int = p.extra.ids[i]
			var role := "军师" if s.advisor == member_id else ("在队" if member_id in s.order else "待命")
			text(387, y, 124, role, 26, GOLD if i == p.pos else DIM, 2)
	if p.id == "members":
		_counter_member(p.extra.ids[p.pos], office)
	else:
		var items: Array = s.store if p.id == "withdraw" else army.bag(p.extra.id)
		_counter_goods(items[p.pos][0])
	_counter_bar(summary, p.title, [action, "离开" if office and not dismissing else "返回"], 0)


func _counter_member(id: int, office: bool):
	var a: Dictionary = army.stats(id)
	text(613, SHOP_TOP + 34, 290, army.who(id), 27, GOLD)
	text(919, SHOP_TOP + 34, 222, "擅长　" + army.WEAPONS[army.officer(id).weapon] + "类", 26, DIM, 2)
	face(613, 122, id, 144)
	var values := [
		"%d/%d" % [army.member(id).hp, army.maximum(id)],
		army.inventory_count(id),
		army.LIMIT - army.used_slots(id)
	]
	for i in values.size():
		var y := 135 + i * 59
		text(802, y, 140, ["兵力", "道具合计", "随身余格"][i], 26, DIM)
		text(945, y, 196, values[i], 26, WHITE, 2)
	line(590, 304, 564)
	var stats := [a.strength, a.iq, a.speed, a.ap, a.ac]
	for i in stats.size():
		var x := 592 + 112 * i
		text(x, 352, 112, ["武力", "智力", "速度", "攻击", "防御"][i], 26, DIM, 1)
		text(x, 427, 112, stats[i], 27, WHITE, 1)
	if ui.pages[1].id == "withdraw":
		_counter_hint("取回　" + ui.pages[1].rows[ui.pages[1].pos])
	else:
		var items: Array = army.loadout(id) if office else army.bag(id)
		var names: Array = items.map(func(entry): return army.item(entry[0]).name)
		_counter_hint(("装备　" if office else "随身　") + ("无" if names.is_empty() else "　".join(names)))


func _counter_goods(item_id: int):
	_draw_recipient_header(false, "")
	for i in s.order.size():
		var y: int = SHOP_TOP + 90 + 43 * i
		var id: int = s.order[i]
		var owner: bool = p.id == "deposit" and p.extra.id == id
		if owner:
			ui.draw_rect(Rect2(580, y - 21, 584, 42), Color("484036"))
		text(613, y, 153, army.who(id), 26, GOLD if owner else WHITE)
		_draw_supply_offer(id, y, item_id)
	line(590, SHOP_LIST_BOTTOM - 80, 564)
	var held := 0
	for entry in s.store:
		if entry[0] == item_id:
			held += entry[1]
	text(613, SHOP_LIST_BOTTOM - 44, 310, army.item(item_id).name, 26, GOLD)
	text(925, SHOP_LIST_BOTTOM - 44, 216, "已存　×%d" % held, 26, WHITE, 2)
	_counter_hint(item_hint(item_id))


func market():
	var shop: Dictionary = ui.pages[0]
	var options: Dictionary = p if p.id == "confirm" else shop
	_counter_bar("%d 金" % s.gold, shop_question(p), options.rows, options.pos)
	if shop.pos == 0:
		shopping()
	else:
		inventory()
	if p.id == "treasure_slot":
		inventory_options(true)


func shopping():
	var panel: Dictionary = ui.pages[1]
	var picking: bool = p.id == "members"
	var receiver: int = ui.pages[2].pos if ui.pages.size() > 2 else -1
	if p.id == "confirm":
		receiver = p.extra.receiver
	var stock: Array = panel.extra.goods
	var item_id: int = stock[panel.pos]
	var slot: int = army.slot(item_id)
	var gear: bool = slot >= 0
	var stat: String = "ap" if slot == 0 else "ac"
	if slot == army.TREASURE:
		stat = {army.MENGDE_BOOK: "iq", army.XIANG_YU_GLOVES: "ap"}.get(item_id, "speed")
	_counter_frames()
	_draw_goods(panel, stock, item_id)
	var replacing: bool = p.id == "treasure_slot"
	if replacing:
		line(590, SHOP_TOP + 129, 564)
	elif gear:
		line(590, SHOP_LIST_BOTTOM - 80, 564)
		var y := SHOP_LIST_BOTTOM - 44
		if receiver >= 0:
			var id: int = s.order[receiver]
			var free: int = army.LIMIT - army.used_slots(id)
			text(613, y, 340, army.who(id) + "的背包", 26, DIM)
			text(961, y, 180, "余 %d 格" % free if free else "已满", 26, WHITE if free else RED, 2)
		else:
			var count := 0
			for id in s.order:
				if army.compatible(id, item_id):
					count += 1
			text(613, y, 340, "可装备人数", 26, DIM)
			text(961, y, 180, "%d 人" % count, 26, WHITE, 2)
	else:
		_draw_shop_stash(item_id, receiver, picking)
	_draw_recipient_header(gear, stat)
	for index in s.order.size():
		if replacing and index != receiver:
			continue
		var id: int = s.order[index]
		var y: int = SHOP_TOP + (97 if replacing else 90 + 43 * index)
		var rect := Rect2(580, y - 21, 584, 42)
		if receiver == index:
			ui.draw_rect(rect, Color("484036"))
			if picking:
				cursor(590, y)
		text(613, y, 99 if gear else 153, army.who(id), 26, GOLD if receiver == index else WHITE)
		if gear:
			_draw_equipment_offer(id, y, item_id, slot, stat, index == receiver)
		else:
			_draw_supply_offer(id, y, item_id)
	_draw_shop_hint(item_id)


func _draw_goods(panel: Dictionary, stock: Array, item_id: int) -> void:
	text(141, SHOP_TOP + 34, 200, "商品", 27, DIM)
	text(360, SHOP_TOP + 34, 153, "单价", 27, DIM, 2)
	for i in stock.size():
		var goods: Dictionary = army.item(stock[i])
		var y := SHOP_TOP + 98 + 51 * i
		var rect := Rect2(116, y - 23, 419, 46)
		if panel.pos == i:
			ui.draw_rect(rect, Color("484036"))
			if p.id == "offers":
				cursor(123, y)
		text(148, y, 214, goods.name, 28, GOLD if panel.pos == i else WHITE)
		text(365, y, 148, "%d 金" % goods.price, 27, RED if s.gold < goods.price else WHITE, 2)
	line(126, SHOP_LIST_BOTTOM - 80, 399)
	var balance: int = s.gold - army.item(item_id).price
	var caption := "再买后余金" if p.extra.get("bought", 0) > 0 else "购后余金"
	text(141, SHOP_LIST_BOTTOM - 44, 170, caption if balance >= 0 else "还差", 26, DIM)
	text(315, SHOP_LIST_BOTTOM - 44, 198, "%d 金" % absi(balance), 26, WHITE if balance >= 0 else RED, 2)


func _draw_shop_stash(item_id: int, receiver: int, picking: bool) -> void:
	line(590, SHOP_LIST_BOTTOM - 80, 564)
	var held := 0
	for entry in s.armory:
		if entry[0] == item_id:
			held += entry[1]
	var y := SHOP_LIST_BOTTOM - 44
	var stash := Rect2(580, y - 23, 584, 46)
	if receiver == s.order.size():
		ui.draw_rect(stash, Color("484036"))
		if picking:
			cursor(590, y)
	text(613, y, 140, "辎重", 26, GOLD if receiver == s.order.size() else WHITE)
	text(785, y, 356, "持有　×%d" % held, 26, DIM, 2)


func _draw_recipient_header(gear: bool, stat: String) -> void:
	var y := SHOP_TOP + 34
	text(613, y, 101, "武将", 26, DIM)
	if gear:
		text(719, y, 128, "现装备", 24, DIM)
		text(836, y, 64, {"ap": "攻击", "ac": "防御", "speed": "速度", "iq": "智力"}[stat], 24, DIM, 2)
		text(915, y, 114, "装备后", 25, DIM, 2)
		text(1046, y, 95, "增减", 25, DIM, 2)
	else:
		text(778, y, 100, "持有", 26, DIM, 2)
		text(895, y, 111, "合计", 26, DIM, 2)
		text(1013, y, 128, "随身余格", 25, DIM, 2)


func _draw_equipment_offer(id: int, y: int, item_id: int, slot: int, stat: String, selected: bool) -> void:
	var stats: Dictionary = army.stats(id)
	var now: int = stats[stat]
	var slots: Array = army.gear(id)
	var target := slot
	# 宝物有两个装备格。确认替换时按玩家指定的格子计算增减。
	if slot == army.TREASURE:
		target = slots.find(item_id) if item_id in slots else slots.find(0, army.TREASURE)
		if selected and p.id == "treasure_slot":
			target = p.extra.slots[p.pos]
	var current: String = "两格已满" if target < 0 else (army.item(slots[target]).name if slots[target] else "无")
	text(719, y, 128, current, 24, DIM)
	text(852, y, 48, now, 26, WHITE, 2)
	if not army.compatible(id, item_id):
		text(921, y, 220, "无法装备", 26, RED, 2)
	elif slot == army.TREASURE and item_id in slots:
		text(921, y, 220, "已有此宝物", 26, DIM, 2)
	elif target < 0:
		text(921, y, 220, "需替换宝物", 26, DIM, 2)
	else:
		var projected: Dictionary = army.stats(id, army.replacement(slots, target, item_id))
		var after: int = projected[stat]
		var delta := after - now
		text(913, y, 116, after, 28, WHITE, 2)
		text(
			1046,
			y,
			95,
			("+" if delta > 0 else "") + str(delta),
			28,
			RED if delta < 0 else (Color("8ee187") if delta > 0 else DIM),
			2
		)


func _draw_supply_offer(id: int, y: int, item_id: int) -> void:
	var total := 0
	for entry in army.bag(id):
		if entry[0] == item_id:
			total += entry[1]
	text(778, y, 100, total, 27, WHITE, 2)
	text(895, y, 111, army.inventory_count(id), 27, WHITE, 2)
	text(1025, y, 116, army.LIMIT - army.used_slots(id), 26, WHITE if army.can_carry(id, item_id) else RED, 2)


func _draw_shop_hint(item_id: int) -> void:
	var prompt: String = item_hint(item_id)
	if p.extra.get("equipment", false):
		prompt = "选「是」换装，旧装备放入背包。选「否」只买不装。返回取消。"
	elif p.id == "treasure_slot":
		prompt = "换下的宝物会放入本人背包。"
	elif p.id == "members" and army.slot(item_id) < 0:
		var id: int = p.extra.ids[p.pos]
		if id and not army.can_carry(id, item_id):
			prompt = army.who(id) + "随身已满，买入后放入辎重"
	_counter_hint(prompt)


func _counter_hint(prompt: String) -> void:
	frame(100, SHOP_HINT_TOP, 1080, 67)
	text(128, SHOP_HINT_TOP + 34, 1024, ui.info if ui.info else prompt, 26, GOLD if ui.info else WHITE)


func settings():
	var dx := 106 if ui.home_load or compact_settings else 0
	var inset := (903 - phone_width) / 2 if phone_width else 0
	var height := mini(490, 88 * p.rows.size())
	var body_height := height + 33 if ui.home_load else 523
	var top := roundi((720 - 77 - body_height) * .5)
	frame(100 + dx + inset, top, 867 - 2 * inset, 62)
	frame(100 + dx + inset, top + 77, 867 - 2 * inset, body_height)
	var title: String = p.title
	if p.id == "mapping":
		title += "　　" + ("键盘" if ui.device == 0 else "手柄") + "　　左右切换"
	text(126 + dx + inset, top + 31, 815 - 2 * inset, title, 30, GOLD if ui.home_load else WHITE, 1)
	var bounds := Rect2(101 + dx + inset, top + 77 + (body_height - height) / 2, 864 - 2 * inset, height)
	for i in p.rows.size():
		var rect := row(bounds, i, p.rows.size())
		var y := rect.get_center().y
		var color := Color("ebcb86") if p.pos == i else WHITE
		if p.id == "config":
			var group: int = p.extra.groups[i]
			var detail: String = ui.CONFIG_HELP[group]
			if group == ui.CONFIG_DIFFICULTY:
				detail = Difficulty.NAMES[ui.fight.difficulty]
			text(167 + dx + inset, y, 236 - inset, p.rows[i], 30, color)
			text(420 + dx, y, 526 - inset, detail, 26, DIM)
			if p.pos == i:
				cursor(137 + dx + inset, y)
		elif p.id == "settings":
			var option: Array = ui.option(p.rows[i])
			text(285 + dx, y, 243, option[0], 27, color)
			text(590 + dx, y, 214, option[1], 27, color, 1)
			if p.rows[i] != ui.Options.Option.TOUCH_LAYOUT:
				cursor(560 + dx, y, "left", 14, 21)
			cursor(822 + dx, y)
			# 只给虚拟按键的三项设置保留直接触摸，左箭头优先于整行。
			if p.rows[i] in [
				ui.Options.Option.TOUCH_STYLE, ui.Options.Option.SWAP_TOUCH, ui.Options.Option.TOUCH_LAYOUT
			]:
				if p.rows[i] != ui.Options.Option.TOUCH_LAYOUT:
					ui.touch_options.append([Rect2(523 + dx, rect.position.y, 93, rect.size.y), i, -1])
				var bounds_for_touch := rect.grow_individual(-100., 0., -100., 0.) if compact_settings and not phone_width else rect
				ui.touch_options.append([bounds_for_touch, i, 1])
			if p.pos == i:
				cursor(244 + dx, y)
		else:
			text(285 + dx, y, 270, p.rows[i], 27, color)
			if i < 6:
				var label: String = (
					OS.get_keycode_string(ui.mapping[i]) if ui.device == 0 else "手柄 %d" % ui.pad[i]
				)
				text(574 + dx, y, 264, "..." if ui.listening == i else label, 27, color, 1)
			if p.pos == i:
				cursor(244 + dx, y)
