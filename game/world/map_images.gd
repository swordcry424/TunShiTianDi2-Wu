extends RefCounted
## 同一图集供多张地图使用。改动宝箱、屋顶或遮挡前先复制。
## 文件读取、解码和解压都在锁外进行。抢先进入尚未预载的地图无需等待整条队列。

const ROOT := "res://assets/maps/"
const DATA := "res://data/maps/"
var _images: Dictionary[String, Image] = {}
var _mutex := Mutex.new()
var _tags := {}


# 多张地图共用一组地形判定位。
func _init():
	var file := FileAccess.open(DATA + "terrain.tags", FileAccess.READ)
	var count := file.get_32()
	var names: Dictionary = JSON.parse_string(file.get_pascal_string())
	var bytes := file.get_buffer(file.get_length() - file.get_position())
	var raw := bytes.decompress(count * 65536, FileAccess.COMPRESSION_DEFLATE)
	assert(raw.size() == count * 65536)
	var masks: Array[Image] = []
	for i in count:
		var bits := raw.slice(i * 65536, (i + 1) * 65536)
		masks.append(Image.create_from_data(256, 256, false, Image.FORMAT_R8, bits))
	for key in names:
		_tags[key] = masks[int(names[key])]


func tags(key: String) -> Image:
	return _tags[key]


# 仅一张底图。动态像素的 A 是查表编号，最后几行是原图的色带。
# 保持底图的 RGB 不受动态编号影响，姿态修整和移动端水面可直接取首相。
func motion(art: Dictionary) -> Image:
	var overlay := image(art.cycle[0])
	assert(overlay.get_width() == 256 and overlay.get_height() > 256)
	var base := image(art.tiles)
	var result := Image.create_empty(256, overlay.get_height(), false, Image.FORMAT_RGBA8)
	result.blit_rect(base, Rect2i(0, 0, 256, 256), Vector2i.ZERO)
	result.convert(Image.FORMAT_RGB8)
	result.convert(Image.FORMAT_RGBA8)
	result.blit_rect_mask(overlay, overlay, Rect2i(Vector2i.ZERO, overlay.get_size()), Vector2i.ZERO)
	return result


# 与 map_motion.gdshaderinc 共用同一组位移和调色规则，供立面及投影读取。
static func sample(sheet: Image, at: Vector2i, phase: int) -> Color:
	var color := sheet.get_pixelv(at)
	if phase <= 0 or color.a8 == 255 or color.a8 == 0:
		return color
	var row := (color.a8 & 127) - 1
	var column := (phase - at.x) & 15 if color.a8 & 128 else phase
	return sheet.get_pixel((row & 15) * 16 + column, 256 + (row >> 4))


func _lookup(file: String) -> Image:
	_mutex.lock()
	var result: Image = _images.get(file)
	_mutex.unlock()
	return result


func _publish(file: String, img: Image) -> Image:
	_mutex.lock()
	var result: Image = _images.get_or_add(file, img)
	_mutex.unlock()
	return result


func image(file: String) -> Image:
	var cached := _lookup(file)
	if cached != null:
		return cached
	# 同一图集在索引里只指向一个路径。导入类型为 Image，工作线程无需读回显存。
	var source := load(ROOT + file) as Image
	if source == null:
		push_error("地图图像读取失败 " + file)
		return null
	return _publish(file, source)


static func override_path(key: String) -> String:
	return "overrides/%s.png" % key.to_lower()


func terrain(file: String, size: Vector2i, format: Image.Format) -> Image:
	var cached := _lookup(file)
	if cached != null:
		return cached
	var channels := 2 if format == Image.FORMAT_RG8 else 3
	if format == Image.FORMAT_RGBA8:
		channels = 4
	var length := size.x * size.y * channels
	var data := FileAccess.get_file_as_bytes(DATA + file).decompress(length, FileAccess.COMPRESSION_DEFLATE)
	if data.size() != length:
		push_error("地形数据长度不符 " + file)
		return null
	return _publish(file, Image.create_from_data(size.x, size.y, false, format, data))


# 生成的立面和投影常在不同地图重复。散列仅用来查找候选，格式、大小与
# 全部像素（含缩图）都一致才共享。弱引用不会阻止改色或切图后释放旧图。
var _finished: Dictionary[Vector4i, WeakRef] = {}


func share(image: Image) -> Image:
	var pixels := image.get_data()
	var key := Vector4i(
		image.get_width(),
		image.get_height(),
		int(image.get_format()) * 2 + int(image.has_mipmaps()),
		hash(pixels)
	)
	_mutex.lock()
	var ref: WeakRef = _finished.get(key)
	var match_image: Image = ref.get_ref() if ref != null else null
	if match_image == null:
		_finished[key] = weakref(image)
	_mutex.unlock()
	if match_image != null and match_image.get_data() == pixels:
		return match_image
	return image
