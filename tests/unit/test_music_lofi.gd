extends GutTest
## LO-FI, the MUSIC tab's bitcrusher (decisions.md D296): its rules (pure),
## the two effects on the Music bus, the saved setting, and the widget.
## Headless runs hear nothing, so what 8 bits sound like is the manual step.


const LoFiScene: PackedScene = preload("res://src/ui/widgets/music_lofi.tscn")

var _saved: UserSettings


func before_each() -> void:
	_saved = UserSettings.load_from()


func after_each() -> void:
	_saved.save_to()
	Audio._apply_lofi(_saved.music_lofi_on, _saved.music_lofi_bits, _saved.music_lofi_rate_khz)


func _widget() -> MusicLoFi:
	var widget: MusicLoFi = LoFiScene.instantiate()
	add_child_autofree(widget)
	return widget


func _effect_at(effect_class: StringName) -> int:
	return Audio._music_effect_index(effect_class)


func _enabled(effect_class: StringName) -> bool:
	return AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("Music"), _effect_at(effect_class))


func _crusher() -> AudioEffectDistortion:
	return AudioServer.get_bus_effect(AudioServer.get_bus_index("Music"), _effect_at(&"AudioEffectDistortion")) as AudioEffectDistortion


func _filter() -> AudioEffectLowPassFilter:
	return AudioServer.get_bus_effect(AudioServer.get_bus_index("Music"), _effect_at(&"AudioEffectLowPassFilter")) as AudioEffectLowPassFilter


# ------------------------------------------------------------------ the rules

func test_the_settings_run_cleanest_first() -> void:
	assert_eq(LoFiRules.BITS[0], LoFiRules.CLEAN_BITS)
	assert_eq(LoFiRules.RATES_KHZ[0], LoFiRules.CLEAN_RATE_KHZ)
	assert_eq(LoFiRules.BITS, [16, 12, 8, 6, 4])
	assert_eq(LoFiRules.RATES_KHZ, [44, 22, 11, 8])


func test_a_step_moves_one_place_and_stops_at_the_ends() -> void:
	assert_eq(LoFiRules.step(LoFiRules.BITS, 16, 1), 12, "cruder")
	assert_eq(LoFiRules.step(LoFiRules.BITS, 12, -1), 16, "cleaner")
	assert_eq(LoFiRules.step(LoFiRules.BITS, 16, -1), 16, "already clean")
	assert_eq(LoFiRules.step(LoFiRules.BITS, 4, 1), 4, "already crudest")
	assert_eq(LoFiRules.step(LoFiRules.RATES_KHZ, 22, 1), 11)
	assert_eq(LoFiRules.step(LoFiRules.BITS, 7, 1), 12, "an unknown value starts from clean")


## Godot's LoFi mode rounds to 2^(2 + (1 - drive) * 14) steps per unit; a
## signed n-bit sample has 2^(n - 1).
func test_the_drive_gives_the_number_of_bits() -> void:
	for bits: int in LoFiRules.BITS:
		var drive: float = LoFiRules.drive_for_bits(bits)
		assert_between(drive, 0.0, 1.0)
		assert_almost_eq(2.0 + (1.0 - drive) * 14.0, float(bits - 1), 0.0001, "%d bits" % bits)


func test_the_cutoff_is_half_the_rate() -> void:
	assert_almost_eq(LoFiRules.cutoff_hz(22), 11000.0, 0.01)
	assert_almost_eq(LoFiRules.cutoff_hz(8), 4000.0, 0.01)


func test_only_settings_below_clean_crush() -> void:
	assert_false(LoFiRules.crushes_bits(16))
	assert_true(LoFiRules.crushes_bits(12))
	assert_false(LoFiRules.crushes_rate(44))
	assert_true(LoFiRules.crushes_rate(22))


func test_a_bad_value_is_cleaned_to_clean() -> void:
	assert_eq(LoFiRules.clean(LoFiRules.BITS, 8), 8)
	assert_eq(LoFiRules.clean(LoFiRules.BITS, 8.0), 8, "a float from a hand-edited file")
	assert_eq(LoFiRules.clean(LoFiRules.BITS, 9), 16)
	assert_eq(LoFiRules.clean(LoFiRules.RATES_KHZ, "x"), 44)


# ---------------------------------------------------------------- the effects

func test_the_crusher_sits_after_the_equalizer_and_before_the_meter() -> void:
	var eq_at: int = _effect_at(&"AudioEffectEQ10")
	var crusher_at: int = _effect_at(&"AudioEffectDistortion")
	var filter_at: int = _effect_at(&"AudioEffectLowPassFilter")
	var meter_at: int = _effect_at(&"AudioEffectSpectrumAnalyzer")
	assert_gt(crusher_at, eq_at)
	assert_gt(filter_at, crusher_at)
	assert_gt(meter_at, filter_at, "so the meter shows the music as crushed")


