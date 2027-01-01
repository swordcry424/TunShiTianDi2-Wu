extends RefCounted
## 启动时在后台读表，主场景按需接手。地图预览也可以直接从这里读取。
const TABLES := {
	"index": "res://data/maps/index.json",
	"doors": "res://data/maps/doors.json",
	"door_facing": "res://data/maps/door_facing.json",
	"people": "res://data/world/people.json",
	"system": "res://data/system.json",
	"chapter_one": "res://data/story/chapter_one.json",
	"ui": "res://data/ui/layout.json",
}

var _tables := {}


static func integers(value):
	if value is float and value == floor(value):
		return int(value)
	if value is Array or value is Dictionary:
		for k in range(value.size()) if value is Array else value.keys():
			value[k] = integers(value[k])
	return value


func prepare() -> void:
	for key in TABLES:
		_tables[key] = _read_table(key)


func table(key: String) -> Variant:
	if not _tables.has(key):
		return _read_table(key)
	var data = _tables[key]
	_tables.erase(key)
	return data


func _read_table(key: String) -> Variant:
	# 队伍和地图会改动各自的数据，不能写到另一局共用的 JSON 资源上。
	var source := ResourceLoader.load(TABLES[key], "JSON", ResourceLoader.CACHE_MODE_IGNORE) as JSON
	return integers(source.data) if key in ["system", "ui"] else source.data
