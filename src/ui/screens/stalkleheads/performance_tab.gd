class_name PerformanceTab
extends VBoxContainer
## The PERFORMANCE tab of a StalkleHeads match (decisions.md D458): what the
## player's own stalks have cost, and what they have made or lost.
##
## Top to bottom: the player's return against the market's; a table of every
## stalk they have ever bought, or the same by industry (BY STALK, BY
## INDUSTRY); then net worth by year (or what was paid against what it was
## worth), what the stalks made each year, and a short SUMMARY.
##
## **Only the player's own figures.** Other players' travel with the match, as
## everything does (D105), but the board shows who holds a company and never how
## many (D103), so this never offers anybody else's.
##
## **A stalk sold out stays in the table**, with what it made: HELD is
## 0, and AVG PAID to % are blank. Every figure is `PerformanceReadouts`'; this only places them.
##
## The table shows `LIST_LINES` lines and scrolls; Total stays under it. A click
## on a stalk's line opens its company, as a line of the COMPANIES list does.


## A stalk's line was clicked.
signal company_requested(stalk_id: StringName)


const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")

## The returns along the top: four captions, each before its figure.
const RETURNS_WIDTHS: Array[int] = [10, 14, 7, 8, 7, 8, 11, 7]
const RETURNS_TIPS: Array[String] = [
	TermTips.NET_WORTH, TermTips.RETURN, TermTips.MARKET_RETURN, TermTips.RETURN_DIFFERENCE,
]

## The two tables' columns, in characters. From COST on they are the same ones
## in the same widths (`_fill_figures`), so the first of them is all that
## differs.
const FIGURE_HEADINGS: Array[String] = [
	"COST", "WORTH", "GAIN", "%", "SOLD", "DIV", "THIS YR", "TOTAL", "WEIGHT",
]
const FIGURE_WIDTHS: Array[int] = [10, 10, 10, 7, 9, 8, 10, 10, 8]
const FIGURE_TIPS: Array[String] = [
	TermTips.COST, TermTips.STALKS_VALUE, TermTips.GAIN, TermTips.GAIN_PERCENT, TermTips.SOLD_GAIN,
	TermTips.DIVIDENDS_RECEIVED, TermTips.TOTAL_THIS_YEAR, TermTips.TOTAL_MADE, TermTips.WEIGHT,
]
const STALK_HEADINGS: Array[String] = ["SYM", "HELD", "AVG PAID"]
const STALK_WIDTHS: Array[int] = [6, 6, 10]
const STALK_TIPS: Array[String] = [TermTips.SYM, TermTips.HELD, TermTips.AVERAGE_PAID]
const INDUSTRY_HEADINGS: Array[String] = ["INDUSTRY"]
const INDUSTRY_WIDTHS: Array[int] = [22]
const INDUSTRY_TIPS: Array[String] = [TermTips.INDUSTRY_LINES]

## The most characters a gain or a return in percent takes, sign and all: five
## and the percent sign, "+9999%", before it is shortened.
const PERCENT_ROOM: int = 6

## Where WORTH is among the shared columns: what both tables open sorted by.
const WORTH_FIGURE: int = 1

## A line of a ruled table is a text line and the rule under it.
const LINE_HEIGHT: int = ChartGeometry.LINE_HEIGHT + 1

## The lines the table shows before it scrolls. Total under them is drawn as
## the next one, so the stripes keep alternating.
const LIST_LINES: int = 6

## The heads of the three blocks under the table are one height, a button's,
## so the charts and the summary start level.
const HEAD_HEIGHT: int = ChartGeometry.LINE_HEIGHT + CellRow.ROW_PADDING

## The summary's columns: a caption, a stalk, a figure.
const FACT_WIDTHS: Array[int] = [15, 7, 11]
const FACT_ALIGNS: Array[int] = [CellRow.LEFT, CellRow.LEFT, CellRow.RIGHT]

enum Fact { LARGEST, INDUSTRIES, BEST, WORST, INTEREST }

const FACT_CAPTIONS: Dictionary[Fact, String] = {
	Fact.LARGEST: "Largest",
	Fact.INDUSTRIES: "Industries",
	Fact.BEST: "Best",
	Fact.WORST: "Worst",
	Fact.INTEREST: "Interest paid",
}
const FACT_TIPS: Dictionary[Fact, String] = {
	Fact.LARGEST: TermTips.LARGEST_HOLDING,
	Fact.INDUSTRIES: TermTips.INDUSTRIES_HELD,
	Fact.BEST: TermTips.BEST_STALK,
	Fact.WORST: TermTips.WORST_STALK,
	Fact.INTEREST: TermTips.INTEREST_PAID,
}


