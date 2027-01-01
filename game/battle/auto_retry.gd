extends RefCounted
## 只在本场生效。由战斗界面逐帧驱动，胜负、经验、掉落和图鉴仍走正常结算。
const Guide = preload("res://game/battle/strategy_guide.gd")
const ROWS := 8
const FRAME_US := 6000
var choosing := false
var running := false
var targets: Array[int] = []
var items: Array = []
var rates := {}
var cursor := 0
var attempts := 0
var wins := 0
var last := ""
var found := 0


static func shortcut(f) -> String:
	return "F3" if KEY_G in f.mapping else "G"


# 单将与北伐补判是互斥区间，同一装备合并。只用游戏可装备槽判断，含佩戴宝物。
static func equipment(b) -> Dictionary:
	var preview = b.preview_drops()
	var out := {}
	for row in preview.by_slot:
		for k in row.items:
			if row.items[k] > 0. and b.army.slot(k) >= 0:
				out[k] = out.get(k, 0.) + row.items[k]
	if preview.late_rate > 0.:
		for k in b.LATE_GEAR:
			out[k] = out.get(k, 0.) + preview.late_rate
	return out


func open(f):
	choosing = true
	cursor = 0
	rates = {} if f._story_victory_without_rewards() else equipment(f.fight)
	items = rates.keys()
	items.sort_custom(func(a, b): return rates[a] > rates[b] if rates[a] != rates[b] else a < b)
	targets = targets.filter(func(k): return rates.has(k))
	f.menu_pad.stop()
	f.queue_redraw()


func input(f, ev: InputEventKey) -> bool:
	var k := ev.keycode
	var trigger: bool = k == KEY_F3 or (k == KEY_G and KEY_G not in f.mapping)
	trigger = trigger and not (ev.alt_pressed or ev.ctrl_pressed or ev.meta_pressed)
	if running:
		if not ev.echo and (trigger or k in f.ui.BACK):
			stop(f)
		return true
	if not choosing:
		if not trigger or f.retry_prompt or not f.can_retry():
			return false
		if not ev.echo:
			open(f)
		return true
	if ev.echo and k not in [KEY_UP, KEY_DOWN]:
		return true
	if k in f.ui.BACK or (items.is_empty() and (trigger or k in f.ui.ACCEPT)):
		choosing = false
		f.menu_pad.stop()
	elif not items.is_empty():
		if k in [KEY_UP, KEY_DOWN]:
			cursor = wrapi(cursor + (1 if k == KEY_DOWN else -1), 0, items.size())
		elif k in [KEY_LEFT, KEY_RIGHT]:
			cursor = clampi(cursor + (ROWS if k == KEY_RIGHT else -ROWS), 0, items.size() - 1)
		elif k in f.ui.ACCEPT or k == KEY_SPACE:
			if items[cursor] in targets:
				targets.erase(items[cursor])
			else:
				targets.append(items[cursor])
		elif trigger and not targets.is_empty():
			_start(f)
	f.queue_redraw()
	return true


func _start(f):
	choosing = false
	f.menu_pad.stop()
	attempts = 0
	wins = 0
	last = ""
	found = 0
	if f.current.id == "result" and f.fight.dropped_item in targets:
		_success(f)
		return
	running = true
	f.ui.battlefield.show_units(0)
	f.ui.battlefield.set_hit_shift(Vector2.ZERO)
	f.position = Vector2.ZERO
	f._retry_battle()


func stop(f):
	running = false
	f._retry_battle()
	f.queue_redraw()


func _success(f):
	found = f.fight.dropped_item
	# 只翻到掉落那一页。最后一次确认、后续剧情和存档始终交给玩家。
	while not f.current.extra.remaining.is_empty():
		f._next_result_page()
	if f.current.has("text_length"):
		f._finish_text()
	running = false
	f.ui.battlefield.present(f.host, f.retry_scene, f.retry_start.event)
	f.host.bgm.settle_battle(true)
	f.queue_redraw()


# 与发奖同一次调用中锁定命中，避免两帧间的停止键丢掉目标。
func result(f):
	attempts += 1
	var b = f.fight
	if b.ended == "win":
		wins += 1
		last = f.army.item(b.dropped_item).name if b.dropped_item else "无掉落"
		if b.dropped_item in targets:
			_success(f)
			return
	else:
		last = "战败"
	f._retry_battle()


func _miss(f):
	attempts += 1
	last = "本轮未获胜"
	f._retry_battle()


# 分帧执行，不阻塞窗口或键盘。只跳过动画、停顿和已知战报，绝不自动关闭战果页。
func advance(f):
	var until := Time.get_ticks_usec() + FRAME_US
	var b = f.fight
	for n in 256:
		if not running or (n and Time.get_ticks_usec() >= until):
			break
		if b.fixed != f.retry_start.fixed or f.thunder.phase != f.thunder.Phase.IDLE:
			running = false
			break
		match f.current.get("id"):
			"battle", "action":
				_order(f, b)
			"battle_text":
				f.next_battle_text()
			"play":
				if b.timed_exit or b.ended not in ["", "win", "lose"] or b.round_no > 128:
					_miss(f)
				elif b.ended:
					f.settle()
				elif not f.play_action():
					if f.rush:
						f.play_round()
					else:
						f.battle_root()
			_:
				# 剧情选项不自动代答。
				running = false
				break
	f.queue_redraw()


