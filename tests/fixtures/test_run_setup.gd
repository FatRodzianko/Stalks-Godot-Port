extends GutHookScript
## Runs once, before the first test, because `.gutconfig.json` names it as GUT's
## `pre_run_script`. It moves the suite off the player's own files.
##
## **Why this exists.** The game and its tests share one `user://` folder: on
## Windows, `%APPDATA%\Godot\app_userdata\Stalks Stalks Stalks\`. Until
## 2026-12-03, a suite run on the machine the game is played on rewrote the
## player's `settings.cfg` (volume, resolution and the rest) and wrote or deleted
## their `last_match.cfg`, the record REJOIN GAME uses. Tests that had to set a
## setting saved and restored it by hand, and some of them did not. See
## docs/test-audit.md (FM2, FM5) and docs/decisions.md D316.
##
## **What it does:**
## 1. Points `UserSettings.file_path` and `LastMatch.file_path` at a `test_run`
##    folder. Every `load_from()`, `save_to()`, `remember()` and `forget()`
##    called without a path then uses the test files, in the game code and in
##    the tests alike.
## 2. Deletes whatever an earlier run left there, so no run depends on the one
##    before it.
## 3. Puts the `Audio` autoload back at the default settings. Autoloads start
##    before this script runs, so `Audio` began from the player's real file.
##
## `test_user_settings.gd` checks that this has happened
## (`test_the_suite_does_not_use_the_players_own_files`), so a run started some
## other way fails loudly instead of quietly writing over the player's files.


## Where the test run keeps its own copies.
const FOLDER: String = "user://test_run"


func run() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	UserSettings.file_path = FOLDER.path_join("settings.cfg")
	LastMatch.file_path = FOLDER.path_join("last_match.cfg")

	LastMatch.forget()
	if FileAccess.file_exists(UserSettings.file_path):
		DirAccess.remove_absolute(UserSettings.file_path)

	var defaults: UserSettings = UserSettings.new()
	Audio.set_volume_percent(defaults.volume_percent)
	Audio.set_music_volume_percent(defaults.music_volume_percent)
	Audio.set_music_equalizer_on(defaults.music_eq_on)
	Audio.set_music_equalizer_gains(defaults.music_eq_gains)
	Audio.set_music_lofi_on(defaults.music_lofi_on)
	Audio.set_music_lofi_bits(defaults.music_lofi_bits)
	Audio.set_music_lofi_rate_khz(defaults.music_lofi_rate_khz)