var _context: TradeContext
var _stalk_rows: Dictionary[StringName, CellRow] = {}
var _industry_rows: Dictionary[StringName, CellRow] = {}
var _fact_rows: Dictionary[Fact, CellRow] = {}
var _stalk_sort: TableSort
var _industry_sort: TableSort

@onready var _returns: CellRow = %Returns
@onready var _by_stalk: Button = %ByStalk
@onready var _by_industry: Button = %ByIndustry
@onready var _stalk_table: VBoxContainer = %StalkTable
@onready var _stalk_header: CellRow = %StalkHeader
@onready var _stalk_scroll: ScrollContainer = %StalkScroll
@onready var _stalk_list: VBoxContainer = %StalkList
@onready var _stalk_none: Label = %StalkNone
@onready var _stalk_total: CellRow = %StalkTotal
@onready var _industry_table: VBoxContainer = %IndustryTable
@onready var _industry_header: CellRow = %IndustryHeader
@onready var _industry_scroll: ScrollContainer = %IndustryScroll
@onready var _industry_list: VBoxContainer = %IndustryList
@onready var _industry_none: Label = %IndustryNone
@onready var _industry_total: CellRow = %IndustryTotal
@onready var _worth_buttons: HBoxContainer = %WorthButtons
@onready var _net_worth_button: Button = %NetWorth
@onready var _paid_button: Button = %PaidWorth
@onready var _worth_chart: DrawnChart = %WorthChart
@onready var _gains_title: Label = %GainsTitle
@onready var _gains_chart: DrawnChart = %GainsChart
@onready var _summary_title: Label = %SummaryTitle
@onready var _facts: VBoxContainer = %Facts


func _ready() -> void:
	_set_up_returns()
	_stalk_sort = _set_up_table(_stalk_header, STALK_WIDTHS, STALK_HEADINGS, STALK_TIPS)
	_industry_sort = _set_up_table(_industry_header, INDUSTRY_WIDTHS, INDUSTRY_HEADINGS, INDUSTRY_TIPS)
	_stalk_header.cell_pressed.connect(_on_stalk_header_cell_pressed)
	_industry_header.cell_pressed.connect(_on_industry_header_cell_pressed)
	_configure_line(_stalk_total, STALK_WIDTHS)
	_configure_line(_industry_total, INDUSTRY_WIDTHS)
	for total: CellRow in [_stalk_total, _industry_total]:
		total.show_as_line(LIST_LINES)
	for scroll: ScrollContainer in [_stalk_scroll, _industry_scroll]:
		scroll.custom_minimum_size.y = LIST_LINES * LINE_HEIGHT

	_set_up_choice(_by_stalk, _by_industry)
	_by_stalk.pressed.connect(_on_by_stalk_pressed)
	_by_industry.pressed.connect(_on_by_industry_pressed)
	_set_up_choice(_net_worth_button, _paid_button)
	_net_worth_button.pressed.connect(_on_net_worth_pressed)
	_paid_button.pressed.connect(_on_paid_pressed)
	_net_worth_button.tooltip_text = TermTips.fit(TermTips.NET_WORTH_CHART)
	_paid_button.tooltip_text = TermTips.fit(TermTips.PAID_CHART)
	_gains_title.tooltip_text = TermTips.fit(TermTips.STALK_GAINS_CHART)

	for head: Control in [_worth_buttons, _gains_title, _summary_title]:
		head.custom_minimum_size.y = HEAD_HEIGHT
	for chart: DrawnChart in [_worth_chart, _gains_chart]:
		chart.set_text_axes(true)
	for fact: Fact in FACT_CAPTIONS:
		_add_fact(fact)


## Redraws everything for the player `context` is about.
func refresh(context: TradeContext) -> void:
	_context = context
	if context.player == null:
		return
	_refresh_returns()
	_refresh_stalks()
	_refresh_industries()
	_refresh_charts()
	_refresh_facts()


# ------------------------------------------------------------ setting up

func _set_up_returns() -> void:
	var aligns: Array[int] = []
	aligns.resize(RETURNS_WIDTHS.size())
	aligns.fill(CellRow.LEFT)
	_returns.configure(RETURNS_WIDTHS, aligns)
	_returns.show_as_row()
	for index: int in RETURNS_TIPS.size():
		_returns.set_cell_variation(index * 2, &"Faint")
		_returns.set_cell_tooltip(index * 2, RETURNS_TIPS[index])


