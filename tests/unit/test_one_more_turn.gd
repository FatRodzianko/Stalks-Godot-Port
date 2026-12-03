extends GutTest
## "Just one more turn": a finished match played on past its end, and the money
## ceiling that makes doing so safe. See docs/one-more-turn-plan.md and
## docs/decisions.md D308.
##
## The sim half runs in both modes on the shipped content, through
## `MatchAuthority`, exactly as a solo game does. The screen half drives `Main`.


const WireMatch := preload("res://tests/fixtures/wire_match.gd")
const MainScene: PackedScene = preload("res://src/ui/screens/main/main.tscn")
const PauseScene: PackedScene = preload("res://src/ui/widgets/pause_menu.tscn")

const SEED: int = 31337
const YEARS: int = 4
const MORE_YEARS: int = 12


# ------------------------------------------------------------------- the match

func _authority(mode: GameMode.Value, seed_value: int = SEED) -> MatchAuthority:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.max_years = YEARS
	settings.rng_seed = seed_value
	settings.loans_enabled = true
	var library: ContentLibrary = MatchSetup.load_library(mode)
	return LocalSession.build_authority(settings, library, ["One", "Two", "Three"])


## Plays years until the match is over, or `limit` years, recording the state
## after each one.
func _play(on: MatchAuthority, limit: int, lines: PackedStringArray) -> void:
	for _year: int in limit:
		if on.state.is_over:
			return
		if on.state.is_trading_open():
			WireMatch.trade(on)
		on.advance_year()
		lines.append_array(WireMatch.state_lines(on.state))


func _played_on(mode: GameMode.Value) -> PackedStringArray:
	var on: MatchAuthority = _authority(mode)
	var lines: PackedStringArray = []
	_play(on, YEARS + 5, lines)
	assert_eq(on.continue_match(), "")
	_play(on, MORE_YEARS, lines)
	return lines


func test_a_match_cannot_be_played_on_before_it_ends() -> void:
	for mode: GameMode.Value in GameMode.ALL:
		var on: MatchAuthority = _authority(mode)
		assert_ne(on.continue_match(), "", "refused in %s" % GameMode.lobby_value(mode))
		assert_false(on.state.continued)


func test_a_match_is_played_on_once() -> void:
	for mode: GameMode.Value in GameMode.ALL:
		var on: MatchAuthority = _authority(mode)
		_play(on, YEARS + 5, [])
		assert_true(on.state.is_over)
		assert_eq(on.continue_match(), "")
		assert_false(on.state.is_over)
		assert_true(on.state.continued)
		assert_true(on.state.is_trading_open(), "trading opens again")
		assert_ne(on.continue_match(), "", "a second time is refused")


func test_a_continued_match_never_ends_again() -> void:
	for mode: GameMode.Value in GameMode.ALL:
		var on: MatchAuthority = _authority(mode)
		_play(on, YEARS + 5, [])
		var ended_in: int = on.state.year
		on.continue_match()
		_play(on, MORE_YEARS, [])

		assert_false(on.state.is_over)
		assert_eq(on.state.year, ended_in + MORE_YEARS, "every year was played")
		var finals: int = 0
		for result: YearResult in on.state.history:
			if result.is_final_year:
				finals += 1
		assert_eq(finals, 1, "only the real end is a final year")
		assert_eq(on.state.final_result().year, ended_in)
		assert_false(on.state.final_result().winners.is_empty(), "its winners stay")


func test_the_configured_length_does_not_change() -> void:
	# Everything tuned by match length reads `max_years`, so it must keep the
	# value the match was set up with (plan §2.3).
	for mode: GameMode.Value in GameMode.ALL:
		var on: MatchAuthority = _authority(mode)
		_play(on, YEARS + 5, [])
		on.continue_match()
		_play(on, MORE_YEARS, [])
		assert_eq(on.state.settings.max_years, YEARS)


func test_playing_on_changes_nothing_before_it() -> void:
	# The years up to the real end are the same whether or not the match is
	# then played on: continuing only adds years to the end of the stream.
	for mode: GameMode.Value in GameMode.ALL:
		var plain: MatchAuthority = _authority(mode)
		var plain_lines: PackedStringArray = []
		_play(plain, YEARS + 5, plain_lines)

		var continued: PackedStringArray = _played_on(mode)
		var prefix: PackedStringArray = continued.slice(0, plain_lines.size())
		assert_eq(
			WireMatch.first_difference(plain_lines, prefix), "",
			"the real match is untouched in %s" % GameMode.lobby_value(mode),
		)
		assert_gt(continued.size(), plain_lines.size())


