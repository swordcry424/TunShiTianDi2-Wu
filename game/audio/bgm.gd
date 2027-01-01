extends AudioStreamPlayer
## 两版同曲共用采样时钟。切换版本续播，同曲地图不打断，不同曲目从头播放。
const DIR := "res://assets/audio/bgm/"
const CELEBRATION := 0x18
const LEVEL_UP := 0x17
const VICTORY := 0x16
const DEFEAT := 0x15
const SHIP := 0x12
const WU_BATTLE := 0x0d
const BATTLE_TRACKS := [0x03, 0x04, 0x05, 0x06, WU_BATTLE]
const Effects := preload("res://game/audio/sfx.gd")

@onready var sfx: Effects = $Effects
var titles := PackedStringArray()
var original: Array[AudioStreamOggVorbis] = []
var enhanced: Array[AudioStreamOggVorbis] = []
var banks: PackedInt32Array
var current_track := -1
var celebrating := false
var training := false
var late_chapter := false
var muted := false
var orchestral := false
var music_level := 100
var effects_level := 100
var settings_path := "user://audio.cfg"
var _bank := 0
var _aboard := false
var _battle_visible := false
var _map_pending := false
var finale := false


func _ready():
	var catalog: Dictionary = preload("res://data/audio/bgm.json").data
	banks = PackedInt32Array(catalog.banks)
	for row: Dictionary in catalog.tracks:
		titles.append(str(row.name).replace("宮", "宫").replace("馬", "马"))
	original.resize(titles.size())
	enhanced.resize(titles.size())
	bus = &"Music"
	volume_db = -4.
	if settings_path == "user://audio.cfg":
		settings_path = preload("res://game/state/save_paths.gd").preference("audio.cfg")
	load_settings()
	finished.connect(_on_finished)


# 切换到同一工程的另一张地图场景时复用已加载的音频资源，不共享播放对象和进度。
func inherit_audio(source):
	original = source.original
	enhanced = source.enhanced
	sfx.original = source.sfx.original
	sfx.enhanced = source.sfx.enhanced
	settings_path = source.settings_path
	muted = source.muted
	set_versions(source.orchestral, source.sfx.stereo)
	set_levels(source.music_level, source.effects_level)


func song(id: int) -> AudioStreamOggVorbis:
	var bank := enhanced if orchestral else original
	if bank[id] == null:
		var file := ("enhanced/" if orchestral else "") + "%02x.ogg" % id
		bank[id] = load(DIR + file) as AudioStreamOggVorbis
	return bank[id]


func _exit_tree():
	stop()
	stream = null
	# Godot 在下一次混音时释放刚停下的播放对象。
	OS.delay_msec(clampi(ceili(AudioServer.get_time_to_next_mix() * 1000.) + 3, 1, 100))


func _play_track(id: int):
	_map_pending = false
	training = false
	if current_track == id and playing:
		return
	stop()
	celebrating = false
	current_track = id
	stream = song(id)
	play()


func _on_finished():
	if training:
		return
	if current_track >= 0 and !playing and !song(current_track).loop:
		return_to_map()


func level_up():
	# 日版 $B377 逐级从头起奏，不能被同曲续播合并。
	stop()
	_play_track(LEVEL_UP)


func training_level():
	# 训练结束由 $9ED0 恢复店内曲。
	level_up()
	training = true


func set_versions(music: bool, effects: bool):
	sfx.stereo = effects
	if music == orchestral:
		return
	orchestral = music
	if current_track < 0:
		return
	var resume := playing
	var at := get_playback_position()
	stream = song(current_track)
	if resume:
		play(at)


func set_levels(music: int, effects: int):
	music_level = clampi(music, 0, 100)
	effects_level = clampi(effects, 0, 100)
	_set_bus(&"Music", music_level)
	_set_bus(&"SFX", effects_level)


func _set_bus(label: StringName, level: int):
	var idx := AudioServer.get_bus_index(label)
	assert(idx >= 1, "Missing audio bus " + label)
	if idx < 1:
		return
	AudioServer.set_bus_mute(idx, muted or level == 0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxi(level, 1) * .01))


func load_settings():
	var cfg := ConfigFile.new()
	if !settings_path.is_empty() and FileAccess.file_exists(settings_path):
		cfg.load(settings_path)
	set_versions(cfg.get_value("audio", "orchestra", false), cfg.get_value("audio", "stereo_sfx", false))
	set_levels(cfg.get_value("audio", "music", 100), cfg.get_value("audio", "effects", 100))


func save_settings():
	if settings_path.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "orchestra", orchestral)
	cfg.set_value("audio", "stereo_sfx", sfx.stereo)
	cfg.set_value("audio", "music", music_level)
	cfg.set_value("audio", "effects", effects_level)
	if cfg.save(settings_path) != OK:
		push_warning("音频设置保存失败")


func field_track() -> int:
	if _aboard:
		return SHIP
	if finale:
		return 0x0f  # $BD13，洛阳住宿后的终曲连续播放
	return 2 if _bank == 0 and late_chapter else banks[_bank]


func set_aboard(aboard: bool):
	_aboard = aboard
	return_to_map()


func enter_map(bank: int, aboard := false, keep_music := false):
	_bank = bank
	_aboard = aboard
	if keep_music:
		return
	# 过门时更新短乐结束后要恢复的地图曲。
	if aboard or not celebrating or not playing:
		return_to_map()


func set_late_chapter(enabled: bool):
	late_chapter = enabled
	return_to_map()


func audition(track: int):
	assert(track >= -1 and track < titles.size())
	_play_track(field_track() if track < 0 else track)


func celebrate():
	# $ECD7 每次入队或取得剧情物品只播一遍。连续获得时重新起奏。
	stop()
	_play_track(CELEBRATION)
	celebrating = true


func enter_battle(track := 0x03):
	assert(track in BATTLE_TRACKS)
	_play_track(track)


func in_battle_music() -> bool:
	return current_track in BATTLE_TRACKS


func settle_battle(won := true):
	_play_track(VICTORY if won else DEFEAT)


# 战果、战后对白还在战场上。短曲只播一遍，退场时再按当前地图和乘船状态选曲。
func set_battle_visible(visible: bool):
	_battle_visible = visible
	if not visible and _map_pending:
		return_to_map()


func return_to_map():
	if _battle_visible:
		_map_pending = true
		return
	_play_track(field_track())


func toggle_mute():
	muted = !muted
	set_levels(music_level, effects_level)
