extends RefCounted
## 只读预览。战场状态以选令时为准，执行仍按当时局势重新判定。
const Rules = preload("res://game/battle/stratagems.gd")
const Form = preload("res://game/battle/formation_rules.gd")
const LABELS := {
	31: "计伤减半", 32: "挡敌军普攻", 33: "挡敌计", 34: "解除敌计",
	35: "令敌将阵亡", 36: "暂停行动", 37: "令敌军内斗", 38: "持续倒戈",
	39: "持续停手", 41: "单将防御降三成", 42: "破全军城防", 43: "撤出野战",
	44: "减谋略20", 46: "反弹一次伤害计", 47: "削去约半兵力", 48: "破敌阵",
	49: "免毒地伤害", 50: "闪避+25%", 51: "离开迷宫", 52: "复活并补最多400兵",
	40: "全军物伤增五成", 45: "每阵回谋略40", 53: "全军所受物伤减半",
	54: "普攻追伤五成", 55: "单将物伤加倍", 56: "主将及相邻两位",
	57: "敌军补兵降至25%", 58: "挨打后反击一次", 59: "单敌威力8000",
	60: "解除疑心、离间", 61: "全军逐将减防三成"
}


static func percent(value: float) -> String:
	return String.num(value * 100., 2).trim_suffix(".0") + "%"


static func signed_value(value: int) -> String:
	return ("+" if value > 0 else "") + str(value)


static func effect(k: int) -> String:
	if k < 16:
		if k in [11, 12]:
			return "落木" if k == 11 else "流木"
		return ["火攻", "水攻", "落石"][(k - 1) / 5]
	if k <= 20:
		return "恢复兵力"
	return LABELS.get(k, "")


# 只在大地图解释周围 5×5 格。城镇的建筑和伐吴预设条件不能按野外景物推断。
const TERRAIN_RULES := ["两格内有水不能用火", "两格内需有水域", "两格内需有山地或丘陵"]


# 列表、选人和按确认共用同一顺序。免策、静寂等出手时才判定的效果不能在这里拦截。
static func order_notice(b, k: int, side := 0) -> String:
	if k == 61 and b.live(1 - side).all(func(v): return v.status.has(41)):
		return "敌军已全员减防"
	if side == 0:
		if k == 45:
			if b.plans.values().any(func(cmd): return cmd.action == "spell" and cmd.k == 45):
				return "本回合已下令智复"
			return b.restore_notice()
		var notice: String = b.formation_notice(k)
		if notice:
			return notice
	var spell: Dictionary = b.army.spell(k)
	if not b.eligible(k, side):
		if k == 21:
			return "已经是" + spell.name
		if k == 28 and b.buffs[1 - side].form == 7:
			return "敌军已布背水阵"
		if not b.on_world_map:
			return "此战地形不支持" + spell.name
		return TERRAIN_RULES[1 if k == 28 else spell.kind]
	if spell.kind == 4 and not b.enough_members(k, b.live(side).size()):
		return "布阵需要五人"
	if side == 0 and spell.cost > b.available_tp():
		return "谋略值不足"
	return ""


# 统计 FC 同一随机字产生的联合分布。普通判定各档等频；带半数拦截时，
# 第 1、4 号桶相对等分各少、多 1/131072。暗杀追判在每一桶内均匀分布。
static func chance(rate: int, half: bool, kill_iq := 256) -> float:
	var hits := clampi(rate, 0, 16)
	var value := hits / 16.
	if half:
		value *= .5
		if hits >= 2 and hits <= 4:
			value -= 1. / 131072.
	return value * clampi(kill_iq, 0, 256) / 256.


static func result(value: float, why: String, note := "") -> Dictionary:
	return {"value":value, "rate":percent(value), "why":why, "note":note}


