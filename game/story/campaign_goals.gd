extends RefCounted
## 下一步目标只读取当前进度、队员与背包。条件由具体到一般，最后回退到章节的默认文案。
const Chapter = preload("res://game/story/chapter_one.gd")
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")


static func current(story) -> String:
	var step: int = story.step
	if step < 0:
		return ""
	var state: Dictionary = story.field.s
	var roster = story.roster
	match state.chapter:
		2:
			return _hebei(step, state.flags, state.members, roster)
		3:
			return _jingzhou(step, state.flags)
		4:
			return _chibi(step, state.flags, story)
		5:
			return Five.goal(step, state.flags, roster.carries(0x76), roster.carries(Five.OFFERING_BOW))
		6:
			return _final_chapter(step, state.flags, story)
	if step == Chapter.Step.LETTER and state.flags.get("asked_map", false) and not story.has_map():
		return "郑玄村南 · 取地图"
	return Chapter.GOALS[step]


static func _hebei(step: int, flags: Dictionary, members: Dictionary, roster) -> String:
	if step == Two.Step.AUDIENCE:
		if flags.get("baima_guest_down_at_win", false):
			return "白马坡 · 已击退神秘将军"
		if members.has("32"):
			return "白马坡 · 颜良出阵"
		if members.has("33"):
			return "白马坡 · 文丑出阵"
		if flags.get("wen_fallen", false):
			return "冀州大殿 · 投书关羽"
		if flags.get("yan_fallen", false):
			return "冀州大殿 · 请文丑出战"
		if flags.get("yuan_heard", false) and roster.carries(0x64):
			return "冀州大殿 · 再与袁绍交谈，呈上郑玄的信"
	if Two.gucheng_open(step) and Two.won(flags, 16):
		if not Two.won(flags, 17):
			return "古城西 · 迎战蔡阳"
		if not members.has("3"):
			return "古城 · 与张飞交谈"
		if not members.has("11"):
			return "古城 · 与赵云交谈"
		if not members.has("12"):
			return "阳城山寨 · 与周仓交谈" if Two.won(flags, 15) else "阳城山 · 寻周仓"
	if (
		step in [Two.Step.SLUICE, Two.Step.DONG_LING, Two.Step.LUO_PASS]
		and flags.get("hu_lodged", false)
		and not flags.get("hu_letter", false)
	):
		return "胡华家 · 再与老人交谈，领取家书"
	if step == Two.Step.ESCAPE and flags.get("yuan_permission", false):
		return "冀州 · 出南门" if flags.get("ji_gate_open", false) else "冀州 · 与南门守卫交谈"
	if step == Two.Step.XINGYANG:
		if Two.won(flags, 12):
			return "荥阳 · 请胡班放行"
		if flags.get("hu_warned", false):
			return "荥阳关外 · 迎战王植"
		if flags.get("hu_letter_used", false):
			return "荥阳 · 已可出关，留宿会遭火攻"
		if not flags.get("hu_invited", false):
			return "荥阳 · 城门见胡班"
		return "荥阳 · 再与胡班交谈或到馆驿借宿" if roster.carries(0x70) else "荥阳 · 到馆驿借宿"
	if step == Two.Step.COMPLETE and (Two.awaiting(flags, 2) or Two.awaiting(flags, 3)):
		return "关定庄里屋 · 会合关羽、张飞"
	return Two.GOALS[step] if step < Two.GOALS.size() else ""


