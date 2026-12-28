extends GutTest
## Preferences kept between runs.
##
## Only things a player sets once and expects to stay set live here. An
## earlier version also remembered the Create Game fields; that was removed,
## and `test_the_title_screen_remembers_nothing` is what stops it coming back
## by accident. See docs/decisions.md D71.


## A real file, in a real writable directory, under a name no shipped build
## uses. Reading and writing is the whole subject, so a stub would test
## nothing.
const TEST_PATH: String = "user://test_settings.cfg"


func after_each() -> void:
	# Only if it is there: several tests never create one.
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_nothing_saved_yet_means_the_default_volume() -> void:
	# The first run. Not a failure, and not logged as one. Asserted against
	# the constant rather than a number, so changing the default is one edit.
	var fresh: UserSettings = UserSettings.load_from("user://no_such_file.cfg")
	assert_eq(fresh.volume_percent, UserSettings.DEFAULT_VOLUME)


func test_a_volume_survives_a_round_trip() -> void:
	var settings: UserSettings = UserSettings.new()
	settings.volume_percent = 40
	settings.save_to(TEST_PATH)

	assert_eq(UserSettings.load_from(TEST_PATH).volume_percent, 40)


func test_silence_is_remembered_as_silence() -> void:
	# Zero is the value a default-shaped store gets wrong: read back as the
	# default, so muting never sticks.
	var settings: UserSettings = UserSettings.new()
	settings.volume_percent = 0
	settings.save_to(TEST_PATH)

	assert_eq(UserSettings.load_from(TEST_PATH).volume_percent, 0)


func test_a_nonsense_volume_is_clamped_rather_than_obeyed() -> void:
	# A hand-edited file should not be able to make the game deafening. 100
	# here is the ceiling, not the default - those are different numbers now.
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UserSettings.SECTION_AUDIO, "volume_percent", 9000)
	file.save(TEST_PATH)

	assert_eq(UserSettings.load_from(TEST_PATH).volume_percent, 100)


func test_a_corrupt_file_reads_as_a_first_run() -> void:
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("this is not a config file {{{")
	file.close()

	assert_eq(
		UserSettings.load_from(TEST_PATH).volume_percent,
		UserSettings.DEFAULT_VOLUME,
		"defaults, not a crash",
	)


# ------------------------------------------------- a value of the wrong type
#
# D352, from the code audit of 2026-12-05. The file is meant to be corrected by
# hand, and a value of the wrong type stopped `load_from` with a script error:
# Godot has no bool made from a String, nor an int from an Array. It returned
# nothing, and the game failed at every start until the file was deleted.

func test_a_quoted_false_reads_as_false() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UserSettings.SECTION_DISPLAY, "fullscreen", "false")
	file.set_value(UserSettings.SECTION_DISPLAY, "crt_effect", "TRUE")
	file.set_value(UserSettings.SECTION_AUDIO, "volume_percent", "50")
	file.save(TEST_PATH)

	var read: UserSettings = UserSettings.load_from(TEST_PATH)
	assert_not_null(read, "the file loads")
	assert_false(read.fullscreen)
	assert_true(read.crt_effect)
	assert_eq(read.volume_percent, 50)


func test_a_value_of_the_wrong_type_costs_only_that_setting() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UserSettings.SECTION_AUDIO, "volume_percent", [1, 2])
	file.set_value(UserSettings.SECTION_AUDIO, "music_volume_percent", 30)
	file.set_value(UserSettings.SECTION_DISPLAY, "fullscreen", "maybe")
	file.set_value(UserSettings.SECTION_DISPLAY, "resolution_width", {})
	file.set_value(UserSettings.SECTION_DISPLAY, "resolution_height", 1080)
	file.save(TEST_PATH)

	var read: UserSettings = UserSettings.load_from(TEST_PATH)
	assert_not_null(read, "the file loads")
	assert_eq(read.volume_percent, UserSettings.DEFAULT_VOLUME, "an Array is not a volume")
	assert_eq(read.music_volume_percent, 30, "and the setting beside it is kept")
	assert_eq(read.fullscreen, UserSettings.DEFAULT_FULLSCREEN, "nor is a word a switch")
	assert_eq(read.resolution, Vector2i(0, 1080), "nor a Dictionary a width")


