extends Panel
## 独立查阅，人物同格、换词、事件候场不依赖主线进度。
var ui
var host
var list := ItemList.new()
var count := Label.new()
var place := Label.new()
var who := Label.new()
var icon := TextureRect.new()
var script_text := RichTextLabel.new()
var version := Button.new()
var visit := Button.new()
var hits: Array[int] = []
var current := -1
var alternate := false
var chinese


func button(node: Button, caption: String, area: Rect2, action: Callable):
	add_child(node)
	node.text = chinese.display(caption)
	if node != visit and not caption.is_empty():
		ui.fixed_labels[node] = caption
	node.position = area.position
	node.size = area.size
	node.add_theme_font_size_override("font_size", 20)
	node.add_theme_stylebox_override("normal", ui.border(Color("18272e"), Color("516b71"), 1))
	node.add_theme_color_override("font_color", ui.PAPER)
	node.focus_mode = Control.FOCUS_NONE
	node.pressed.connect(action)


func setup(front):
	ui = front
	host = ui.host
	chinese = ui.field.chinese
	position = Vector2(68, 42)
	size = Vector2(1144, 636)
	add_theme_stylebox_override("panel", ui.border(Color("0c131b"), Color("896e40")))
	ui.label(self, Label.new(), "人物与对白", Rect2(35, 22, 295, 51), 32, ui.GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	ui.label(self, count, "", Rect2(310, 28, 192, 46), 18, ui.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	add_child(list)
	list.allow_search = false
	list.position = Vector2(34, 91)
	list.size = Vector2(470, 471)
	list.add_theme_font_size_override("font_size", 19)
	list.add_theme_constant_override("v_separation", 9)
	list.add_theme_stylebox_override("panel", ui.border(Color("121e26"), Color("2c424a"), 1))
	list.add_theme_stylebox_override("selected", ui.border(Color("274541"), ui.CYAN, 1))
	list.add_theme_stylebox_override("selected_focus", ui.border(Color("274541"), ui.CYAN, 1))
	list.item_selected.connect(pick)
	list.item_activated.connect(func(_idx): go())
	ui.label(
		self, Label.new(), "上下选择　左右翻页　确认前往", Rect2(36, 571, 490, 44), 17, ui.MUTED, HORIZONTAL_ALIGNMENT_LEFT
	)
	ui.picture(self, icon, Rect2(551, 83, 96, 96))
	ui.label(self, who, "", Rect2(671, 85, 419, 46), 30, ui.PAPER, HORIZONTAL_ALIGNMENT_LEFT)
	ui.label(self, place, "", Rect2(672, 132, 438, 40), 20, ui.CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	add_child(script_text)
	script_text.position = Vector2(554, 210)
	script_text.size = Vector2(549, 277)
	script_text.add_theme_font_size_override("normal_font_size", 25)
	script_text.add_theme_color_override("default_color", ui.PAPER)
	script_text.add_theme_constant_override("line_separation", 6)
	button(version, "", Rect2(550, 508, 222, 54), toggle)
	button(visit, "前往交谈", Rect2(792, 508, 308, 54), go)
	button(Button.new(), "返回", Rect2(947, 22, 155, 45), ui.close_book)


func refresh_language():
	if visible and ui.mode == ui.Mode.BOOK:
		populate()


func open():
	alternate = false
	populate()


func location(row: Dictionary) -> String:
	var code: String = row.codes[0] if not row.codes.is_empty() else "%02X" % int(row.site)
	if code == "00" and row.y >= 1200:
		code = "01"
	if host.by_code.has(code):
		return host.maps[host.by_code[code]].name
	return code


func populate():
	hits.clear()
	list.clear()
	var here: Array[int] = []
	var other: Array[int] = []
	for id in host.people.cast.size():
		var row: Dictionary = host.people.cast[id]
		if host.grid and row.codes.has(host.maps[host.index].code):
			here.append(id)
		else:
			other.append(id)
	hits.append_array(here)
	hits.append_array(other)
	count.text = chinese.display("%d 条记录" % hits.size())
	for id in hits:
		var row: Dictionary = host.people.cast[id]
		list.add_item(chinese.display("%s    ·    %s" % [row.name, location(row)]))
		list.set_item_tooltip_enabled(list.item_count - 1, false)
	if hits.is_empty():
		current = -1
		icon.hide()
		who.text = chinese.display("没有找到人物")
		place.text = ""
		script_text.text = ""
		visit.disabled = true
		version.hide()
	else:
		list.select(0)
		list.ensure_current_is_visible()
		pick(0)


func pick(idx: int):
	current = hits[idx]
	var row: Dictionary = host.people.cast[current]
	icon.texture = host.people.portrait(current)
	icon.visible = icon.texture != null
	who.position.x = 671 if icon.visible else 554
	place.position.x = who.position.x
	who.text = chinese.display(row.name)
	place.text = chinese.display(location(row))
	if row.lines.size() and int(row.lines[0]) in [0x40, 0x98]:
		place.text += chinese.display(" · 价格随城镇变化")
	version.visible = row.lines.size() > 1
	version.text = chinese.display("对白  2 / 2" if alternate else "对白  1 / 2")
	script_text.text = (
		chinese.display(host.people.text_for(current, alternate)).replace("\f", "\n\n").trim_prefix("：")
	)
	if row.lines.is_empty():
		script_text.text = chinese.display("此角色随事件出场，没有独立的交谈台词。")
	script_text.scroll_to_line(0)
	if not host.can_jump():
		visit.disabled = true
		visit.text = chinese.display("剧情进行中 · 仅供查阅")
		return
	visit.disabled = row.codes.is_empty()
	visit.text = chinese.display(
		"仅供查阅 · 事件候场" if visit.disabled else ("前往查看" if row.lines.is_empty() else "前往交谈")
	)


func toggle():
	if current < 0 or not version.visible:
		return
	alternate = not alternate
	host.sfx.play(host.Effects.CURSOR)
	pick(hits.find(current))


func go():
	if current >= 0 and not visit.disabled:
		ui.visit(current, version.visible and alternate)


func handle(key: Key) -> bool:
	match key:
		KEY_ESCAPE, KEY_X, KEY_K:
			ui.close_book()
		KEY_ENTER, KEY_KP_ENTER, KEY_Z, KEY_J:
			go()
		KEY_TAB:
			toggle()
		KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PAGEUP, KEY_PAGEDOWN:
			if hits.is_empty():
				return true
			var step := 10 if key in [KEY_PAGEUP, KEY_PAGEDOWN, KEY_LEFT, KEY_RIGHT] else 1
			var idx := wrapi(
				hits.find(current) + (-step if key in [KEY_UP, KEY_PAGEUP, KEY_LEFT] else step),
				0,
				hits.size()
			)
			list.select(idx)
			list.ensure_current_is_visible()
			pick(idx)
			host.sfx.play(host.Effects.CURSOR)
		_:
			return false
	return true