## A table's heading line, sorted by WORTH, largest first, and its sort. Every
## column but the first is a figure.
func _set_up_table(
	header: CellRow, widths: Array[int], headings: Array[String], tips: Array[String],
) -> TableSort:
	_configure_line(header, widths)
	var captions: Array[String] = headings + FIGURE_HEADINGS
	var meanings: Array[String] = tips + FIGURE_TIPS
	header.show_as_header(PackedStringArray(captions))
	var figures: Array[int] = []
	for index: int in captions.size():
		header.set_cell_sortable(index, meanings[index])
		if index > 0:
			figures.append(index)
	var sort: TableSort = TableSort.new(figures)
	sort.press(widths.size() + WORTH_FIGURE)
	header.show_sort(sort.column, sort.descending)
	return sort


## `widths` and then the shared figure columns, the first left-aligned.
func _configure_line(row: CellRow, widths: Array[int]) -> void:
	var all: Array[int] = widths + FIGURE_WIDTHS
	var aligns: Array[int] = []
	aligns.resize(all.size())
	aligns.fill(CellRow.RIGHT)
	aligns[0] = CellRow.LEFT
	row.configure(all, aligns)


## Two buttons of which one is always down, `first` to begin with.
func _set_up_choice(first: Button, second: Button) -> void:
	var group: ButtonGroup = ButtonGroup.new()
	first.button_group = group
	second.button_group = group
	first.set_pressed_no_signal(true)


func _add_fact(fact: Fact) -> void:
	var row: CellRow = CellRowScene.instantiate()
	_facts.add_child(row)
	row.configure(FACT_WIDTHS, FACT_ALIGNS)
	row.show_as_line(row.get_index())
	row.set_cell(0, FACT_CAPTIONS[fact])
	row.set_cell_variation(0, &"Faint")
	row.set_cell_tooltip(0, FACT_TIPS[fact])
	_fact_rows[fact] = row


# ----------------------------------------------------------- the top line

func _refresh_returns() -> void:
	var player: PlayerState = _context.player
	var mine: float = PerformanceReadouts.return_percent(player, _context.state)
	var market: float = PerformanceReadouts.market_return_percent(_context.state)
	# Of the two as shown, so the line adds up.
	var difference: float = float(roundi(mine) - roundi(market))
	_returns.set_texts([
		"NET WORTH", Palette.short_money(player.net_worth, RETURNS_WIDTHS[1] - 1),
		"RETURN", Palette.short_percent_change(mine, PERCENT_ROOM),
		"MARKET", Palette.short_percent_change(market, PERCENT_ROOM),
		"DIFFERENCE", Palette.short_percent_change(difference, PERCENT_ROOM),
	])
	_returns.set_cell_colour(3, Palette.for_percent(mine))
	_returns.set_cell_colour(5, Palette.for_percent(market))
	_returns.set_cell_colour(7, Palette.for_percent(difference))
	_show_whole(_returns, 1, Palette.format_money(player.net_worth))
	_show_whole(_returns, 3, Palette.format_percent_change(mine))
	_show_whole(_returns, 5, Palette.format_percent_change(market))
	_show_whole(_returns, 7, Palette.format_percent_change(difference))


# ------------------------------------------------------------- the tables

func _refresh_stalks() -> void:
	var player: PlayerState = _context.player
	var state: GameState = _context.state
	var ids: Array[StringName] = []
	var values: Array[Array] = []
	for stalk_id: StringName in player.records:
		var stalk: StalkState = state.stalk_by_id(stalk_id)
		if stalk == null:
			continue
		var figures: PerformanceReadouts.Figures = PerformanceReadouts.of_stalk(player, state, stalk_id)
		var row: CellRow = _stalk_rows.get(stalk_id)
		if row == null:
			row = _add_line(_stalk_list, STALK_WIDTHS)
			row.key = stalk_id
			row.set_clickable(true)
			row.pressed.connect(_on_stalk_line_pressed)
			_stalk_rows[stalk_id] = row
		var ticker: String = String(stalk.definition.ticker)
		row.set_cell(0, ticker)
		row.set_cell_tooltip(0, stalk.definition.display_name)
		row.set_cell(1, Palette.short_number(figures.held, STALK_WIDTHS[1] - 1))
		_show_whole(row, 1, "%d stalks" % figures.held, str(figures.held))
		# To a tenth of a dollar. No price is above the split line, so it fits.
		var average_text: String = ""
		if figures.is_open():
			average_text = Palette.format_decimal(figures.average_cost(), 1)
		row.set_cell(2, average_text)
		_fill_figures(row, STALK_WIDTHS.size(), figures)
		ids.append(stalk_id)
		values.append([ticker, figures.held, figures.average_cost()] + _sort_values(figures))
	_drop_missing(_stalk_rows, ids)
	_put_in_order(_stalk_rows, _stalk_list, ids, _stalk_sort.order(values))
	_stalk_none.visible = ids.is_empty()
	_stalk_list.visible = not ids.is_empty()
	_stalk_total.set_cell(0, "Total")
	_fill_figures(_stalk_total, STALK_WIDTHS.size(), PerformanceReadouts.of_everything(player, state))


