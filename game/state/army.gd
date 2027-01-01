extends RefCounted
## 队伍、物品和战斗共用一份状态。武将和道具按 FC2 的数字编号索引。
const Names = preload("res://game/state/officer_names.gd")
const GameData = preload("res://game/state/game_data.gd")
const WEAPONS = ["无", "剑", "斧", "枪", "弓", "刀"]
const GEAR = ["武器", "护甲", "头盔", "盾牌", "宝物一", "宝物二"]
const TREASURE := 4
const WEAR_LIMIT := TREASURE + 2
# 复刻新增的卢使用原卡空位 $4F，不改 ROM 导出的物品表。
const DILU := 0x4f
const DILU_ITEM := {"name": "的卢马", "price": 0, "type": 136, "power": 0}
# 原卡物品到 $7F 为止。玉玺只登记在本档的重要物品栏，随两支队伍交接。
const IMPERIAL_SEAL := 0x80
const SEAL_ITEM := {"name": "传国玉玺", "price": 0, "type": 0, "power": 0}
const TWIN_SWORDS := 0x81
const SWORDS_ITEM := {"name": "雌雄双剑", "price": 0, "type": 136, "power": 0}
const RED_HARE := 0x50
const BLACK_DRAGON_SPEAR := 0x40
const LI_GUANG_BOW := 0x47
const JIN_XIAN_STONE := 0x5a
# 只记本档取得过的物品。武将图鉴、其他档和商店的库存都不作凭据。
const GIFT_FLAGS := {
	TWIN_SWORDS: "twin_swords_received",
	RED_HARE: "red_hare_received",
	BLACK_DRAGON_SPEAR: "black_dragon_spear_received",
	LI_GUANG_BOW: "li_guang_bow_received",
	JIN_XIAN_STONE: "jin_xian_stone_received",
}
const WHITE_HORSE := 0x51
const MOUNT_SPEED := {WHITE_HORSE: 10, DILU: 15, RED_HARE: 20}
const MENGDE_BOOK := 0x4e
const SPEED_BOOTS := 0x52
const XIANG_YU_GLOVES := 0x53
const GLOVES_AP := 20
const Deployment = preload("res://game/state/deployment.gd")
const Changban = preload("res://game/state/changban_party.gd")
const LADY := Deployment.LADY
const March = preload("res://game/state/march_effects.gd")
const Items = preload("res://game/battle/combat_items.gd")
const LIMIT = 6
const TOTAL_SLOTS := LIMIT + TREASURE
const GOLD_MAX = 9999999
const OldGenerals = preload("res://game/wu/returning_generals.gd")
const EnemyGear = preload("res://game/state/enemy_gear.gd")
signal collection_changed(recent: Array)
var db: Dictionary
var state: Dictionary
var faces: Image
var figures: Image
var icons := {}
var looks := {}
var rng := RandomNumberGenerator.new()


static func integers(value):
	return GameData.integers(value)


func setup(data := GameData.new()) -> void:
	db = data.table("system")
	faces = preload("res://assets/characters/portraits/army.png")
	figures = preload("res://assets/characters/walk/army.png")
	icons[XuShu.ID] = ImageTexture.create_from_image(XuShu.FACE)
	icons[XuShu.ID].set_meta("faces_right", true)
	reset()


func reset(solo := false):
	state = {
		"order": [1] if solo else [1, 2, 3],
		"reserve": [],
		"members": {},
		"armory": [],
		"store": [],
		"key_items": [],
		"found": {},
		"gold": db.initial.gold,
		"level": db.initial.level,
		"xp": 0,
		"tp": db.initial.tp,
		"spent": 0,
		"advisor": 0,
		"form": 0,
		"chapter": 1,
		"smoke": 0,
		"antidote": 0,
		"steps": 0,
		"seconds": 0,
		"flags": {}
	}
	for id in state.order:
		state.members[str(id)] = {"hp": maximum(id), "bag": db.bags[str(id)].duplicate(true)}
		split_gear(id)
	if solo:
		collection_changed.emit([])


const XuShu = preload("res://game/state/xu_shu.gd")


func officer(id: int) -> Dictionary:
	if id == 7:
		return db.generals[7].merged({"iq":220, "school":5}, true)
	if id == XuShu.ID:
		return XuShu.officer(db.generals[XuShu.BASE])
	return db.generals[id]


func who(id: int) -> String:
	return officer(id).name if id else "未任命"


func leader() -> int:
	return state.order.front()


func member(id: int) -> Dictionary:
	return state.members[str(id)]


func bag(id: int) -> Array:
	return member(id).bag


