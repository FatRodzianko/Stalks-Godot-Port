extends GutTest
## The StalkleHeads tables and panels, **measured** (decisions.md D371).
##
## Before D371 every width in the interface was a minimum: a long number grew
## its label, the label its row, the row its panel, and the panel pushed the
## board and both bars sideways. The fix was a set of rules - a table is one
## list of widths, every cell clips, every line has the same padding, a number
## too long is shortened - and these tests are what holds them. They lay the
## real screen out at the game's size and read positions back, with ordinary
## figures and with the largest there can be.
##
## **If one of these fails after a layout change**, the change broke a rule
## rather than the test: read docs/ui-reference.md, "Tables", first.


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

const SEED: int = 20261208
const PICTURE: Vector2 = Vector2(640, 360)

## The most of anything a player can hold, and more cash than a match makes.
const MOST_SHARES: int = 999999
const MOST_CASH: int = 2000000000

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


func _start(mode: GameMode.Value = GameMode.Value.STALKLEHEADS, years: int = 6) -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.max_years = 20
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = SEED
	_session = LocalSession.create(settings, MatchSetup.load_library(mode))
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)
	_screen.size = PICTURE
	for _year: int in years:
		_session.set_ready(&"p0", true)
	if _screen.news_panel() != null:
		_screen.news_panel().close()


func _tabs() -> MarketTabs:
	return _screen.market_tabs()


func _side() -> SidePanel:
	return _tabs().side_panel()


func _player() -> PlayerState:
	return _session.state().player_by_id(&"p0")


## Buys into three companies, in an order that is not the board's.
func _buy_three() -> Array[StringName]:
	var companies: Array[CompanyState] = _session.state().market.companies
	var bought: Array[StringName] = [companies[7].id, companies[0].id, companies[3].id]
	_session.request_buy(&"p0", bought[0], 12)
	_session.request_buy(&"p0", bought[1], 5)
	_session.request_buy(&"p0", bought[2], 3)
	return bought


## Every company held at the most there can be, and more cash than fits.
func _hold_the_most() -> void:
	for company: CompanyState in _session.state().market.companies:
		_player().set_shares(company.id, MOST_SHARES)
	_player().cash = MOST_CASH
	_session.set_ready(&"p0", true)
	if _screen.news_panel() != null:
		_screen.news_panel().close()


func _frame() -> Control:
	return _tabs().get_node("%SideFrame")


func _show_side(page: SidePanel.Page) -> void:
	if _side().current_page() != page or not _tabs().is_side_open():
		_tabs().side_button(page).pressed.emit()


# ------------------------------------------------------------- the panel

## One width on HOLDINGS, RANKINGS and DESK, and the same with every figure at
## its largest: the content, a line's padding, the scroll bar's reserve and the
## frame.
func test_the_side_panel_is_one_width_on_every_page_whatever_it_holds() -> void:
	_start()
	_buy_three()
	await wait_physics_frames(2)
	var bar: float = _side().get_v_scroll_bar().get_combined_minimum_size().x
	var frame_style: StyleBox = _frame().get_theme_stylebox(&"panel")
	var expected: float = (
		SidePanel.LINE_WIDTH + bar + frame_style.get_margin(SIDE_LEFT) + frame_style.get_margin(SIDE_RIGHT)
	)
	for most: bool in [false, true]:
		if most:
			_hold_the_most()
		for page: SidePanel.Page in SidePanel.CAPTIONS:
			_show_side(page)
			await wait_physics_frames(2)
			assert_eq(_frame().size.x, expected, "%s, most=%s" % [SidePanel.CAPTIONS[page], most])
			assert_eq(_frame().get_combined_minimum_size().x, expected,
				"%s asks for no more, most=%s" % [SidePanel.CAPTIONS[page], most])


## The board keeps a column free for the panel, exactly as wide as it, so the
## panel never stands over the board's edge.
func test_the_board_ends_where_the_panel_begins() -> void:
	_start()
	_hold_the_most()
	await wait_physics_frames(2)
	var board: Control = _tabs().exchange()
	var gap: float = _frame().global_position.x - (board.global_position.x + board.size.x)
	assert_true(gap >= 0.0, "the panel starts %d px inside the board" % -gap)
	assert_eq((_tabs().get_node("%SideSpace") as Control).size.x, _frame().size.x)


