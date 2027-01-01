extends RefCounted
## 行军顺序、预备队和剧情离队分开管理。暂离武将不能在编成所被提前召回。
const Rules = preload("res://game/state/deployment.gd")
const WU := Rules.WU
const Book = preload("res://game/state/enemy_book.gd")
var army
var s: Dictionary:
	get:
		return army.state


func _init(party):
	army = party


func join(id: int, inherit := 0):
	if s.members.has(str(id)):
		return
	var bags: Dictionary = s.flags.get("left_gear", {})
	var source := str(inherit if inherit else id)
	# 离队后保留空槽标记，避免本人归队或后任接槽时从初始表再领一份。
	# 未收朱灵时，陈登仍使用从未发放过的槽 2 初始行装。
	var returning := bags.has(source)
	var bag: Array = [] if returning else army.db.bags.get(source, []).duplicate(true)
	if returning:
		_return_rows(bags[source])
		bags.erase(source)
	s.members[str(id)] = {"hp": army.maximum(id), "bag": bag}
	army.split_gear(id, source in ["12", "201", "240"])
	if s.order.size() < Rules.limit(s) and not Rules.stationed(s, id):
		# 徐庶辞行时空出一席，孔明入队时保持其他人的相对顺序。
		if s.chapter == 3 and id == 8 and s.flags.has("xinye_slot"):
			s.order.insert(clampi(s.flags.xinye_slot, 0, s.order.size()), id)
			s.flags.erase("xinye_slot")
		else:
			s.order.append(id)
	elif not s.reserve.has(id):
		s.reserve.append(id)
	if Book.recruitable(id):
		army.collection_changed.emit([])


# $993A / $996A 两组人各按谈话先后追加。$801D 再入队时补足本人的兵力，
# 归队不从武将表重建行装。
func reunite_at_manor(guan: bool):
	s.flags["guan_returned" if guan else "zhang_returned"] = true
	var pair := [2, 12] if guan else [3, 11]
	for id in pair:
		if s.members.has(str(id)):
			army.replenish(id)
	arrange(s.order + pair, false)


# $8869 → $811D。只给刘关张补兵，其他人按原始槽 0、1、2、3 接到队尾。
func enter_jingzhou():
	for id in [1, 2, 3]:
		if s.members.has(str(id)):
			army.replenish(id)
	arrange([1, 2, 3, 9, 12, 7, 11])


# 陈登筑城后复命、孔明造好连弩后归队，不自动取走辎重。
# $801B / $8013 有空位才追加到队尾，满员时保留原来的编成所记录。
func return_from_post(id: int):
	if not s.members.has(str(id)):
		join(id)
	elif id in s.reserve and s.order.size() < Rules.limit(s) and not Rules.stationed(s, id):
		s.reserve.erase(id)
		s.order.append(id)
	army.replenish(id)
	sync_story()


func item_lists(item: int) -> Array:
	if army.important(item):
		return []
	var lists: Array = [s.store, s.armory]
	for id in s.order + s.reserve:
		lists.append(army.bag(id))
		lists.append(army.loadout(id))
	# 保留原来对暂离武将所带普通战斗用书的查找规则。
	if s.chapter >= 4 and item >= 0x64:
		lists.append_array(s.flags.get("left_gear", {}).values())
	return lists


func carries(item: int) -> bool:
	if army.important(item):
		return item in s.key_items
	for list in item_lists(item):
		for row in list:
			if row[0] == item:
				return true
	return false


func give(item: int) -> bool:
	army.receive_item(item)
	return carries(item)


func leave(ids: Array):
	if not s.flags.has("left_gear"):
		s.flags.left_gear = {}
	var bags: Dictionary = s.flags.left_gear
	for id in ids:
		if not s.members.has(str(id)):
			continue
		_release_officer(id)
		# 初始槽和剧情交接仅记已发放；夫人、徐庶等不写入存档白名单以外的键。
		if id in [2, 3, 7, 8, 15, 32, 201, 240]:
			bags[str(id)] = []
	ensure_active()


func return_guest(id: int):
	leave([id])


