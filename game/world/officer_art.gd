extends RefCounted
## 每名武将一个目录。战斗时前两格是攻击动作，第三格是倒地姿势。
const Outline = preload("res://game/paper/actor_outline.gd")
const POSE_SIZE := Vector2i(48, 32)

var _root: String
var _faces: Dictionary[String, Texture2D] = {}
var _sheets: Dictionary[String, Dictionary] = {}


func _init(folder: String):
	_root = folder


func image(key: String, pose: String) -> Image:
	return load(_root.path_join(key).path_join(pose + ".png")) as Image


func portrait(key: String) -> Texture2D:
	if not _faces.has(key):
		_faces[key] = ImageTexture.create_from_image(image(key, "face"))
	return _faces[key]


func sheet(key: String) -> Dictionary:
	if not _sheets.has(key):
		var result := Outline.sheet(image(key, "walk"))
		var attack := image(key, "attack")
		var down := image(key, "down")
		var atlas := Image.create_empty(POSE_SIZE.x * 3, POSE_SIZE.y, false, Image.FORMAT_RGBA8)
		atlas.blit_rect(attack, Rect2i(Vector2i.ZERO, attack.get_size()), Vector2i.ZERO)
		atlas.blit_rect(down, Rect2i(Vector2i.ZERO, POSE_SIZE), Vector2i(POSE_SIZE.x * 2, 0))
		result.poses = ImageTexture.create_from_image(atlas)
		_sheets[key] = result
	return _sheets[key]