## Nothing asks for more width than the picture has, on any tab, with any side
## page, with every figure at its largest.
func test_the_screen_fits_the_picture_with_the_largest_figures() -> void:
	_start()
	_hold_the_most()
	for tab: MarketTabs.Tab in MarketTabs.CAPTIONS:
		_tabs().select_tab(tab)
		for page: SidePanel.Page in SidePanel.CAPTIONS:
			_show_side(page)
			await wait_physics_frames(2)
			var needed: Vector2 = _screen.get_combined_minimum_size()
			var where: String = "%s with %s" % [MarketTabs.CAPTIONS[tab], SidePanel.CAPTIONS[page]]
			assert_true(needed.x <= PICTURE.x, "%s needs %d px across" % [where, needed.x])
			assert_true(needed.y <= PICTURE.y, "%s needs %d px down" % [where, needed.y])


## A figure too long for its column is shortened, and its hover gives it whole.
func test_a_figure_too_long_is_shortened_with_the_whole_on_its_hover() -> void:
	_start()
	_hold_the_most()
	await wait_physics_frames(2)
	var cash: CellRow = _side().money_row("CASH")
	assert_eq(cash.cell_text(1), Palette.short_money(_player().cash, SidePanel.VALUE_CHARS - 1))
	assert_false(cash.cell_overflows(1), "cash fits its cell")
	var held_id: StringName = _session.state().market.companies[0].id
	var row: CompanyRow = _tabs().exchange().row_for(held_id)
	assert_eq(row.column_text(CompanyRow.SORT_HELD), "999K")
	assert_eq(row.column_cell(CompanyRow.SORT_HELD).tooltip_text, "999999 shares")
	var holding: SideHoldingRow = _side().holding_row(held_id)
	assert_eq(holding.held_text(), "999999", "six fit beside a ticker")


# ------------------------------------------------------- headings over lines

## Each heading cell stands exactly over its lines' cell: same left edge, same
## right edge.
func _assert_header_over(header: CellRow, edges: Array[Vector2], what: String) -> void:
	for index: int in edges.size():
		assert_eq(header.cell_left(index), edges[index].x, "%s cell %d left" % [what, index])
		assert_eq(header.cell_right(index), edges[index].y, "%s cell %d right" % [what, index])


func _edges_of(row: CellRow) -> Array[Vector2]:
	var edges: Array[Vector2] = []
	for index: int in row.cell_count():
		edges.append(Vector2(row.cell_left(index), row.cell_right(index)))
	return edges


func test_the_holdings_heading_stands_over_its_rows() -> void:
	_start()
	var bought: Array[StringName] = _buy_three()
	await wait_physics_frames(2)
	var edges: Array[Vector2] = _side().holding_row(bought[0]).cell_edges()
	# The box and SELL share one empty heading.
	var merged: Array[Vector2] = [edges[0], edges[1], edges[2], Vector2(edges[3].x, edges[4].y)]
	_assert_header_over(_side().holdings_header(), merged, "holdings")


func test_the_rankings_heading_stands_over_its_rows() -> void:
	_start()
	_show_side(SidePanel.Page.RANKINGS)
	await wait_physics_frames(2)
	_assert_header_over(_side().ranking_header(), _side().ranking_row(0).cell_edges(), "rankings")


func test_the_desk_headings_stand_over_their_lines() -> void:
	_start()
	_show_side(SidePanel.Page.DESK)
	await wait_physics_frames(2)
	_assert_header_over(_side().desk_header(), _edges_of(_side().desk_rows()[0]), "desk")
	var shorted: Array[CellRow] = _side().short_interest_rows()
	if shorted.is_empty():
		pass_test("nothing is sold short in this match")
		return
	_assert_header_over(_side().short_header(), _edges_of(shorted[0]), "short interest")


## MARKET SHARE is one heading over the figure and its bar: it starts where
## the figure's cell starts and ends where the bar's cell ends.
func test_the_industries_heading_stands_over_its_lines() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	await wait_physics_frames(2)
	var tab: IndustriesTab = _tabs().industries_tab()
	var header: CellRow = tab.header()
	var edges: Array[Vector2] = _edges_of(tab.row_for(tab.shown_order()[1]))
	for index: int in edges.size():
		if index == IndustriesTab.SHARE_COLUMN:
			assert_eq(header.cell_left(index), edges[index].x, "MARKET SHARE starts with the figure")
			assert_eq(header.cell_right(index), edges[index + 1].y, "and ends with the bar")
		elif index != IndustriesTab.SHARE_COLUMN + 1:
			assert_eq(header.cell_left(index), edges[index].x, "cell %d left" % index)
			assert_eq(header.cell_right(index), edges[index].y, "cell %d right" % index)
	assert_false(header.cell_shown(IndustriesTab.SHARE_COLUMN + 1), "the bar has no heading of its own")


