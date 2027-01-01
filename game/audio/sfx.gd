extends Node
## 二代 ROM 命令号保持原值。音效使用独立声道，连续动作可以叠放，试听不会打断配乐。
const DIR := "res://assets/audio/sfx/"
const FIRST := 0x1a
const LAST := 0x3d
const CURSOR := 0x1a
const WALL := 0x1b
const ENCOUNTER := 0x1e
const TRAVEL := 0x2b
const CONFIRM := 0x2c
const ARROW := 0x25
const DRUM := 0x2f
const FIRE := 0x30
const WATER := 0x31
const STONE := 0x32
const RESTORE := 0x33
const CAST := 0x34
const SAVE := 0x36
const THUNDER := 0x3b
const VOICES := 8
const MAX_TAILS := 24

var titles := PackedStringArray()
var original: Array[AudioStreamWAV] = []
var enhanced: Array[AudioStreamWAV] = []
var stereo := false
var players: Array[AudioStreamPlayer] = []
var tails: Array[AudioStreamPlayer] = []
var preview: AudioStreamPlayer
var _turn := 0


func _ready():
	var table: Dictionary = preload("res://data/audio/sfx.json").data
	for row: Dictionary in table.effects:
		var id := int(row.id)
		assert(id == FIRST + titles.size())
		titles.append(row.name)
	original.resize(titles.size())
	enhanced.resize(titles.size())
	for i in VOICES:
		players.append(_voice("Effect%d" % i))
	preview = _voice("Preview")


func _voice(label: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = label
	p.bus = &"SFX"
	add_child(p)
	return p


func clip(id: int) -> AudioStreamWAV:
	assert(id >= FIRST and id <= LAST)
	var bank := enhanced if stereo else original
	var index := id - FIRST
	if bank[index] == null:
		var file := ("enhanced/" if stereo else "") + "%02x.wav" % id
		bank[index] = load(DIR + file) as AudioStreamWAV
	return bank[index]


# 快速总攻时一轮内可能有多次出招、命中和按键。复用已播完的声道，保留还在响的尾音。
func _available_voice() -> AudioStreamPlayer:
	var current := players[_turn]
	if not current.playing:
		return current
	for i in tails.size():
		if not tails[i].playing:
			var idle := tails[i]
			tails[i] = current
			return idle
	if tails.size() >= MAX_TAILS:
		return current
	tails.append(current)
	return _voice("Tail%d" % tails.size())


func play(id: int, gain_db := 0., pitch := 1.):
	var player := _available_voice()
	players[_turn] = player
	_turn = (_turn + 1) % VOICES
	# 复用声道时也要恢复默认音高和音量，不能把剧情里的低鼓带到菜单或下次出招。
	player.volume_db = gain_db
	player.pitch_scale = pitch
	player.stream = clip(id)
	player.play()


# 同一段太鼓降低音高，分别用作滚鼓和低鼓。
func drum_accent(deep := false):
	play(DRUM, -8., 1. / (2.64 if deep else 1.45))


func audition(id: int):
	preview.stream = clip(id)
	preview.play()


func stop_all():
	for p in players:
		p.stop()
	for p in tails:
		p.stop()
	preview.stop()


func _exit_tree():
	stop_all()
