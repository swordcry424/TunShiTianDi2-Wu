extends RefCounted
## 只决定本次指令。分数衡量少一个战位、保住一个战位或改变全军战局的价值，
## 不参与命中、伤害、消耗或行动顺序结算。

const JPCommands = preload("res://game/battle/jp_commands.gd")
const SIEGE_FC_PERCENT := 40


class Squad:
	var rng := RandomNumberGenerator.new()
	var target_rng := RandomNumberGenerator.new()
	var focus := -1
	var exposed := -1
	var last_gate := -1
	var controller := -1
	var recent_control: Array[int] = []
	var gate_caster := -1
	var tried := 0
	var weapons := 0.5
	var spells := 0.0
	var healer := -1
	var pressed := -1

	func _init(battle_seed: int):
		# 接近的选择允许浮动，评估多少个候选都不影响战斗掷骰。
		rng.seed = battle_seed ^ 0x5a17
		# 攻城选人独立掷骰，不改变后续选招的随机序列。
		target_rng.seed = battle_seed ^ 0x9aae

	func reset_probes():
		# 上次打通的位置只作下一次试探的线索，重新布阵后仍需验证。
		last_gate = exposed
		tried = 0
		exposed = -1

	# 最近的行动权重较高。防御侧重随我方打法改变，不查看未执行的计划。
	func observe_player(u: Dictionary, cmd: Dictionary, v: Dictionary, changes: Dictionary, turn: int):
		weapons *= 0.75
		spells *= 0.75
		# 会心丹、会心石经由宝物指令发动，实际威胁来自物理连击。
		if (cmd.action == "hit" or (cmd.action == "item" and cmd.k in [0x58, 0x5b])) and v.get("side") == 1:
			weapons += 0.25
		elif cmd.action == "spell":
			if cmd.k <= 15 or cmd.k in [47, 56, 59]:
				spells += 0.25
			elif cmd.k in [36, 37, 38, 39]:
				controller = u.slot
				if cmd.k in [36, 37]:
					recent_control.append(turn)
					if recent_control.size() > 2:
						recent_control.pop_front()
			elif cmd.k == 30:
				gate_caster = u.slot
			elif cmd.k in [16, 17, 18, 19, 20, 52] and not changes.is_empty():
				healer = u.slot
		if v.get("side") == 1 and not v.get("all", false) and changes.get(5 + v.slot, 0) < 0:
			pressed = v.slot

	func observe(b, cmd: Dictionary, target: Dictionary):
		if cmd.action == "hit":
			if b.buffs[0].has(32):
				return
			if b.buffs[0].form == 9:
				# 不查玩家选的阵眼。落空也可能只是闪避，试完一圈允许再试。
				if b.changes.get(target.slot, 0) < 0:
					exposed = target.slot
				elif is_same(b.actor, b.victim):
					exposed = (target.slot + 4) % 5
				else:
					tried |= 1 << target.slot
				if tried == 31:
					tried = 0
			focus = target.slot
		elif cmd.action == "spell" and (cmd.k <= 15 or cmd.k in [47, 56, 59]):
			focus = target.slot


# 按调用时的战况评估。只在 Squad 中保留本场战斗已经观察到的信息。
var b
var actor: Dictionary
var own: Dictionary
var other: Dictionary
var allies: Array
var foes: Array
var best: Dictionary
var score := 0.0
var can_cast: bool
var exposure := 0.0
var disruption := 0.0
var threat := {}


func choose(battle, u: Dictionary) -> Dictionary:
	b = battle
	actor = u
	own = b.buffs[1]
	other = b.buffs[0]
	allies = b.live(1)
	foes = b.live(0)
	if foes.is_empty():
		return b.choice("hit")
	best = b.choice("guard")
	can_cast = b.army.available() > 0
	assess_threats()
	if not other.has(32):
		attacks()
	if (actor.sp > 0 or 45 in actor.enemyMagic) and not b.duel():
		for k in actor.enemyMagic:
			if not k or b.rules.enemySP[k] > actor.sp or not b.eligible(k, 1):
				continue
			var f: Dictionary = b.army.spell(k)
			if f.kind == 4:
				formation(k)
				continue
			if b.battle_blocks_spell(k) or (k != 34 and other.has(33)):
				continue
			if own.form == 8 and other.form != 8 and k in b.rules.stop:
				continue
			if f.kind == 3:
				healing(k)
			elif k <= 15 or k in [47, 56, 59]:
				damage_spell(k)
			else:
				stratagem(k)
	if b.city_siege and foes.size() > 1:
		choose_siege_target()
	return best


