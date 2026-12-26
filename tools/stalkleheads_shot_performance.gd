extends Node
## The cost basis MOCKUP pass of tools/stalkleheads_shot.gd: a PERFORMANCE tab
## and the longer hover on a holding, built out of the game's own table and
## chart widgets inside the running game. **Nothing in `src/` has either yet.**
##
## The figures are real: this plays a seeded match, buys and sells, and keeps
## what was paid itself (`_trade`, `_advance`), following the rules in the cost basis plan.
## It checks that they add up and prints the result.
##
## From the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     & $g --path . res://tools/stalkleheads_shot.tscn -- --performance "$env:TEMP\stalks_perf"
##
## Writes `performance` (and `_outlined`, every column framed), `paid` (the
## chart switched to PAID VS WORTH), `industries` (the table switched to BY
## INDUSTRY, and `_outlined`), `industries_bar` (the same with a bar beside each
## weight) and `hover`. `--case NAME` plays another match:
## `long` holds every stalk with every figure a thousand times larger,
## `borrow` buys on margin, `one` only ever buys one stalk, `empty` buys none.

const AuditScript: GDScript = preload("res://tools/stalkleheads_shot_audit.gd")
const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")
const ChartScene: PackedScene = preload("res://src/ui/widgets/drawn_chart.tscn")

const HEADINGS: PackedStringArray = [
	"SYM", "HELD", "AVG PAID", "COST", "WORTH", "GAIN", "%", "SOLD", "DIV", "THIS YR", "TOTAL", "WEIGHT",
]
const WIDTHS: Array[int] = [6, 6, 10, 10, 10, 10, 7, 9, 8, 10, 10, 8]
const INDUSTRY_HEADINGS: PackedStringArray = [
	"INDUSTRY", "COST", "WORTH", "GAIN", "%", "SOLD", "DIV", "THIS YR", "TOTAL", "WEIGHT",
]
const INDUSTRY_WIDTHS: Array[int] = [22, 10, 10, 10, 7, 9, 8, 10, 10, 8]

## The other way to draw BY INDUSTRY: a bar beside each weight, under one
## heading, as MARKET SHARE is on the INDUSTRIES tab. No room is then left for
## SOLD and DIV.
const BAR_HEADINGS: PackedStringArray = [
	"INDUSTRY", "COST", "WORTH", "GAIN", "%", "THIS YR", "TOTAL", "WEIGHT", "",
]
const BAR_WIDTHS: Array[int] = [22, 10, 10, 10, 7, 10, 10, 6, 11]
const BAR_WEIGHT: int = 7

## How many cells the weight's bar may take, at 100%.
const BAR_CELLS: int = 10

const LAST_YEAR: int = 8

## The table shows six lines, 13 pixels each, and scrolls. Total under them is
## drawn as the seventh, so the stripes keep alternating.
const LIST_LINES: int = 6
const LIST_HEIGHT: int = LIST_LINES * 13

## The facts beside the charts: a caption, a stalk, a figure.
const FACT_WIDTHS: Array[int] = [15, 7, 11]


## What one line of either table adds up: a stalk, an industry, the total.
class Figures:
	extends RefCounted
	var cost: int = 0
	var worth: int = 0
	var sold: int = 0
	var paid_out: int = 0
	var this_year: int = 0

	func gain() -> int:
		return worth - cost

	func total() -> int:
		return gain() + sold + paid_out

	func add(other: Figures) -> void:
		cost += other.cost
		worth += other.worth
		sold += other.sold
		paid_out += other.paid_out
		this_year += other.this_year


var stage: Stage
var out_dir: String = ""
var case: String = "normal"
var times: int = 1

## What was paid, by stalk: cost of those held, gain from sales, dividends.
var _cost: Dictionary[StringName, int] = {}
var _sold: Dictionary[StringName, int] = {}
var _paid_out: Dictionary[StringName, int] = {}
var _money_in: int = 0
var _money_out: int = 0
var _total_by_year: Array[int] = []
var _cost_by_year: PackedFloat32Array = []
var _worth_by_year: PackedFloat32Array = []
var _this_year: Dictionary[StringName, int] = {}
var _interest: int = 0