func test_the_members_heading_stands_over_its_lines() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	await wait_physics_frames(2)
	var tab: IndustriesTab = _tabs().industries_tab()
	var line: TradeLine = tab.member_line(tab.member_order()[0])
	_assert_header_over(tab.members_header(), _edges_of(line.cells()), "members")


func test_the_music_heading_stands_over_its_tracks() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	await wait_physics_frames(3)
	var music: MusicTab = _tabs().music_tab()
	if music.rows().is_empty():
		pass_test("no tracks in this checkout")
		return
	var row: MusicTrackRow = music.rows()[0]
	var header: CellRow = music.header()
	var length: Control = row.get_node("%Length")
	assert_eq(header.cell_right(2), length.global_position.x + length.size.x, "LENGTH ends where the times end")
	assert_eq(header.cell_left(2), length.global_position.x, "and starts where they start")
	var name: Control = row.name_label()
	assert_eq(header.cell_left(1), name.global_position.x, "TRACK starts where the names start")


## Choosing a line changes its color and nothing else: its cells are where an
## unchosen line's are.
func test_a_selected_line_does_not_move() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	await wait_physics_frames(2)
	var tab: IndustriesTab = _tabs().industries_tab()
	var order: Array[StringName] = tab.shown_order()
	var chosen: CellRow = tab.row_for(tab.selected())
	var other: CellRow = tab.row_for(order[1] if order[0] == tab.selected() else order[0])
	assert_ne(chosen, other)
	for index: int in chosen.cell_count():
		assert_eq(chosen.cell_left(index), other.cell_left(index), "industries cell %d" % index)
	assert_eq(chosen.size.y, other.size.y, "and it is no taller")

	var company: StringName = _session.state().market.companies[0].id
	_tabs().show_company(company)
	_tabs().company_tab().pick_button().pressed.emit()
	await wait_physics_frames(2)
	var picker: CompanyPicker = _tabs().company_picker()
	var shown: CellRow = picker.row_for(company)
	var plain: CellRow = picker.row_for(_session.state().market.companies[1].id)
	for index: int in shown.cell_count():
		assert_eq(shown.cell_left(index), plain.cell_left(index), "picker cell %d" % index)
	_assert_header_over(picker.header(), _edges_of(plain), "picker")


## Every heading's caption fits its cell with the sort mark's slot after it.
## A caption one character too long for its column fails here, not on screen.
func test_every_heading_fits_its_column() -> void:
	_start()
	_buy_three()
	for page: SidePanel.Page in [SidePanel.Page.HOLDINGS, SidePanel.Page.RANKINGS, SidePanel.Page.DESK]:
		_show_side(page)
		await wait_physics_frames(2)
		match page:
			SidePanel.Page.HOLDINGS:
				_assert_headings_fit(_side().holdings_header(), "holdings")
			SidePanel.Page.RANKINGS:
				_assert_headings_fit(_side().ranking_header(), "rankings")
			SidePanel.Page.DESK:
				_assert_headings_fit(_side().desk_header(), "desk")
				_assert_headings_fit(_side().short_header(), "short interest")

	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	await wait_physics_frames(2)
	_assert_headings_fit(_tabs().industries_tab().header(), "industries")
	_assert_headings_fit(_tabs().industries_tab().members_header(), "members")

	_tabs().show_company(_session.state().market.companies[0].id)
	_tabs().company_tab().pick_button().pressed.emit()
	await wait_physics_frames(2)
	_assert_headings_fit(_tabs().company_picker().header(), "picker")

	_tabs().select_tab(MarketTabs.Tab.MUSIC)
	await wait_physics_frames(2)
	_assert_headings_fit(_tabs().music_tab().header(), "music")


func _assert_headings_fit(header: CellRow, name: String) -> void:
	for index: int in header.cell_count():
		if header.cell_shown(index):
			assert_true(header.heading_fits(index),
				"%s heading %d (%s) does not fit" % [name, index, header.cell_text(index)])


## The Exchange's heading, which is its own row scene: no caption is cut.
func test_the_exchange_headings_fit_their_columns() -> void:
	_start()
	await wait_physics_frames(2)
	var header: CompanyRow = _tabs().exchange().get_node("%HeaderSlot").get_child(0)
	for column: StringName in CompanyRow.HEADINGS:
		var cell: Label = header.column_cell(column)
		var font: Font = cell.get_theme_font(&"font")
		var width: float = font.get_string_size(
			CompanyRow.HEADINGS[column] + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, cell.get_theme_font_size(&"font_size")
		).x
		assert_true(width + 2 * SortMark.PADDING <= cell.size.x, "%s is cut" % CompanyRow.HEADINGS[column])


