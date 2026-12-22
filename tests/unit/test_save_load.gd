extends GutTest
## Saved games (decisions.md D452): a match saved and loaded plays on exactly
## as it would have had nobody saved.
##
## **The determinism tests** play a seeded match with scripted trades, save it
## to a real file, read the file back into a fresh match built from freshly
## loaded content, then play both copies on with the same trades and compare
## every field of the state and of every year's record, the years before the
## save included. `WireMatch`'s lines name each field and write each float as
## its bits, so a failure says which number moved.
##
## Covered: the base game (with loans), StalkleHeads (with loans, and with
## margin), a save at year 0, a save of a finished match that is then played
## on, and a save of a match already being played on past its end. Each
## player's whispers, shared and personal, are compared year by year as well,
## since they are worked out from the record rather than saved.
##
## `test_the_base_game_needs_its_event_bags` is the check that the comparison
## is not vacuous: drop the one thing a save adds to the snapshot and the
## future does move.
##
## The rest are about the file: names, the list, and refusing what cannot be
## loaded.


const SEED: int = 4242


func before_each() -> void:
	# Each test its own folder inside this run's (test_run_setup.gd), so the
	# list tests see only their own saves.
	SaveGame.folder = SaveGame.FOLDER.get_base_dir().path_join(
		"test_run/%d/saves_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	)


func after_each() -> void:
	if DirAccess.dir_exists_absolute(SaveGame.folder):
		for file_name: String in DirAccess.get_files_at(SaveGame.folder):
			DirAccess.remove_absolute(SaveGame.folder.path_join(file_name))
		DirAccess.remove_absolute(SaveGame.folder)


# ------------------------------------------------------------------ matches

func _base_match(max_years: int = 30) -> MatchAuthority:
	var settings: GameSettings = GameSettings.new()
	settings.rng_seed = SEED
	settings.max_years = max_years
	settings.loans_enabled = true
	var library: ContentLibrary = MatchSetup.load_library(settings.mode)
	var names: Array[String] = ["Player 0", "Player 1", "Player 2"]
	return LocalSession.build_authority(settings, library, names)


## Trades, readies everybody and advances one year, on any mode's authority.
func _play_year(on: MatchAuthority) -> void:
	WireMatch.trade(on)
	for player: PlayerState in on.state.players:
		on.set_ready(player.id, true)
	on.advance_year()
	for player: PlayerState in on.state.players:
		on.set_ready(player.id, false)


func _play(on: MatchAuthority, years: int) -> void:
	for _year: int in years:
		if on.state.is_over:
			return
		_play_year(on)


## Saves `on` to a real file and loads it back against freshly loaded
## content, as LOAD GAME does.
func _saved_and_loaded(on: MatchAuthority, save_name: String = "Test save") -> MatchAuthority:
	var data: Dictionary = SaveGame.record(
		on.state, on.rng_state(), on.draw_record(), &"p0",
		SaveGame.KIND_SINGLE, save_name, 1000,
	)
	assert_eq(SaveGame.write(data), "", "it is written")
	var read_back: Dictionary = SaveGame.read(SaveGame.path_for(save_name))
	var library: ContentLibrary = MatchSetup.load_library(SaveGame.mode_of(read_back))
	var loaded: SaveGame.Loaded = SaveGame.restore(read_back, library)
	assert_eq(loaded.problem, "", "it loads")
	if loaded.state == null:
		return null
	var authority: MatchAuthority = LocalSession.resume_authority(
		loaded.state, library, loaded.rng_state, loaded.draw_record
	)
	assert_not_null(authority, "its pipeline takes the saved bags")
	return authority


## Every field of both matches, the record of every year, and every player's
## whispers. True if they are the same.
func _assert_same_match(kept: GameState, loaded: GameState) -> bool:
	var same: bool = _assert_same(
		WireMatch.state_lines(kept), WireMatch.state_lines(loaded), "state"
	)
	assert_eq(loaded.history.size(), kept.history.size(), "as many years")
	for index: int in mini(kept.history.size(), loaded.history.size()):
		same = _assert_same(
			WireMatch.result_lines(kept.history[index]),
			WireMatch.result_lines(loaded.history[index]),
			"year %d" % (index + 1),
		) and same
	if kept.market != null:
		for player: PlayerState in kept.players:
			same = _assert_same(
				_whisper_lines(kept, player.id), _whisper_lines(loaded, player.id),
				"%s's whispers" % player.id,
			) and same
	return same


func _assert_same(expected: PackedStringArray, actual: PackedStringArray, what: String) -> bool:
	var difference: String = WireMatch.first_difference(expected, actual)
	assert_eq(difference, "", what)
	return difference.is_empty()


func _whisper_lines(state: GameState, player_id: StringName) -> PackedStringArray:
	var lines: PackedStringArray = []
	for round: WhisperRound in NewsSelector.whisper_history(state, player_id):
		for line: WhisperRound.Line in round.lines:
			lines.append("%d %s %s %s %d %s" % [
				round.year, line.id, line.subject, line.source_name, int(line.said), line.text,
			])
	return lines


## Plays `kept` on and a saved-and-loaded copy of it on for `years`, and
## compares them.
func _assert_same_future(kept: MatchAuthority, years: int) -> void:
	var loaded: MatchAuthority = _saved_and_loaded(kept)
	if loaded == null:
		return
	assert_true(_assert_same_match(kept.state, loaded.state), "the same match when loaded")
	_play(kept, years)
	_play(loaded, years)
	assert_true(_assert_same_match(kept.state, loaded.state), "the same match %d years on" % years)


# -------------------------------------------------------------- determinism

func test_a_base_game_plays_on_as_if_never_saved() -> void:
	var kept: MatchAuthority = _base_match()
	_play(kept, 9)
	_assert_same_future(kept, 18)


func test_a_stalkleheads_game_plays_on_as_if_never_saved() -> void:
	var kept: WireMatch = WireMatch.start(SEED, 3, 30)
	kept.play(9)
	_assert_same_future(kept.authority, 18)


func test_a_stalkleheads_game_on_margin_plays_on_as_if_never_saved() -> void:
	var kept: WireMatch = WireMatch.start(SEED, 3, 30, true)
	kept.play(7)
	assert_true(
		kept.state.players.any(_owes_on_margin), "somebody owes on margin when it is saved"
	)
	_assert_same_future(kept.authority, 12)


func _owes_on_margin(player: PlayerState) -> bool:
	return player.margin_owed > 0


func test_a_game_saved_at_year_zero_plays_on_as_if_never_saved() -> void:
	_assert_same_future(_base_match(), 12)
	_assert_same_future(WireMatch.start(SEED, 3, 30).authority, 12)


## Saved on the result screen, then played on (JUST ONE MORE YEAR) by both.
func test_a_finished_game_saved_and_played_on_is_the_same_game() -> void:
	for kept: MatchAuthority in [_base_match(8), WireMatch.start(SEED, 3, 8).authority]:
		_play(kept, 99)
		assert_true(kept.state.is_over, "the match has ended")
		var loaded: MatchAuthority = _saved_and_loaded(kept)
		if loaded == null:
			return
		assert_true(loaded.state.is_over, "and is still over when loaded")
		assert_eq(kept.continue_match(), "")
		assert_eq(loaded.continue_match(), "", "a loaded finished match can be played on")
		_play(kept, 4)
		_play(loaded, 4)
		assert_true(_assert_same_match(kept.state, loaded.state), "the same years past the end")


## Saved after JUST ONE MORE YEAR, part way through the extra years.
func test_a_game_saved_while_played_on_stays_played_on() -> void:
	for kept: MatchAuthority in [_base_match(8), WireMatch.start(SEED, 3, 8).authority]:
		_play(kept, 99)
		assert_eq(kept.continue_match(), "")
		_play(kept, 2)
		var loaded: MatchAuthority = _saved_and_loaded(kept)
		if loaded == null:
			return
		assert_true(loaded.state.continued, "still being played on")
		assert_false(loaded.state.is_over)
		assert_ne(loaded.continue_match(), "", "and not continued a second time")
		_play(kept, 4)
		_play(loaded, 4)
		assert_true(_assert_same_match(kept.state, loaded.state), "the same years past the end")


## The comparison above is worth something only if leaving out what a save
## adds would be caught. Without the event bags, the next event is dealt from
## a freshly shuffled bag and the match moves.
func test_the_base_game_needs_its_event_bags() -> void:
	var kept: MatchAuthority = _base_match()
	_play(kept, 9)
	var data: Dictionary = SaveGame.record(
		kept.state, kept.rng_state(), {}, &"p0", SaveGame.KIND_SINGLE, "No bags", 0
	)
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.BASE)
	var loaded: SaveGame.Loaded = SaveGame.restore(data, library)
	var bagless: MatchAuthority = LocalSession.resume_authority(
		loaded.state, library, loaded.rng_state, loaded.draw_record
	)
	_play(kept, 6)
	_play(bagless, 6)
	assert_ne(
		WireMatch.first_difference(WireMatch.state_lines(kept.state), WireMatch.state_lines(bagless.state)),
		"",
		"a save without the bags would not be the same game",
	)