var _session: GameSession
var _state: GameState
var _me: PlayerState
var _shots: Node
var _header: CellRow
var _rows: Array[CellRow] = []
var _page: VBoxContainer
var _bar: bool = false


func run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	if case == "long":
		times = 1000
	_shots = AuditScript.new()
	_shots.set("stage", stage)
	_shots.set("out_dir", out_dir)
	add_child(_shots)
	await _shots.call("_settle")
	var screen: GameplayScreen = stage.game().current_screen() as GameplayScreen
	_session = stage.game().session()
	_state = _session.state()
	_me = _state.player_by_id(_session.local_player_id())
	_advance()
	while _state.year < LAST_YEAR:
		_trade_for_the_year()
		_advance()
	_check()
	screen.news_panel().close()
	var tabs: MarketTabs = screen.market_tabs()
	tabs.select_tab(MarketTabs.Tab.EXCHANGE)
	await _hover_shot(screen)
	_open_tab(tabs)
	await _page_shot(screen, "performance", false, false)
	await _page_shot(screen, "paid", false, true)
	await _page_shot(screen, "industries", true, false)
	_bar = true
	await _page_shot(screen, "industries_bar", true, false)
	get_tree().quit()


# ------------------------------------------------------------- the match

func _trade_for_the_year() -> void:
	var c: Array[CompanyState] = _state.market.companies
	if case == "empty":
		return
	if case == "one":
		if _state.year == 1:
			_trade(c[9].id, 40)
		return
	if case == "long":
		if _state.year == 1:
			for row: StalkState in _state.stalks:
				_trade(row.id, 3)
		return
	if case == "borrow" and _state.year == 1:
		_trade(c[9].id, 100)
	match _state.year:
		1:
			_trade(c[0].id, 15)
			_trade(c[3].id, 10)
			_trade(c[7].id, 12)
			_trade(EarningsMarket.BOND_ID, 10)
		2:
			_trade(EarningsMarket.INDEX_ID, 10)
			_trade(c[9].id, 10)
		3:
			_trade(c[0].id, 10)
			_trade(c[3].id, -_me.shares_of(c[3].id))
		5:
			@warning_ignore("integer_division")
			var half: int = _me.shares_of(c[7].id) / 2
			_trade(c[7].id, -half)
			_trade(c[12].id, 15)


## A buy, or a sale when `count` is negative, booked only if it was allowed.
func _trade(stalk_id: StringName, count: int) -> void:
	var held: int = _me.shares_of(stalk_id)
	var price: int = _state.stalk_by_id(stalk_id).price
	if count > 0:
		_session.request_buy(_me.id, stalk_id, count, true)
		if _me.shares_of(stalk_id) == held + count:
			_cost[stalk_id] = _cost.get(stalk_id, 0) + price * count
			_money_in += price * count
	elif count < 0:
		_session.request_sell(_me.id, stalk_id, -count)
		if _me.shares_of(stalk_id) == held + count:
			@warning_ignore("integer_division")
			var part: int = _cost[stalk_id] * -count / held
			_cost[stalk_id] -= part
			_sold[stalk_id] = _sold.get(stalk_id, 0) - price * count - part
			_money_out -= price * count


func _advance() -> void:
	var before: Dictionary[StringName, int] = {}
	for stalk_id: StringName in _cost:
		before[stalk_id] = _figures(stalk_id).total()
	_session.set_ready(_me.id, true)
	var result: EarningsYearResult = _state.latest_result() as EarningsYearResult
	for stalk_id: StringName in _cost.keys():
		var held: int = _me.shares_of(stalk_id)
		if held == 0:
			_sold[stalk_id] = _sold.get(stalk_id, 0) - _cost[stalk_id]
			_cost[stalk_id] = 0
		var paid: int = DividendRules.paid_on(held, result.dividend_tenths.get(stalk_id, 0))
		_paid_out[stalk_id] = _paid_out.get(stalk_id, 0) + paid
		_money_out += paid
	var all: Figures = Figures.new()
	for stalk_id: StringName in _cost:
		_this_year[stalk_id] = _figures(stalk_id).total() - before[stalk_id]
		all.add(_figures(stalk_id))
	for change: MarginYearChange in result.margin_changes:
		if change.player_id == _me.id:
			_interest += change.interest_added
	_total_by_year.append(all.total())
	_cost_by_year.append(float(all.cost * times))
	_worth_by_year.append(float(all.worth * times))


