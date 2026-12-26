extends GutTest
## StalkleHeads phase S7, on screen: the real playing screen, a StalkleHeads
## match injected, driven through its controls (docs/stalkleheads-design.md §7,
## §11 S7; decisions.md D179-D182).
##
## The things a person would check by looking, checked by a machine instead:
## the tabs replace the boards and only in this mode; the board has tickers,
## groups that collapse, sorting that never crosses a group, and a HELD column
## that trades; the regime is named; the ledger's total is the board's change;
## the digest arrives with the year; a client's screen says what the host's
## does; and every tab fits the 640 x 360 picture.


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")
const TabsScene: PackedScene = preload("res://src/ui/screens/stalkleheads/market_tabs.tscn")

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


func _start(mode: GameMode.Value = GameMode.Value.STALKLEHEADS, years: int = 0, seed_value: int = SEED) -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.max_years = 20
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = seed_value
	_session = LocalSession.create(settings, MatchSetup.load_library(mode))
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)
	# Year 0 has trading closed; ready up to reach year 1, where it opens.
	for _year: int in years:
		_session.set_ready(&"p0", true)
	if _screen.news_panel() != null:
		_screen.news_panel().close()


func _state() -> GameState:
	return _session.state()


func _tabs() -> MarketTabs:
	return _screen.market_tabs()


func _exchange() -> ExchangeTab:
	return _tabs().exchange()


## The board's heading row. Sorting goes through a click on it, so a test
## also covers the heading's wiring to the tab (docs/test-audit.md FH12).
func _header() -> CompanyRow:
	return _exchange().get_node("%HeaderSlot").get_child(0)


func _player() -> PlayerState:
	return _state().player_by_id(&"p0")


func _first_living_company() -> CompanyState:
	for company: CompanyState in _state().market.companies:
		if not _state().stalk_by_id(company.id).is_bankrupt:
			return company
	return null


## A click on a label that listens through its `gui_input` signal (a column
## heading), as the engine would deliver it.
func _click_label(label: Control) -> void:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	label.gui_input.emit(press)


func _click(control: Control) -> void:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	control._gui_input(press)


## A click on a board row's name, which is what opens the Company tab.
func _click_name(row: CompanyRow) -> void:
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.global_position = row.name_cell().get_global_rect().get_center()
	row._gui_input(press)


# ------------------------------------------------------------- which screen

## §14 q1: the base game's board is left alone. No tabs, no HELD column.
func test_a_base_game_match_keeps_its_three_boards() -> void:
	_start(GameMode.Value.BASE, 1)
	assert_null(_screen.market_tabs())
	assert_null(_screen.year_digest())
	assert_true(_screen.get_node("%Boards").visible)
	assert_false(_screen.get_node("%MarketSlot").visible)


func test_a_stalkleheads_match_shows_its_tabs_in_place_of_the_boards() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	assert_not_null(_tabs())
	assert_false(_screen.get_node("%Boards").visible)
	assert_true(_screen.get_node("%MarketSlot").visible)
	var captions: PackedStringArray = []
	for tab: MarketTabs.Tab in MarketTabs.CAPTIONS:
		captions.append(_tabs().tab_button(tab).text)
	assert_eq(captions, PackedStringArray(["EXCHANGE", "MARKET", "INDUSTRIES", "COMPANY", "PERFORMANCE", "MESSAGES", "MUSIC"]))
	assert_eq(_tabs().current_tab(), MarketTabs.Tab.EXCHANGE)


func test_pressing_a_tab_shows_it_and_only_it() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	_tabs().tab_button(MarketTabs.Tab.INDUSTRIES).pressed.emit()
	assert_eq(_tabs().current_tab(), MarketTabs.Tab.INDUSTRIES)
	assert_true(_tabs().industries_tab().visible)
	assert_false(_exchange().visible)
	assert_false(_tabs().market_tab().visible)


# ---------------------------------------------------------------- the board

## Every row is on the board under a header, and every company row shows its
## ticker beside the full name.
func test_the_board_groups_every_row_under_its_industry() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var order: Array[StringName] = _exchange().visible_order()
	var group: StringName = &""
	var seen: int = 0
	for id: StringName in order:
		var header: CompanyRow = _exchange().group_row_for(id)
		if header != null:
			group = id
			continue
		seen += 1
		var company: CompanyState = _state().market.company_by_id(id)
		if company != null:
			assert_eq(group, company.profile.industry, "%s sits under its industry" % id)
		else:
			assert_eq(group, ExchangeTab.INDEX_AND_BOND, "%s sits with the index and the bond" % id)
		var row: StalkState = _state().stalk_by_id(id)
		assert_eq(_exchange().row_for(id).column_text(CompanyRow.SORT_TICKER), String(row.definition.ticker))
		assert_eq(_exchange().row_for(id).column_text(CompanyRow.SORT_NAME), row.definition.display_name)
	assert_eq(seen, _state().stalks.size(), "every board row once")


## The industry header carries the members' average P/E and the year's move:
## the tier-2 comparison, two lines apart (§7.2).
func test_an_industry_header_shows_its_average_pe_and_its_year() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	for industry: IndustryState in _state().market.industries:
		var header: CompanyRow = _exchange().group_row_for(industry.id)
		assert_eq(
			header.column_text(CompanyRow.SORT_PE),
			Palette.format_decimal(MarketReadouts.industry_average_pe(_state(), industry.id), 1),
		)
		assert_eq(
			header.column_text(CompanyRow.SORT_CHANGE),
			Palette.format_percent_change(_state().latest_result().industry_performance[industry.id]),
		)


## A company row's figures are the readouts', and P/E is blank for the bond
## and the index.
func test_a_company_row_shows_its_derived_figures() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var company: CompanyState = _first_living_company()
	var row: CompanyRow = _exchange().row_for(company.id)
	var stalk: StalkState = _state().stalk_by_id(company.id)
	assert_eq(row.column_text(CompanyRow.SORT_PRICE), str(stalk.price))
	assert_eq(row.column_text(CompanyRow.SORT_CHANGE), Palette.format_change(stalk.last_yearly_change))
	assert_eq(row.column_text(CompanyRow.SORT_EPS), Palette.format_decimal(company.earnings_per_share(), 2))
	assert_eq(row.column_text(CompanyRow.SORT_PE), Palette.format_decimal(MarketReadouts.company_pe(_state(), company), 1))
	assert_eq(row.column_text(CompanyRow.SORT_DIVIDEND), Palette.format_dividend(MarketReadouts.dividend_shown(_state(), company.id)))
	for other_id: StringName in [EarningsMarket.BOND_ID, EarningsMarket.INDEX_ID]:
		assert_eq(_exchange().row_for(other_id).column_text(CompanyRow.SORT_PE), "", "%s has no P/E" % other_id)


## Buying through the board's own row: HELD goes up, S comes alive.
func test_buying_through_a_row_fills_its_held_column() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var company: CompanyState = _first_living_company()
	var row: CompanyRow = _exchange().row_for(company.id)
	assert_true(row.sell_is_blocked(), "nothing to sell yet")

	row.type_amount("3")
	row.press_buy()

	assert_eq(_player().shares_of(company.id), 3)
	assert_eq(row.column_text(CompanyRow.SORT_HELD), "3")
	assert_false(row.sell_is_blocked())


func test_selling_through_a_row_empties_its_held_column() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var company: CompanyState = _first_living_company()
	var row: CompanyRow = _exchange().row_for(company.id)
	row.type_amount("4")
	row.press_buy()
	row.type_amount("4")
	row.press_sell()
	assert_eq(_player().shares_of(company.id), 0)
	assert_eq(row.column_text(CompanyRow.SORT_HELD), "0")
	assert_true(row.sell_is_blocked())


## The quantity is checked as it is typed, from the authority's own rule.
func test_a_quantity_too_large_to_buy_greys_the_button() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var row: CompanyRow = _exchange().row_for(_first_living_company().id)
	row.type_amount("999999")
	assert_true(row.buy_is_blocked())
	row.type_amount("1")
	assert_false(row.buy_is_blocked())


func test_year_zero_and_readying_up_close_the_board() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	var row: CompanyRow = _exchange().row_for(_first_living_company().id)
	assert_true(row.buy_is_blocked(), "year 0 has trading closed")
	_session.set_ready(&"p0", true)
	assert_false(row.buy_is_blocked(), "year 1 is open")
	_player().is_ready = true
	_screen.refresh()
	assert_true(row.buy_is_blocked(), "and closed again once ready (D97)")


# ---------------------------------------------------- collapsing and sorting

func test_clicking_an_industry_header_collapses_and_expands_it() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var industry_id: StringName = _state().market.industries[0].id
	var header: CompanyRow = _exchange().group_row_for(industry_id)
	var member: StringName = MarketReadouts.industry_members(_state(), industry_id)[0].id

	_click(header)
	assert_true(_exchange().is_collapsed(industry_id))
	assert_false(_exchange().visible_order().has(member), "its members are hidden")
	assert_true(_exchange().visible_order().has(industry_id), "its header stays")
	assert_eq(header.line_text().left(1), CompanyRow.MARKER_CLOSED)

	_click(header)
	assert_false(_exchange().is_collapsed(industry_id))
	assert_true(_exchange().visible_order().has(member))


## §12.1: collapsing and sorting change nothing in `GameState`, so a player
## who collapses every group sends and receives what one who collapses none
## does.
func test_collapsing_and_sorting_change_nothing_in_the_match() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	var before: Dictionary = StateSync.encode_state(_state(), 0)
	for industry: IndustryState in _state().market.industries:
		_click(_exchange().group_row_for(industry.id))
	_click_label(_header().get_node("%Pe"))
	_click_label(_header().get_node("%Pe"))
	assert_eq(_exchange().sort_column(), CompanyRow.SORT_PE)
	assert_true(_exchange().is_sorted_descending(), "both clicks reached the board")
	_screen.refresh()
	assert_eq(var_to_bytes(StateSync.encode_state(_state(), 0)), var_to_bytes(before))


## Sorting reorders the members of each group and never moves a row out of it.
func test_sorting_by_pe_orders_each_group_and_never_crosses_one() -> void:
	_start(GameMode.Value.STALKLEHEADS, 5)
	var groups_before: Array[StringName] = _groups_in(_exchange().visible_order())

	_click_label(_header().get_node("%Pe"))
	var ascending: Array[StringName] = _exchange().visible_order()
	assert_eq(_groups_in(ascending), groups_before, "the groups do not move")
	_assert_each_group_ordered_by_pe(ascending, false)

	_click_label(_header().get_node("%Pe"))
	assert_true(_exchange().is_sorted_descending(), "a second click reverses")
	_assert_each_group_ordered_by_pe(_exchange().visible_order(), true)


func test_a_refresh_keeps_the_chosen_sort() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	_click_label(_header().get_node("%Price"))
	var sorted: Array[StringName] = _exchange().visible_order()
	assert_eq(_exchange().sort_column(), CompanyRow.SORT_PRICE, "the click reached the board")
	_screen.refresh()
	assert_eq(_exchange().visible_order(), sorted)


func _groups_in(order: Array[StringName]) -> Array[StringName]:
	var groups: Array[StringName] = []
	for id: StringName in order:
		if _exchange().group_row_for(id) != null:
			groups.append(id)
	return groups


## Within each group: every company with a P/E, in order, then every one
## without (a missing figure sorts last either way).
func _assert_each_group_ordered_by_pe(order: Array[StringName], descending: bool) -> void:
	var group_pes: Array[float] = []
	for id: StringName in order + [&"__end__"] as Array[StringName]:
		if id == &"__end__" or _exchange().group_row_for(id) != null:
			var seen_missing: bool = false
			for index: int in group_pes.size():
				if is_nan(group_pes[index]):
					seen_missing = true
					continue
				assert_false(seen_missing, "a P/E after a missing one, before %s" % id)
				if index > 0 and not is_nan(group_pes[index - 1]):
					if descending:
						assert_true(group_pes[index - 1] >= group_pes[index], "descending before %s" % id)
					else:
						assert_true(group_pes[index - 1] <= group_pes[index], "ascending before %s" % id)
			group_pes.clear()
			continue
		var company: CompanyState = _state().market.company_by_id(id)
		if company != null:
			group_pes.append(MarketReadouts.company_pe(_state(), company))


# --------------------------------------------------------- the side panel

func test_the_side_panel_shows_cash_rankings_and_the_desk() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var side: SidePanel = _tabs().side_panel()
	assert_eq(side.cash_text(), Palette.format_money(_player().cash))
	assert_eq(side.ranking_row_count(), _state().players.size())
	var returns: Dictionary[NpcStrategy.Value, float] = MarketReadouts.desk_returns(_state())
	var lines: PackedStringArray = side.desk_lines()
	assert_eq(lines.size(), returns.size())
	var best: NpcStrategy.Value = MarketReadouts.strategies_by_return(_state())[0]
	assert_eq(lines[0], "%s %s" % [
		Palette.sentence_case(NpcStrategy.name_of(best).to_lower()), Palette.format_percent_change(returns[best]),
	])


func test_the_side_panel_lists_short_interest() -> void:
	_start(GameMode.Value.STALKLEHEADS, 8)
	var expected: PackedStringArray = []
	for entry: Array in MarketReadouts.short_interest(_state()):
		expected.append("%s %s" % [
			_state().stalk_by_id(entry[0]).definition.ticker, SidePanel.short_interest_words(_state(), entry[0]),
		])
	assert_eq(_tabs().side_panel().short_interest_lines(), expected)
	for line: String in expected:
		assert_true(line.contains("%"), "a percent of the company, not a share count (D213)")


## D222: clicking a ticker under SHORT INTEREST opens that company.
func test_a_short_interest_entry_opens_its_company() -> void:
	_start(GameMode.Value.STALKLEHEADS, 8)
	var rows: Array[CellRow] = _tabs().side_panel().short_interest_rows()
	assert_false(rows.is_empty(), "something is shorted by year 8")
	var row: CellRow = rows[rows.size() - 1]
	_tabs().select_tab(MarketTabs.Tab.EXCHANGE)
	_click(row)
	assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
	var ticker: String = String(_state().stalk_by_id(row.key).definition.ticker)
	assert_string_contains(_tabs().company_tab().identity_text(), ticker)


func test_short_interest_words_say_flagged_and_squeezed() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var company: CompanyState = _state().market.company_by_id(&"stryker")
	var desk: NpcDesk = _state().market.desk
	for trader: NpcTraderState in desk.traders:
		trader.set_short(&"stryker", 0)
	desk.traders[0].set_short(&"stryker", roundi(float(company.shares_outstanding) * 0.2))
	assert_eq(SidePanel.short_interest_words(_state(), &"stryker"), "20% FLAGGED")
	company.squeeze_premium = 10
	company.squeeze_remaining_percent = 60
	assert_eq(SidePanel.short_interest_words(_state(), &"stryker"), "20% SQUEEZED")
	desk.traders[0].set_short(&"stryker", 0)
	assert_eq(SidePanel.short_interest_words(_state(), &"stryker"), "0% SQUEEZED", "covered, the lift still in")


## D340: HOLDINGS, RANKINGS and DESK span the side panel below them, edge to
## edge, on the board and on a tab where a button has opened the panel.
func test_the_side_buttons_span_the_panel() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	_screen.size = Vector2(640, 360)
	var tabs: MarketTabs = _tabs()
	for tab: MarketTabs.Tab in [MarketTabs.Tab.EXCHANGE, MarketTabs.Tab.COMPANY]:
		tabs.select_tab(tab)
		if not tabs.is_side_open():
			tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
		await wait_physics_frames(2)
		var frame: Rect2 = tabs.side_panel().get_parent_control().get_global_rect()
		var first: Rect2 = tabs.side_button(SidePanel.Page.HOLDINGS).get_global_rect()
		var last: Rect2 = tabs.side_button(SidePanel.Page.DESK).get_global_rect()
		assert_eq(first.position.x, frame.position.x, "left edges, %s" % tab)
		assert_eq(last.end.x, frame.end.x, "right edges, %s" % tab)


## D183: on the board the panel is always open; elsewhere it starts closed, a
## button opens it on its page, the same button closes it, a tab change closes it.
func test_the_side_panel_opens_and_closes_as_asked() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var tabs: MarketTabs = _tabs()
	assert_true(tabs.is_side_open(), "open on the board")
	tabs.side_button(SidePanel.Page.DESK).pressed.emit()
	assert_eq(tabs.side_panel().current_page(), SidePanel.Page.DESK)
	tabs.side_button(SidePanel.Page.DESK).pressed.emit()
	assert_true(tabs.is_side_open(), "the board's panel does not close")

	tabs.select_tab(MarketTabs.Tab.COMPANY)
	assert_false(tabs.is_side_open(), "closed on another tab")
	tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
	assert_true(tabs.is_side_open())
	assert_eq(tabs.side_panel().current_page(), SidePanel.Page.HOLDINGS)
	assert_true(tabs.side_button(SidePanel.Page.HOLDINGS).button_pressed)
	tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
	assert_false(tabs.is_side_open(), "the same button closes it")

	tabs.side_button(SidePanel.Page.RANKINGS).pressed.emit()
	tabs.select_tab(MarketTabs.Tab.INDUSTRIES)
	assert_false(tabs.is_side_open(), "a tab change closes it")
	tabs.select_tab(MarketTabs.Tab.EXCHANGE)
	assert_true(tabs.is_side_open())


