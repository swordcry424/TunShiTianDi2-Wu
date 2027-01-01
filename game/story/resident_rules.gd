extends RefCounted
## $EAB0/$EABC 先查武将是否在野，$EB0A 再运行房间记录自带的出场判定。
## 用原卡记录地址区分同名、同格的剧情分身。店员、普通居民不按姓名过滤。
const Two = preload("res://game/story/chapter_two.gd")
const Three = preload("res://game/story/chapter_three.gd")
const Four = preload("res://game/story/chapter_four.gd")
const Five = preload("res://game/story/chapter_five.gd")
const Six = preload("res://game/story/chapter_six.gd")


# 旧档的对话链有的跳过中途事件，有的已把后续武将编入队列。
# 只恢复从已完成的事件、持物和所在房间可确认的条件。读档不发物品、不招将、不补打战斗。
static func restore(state: Dictionary, step: int, code: String, roster):
	var flags: Dictionary = state.flags
	match state.chapter:
		2:
			# 兼容只记录战号的旧档。已缺席的客将不能在读档复活后补打神秘人。
			if step == Two.Step.AUDIENCE and Two.won(flags, 8):
				for id in [32, 33]:
					if state.members.has(str(id)) and not roster.army.standing(id):
						flags.baima_guest_down_at_win = true
		3:
			if flags.get("done_22", false):
				flags.yiji_report = true
				if flags.get("visit_once", false) and not flags.has("xu_post"):
					flags.kongming_back = true
		4:
			if flags.get("done_25", false) and flags.get("seek_boat", false):
				flags.lu_su_found = true
			if step >= Four.Step.YIELD:
				flags.death_done = true
			if step >= Four.Step.SEEK or state.members.has("8"):
				flags.military_back = true
			if step >= Four.Step.CHAIN and flags.get("pangtong_done", false):
				flags.sun_referred = true
			if step >= Four.Step.ARROWS and flags.get("done_26", false):
				flags.powder_used = true
		5:
			if flags.get("done_52", false):
				flags.lv_rebel = true
		6:
			if step < 0:
				return
			_restore_shu(state, step)
			_restore_northern_campaign(flags, step, code, roster)


static func _restore_shu(state: Dictionary, step: int) -> void:
	var flags: Dictionary = state.flags
	if flags.get("done_69", false) and not flags.get("pass_wait_skipped", false):
		flags.pass_fire = true
	if flags.get("done_71", false):
		flags.pass_burned = true
	if flags.get("done_70", false):
		flags.pass_warned = true
	if flags.get("lei_done", false) or step >= Six.Step.MIANZHU:
		flags.done_75 = true
	if flags.get("done_76", false) or flags.get("done_70", false) or flags.get("done_71", false):
		flags.pass_clear = true
	if flags.get("dam_open", false):
		flags.pang_yi_met = true
	if flags.get("done_77", false):
		flags.done_78 = true
	if state.members.has("102") or (flags.get("jiang_done", false) and not flags.get("done_77", false)):
		flags.jiang_joined = true
	if state.members.has("123") and state.members.has("124"):
		flags.ma_done = true
	if state.members.has("87"):
		flags.sent_done = true
	# 旧档中正面强攻张鲁取胜只记了战号。败退另记 zhang_retry。
	if (
		flags.get("done_60", false)
		or flags.get("done_61", false)
		or flags.get("done_62", false)
		or flags.get("done_63", false)
	):
		flags.zhanglu_done = true
	if flags.get("done_64", false):
		flags.yang_invited = true
	if flags.get("jiang_joined", false):
		flags.jiang_rescued = true
	if flags.get("liu_surrender", false) and step == Six.Step.HANZHONG and not flags.get("done_90", false):
		# 旧版在战后直接记「进攻成都」，尚未取得汉中。
		flags.erase("hanzhong_returned")


