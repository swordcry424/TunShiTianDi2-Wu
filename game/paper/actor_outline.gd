extends RefCounted
## 与一代 game/rendering/actor_outline.gd 一致。按帧裁切再拓展，透明孔洞保留一像素边线。
const INK := Color("#443b40")
const SIZE := 16
const STRIDE := SIZE + 2
const FRAME := Rect2i(0, 0, SIZE, SIZE)


# 行军武将和居民在平面、立体视图之间切换时共用同一份图条。
static func sheet(strip: Image) -> Dictionary:
	var result := prepare(strip)
	result.flat = ImageTexture.create_from_image(strip)
	return result


static func prepare(strip: Image) -> Dictionary:
	var count := strip.get_width() / SIZE
	assert(strip.get_height() == SIZE and strip.get_width() % SIZE == 0)
	var outlined := Image.create_empty(STRIDE * count, STRIDE, false, Image.FORMAT_RGBA8)
	var plain := Image.create_empty(STRIDE * count, STRIDE, false, Image.FORMAT_RGBA8)
	var ink := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	ink.fill(INK)
	for i in count:
		var source := Rect2i(i * SIZE, 0, SIZE, SIZE)
		var cut := strip.get_region(source)
		var anchor := Vector2i(i * STRIDE + 1, 1)
		for y in range(-1, 2):
			for x in range(-1, 2):
				if x != 0 or y != 0:
					outlined.blit_rect_mask(ink, cut, FRAME, anchor + Vector2i(x, y))
		outlined.blit_rect_mask(cut, cut, FRAME, anchor)
		plain.blit_rect(cut, FRAME, anchor)
	return {
		"outlined": ImageTexture.create_from_image(outlined),
		"plain": ImageTexture.create_from_image(plain),
	}