## Only an industry's line has the open-or-closed marker; a company's symbol
## starts at the board's edge, under SYM.
func test_only_an_industry_line_has_a_marker() -> void:
	_start()
	await wait_physics_frames(2)
	var exchange: ExchangeTab = _tabs().exchange()
	var company: CompanyState = _session.state().market.companies[0]
	var row: CompanyRow = exchange.row_for(company.id)
	var group: CompanyRow = exchange.group_row_for(company.profile.industry)
	var header: CompanyRow = exchange.get_node("%HeaderSlot").get_child(0)
	assert_false(row.marker_is_shown())
	assert_false(header.marker_is_shown())
	assert_true(group.marker_is_shown())
	assert_eq(
		row.column_cell(CompanyRow.SORT_TICKER).global_position.x,
		header.column_cell(CompanyRow.SORT_TICKER).global_position.x,
	)
	# The industry's marker and name take what SYM and NAME take below them.
	assert_eq(
		group.column_cell(CompanyRow.SORT_PRICE).global_position.x,
		row.column_cell(CompanyRow.SORT_PRICE).global_position.x,
	)


# ------------------------------------------------------------------ sorting

func test_the_holdings_start_in_the_order_bought_and_sort_by_heading() -> void:
	_start()
	var bought: Array[StringName] = _buy_three()
	await wait_physics_frames(2)
	assert_eq(_side().holding_ids(), bought, "the order bought")
	var header: CellRow = _side().holdings_header()

	header.cell_pressed.emit(SidePanel.HOLDING_HELD)
	assert_eq(_side().holding_ids(), [bought[0], bought[1], bought[2]] as Array[StringName], "12, 5, 3")
	assert_eq(header.sort_mark(SidePanel.HOLDING_HELD), SortMark.Direction.DOWN)
	header.cell_pressed.emit(SidePanel.HOLDING_HELD)
	assert_eq(_side().holding_ids(), [bought[2], bought[1], bought[0]] as Array[StringName], "3, 5, 12")
	assert_eq(header.sort_mark(SidePanel.HOLDING_HELD), SortMark.Direction.UP)
	header.cell_pressed.emit(SidePanel.HOLDING_HELD)
	assert_eq(_side().holding_ids(), bought, "a third click: the order bought again")
	assert_eq(header.sort_mark(SidePanel.HOLDING_HELD), SortMark.Direction.NONE)

	header.cell_pressed.emit(SidePanel.HOLDING_SYM)
	var tickers: PackedStringArray = []
	for stalk_id: StringName in _side().holding_ids():
		tickers.append(String(_session.state().stalk_by_id(stalk_id).definition.ticker))
	var sorted: PackedStringArray = tickers.duplicate()
	sorted.sort()
	assert_eq(tickers, sorted, "A to Z")
	assert_eq(header.sort_mark(SidePanel.HOLDING_SYM), SortMark.Direction.UP)


## The move column's heading is the owner's three-mark sprite until the list
## is sorted by it; then the sprite is gone and the cell carries the sort mark
## every other sorted heading does.
func test_the_move_heading_shows_how_the_list_is_sorted() -> void:
	_start()
	_buy_three()
	await wait_physics_frames(2)
	var header: CellRow = _side().holdings_header()
	var icon: TextureRect = header.cell_icon(SidePanel.HOLDING_MOVE)
	assert_eq(icon.texture, SidePanel.MOVE_HEADING)
	assert_true(icon.visible)
	assert_gt(icon.position.y, 0.0, "clear of the line's top")
	assert_lt(icon.position.y + icon.texture.get_height(), header.size.y - 1.0, "clear of the rule under the heading")
	assert_eq(header.sort_mark(SidePanel.HOLDING_MOVE), SortMark.Direction.NONE)

	header.cell_pressed.emit(SidePanel.HOLDING_MOVE)
	assert_false(header.cell_icon(SidePanel.HOLDING_MOVE).visible, "the sprite gives way")
	assert_eq(header.sort_mark(SidePanel.HOLDING_MOVE), SortMark.Direction.DOWN, "largest first")
	var moves: Array[float] = []
	for stalk_id: StringName in _side().holding_ids():
		moves.append(MarketReadouts.year_move_percent(_session.state(), stalk_id))
	for index: int in range(1, moves.size()):
		assert_true(moves[index - 1] >= moves[index], "highest move first")
	header.cell_pressed.emit(SidePanel.HOLDING_MOVE)
	assert_eq(header.sort_mark(SidePanel.HOLDING_MOVE), SortMark.Direction.UP)
	assert_false(header.cell_icon(SidePanel.HOLDING_MOVE).visible)
	header.cell_pressed.emit(SidePanel.HOLDING_MOVE)
	assert_true(header.cell_icon(SidePanel.HOLDING_MOVE).visible, "back in the order bought")
	assert_eq(header.sort_mark(SidePanel.HOLDING_MOVE), SortMark.Direction.NONE)


