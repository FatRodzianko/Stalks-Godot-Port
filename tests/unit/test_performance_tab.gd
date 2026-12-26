extends GutTest
## The PERFORMANCE tab (decisions.md D458): `PerformanceReadouts`' figures, and
## the real tab laid out at the game's size - what it shows, its two tables,
## sorting, opening a company, its charts, and that the largest figures there can
## be are shortened rather than cut off. The figures' bookkeeping is
## test_performance_rules.gd.


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

const SEED: int = 777
const PICTURE: Vector2 = Vector2(640, 360)

## Where each shared column is in the BY STALK table.
const WORTH: int = 4
const SOLD: int = 7
const TOTAL: int = 10
const WEIGHT: int = 11

var _screen: GameplayScreen
var _session: LocalSession
var _saved_user: UserSettings


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	var known: UserSettings = UserSettings.load_from()
	known.show_news = false
	known.save_to()
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = SEED
	_session = LocalSession.create(settings, MatchSetup.load_library(settings.mode))
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)
	_screen.size = PICTURE


func after_each() -> void:
	_saved_user.save_to()


func _state() -> GameState:
	return _session.state()


func _me() -> PlayerState:
	return _state().player_by_id(&"p0")


func _tabs() -> MarketTabs:
	return _screen.market_tabs()


func _tab() -> PerformanceTab:
	return _tabs().performance_tab()


func _ready_up() -> void:
	_session.set_ready(&"p0", true)


func _company(index: int) -> StringName:
	return _state().market.companies[index].id


## Four years of a match with two companies held, a third sold, the fund and
## the bond, and the tab open.
func _play() -> void:
	_ready_up()
	_session.request_buy(&"p0", _company(0), 15)
	_session.request_buy(&"p0", _company(3), 10)
	_session.request_buy(&"p0", _company(7), 12)
	_session.request_buy(&"p0", EarningsMarket.BOND_ID, 10)
	_session.request_buy(&"p0", EarningsMarket.INDEX_ID, 5)
	_ready_up()
	_ready_up()
	_session.request_sell(&"p0", _company(3), _me().shares_of(_company(3)))
	_ready_up()
	_tabs().select_tab(MarketTabs.Tab.PERFORMANCE)


# -------------------------------------------------------------- the readouts

func test_the_markets_return_puts_its_dividends_back_in() -> void:
	_ready_up()
	assert_eq(PerformanceReadouts.market_worths(_state()), [10000.0] as Array[float], "starts when trading opens")
	_ready_up()
	var result: EarningsYearResult = _state().latest_result() as EarningsYearResult
	var change: StalkYearChange = result.change_for(EarningsMarket.INDEX_ID)
	assert_false(change.did_split, "set-up: no split to allow for")
	var paid: float = float(result.dividend_tenths[EarningsMarket.INDEX_ID]) / 10.0
	assert_gt(paid, 0.0, "set-up: the fund paid something")
	var expected: float = 10000.0 * (float(change.price_after) + paid) / float(change.price_before)
	assert_almost_eq(PerformanceReadouts.market_worths(_state())[1], expected, 0.001)


## A split halves the fund's price and doubles what is held, so it must not
## read as the market halving.
func test_a_split_does_not_halve_the_markets_return() -> void:
	_ready_up()
	_ready_up()
	var change: StalkYearChange = _state().latest_result().change_for(EarningsMarket.INDEX_ID)
	var before: float = PerformanceReadouts.market_worths(_state())[1]
	(_state().latest_result() as EarningsYearResult).dividend_tenths[EarningsMarket.INDEX_ID] = 0
	change.price_before = 290
	change.price_after = 155
	change.did_split = true
	assert_almost_eq(PerformanceReadouts.market_worths(_state())[1], 10000.0 * 310.0 / 290.0, 0.001)
	assert_ne(before, 0.0)