func _worth(stalk_id: StringName) -> int:
	return _me.shares_of(stalk_id) * _state.stalk_by_id(stalk_id).price


func _figures(stalk_id: StringName) -> Figures:
	var figures: Figures = Figures.new()
	figures.cost = _cost[stalk_id]
	figures.worth = _worth(stalk_id)
	figures.sold = _sold.get(stalk_id, 0)
	figures.paid_out = _paid_out.get(stalk_id, 0)
	figures.this_year = _this_year.get(stalk_id, 0)
	return figures


func _sum() -> Figures:
	var all: Figures = Figures.new()
	for stalk_id: StringName in _cost:
		all.add(_figures(stalk_id))
	return all


func _check() -> void:
	var all: Figures = _sum()
	print("total %d; money out + worth - money in %d; net worth less starting cash, plus interest %d; interest %d, owed %d" % [
		all.total(), _money_out + all.worth - _money_in,
		_me.net_worth - _state.settings.starting_cash + _interest, _interest, _me.margin_owed,
	])


## Starting cash put in the fund when trading opened, its dividends put back in.
func _market_line() -> PackedFloat32Array:
	var worth: float = float(_state.settings.starting_cash)
	var line: PackedFloat32Array = [worth]
	for year: int in range(2, _state.year + 1):
		var result: EarningsYearResult = MarketReadouts.result_for_year(_state, year)
		var change: StalkYearChange = result.change_for(EarningsMarket.INDEX_ID)
		var units: float = 2.0 if change.did_split else 1.0
		var owed: float = float(result.dividend_tenths.get(EarningsMarket.INDEX_ID, 0)) / float(DividendRules.TENTHS)
		worth *= units * (float(change.price_after) + owed) / float(change.price_before)
		line.append(worth)
	return line


# -------------------------------------------------------------- the page

func _open_tab(tabs: MarketTabs) -> void:
	var strip: HBoxContainer = tabs.get_node("%TabStrip")
	var button: Button = _button(strip, "PERFORMANCE", true)
	strip.move_child(button, tabs.tab_button(MarketTabs.Tab.COMPANY).get_index() + 1)
	tabs.select_tab(MarketTabs.Tab.MARKET)
	tabs.tab_button(MarketTabs.Tab.MARKET).button_group = null
	tabs.tab_button(MarketTabs.Tab.MARKET).set_pressed_no_signal(false)
	tabs.market_tab().visible = false
	_page = _box(&"TightVBox")
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.market_tab().get_parent().add_child(_page)


## Builds the page one way and saves it, then again with its columns framed.
func _page_shot(screen: Control, view: String, by_industry: bool, paid: bool) -> void:
	for child: Node in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	_rows.clear()
	_header = null
	_add_summary(by_industry)
	if by_industry:
		_add_industries()
	else:
		_add_stalks()
	_page.add_child(Dividers.major())
	_add_lower(paid)
	await _shots.call("_shot", screen, view)
	var headings: PackedStringArray = HEADINGS
	if _bar:
		headings = BAR_HEADINGS
	elif by_industry:
		headings = INDUSTRY_HEADINGS
	for index: int in headings.size():
		if not _header.heading_fits(index):
			print("HEADING DOES NOT FIT: ", headings[index])
		for row: CellRow in _rows:
			if row.cell_overflows(index):
				print("CELL OVERFLOWS: ", headings[index], " in ", row.line_text())
	if paid:
		return
	var frames: Array[ReferenceRect] = _outline(screen, headings.size())
	await _shots.call("_shot", screen, view + "_outlined")
	for frame: ReferenceRect in frames:
		screen.remove_child(frame)
		frame.queue_free()