func standing(id: int) -> bool:
	return March.standing(member(id))


func active() -> Array:
	return state.order.filter(func(id): return id != LADY and standing(id))


func set_troops(id: int, hp: int, zero_active := false):
	var m := member(id)
	m.hp = hp
	if not hp and zero_active:
		m.zero_active = true
	else:
		m.erase("zero_active")
	# $A020 / $AA91 / $B92E / $E750 清整个状态字节，复活只恢复健在位。
	if not hp and not zero_active and state.advisor == id:
		state.advisor = 0


func replenish(id: int):
	set_troops(id, maximum(id))


func speaker_name() -> String:
	# $C1B0 按出阵顺序找第一位可行动的武将。战后全灭的对白仍可回退到队首。
	var ids := active()
	if not ids.is_empty():
		return who(ids[0])
	return who(leader()) if not state.order.is_empty() else ""


func marching() -> Array:
	# 守住长坂桥后两人一同护送家眷。只显示伤员，兵力、出战资格和军师保持战后状态。
	if Changban.escorting(state):
		return state.order.duplicate()
	var ids := active()
	if Deployment.fushui_leader(state):
		ids = state.order.filter(func(id): return id == 3 or id in ids)
	if LADY in state.order:
		ids.insert(mini(1, ids.size()), LADY)
	return ids


func item(id: int) -> Dictionary:
	if id == DILU:
		return DILU_ITEM
	if id == TWIN_SWORDS:
		return SWORDS_ITEM
	if id == IMPERIAL_SEAL:
		return SEAL_ITEM
	return EnemyGear.ITEMS[id] if id >= 256 else db.items[id]


func spell(id: int) -> Dictionary:
	return db.spells[id]


func formation() -> String:
	return spell(21 + state.form).name


func surrendered(id: int, entry = null) -> bool:
	if entry == null:
		var key := str(id)
		entry = state.get("members", {}).get(key, state.get("ally_book", {}).get(key, {}))
	return entry is Dictionary and entry.get("surrendered") == true


func maximum(id: int, lv := 0, entry = null) -> int:
	var code: int = officer(id).army
	var current = state.get("members",{}).get(str(id),{}) if entry == null else entry
	if code < 128 and (surrendered(id, entry) or current.get("east_growth",false)):
		code = 128 + OldGenerals.growth(self, id)
	var normal: int = db.soldiers[code] if code < 128 else db.growth[code & 127][(lv if lv else state.level) - 1]
	# 存档列表预读另一个槽时，不得用当前队伍的临时上限校验它。
	return normal if entry != null else Deployment.East.cap(Deployment.East.stage(state), id, normal)


func face(id: int) -> Texture2D:
	if not id or id in Names.TEXT_ONLY or not officer(id).face:
		return null
	if not icons.has(id):
		var pic := faces.get_region(Rect2i(id % 16 * 96, id / 16 * 96, 96, 96))
		icons[id] = ImageTexture.create_from_image(pic)
	return icons[id]


func sheet(id: int) -> Dictionary:
	if not looks.has(id):
		var source := XuShu.BASE if id == XuShu.ID else id
		var rect := Rect2i(0, source * 16, 96, 16)
		var img := figures.get_region(rect)
		if id == XuShu.ID:
			XuShu.recolor(img)
		looks[id] = preload("res://game/paper/actor_outline.gd").sheet(img)
	return looks[id]


# slot 是道具类别。两格宝物共用同一类别，穿戴行的第四项记录实际槽位。
func slot(k: int) -> int:
	var t: int = item(k).type
	if t in [1, 2, 3, 4, 5]:
		return 0
	if t in [128, 129, 130]:
		return t - 127
	return TREASURE if t == 136 else -1


func gear_slots(rows: Array) -> Array:
	var out := [0, 0, 0, 0, 0, 0]
	for row in rows:
		if not row[2]:
			continue
		var k: int = row[0]
		var group := slot(k)
		if group < 0:
			continue
		if group < TREASURE:
			out[group] = k
		elif row.size() == 4 and row[3] >= TREASURE and row[3] < WEAR_LIMIT:
			if not out[row[3]] and k not in out:
				out[row[3]] = k
	return out


# 分配初始或交接来的行装，重复的装备放入辎重。
func _fit_gear(rows: Array) -> Array:
	var slots := gear_slots(rows)
	var result := []
	for row in rows:
		var k: int = row[0]
		if not row[2] or slot(k) < 0:
			result.append(row)
			continue
		var target := slots.find(k)
		if target >= 0:
			result.append(wear_row(k, target))
			slots[target] = 0
		var extra: int = row[1] - (1 if target >= 0 else 0)
		if extra > 0:
			stash(k, extra)
	return result


