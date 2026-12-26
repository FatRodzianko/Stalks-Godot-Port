extends GutTest
## Hovering a holding (decisions.md D310): StalkleHeads' HOLDINGS panel and the
## base game's Your Stalks board both show the company's full name and how far
## the holding moved over the last year, from `MarketReadouts.year_move_percent`.


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

const SEED: int = 20261203

var _screen: GameplayScreen
var _session: LocalSession
var _saved_user: UserSettings


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	var known: UserSettings = UserSettings.load_from()
	known.show_news = false
	known.save_to()


func after_each() -> void:
	_saved_user.save_to()


func _start(mode: GameMode.Value) -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.max_years = 20
	settings.player_count = 1
	settings.rng_seed = SEED
	_session = LocalSession.create(settings, MatchSetup.load_library(mode))
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)


## A living stalk with a price, the first on the board.
func _first_priced() -> StalkState:
	for row: StalkState in _session.state().stalks:
		if row.has_value():
			return row
	return null


func _buy_one(row: StalkState) -> void:
	_session.request_buy(&"p0", row.id, 1)
	_screen.refresh()


func _figures_of(stalk_id: StringName) -> PerformanceReadouts.Figures:
	return PerformanceReadouts.of_stalk(_session.state().player_by_id(&"p0"), _session.state(), stalk_id)


# ------------------------------------------------------------- the readout

func test_the_move_is_the_last_years_price_before_and_after() -> void:
	_start(GameMode.Value.BASE)
	var row: StalkState = _first_priced()
	assert_true(is_nan(MarketReadouts.year_move_percent(_session.state(), row.id)), "no year yet")
	_session.set_ready(&"p0", true)
	var change: StalkYearChange = _session.state().latest_result().change_for(row.id)
	var expected: float = MarketReadouts.percent_change(change.price_before, change.price_after)
	if change.did_split:
		expected = MarketReadouts.percent_change(change.price_before, change.price_after * 2)
	assert_almost_eq(MarketReadouts.year_move_percent(_session.state(), row.id), expected, 0.0001)

	# The lines above rebuild the answer with the readout's own formula, and
	# the first priced stalk is berry bonds, which never moves, so they compare
	# 0 with 0. A stalk that moved, against a figure worked out by hand: this
	# seed takes PG&Enron from 100 to 116 in year 1, so +16%.
	# docs/test-audit.md FU25.
	var moved: StalkYearChange = _session.state().latest_result().change_for(&"pgenron")
	assert_eq([moved.price_before, moved.price_after, moved.did_split], [100, 116, false],
		"the seeded year this figure was worked out for")
	assert_almost_eq(MarketReadouts.year_move_percent(_session.state(), &"pgenron"), 16.0, 0.0001)


func test_a_split_year_compares_the_holding_not_the_halved_price() -> void:
	var result: YearResult = YearResult.new()
	var change: StalkYearChange = StalkYearChange.new()
	change.stalk_id = &"x"
	change.price_before = 150
	change.price_after = 85
	change.did_split = true
	result.stalk_changes.append(change)
	var state: GameState = GameState.new()
	state.history.append(result)
	# 150 -> 170 before halving: two shares of 85 against one of 150.
	assert_almost_eq(MarketReadouts.year_move_percent(state, &"x"), 13.333, 0.01)


func test_the_hover_text() -> void:
	assert_eq(HoldingRow.hover_text("Meowly", NAN), "Meowly")
	assert_eq(HoldingRow.hover_text("Meowly", 6.4), "Meowly\n+6%")
	assert_eq(HoldingRow.hover_text("Meowly", -4.0), "Meowly\n-4%")


# ------------------------------------------------------------- the screens

func test_stalkleheads_holdings_show_the_full_name_and_the_years_move() -> void:
	_start(GameMode.Value.STALKLEHEADS)
	_session.set_ready(&"p0", true)
	var row: StalkState = _first_priced()
	_buy_one(row)
	var holding: HoldingRow = _screen.market_tabs().side_panel().holding_row(row.id)
	assert_not_null(holding)
	if holding == null:
		return
	var expected: String = TermTips.fit(HoldingRow.hover_text(
		row.definition.display_name, MarketReadouts.year_move_percent(_session.state(), row.id),
		_figures_of(row.id),
	))
	assert_string_contains(expected, "%")
	assert_eq(holding.tooltip_text, expected, "the whole row")
	var ticker: Control = holding.get_node("%Name")
	assert_eq(ticker.tooltip_text, "", "the ticker falls through to the row")
	assert_eq(ticker.mouse_filter, Control.MOUSE_FILTER_PASS)


