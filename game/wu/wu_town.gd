extends "res://game/wu/wu_stages.gd".Part


func remove(slot: int):
	var old = host.people.by_slot(slot)
	if old:
		host.people.remove_actor(old)


func person(slot: int, cell: Vector2i, who: String, costume := ""):
	remove(slot)
	var outfit := {}
	if who in cast.names:
		outfit = cast.sheet(cast.names[who] if costume.is_empty() else costume)
	return host.people.spawn(
		host,
		slot,
		wu.center(cell),
		{"name": who, "wander": false, "counter": false, "resting": false},
		outfit
	)
