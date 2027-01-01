extends RefCounted
## 日版 PRG $51A46、$51D09。单独保留原卡决策，复用游戏的战位、装备和结算。
## 回合从 1 计。原卡 $7D 从 0 计，两组 7 项智力分档相同，回合修正是有符号数。


static func chance(rules: Dictionary, iq: int, strength: int, round_no: int) -> int:
	var group := int(iq < strength)
	var tier := 6
	while tier and iq < rules.aiThreshold[tier]:
		tier -= 1
	return clampi(rules.aiBase[group][tier] + rules.aiTurn[group][(round_no - 1) & 7], 0, 32)


static func family(
	rules: Dictionary, hp: int, maximum: int, roll: int, water: bool, trees: bool, living: int
) -> int:
	var row := mini(11, 16 * hp / maximum) * 4
	var column := 0
	while column < 3 and roll >= rules.aiHealth[row + column]:
		column += 1
	var kind: int = rules.aiKind[column]
	if kind == 0:
		if trees:
			return 2
		return int(water)
	if kind == 4 and living != 5:
		return 5
	return kind


# $9D99 从选中的槽向后扫描，到第六个槽为止。遇到同类但谋略不足就停止。
static func pick(army, spells: Array, kind: int, start: int, sp: int) -> int:
	for i in range(start, 6):
		var spell_id: int = spells[i]
		if army.spell(spell_id).kind == kind:
			return spell_id if spell_id and army.db.rules.enemySP[spell_id] <= sp else 0
	return 0


static func spell(battle, actor: Dictionary) -> int:
	if (not actor.sp and 45 not in actor.enemyMagic) or battle.duel():
		return 0
	if battle.rand(32) >= chance(battle.jp, actor.iq, actor.strength, battle.round_no):
		return 0
	var kind := family(battle.jp, actor.hp, actor.max_hp, battle.rand(16), battle.near_water, battle.near_trees, battle.live(1).size())
	var spell_id := pick(battle.army, actor.enemyMagic, kind, battle.rand(6) if kind >= 4 else 0, actor.sp)
	return admit(battle, actor, spell_id)


static func admit(battle, actor: Dictionary, spell_id: int) -> int:
	# $9DC9–$9DE6 选定指令就扣费。背水阵的地形或冲突检查随后才执行。
	if not spell_id:
		return 0
	if spell_id == 45 and battle.restore_notice(1):
		return 0
	if spell_id in battle.Stratagems.EXPANDED and battle.battle_blocks_spell(spell_id):
		return 0
	if spell_id in [36, 37] and battle.live(0).all(func(u): return u.status.has(60)):
		return 0
	if spell_id == 60 and battle.Stratagems.rally_target(battle.live(1), true).is_empty():
		return 0
	if spell_id == 61 and battle.live(0).all(func(u): return u.status.has(41)):
		return 0
	actor.sp -= battle.rules.enemySP[spell_id]
	if (
		spell_id == 28
		and (not battle.eligible(spell_id, 1) or battle.plans.values().any(func(p): return p.action == "spell" and p.k == 28))
	):
		return 0
	return spell_id


static func target_at(rules: Dictionary, targets: Array, roll: int) -> Dictionary:
	if targets.is_empty():
		return {}
	if targets.size() == 1:
		return targets[0]
	return targets[rules.aiTarget[(targets.size() - 2) * 16 + roll]]


# $9CDA 从最后一席向前找颜良或文丑。
static func ambush(unit: int, targets: Array, fallback: Dictionary) -> Dictionary:
	if unit == 14:
		for i in range(targets.size() - 1, -1, -1):
			if targets[i].id in [32, 33]:
				return targets[i]
	return fallback


static func choose(battle, actor: Dictionary) -> Dictionary:
	var spell_id := spell(battle, actor)
	var target: Dictionary = battle.automatic_target(0)
	if actor.id == 14:
		target = ambush(actor.id, battle.live(0), target)
	if not spell_id:
		return battle.choice("hit", target)
	if spell_id == 60:
		target = battle.Stratagems.rally_target(battle.live(1), true)
	elif spell_id in [36, 37] and target.get("status", {}).has(60):
		target = battle.live(0).filter(func(u): return not u.status.has(60)).front()
	elif battle.rules.enemyTarget[spell_id] == 1:
		var slot: int = battle.rand(5) if spell_id == 30 or battle.rand(2) else actor.slot
		target = battle.sides[1][slot] if slot < battle.sides[1].size() and battle.fielded(battle.sides[1][slot]) else actor
	if spell_id <= 20 and not target.is_empty() and battle.rand(2):
		target = {"all": true, "side": target.side, "hp": 1}
	var order: Dictionary = battle.choice("spell", target, spell_id)
	order.prepaid = true
	return order