## F1: opened on another tab, the panel lies over the tab like a window - the
## tab keeps its width - and on the board it has a column of its own.
func test_the_side_panel_lies_over_the_tabs_but_beside_the_board() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	_screen.size = Vector2(640, 360)
	var tabs: MarketTabs = _tabs()
	var frame: PanelContainer = tabs.get_node("%SideFrame")
	assert_eq(frame.theme_type_variation, &"OverlayFrame", "framed brightly")

	tabs.select_tab(MarketTabs.Tab.MARKET)
	await wait_physics_frames(2)
	var page: Control = tabs.market_tab()
	var width: float = page.size.x
	tabs.side_button(SidePanel.Page.HOLDINGS).pressed.emit()
	await wait_physics_frames(2)
	assert_eq(page.size.x, width, "the tab is not squeezed")
	assert_gt(page.get_global_rect().end.x, frame.global_position.x, "the panel covers its right-hand side")

	tabs.select_tab(MarketTabs.Tab.EXCHANGE)
	await wait_physics_frames(2)
	assert_true(tabs.exchange().get_global_rect().end.x <= frame.global_position.x, "the board is not covered")


## Your holdings, in the order bought (D371), each the base game's row: a box
## and SELL.
func test_holdings_list_what_you_own_and_sell_from_there() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var side: SidePanel = _tabs().side_panel()
	assert_eq(side.holding_ids(), [] as Array[StringName])
	var first: StringName = _exchange().board_order()[0]
	var later: StringName = _exchange().board_order()[4]
	_session.request_buy(&"p0", later, 2)
	_session.request_buy(&"p0", first, 3)
	assert_eq(side.holding_ids(), [later, first] as Array[StringName], "the order bought")
	var row: HoldingRow = side.holding_row(first)
	assert_eq((row.get_node("%Name") as Label).text, String(_state().stalk_by_id(first).definition.ticker))
	assert_eq((row.get_node("%Owned") as Label).text, "3")
	assert_false((row.get_node("%SellAllButton") as Button).visible, "sell only, no ALL")

	var amount: LineEdit = row.get_node("%Amount")
	amount.text = "3"
	amount.text_changed.emit("3")
	(row.get_node("%SellButton") as Button).pressed.emit()
	assert_eq(_player().shares_of(first), 0)
	assert_eq(side.holding_ids(), [later] as Array[StringName], "sold out, gone from the list")


## The trade box never moves: SELL is greyed, not hidden, and every box is the
## same width on every row (manual-testing.md E, D183).
func test_the_trade_box_keeps_its_place() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	_screen.size = Vector2(640, 360)
	await wait_physics_frames(2)
	var company: CompanyState = _first_living_company()
	var box: TradeBox = _exchange().row_for(company.id).trade_box()
	var buy: Button = box.get_node("%BuyButton")
	var sell: Button = box.get_node("%SellButton")
	var before: float = buy.global_position.x
	assert_true(sell.visible)
	assert_true(sell.disabled)
	_session.request_buy(&"p0", company.id, 1)
	await wait_physics_frames(2)
	assert_eq(buy.text, "BUY")
	assert_eq(sell.text, "SELL")
	assert_eq(buy.global_position.x, before, "BUY did not move")
	assert_false(sell.disabled)
	assert_eq(box.size.x, float(TradeBox.WIDTH_CHARS * CellRow.CELL_WIDTH))


## Clicking a column heading marks it with the triangle pointing up, again
## pointing down, and the caption itself never changes (D371).
func test_the_sorted_heading_shows_its_direction() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var header: CompanyRow = _exchange().get_node("%HeaderSlot").get_child(0)
	_click_label(header.get_node("%Pe"))
	assert_eq(header.sort_mark(CompanyRow.SORT_PE), SortMark.Direction.UP)
	assert_eq(header.column_text(CompanyRow.SORT_PE), "P/E ")
	_click_label(header.get_node("%Pe"))
	assert_eq(header.sort_mark(CompanyRow.SORT_PE), SortMark.Direction.DOWN)
	_click_label(header.get_node("%Name"))
	assert_eq(header.sort_mark(CompanyRow.SORT_NAME), SortMark.Direction.UP)
	assert_eq(header.column_text(CompanyRow.SORT_NAME), "NAME")
	assert_eq(header.sort_mark(CompanyRow.SORT_PE), SortMark.Direction.NONE)
	assert_eq(header.column_text(CompanyRow.SORT_PE), "P/E ")


# ---------------------------------------------------------- the company tab

## Only the symbol and the name open the Company tab: a click on the HELD
## figure or the trade box, at the row's far end, leaves the board (D208).
func test_clicking_a_row_away_from_its_name_stays_on_the_exchange() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var row: CompanyRow = _exchange().row_for(_first_living_company().id)
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.global_position = row.get_global_rect().end - Vector2(2, 2)
	assert_false(row.opens_company_at(press.global_position))
	row._gui_input(press)
	assert_eq(_tabs().current_tab(), MarketTabs.Tab.EXCHANGE)


## The event box lights as a row does, keeps the plain cursor, and goes back
## (D426).
func test_the_event_box_lights_and_keeps_the_plain_cursor() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var box: PanelContainer = _screen.get_node("%EventPanel")
	assert_eq(box.mouse_default_cursor_shape, 0)
	assert_false(_screen.is_event_strip_lit())
	_screen.show_event_strip_lit(true)
	assert_eq(box.theme_type_variation, &"PanelHover")
	_screen.show_event_strip_lit(false)
	assert_eq(box.theme_type_variation, &"")
	# The text inside takes the mouse too: moving from it onto the box's
	# edge must not leave the box dark.
	var text: Control = _screen.get_node("%EventFlavour")
	text.mouse_entered.emit()
	assert_true(_screen.is_event_strip_lit())
	box.mouse_entered.emit()
	text.mouse_exited.emit()
	assert_true(_screen.is_event_strip_lit())
	box.mouse_exited.emit()
	assert_false(_screen.is_event_strip_lit())


## A company's row lights, whole, while the mouse is on its symbol or name,
## the two cells that open the company, and nowhere else on it (D424). It keeps
## the plain cursor.
func test_a_company_row_lights_only_over_its_symbol_and_name() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var row: CompanyRow = _exchange().row_for(_first_living_company().id)
	assert_eq(row.mouse_default_cursor_shape, 0)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.global_position = row.name_cell().get_global_rect().get_center()
	row._gui_input(motion)
	assert_true(row.is_lit())
	assert_eq(row.theme_type_variation, &"CardHover")
	motion.global_position = row.get_global_rect().end - Vector2(60, 4)
	row._gui_input(motion)
	assert_false(row.is_lit())
	assert_eq(row.theme_type_variation, &"Card")
	motion.global_position = row.name_cell().get_global_rect().get_center()
	row._gui_input(motion)
	row.mouse_exited.emit()
	assert_false(row.is_lit())


## Clicking a row on the board opens that company on the Company tab (D103's
## gesture), with its regime named (§14 q8).
func test_clicking_a_row_opens_its_company_with_the_regime_named() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var company: CompanyState = _first_living_company()
	_click_name(_exchange().row_for(company.id))

	assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	assert_eq(tab.shown_id(), company.id)
	assert_string_contains(tab.identity_text(), MarketReadouts.regime_caption(_state(), company))
	assert_string_contains(tab.identity_text(), ", ")
	assert_string_contains(tab.identity_text(), " year")


func test_the_company_tab_shows_five_years_of_earnings() -> void:
	_start(GameMode.Value.STALKLEHEADS, 6)
	var company: CompanyState = _first_living_company()
	_tabs().show_company(company.id)
	var tab: CompanyTab = _tabs().company_tab()
	assert_eq(tab.years_line(), "EARNINGS Year 2 Year 3 Year 4 Year 5 Year 6")
	var history: Array[CompanyState] = MarketReadouts.company_history(_state(), company.id, 5)
	var revenue: PackedStringArray = ["Revenue"]
	for record: CompanyState in history:
		revenue.append(Palette.format_decimal(record.revenue, 0))
	assert_eq(tab.earnings_line(CompanyTab.Line.REVENUE), " ".join(revenue))


## D307: the earnings table is a grid. The year line is closed on top, the
## figures are striped by turns, every cell is padded a character each side,
## and nothing is clipped - not this match's figures, and not the widest a
## column must hold ("Year 20", a seven-figure revenue).
func test_the_earnings_table_is_a_padded_striped_grid_that_clips_nothing() -> void:
	_start(GameMode.Value.STALKLEHEADS, 6)
	var company: CompanyState = _first_living_company()
	_tabs().show_company(company.id)
	await wait_process_frames(2)
	var tab: CompanyTab = _tabs().company_tab()
	var rows: Array[CellRow] = tab.earnings_rows()
	assert_eq(rows.size(), 1 + CompanyTab.LINE_CAPTIONS.size())
	assert_eq(rows[0].theme_type_variation, CompanyTab.GRID_HEAD)
	for index: int in range(1, rows.size()):
		var expected: StringName = CompanyTab.GRID_ROW
		if index % 2 == 0:
			expected = CompanyTab.GRID_ROW_STRIPE
		assert_eq(rows[index].theme_type_variation, expected, "line %d" % index)
	for row: CellRow in rows:
		for cell: int in row.cell_count():
			assert_eq(row.cell_padding(cell), Vector2(CellRow.CELL_WIDTH, CellRow.CELL_WIDTH))
			assert_false(row.cell_overflows(cell), "clipped: '%s'" % row.cell_text(cell))
	# The widest each column must hold.
	rows[0].set_cell(1, "Year 20")
	rows[1].set_cell(2, "9999999")
	assert_false(rows[0].cell_overflows(1), "Year 20 is clipped")
	assert_false(rows[1].cell_overflows(2), "a seven-figure revenue is clipped")
	rows[1].set_cell(0, "Earnings/share")
	assert_false(rows[1].cell_overflows(0), "the longest caption is clipped")


## D307: a year with no figures yet has no column. In year 1 there are two,
## Year 0 and Year 1, and the grid ends after them; by year 6 all five show.
func test_the_earnings_table_grows_a_column_a_year_up_to_five() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var company: CompanyState = _first_living_company()
	_tabs().show_company(company.id)
	var tab: CompanyTab = _tabs().company_tab()
	var expected: int = MarketReadouts.company_history(_state(), company.id, CompanyTab.YEARS_SHOWN).size()
	assert_eq(expected, 2, "year 1 has two years of figures")
	for row: CellRow in tab.earnings_rows():
		for cell: int in range(1, row.cell_count()):
			assert_eq(row.cell_shown(cell), cell <= expected, "column %d" % cell)
	assert_eq(tab.years_line(), "EARNINGS Year 0 Year 1")
	for _year: int in 5:
		_session.set_ready(&"p0", true)
	_tabs().show_company(company.id)
	for row: CellRow in tab.earnings_rows():
		for cell: int in range(1, row.cell_count()):
			assert_true(row.cell_shown(cell), "column %d in year 6" % cell)


## D412: a short squeeze's part of the move is in "This event", so the six
## lines add up to Total in a year a squeeze fires and in the year it comes off.
func test_the_ledgers_lines_add_up_to_total_in_a_squeeze_year() -> void:
	var squeeze_years: int = 0
	for seed_value: int in range(700, 720):
		_start(GameMode.Value.STALKLEHEADS, 0, seed_value)
		for _year: int in 9:
			_session.set_ready(&"p0", true)
			var latest: EarningsYearResult = _state().latest_result()
			for company: CompanyState in _state().market.companies:
				var ledger: PriceLedger = latest.ledger_for(company.id)
				if ledger == null or ledger.squeeze == 0:
					continue
				if _state().stalk_by_id(company.id).is_bankrupt:
					continue
				squeeze_years += 1
				_tabs().show_company(company.id)
				var widget: LedgerWidget = _tabs().company_tab().ledger()
				var sum: int = 0
				for row: CellRow in widget.line_rows():
					sum += int(row.cell_text(1))
				assert_eq(sum, ledger.total(), "seed %d, %s" % [seed_value, company.id])
				assert_eq(widget.lines_text()[4], "This event %s" % Palette.format_change(ledger.event_total()))
				assert_eq(widget.line_rows().size(), 6)
		if squeeze_years >= 6:
			break
	assert_gt(squeeze_years, 0, "some match has a squeeze")


## D158 and §14 q7: Yearly Change includes the event, and the ledger breaks it
## down - so the ledger's total is the board's change, for every company.
func test_the_ledgers_total_is_the_boards_change() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	var latest: EarningsYearResult = _state().latest_result()
	var checked: int = 0
	for company: CompanyState in _state().market.companies:
		var ledger: PriceLedger = latest.ledger_for(company.id)
		if ledger == null or _state().stalk_by_id(company.id).is_bankrupt:
			continue
		checked += 1
		_tabs().show_company(company.id)
		var lines: PackedStringArray = _tabs().company_tab().ledger().lines_text()
		var stalk: StalkState = _state().stalk_by_id(company.id)
		assert_eq(lines[lines.size() - 1], "Total %s" % Palette.format_change(stalk.last_yearly_change), String(company.id))
		assert_eq(lines[4], "This event %s" % Palette.format_change(ledger.event_total()))
	# Skipping every company would leave nothing asserted (docs/test-audit.md FH11).
	assert_gt(checked, 0, "some company has a ledger")


## The arrows walk the companies in the match's own order and wrap; sorting
## the board does not change it (F4 asked for this back, D184).
func test_the_arrows_walk_the_companies_and_wrap() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	_click_label(_exchange().get_node("%HeaderSlot").get_child(0).get_node("%Pe"))
	var order: Array[StringName] = []
	for stalk: StalkState in _state().stalks:
		order.append(stalk.id)
	_tabs().show_company(order[0])
	var tab: CompanyTab = _tabs().company_tab()
	tab.get_node("%NextButton").pressed.emit()
	assert_eq(tab.shown_id(), order[1])
	tab.get_node("%NextButton").pressed.emit()
	assert_eq(tab.shown_id(), order[2])
	tab.get_node("%PreviousButton").pressed.emit()
	tab.get_node("%PreviousButton").pressed.emit()
	tab.get_node("%PreviousButton").pressed.emit()
	assert_eq(tab.shown_id(), order[order.size() - 1], "wraps")


## COMPANIES opens the list over the tab; a click picks a company and closes
## it; the NPC column counts the desk's holders.
func test_the_company_list_picks_a_company() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	_screen.size = Vector2(640, 360)
	var tabs: MarketTabs = _tabs()
	tabs.select_tab(MarketTabs.Tab.COMPANY)
	await wait_physics_frames(2)
	var tab: CompanyTab = tabs.company_tab()
	var width: float = tab.size.x
	tab.pick_button().pressed.emit()
	await wait_physics_frames(2)
	assert_true(tabs.is_picker_open())
	assert_eq(tab.size.x, width, "the tab is not squeezed")
	var picker: CompanyPicker = tabs.company_picker()
	assert_eq(picker.line_count(), _state().stalks.size())

	var counted: int = 0
	for company: CompanyState in _state().market.companies:
		var holders: int = MarketReadouts.npc_holder_count(_state(), company.id)
		var stalk: StalkState = _state().stalk_by_id(company.id)
		var mark: String = CompanyPicker.NOT_OWNED_MARK
		if _player().shares_of(company.id) > 0:
			mark = CompanyPicker.OWNED_MARK
		var expected: String = "%s %s%s" % [stalk.definition.ticker, mark, stalk.definition.display_name]
		if holders > 0:
			expected += " %d" % holders
			counted += 1
		assert_eq(picker.line_text(company.id), expected)
	assert_gt(counted, 0, "by year 4 the desk holds something")

	var last: StringName = _state().stalks[_state().stalks.size() - 1].id
	picker.choose(last)
	assert_false(tabs.is_picker_open(), "closes on a pick")
	assert_eq(tab.shown_id(), last)
	tab.pick_button().pressed.emit()
	tab.pick_button().pressed.emit()
	assert_false(tabs.is_picker_open(), "the button closes it again")
	tab.pick_button().pressed.emit()
	tabs.select_tab(MarketTabs.Tab.MARKET)
	assert_false(tabs.is_picker_open(), "a tab change closes it")


## Opening a company from a click lights COMPANY alone, not COMPANY and the
## tab the click came from.
func test_opening_a_company_lights_one_tab() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	_tabs().show_company(_first_living_company().id)
	for tab: MarketTabs.Tab in MarketTabs.CAPTIONS:
		assert_eq(_tabs().tab_button(tab).button_pressed, tab == MarketTabs.Tab.COMPANY, MarketTabs.CAPTIONS[tab])


## The Company tab says what you hold and trades from there.
func test_the_company_tab_trades_and_shows_what_you_hold() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var company: CompanyState = _first_living_company()
	_tabs().show_company(company.id)
	var tab: CompanyTab = _tabs().company_tab()
	assert_eq(tab.held_text(), "HELD 0")
	tab.trade_box().type_amount("2")
	tab.trade_box().press_buy()
	assert_eq(_player().shares_of(company.id), 2)
	assert_eq(tab.held_text(), "HELD 2")


