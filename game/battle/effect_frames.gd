extends RefCounted
## 同一姿态只上载一张纹理。左右阵营及各次位移只引用姿态、翻转位和坐标。
const SIZE := 64
var originals: Dictionary[ImageTexture, Image] = {}
var _colors := PackedInt64Array()


static func stream(path: String) -> StreamPeerBuffer:
	var packed := FileAccess.get_file_as_bytes(path)
	var data := StreamPeerBuffer.new()
	data.data_array = packed.slice(4).decompress(packed.decode_u32(0), FileAccess.COMPRESSION_DEFLATE)
	return data


func _init(palette: Array):
	_colors.resize(palette.size())
	for i in range(1, palette.size()):
		_colors[i] = palette[i].to_abgr32()


func _pose(file: StreamPeerBuffer) -> ImageTexture:
	var x := file.get_u8()
	var y := file.get_u8()
	var w := file.get_u8()
	var h := file.get_u8()
	var raw: PackedByteArray = file.get_data(w * h)[1]
	var pixels := PackedByteArray()
	pixels.resize(SIZE * SIZE * 4)
	for row in h:
		var at := ((y + row) * SIZE + x) * 4
		for col in w:
			pixels.encode_u32(at + col * 4, _colors[raw[row * w + col]])
	var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, pixels)
	image.generate_mipmaps()
	var result := ImageTexture.create_from_image(image)
	originals[result] = image
	return result


# id 已由调用方读出，用它选择原色号对应的真彩表。
func read_clip(file: StreamPeerBuffer) -> Dictionary:
	var count := file.get_u8()
	var step := file.get_u8()
	var sides := file.get_u8()
	var poses: Array[ImageTexture] = []
	for i in file.get_u8():
		poses.append(_pose(file))
	var clip := {"step": step, "ticks": count * step - 1, "offset": [], "frames": [], "moves": [], "flip": []}
	for side in sides:
		var anchor := Vector2(file.get_u8(), file.get_u8())
		clip.offset.append(Vector2(32, 32) - anchor)
		var frames: Array[ImageTexture] = []
		var moves := PackedVector2Array()
		var flips := PackedByteArray()
		for i in count:
			var key := file.get_u8()
			frames.append(poses[key & 127])
			flips.append(key >> 7)
			moves.append(Vector2(file.get_u8() - 64, file.get_u8() - 64))
		clip.frames.append(frames)
		clip.moves.append(moves)
		clip.flip.append(flips)
	return clip


# 水花裁片仍取自原来的水计坐标，偏移后的画面只作为预载期间的临时采样。
func sample(clip: Dictionary, side: int, index: int) -> Image:
	var image := originals[clip.frames[side][index]]
	if clip.flip[side][index]:
		image = image.duplicate()
		image.flip_x()
	var shift := Vector2i(clip.moves[side][index])
	if shift == Vector2i.ZERO:
		return image
	var out := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	out.blit_rect(image, Rect2i(0, 0, SIZE, SIZE), shift)
	return out


# 平移不满 8 像素时，原来 2×2、4×4、8×8 的采光网格会落在不同像素上。
# 只保存从第一级缩图开始的光量；原图仍按坐标平移，不为各位置复制主体。
static func bloom(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	var bytes := image.get_data().slice(image.get_mipmap_offset(1))
	return ImageTexture.create_from_image(Image.create_from_data(32, 32, true, Image.FORMAT_RGBA8, bytes))
