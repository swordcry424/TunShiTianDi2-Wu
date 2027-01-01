extends "res://game/wu/east_walk.gd"
## 军议只换镜头中的人物。队伍停在玩家走到的格子，主将由该格走上正座。
const PRESIDING := {
	"court":8, "mai_in":2, "refuse":2, "night":2, "relief_in":8,
	"reunion":8, "meet":8, "strategy":8, "defense":171, "assemble":8, "dock":8, "split":8
}

func seat() -> Vector2i:
	match ui.campaign.code:
		"3F": return Vector2i(7,6)
		"34","50": return Vector2i(23,5)
	return Vector2i(7,5)

func officer(slot: int, cell: Vector2i, id: int, face := Vector2.DOWN):
	wu.town.remove(slot)
	host.people.spawn(host,slot,wu.center(cell),
		{"id":id,"name":ui.field.army.who(id),"wander":false,"counter":false,"resting":false},ui.field.army.sheet(id)).face = face

func preside(id: int, next: Callable):
	host.walk_count = 0
	officer(CHAIR,Vector2i(host.pos/16.),id,Vector2.UP)
	step_forward(CHAIR,seat(),func():
		host.people.by_slot(CHAIR).face = Vector2.DOWN
		host.refresh()
		next.call()
	)

# 两侧留给侍立者，中路留给进殿禀报的将士。小殿也从门外起步。
func summon(slot: int, role, dx: int, dy: int, next: Callable):
	enter(slot,role,seat()+Vector2i(dx,dy),next)

func adjourn(next: Callable):
	step_forward(CHAIR,Vector2i(host.pos/16.),func():
		wu.town.remove(CHAIR)
		host.form_up(Vector2.DOWN)
		ui.field.update_walk()
		next.call()
	)
