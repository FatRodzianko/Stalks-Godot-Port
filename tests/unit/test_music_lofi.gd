extends GutTest
## LO-FI, the MUSIC tab's bitcrusher (decisions.md D296, D297): its steps
## (pure), the crusher itself (pure, given numbers), how `Audio` plays a track
## through it, the saved setting, and the widget. Headless runs hear nothing,
## so what 8 bits at 11 kHz sound like is the manual step.


const LoFiScene: PackedScene = preload("res://src/ui/widgets/music_lofi.tscn")

var _saved: UserSettings


func before_each() -> void:
	_saved = UserSettings.load_from()


func after_each() -> void:
	Audio.stop_music()
	_saved.save_to()
	Audio._apply_lofi(_saved.music_lofi_on, _saved.music_lofi_bits, _saved.music_lofi_rate_khz)


func _widget() -> MusicLoFi:
	var widget: MusicLoFi = LoFiScene.instantiate()
	add_child_autofree(widget)
	return widget


## Two seconds of a quiet stereo sawtooth, made in memory: the music files
## are not in the repository (D287).
func _track() -> AudioStreamWAV:
	var frames: int = 88200
	var data: PackedByteArray = PackedByteArray()
	data.resize(frames * 4)
	for index: int in frames:
		var value: int = (index % 200) * 100 - 10000
		data.encode_s16(index * 4, value)
		data.encode_s16(index * 4 + 2, -value)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = 44100
	wav.data = data
	return wav


func _play(seconds: float) -> AudioStreamWAV:
	var track: AudioStreamWAV = _track()
	Audio._source = track
	Audio._start_music(seconds, false)
	return track


func _ramp(count: int) -> PackedVector2Array:
	var frames: PackedVector2Array = PackedVector2Array()
	for index: int in count:
		frames.append(Vector2(index * 0.01, -index * 0.01))
	return frames


# ------------------------------------------------------------------ the steps

func test_the_settings_run_cleanest_first() -> void:
	assert_eq(LoFiRules.BITS[0], LoFiRules.CLEAN_BITS)
	assert_eq(LoFiRules.RATES_KHZ[0], LoFiRules.CLEAN_RATE_KHZ)
	assert_eq(LoFiRules.BITS, [16, 8, 6, 4])
	assert_eq(LoFiRules.RATES_KHZ, [44, 11, 8, 6])


func test_a_step_moves_one_place_and_stops_at_the_ends() -> void:
	assert_eq(LoFiRules.step(LoFiRules.BITS, 16, 1), 8, "cruder")
	assert_eq(LoFiRules.step(LoFiRules.BITS, 8, -1), 16, "cleaner")
	assert_eq(LoFiRules.step(LoFiRules.BITS, 16, -1), 16, "already clean")
	assert_eq(LoFiRules.step(LoFiRules.BITS, 4, 1), 4, "already crudest")
	assert_eq(LoFiRules.step(LoFiRules.RATES_KHZ, 44, 1), 11)
	assert_eq(LoFiRules.step(LoFiRules.BITS, 7, 1), 8, "an unknown value starts from clean")


func test_only_settings_below_clean_crush() -> void:
	assert_false(LoFiRules.crushes_bits(16))
	assert_true(LoFiRules.crushes_bits(8))
	assert_false(LoFiRules.crushes_rate(44))
	assert_true(LoFiRules.crushes_rate(11))
	assert_false(LoFiRules.crushes(false, 4, 6), "off crushes nothing")
	assert_false(LoFiRules.crushes(true, 16, 44), "on at clean settings crushes nothing")
	assert_true(LoFiRules.crushes(true, 16, 11))


