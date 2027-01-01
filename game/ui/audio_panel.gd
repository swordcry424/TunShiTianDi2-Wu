extends PanelContainer
## 地图目录下的两组音频设置。音效可以独立试听，不需要切换当前地图。
signal version_changed
const Music := preload("res://game/audio/bgm.gd")
const Effects := preload("res://game/audio/sfx.gd")
var music: Music
var clips := OptionButton.new()
var music_modes: Array[Button] = []
var effect_modes: Array[Button] = []
var music_volume := HSlider.new()
var effect_volume := HSlider.new()
var _save_timer := Timer.new()
var _labels := {}


func setup(player: Music, songs: OptionButton):
	music = player
	# 用方向键直接选曲，长列表也不显示 Godot 内置的文字筛选栏。
	for menu in [songs, clips]:
		menu.search_bar_enabled = false
		menu.get_popup().allow_search = false
		# 下拉列表有独立窗口，不经过主场景的输入入口。
		var popup: PopupMenu = menu.get_popup()
		popup.window_input.connect(
			func(event: InputEvent):
				if not preload("res://game/ui/field_input.gd").supported(event):
					popup.set_input_as_handled()
		)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("111d27f5")
	bg.set_content_margin_all(9.)
	bg.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_save_timer.one_shot = true
	_save_timer.wait_time = .25
	_save_timer.timeout.connect(music.save_settings)
	add_child(_save_timer)
	# 先把控件接入面板的随包字体，再写入中文，避免移动端为隐藏的控件搜索系统字库。
	_add_controls(box, "音乐", "中式交响", music_modes, music_volume, music.music_level)
	songs.fit_to_longest_item = false
	box.add_child(songs)
	_add_controls(box, "音效", "立体增强", effect_modes, effect_volume, music.effects_level)
	var row := HBoxContainer.new()
	box.add_child(row)
	clips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clips.fit_to_longest_item = false
	row.add_child(clips)
	for i in music.sfx.titles.size():
		var id := Effects.FIRST + i
		clips.add_item("%02X   %s" % [id, music.sfx.titles[i]], id)
	clips.item_selected.connect(func(_slot): audition())
	var replay := Button.new()
	row.add_child(replay)
	replay.text = "  试听  "
	_labels[replay] = replay.text
	replay.pressed.connect(audition)
	sync_modes()


func refresh_language(chinese):
	for node in _labels:
		node.text = chinese.display(_labels[node])
	for i in music.sfx.titles.size():
		clips.set_item_text(i, chinese.display("%02X   %s" % [Effects.FIRST + i, music.sfx.titles[i]]))


func _add_controls(
	box: VBoxContainer, title: String, version: String, modes: Array[Button], slider: HSlider, level: int
) -> void:
	# 先继承目录的中文字库，避免临时控件先用系统默认字体排一次版。
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_theme_constant_override("separation", 5)
	var label := Label.new()
	row.add_child(label)
	label.text = title
	_labels[label] = title
	label.add_theme_color_override("font_color", Color("f1d595"))
	var group := ButtonGroup.new()
	for option: String in ["FC 原版", version]:
		var button := Button.new()
		row.add_child(button)
		button.toggle_mode = true
		button.button_group = group
		button.text = option
		_labels[button] = option
		var on := StyleBoxFlat.new()
		on.bg_color = Color("e8ce92")
		on.set_corner_radius_all(3)
		on.set_content_margin_all(4.)
		button.add_theme_stylebox_override("pressed", on)
		button.add_theme_color_override("font_pressed_color", Color("172331"))
		button.pressed.connect(_changed.bind(slider == effect_volume))
		modes.append(button)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = level
	slider.step = 1
	row.add_child(slider)
	var amount := Label.new()
	amount.custom_minimum_size.x = 49.
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(amount)
	amount.text = "%d%%" % level
	slider.value_changed.connect(
		func(value):
			amount.text = "%d%%" % value
			music.set_levels(roundi(music_volume.value), roundi(effect_volume.value))
			_save_timer.start()
	)


func _changed(effect: bool):
	music.set_versions(music_modes[1].button_pressed, effect_modes[1].button_pressed)
	music.save_settings()
	version_changed.emit()
	if effect:
		audition()


func sync_modes():
	music_modes[int(music.orchestral)].button_pressed = true
	effect_modes[int(music.sfx.stereo)].button_pressed = true


func audition():
	music.sfx.audition(clips.get_selected_id())


func _exit_tree():
	if !_save_timer.is_stopped():
		music.save_settings()