func _button(parent: Container, caption: String, on: bool) -> Button:
	var button: Button = Button.new()
	button.text = caption
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	parent.add_child(button)
	button.set_pressed_no_signal(on)
	return button


func _add_summary(by_industry: bool) -> void:
	var market: PackedFloat32Array = _market_line()
	var start: float = float(_state.settings.starting_cash)
	var mine: float = (float(_me.net_worth) - start) * 100.0 / start
	var theirs: float = (market[market.size() - 1] - start) * 100.0 / start
	var line: HBoxContainer = HBoxContainer.new()
	_page.add_child(line)
	var row: CellRow = CellRowScene.instantiate()
	line.add_child(row)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.configure([10, 14, 7, 8, 7, 8, 11, 6])
	row.show_as_row()
	row.set_texts([
		"NET WORTH", Palette.short_money(_me.net_worth * times, 13),
		"RETURN", Palette.format_percent_change(mine),
		"MARKET", Palette.format_percent_change(theirs),
		"DIFFERENCE", Palette.format_percent_change(float(roundi(mine) - roundi(theirs))),
	])
	for caption: int in [0, 2, 4, 6]:
		row.set_cell_variation(caption, &"Faint")
	row.set_cell_colour(3, Palette.for_percent(mine))
	row.set_cell_colour(5, Palette.for_percent(theirs))
	row.set_cell_colour(7, Palette.for_percent(float(roundi(mine) - roundi(theirs))))
	_button(line, "BY STALK", not by_industry)
	_button(line, "BY INDUSTRY", by_industry)


## The heading and the list under it, `widths` wide; returns the list.
func _add_table(headings: PackedStringArray, widths: Array[int], sorted_by: int) -> VBoxContainer:
	_header = _row(_page, widths)
	_rows.clear()
	_header.show_as_header(headings)
	for index: int in headings.size():
		if not headings[index].is_empty():
			_header.set_cell_sortable(index)
	_header.show_sort(sorted_by, true)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size.y = LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_page.add_child(scroll)
	var list: VBoxContainer = _box(&"GridVBox")
	scroll.add_child(list)
	return list


func _add_stalks() -> void:
	var list: VBoxContainer = _add_table(HEADINGS, WIDTHS, 4)
	var ids: Array[StringName] = _cost.keys()
	ids.sort_custom(_larger_worth_first)
	for index: int in ids.size():
		var row: CellRow = _row(list, WIDTHS)
		row.show_as_line(index)
		_fill_stalk(row, ids[index], _figures(ids[index]))
	if ids.is_empty():
		_add_none(list)
	var total: CellRow = _row(_page, WIDTHS)
	total.show_as_line(LIST_LINES)
	_fill_stalk(total, &"", _sum())


## An empty table says so, as the side panel's HOLDINGS does.
func _add_none(list: VBoxContainer) -> void:
	var none: Label = Label.new()
	none.text = "None"
	none.theme_type_variation = &"TableNote"
	list.add_child(none)


func _fill_stalk(row: CellRow, id: StringName, figures: Figures) -> void:
	var held: int = 0
	var symbol: String = "Total"
	var count: String = ""
	var average: String = ""
	if not id.is_empty():
		symbol = String(_state.stalk_by_id(id).definition.ticker)
		held = _me.shares_of(id) * times
		count = Palette.short_number(held, WIDTHS[1] - 1)
	if held > 0:
		average = Palette.format_decimal(float(figures.cost * times) / float(held), 1)
	var sold: String = ""
	if figures.sold != 0:
		sold = _signed(figures.sold, WIDTHS[7])
	var paid_out: String = ""
	if figures.paid_out != 0:
		paid_out = _money(figures.paid_out, WIDTHS[8])
	var texts: PackedStringArray = [symbol, count, average]
	texts.append_array(_open_texts(figures, WIDTHS.slice(3, 7)))
	texts.append_array([sold, paid_out, _signed(figures.this_year, WIDTHS[9]), _signed(figures.total(), WIDTHS[10])])
	texts.append(_weight_text(figures.worth))
	row.set_texts(texts)
	row.set_cell_colour(5, Palette.for_change(figures.gain()))
	row.set_cell_colour(6, Palette.for_change(figures.gain()))
	row.set_cell_colour(7, Palette.for_change(figures.sold))
	row.set_cell_colour(9, Palette.for_change(figures.this_year))
	row.set_cell_colour(10, Palette.for_change(figures.total()))