func test_a_bad_value_is_cleaned_to_clean() -> void:
	assert_eq(LoFiRules.clean(LoFiRules.BITS, 8), 8)
	assert_eq(LoFiRules.clean(LoFiRules.BITS, 8.0), 8, "a float from a hand-edited file")
	assert_eq(LoFiRules.clean(LoFiRules.BITS, 9), 16)
	assert_eq(LoFiRules.clean(LoFiRules.BITS, 12), 16, "a step the first LO-FI had")
	assert_eq(LoFiRules.clean(LoFiRules.RATES_KHZ, 22), 44, "a step the first LO-FI had")
	assert_eq(LoFiRules.clean(LoFiRules.RATES_KHZ, "x"), 44)


# ---------------------------------------------------------------- the crusher

func test_clean_settings_change_nothing() -> void:
	var crusher: LoFiCrusher = LoFiCrusher.new()
	crusher.configure(16, 44, 44100.0)
	var frames: PackedVector2Array = _ramp(50)
	assert_eq(crusher.process(frames), frames)


func test_bits_round_to_the_nearest_step() -> void:
	var crusher: LoFiCrusher = LoFiCrusher.new()
	crusher.configure(4, 44, 44100.0)
	var out: PackedVector2Array = crusher.process(PackedVector2Array([Vector2(0.3, -0.3), Vector2(0.06, 0.07)]))
	assert_eq(out[0], Vector2(0.25, -0.25), "4 bits is 8 steps either side: 0.3 rounds to 2/8")
	assert_eq(out[1], Vector2(0.0, 0.125), "0.06 rounds down to silence, 0.07 up to 1/8")


func test_the_rate_holds_each_kept_frame() -> void:
	var crusher: LoFiCrusher = LoFiCrusher.new()
	crusher.configure(16, 11, 44000.0)
	var frames: PackedVector2Array = _ramp(8)
	var out: PackedVector2Array = crusher.process(frames)
	for index: int in 8:
		assert_eq(out[index], frames[index - index % 4], "11 kHz from 44 keeps one frame in four (%d)" % index)


func test_the_hold_carries_across_batches() -> void:
	var whole: LoFiCrusher = LoFiCrusher.new()
	whole.configure(6, 8, 44100.0)
	var split: LoFiCrusher = LoFiCrusher.new()
	split.configure(6, 8, 44100.0)
	var frames: PackedVector2Array = _ramp(100)
	var joined: PackedVector2Array = split.process(frames.slice(0, 37))
	joined.append_array(split.process(frames.slice(37)))
	assert_eq(joined, whole.process(frames), "no seam where one batch ends")


func test_the_frames_passed_in_are_not_changed() -> void:
	var crusher: LoFiCrusher = LoFiCrusher.new()
	crusher.configure(4, 6, 44100.0)
	var frames: PackedVector2Array = _ramp(20)
	var copy: PackedVector2Array = frames.duplicate()
	crusher.process(frames)
	assert_eq(frames, copy)


# ------------------------------------------------------- playing through it

func test_crushing_plays_through_a_generator() -> void:
	Audio._apply_lofi(true, 8, 11)
	var track: AudioStreamWAV = _play(0.5)
	assert_true(Audio.is_music_crushed())
	assert_true(Audio.music_voice().stream is AudioStreamGenerator)
	assert_ne(Audio.music_voice().stream, track)
	assert_almost_eq(Audio.music_position_sec(), 0.5, 0.01, "nothing heard yet, so still at the start")


func test_clean_settings_play_the_file_itself() -> void:
	Audio._apply_lofi(true, 16, 44)
	var track: AudioStreamWAV = _play(0.0)
	assert_false(Audio.is_music_crushed(), "on, but nothing to crush")
	assert_eq(Audio.music_voice().stream, track)


func test_turning_lofi_on_and_off_mid_track_swaps_the_stream() -> void:
	Audio._apply_lofi(false, 8, 11)
	var track: AudioStreamWAV = _play(1.0)
	assert_eq(Audio.music_voice().stream, track)
	Audio._apply_lofi(true, 8, 11)
	assert_true(Audio.is_music_crushed())
	assert_almost_eq(Audio.music_position_sec(), 1.0, 0.05, "picks up where it was")
	Audio._apply_lofi(false, 8, 11)
	assert_false(Audio.is_music_crushed())
	assert_eq(Audio.music_voice().stream, track)


