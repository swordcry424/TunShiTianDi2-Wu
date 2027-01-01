extends RefCounted
## 标记只参与绘制。字数、停顿与换页仍以未加括号的原文为准。


class Mark:
	var start: int
	var end: int
	var color: Color
	var quoted: bool

	func _init(first: int, last: int, ink: Color, has_quotes: bool):
		start = first
		end = last
		color = ink
		quoted = has_quotes


class Part:
	var label: String
	var color: Color
	var length: int
	var marked: bool

	func _init(source: String, mark: Mark):
		length = source.length()
		marked = mark != null
		if marked:
			color = mark.color
			label = "「" + (source.substr(1, length - 2) if mark.quoted else source) + "」"
		else:
			label = source

	func visible(count: int) -> String:
		if count < 0 or count >= length:
			return label
		if count == 0:
			return ""
		# 新加的左括号跟首字出现，右括号跟末字出现。原有引号仍按原文计时。
		return label.left(count + int(label.length() > length))


class Line:
	var label := ""
	var measure := ""
	var marked := false
	var parts: Array[Part] = []
	var length := 0

	func add(source: String, mark: Mark = null):
		if source.is_empty():
			return
		var part := Part.new(source, mark)
		parts.append(part)
		marked = marked or part.marked
		length += part.length
		label += part.label
		# 「 和 」的外侧各留了半个全角的空白，排版时两端合占一格。
		measure += part.label.left(-1) if mark else source

	func draw(canvas: CanvasItem, font: Font, points: int, pen: Vector2, base: Color, count := -1):
		for part in parts:
			if count == 0:
				break
			var trim := 0.
			if part.marked:
				trim = font.get_string_size("「", 0, -1, points).x * .5
			canvas.draw_string(
				font,
				pen - Vector2(trim, 0),
				part.visible(count),
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				points,
				part.color if part.marked else base
			)
			if count >= 0:
				count = maxi(0, count - part.length)
			if count != 0 and part != parts.back():
				pen.x += font.get_string_size(part.label, 0, -1, points).x - 2. * trim


var lines: Array[Line] = []
var labels := PackedStringArray()
var measure := PackedStringArray()
var marked := false
var _breaks := PackedInt32Array()


func _init(rows: PackedStringArray, marks: Array[Mark]):
	marked = not marks.is_empty()
	var source := "".join(rows)
	var cuts := PackedInt32Array()
	var offset := 0
	for row in rows:
		offset += row.length()
		cuts.append(offset)
		_breaks.append(offset + cuts.size() - 1)
	# 原卡手工换行偶尔落在词中。只挪动这一处断点，保持原来的行数。
	var start := 0
	var index := 0
	for i in cuts.size():
		var first := start
		var last := cuts[i]
		var line := Line.new()
		while index < marks.size() and marks[index].start < last:
			var mark := marks[index]
			if mark.end > last:
				if mark.start > first and cuts[i + 1] - mark.start < mark.end - first:
					last = mark.start
					break
				last = mark.end
			line.add(source.substr(start, mark.start - start))
			line.add(source.substr(mark.start, mark.end - mark.start), mark)
			start = mark.end
			index += 1
		last = maxi(last, start)
		line.add(source.substr(start, last - start))
		start = last
		lines.append(line)
		labels.append(line.label)
		measure.append(line.measure)


func draw(canvas: CanvasItem, font: Font, points: int, step: float, base: Color, count := -1, inks := {}):
	var pen := Vector2(0, font.get_ascent(points))
	if count >= 0:
		var raw := count
		for at in _breaks:
			if at < raw:
				count -= 1
	for line in lines:
		if count == 0:
			break
		line.draw(canvas, font, points, pen, inks.get(line.label, base), count)
		if count >= 0:
			count = maxi(0, count - line.length)
		pen.y += step