static func _jingzhou(step: int, flags: Dictionary) -> String:
	if step == Three.Step.XINYE and flags.get("xinye_given", false):
		return "荆州大殿 · 探望刘表" if flags.get("liu_qi_summon", false) else "新野城门 · 会刘琦"
	if step in [Three.Step.VISIT, Three.Step.BOWANG]:
		if not flags.get("done_22", false):
			if flags.get("yiji_report", false):
				return "博望坡 · 迎战吕旷、吕翔"
			return Three.GOALS[Three.Step.SHAN_FU] if step == Three.Step.VISIT else "新野大殿 · 听伊籍报军情"
		if step == Three.Step.VISIT and not flags.get("kongming_back", false):
			if not flags.get("xu_recommended", false):
				return "新野大殿 · 找伊籍为徐庶送行"
			if flags.get("kongming_letter", false):
				return "隆中 · 留书后先离开草庐"
			if flags.get("kongming_second", false):
				return "隆中草庐 · 二访孔明"
			if flags.get("kongming_first", false):
				return "隆中 · 先离开草庐，改日再访"
			return "荆州城东的隆中 · 拜访孔明"
		if step == Three.Step.BOWANG and flags.get("done_23", false):
			return "新野大殿 · 向刘备报捷"
		if step == Three.Step.BOWANG and not flags.get("sword_seal", false):
			return "新野大殿 · 授剑印"
	return Three.GOALS[step] if step < Three.GOALS.size() else ""


static func _chibi(step: int, flags: Dictionary, story) -> String:
	var roster = story.roster
	if flags.has("changban"):
		return Four.Changban.goal(flags.changban)
	if step == Four.Step.YIELD and flags.get("military_back", false):
		return "江夏 · 拜见刘琦"
	if step == Four.Step.SEEK:
		if not flags.get("lu_su_found", false):
			return "新野大殿 · 打听鲁肃下落"
		if not flags.get("done_25", false):
			return "荆州 · 夺船"
		return "江夏大殿 · 会鲁肃"
	if step == Four.Step.WIND:
		if flags.get("witch_done", false):
			return "柴桑渡口 · 携秘法书返回复命"
		if story.host.pos.x < 100 * 16 and story.has_sea_route():
			return "邪马台 · 斩大蛇，登圣山访卑弥呼"
		if not flags.get("heard_island", false):
			return "柴桑东村 · 打听海岛传闻"
		return "柴桑渡口 · 搭船渡海往邪马台"
	if step == Four.Step.POWDER:
		if roster.carries(0x72) and roster.carries(0x73):
			if flags.get("powder_heard", false):
				return "柴桑 · 再与老树下的居民交谈制火药"
			return "柴桑 · 找老树下的居民制火药"
		if roster.carries(0x73):
			return "柴桑东北洞 · 取硝石"
		if roster.carries(0x72):
			return "柴桑 · 找老树枝"
	if step == Four.Step.ARROWS:
		if roster.carries(0x75):
			if flags.get("arrows_heard", false):
				return "柴桑 · 再与张昭交谈交箭"
			return "柴桑 · 交箭给张昭"
		if not flags.get("powder_used", false):
			return "襄阳以东 · 调查岩石用火药" if roster.carries(0x74) else "襄阳以东 · 炸开岩石"
	if step == Four.Step.CHAIN:
		if not flags.get("sun_referred", false):
			return "柴桑 · 拜见孙权"
		if not flags.get("pangtong_done", false):
			return "水镜庄 · 请司马徽荐贤"
		if flags.get("chain_done", false):
			return "柴桑 · 复命孙权"
		return "柴桑东南湖边村 · 访庞统"
	if step == Four.Step.RED:
		return "柴桑北岸 · 登船赴祭坛"
	return Four.GOALS[step] if step < Four.GOALS.size() else ""


