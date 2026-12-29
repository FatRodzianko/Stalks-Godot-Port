class_name LocalSession
extends GameSession
## A complete game played in this process, with no peer and no Steam.
##
## The original could only run through a Steam lobby, so it could not be played
## or tested without Steam running. Offline play is a genuine new feature and the
## simplest place for the UI to be built against — see docs/decisions.md D14.
##
## This holds no rules of its own. It owns a MatchAuthority and does one job:
## turn the authority's yes-or-no answers into the signals the UI listens for.
## HostSession wraps the very same authority and additionally broadcasts, which is
## why offline and hosted play cannot diverge. See docs/decisions.md D43.


var _authority: MatchAuthority
var _local_player_id: StringName = &"p0"


## Builds a ready-to-play match from authored content. `library` must hold
## what `settings.mode` needs: see `MatchSetup.load_library`.
##
## `settings.rng_seed` of 0 means "pick one and record it", so that a match is
## always reproducible afterwards even when the player did not choose a seed.
static func create(
	settings: GameSettings,
	library: ContentLibrary,
	player_names: Array[String] = ["You"],
) -> LocalSession:
	var session: LocalSession = LocalSession.new()
	session.name = "LocalSession"
	session._library = library
	session._authority = build_authority(settings, library, player_names)
	add_bots(session._authority.state, settings.bot_count)
	BotPlayer.play_year(session._authority)

	# The match opens at **Year 0**: every price at its starting value, trading
	# closed, waiting for players to ready up. That is the original's opening
	# state and what docs/game-rules.md §4 describes, so the session starts there
	# rather than skipping ahead.
	return session


## A match read back from a save, carried on where it was saved
## (`SaveGame.restore`, decisions.md D452). `library` is the content the save
## was restored against.
##
## **Built the way a host taking a match over builds one** (`HostSession.take_over`):
## the saved state, a fresh pipeline for its mode, and a generator seeded from
## the match's seed and then moved to where the saved one had got to. The
## pipeline is never opened (`open_match`): the match is already open, and
## opening it again would draw next year's earnings a second time. What the
## base game's pipeline kept between years - its event bags - is put back.
##
## Returns null if the save's event bags name events this content does not
## have; `SaveGame.restore` has already refused anything else.
static func from_save(loaded: SaveGame.Loaded, library: ContentLibrary) -> LocalSession:
	var authority: MatchAuthority = resume_authority(
		loaded.state, library, loaded.rng_state, loaded.draw_record
	)
	if authority == null:
		return null
	var session: LocalSession = LocalSession.new()
	session.name = "LocalSession"
	session._library = library
	session._authority = authority
	session._local_player_id = loaded.local_player_id
	# They had traded this year before it was saved (D462).
	BotPlayer.ready_up(authority)
	return session


## The authority for a saved match. Shared with the host's load in phase 2.
## Null if the pipeline refuses `draw_record`.
static func resume_authority(
	state: GameState,
	library: ContentLibrary,
	rng_state: int,
	draw_record: Dictionary,
) -> MatchAuthority:
	var pipeline: YearPipeline = MatchSetup.new_pipeline(state.settings, library)
	if not pipeline.restore_draw_record(draw_record).is_empty():
		return null
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = state.settings.rng_seed
	var authority: MatchAuthority = MatchAuthority.new(state, pipeline, rng)
	authority.adopt_rng_state(rng_state)
	return authority


## A solo game can always be saved (D452).
func can_save() -> bool:
	return true


## This match as a save record (`SaveGame.record`), named `save_name`.
func save_record(save_name: String) -> Dictionary:
	return SaveGame.record(
		_authority.state,
		_authority.rng_state(),
		_authority.draw_record(),
		_local_player_id,
		SaveGame.KIND_SINGLE,
		save_name,
		int(Time.get_unix_time_from_system()),
	)


## Assembles the authoritative half of a match. Shared with HostSession, which
## needs exactly this and then a transport on top.
static func build_authority(
	settings: GameSettings,
	library: ContentLibrary,
	player_names: Array[String],
) -> MatchAuthority:
	if settings.rng_seed == 0:
		settings.rng_seed = abs(int(Time.get_unix_time_from_system() * 1000.0)) | 1

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = settings.rng_seed

	# The board, the year and the mode's own settings all come from
	# `MatchSetup`, the one place the game mode is read (decisions.md D171).
	MatchSetup.apply_mode_rules(settings)
	var state: GameState = MatchSetup.new_game_state(settings, library)
	for index: int in player_names.size():
		state.players.append(PlayerState.new(
			StringName("p%d" % index),
			player_names[index],
			settings.starting_cash,
		))

	var pipeline: YearPipeline = MatchSetup.new_pipeline(settings, library)
	pipeline.open_match(state, rng)
	return MatchAuthority.new(state, pipeline, rng)