func remove_item(item: int) -> bool:
	if army.important(item):
		return army.take_key(item)
	for list in item_lists(item):
		for i in range(list.size()):
			if list[i][0] == item:
				army.take(list, i)
				return true
	return false


func _return_rows(rows: Array):
	for row in rows:
		army.stash(row[0], row[1])
	rows.clear()


func _return_gear(id: int):
	_return_rows(army.loadout(id))
	_return_rows(army.bag(id))


# 老档会把行装封存在离队者的旧槽或单独保存的冀州刘备身上。只移动实物一次。
func restore_departed_gear():
	var bags: Dictionary = s.flags.get("left_gear", {})
	for key in bags:
		if not s.members.has(key):
			_return_rows(bags[key])
	if not s.members.has("1"):
		var liu: Dictionary = s.flags.get("chapter_two_liu", {}).get("members", {}).get("1", {})
		_return_rows(liu.get("wear", []))
		_return_rows(liu.get("bag", []))


# 编成所手动调将时交接行装。
func transfer(id: int, joining: bool):
	var source: Array = s.reserve if joining else s.order
	var target: Array = s.order if joining else s.reserve
	assert(id in source and id not in target)
	source.erase(id)
	target.append(id)
	if joining:
		# 满队时招降的将领第一次调出也空装。不能从辎重替他自动挑走装备。
		if not army.member(id).erase("waiting_bare"):
			army.equip_set(id, true)
		# $9137 编成所补足健在者。
		if army.standing(id):
			army.replenish(id)
	else:
		if s.advisor == id:
			s.advisor = 0
		_return_gear(id)


# 只回收实际撤下的人。留队者对调行军次序不动装备。
func return_leaving_gear(next: Array):
	for id in s.order:
		if id not in next:
			_return_gear(id)


func arrange(first: Array, keep_others := true):
	var pool: Array = s.order + s.reserve
	var next: Array = []
	for id in first + (s.order if keep_others else []):
		if next.size() >= Rules.limit(s):
			break
		if pool.has(id) and not Rules.stationed(s, id):
			next.append(id)
			pool.erase(id)
	# 博望坡的四路伏兵仍参加同一场战斗，由战斗系统直接接回出阵席。
	var ambush: bool = (
		s.chapter == 3 and s.flags.get("chapter_three", -1) == Rules.Three.Step.BOWANG
		and not s.flags.get("done_23", false) and next == Rules.BOWANG
	)
	return_leaving_gear(next + [2, 3, 9, 12] if ambush else next)
	s.order = next
	s.reserve = pool
	ensure_active()


# $9A44、$B09F 按指定名单点将，兵力补满。
func muster_story_pair(ids: Array):
	s.erase("march_slots")
	s.advisor = 0
	for id in ids:
		if not s.members.has(str(id)):
			join(id)
		army.replenish(id)
	arrange(ids, false)


# $B3A9 → $8013/$800F/$8007 接到原队尾，临时援兵和两名留守武将均重新补满。
func fushui_relief():
	s.flags.rein_done = true
	var tail := [8, 11, 2]
	for id in tail:
		if not s.members.has(str(id)):
			join(id)
		army.replenish(id)
	# $8068 新归队者写 $80，原队的军师位不变。
	arrange(s.order + tail, false)


func ensure_active():
	if army.active().is_empty() and not Rules.fushui_leader(s) and not Rules.luofeng_retreat(s):
		# 全灭后仅恢复可出征武将。留守者和夫人都不能补位。
		var available: Array = s.reserve.filter(
			func(id): return id != Rules.LADY and not Rules.stationed(s, id) and army.standing(id)
		)
		if available and s.order.size() < Rules.limit(s):
			s.reserve.erase(available[0])
			s.order.push_front(available[0])
		else:
			for id in s.order:
				if id != Rules.LADY:
					army.set_troops(id, 1)
	# $91C2 调出武将不动 $6768，读档、换人也不按途中人数解阵。
	# $9722 进战场后按实际参战人数处理，另见 Battle.check_formation。
	if not s.order.has(s.advisor):
		s.advisor = 0


