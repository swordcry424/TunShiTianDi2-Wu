extends "res://tests/east.gd"
## 用实际剧情推进覆盖全部军议。队列菜单改过的领队仍可自由行军。
var visits := {}
var guests := {}
var chair_steps := 0
var watch := ""
const EXPECT := {
	"court":[8,"9A",Vector2i(7,5)], "fan":[2,"5B",Vector2i(7,5)],
	"mai_in":[2,"3F",Vector2i(7,6)], "refuse":[2,"3F",Vector2i(7,6)],
	"night":[2,"3F",Vector2i(7,6)], "relief_in":[8,"92",Vector2i(7,5)],
	"reunion":[8,"92",Vector2i(7,5)], "meet":[8,"34",Vector2i(23,5)],
	"defense":[171,"34",Vector2i(23,5)], "dock":[8,"50",Vector2i(23,5)],
	"strategy":[8,"5B",Vector2i(7,5)], "assemble":[8,"92",Vector2i(7,5)]
}

func hall():
	watch = e.p.get("council",e.at)
	super.hall()
	check(h.people.by_slot(e.CHAIR)==null and h.walk_count>0,"散议交还队伍 "+watch)
	watch = ""

func inspect_scene(chief):
	var k: String = e.at if e.code=="5B" else watch
	var expected: Array = EXPECT[k]
	check(int(chief.data.id)==expected[0] and e.code==expected[1] and h.walk_count==0,k+" 主将身份")
	check(chief.at==ui.wu.center(expected[2]) and chief.face==Vector2.DOWN,k+" 就座朝下")
	visits[k] = true
	var occupied := {chief.at:true}
	for a in h.people.active:
		if a==chief:
			continue
		check(not a.at in occupied and a.at.y>chief.at.y and a.face==Vector2.UP,k+" 面向主将 "+a.data.name)
		occupied[a.at] = true
		guests[k+":"+a.data.name] = true

func read_all():
	for i in 64:
		var chief=h.people.by_slot(e.CHAIR)
		if ui.mode==ui.Mode.APPROACH:
			var walk=ui.campaign.walk_scene
			for path in walk.paths:
				var a=path[0]
				if not chief:
					continue
				check(not path[1].is_empty(),"有行走路线 "+a.data.name)
				if a==chief:
					chair_steps+=1
				elif a.passing and not a.exiting:
					check(e.Routes.outside(h,Vector2i(a.at/16.)) or not h.in_bounds(a.at),"门外起步 "+a.data.name)
			ui.campaign.advance_approach(10.)
		elif ui.mode==ui.Mode.TALK:
			if chief:
				inspect_scene(chief)
			ui.end_talk()
		else:
			return
	check(false,"军议未结束")

func run():
	if OS.get_user_data_dir().get_file() != "FC2-Wu-Rewrite-Test":
		quit(2)
		return
	h=load("res://game/main.tscn").instantiate()
	root.add_child(h)
	ui=h.front
	e=ui.wu.east
	army=ui.field.army
	ui.field.records.folder="user://east-council"
	ui.field.encounters=false
	rescue(true)
	decide(true)
	river()
	check(visits.size()==EXPECT.size(),"全部主座 "+str(visits))
	for guest in ["court:张辽","fan:探马","fan:关平","mai_in:廖化","refuse:诸葛瑾","night:周仓","relief_in:关索","reunion:关羽","meet:张辽","defense:探马","defense:军士","strategy:关羽","dock:关羽","assemble:关羽","assemble:张辽"]:
		check(guest in guests,"入殿 "+guest)
	check(chair_steps==19,"十一次上座，八次步下 "+str(chair_steps))
	print("COUNCIL ",visits.size()," guests=",guests.size()," CHECKS ",checks," FAILURES ",failures)
	quit(int(failures>0))