## An industry a line, and a line each for the fund and the bond, which belong
## to none. Only those the player has ever bought from.
func _add_industries() -> void:
	var widths: Array[int] = INDUSTRY_WIDTHS
	var headings: PackedStringArray = INDUSTRY_HEADINGS
	if _bar:
		widths = BAR_WIDTHS
		headings = BAR_HEADINGS
	var list: VBoxContainer = _add_table(headings, widths, 2)
	if _bar:
		_header.set_cell_span(BAR_WEIGHT, 2)
	var names: PackedStringArray = []
	var groups: Array[Figures] = []
	for industry: IndustryState in _state.market.industries:
		var group: Figures = Figures.new()
		var bought: bool = false
		for company: CompanyState in MarketReadouts.industry_members(_state, industry.id):
			if _cost.has(company.id):
				group.add(_figures(company.id))
				bought = true
		if bought:
			names.append(industry.definition.display_name)
			groups.append(group)
	for id: StringName in [EarningsMarket.INDEX_ID, EarningsMarket.BOND_ID]:
		if _cost.has(id):
			# The bond's short name is the MARKET tab's (decisions.md D397).
			var caption: String = _state.stalk_by_id(id).definition.display_name
			if id == EarningsMarket.BOND_ID:
				caption = "BERRY BONDS"
			names.append(caption)
			groups.append(_figures(id))
	var order: Array[int] = []
	for index: int in groups.size():
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool: return groups[a].worth > groups[b].worth)
	if order.is_empty():
		_add_none(list)
	for position: int in order.size():
		var row: CellRow = _row(list, widths)
		row.show_as_line(position)
		_fill_industry(row, names[order[position]], groups[order[position]])
	var total: CellRow = _row(_page, widths)
	total.show_as_line(LIST_LINES)
	_fill_industry(total, "Total", _sum())


func _fill_industry(row: CellRow, caption: String, figures: Figures) -> void:
	var texts: PackedStringArray = [caption]
	texts.append_array(_open_texts(figures, INDUSTRY_WIDTHS.slice(1, 5)))
	if not _bar:
		texts.append(_signed(figures.sold, INDUSTRY_WIDTHS[5]) if figures.sold != 0 else "")
		texts.append(_money(figures.paid_out, INDUSTRY_WIDTHS[6]) if figures.paid_out != 0 else "")
		row.set_cell_colour(5, Palette.for_change(figures.sold))
	var next: int = texts.size()
	texts.append_array([_signed(figures.this_year, INDUSTRY_WIDTHS[7]), _signed(figures.total(), INDUSTRY_WIDTHS[8])])
	texts.append(_weight_text(figures.worth))
	if _bar:
		texts.append(" " + TextChart.share_bar(_weight(figures.worth), BAR_CELLS))
		row.set_cell_variation(BAR_WEIGHT + 1, &"Chart")
	row.set_texts(texts)
	row.set_cell_colour(3, Palette.for_change(figures.gain()))
	row.set_cell_colour(4, Palette.for_change(figures.gain()))
	row.set_cell_colour(next, Palette.for_change(figures.this_year))
	row.set_cell_colour(next + 1, Palette.for_change(figures.total()))


## COST, WORTH, GAIN and %: blank once everything is sold.
func _open_texts(figures: Figures, widths: Array[int]) -> PackedStringArray:
	if figures.cost == 0:
		return ["", "", "", ""]
	return [
		_money(figures.cost, widths[0]), _money(figures.worth, widths[1]), _signed(figures.gain(), widths[2]),
		Palette.format_percent_change(float(figures.gain()) * 100.0 / float(figures.cost)),
	]


## A share of everything the player has: stalks and cash.
func _weight(worth: int) -> float:
	return float(worth) * 100.0 / float(maxi(1, _sum().worth + _me.cash))


func _weight_text(worth: int) -> String:
	return Palette.format_percent(_weight(worth))


