extends RefCounted
## 六章共用一个存档结构。第二章的刘备、关羽视角共用本章阶段。
const Three = preload("res://game/story/chapter_three.gd")
const Six = preload("res://game/story/chapter_six.gd")
const STAGES := ["chapter_one", "chapter_two", "chapter_three", "chapter_four", "chapter_five", "chapter_six"]


# 日版 $6010 只在 $7482B、$75A2D、$74C1E、$76EA1 自增，$73710 写 6。
# 本作章节标题和计数并不一一对应。旧档到北伐后即使没有 645 的标志也已过该事件。
static func cartridge_chapter(state: Dictionary) -> int:
	var flags: Dictionary = state.flags
	match int(state.chapter):
		1, 2:
			return 1
		3:
			return 3 if int(flags.get("chapter_three", -1)) >= Three.Step.BOWANG else 2
		4:
			return 3
		5:
			return 4
		6:
			return (
				6
				if flags.get("cao_done", false) or int(flags.get("chapter_six", -1)) >= Six.Step.BEIFA
				else 5
			)
	return 1


static func stage_key(chapter: int) -> String:
	return STAGES[chapter - 1] if chapter >= 1 and chapter <= STAGES.size() else STAGES[0]


static func stage(state: Dictionary) -> int:
	return state.flags.get(stage_key(state.chapter), -1)