func wear_row(k: int, target: int) -> Array:
	return [k, 1, true, target] if target >= TREASURE else [k, 1, true]


func gear(id: int) -> Array:
	return gear_slots(loadout(id))


func worn(id: int, index: int) -> int:
	return gear(id)[index]


func mount_speed(slots: Array) -> int:
	return maxi(MOUNT_SPEED.get(slots[TREASURE], 0), MOUNT_SPEED.get(slots[TREASURE + 1], 0))


# 日版 141 → $974C：$60CC 写 $50（未装备），$6120 加一。
func grant_red_hare():
	if not received_before(RED_HARE):
		stash(RED_HARE)
	state.flags.red_hare_received = true


func grant_twin_swords():
	if not received_before(TWIN_SWORDS):
		stash(TWIN_SWORDS)
	state.flags.twin_swords_received = true


func received_before(k: int) -> bool:
	if state.flags.get(GIFT_FLAGS[k], false):
		return true
	var dropped: Array = state.get("dropped", [])
	if dropped.size() == 2 and dropped[1] == k:
		return true
	var lists: Array = [state.armory, state.store]
	for member_data in state.members.values():
		lists.append(member_data.get("wear", []))
		lists.append(member_data.bag)
	lists.append_array(state.flags.get("left_gear", {}).values())
	for list in lists:
		for row in list:
			if row[0] == k:
				return true
	# 老记录里石头可能已用完。查本档已开过的箱子、调查点，沿用原道具表。
	for key in state.found:
		if db.chests.get(key, db.hidden.get(key, 0)) == k:
			return true
	return false


# 首次读入旧记录时保留已持有的事实，之后卖掉、耗尽也不会变成未领过。
func remember_gifts():
	for k in GIFT_FLAGS:
		if received_before(k):
			state.flags[GIFT_FLAGS[k]] = true


# $EC74 检查前七位的 $D0。库存、待机队和未装备的马不加速。
func riding_red_hare() -> bool:
	for i in mini(7, state.order.size()):
		if RED_HARE in gear(state.order[i]):
			return true
	return false


func compatible(id: int, k: int) -> bool:
	if id == LADY:
		return false
	return slot(k) > 0 or (slot(k) == 0 and officer(id).weapon == item(k).type)


# 日版 $837D、$8D64 每人六格，同种丹药最多九份。$8C61 宝物仍占格，
# $8C6E 武器、防具移到 $6174，只有卸下来随身携带时才占格。
func used_slots(id: int) -> int:
	var rows := loadout(id)
	var used := bag(id).size()
	for r in rows:
		if slot(r[0]) == TREASURE:
			used += 1
	return used


func inventory_count(id: int) -> String:
	# 穿戴中的宝物已在 wear 内，无需再加一次随身占格。
	return "%d/%d" % [loadout(id).size() + bag(id).size(), TOTAL_SLOTS]


func important(k: int) -> bool:
	# 战斗中由携带者下令的书和锦囊占个人格，九转丹仍是剧情交付物。
	return k in [0x63, 0x64, 0x65, IMPERIAL_SEAL] or (k >= 0x6a and k <= 0x7f and k not in Items.STORY_ITEMS)


func has_imperial_seal() -> bool:
	return IMPERIAL_SEAL in state.key_items


func bag_index(id: int, k: int) -> int:
	if not state.members.has(str(id)):
		return -1
	return bag(id).find_custom(func(row): return row[0] == k)


# $8CBF 书卷不可丢弃。三件指定战役的随身物沿用战后解除限制的规则。
func can_discard(k: int) -> bool:
	if k < 8 or k > 0x7f or important(k):
		return false
	if k in Items.STORY_ITEMS:
		return not needed_for_battle(k)
	return k < 0x64


func needed_for_battle(k: int) -> bool:
	match k:
		Items.SECRET_BOOK:
			return state.chapter <= 4 and not state.flags.get("done_28", false)
		Items.STRATAGEM_BAG:
			return state.chapter <= 5 and not state.flags.get("done_42", false)
		Items.RAIN_BOOK:
			return not state.flags.get("done_112", false)
	return false


enum Receipt { PERSONAL, STOCK, IMPORTANT }


