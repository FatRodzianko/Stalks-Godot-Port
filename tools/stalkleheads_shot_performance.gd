extends Node
## The PERFORMANCE pass of tools/stalkleheads_shot.gd: the PERFORMANCE tab and
## the hover on a holding (decisions.md D458), in the running game, after a
## seeded match with buys, sales and, in one case, borrowing.
##
## From the project root, in PowerShell:
##
##     $g = "<path to>\Godot_v4.7.2-stable_win64_console.exe"
##     & $g --path . res://tools/stalkleheads_shot.tscn -- --performance "$env:TEMP\stalks_perf"
##
## Writes `performance`, `paid` (the chart switched to PAID VS WORTH),
## `industries` (the table switched to BY INDUSTRY), `side` (HOLDINGS open over
## the tab), `hover` and `bar_hover` (year 3 of STALK GAINS). The first and third again as `_outlined`, every column
## framed. Prints any heading that does not fit and any figure that is cut off.
##
## `--case NAME` plays another match: `long` starts with a thousand times the
## cash and buys every stalk, `borrow` buys on margin, `one` only ever buys
## one stalk, `empty` buys none.

const AuditScript: GDScript = preload("res://tools/stalkleheads_shot_audit.gd")

const LAST_YEAR: int = 8

## What `long` multiplies the starting cash and each buy by.
const LONG_TIMES: int = 1000

var stage: Stage
var out_dir: String = ""
var case: String = "normal"

var _session: GameSession
var _state: GameState
var _me: PlayerState
var _shots: Node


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
	_session.set_ready(_me.id, true)
	while _state.year < LAST_YEAR:
		_trade_for_the_year()
		_session.set_ready(_me.id, true)
	_print_check()
	screen.news_panel().close()
	var tabs: MarketTabs = screen.market_tabs()
	await _hover_shot(screen)
	tabs.select_tab(MarketTabs.Tab.PERFORMANCE)
	var tab: PerformanceTab = tabs.performance_tab()
	await _table_shot(screen, "performance", tab.stalk_header(), tab.stalk_total())
	await _bar_hover_shot(screen, tab.gains_chart())
	tab.paid_button().button_pressed = true
	tab.paid_button().pressed.emit()
	await _shots.call("_shot", screen, "paid")
	tab.by_industry_button().button_pressed = true
	tab.by_industry_button().pressed.emit()
	await _table_shot(screen, "industries", tab.industry_header(), tab.industry_total())
	tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
	await _shots.call("_shot", screen, "side")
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
				_trade(row.id, 3 * LONG_TIMES)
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
			_trade(c[7].id, -_me.shares_of(c[7].id) / 2)
			_trade(c[12].id, 15)


## A buy, or a sale when `count` is negative.
func _trade(stalk_id: StringName, count: int) -> void:
	if count > 0:
		_session.request_buy(_me.id, stalk_id, count, true)
	elif count < 0:
		_session.request_sell(_me.id, stalk_id, -count)


## The table's total should be what net worth did, interest added back.
func _print_check() -> void:
	print("total %d; net worth less starting cash, plus interest %d; owed %d" % [
		PerformanceReadouts.of_everything(_me, _state).total(),
		_me.net_worth - _state.settings.starting_cash + PerformanceReadouts.interest_paid(_me, _state),
		_me.margin_owed,
	])


# ------------------------------------------------------------ the pictures

## The tab as it is, then with a frame round each of the table's columns, from
## the heading down to the total.
func _table_shot(screen: Control, view: String, header: CellRow, total: CellRow) -> void:
	await _shots.call("_shot", screen, view)
	for index: int in header.cell_count():
		if not header.heading_fits(index):
			print("HEADING DOES NOT FIT: %s %s" % [view, header.cell_text(index)])
	for node: Node in screen.find_children("*", "PanelContainer", true, false):
		var row: CellRow = node as CellRow
		if row == null or not row.is_visible_in_tree() or row.theme_type_variation == CellRow.HEADER:
			continue
		for index: int in row.cell_count():
			if row.cell_overflows(index):
				print("CELL OVERFLOWS: %s cell %d in %s" % [view, index, row.line_text()])
	var frames: Array[ReferenceRect] = []
	var bottom: float = total.get_global_rect().end.y
	for index: int in header.cell_count():
		var frame: ReferenceRect = ReferenceRect.new()
		frame.editor_only = false
		frame.border_color = Color.MAGENTA if index % 2 == 0 else Color.CYAN
		frame.border_width = 1.0
		frame.top_level = true
		screen.add_child(frame)
		frame.global_position = Vector2(header.cell_left(index), header.global_position.y)
		frame.size = Vector2(header.cell_width(index), bottom - header.global_position.y)
		frames.append(frame)
	await _shots.call("_shot", screen, view + "_outlined")
	for frame: ReferenceRect in frames:
		screen.remove_child(frame)
		frame.queue_free()


## The hover on year 3 of the gains chart, drawn under the mouse as the game does.
func _bar_hover_shot(screen: Control, chart: DrawnChart) -> void:
	var plot: Rect2i = chart.plot_rect()
	var width: int = ChartGeometry.slot_width(chart.slot_count(), plot)
	var mouse: Vector2 = Vector2(plot.position.x + width * 2.5, plot.position.y)
	var label: Label = Label.new()
	label.theme_type_variation = &"TooltipLabel"
	label.text = chart._get_tooltip(mouse)
	print("bar hover: %s" % label.text.replace("\n", " / "))
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"TooltipPanel"
	panel.add_child(label)
	panel.top_level = true
	panel.z_index = 100
	chart.add_child(panel)
	await _shots.call("_settle")
	panel.global_position = (chart.global_position + mouse).round()
	await _shots.call("_shot", screen, "bar_hover")
	chart.remove_child(panel)
	panel.queue_free()


## The hover on the first holding, drawn where the game would put it.
func _hover_shot(screen: Control) -> void:
	await _shots.call("_settle")
	for node: Node in screen.find_children("*", "PanelContainer", true, false):
		var row: SideHoldingRow = node as SideHoldingRow
		if row == null or not row.is_visible_in_tree():
			continue
		var panel: PanelContainer = PanelContainer.new()
		panel.theme_type_variation = &"TooltipPanel"
		panel.add_child(row._make_custom_tooltip(row.tooltip_text) as Control)
		panel.top_level = true
		panel.z_index = 100
		row.add_child(panel)
		await _shots.call("_settle")
		panel.global_position = (row.global_position + Vector2(12.0, row.size.y)).round()
		await _shots.call("_shot", screen, "hover")
		row.remove_child(panel)
		panel.queue_free()
		return
