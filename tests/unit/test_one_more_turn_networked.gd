extends GutTest
## Playing a networked match on past its end: the host decides, nobody votes,
## and the ordinary year gate decides who is waited on.
##
## **Driven over a real socket**, like `test_rematch.gd`, because the feature is
## a conversation: the host plays on and tells everybody, a client asks, a
## client drops. A host tested alone would prove only that it set its own
## flags. The match is played out year by year rather than flagged as over,
## because playing on starts from the real end - `final_result`, the ready
## flags the last year cleared, the draws a StalkleHeads year left behind.
##
## See docs/decisions.md D332 and docs/one-more-turn-plan.md §5.


const YEARS: int = 2

var _harness: NetHarness
var _library: ContentLibrary


func before_each() -> void:
	_library = FixedContent.base()
	assert_true(_library.is_valid(), "content must load before networking can be tested")


func after_each() -> void:
	if _harness != null:
		_harness.queue_free()
		_harness = null


## A two-player match played to its real end, both peers connected.
func _played_out(mode: GameMode.Value = GameMode.Value.BASE) -> bool:
	_harness = NetHarness.new()
	add_child(_harness)
	var settings: GameSettings = StalksFixture.make_settings(YEARS)
	settings.mode = mode
	# The mode's own library: a StalkleHeads board has companies the base game
	# does not ship, and the host deals from whichever library it is given.
	_library = FixedContent.for_mode(mode)
	var problem: String = _harness.start(settings, _library, "Host", "Guest")
	assert_eq(problem, "", "harness should start")
	if not problem.is_empty():
		return false
	if not await _harness.await_join(self):
		assert_true(false, "the client should have joined")
		return false
	await _harness.begin_match(self)

	for _year: int in YEARS + 1:
		if _harness.host.state().is_over:
			break
		await _both_finish()
	assert_true(_harness.host.state().is_over, "the match should have reached its end")
	assert_true(_harness.client.state().is_over, "and the client should know")
	return _harness.host.state().is_over


## Both players press Finish, and the year resolves.
func _both_finish() -> void:
	_harness.client.set_ready(_harness.client.local_player_id(), true)
	await _harness.settle(self)
	_harness.host.set_ready(_harness.host.local_player_id(), true)
	await _harness.settle(self, 10)


func _played_on(mode: GameMode.Value = GameMode.Value.BASE) -> bool:
	if not await _played_out(mode):
		return false
	_harness.host.continue_match()
	await _harness.settle(self, 10)
	return _harness.host.state().continued


## Every number a board shows, from one machine's copy, so two copies can be
## compared in one assertion that names what differs.
func _picture(state: GameState) -> Dictionary:
	var prices: Array[int] = []
	for stalk: StalkState in state.stalks:
		prices.append(stalk.price)
	var players: Array[String] = []
	for player: PlayerState in state.players:
		players.append("%s cash=%d worth=%d" % [player.id, player.cash, player.net_worth])
	return {
		"year": state.year,
		"is_over": state.is_over,
		"continued": state.continued,
		"prices": prices,
		"players": players,
		"history": state.history.size(),
	}


# ------------------------------------------------------------- the host decides

func test_only_the_host_can_play_on_before_it_has() -> void:
	if not await _played_out():
		return

	assert_true(_harness.host.can_continue_match(), "the host may play a finished match on")
	assert_false(
		_harness.client.can_continue_match(),
		"a client has nothing to press until the host has played on",
	)
	assert_false(_harness.client.play_on_is_offered(), "and has not been told anything")


func test_playing_on_reaches_the_client_without_moving_it() -> void:
	if not await _played_out():
		return
	watch_signals(_harness.client)

	_harness.host.continue_match()
	await _harness.settle(self, 10)

	assert_true(_harness.host.state().continued, "the host's match is played on")
	assert_false(_harness.host.state().is_over, "and is not over any more")
	assert_signal_emitted(_harness.client, "match_continued", "the client should be told")
	assert_true(_harness.client.state().continued, "the client's copy is played on too")
	assert_false(_harness.client.state().is_over, "and not over")
	assert_eq(
		_harness.client.state().year, _harness.host.state().year,
		"both copies are at the same year",
	)
	assert_true(_harness.client.play_on_is_offered(), "the result screen has news to show")
	assert_true(_harness.client.can_continue_match(), "and Play On to offer")