# 首次取得时指定接收人。满格就收进辎重，不占用其他人的格子。
func receive_item(k: int, stack_first := false) -> Receipt:
	if GIFT_FLAGS.has(k):
		state.flags[GIFT_FLAGS[k]] = true
	if important(k):
		receive_key(k)
		return Receipt.IMPORTANT
	if slot(k) >= 0:
		stash(k)
		return Receipt.STOCK
	# 调查宝箱沿用日版 $834F 的先叠放规则。
	if stack_first:
		for id in state.order:
			var i := room(bag(id), k)
			if i >= 0:
				bag(id)[i][1] += 1
				return Receipt.PERSONAL
	var recipient := 0 if state.order.is_empty() else leader()
	if k == Items.STRATAGEM_BAG:
		var front := Deployment.battle_ids(state, 42)
		if not front.is_empty():
			recipient = front[0]
	elif k in [Items.SECRET_BOOK, Items.RAIN_BOOK] and 8 in state.order:
		recipient = 8
	if recipient and give(bag(recipient), k):
		return Receipt.PERSONAL
	stash(k)
	return Receipt.STOCK


# 重要物品按取得顺序存编号，不含武将、数量或穿戴位。再次交还同一张地图不增加副本。
func receive_key(k: int) -> bool:
	if not important(k):
		return false
	if k not in state.key_items:
		state.key_items.append(k)
	return true


func take_key(k: int) -> bool:
	if k not in state.key_items:
		return false
	state.key_items.erase(k)
	return true


func can_carry(id: int, k: int) -> bool:
	return carry_capacity(id, k) > 0


func stack_limit(k: int) -> int:
	return 9 if k >= 0x54 and k < 0x63 else 1


# 同种丹药可以补进多格，已佩戴的宝物仍占随身格。
func carry_capacity(id: int, k: int) -> int:
	if important(k):
		return 0
	var limit := stack_limit(k)
	var space := maxi(0, LIMIT - used_slots(id)) * limit
	if limit > 1:
		for row in bag(id):
			if row[0] == k:
				space += maxi(0, limit - row[1])
	return space


# 辎重每种物品共用一行，不限格数，也不受个人每格九件和保管所六十四格的限制。
func stash(k: int, count := 1):
	if important(k):
		receive_key(k)
		return
	for row in state.armory:
		if row[0] == k:
			row[1] += count
			return
	state.armory.append([k, count, false])


func split_gear(id: int, keep_spares := false):
	var m := member(id)
	keep_spares = keep_spares or m.has("wear")
	var rows: Array = m.get("wear", [])
	for row in m.bag.duplicate():
		if slot(row[0]) < 0 or (keep_spares and not row[2]):
			continue
		m.bag.erase(row)
		if row[2]:
			rows.append(row)
		else:
			stash(row[0], row[1])
	m.wear = _fit_gear(rows)


func loadout(id: int) -> Array:
	var m := member(id)
	if not m.has("wear"):
		split_gear(id)
	return m.wear


# 试穿和确认使用同一次单槽替换，空槽的位置不随卸下其他装备而变。
func replacement(slots: Array, target: int, k: int) -> Array:
	var rows := []
	for i in slots.size():
		var key: int = k if i == target else slots[i]
		if key:
			rows.append(wear_row(key, i))
	return rows


func equipment_options(id: int) -> Array:
	return loadout(id) + state.armory + bag(id)


# 随身换装和柜台直接穿戴共用部位校验。先校验，再移出库存或扣钱。
func wear_error(id: int, k: int, slots: Array, target: int, from_bag := false) -> String:
	if not compatible(id, k):
		return "此武将不能装备这件物品"
	var group := slot(k)
	if group == TREASURE and k in slots:
		return "已装备" + item(k).name
	if target < 0 or target >= WEAR_LIMIT or mini(target, TREASURE) != group:
		return "装备位置不符"
	if group == TREASURE and not slots[target] and not from_bag and used_slots(id) >= LIMIT:
		return "随身道具已满，装备宝物需要一格"
	return ""


func wear_in_slot(id: int, k: int, slots: Array, target: int) -> String:
	var previous: int = slots[target]
	if previous:
		stash(previous)
	loadout(id).assign(replacement(slots, target, k))
	return "已装备" + item(k).name + ("，" + item(previous).name + "已放回辎重" if previous else "")


