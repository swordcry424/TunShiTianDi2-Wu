extends RefCounted
## 长坂救主专用。只借用 0F 隆中木井 $2D 的原像素、透明度和高度。
## $EF 在新野的地形表和建筑层均未使用。只给救主时的新野图集制作副本。
const CELL := Vector2i(22, 19)
const TILE := 0xef
const PAGE := 1 << 29
const SOURCE := Rect2i(13 * 16, 2 * 16, 16, 16)
const ORIGINAL_GROUND := 0x2c
const DEST := Vector2i((TILE % 16) * 16, (TILE / 16) * 16)


static func copy_into(target: Image, village: Image) -> void:
	var tile := village.get_region(SOURCE)
	if tile.get_format() != target.get_format():
		tile.convert(target.get_format())
	target.blit_rect(tile, Rect2i(0, 0, 16, 16), DEST)


static func with_well(original: Image, village: Image) -> Image:
	var result := original.duplicate() as Image
	copy_into(result, village)
	return result


static func copy_layers(target: Image, village: Image) -> void:
	# 绿通道是本地图的垫底图块编号。隆中的 $18 在新野是建筑，井外应沿用原草地 $2F。
	var base := Vector2i(ORIGINAL_GROUND % 16, ORIGINAL_GROUND / 16) * 16
	for y in SOURCE.size.y:
		for x in SOURCE.size.x:
			var pixel := Vector2i(x, y)
			var layer := village.get_pixelv(SOURCE.position + pixel)
			layer.g8 = target.get_pixelv(base + pixel).g8
			target.set_pixelv(DEST + pixel, layer)