# 先由全队决策选招，只分散普通攻击和单体伤害计。八卦阵的试探与追击仍由全队协同。
func choose_siege_target():
	if best.action == "hit":
		if other.form == 9:
			return
	elif best.action == "spell":
		if best.target.get("all", false) or (best.k > 15 and best.k not in [47, 59]):
			return
	else:
		return
	var rng: RandomNumberGenerator = b.enemy_squad.target_rng
	if rng.randi_range(0, 99) >= SIEGE_FC_PERCENT:
		return
	# 按存活顺序查 $9AAE。抽到不宜攻击的阵位时保留原目标，不重排其余人的权重。
	var v := JPCommands.target_at(b.jp, foes, rng.randi_range(0, 15))
	if b.controlled(v):
		return
	if best.action == "spell" and (v.status.has(46) or chance(v, best.k) <= 0):
		return
	best.target = v


# 只估算下一击的期望，不动行动用的随机数。五档续判失败同样回到普通攻击。
func expected_hit(u: Dictionary, target: Dictionary) -> int:
	var base: int = b.physical(u, target, 16, 0)
	var loss := base
	if b.forced_critical(u.id, u.side):
		loss = b.physical(u, target, 16, 5)
	elif u.crit:
		var high: int = b.physical(u, target, 16, mini(5, u.crit + 1))
		loss += (high - base) * int(b.rules.critChance[u.crit]) / 8
	return loss * 3 / 2 if target.status.has(54) else loss


# 以实际兵力、攻防、当前阵形和已经进入的会心档位估算威胁。
# 不查看辎重、待执行指令、未出手队列或生门设置。
func assess_threats():
	var incoming := 0.0
	var burst := false
	for v in foes:
		if b.controlled(v):
			continue
		var tier := 5 if v.crit == 5 or b.forced_critical(v.id, 0) else 0
		var count: int = b.hit_count(v)
		if tier == 5 or count > 1:
			burst = true
		if v.slot == b.enemy_squad.controller and can_cast:
			disruption += 0.5
		var hit: int = expected_hit(v, actor) * count
		var risk := minf(1.0, float(hit) / maxi(1, actor.max_hp))
		threat[v.slot] = risk
		incoming += risk
	# 单次普通攻击仍按原有集火逻辑处理，避免把五个普通攻击误判成会心连击。
	if burst and not own.has(32):
		exposure = clampf((incoming - 0.75) / 1.75, 0.0, 1.0)
	for v in allies:
		if b.controlled(v):
			disruption += 1.0


func consider(value: float, target: Dictionary, k := 0):
	if value <= 0:
		return
	# 同等战果优先省下谋略值；余量不足两次施计时更慎重。
	if k:
		var cost: int = b.rules.enemySP[k]
		value -= cost * (0.6 if actor.sp < 2 * cost else 0.25)
	value *= b.enemy_squad.rng.randf_range(0.94, 1.06)
	if value <= score:
		return
	score = value
	best = b.choice("spell" if k else "hit", target, k)


func neutralized(v: Dictionary) -> bool:
	return v.status.has(38) or v.status.has(39)


func importance(v: Dictionary) -> float:
	var power: float = v.strength * b.combat_attack(v) * b.hit_count(v) / 65536.0
	var weight: float = 1.0 + 0.28 * power + v.speed / 2048.0
	if v.side == 1:
		if v.sp > 0:
			weight += v.iq / 800.0
	else:
		weight += exposure * threat.get(v.slot, 0.0) * 0.65
		if can_cast:
			weight += v.iq / 1600.0
			if v.id == b.army.state.advisor:
				weight += 0.26
			if v.slot == b.enemy_squad.healer:
				weight += 0.3
			if v.slot == b.enemy_squad.controller:
				weight += 0.65
			if v.slot == b.enemy_squad.gate_caster:
				weight += 0.38
	return weight


