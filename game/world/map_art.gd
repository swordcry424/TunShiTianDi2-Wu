extends RefCounted
## 图块库按素材编号准备一次，共享真彩底图与调色表。平面与立体视角共用动画。
const Images = preload("map_images.gd")
const Well = preload("xinye_well.gd")
const Layout = preload("res://game/paper/layout.gd")
const Mountains = preload("res://game/rendering/mountains.gd")
const Relief = preload("res://game/rendering/shadow_relief.gd")

var atlas: Image
var mask: Image
var layer_heights: PackedByteArray
var painted: Image
var shadow: Image
var count := 0
var custom := false


func _prepare_layers(images: Images, entry: Dictionary, art: Dictionary):
	var bank := int(art.bank)
	var kind := int(art.kind)
	mask = images.image(art.layers).duplicate()
	if art.has("well_layers"):
		Well.copy_layers(mask, images.image(art.well_layers))
	if entry.code in Mountains.PATHS:
		Mountains.path_layers(mask, atlas)
	if bank == 8:
		Layout.Fences.river_layers(mask)
	if kind == 5:
		Layout.trim_canopy(mask)
	# 开盖图块保留全部 16 行，只复用闭盖图块的高度和脚下地面。
	if kind in Layout.CHEST_KINDS and mask.get_pixel(8, 8).r8 == 1 and mask.get_pixel(24, 8).r8 == 0:
		mask.fill_rect(Rect2i(16, 0, 16, 16), mask.get_pixel(8, 8))
	mask = images.share(mask)
	layer_heights = Layout.layer_heights(mask)
	shadow = images.share(Relief.new().bake(art, mask))


func prepare(images: Images, entry: Dictionary, art: Dictionary, animation: Image, shared: RefCounted):
	var bank := int(art.bank)
	atlas = images.tags(art.key)
	if art.has("well_layers"):
		atlas = Well.with_well(atlas, images.tags("0F"))
	if shared == null:
		_prepare_layers(images, entry, art)
	else:
		mask = shared.mask
		layer_heights = shared.layer_heights
		shadow = shared.shadow
	var override := Images.override_path(entry.key)
	custom = entry.key == art.key and ResourceLoader.exists(Images.ROOT + override, "Image")
	if custom:
		painted = images.image(override)
	elif animation != null:
		count = int(art.cycle[1])
		painted = animation
	else:
		painted = images.image(art.tiles)
		if bank == 1 or bank in Layout.GABLE_LEFT:
			painted = painted.duplicate()
			Layout.fix_house_colors(painted, bank)
			painted = images.share(painted)
	if art.has("well_layers"):
		painted = Well.with_well(painted, images.image("tiles/0f.png"))
	assert(painted.get_width() == 256 and (painted.get_height() > 256) == (count > 0))
