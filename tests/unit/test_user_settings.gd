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

	var changing_volume: UserSettings = UserSettings.load_from(TEST_PATH)
	changing_volume.volume_percent = 25
	changing_volume.save_to(TEST_PATH)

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