func test_the_random_stream_continues_rather_than_restarting() -> void:
	var kept: MatchAuthority = _base_match()
	_play(kept, 5)
	var loaded: MatchAuthority = _saved_and_loaded(kept)
	if loaded == null:
		return
	assert_eq(loaded.rng_state(), kept.rng_state())
	assert_ne(loaded.rng_state(), _base_match().rng_state(), "not where a new match starts")


func test_nobody_is_ready_in_a_loaded_game() -> void:
	var kept: MatchAuthority = _base_match()
	_play(kept, 3)
	kept.set_ready(&"p0", true)
	var loaded: MatchAuthority = _saved_and_loaded(kept)
	if loaded == null:
		return
	for player: PlayerState in loaded.state.players:
		assert_false(player.is_ready, "%s waits to ready up again" % player.id)


func test_settings_the_wire_leaves_out_come_back() -> void:
	var kept: MatchAuthority = _base_match()
	kept.state.settings.player_count = 3
	kept.state.settings.bull_weight = 9
	var loaded: MatchAuthority = _saved_and_loaded(kept)
	if loaded == null:
		return
	assert_eq(loaded.state.settings.player_count, 3)
	assert_eq(loaded.state.settings.bull_weight, 9)


# ------------------------------------------------------------------- session

func test_a_loaded_single_player_game_is_played_from_the_saved_seat() -> void:
	var kept: MatchAuthority = _base_match()
	_play(kept, 4)
	var data: Dictionary = SaveGame.record(
		kept.state, kept.rng_state(), kept.draw_record(), &"p1", SaveGame.KIND_SINGLE, "Seat", 0
	)
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.BASE)
	var session: LocalSession = LocalSession.from_save(SaveGame.restore(data, library), library)
	autofree(session)
	assert_eq(session.local_player_id(), &"p1")
	assert_eq(session.state().year, 4)


