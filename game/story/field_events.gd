extends RefCounted
## $F7DE 的坐标表以 16×15 为一页。两张大地图共用原点 (0,1020)。
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")
const Tables = preload("res://game/story/field_tables.gd")
static var LOCATIONS := Tables.world_after_red_cliff()
const STAGES := {
	Six.Step.SHU: [58, 59, 60, 61, 63],
	Six.Step.LUOFENG: [65, 66],
	Six.Step.HANZHONG: [83, 88, 89, 90],
	Six.Step.YAN: [68, 74, 75, 77],
	Six.Step.MIANZHU: [77, 81],
	Six.Step.BEIFA: [91, 92, 93, 95],
	Six.Step.JIETING: [97, 98, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111],
	Six.Step.WEI: [114, 115, 116],
	Six.Step.LAST: [118, 120, 121, 122, 124, 123]
}


static func groups(chapter: int, step: int) -> Array:
	if chapter == 6:
		return STAGES.get(step, [])
	if chapter == 5:
		# $6344..$6346。初期三座卫城和南郡同时开放，曹仁在三城皆失时改用弱阵。
		if step <= Five.Step.NANJUN:
			return [33, 34, 37, 38, 39]
		if step == Five.Step.FANCHENG:
			return [41]
		if step == Five.Step.JINNANG:
			return [42]
		if step >= Five.Step.LINGLING and step <= Five.Step.CHANGSHA:
			return [45, 46, 51]
		if step == Five.Step.REBEL:
			return [52, 53, 54, 55]
	return []


static func encounter(chapter: int, step: int, code: String, cell: Vector2i, fl: Dictionary) -> int:
	if code not in ["00", "01"]:
		return -1
	if not Tables.by_cell.has(cell):
		return -1
	var enabled := groups(chapter, step)
	for group in Tables.by_cell[cell]:
		if group not in enabled or fl.get("done_%d" % group, false):
			continue
		match group:
			33, 39:
				if fl.get("tally_shown", false) or Five.has_fallen(fl, "41" if group == 33 else "39"):
					continue
			34, 38:
				if (group == 38) != Five.isolated(fl):
					continue
			51:
				if not fl.get("done_50", false):
					continue
			52:
				if not fl.get("lv_rebel", false):
					continue
			66:
				if not fl.get("dam_open", false):
					continue
			88, 89, 90:
				if not fl.get("cao_done", false):
					continue
			100:
				if not fl.get("done_99", false):
					continue
			111:
				# 日版 $73ADC 胜曹操即开放祁山战，进鲁城的 $66 只撤掉关内守兵。
				if not (fl.get("done_109", false) or fl.get("done_110", false)):
					continue
			116:
				if not fl.get("wei_done", false) and not fl.get("spell_done", false):
					continue
			53, 54, 55:
				if not fl.get("done_52", false):
					continue
				if group == 53 and fl.get("ambush_retry", false):
					continue
				if group == 54 and (not fl.get("ambush_retry", false) or fl.get("done_53", false)):
					continue
			60, 61, 63:
				if (
					fl.get("zhanglu_done", false)
					or fl.get("done_61", false)
					or fl.get("done_62", false)
					or fl.get("done_63", false)
				):
					continue
				if fl.get("wang_done", false) and not fl.get("yang_song_fell", false):
					continue
				var variant := (
					63 if fl.get("yang_song_fell", false) else (61 if fl.get("zhang_retry", false) else 60)
				)
				if group != variant:
					continue
			68:
				if fl.get("yan_done", false):
					continue
			75:
				if fl.get("lei_done", false):
					continue
			77:
				if fl.get("jiang_gate", false) or fl.get("done_78", false) or fl.get("jiang_done", false):
					continue
			81:
				if not fl.get("done_80", false):
					continue
			95:
				if fl.get("mother_done", false):
					continue
			101, 102, 103, 104, 105:
				if not fl.get("done_100", false) or fl.get("bo_done", false):
					continue
			106, 107:
				if not fl.get("bo_done", false):
					continue
			109, 110:
				if fl.get("done_109", false) or fl.get("done_110", false):
					continue
				if (group == 110) != fl.get("cao_retry", false):
					continue
			115:
				if fl.get("wei_done", false) or fl.get("spell_done", false):
					continue
			118:
				if fl.get("done_119", false):
					continue
			120, 121, 122, 123, 124:
				if not fl.get("done_119", false):
					continue
				if group == 123 and not fl.get("done_124", false):
					continue
		return group
	return -1
