extends GutTest
## How wide a year is on the Company tab's charts (decisions.md D264).
##
## Asked for after play: early in a match the charts stretched their first
## years across the whole width, and every year after that each year shrank.
## Now each year is as wide as it would be with the whole match drawn, at most
## `CompanyTab.CHART_YEARS_AT_MOST` years, and the chart grows rightward; a
## longer match widens its years again once it passes that many. Checked here on
## `DrawnChart` alone, then on the real playing screen with a seeded match.


const ChartScene: PackedScene = preload("res://src/ui/widgets/drawn_chart.tscn")
const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

const SEED: int = 20261122

var _screen: GameplayScreen
var _session: LocalSession
var _saved_user: UserSettings


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	var known: UserSettings = UserSettings.load_from()
	known.show_news = true
	known.save_to()


func after_each() -> void:
	_saved_user.save_to()


func _start(max_years: int, years: int) -> CompanyTab:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = max_years
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = SEED
	_session = LocalSession.create(settings, MatchSetup.load_library(GameMode.Value.STALKLEHEADS))
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)
	for _year: int in years:
		_session.set_ready(&"p0", true)
	_close_news()
	var company: CompanyState = _session.state().market.companies[0]
	_screen.market_tabs().show_company(company.id)
	return _screen.market_tabs().company_tab()


func _close_news() -> void:
	if _screen.news_panel() != null:
		_screen.news_panel().close()


func _bars(count: int) -> Array[PackedFloat32Array]:
	var values: PackedFloat32Array = []
	for index: int in count:
		values.append(float(index + 1))
	return [values]


func _captions(count: int) -> PackedStringArray:
	var captions: PackedStringArray = []
	for index: int in count:
		captions.append(str(index))
	return captions


# ------------------------------------------------------------ the widget

## The line along the bottom stops at the end of the latest year, not at the
## plot's right edge.
func test_the_bottom_line_stops_at_the_latest_year() -> void:
	var chart: DrawnChart = ChartScene.instantiate()
	add_child_autofree(chart)
	chart.size = Vector2(300, 120)
	chart.set_minimum_slots(10)
	chart.show_bars(_bars(2), PackedStringArray(), _captions(2), _captions(2))
	var plot: Rect2i = chart.plot_rect()
	assert_eq(chart.line_end_x(), plot.position.x + 2 * ChartGeometry.slot_width(10, plot))
	chart.show_bars(_bars(10), PackedStringArray(), _captions(10), _captions(10))
	assert_eq(chart.line_end_x(), plot.position.x + 10 * ChartGeometry.slot_width(10, plot), "a full chart: the last slot's edge")
	assert_true(chart.line_end_x() <= plot.end.x)


## `set_plot_bottom` raises the plot to the row asked for, never below where
## the captions allow.
func test_the_plot_bottom_can_be_set() -> void:
	var chart: DrawnChart = ChartScene.instantiate()
	add_child_autofree(chart)
	chart.size = Vector2(300, 120)
	var lowest: int = chart.plot_rect().end.y
	chart.set_plot_bottom(lowest - 3)
	assert_eq(chart.plot_rect().end.y, lowest - 3)
	chart.set_plot_bottom(lowest + 20)
	assert_eq(chart.plot_rect().end.y, lowest, "never below the captions' room")
	chart.set_plot_bottom(-1)
	assert_eq(chart.plot_rect().end.y, lowest)


## Without a minimum there is one slot per year, as before.
func test_a_chart_has_one_slot_per_year_by_default() -> void:
	var chart: DrawnChart = ChartScene.instantiate()
	add_child_autofree(chart)
	chart.show_bars(_bars(3), PackedStringArray(), _captions(3), _captions(3))
	assert_eq(chart.slot_count(), 3)


## A minimum above the years shown divides the plot into that many slots, and
## more years than the minimum take over again.
func test_a_minimum_holds_the_slots_until_the_years_pass_it() -> void:
	var chart: DrawnChart = ChartScene.instantiate()
	add_child_autofree(chart)
	chart.set_minimum_slots(11)
	chart.show_bars(_bars(2), PackedStringArray(), _captions(2), _captions(2))
	assert_eq(chart.slot_count(), 11, "kept across a new chart")
	chart.show_bars(_bars(15), PackedStringArray(), _captions(15), _captions(15))
	assert_eq(chart.slot_count(), 15)
	chart.set_minimum_slots(0)
	chart.show_bars(_bars(2), PackedStringArray(), _captions(2), _captions(2))
	assert_eq(chart.slot_count(), 2)


