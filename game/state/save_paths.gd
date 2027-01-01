extends RefCounted
## Windows 导出程序可能只能写入游戏目录。存档、菜单和音频设置共用一次写入检测。
const SLOT_COUNT := 15
static var portable := ""
static var checked := false


static func writable(folder: String) -> bool:
	var test := folder.path_join(".fc2_write_%d_%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()])
	var f := FileAccess.open(test, FileAccess.WRITE)
	if not f:
		return false
	f.close()
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(test)) == OK


static func select_folder():
	if checked:
		return
	checked = true
	if not OS.has_feature("windows") or OS.has_feature("editor"):
		return
	var local := OS.get_executable_path().get_base_dir().path_join("fc2")
	var existing := DirAccess.dir_exists_absolute(local)
	if not existing and writable("user://"):
		var records_dir := ProjectSettings.globalize_path("user://fc2/records")
		if DirAccess.make_dir_recursive_absolute(records_dir) == OK and writable(records_dir):
			return
	if not existing and DirAccess.make_dir_absolute(local) != OK:
		return
	if not writable(local):
		return
	portable = local


static func preference(name: String) -> String:
	select_folder()
	var original := "user://" + name
	if not portable:
		return original
	var target := portable.path_join(name)
	copy_missing(original, target)
	return target


static func records() -> String:
	select_folder()
	if not portable:
		return "user://fc2/records"
	var folder := portable.path_join("records")
	# 只在初次切换目录时迁移旧档和备份，避免删除的记录下次又出现。
	if not DirAccess.dir_exists_absolute(folder) and DirAccess.make_dir_absolute(folder) == OK:
		for slot in range(1, SLOT_COUNT + 1):
			for suffix in [".sav", ".sav.bak"]:
				var name := "%02d%s" % [slot, suffix]
				copy_missing("user://fc2/records/" + name, folder.path_join(name))
		for name in ["collection.dat", "collection.dat.bak"]:
			copy_missing("user://fc2/records/" + name, folder.path_join(name))
	return folder


static func copy_missing(original: String, target: String):
	if FileAccess.file_exists(original) and not FileAccess.file_exists(target):
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(original), target) != OK:
			push_warning("未能导入 " + original)


static func slot_path(folder: String, slot: int) -> String:
	return folder.path_join("%02d.sav" % slot)


static func slot_exists(folder: String, slot: int) -> bool:
	var file := slot_path(folder, slot)
	return FileAccess.file_exists(file) or FileAccess.file_exists(file + ".bak")


static func has_saves(folder: String) -> bool:
	# 只读文件名。损坏的主档和单独留下的备份都可以在标题页清理。
	for slot in range(1, SLOT_COUNT + 1):
		if slot_exists(folder, slot):
			return true
	return false