## E6 step 62: the industry has a column of its own, so the regime phrase
## never runs into it.
func test_the_identity_line_keeps_the_industry_whole() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	for company: CompanyState in _state().market.companies:
		_tabs().show_company(company.id)
		var cells: CellRow = _tabs().company_tab().get_node("%Identity")
		var name: String = _state().market.industry_by_id(company.profile.industry).definition.display_name
		assert_eq(cells.cell_text(1), name)
		assert_true(name.length() <= CompanyTab.IDENTITY_WIDTHS[1] - 1, "%s fits with a space" % name)


## The ledger's first line carries the year-on-year percentage.
func test_the_ledger_shows_the_year_on_year_move() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var company: CompanyState = _first_living_company()
	_tabs().show_company(company.id)
	var ledger: PriceLedger = (_state().latest_result() as EarningsYearResult).ledger_for(company.id)
	var expected: String = "%d -> %d %s" % [
		ledger.price_before, ledger.price_after,
		Palette.format_percent_change(MarketReadouts.percent_change(ledger.price_before, ledger.price_after)),
	]
	assert_eq(_tabs().company_tab().ledger().lines_text()[0], expected)


## §14 q11: the Company tab names each trader.
func test_the_company_tab_names_the_traders_who_traded_it() -> void:
	_start(GameMode.Value.STALKLEHEADS, 5)
	var named: int = 0
	for company: CompanyState in _state().market.companies:
		var activity: Array[Array] = MarketReadouts.desk_activity(_state(), company.id)
		if activity.is_empty():
			continue
		_tabs().show_company(company.id)
		var lines: PackedStringArray = _tabs().company_tab().activity_lines()
		assert_eq(lines.size(), activity.size() + 1, "a heading, then one line each")
		assert_eq(lines[0], "TRADER LAST YEAR NOW")
		var trader: NpcTraderState = _state().market.desk.trader_by_id(activity[0][0])
		var expected: String = "%s %s %s" % [
			SidePanel.trader_caption(trader.definition),
			Palette.sentence_case(MarketReadouts.situation_word(activity[0][1])),
			Palette.sentence_case(MarketReadouts.position_caption(activity[0][2], activity[0][3])),
		]
		assert_eq(lines[1], expected)
		named += 1
	assert_gt(named, 0, "some company should have desk activity")


func test_the_company_tab_lists_its_investors_by_name() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var company: CompanyState = _first_living_company()
	_tabs().show_company(company.id)
	assert_eq(_tabs().company_tab().investors_text(), "None")
	_session.request_buy(&"p0", company.id, 1)
	_tabs().show_company(company.id)
	assert_eq(_tabs().company_tab().investors_text(), _player().display_name)


## RANKINGS on the side panel says which tickers a player owns, never how
## many shares (decisions.md D336).
func test_the_side_panel_rankings_tooltip_lists_tickers() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var company: CompanyState = _first_living_company()
	var ticker: String = _state().stalk_by_id(company.id).definition.board_symbol()
	_session.request_buy(&"p0", company.id, 3)

	var row: RankingRow = _tabs().side_panel().ranking_row(0)
	assert_true(row.tooltip().contains(ticker), "got: %s" % row.tooltip())
	assert_false(
		row.tooltip().contains(str(_player().shares_of(company.id))), "never how many"
	)


# ----------------------------------------------- the market and industries

func test_the_market_tab_charts_the_index_by_year() -> void:
	_start(GameMode.Value.STALKLEHEADS, 6)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var levels: Array[float] = MarketReadouts.market_index_levels(_state())
	var chart: DrawnChart = _tabs().market_tab().index_chart()
	assert_eq(chart.kind(), DrawnChart.Kind.LINES, "a line since D188")
	assert_eq(chart.series().size(), 1)
	assert_eq(chart.series()[0].size(), levels.size())
	for year: int in levels.size():
		assert_almost_eq(chart.series()[0][year], levels[year], 0.01)
	assert_eq(chart.captions()[0], "0")
	assert_eq(chart.size, MarketTab.CHART_SIZE)


func test_the_market_tabs_mood_row_marks_each_year() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var marks: PackedStringArray = []
	for result: YearResult in _state().history:
		marks.append("B" if result.mood == MarketMood.Value.BULL else "b")
	var lines: PackedStringArray = MarketTab.mood_chart_text(_state()).split("\n")
	assert_eq(lines[0], "1  2  3  4  5  6  7  8  9  10")
	assert_eq(lines[1], "%s  %s  %s  .  .  .  .  .  .  ." % [marks[0], marks[1], marks[2]])


func test_clicking_an_industry_selects_it_for_the_chart_and_the_breakdown() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	var tab: IndustriesTab = _tabs().industries_tab()
	var industry: IndustryState = _state().market.industries[2]
	var row: CellRow = null
	for child: Node in tab.get_node("%IndustryList").get_children():
		if (child as CellRow).key == industry.id:
			row = child
	_click(row)
	assert_eq(tab.selected(), industry.id)
	assert_string_contains(tab.industry_chart_title(), industry.definition.display_name.to_upper())
	assert_eq(tab.member_lines().size(), MarketReadouts.industry_members(_state(), industry.id).size())


## D183: a company shown on its own can be bought where it is shown.
func test_an_industrys_members_can_be_bought_from_the_breakdown() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	var tab: IndustriesTab = _tabs().industries_tab()
	var company: CompanyState = _first_living_company()
	var row: CellRow = null
	for child: Node in tab.get_node("%IndustryList").get_children():
		if (child as CellRow).key == company.profile.industry:
			row = child
	_click(row)
	var line: TradeLine = tab.member_line(company.id)
	line.trade_box().type_amount("4")
	line.trade_box().press_buy()
	assert_eq(_player().shares_of(company.id), 4)


# ---------------------------------------------------------------- the digest

## §6.3: the year's fundamentals in one panel, at the year turn.
func test_the_year_digest_opens_with_the_years_news() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_session.set_ready(&"p0", true)
	assert_true(_screen.news_panel().is_open())
	var digest: YearDigest = YearDigest.for_latest_year(_state())
	var lines: PackedStringArray = _screen.year_digest().lines_text()
	assert_eq(lines[0], "THE YEAR IN REVIEW Year 1")
	assert_string_contains(lines[1], Palette.format_percent_change(digest.index_move_percent))
	assert_string_contains(lines[1], MarketMood.label(digest.mood))
	assert_true(_screen.year_digest().is_visible_in_tree())


## D183: with the news panel turned off, clicking the year's event still
## opens it, with the year in review, long event or short.
func test_clicking_the_event_opens_the_year_in_review() -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.show_news = false
	stored.save_to()
	_start(GameMode.Value.STALKLEHEADS, 2)
	assert_false(_screen.news_panel().is_open(), "turned off, so it did not open by itself")
	_click_label(_screen.get_node("%EventPanel"))
	assert_true(_screen.news_panel().is_open())
	assert_eq(_screen.year_digest().lines_text()[0], "THE YEAR IN REVIEW Year 2")
	assert_true(_screen.news_panel().dont_show_again_box().button_pressed, "shows the setting")


## D342: a news item long enough to run off the screen scrolls. The title and
## the year in review's heading stay at the top, Don't show again and Close at
## the bottom, and the dialog fits the 640 x 360 picture.
func test_a_long_year_scrolls_between_a_fixed_heading_and_buttons() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_screen.size = Vector2(640, 360)
	_session.set_ready(&"p0", true)
	var panel: NewsPanel = _screen.news_panel()
	panel.show_news("A long item. ".repeat(80), "Something increased by 10")
	await wait_physics_frames(3)

	assert_true(panel.is_scrolling(), "too tall for the screen, so it scrolls")
	var dialog: Control = panel.get_node("%Dialog")
	assert_true(dialog.get_combined_minimum_size().y <= 360.0,
		"the dialog needs %d px down" % dialog.get_combined_minimum_size().y)
	var scroll: ScrollContainer = panel.scroll()
	assert_true(panel.header_slot().is_ancestor_of(_screen.year_digest().title_row()), "the heading is in the fixed part")
	assert_false(scroll.is_ancestor_of(panel.header_slot()))
	assert_false(scroll.is_ancestor_of(panel.dont_show_again_box()), "Don't show again stays put")
	assert_false(scroll.is_ancestor_of(panel.get_node("%CloseButton")), "and so does Close")
	assert_true(scroll.is_ancestor_of(_screen.year_digest()), "the rest of the review scrolls")
	assert_true(panel.get_node("%HeaderRule").visible, "a bright rule under the heading")
	assert_true(panel.get_node("%NewsRule").visible, "and one between the review and the news")
	assert_eq(_screen.year_digest().lines_text()[0], "THE YEAR IN REVIEW Year 1", "the moved heading is still filled in")


func test_a_short_year_does_not_scroll() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_screen.size = Vector2(640, 360)
	_session.set_ready(&"p0", true)
	var panel: NewsPanel = _screen.news_panel()
	panel.show_news("Short.", "")
	await wait_physics_frames(3)
	assert_false(panel.is_scrolling())
	assert_false(panel.scroll().get_v_scroll_bar().visible, "no scroll bar")


## D379: the scrolling part is exactly as tall as what it holds when that fits,
## so no empty band is left above Don't show again. The panel's own fit, made
## twice and then never again, left 50 px there under a short year in review.
func test_a_short_year_leaves_no_empty_band_under_the_news() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	_screen.size = Vector2(640, 360)
	var panel: NewsPanel = _screen.news_panel()
	panel.close()
	# The news is given here, not taken from the year the match drew: the
	# shipped news grows, and a longer line in this year once made the panel
	# scroll, which is right for the panel and wrong for this test (2026-12-10).
	panel.show_news("Short.", "")
	await wait_physics_frames(4)

	assert_true(panel.is_open())
	assert_false(panel.is_scrolling())
	var content: Control = panel.get_node("%ScrollBody")
	assert_eq(panel.scroll().size.y, content.get_combined_minimum_size().y, "as tall as what it holds")


## D379: under a year in review, a dark rule parts the news from Don't show
## again. The base game's panel has no rule there and is as it was.
func test_a_dark_rule_parts_the_news_from_dont_show_again() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	_screen.size = Vector2(640, 360)
	var panel: NewsPanel = _screen.news_panel()
	panel.show_news("Short.", "Something increased by 10")
	await wait_physics_frames(3)
	var rule: HSeparator = panel.get_node("%FootRule")
	assert_true(rule.visible)
	assert_eq(rule.theme_type_variation, &"MinorRule", "the dark rule under the headline")
	assert_true(rule.get_global_rect().position.y >= panel.scroll().get_global_rect().end.y, "under the news")
	assert_true(rule.get_global_rect().end.y <= panel.dont_show_again_box().get_global_rect().position.y, "above the box")


func test_the_base_games_news_has_no_rule_above_dont_show_again() -> void:
	_start(GameMode.Value.BASE, 1)
	assert_false((_screen.news_panel().get_node("%FootRule") as Control).visible)


## The sentiment line says what it is: this year's move carried into next
## year, named momentum rather than a forecast, which it is not (D344). Since
## D396 it is the news panel's second market line, "Year 4:", with BERRY
## BONDS' rate going from last year's to the one now open.
func test_the_digest_names_next_years_momentum() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var digest: YearDigest = YearDigest.for_latest_year(_state())
	_screen.news_panel().close()
	_click_label(_screen.get_node("%EventPanel"))
	var lines: PackedStringArray = _screen.year_digest().lines_text()
	assert_string_contains(lines[1], "The Market:")
	assert_string_contains(lines[1], "Market P/E")
	assert_false(lines[1].contains("omentum"), "the momentum is on the next line: %s" % lines[1])
	assert_string_contains(lines[2], "Year 4:")
	assert_string_contains(lines[2], "Momentum %s" % Palette.format_percent_change(digest.next_sentiment))
	var rate: float = MarketReadouts.risk_free_percent(_state())
	var before: float = rate - float(MarketReadouts.bond_rate_change_tenths(_state())) / 10.0
	assert_string_contains(lines[2], "BERRY BONDS %s -> %s" % [
		Palette.format_percent_decimal(before), Palette.format_percent_decimal(rate),
	])
	assert_eq(digest.next_sentiment, _state().market.sentiment)


## D344: in the news panel the year in review's sections share one grid. The
## market line's P/E, the bond's rate on the line under it (D396) and the
## industries' second column all start at the same place.
func test_the_reviews_columns_line_up() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_screen.size = Vector2(640, 360)
	_screen.news_panel().close()
	_click_label(_screen.get_node("%EventPanel"))
	await wait_physics_frames(3)
	var review: YearDigestPanel = _screen.year_digest()
	# The outliers are sentences, off the grid (D372); the market line and
	# the industries keep it.
	var column: float = float(YearDigestPanel.COLUMN_CHARS * CellRow.CELL_WIDTH)
	var first: float = review.market_row().cell_left(0)
	var second: float = review.market_row().cell_left(3)
	var third: float = second + column
	assert_almost_eq(second - first, column, 0.5, "the market P/E")
	assert_almost_eq(review.next_row().cell_left(0), first, 0.5, "the next year's caption")
	assert_almost_eq(review.next_row().cell_left(2), second, 0.5, "the bond's rate")
	assert_almost_eq(
		review.next_row().cell_left(1), review.market_row().cell_left(1), 0.5, "the momentum, under the move",
	)
	var lefts: Array[float] = []
	for left: float in review.industry_lefts():
		if not lefts.has(left):
			lefts.append(left)
	lefts.sort()
	assert_eq(lefts.size(), 3, "three industry columns: %s" % [lefts])
	if lefts.size() == 3:
		assert_almost_eq(lefts[0], first, 0.5, "the first column")
		assert_almost_eq(lefts[1], second, 0.5, "the second column")
		assert_almost_eq(lefts[2], third, 0.5, "the third column")


## D345: an outlier's figure has a tooltip only when it is cut off, and then
## the whole of it (D187: a tooltip that repeats what shows says nothing).
func test_an_outliers_figure_has_a_tooltip_only_when_cut_off() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_screen.size = Vector2(640, 360)
	_screen.news_panel().close()
	_click_label(_screen.get_node("%EventPanel"))
	await wait_physics_frames(3)
	var review: YearDigestPanel = _screen.year_digest()
	var line: CellRow = review.outlier_company_line(0)
	var figure: int = review.figure_cell()
	assert_false(line.cell_text(figure).is_empty(), "set-up: the surprise has a figure")
	line.refresh_clip_tooltip(figure)
	assert_false(line.cell_overflows(figure), "set-up: it fits")
	assert_eq(line.cell_tooltip(figure), "", "a figure that fits has no tooltip")


func test_a_cut_off_cell_shows_it_whole_as_its_tooltip() -> void:
	var row: CellRow = preload("res://src/ui/widgets/cell_row.tscn").instantiate()
	add_child_autofree(row)
	row.configure([6, 0])
	row.custom_minimum_size.x = 6 * 20
	row.size.x = 6 * 20
	var long: String = "Contrarian, panic and value buying"
	row.set_texts(["Desk", long])
	row.set_cell_tooltip_when_clipped(1, long)
	await wait_physics_frames(2)
	row.refresh_clip_tooltip(1)
	assert_true(row.cell_overflows(1), "set-up: cut off")
	assert_eq(row.cell_tooltip(1), TermTips.fit(long))
	row.set_texts(["Desk", "Short"])
	row.set_cell_tooltip_when_clipped(1, "Short")
	await wait_physics_frames(2)
	row.refresh_clip_tooltip(1)
	assert_eq(row.cell_tooltip(1), "", "fits, so none")


## D345: a company named in the news panel's year in review is a link; a click
## closes the news and opens its page.
func test_a_company_in_the_review_opens_its_page() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_screen.news_panel().close()
	_click_label(_screen.get_node("%EventPanel"))
	assert_true(_screen.news_panel().is_open(), "set-up")
	var digest: YearDigest = YearDigest.for_latest_year(_state())
	var line: CellRow = _screen.year_digest().outlier_company_line(0)
	assert_true(line.is_cell_link(1), "the surprise's company is a link")
	assert_false(line.is_cell_link(_screen.year_digest().figure_cell()), "its figure is not")

	line.cell_pressed.emit(1)

	assert_false(_screen.news_panel().is_open(), "the news closed")
	assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
	assert_eq(_tabs().company_tab().shown_id(), digest.surprise_id)


func test_a_company_in_the_market_tabs_review_opens_its_page() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_screen.news_panel().close()
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var digest: YearDigest = YearDigest.for_latest_year(_state())
	var line: CellRow = _tabs().market_tab().review().outlier_company_line(0)
	assert_true(line.is_cell_link(1))

	line.cell_pressed.emit(1)

	assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
	assert_eq(_tabs().company_tab().shown_id(), digest.surprise_id)