func test_the_weights_and_the_cash_make_a_hundred() -> void:
	_play()
	var stalks: int = PerformanceReadouts.of_everything(_me(), _state()).worth
	var in_stalks: float = PerformanceReadouts.weight_percent(_me(), _state(), stalks)
	var in_cash: float = PerformanceReadouts.weight_percent(_me(), _state(), _me().cash)
	assert_almost_eq(in_stalks + in_cash, 100.0, 0.0001)
	_me().cash = 0
	assert_eq(PerformanceReadouts.weight_percent(_me(), _state(), stalks), 100.0, "only with no cash")


func test_the_largest_can_be_cash() -> void:
	_play()
	_me().cash = 1000000
	assert_eq(PerformanceReadouts.largest_holding(_me(), _state()), &"")
	_me().cash = 0
	var largest: StringName = PerformanceReadouts.largest_holding(_me(), _state())
	for stalk_id: StringName in _me().held_stalk_ids():
		assert_lte(
			PerformanceRules.worth_of(_me(), _state(), stalk_id), PerformanceRules.worth_of(_me(), _state(), largest)
		)


func test_one_stalk_is_never_both_best_and_worst() -> void:
	_ready_up()
	assert_eq(PerformanceReadouts.best_stalk(_me(), _state()), &"", "nothing bought")
	_session.request_buy(&"p0", _company(0), 5)
	assert_eq(PerformanceReadouts.best_stalk(_me(), _state()), &"", "bought, and nothing made")
	assert_eq(PerformanceReadouts.worst_stalk(_me(), _state()), &"")
	_me().records[_company(0)].sold_gain = 40
	assert_eq(PerformanceReadouts.best_stalk(_me(), _state()), _company(0))
	assert_eq(PerformanceReadouts.worst_stalk(_me(), _state()), &"")
	_me().records[_company(0)].sold_gain = -40
	assert_eq(PerformanceReadouts.best_stalk(_me(), _state()), &"")
	assert_eq(PerformanceReadouts.worst_stalk(_me(), _state()), _company(0))


func test_the_fund_and_the_bond_are_in_no_industry() -> void:
	_ready_up()
	_session.request_buy(&"p0", EarningsMarket.INDEX_ID, 2)
	_session.request_buy(&"p0", EarningsMarket.BOND_ID, 2)
	assert_eq(PerformanceReadouts.industries_held(_me(), _state()), 0)
	_session.request_buy(&"p0", _company(0), 2)
	assert_eq(PerformanceReadouts.industries_held(_me(), _state()), 1)


# ------------------------------------------------------------------- the tab

func test_the_tab_sits_after_company() -> void:
	var company_at: int = _tabs().tab_button(MarketTabs.Tab.COMPANY).get_index()
	assert_eq(_tabs().tab_button(MarketTabs.Tab.PERFORMANCE).get_index(), company_at + 1)


func test_it_opens_before_any_year_and_before_anything_is_bought() -> void:
	_tabs().select_tab(MarketTabs.Tab.PERFORMANCE)
	assert_eq(_tab().worth_chart().message(), CompanyTab.NO_YEARS_YET)
	assert_true((_tab().get_node("%StalkNone") as Label).visible)
	assert_eq(_tab().fact_row(PerformanceTab.Fact.BEST).cell_text(2), Palette.NO_FIGURE)
	_ready_up()
	assert_eq(_tab().worth_chart().captions(), PackedStringArray(["1"]))
	assert_eq(_tab().returns_line().cell_text(3), "0%")


func test_a_line_for_every_stalk_ever_bought_largest_first() -> void:
	_play()
	var order: Array[StringName] = _tab().stalk_order()
	assert_eq(order.size(), 5)
	assert_eq(order[4], _company(3), "the one sold out is last")
	for index: int in range(1, 4):
		assert_gte(
			PerformanceRules.worth_of(_me(), _state(), order[index - 1]),
			PerformanceRules.worth_of(_me(), _state(), order[index]),
		)
	var sold: CellRow = _tab().stalk_row(_company(3))
	assert_eq([sold.cell_text(1), sold.cell_text(2), sold.cell_text(WORTH)], ["0", "", ""])
	assert_ne(sold.cell_text(SOLD), "")