static func preview(b, caster: Dictionary, k: int, unit: Dictionary) -> Dictionary:
	var notice := order_notice(b, k, caster.side)
	if notice:
		return result(0., notice)
	if k in range(21,31):
		if k != 30:
			return result(1., "解除当前阵型" if k == 21 else "布阵需要五人")
		return result(1., "阵眼须在场") if unit.is_empty() or b.fielded(unit) else result(0., "阵眼已退场")
	var direct := unit.is_empty()
	var difficulty: int = 0 if b.cartridge_reference else b.SUPPORT_DIFFICULTY.get(k, 0)
	var v: Dictionary = b.strategy_target(caster, k, b.default_spell_target(k) if direct else unit)
	if v.is_empty():
		return result(0., "目标不在场")
	var own: int = b.buffs[caster.side].form
	var other: Dictionary = b.buffs[1 - caster.side]
	var gate := Rules.gate(k, b.fielded(v), other.has(33), own, other.form, b.rules.stop)
	if gate == Rules.Gate.BLOCKED:
		return result(0., "免策阻挡")
	if gate == Rules.Gate.INVALID:
		if direct and not b.fielded(v):
			return result(0., "我方首将已退场" if v.side == caster.side else "敌方首将已退场")
		return result(0., "目标已退场" if not b.fielded(v) else "静寂阵禁用")
	if gate == Rules.Gate.REVIVE:
		return result(0., "目标仍在场") if b.fielded(v) else result(1., "仅限阵亡武将")
	if gate == Rules.Gate.HEAL:
		return result(1., "兵力已满" if v.hp==v.max_hp else "在场必成")
	if b.battle_blocks_spell(k):
		return result(0., "此战禁用")
	if Rules.encouraged(v, k):
		return result(0., "定心保护中")
	if k == 60:
		var note := "免疫疑心、离间三回合"
		if v.status.has(38) or v.status.has(39):
			note = "不能解除缚杀、叛离"
		elif v.status.has(60):
			note = "刷新为三回合"
		elif v.status.has(36) or v.status.has(37):
			note = "立即解除并保护三回合"
		return result(1., note)
	if k in Rules.SUPPORT:
		return result(1., "生效三回合" if k in [40, 55, 58] else "在场必成")
	if k==35 and v.id in b.jp.noKill:
		return result(0., "不可暗杀")
	if k==43 and b.fixed>=0:
		return result(0., "此战不可撤离")
	if k==48 and not other.form:
		return result(0., "敌军无阵")
	if k == 47 and b.terrain in [6, 7, 11]:
		return result(0., "此处不能设陷井")
	var raw: int = b.hit_threshold(k,caster.iq,v.iq,own,other.form)
	if not raw:
		if own == 7 and (k < 11 or k in [43, 56]):
			return result(0., "背水阵禁用")
		return result(0., "阵法减半后为零")
	var half: bool = k in b.rules.halfHit
	var probability := chance(raw, half, caster.iq if k==35 else 256)
	var delta := signed_value(caster.iq - (difficulty if difficulty else int(v.iq)))
	var why := "智差" + delta
	var eq := percent(mini(16,raw)/16.)
	if difficulty:
		why = "难度%d　" % difficulty + why
	elif direct:
		why = "对" + v.title + "　" + why
	var mod: bool = other.form in [4,9] or (own==2 and b.army.spell(k).kind==1) or own==5 or (own==8 and other.form!=8)
	if half:
		eq += "×50%"
	if k==35:
		eq += "×" + percent(caster.iq/256.)
	if half or mod:
		why += "　" + ("阵后" if mod else "") + eq
	return result(probability, why, target_note(b, caster, k, v))


# 命中和实际收益分开显示。已失防、谋略耗尽等情况仍走原来的命中判定。
static func target_note(b, caster: Dictionary, k: int, v: Dictionary) -> String:
	var own: Dictionary = b.buffs[caster.side]
	var other: Dictionary = b.buffs[1 - caster.side]
	if v.status.has(46) and (k <= 15 or k in [47, 56, 59]):
		return "命中会反弹"
	if k == 41:
		return "已减防三成" if v.status.has(41) else "防御%d→%d" % [b.combat_defense(v), b.combat_defense(v) * 7 / 10]
	if k == 42:
		if b.fixed < 0:
			return "敌军没有城防"
		if own.has(42):
			return "已失去城防"
	if k == 44 and not caster.side:
		return "减谋略" + str(mini(20, v.sp)) if v.sp else "谋略已空"
	if k == 47:
		# 陷井用当前兵力，减策后再加一。固定伤害不需要预掷随机数。
		var hit: int = b.tactical_damage(k, caster.iq, 0, own.form, other.form, 1, other.has(31), v.hp)
		return "损兵" + str(mini(hit, v.hp))
	if k in [31, 32, 33, 50] and own.has(k):
		return "已经生效"
	if k == 50 and own.form == 8:
		return "闪避不叠加"
	if k in [36, 37, 38, 39, 46] and v.status.has(k):
		return "已经生效"
	return ""