static func _final_chapter(step: int, flags: Dictionary, story) -> String:
	var roster = story.roster
	match step:
		Six.Step.PANGTONG:
			if not flags.get("wine_given", false) and not roster.carries(0x79):
				return "水镜庄 · 拜访司马徽"
			if flags.get("released", false) and not flags.get("liao_done", false):
				return "西北山寨 · 招廖化"
			return (
				"襄阳宿屋 · 访庞统"
				if not flags.get("wine_given", false) or flags.get("liao_done", false)
				else "西北山寨 · 救人"
			)
		Six.Step.XISHU:
			if not flags.get("invitation", false):
				return "新野大殿 · 向刘备取信"
			if not roster.carries(0x6f):
				if flags.get("meng_heard", false) and roster.carries(0x7a):
					return "地图洞窟 · 再与孟达交谈，出示张松的信"
				return "襄阳西北洞窟 · 寻西蜀地图"
			if not flags.get("meng_done", false) and not flags.get("map_done", false):
				return "地图洞窟 · 招孟达"
			return "新野大殿 · 复命"
		Six.Step.SHU:
			return _enter_shu(flags, story)
		Six.Step.LUOFENG:
			if Six.relief_due(flags):
				return "涪水大殿 · 与孔明会合"
			if not flags.get("dam_open", false):
				if flags.get("dam_key", false):
					return "闸房 · 扳动把手"
				return "河坝 · 调查闸房门锁" if roster.carries(0x7c) else "涪水 · 取青铜钥匙"
		Six.Step.YAN:
			if not flags.get("done_68", false):
				return "南下 · 乘船攻巴城"
			if (
				not flags.get("yan_done", false)
				and not flags.get("yan_released", false)
				and not flags.get("pass_clear", false)
			):
				return "巴城南门 · 与严颜交谈"
			if not flags.get("pass_clear", false):
				return "巴关 · 通过关口"
			if not flags.get("camp_retreat", false):
				return "粮寨 · 与守将交谈" if flags.get("done_74", false) else "建宁以北 · 夺取粮寨"
			return "建宁 · 进攻城池"
		Six.Step.MIANZHU:
			return _mianzhu(flags, roster)
		Six.Step.HANZHONG:
			if not flags.get("done_83", false):
				return "成都 · 进攻刘璋"
			if not flags.get("chengdu_rest", false):
				return "成都 · 客栈休整"
			if not flags.get("cao_done", false):
				return "成都大殿 · 会刘备"
			if not flags.get("done_90", false):
				return "经落凤坡 · 夺回汉中"
			if not flags.get("hanzhong_returned", false):
				return "汉中 · 客栈休整"
			return "汉中大殿 · 会刘备"
		Six.Step.BEIFA:
			return _tianshui(flags)
		Six.Step.JIETING:
			return _jieting(flags, roster)
		Six.Step.WEI:
			return _wuzhang(flags, roster)
		Six.Step.LAST:
			return _luoyang(flags, roster)
		Six.Step.EPILOG:
			return "洛阳大殿 · 拜见刘备" if flags.get("luoyang_rest", false) else "洛阳 · 客栈休整"
	return Six.GOALS[step] if step < Six.GOALS.size() else ""


static func _enter_shu(flags: Dictionary, story) -> String:
	var roster = story.roster
	if flags.get("liu_done", false) and not flags.get("ma_done", false):
		if not flags.get("tomb_mark", false):
			return "李恢村 · 找李恢查看西蜀地图"
		if not flags.get("ma_letter", false):
			return (
				"李恢村 · 交还血书"
				if roster.carries(0x7b)
				else "景帝陵 · 调查大地图 %d,%d" % story.host.tomb.data.entry.tile
			)
		return "葭萌关 · 会马超"
	if flags.get("ma_done", false):
		if flags.get("yang_invited", false):
			return "涪水城门 · 会杨怀"
		if flags.get("zhanglu_done", false):
			return "出汉中 · 回师涪水"
		if not flags.get("done_59", false):
			return "北进 · 经阳平关和栈道至南郑关"
		if not flags.get("wang_done", false):
			return "南郑关 · 拜访王平"
		return "汉中 · 攻张鲁"
	if not flags.get("sent_done", false):
		return "襄阳西南渡口 · 会法正"
	return Six.GOALS[Six.Step.SHU]


static func _mianzhu(flags: Dictionary, roster) -> String:
	if not flags.get("done_78", false):
		if not flags.get("jiang_rescued", false):
			return "蒋家村西山 · 营救蒋母"
		if not flags.get("jiang_joined", false):
			return "蒋家村 · 会蒋琬"
		return "越隽 · 蒋琬打头阵"
	if not flags.get("done_80", false):
		if flags.get("resume_fight", -1) == 80:
			return "绵竹关 · 绕洞回北门再战"
		if not roster.carries(0x7d):
			return "火药壶洞窟 · 取壶"
		return "绵竹关北门 · 调查柴草用火药壶"
	if not flags.get("done_81", false):
		return "雒城 · 追击张任"
	return "金雁桥 · 挑战张任"


