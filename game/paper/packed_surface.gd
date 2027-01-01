extends RefCounted
## 未显示的地图仍保留完整色阶和所有 mip 级别。只压缩字节，不缩放、不量化。
const CODEC := FileAccess.COMPRESSION_ZSTD
var _size: Vector2i
var _format: Image.Format
var _mipmaps: bool
var _length: int
var _data: PackedByteArray


func _init(image: Image):
	_size = image.get_size()
	_format = image.get_format()
	_mipmaps = image.has_mipmaps()
	_length = image.get_data_size()
	_data = image.get_data().compress(CODEC)


func unpack() -> Image:
	var data := _data.decompress(_length, CODEC)
	assert(data.size() == _length)
	return Image.create_from_data(_size.x, _size.y, _mipmaps, _format, data)