## Puts known news in the latest year's record, hitting the first company, and
## a short squeeze on the second, so a test does not depend on what was drawn.
func _give_the_year_news() -> void:
	var result: EarningsYearResult = _state().latest_result() as EarningsYearResult
	var news: MarketNews = MarketNews.new()
	news.headline = "A headline."
	news.target_company = _state().market.companies[0].id
	news.amount = -5
	result.market_news = news
	result.squeeze_moves.clear()
	result.squeeze_drift_moves.clear()
	result.squeeze_drift_moves[_state().market.companies[1].id] = 7


## Moves the mouse to `at` in `control` and clicks there, through the viewport,
## so what is in the way gets the click as it would in play.
func _mouse_click(control: Control, at: Vector2) -> void:
	var place: Vector2 = control.get_global_transform_with_canvas() * at
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = place
	motion.global_position = place
	get_viewport().push_input(motion, true)
	for down: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = place
		click.global_position = place
		get_viewport().push_input(click, true)


## D444: on the Market tab the company in what the news did, and in a short
## squeeze's line, is a link to its page.
func test_the_market_tabs_news_opens_the_company_it_hit() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	_give_the_year_news()
	var tab: MarketTab = _tabs().market_tab()
	tab._refresh_events(_state())
	var effect: NewsEffectLine = tab.get_node("%EventEffect")
	var squeeze: NewsEffectLine = (tab.get_node("%SqueezeEffects") as ColoredLines).line_at(0)
	for pair: Array in [[effect, 0], [squeeze, 1]]:
		var line: NewsEffectLine = pair[0]
		var company: StringName = _state().market.companies[pair[1]].id
		assert_eq(line.linked_ids(), [company] as Array[StringName])
		_tabs().select_tab(MarketTabs.Tab.MARKET)
		line.click_link(company)
		assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
		assert_eq(_tabs().company_tab().shown_id(), company)


## D444: in the news panel a click on the name closes the news and opens the
## company; a click beside it closes the news and opens nothing, as a click
## anywhere on the panel does (D101).
func test_the_news_panels_company_opens_and_a_click_beside_it_closes() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	_screen.size = Vector2(640, 360)
	_give_the_year_news()
	var panel: NewsPanel = _screen.news_panel()
	var lines: Array[NewsEffectLine] = []
	for index: int in 2:
		var company: StringName = _state().market.companies[index].id
		for on_the_name: bool in [false, true]:
			_tabs().select_tab(MarketTabs.Tab.EXCHANGE)
			_click_label(_screen.get_node("%EventPanel"))
			await wait_process_frames(4)
			panel.scroll().scroll_vertical = 10000
			await wait_process_frames(2)
			lines = [panel.get_node("%Effect"), (panel.get_node("%SqueezeEffects") as ColoredLines).line_at(0)]
			var line: NewsEffectLine = lines[index]
			assert_true(panel.is_open(), "set-up")
			assert_eq(line.linked_ids(), [company] as Array[StringName])
			var at: Vector2 = Vector2(3.0, 6.0)
			if on_the_name:
				# The squeeze's name follows "Short squeeze holds: ".
				var before: int = line.words().find(_state().stalk_by_id(company).definition.display_name)
				at.x = (line.size.x - line.get_content_width()) / 2.0 + (before + 1) * CellRow.CELL_WIDTH
			_mouse_click(line, at)
			assert_false(panel.is_open(), "the news closed")
			if on_the_name:
				assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
				assert_eq(_tabs().company_tab().shown_id(), company)
			else:
				assert_eq(_tabs().current_tab(), MarketTabs.Tab.EXCHANGE, "nothing opened")


## D444: a company that has failed still opens, on its failed page (D405).
func test_a_failed_company_in_the_news_opens_its_page() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	_give_the_year_news()
	var company: StringName = _state().market.companies[0].id
	_state().stalk_by_id(company).is_bankrupt = true
	var tab: MarketTab = _tabs().market_tab()
	tab._refresh_events(_state())
	(tab.get_node("%EventEffect") as NewsEffectLine).click_link(company)
	assert_eq(_tabs().company_tab().shown_id(), company)


## D444: the base game has no company pages, so its news panel has no links.
func test_the_base_games_news_has_no_link() -> void:
	_start(GameMode.Value.BASE, 1)
	_screen._on_more_requested()
	var line: NewsEffectLine = _screen.news_panel().get_node("%Effect")
	assert_true(line.visible, "set-up")
	assert_eq(line.linked_ids(), [] as Array[StringName])


## D344: a headline and the text under it have a dark rule between them; news
## with only one of them has none.
func test_a_dark_rule_parts_a_headline_from_its_text() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	var panel: NewsPanel = _screen.news_panel()
	panel.show_news("The headline.", "", "The text under it.")
	assert_true(panel.has_headline_rule())
	assert_eq(panel.description_text(), "The headline.\nThe text under it.")
	panel.show_news("Only a headline.", "")
	assert_false(panel.has_headline_rule(), "a headline alone")
	panel.show_news("", "", "Text with no headline.")
	assert_false(panel.has_headline_rule(), "a quiet year")


func test_the_mood_line_carries_the_index_move() -> void:
	_start(GameMode.Value.STALKLEHEADS, 2)
	var latest: EarningsYearResult = _state().latest_result()
	assert_eq(
		_screen.get_node("%MoodLabel").text,
		"%s %s" % [MarketMood.label(latest.mood), Palette.format_percent_change(latest.index_move_percent)],
	)


# --------------------------------------------------------- what a client sees

## Everything a client shows is derived from what the wire sends (design §9.1):
## tabs built on a welcomed replica say exactly what the host's say.
func test_a_clients_tabs_say_what_the_hosts_do() -> void:
	var played: WireMatch = WireMatch.start(90210, 3, 30)
	played.play(9)
	var library: ContentLibrary = ContentLibrary.load_from()
	var replica: GameState = GameState.new(GameSettings.new())
	assert_eq(StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), library), "")
	assert_eq(StateSync.apply_history(replica, StateSync.encode_history(played.state), library), "")

	var host_lines: PackedStringArray = _everything_shown(played.state)
	var client_lines: PackedStringArray = _everything_shown(replica)
	assert_eq(WireMatch.first_difference(host_lines, client_lines), "")
	assert_gt(host_lines.size(), 40)


func _everything_shown(state: GameState) -> PackedStringArray:
	var tabs: MarketTabs = TabsScene.instantiate()
	add_child_autofree(tabs)
	tabs.build(state)
	var player: PlayerState = state.players[0]
	tabs.refresh(state, player, true, state.latest_result().rankings, player.id, &"")
	var lines: PackedStringArray = []
	for stalk: StalkState in state.stalks:
		lines.append(tabs.exchange().row_for(stalk.id).line_text())
	for industry: IndustryState in state.market.industries:
		lines.append(tabs.exchange().group_row_for(industry.id).line_text())
	lines.append_array(tabs.side_panel().desk_lines())
	lines.append_array(tabs.side_panel().short_interest_lines())
	lines.append_array(tabs.side_panel().chatter_lines())
	lines.append(tabs.market_tab().headline_text())
	lines.append_array(tabs.market_tab().whisper_texts())
	tabs.select_tab(MarketTabs.Tab.MARKET)
	lines.append(tabs.market_tab().index_chart().summary())
	for line: MarketTab.Line in MarketTab.Line.values():
		lines.append(tabs.market_tab().stat_line(line))
	tabs.select_tab(MarketTabs.Tab.INDUSTRIES)
	for industry: IndustryState in state.market.industries:
		lines.append(tabs.industries_tab().line_for(industry.id))
	for company: CompanyState in state.market.companies:
		tabs.show_company(company.id)
		var tab: CompanyTab = tabs.company_tab()
		lines.append(tab.identity_text())
		for line: CompanyTab.Line in CompanyTab.Line.values():
			lines.append(tab.earnings_line(line))
		lines.append_array(tab.ledger().lines_text())
		lines.append_array(tab.activity_lines())
		lines.append_array(tab.chatter_lines())
		lines.append_array(tab.news_lines())
	var digest: YearDigest = YearDigest.for_latest_year(state)
	lines.append("%s %s %s %s %s" % [
		digest.surprise_id, digest.disappointment_id, digest.dividend_cut_id,
		digest.desk_pick_id, digest.desk_pick_shares,
	])
	return lines


# ------------------------------------------------------------------- layout

## Every tab fits the 640 x 360 picture (design §7.1, §12.1): measured, not
## read. The screen is laid out at the game's size and nothing may ask for
## more width than it has.
func test_every_tab_fits_the_picture() -> void:
	_start(GameMode.Value.STALKLEHEADS, 6)
	_screen.size = Vector2(640, 360)
	for tab: MarketTabs.Tab in MarketTabs.CAPTIONS:
		_tabs().select_tab(tab)
		await wait_physics_frames(2)
		var needed: Vector2 = _screen.get_combined_minimum_size()
		assert_true(needed.x <= 640.0, "%s needs %d px across" % [MarketTabs.CAPTIONS[tab], needed.x])
		assert_true(needed.y <= 360.0, "%s needs %d px down" % [MarketTabs.CAPTIONS[tab], needed.y])
		# And with the side panel open over it (D184).
		if tab != MarketTabs.Tab.EXCHANGE:
			_tabs().side_button(SidePanel.Page.HOLDINGS).pressed.emit()
			await wait_physics_frames(2)
			needed = _screen.get_combined_minimum_size()
			assert_true(needed.x <= 640.0, "%s with the panel needs %d px across" % [MarketTabs.CAPTIONS[tab], needed.x])


## The board's columns are the design's widths (§7.2), so a header and a row
## line up: every column of the header starts where the row's does.
func test_the_header_lines_up_with_the_rows() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	_screen.size = Vector2(640, 360)
	await wait_physics_frames(2)
	var header: CompanyRow = _exchange().get_node("%HeaderSlot").get_child(0)
	var row: CompanyRow = _exchange().row_for(_first_living_company().id)
	for name: String in ["Price", "Change", "Eps", "Pe", "Dividend", "Held"]:
		var top: Control = header.get_node("%" + name)
		var below: Control = row.get_node("%" + name)
		assert_eq(top.global_position.x, below.global_position.x, "%s column" % name)
		assert_eq(top.size.x, below.size.x, "%s width" % name)


