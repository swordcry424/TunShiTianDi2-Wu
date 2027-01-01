extends RefCounted
## 在显示前转换整句。事件、比较和存档继续使用原始文本。
const SIMPLIFIED := "hans"
const TRADITIONAL := "hant"
const GRID := 16
const BODY := GRID * 2
static var _phone := preload("res://game/ui/touch_layout.gd").phone_view()
const CACHE_MAX := 2048
static var _rules := {}
static var _pixel_fonts: Dictionary[String, FontFile] = {}
static var _smooth_fonts: Dictionary[String, FontFile] = {}
static var _system_fonts := {}
var language := SIMPLIFIED
var _cache := {SIMPLIFIED: {}, TRADITIONAL: {}}


class PixelRun:
	var font: FontFile
	var points: int
	var scale: float
	var width: float

	func measure(lines: PackedStringArray):
		width = 0.
		for line in lines:
			width = maxf(width, font.get_string_size(line, 0, -1, points).x * scale)


func select(value) -> void:
	language = TRADITIONAL if value == TRADITIONAL else SIMPLIFIED


func toggle() -> void:
	select(SIMPLIFIED if language == TRADITIONAL else TRADITIONAL)


static func pixel_scale(ratio: float) -> float:
	# 720p 每点 2 像素、1080p 每点 3 像素。非标准窗口取能放下的整倍数。
	return floorf(float(BODY) / GRID * ratio + .00001) / maxf(.001, ratio)


func pixel_run(
	lines: PackedStringArray, room: float, ratio: float, body := BODY, handheld := false
) -> PixelRun:
	# 同一行或同一页只选一次字号。窄列和小屏直接用同一套轮廓按屏幕像素平滑栅格化。
	var run := PixelRun.new()
	run.font = pixel_font()
	run.points = GRID
	run.scale = 1.
	run.measure(lines)
	var dot := pixel_scale(ratio)
	# 1080 方屏上 45 像素正文向下取整倍数会缩到 32。差距超过一成时
	# 使用同一份字形的平滑栅格，原本能整倍显示的字号仍保持清晰像素。
	# 手机横屏的安全区不一定是 360 的整数倍。整倍时保留点阵，其余高度按真实像素排字。
	var fits_grid := is_equal_approx(dot, float(BODY) / GRID) if _phone else (not handheld or dot >= .9 * BODY / GRID)
	if ratio >= 1. and body == BODY and fits_grid and run.width * dot <= room + .0001:
		run.scale = dot
		run.width *= dot
		return run
	var fit := minf(body, GRID * room / maxf(1., run.width))
	run.font = smooth_font()
	run.points = maxi(1, floori(fit * ratio + .0001))
	run.scale = 1. / ratio
	run.measure(lines)
	# 半角字符在奇数字号上可能多占一个物理像素。
	while run.points > 1 and run.width > room + .0001:
		run.points -= 1
		run.measure(lines)
	return run


func display(text: String) -> String:
	if text.is_empty():
		return text
	var memo: Dictionary = _cache[language]
	if memo.has(text):
		return memo[text]
	if _rules.is_empty():
		_rules = preload("res://data/ui/chinese.json").data
	var result := _apply(text, _rules[language])
	if memo.size() >= CACHE_MAX:
		memo.clear()
	memo[text] = result
	return result


static func _apply(text: String, rules: Dictionary) -> String:
	var phrases: Dictionary = rules.phrases
	var single: Dictionary = rules.single
	var result := ""
	var i := 0
	while i < text.length():
		var c := text[i]
		var start := i
		# 编译时按词长降序。换行不拆人名，换页、占位符和标点仍然是边界。
		if phrases.has(c):
			for pair in phrases[c]:
				var key: String = pair[0]
				var j := i
				var k := 0
				while j < text.length() and k < key.length():
					if text[j] == key[k]:
						k += 1
					elif text[j] != "\n":
						break
					j += 1
				if k == key.length():
					var replacement: String = pair[1]
					k = 0
					while i < j:
						if text[i] == "\n":
							result += "\n"
						else:
							result += replacement[k]
							k += 1
						i += 1
					break
		if i == start:
			result += single.get(c, c)
			i += 1
	return result


func pixel_font() -> FontFile:
	if not _pixel_fonts.has(language):
		_pixel_fonts[language] = load("res://assets/fonts/pixel_%s.ttf" % language)
	return _pixel_fonts[language]


func smooth_font() -> FontFile:
	if not _smooth_fonts.has(language):
		var font := pixel_font().duplicate() as FontFile
		font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_smooth_fonts[language] = font
	return _smooth_fonts[language]


func system_font() -> Font:
	if not _system_fonts.has(language):
		var hant := language == TRADITIONAL
		var sample := "諸葛孔明傳" if hant else "诸葛孔明传"
		var locale := "zh_TW" if hant else "zh_CN"
		var chosen: Font = pixel_font()
		for path in OS.get_system_font_path_for_text("", sample, locale, ""):
			var font := FontFile.new()
			font.allow_system_fallback = false
			if font.load_dynamic_font(path) == OK and font.has_char(sample.unicode_at(0)):
				font.fallbacks = [pixel_font()]
				chosen = font
				break
		_system_fonts[language] = chosen
	return _system_fonts[language]


func window_title() -> String:
	return (
		"%s  %s"
		% [
			display(ProjectSettings.get_setting("application/config/name")),
			ProjectSettings.get_setting("application/config/version")
		]
	)
