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
## Writes `performance`, `performance_outlined` (every column framed) and
## `hover`. `--full` holds every stalk there is, `--times N` multiplies every
## purchase's figures by N, to see long numbers.

const AuditScript: GDScript = preload("res://tools/stalkleheads_shot_audit.gd")
const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")
const ChartScene: PackedScene = preload("res://src/ui/widgets/drawn_chart.tscn")

const HEADINGS: PackedStringArray = [
	"SYM", "HELD", "AVG PAID", "PRICE", "COST", "WORTH", "GAIN", "%", "SOLD", "DIV", "TOTAL", "WEIGHT",
]
const WIDTHS: Array[int] = [6, 7, 10, 7, 10, 10, 10, 7, 10, 9, 10, 8]
const WORTH: int = 5
const LAST_YEAR: int = 8

## Each chart's height: what leaves the list above exactly six lines.
const CHART_HEIGHT: int = 77

var stage: Stage
var out_dir: String = ""
var full: bool = false
var times: int = 1

## What was paid, by stalk: cost of those held, gain from sales, dividends.
var _cost: Dictionary[StringName, int] = {}
var _sold: Dictionary[StringName, int] = {}
var _paid_out: Dictionary[StringName, int] = {}
var _money_in: int = 0
var _money_out: int = 0
var _total_by_year: Array[int] = []

var _session: GameSession
var _state: GameState
var _me: PlayerState
var _shots: Node
var _header: CellRow
var _rows: Array[CellRow] = []


func run() -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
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
	_build_page(tabs)
	await _shots.call("_shot", screen, "performance")
	_outline(screen)
	await _shots.call("_shot", screen, "performance_outlined")
	for index: int in HEADINGS.size():
		if not _header.heading_fits(index):
			print("HEADING DOES NOT FIT: ", HEADINGS[index])
		for row: CellRow in _rows:
			if row.cell_overflows(index):
				print("CELL OVERFLOWS: ", HEADINGS[index], " in ", row.line_text())
	get_tree().quit()


# ------------------------------------------------------------- the match

func _trade_for_the_year() -> void:
	var c: Array[CompanyState] = _state.market.companies
	if full:
		if _state.year == 1:
			for row: StalkState in _state.stalks:
				_trade(row.id, 3)
		return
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
		_session.request_buy(_me.id, stalk_id, count)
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
	_total_by_year.append(_total())


func _worth(stalk_id: StringName) -> int:
	return _me.shares_of(stalk_id) * _state.stalk_by_id(stalk_id).price


func _total() -> int:
	var total: int = 0
	for stalk_id: StringName in _cost:
		total += _worth(stalk_id) - _cost[stalk_id] + _sold.get(stalk_id, 0) + _paid_out.get(stalk_id, 0)
	return total