## Years fill from the left, so the empty slots are to the right of the last
## year, and resting the mouse there shows no tooltip.
func test_years_fill_from_the_left_and_empty_slots_have_no_tooltip() -> void:
	var chart: DrawnChart = ChartScene.instantiate()
	add_child_autofree(chart)
	chart.size = Vector2(300, 120)
	chart.set_minimum_slots(10)
	chart.show_bars(_bars(2), PackedStringArray(), _captions(2), _captions(2))
	var plot: Rect2i = chart.plot_rect()
	var first: int = ChartGeometry.slot_centre(0, 10, plot)
	var last_year: int = ChartGeometry.slot_centre(1, 10, plot)
	assert_lt(last_year, plot.position.x + plot.size.x / 4, "two years of ten sit in the left fifth")
	assert_ne(chart.get_tooltip(Vector2(first, plot.position.y + 5)), "")
	var empty: int = ChartGeometry.slot_centre(6, 10, plot)
	assert_eq(chart.get_tooltip(Vector2(empty, plot.position.y + 5)), "")


# ---------------------------------------------------------- the Company tab

## The span is the match's length, at most twenty years.
func test_the_span_is_the_match_at_most_twenty_years() -> void:
	var state: GameState = GameState.new()
	state.settings = GameSettings.new()
	state.settings.max_years = 10
	assert_eq(CompanyTab.chart_span_years(state), 10)
	state.settings.max_years = 40
	assert_eq(CompanyTab.chart_span_years(state), CompanyTab.CHART_YEARS_AT_MOST)
	assert_eq(CompanyTab.CHART_YEARS_AT_MOST, 20)


## Year 1 of a ten-year match: every chart from year 0 is laid out for eleven
## years, PRICE (from year 1) for ten, so a year is as wide as it will be at
## the end of the match.
func test_a_ten_year_match_lays_its_charts_out_for_the_whole_match() -> void:
	var tab: CompanyTab = _start(10, 1)
	for view: CompanyTab.View in [CompanyTab.View.SALES, CompanyTab.View.MARGIN, CompanyTab.View.PER_SHARE, CompanyTab.View.PE]:
		tab.select_view(view)
		assert_eq(tab.company_chart().captions().size(), 2, "years 0 and 1")
		assert_eq(tab.company_chart().slot_count(), 11, str(view))
	tab.select_view(CompanyTab.View.PRICE)
	assert_eq(tab.company_chart().captions().size(), 1, "year 1's candle")
	assert_eq(tab.company_chart().slot_count(), 10)


## The width of a year does not change as the match goes on.
func test_a_year_keeps_its_width_as_the_match_goes_on() -> void:
	var tab: CompanyTab = _start(10, 1)
	tab.select_view(CompanyTab.View.SALES)
	var early: int = tab.company_chart().slot_count()
	for _year: int in 4:
		_session.set_ready(&"p0", true)
	_close_news()
	assert_eq(tab.company_chart().captions().size(), 6, "years 0 to 5")
	assert_eq(tab.company_chart().slot_count(), early)


## A forty-year match lays its charts out for twenty years until it has played
## more, then fits every year.
func test_a_long_match_starts_at_twenty_years_and_then_grows() -> void:
	var tab: CompanyTab = _start(40, 1)
	tab.select_view(CompanyTab.View.MARGIN)
	assert_eq(tab.company_chart().slot_count(), CompanyTab.CHART_YEARS_AT_MOST + 1)
	for _year: int in 24:
		_session.set_ready(&"p0", true)
	_close_news()
	assert_eq(tab.company_chart().captions().size(), 26, "years 0 to 25")
	assert_eq(tab.company_chart().slot_count(), 26)


## On the real screen, the chart's bottom line is on the same pixel row as the
## line under the ledger's Total, for every chart.
func test_the_chart_lines_up_with_the_ledger() -> void:
	var tab: CompanyTab = _start(10, 5)
	_screen.size = Vector2(640, 360)
	var total: Control = tab.ledger().get_node("%Total")
	for view: CompanyTab.View in [CompanyTab.View.PRICE, CompanyTab.View.SALES, CompanyTab.View.MARGIN, CompanyTab.View.PER_SHARE, CompanyTab.View.PE]:
		tab.select_view(view)
		await wait_physics_frames(2)
		var chart: DrawnChart = tab.company_chart()
		var line_row: int = int(chart.global_position.y) + chart.plot_rect().end.y
		var underline_row: int = int(total.global_position.y + total.size.y) - 1
		assert_eq(line_row, underline_row, str(view))




## The Company tab's charts write their axes as text (D338), and every one is
## a whole number of text rows tall, so its top label sits on its top value.
func test_company_charts_have_text_axes() -> void:
	var tab: CompanyTab = _start(10, 5)
	_screen.size = Vector2(640, 360)
	for view: CompanyTab.View in [CompanyTab.View.PRICE, CompanyTab.View.SALES, CompanyTab.View.MARGIN, CompanyTab.View.PER_SHARE, CompanyTab.View.PE]:
		tab.select_view(view)
		await wait_physics_frames(2)
		var chart: DrawnChart = tab.company_chart()
		assert_true(chart.has_text_axes(), str(view))
		assert_eq(chart.plot_rect().size.y % ChartGeometry.LINE_HEIGHT, 0, str(view))