func test_the_same_seed_plays_on_the_same_way() -> void:
	for mode: GameMode.Value in GameMode.ALL:
		var first: PackedStringArray = _played_on(mode)
		var second: PackedStringArray = _played_on(mode)
		assert_eq(
			WireMatch.first_difference(first, second), "",
			"the extra years are reproducible in %s" % GameMode.lobby_value(mode),
		)


func test_stalkleheads_keeps_next_years_draws_ahead_when_played_on() -> void:
	# The final advance does not draw them (there was no next year); playing
	# on must, or year N + 2 would have no earnings to replay (D219).
	var on: MatchAuthority = _authority(GameMode.Value.STALKLEHEADS)
	_play(on, YEARS + 5, [])
	assert_null(on.state.market.next_draws, "the real end draws nothing ahead")
	on.continue_match()
	assert_not_null(on.state.market.next_draws, "playing on draws them")
	for _year: int in 3:
		_play(on, 1, [])
		assert_not_null(on.state.market.next_draws, "and every year after")


# --------------------------------------------------------------------- the session

func test_the_session_reports_the_end_once() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.max_years = 2
	settings.rng_seed = SEED
	var session: LocalSession = LocalSession.create(settings, ContentLibrary.load_from())
	add_child_autofree(session)
	watch_signals(session)

	var loop_guard: int = 0
	while not session.state().is_over:
		loop_guard += 1
		if loop_guard > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		session.set_ready(&"p0", true)
	assert_signal_emit_count(session, "game_over", 1)
	assert_true(session.can_continue_match())

	session.continue_match()
	for _year: int in 5:
		session.set_ready(&"p0", true)

	assert_signal_emit_count(session, "game_over", 1, "not again for the extra years")
	assert_eq(session.state().year, 3 + 5)
	assert_true(session.can_continue_match(), "the way back to the board stays open")


# ------------------------------------------------------------------- the ceiling

func test_money_arithmetic_is_exact_below_the_ceiling() -> void:
	assert_eq(MoneyRules.times(150, 1_000_000), 150_000_000)
	assert_eq(MoneyRules.times(-7, 9), -63)
	assert_eq(MoneyRules.times(0, MoneyRules.CEILING), 0)
	assert_eq(MoneyRules.plus(MoneyRules.CEILING - 1, 1), MoneyRules.CEILING)
	assert_eq(MoneyRules.plus(-5, 3), -2)


func test_money_arithmetic_stops_at_the_ceiling_instead_of_wrapping() -> void:
	# The measured wrap: 8.9e16 shares at 101 (plan §3.1).
	assert_eq(MoneyRules.times(101, 89_080_767_474_241_437), MoneyRules.CEILING)
	assert_eq(MoneyRules.times(-101, 89_080_767_474_241_437), -MoneyRules.CEILING)
	assert_eq(MoneyRules.plus(MoneyRules.CEILING, MoneyRules.CEILING), MoneyRules.CEILING)
	assert_eq(MoneyRules.plus(-MoneyRules.CEILING, -MoneyRules.CEILING), -MoneyRules.CEILING)
	assert_true(MoneyRules.is_at_ceiling(MoneyRules.CEILING))
	assert_false(MoneyRules.is_at_ceiling(MoneyRules.CEILING - 1))


func test_a_vast_holding_is_worth_the_ceiling_not_a_negative() -> void:
	var state: GameState = StalksFixture.make_state(1)
	var player: PlayerState = state.players[0]
	var stalk: StalkState = state.stalks[0]
	stalk.price = 101
	player.cash = 267_242_302_422_724_320
	player.set_shares(stalk.id, 89_080_767_474_241_437)

	assert_eq(TradeRules.net_worth(player, state), MoneyRules.CEILING)
	assert_eq(TradeRules.holdings_value(player, state), MoneyRules.CEILING)

	TradeRules.apply_sell(player, stalk, player.shares_of(stalk.id))
	assert_eq(player.cash, MoneyRules.CEILING, "the sale's proceeds stop at the ceiling")


# --------------------------------------------------------------------- the screens

func _finished_match() -> Main:
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	var settings: GameSettings = GameSettings.new()
	settings.max_years = 2
	settings.rng_seed = SEED
	main.start_match(settings)
	var session: GameSession = main.session()
	var loop_guard: int = 0
	while not session.state().is_over:
		loop_guard += 1
		if loop_guard > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		session.set_ready(session.local_player_id(), true)
	return main


func test_the_result_screen_offers_one_more_turn_in_a_solo_match() -> void:
	var main: Main = _finished_match()
	var over: GameOverScreen = main.current_screen() as GameOverScreen
	assert_not_null(over)
	assert_true(over.continue_is_offered())
	assert_eq((over.get_node("%ContinueButton") as Button).text, "JUST ONE MORE TURN")