func _money(amount: int, width: int) -> String:
	return Palette.short_money(amount * times, width - 1)


func _signed(amount: int, width: int) -> String:
	if amount > 0:
		return "+" + Palette.short_money(amount * times, width - 2)
	return _money(amount, width)


func _add_lower(paid: bool) -> void:
	var lower: HBoxContainer = HBoxContainer.new()
	lower.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(lower)
	var captions: PackedStringArray = []
	var tips: PackedStringArray = []
	var mine: PackedFloat32Array = []
	var gains: PackedFloat32Array = []
	var before: int = 0
	var market: PackedFloat32Array = _market_line()
	for year: int in range(1, _state.year + 1):
		captions.append(str(year))
		tips.append("Year %d" % year)
		mine.append(float(MarketReadouts.result_for_year(_state, year).net_worths[_me.id] * times))
		market[year - 1] *= times
		gains.append(float((_total_by_year[year - 1] - before) * times))
		before = _total_by_year[year - 1]
	var left_head: HBoxContainer = HBoxContainer.new()
	_button(left_head, "NET WORTH", not paid)
	_button(left_head, "PAID VS WORTH", paid)
	var left: DrawnChart = _chart(lower, left_head)
	var lines: Array[PackedFloat32Array] = [mine, market]
	var names: PackedStringArray = ["You", "Market"]
	if paid:
		lines = [_worth_by_year, _cost_by_year]
		names = ["Worth", "Paid"]
	left.show_lines(lines, names, captions, tips)
	var right: DrawnChart = _chart(lower, _heading("STALK GAINS, BY YEAR"))
	right.show_signed_bars(gains, captions, tips)
	_add_facts(lower)


func _chart(lower: HBoxContainer, head: Control) -> DrawnChart:
	var half: VBoxContainer = _box(&"TightVBox")
	lower.add_child(half)
	head.custom_minimum_size.y = 14
	half.add_child(head)
	var chart: DrawnChart = ChartScene.instantiate()
	half.add_child(chart)
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart.set_text_axes(true)
	chart.set_minimum_slots(_state.settings.max_years)
	return chart


func _heading(text: String) -> Label:
	var heading: Label = Label.new()
	heading.text = text
	heading.theme_type_variation = &"SubHeading"
	return heading


## The plain facts beside the charts. Best and worst go by TOTAL, in dollars,
## over the whole match, sold stalks included. Best has to have made money and
## worst has to have lost it, so one stalk is never both.
func _add_facts(lower: HBoxContainer) -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.theme_type_variation = &"TightVBox"
	lower.add_child(box)
	var heading: Label = _heading("YOUR STALKS")
	heading.custom_minimum_size.y = 14
	box.add_child(heading)
	var facts: VBoxContainer = _box(&"GridVBox")
	box.add_child(facts)
	var largest: String = "Cash"
	var largest_worth: int = _me.cash
	var best: StringName = &""
	var worst: StringName = &""
	for id: StringName in _cost:
		var total: int = _figures(id).total()
		if _worth(id) > largest_worth:
			largest = String(_state.stalk_by_id(id).definition.ticker)
			largest_worth = _worth(id)
		if total > 0 and (best.is_empty() or total > _figures(best).total()):
			best = id
		if total < 0 and (worst.is_empty() or total < _figures(worst).total()):
			worst = id
	var industries: int = 0
	for industry: IndustryState in _state.market.industries:
		for company: CompanyState in MarketReadouts.industry_members(_state, industry.id):
			if _worth(company.id) > 0:
				industries += 1
				break
	_add_fact(facts, "Largest", largest, _weight_text(largest_worth))
	_add_fact(facts, "Industries", "", "%d of %d" % [industries, _state.market.industries.size()])
	_add_extreme(facts, "Best", best)
	_add_extreme(facts, "Worst", worst)
	if _interest > 0:
		var row: CellRow = _add_fact(facts, "Interest paid", "", _signed(-_interest, FACT_WIDTHS[2]))
		row.set_cell_colour(2, Palette.for_change(-_interest))