func _check() -> void:
	var worth: int = 0
	for stalk_id: StringName in _cost:
		worth += _worth(stalk_id)
	print("total %d; money out + worth - money in %d; net worth less starting cash %d" % [
		_total(), _money_out + worth - _money_in, _me.net_worth - _state.settings.starting_cash,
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

func _build_page(tabs: MarketTabs) -> void:
	var strip: HBoxContainer = tabs.get_node("%TabStrip")
	var button: Button = Button.new()
	button.text = "PERFORMANCE"
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	strip.add_child(button)
	strip.move_child(button, tabs.tab_button(MarketTabs.Tab.COMPANY).get_index() + 1)
	tabs.select_tab(MarketTabs.Tab.MARKET)
	tabs.tab_button(MarketTabs.Tab.MARKET).button_group = null
	tabs.tab_button(MarketTabs.Tab.MARKET).set_pressed_no_signal(false)
	button.set_pressed_no_signal(true)
	tabs.market_tab().visible = false

	var page: VBoxContainer = _box(&"TightVBox")
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.market_tab().get_parent().add_child(page)
	_add_summary(page)
	_header = _row(page)
	_header.show_as_header(HEADINGS)
	for index: int in HEADINGS.size():
		_header.set_cell_sortable(index)
	_header.show_sort(WORTH, true)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	page.add_child(scroll)
	var list: VBoxContainer = _box(&"GridVBox")
	scroll.add_child(list)
	var ids: Array[StringName] = _cost.keys()
	ids.sort_custom(_larger_worth_first)
	var sums: Array[int] = [0, 0, 0, 0]
	for index: int in ids.size():
		var id: StringName = ids[index]
		var figures: Array[int] = [_cost[id], _worth(id), _sold.get(id, 0), _paid_out.get(id, 0)]
		for part: int in figures.size():
			figures[part] *= times
			sums[part] += figures[part]
		var row: CellRow = _row(list)
		row.show_as_line(index)
		_fill(row, String(_state.stalk_by_id(id).definition.ticker), id, figures)
	for index: int in ids.size():
		if sums[1] > 0:
			_rows[index].set_cell(11, Palette.format_percent(float(_worth(ids[index]) * times) * 100.0 / float(sums[1])))
	var total: CellRow = _row(page)
	total.show_as_line(1)
	_fill(total, "TOTAL", &"", sums)
	page.add_child(Dividers.major())
	_add_charts(page)


func _add_summary(page: VBoxContainer) -> void:
	var market: PackedFloat32Array = _market_line()
	var start: float = float(_state.settings.starting_cash)
	var mine: float = (float(_me.net_worth) - start) * 100.0 / start
	var theirs: float = (market[market.size() - 1] - start) * 100.0 / start
	var row: CellRow = CellRowScene.instantiate()
	page.add_child(row)
	row.configure([10, 16, 7, 10, 7, 10, 11, 10])
	row.show_as_row()
	row.set_texts([
		"NET WORTH", Palette.format_money(_me.net_worth * times),
		"RETURN", Palette.format_percent_change(mine),
		"MARKET", Palette.format_percent_change(theirs),
		"DIFFERENCE", Palette.format_percent_change(float(roundi(mine) - roundi(theirs))),
	])
	for caption: int in [0, 2, 4, 6]:
		row.set_cell_variation(caption, &"Faint")
	row.set_cell_colour(3, Palette.for_percent(mine))
	row.set_cell_colour(5, Palette.for_percent(theirs))
	row.set_cell_colour(7, Palette.for_percent(float(roundi(mine) - roundi(theirs))))


func _fill(row: CellRow, symbol: String, id: StringName, figures: Array[int]) -> void:
	var cost: int = figures[0]
	var gain: int = figures[1] - cost
	var all: int = gain + figures[2] + figures[3]
	var held: int = 0
	if not id.is_empty():
		held = _me.shares_of(id) * times
	var texts: PackedStringArray = [symbol, "", "", ""]
	if not id.is_empty():
		texts[1] = Palette.short_number(held, WIDTHS[1] - 1)
		if _state.stalk_by_id(id).has_value():
			texts[3] = str(_state.stalk_by_id(id).price)
	if held > 0:
		texts[2] = Palette.format_decimal(float(cost) / float(held), 1)
	var open: bool = held > 0 or id.is_empty()
	texts.append(_money(cost, 4) if open else "")
	texts.append(_money(figures[1], 5) if open else "")
	texts.append(_signed(gain, 6) if open else "")
	texts.append(Palette.format_percent_change(float(gain) * 100.0 / float(cost)) if open and cost > 0 else "")
	texts.append(_signed(figures[2], 8) if figures[2] != 0 else "")
	texts.append(_money(figures[3], 9) if figures[3] != 0 else "")
	texts.append(_signed(all, 10))
	texts.append("")
	row.set_texts(texts)
	row.set_cell_colour(6, Palette.for_change(gain))
	row.set_cell_colour(7, Palette.for_change(gain))
	row.set_cell_colour(8, Palette.for_change(figures[2]))
	row.set_cell_colour(10, Palette.for_change(all))


func _money(amount: int, column: int) -> String:
	return Palette.short_money(amount, WIDTHS[column] - 1)


func _signed(amount: int, column: int) -> String:
	if amount > 0:
		return "+" + Palette.short_money(amount, WIDTHS[column] - 2)
	return _money(amount, column)


func _add_charts(page: VBoxContainer) -> void:
	var lower: HBoxContainer = HBoxContainer.new()
	page.add_child(lower)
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
	var left: DrawnChart = _chart(lower, "NET WORTH, BY YEAR")
	left.set_minimum_slots(_state.settings.max_years)
	var lines: Array[PackedFloat32Array] = [mine, market]
	left.show_lines(lines, PackedStringArray(["You", "Market"]), captions, tips)
	var right: DrawnChart = _chart(lower, "STALK GAINS, BY YEAR")
	right.set_minimum_slots(_state.settings.max_years)
	right.show_signed_bars(gains, captions, tips)


func _chart(lower: HBoxContainer, title: String) -> DrawnChart:
	var half: VBoxContainer = _box(&"TightVBox")
	lower.add_child(half)
	var heading: Label = Label.new()
	heading.text = title
	heading.theme_type_variation = &"SubHeading"
	half.add_child(heading)
	var chart: DrawnChart = ChartScene.instantiate()
	half.add_child(chart)
	chart.custom_minimum_size.y = CHART_HEIGHT
	chart.set_text_axes(true)
	return chart


func _box(variation: StringName) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.theme_type_variation = variation
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box


func _row(parent: Container) -> CellRow:
	var row: CellRow = CellRowScene.instantiate()
	parent.add_child(row)
	var aligns: Array[int] = [CellRow.LEFT]
	for _index: int in range(1, WIDTHS.size()):
		aligns.append(CellRow.RIGHT)
	row.configure(WIDTHS, aligns)
	if _header != null:
		_rows.append(row)
	return row


func _larger_worth_first(a: StringName, b: StringName) -> bool:
	return _worth(a) > _worth(b)


## A one-pixel frame round each column, from the heading down to the total.
func _outline(screen: Control) -> void:
	var bottom: float = _rows[_rows.size() - 1].get_global_rect().end.y
	for index: int in WIDTHS.size():
		var frame: ReferenceRect = ReferenceRect.new()
		frame.editor_only = false
		frame.border_color = Color.MAGENTA if index % 2 == 0 else Color.CYAN
		frame.border_width = 1.0
		frame.top_level = true
		screen.add_child(frame)
		frame.global_position = Vector2(_header.cell_left(index), _header.global_position.y)
		frame.size = Vector2(_header.cell_width(index), bottom - _header.global_position.y)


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