func test_a_session_saves_what_it_is_playing() -> void:
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.BASE)
	var settings: GameSettings = GameSettings.new()
	settings.rng_seed = SEED
	var session: LocalSession = LocalSession.create(settings, library)
	autofree(session)
	var data: Dictionary = session.save_record("Mine")
	assert_eq(data["kind"], SaveGame.KIND_SINGLE)
	assert_eq(data["name"], "Mine")
	assert_eq(data["local_player"], "p0")
	assert_eq(SaveGame.restore(data, library).problem, "")


# ---------------------------------------------------------------------- file

func test_a_save_of_the_same_name_is_replaced() -> void:
	var kept: MatchAuthority = _base_match()
	assert_false(SaveGame.exists("Friday"))
	_saved_and_loaded(kept, "Friday")
	assert_true(SaveGame.exists("Friday"))
	_play(kept, 2)
	_saved_and_loaded(kept, "Friday")
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE).size(), 1, "one save, not two")
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE)[0].year, 2, "and it is the newer one")


func test_names_are_cleaned_and_kept_inside_the_file() -> void:
	assert_eq(SaveGame.clean_name("  Friday\nnight\t "), "Fridaynight")
	assert_eq(SaveGame.clean_name("x".repeat(80)).length(), SaveGame.MAX_NAME_LENGTH)
	assert_eq(SaveGame.path_for(" Friday "), SaveGame.path_for("Friday"), "the same name")
	assert_ne(SaveGame.path_for("a/b"), SaveGame.path_for("a b"), "names a file system would merge")
	var data: Dictionary = {"name": "  ", "format": SaveGame.FORMAT}
	assert_ne(SaveGame.write(data), "", "a save needs a name")


func test_the_offered_name_says_the_game_and_the_year() -> void:
	var kept: MatchAuthority = _base_match(30)
	_play(kept, 3)
	assert_eq(SaveGame.default_name(kept.state), "%s, year 3 of 30" % GameMode.label(GameMode.Value.BASE))


