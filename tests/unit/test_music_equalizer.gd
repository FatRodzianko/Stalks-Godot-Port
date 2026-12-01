extends GutTest
## The MUSIC tab's equalizer (docs/music-player-plan.md §3.9, decisions.md
## D293): the curve's rules (pure), the effect on the Music bus, the saved
## setting, and the widget. Headless runs hear nothing, so whether turning the
## bass up is audible is the manual step.


const EqualizerScene: PackedScene = preload("res://src/ui/widgets/music_equalizer.tscn")

var _saved: UserSettings


func before_each() -> void:
	_saved = UserSettings.load_from()


func after_each() -> void:
	_saved.save_to()
	Audio.set_music_equalizer_gains(_saved.music_eq_gains)
	Audio.set_music_equalizer_on(_saved.music_eq_on)


func _equalizer() -> MusicEqualizer:
	var widget: MusicEqualizer = EqualizerScene.instantiate()
	widget.size = Vector2(116, 70)
	add_child_autofree(widget)
	return widget


func _press(target: Control, at: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	target.gui_input.emit(event)


func _move(target: Control, at: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	target.gui_input.emit(event)


# ------------------------------------------------------------------ the curve

func test_cleaning_makes_ten_whole_gains_in_range() -> void:
	assert_eq(EqualizerCurve.clean([30, -30, 2.6, "x"]), [12, -12, 3, 0, 0, 0, 0, 0, 0, 0])
	assert_eq(EqualizerCurve.clean([1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]).size(), 10, "extra dropped")


func test_every_preset_is_ten_gains_in_range_and_flat_is_first() -> void:
	assert_eq(EqualizerCurve.PRESET_NAMES.size(), EqualizerCurve.PRESET_GAINS.size())
	assert_eq(EqualizerCurve.preset(0), EqualizerCurve.flat())
	for index: int in EqualizerCurve.PRESET_GAINS.size():
		var raw: Array = EqualizerCurve.PRESET_GAINS[index]
		assert_eq(raw.size(), EqualizerCurve.BANDS, EqualizerCurve.PRESET_NAMES[index])
		assert_eq(EqualizerCurve.clean(raw), EqualizerCurve.preset(index), "already in range")


func test_an_unknown_preset_is_flat() -> void:
	assert_eq(EqualizerCurve.preset(99), EqualizerCurve.flat())
	assert_eq(EqualizerCurve.preset(-1), EqualizerCurve.flat())


func test_gains_are_recognized_as_their_preset() -> void:
	assert_eq(EqualizerCurve.preset_matching(EqualizerCurve.preset(1)), 1)
	var own: Array[int] = EqualizerCurve.flat()
	own[4] = 7
	assert_eq(EqualizerCurve.preset_matching(own), -1, "the player's own")


func test_the_top_is_plus_twelve_and_the_bottom_minus_twelve() -> void:
	assert_eq(EqualizerCurve.gain_at(0.0, 60.0), 12)
	assert_eq(EqualizerCurve.gain_at(60.0, 60.0), -12)
	assert_eq(EqualizerCurve.gain_at(30.0, 60.0), 0)
	assert_eq(EqualizerCurve.gain_at(-5.0, 60.0), 12, "above is the top")
	assert_eq(EqualizerCurve.gain_at(10.0, 0.0), 0, "no height, no gain")


func test_where_a_gain_sits_is_the_inverse() -> void:
	for gain: int in range(-12, 13):
		assert_eq(EqualizerCurve.gain_at(EqualizerCurve.y_of(gain, 48.0), 48.0), gain)


func test_the_centers_read_as_people_write_them() -> void:
	assert_eq(EqualizerCurve.center_text(0), "31 Hz")
	assert_eq(EqualizerCurve.center_text(5), "1 kHz")
	assert_eq(EqualizerCurve.center_text(9), "16 kHz")


# ------------------------------------------------------- the effect and saving

func test_the_music_bus_has_the_equalizer_before_the_meter() -> void:
	var bus: int = AudioServer.get_bus_index("Music")
	var eq_at: int = -1
	var meter_at: int = -1
	for index: int in AudioServer.get_bus_effect_count(bus):
		var effect: AudioEffect = AudioServer.get_bus_effect(bus, index)
		if effect is AudioEffectEQ10:
			eq_at = index
		elif effect is AudioEffectSpectrumAnalyzer:
			meter_at = index
	assert_gt(eq_at, -1)
	assert_lt(eq_at, meter_at, "so the meter shows the music as equalized")


func test_on_enables_the_effect_and_is_saved() -> void:
	Audio.set_music_equalizer_on(true)
	assert_true(Audio.is_music_equalizer_on())
	assert_true(UserSettings.load_from().music_eq_on)
	Audio.set_music_equalizer_on(false)
	assert_false(Audio.is_music_equalizer_on())
	assert_false(UserSettings.load_from().music_eq_on)


func test_gains_reach_the_effect_and_are_saved() -> void:
	Audio.set_music_equalizer_gains(EqualizerCurve.preset(1))
	assert_eq(Audio.music_equalizer_gains(), EqualizerCurve.preset(1))
	assert_eq(UserSettings.load_from().music_eq_gains, EqualizerCurve.preset(1))


func test_off_keeps_the_gains_for_later() -> void:
	Audio.set_music_equalizer_gains(EqualizerCurve.preset(2))
	Audio.set_music_equalizer_on(false)
	assert_eq(Audio.music_equalizer_gains(), EqualizerCurve.preset(2))


func test_an_unsaved_change_is_heard_but_not_kept() -> void:
	Audio.set_music_equalizer_gains(EqualizerCurve.flat())
	Audio.set_music_equalizer_gains(EqualizerCurve.preset(3), false)
	assert_eq(Audio.music_equalizer_gains(), EqualizerCurve.preset(3))
	assert_eq(UserSettings.load_from().music_eq_gains, EqualizerCurve.flat())


func test_the_setting_round_trips_and_leaves_the_others_alone() -> void:
	var path: String = "user://test_music_equalizer.cfg"
	var settings: UserSettings = UserSettings.new()
	settings.music_volume_percent = 35
	settings.music_eq_on = true
	settings.music_eq_gains = EqualizerCurve.preset(4)
	settings.save_to(path)
	var back: UserSettings = UserSettings.load_from(path)
	assert_true(back.music_eq_on)
	assert_eq(back.music_eq_gains, EqualizerCurve.preset(4))
	assert_eq(back.music_volume_percent, 35)
	DirAccess.remove_absolute(path)


func test_a_first_run_is_off_and_flat() -> void:
	var back: UserSettings = UserSettings.load_from("user://no_such_file.cfg")
	assert_false(back.music_eq_on)
	assert_eq(back.music_eq_gains, EqualizerCurve.flat())


func test_a_hand_edited_file_is_cleaned() -> void:
	var path: String = "user://test_music_equalizer_bad.cfg"
	var file: ConfigFile = ConfigFile.new()
	file.set_value("audio", "music_eq_gains", [99, -99, 3])
	file.save(path)
	assert_eq(UserSettings.load_from(path).music_eq_gains, [12, -12, 3, 0, 0, 0, 0, 0, 0, 0])
	DirAccess.remove_absolute(path)


# ----------------------------------------------------------------- the widget

func test_the_widget_shows_the_setting() -> void:
	Audio.set_music_equalizer_on(true)
	Audio.set_music_equalizer_gains(EqualizerCurve.preset(1))
	var widget: MusicEqualizer = _equalizer()
	assert_true(widget.on_button().button_pressed)
	assert_eq(widget.preset_list().selected, 1)
	assert_eq(widget.preset_list().item_count, EqualizerCurve.PRESET_NAMES.size())


func test_on_from_the_widget() -> void:
	Audio.set_music_equalizer_on(false)
	var widget: MusicEqualizer = _equalizer()
	widget.on_button().button_pressed = true
	assert_true(Audio.is_music_equalizer_on())


func test_a_preset_from_the_widget() -> void:
	var widget: MusicEqualizer = _equalizer()
	widget.preset_list().item_selected.emit(2)
	assert_eq(Audio.music_equalizer_gains(), EqualizerCurve.preset(2))


func test_flat_is_the_reset() -> void:
	Audio.set_music_equalizer_gains(EqualizerCurve.preset(3))
	var widget: MusicEqualizer = _equalizer()
	widget.preset_list().item_selected.emit(0)
	assert_eq(Audio.music_equalizer_gains(), EqualizerCurve.flat())


func test_a_band_set_by_dragging_is_saved_on_release() -> void:
	Audio.set_music_equalizer_gains(EqualizerCurve.flat())
	var widget: MusicEqualizer = _equalizer()
	await wait_process_frames(2)
	var bands: Control = widget.bands()
	var column: float = bands.size.x / EqualizerCurve.BANDS
	_press(bands, Vector2(column * 0.5, 0.0), true)
	assert_eq(Audio.music_equalizer_gains()[0], 12, "the top of the first band")
	_move(bands, Vector2(column * 1.5, bands.size.y))
	assert_eq(Audio.music_equalizer_gains()[1], -12, "swept on to the second")
	assert_eq(UserSettings.load_from().music_eq_gains, EqualizerCurve.flat(), "not saved mid-drag")
	_press(bands, Vector2(column * 1.5, bands.size.y), false)
	var saved: Array[int] = UserSettings.load_from().music_eq_gains
	assert_eq(saved[0], 12)
	assert_eq(saved[1], -12, "saved when let go")
	assert_eq(widget.preset_list().selected, -1, "no preset matches")


func test_moving_without_a_press_changes_nothing() -> void:
	Audio.set_music_equalizer_gains(EqualizerCurve.flat())
	var widget: MusicEqualizer = _equalizer()
	await wait_process_frames(2)
	_move(widget.bands(), Vector2(3.0, 0.0))
	assert_eq(Audio.music_equalizer_gains(), EqualizerCurve.flat())
	assert_string_contains(widget.bands().tooltip_text, "31 Hz")


func test_the_equalizer_sits_in_the_music_tab() -> void:
	var tab: MusicTab = (load("res://src/ui/screens/stalkleheads/music_tab.tscn") as PackedScene).instantiate()
	add_child_autofree(tab)
	assert_not_null(tab.equalizer())
	assert_eq(tab.equalizer().get_parent(), tab.equalizer_slot())