func test_continued_years_play_out_identically_on_both_machines() -> void:
	if not await _played_on():
		return
	watch_signals(_harness.host)
	watch_signals(_harness.client)

	for _year: int in 5:
		await _both_finish()

	assert_eq(_harness.host.state().year, YEARS + 6, "five years past the end")
	assert_eq(
		_picture(_harness.client.state()), _picture(_harness.host.state()),
		"the client's copy should match the host's exactly",
	)
	assert_signal_not_emitted(_harness.host, "game_over", "the match does not end again")
	assert_signal_not_emitted(_harness.client, "game_over", "nor on the client")


## The winner was decided at the real end and stays decided (D308).
func test_the_winner_stays_the_real_ends_on_both_machines() -> void:
	if not await _played_on():
		return
	var winners: Array[StringName] = _harness.host.state().final_result().winners.duplicate()

	for _year: int in 3:
		await _both_finish()

	assert_eq(_harness.host.state().final_result().winners, winners, "the host's verdict holds")
	assert_eq(
		_harness.client.state().final_result().winners, winners,
		"and the client's agrees",
	)


# ------------------------------------------------------------ who is waited on

## **Playing on is "ready for the new year?".** Somebody still reading the
## results has not pressed Finish, so the year waits for them like any year.
func test_a_client_still_reading_the_results_holds_the_year() -> void:
	if not await _played_on():
		return
	var year: int = _harness.host.state().year

	_harness.host.set_ready(_harness.host.local_player_id(), true)
	await _harness.settle(self, 10)

	assert_eq(_harness.host.state().year, year, "the year waits for the client")
	assert_eq(_harness.host.waiting_on(), PackedStringArray(["Guest"]), "and says who for")

	_harness.client.set_ready(_harness.client.local_player_id(), true)
	await _harness.settle(self, 10)

	assert_eq(_harness.host.state().year, year + 1, "once they finish, the year resolves")


func test_a_client_who_leaves_keeps_an_away_seat_and_is_not_waited_for() -> void:
	if not await _played_on():
		return
	var year: int = _harness.host.state().year

	assert_true(await _harness.drop_client(self), "the host should notice the drop")
	var seat: PlayerState = _harness.host.state().player_by_id(&"p1")
	assert_not_null(seat, "the seat stays in the match")
	assert_true(seat.is_away, "as an away seat")

	_harness.host.set_ready(_harness.host.local_player_id(), true)
	await _harness.settle(self, 10)

	assert_eq(_harness.host.state().year, year + 1, "the year goes on without them")
	assert_true(
		_harness.host.state().latest_result().rankings.has(&"p1"),
		"and they are still ranked",
	)


func test_a_host_left_alone_can_still_play_on() -> void:
	if not await _played_out():
		return
	assert_true(await _harness.drop_client(self), "the host should notice the drop")

	_harness.host.continue_match()
	var year: int = _harness.host.state().year
	_harness.host.set_ready(_harness.host.local_player_id(), true)
	await _harness.settle(self, 6)

	assert_true(_harness.host.state().continued, "a host alone may play on")
	assert_eq(_harness.host.state().year, year + 1, "and nobody else is waited for")


# -------------------------------------------------------- Request to Play On

func test_asking_to_play_on_names_the_client_and_decides_nothing() -> void:
	if not await _played_out():
		return
	watch_signals(_harness.host)

	_harness.client.ask_to_play_on()
	await _harness.settle(self, 10)

	assert_signal_emitted_with_parameters(_harness.host, "play_on_requested", [&"p1"])
	assert_eq(_harness.host.play_on_asked_for_by(), PackedStringArray(["Guest"]))
	assert_false(_harness.host.state().continued, "asking does not play anything on")
	assert_true(_harness.host.state().is_over, "the match is still finished")


func test_asking_twice_names_the_client_once() -> void:
	if not await _played_out():
		return

	_harness.client.ask_to_play_on()
	_harness.client.ask_to_play_on()
	await _harness.settle(self, 10)

	assert_eq(_harness.host.play_on_asked_for_by(), PackedStringArray(["Guest"]))


## A raw packet, sent past the client's own check: once the host has decided,
## there is nothing left to ask about.
func test_an_ask_after_the_host_has_played_on_is_dropped() -> void:
	if not await _played_on():
		return
	watch_signals(_harness.host)

	_harness.client._rpc_ask_to_play_on.rpc_id(1)
	await _harness.settle(self, 10)

	assert_signal_not_emitted(_harness.host, "play_on_requested")
	assert_eq(_harness.host.play_on_asked_for_by(), PackedStringArray())


func test_an_ask_after_a_rematch_was_offered_is_dropped() -> void:
	if not await _played_out():
		return
	_harness.host.offer_rematch()
	await _harness.settle(self, 10)
	watch_signals(_harness.host)

	_harness.client._rpc_ask_to_play_on.rpc_id(1)
	await _harness.settle(self, 10)

	assert_signal_not_emitted(_harness.host, "play_on_requested")