# 待选人时显示范围。进入选人后只显示光标所在将的精确结果。
static func summary(b, caster: Dictionary, k: int) -> Dictionary:
	var sp: Dictionary = b.army.spell(k)
	if not sp.target and k != 61:
		return preview(b, caster, k, {})
	var notice := order_notice(b, k, caster.side)
	if notice:
		return result(0., notice)
	var options: Array = b.targets(0 if sp.target==1 else 1, "spell", k).units
	var low := 2.
	var high := -1.
	var best := {}
	var common_note := ""
	var all_full := true
	for u in options:
		if u.get("all",false) or (b.fielded(u)==(k==52)) or (k == 61 and u.status.has(41)):
			continue
		var item := preview(b,caster,k,u)
		if best.is_empty():
			common_note = item.note
		elif item.note != common_note:
			common_note = ""
		if u.hp < u.max_hp:
			all_full = false
		low = minf(low,item.value)
		if item.value>high:
			high = item.value
			best = item
	if best.is_empty():
		return result(0., "没有阵亡武将" if k==52 else "没有可选目标")
	if high <= 0. or k == 52:
		return best
	if recovery_spell(k):
		best.why = "可选单人或全体" if b.live(caster.side).size() > 1 else "恢复兵力"
		if all_full:
			best.why = "在场武将已满兵"
		return best
	if low!=high:
		best.rate = percent(low)+"~"+percent(high)
	best.note = common_note
	best.why = "生效三回合" if k in Rules.TIMED_UNIT else "按智差判定"
	if k == 61:
		best.why = "逐将判定，与嘲骂不叠加"
	if k in b.rules.halfHit:
		best.why = "基础率×50%"
	if k==35:
		best.why = "基础率×50%×"+percent(caster.iq/256.)
	return best

const FORM_NOTES := [
	["解除现有阵形，恢复通常攻防。", "不耗策略点，人数不足也能解阵。"],
	["第三位主攻，全队承伤增加。", "第三位普攻提高五成，其余四位提高两成。"],
	["全队提速，攻击冲方阵时连击。", "我方水计的威力和命中档都减半。"],
	["一三五位主攻，二四位主守。", "遇白马阵，阵法攻防加成失效且会被连击。"],
	["首尾重守轻攻，二至四位主攻。", "敌方计策的命中档减半，向下取整。"],
	["第三将主攻，首尾攻低、承伤少。", "计策加三档，遇鱼鳞、八卦改为减半。"],
	["五将并列，提速抢攻。", "全队普攻提高，也会承受更多伤害。"],
	["临水可布，禁火计、水计和血路计。", "双方初次会心率翻倍，与会心枪不叠加。"],
	["隐身2至7回合，闪避+25%，与烟遁不叠加。", "我方禁回复等计策，双方同阵时例外。"],
	["阵眼受击，下一位反弹，其余挡普攻。", "敌计命中档减半，少一人即散阵。"]
]


# 倍率按站位和敌阵展开。只看本阵造成的普攻、承伤修正，不预估敌人伤害。
static func factors(rules: Dictionary, form: int, pos: int, other: int) -> Vector2:
	var attack: float = rules.attack[5 * form + pos] / 256.
	var damage: float = rules.defense[5 * form + pos] / 256.
	if form==3 and other==2:
		return Vector2.ONE
	if form==8 and other==8:
		damage=1.
	return Vector2(attack,damage)


static func change(value: float) -> String:
	var amount := roundi((value-1.) * 100.)
	return "不变" if not amount else signed_value(amount)+"%"


static func shade(skin, value: float) -> Color:
	if is_equal_approx(value,0.):
		return skin.DIM
	return skin.RECOVERY_INK if value>0. else skin.RED