func test_a_rejoin_record_of_the_wrong_type_is_no_record() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(LastMatch.SECTION, "lobby_id", [1])
	file.set_value(LastMatch.SECTION, "game_name", 42)
	file.save(TEST_PATH)

	var read: LastMatch = LastMatch.load_from(TEST_PATH)
	assert_not_null(read, "the file loads")
	assert_false(read.exists())
	assert_eq(read.game_name, "")


func test_the_checked_reads_take_what_a_person_would_type() -> void:
	assert_eq(ConfigValues.as_int(" 12 ", 0), 12)
	assert_eq(ConfigValues.as_int(7.9, 0), 7, "cut toward zero, as int() does")
	assert_eq(ConfigValues.as_int("twelve", 3), 3)
	assert_eq(ConfigValues.as_int(null, 3), 3)
	assert_true(ConfigValues.as_bool(1, false))
	assert_false(ConfigValues.as_bool(" False ", true))
	assert_true(ConfigValues.as_bool([], true), "not a bool: the fallback")
	assert_eq(ConfigValues.as_string(&"name", ""), "name")
	assert_eq(ConfigValues.as_string(5, "none"), "none")


func test_saving_twice_replaces_rather_than_accumulates() -> void:
	var first: UserSettings = UserSettings.new()
	first.volume_percent = 10
	first.save_to(TEST_PATH)

	var second: UserSettings = UserSettings.new()
	second.volume_percent = 90
	second.save_to(TEST_PATH)

	assert_eq(UserSettings.load_from(TEST_PATH).volume_percent, 90)


func test_a_first_run_asks_for_the_monitors_own_size_in_fullscreen() -> void:
	# What every other game does. A player who launches into a small window in
	# the corner of a large screen assumes something is broken.
	var fresh: UserSettings = UserSettings.load_from("user://no_such_file.cfg")

	assert_eq(fresh.resolution, UserSettings.USE_NATIVE)
	assert_true(fresh.fullscreen)


func test_a_resolution_survives_a_round_trip() -> void:
	var settings: UserSettings = UserSettings.new()
	settings.resolution = Vector2i(1280, 720)
	settings.fullscreen = false
	settings.save_to(TEST_PATH)

	var read_back: UserSettings = UserSettings.load_from(TEST_PATH)
	assert_eq(read_back.resolution, Vector2i(1280, 720))
	assert_false(read_back.fullscreen)


func test_a_negative_size_in_a_hand_edited_file_reads_as_native() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UserSettings.SECTION_DISPLAY, "resolution_width", -900)
	file.set_value(UserSettings.SECTION_DISPLAY, "resolution_height", -5)
	file.save(TEST_PATH)

	assert_eq(UserSettings.load_from(TEST_PATH).resolution, UserSettings.USE_NATIVE)


func test_the_crt_effect_is_off_until_somebody_asks_for_it() -> void:
	# A player who has never heard of it sees the game as drawn. D94.
	var fresh: UserSettings = UserSettings.load_from("user://no_such_file.cfg")
	assert_false(fresh.crt_effect)


func test_the_crt_effect_survives_a_round_trip() -> void:
	var settings: UserSettings = UserSettings.new()
	settings.crt_effect = true
	settings.save_to(TEST_PATH)

	assert_true(UserSettings.load_from(TEST_PATH).crt_effect)


func test_colorblind_mode_is_off_until_somebody_asks_for_it() -> void:
	# The game keeps its own colors otherwise (D456).
	var fresh: UserSettings = UserSettings.load_from("user://no_such_file.cfg")
	assert_false(fresh.colorblind_mode)


func test_colorblind_mode_survives_a_round_trip() -> void:
	var settings: UserSettings = UserSettings.new()
	settings.colorblind_mode = true
	settings.save_to(TEST_PATH)

	assert_true(UserSettings.load_from(TEST_PATH).colorblind_mode)


func test_jiggle_physics_is_off_until_somebody_asks_for_it() -> void:
	# A gag, not a default (D433).
	var fresh: UserSettings = UserSettings.load_from("user://no_such_file.cfg")
	assert_false(fresh.jiggle_physics)
	assert_eq(fresh.jiggle_amount, UserSettings.DEFAULT_JIGGLE_AMOUNT)