# 按当前兵力判断能否击倒，按最大兵力衡量实际削弱。避免为小伤打醒中计目标。
func pressure(v: Dictionary, loss: int, single: bool) -> float:
	if neutralized(v):
		return 0.0
	var hp: int = maxi(1, v.hp)
	var fraction := minf(1.0, float(loss) / hp)
	var value := 74.0 * fraction + 42.0 * minf(hp, loss) / maxi(1, v.max_hp)
	if loss >= hp:
		value += 136.0
	elif b.controlled(v):
		return -20.0 if not single else value * 0.04
	if single:
		value += 8.0 + 24.0 * (1.0 - float(hp) / maxi(1, v.max_hp))
		if v.slot == b.enemy_squad.focus:
			value += 17.0
	return value * importance(v)


func attacks():
	var squad: Squad = b.enemy_squad
	var accuracy: float = 1.0 - (84.0 if other.form == 8 or other.has(50) else 20.0) / 256.0
	var hits: int = b.hit_count(actor)
	for v in foes:
		var loss: int = hits * expected_hit(actor, v)
		var value := pressure(v, loss, true) * accuracy
		if other.form == 9:
			if squad.exposed >= 0:
				if v.slot != squad.exposed:
					continue
				# 即使生门在缚杀位，攻破它也能让阵法消失。
				value = maxf(value, 5.0)
			else:
				# 生门也可能在缚杀位。未查明前优先试尚未接触的阵位。
				value = value * 0.001 if squad.tried & (1 << v.slot) else maxf(2.0, value * 0.3)
				if v.slot == squad.last_gate and not (squad.tried & (1 << v.slot)):
					value += 35.0
		consider(value, v)


# 成功率沿用实际命中表，不预掷命中、会心、伤害或行动顺序。
func chance(v: Dictionary, k: int) -> float:
	var rate: int = b.hit_threshold(k, actor.iq, v.iq, own.form, other.form)
	var p := minf(1.0, rate / 16.0)
	if k in b.rules.halfHit:
		p *= 0.5
	if k == 35:
		p *= 0.0 if v.id in b.jp.noKill else actor.iq / 256.0
	return p


func spell_power(k: int, v: Dictionary, count: int) -> int:
	return b.tactical_damage(k, actor.iq, 8, own.form, other.form, count, other.has(31), v.hp)


func damage_spell(k: int):
	var total := 0.0
	var group: bool = k <= 15 and foes.size() > 1
	for v in foes:
		if v.status.has(46):
			group = false
			continue
		var p := chance(v, k)
		if p <= 0:
			continue
		var value := p * pressure(v, spell_power(k, v, 1), true)
		if k == 56:
			for neighbor in foes:
				if absi(neighbor.slot - v.slot) == 1:
					var gain := pressure(neighbor, spell_power(k, neighbor, 2), false)
					value += chance(neighbor, k) * (-gain if neighbor.status.has(46) else gain)
		consider(value, v, k)
		if group:
			total += p * pressure(v, spell_power(k, v, foes.size()), false)
	if group:
		consider(total, {"all": true, "side": 0, "hp": 1}, k)


func recovery(v: Dictionary, amount: int) -> float:
	var gain := mini(v.max_hp - v.hp, amount)
	if gain <= 0 or neutralized(v):
		return 0.0
	var value: float = 125.0 * gain / v.max_hp
	if v.hp * 3 < v.max_hp:
		value += minf(62.0, 70.0 * gain / maxi(1, v.hp))
	if v.slot == b.enemy_squad.pressed:
		value *= 1.22
	return value * importance(v)


func healing(k: int):
	var amount: int = b.heal_amount(k, actor, 1)
	var share: int = b.heal_amount(k, actor, allies.size())
	var total := 0.0
	var hurt := 0
	for v in allies:
		var value := recovery(v, amount)
		if value <= 0:
			continue
		hurt += 1
		consider(value, v, k)
		total += recovery(v, share)
	if hurt > 1:
		consider(total, {"all": true, "side": 1, "hp": 1}, k)