static func _restore_northern_campaign(flags: Dictionary, step: int, code: String, roster) -> void:
	# 进城和住宿的事件独立。旧记录只据已发生的后续剧情补上这几夜。
	if step >= Six.Step.BEIFA or flags.get("liu_surrender", false) or flags.get("cao_done", false):
		flags.chengdu_rest = true
	if flags.get("end_done", false) or step == Six.Step.COMPLETE:
		flags.luoyang_rest = true
	if step >= Six.Step.BEIFA or flags.get("king_done", false):
		flags.hanzhong_returned = true
	if step >= Six.Step.BEIFA:
		flags.king_done = true
		if step > Six.Step.BEIFA or flags.get("xing_done", false) or flags.get("bao_done", false):
			flags.north_done = true
		if flags.get("jiangwei_done", false) or step > Six.Step.BEIFA:
			flags.mother_done = true
		if flags.get("mother_done", false):
			flags.mother_counsel = true
			flags.doctor_arrived = true
		if flags.get("doctor_arrived", false) or flags.get("done_94", false):
			flags.fu_done = true
		if flags.get("fu_done", false) or roster.carries(0x7e):
			flags.doctor_letter = true
		if flags.get("doctor_letter", false) or (not flags.has("recovery") and flags.get("done_93", false)):
			flags.ji_done = true
	if step >= Six.Step.JIETING:
		if flags.get("done_99", false) or roster.carries(0x7f):
			flags.pass_hint = true
		if step > Six.Step.JIETING or flags.get("pass_hint", false):
			flags.tianshui_entered = true
		if step > Six.Step.JIETING or code == "90":
			flags.lu_reached = true
	# 旧版在曹操战后一次播完报讯、鲁城接见。新版有 lu_dispatch，不能替它提前结算。
	if step >= Six.Step.WEI and (not flags.get("lu_dispatch", false) or flags.get("done_113", false)):
		flags.lu_report = true
		flags.lu_audience = true
	if step >= Six.Step.LAST:
		if roster.carries(0x65) or flags.get("bagua_done", false):
			flags.medicine_bought = true
		# $28:B4C9 第 25 组也能掉落蛇戟。只有长安 $3A:B8FA 发放成功才置 $75、$76。
		if flags.get("done_119", false):
			flags.halberd = true
		if flags.get("done_123", false):
			flags.done_124 = true


# 原卡武将位与编成所不同。剧情留守者在本作仍保留行囊和成员档案。
# 只对指定的留守地点放行，其他地点（含同名武将的另一条记录）仍查是否已加入。
static func stationed(chapter: int, code: String, id: int, flags: Dictionary) -> bool:
	if chapter == 3 and code == "3F" and id in [1, 2, 3, 9]:
		return true
	if chapter == 2:
		if code == "20" and id == 9:
			return true
		if code == "S45-4" and id in [2, 3]:
			return Two.awaiting(flags, id)
	match id:
		1:
			return chapter == 6 and code in ["86", "94", "99", "9A"]
		2, 3:
			return chapter == 6 and code == "9A"
		7:
			return chapter >= 4 and code in ["02", "3B", "3C"] and not flags.get("chen_returned", false)
		8:
			return (
				chapter == 6
				and code in ["97", "98"]
				and flags.get("mother_done", false)
				and not flags.get("bo_done", false)
			)
	return false


static func before_north(chapter: int, step: int, flags: Dictionary) -> bool:
	# $736D7 在成都第二次与刘备对话时写 $6010=6，此时还没有到汉中称王。
	return chapter < 6 or (step < Six.Step.BEIFA and not flags.get("cao_done", false))