## A line an industry, and one each for the fund and the bond, which belong to
## none; only those the player has ever bought from.
func _refresh_industries() -> void:
	var player: PlayerState = _context.player
	var state: GameState = _context.state
	var ids: Array[StringName] = []
	var values: Array[Array] = []
	for industry: IndustryState in state.market.industries:
		var group: PerformanceReadouts.Figures = PerformanceReadouts.of_industry(player, state, industry.id)
		if group != null:
			_refresh_industry(industry.id, industry.definition.display_name, group)
			ids.append(industry.id)
			values.append([industry.definition.display_name] + _sort_values(group))
	for stalk_id: StringName in [EarningsMarket.INDEX_ID, EarningsMarket.BOND_ID]:
		var figures: PerformanceReadouts.Figures = PerformanceReadouts.of_stalk(player, state, stalk_id)
		if figures == null:
			continue
		# The bond's short name, as on the MARKET tab (D397).
		var caption: String = "BERRY BONDS"
		if stalk_id == EarningsMarket.INDEX_ID:
			caption = state.stalk_by_id(stalk_id).definition.display_name
		_refresh_industry(stalk_id, caption, figures)
		ids.append(stalk_id)
		values.append([caption] + _sort_values(figures))
	_drop_missing(_industry_rows, ids)
	_put_in_order(_industry_rows, _industry_list, ids, _industry_sort.order(values))
	_industry_none.visible = ids.is_empty()
	_industry_list.visible = not ids.is_empty()
	_industry_total.set_cell(0, "Total")
	_fill_figures(_industry_total, INDUSTRY_WIDTHS.size(), PerformanceReadouts.of_everything(player, state))


func _refresh_industry(id: StringName, caption: String, figures: PerformanceReadouts.Figures) -> void:
	var row: CellRow = _industry_rows.get(id)
	if row == null:
		row = _add_line(_industry_list, INDUSTRY_WIDTHS)
		row.key = id
		_industry_rows[id] = row
	row.set_cell(0, caption)
	_fill_figures(row, INDUSTRY_WIDTHS.size(), figures)


func _add_line(list: VBoxContainer, widths: Array[int]) -> CellRow:
	var row: CellRow = CellRowScene.instantiate()
	list.add_child(row)
	_configure_line(row, widths)
	return row


## Frees the lines of anything no longer listed: another player's, say.
func _drop_missing(rows: Dictionary[StringName, CellRow], ids: Array[StringName]) -> void:
	for id: StringName in rows.keys():
		if not ids.has(id):
			rows[id].queue_free()
			rows[id].get_parent().remove_child(rows[id])
			rows.erase(id)


func _put_in_order(
	rows: Dictionary[StringName, CellRow], list: VBoxContainer, ids: Array[StringName], order: Array[int],
) -> void:
	for position: int in order.size():
		var row: CellRow = rows[ids[order[position]]]
		list.move_child(row, position)
		row.show_as_line(position)


## The columns both tables have, from cell `first` on.
func _fill_figures(row: CellRow, first: int, figures: PerformanceReadouts.Figures) -> void:
	# COST to % are about what is still held, so they are blank once it is not.
	if figures.is_open():
		_set_money(row, first, 0, figures.cost)
		_set_money(row, first, 1, figures.worth)
		_set_change(row, first, 2, figures.gain())
		var percent: float = figures.gain_percent()
		row.set_cell(first + 3, Palette.short_percent_change(percent, PERCENT_ROOM))
		_show_whole(row, first + 3, Palette.format_percent_change(percent))
		row.set_cell_colour(first + 3, Palette.for_change(figures.gain()))
	else:
		for blank: int in 4:
			_set_blank(row, first + blank)
	if figures.sold_gain != 0:
		_set_change(row, first, 4, figures.sold_gain)
	else:
		_set_blank(row, first + 4)
	if figures.dividends != 0:
		_set_money(row, first, 5, figures.dividends)
	else:
		_set_blank(row, first + 5)
	_set_change(row, first, 6, figures.last_year)
	_set_change(row, first, 7, figures.total())
	var weight: float = PerformanceReadouts.weight_percent(_context.player, _context.state, figures.worth)
	row.set_cell(first + 8, Palette.format_percent(weight))


