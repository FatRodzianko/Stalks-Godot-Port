extends GutTest
## The music's sound, volume, mute and setting (docs/music-player-plan.md
## §3.5, phase M1, decisions.md D288), checked without listening.
##
## Headless runs use Godot's dummy audio driver, which plays nothing, so these
## check what the music player holds and where the bus is set, as
## test_audio_service.gd does for the effects.
##
## `Audio` is the real autoload. `UserSettings` reads the test run's own file
## (D316), and the volume is still put back after every test, as
## test_company_chart_width.gd does, so one test cannot set up the next.


const TEST_PATH: String = "user://test_music_settings.cfg"

## A track that exists in every checkout. The soundtrack's MP3s do not (D287),
## and any stream does for checking what the player holds.
const SOME_TRACK: String = "res://assets/audio/bull2.wav"
const OTHER_TRACK: String = "res://assets/audio/bear1.wav"


var _saved_user: UserSettings
var _was_muted: bool = false


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	_was_muted = Audio.is_music_muted()


func after_each() -> void:
	Audio.stop_music()
	Audio.set_music_muted(_was_muted)
	_saved_user.save_to()
	Audio.set_music_volume_percent(_saved_user.music_volume_percent)
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


# ------------------------------------------------------------ the setting

func test_a_first_run_has_the_music_at_half() -> void:
	var fresh: UserSettings = UserSettings.load_from("user://no_such_music_file.cfg")
	assert_eq(fresh.music_volume_percent, 50)
	assert_eq(UserSettings.DEFAULT_MUSIC_VOLUME, 50)


func test_the_music_volume_survives_a_round_trip() -> void:
	var settings: UserSettings = UserSettings.new()
	settings.music_volume_percent = 35
	settings.save_to(TEST_PATH)
	assert_eq(UserSettings.load_from(TEST_PATH).music_volume_percent, 35)


func test_a_nonsense_music_volume_is_clamped() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UserSettings.SECTION_AUDIO, "music_volume_percent", 900)
	file.save(TEST_PATH)
	assert_eq(UserSettings.load_from(TEST_PATH).music_volume_percent, 100)


func test_setting_the_music_volume_keeps_everything_else() -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.volume_percent = 65
	stored.crt_effect = true
	stored.save_to()
	Audio.set_music_volume_percent(20)
	var after: UserSettings = UserSettings.load_from()
	assert_eq(after.music_volume_percent, 20)
	assert_eq(after.volume_percent, 65, "the effect volume untouched")
	assert_true(after.crt_effect, "nor anything else")


func test_the_effect_volume_does_not_reset_the_music_volume() -> void:
	Audio.set_music_volume_percent(30)
	Audio.set_volume_percent(Audio.volume_percent())
	assert_eq(UserSettings.load_from().music_volume_percent, 30)


# ---------------------------------------------------------------- the bus

func test_the_music_has_its_own_bus() -> void:
	assert_gte(AudioServer.get_bus_index("Music"), 0)
	assert_eq(Audio.music_voice().bus, AudioService.MUSIC_BUS)


func test_the_music_volume_moves_its_own_bus_only() -> void:
	Audio.set_volume_percent(100)
	Audio.set_music_volume_percent(40)
	assert_eq(Audio.music_volume_percent(), 40)
	assert_eq(Audio.volume_percent(), 100)
	Audio.set_volume_percent(_saved_user.volume_percent)


func test_zero_is_silence() -> void:
	Audio.set_music_volume_percent(0)
	var index: int = AudioServer.get_bus_index("Music")
	assert_lte(AudioServer.get_bus_volume_db(index), AudioService.SILENCE_DB)
	assert_eq(Audio.music_volume_percent(), 0)


func test_the_music_volume_is_clamped() -> void:
	Audio.set_music_volume_percent(500)
	assert_eq(Audio.music_volume_percent(), 100)
	Audio.set_music_volume_percent(-3)
	assert_eq(Audio.music_volume_percent(), 0)


# --------------------------------------------------------------- muting

func test_mute_is_the_buss_and_is_not_saved() -> void:
	# The whole file is compared, not one guessed key name: nothing has ever
	# written `music_muted`, so looking for it could not fail, while a mute
	# saved as a zero volume (or anything else) would have passed.
	# docs/test-audit.md FM9.
	Audio.set_music_volume_percent(65)
	var before: String = FileAccess.get_file_as_string(UserSettings.file_path)
	assert_ne(before, "", "the settings file exists to compare against")

	Audio.set_music_muted(true)
	assert_true(Audio.is_music_muted())
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")))
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "effects still sound")
	assert_eq(FileAccess.get_file_as_string(UserSettings.file_path), before,
		"muting should leave the saved settings exactly as they were")


func test_muting_keeps_the_track() -> void:
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PLAYING, 0)
	Audio.set_music_muted(true)
	assert_eq(Audio.music_path(), SOME_TRACK, "still playing, just not heard")


# ---------------------------------------------------------- following

func test_following_a_playing_deck_loads_its_track() -> void:
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PLAYING, 0)
	assert_eq(Audio.music_path(), SOME_TRACK)
	assert_not_null(Audio.music_voice().stream)
	assert_false(Audio.is_music_paused())