func test_off_leaves_both_effects_off() -> void:
	Audio._apply_lofi(false, 8, 11)
	assert_false(_enabled(&"AudioEffectDistortion"))
	assert_false(_enabled(&"AudioEffectLowPassFilter"))


func test_on_turns_on_only_what_changes_the_sound() -> void:
	Audio._apply_lofi(true, 16, 44)
	assert_false(_enabled(&"AudioEffectDistortion"), "16 bits is clean")
	assert_false(_enabled(&"AudioEffectLowPassFilter"), "44 kHz is clean")
	Audio._apply_lofi(true, 8, 44)
	assert_true(_enabled(&"AudioEffectDistortion"))
	assert_false(_enabled(&"AudioEffectLowPassFilter"))
	Audio._apply_lofi(true, 16, 11)
	assert_false(_enabled(&"AudioEffectDistortion"))
	assert_true(_enabled(&"AudioEffectLowPassFilter"))


func test_the_effects_are_set_from_the_rules() -> void:
	Audio._apply_lofi(true, 6, 8)
	assert_eq(_crusher().mode, AudioEffectDistortion.MODE_LOFI)
	assert_almost_eq(_crusher().drive, LoFiRules.drive_for_bits(6), 0.0001)
	assert_almost_eq(_crusher().pre_gain, LoFiRules.MAKEUP_DB, 0.001, "crushed at the mastered level")
	assert_almost_eq(_crusher().post_gain, -LoFiRules.MAKEUP_DB, 0.001, "and put back after")
	assert_almost_eq(_crusher().keep_hf_hz, 20500.0, 0.5, "every pitch goes through the crusher")
	assert_almost_eq(_filter().cutoff_hz, 4000.0, 0.5)


func test_settings_are_applied_and_saved() -> void:
	Audio.set_music_lofi_on(true)
	Audio.set_music_lofi_bits(8)
	Audio.set_music_lofi_rate_khz(22)
	assert_true(Audio.is_music_lofi_on())
	assert_eq(Audio.music_lofi_bits(), 8)
	assert_eq(Audio.music_lofi_rate_khz(), 22)
	var stored: UserSettings = UserSettings.load_from()
	assert_true(stored.music_lofi_on)
	assert_eq(stored.music_lofi_bits, 8)
	assert_eq(stored.music_lofi_rate_khz, 22)


func test_off_keeps_the_settings_for_later() -> void:
	Audio.set_music_lofi_bits(4)
	Audio.set_music_lofi_on(false)
	assert_eq(Audio.music_lofi_bits(), 4)
	assert_false(_enabled(&"AudioEffectDistortion"))


func test_an_unknown_setting_is_refused_as_clean() -> void:
	Audio.set_music_lofi_bits(7)
	assert_eq(Audio.music_lofi_bits(), 16)


func test_missing_effects_are_rebuilt_in_order() -> void:
	var bus: int = AudioServer.get_bus_index("Music")
	AudioServer.remove_bus_effect(bus, _effect_at(&"AudioEffectLowPassFilter"))
	AudioServer.remove_bus_effect(bus, _effect_at(&"AudioEffectDistortion"))
	Audio._ensure_buses()
	assert_gt(_effect_at(&"AudioEffectDistortion"), _effect_at(&"AudioEffectEQ10"))
	assert_gt(_effect_at(&"AudioEffectLowPassFilter"), _effect_at(&"AudioEffectDistortion"))
	assert_gt(_effect_at(&"AudioEffectSpectrumAnalyzer"), _effect_at(&"AudioEffectLowPassFilter"))
	assert_false(_enabled(&"AudioEffectDistortion"), "rebuilt off")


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
	widget.bits_button(true).pressed.emit()
	assert_eq(Audio.music_lofi_bits(), 8)
	assert_eq(widget.bits_label().text, "8")
	widget.bits_button(false).pressed.emit()
	assert_eq(Audio.music_lofi_bits(), 12)
	widget.rate_button(true).pressed.emit()
	assert_eq(Audio.music_lofi_rate_khz(), 22)
	assert_eq(UserSettings.load_from().music_lofi_rate_khz, 22)


func test_an_arrow_at_its_end_is_disabled() -> void:
	Audio._apply_lofi(false, 16, 8)
	var widget: MusicLoFi = _widget()
	assert_true(widget.bits_button(false).disabled, "16 bits is as clean as it gets")
	assert_false(widget.bits_button(true).disabled)
	assert_true(widget.rate_button(true).disabled, "8 kHz is as crude as it gets")


func test_lofi_sits_in_the_music_tab() -> void:
	var tab: MusicTab = (load("res://src/ui/screens/stalkleheads/music_tab.tscn") as PackedScene).instantiate()
	add_child_autofree(tab)
	assert_not_null(tab.lofi())
