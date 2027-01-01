extends SceneTree
## 仅构造内存队伍，不连接共享图鉴或正式存档。在工程目录运行 godot --headless --script tests/return_departing_gear.gd
const Army = preload("res://game/state/army.gd")
const Roster = preload("res://game/state/party_roster.gd")
const Records = preload("res://game/state/records.gd")
const Changban = preload("res://game/state/changban_party.gd")
const Commands = preload("res://game/story/story_commands.gd")

class Field:
	var army
	var s
	func refresh():
		pass
	func update_walk():
		pass

class Campaign extends "res://game/story/campaign_runtime.gd":
	func transfer_party(_site: Array, _keep_music := false, _in_line := false):
		pass

var a := Army.new()
var r := Roster.new(a)
var rec := Records.new()
var c := Campaign.new()
var s: Dictionary
var failed := 0
var checked := 0


func check(ok: bool, label: String):
	checked += 1
	if not ok:
		printerr("FAIL ", label)
		failed += 1


func fresh(chapter := 1):
	a.reset()
	s = a.state
	s.chapter = chapter
	c.field.s = s
	s.armory = [[84, 14, false]]
	s.key_items = [Army.IMPERIAL_SEAL]


func outfit(id: int):
	if not s.members.has(str(id)):
		r.join(id)
	# 穿戴防具和宝物，另有备用装备、两叠丹药及剧情战斗用书。
	a.member(id).wear = [[36, 1, true], [80, 1, true, 4]]
	a.member(id).bag = [[44, 1, false], [84, 9, false], [84, 3, false], [106, 1, false]]


func counts(rows: Array) -> Dictionary:
	var result := {}
	for row in rows:
		result[row[0]] = result.get(row[0], 0) + row[1]
	return result


func expected(ids: Array) -> Dictionary:
	var rows: Array = s.armory.duplicate(true)
	for id in ids:
		rows.append_array(a.bag(id))
		rows.append_array(a.loadout(id))
	return counts(rows)


func verify(ids: Array, stock: Dictionary, label: String):
	check(stock == counts(s.armory), label + " / 数量")
	for id in ids:
		if s.members.has(str(id)):
			check(a.loadout(id).is_empty() and a.bag(id).is_empty(), label + " / 空身")
		check(s.flags.get("left_gear", {}).get(str(id), []).is_empty(), label + " / 无遗留")
	check(rec._valid_detached_gear(s.flags) and rec._valid_armory(s.armory), label + " / 存档字段")
	check(s.key_items == [Army.IMPERIAL_SEAL], label + " / 重要物品")


func _initialize():
	a.setup()
	rec.setup(null, a, false)
	c.field = Field.new()
	c.field.army = a
	c.roster = r
	c.host = c.field

	fresh()
	outfit(7)
	var stock := expected([7])
	s.advisor = 7
	r.transfer(7, false)
	verify([7], stock, "编成所")
	check(s.advisor == 0, "撤去军师")

	fresh()
	outfit(2)
	outfit(3)
	var kept := a.member(3).duplicate(true)
	stock = expected([2])
	r.arrange([3, 2, 1], false)
	check(counts(s.armory) == {84:14}, "调序不卸装")
	r.arrange([3, 1], false)
	verify([2], stock, "剧情调入预备队")
	check(kept == a.member(3), "保留随行者")
	r.arrange([3, 1], false)
	verify([2], stock, "重复编队")

	for pair in [[201, 7], [240, 32], [32, 33], [8, 8], [15, 15], [250, 9]]:
		fresh()
		outfit(pair[0])
		stock = expected([pair[0]])
		r.leave([pair[0]])
		verify([pair[0]], stock, "离队 %d" % pair[0])
		r.join(pair[1], pair[0])
		verify([pair[1]], stock, "重入/接替 %d" % pair[1])

	for guest in [256, 33]:
		fresh()
		outfit(guest)
		kept = a.member(1).duplicate(true)
		stock = expected([guest])
		r.return_guest(guest)
		verify([guest], stock, "客将辞行")
		check(kept == a.member(1), "不转给刘备")

	fresh(6)
	outfit(18)
	stock = expected([18])
	s.advisor = 18
	Commands._western_campaign(c, ["jiang_stays"])
	verify([18], stock, "姜维留守")
	check(18 in s.reserve and s.advisor == 0, "姜维离队")

	fresh(2)
	s.flags.chapter_two_view = "liu"
	outfit(1)
	outfit(2)
	stock = expected([1, 2, 3])
	c.swap_parties()
	verify([1, 2, 3], stock, "刘备留冀州")
	outfit(2)
	stock = expected([2])
	c.swap_parties()
	verify([1, 2, 3], stock, "切回刘备")

	fresh(4)
	outfit(11)
	outfit(2)
	stock = expected([1, 2, 3])
	kept = a.member(11).duplicate(true)
	Changban.begin(c)
	verify([1, 2, 3], stock, "长坂分兵")
	check(kept == a.member(11), "赵云未离队")
	Changban.restore(c)
	verify([1, 2, 3], stock, "长坂归队不复制")

	fresh(6)
	s.flags.east = {"stage":"done"}
	outfit(135)
	a.member(135).surrendered = true
	stock = expected([135])
	check(r.dismiss(135), "解雇")
	verify([135], stock, "招降武将解雇")

	fresh(2)
	s.flags.left_gear = {"201":[[84, 7, false], [36, 1, true]]}
	for i in 2:
		r.restore_story()
		verify([201], {84:21, 36:1}, "旧档重复恢复")
	fresh(2)
	s.flags.chapter_two_liu = {"members":{"1":s.members["1"]}}
	outfit(1)
	kept = a.member(1).duplicate(true)
	r.restore_story()
	check(kept == a.member(1), "合队后读档不动刘备随身物品")
	s.members.erase("1")
	s.order.erase(1)
	stock = counts(s.armory + kept.wear + kept.bag)
	for i in 2:
		r.restore_story()
		verify([1], stock, "冀州旧档刘备离队")

	fresh(3)
	for id in [2, 3, 8, 9, 11, 12]:
		outfit(id)
	s.flags.chapter_three = a.Deployment.Three.Step.BOWANG
	s.flags.sword_seal = true
	stock = expected([1])
	r.sync_story()
	verify([1], stock, "博望坡留守")
	for id in [2, 3, 9, 12]:
		check(not a.loadout(id).is_empty(), "博望坡伏兵仍在战斗中")

	fresh(4)
	outfit(11)
	kept = a.member(11).duplicate(true)
	r.deploy_wu()
	outfit(235)
	stock = expected(r.WU)
	r.temporary_party([11])
	r.temporary_party([3])
	r.recall_wu(false)
	verify(r.WU, stock, "赤壁客将退场")
	check(kept == a.member(11), "赤壁连战赵云保留装备")

	fresh(5)
	r.sync_story()
	outfit(11)
	kept = a.member(11).duplicate(true)
	r.deploy_lu()
	outfit(67)
	stock = expected(a.Deployment.LU)
	r.recall_lu()
	verify(a.Deployment.LU, stock, "吕布先锋离队")
	check(kept == a.member(11), "原队临时让出战位")
	c.ferry.free()
	print("CHECKS ", checked, " FAILURES ", failed)
	quit(1 if failed else 0)
