extends RefCounted
## 标题待机。按二代每组三人的顺序与字号位置，武将编号取二代武将表。
# 从标题首次淡出算起。前 31 帧淡出，再等 57 帧才有第一组头像。
const STARTS := [88, 1148, 2208, 3268, 4327]
const DURATION := 5320
const Fade = preload("res://game/rendering/screen_fade.gd")
const CAST := [
	[1, "刘备　玄德", "为复兴汉室举兵", "中山靖王刘胜之后"],
	[2, "关羽　云长", "手使80斤重青龙偃月刀", "有万夫不当之勇的豪杰"],
	[3, "张飞　翼德", "仅凭一人喝退曹军百万", "之众的猛将"],
	[135, "曹操　孟德", "凭讨伐黄巾贼而扬名", "乘乱世一展抱负的乱世奸雄"],
	[19, "袁术　公路", "无视汉朝，自立为帝的"],
	[67, "吕布　奉先", "最强武将，反复无常的"],
	[11, "赵云　子龙", "仅凭一骑独闯曹军百万大军", "名扬天下的名将"],
	[123, "马超　孟起", "立志向曹操报杀父之仇的"],
	[70, "黄忠　汉升", "治军严谨，老当益壮的老将"],
	[136, "夏侯惇　元让", "在战场上丧失眼睛的", "独眼将军"],
	[171, "张辽　文远", "以八百骑击退孙权十万大军", "威震东吴的"],
	[175, "许褚　仲康", "曹操军中精锐护卫部队", "的大将"],
	[8, "诸葛亮　孔明", "身受三顾之礼", "最强军师，人称伏龙的"],
	[16, "马良　季常", "白眉似雪的荆州贤者"],
	[15, "庞统　士元", "与诸葛亮齐名的天才军师", "凤雏"]
]


# 真彩图集已无装饰边，待机介绍直接使用与出战、图鉴相同的完整头像。
static func group(ticks: int) -> int:
	return STARTS.bsearch(ticks, false) - 1


static func alpha(ticks: float) -> float:
	var n := group(floori(ticks))
	return 0. if n < 0 else 1. - Fade.rise(ticks - STARTS[n], 963., 993.)


static func paint(surface: Control, ink, ticks: int):
	var n := group(ticks)
	if n < 0 or n >= STARTS.size():
		return
	var t: int = ticks - STARTS[n]
	if t >= 993:
		return
	# 上下两人从右入场，中间一人从左入场。到位后每 52 帧显示下一行。
	var slide := maxi(0, 28 - t)
	for row in 3:
		var info: Array = CAST[n * 3 + row]
		var far := row == 1
		var x := 880 - slide * 39 if far else 208 + slide * 39
		var y := 42 + 228 * row
		surface.draw_texture_rect(ink.army.face(info[0]), Rect2(x, y, 192 if far else -192, 192), false)
		var lines := info.size() - 1
		var start := 100 + 206 * row
		for line in lines:
			var age := t - start - 52 * line
			if age < 0:
				break
			var name_line := line == lines - 1
			var value: String = info[1] if name_line else info[line + 2]
			var color: Color = ink.GOLD if name_line else ink.WHITE
			color.a = minf(1., .5 + .25 * floori(age / 10.))
			ink.text(
				208 if far else 444,
				y + 96 + (line - (lines - 1) * .5) * 54,
				628,
				value,
				33 if name_line else 30,
				color,
				0
			)