static func allowed(
	chapter: int,
	step: int,
	code: String,
	id: int,
	record_address: int,
	flags: Dictionary,
	members: Dictionary,
	has_shu_map: bool
) -> bool:
	if id < 256 and members.has(str(id)) and not stationed(chapter, code, id, flags):
		return false
	# 场景编号相同的分屏共用一张表。用中文版记录地址选槽，注释入口为日版 Rev 1。
	match code:
		# 徐州、冀州与千里走单骑
		"00", "01":
			return _on_world_map(chapter, step, id, flags)
		"19", "S41-16":
			return chapter == 2
		"17":
			return chapter >= 2 and before_north(chapter, step, flags)
		"0D", "04":
			return chapter == 1
		# 1E 的郑玄房保留默认出场，只有下面的共用分屏按阶段筛选。
		"R45-20" when id == 260:
			return chapter > 2 or (chapter == 2 and step >= Two.Step.SLUICE)
		"02":
			if id == 7:
				return chapter == 1 or (chapter >= 4 and not flags.get("end_done", false))
			if id in [3, 257, 241]:
				return chapter == 1
		"06", "18":
			# $AC1E/$AC2D 只查渡河位 $09。以后重访仍有山贼、卫兵，已收武将不重生。
			return chapter == 2 or (chapter > 2 and id in [252, 254])
		"16":
			return chapter == 2 or (chapter > 2 and id == 264)
		"1A", "S41-18":
			if id == 281:
				return chapter >= 2 and before_north(chapter, step, flags)
			return chapter == 2
		"P37-5", "1B", "S45-4":
			return chapter == 2
		"13", "S45-2" when id == 320:
			return chapter >= 2 and record_address == 0x69234
		"P37-1":
			return chapter >= 2
		"10":
			return _jizhou(chapter, step, record_address, flags)
		"20" when id == 9:
			return chapter == 2 and step == Two.Step.REUNION  # $98FE 关平持书上前，读信后离场
		# 荆州、新野与江夏
		"1D":
			return chapter > 3 or (chapter == 3 and flags.get("xinye_given", false))
		"05":
			return _bowang(chapter, id, flags)
		"21":
			return _jingzhou_hall(chapter, step, id, record_address, flags)
		"22":
			return _temporary_hall(chapter, step, id, flags)
		"S45-6":
			return _zhuge_home(chapter, step, id, record_address, flags)
		"33", "S45-8":
			if id == 267:
				return (
					(chapter in [3, 4, 5] and record_address == 0x69799)
					or (chapter == 6 and record_address == 0x697b2)
				)
			if id == 268:
				return false  # $99C2 夜访时的临时角色，演出结束清 $64CC。
		"23", "24", "25":
			if id in [242, 243, 244, 245]:
				return chapter == 3 and step <= Three.Step.GONG_DU and not Three.cleared(step, code, flags)
		"3F":
			return _xinye(chapter, step, id, flags)
		"38":
			return _jiangxia(chapter, step, id, record_address, flags, members)
		"50":
			return _jiangxia_hall(chapter, step, id, record_address, flags)
		"3A" when id in [231, 239, 236, 234]:
			return chapter >= 4
		"V1F-6-45" when id == 15:
			return (
				chapter == 4
				and step == Four.Step.CHAIN
				and flags.get("pangtong_done", false)
				and not flags.get("chain_done", false)
			)
		# 荆南四郡
		"R47-26", "42" when record_address in [0x6926e, 0x69a9a]:
			return (
				chapter == 5
				and flags.get("done_41", false)
				and not flags.get("jinnang_done", false)
				and step <= Five.Step.JINNANG
			)
		"R47-8" when id in [16, 17]:
			return chapter == 5 and not flags.get("alliance_done", false)
		"R47-10" when id == 70:
			return chapter == 5 and not flags.get("huangzhong_done", false)
		"3B", "3C":
			return _xinye_later(chapter, id, record_address, flags)
		"9E" when id == 278:
			return (
				chapter == 5
				and not flags.get("lv_rebel", false)
				and step <= Five.Step.REBEL
				and not flags.get("done_52", false)
			)
		"43" when id == 76:
			return false  # $624C 始终为 $98，不能按非零判断。
		"P25-16", "V3D-16-25" when id == 56:
			return (
				chapter == 5
				and step <= Five.Step.WULING
				and not flags.get("gong_pledged", false)
				and not flags.get("done_49", false)
			)
		"39":
			return _xiangyang(chapter, step, code, id, record_address, flags)
		"41" when id == 150:
			return chapter == 5 and step <= Five.Step.XIANGYANG and not Five.has_fallen(flags, code)
		"45" when id == 69:
			return chapter == 5 and flags.get("done_50", false) and not flags.get("weiyan_done", false)
		"46":
			return _guiyang(chapter, step, record_address, flags)
		"47":
			return _wuling(chapter, step, id, flags)
		"51":
			return chapter < 5 or (chapter == 5 and step < Five.Step.LINGLING)
		# 入蜀与汉中
		"2C":
			return _liao_hua_camp(chapter, id, flags, members)
		"R47-12":
			return _pang_tong_inn(chapter, step, id, flags, members)
		"92":
			return _xinye_hall(chapter, step, id, flags)
		"93":
			return _fushui_hall(chapter, step, id, flags)
		"94":
			return _hanzhong_hall(chapter, step, id, flags)
		"97":
			return (
				chapter == 6
				and step in [Six.Step.BEIFA, Six.Step.JIETING]
				and flags.get("mother_done", false)
				and not flags.get("tianshui_entered", false)
			)
		"86":
			return _chengdu_hall(chapter, step, id, flags)
		"S45-24" when id == 98:
			return chapter == 6  # $B1C4 只换台词，不撤李恢
		"S45-26" when id == 95:
			return chapter == 6 and not flags.get("pang_yi_met", false) and not flags.get("dam_open", false)
		"2D" when id == 85:
			return chapter == 6 and not flags.get("done_76", false)
		"P61-10", "57":
			return _yang_pass(chapter, step, code, record_address, flags)
		"40" when id == 322:
			return chapter == 6
		"R47-14":
			if id == 102:
				return chapter == 6 and not flags.get("jiang_joined", false)
			if id == 325:
				return chapter == 6 and flags.get("jiang_rescued", false)
		"S45-22" when id == 325:
			return not flags.get("jiang_rescued", false)
		"R56-12" when id == 252:
			return (
				chapter == 6
				and flags.get("pass_fire", false)
				and not flags.get("pass_warned", false)
				and not flags.get("pass_clear", false)
			)
		"P61-16" when id == 252:
			return not flags.get("camp_retreat", false)
		"30", "4A" when id == 252:
			return not flags.get("done_80", false) and (chapter < 6 or step <= Six.Step.MIANZHU)
		# 北伐与五丈原
		"R47-6", "R47-18", "R47-28":
			return _doctor_visits(chapter, step, code, id, flags)
		"91" when id == 205:
			return (
				chapter == 6
				and step == Six.Step.BEIFA
				and flags.get("doctor_letter", false)
				and not flags.get("fu_done", false)
			)
		"8E":
			if id == 71:
				return false  # $6247=$98
			if id == 78:
				return chapter == 6
		"84" when id == 252:
			return not flags.get("lu_reached", false) and (chapter < 6 or step <= Six.Step.JIETING)
		"99" when id == 1:
			return chapter == 6 and flags.get("lu_report", false)
		"6F" when id == 295:
			return (
				chapter == 6
				and (step > Six.Step.WEI or (step == Six.Step.WEI and flags.get("wei_done", false)))
			)
		"R47-4" when id == 333:
			return chapter == 6
		"6A" when id == 322:
			return chapter == 6 and flags.get("tea3", false)
		"85" when record_address == 0x6a20c:
			return (
				chapter == 6
				and not flags.get("medicine_bought", false)
				and not flags.get("bagua_done", false)
			)
		"6E" when id == 296:
			return chapter == 6
		# 入队、留守与结局
		"P125-18":
			return _meng_da_pass(id, record_address, flags, members, has_shu_map)
		"9C" when id in [123, 124]:
			return chapter == 6 and not flags.get("ma_done", false) and not members.has(str(id))
		"4B" when id == 82:
			return chapter == 6 and flags.get("done_64", false) and not flags.get("lan_done", false)
		"48" when id == 86:
			return chapter == 6 and not flags.get("yan_done", false)
		"4D" when id == 83:
			return chapter == 6 and not flags.get("lei_done", false)
		"49":
			if id == 96:
				return chapter == 6 and not flags.get("done_78", false)
			if id == 79:
				return chapter == 6 and not flags.get("jiang_done", false)
		"4C":
			return _hanzhong(chapter, step, id, flags)
		"9A":
			return (
				chapter == 6
				and step >= Six.Step.EPILOG
				and (flags.get("luoyang_rest", false) or flags.get("end_done", false))
			)
		"90" when id == 5:
			return chapter == 6 and flags.get("lu_audience", false) and not flags.get("suo_done", false)
		"98":
			# $B9BB 无条件清掉姜维占位。$60 由天水客栈置位，孔明这时才从安定移来。
			return (
				id == 8
				and chapter == 6
				and flags.get("tianshui_entered", false)
				and not flags.get("bo_done", false)
				and step <= Six.Step.JIETING
			)
	return true


