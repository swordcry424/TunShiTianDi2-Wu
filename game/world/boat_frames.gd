extends RefCounted

# 0 是另一艘追船，1..255 是队首武将，256 是曹军，257 是 0C 的停船与铁索。
const CAO := 256
const ANCHORED := 257
static var atlas: Image


static func captain(host) -> int:
	var army = host.front.field.army
	if army.state.is_empty() or army.state.order.is_empty():
		return 1
	var active: Array = army.marching()
	return army.leader() if active.is_empty() else active[0]


static func painted(row: int, frame: int) -> Image:
	if atlas == null:
		atlas = load("res://assets/world/fleet.png") as Image
		assert(atlas.get_size() == Vector2i(96, 16 * (ANCHORED + 1)))
	return atlas.get_region(Rect2i(frame * 16, row * 16, 16, 16))


static func load_frames(colored: bool, cao := false, leader := 1, original_palette := []) -> Array[Texture2D]:
	var frames: Array[Texture2D] = []
	if colored:
		for f in 6:
			frames.append(ImageTexture.create_from_image(painted(CAO if cao else leader, f)))
		return frames
	# 原角色 $105 与追逐演出的 $12。每帧按左上、左下、右上、右下顺序存四个 8×8 CHR。
	var data := FileAccess.get_file_as_bytes(
		"res://data/world/chibi_cao.chr" if cao else "res://data/world/chibi.chr"
	)
	assert(data.size() == 393)
	var palette := [Color.TRANSPARENT]
	if original_palette.is_empty():
		for j in range(384, 393, 3):
			palette.append(Color8(data[j], data[j + 1], data[j + 2]))
	else:
		# $BEE4 两翼与主船使用同一个图组，分别选用原卡精灵调色板 1 和 2。
		for rgb in original_palette:
			palette.append(Color8(int(rgb[0]), int(rgb[1]), int(rgb[2])))
	for f in 6:
		var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			for x in 16:
				var a := f * 64 + (x >> 3) * 32 + (y >> 3) * 16 + (y & 7)
				var bit := 7 - (x & 7)
				var ink := ((data[a] >> bit) & 1) | (((data[a + 8] >> bit) & 1) << 1)
				if ink == 0:
					continue
				image.set_pixel(x, y, palette[ink])
		frames.append(ImageTexture.create_from_image(image))
	return frames