func sync_story():
	if s.flags.has("pursuit") or s.flags.has("vanguard") or s.flags.has("changban"):
		return
	if Rules.ambush(s):
		# $9A6C 仅在点将时指定孔明领队。之后玩家可以对调二人，读档时不再点将。
		if s.order.size() == Rules.BOWANG.size() and Rules.BOWANG.all(func(id): return id in s.order):
			ensure_active()
		else:
			arrange(Rules.BOWANG, false)
		return
	# 接诏时以及恢复极早期的精简队伍时补上军师。已有的成员保留兵力和装备。
	if s.flags.has("east") and not s.members.has("8"):
		join(8)
	var required: Array = []
	for id in s.order + s.reserve:
		if Rules.must_march(s, id):
			required.append(id)
	# 保留玩家队列，只将缺席的固定成员补进满队的可替换位置。
	var next: Array = s.order.filter(func(id): return not Rules.stationed(s, id))
	for id in required:
		if not next.has(id):
			next.append(id)
	while next.size() > Rules.limit(s):
		var index := next.size() - 1
		while index >= 0 and (next[index] in required or next[index] == s.advisor):
			index -= 1
		if index < 0 and s.advisor not in required:
			index = next.find(s.advisor)
		next.remove_at(index if index >= 0 else next.size() - 1)
	arrange(next, false)
	# 读档也走这里，连同已在预备队的留守武将一起处理。清空实物后重复同步不会补发。
	if not Rules.East.stage(s):
		for id in s.reserve:
			if Rules.long_post(s, id):
				_return_gear(id)


# 只看当前名册中的招降标记。图鉴存有曾经归降的记录，不能据此解雇同名剧情武将。
func is_surrendered_officer(id: int) -> bool:
	if Rules.East.stage(s):
		if id == 171 or id in s.flags.east.get("main",{}).get("order",[]):
			return false
	else:
		return false
	if id not in s.order and id not in s.reserve:
		return false
	return (
		not Rules.locked(s, id)
		and not Rules.stationed(s, id)
		and army.surrendered(id, s.members.get(str(id), {}))
	)


func dismiss(id: int) -> bool:
	if not is_surrendered_officer(id):
		return false
	if id in s.order and army.standing(id) and army.active().size() <= 1:
		return false
	_release_officer(id)
	army.collection_changed.emit([])
	return true


func _release_officer(id: int):
	Book.archive(army, id)
	_return_gear(id)
	s.order.erase(id)
	s.reserve.erase(id)
	s.members.erase(str(id))
	if s.advisor == id:
		s.advisor = 0


func restore_story():
	if s.chapter == 6 and s.flags.get("chapter_six", -1) == Rules.Six.Step.EPILOG:
		Rules.East.start(s)
	restore_departed_gear()
	# 旧版允许八个随队槽，追击败退还可能把东吴五将留在队中。
	var f: Dictionary = s.flags
	if (
		s.chapter == 4
		and s.order.size() == 5
		and WU.all(func(id): return id in s.order)
		and not f.has("pursuit")
	):
		s.order = s.reserve.slice(0, 7)
		s.reserve = s.reserve.slice(7)
		leave(WU)
		f.erase("chibi_started")
		f.chapter_four = Rules.Four.Step.RED
	if s.chapter == 5:
		# 旧版可在南郡换成吕布五人后存档。恢复原队后回到能重新触发夺城的关口。
		var stage: int = f.get("chapter_five", -1)
		if f.has("vanguard"):
			recall_lu()
		if stage == Rules.Five.Step.FANCHENG and not f.get("done_40", false):
			reset_nan()
		if stage == Rules.Five.Step.JINNANG:
			f.done_41 = true
			f.erase("done_42")
			f.erase("done_43")
		if f.get("resume_fight", -1) == 48:
			join(8)
			if s.members.has("67"):
				leave([67])
		if stage >= Rules.Five.Step.LINGLING:
			f.fan_taken = true
			if stage > Rules.Five.Step.LINGLING:
				f.done_46 = true
			if stage > Rules.Five.Step.GUIYANG:
				f.done_47 = true
				f.done_48 = true
			if stage > Rules.Five.Step.WULING:
				f.done_49 = true
		f.erase("resume_fight")
	if s.chapter == 6 and f.get("chapter_six", -1) == Rules.Six.Step.LUOFENG and f.get("done_66", false):
		join(8)
	if s.chapter >= 3 or s.order.size() > Rules.limit(s):
		sync_story()