# 遵循选令时可用的计策、地形、目标和谋略预算。军师缺席或单挑时只攻击。
func _order(f, b):
	var actor = f.chosen
	var foes: Array = b.live(1)
	if foes.is_empty():
		f.settle()
		return
	var target: Dictionary = foes[0]
	for u in foes:
		if b.buffs[1].form == 9:
			if b.gate_result(u) == 0:
				target = u
				break
		elif u.iq > target.iq:
			target = u
	var skills: Array = [] if b.duel() else b.tactics()
	if not skills.is_empty():
		var used: Array = b.plans.values().map(func(p): return p.k)
		var allies: Array = b.live(0)
		var hurt := allies.filter(func(u): return u.hp * 2 < u.max_hp)
		var heal := 0
		var damage := 0
		for k in skills:
			if k > 20 or Guide.order_notice(b, k) != "":
				continue
			if k >= 16:
				heal = k
			elif not b.battle_blocks_spell(k) and b.army.spell(k).power > b.army.spell(damage).power:
				damage = k
		if actor.iq >= 150 and not b.battle_blocks_spell(34):
			var clear: bool = b.buffs[1].has(32) or b.buffs[1].has(33) or allies.any(func(u): return b.controlled(u))
			if clear and 34 in skills and 34 not in used and Guide.order_notice(b, 34) == "":
				f.plan("spell", {}, 34)
				return
			if b.buffs[1].form in [8, 9] and 48 in skills and 48 not in used and Guide.order_notice(b, 48) == "":
				f.plan("spell", {}, 48)
				return
		if not b.buffs[1].has(33):
			if heal and heal not in used and not hurt.is_empty():
				var to: Dictionary = hurt[0] if hurt.size() == 1 else b.targets(0, "spell", heal).units.back()
				f.plan("spell", to, heal)
				return
			# 穿插保护和控制，避免队伍一直用同一套指令输掉高难战。
			if attempts % 3 != 0 and actor.iq >= 150 and foes.size() >= 3:
				var ward := 33 if attempts % 3 == 1 else 32
				if ward in skills and ward not in used and not b.buffs[0].has(ward) and Guide.preview(b, actor, ward, {}).value > 0:
					f.plan("spell", {}, ward)
					return
				if 35 in skills and actor.iq >= 200:
					for u in foes:
						if b.plans.values().any(func(cmd): return cmd.k == 35 and cmd.target == u):
							continue
						if Guide.preview(b, actor, 35, u).value >= .45:
							f.plan("spell", u, 35)
							return
			if damage and (actor.iq >= 175 or b.buffs[1].has(32)):
				var to: Dictionary = b.targets(1, "spell", damage).units.back()
				if Guide.preview(b, actor, damage, foes[0]).value > 0:
					f.plan("spell", to, damage)
					return
	f.plan("hit", target, 0)


func draw(f):
	var p = f.paint
	var hotkey := shortcut(f)
	f.cover_window(Color(0.01, 0.02, 0.04, .74))
	if running:
		p.frame(308, 187, 664, 346)
		p.text(336, 236, 608, "自动重试中　·　第 %d 战" % (attempts + 1), 31, p.GOLD, 1)
		var names := "、".join(targets.slice(0, 3).map(func(k): return f.army.item(k).name))
		if targets.size() > 3:
			names += "等 %d 件" % targets.size()
		p.text(336, 300, 608, names, 28, p.WHITE, 1)
		p.text(336, 358, 608, "已胜 %d 场　上次结果　%s" % [wins, last if last else "等待结算"], 25, p.WHITE, 1)
		p.text(336, 417, 608, "获得任一目标后停在战果页", 23, p.DIM, 1)
		p.text(336, 479, 608, "%s 或返回键停止，回到本场开局" % hotkey, 24, p.GOLD, 1)
		return
	if items.is_empty():
		p.frame(340, 278, 600, 164)
		p.text(365, 327, 550, "本场没有可刷的装备", 30, p.GOLD, 1)
		p.text(365, 391, 550, "按返回键继续战斗", 25, p.WHITE, 1)
		return
	p.frame(296, 35, 688, 650)
	var start := (cursor / ROWS) * ROWS
	p.text(332, 83, 374, "自动重试　选择装备", 30, p.GOLD)
	p.text(706, 83, 242, "第 %d / %d 页" % [1 + start / ROWS, ceili(float(items.size()) / ROWS)], 23, p.DIM, 2)
	p.text(332, 135, 400, "已选 %d 件 · 任意一件即停" % targets.size(), 24, p.WHITE)
	p.text(741, 135, 207, "每胜掉率", 23, p.DIM, 2)
	p.line(329, 164, 622)
	for i in range(start, mini(start + ROWS, items.size())):
		var k: int = items[i]
		var y := 193 + (i - start) * 46
		var ink = p.GOLD if k in targets or i == cursor else p.WHITE
		if i == cursor:
			f.draw_rect(Rect2(322, y - 21, 636, 42), Color(.82, .65, .3, .20))
			p.text(330, y, 36, ">", 26, p.GOLD, 1)
		p.text(370, y, 84, "已选" if k in targets else "", 22, p.GOLD)
		p.text(462, y, 310, f.army.item(k).name, 26, ink)
		p.text(777, y, 170, "%.2f%%" % (100. * rates[k]), 25, ink, 2)
	p.line(329, 546, 622)
	p.text(328, 574, 624, "上下选择　左右翻页　确认勾选或取消", 23, p.WHITE, 1)
	var action := "请先勾选目标" if targets.is_empty() else "%s 开始自动重试" % hotkey
	p.text(328, 616, 624, action + "　返回键关闭", 25, p.GOLD, 1)
	p.text(328, 652, 624, "重打会放弃当前战果　不消耗背包道具", 21, p.DIM, 1)
