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
## 1. Points `UserSettings.file_path`, `LastMatch.file_path` and
##    `SaveGame.folder` (the player's saved games, D452) at a `test_run`
##    folder. Every `load_from()`, `save_to()`, `remember()` and `forget()`
##    called without a path then uses the test files, in the game code and in
##    the tests alike.
## 2. Gives this run a folder of its own, named for its process id, and
##    deletes the folders of old runs. Two suites can run at once, one per git
##    worktree, and when they shared one settings file a test in one run read
##    a setting the other had just written (seen during the test audit's batch
##    2). No run depends on the one before it.
##
##    "Old" is by age, not by asking whether the process is still running:
##    on Windows, `OS.is_process_running` answers false for any process this
##    one did not start, so the first version deleted the files of runs still
##    going in other worktrees, and their settings tests failed now and then
##    (decisions.md D325).
## 3. Puts the `Audio` autoload back at the default settings. Autoloads start
##    before this script runs, so `Audio` began from the player's real file.
##
## `test_user_settings.gd` checks that this has happened
## (`test_the_suite_does_not_use_the_players_own_files`), so a run started some
## other way fails loudly instead of quietly writing over the player's files.


## Where test runs keep their own copies, one folder per run inside it.
const FOLDER: String = "user://test_run"

## A file each run writes when it starts, holding nothing; its modified time
## says when the run began.
const STARTED: String = "started"

## How long after it last wrote anything a run's folder is kept. A full run
## takes under ten minutes, so a folder untouched for a day is from a run that
## has finished.
const KEEP_SECONDS: int = 24 * 60 * 60


func run() -> void:
	_remove_finished_runs()
	var mine: String = FOLDER.path_join(str(OS.get_process_id()))
	DirAccess.make_dir_recursive_absolute(mine)
	FileAccess.open(mine.path_join(STARTED), FileAccess.WRITE).close()
	UserSettings.file_path = mine.path_join("settings.cfg")
	LastMatch.file_path = mine.path_join("last_match.cfg")
	SaveGame.folder = mine.path_join("saves")

	# A process id can be used again, so this run's folder may hold an old
	# run's files.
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


## Deletes the folders of runs that have written nothing for `KEEP_SECONDS`.
## A run still going in another worktree has written recently and keeps its
## folder.
func _remove_finished_runs() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	var now: int = int(Time.get_unix_time_from_system())
	for name: String in DirAccess.get_directories_at(FOLDER):
		var run_folder: String = FOLDER.path_join(name)
		if now - _last_written(run_folder) > KEEP_SECONDS:
			_remove_tree(run_folder)
	# The single shared file the first version of this script used.
	for file_name: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file_name))


## The newest modified time of any file under `folder`, or 0 if it holds none.
func _last_written(folder: String) -> int:
	var newest: int = 0
	for file_name: String in DirAccess.get_files_at(folder):
		newest = maxi(newest, FileAccess.get_modified_time(folder.path_join(file_name)))
	for name: String in DirAccess.get_directories_at(folder):
		newest = maxi(newest, _last_written(folder.path_join(name)))
	return newest


func _remove_tree(folder: String) -> void:
	for name: String in DirAccess.get_directories_at(folder):
		_remove_tree(folder.path_join(name))
	for file_name: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file_name))
	DirAccess.remove_absolute(folder)