## The mark for each of a company's five bands, at their edges (D429).
func test_the_move_mark_follows_the_news_bands() -> void:
	var cases: Array[Array] = [
		[35.0, SideHoldingRow.TRIANGLE, false, Palette.BULL],
		[34.9, SideHoldingRow.TRIANGLE_SMALL, false, Palette.BULL_SLIGHT],
		[25.0, SideHoldingRow.TRIANGLE_SMALL, false, Palette.BULL_SLIGHT],
		[3.1, SideHoldingRow.TRIANGLE_SMALL, false, Palette.BULL_SLIGHT],
		[3.0, SideHoldingRow.BAR, false, Palette.BULL_SLIGHT],
		[0.4, SideHoldingRow.BAR, false, Palette.TEXT],
		[-0.4, SideHoldingRow.BAR, false, Palette.TEXT],
		[-3.0, SideHoldingRow.BAR, false, Palette.BEAR_SLIGHT],
		[-3.1, SideHoldingRow.TRIANGLE_SMALL, true, Palette.BEAR_SLIGHT],
		[-25.0, SideHoldingRow.TRIANGLE_SMALL, true, Palette.BEAR_SLIGHT],
		[-34.9, SideHoldingRow.TRIANGLE_SMALL, true, Palette.BEAR_SLIGHT],
		[-35.0, SideHoldingRow.TRIANGLE, true, Palette.BEAR],
	]
	for case: Array in cases:
		var move: float = case[0]
		assert_eq(SideHoldingRow.mark_texture(move), case[1], "sprite at %s" % move)
		assert_eq(SideHoldingRow.mark_is_flipped(move), case[2], "flipped at %s" % move)
		assert_eq(SideHoldingRow.mark_color(move), case[3], "color at %s" % move)


## The index's row is marked by the market's edges (D401): a fall of 20% is a
## crash for a company and an ordinary fall for the index.
func test_the_index_mark_follows_the_market_bands() -> void:
	var cases: Array[Array] = [
		[25.0, SideHoldingRow.TRIANGLE, false, Palette.BULL],
		[24.9, SideHoldingRow.TRIANGLE_SMALL, false, Palette.BULL_SLIGHT],
		[15.0, SideHoldingRow.TRIANGLE_SMALL, false, Palette.BULL_SLIGHT],
		[3.0, SideHoldingRow.BAR, false, Palette.BULL_SLIGHT],
		[-15.0, SideHoldingRow.TRIANGLE_SMALL, true, Palette.BEAR_SLIGHT],
		[-24.9, SideHoldingRow.TRIANGLE_SMALL, true, Palette.BEAR_SLIGHT],
		[-25.0, SideHoldingRow.TRIANGLE, true, Palette.BEAR],
	]
	for case: Array in cases:
		var move: float = case[0]
		assert_eq(SideHoldingRow.mark_texture(move, true), case[1], "sprite at %s" % move)
		assert_eq(SideHoldingRow.mark_is_flipped(move, true), case[2], "flipped at %s" % move)
		assert_eq(SideHoldingRow.mark_color(move, true), case[3], "color at %s" % move)


## The order bought reaches a client: a player's holdings go into a snapshot,
## across the wire as bytes, and out again in the same order, so the client's
## panel lists them as the host's does (D371).
func test_the_order_bought_survives_a_state_snapshot() -> void:
	var player: PlayerState = PlayerState.new()
	var bought: Array[StringName] = [&"zeta", &"alpha", &"mid", &"beta"]
	for index: int in bought.size():
		player.add_shares(bought[index], index + 1)
	var sent: Dictionary = bytes_to_var(var_to_bytes(StateSync.encode_player(player)))
	var received: PlayerState = PlayerState.new()
	StateSync.apply_player(received, sent)
	assert_eq(received.held_stalk_ids(), bought, "the same order at the other end")

	player.set_shares(&"alpha", 0)
	player.add_shares(&"alpha", 2)
	sent = bytes_to_var(var_to_bytes(StateSync.encode_player(player)))
	StateSync.apply_player(received, sent)
	var rebought: Array[StringName] = [&"zeta", &"mid", &"beta", &"alpha"]
	assert_eq(received.held_stalk_ids(), rebought, "sold out and bought again goes last")