func test_stopping_forgets_the_crushed_track() -> void:
	Audio._apply_lofi(true, 4, 6)
	_play(0.0)
	Audio.stop_music()
	assert_false(Audio.is_music_crushed())
	assert_null(Audio.music_voice().stream)


func test_the_bus_has_no_lofi_effects() -> void:
	var bus: int = AudioServer.get_bus_index("Music")
	for index: int in AudioServer.get_bus_effect_count(bus):
		var effect: AudioEffect = AudioServer.get_bus_effect(bus, index)
		assert_false(effect is AudioEffectDistortion, "the first LO-FI's crusher is gone")
		assert_false(effect is AudioEffectLowPassFilter, "and its filter")


func test_settings_are_applied_and_saved() -> void:
	Audio.set_music_lofi_on(true)
	Audio.set_music_lofi_bits(8)
	Audio.set_music_lofi_rate_khz(11)
	assert_true(Audio.is_music_lofi_on())
	assert_eq(Audio.music_lofi_bits(), 8)
	assert_eq(Audio.music_lofi_rate_khz(), 11)
	var stored: UserSettings = UserSettings.load_from()
	assert_true(stored.music_lofi_on)
	assert_eq(stored.music_lofi_bits, 8)
	assert_eq(stored.music_lofi_rate_khz, 11)


func test_off_keeps_the_settings_for_later() -> void:
	Audio.set_music_lofi_bits(4)
	Audio.set_music_lofi_on(false)
	assert_eq(Audio.music_lofi_bits(), 4)


func test_an_unknown_setting_is_refused_as_clean() -> void:
	Audio.set_music_lofi_bits(7)
	assert_eq(Audio.music_lofi_bits(), 16)


# ---------------------------------------------------------------- the setting

func test_the_setting_round_trips() -> void:
	var path: String = "user://test_music_lofi.cfg"
	var settings: UserSettings = UserSettings.new()
	settings.music_lofi_on = true
	settings.music_lofi_bits = 6
	settings.music_lofi_rate_khz = 11
	settings.save_to(path)
	var back: UserSettings = UserSettings.load_from(path)
	assert_true(back.music_lofi_on)
	assert_eq(back.music_lofi_bits, 6)
	assert_eq(back.music_lofi_rate_khz, 11)
	DirAccess.remove_absolute(path)


func test_a_first_run_is_off_and_clean() -> void:
	var back: UserSettings = UserSettings.load_from("user://no_such_file.cfg")
	assert_false(back.music_lofi_on)
	assert_eq(back.music_lofi_bits, 16)
	assert_eq(back.music_lofi_rate_khz, 44)


func test_a_hand_edited_file_is_cleaned() -> void:
	var path: String = "user://test_music_lofi_bad.cfg"
	var file: ConfigFile = ConfigFile.new()
	file.set_value("audio", "music_lofi_bits", 3)
	file.set_value("audio", "music_lofi_rate_khz", "fast")
	file.save(path)
	var back: UserSettings = UserSettings.load_from(path)
	assert_eq(back.music_lofi_bits, 16)
	assert_eq(back.music_lofi_rate_khz, 44)
	DirAccess.remove_absolute(path)


# ----------------------------------------------------------------- the widget

func test_the_widget_shows_the_setting() -> void:
	Audio._apply_lofi(true, 8, 11)
	var widget: MusicLoFi = _widget()
	assert_true(widget.lofi_button().button_pressed)
	assert_eq(widget.bits_label().text, "8")
	assert_eq(widget.rate_label().text, "11")