func dispel_value() -> float:
	var value := 0.0
	for v in allies:
		if neutralized(v):
			value += 310.0
		elif v.status.has(37):
			value += 215.0
		elif v.status.has(36):
			value += 132.0
		if v.status.has(41) or v.status.has(54):
			value += 42.0
	if own.has(57):
		value += 60.0
	if b.fixed >= 0 and other.has(42):
		value += 260.0 * (1.0 - b.rules.siege[b.fixed] / 256.0)
	for v in foes:
		if v.status.has(46) or v.status.has(55) or v.status.has(58) or v.status.has(60):
			value += 31.0
	for k in [31, 32, 33, 40, 50, 53]:
		if other.has(k):
			value += 160.0 if k in [32, 33] else 60.0
	if other.has(33):
		value += 200.0 * exposure + 80.0 * disruption
	return value


# 只读取已公开的状态。增益优先给能行动的主攻手，破防、伏兵优先已有集火目标。
func physical_strategy(k: int):
	var weapons: float = b.enemy_squad.weapons
	if k == 53:
		if not own.has(32):
			consider(24.0 + 80.0 * weapons + 100.0 * exposure, actor, k)
		return
	if other.has(32):
		return
	var hitters := allies.filter(func(u): return not b.controlled(u))
	if hitters.is_empty():
		return
	if k == 40:
		var count := hitters.filter(func(u): return not u.status.has(55)).size()
		if count >= 2:
			consider(22.0 * count, actor, k)
		return
	if k in [55, 58]:
		if k == 58 and own.has(32):
			return
		for u in hitters:
			if u.status.has(k):
				continue
			var hits: int = b.hit_count(u) if k == 55 else 1
			var power: float = expected_hit(u, foes[0]) * hits / float(maxi(1, foes[0].max_hp))
			var value := 28.0 + minf(90., power * 175.)
			if k == 58:
				value *= (0.35 + weapons) * (1.45 if u.slot == b.enemy_squad.pressed else 1.)
			elif own.has(40):
				value *= 0.4
			consider(value, u, k)
		return
	for v in foes:
		if neutralized(v) or v.status.has(k) or (k == 41 and b.combat_defense(v) <= 1):
			continue
		var value := 18.0 + 22.0 * hitters.size()
		if v.slot == b.enemy_squad.focus or v.status.has(54 if k == 41 else 41):
			value *= 1.4
		if k == 41:
			var armor: int = b.combat_defense(v)
			value *= float(armor) / (armor + b.army.state.level)
		consider(value * chance(v, k) * importance(v), v, k)


# 优先解救一名被控将领。只根据已经看到的疑心、离间判断是否需要提前保护。
func rally():
	var recent: Array = b.enemy_squad.recent_control
	var prevent: bool = recent.size() == 2 and recent[0] >= b.round_no - 2 and can_cast
	var target: Dictionary = b.Stratagems.rally_target(allies, prevent)
	if target.is_empty():
		return
	if b.controlled(target):
		if disruption > 1 and 34 in actor.enemyMagic and actor.sp >= b.rules.enemySP[34]:
			return
		consider(255.0 * importance(target), target, 60)
	elif not own.has(33):
		consider(75.0 * importance(target), target, 60)


func break_armor():
	if other.has(32):
		return
	var hitters := allies.filter(func(u): return not b.controlled(u)).size()
	var count := 0
	var value := 0.0
	for v in foes:
		var armor: int = b.combat_defense(v)
		if v.status.has(41) or neutralized(v) or armor <= 1:
			continue
		value += chance(v, 61) * armor / float(armor + b.army.state.level)
		count += 1
	if count >= 2 and hitters >= 2:
		consider(value * (14. + 9. * hitters), foes[0], 61)