func test_a_holding_has_no_mark_before_the_first_year_ends() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var bought: Array[StringName] = _buy_three()
	await wait_physics_frames(2)
	var move: float = MarketReadouts.year_move_percent(_session.state(), bought[0])
	assert_eq(_side().holding_row(bought[0]).mark().visible, not is_nan(move))


func test_the_industries_sort_by_a_clicked_heading() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	await wait_physics_frames(2)
	var tab: IndustriesTab = _tabs().industries_tab()
	var own: Array[StringName] = tab.shown_order()
	tab.header().cell_pressed.emit(1)
	var state: GameState = _session.state()
	var moves: Array[float] = []
	for industry_id: StringName in tab.shown_order():
		moves.append(MarketReadouts.industry_performance_in(state, industry_id, state.year))
	for index: int in range(1, moves.size()):
		assert_true(moves[index - 1] >= moves[index], "THIS YR, best first")
	assert_eq(tab.header().sort_mark(1), SortMark.Direction.DOWN)
	assert_eq(tab.shown_order().size(), own.size())
	# The stripes follow the order shown, not the industry.
	for position: int in tab.shown_order().size():
		var row: CellRow = tab.row_for(tab.shown_order()[position])
		if tab.shown_order()[position] == tab.selected():
			assert_eq(row.theme_type_variation, CellRow.LINE_SELECTED)
		elif position % 2 == 1:
			assert_eq(row.theme_type_variation, CellRow.LINE_STRIPE)
		else:
			assert_eq(row.theme_type_variation, CellRow.LINE)


func test_the_desk_sorts_by_a_clicked_heading() -> void:
	_start()
	_show_side(SidePanel.Page.DESK)
	await wait_physics_frames(2)
	_side().desk_header().cell_pressed.emit(0)
	var names: PackedStringArray = []
	for row: CellRow in _side().desk_rows():
		names.append(row.cell_text(0).to_lower())
	var sorted: PackedStringArray = names.duplicate()
	sorted.sort()
	assert_eq(names, sorted, "STRATEGY, A to Z")


## The ledger is a striped table, and Total is a line of it: its caption and
## figure stand exactly under the lines', with a rule above it and below.
func test_the_ledgers_total_stands_under_its_lines() -> void:
	_start()
	_tabs().show_company(_session.state().market.companies[0].id)
	await wait_physics_frames(2)
	var ledger: LedgerWidget = _tabs().company_tab().ledger()
	var rows: Array[CellRow] = ledger.line_rows()
	var total: CellRow = ledger.total_row()
	var last: CellRow = rows[rows.size() - 1]
	for cell: int in 2:
		assert_eq(total.cell_left(cell), last.cell_left(cell), "cell %d starts where the lines' does" % cell)
		assert_eq(total.cell_right(cell), last.cell_right(cell), "cell %d ends where the lines' does" % cell)
	assert_eq(rows[0].theme_type_variation, CellRow.LINE)
	assert_eq(rows[1].theme_type_variation, CellRow.LINE_STRIPE)
	assert_eq(last.theme_type_variation, CellRow.LINE_STRIPE, "Flow's rule is the line above Total")
	assert_eq(total.theme_type_variation, CellRow.LINE, "and Total has its own below")


## In the news panel's year in review the outliers stand under their own
## title and a bright rule, each a sentence: the caption, the company right
## after it and the figure right after that, with no column to wait for.
func test_the_reviews_outliers_read_as_sentences() -> void:
	_start()
	_screen.news_panel().close()
	_screen.get_node("%EventFlavour").more_requested.emit()
	await wait_physics_frames(3)
	var review: YearDigestPanel = _screen.year_digest()
	assert_eq(review.focus_title().line_text(), YearDigestPanel.FOCUS_TITLE)
	assert_eq((review.get_node("%DividerB") as HSeparator).theme_type_variation, Dividers.MAJOR, "a bright rule over the title")
	var shown: int = 0
	for index: int in 4:
		var line: CellRow = review.outlier_row(index)
		var caption: String = line.cell_text(0)
		if caption.is_empty():
			continue
		shown += 1
		assert_true(caption.ends_with(":"), caption)
		var name: String = line.cell_text(1)
		assert_eq(line.cell_left(1) - line.cell_left(0), float((caption.length() + 1) * CellRow.CELL_WIDTH), "the name follows %s" % caption)
		assert_eq(line.cell_left(2) - line.cell_left(1), float((name.length() + 2) * CellRow.CELL_WIDTH), "the figure follows %s" % name)
	assert_gt(shown, 0, "a year with something to show")
	assert_false((review.get_node("%DividerC") as Control).visible, "no second rule under the last striped line")
	assert_eq(review.outlier_row(0).theme_type_variation, CellRow.LINE)
	assert_eq(review.outlier_row(1).theme_type_variation, CellRow.LINE_STRIPE)
	assert_eq(review.industry_lefts().size(), 6, "six industries")


