extends RefCounted
const Paths = preload("res://game/world/story_paths.gd")
const Three = preload("res://game/story/chapter_three.gd")


## 原卡读图后才执行的调入、撤场。表内数字为 data/world/people.json 的原卡角色序号。
## 坐标为扣除当前分屏原点后的格子。随玩家落点变化的队列按 $60–$63 计算。
## 都是本次进图的局部状态。对白或让路结束后按事件清除，重进地图恢复原装载位。
static func actors(cue: String, code: String, hero: Vector2i, third_column := -1) -> Dictionary:
	match cue:
		"jin_xuan":
			return {307: Vector2i(13, 34)} if code == "47" else {}
		"archer":
			return {307: Vector2i(13, 29), 300: Vector2i(13, 23)} if code == "47" else {}
		"gong":
			return {300: Vector2i(13, 23)} if code == "47" else {}
		# 赤壁追击。$BF23、$BCBD、$BD52 与 $BF9F 的地图中心和屏幕相对位置。
		"camp", "wulin_ready", "hulu_ready", "huarong_ready":
			return {56: hero}
		"wulin":
			return {56: hero, 95: Paths.world_spawn(0x77b4a)}
		"flee":
			return {56: hero, 95: Vector2i(267, 164)}
		"provisions":
			return {56: hero, 92: Vector2i(20, 38), 93: Vector2i(21, 38)}
		"hulu":
			return {56: hero, 18: Paths.world_spawn(0x77caf)}
		"road":
			return {56: hero, 63: Paths.world_spawn(0x77d20)}
		"huarong":
			return {56: hero, 59: Vector2i(250, 138)}
		"release":
			return {56: hero, 59: Vector2i(250, 145), 15: Vector2i(251, 152)}
		"trial":
			return {
				361: Vector2i(23, 5),
				363: Vector2i(24, 5),
				364: Vector2i(22, 6),
				365: Vector2i(24, 6),
				367: Vector2i(23, 15)
			}
		"trial_close":
			return {361: Vector2i(23, 5), 363: Vector2i(24, 5)}
		"trial_report":
			return {361: Vector2i(23, 5), 363: Vector2i(24, 5), 366: Vector2i(23, 15)}
		"letter":  # $9719 两次 DEC $0594，随后按 $9742 入场
			if code in ["19", "S41-16"]:
				return {98: Vector2i(6, 7)}
		"passage":  # $AAD6 两人同时南行两格，再各让一格，仍留在门旁
			if code == "17":
				return {90: Vector2i(13, 29), 91: Vector2i(16, 29)}
			if code == "10":
				return {64: Vector2i(13, 29), 65: Vector2i(16, 29)}
		"revolt":  # $8880
			if code == "21":
				return {135: Vector2i(24, 5)}
		"liu_qi":  # $89F7 两次 INC $0590,X，从新野城门东侧走到玩家身边
			if code in ["00", "01"]:
				return {16: Vector2i(234, 140)}
		"raid":  # $895B 伊籍沿主角所在列上行至身后一格
			if code == "21":
				return {138: hero + Vector2i.DOWN}
		"night":  # $99C2 临时置 $64CC，天明后恢复
			if code in ["33", "S45-8"]:
				return {206: Vector2i(3, 6)}
		"orders":  # $9A86 → $9B01
			if code == "3F":
				return {256: Vector2i(8, 6)}
		"summons":  # $9BDF → $9C22
			if code == "3F":
				return {257: Three.messenger(hero)}
		"cai":  # $9CE4 蔡瑁从隔壁分屏过来
			if code == "21":
				return {139: Vector2i(14, 5)}
		"cai_right":
			if code == "21":
				return {139: Vector2i(15, 5)}
		"rebellion":  # $8D99 马良家来报吕布反叛，复用门外候场的士兵
			if code == "R47-8":
				return {78: Vector2i(8, 7)}
		"ren_leaves":
			return {5: Paths.world_spawn(0x763d7)} if code in ["00", "01"] else {}
		"ren_arrives":
			return {5: Paths.world_spawn(0x76474)} if code in ["00", "01"] else {}
		"lure_run":
			return {367: Vector2i(241, 230)} if code in ["00", "01"] else {}
		"lure_chase":
			return {367: Vector2i(241, 230), 504: Vector2i(241, 236)} if code in ["00", "01"] else {}
		"lure_return":
			return {367: Vector2i(241, 237), 504: Vector2i(241, 236)} if code in ["00", "01"] else {}
		"departing":
			return {296: Vector2i(14, 28)} if code == "46" else {}
		"reunion":
			if code == "9E":
				return {
					500: Vector2i(7, 22),
					504: Vector2i(7, 23),
					501: Vector2i(6, 23),
					502: Vector2i(7, 24),
					503: Vector2i(8, 23)
				}
		"welcome":  # $8CB3 在 46 槽 4 改装赵范图块 $34
			if code == "46":
				return {501: Vector2i(14, 27)}
		"invitation":  # $A753 孔明从城外候场页移到城门
			if code == "46":
				return {296: Vector2i(14, 28), 501: Vector2i(14, 27)}
		"feast", "ambush", "rescue":  # $A7BF 页移，$A813/$A851 再分别上行 56/48 帧
			if code == "9E":
				var cast := {500: Vector2i(7, 29), 501: Vector2i(7, 28)}
				if cue != "feast":
					cast.merge({502: Vector2i(6, 22), 503: Vector2i(8, 22)})
				if cue == "rescue":
					cast[504] = Vector2i(7, 23)
				return cast
		"captives", "second_captive", "last_captive":
			# $801B 先移除廖化。获救者依次走过他让出的格子，再沿山路离开。
			if code == "2C":
				var line := {179: Vector2i(10, 8)}
				if cue != "last_captive":
					line[178] = Vector2i(7, 8)
				if cue == "captives":
					line[177] = Vector2i(8, 9)
				return line
		"shu_guard", "zhang_song", "fa_zheng":
			# $B1EB／$AF8B 在第四槽依次调入兵士、张松或法正。
			if code == "92":
				var slot: int = {"shu_guard": 464, "zhang_song": 455, "fa_zheng": 7}[cue]
				return {slot: Vector2i(6, 8 if hero.y == 5 else 5)}
		"envoy":  # $AF05 伊籍入殿，$B166 上前传话
			if code == "92":
				return {455: Vector2i(6, 5)}
		"pang_yi":
			# 本次进屋让开的彭义保留原候场点，现站位由行走脚本保存。重进屋后不再装载。
			if code == "S45-26":
				return {508: Vector2i(7, 3)}
		"hanzhong_open", "hanzhong_duel":
			# $8EDD 从屏幕 Y=$DB 走到 $5B，原机的屏外页多一行。停在队首正上方。
			if code == "4C":
				if cue == "hanzhong_open":
					return {334: Vector2i(15, 19), 335: Vector2i(14, 19)}
				return {335: Vector2i(14, 19)}
		"pass":  # $B598 巴关外士兵进场后马上退出
			if code == "31":
				return {204: hero + Vector2i.DOWN}
		"king", "lu":  # $B641 / $BB2B 同时查队首和第三人。任一占第六列就走右侧。
			if (code == "94" and cue == "king") or (code == "99" and cue == "lu"):
				return {
					464 if cue == "king" else 473:
					Vector2i(8 if hero.x == 6 or third_column == 6 else 6, hero.y + 1)
				}
		"guan", "zhang":
			if code == "94":
				return {465: Vector2i(6, 6)} if cue == "guan" else {466: Vector2i(8, 6)}
		"boyue":
			if code == "98":
				return {471: Vector2i(8, 6)}
		"sima":
			if code in ["00", "01"]:
				return {14: Vector2i(209, 78)}
		"xing":
			if code == "99":
				return {474: Vector2i(6, 6)}
		"jiang", "mother":  # $93AE 姜维上前。$B8F7 清姜母，战后 $B936 才调入城门候场位。
			if code in ["00", "01"]:
				var group := {11: Vector2i(207, 143)}
				if cue == "mother":
					group[17] = Vector2i(203, 144)
				return group
		"yang_huai":
			if code in ["00", "01"]:
				return {8: hero + Vector2i.DOWN}
		"report":  # $9479 → $949D
			if code in ["00", "01"]:
				return {13: hero + Vector2i.UP * 3}
	return {}