func test_crushed_readouts_turn_yellow_only_while_on() -> void:
	Audio._apply_lofi(true, 8, 44)
	var widget: MusicLoFi = _widget()
	assert_eq(widget.bits_label().theme_type_variation, &"ReadoutValueCrushed")
	assert_eq(widget.rate_label().theme_type_variation, &"ReadoutValue", "44 kHz is clean")
	widget.lofi_button().button_pressed = false
	assert_eq(widget.bits_label().theme_type_variation, &"ReadoutValue", "off crushes nothing")
	assert_false(widget.lofi_button().button_pressed)


func test_the_arrows_step_and_save() -> void:
	Audio._apply_lofi(true, 16, 44)
	var widget: MusicLoFi = _widget()
	widget.bits_button(true).pressed.emit()
	assert_eq(Audio.music_lofi_bits(), 8, "one click from clean to 8 bits")
	assert_eq(widget.bits_label().text, "8")
	widget.bits_button(true).pressed.emit()
	assert_eq(Audio.music_lofi_bits(), 6)
	widget.bits_button(false).pressed.emit()
	assert_eq(Audio.music_lofi_bits(), 8)
	widget.rate_button(true).pressed.emit()
	assert_eq(Audio.music_lofi_rate_khz(), 11, "one click from clean to 11 kHz")
	assert_eq(UserSettings.load_from().music_lofi_rate_khz, 11)


func test_an_arrow_at_its_end_is_disabled() -> void:
	Audio._apply_lofi(false, 16, 6)
	var widget: MusicLoFi = _widget()
	assert_true(widget.bits_button(false).disabled, "16 bits is as clean as it gets")
	assert_false(widget.bits_button(true).disabled)
	assert_true(widget.rate_button(true).disabled, "6 kHz is as crude as it gets")


func test_lofi_sits_in_the_music_tab() -> void:
	var tab: MusicTab = (load("res://src/ui/screens/stalkleheads/music_tab.tscn") as PackedScene).instantiate()
	add_child_autofree(tab)
	assert_not_null(tab.lofi())


## 16 bits took two characters and 8 one, so a click shrank the whole middle
## column of the tab and moved the list beside it (decisions.md D457).
func test_no_setting_changes_the_size_or_place_of_anything_on_the_tab() -> void:
	Audio.set_music_lofi_on(false)
	Audio.set_music_lofi_bits(LoFiRules.CLEAN_BITS)
	Audio.set_music_lofi_rate_khz(LoFiRules.CLEAN_RATE_KHZ)
	var tab: MusicTab = (load("res://src/ui/screens/stalkleheads/music_tab.tscn") as PackedScene).instantiate()
	# The game's Theme, whose font the widths are for.
	tab.theme = load("res://assets/themes/stalks_theme.tres") as Theme
	add_child_autofree(tab)
	tab.size = Vector2(460, 240)
	await wait_physics_frames(2)
	var by_default: Dictionary[String, Rect2] = _places(tab)
	assert_gt(by_default[str(tab.get_path_to(tab.lofi()))].size.x, 0.0, "laid out")
	for on: bool in [false, true]:
		for bits: int in LoFiRules.BITS:
			for rate: int in LoFiRules.RATES_KHZ:
				Audio.set_music_lofi_on(on)
				Audio.set_music_lofi_bits(bits)
				Audio.set_music_lofi_rate_khz(rate)
				await wait_physics_frames(2)
				var places: Dictionary[String, Rect2] = _places(tab)
				var moved: PackedStringArray = []
				for path: String in by_default:
					if places[path] != by_default[path]:
						moved.append("%s %s, was %s" % [path, places[path], by_default[path]])
				assert_eq("; ".join(moved), "", "on %s, %d bit, %d kHz" % [on, bits, rate])


## Where every control on `tab` is and how big, by its path.
func _places(tab: MusicTab) -> Dictionary[String, Rect2]:
	var places: Dictionary[String, Rect2] = {}
	for node: Node in tab.find_children("*", "Control", true, false):
		places[str(tab.get_path_to(node))] = (node as Control).get_global_rect()
	return places
