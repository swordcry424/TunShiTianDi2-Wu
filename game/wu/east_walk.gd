extends "res://game/wu/wu_stages.gd".Part
## 沿用剧情行走时钟。来人从门外起步，走定后才翻到他的对白。
const Routes = preload("res://game/world/story_exit.gd")
const SOLDIER := 479
const CHAIR := 472
var after_walk := Callable()

func afloat() -> bool:
	return ui.campaign.code in ["00","01"] and ui.campaign.ferry.canal.riding

func play_walk(next: Callable):
	after_walk = next
	ui.change(ui.Mode.APPROACH)
	host.refresh()

func finish_walk() -> bool:
	if not after_walk.is_valid():
		return false
	var next := after_walk
	after_walk = Callable()
	next.call()
	return true

func scene_change(change: Callable, next := Callable()):
	ui.campaign.walk_scene.fade(host, "out", 5)
	play_walk(func():
		change.call()
		host.refresh()
		ui.campaign.walk_scene.fade(host, "in", 6)
		play_walk(func():
			if next.is_valid():
				next.call()
		)
	)

func soldier(slot: int, cell: Vector2i, title: String, on_land := false):
	wu.town.remove(slot)
	var row: Dictionary = host.people.cast[SOLDIER]
	var look: Dictionary = host.people.frame_set(int(row.sheet))
	if not on_land and afloat():
		var fleet := preload("res://assets/world/fleet.png") as Image
		look = host.people.Outline.sheet(fleet.get_region(Rect2i(0,0,96,16)))
	return host.people.spawn(host, slot, wu.center(cell),
		{"id":row.id,"sheet":row.sheet,"name":title,"wander":false,"counter":false,"resting":false},
		look)

func vacant(cell: Vector2i) -> bool:
	var point: Vector2 = wu.center(cell)
	var land: bool = host.tile_flag(cell) in range(8)
	return (host.tile_flag(cell)==10 if afloat() else land) and (not host.walk_count or point not in host.spots) and not host.people.occupied(point)

func nearby(cell: Vector2i) -> Vector2i:
	for radius in range(6):
		for x in range(-radius,radius+1):
			for y in range(-radius,radius+1):
				var choice := cell + Vector2i(x,y)
				if abs(x)+abs(y) == radius and vacant(choice):
					return choice
	return cell

func approach_path(actor, entering: bool) -> String:
	if host.interior_view:
		var gate := Vector2i(23 if host.grid.get_width()==32 else 7,host.grid.get_height()-1)
		return Routes.plan(host,actor,gate,"D",entering)
	if ui.campaign.code == "05" and actor.data.id == 230:
		return Routes.plan(host,actor,Vector2i(4,60),"D",entering)
	# 陆路只走可通行地块，船上来报只走水面，路径按当前镜头求到画外。
	var water := afloat()
	var start := Vector2i(actor.cell / 16.)
	var queue := [start]
	var paths := {start:""}
	var avoid := {Vector2i(host.pos/16.):true}
	for other in host.people.active:
		if other != actor and not other.offstage:
			avoid[Vector2i(other.cell/16.)] = true
	var index := 0
	while index < queue.size() and index < 2048:
		var cell: Vector2i = queue[index]
		index += 1
		var path: String = paths[cell]
		if path.length() >= 5 and Routes.outside(host,cell):
			if not entering:
				return path
			var reverse := ""
			for step in path:
				reverse = Routes.OPPOSITE[step] + reverse
			return reverse
		for letter in ["U","L","R","D"]:
			var dest: Vector2i = cell + Routes.DELTA[letter]
			if paths.has(dest) or avoid.has(dest):
				continue
			var flag: int = host.tile_flag(dest)
			if (flag != 10 if water else flag not in range(8)):
				continue
			paths[dest] = path + letter
			queue.append(dest)
	return ""

func face_party(actor):
	var chief = host.people.by_slot(CHAIR)
	if ui.campaign.code == "96":
		chief = host.people.by_slot(475)
	var offset: Vector2 = (chief.at if chief else host.pos) - actor.at
	if abs(offset.x) > abs(offset.y):
		actor.face = Vector2(sign(offset.x),0)
	else:
		actor.face = Vector2(0,sign(offset.y))
	host.refresh()

func enter(slot: int, role, target: Vector2i, next: Callable):
	host.refresh()
	var cell := nearby(target)
	var actor
	if role is int:
		wu.town.remove(slot)
		var title: String = wu.FRIENDS.find_key(role) if role in wu.FRIENDS.values() else ui.field.army.who(role)
		actor = host.people.spawn(host,slot,wu.center(cell),
			{"id":role,"name":title,"wander":false,"counter":false,"resting":false},
			ui.field.army.sheet(role))
	else:
		actor = soldier(slot,cell,role)
	var path := approach_path(actor,true)
	var walk = ui.campaign.walk_scene
	walk.start()
	actor.passing = true
	walk.move_slot(host,slot,path,true,4)
	play_walk(func():
		face_party(actor)
		next.call()
	)

func exit_actor(slot: int, next: Callable):
	var actor = host.people.by_slot(slot)
	if not actor:
		next.call()
		return
	var path := approach_path(actor,false)
	if path.is_empty():
		wu.town.remove(slot)
		next.call()
		return
	var walk = ui.campaign.walk_scene
	walk.start()
	walk.depart(actor,path)
	play_walk(next)

func step_forward(slot: int, target: Vector2i, next: Callable):
	var actor = host.people.by_slot(slot)
	if not actor:
		next.call()
		return
	var path: String = Routes.to_cell(host,actor,target)
	var walk = ui.campaign.walk_scene
	walk.start()
	walk.add_person(actor,path,4,1)
	play_walk(next)

func report(rows: Array, next := Callable(), role = "军士"):
	var dest := Vector2i(host.pos/16.) + Vector2i(1,0)
	var chief = host.people.by_slot(CHAIR)
	if chief:
		dest = Vector2i(chief.cell/16.) + Vector2i(0,3)
	if ui.campaign.code == "05" and role is int and role == 230:
		dest = Vector2i(4,59)
	enter(473,role,dest,func():
		wu.speak(rows,exit_actor.bind(473,func():
			if next.is_valid():
				next.call()
		))
	)