func test_playing_on_clears_the_asks() -> void:
	if not await _played_out():
		return
	_harness.client.ask_to_play_on()
	_harness.client.ask_for_rematch()
	await _harness.settle(self, 10)

	_harness.host.continue_match()

	assert_eq(_harness.host.play_on_asked_for_by(), PackedStringArray(), "asks are answered")
	assert_eq(_harness.host.rematch_asked_for_by(), PackedStringArray(), "both kinds")


# ------------------------------------------------------ one decision at a time

func test_a_rematch_rules_out_playing_on() -> void:
	if not await _played_out():
		return

	_harness.host.offer_rematch()
	_harness.host.continue_match()

	assert_false(_harness.host.can_continue_match(), "the finished match is gone")
	assert_false(_harness.host.state().continued, "so nothing was played on")
	assert_eq(_harness.host.state().year, 0, "the host is in the new match's lobby")


func test_playing_on_rules_out_a_rematch() -> void:
	if not await _played_on():
		return

	assert_false(_harness.host.can_offer_rematch(), "a running match cannot offer one")
	_harness.host.offer_rematch()
	assert_false(_harness.host.lobby_is_open(), "and offering does nothing")


# ------------------------------------------------------------------ hand-overs

## `continued` travels in the snapshot, so a client promoted to host carries a
## match that never ends again (D105, D332).
func test_a_client_taking_over_a_continued_match_never_ends_it() -> void:
	if not await _played_on():
		return
	var copy: GameState = _harness.client.state()
	var opened: Dictionary = HostSession.take_over(
		StubTransport.new(), copy, _library, &"p1", _harness.client.rng_state()
	)
	assert_eq(String(opened["error"]), "", "take-over should succeed")
	var successor: HostSession = opened["session"]
	autofree(successor)

	assert_true(successor.state().continued, "the new host knows the match is played on")
	var result: YearResult = successor._authority.advance_year()

	assert_false(result.is_final_year, "a year past the end is not a final year")
	assert_false(successor.state().is_over, "and the match carries on")


# ------------------------------------------------------------------ StalkleHeads

## StalkleHeads keeps next year's draws in the market snapshot (D205), so a
## client's copy deals the same continued years as the host's.
func test_a_stalkleheads_match_plays_on_identically_on_both_machines() -> void:
	if not await _played_on(GameMode.Value.STALKLEHEADS):
		return

	for _year: int in 3:
		await _both_finish()

	assert_eq(_harness.host.state().year, YEARS + 4, "three years past the end")
	assert_eq(
		_picture(_harness.client.state()), _picture(_harness.host.state()),
		"the client's copy should match the host's exactly",
	)


# --------------------------------------------------------------------- screens
#
# What each button does and who a line names, not the words on them.

const ResultScene: PackedScene = preload("res://src/ui/screens/game_over/game_over_screen.tscn")
const BoardScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")
const MainScene: PackedScene = preload("res://src/ui/screens/main/main.tscn")


## A result screen wired to one end of the harness, in the tree so its
## `@onready` nodes exist.
func _result_screen_for(session: GameSession) -> GameOverScreen:
	var screen: GameOverScreen = ResultScene.instantiate()
	screen.setup(session)
	add_child_autofree(screen)
	screen.display(session.state(), session.local_player_id())
	return screen


func _button(screen: Node, unique_name: String) -> Button:
	return screen.get_node("%" + unique_name) as Button


func test_the_hosts_result_screen_offers_one_more_turn_beside_return_to_lobby() -> void:
	if not await _played_out():
		return
	var screen: GameOverScreen = _result_screen_for(_harness.host)

	assert_true(screen.continue_is_offered(), "JUST ONE MORE TURN is offered")
	assert_true(_button(screen, "RematchButton").visible, "beside Return to lobby")
	watch_signals(screen)
	_button(screen, "ContinueButton").pressed.emit()
	assert_signal_emitted(screen, "continue_requested")
	_button(screen, "RematchButton").pressed.emit()
	assert_signal_emitted(screen, "rematch_offer_requested")


func test_a_clients_result_screen_offers_both_requests() -> void:
	if not await _played_out():
		return
	var screen: GameOverScreen = _result_screen_for(_harness.client)

	assert_true(screen.continue_is_offered(), "the client has a play-on button")
	assert_false(_button(screen, "ContinueButton").disabled, "which can be pressed")
	assert_true(_button(screen, "RematchButton").visible, "beside a rematch button")
	assert_false(_button(screen, "RematchButton").disabled, "which can be pressed too")
	watch_signals(screen)
	_button(screen, "ContinueButton").pressed.emit()
	assert_signal_emitted(screen, "play_on_ask_requested")
	_button(screen, "RematchButton").pressed.emit()
	assert_signal_emitted(screen, "rematch_ask_requested")