func equip(id: int, index: int, target := -1) -> String:
	var worn_rows := loadout(id)
	var options := equipment_options(id)
	if index < 0 or index >= options.size():
		return "装备不存在"
	var row: Array = options[index]
	var k: int = row[0]
	var slots := gear_slots(worn_rows)
	var group := slot(k)
	if row[2]:
		if target == -1:
			target = slots.find(k)
		if target < 0 or target >= WEAR_LIMIT or slots[target] != k:
			return "装备位置不符"
		worn_rows.remove_at(index)
		stash(k)
		return item(k).name + "已放回辎重"
	if target == -1:
		target = slots.find(0, TREASURE) if group == TREASURE else group
		if group == TREASURE and target < 0 and k not in slots:
			return "请选择要替换的宝物"
	var offset := index - worn_rows.size()
	var personal: bool = offset >= state.armory.size()
	var error := wear_error(id, k, slots, target, personal)
	if error:
		return error
	if personal:
		take(bag(id), offset - state.armory.size())
	else:
		take(state.armory, offset)
	return wear_in_slot(id, k, slots, target)


func equip_set(id: int, best: bool):
	var worn_rows := loadout(id)
	# 追击没有面板加成。最强装备保留本人已选的双剑，不替别人从辎重取走。
	var swords := gear_slots(worn_rows).find(TWIN_SWORDS)
	for row in worn_rows:
		stash(row[0])
	worn_rows.clear()
	if not best:
		return
	var picked := [0, 0, 0, 0]
	var treasures := []
	for row in state.armory + bag(id):
		var k: int = row[0]
		if not compatible(id, k):
			continue
		var group := slot(k)
		if group == TREASURE:
			treasures.append(k)
		elif not picked[group] or item(k).power > item(picked[group]).power:
			picked[group] = k
	for k in picked:
		if k:
			equip_stock(id, k)
	if swords >= TREASURE:
		equip_stock(id, TWIN_SWORDS, swords)
	# 比较实际增益，计入属性上限和不叠加的马速。相同增益先攻、再智、再速。
	for target in range(TREASURE, WEAR_LIMIT):
		if target == swords:
			continue
		var slots := gear_slots(worn_rows)
		var before := stats(id)
		var gain := 0
		var choice := 0
		for k in [XIANG_YU_GLOVES, MENGDE_BOOK, RED_HARE, SPEED_BOOTS, DILU, WHITE_HORSE]:
			if k not in treasures or k in slots:
				continue
			if used_slots(id) >= LIMIT and not bag(id).any(func(r): return r[0] == k):
				continue
			var after := stats(id, replacement(slots, target, k))
			var delta: int = after.ap - before.ap + after.iq - before.iq + after.speed - before.speed
			if delta > gain:
				gain = delta
				choice = k
		if not choice:
			break
		equip_stock(id, choice, target)


func equip_stock(id: int, k: int, target := -1):
	for i in bag(id).size():
		if bag(id)[i][0] == k:
			equip(id, loadout(id).size() + state.armory.size() + i, target)
			return
	for i in state.armory.size():
		if state.armory[i][0] == k:
			equip(id, loadout(id).size() + i, target)
			return


func stats(id: int, alternate = null) -> Dictionary:
	var raw := officer(id)
	var s := equipped_stats(raw, gear(id) if alternate == null else gear_slots(alternate))
	# $AD02、$E961 拜父后，取用装备效果后再写入固定武力和智力。
	if id == 9 and state.flags.get("guan_ping_adopted", false):
		s.strength = 170
		s.iq = 120
	return s


# 日版 $8854 → $8E04。所有我方武将（含援军）从零按当前装备算攻防。
# 武将表的攻防用于敌方，剧情战的专用数值由战斗工作区另行覆盖。
func equipped_stats(raw: Dictionary, slots: Array) -> Dictionary:
	var s := {"strength": raw.strength, "iq": raw.iq, "speed": raw.speed, "ap": 0, "ac": 0}
	if slots[0]:
		s.ap = item(slots[0]).power
	for i in range(1, TREASURE):
		if slots[i]:
			s.ac += item(slots[i]).power
	if MENGDE_BOOK in slots:
		s.iq += 20
	if XIANG_YU_GLOVES in slots:
		s.ap += GLOVES_AP
	if SPEED_BOOTS in slots:
		s.speed += 20
	s.speed += mount_speed(slots)
	for key in s:
		s[key] = mini(255, s[key])
	return s


func room(list: Array, k: int) -> int:
	var limit := stack_limit(k)
	if limit > 1:
		for i in list.size():
			if list[i][0] == k and list[i][1] < limit:
				return i
	return -1


# 剧情和拾取的备用装备默认归入辎重。转交或购买时可指定随身携带。
func give(list: Array, k: int, limit := LIMIT, personal := false) -> bool:
	if important(k):
		return receive_key(k)
	if is_same(list, state.key_items):
		return false
	if is_same(list, state.armory) or (not personal and slot(k) >= 0 and not is_same(list, state.store)):
		stash(k)
		return true
	var i := room(list, k)
	if i >= 0:
		list[i][1] += 1
	elif list.size() < limit:
		if not is_same(list, state.store):
			for key in state.members:
				if is_same(list, state.members[key].bag) and used_slots(int(key)) >= LIMIT:
					return false
		list.append([k, 1, false])
	else:
		return false
	return true