func test_the_base_game_holdings_show_the_same() -> void:
	_start(GameMode.Value.BASE)
	_session.set_ready(&"p0", true)
	var row: StalkState = _first_priced()
	_buy_one(row)
	var holding: HoldingRow = _screen.holding_row_for(row.id)
	assert_not_null(holding)
	if holding == null:
		return
	assert_eq(holding.tooltip_text, TermTips.fit(HoldingRow.hover_text(
		row.definition.display_name, MarketReadouts.year_move_percent(_session.state(), row.id),
		_figures_of(row.id),
	)))
	assert_string_contains(holding.tooltip_text, "Paid $%d.0 each" % row.price)
	assert_string_contains(holding.tooltip_text, "%")


# ------------------------------------------------------------- the colour (D314)

func _move_line(tip: Control) -> Label:
	return tip.get_node("Move") as Label


func test_the_move_is_coloured_by_its_sign() -> void:
	for case: Array in [[21.0, Palette.BULL], [-8.0, Palette.BEAR], [0.2, Palette.TEXT_FAINT]]:
		var tip: Control = HoldingRow.hover_tooltip("Teamsters Pension Fund", case[0])
		var move: Label = _move_line(tip)
		assert_eq(move.text, Palette.format_percent_change(case[0]))
		assert_eq(move.get_theme_color("font_color"), case[1], str(case[0]))
		tip.free()


func test_the_row_builds_the_coloured_hover_once_there_is_a_year() -> void:
	_start(GameMode.Value.STALKLEHEADS)
	_session.set_ready(&"p0", true)
	var row: StalkState = _first_priced()
	_buy_one(row)
	var holding: HoldingRow = _screen.market_tabs().side_panel().holding_row(row.id)
	var tip: Control = holding._make_custom_tooltip(holding.tooltip_text) as Control
	assert_not_null(tip)
	if tip == null:
		return
	var move: float = MarketReadouts.year_move_percent(_session.state(), row.id)
	assert_eq(_move_line(tip).text, Palette.format_percent_change(move))
	assert_eq(_move_line(tip).get_theme_color("font_color"), Palette.for_percent(move))
	tip.free()


# ------------------------------------------------- what was paid (D458)

func _figures(held: int, cost: int, worth: int) -> PerformanceReadouts.Figures:
	var figures: PerformanceReadouts.Figures = PerformanceReadouts.Figures.new()
	figures.held = held
	figures.cost = cost
	figures.worth = worth
	return figures


func test_the_hover_says_what_was_paid_and_the_gain() -> void:
	assert_eq(HoldingRow.hover_text("Meowly", 6.0, _figures(4, 1162, 1372)),
		"Meowly\n+6%\nPaid $290.5 each\n+$210 (+18%)")
	assert_eq(HoldingRow.hover_text("Meowly", 6.0, _figures(0, 0, 0)), "Meowly\n+6%", "nothing held")


func test_the_gain_is_coloured_by_its_sign() -> void:
	for case: Array in [[1372, Palette.BULL], [900, Palette.BEAR], [1162, Palette.TEXT_FAINT]]:
		var tip: Control = HoldingRow.hover_tooltip("Meowly", 6.0, _figures(4, 1162, case[0]))
		assert_eq((tip.get_node("Paid") as Label).text, "Paid $290.5 each")
		assert_eq((tip.get_node("Gain") as Label).get_theme_color("font_color"), case[1], str(case[0]))
		tip.free()


## No record, no lines: a client of a host from before D458 is told nothing.
func test_a_holding_with_no_record_shows_the_name_and_the_move_alone() -> void:
	var tip: Control = HoldingRow.hover_tooltip("Meowly", 6.0)
	assert_eq(tip.get_child_count(), 2)
	tip.free()