static func _on_world_map(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	if id == 327:
		return true  # 海岛日巫女无武将状态位，出海剧情只决定能否抵达
	match chapter:
		1, 2:
			return true  # 第一章辞行分身由 npc_motion 依次调入。
		3:
			return id == 45 and flags.get("xinye_given", false) and not flags.get("liu_qi_summon", false)
		4:
			return id == 327 and step == Four.Step.WIND
		5:
			# $8C2B 同时开放鲍隆、黄忠。分别按组 47 和事件 $32 撤下。
			if id == 53:
				return not flags.get("done_47", false) and step <= Five.Step.GUIYANG
			if id == 70:
				return not flags.get("done_50", false) and step <= Five.Step.CHANGSHA
		6:
			match id:
				87:
					return (
						step in [Six.Step.XISHU, Six.Step.SHU]
						and flags.get("env_done", false)
						and not flags.get("sent_done", false)
					)
				84:
					return (
						step == Six.Step.SHU
						and flags.get("yang_invited", false)
						and not flags.get("done_64", false)
					)
				288:
					return step <= Six.Step.MIANZHU and not flags.get("done_82", false)
				282:
					return (
						step == Six.Step.BEIFA
						and flags.get("mother_counsel", false)
						and not flags.get("mother_done", false)
					)
				# $B8F7 清掉 283。$BB45 战胜曹操后派出报讯者，$94A0 报讯后清掉。
				285:
					return (
						step == Six.Step.WEI
						and flags.get("lu_dispatch", false)
						and not flags.get("lu_report", false)
					)
				202:
					return (
						step == Six.Step.JIETING
						and flags.get("pass_hint", false)
						and not flags.get("done_99", false)
					)
				289:
					return false  # $64E1 只在破咒后上场，由五丈原的行军脚本调入。
				290:
					return (
						step == Six.Step.LAST
						and flags.get("halberd", false)
						and not flags.get("done_119", false)
					)
	return false


static func _jizhou(chapter: int, step: int, record_address: int, flags: Dictionary) -> bool:
	# $AA3B/$AA67。进入冀州街道时仍可能在第一章。
	if record_address in [0x691ec, 0x69207]:
		return chapter > 2 or (chapter == 2 and flags.get("wen_fallen", false))
	if record_address in [0x691c8, 0x691d1]:
		return chapter > 2 or (chapter == 2 and step >= Two.Step.BANDITS)
	return true


static func _bowang(chapter: int, id: int, flags: Dictionary) -> bool:
	if chapter != 3:
		return false
	if id in [182, 183]:
		return flags.get("yiji_report", false) and not flags.get("done_22", false)
	if id in [138, 145, 167]:
		return flags.get("sword_seal", false) and not flags.get("done_23", false)
	return true


static func _jingzhou_hall(chapter: int, step: int, id: int, record_address: int, flags: Dictionary) -> bool:
	# $AD40 交换大殿、病榻两组。$AE11 急召后蔡瑁移出，$9CA4 病亡后撤刘表。
	if id == 266:
		if chapter == 4:
			return (
				record_address == 0x694a5 and step == Four.Step.DEATH and not flags.get("death_done", false)
			)
		if chapter != 3:
			return false
		return (record_address == 0x694a5) == flags.get("liu_qi_summon", false)
	if id == 40:
		return chapter == 3 and flags.get("liu_qi_summon", false) and step != Three.Step.COMPLETE
	return true


static func _temporary_hall(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	if chapter != 3:
		return false
	# 大殿的 (8,6) 由伊籍通报军情和徐庶辞行。诸葛均留在隆中。
	if id == 13:
		return (
			step in [Three.Step.SHAN_FU, Three.Step.VISIT]
			or (step == Three.Step.BOWANG and not flags.get("done_22", false))
		)
	if id == 269:
		return false
	return true


static func _zhuge_home(chapter: int, step: int, id: int, record_address: int, flags: Dictionary) -> bool:
	if chapter != 3:
		return false
	if id == 269:
		return Three.visiting_cottage(step, flags)
	if id == 8:
		# $ADA1 每次读图都清掉第二个分身，$ADBE 唤醒时才临时换位。
		return (
			step == Three.Step.VISIT
			and flags.get("kongming_back", false)
			and (record_address == 0x6925d) == flags.get("kongming_awake", false)
		)
	return true


static func _xinye(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	if id == 272:
		return (
			(chapter == 3 and step == Three.Step.COMPLETE)
			or (chapter == 4 and step <= Four.Step.YIELD and not flags.get("military_back", false))
		)
	if id == 320:
		return (
			chapter == 4
			and step == Four.Step.SEEK
			and flags.get("done_24", false)
			and not flags.get("lu_su_found", false)
		)
	if id in [1, 2, 3, 9]:
		# $9A38 调兵。$9AE9 部将各自埋伏，刘备等到博望报捷才撤下。
		return (
			chapter == 3
			and step == Three.Step.BOWANG
			and flags.get("done_22", false)
			and (id == 1 or not flags.get("sword_seal", false))
		)
	return true


static func _jiangxia(
	chapter: int, step: int, id: int, record_address: int, flags: Dictionary, members: Dictionary
) -> bool:
	# $9D54 江夏门前两人等到刘表病故、孔明回队才退下。
	if id == 271:
		return (
			chapter == 3
			or (
				chapter == 4
				and step <= Four.Step.YIELD
				and not (flags.get("death_done", false) and members.has("8"))
			)
		)
	if record_address == 0x69831:
		return chapter < 5 or (chapter == 5 and not flags.get("tally_hint", false))
	return true


static func _jiangxia_hall(chapter: int, step: int, id: int, record_address: int, flags: Dictionary) -> bool:
	if id == 273:
		return (
			(chapter == 4 and step >= Four.Step.SEEK)
			or (chapter == 5 and step < Five.Step.ALLIANCE and not flags.get("done_55", false))
		)
	if chapter != 4:
		return false
	if id == 297:
		return step < Four.Step.LAW  # $8B48 直到军法会审才清 $64E9
	var trial: bool = flags.get("chain_done", false) or step >= Four.Step.RED
	if id == 238:
		return step == Four.Step.SEEK and flags.get("lu_su_found", false)
	# $9D8E/$9DA4 旧卫兵退场，$9E41 换上军法会审队列。门位两人先兵后关。
	if id == 252:
		return trial if record_address == 0x69f5a else not trial
	if id in [272, 275, 276]:
		return trial
	if id == 274:
		return trial and step >= Four.Step.LAW
	return true


static func _xinye_later(chapter: int, id: int, record_address: int, flags: Dictionary) -> bool:
	if record_address == 0x6992c:
		return chapter > 3 or (chapter == 3 and flags.get("xinye_given", false))
	if id == 13:
		return chapter == 5 and not flags.get("yiji_done", false)
	if id == 7:
		return chapter >= 4 and not flags.get("chen_returned", false)
	return true


static func _xiangyang(
	chapter: int, step: int, code: String, id: int, record_address: int, flags: Dictionary
) -> bool:
	if record_address in [0x698a1, 0x698aa, 0x698b3]:
		return chapter >= 6
	if id == 108:
		return chapter == 5 and step <= Five.Step.XIANGYANG and not Five.has_fallen(flags, code)
	return chapter >= 5


static func _guiyang(chapter: int, step: int, record_address: int, flags: Dictionary) -> bool:
	if record_address in [0x69bda, 0x69be3]:
		return false  # $A6A3 直接清除两名接宴者
	if record_address in [0x69bd1, 0x69bec]:
		return chapter > 5 or (chapter == 5 and (step > Five.Step.GUIYANG or flags.get("done_48", false)))
	return true


static func _wuling(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	var surrendered: bool = (
		chapter > 5 or (chapter == 5 and (step > Five.Step.WULING or flags.get("done_49", false)))
	)
	if id == 55:
		return chapter == 5 and flags.get("gong_pledged", false) and not surrendered
	return surrendered


static func _liao_hua_camp(chapter: int, id: int, flags: Dictionary, members: Dictionary) -> bool:
	# $B02A 三名居民查的是廖化是否仍在军中，$B04C 廖化本人另有在野位。
	if chapter != 6 or not flags.get("wine_given", false) or members.has("230"):
		return false
	return id != 230 or not flags.get("liao_done", false)


static func _pang_tong_inn(chapter: int, step: int, id: int, flags: Dictionary, members: Dictionary) -> bool:
	if id in [15, 346]:
		var liao: bool = flags.get("liao_done", false) or members.has("230")
		return (
			chapter == 6
			and step == Six.Step.PANGTONG
			and not flags.get("pang_done", false)
			and (id == 15) == liao
		)
	return true


static func _xinye_hall(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	if id == 273:
		return chapter >= 5
	if id in [16, 17]:
		return (
			chapter == 5
			and not flags.get("alliance_done", false)
			and not flags.get("met_liang" if id == 16 else "met_su", false)
		)
	if id == 277:
		return (
			(chapter == 5 and flags.get("alliance_done", false))
			or (chapter == 6 and step <= Six.Step.LUOFENG and not flags.get("done_66", false))
		)
	if id in [274, 276]:
		return (
			chapter == 6
			and (flags.get("sent_done", false) or (step == Six.Step.SHU and flags.get("env_done", false)))
		)
	return true


static func _fushui_hall(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	if id == 78:
		return chapter == 6 and step <= Six.Step.SHU and not flags.get("yang_invited", false)
	if id in [277, 276, 274]:
		return chapter == 6 and step == Six.Step.LUOFENG and Six.relief_due(flags)
	return true


static func _hanzhong_hall(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	if id == 1:
		if chapter != 6 or step > Six.Step.WEI:
			return false
		# $B769 在 $6010 切至 6 前直接返回，只看成都入城时 $B6D1 写入的在野位。
		# 正常路线的落凤坡此时尚封闭。改图或旧档提前进殿也不触发称王。
		if before_north(chapter, step, flags):
			return flags.get("visited_chengdu", false) or flags.get("chengdu_rest", false)
		return flags.get("hanzhong_returned", false) and not flags.get("lu_report", false)
	if id == 287:
		return chapter == 6 and flags.get("lu_audience", false) and step < Six.Step.EPILOG
	return true


static func _chengdu_hall(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	if chapter != 6:
		return false
	var transferred: bool = step > Six.Step.BEIFA or flags.get("north_done", false)
	if id == 1:
		return not transferred and flags.get("chengdu_rest", false) and flags.get("done_83", false)
	if id == 292:
		return transferred and step < Six.Step.EPILOG
	if id == 252:
		return not transferred and flags.get("liu_surrender", false)
	return true


static func _yang_pass(chapter: int, step: int, code: String, record_address: int, flags: Dictionary) -> bool:
	if record_address in [0x696cb, 0x6a066, 0x6a06f]:
		var yang_alive: bool = not flags.get("done_64", false) and step <= Six.Step.SHU
		return chapter == 6 and (code == "P61-10") == yang_alive
	return true


static func _doctor_visits(chapter: int, step: int, code: String, id: int, flags: Dictionary) -> bool:
	if chapter != 6 or step > Six.Step.BEIFA or flags.get("mother_done", false):
		return false
	if code == "R47-6":
		return not flags.get("doctor_arrived", false)
	if code == "R47-28":
		return flags.get("ji_done", false) and not flags.get("doctor_arrived", false)
	return id == 325 or flags.get("doctor_arrived", false)


static func _meng_da_pass(
	id: int, record_address: int, flags: Dictionary, members: Dictionary, has_shu_map: bool
) -> bool:
	# $B088 未持图且未交图时清前一个槽。若孟达已入队，前一槽就是守兵。
	if id == 252:
		return not members.has("75") or has_shu_map or flags.get("map_done", false)
	# $624B 在野时已守住通路。炸开岩石后就能提前来，未持请帖说 #5E7。
	if id == 75:
		return (
			not flags.get("meng_done", false)
			and (
				(record_address == 0x69f87)
				== (has_shu_map or flags.get("map_done", false) or flags.get("meng_pass", false))
			)
		)
	return true


static func _hanzhong(chapter: int, step: int, id: int, flags: Dictionary) -> bool:
	if id in [4, 6]:
		return (
			chapter == 6
			and step == Six.Step.BEIFA
			and flags.get("north_done", false)
			and not flags.get("xing_done" if id == 4 else "bao_done", false)
		)
	if id in [119, 122]:
		if id == 122 and flags.get("yang_song_fell", false):
			return false
		return chapter == 6 and step <= Six.Step.HANZHONG and not flags.get("zhanglu_done", false)
	return true
