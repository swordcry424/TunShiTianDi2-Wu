extends RefCounted
## 按当前队列生成道具目录。条目指向实际库存，操作后重新取索引，不把目录存进存档。
const IMPORTANT := -1
const STOCK := 0
const PAGE := 10
var ui
var army
var s: Dictionary:
	get:
		return army.state


func setup(field):
	ui = field
	army = field.army


func entry(list: Array, i: int, id: int, worn := -1) -> Dictionary:
	var row: Array = list[i]
	return {"list": list, "index": i, "id": id, "k": row[0], "count": row[1], "worn": worn}


func group(id: int, label: String, items: Array) -> Dictionary:
	return {"id": id, "label": label, "items": items}


func groups() -> Array:
	var result := []
	for id in s.order:
		var items := []
		var wear: Array = army.loadout(id)
		var slots: Array = army.gear_slots(wear)
		for slot in slots.size():
			if slots[slot]:
				var i := wear.find_custom(func(r): return r[0] == slots[slot])
				items.append(entry(wear, i, id, slot))
		var bag: Array = army.bag(id)
		var supplies := []
		for i in bag.size():
			var e := entry(bag, i, id)
			if army.slot(e.k) >= 0:
				items.append(e)
			else:
				supplies.append(e)
		result.append(group(id, army.who(id), items + supplies))
	# 只读目录，不向操作菜单提供个人行囊或可转交的库存索引。
	var keys: Array = s.key_items.map(func(k): return {"k": k, "worn": -1})
	result.append(group(IMPORTANT, "重要物品", keys))
	var stock := []
	for i in s.armory.size():
		stock.append(entry(s.armory, i, STOCK))
	stock.sort_custom(func(a, b): return stock_order(a.k) < stock_order(b.k))
	result.append(group(STOCK, "辎重", stock))
	return result


func stock_order(k: int) -> int:
	var slot: int = army.slot(k)
	return (slot if slot >= 0 else army.WEAR_LIMIT) * 256 + k


func open(selected := 0):
	var all := groups()
	var root: Dictionary = ui.pages[0].extra
	# 光标只跟随本次行军菜单或商店。重新整理和切换买卖时共享，关闭后释放。
	if not root.has("bag_positions"):
		root.bag_positions = {}
	var extra := {"groups": all, "positions": root.bag_positions}
	ui.go("packs", "道具", all.map(func(g): return g.label), choose_group, extra, selected)


func remember():
	if ui.current.id == "bag":
		ui.pages[1].extra.positions[ui.current.extra.id] = ui.current.pos


func selection(menu: Dictionary) -> int:
	var g: Dictionary = menu.extra.groups[menu.pos]
	return clampi(menu.extra.positions.get(g.id, 0), 0, maxi(0, g.items.size() - 1))


func choose_group(i: int, selected := -1):
	if ui.current.id == "bag":
		ui.back()
	var menu: Dictionary = ui.current
	menu.pos = i
	var g: Dictionary = menu.extra.groups[i]
	ui.info = ""
	if g.items.is_empty():
		ui.queue_redraw()
		return
	ui.go(
		"bag",
		g.label,
		g.items.map(func(e): return army.item(e.k).name),
		func(n): actions(g.items[n]),
		{"id": g.id, "items": g.items},
		selection(menu) if selected < 0 else selected
	)


func choose_entry(i: int):
	var directory: Dictionary = ui.pages[1]
	if i < 0 or i >= directory.extra.groups[directory.pos].items.size():
		return
	if ui.current.id == "packs":
		choose_group(ui.current.pos, i)
	if ui.current.id == "bag":
		ui.current.pos = i
		ui.accept()