func take(list: Array, index: int, count := 1):
	list[index][1] -= count
	if list[index][1] == 0:
		list.remove_at(index)


func transfer(src: Array, index: int, dst: Array, limit := LIMIT) -> String:
	if is_same(src, state.key_items) or is_same(dst, state.key_items):
		return "重要物品不能转交"
	if is_same(src, dst):
		return "请选择其他武将"
	var k: int = src[index][0]
	if important(k):
		return "重要物品不能转交"
	if src[index][2]:
		return "请先卸下装备"
	# 保管所取回和直接转交都按接收人的随身余格处理。
	for id in state.order:
		if is_same(dst, bag(id)):
			return move_item(src, index, id)
	if not give(dst, k, limit, true):
		return "没有空位"
	take(src, index)
	return "已转交" + item(k).name


# 先核对整批容量，再补已有的格子，最后才开新格。
func _pack_items(id: int, k: int, count: int) -> bool:
	if count > carry_capacity(id, k):
		return false
	var dest := bag(id)
	var limit := stack_limit(k)
	while count > 0:
		var i := room(dest, k)
		if i < 0:
			i = dest.size()
			dest.append([k, 0, false])
		var added := mini(count, limit - dest[i][1])
		dest[i][1] += added
		count -= added
	return true


func move_item(src: Array, index: int, to: int, count := 1) -> String:
	if is_same(src, state.key_items):
		return "重要物品不能移动"
	if index < 0 or index >= src.size() or count < 1 or count > src[index][1]:
		return "道具数量不足"
	var row: Array = src[index]
	var k: int = row[0]
	if important(k):
		return "重要物品不能移动"
	var label: String = item(k).name
	if count > 1:
		label += "×%d" % count
	if to == 0:
		if is_same(src, state.armory):
			return "不能放入辎重"
		stash(k, count)
		take(src, index, count)
		return label + "已放入辎重"
	if to not in state.order or is_same(src, bag(to)):
		return "请选择其他武将"
	var unload := is_same(src, loadout(to))
	if unload and slot(k) == TREASURE:
		# 佩戴的宝物已经占一格。卸下只改变状态，无需再找空格。
		bag(to).append([k, 1, false])
	elif not _pack_items(to, k, count):
		if count > 1:
			return who(to) + "随身空位不足"
		if is_same(src, state.armory):
			return who(to) + "随身已满，" + label + "仍在辎重"
		stash(k)
		take(src, index)
		return who(to) + "随身已满，" + label + "已放入辎重"
	take(src, index, count)
	return "已卸下" + label if unload else label + "已交给" + who(to)


enum Delivery { CARRY, WEAR }


func equipment_buyer_error(id: int) -> String:
	if not id or id not in state.order:
		return "请重新选择武将"
	if used_slots(id) >= LIMIT:
		return who(id) + "的背包已满"
	return ""


func buy(id: int, k: int, delivery := Delivery.CARRY, target := -1) -> String:
	if important(k):
		return "重要物品不能买卖"
	var price: int = item(k).price
	if price <= 0 or state.gold < price:
		return "金钱不足"
	var message: String = "购得" + item(k).name
	if slot(k) >= 0:
		# 选人后到成交前可能还要选宝物槽。扣款和改动装备前重新核对本人余格。
		var error := equipment_buyer_error(id)
		if error:
			return error
		if delivery == Delivery.WEAR:
			var slots := gear(id)
			error = wear_error(id, k, slots, target)
			if error:
				return error
			var previous: int = slots[target]
			loadout(id).assign(replacement(slots, target, k))
			message += "，" + who(id) + "已装备"
			if previous:
				bag(id).append([previous, 1, false])
				message += "，" + item(previous).name + "已放入背包"
		else:
			bag(id).append([k, 1, false])
			message += "，已放入" + who(id) + "的背包"
	elif id == 0:
		stash(k)
		message += "，已放入辎重"
	elif id not in state.order:
		return "请重新选择武将"
	elif give(bag(id), k, LIMIT, true):
		message += "，已交给" + who(id)
	else:
		stash(k)
		message += "，" + who(id) + "随身已满，已放入辎重"
	state.gold -= price
	return message


func sale_price(k: int) -> int:
	if k >= 0x64 or important(k):
		return 0
	return item(k).price * 192 / 256