## A bankrupt row's word is wider than a price: the change column gives up its
## width, so "BANKRUPT" is whole and every later column stays put.
func test_a_bankrupt_row_shows_the_whole_word_and_keeps_its_columns() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var company: CompanyState = _first_living_company()
	_state().stalk_by_id(company.id).is_bankrupt = true
	_screen.refresh()
	_screen.size = Vector2(640, 360)
	await wait_physics_frames(2)
	var row: CompanyRow = _exchange().row_for(company.id)
	var price: Label = row.get_node("%Price")
	var font: Font = price.get_theme_font("font")
	var font_size: int = price.get_theme_font_size("font_size")
	var needed: float = font.get_string_size("BANKRUPT", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	assert_eq(price.text, "BANKRUPT")
	assert_true(price.size.x >= needed, "BANKRUPT needs %d px, has %d" % [needed, price.size.x])
	var header: CompanyRow = _exchange().get_node("%HeaderSlot").get_child(0)
	for name: String in ["Eps", "Pe", "Dividend", "Held"]:
		assert_eq(
			header.get_node("%" + name).global_position.x,
			row.get_node("%" + name).global_position.x,
			"%s column" % name,
		)


## F5: no tooltip on the tabs is wider than TermTips.MAX_CHARS, so it stays by
## the pointer. A scrolling name's tooltip is the name itself and is exempt.
func test_every_tooltip_on_the_tabs_is_wrapped() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	var tabs: MarketTabs = _tabs()
	var checked: int = 0
	for tab: MarketTabs.Tab in MarketTabs.CAPTIONS:
		tabs.select_tab(tab)
		for node: Node in tabs.find_children("*", "Control", true, false):
			var control: Control = node as Control
			if control is MarqueeLabel or control.tooltip_text.is_empty() or not control.is_visible_in_tree():
				continue
			for line: String in control.tooltip_text.split("\n"):
				assert_true(
					line.length() <= TermTips.MAX_CHARS or not line.contains(" "),
					"%s: %s" % [control.name, line],
				)
			checked += 1
	assert_gt(checked, 20)


func test_fit_wraps_at_the_limit_and_keeps_line_breaks() -> void:
	var text: String = "one two three four five six seven eight nine ten eleven\nshort"
	var lines: PackedStringArray = TermTips.fit(text).split("\n")
	assert_eq(lines[lines.size() - 1], "short")
	for line: String in lines:
		assert_true(line.length() <= TermTips.MAX_CHARS, line)
	assert_eq(TermTips.fit(text).replace("\n", " "), text.replace("\n", " "))


## G4: marking the sorted column moves no heading - a right-aligned caption
## keeps its mark's space - and each heading is drawn as a cell.
func test_sorting_moves_no_heading() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var header: CompanyRow = _exchange().get_node("%HeaderSlot").get_child(0)
	var pe: Label = header.get_node("%Pe")
	assert_eq(pe.theme_type_variation, &"HeaderCell")
	var before: int = pe.text.length()
	_click_label(pe)
	assert_eq(pe.text.length(), before, "same length, so nothing shifts")
	assert_eq(pe.theme_type_variation, &"HeaderCellLit")
	pe.mouse_entered.emit()
	assert_eq(pe.theme_type_variation, &"HeaderCellHover", "lit under the mouse")
	pe.mouse_exited.emit()
	assert_eq(pe.theme_type_variation, &"HeaderCellLit")
	assert_string_contains(header.get_node("%Name").tooltip_text, "Click to sort")


## G4: an industry's header does not repeat its name as a tooltip.
func test_an_industry_header_has_no_name_tooltip() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	for child: Node in _exchange().find_children("*", "CompanyRow", true, false):
		var row: CompanyRow = child as CompanyRow
		if row.get_node("%Ticker").visible:
			continue
		assert_eq((row.get_node("%Name") as Control).tooltip_text, "")


## G2: the Company tab's title line stays put while the rest scrolls.
func test_the_company_title_line_is_pinned() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var tab: CompanyTab = _tabs().company_tab()
	var scroll: ScrollContainer = tab.get_node("Scroll")
	assert_false(scroll.is_ancestor_of(tab.pick_button()), "outside the scrolling part")
	assert_true(scroll.is_ancestor_of(tab.get_node("%Activity")))


## G2: the company list sorts by a heading, again reversed, ties in match order.
func test_the_company_list_sorts_by_its_headings() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	var tabs: MarketTabs = _tabs()
	tabs.select_tab(MarketTabs.Tab.COMPANY)
	tabs.company_tab().pick_button().pressed.emit()
	var picker: CompanyPicker = tabs.company_picker()
	var tickers: Array[String] = []
	for stalk: StalkState in _state().stalks:
		tickers.append(String(stalk.definition.ticker))
	tickers.sort()
	picker.press_heading(0)
	assert_eq(picker.header_text(), "SYM NAME (* OWNED) NPC")
	assert_eq(picker.header().sort_mark(0), SortMark.Direction.UP)
	var shown: Array[String] = []
	for id: StringName in picker.shown_order():
		shown.append(String(_state().stalk_by_id(id).definition.ticker))
	assert_eq(shown, tickers)
	picker.press_heading(2)
	picker.press_heading(2)
	assert_eq(picker.header().sort_mark(2), SortMark.Direction.DOWN)
	assert_eq(picker.header().sort_mark(0), SortMark.Direction.NONE)
	var counts: Array[int] = []
	for id: StringName in picker.shown_order():
		counts.append(MarketReadouts.npc_holder_count(_state(), id))
	for index: int in counts.size() - 1:
		assert_true(counts[index] >= counts[index + 1], "most held first")


## G1: captions and phrases in the year in review start with a capital.
func test_the_year_in_review_is_capitalised() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	var lines: PackedStringArray = _screen.year_digest().lines_text()
	assert_string_contains(lines[1], "The Market:")
	assert_string_contains(lines[1], "Market P/E")
	for line: String in lines:
		assert_false(line.begins_with("biggest") or line.begins_with("dividend cut") or line.begins_with("the desk"), line)


## H2: the longest description is shown whole; the tab is the only place it is.
func test_the_company_description_is_never_cut() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var longest: StalkState = _state().stalks[0]
	for stalk: StalkState in _state().stalks:
		if stalk.definition.description.length() > longest.definition.description.length():
			longest = stalk
	_tabs().show_company(longest.id)
	await wait_process_frames(2)
	var description: Label = _tabs().company_tab().get_node("%Description")
	assert_eq(description.text, longest.definition.description)
	assert_eq(description.text_overrun_behavior, TextServer.OVERRUN_NO_TRIMMING)
	assert_true(description.max_lines_visible < 0, "no line limit")
	assert_gt(description.get_line_count(), 2, "long enough to have been cut before")
	assert_eq(description.get_visible_line_count(), description.get_line_count())


## H3: a heading's caption keeps clear of the lines either side of it, and
## the widest heading still fits its column.
func test_headings_keep_clear_of_their_lines() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var header: CompanyRow = _exchange().get_node("%HeaderSlot").get_child(0)
	for node: String in ["Ticker", "Name", "Price", "Change", "Eps", "Pe", "Dividend", "Held"]:
		var label: Label = header.get_node("%" + node)
		var box: StyleBox = label.get_theme_stylebox("normal")
		assert_gte(box.get_margin(SIDE_LEFT), 1.0, node)
		assert_gte(box.get_margin(SIDE_RIGHT), 1.0, node)
	var price: Label = header.get_node("%Price")
	_click_label(price)
	assert_eq(price.size.x, price.custom_minimum_size.x, "PRICE and its mark fit without widening")


## The industry chart's bars are green above zero and red below; the scale,
## the axis and the captions are not coloured.
func test_a_signed_chart_colours_its_bars_by_sign() -> void:
	var plain: String = TextChart.signed_bars([10.0, -10.0], PackedStringArray(["Y1", "Y2"]), 6, 1)
	var lines: PackedStringArray = ChartWidget.coloured_signed(plain, 1).split("\n")
	var gain: String = "[color=#%s]" % Palette.BULL.to_html(false)
	var loss: String = "[color=#%s]" % Palette.BEAR.to_html(false)
	assert_string_contains(lines[0], gain + "██[/color]")
	assert_false(lines[0].contains(loss))
	assert_false(lines[1].contains("[color"), "the axis is not coloured")
	assert_string_contains(lines[2], loss + "██[/color]")
	assert_false(lines[2].contains(gain))
	assert_false(lines[3].contains("[color"), "the captions are not coloured")


## D218: the industry's moves are a text chart again, every year played while
## they fit, each captioned, each bar the same width whatever the year.
func test_the_industry_chart_draws_every_year_that_fits() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	await wait_process_frames(2)
	var chart: ChartWidget = _tabs().industries_tab().industry_chart()
	assert_eq(chart.captions_shown(), PackedStringArray(["1", "2", "3", "4"]))
	assert_eq(chart.years_shown(), 4)
	var lines: PackedStringArray = chart.chart_text().split("\n")
	assert_eq(lines.size(), IndustriesTab.CHART_HALF_HEIGHT * 2 + 2, "three rows each side, the axis, the captions")
	var axis: String = lines[IndustriesTab.CHART_HALF_HEIGHT]
	assert_eq(axis, "    0+" + "-".repeat(4 * 3 - 1), "four bars of two cells and their gaps")


## A bar is as wide in year 1 as in year 30: the chart grows to the right.
func test_the_industry_chart_bars_keep_their_width() -> void:
	var chart: ChartWidget = preload("res://src/ui/widgets/chart_widget.tscn").instantiate()
	add_child_autofree(chart)
	chart.size = Vector2(600, 72)
	chart.show_signed_bars_to_fit("T", [5.0] as Array[float], PackedStringArray(["1"]), PackedStringArray(["a"]), 2)
	var one: String = chart.chart_text().split("\n")[0]
	chart.show_signed_bars_to_fit("T", [5.0, 5.0] as Array[float], PackedStringArray(["1", "2"]), PackedStringArray(["a", "b"]), 2)
	var two: String = chart.chart_text().split("\n")[0]
	assert_eq(one, "    5|██")
	assert_eq(two, "    5|██ ██")


## Once the bars reach the right edge, the oldest year goes; a resize redraws.
func test_a_full_industry_chart_drops_the_oldest_years() -> void:
	var chart: ChartWidget = preload("res://src/ui/widgets/chart_widget.tscn").instantiate()
	add_child_autofree(chart)
	var values: Array[float] = []
	var captions: PackedStringArray = []
	for year: int in range(1, 41):
		values.append(float(year % 7) - 3.0)
		captions.append(str(year))
	# The scale and axis, then ten bars of two cells with a cell between.
	chart.size = Vector2((TextChart.LABEL_WIDTH + 1 + 29) * CellRow.CELL_WIDTH, 72)
	chart.show_signed_bars_to_fit("T", values, captions, captions, 2)
	assert_eq(chart.years_shown(), 10)
	assert_eq(chart.captions_shown()[9], "40", "the latest year is kept")
	chart.size = Vector2((TextChart.LABEL_WIDTH + 1 + 14) * CellRow.CELL_WIDTH, 72)
	assert_eq(chart.years_shown(), 5, "narrower, fewer years")
	assert_eq(chart.captions_shown()[0], "36")


## Hovering a bar names its year.
func test_the_industry_chart_tooltip_names_the_year_under_the_mouse() -> void:
	var chart: ChartWidget = preload("res://src/ui/widgets/chart_widget.tscn").instantiate()
	add_child_autofree(chart)
	chart.size = Vector2(600, 72)
	chart.show_signed_bars_to_fit("T", [1.0, -2.0] as Array[float], PackedStringArray(["1", "2"]),
		PackedStringArray(["Year 1", "Year 2"]), 2)
	var x: float = (TextChart.LABEL_WIDTH + 1 + 3) * CellRow.CELL_WIDTH + 2
	assert_string_contains(chart._get_tooltip(Vector2(x, 30)), "Year 2")
	assert_eq(chart._get_tooltip(Vector2(2, 30)), "", "the scale has none")


## D188: the earnings area opens on the table; each button swaps in its chart,
## the same size, over every year played.
func test_the_company_tab_charts_each_view() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	var company: CompanyState = _first_living_company()
	_tabs().show_company(company.id)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	var chart: DrawnChart = tab.company_chart()
	assert_eq(tab.shown_view(), CompanyTab.View.TABLE)
	assert_false(chart.visible)
	var kinds: Dictionary[CompanyTab.View, DrawnChart.Kind] = {
		CompanyTab.View.PRICE: DrawnChart.Kind.CANDLES,
		CompanyTab.View.SALES: DrawnChart.Kind.BARS,
		CompanyTab.View.MARGIN: DrawnChart.Kind.LINES,
		CompanyTab.View.PER_SHARE: DrawnChart.Kind.BARS,
		CompanyTab.View.PE: DrawnChart.Kind.LINES,
	}
	for view: CompanyTab.View in kinds:
		tab.select_view(view)
		assert_true(chart.visible, str(view))
		assert_false(tab.get_node("%Earnings").visible, "the table makes way")
		assert_eq(chart.kind(), kinds[view], str(view))
		assert_eq(chart.custom_minimum_size.x, float(CompanyTab.CHART_WIDTH))
		for each: CompanyTab.View in CompanyTab.View.values():
			var button: Button = tab.get_node("%Views").get_child(each)
			assert_eq(button.button_pressed, each == view, "one button lit")
	tab.select_view(CompanyTab.View.PRICE)
	assert_eq(chart.captions().size(), _state().year, "a candle a year, from year 1")
	tab.select_view(CompanyTab.View.SALES)
	assert_eq(chart.captions().size(), _state().year + 1, "from year 0")
	tab.select_view(CompanyTab.View.TABLE)
	assert_false(chart.visible)
	assert_true(tab.get_node("%Earnings").visible)


## D188: a candle opens where the year before closed, both restated on today's
## shares, so a split is not drawn as a crash.
func test_price_candles_join_up_and_are_split_adjusted() -> void:
	_start(GameMode.Value.STALKLEHEADS, 6)
	var company: CompanyState = _first_living_company()
	_tabs().show_company(company.id)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	tab.select_view(CompanyTab.View.PRICE)
	var opens: PackedFloat32Array = tab.company_chart().series()[0]
	var closes: PackedFloat32Array = tab.company_chart().series()[1]
	for index: int in range(1, opens.size()):
		assert_almost_eq(opens[index], closes[index - 1], 0.001, "year %d opens at last close" % (index + 1))
	var records: Array[CompanyState] = MarketReadouts.company_history(_state(), company.id, _state().year + 1)
	var last: CompanyState = records[records.size() - 1]
	assert_almost_eq(closes[closes.size() - 1], float(last.price), 0.001, "today's price is not restated")


## D406: the index fund's page. Its grid holds its price, move and dividend
## by year; its only chart is PRICE; beside it THE PRICE.
func test_the_funds_page_shows_its_price_by_year() -> void:
	_start(GameMode.Value.STALKLEHEADS, 7)
	_tabs().show_company(EarningsMarket.INDEX_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	var shown: PackedStringArray = []
	for button: Node in tab.get_node("%Views").get_children():
		if (button as Button).visible:
			shown.append((button as Button).text)
	assert_eq(shown, PackedStringArray(["TABLE", "PRICE"]))

	var levels: Array[float] = MarketReadouts.fund_levels(_state())
	var rows: Array[CellRow] = tab.earnings_rows()
	assert_eq(rows[0].cell_text(0), "MY MUTUALS")
	for index: int in range(1, rows.size()):
		assert_false(rows[index].visible, "a company's line %d" % index)
	var fund_rows: Array[CellRow] = tab.fund_rows()
	assert_eq(fund_rows[0].cell_text(0), "Price")
	assert_eq(fund_rows[1].cell_text(0), "Change")
	assert_eq(fund_rows[2].cell_text(0), "Dividend")
	for column: int in CompanyTab.YEARS_SHOWN:
		var year: int = 3 + column
		var result: EarningsYearResult = MarketReadouts.result_for_year(_state(), year)
		assert_eq(rows[0].cell_text(column + 1), "Year %d" % year)
		assert_eq(fund_rows[0].cell_text(column + 1), str(int(levels[year])))
		assert_eq(fund_rows[1].cell_text(column + 1), Palette.format_percent_change(result.index_move_percent))
		assert_eq(fund_rows[2].cell_text(column + 1),
			Palette.format_dividend(MarketReadouts.dividend_in(_state(), EarningsMarket.INDEX_ID, year)))

	var ledger: LedgerWidget = tab.ledger()
	var latest: EarningsYearResult = _state().latest_result() as EarningsYearResult
	assert_eq(ledger.title_text(), "THE PRICE")
	assert_eq(ledger.note_text(), "It moves with the total value of every company on the exchange.")
	assert_false(ledger.total_row().visible)
	var lines: Array[CellRow] = ledger.line_rows()
	assert_eq(lines[0].line_text().strip_edges(), "Last year %d" % int(levels[6]))
	assert_eq(lines[1].line_text().strip_edges(), "This year %d" % int(levels[7]))
	assert_eq(lines[2].line_text().strip_edges(), "Change %s" % Palette.format_percent_change(latest.index_move_percent))

	tab.select_view(CompanyTab.View.PRICE)
	assert_true(tab.company_chart().visible)
	assert_eq(tab.company_chart().kind(), DrawnChart.Kind.LINES)
	var prices: PackedFloat32Array = tab.company_chart().series()[0]
	assert_eq(prices.size(), 8, "years 0 to 7")
	for year: int in 8:
		assert_eq(prices[year], float(int(levels[year])), "year %d" % year)

	_tabs().show_company(_first_living_company().id)
	assert_eq(ledger.title_text(), "WHY THE PRICE MOVED")
	assert_eq(tab.earnings_rows()[0].cell_text(0), "EARNINGS")
	assert_eq(tab.company_chart().kind(), DrawnChart.Kind.CANDLES, "a company's PRICE chart is still candles")
	assert_false(tab.fund_rows()[0].visible)
	assert_false((tab.get_node("%FundSection") as Control).visible)


## D406: before any year is played the fund has a price and nothing else.
func test_the_funds_page_before_the_first_year() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_tabs().show_company(EarningsMarket.INDEX_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	var price: int = _state().stalk_by_id(EarningsMarket.INDEX_ID).price
	assert_eq(tab.fund_rows()[0].cell_text(1), str(price))
	assert_eq(tab.fund_rows()[1].cell_text(1), "")
	assert_eq(tab.fund_rows()[2].cell_text(1), "")
	assert_false(tab.fund_rows()[0].cell_shown(2))
	var lines: Array[CellRow] = tab.ledger().line_rows()
	assert_eq(lines[0].line_text().strip_edges(), "Last year")
	assert_eq(lines[1].line_text().strip_edges(), "This year %d" % price)
	assert_eq(lines[2].line_text().strip_edges(), "Change")


## D406: COMPANIES IN THE FUND lists every living company by ticker with its
## share and price, the largest share first; only on the fund's page.
func test_the_funds_page_lists_the_companies_in_it() -> void:
	_start(GameMode.Value.STALKLEHEADS, 7)
	_tabs().show_company(EarningsMarket.INDEX_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	assert_true((tab.get_node("%FundSection") as Control).visible)
	var holdings: Array[Array] = MarketReadouts.fund_holdings(_state())
	var rows: Array[CellRow] = tab.fund_company_rows()
	assert_eq(rows.size(), holdings.size() + 1, "a heading and a line a company")
	assert_eq(rows[0].cell_text(0).strip_edges(), "SYM")
	assert_eq(rows[0].cell_text(1).strip_edges(), "SHARE")
	assert_eq(rows[0].cell_text(2).strip_edges(), "PRICE")
	for index: int in holdings.size():
		var row_state: StalkState = _state().stalk_by_id(holdings[index][0])
		var row: CellRow = rows[index + 1]
		assert_eq(row.cell_text(0), String(row_state.definition.ticker))
		assert_eq(row.cell_text(1), Palette.format_percent_decimal(holdings[index][1]))
		assert_eq(row.cell_text(2), str(row_state.price))
		assert_false(row_state.is_bankrupt)
		for cell: int in 3:
			assert_false(row.cell_overflows(cell), "clipped: '%s'" % row.cell_text(cell))

	_tabs().show_company(EarningsMarket.BOND_ID)
	assert_false((tab.get_node("%FundSection") as Control).visible)
	assert_eq(tab.fund_company_rows().size(), 0)


## D407: NPC ACTIVITY names the traders whose pick was the fund or the bond,
## as it does a company's. The Indexers buy the fund every year; the Panic
## traders buy the bond in a bear year and leave it in a bull one.
func test_npc_activity_is_shown_for_the_fund_and_the_bond() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	for id: StringName in [EarningsMarket.INDEX_ID, EarningsMarket.BOND_ID]:
		_tabs().show_company(id)
		assert_eq(tab.activity_lines(), PackedStringArray(["None"]), "%s before the first year" % id)

	var bond_years_with_traders: int = 0
	var bond_years_without: int = 0
	for year: int in 8:
		_session.set_ready(&"p0", true)
		for id: StringName in [EarningsMarket.INDEX_ID, EarningsMarket.BOND_ID]:
			_tabs().show_company(id)
			var entries: Array[Array] = MarketReadouts.desk_activity(_state(), id)
			var lines: PackedStringArray = tab.activity_lines()
			if entries.is_empty():
				assert_eq(lines, PackedStringArray(["None"]), "%s in year %d" % [id, year + 1])
			else:
				assert_eq(lines.size(), entries.size() + 1, "a heading and a line a trader")
				assert_string_contains(lines[0], "TRADER")
				for entry: Array in entries:
					var trader: NpcTraderState = _state().market.desk.trader_by_id(entry[0])
					assert_string_contains("\n".join(lines), SidePanel.trader_caption(trader.definition))
			if id == EarningsMarket.INDEX_ID:
				assert_gt(entries.size(), 0, "the Indexers bought the fund in year %d" % (year + 1))
			elif entries.is_empty():
				bond_years_without += 1
			else:
				bond_years_with_traders += 1
			assert_eq(tab.get_node("%ShortLine").text, "", "short interest is a company's only")
	assert_gt(bond_years_with_traders, 0, "set-up: a bear year, the Panic traders in the bond")
	assert_gt(bond_years_without, 0, "set-up: a bull year, nobody in the bond")


## D408: COMPANIES IN THE FUND sorts by a clicked heading, and opens with the
## largest share first and SHARE marked.
func test_the_funds_company_list_sorts_by_a_clicked_heading() -> void:
	_start(GameMode.Value.STALKLEHEADS, 7)
	_tabs().show_company(EarningsMarket.INDEX_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	var holdings: Array[Array] = MarketReadouts.fund_holdings(_state())
	var by_share: PackedStringArray = []
	var tickers: Array[String] = []
	var prices: Array[int] = []
	for holding: Array in holdings:
		var row_state: StalkState = _state().stalk_by_id(holding[0])
		by_share.append(String(row_state.definition.ticker))
		tickers.append(String(row_state.definition.ticker))
		prices.append(row_state.price)
	assert_eq(_fund_list_column(tab, 0), by_share, "as it opens: the largest share first")

	tab.fund_company_rows()[0].cell_pressed.emit(CompanyTab.FUND_LIST_SYM)
	tickers.sort()
	assert_eq(_fund_list_column(tab, 0), PackedStringArray(tickers), "SYM: A to Z")
	tab.fund_company_rows()[0].cell_pressed.emit(CompanyTab.FUND_LIST_SYM)
	tickers.reverse()
	assert_eq(_fund_list_column(tab, 0), PackedStringArray(tickers), "SYM again: Z to A")

	tab.fund_company_rows()[0].cell_pressed.emit(CompanyTab.FUND_LIST_PRICE)
	prices.sort()
	prices.reverse()
	var shown: PackedStringArray = _fund_list_column(tab, 2)
	for index: int in prices.size():
		assert_eq(shown[index], str(prices[index]), "PRICE: largest first, line %d" % index)

	tab.fund_company_rows()[0].cell_pressed.emit(CompanyTab.FUND_LIST_SHARE)
	assert_eq(_fund_list_column(tab, 0), by_share, "SHARE: largest first again")
	tab.fund_company_rows()[0].cell_pressed.emit(CompanyTab.FUND_LIST_SHARE)
	# Two companies of one share keep their order, so the figures are checked
	# and not the list turned over.
	var share_of: Dictionary[String, float] = {}
	for holding: Array in holdings:
		share_of[String(_state().stalk_by_id(holding[0]).definition.ticker)] = holding[1]
	var smallest_first: PackedStringArray = _fund_list_column(tab, 0)
	assert_eq(smallest_first.size(), holdings.size())
	for index: int in range(1, smallest_first.size()):
		assert_true(share_of[smallest_first[index - 1]] <= share_of[smallest_first[index]], "SHARE again: smallest first, line %d" % index)


## One column of COMPANIES IN THE FUND as shown, heading left out.
func _fund_list_column(tab: CompanyTab, column: int) -> PackedStringArray:
	var texts: PackedStringArray = []
	var rows: Array[CellRow] = tab.fund_company_rows()
	for index: int in range(1, rows.size()):
		texts.append(rows[index].cell_text(column))
	return texts


## D409: in a year the fund's price splits, THE PRICE shows the price before
## the split, and the PRICE chart is adjusted so the split is not a fall.
func test_the_funds_page_in_a_year_its_price_splits() -> void:
	var split_year: int = 0
	for seed_value: int in range(700, 760):
		_start(GameMode.Value.STALKLEHEADS, 0, seed_value)
		for year: int in range(1, 13):
			_session.set_ready(&"p0", true)
			if MarketReadouts.fund_split_in(_state(), year):
				split_year = year
				break
		if split_year > 0:
			break
	assert_gt(split_year, 0, "set-up: a match in which the fund splits")
	if split_year == 0:
		return
	_tabs().show_company(EarningsMarket.INDEX_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	var levels: Array[int] = MarketReadouts.fund_prices(_state())
	var latest: EarningsYearResult = _state().latest_result() as EarningsYearResult
	var board_price: int = _state().stalk_by_id(EarningsMarket.INDEX_ID).price
	var before_split: int = MarketReadouts.fund_price_before_split(_state(), split_year)
	assert_gt(before_split, board_price)
	assert_eq(levels[split_year], board_price, "the readout is the board's price, rounding included")

	var lines: Array[CellRow] = tab.ledger().line_rows()
	assert_eq(lines[0].line_text().strip_edges(), "Last year %d" % levels[split_year - 1])
	assert_eq(lines[1].line_text().strip_edges(), "This year %d" % before_split)
	assert_eq(lines[2].line_text().strip_edges(), "Change %s" % Palette.format_percent_change(latest.index_move_percent))
	var column: int = mini(split_year, CompanyTab.YEARS_SHOWN - 1) + 1
	assert_eq(tab.fund_rows()[0].cell_text(column), str(board_price), "the table keeps the board's price")
	assert_string_contains(tab.split_line(), "^split")

	tab.select_view(CompanyTab.View.PRICE)
	var prices: PackedFloat32Array = tab.company_chart().series()[0]
	assert_eq(prices.size(), split_year + 1)
	assert_eq(prices[split_year], float(board_price))
	assert_almost_eq(prices[split_year - 1], float(levels[split_year - 1]) / 2.0, 0.001, "the year before reads half")
	assert_gt(prices[split_year], prices[split_year - 1], "the split year is drawn as the rise it was")

	_session.set_ready(&"p0", true)
	lines = tab.ledger().line_rows()
	assert_eq(lines[0].line_text().strip_edges(), "Last year %d" % board_price, "a year on, last year is the board's price")


## (D410) The market index never splits. In and after the year the fund's
## price splits, the Market tab's Index level and INDEX, BY YEAR go on from
## the level before the split, while the fund's own price is halved.
func test_the_market_tabs_index_does_not_split_with_the_fund() -> void:
	var split_year: int = _play_to_a_fund_split()
	assert_gt(split_year, 0, "set-up: a match in which the fund splits")
	if split_year < 0:
		return
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	await wait_process_frames(2)
	var fund: StalkState = _state().stalk_by_id(EarningsMarket.INDEX_ID)
	var before_split: int = MarketReadouts.fund_price_before_split(_state(), split_year)
	var index: Array[float] = MarketReadouts.market_index_levels(_state())
	assert_gt(before_split, PriceIdentity.SPLIT_ABOVE)
	assert_eq(int(index[split_year]), before_split, "the index is the level before the split")
	assert_gt(int(index[split_year]), fund.price, "and the fund's price is below it")
	var row: CellRow = _tabs().market_tab().stat_row(MarketTab.Line.INDEX)
	assert_eq(row.cell_text(1), str(before_split))
	assert_eq(row.cell_text(2), Palette.format_change(before_split - int(index[split_year - 1])))
	var chart: DrawnChart = _tabs().market_tab().index_chart()
	assert_almost_eq(chart.series()[0][split_year], index[split_year], 0.01)
	assert_gt(chart.series()[0][split_year], chart.series()[0][split_year - 1], "a rise, not a fall")

	# A year on, the index goes on from there.
	_session.set_ready(&"p0", true)
	await wait_process_frames(2)
	index = MarketReadouts.market_index_levels(_state())
	var fund_levels: Array[float] = MarketReadouts.fund_levels(_state())
	assert_almost_eq(index[split_year + 1], fund_levels[split_year + 1] * 2.0, 0.01)
	assert_eq(row.cell_text(1), str(int(index[split_year + 1])))
	assert_eq(row.cell_text(2), Palette.format_change(int(index[split_year + 1]) - int(index[split_year])))


## Starts matches until one splits the fund's price, and returns the year it
## split; -1 when none of the searched seeds does.
func _play_to_a_fund_split() -> int:
	for seed_value: int in range(700, 760):
		_start(GameMode.Value.STALKLEHEADS, 0, seed_value)
		for year: int in range(1, 13):
			_session.set_ready(&"p0", true)
			if MarketReadouts.fund_split_in(_state(), year):
				return year
	return -1


## Plays the match on until a company fails, and returns it; null if none
## does in 20 years.
func _play_until_a_company_fails() -> CompanyState:
	for _year: int in 20:
		for company: CompanyState in _state().market.companies:
			if _state().stalk_by_id(company.id).is_bankrupt:
				return company
		_session.set_ready(&"p0", true)
	return null


## D405: a failed company's page says so in the red heading, has no trade box,
## and stops at the year it failed: the same table and ledger a year later.
func test_a_failed_companys_page_stops_at_the_year_it_failed() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var living: CompanyState = _first_living_company()
	_tabs().show_company(living.id)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	assert_eq(tab.name_text(), _state().stalk_by_id(living.id).definition.display_name)
	assert_eq(tab.name_style(), &"SubHeading")
	assert_true(tab.trade_box().visible)
	var line_height: float = (tab.get_node("%HeldLabel") as Control).get_parent_control().get_combined_minimum_size().y

	var failed: CompanyState = _play_until_a_company_fails()
	assert_not_null(failed, "set-up: a company failed")
	var failed_year: int = _state().year
	assert_eq(MarketReadouts.failed_in_year(_state(), failed.id), failed_year)
	_tabs().show_company(failed.id)
	assert_eq(tab.name_text(), "%s - BANKRUPT" % _state().stalk_by_id(failed.id).definition.display_name)
	assert_eq(tab.name_style(), &"DangerHeading")
	assert_false(tab.trade_box().visible)
	assert_eq((tab.get_node("%HeldLabel") as Control).get_parent_control().get_combined_minimum_size().y, line_height,
		"the line keeps its height without the trade box")
	var years_then: String = tab.earnings_rows()[0].line_text()
	var ledger_then: String = "\n".join(tab.ledger().lines_text())
	assert_true(years_then.ends_with("Year %d" % failed_year), years_then)
	assert_string_contains(ledger_then, "-> 0")
	assert_string_contains(ledger_then, "-100%")

	_session.set_ready(&"p0", true)
	_session.set_ready(&"p0", true)
	assert_eq(_state().year, failed_year + 2, "set-up: two more years played")
	_tabs().show_company(failed.id)
	assert_eq(tab.earnings_rows()[0].line_text(), years_then)
	assert_eq("\n".join(tab.ledger().lines_text()), ledger_then)

	_tabs().show_company(_first_living_company().id)
	assert_eq(tab.name_style(), &"SubHeading")
	assert_true(tab.trade_box().visible)


## D403: the bond's page. Its grid holds the rate it paid in each of the last
## five years; its only chart is RATE; a company's five charts are not offered.
func test_the_bonds_page_shows_its_rate_by_year() -> void:
	_start(GameMode.Value.STALKLEHEADS, 7)
	_tabs().show_company(EarningsMarket.BOND_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	var views: Control = tab.get_node("%Views")
	assert_true(views.visible)
	var shown: PackedStringArray = []
	for button: Node in views.get_children():
		if (button as Button).visible:
			shown.append((button as Button).text)
	assert_eq(shown, PackedStringArray(["TABLE", "RATE"]))
	assert_false(tab.company_chart().visible)

	var rows: Array[CellRow] = tab.earnings_rows()
	assert_eq(rows[0].cell_text(0), "BERRY BONDS")
	for index: int in range(1, rows.size()):
		assert_false(rows[index].visible, "a company's line %d" % index)
	var bond_rows: Array[CellRow] = tab.bond_rows()
	assert_eq(bond_rows[0].cell_text(0), "Rate")
	assert_eq(bond_rows[1].cell_text(0), "Paid/stalk")
	for column: int in CompanyTab.YEARS_SHOWN:
		var year: int = 3 + column
		var paid: int = MarketReadouts.dividend_in(_state(), EarningsMarket.BOND_ID, year)
		assert_eq(rows[0].cell_text(column + 1), "Year %d" % year)
		assert_eq(bond_rows[0].cell_text(column + 1), Palette.format_percent_decimal(float(paid) / 10.0))
		assert_eq(bond_rows[1].cell_text(column + 1), Palette.format_dividend(paid))


## D403: RATE draws one point for every year played, year 1 first, and the
## table keeps the chart's height so nothing below moves.
func test_the_bonds_rate_chart_covers_the_match() -> void:
	_start(GameMode.Value.STALKLEHEADS, 7)
	_tabs().show_company(EarningsMarket.BOND_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	var table_height: float = (tab.get_node("%Earnings") as Control).get_combined_minimum_size().y
	tab.select_view(CompanyTab.View.RATE)
	assert_true(tab.company_chart().visible)
	assert_false((tab.get_node("%Earnings") as Control).visible)
	assert_eq(tab.company_chart().kind(), DrawnChart.Kind.LINES)
	assert_eq(tab.company_chart().captions(), PackedStringArray(["1", "2", "3", "4", "5", "6", "7"]))
	var rates: PackedFloat32Array = tab.company_chart().series()[0]
	for year: int in range(1, 8):
		assert_almost_eq(rates[year - 1], MarketReadouts.bond_rate_percent_in(_state(), year), 0.001, "year %d" % year)
	assert_eq(table_height, tab.company_chart().get_combined_minimum_size().y)


## D403: beside the grid, last year's rate, this year's and the change; and a
## company's page gets its ledger and its own buttons back afterwards.
func test_the_bonds_page_states_the_rate_and_a_company_gets_its_ledger_back() -> void:
	_start(GameMode.Value.STALKLEHEADS, 7)
	_tabs().show_company(EarningsMarket.BOND_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	var ledger: LedgerWidget = tab.ledger()
	var change: int = MarketReadouts.bond_rate_change_tenths(_state())
	assert_eq(ledger.title_text(), "THE RATE")
	assert_eq(ledger.note_text(), "It is lower when the market is high and higher when the market is low.")
	assert_false(ledger.total_row().visible)
	var lines: Array[CellRow] = ledger.line_rows()
	assert_eq(lines[0].line_text().strip_edges(), "Last year %s" % Palette.format_percent_decimal(MarketReadouts.bond_rate_percent_in(_state(), 7)))
	assert_eq(lines[1].line_text().strip_edges(), "This year %s" % Palette.format_percent_decimal(MarketReadouts.risk_free_percent(_state())))
	assert_eq(lines[2].line_text().strip_edges(), "Change %s" % Palette.format_change_tenths(change))
	for index: int in range(3, lines.size()):
		assert_false(lines[index].visible)

	tab.select_view(CompanyTab.View.RATE)
	_tabs().show_company(_first_living_company().id)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	assert_eq(ledger.title_text(), "WHY THE PRICE MOVED")
	assert_eq(ledger.note_text(), "")
	assert_true(ledger.total_row().visible)
	assert_string_contains(lines[0].line_text(), "Earnings")
	assert_true(lines[5].visible)
	assert_false(tab.company_chart().visible, "RATE is not a company's chart: it shows the table")
	assert_eq(tab.earnings_rows()[0].cell_text(0), "EARNINGS")
	assert_false((tab.get_node("%Views").get_child(CompanyTab.View.RATE) as Button).visible)


## D403: before any year is played the bond has paid nothing: no year columns,
## no last year's rate, and RATE says charts start later.
func test_the_bonds_page_before_the_first_year() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_tabs().show_company(EarningsMarket.BOND_ID)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	assert_false(tab.bond_rows()[0].cell_shown(1))
	var lines: Array[CellRow] = tab.ledger().line_rows()
	assert_eq(lines[0].line_text().strip_edges(), "Last year")
	assert_eq(lines[1].line_text().strip_edges(), "This year %s" % Palette.format_percent_decimal(MarketReadouts.risk_free_percent(_state())))
	assert_eq(lines[2].line_text().strip_edges(), "Change")
	tab.select_view(CompanyTab.View.RATE)
	assert_eq(tab.company_chart().message(), CompanyTab.NO_YEARS_YET)


## D188: a chart takes exactly the table's height, so switching moves nothing
## below it.
func test_a_chart_is_as_tall_as_the_table() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_tabs().show_company(_first_living_company().id)
	_tabs().select_tab(MarketTabs.Tab.COMPANY)
	var tab: CompanyTab = _tabs().company_tab()
	await wait_process_frames(2)
	var table: Control = tab.get_node("%Earnings")
	var before: float = tab.get_node("%YieldLine").global_position.y
	tab.select_view(CompanyTab.View.PRICE)
	await wait_process_frames(2)
	assert_eq(tab.company_chart().size.y, table.get_combined_minimum_size().y)
	assert_eq(tab.get_node("%YieldLine").global_position.y, before, "nothing below moved")


## D189: the Market tab shows the year in review too, narrow, under the mood,
## on a right half that scrolls on its own. The news panel's lines but for the
## market line (D396), laid out in two columns of industries and two-line
## outliers.
func test_the_market_tab_shows_the_year_in_review() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var review: YearDigestPanel = _tabs().market_tab().review()
	assert_true(review.visible)
	var lines: PackedStringArray = review.lines_text()
	assert_string_contains(lines[0], "THE YEAR IN REVIEW")
	assert_string_contains(lines[0], "Year %d" % _state().year)
	# D396: the momentum alone under the title. The move, the mood and the P/E
	# are in THE MARKET table beside it.
	assert_string_contains(lines[1], "Year %d momentum" % (_state().year + 1))
	for line: String in lines:
		assert_false(line.contains("The Market:"), line)
		assert_false(line.contains("Market P/E"), line)
	assert_eq(review.get_node("%Industries").columns, 2)
	var scroll: ScrollContainer = _tabs().market_tab().get_node("%RightScroll")
	assert_true(scroll.is_ancestor_of(review), "inside the right half's own scroll")


func test_year_zero_has_no_review_on_the_market_tab() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	assert_false(_tabs().market_tab().review().visible)


## D398: on the Market tab the headline is red and the news text under it is
## the ordinary white. They were the other way round.
func test_the_market_tabs_headline_is_red_and_its_text_white() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var tab: MarketTab = _tabs().market_tab()
	assert_eq((tab.get_node("%Headline") as Label).get_theme_color("font_color"), Palette.BEAR)
	assert_eq((tab.get_node("%EventText") as Label).get_theme_color("font_color"), Palette.TEXT)


## D398: the top strip's effect line holds every effect, each in the color of
## its own direction. It was one color, the first effect's.
func test_the_strips_effects_each_take_their_own_color() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var line: EffectLine = _screen.get_node("%EventEffectLine")
	line.show_parts(
		["Hand A fell by 5", "Hand B increased by 68"] as PackedStringArray, [-5, 68] as PackedInt32Array,
	)
	assert_eq(line.line_text(), "Hand A fell by 5; Hand B increased by 68", "one line, as it was written before")
	assert_eq(line.part_count(), 2)
	assert_eq(line.part_color(0), Palette.BEAR, "the fall")
	assert_eq(line.part_color(1), Palette.BULL, "the rise")
	line.show_plain("Nothing.")
	assert_eq(line.line_text(), "Nothing.")
	assert_eq(line.part_color(0), Palette.TEXT, "a plain line is back in the ordinary color")


## D398: in the news panel the text under the headline is white, the news
## effect takes its direction's color, and the squeeze is its own lines: its
## sentence in the lift's color, then each squeeze line in its own.
func test_the_news_panel_colors_each_effect_by_its_direction() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var panel: NewsPanel = _screen.news_panel()
	panel.show_news("The headline.", "Hand A fell by 5", "The text under it.", -5)
	panel.show_squeeze(
		"Squeeze words for Hand B.", 68,
		["Hand B increased by 68", "Short squeeze over: Hand C fell by 12", "Short squeeze holds: Hand D fell by 3"] as PackedStringArray,
		[68, -12, -3] as PackedInt32Array,
	)
	assert_eq((panel.get_node("%Description") as Label).get_theme_color("font_color"), Palette.BEAR, "the headline")
	assert_eq((panel.get_node("%Body") as Label).get_theme_color("font_color"), Palette.TEXT, "the text under it")
	assert_eq((panel.get_node("%Effect") as NewsEffectLine).line_color(), Palette.BEAR, "the news effect fell")
	assert_eq((panel.get_node("%SqueezeText") as Label).get_theme_color("font_color"), Palette.BULL, "the squeeze fired")
	var lines: ColoredLines = panel.get_node("%SqueezeEffects")
	assert_eq(panel.squeeze_texts(), PackedStringArray([
		"Squeeze words for Hand B.", "Hand B increased by 68",
		"Short squeeze over: Hand C fell by 12", "Short squeeze holds: Hand D fell by 3",
	]))
	assert_eq(lines.line_color(0), Palette.BULL, "fires")
	assert_eq(lines.line_color(1), Palette.BEAR, "ends")
	assert_eq(lines.line_color(2), Palette.BEAR, "a squeeze that holds and fell is red, not green")

	# The next news clears the squeeze.
	panel.show_news("Only a headline.", "")
	assert_eq(panel.squeeze_texts(), PackedStringArray())


## D397: the bond's line is captioned with the bond's name, and its note is
## the rest of that name, so the line does not name the bond twice. The
## caption's tooltip says the figure is a rate, which the caption no longer
## does.
func test_the_bonds_line_is_captioned_berry_bonds() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var row: CellRow = _tabs().market_tab().stat_row(MarketTab.Line.RISK_FREE)
	assert_eq(row.cell_text(0), "BERRY BONDS")
	assert_eq(row.cell_text(MarketTab.NOTE), "FROM DIE HARD")
	assert_string_starts_with(TermTips.RISK_FREE, "The rate BERRY BONDS pays this year: the safe return.")


## D399: three tooltips say what the screens now say. The Multiple's names
## momentum and BERRY BONDS' rate, not "sentiment" and "interest rates"; the
## DIV column's says which year each kind of row is paid for; the bond's ends
## at what moves its rate. The momentum's says nothing about BERRY BONDS: a
## sentence saying the rate "moves P/Es" was added and taken out again, since
## the rate moves nothing (D399's correction).
func test_the_tooltips_name_momentum_and_berry_bonds() -> void:
	assert_string_contains(TermTips.LEDGER_MULTIPLE, "momentum, BERRY BONDS' rate, the company's regime")
	assert_false(TermTips.LEDGER_MULTIPLE.contains("sentiment"))
	assert_false(TermTips.LEDGER_MULTIPLE.contains("interest"))
	assert_string_ends_with(TermTips.SENTIMENT, "up after a rise, down after a fall.")
	assert_false(TermTips.SENTIMENT.contains("BERRY BONDS"))
	assert_eq(
		TermTips.DIVIDEND,
		"Dividend: dollars paid per stalk at the end of last year.\nFor BERRY BONDS, what it pays at the end of this year.",
	)
	assert_string_ends_with(TermTips.RISK_FREE, "higher when the market is low.")


## D400: the regime label's tooltip says what DISTRESS costs, for a company in
## DISTRESS only, with the figure read from the rule.
func test_the_regime_tooltip_says_what_distress_costs() -> void:
	assert_eq(TermTips.regime(false), TermTips.REGIME)
	assert_eq(
		TermTips.regime(true),
		TermTips.REGIME
		+ "\nIn distress a company loses revenue every year, worth %d dollars of its share price." % RegimeRules.DISTRESS_LOSS
		+ "\nA company can recover and get out of distress.",
	)


## D393: the Market P/E and BERRY BONDS lines show how far each moved on the
## year, in the column where Index level shows its change.
func test_the_market_tab_shows_the_pe_and_bond_rate_changes() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var pe_change: int = roundi(MarketReadouts.market_pe_change(_state()) * 10.0)
	var rate_change: int = MarketReadouts.bond_rate_change_tenths(_state())
	assert_ne(pe_change, 0, "a year in which the P/E moved")
	assert_ne(rate_change, 0, "a year in which the rate moved")
	var market: MarketTab = _tabs().market_tab()
	assert_string_contains(market.stat_line(MarketTab.Line.PE), " " + Palette.format_change_tenths(pe_change))
	assert_string_contains(market.stat_line(MarketTab.Line.RISK_FREE), " " + Palette.format_change_tenths(rate_change))


## D393: before any year is played neither has moved, and each shows the dash
## the index's change shows.
func test_year_zero_shows_a_dash_for_the_pe_and_bond_rate_changes() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var market: MarketTab = _tabs().market_tab()
	assert_string_contains(market.stat_line(MarketTab.Line.PE), Palette.format_change(0))
	assert_string_contains(market.stat_line(MarketTab.Line.RISK_FREE), Palette.format_change(0))


## D394: THE MARKET table is drawn as the other tables are. Every line has a
## table line style, every second one striped, and the gap before the note is
## a column: no cell's text makes a gap out of spaces.
func test_the_market_table_follows_the_table_standard() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	# The game's own picture size, so a cell is as wide as it is in play.
	_screen.size = Vector2(640, 360)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	await wait_physics_frames(2)
	var market: MarketTab = _tabs().market_tab()
	var position: int = 0
	for line: MarketTab.Line in [
		MarketTab.Line.MOOD, MarketTab.Line.INDEX, MarketTab.Line.PE,
		MarketTab.Line.BREADTH, MarketTab.Line.RISK_FREE,
	]:
		var row: CellRow = market.stat_row(line)
		var style: StringName = CellRow.LINE
		if position % 2 == 1:
			style = CellRow.LINE_STRIPE
		assert_eq(row.theme_type_variation, style, "line %d" % position)
		for cell: int in row.cell_count():
			var text: String = row.cell_text(cell)
			assert_eq(text, text.strip_edges(), "line %d, cell %d" % [position, cell])
			assert_false(row.cell_overflows(cell), "line %d, cell %d is cut" % [position, cell])
		position += 1


## D393: a change kept in tenths is written signed, to one place, and as the
## whole-number change's dash when it is nothing.
func test_a_change_in_tenths_is_written_signed_to_one_place() -> void:
	assert_eq(Palette.format_change_tenths(5), "+0.5")
	assert_eq(Palette.format_change_tenths(-22), "-2.2")
	assert_eq(Palette.format_change_tenths(411), "+41.1")
	assert_eq(Palette.format_change_tenths(0), Palette.format_change(0))


## D191: the company list marks what you own with * and says so in its heading.
func test_the_company_list_stars_what_you_own() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var owned: CompanyState = _first_living_company()
	_session.request_buy(_session.local_player_id(), owned.id, 1)
	var tabs: MarketTabs = _tabs()
	tabs.select_tab(MarketTabs.Tab.COMPANY)
	tabs.company_tab().pick_button().pressed.emit()
	var picker: CompanyPicker = tabs.company_picker()
	assert_string_contains(picker.header_text(), "NAME (* OWNED)")
	var owned_name: String = _state().stalk_by_id(owned.id).definition.display_name
	var starred: int = 0
	for line: String in picker.lines_text():
		if line.contains("*" + owned_name):
			starred += 1
		elif line.contains("*"):
			fail_test("only owned companies are starred: %s" % line)
	assert_eq(starred, 1)


# --------------------------------------------------------------- the news

## Phase S8 (design §8): the year's news where S7 left room for it.
func test_the_market_tab_shows_the_headline_and_the_whispers() -> void:
	_start(GameMode.Value.STALKLEHEADS, 6)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var latest: EarningsYearResult = _state().latest_result() as EarningsYearResult
	assert_not_null(latest.market_news, "the shipped market news fits every mood and move")
	assert_eq(_tabs().market_tab().headline_text(), latest.market_news.headline)
	assert_eq(_tabs().market_tab().event_texts()[0], latest.market_news.headline, "first in THIS YEAR'S NEWS")
	var expected: PackedStringArray = []
	var ordinary: int = 0
	for whisper: WhisperRound.Line in NewsSelector.latest_whispers(_state(), _session.local_player_id()).lines:
		expected.append("%s | %s" % [WhisperRow.source_words(whisper), whisper.text])
		if not whisper.is_about_squeeze():
			ordinary += 1
	assert_eq(ordinary, NewsSelector.SHARED_WHISPERS_PER_YEAR + NewsSelector.PERSONAL_WHISPERS_PER_YEAR, "the shared and this player's own, and a squeeze whisper on top of them (D218, D245)")
	assert_eq(_tabs().market_tab().whisper_texts(), expected)


## D247: a screen works out and shows only its own player's personal
## whispers. Every tab that shows whispers is opened, the history too, and
## nothing is cached for any other player.
func test_no_screen_works_out_another_players_personal_whisper() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 20
	settings.rng_seed = SEED
	var library: ContentLibrary = MatchSetup.load_library(settings.mode)
	_session = LocalSession.create(settings, library, ["You", "Rival A", "Rival B"] as Array[String])
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)
	for _year: int in 4:
		for player: PlayerState in _state().players:
			_session.set_ready(player.id, true)
	if _screen.news_panel() != null:
		_screen.news_panel().close()
	assert_eq(_state().year, 4)
	assert_eq(_state().players.size(), 3)
	_state().market.personal_whisper_rounds.clear()
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	(_tabs().market_tab().get_node("%HistoryButton") as Button).pressed.emit()
	for company: CompanyState in _state().market.companies:
		_tabs().show_company(company.id)
	var mine: String = "%s@" % _session.local_player_id()
	assert_false(_state().market.personal_whisper_rounds.is_empty(), "this player's own were worked out")
	for key: String in _state().market.personal_whisper_rounds:
		assert_true(key.begins_with(mine), "%s is someone else's" % key)


## Design §8.4: VIEW HISTORY opens every round so far over the right half,
## newest first, with each outcome once its year has been played, and leaving
## the tab closes it.
func test_view_history_lists_every_round_with_its_outcome() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var tab: MarketTab = _tabs().market_tab()
	assert_false(tab.is_history_open())
	(tab.get_node("%HistoryButton") as Button).pressed.emit()
	assert_true(tab.is_history_open())
	var expected: PackedStringArray = []
	var rounds: Array[WhisperRound] = NewsSelector.whisper_history(_state(), _session.local_player_id())
	assert_eq(rounds.size(), 3, "heard after years 1, 2 and 3")
	rounds.reverse()
	for round: WhisperRound in rounds:
		expected.append("ABOUT YEAR %d" % round.about_year())
		expected.append_array(MarketTab.reputation_moves(_state(), round.year))
		for line: WhisperRound.Line in round.lines:
			var outcome: String = "Outcome: not known yet"
			if round.year < 3 and line.is_about_squeeze():
				outcome = "Outcome: it did not happen"
				if NewsSelector.squeeze_whisper_came_true(_state(), round, line):
					outcome = "Outcome: it happened"
			elif round.year < 3:
				outcome = WhisperRow.outcome_words(line)
			expected.append("%s | %s | %s" % [WhisperRow.source_words(line), line.text, outcome])
	assert_eq(tab.history_texts(), expected)
	(tab.get_node("%CloseHistoryButton") as Button).pressed.emit()
	assert_false(tab.is_history_open())
	(tab.get_node("%HistoryButton") as Button).pressed.emit()
	_tabs().select_tab(MarketTabs.Tab.EXCHANGE)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	assert_false(tab.is_history_open(), "the tab opens on the current whispers")


## D252: a whisper's source shows its name and, under it, its rating.
func test_a_whisper_shows_its_sources_name_and_rating() -> void:
	var line: WhisperRound.Line = WhisperRound.Line.new()
	line.source = WhisperRules.Source.ROCK_SOLID
	line.source_name = "A. Whisper"
	assert_eq(WhisperRow.source_words(line), "A. Whisper
(ROCK SOLID)")
	line.source = WhisperRules.Source.HIT_OR_MISS
	line.source_name = ""
	assert_eq(WhisperRow.source_words(line), "(HIT-OR-MISS)")


## The current whispers and the history put a faint rule between two whispers
## of one round, and the history a
## bright one between two years; none at the top or after a round's last
## whisper but before the next year.
func test_the_history_divides_whispers_and_years() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var list: VBoxContainer = _tabs().market_tab().get_node("%HistoryList")
	var faint: int = 0
	var bright: int = 0
	var expected_faint: int = 0
	var rounds: int = 0
	for round: WhisperRound in NewsSelector.whisper_history(_state(), _session.local_player_id()):
		if not round.lines.is_empty():
			expected_faint += round.lines.size() - 1
			rounds += 1
	var children: Array[Node] = list.get_children()
	assert_false(children[0] is HSeparator, "no rule at the top")
	for index: int in children.size():
		var child: Node = children[index]
		if not child is HSeparator:
			continue
		assert_true(children[index - 1] is WhisperRow, "a rule follows a whisper")
		if (child as HSeparator).theme_type_variation == &"SectionRule":
			bright += 1
			assert_true(children[index + 1] is Label and not children[index + 1] is WhisperRow, "then a year's heading")
		else:
			faint += 1
			assert_true(children[index + 1] is WhisperRow, "then another whisper of the same year")
	assert_gt(expected_faint, 0)
	assert_eq(faint, expected_faint)
	assert_eq(bright, rounds - 1)
	# The current whispers: a faint rule between each two, and nothing else.
	var current: Array[Node] = _tabs().market_tab().get_node("%Whispers").get_children()
	var heard: int = NewsSelector.latest_whispers(_state(), _session.local_player_id()).lines.size()
	assert_gt(heard, 1)
	assert_eq(current.size(), heard * 2 - 1)
	for index: int in current.size():
		if index % 2 == 1:
			assert_true(current[index] is HSeparator)
			assert_eq((current[index] as HSeparator).theme_type_variation, Dividers.MINOR)
		else:
			assert_true(current[index] is WhisperRow)


## Nobody can trade in year 0, so no whispers then (decisions.md D207).
func test_no_whispers_before_trading_opens() -> void:
	_start(GameMode.Value.STALKLEHEADS, 0)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	assert_eq(_tabs().market_tab().whisper_texts(), PackedStringArray())
	assert_false(_tabs().market_tab().get_node("%WhisperSection").visible)
	assert_eq(_tabs().market_tab().history_texts(), PackedStringArray())


func test_the_industries_tab_shows_the_selected_industrys_report() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	var tab: IndustriesTab = _tabs().industries_tab()
	var news: YearNews = NewsSelector.latest(_state())
	for industry: IndustryState in _state().market.industries:
		for child: Node in tab.get_node("%IndustryList").get_children():
			if (child as CellRow).key == industry.id:
				_click(child)
		assert_eq(tab.report_text(), news.industry_reports[industry.id])
		assert_eq(tab.outlook_text(), news.industry_report(industry.id), "the INDUSTRY REPORT (D212)")
		assert_false(tab.outlook_text().is_empty(), "the report is written for every industry (D215)")


func test_the_industry_report_is_the_year_line_then_the_outlook() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	var news: YearNews = NewsSelector.latest(_state())
	for industry: IndustryState in _state().market.industries:
		assert_true(news.industry_years.has(industry.id), String(industry.id))
		assert_true(news.industry_outlooks.has(industry.id), String(industry.id))
		var report: String = news.industry_report(industry.id)
		assert_true(report.begins_with(news.industry_years[industry.id]), report)
		assert_true(report.ends_with(news.industry_outlooks[industry.id]), report)
		assert_true(report.contains(industry.definition.display_name), "the token is filled in")


func test_the_company_tab_shows_earnings_news_and_whispers() -> void:
	_start(GameMode.Value.STALKLEHEADS, 8)
	var news: YearNews = NewsSelector.latest(_state())
	for company: CompanyState in _state().market.companies:
		_tabs().show_company(company.id)
		var expected: PackedStringArray = []
		if news.earnings.has(company.id):
			expected.append("EARNINGS")
			expected.append(news.earnings[company.id])
		if news.company_news.has(company.id):
			expected.append("IN THE NEWS")
			expected.append(news.company_news[company.id])
		var whispers: WhisperRound = NewsSelector.latest_whispers(_state(), _session.local_player_id())
		var about: Array[WhisperRound.Line] = whispers.lines_about(company.id)
		about.append_array(whispers.lines_about(company.profile.industry))
		if not about.is_empty():
			expected.append(CompanyTab.WHISPERS_HEADING)
		for whisper: WhisperRound.Line in about:
			expected.append("%s | %s" % [WhisperRow.source_words(whisper), whisper.text])
		assert_eq(_tabs().company_tab().news_lines(), expected, String(company.id))


func test_the_earnings_report_is_one_plain_line_naming_the_company() -> void:
	# D215: one line under EARNINGS, nothing repeating it.
	_start(GameMode.Value.STALKLEHEADS, 3)
	var company: CompanyState = _state().market.companies[0]
	_tabs().show_company(company.id)
	var lines: PackedStringArray = _tabs().company_tab().news_lines()
	assert_eq(lines[0], "EARNINGS")
	var name: String = _state().stalk_by_id(company.id).definition.display_name
	assert_true(lines[1].begins_with(ReportWriter.possessive(name) + " revenue "), lines[1])
	# What follows the one line is the next section's heading or nothing
	# (docs/test-audit.md FH9).
	if lines.size() > 2:
		assert_has(["IN THE NEWS", CompanyTab.WHISPERS_HEADING], lines[2], "no commentary line under it")


func test_a_living_company_has_its_own_news_every_year() -> void:
	# D211: the ported events and the general lines cover every move band.
	_start(GameMode.Value.STALKLEHEADS, 5)
	for year: int in range(1, 6):
		var news: YearNews = NewsSelector.news_for(_state(), year)
		var result: EarningsYearResult = MarketReadouts.result_for_year(_state(), year)
		for company_id: StringName in result.regimes:
			assert_true(news.company_news.has(company_id), "%s in year %d" % [company_id, year])


func test_chatter_sits_under_each_trader_and_on_the_desk_page() -> void:
	_start(GameMode.Value.STALKLEHEADS, 5)
	var news: YearNews = NewsSelector.latest(_state())
	var shown: int = 0
	for company: CompanyState in _state().market.companies:
		var activity: Array[Array] = MarketReadouts.desk_activity(_state(), company.id)
		_tabs().show_company(company.id)
		var expected: PackedStringArray = []
		for entry: Array in activity:
			expected.append(news.chatter[entry[0]])
		assert_eq(_tabs().company_tab().chatter_lines(), expected, String(company.id))
		shown += expected.size()
	assert_gt(shown, 0)

	assert_eq(_tabs().side_panel().chatter_lines(), _desk_chatter_expected())


## The side panel's CHATTER as D442 says it should read, worked out here from
## the year's news without the panel's own helpers: a desk whose traders all
## said the same line is its role and that line; any other desk, each trader's
## caption and line.
func _desk_chatter_expected() -> PackedStringArray:
	var news: YearNews = NewsSelector.latest(_state())
	var latest: EarningsYearResult = _state().latest_result() as EarningsYearResult
	var order: Array[NpcStrategy.Value] = []
	var members: Dictionary[NpcStrategy.Value, Array] = {}
	for trader_id: StringName in latest.desk.trader_ids:
		var strategy: NpcStrategy.Value = _state().market.desk.trader_by_id(trader_id).strategy
		if not members.has(strategy):
			order.append(strategy)
			members[strategy] = []
		members[strategy].append(trader_id)
	var expected: PackedStringArray = []
	for strategy: NpcStrategy.Value in order:
		var desk: Array = members[strategy]
		var lines: Dictionary[String, bool] = {}
		for trader_id: StringName in desk:
			lines[news.chatter.get(trader_id, "<none>")] = true
		var first: NpcTraderDefinition = _state().market.desk.trader_by_id(desk[0]).definition
		if desk.size() > 1 and lines.size() == 1 and news.chatter.has(desk[0]):
			expected.append(SidePanel.trader_role(first))
			expected.append(news.chatter[desk[0]])
			continue
		for trader_id: StringName in desk:
			if news.chatter.has(trader_id):
				expected.append(SidePanel.trader_caption(_state().market.desk.trader_by_id(trader_id).definition))
				expected.append(news.chatter[trader_id])
	return expected


## D442: year after year, a desk that said one thing is one entry under its
## role, and a desk whose traders said different things - the Panic desk in a
## bull year, a Short trader covering while another shorts - keeps an entry
## per trader. Both kinds come up within a few years.
func test_a_desk_that_said_one_thing_is_one_entry() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var one_entry: int = 0
	var per_trader: int = 0
	for _year: int in 8:
		_session.set_ready(&"p0", true)
		if _screen.news_panel() != null:
			_screen.news_panel().close()
		var shown: PackedStringArray = _tabs().side_panel().chatter_lines()
		assert_eq(shown, _desk_chatter_expected(), "year %d" % _state().year)
		for index: int in range(0, shown.size(), 2):
			if shown[index].contains("("):
				per_trader += 1
			else:
				one_entry += 1
		assert_eq(_tabs().side_panel().chatter_rule_count(), shown.size() / 2 - 1, "a rule between each two entries")
	assert_gt(one_entry, 0, "some desk said one thing")
	assert_gt(per_trader, 0, "some desk did not")


## D442: every ticker in a chatter line is a link to that stalk, and only the
## stalks its trader traded; a click opens the company's page.
func test_a_ticker_in_the_chatter_opens_its_page() -> void:
	_start(GameMode.Value.STALKLEHEADS, 5)
	var lines: Array[ChatterLine] = _tabs().side_panel().chatter_line_nodes()
	assert_false(lines.is_empty())
	var linked: int = 0
	for line: ChatterLine in lines:
		for stalk_id: StringName in line.linked_ids():
			linked += 1
			assert_string_contains(line.words(), _state().stalk_by_id(stalk_id).definition.board_symbol())
	assert_gt(linked, 0, "the desk traded something by year 5")
	for index: int in lines.size():
		assert_eq(lines[index].keeps_bottom_gap, index == lines.size() - 1, "only the last line keeps its gap")
	for line: ChatterLine in lines:
		var ids: Array[StringName] = line.linked_ids()
		if ids.is_empty():
			continue
		_tabs().select_tab(MarketTabs.Tab.MARKET)
		line.click_link(ids[0])
		assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
		assert_eq(_tabs().company_tab().shown_id(), ids[0])
		break


## §8.2 rule 3: a slot nothing fills shows nothing - not even its heading.
func test_news_nobody_has_written_shows_nothing() -> void:
	_start(GameMode.Value.STALKLEHEADS, 3)
	_state().market.news = NewsContent.new()
	_state().market.whisper_rounds.clear()
	_state().market.personal_whisper_rounds.clear()
	_session.set_ready(&"p0", true)
	if _screen.news_panel() != null:
		_screen.news_panel().close()
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	assert_eq(_tabs().market_tab().headline_text(), "")
	assert_eq(_tabs().market_tab().whisper_texts(), PackedStringArray())
	assert_false(_tabs().market_tab().get_node("%WhisperSection").visible)
	assert_eq(_tabs().market_tab().history_texts(), PackedStringArray())
	_tabs().select_tab(MarketTabs.Tab.INDUSTRIES)
	assert_eq(_tabs().industries_tab().report_text(), "")
	assert_false(_tabs().industries_tab().get_node("%ReportTitle").visible)
	_tabs().show_company(_first_living_company().id)
	# The EARNINGS line is worked out, not written, so it is all that is left.
	assert_eq(_tabs().company_tab().news_lines().size(), 2)
	assert_eq(_tabs().company_tab().news_lines()[0], "EARNINGS")
	assert_eq(_tabs().company_tab().chatter_lines(), PackedStringArray())
	assert_eq(_tabs().side_panel().chatter_lines(), PackedStringArray())


## D239: resting the mouse on a whisper's words says plainly what it claims.
func test_a_whisper_says_its_claim_plainly() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var state: GameState = _state()
	var company: CompanyState = state.market.companies[0]
	var name: String = state.stalk_by_id(company.id).definition.display_name
	var line := WhisperRound.Line.new()
	line.subject = company.id
	line.about = NewsBands.Subject.COMPANY
	var said: Dictionary[NewsBands.Outlook, String] = {
		NewsBands.Outlook.FALLS_SHARPLY: name + " will fall sharply",
		NewsBands.Outlook.FALLS: name + " will fall",
		NewsBands.Outlook.HOLDS: name + " will hold steady",
		NewsBands.Outlook.RISES: name + " will rise",
		NewsBands.Outlook.RISES_SHARPLY: name + " will rise sharply",
	}
	for outlook: NewsBands.Outlook in said:
		line.said = outlook
		assert_eq(WhisperRow.plain_claim(line, state), said[outlook])
	line.about = NewsBands.Subject.SQUEEZE
	assert_eq(WhisperRow.plain_claim(line, state), name + " will be squeezed")
	line.about = NewsBands.Subject.CRASH
	assert_eq(WhisperRow.plain_claim(line, state), name + "'s squeeze will end")
	var industry: IndustryState = state.market.industries[0]
	line.subject = industry.id
	line.about = NewsBands.Subject.INDUSTRY
	line.said = NewsBands.Outlook.RISES
	assert_eq(WhisperRow.plain_claim(line, state), industry.definition.display_name + " will rise")
	# D249: the history gives the band and its figure.
	line.about = NewsBands.Subject.COMPANY
	line.truth = NewsBands.Outlook.RISES_SHARPLY
	line.change_percent = 23.6
	assert_eq(WhisperRow.outcome_words(line), "Outcome: rose sharply (+24%)")
	line.truth = NewsBands.Outlook.FALLS
	line.change_percent = -6.2
	assert_eq(WhisperRow.outcome_words(line), "Outcome: fell (-6%)")


## D239: both tabs give every whisper its plain claim as a tooltip.
func test_both_tabs_show_each_whisper_claim() -> void:
	_start(GameMode.Value.STALKLEHEADS, 6)
	var state: GameState = _state()
	var whispers: WhisperRound = NewsSelector.latest_whispers(state, _session.local_player_id())
	var expected: PackedStringArray = []
	for line: WhisperRound.Line in whispers.lines:
		expected.append(TermTips.fit(WhisperRow.plain_claim(line, state)))
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	assert_eq(_tabs().market_tab().whisper_claims(), expected)
	var line: WhisperRound.Line = whispers.lines[0]
	var company_id: StringName = line.subject
	if line.about == NewsBands.Subject.INDUSTRY:
		for company: CompanyState in state.market.companies:
			if company.profile.industry == line.subject:
				company_id = company.id
				break
	_tabs().show_company(company_id)
	assert_has(_tabs().company_tab().whisper_claims(), expected[0])


## D299: a company named in a whisper is a link to its page, from the current
## whispers and from the history; an industry's name is not.
func test_a_company_named_in_a_whisper_opens_its_page() -> void:
	_start(GameMode.Value.STALKLEHEADS, 8)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var linked: int = 0
	var rows: Array[WhisperRow] = _tabs().market_tab().whisper_rows()
	assert_false(rows.is_empty(), "whispers by year 8")
	for row: WhisperRow in rows:
		var company: StringName = row.linked_company_id()
		if company.is_empty():
			continue
		linked += 1
		var name: String = _state().stalk_by_id(company).definition.display_name
		assert_string_contains(row.whisper_text(), name, "the link is the name as written")
	assert_gt(linked, 0, "some whisper names a company")
	for row: WhisperRow in rows:
		var company: StringName = row.linked_company_id()
		if company.is_empty():
			continue
		_tabs().select_tab(MarketTabs.Tab.MARKET)
		row.click_company()
		assert_eq(_tabs().current_tab(), MarketTabs.Tab.COMPANY)
		var ticker: String = String(_state().stalk_by_id(company).definition.ticker)
		assert_string_contains(_tabs().company_tab().identity_text(), ticker)
		break


func test_only_a_companys_name_is_a_link() -> void:
	_start(GameMode.Value.STALKLEHEADS, 1)
	var line: WhisperRound.Line = WhisperRound.Line.new()
	line.about = NewsBands.Subject.COMPANY
	line.subject = _state().market.companies[0].id
	assert_eq(WhisperRow.linked_company(line, _state()), line.subject)
	line.about = NewsBands.Subject.SQUEEZE
	assert_eq(WhisperRow.linked_company(line, _state()), line.subject, "a squeeze whisper names a company")
	line.about = NewsBands.Subject.INDUSTRY
	line.subject = _state().market.companies[0].profile.industry
	assert_eq(WhisperRow.linked_company(line, _state()), &"", "never an industry")
	assert_eq(WhisperRow.linked_words("Buy Acme [now]", &"acme", "Acme"), "Buy [url=acme]Acme[/url] [lb]now]")
	assert_eq(WhisperRow.linked_words("No name here", &"acme", "Acme"), "No name here")
	assert_eq(WhisperRow.linked_words("Acme", &"", "Acme"), "Acme")


func test_whispers_on_a_company_page_are_not_links() -> void:
	_start(GameMode.Value.STALKLEHEADS, 8)
	var seen: int = 0
	for company: CompanyState in _state().market.companies:
		_tabs().show_company(company.id)
		for link: StringName in _tabs().company_tab().whisper_links():
			assert_eq(link, &"", String(company.id))
			seen += 1
	assert_gt(seen, 0, "some company page shows whispers")


## D304: when a source's word changes, the history says so under the heading
## of the first round that uses the new word, with its name and both words.
##
## The reputation tables are set by hand, with names chosen here, so the notes
## are written out word for word and no shipped news can change them
## (docs/test-audit.md FH8, D317, D320). Each round is compared with the round
## before it, not with the start: Ann's move in round 2 is not repeated in 3.
func test_the_history_says_when_a_sources_word_changed() -> void:
	var state: GameState = GameState.new()
	state.market = EarningsMarket.new()
	state.market.news.source_names = PackedStringArray(["Ann", "Bob", "Cal", "Dee", "Eve"])
	var two: SourceReputation = SourceReputation.fresh()
	two.words[0] = WhisperRules.Source.HIT_OR_MISS
	var three: SourceReputation = two.copy()
	three.words[1] = WhisperRules.Source.ROCK_SOLID
	three.words[4] = WhisperRules.Source.QUESTIONABLE
	var tables: Array[SourceReputation] = [SourceReputation.fresh(), two, three, three.copy()]
	for index: int in tables.size():
		var result: EarningsYearResult = EarningsYearResult.new()
		result.year = index + 1
		result.source_reputation = tables[index]
		state.history.append(result)
	state.year = tables.size()

	assert_eq(MarketTab.reputation_moves(state, 1), PackedStringArray(), "the first round")
	assert_eq(MarketTab.reputation_moves(state, 2), PackedStringArray(["Ann: Rock Solid -> Hit-or-miss"]))
	assert_eq(MarketTab.reputation_moves(state, 3), PackedStringArray([
		"Bob: Credible -> Rock Solid",
		"Eve: Gossip -> Questionable",
	]), "person order, against round 2")
	assert_eq(MarketTab.reputation_moves(state, 4), PackedStringArray(), "nobody moved")


## D350, from the code audit of 2026-12-05: the Market tab and the side
## panel's chatter are the year's, so a trade must not free and rebuild them -
## it did, every whisper row of every past round, on every broadcast. A new
## year must still redraw them.
func test_a_trade_leaves_the_years_news_and_chatter_alone_and_a_new_year_redraws_them() -> void:
	_start(GameMode.Value.STALKLEHEADS, 5)
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	var market: MarketTab = _tabs().market_tab()
	var chatter: Node = _tabs().side_panel()._chatter_list
	var whispers: Array[WhisperRow] = market.whisper_rows()
	var said: Array[Node] = chatter.get_children()
	assert_gt(whispers.size(), 0, "the seed should have whispers by year 5")
	assert_gt(said.size(), 0, "and chatter")

	var bought: StringName = _first_living_company().id
	_session.request_buy(&"p0", bought, 1)
	assert_eq(_player().shares_of(bought), 1, "the trade went through")

	for row: WhisperRow in whispers:
		assert_true(is_instance_valid(row) and row.is_inside_tree(), "a trade kept the whisper rows")
	for node: Node in said:
		assert_true(is_instance_valid(node) and node.is_inside_tree(), "and the chatter")

	var year_before: int = _state().year
	var history_before: PackedStringArray = market.history_texts()
	_session.set_ready(&"p0", true)
	assert_eq(_state().year, year_before + 1)
	assert_ne(market.history_texts(), history_before, "a new year adds a round to the history")
	for row: WhisperRow in whispers:
		assert_false(is_instance_valid(row) and row.is_inside_tree(), "a new year redrew the whispers")


## D306: resting the mouse on a whisper's source shows the person's full
## name; with none written, nothing.
func test_a_sources_full_name_shows_on_the_market_tab() -> void:
	_start(GameMode.Value.STALKLEHEADS, 4)
	var state: GameState = _state()
	# The names are set before the tab is first shown: it draws once per year
	# (D350), and in a match the names never change within one.
	state.market.news.source_full_names = PackedStringArray(["Full A", "Full B", "Full C", "Full D", "Full E"])
	state.market.whisper_rounds.clear()
	state.market.personal_whisper_rounds.clear()
	_tabs().select_tab(MarketTabs.Tab.MARKET)
	_screen.refresh()
	var expected: PackedStringArray = []
	for line: WhisperRound.Line in NewsSelector.latest_whispers(state, _session.local_player_id()).lines:
		expected.append(TermTips.fit(WhisperRow.source_tooltip_words(line)))
		assert_true(expected[-1].begins_with(line.source_full_name + "
"))
	assert_gt(expected.size(), 0)
	assert_eq(_tabs().market_tab().whisper_source_tooltips(), expected)