func _add_extreme(box: VBoxContainer, caption: String, id: StringName) -> void:
	if id.is_empty():
		_add_fact(box, caption, "", Palette.NO_FIGURE)
		return
	var total: int = _figures(id).total()
	var row: CellRow = _add_fact(
		box, caption, String(_state.stalk_by_id(id).definition.ticker), _signed(total, FACT_WIDTHS[2]))
	row.set_cell_colour(2, Palette.for_change(total))


func _add_fact(box: VBoxContainer, caption: String, what: String, figure: String) -> CellRow:
	var row: CellRow = CellRowScene.instantiate()
	box.add_child(row)
	row.configure(FACT_WIDTHS, [CellRow.LEFT, CellRow.LEFT, CellRow.RIGHT])
	row.show_as_line(row.get_index())
	row.set_texts([caption, what, figure])
	row.set_cell_variation(0, &"Faint")
	return row


func _box(variation: StringName) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.theme_type_variation = variation
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box


func _row(parent: Container, widths: Array[int]) -> CellRow:
	var row: CellRow = CellRowScene.instantiate()
	parent.add_child(row)
	var aligns: Array[int] = [CellRow.LEFT]
	for index: int in range(1, widths.size()):
		aligns.append(CellRow.RIGHT)
	if widths == BAR_WIDTHS:
		aligns[BAR_WEIGHT + 1] = CellRow.LEFT
		if _header == null:
			aligns[BAR_WEIGHT] = CellRow.LEFT
	row.configure(widths, aligns)
	_rows.append(row)
	return row


func _larger_worth_first(a: StringName, b: StringName) -> bool:
	return _worth(a) > _worth(b)


## A one-pixel frame round each column, from the heading down to the total.
func _outline(screen: Control, columns: int) -> Array[ReferenceRect]:
	var frames: Array[ReferenceRect] = []
	var bottom: float = _rows[_rows.size() - 1].get_global_rect().end.y
	for index: int in columns:
		var frame: ReferenceRect = ReferenceRect.new()
		frame.editor_only = false
		frame.border_color = Color.MAGENTA if index % 2 == 0 else Color.CYAN
		frame.border_width = 1.0
		frame.top_level = true
		screen.add_child(frame)
		frame.global_position = Vector2(_header.cell_left(index), _header.global_position.y)
		frame.size = Vector2(_header.cell_width(index), bottom - _header.global_position.y)
		frames.append(frame)
	return frames


# ------------------------------------------------------------- the hover

## The hover on the first holding that was bought twice, with its new lines.
func _hover_shot(screen: Control) -> void:
	await _shots.call("_settle")
	for node: Node in screen.find_children("*", "PanelContainer", true, false):
		var row: SideHoldingRow = node as SideHoldingRow
		if row == null or not row.is_visible_in_tree():
			continue
		var id: StringName = row.stalk_id()
		var box: Control = HoldingRow.hover_tooltip(
			_state.stalk_by_id(id).definition.display_name, MarketReadouts.year_move_percent(_state, id))
		var gain: int = _worth(id) - _cost[id]
		_tip_line(box, "Paid $%s each" % Palette.format_decimal(float(_cost[id]) / float(_me.shares_of(id)), 1))
		var words: String = Palette.format_money(gain)
		if gain > 0:
			words = "+" + words
		var gain_line: Label = _tip_line(
			box, "%s (%s)" % [words, Palette.format_percent_change(float(gain) * 100.0 / float(_cost[id]))])
		gain_line.add_theme_color_override("font_color", Palette.for_change(gain))
		var panel: PanelContainer = PanelContainer.new()
		panel.theme_type_variation = &"TooltipPanel"
		panel.add_child(box)
		panel.top_level = true
		panel.z_index = 100
		row.add_child(panel)
		await _shots.call("_settle")
		panel.global_position = (row.global_position + Vector2(12.0, row.size.y)).round()
		await _shots.call("_shot", screen, "hover")
		row.remove_child(panel)
		panel.queue_free()
		return


func _tip_line(box: Control, text: String) -> Label:
	var line: Label = Label.new()
	line.theme_type_variation = &"TooltipLabel"
	line.text = text
	box.add_child(line)
	return line
