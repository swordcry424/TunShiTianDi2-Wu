extends RefCounted
## 普通对话与旁白共用底框，高度也是左右头像的边长。战报沿用战斗头像尺寸。
const COLUMNS := 14
const PAD := 24.
const CONTENT_WIDTH := COLUMNS * preload("res://game/ui/chinese.gd").BODY
const SIZE := Vector2(CONTENT_WIDTH + PAD * 2., 152)
static var _ink := {}


# 一代头像朝右，二代朝左。绘制时统一让人物朝向对话框。
static func flip_face(texture: Texture2D, right_side: bool) -> bool:
	return right_side if texture and texture.has_meta("faces_right") else not right_side


# 字形图集还带透明采样区和抗锯齿边缘。每个字只取一次可见笔画范围，
# 后续的逐帧战报和打字直接复用，避免从屏幕回读。
static func glyph_bounds(ts: TextServer, rid: RID, dims: Vector2i, index: int) -> Rect2:
	if not _ink.has(rid):
		_ink[rid] = {}
	var cache: Dictionary = _ink[rid]
	var key := Vector2i(dims.x, index)
	if cache.has(key):
		return cache[key]
	var result := Rect2()
	var size := ts.font_get_glyph_size(rid, dims, index)
	if size.x > 2 and size.y > 2:
		var base := ts.font_get_glyph_offset(rid, dims, index)
		result = Rect2(base + Vector2.ONE, size - Vector2(2, 2))
		var slot := ts.font_get_glyph_texture_idx(rid, dims, index)
		var uv := Rect2i(ts.font_get_glyph_uv_rect(rid, dims, index))
		if slot >= 0 and uv.has_area():
			var atlas := ts.font_get_texture_image(rid, dims, slot)
			if atlas and Rect2i(Vector2i.ZERO, atlas.get_size()).encloses(uv):
				var first := uv.end
				var last := uv.position
				for y in range(uv.position.y + 1, uv.end.y - 1):
					for x in range(uv.position.x + 1, uv.end.x - 1):
						if atlas.get_pixel(x, y).a < .6:
							continue
						first = first.min(Vector2i(x, y))
						last = last.max(Vector2i(x, y))
				if first.x <= last.x and first.y <= last.y:
					var unit := size / Vector2(uv.size)
					result = Rect2(
						base + Vector2(first - uv.position) * unit,
						Vector2(last - first + Vector2i.ONE) * unit
					)
	cache[key] = result
	return result


static func bounds(
	font: Font,
	points: int,
	scale: float,
	step: float,
	rows: PackedStringArray,
	ratio: float,
	compact_quotes := false
) -> Rect2:
	var ts := TextServerManager.get_primary_interface()
	var box := Rect2()
	for i in rows.size():
		if rows[i].is_empty():
			continue
		var line := TextLine.new()
		line.add_string(rows[i], font, points)
		var pen := Vector2(0., ts.shaped_text_get_ascent(line.get_rid()))
		for glyph in ts.shaped_text_get_glyphs(line.get_rid()):
			var symbol := ""
			if compact_quotes and glyph.start >= 0 and glyph.start < rows[i].length():
				symbol = rows[i][glyph.start]
			if symbol == "「":
				pen.x -= glyph.advance * .5
			var rid: RID = glyph.font_rid
			var dims := Vector2i(glyph.font_size, 0)
			for copy in int(glyph.repeat):
				if rid.is_valid() and glyph.index > 0:
					var ink := glyph_bounds(ts, rid, dims, glyph.index)
					if ink.has_area():
						var start := pen + ink.position + Vector2(glyph.offset)
						var rect := Rect2(start * scale + Vector2(0, i * step), ink.size * scale)
						box = box.merge(rect) if box.has_area() else rect
				pen.x += glyph.advance
			if symbol == "」":
				pen.x -= glyph.advance * .5
	if not box.has_area():
		box = Rect2(0, 0, points * scale, points * scale)
	# 用整页的可见笔画定位文字，不随打字过程更新。
	# 最近邻缩放时，字面移开 1/64 像素，避免半像素恰好卡在采样边界上。
	var phase := Vector2.ONE / 64.
	var first := (box.position * ratio + phase).round()
	var last := (box.end * ratio + phase).round()
	return Rect2((first - phase) / ratio, (last - first) / ratio)


static func padding(ratio: float) -> Vector2:
	return Vector2.ONE * roundf(PAD * ratio) / ratio


static func content(ratio: float) -> Rect2:
	var pad := padding(ratio)
	return Rect2(pad, snap(SIZE, ratio) - pad * 2.)


static func text_origin(ink: Rect2, ratio: float) -> Vector2:
	return padding(ratio) - ink.position


static func snap(point: Vector2, ratio: float) -> Vector2:
	return (point * ratio).round() / ratio