func test_both_tables_have_the_same_total() -> void:
	_play()
	var by_stalk: CellRow = _tab().stalk_total()
	var by_industry: CellRow = _tab().industry_total()
	var ahead: int = PerformanceTab.STALK_WIDTHS.size() - PerformanceTab.INDUSTRY_WIDTHS.size()
	for index: int in range(1, by_industry.cell_count()):
		assert_eq(by_industry.cell_text(index), by_stalk.cell_text(index + ahead))
	var made: int = _me().net_worth - _state().settings.starting_cash
	assert_eq(by_stalk.cell_text(TOTAL), Palette.format_money_change(made), "nothing borrowed")


func test_by_industry_adds_up_its_companies() -> void:
	_play()
	_tab().by_industry_button().pressed.emit()
	assert_false((_tab().get_node("%StalkTable") as Control).visible)
	assert_true((_tab().get_node("%IndustryTable") as Control).visible)
	assert_has(_tab().industry_order(), EarningsMarket.BOND_ID)
	assert_eq(_tab().industry_row(EarningsMarket.BOND_ID).cell_text(0), "BERRY BONDS")
	var cost: int = 0
	for id: StringName in _tab().industry_order():
		var group: PerformanceReadouts.Figures = PerformanceReadouts.of_industry(_me(), _state(), id)
		if group == null:
			group = PerformanceReadouts.of_stalk(_me(), _state(), id)
		cost += group.cost
	assert_eq(cost, PerformanceReadouts.of_everything(_me(), _state()).cost)


func test_a_click_on_a_heading_sorts_and_again_reverses() -> void:
	_play()
	_tab().stalk_header().cell_pressed.emit(TOTAL)
	var order: Array[StringName] = _tab().stalk_order()
	for index: int in range(1, order.size()):
		assert_gte(
			PerformanceReadouts.of_stalk(_me(), _state(), order[index - 1]).total(),
			PerformanceReadouts.of_stalk(_me(), _state(), order[index]).total(),
		)
	_tab().stalk_header().cell_pressed.emit(TOTAL)
	order.reverse()
	assert_eq(_tab().stalk_order(), order)
	assert_eq(_tab().stalk_header().sorted_cell(), TOTAL)
	_tab().industry_header().cell_pressed.emit(0)
	assert_eq(_tab().industry_header().sorted_cell(), 0)


func test_a_click_on_a_line_opens_the_company() -> void:
	_play()
	var row: CellRow = _tab().stalk_row(_company(7))
	row.mouse_entered.emit()
	assert_true(row.is_lit())
	row.pressed.emit(row.key)
	assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
	assert_eq(_tabs().company_tab().shown_id(), _company(7))


func test_the_charts_are_the_years_of_the_match() -> void:
	_play()
	var years: PackedStringArray = ["1", "2", "3", "4"]
	assert_eq(_tab().worth_chart().captions(), years)
	assert_eq(_tab().gains_chart().captions(), years)
	assert_eq(_tab().worth_chart().series()[0][3], float(_me().net_worth))
	var gained: float = 0.0
	for gain: float in _tab().gains_chart().series()[0]:
		gained += gain
	assert_eq(gained, float(_me().net_worth - _state().settings.starting_cash))
	_tab().paid_button().button_pressed = true
	_tab().paid_button().pressed.emit()
	var all: PerformanceReadouts.Figures = PerformanceReadouts.of_everything(_me(), _state())
	assert_eq(_tab().worth_chart().series()[0][3], float(all.worth))
	assert_eq(_tab().worth_chart().series()[1][3], float(all.cost))


## The owner's case: prices down $100 and $100 of dividends is a bar at $0,
## which the hover has to explain.
func test_a_bars_hover_splits_prices_from_dividends() -> void:
	_play()
	var result: EarningsYearResult = _state().history[1] as EarningsYearResult
	var paid: int = 0
	for stalk_id: StringName in _me().records:
		paid += _me().records[stalk_id].dividends
	var booked: int = 0
	for year: int in range(1, 5):
		booked += PerformanceReadouts.dividends_in(_me(), _state(), year)
	assert_gt(paid, 0, "set-up: something paid")
	assert_eq(booked, paid, "the years' dividends are the DIV column's")
	result.stalks_years[&"p0"].gain = 0
	result.dividends[&"p0"] = 100
	_screen.refresh()
	var chart: DrawnChart = _tab().gains_chart()
	await wait_physics_frames(2)
	var plot: Rect2i = chart.plot_rect()
	var width: int = ChartGeometry.slot_width(chart.slot_count(), plot)
	var over_year_2: Vector2 = Vector2(plot.position.x + width * 1.5, plot.position.y + 5)
	assert_eq(chart._get_tooltip(over_year_2), "Year 2\nPrices -$100\nDividends +$100\nTotal $0")


