class_name SaveGame
extends RefCounted
## A match written to disk, and read back: SAVE GAME on the escape menu, LOAD
## GAME on the title screen. See docs/decisions.md D452 and
## docs/architecture.md, "Saved games".
##
## **A save is what a host migration already carries, written down.** A client
## that takes a match over rebuilds it from the snapshot (`StateSync.encode_state`,
## with how far the random stream has run), and a rejoining player gets the
## year-by-year record (`StateSync.encode_history`). Those two, plus the one
## thing a base-game match keeps outside its `GameState` - which events are
## left in this cycle's bags (`YearPipeline.draw_record`) - are the whole
## match. Loading puts all three back, and the years that follow are the years
## that would have followed had nobody saved. `test_save_load.gd` proves it.
##
## **A snapshot, not a replay.** Replaying from the seed would need every
## trade every player made, in order, which nothing records; and any rule
## change would break every save. The snapshot already exists and is already
## tested to rebuild a match exactly.
##
## **Built-in types only, read back with object decoding off.** Godot's own
## binary encoding (`store_var` / `get_var` with objects refused), for the same
## reason the wire refuses objects (D41): a file can be edited, and decoding
## an object from it would run whatever script it names. Not JSON, because a
## JSON number is a double and the random stream's position is a 64-bit
## integer that would come back wrong.
##
## **No tamper check.** A single player who edits their own save cheats only
## themself, and a host is already trusted with every number in the match. A
## broken or edited file is refused with a reason, never trusted blindly: every
## field is read through the same hand-written decoders as the wire.
##
## Pure apart from the files it reads and writes: no nodes, no signals.


## Bumped whenever the layout of a save changes. A save with another number is
## listed but cannot be loaded, because nothing here knows how to read it.
const FORMAT: int = 1

## Where saves go unless a test has pointed `folder` somewhere else.
const FOLDER: String = "user://saves"

const EXTENSION: String = "save"

## The first bytes of every save. Checked before anything is decoded, so a file
## that is not a save is turned away without Godot trying to read it.
const MAGIC: String = "STALKS-SAVE"

## Long enough for "Friday night, year 14" and a bit; short enough for a row.
const MAX_NAME_LENGTH: int = 40

## A save of a game played alone, through `LocalSession`.
const KIND_SINGLE: String = "single"

## A save of an online game, made by its host. Phase 2 of the plan; nothing
## writes one yet.
const KIND_ONLINE: String = "online"

## The settings a save carries beyond what the wire sends (`StateSync.encode_settings`).
## The wire leaves these out because a client never needs them; a loaded match
## does, or it would run on the class defaults instead of what it was started
## with. All are integers or floats.
const EXTRA_SETTINGS: Array[String] = [
	"player_count", "bot_count", "bull_weight", "bear_weight", "contrarian_chance_percent",
	"soften_major_above_years", "soften_major_bear", "soften_major_bull",
	"soften_minor_above_years", "soften_minor_bear", "soften_minor_bull",
]

## The test run points this at a folder of its own, as it does
## `LastMatch.file_path` (decisions.md D316), so a suite run never touches the
## player's saves.
static var folder: String = FOLDER


## One save as the load list shows it. Read from the file's own record, so the
## list needs no library and no match.
class Entry:
	extends RefCounted

	var path: String = ""
	var name: String = ""
	## Seconds since 1970, UTC, when it was written.
	var saved_at: int = 0
	var kind: String = ""
	var mode: GameMode.Value = GameMode.Value.BASE
	var year: int = 0
	var max_years: int = 0
	var continued: bool = false
	var players: int = 0
	var loans_enabled: bool = false
	var margin_enabled: bool = false
	## Why this save cannot be loaded, or empty if it can.
	var problem: String = ""


## A match read back from a save, ready for a session to run. `problem` is set
## and `state` is null when it could not be.
class Loaded:
	extends RefCounted

	var state: GameState = null
	var rng_state: int = 0
	var draw_record: Dictionary = {}
	var local_player_id: StringName = &""
	var kind: String = ""
	var name: String = ""
	var problem: String = ""


# ------------------------------------------------------------------- writing