static func _tianshui(flags: Dictionary) -> String:
	if not flags.get("north_done", false):
		return "汉中 · 安排留守"
	if not (flags.get("xing_done", false) and flags.get("bao_done", false)):
		return "汉中 · 会关兴、张苞"
	if flags.get("mother_done", false):
		return "安定大殿 · 交接军师"
	if flags.get("mother_counsel", false):
		return "出城 · 迎战姜维"
	if not flags.get("done_93", false) and not flags.get("ji_done", false):
		return "安定 · 击退曹军"
	if not flags.get("ji_done", false):
		return "天水 · 迎战姜维"
	if not flags.get("doctor_letter", false):
		return "安定 · 求吉平修书"
	if not flags.get("fu_done", false):
		return "南安 · 击退傅干"
	if not flags.get("doctor_arrived", false):
		if flags.get("doctor_thanked", false):
			return "南安 · 再与华佗交谈，呈上介绍信"
		return "南安 · 拜访华佗"
	return "安定 · 拜见姜母"


static func _jieting(flags: Dictionary, roster) -> String:
	if not flags.get("tianshui_entered", false):
		return "天水 · 客栈休整" if flags.get("done_97", false) else "天水 · 迎战守军"
	if not flags.get("pass_hint", false):
		return "天水大殿 · 拜见孔明"
	if not flags.get("done_99", false):
		if not roster.carries(0x7f):
			return "陈仓 · 取渡航书"
		return "渡口 · 再与辛毗交谈，出示渡航书" if flags.get("xin_pi_heard", false) else "渡口 · 找辛毗"
	if flags.get("done_100", false) and not flags.get("bo_done", false):
		return "撤回天水 · 向孔明复命"
	if not flags.get("done_100", false):
		return "街亭 · 迎战曹军"
	if not flags.get("done_107", false):
		return "街亭 · 再战曹军"
	if not roster.carries(0x6a):
		return "高老庄东洞 · 六甲天书"
	if not flags.get("done_108", false):
		return "斜谷 · 突破关隘"
	if not flags.get("lu_reached", false):
		return "鲁城 · 进城" if flags.get("done_109", false) or flags.get("done_110", false) else "鲁城 · 迎战曹操"
	if not flags.get("done_111", false):
		return "祁山 · 突破关隘"
	return "葫芦谷 · 追击曹操"


static func _wuzhang(flags: Dictionary, roster) -> String:
	if flags.get("lu_dispatch", false) and not flags.get("lu_report", false):
		return "鲁城北 · 接应报信人"
	if not flags.get("lu_audience", false):
		return "鲁城大殿 · 拜见刘备"
	if flags.get("wei_done", false) and not flags.get("spell_done", false):
		if flags.get("tea3", false) and not roster.carries(0x6d):
			return "鲁城 · 访茶商取茶具"
		if flags.get("tea2", false) and not flags.get("spring_water", false):
			return "高老庄 · 取泉水"
		if flags.get("tea1", false) and not flags.get("tea2", false) and not roster.carries(0x6b):
			return "天水 · 取茶叶"
		return "黄石公家 · 拜访黄石公"
	return Six.GOALS[Six.Step.WEI]


static func _luoyang(flags: Dictionary, roster) -> String:
	if not flags.get("bagua_done", false):
		if flags.get("chi_songzi_heard", false) and roster.carries(0x65):
			return "赤松子家 · 再与赤松子交谈，送上九转丹"
		return "赤松子家 · 送药" if roster.carries(0x65) else "五丈原 · 访药商"
	if not flags.get("done_118", false):
		return "石阵 · 前往长安"
	if not flags.get("halberd", false):
		return "长安 · 寻找蛇戟"
	if not flags.get("done_119", false):
		return "渡口 · 迎战张辽"
	return "渡口东岸 · 进军洛阳" if not flags.get("done_122", false) else "洛阳 · 决战司马懿"