func test_request_to_play_on_stays_on_screen_saying_so() -> void:
	if not await _played_out():
		return
	var screen: GameOverScreen = _result_screen_for(_harness.client)
	watch_signals(screen)
	var before: String = screen.continue_text()

	_button(screen, "ContinueButton").pressed.emit()

	assert_signal_emitted(screen, "play_on_ask_requested", "the ask goes out")
	assert_signal_not_emitted(screen, "continue_requested", "and the client goes nowhere")
	assert_true(screen.continue_is_offered(), "the button stays")
	assert_ne(screen.continue_text(), before, "and says it was asked")
	assert_true(_button(screen, "ContinueButton").disabled, "and cannot be sent twice")


func test_the_host_is_told_who_asked_to_play_on() -> void:
	if not await _played_out():
		return
	var screen: GameOverScreen = _result_screen_for(_harness.host)

	_harness.client.ask_to_play_on()
	await _harness.settle(self, 10)

	assert_string_contains(screen.rematch_note_for_testing(), "Guest")


func test_when_the_host_plays_on_a_client_is_told_and_offered_play_on() -> void:
	if not await _played_out():
		return
	var screen: GameOverScreen = _result_screen_for(_harness.client)

	_harness.host.continue_match()
	await _harness.settle(self, 10)

	assert_string_contains(screen.rematch_note_for_testing(), "Host")
	assert_true(screen.continue_is_offered(), "Play On is offered")
	assert_false(_button(screen, "ContinueButton").disabled, "and it can be pressed")
	watch_signals(screen)
	_button(screen, "ContinueButton").pressed.emit()
	assert_signal_emitted(screen, "continue_requested", "it plays on")
	assert_signal_not_emitted(screen, "play_on_ask_requested", "rather than asking")
	assert_false(_button(screen, "RematchButton").visible, "no rematch to ask for any more")


func test_a_rematch_offer_takes_request_to_play_on_away() -> void:
	if not await _played_out():
		return
	var screen: GameOverScreen = _result_screen_for(_harness.client)

	_harness.host.offer_rematch()
	await _harness.settle(self, 10)

	assert_false(screen.continue_is_offered(), "there is no finished match left to play on")
	assert_true(_button(screen, "RematchButton").visible, "there is a lobby to return to")
	watch_signals(screen)
	_button(screen, "RematchButton").pressed.emit()
	assert_signal_emitted(screen, "rematch_join_requested")


func test_a_client_on_the_final_board_is_told_too() -> void:
	if not await _played_out():
		return
	var board: GameplayScreen = BoardScene.instantiate()
	board.setup(_harness.client)
	add_child_autofree(board)
	board.show_as_final_board()

	_harness.host.continue_match()
	await _harness.settle(self, 10)

	var notice: String = RematchNotice.for_session(_harness.client)
	assert_ne(notice, "", "there is news")
	assert_eq(board.info_text_for_testing(), notice)
	watch_signals(board)
	_button(board, "ReadyButton").pressed.emit()
	assert_signal_emitted(
		board, "results_requested",
		"the board's button still leads back to the results and Play On",
	)


## Through `Main`, so the wiring is what is tested: Request to Play On reaches
## the host, and Play On puts a playable board up on the client alone.
func test_through_main_a_client_asks_then_plays_on() -> void:
	if not await _played_out():
		return
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	main._session = _harness.client
	main.show_results()

	var over: GameOverScreen = main.current_screen() as GameOverScreen
	_button(over, "ContinueButton").pressed.emit()
	await _harness.settle(self, 10)
	assert_eq(
		_harness.host.play_on_asked_for_by(), PackedStringArray(["Guest"]),
		"the ask reached the host",
	)

	_harness.host.continue_match()
	await _harness.settle(self, 10)
	assert_true(main.current_screen() is GameOverScreen, "the host playing on moves nobody")

	_button(over, "ContinueButton").pressed.emit()
	var board: GameplayScreen = main.current_screen() as GameplayScreen
	assert_not_null(board, "Play On puts the board up")
	if board != null:
		assert_eq(
			(board.get_node("%YearLabel") as Label).text,
			"Year: %d" % _harness.client.state().year,
		)
		assert_false(_button(board, "ReadyButton").disabled, "and the year can be finished")

	# The harness owns this session; Main must not free it on the way out.
	main._session = null