## Everything a save holds, as one dictionary of built-in types.
##
## `rng_state` and `draw_record` come from the match's authority
## (`MatchAuthority.rng_state`, `.draw_record`); `local_player_id` is whose
## seat the saving player was in.
static func record(
	state: GameState,
	rng_state: int,
	draw_record: Dictionary,
	local_player_id: StringName,
	kind: String,
	save_name: String,
	saved_at: int,
) -> Dictionary:
	var extra: Dictionary = {}
	if state.settings != null:
		for property: String in EXTRA_SETTINGS:
			extra[property] = state.settings.get(property)
	return {
		"format": FORMAT,
		# For a person reading a bug report, not for any rule: whether a save
		# loads is decided by `format` and by the content it names.
		"game_version": String(ProjectSettings.get_setting("application/config/version", "")),
		"kind": kind,
		"name": save_name,
		"saved_at": saved_at,
		"local_player": String(local_player_id),
		"state": StateSync.encode_state(state, rng_state),
		"history": StateSync.encode_history(state),
		"settings_extra": extra,
		"draws": draw_record,
	}


## Writes a record to the file its name maps to, replacing any save of the
## same name. Returns a reason if it could not, or an empty string.
##
## **Written beside, then moved into place**, so a failure part way through
## leaves the old save as it was rather than half overwritten.
static func write(data: Dictionary) -> String:
	var save_name: String = clean_name(String(data.get("name", "")))
	if save_name.is_empty():
		return "Give the save a name."
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = path_for(save_name)
	var temporary: String = path + ".part"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return "The game could not be saved (%s)." % error_string(FileAccess.get_open_error())
	file.store_buffer(MAGIC.to_ascii_buffer())
	file.store_var(data, false)
	var written: Error = file.get_error()
	file.close()
	if written != OK:
		DirAccess.remove_absolute(temporary)
		return "The game could not be saved (%s)." % error_string(written)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var moved: Error = DirAccess.rename_absolute(temporary, path)
	if moved != OK:
		return "The game could not be saved (%s)." % error_string(moved)
	return ""


## A name as a save will keep it: trimmed, line breaks and tabs taken out,
## and cut to `MAX_NAME_LENGTH`. Empty means there is no name.
static func clean_name(text: String) -> String:
	var cleaned: String = ""
	for character: String in text:
		if character.unicode_at(0) < 32:
			continue
		cleaned += character
	return cleaned.strip_edges().left(MAX_NAME_LENGTH).strip_edges()


## What the name field offers before the player types anything: the game and
## how far it has got. Plain description, for the owner to reword.
static func default_name(state: GameState) -> String:
	if state == null or state.settings == null:
		return ""
	return clean_name("%s, year %d of %d" % [
		GameMode.label(state.settings.mode), state.year, state.settings.max_years,
	])


## The file a save of this name is written to.
##
## **The name is hashed, not used as the file name.** Any text a player can
## type has to be a save name, and not every one of those is a file name on
## every system. The name itself is kept inside the file, which is where the
## list reads it from. Two saves have the same file exactly when they have the
## same name, which is what "a save with the same name is replaced" means.
static func path_for(save_name: String) -> String:
	return folder.path_join("%s.%s" % [clean_name(save_name).md5_text(), EXTENSION])


## Whether saving under this name would replace a save already there.
static func exists(save_name: String) -> bool:
	return FileAccess.file_exists(path_for(save_name))