# $82DD/$8314 樊城先以吕布部队夺城，战后换回原队。
func reset_nan():
	s.flags.erase("done_34")
	s.flags.erase("done_38")
	s.flags.chapter_five = Rules.Five.Step.NANJUN


func deploy_lu(feast := false):
	if s.flags.has("vanguard"):
		return
	var order: Array = s.order.filter(func(id): return id not in Rules.LU)
	var reserve: Array = s.reserve.filter(func(id): return id not in Rules.LU)
	s.flags.vanguard = {
		"order": order,
		"reserve": reserve,
		"advisor": s.advisor,
		"march_slots": Rules.March.slots(s).duplicate()
	}
	if feast:
		# 日版 $A74E 移除孔明，$A78B 经 $8013 以普通武将身份重新入队，随后才调用 $82DD 备份。
		if s.advisor == 8:
			s.flags.vanguard.advisor = 0
		order.erase(8)
		order.append(8)
		s.flags.vanguard.banquet = true
	var group := [8, 67] if feast else Rules.LU
	for id in group:
		join(id)
	if feast:
		army.replenish(8)
	temporary_party(group)


func recall_lu():
	var original: Dictionary = s.flags.get("vanguard", {})
	s.flags.erase("vanguard")
	if original:
		s.order = original.order
		s.reserve = original.reserve
		s.advisor = original.advisor
		s.march_slots = original.get("march_slots", [])
		# $8314 只还原出阵前的队列、状态和兵力。阵形沿用战后结果。
		if original.get("banquet", false):
			army.replenish(8)
	leave(Rules.LU)
	sync_story()


func deploy_wu():
	if s.flags.has("pursuit"):
		return
	s.flags.pursuit = {
		"order": s.order.duplicate(),
		"reserve": s.reserve.duplicate(),
		"advisor": s.advisor,
		"form": s.form,
		"march_slots": Rules.March.slots(s).duplicate()
	}
	for id in WU:
		join(id)
	temporary_party(WU)


func temporary_party(ids: Array):
	var pool: Array = s.order + s.reserve
	# 赤壁追击与吕布先锋只临时切换战斗席位，原队在战后整队接回。
	if not s.flags.has("pursuit") and not s.flags.has("vanguard"):
		return_leaving_gear(ids)
	s.order = ids.duplicate()
	s.erase("march_slots")
	for id in ids:
		pool.erase(id)
		# 赤壁 $BB0A、$BC6A 经 $801D 重新编入伏兵。$8080 把三字节兵力上限写回当前兵力。
		if s.flags.has("pursuit"):
			army.replenish(id)
	s.reserve = pool
	s.advisor = 0
	# 赤壁、樊城、桂阳均在 $9722 按实到人数判断。长坂独行另存主队状态。
	if s.flags.has("changban"):
		s.form = 0
	ensure_active()


func recall_wu(victory := true):
	var relief: Dictionary = s.flags.get("pursuit", {})
	if relief.is_empty():
		return
	s.flags.erase("pursuit")
	s.order = relief.order
	s.reserve = relief.reserve
	leave(WU)
	if victory:
		# 日版 $BDA9 撤队，$BDAC 倒读 $BDF2。六人都以 $80 归队，乌林解散的阵形不恢复。
		s.advisor = 0
		s.erase("march_slots")
		for id in [2, 3, 11, 8, 12, 9]:
			if s.members.has(str(id)):
				army.replenish(id)
		arrange([2, 3, 11, 8, 12, 9, 238], false)
	else:
		# 追击中断时回到赤壁战前，允许重试。
		s.advisor = relief.advisor
		s.march_slots = relief.get("march_slots", [])
		s.form = relief.form
		ensure_active()