static func formation_page(skin, k: int, x: int, y: int, combat: bool):
	var ui=skin.ui
	var army=skin.army
	var b=ui.fight
	var form:=k-21
	var rules: Dictionary=army.db.rules
	var other: int=b.buffs[1].form if combat else 0
	var rows: Array=[]
	rows.resize(5)
	if combat:
		for u in b.sides[0]:
			if u.slot<5:
				rows[u.slot]=u
	else:
		var ids: Array=army.Deployment.battle_ids(army.state,-1)
		for slot in mini(ids.size(),5):
			var id:int=ids[slot]
			rows[slot]={"id":id,"side":0,"title":army.who(id),"speed":army.stats(id).speed}
	skin.frame(x,y,744,510)
	skin.text(x+29,y+37,192,army.spell(k).name,30,skin.GOLD)
	skin.text(x+225,y+37,484,"当前战场" if combat else "阵形加成",26,skin.DIM,2)
	skin.line(x+24,y+67,696)
	var cols:=[97,244,402,538,667]
	for j in 5:
		skin.text(x+cols[j]-66,y+97,132,["站位","武将","普攻","承伤","速度"][j],26,skin.WARD_INK,1)
	for slot in 5:
		var cy:=y+148+slot*55
		var values:=factors(rules,form,slot,other)
		var u=rows[slot]
		if u!=null:
			var sx:int=x+cols[0]+(Form.origin(form,slot)-80)*3
			var sprite=skin._unit_sheet(u).flat
			var source:=Rect2(64,0,16,16)
			var live:bool=not combat or b.fielded(u)
			var tint:=Color.WHITE if live else Color(.45,.45,.45)
			ui.draw_texture_rect_region(sprite,Rect2(sx-24,cy-24,-48,48),source,tint)
			skin.text(x+cols[1]-80,cy,160,u.title,26,skin.WHITE if live else skin.DIM,1)
			var base:int=b.combat_speed(u) if combat else u.speed
			var speed:=Form.turn_speed(rules,form,slot,base)
			skin.text(x+cols[4]-54,cy,108,speed if live else "阵亡",26,shade(skin,speed-base) if live else skin.DIM,1)
		else:
			skin.text(x+cols[1]-80,cy,160,"空位",26,skin.DIM,1)
		skin.text(x+cols[2]-61,cy,122,change(values.x),26,shade(skin,values.x-1.),1)
		skin.text(x+cols[3]-61,cy,122,change(values.y),26,shade(skin,1.-values.y),1)
	skin.line(x+24,y+398,696)
	skin.text(x+29,y+431,686,FORM_NOTES[form][0],26,skin.WHITE)
	skin.text(x+29,y+474,686,FORM_NOTES[form][1],26,skin.GOLD)


static func march_menu(skin):
	var ui=skin.ui
	var a=skin.army
	var list: Array=skin.p.extra.spells
	var pos:int=skin.p.pos
	var k:int=list[pos]
	var first:int=pos/ui.MAGIC_PAGE*ui.MAGIC_PAGE
	var right := 864
	skin.frame(right,39,312,510)
	skin.text(right+34,76,143,"阵法",27,skin.GOLD)
	skin.text(right+183,76,99,"消耗",26,skin.DIM,2)
	skin.line(right+23,106,266)
	for i in range(first,mini(list.size(),first+ui.MAGIC_PAGE)):
		var cy:=144+(i-first)*60
		var current:bool=a.same_formation(list[i],a.state.form)
		if i==pos:
			skin.cursor(right+26,cy)
		skin.text(right+56,cy,140,a.spell(list[i]).name,28,skin.GOLD if i==pos else skin.WHITE)
		skin.text(right+191,cy,90,"当前" if current else a.spell(list[i]).cost,27,skin.WARD_INK if current else skin.DIM,2)
	formation_page(skin,k,104,39,false)
	skin.frame(104,563,1072,113)
	skin.text(136,598,460,"军师　"+a.who(a.state.advisor),27,skin.WHITE)
	skin.text(710,598,430,"策略点　%d / %d"%[a.available(),a.capacity()],27,skin.WHITE,2)
	var hint: String=ui.info
	if not hint:
		hint = a.formation_notice(k)
	if not hint:
		hint = "解除当前阵型" if k == 21 else "布阵需五人，少于四人时阵散"
	skin.text(136,641,998,hint,26,skin.GOLD if ui.info else skin.DIM)


static func rate_ink(skin, item: Dictionary) -> Color:
	return skin.GOLD if item.value>0. else skin.RED


static func recovery_spell(k: int) -> bool:
	return (16 <= k and k <= 20) or k == 52


static func actual_gain(b, caster: Dictionary, k: int, target: Dictionary, count: int) -> int:
	var limit: int = b.heal_amount(k, caster, count)
	return mini(limit, maxi(0, target.max_hp - target.hp))