static func delete(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


# ------------------------------------------------------------------- reading

## The record in a save file, or an empty dictionary if there is no file or it
## is not a save. Objects are refused (`get_var(false)`), whatever the file
## says.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var magic: PackedByteArray = MAGIC.to_ascii_buffer()
	if file.get_length() <= magic.size() or file.get_buffer(magic.size()) != magic:
		file.close()
		return {}
	var value: Variant = file.get_var(false)
	file.close()
	if value is Dictionary:
		return value
	return {}


## Every save of `kind`, newest first. A file that cannot be read is listed
## under every kind, with its problem, so that it can at least be deleted.
static func entries(kind: String) -> Array[Entry]:
	var found: Array[Entry] = []
	if not DirAccess.dir_exists_absolute(folder):
		return found
	for file_name: String in DirAccess.get_files_at(folder):
		if file_name.get_extension() != EXTENSION:
			continue
		var path: String = folder.path_join(file_name)
		var entry: Entry = entry_of(path, read(path))
		if entry.kind == kind or (not entry.problem.is_empty() and entry.kind.is_empty()):
			found.append(entry)
	found.sort_custom(_newest_first)
	return found


## What the list shows for one save.
static func entry_of(path: String, data: Dictionary) -> Entry:
	var entry: Entry = Entry.new()
	entry.path = path
	entry.name = path.get_file()
	if data.is_empty():
		entry.problem = "This file could not be read."
		return entry
	entry.name = clean_name(String(data.get("name", ""))) if data.get("name") is String else entry.name
	entry.saved_at = int(data.get("saved_at", 0)) if data.get("saved_at") is int else 0
	entry.kind = String(data.get("kind", "")) if data.get("kind") is String else ""
	var format: Variant = data.get("format")
	if not format is int or int(format) != FORMAT:
		entry.problem = "This save was made by a version of the game that saves differently."
		return entry
	var state_data: Dictionary = data.get("state", {}) if data.get("state") is Dictionary else {}
	var settings: Dictionary = state_data.get("settings", {}) if state_data.get("settings") is Dictionary else {}
	var players: Array = state_data.get("players", []) if state_data.get("players") is Array else []
	entry.mode = mode_of(data)
	entry.year = int(state_data.get("year", 0)) if state_data.get("year") is int else 0
	entry.max_years = int(settings.get("max_years", 0)) if settings.get("max_years") is int else 0
	entry.continued = state_data.get("continued", false) == true
	entry.players = players.size()
	entry.loans_enabled = settings.get("loans_enabled", false) == true
	entry.margin_enabled = settings.get("margin_enabled", false) == true
	return entry


## Which game a save is of, so the caller can load the right content before
## calling `restore`. The base game for anything it cannot read.
static func mode_of(data: Dictionary) -> GameMode.Value:
	var state_data: Variant = data.get("state", {})
	if not state_data is Dictionary:
		return GameMode.Value.BASE
	var settings: Variant = (state_data as Dictionary).get("settings", {})
	if not settings is Dictionary or not (settings as Dictionary).get("mode") is int:
		return GameMode.Value.BASE
	return GameMode.from_int(int((settings as Dictionary)["mode"]))


## Rebuilds the match a record holds, against `library` - the content for
## `mode_of(data)`, as `MatchSetup.load_library` builds it.
##
## **The same decoders a joining client uses** (`StateSync.apply_state`, then
## `apply_history`, which replays a StalkleHeads record from year 0), so a save
## refuses exactly what the wire refuses: a stalk this build does not have, or
## StalkleHeads content that is not this build's.
##
## Nobody is ready in the loaded match, whatever they were when it was saved:
## the year waits for everybody to ready up again.
static func restore(data: Dictionary, library: ContentLibrary) -> Loaded:
	var loaded: Loaded = Loaded.new()
	var entry: Entry = entry_of("", data)
	if not entry.problem.is_empty():
		loaded.problem = entry.problem
		return loaded
	if not data.get("state") is Dictionary or not data.get("history") is Array:
		loaded.problem = "This save is damaged."
		return loaded
	var state_data: Dictionary = data["state"]

	var state: GameState = GameState.new(null)
	var problem: String = StateSync.apply_state(state, state_data, library)
	if problem.is_empty():
		_apply_extra_settings(state.settings, data.get("settings_extra", {}))
		problem = StateSync.apply_history(state, data["history"], library)
	if not problem.is_empty():
		loaded.problem = problem
		return loaded

	var local_id: StringName = StringName(String(data.get("local_player", "")))
	if state.player_by_id(local_id) == null:
		loaded.problem = "This save is damaged."
		return loaded
	state.clear_ready_flags()

	loaded.state = state
	loaded.rng_state = StateSync.rng_state_of(state_data)
	loaded.draw_record = data.get("draws", {}) if data.get("draws") is Dictionary else {}
	loaded.local_player_id = local_id
	loaded.kind = entry.kind
	loaded.name = entry.name
	return loaded


static func _apply_extra_settings(settings: GameSettings, extra: Variant) -> void:
	if settings == null or not extra is Dictionary:
		return
	var values: Dictionary = extra
	for property: String in EXTRA_SETTINGS:
		var value: Variant = values.get(property)
		var current: Variant = settings.get(property)
		if current is int and value is int:
			settings.set(property, value)
		elif current is float and (value is float or value is int):
			settings.set(property, float(value))


static func _newest_first(a: Entry, b: Entry) -> bool:
	if a.saved_at != b.saved_at:
		return a.saved_at > b.saved_at
	return a.name < b.name