func test_interest_shows_only_after_borrowing() -> void:
	_play()
	var row: CellRow = _tab().fact_row(PerformanceTab.Fact.INTEREST)
	assert_false(row.visible)
	var change: MarginYearChange = MarginYearChange.new()
	change.player_id = &"p0"
	change.interest_added = 120
	_state().latest_result().margin_changes.append(change)
	_screen.refresh()
	assert_true(row.visible)
	assert_eq(row.cell_text(2), "-$120")


# --------------------------------------------------------------- the layout

func test_every_heading_fits_and_stands_over_its_figures() -> void:
	_play()
	for by_industry: bool in [false, true]:
		var header: CellRow = _tab().stalk_header()
		var row: CellRow = _tab().stalk_row(_company(0))
		var total: CellRow = _tab().stalk_total()
		if by_industry:
			_tab().by_industry_button().pressed.emit()
			header = _tab().industry_header()
			row = _tab().industry_row(EarningsMarket.BOND_ID)
			total = _tab().industry_total()
		await wait_physics_frames(2)
		for index: int in header.cell_count():
			assert_true(header.heading_fits(index), header.cell_text(index))
			assert_ne(header.cell_tooltip(index), "Click to sort.", "%s is explained" % header.cell_text(index))
			for line: CellRow in [row, total]:
				assert_eq(line.cell_left(index), header.cell_left(index), header.cell_text(index))
				assert_eq(line.cell_right(index), header.cell_right(index), header.cell_text(index))


## The most a match can hold: every figure at the ceiling money stops at, up and
## down. Nothing is cut off, nothing pushes the screen wider, and the whole
## figure is on the hover.
func test_the_largest_figures_are_shortened_not_cut_off() -> void:
	_play()
	var most: int = MoneyRules.CEILING
	for cost: int in [most, 1]:
		var way: int = -1 if cost == most else 1
		for stalk_id: StringName in _me().records:
			var record: HoldingRecord = _me().records[stalk_id]
			record.cost = cost
			record.sold_gain = most * way
			record.dividends = most
			record.last_year = most * way
			_me().set_shares(stalk_id, most)
		_me().net_worth = most
		_screen.refresh()
		for by_industry: bool in [false, true]:
			if by_industry:
				_tab().by_industry_button().pressed.emit()
			else:
				_tab().by_stalk_button().pressed.emit()
			await wait_physics_frames(2)
			for node: Node in _tab().find_children("*", "PanelContainer", true, false):
				var row: CellRow = node as CellRow
				if row == null or not row.is_visible_in_tree() or row.theme_type_variation == CellRow.HEADER:
					continue
				for index: int in row.cell_count():
					assert_false(row.cell_overflows(index), row.line_text())
			assert_lte(_screen.get_combined_minimum_size().x, PICTURE.x)
			assert_lte(_screen.get_combined_minimum_size().y, PICTURE.y)
	var line: CellRow = _tab().stalk_row(_company(0))
	assert_eq(line.cell_text(WORTH), "$4000Q")
	assert_eq(line.cell_tooltip(WORTH), "$4,000,000,000,000,000,000")


func test_a_large_percentage_is_shortened() -> void:
	assert_eq(Palette.short_percent_change(9999.0, 6), "+9999%")
	assert_eq(Palette.short_percent_change(48000.0, 6), "+48.0K%")
	assert_eq(Palette.short_percent_change(-12.0, 6), "-12%")
	assert_eq(Palette.short_percent_change(NAN, 6), Palette.NO_FIGURE)