## D375: on the Market tab's narrow copy the figure follows the name, and a
## name too long for the line is shortened so the figure shows whole; the
## whole name is then its tooltip. With no margin section under them the
## outliers keep their closing rule.
func test_the_market_tabs_review_shortens_a_name_for_its_figure() -> void:
	_start()
	var state: GameState = _session.state()
	var long_name: String = "My Pillow, Your Pillow, We're All Pillows!"
	for stalk: StalkState in state.stalks:
		stalk.definition.display_name = long_name
	var review: YearDigestPanel = _tabs().market_tab().review()
	review.show_digest(YearDigest.for_latest_year(state), state)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	await wait_physics_frames(3)
	var shown: int = 0
	for index: int in 4:
		var line: CellRow = review.outlier_company_line(index)
		var name: String = line.cell_text(1)
		if name.is_empty():
			continue
		shown += 1
		var figure: String = line.cell_text(2)
		assert_true(name.ends_with("…"), "shortened: %s" % name)
		assert_true(long_name.begins_with(name.trim_suffix("…")), name)
		assert_eq(line.cell_tooltip(1), TermTips.fit(long_name), "the whole name on its hover")
		assert_eq(line.cell_left(2) - line.cell_left(1), float((name.length() + 2) * CellRow.CELL_WIDTH), "the figure follows %s" % name)
		var room: int = YearDigestPanel.HALF_LINE_CHARS - YearDigestPanel.HALF_INDENT_CHARS - 2 - figure.length()
		if room >= YearDigestPanel.HALF_NAME_AT_LEAST_CHARS:
			assert_eq(name.length(), room, "the name takes what the figure leaves")
			assert_false(line.cell_overflows(2), "the figure shows whole: %s" % figure)
	assert_gt(shown, 0, "a year with something to show")
	assert_true((review.get_node("%DividerC") as Control).visible, "the outliers' closing rule, with nothing under them")


## A name that fits is shown whole, with no tooltip repeating it (D187).
func test_the_market_tabs_review_leaves_a_short_name_alone() -> void:
	_start()
	var state: GameState = _session.state()
	for stalk: StalkState in state.stalks:
		stalk.definition.display_name = "Farms+"
	var review: YearDigestPanel = _tabs().market_tab().review()
	review.show_digest(YearDigest.for_latest_year(state), state)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	await wait_physics_frames(3)
	var shown: int = 0
	for index: int in 4:
		var line: CellRow = review.outlier_company_line(index)
		if line.cell_text(1).is_empty():
			continue
		shown += 1
		assert_eq(line.cell_text(1), "Farms+")
		assert_eq(line.cell_tooltip(1), "", "nothing to add")
		assert_eq(line.cell_left(2) - line.cell_left(1), float(8 * CellRow.CELL_WIDTH), "the figure two spaces after the name")
	assert_gt(shown, 0, "a year with something to show")


## The COMPANIES list is striped by where each line shows, so every other
## line is shaded before and after a sort, and the company on the tab is the
## solid band (D373).
func test_the_companies_list_is_striped_in_the_order_shown() -> void:
	_start()
	var company: StringName = _session.state().market.companies[0].id
	_tabs().show_company(company)
	_tabs().company_tab().pick_button().pressed.emit()
	await wait_physics_frames(2)
	var picker: CompanyPicker = _tabs().company_picker()
	for _press: int in 2:
		var order: Array[StringName] = picker.shown_order()
		for index: int in order.size():
			var expected: StringName = CellRow.LINE
			if order[index] == company:
				expected = CellRow.LINE_SELECTED
			elif index % 2 == 1:
				expected = CellRow.LINE_STRIPE
			assert_eq(picker.row_for(order[index]).theme_type_variation, expected, "line %d" % index)
		picker.press_heading(1)
	# The sort moved the lines; they are placed on the next layout.
	await wait_physics_frames(2)
	var first: CellRow = picker.row_for(picker.shown_order()[0])
	var second: CellRow = picker.row_for(picker.shown_order()[1])
	assert_eq(second.global_position.y - first.global_position.y, first.size.y, "no gap between a rule and the next line")