static func group_selection(skin, k: int, side: int, x: int, w: int):
	var b = skin.ui.fight
	var caster: Dictionary = skin.ui.chosen
	var targets: Array = b.live(side)
	if targets.is_empty():
		return
	var restore := recovery_spell(k)
	var spell: Dictionary = skin.army.spell(k)
	var top: int = skin.DOCK_Y
	var note := "全体回复" if restore else "逐将判定"
	if restore:
		var first := preview(b, caster, k, targets[0])
		if not first.value:
			note = first.why
	skin.text(x, top + 32, 144, spell.name, 27, skin.GOLD)
	skin.text(x + 145, top + 32, w - 266, note, 25, skin.DIM, 1)
	skin.text(x + w - 113, top + 32, 113, "耗%d" % spell.cost, 26, skin.WHITE, 2)
	skin.line(x, top + 57, w)
	var gap: float = (w - 100.) / targets.size()
	skin.text(x, top + 83, 100, "目标", 26, skin.DIM)
	skin.text(x, top + 126, 100, "恢复" if restore else "成功率", 26, skin.DIM)
	for i in targets.size():
		var target: Dictionary = targets[i]
		var item := preview(b, caster, k, target)
		var cell: int = x + 100 + roundi(i * gap)
		var name_ink: Color = skin.WARD_INK if item.note == "命中会反弹" else skin.WHITE
		skin.text(cell, top + 83, gap, target.title, 25, name_ink, 1)
		var value: String = item.rate
		var ink := rate_ink(skin, item)
		if restore:
			var gain := actual_gain(b, caster, k, target, targets.size()) if item.value else 0
			value = "+%d" % gain if gain else ("满兵" if item.value else "无效")
			ink = skin.RECOVERY_INK if gain else skin.DIM
		skin.text(cell + 4, top + 126, gap - 8, value, 26, ink, 1)


static func selection(skin, k: int, unit: Dictionary):
	var ui = skin.ui
	var fight = ui.fight
	var caster: Dictionary = ui.chosen
	var stage = ui.ui.battlefield
	var group: bool = skin.p.extra.units.back().get("all", false)
	var left := ceili(stage.inset) + 14
	var right: int = roundi(skin.all_targets_rect().position.x) - 12 if group else 1280 - left
	var width: int = mini(808, right - left)
	if right - left >= width + 168:
		left += (right - left - width - 168) / 2
		skin.face(left, skin.DOCK_Y, caster.id, 156, true)
		left += 168
	else:
		left += (right - left - width) / 2
	var x := left + 24
	var w := width - 48
	var top: int = skin.DOCK_Y
	var spell: Dictionary = skin.army.spell(k)
	skin.frame(left, top, width, skin.DOCK_H)
	if unit.get("all", false):
		group_selection(skin, k, unit.side, x, w)
		return
	var val := preview(fight, caster, k, unit)
	var note: String = val.note if val.note else effect(k)
	skin.text(x, top + 32, w - 262, spell.name + "　" + unit.title, 27, skin.GOLD)
	skin.text(x + w - 262, top + 32, 262, "策略点%d　耗%d" % [fight.available_tp(), spell.cost], 26, skin.DIM, 2)
	skin.line(x, top + 58, w)
	if recovery_spell(k):
		var gain := actual_gain(fight, caster, k, unit, 1) if val.value else 0
		var label: String = recovery_text(gain) if gain else val.why
		var hp := "%d / %d" % [unit.hp + gain, unit.max_hp]
		skin.text(x, top + 86, w, label, 27, skin.RECOVERY_INK if gain else skin.DIM)
		skin.text(x, top + 128, w, "施计后　" + hp if not ui.info else ui.info, 26, skin.WHITE)
		return
	if k == 30:
		note = "阵眼受击，下一位反弹普攻"
		skin.text(x, top + 86, w, note, 26, skin.WHITE)
	else:
		skin.text(x, top + 86, w - 240, note, 26, skin.WHITE)
		skin.text(x + w - 242, top + 86, 242, "成功率 " + val.rate, 26, rate_ink(skin, val), 2)
	skin.text(x, top + 128, w, ui.info if ui.info else val.why, 26, skin.GOLD if ui.info else skin.DIM)