func test_one_more_turn_puts_a_playable_board_back() -> void:
	var main: Main = _finished_match()
	var over: GameOverScreen = main.current_screen() as GameOverScreen
	(over.get_node("%ContinueButton") as Button).pressed.emit()

	var board: GameplayScreen = main.current_screen() as GameplayScreen
	assert_not_null(board, "the board is back")
	if board == null:
		return
	var game: GameState = main.session().state()
	assert_true(game.continued)
	assert_true(game.is_trading_open())
	assert_eq((board.get_node("%YearLabel") as Label).text, "Year: %d" % game.year)
	var ready: Button = board.get_node("%ReadyButton")
	assert_false(ready.disabled)
	assert_false(ready.text.begins_with("Finish Year"), "there is no last year to finish")

	ready.pressed.emit()
	assert_eq(game.year, 4, "readying up plays another year")
	assert_true(main.current_screen() is GameplayScreen, "and stays on the board")


func test_the_year_label_counts_towards_the_length_until_the_end() -> void:
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	var settings: GameSettings = GameSettings.new()
	settings.max_years = 2
	settings.rng_seed = SEED
	main.start_match(settings)
	var board: GameplayScreen = main.current_screen() as GameplayScreen
	assert_eq((board.get_node("%YearLabel") as Label).text, "Year: 0/2")


func test_the_result_screen_keeps_the_real_verdict_and_counts_the_years_played() -> void:
	var main: Main = _finished_match()
	(main.current_screen().get_node("%ContinueButton") as Button).pressed.emit()
	for _year: int in 3:
		main.session().set_ready(main.session().local_player_id(), true)

	main.show_results()
	var over: GameOverScreen = main.current_screen() as GameOverScreen
	assert_eq(over.verdict_text(), "You win")
	assert_string_contains(over.detail_text(), "after 5 years")
	assert_true(over.continue_is_offered(), "the way back to the board")
	assert_false((over.get_node("%ViewBoardButton") as Button).visible)
	assert_eq(over.history_rows().size(), main.session().state().history.size())


# ------------------------------------------------------- the pause menu (phase 2)

func _press(node: Node, name: String) -> void:
	(node.get_node("%" + name) as Button).pressed.emit()


func test_the_pause_menu_shows_the_years_of_a_match_in_progress() -> void:
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	var settings: GameSettings = GameSettings.new()
	settings.max_years = 10
	settings.rng_seed = SEED
	main.start_match(settings)
	for _year: int in 3:
		main.session().set_ready(main.session().local_player_id(), true)

	main.show_pause_menu()
	var menu: PauseMenu = main.pause_menu()
	assert_false(menu.results_is_offered(), "no results before a match has ended")
	_press(menu, "HistoryButton")

	assert_true(menu.is_showing_history())
	assert_eq(menu.history_rows().size(), main.session().state().history.size())


func test_the_year_by_year_page_is_filled_fresh_each_time() -> void:
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	var settings: GameSettings = GameSettings.new()
	settings.max_years = 10
	settings.rng_seed = SEED
	main.start_match(settings)
	main.session().set_ready(main.session().local_player_id(), true)
	main.show_pause_menu()
	_press(main.pause_menu(), "HistoryButton")
	await wait_physics_frames(1)
	var before: int = main.pause_menu().history_rows().size()

	_press(main.pause_menu(), "HistoryBackButton")
	main.pause_menu().close()
	main.session().set_ready(main.session().local_player_id(), true)
	main.show_pause_menu()
	_press(main.pause_menu(), "HistoryButton")

	assert_eq(main.pause_menu().history_rows().size(), before + 1, "the new year is there")


func test_escape_backs_out_of_the_year_by_year_page_one_step() -> void:
	var menu: PauseMenu = PauseScene.instantiate()
	add_child_autofree(menu)
	menu.open()
	menu.show_history()

	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	menu._unhandled_key_input(escape)

	assert_true(menu.is_open(), "still open")
	assert_false(menu.is_showing_history(), "back on the buttons")


func test_a_continued_match_offers_its_results_from_the_pause_menu() -> void:
	var main: Main = _finished_match()
	_press(main.current_screen(), "ContinueButton")
	for _year: int in 2:
		main.session().set_ready(main.session().local_player_id(), true)

	main.show_pause_menu()
	var menu: PauseMenu = main.pause_menu()
	assert_true(menu.results_is_offered())
	_press(menu, "ResultsButton")

	var over: GameOverScreen = main.current_screen() as GameOverScreen
	assert_not_null(over, "the result screen, brought up to date")
	if over == null:
		return
	assert_string_contains(over.detail_text(), "after 4 years")
	assert_false(menu.is_open())

	_press(over, "ContinueButton")
	assert_true(main.current_screen() is GameplayScreen, "and back to the board")
	assert_eq(main.session().state().year, 5, "where it was left")