## The board's rows fill the board: the NAME column takes whatever the whole
## characters of the other columns leave over, so SELL ends at the row's
## padding and not short of it (D372).
func test_the_boards_rows_end_at_sell() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.EXCHANGE)
	await wait_physics_frames(2)
	var exchange: ExchangeTab = _tabs().exchange()
	var header: CompanyRow = exchange.get_node("%HeaderSlot").get_child(0)
	var held_id: StringName = _session.state().market.companies[0].id
	for row: CompanyRow in [header, exchange.row_for(held_id)]:
		var cells: Control = row.get_node("Row")
		var trade: Control = row.trade_box()
		assert_eq(trade.global_position.x + trade.size.x, cells.global_position.x + cells.size.x, "the trade box ends the row")
		assert_eq(cells.size.x, row.size.x - 2.0 * CellRow.ROW_PADDING, "and the row is filled")


## The MESSAGES tab's list of names starts on the line the READY box does.
func test_the_messages_list_stands_over_the_ready_box() -> void:
	_start()
	_tabs().select_tab(MarketTabs.Tab.MESSAGES)
	await wait_physics_frames(2)
	var column: Control = _tabs().messages_tab().get_node("%PlayerColumn")
	var ready: Control = _screen.get_node("%ReadyFrame")
	assert_eq(column.global_position.x, ready.global_position.x, "left edges")
	assert_eq(column.size.x, ready.size.x, "widths")


# ------------------------------------------------------------------ the bars

## The top and bottom bars mirror each other: three boxes each, the left pair
## one width and the right pair one width, so the middles start and end
## together.
func test_the_top_and_bottom_bars_mirror_each_other() -> void:
	_start()
	await wait_physics_frames(2)
	var pairs: Array[Array] = [
		["%YearPanel", "%LoanFrame"], ["%EventPanel", "%MessagesFrame"], ["%YeehawPanel", "%ReadyFrame"],
	]
	for pair: Array in pairs:
		var top: Control = _screen.get_node(pair[0])
		var bottom: Control = _screen.get_node(pair[1])
		assert_eq(top.global_position.x, bottom.global_position.x, "%s and %s start together" % pair)
		assert_eq(top.size.x, bottom.size.x, "%s and %s are one width" % pair)


## The year box is a set width: the headline beside it is where it was however
## the year reads.
func test_the_year_box_does_not_change_width_with_the_year() -> void:
	_start()
	await wait_physics_frames(2)
	var box: Control = _screen.get_node("%YearPanel")
	var label: Label = _screen.get_node("%YearLabel")
	var before: float = box.size.x
	label.text = GameplayScreen.WIDEST_YEAR
	await wait_physics_frames(2)
	assert_eq(box.size.x, before)
	assert_eq(box.get_combined_minimum_size().x, before)
	var font: Font = label.get_theme_font(&"font")
	var width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size(&"font_size")).x
	assert_true(width <= label.size.x, "and the widest year fits it")


## The base game's bars are set out the same way (D381): three framed boxes
## below, the pairs one width, the year at the smaller size in its set-width
## box. The loan button's box stays when the button is hidden.
func test_the_base_games_bars_mirror_each_other_too() -> void:
	_start(GameMode.Value.BASE, 1)
	await wait_physics_frames(2)
	assert_null(_screen.market_tabs())
	assert_eq((_screen.get_node("%BottomBar") as Control).theme_type_variation, &"Unframed")
	assert_eq((_screen.get_node("%YearLabel") as Label).theme_type_variation, &"YearHeading")
	var pairs: Array[Array] = [
		["%YearPanel", "%LoanFrame"], ["%EventPanel", "%MessagesFrame"], ["%YeehawPanel", "%ReadyFrame"],
	]
	for pair: Array in pairs:
		var top: Control = _screen.get_node(pair[0])
		var bottom: PanelContainer = _screen.get_node(pair[1])
		assert_eq(bottom.theme_type_variation, &"", "%s is framed" % pair[1])
		assert_eq(top.global_position.x, bottom.global_position.x, "%s and %s start together" % pair)
		assert_eq(top.size.x, bottom.size.x, "%s and %s are one width" % pair)
	var loan_box: Control = _screen.get_node("%LoanBox")
	var loan_frame: Control = _screen.get_node("%LoanFrame")
	loan_box.visible = false
	assert_true(loan_frame.visible, "the box stays when the button goes")
	assert_true((_screen.get_node("%Boards") as Control).visible, "the boards are the base game's own")