func sale_limit(price: int, quantity: int) -> int:
	var remaining: int = GOLD_MAX - state.gold
	if price <= 0 or remaining <= 0:
		return 0
	# 批量只收能付足全价的件数。余额不足一件时，仍允许按原规则单卖到上限。
	return mini(quantity, maxi(1, remaining / price))


func sell(id: int, index: int, worn := false, count := 1) -> String:
	var stock: Array = (loadout(id) if worn else bag(id)) if id else state.armory
	if index < 0 or index >= stock.size() or count < 1 or count > stock[index][1]:
		return "道具数量不足"
	var price := sale_price(stock[index][0])
	if price <= 0:
		return "不能出售"
	if state.gold >= GOLD_MAX:
		return "金钱已满"
	if count > sale_limit(price, stock[index][1]):
		return "金钱将超出上限"
	var money := mini(price * count, GOLD_MAX - state.gold)
	state.gold += money
	take(stock, index, count)
	return "获得 %d 金" % money


func capacity() -> int:
	var id: int = state.advisor
	if not id or not standing(id):
		return 0
	return 1 + int(stats(id).iq * state.tp / 256)


func available() -> int:
	return maxi(0, capacity() - state.spent)


# 东征降将做军师时，用装备后的当前智力匹配。图鉴在标题页还可能只有归档的装备。
const PERSONAL = preload("res://data/battle/advisors.json")


func study_school(id: int) -> int:
	var raw := officer(id)
	# 招降、信件和剧情异号共用同一人物表，装备只影响实际智力。
	if PERSONAL.data.has(raw.get("name", "")):
		return int(PERSONAL.data[raw.name])
	if not surrendered(id):
		return raw.school
	var key := str(id)
	var entry: Dictionary = state.get("members", {}).get(key, state.get("ally_book", {}).get(key, {}))
	return OldGenerals.school(db, stats(id, entry.get("wear", [])).iq)


func skills(id: int, field := false, level := 0) -> Array:
	if not id:
		return []
	return skills_for_school(study_school(id), field, level)


func skills_for_school(school: int, field: bool, level: int) -> Array:
	var top := [0, 0, 0, 0]
	var rest := []
	for k in db.schools[school]:
		if spell(k).level > (level if level else state.level):
			continue
		if field and k in [28, 29, 30]:
			continue
		if k <= 20:
			top[spell(k).kind] = k
		elif not field or k <= 30 or k in [49, 50, 51, 52]:
			rest.append(k)
	var out := []
	for k in top:
		if k and (not field or k >= 16):
			out.append(k)
	return out + rest


static func same_formation(spell_id: int, form: int) -> bool:
	return spell_id == 21 + form


func formation_notice(k: int) -> String:
	# 原卡 $B620 提示后关闭菜单。这里保留光标，连按确认不能再次扣点。
	if same_formation(k, state.form):
		return "已经是" + formation()
	if k >= 28:
		return "此阵只能在战斗中布下"
	if k > 21 and active().size() < 5:
		return "布阵需要五名可出战武将"
	if k > 21 and state.order.has(LADY):
		return "当前队伍不能布阵"
	if available() < spell(k).cost:
		return "谋略值不足"
	return ""


func apply_formation(k: int) -> String:
	var notice := formation_notice(k)
	if notice:
		return notice
	state.spent += spell(k).cost
	state.form = k - 21
	return "已布下" + formation()


func heal(id: int, value: int, revive := false) -> int:
	var m := member(id)
	if revive == standing(id):
		return 0
	var delta := mini(value, maximum(id) - m.hp)
	set_troops(id, m.hp + delta)
	if id == 3 and delta > 0:
		state.flags.erase("fushui_lead")
	return delta


# $8FA7 计费和 $B23B 恢复都看 $6615 的高位。涪水援军独胜时，
# $B123 已给零兵带队的张飞置了这一位。其他阵亡者和地图上的伤员不算。
func inn_guests() -> Array:
	var leads := Deployment.fushui_leader(state)
	return state.order.filter(func(id): return id == LADY or (id == 3 and leads) or standing(id))


func rest(revive_party := false):
	# 华佗 $B7E2 先置在队武将的健在位，不涉及编成所。
	var guests: Array = state.order if revive_party else inn_guests()
	for id in guests:
		if id != LADY:
			replenish(id)
	if 3 in guests:
		state.flags.erase("fushui_lead")
	state.spent = 0