## Seats `count` bots after the players already there, up to the ten a match
## can hold. Named "Bot 1", "Bot 2" and so on (docs/decisions.md D462).
static func add_bots(state: GameState, count: int) -> void:
	var room: int = HostSession.MAX_PLAYERS - state.players.size()
	for _number: int in mini(count, room):
		add_bot(state)


## Seats one bot in the lowest free seat. The caller checks there is room.
static func add_bot(state: GameState) -> PlayerState:
	var bot: PlayerState = PlayerState.new(
		StringName("p%d" % HostSession.first_free_seat_number(state.players)),
		next_bot_name(state),
		state.settings.starting_cash,
	)
	bot.is_bot = true
	state.players.append(bot)
	return bot


## "Bot 1", or the lowest number nobody but `besides` is using.
static func next_bot_name(state: GameState, besides: StringName = &"") -> String:
	var taken: PackedStringArray = []
	for player: PlayerState in state.players:
		if player.id != besides:
			taken.append(player.display_name)
	var number: int = 1
	while taken.has("Bot %d" % number):
		number += 1
	return "Bot %d" % number


func state() -> GameState:
	return _authority.state if _authority != null else null


func local_player_id() -> StringName:
	return _local_player_id


## The seed this match is running on. Worth surfacing somewhere in the UI: it is
## what makes a match reproducible, and a player reporting a bug can quote it.
func seed_value() -> int:
	return _authority.seed_value() if _authority != null else 0


# ------------------------------------------------------------------ the requests

func request_buy(player_id: StringName, stalk_id: StringName, shares: int, allow_borrow: bool = false) -> void:
	_settle(player_id, _authority.buy(player_id, stalk_id, shares, allow_borrow))


func request_sell(player_id: StringName, stalk_id: StringName, shares: int) -> void:
	_settle(player_id, _authority.sell(player_id, stalk_id, shares))


func request_loan(player_id: StringName, amount: int) -> void:
	_settle(player_id, _authority.take_loan(player_id, amount))


func pay_loan(player_id: StringName, amount: int) -> void:
	_settle(player_id, _authority.pay_loan(player_id, amount))


func request_margin_borrow(player_id: StringName, amount: int) -> void:
	_settle(player_id, _authority.borrow_on_margin(player_id, amount))


func request_margin_repay(player_id: StringName, amount: int) -> void:
	_settle(player_id, _authority.repay_margin(player_id, amount))


## Marks a player ready. Once every player is ready the year advances.
func set_ready(player_id: StringName, is_ready: bool) -> void:
	var reason: String = _authority.set_ready(player_id, is_ready)
	if not reason.is_empty():
		action_rejected.emit(player_id, reason)
		return

	ready_state_changed.emit(player_id, is_ready)
	if _authority.state.all_players_ready():
		_advance()


## Asks for a yeehaw. In a solo game this always refuses: there is nobody to ask,
## and nobody who could answer.
##
## A local game with several players on one machine (hot-seat) is not something
## the original supported, but the rule is written in terms of player count rather
## than peer count, so it would work either way.
func request_yeehaw(player_id: StringName) -> void:
	var reason: String = _authority.request_yeehaw(player_id)
	if not reason.is_empty():
		action_rejected.emit(player_id, reason)
		return
	yeehaw_requested.emit(player_id)
	player_changed.emit(player_id)


func give_yeehaw(giver_id: StringName) -> void:
	var receiver_id: StringName = _authority.receiver_of_yeehaw()
	var reason: String = _authority.give_yeehaw(giver_id)
	if not reason.is_empty():
		action_rejected.emit(giver_id, reason)
		return
	yeehaw_given.emit(giver_id, receiver_id, _pick_yeehaw_clip())


## A finished solo match can be played on past its end (D308). True as well
## once it is being played on, so the result screen opened from the pause menu
## still offers the way back to the board.
func can_continue_match() -> bool:
	var game: GameState = state()
	return game != null and (game.is_over or game.continued)


## Plays the finished match on. The UI swaps back to the board itself: nothing
## about a year has happened yet, so there is no year to signal. In a match
## already being played on there is nothing to do.
func continue_match() -> void:
	if state().continued:
		return
	var reason: String = _authority.continue_match()
	if not reason.is_empty():
		action_rejected.emit(_local_player_id, reason)
		return
	BotPlayer.play_year(_authority)
	match_continued.emit()


# -------------------------------------------------------------------- internals

## One shape for every request that either changes a player or is refused.
func _settle(player_id: StringName, reason: String) -> void:
	if reason.is_empty():
		player_changed.emit(player_id)
	else:
		action_rejected.emit(player_id, reason)


func _advance() -> void:
	var result: YearResult = _authority.advance_year()
	# Before anybody is told, so the board is first drawn with the bots done.
	BotPlayer.play_year(_authority)
	year_resolved.emit(result)
	if result.is_final_year:
		game_over.emit(result.winners)