func _set_money(row: CellRow, first: int, column: int, amount: int) -> void:
	row.set_cell(first + column, Palette.short_money(amount, FIGURE_WIDTHS[column] - 1))
	_show_whole(row, first + column, Palette.format_money(amount))


func _set_change(row: CellRow, first: int, column: int, amount: int) -> void:
	row.set_cell(first + column, Palette.short_money_change(amount, FIGURE_WIDTHS[column] - 1))
	row.set_cell_colour(first + column, Palette.for_change(amount))
	_show_whole(row, first + column, Palette.format_money_change(amount))


func _set_blank(row: CellRow, index: int) -> void:
	row.set_cell(index, "")
	row.set_cell_tooltip(index, "")


## A figure cut short gives the whole of it on its hover (D371); one that
## fits, and so reads `exact`, has none. `exact` is `whole` unless given.
func _show_whole(row: CellRow, index: int, whole: String, exact: String = whole) -> void:
	if row.cell_text(index) == exact:
		row.set_cell_tooltip(index, "")
	else:
		row.set_cell_tooltip(index, whole)


## What the shared columns sort by; a blank sorts last.
func _sort_values(figures: PerformanceReadouts.Figures) -> Array:
	var values: Array = [null, null, null, PerformanceReadouts.NONE, null, null]
	if figures.is_open():
		values = [figures.cost, figures.worth, figures.gain(), figures.gain_percent(), null, null]
	if figures.sold_gain != 0:
		values[4] = figures.sold_gain
	if figures.dividends != 0:
		values[5] = figures.dividends
	return values + [figures.last_year, figures.total(), figures.worth]


# ------------------------------------------------------------- the charts

func _refresh_charts() -> void:
	var player: PlayerState = _context.player
	var state: GameState = _context.state
	if state.year <= 0:
		_worth_chart.show_message(CompanyTab.NO_YEARS_YET)
		_gains_chart.show_message(CompanyTab.NO_YEARS_YET)
		return
	var paid_view: bool = _paid_button.button_pressed
	var market: Array[float] = PerformanceReadouts.market_worths(state)
	var captions: PackedStringArray = []
	var worth_tips: PackedStringArray = []
	var gain_tips: PackedStringArray = []
	var first_line: PackedFloat32Array = []
	var second_line: PackedFloat32Array = []
	var gains: PackedFloat32Array = []
	var names: PackedStringArray = ["You", "Market"]
	if paid_view:
		names = ["Worth", "Paid"]
	for index: int in market.size():
		var year: int = index + 1
		var stalks: YearResult.StalksYear = PerformanceReadouts.stalks_year_in(player, state, year)
		var first: int = PerformanceReadouts.net_worth_in(player, state, year)
		var second: int = roundi(market[index])
		if paid_view:
			first = stalks.worth
			second = stalks.cost
		first_line.append(float(first))
		second_line.append(float(second))
		gains.append(float(stalks.gain))
		captions.append(str(year))
		worth_tips.append("Year %d\n%s %s\n%s %s" % [
			year, names[0], Palette.format_money(first), names[1], Palette.format_money(second),
		])
		var dividends: int = PerformanceReadouts.dividends_in(player, state, year)
		gain_tips.append("Year %d\nPrices %s\nDividends %s\nTotal %s" % [
			year, Palette.format_money_change(stalks.gain - dividends),
			Palette.format_money_change(dividends), Palette.format_money_change(stalks.gain),
		])
	var lines: Array[PackedFloat32Array] = [first_line, second_line]
	var span: int = CompanyTab.chart_span_years(state)
	_worth_chart.set_minimum_slots(span)
	_worth_chart.show_lines(lines, names, captions, worth_tips)
	_gains_chart.set_minimum_slots(span)
	_gains_chart.show_signed_bars(gains, captions, gain_tips)


# ------------------------------------------------------------ the summary