static func hint(skin, k: int, x: int, width: int):
	var b = skin.ui.fight
	var item := summary(b, skin.ui.chosen, k)
	var cost: int = skin.army.spell(k).cost
	var top: int = skin.DOCK_Y
	var available: int = b.available_tp()
	var w := width - 40
	x += 20
	skin.text(x, top + 32, 174, "策略点 %d" % available, 26, skin.DIM)
	skin.text(x + w - 139, top + 32, 139, "消耗 %d" % cost, 26, skin.RED if cost > available else skin.WHITE, 2)
	skin.line(x, top + 57, w)
	var why: String = skin.ui.info if skin.ui.info else item.why
	if recovery_spell(k):
		var amount: int = b.heal_amount(k, skin.ui.chosen, 1)
		var title := ("复活并恢复" if k == 52 else "最多恢复") + str(amount) + "兵"
		skin.text(x, top + 85, w, title, 26, skin.WHITE)
	else:
		var label: String = item.note if item.note else effect(k)
		var full: String = "成功率 " + item.rate
		var bound := minf(w * .72, 114. + item.rate.length() * 16.)
		skin.text(x, top + 85, w - bound - 6, label, 26, skin.WHITE)
		skin.text(x + w - bound, top + 85, bound, full, 26, rate_ink(skin, item), 2)
	skin.text(x, top + 127, w, why, 26, skin.GOLD if skin.ui.info else skin.DIM)


static func march_hint(skin, k: int) -> String:
	var s:Dictionary=skin.army.state
	var rules:Dictionary=skin.army.March.rules
	if k in [49,50]:
		var duration:int=rules.guard if k==49 else rules.smoke
		var remaining:int=s.antidote if k==49 else s.smoke
		var words:=("免毒地伤害" if k==49 else "避开随机遇敌")+"%d步"%duration
		return words+("　还剩%d步"%remaining if remaining else "")
	if k==51:
		var host=skin.ui.host
		var can:=Form.allows_exit(int(host.maps[host.index].source))
		return "离开迷宫，返回入口" if can and host.history.any(func(e):return int(e[0])<2) else "返回迷宫入口　此处不可用"
	if k==52:
		return "复活阵亡武将，恢复最多400兵"
	var stats:Dictionary=skin.army.stats(s.advisor)
	var restore:int=skin.army.spell(k).power*maxi(stats.iq,stats.strength)/256
	return "恢复最多%d兵　限在场武将"%restore


static func recovery_text(gain: int) -> String:
	return "恢复" + str(gain) + "兵"


static func march_target(skin, k: int):
	var army=skin.army
	var list:Array=skin.p.extra.ids
	var a:Dictionary=army.stats(army.state.advisor)
	var spell:Dictionary=army.spell(k)
	var value:int=400 if k==52 else spell.power*maxi(a.iq,a.strength)/256
	var note:=""
	skin.frame(114,43,1052,485)
	skin.text(155,86,300,spell.name+"　选将",29,skin.GOLD)
	skin.text(486,86,186,"当前兵力",27,skin.DIM,2)
	skin.text(700,86,200,"恢复",27,skin.DIM,2)
	skin.text(903,86,211,"施计后",27,skin.DIM,2)
	skin.line(147,119,986)
	for i in list.size():
		var id:int=list[i]
		var hp:int=army.member(id).hp
		var cap:int=army.maximum(id)
		var valid:bool=army.standing(id)!=(k==52) and id!=army.LADY
		var gain:=clampi(cap-hp,0,value) if valid else 0
		var y:=153+roundi(i*340./maxi(6,list.size()-1))
		var enabled:Color=skin.WHITE if valid else skin.DIM
		if i==skin.p.pos:
			skin.cursor(154,y)
			note = recovery_text(gain)
			if not valid:note="只可复活阵亡武将" if k==52 else "目标不在场"
			elif not gain:note="兵力已满"
			if k==52 and skin.ui._next_fallen(0)<0:
				note="没有阵亡武将"
			elif army.available()<spell.cost:
				note="谋略值不足"
			elif not gain and not skin.p.extra.get("repeating",false):
				note+="　确认仍耗点"
		skin.text(195,y,243,army.who(id),28,skin.GOLD if i==skin.p.pos else enabled)
		skin.text(448,y,224,"%d/%d"%[hp,cap],27,enabled,2)
		skin.text(700,y,200,"+%d"%gain if valid else "无效",27,skin.RECOVERY_INK if gain else skin.DIM,2)
		skin.text(903,y,211,hp+gain,27,enabled,2)
	skin.frame(114,542,1052,130)
	skin.text(153,580,620,march_hint(skin,k),26,skin.WHITE)
	skin.text(785,580,331,"策略点%d　消耗%d"%[army.available(),spell.cost],26,skin.DIM,2)
	skin.text(153,630,690,skin.ui.info if skin.ui.info else note,26,skin.GOLD)
	var help := "确认招魂　上下换人" if k==52 else "确认回复　上下换人"
	skin.text(848,630,267,help,25,skin.DIM,2)