func test_following_a_paused_deck_holds_it_paused() -> void:
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PAUSED, 200)
	assert_eq(Audio.music_path(), SOME_TRACK)
	assert_true(Audio.is_music_paused())
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PLAYING, 200)
	assert_false(Audio.is_music_paused(), "and resumes")


func test_following_a_new_track_replaces_the_old_one() -> void:
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PLAYING, 0)
	Audio.follow_music(OTHER_TRACK, MusicDeck.Status.PLAYING, 0)
	assert_eq(Audio.music_path(), OTHER_TRACK)


func test_stopping_lets_go_of_the_track() -> void:
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PLAYING, 0)
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.STOPPED, 0)
	assert_eq(Audio.music_path(), "")
	assert_null(Audio.music_voice().stream)


func test_a_track_that_is_not_here_plays_nothing() -> void:
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PLAYING, 0)
	Audio.follow_music("res://assets/audio/soundtracks/99 Not Here.mp3", MusicDeck.Status.PLAYING, 0)
	assert_eq(Audio.music_path(), "")
	assert_null(Audio.music_voice().stream)


# --------------------------------------------------------- the settings row

func test_the_settings_panel_has_a_music_row_that_moves_the_music() -> void:
	var panel: SettingsPanel = (load("res://src/ui/widgets/settings_panel.tscn") as PackedScene).instantiate()
	add_child_autofree(panel)
	Audio.set_music_volume_percent(25)
	panel.refresh()
	assert_eq(int(panel.music_slider().value), 25, "shows the current volume")
	panel.music_slider().value = 70
	assert_eq(Audio.music_volume_percent(), 70)
	assert_eq(UserSettings.load_from().music_volume_percent, 70, "and saves it")


func test_both_copies_of_the_panel_show_the_same_music_volume() -> void:
	var scene: PackedScene = load("res://src/ui/widgets/settings_panel.tscn") as PackedScene
	var title: SettingsPanel = scene.instantiate()
	var pause: SettingsPanel = scene.instantiate()
	add_child_autofree(title)
	add_child_autofree(pause)
	title.music_slider().value = 15
	assert_eq(int(pause.music_slider().value), 15, "the other copy follows at once")


func test_the_music_row_plays_no_sample() -> void:
	var panel: SettingsPanel = (load("res://src/ui/widgets/settings_panel.tscn") as PackedScene).instantiate()
	add_child_autofree(panel)
	Audio.stop_volume_preview()
	panel.music_slider().value = 45
	assert_null(Audio.preview_voice().stream)
	assert_eq(Audio.music_path(), "")


# ------------------------------------------------- a layout that did not load

## D294, a regression: a build exported from an editor that had re-saved the
## bus layout started with only Master. Every slider did nothing and read
## back 100%, and the music played at full volume. `Audio` now adds what is
## missing.
func test_missing_buses_are_rebuilt_and_the_sliders_work_again() -> void:
	var effects_volume: int = Audio.volume_percent()
	var music_volume: int = Audio.music_volume_percent()
	AudioServer.remove_bus(AudioServer.get_bus_index("Music"))
	AudioServer.remove_bus(AudioServer.get_bus_index("SFX"))
	assert_eq(AudioServer.bus_count, 1, "only Master, as the broken build had")

	Audio._ensure_buses()

	assert_gt(AudioServer.get_bus_index("SFX"), 0)
	assert_gt(AudioServer.get_bus_index("Music"), 0)
	assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index("Music")), &"Master")
	assert_true(Audio.has_music_analyzer(), "the meter's analyzer is back")
	assert_false(Audio.is_music_equalizer_on(), "the equalizer is back, off")
	Audio._apply(30)
	assert_eq(Audio.volume_percent(), 30, "the effects slider moves the mixer")
	Audio._apply_to_bus(Audio.MUSIC_BUS, 40)
	assert_eq(Audio.music_volume_percent(), 40, "and so does the music slider")
	Audio._apply(effects_volume)
	Audio._apply_to_bus(Audio.MUSIC_BUS, music_volume)
	# The rebuilt bus has the equalizer off and flat. Put back what the file
	# says, so the next test starts from the saved state and not this one's.
	Audio._apply_equalizer(_saved_user.music_eq_on, _saved_user.music_eq_gains)


func test_buses_that_loaded_are_left_alone() -> void:
	var count: int = AudioServer.bus_count
	var music_effects: int = AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Music"))
	Audio._ensure_buses()
	assert_eq(AudioServer.bus_count, count)
	assert_eq(AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Music")), music_effects)


func test_a_track_is_played_at_the_gain_it_is_given() -> void:
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PLAYING, 0, -24.0)
	assert_almost_eq(Audio.music_voice().volume_db, -24.0, 0.001)
	Audio.follow_music(SOME_TRACK, MusicDeck.Status.PLAYING, 0)
	assert_almost_eq(Audio.music_voice().volume_db, 0.0, 0.001, "none given, none applied")
	Audio.stop_music()