static func only_scripted(cue: String) -> bool:
	return (
		cue.begins_with("naval_")
		or (
			cue
			in [
				"camp",
				"wulin_ready",
				"wulin",
				"flee",
				"provisions",
				"hulu_ready",
				"hulu",
				"road",
				"huarong_ready",
				"huarong",
				"release",
				"trial",
				"trial_close",
				"trial_report"
			]
		)
	)


# $DEBA 在这些镜头按武将号装入整套 CHR，不能沿用其他城内的同名造型。
static func officer(cue: String, slot: int) -> int:
	match cue:
		"zhang_song":
			return 74 if slot == 455 else 0
		"shu_guard":
			return 252 if slot == 464 else 0
		"fa_zheng":
			return 87 if slot == 7 else 0
		"ren_leaves", "ren_arrives":
			return 107 if slot == 5 else 0
		"lure_run", "lure_chase", "lure_return":
			return {367: 2, 504: 67}.get(slot, 0)
	if not only_scripted(cue):
		return 0
	return {56: 135, 95: 11, 92: 175, 93: 172, 18: 3, 63: 252, 59: 2, 15: 171}.get(slot, 0)


static func hide_party(cue: String) -> bool:
	return (
		only_scripted(cue)
		or (
			cue
			in [
				"night",
				"ren_arrives",
				"lure_run",
				"lure_chase",
				"lure_return",
				"reunion",
				"feast",
				"ambush",
				"rescue",
				"jin_xuan",
				"archer",
				"gong"
			]
		)
	)