# 日版 $8A2E 先查使用者的健在位。转交另走 $8A7F，阵亡者的药仍可取出。
func item_user_error(id: int) -> String:
	return "" if standing(id) else who(id) + "已阵亡，不能使用道具"


func use_item(id: int, index: int, target: int, world: bool, battle := false, rationed := false) -> String:
	var error := item_user_error(id)
	if error:
		return error
	var k: int = bag(id)[index][0]
	if k in Items.STORY_ITEMS:
		return "请在战斗中使用"
	var consume := true
	var msg := ""
	match k:
		0x54, 0x55, 0x56, 0x57, 0x59, 0x5a, 0x62:
			# $A46E 招魂先查是否倒地。其余丹石先从物品栏扣数，再检查目标和兵力上限。
			if k == 0x62 and standing(target):
				return "对这位武将无效"
			consume = Items.consume(k, rng)
			var valid := standing(target) or k == 0x62
			var amount := Items.amount(k)
			if rationed and k != 0x62:
				amount /= 4
			var gain := heal(target, amount, k == 0x62)
			if not valid:
				msg = "对这位武将无效"
			elif k == 0x62:
				msg = who(target) + "的伤好了"
			elif member(target).hp == maximum(target):
				msg = who(target) + "的兵力完全恢复了"
			else:
				msg = who(target) + " 恢复 %d 兵力" % gain
		0x5f, 0x60, 0x61:
			var full: bool = state.spent < int(Items.data.restore)
			state.spent = maxi(0, state.spent - int(Items.data.restore))
			msg = "刘备军谋略点完全恢复了" if full else "刘备军谋略点恢复了"
		0x5c, 0x5d:
			if battle or not world:
				return "只能在野外扎营"
			rest()
			msg = "扎营休息，兵力和谋略值已恢复"
		0x5e:
			March.countdown(state, k)
			msg = "护身烟暂时避开敌军"
		_:
			if compatible(id, k):
				return "请在装备菜单中穿戴"
			return "现在无法使用"
	if consume:
		take(bag(id), index)
	return msg


func cast_heal(k: int, id: int, target: int) -> String:
	var s := spell(k)
	var a := stats(id)
	var value: int = s.power * maxi(a.iq, a.strength) / 256
	if standing(target) == (k == 52):
		return ""
	var gain := heal(target, 400 if k == 52 else value, k == 52)
	if k == 52:
		return who(target) + "的伤好了"
	if member(target).hp == maximum(target):
		return who(target) + "的兵力完全恢复了"
	return "%s 恢复 %d 兵力" % [who(target), gain]


func gain_exp(amount: int, on_level := Callable()) -> int:
	state.xp = mini(GOLD_MAX, state.xp + amount)
	var before: int = state.level
	while state.level < 99 and state.xp >= db.xp[state.level]:
		var old_tp: int = state.tp
		state.level += 1
		grow_tp()
		# $B382 调用 $B22F 只更新 $6651 的上限，当前士兵数 $662D 原样保留。
		if on_level.is_valid():
			on_level.call(old_tp)
	return state.level - before


# 日版 $B3F4～$B426 只取随机字节的低四位。加法进位时饱和到 255。
func tp_after_roll(before: int, roll: int) -> int:
	return mini(255, before + int(db.rules.tpGain[roll & 15]))


func grow_tp():
	state.tp = tp_after_roll(state.tp, rng.randi())


func training_offer(town: Dictionary) -> int:
	# 日版 $9E27 先查等级。付钱和写入经验在柜台答复的不同帧。
	if state.level >= town.goal:
		return 0x9d
	if state.gold < town.train:
		return 0x9c
	return 0x99


func training_xp(town: Dictionary):
	state.xp = db.xp[town.goal - 1]


func training_level() -> bool:
	# 日版只更新士兵上限 $6651，不补当前士兵 $662D。
	if state.level >= 99 or state.xp < db.xp[state.level]:
		return false
	state.level += 1
	return true


func learned_at_level(id: int) -> int:
	# $A97A 写入本级新学的计策，训练场只报 $674A 的第一项。
	for k in db.schools[study_school(id)]:
		if spell(k).level == state.level:
			return k
	return 0


func collect(key: String, k: int) -> String:
	if state.found.has(key):
		return "什么也没有发现"
	state.found[key] = true
	if k < 8:
		var base: int = db.rules.goldChest[k]
		var amount := base + (rng.randi() & ((base & -base) - 1))
		state.gold = mini(GOLD_MAX, state.gold + amount)
		return "得到了 %d 金" % amount
	var received := receive_item(k, true)
	return "得到了" + item(k).name + ("，已放入辎重" if received == Receipt.STOCK else "")