func navigate(key: int, repeated := false) -> bool:
	if key not in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D, KEY_PAGEUP, KEY_PAGEDOWN]:
		return false
	# 长按允许在多页列表连续翻页，禁止从一栏连穿到另一栏或直接打开操作。
	if repeated and (ui.current.id == "packs" or ui.current.rows.size() <= PAGE):
		return true
	var forward := key in [KEY_RIGHT, KEY_D, KEY_PAGEDOWN]
	if ui.current.id == "packs":
		if forward:
			ui.accept()
		else:
			ui.back()
	elif ui.current.rows.size() > PAGE:
		var count: int = ui.current.rows.size()
		var page := wrapi(ui.current.pos / PAGE + (1 if forward else -1), 0, ceili(float(count) / PAGE))
		var index := mini(count - 1, page * PAGE + ui.current.pos % PAGE)
		ui.move_cursor(index - ui.current.pos)
	elif forward:
		ui.accept()
	else:
		ui.back()
	return true


func refresh(msg: String):
	var selected: int = ui.pages[1].pos
	var directory: Dictionary = ui.pages[1].extra
	directory.positions[directory.groups[selected].id] = ui.pages[2].pos
	ui.pages.resize(1)
	open(selected)
	choose_group(selected)
	ui.update_walk()
	ui.alert(msg)


func _sale_question(sale: Dictionary) -> String:
	var label: String = sale.label
	if sale.stock > 1:
		label += " ×%d" % sale.count
	return "卖出%s，获得 %d 金？" % [label, sale.price * sale.count]


func change_sale_count(direction: int, repeated: bool):
	var sale: Dictionary = ui.current.extra.sale
	# 右键也可从背包打开确认框，先松开再调数量，避免带入上一页的连按。
	if repeated and not sale.has("repeats"):
		return
	sale.repeats = sale.repeats + 1 if repeated else 0
	var count: int = sale.count
	if repeated:
		var step := 1
		if sale.repeats >= 6:
			step = 10 if sale.repeats < 16 else 100
		count = clampi(count + direction * step, 1, sale.limit)
	else:
		count = wrapi(count + direction, 1, sale.limit + 1)
	if count != sale.count:
		sale.count = count
		ui.current.title = _sale_question(sale)
		ui._finish_text()
		ui.host.sfx.play(0x1a)


func actions(e: Dictionary):
	var k: int = e.k
	if army.important(k):
		if ui.pages[0].id == "market":
			ui.alert("重要物品不能出售")
		elif k in [ui.march_map.WORLD, ui.march_map.SHU]:
			ui.go("item", army.item(k).name, ["查看"], func(_i): ui.march_map.open(ui, k))
		return
	if ui.pages[0].id == "market":
		var price: int = army.sale_price(k)
		if not price:
			ui.alert("此物品不能出售")
			return
		if s.gold >= army.GOLD_MAX:
			ui.alert("金钱已满")
			return
		var label: String = army.item(k).name
		if e.worn >= 0:
			label = army.who(e.id) + "身上的" + label
		var sale := {
			"label": label,
			"price": mini(price, army.GOLD_MAX - s.gold),
			"stock": e.count,
			"count": 1,
			"limit": army.sale_limit(price, e.count)
		}
		ui.confirm(
			_sale_question(sale),
			func(): refresh(army.sell(e.id, e.index, e.worn >= 0, sale.count)),
			"卖出"
		)
		if e.count > 1:
			ui.current.extra.sale = sale
			ui._finish_text()
		return
	var options := []
	if e.worn >= 0:
		options = ["转交", "卸下", "丢弃", "放入辎重"]
	elif e.id == STOCK:
		if army.slot(k) >= 0:
			options.append("装备")
		options.append_array(["转交", "丢弃"])
	else:
		options = ["装备" if army.slot(k) >= 0 else "使用", "转交", "丢弃", "放入辎重"]
	if not army.can_discard(k):
		options.erase("丢弃")
	ui.go("item", army.item(k).name, options, func(n): perform(e, options[n]), {"id": e.id, "k": k})


func perform(e: Dictionary, action: String):
	if army.important(e.k):
		return
	match action:
		"卸下":
			refresh(army.move_item(e.list, e.index, e.id))
		"放入辎重":
			choose_amount(e, STOCK)
		"转交":
			recipients(e, false)
		"装备":
			if e.id == STOCK:
				recipients(e, true)
			else:
				fit(e, e.id)
		"丢弃":
			if not army.can_discard(e.k):
				return
			var label: String = army.item(e.k).name
			var detail: String = army.who(e.id) + "身上的" if e.worn >= 0 else ""
			ui.confirm(
				"丢弃" + detail + label + ("一份" if e.count > 1 else "") + "？",
				func():
					ui.discard_one(e.list, e.index)
					refresh("已丢弃" + label),
				"丢弃"
			)
		"使用":
			use(e)


