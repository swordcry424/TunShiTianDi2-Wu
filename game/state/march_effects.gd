extends RefCounted
## 日版 $F543、$F572 完成一格行军。普通地面、门、转向和强制走格都计时。
const Lines = preload("res://game/story/field_dialogue.gd")
static var rules: Dictionary = preload("res://game/story/field_tables.gd").data.march


# $E747 → $FEED 只有扣除量大于余兵才清 $6615。恰好扣至零仍可行动。
static func standing(person: Dictionary) -> bool:
	return person.hp > 0 or person.get("zero_active", false)


# $6078 是行军顺序，$6621 是人员槽。换队列不动人员槽，入队用第一个空位。
static func slots(s: Dictionary) -> Array:
	var size := maxi(7, s.order.size())
	var result: Array = s.get("march_slots", [])
	result.resize(size)
	var seen := {}
	for i in size:
		var id = result[i]
		if id in s.order and not seen.has(id):
			seen[id] = true
		else:
			result[i] = 0
	for id in s.order:
		if not seen.has(id):
			result[result.find(0)] = id
	s.march_slots = result
	return result


static func countdown(s: Dictionary, k: int):
	if k == rules.guard_spell:
		s.antidote = int(rules.guard)
	else:
		s.smoke = int(rules.smoke)
		s.smoke_source = k


# $F591、$E70B 从第七槽往前处理。退场的军师即使之后被救起也不自动复职。
static func damage(army, lines: Array) -> bool:
	var s: Dictionary = army.state
	var team := slots(s)
	for i in range(team.size() - 1, -1, -1):
		var id: int = team[i]
		if not id or id == rules.immune or not army.standing(id):
			continue
		var hp: int = army.member(id).hp
		var amount := maxi(1, hp / int(rules.divisor))
		army.set_troops(id, maxi(0, hp - amount), hp == amount)
		if hp >= amount:
			continue
		lines.append(Lines.system[rules.exhausted].replace("{actor}", army.who(id)))
		if not s.order.any(army.standing):
			lines.append(Lines.system[rules.lost])
			return true
	return false


# $F5A9 即使同一步两种效果消失也分别提示。最后一步仍受保护。
static func apply(field, ground: int, on_water := false) -> bool:
	var s: Dictionary = field.s
	var lines := []
	var lost := false
	var smoke: bool = s.smoke > 0
	if smoke:
		s.smoke -= 1
		s.steps = 0
	else:
		s.steps = mini(int(rules.steps), s.steps + 1)
	if s.antidote:
		s.antidote -= 1
		if not s.antidote:
			lines.append(
				Lines.system[rules.expiry].replace("{spell}", field.army.spell(int(rules.guard_spell)).name)
			)
	elif ground == rules.ground:
		field.host.sfx.play(int(rules.sound))
		lost = damage(field.army, lines)
		if lines and not lost:
			field.update_walk()
	if not lost and smoke and not s.smoke:
		var k := int(s.get("smoke_source", rules.smoke_spell))
		if k == rules.smoke_spell:
			lines.append(Lines.system[rules.expiry].replace("{spell}", field.army.spell(k).name))
		else:
			lines.append(Lines.system[rules.item_expiry].replace("{item}", field.army.item(k).name))
		s.erase("smoke_source")
	if lines.is_empty():
		return false
	var c = field.ui.campaign
	c.actions.push_front(["field_loss", int(rules.group)] if lost else ["sail" if on_water else "land"])
	c.say("\f".join(lines))
	return true