func _refresh_facts() -> void:
	var player: PlayerState = _context.player
	var state: GameState = _context.state
	var largest: StringName = PerformanceReadouts.largest_holding(player, state)
	var largest_name: String = "Cash"
	var amount: int = player.cash
	if not largest.is_empty():
		largest_name = _ticker(largest)
		amount = PerformanceRules.worth_of(player, state, largest)
	var weight: float = PerformanceReadouts.weight_percent(player, state, amount)
	_show_fact(Fact.LARGEST, largest_name, Palette.format_percent(weight))
	_show_fact(Fact.INDUSTRIES, "", "%d of %d" % [
		PerformanceReadouts.industries_held(player, state), state.market.industries.size(),
	])
	_show_extreme(Fact.BEST, PerformanceReadouts.best_stalk(player, state))
	_show_extreme(Fact.WORST, PerformanceReadouts.worst_stalk(player, state))
	# Only for somebody who has borrowed.
	var interest: int = PerformanceReadouts.interest_paid(player, state)
	_fact_rows[Fact.INTEREST].visible = interest > 0
	_show_fact_change(Fact.INTEREST, "", -interest)


func _show_extreme(fact: Fact, stalk_id: StringName) -> void:
	if stalk_id.is_empty():
		_show_fact(fact, "", Palette.NO_FIGURE)
		return
	var figures: PerformanceReadouts.Figures = PerformanceReadouts.of_stalk(
		_context.player, _context.state, stalk_id
	)
	_show_fact_change(fact, _ticker(stalk_id), figures.total())


func _show_fact(fact: Fact, what: String, figure: String) -> void:
	var row: CellRow = _fact_rows[fact]
	row.set_cell(1, what)
	row.set_cell(2, figure)
	row.set_cell_colour(2, Palette.TEXT)
	row.set_cell_tooltip(2, "")


func _show_fact_change(fact: Fact, what: String, amount: int) -> void:
	_show_fact(fact, what, Palette.short_money_change(amount, FACT_WIDTHS[2] - 1))
	_fact_rows[fact].set_cell_colour(2, Palette.for_change(amount))
	_show_whole(_fact_rows[fact], 2, Palette.format_money_change(amount))


func _ticker(stalk_id: StringName) -> String:
	return String(_context.state.stalk_by_id(stalk_id).definition.ticker)


# ----------------------------------------------------------- the handlers

func _on_stalk_header_cell_pressed(index: int) -> void:
	_stalk_sort.press(index)
	_stalk_header.show_sort(_stalk_sort.column, _stalk_sort.descending)
	if _context != null and _context.player != null:
		_refresh_stalks()


func _on_industry_header_cell_pressed(index: int) -> void:
	_industry_sort.press(index)
	_industry_header.show_sort(_industry_sort.column, _industry_sort.descending)
	if _context != null and _context.player != null:
		_refresh_industries()


func _on_stalk_line_pressed(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)


func _on_by_stalk_pressed() -> void:
	_show_table(false)


func _on_by_industry_pressed() -> void:
	_show_table(true)


func _show_table(by_industry: bool) -> void:
	_stalk_table.visible = not by_industry
	_industry_table.visible = by_industry


func _on_net_worth_pressed() -> void:
	_redraw_charts()


func _on_paid_pressed() -> void:
	_redraw_charts()


func _redraw_charts() -> void:
	if _context != null and _context.player != null:
		_refresh_charts()


# ------------------------------------------------------------ for tests

func returns_line() -> CellRow:
	return _returns


func by_industry_button() -> Button:
	return _by_industry


func by_stalk_button() -> Button:
	return _by_stalk


func paid_button() -> Button:
	return _paid_button


func stalk_header() -> CellRow:
	return _stalk_header


func industry_header() -> CellRow:
	return _industry_header


func stalk_total() -> CellRow:
	return _stalk_total


func industry_total() -> CellRow:
	return _industry_total


func stalk_row(stalk_id: StringName) -> CellRow:
	return _stalk_rows.get(stalk_id)


func industry_row(id: StringName) -> CellRow:
	return _industry_rows.get(id)


func stalk_order() -> Array[StringName]:
	return _order_of(_stalk_list)


func industry_order() -> Array[StringName]:
	return _order_of(_industry_list)


func fact_row(fact: Fact) -> CellRow:
	return _fact_rows[fact]


func worth_chart() -> DrawnChart:
	return _worth_chart


func gains_chart() -> DrawnChart:
	return _gains_chart


func _order_of(list: VBoxContainer) -> Array[StringName]:
	var ids: Array[StringName] = []
	for child: Node in list.get_children():
		ids.append((child as CellRow).key)
	return ids