func stratagem(k: int):
	if k != 57 and own.has(k):
		return
	var value := 0.0
	match k:
		31:
			if can_cast:
				value = 16.0 + 152.0 * b.enemy_squad.spells
		32:
			# 一轮能击倒多将时先保住全军，避免反复仅救回一个即将再度倒下的目标。
			if own.form != 9:
				value = 30.0 + 10.0 * foes.size() + 110.0 * b.enemy_squad.weapons + 490.0 * exposure
		34:
			value = dispel_value()
		60:
			rally()
			return
		61:
			break_armor()
			return
		40, 41, 53, 54, 55, 58:
			physical_strategy(k)
			return
		45:
			var gain: int = b.restore_amount(1)
			if gain > 0:
				var depleted := allies.any(func(u): return u.enemyTP > 0 and u.sp < 8)
				consider(gain * (2.7 if depleted else 0.5), actor, k)
			return
		57:
			if not other.has(57) and (can_cast or b.enemy_squad.healer >= 0):
				var hurt := foes.filter(func(v): return v.hp * 4 < v.max_hp * 3)
				if hurt:
					var need := 44.0 + 25.0 * hurt.size()
					if b.enemy_squad.healer >= 0:
						need *= 1.6
					consider(need * chance(foes[0], k), foes[0], k)
			return
		44:
			if can_cast and b.army.state.spent <= 235:
				value = 68.0
		46:
			if can_cast:
				var reflect: float = 23.0 + 112.0 * b.enemy_squad.spells
				for v in allies:
					if not v.status.has(46) and not b.controlled(v):
						consider(reflect * importance(v) * chance(v, k), v, k)
			return
		48:
			if not other.form:
				return
			value = 135.0
			if other.form == 9:
				# 生门未知时优先替全队开路，找到后可绕过阵法，免击尚在时先解策。
				value = 500.0 if b.enemy_squad.exposed < 0 and not other.has(32) else 176.0
		50:
			if own.form not in [8, 9] and not own.has(32):
				value = 22.0 + 95.0 * b.enemy_squad.weapons + 165.0 * exposure
		35, 36, 37, 38, 39:
			for v in foes:
				if neutralized(v) or (k != 35 and b.controlled(v)):
					continue
				var impact: float = {35: 265, 36: 86, 37: 146, 38: 282, 39: 224}[k]
				if b.Stratagems.encouraged(v, k) or (k in [36, 37] and foes.size() == 1):
					continue
				consider(impact * chance(v, k) * importance(v), v, k)
			return
	# 固定难度只估值一次。保留原指令的目标槽，战斗结算时以出手者检查存活。
	if value > 0 and not b.cartridge_reference and k in b.SUPPORT_DIFFICULTY:
		consider(value * chance(actor, k), foes[0], k)
	elif value > 0:
		for v in foes:
			consider(value * chance(v, k), v, k)


func formation(k: int):
	if allies.size() != 5 or own.form == k - 21:
		return
	# 不反复换阵，只为克制冲方阵改换白马阵，已有八卦阵则保留。
	if own.form and not (k == 23 and other.form == 3 and own.form != 9):
		return
	var value := 0.0
	match k:
		22:
			value = 46.0
		23:
			value = 174.0 if other.form == 3 else 40.0
		24:
			if other.form != 2:
				value = 99.0
		25:
			value = 66.0 + 72.0 * b.enemy_squad.spells + 175.0 * exposure + 87.0 * disruption
		26:
			if not b.controlled(allies[2]) and allies[2].strength >= 175:
				value = 60.0
		27:
			value = 61.0 if allies.size() > foes.size() else 36.0
		28:
			if not can_cast or own.has(32):
				value = 79.0
		29:
			# 静寂会封住解策。遭遇离间等计策时，仅在我军还有人能解策时保留这个机会。
			if own.has(32):
				return
			if disruption > 0:
				for v in allies:
					if 34 in v.enemyMagic and v.sp >= b.rules.enemySP[34] and not b.controlled(v):
						return
			value = (43.0 if own.has(50) else 92.0) + 210.0 * exposure
		30:
			# 留给对方的可攻击位选兵力与防具都能承受集火的武将。
			var gate: Dictionary = allies[0]
			for v in allies:
				if (
					v.hp * (b.combat_defense(v) + b.army.state.level)
					> gate.hp * (b.combat_defense(gate) + b.army.state.level)
				):
					gate = v
			consider(130.0 + 90.0 * b.enemy_squad.weapons + 350.0 * exposure + 95.0 * disruption, gate, k)
			return
	# 其余阵法在原版使用对方的默认判定位置，不指定己方阵眼。
	consider(value, foes[0], k)