func recipients(e: Dictionary, equip: bool):
	var ids: Array = s.order.filter(func(id): return id != e.id)
	if ids.is_empty():
		ui.alert("队中没有其他武将")
		return
	ui.go(
		"fit_item" if equip else "pass_item",
		"交给谁装备" if equip else "转交给谁",
		ui.names(ids),
		func(i):
			if equip:
				fit(e, ids[i])
			else:
				choose_amount(e, ids[i]),
		{"ids": ids, "k": e.k, "count": e.count}
	)


func choose_amount(e: Dictionary, to: int):
	if e.count == 1:
		refresh(army.move_item(e.list, e.index, to))
		return
	# 辎重数量不限，先按接收人的实际余量截取选项，默认一次交足。
	var maximum: int = e.count
	if to != STOCK:
		maximum = mini(maximum, army.carry_capacity(to, e.k))
		if maximum == 0:
			ui.alert(army.who(to) + "随身已满，请选择其他武将")
			return
	var amounts := range(1, maximum + 1)
	ui.go(
		"item_count",
		army.item(e.k).name,
		amounts,
		func(i): refresh(army.move_item(e.list, e.index, to, amounts[i])),
		{"to": to, "count": e.count},
		maximum - 1
	)


func fit(e: Dictionary, id: int):
	ui.choose_wear_slot(
		id,
		e.k,
		e.id != STOCK,
		func(target):
			var old: int = army.worn(id, target)
			if old and ui.current.id != "treasure_slot":
				ui.go(
					"confirm",
					"将" + army.item(old).name + "放回辎重，装备" + army.item(e.k).name + "？",
					["是", "否"],
					func(i):
						ui.back()
						if i == 0:
							wear(e, id, target)
				)
			else:
				wear(e, id, target)
	)


func wear(e: Dictionary, id: int, target: int):
	var i: int = army.loadout(id).size() + e.index
	if e.id != STOCK:
		i += s.armory.size()
	refresh(army.equip(id, i, target))


func use(e: Dictionary):
	# 扎营直接进入住店演出，必须在扣除营具或选择用药目标前检查持有人。
	var error: String = army.item_user_error(e.id)
	if error:
		ui.alert(error)
		return
	var k: int = e.k
	if k in [0x5c, 0x5d] and ui.ui.campaign.ferry.canal.open_sea and ui.ui.campaign.ferry.canal.riding:
		ui.alert("先靠岸才能扎营")
		return
	if k in [0x5c, 0x5d] and ui.host.index < 2:
		# $A41A 两种营具同走 $8F13。先扣营具，等熄灯和宿屋曲结束再恢复。
		army.take(e.list, e.index)
		ui.inn.lodge(ui)
	elif k in [84, 85, 86, 87, 89, 90, 98]:
		ui.go(
			"pass_item",
			"给谁使用",
			ui.names(s.order),
			func(i):
				var other: int = s.order[i]
				var valid: bool = army.standing(e.id) and (army.standing(other) != (k == 0x62))
				var msg: String = army.use_item(e.id, e.index, other, false)
				if valid:
					ui.host.sfx.play(0x37 if k == 0x62 else 0x33)
				refresh(msg),
			{"ids": s.order, "k": k, "use": true}
		)
	else:
		var message: String = army.use_item(e.id, e.index, e.id, ui.host.index < 2)
		# 持有人已在入口检查。护身烟和智复丹不需要指定目标。
		if k == 0x5e:
			ui.host.sfx.play(ui.host.sfx.CAST)
		elif k in [0x5f, 0x60, 0x61]:
			ui.host.sfx.play(ui.host.sfx.RESTORE)
		refresh(message)