func test_the_list_is_newest_first_and_says_what_each_save_is() -> void:
	var kept: MatchAuthority = _base_match(30)
	_play(kept, 3)
	for entry: Array in [["Older", 100], ["Newer", 200]]:
		SaveGame.write(SaveGame.record(
			kept.state, kept.rng_state(), kept.draw_record(), &"p0",
			SaveGame.KIND_SINGLE, String(entry[0]), int(entry[1]),
		))
	var listed: Array[SaveGame.Entry] = SaveGame.entries(SaveGame.KIND_SINGLE)
	assert_eq(listed.size(), 2)
	assert_eq(listed[0].name, "Newer")
	assert_eq(listed[1].name, "Older")
	assert_eq(listed[0].year, 3)
	assert_eq(listed[0].max_years, 30)
	assert_eq(listed[0].players, 3)
	assert_true(listed[0].loans_enabled)
	assert_eq(listed[0].mode, GameMode.Value.BASE)
	assert_eq(listed[0].problem, "")


func test_each_list_shows_only_its_own_kind() -> void:
	var kept: MatchAuthority = _base_match()
	SaveGame.write(SaveGame.record(
		kept.state, kept.rng_state(), kept.draw_record(), &"p0", SaveGame.KIND_ONLINE, "Online", 0
	))
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE).size(), 0)
	assert_eq(SaveGame.entries(SaveGame.KIND_ONLINE).size(), 1)


func test_a_file_that_is_not_a_save_is_listed_so_it_can_be_deleted() -> void:
	DirAccess.make_dir_recursive_absolute(SaveGame.folder)
	var path: String = SaveGame.folder.path_join("junk.save")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("not a save")
	file.close()
	var listed: Array[SaveGame.Entry] = SaveGame.entries(SaveGame.KIND_SINGLE)
	assert_eq(listed.size(), 1)
	assert_ne(listed[0].problem, "", "with the reason it cannot be loaded")
	SaveGame.delete(path)
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE).size(), 0, "and deleted")


func test_a_save_in_another_format_is_refused() -> void:
	var kept: MatchAuthority = _base_match()
	var data: Dictionary = SaveGame.record(
		kept.state, kept.rng_state(), kept.draw_record(), &"p0", SaveGame.KIND_SINGLE, "Future", 0
	)
	data["format"] = SaveGame.FORMAT + 1
	assert_ne(SaveGame.entry_of("", data).problem, "", "listed as not loadable")
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.BASE)
	assert_ne(SaveGame.restore(data, library).problem, "", "and refused")


func test_a_save_naming_a_stalk_this_build_does_not_have_is_refused() -> void:
	var kept: MatchAuthority = _base_match()
	var data: Dictionary = SaveGame.record(
		kept.state, kept.rng_state(), kept.draw_record(), &"p0", SaveGame.KIND_SINGLE, "Odd", 0
	)
	(data["state"]["stalks"] as Array)[0]["id"] = "no_such_stalk"
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.BASE)
	assert_ne(SaveGame.restore(data, library).problem, "")


func test_saved_event_bags_naming_an_unknown_event_are_refused() -> void:
	var kept: MatchAuthority = _base_match()
	_play(kept, 2)
	var draws: Dictionary = kept.draw_record()
	var bags: Dictionary = draws["event_bags"]
	bags[bags.keys()[0]] = PackedStringArray(["no_such_event"])
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.BASE)
	var data: Dictionary = SaveGame.record(
		kept.state, kept.rng_state(), draws, &"p0", SaveGame.KIND_SINGLE, "Odd", 0
	)
	var loaded: SaveGame.Loaded = SaveGame.restore(data, library)
	assert_null(LocalSession.from_save(loaded, library))


func test_a_save_whose_seat_is_not_in_the_match_is_refused() -> void:
	var kept: MatchAuthority = _base_match()
	var data: Dictionary = SaveGame.record(
		kept.state, kept.rng_state(), kept.draw_record(), &"p9", SaveGame.KIND_SINGLE, "Odd", 0
	)
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.BASE)
	assert_ne(SaveGame.restore(data, library).problem, "")


func test_a_save_holds_no_objects() -> void:
	var kept: WireMatch = WireMatch.start(SEED, 3, 30)
	kept.play(4)
	var data: Dictionary = SaveGame.record(
		kept.state, kept.authority.rng_state(), kept.authority.draw_record(), &"p0",
		SaveGame.KIND_SINGLE, "Plain", 0,
	)
	assert_false(_holds_an_object(data), "built-in types only, so it reads back with objects refused")


func _holds_an_object(value: Variant) -> bool:
	if value is Object:
		return true
	if value is Dictionary:
		for key: Variant in value:
			if _holds_an_object(key) or _holds_an_object((value as Dictionary)[key]):
				return true
	if value is Array:
		for item: Variant in value:
			if _holds_an_object(item):
				return true
	return false