func test_jiggle_physics_and_its_strength_survive_a_round_trip() -> void:
	var settings: UserSettings = UserSettings.new()
	settings.jiggle_physics = true
	settings.jiggle_amount = 85
	settings.save_to(TEST_PATH)

	var read_back: UserSettings = UserSettings.load_from(TEST_PATH)
	assert_true(read_back.jiggle_physics)
	assert_eq(read_back.jiggle_amount, 85)


func test_a_nonsense_jiggle_strength_is_clamped() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UserSettings.SECTION_DISPLAY, "jiggle_amount", 9000)
	file.save(TEST_PATH)

	assert_eq(UserSettings.load_from(TEST_PATH).jiggle_amount, 100)


## Changing the volume must not quietly reset the display.
##
## It did. `Audio.set_volume_percent` built a fresh `UserSettings`, set the
## volume on it and saved, which wrote the *defaults* for every other key in
## the file. Before there was anything else in the file that was harmless;
## the moment resolution arrived it meant every touch of the slider threw the
## player back to fullscreen at their monitor's size.
func test_saving_one_setting_leaves_the_others_alone() -> void:
	var settings: UserSettings = UserSettings.new()
	settings.resolution = Vector2i(1280, 720)
	settings.fullscreen = false
	settings.volume_percent = 100
	settings.crt_effect = true
	settings.save_to(TEST_PATH)

	# `Audio` saves to the settings file, so that is this one while it does.
	var volume_before: int = Audio.volume_percent()
	var path_before: String = UserSettings.file_path
	UserSettings.file_path = TEST_PATH
	Audio.set_volume_percent(25)
	UserSettings.file_path = path_before
	Audio.set_volume_percent(volume_before)

	var read_back: UserSettings = UserSettings.load_from(TEST_PATH)
	assert_eq(read_back.volume_percent, 25, "the thing that changed")
	assert_eq(read_back.resolution, Vector2i(1280, 720), "and nothing else")
	assert_false(read_back.fullscreen)
	assert_true(read_back.crt_effect)


## The title screen does not read or write this file, and should not start.
##
## Match settings are chosen fresh each time from documented defaults. A
## remembered year limit would mean the controls stopped showing what the
## game's defaults actually are, with nothing on screen to say so — which is
## why the seed was excluded even when the rest were being kept, and then why
## the rest went too.
func test_the_title_screen_remembers_nothing() -> void:
	var menu: MainMenu = preload(
		"res://src/ui/screens/main_menu/main_menu.tscn"
	).instantiate()
	add_child_autofree(menu)

	(menu.get_node("%YearsSpin") as SpinBox).value = 33
	(menu.get_node("%SeedField") as LineEdit).text = "4242"
	(menu.get_node("%StartButton") as Button).pressed.emit()

	var next_time: MainMenu = preload(
		"res://src/ui/screens/main_menu/main_menu.tscn"
	).instantiate()
	add_child_autofree(next_time)

	assert_eq(next_time.chosen_settings().max_years, 10, "the documented default")
	assert_eq((next_time.get_node("%SeedField") as LineEdit).text, "")


## The suite must never read or write the player's own files (D316). The game
## and its tests share one `user://` folder, and before this a test run rewrote
## the player's settings and REJOIN GAME record. `tests/fixtures/test_run_setup.gd`
## moves both before the first test; this fails if a run skipped it, for
## instance one started without `.gutconfig.json`.
func test_the_suite_does_not_use_the_players_own_files() -> void:
	assert_ne(UserSettings.file_path, UserSettings.PATH, "settings must go to the test run's file")
	assert_ne(LastMatch.file_path, LastMatch.PATH, "and so must the rejoin record")


## With no path, both files go to `file_path` rather than to `PATH`.
func test_a_save_with_no_path_goes_to_file_path() -> void:
	var settings: UserSettings = UserSettings.load_from()
	var before: int = settings.volume_percent
	settings.volume_percent = 13
	settings.save_to()
	assert_eq(UserSettings.load_from(UserSettings.file_path).volume_percent, 13)
	settings.volume_percent = before
	settings.save_to()

	LastMatch.remember(77, "Probe")
	assert_eq(LastMatch.load_from(LastMatch.file_path).lobby_id, 77)
	LastMatch.forget()
	assert_false(LastMatch.load_from().exists(), "and forgotten from the same place")
