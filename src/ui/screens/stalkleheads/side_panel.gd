class_name SidePanel
extends ScrollContainer
## The StalkleHeads tabs' right-hand panel: **HOLDINGS** (cash, net worth, any
## loan, and every company you hold, with a box and SELL), **RANKINGS**, and
## **THE DESK** (each NPC strategy's return, short interest, and the desk's
## chatter about last year, when it has any - phase S8, D442). One page at a
## time; `MarketTabs` owns the three buttons that choose it, whether the panel
## shows at all, and the bright frame that sets it apart from the tab beneath
## (decisions.md D183, D184).
##
## On the desk page a bright rule divides THE DESK, SHORT INTEREST and CHATTER,
## and a dark one each chatter entry from the next (`Dividers`, D254).
##
## Asked for after the first play test: HELD on the board alone made a player
## hunt for what they owned. The base game lists your stalks beside the board,
## and this does the same **with the base game's own row** laid out for the
## panel (`SideHoldingRow`: the year's move mark, ticker, count, box and SELL),
## so it sells the same way.
##
## **The panel is one width on every page, and nothing in it can change that**
## (decisions.md D371): `WIDTH_CHARS` characters of content, each line padded
## the same, plus the scroll bar's reserve. Every table in it adds up to
## `WIDTH_CHARS` and every cell clips, so a number too long for its column is
## shortened (`Palette.short_number`, `short_money`) rather than pushing the
## panel, the board beside it and the bars above it sideways - which is what
## happened when widths were only minimums.
##
## Each list has a heading line (`CellRow.show_as_header`), and a click on a
## heading sorts by it (`TableSort`). **The holdings start in the order
## bought** - `PlayerState.holdings` keeps it - and a third click on a heading
## returns to that.


signal sell_requested(stalk_id: StringName, shares: int)

## A holding was clicked: open that company on the Company tab.
signal company_requested(stalk_id: StringName)

## PAY on the REPAY line: repay this much on margin (D274).
signal repay_requested(amount: int)


enum Page { HOLDINGS, RANKINGS, DESK }

## The buttons' captions, in their order on screen.
const CAPTIONS: Dictionary[Page, String] = {
	Page.HOLDINGS: "HOLDINGS",
	Page.RANKINGS: "RANKINGS",
	Page.DESK: "DESK",
}

## The panel's content, in characters: every table in it adds up to this.
const WIDTH_CHARS: int = 27

## The content in pixels, and a line of it with its padding.
const CONTENT_WIDTH: int = WIDTH_CHARS * CellRow.CELL_WIDTH
const LINE_WIDTH: int = CONTENT_WIDTH + 2 * CellRow.ROW_PADDING

## The two-column lines (cash, the desk), in characters.
const CAPTION_CHARS: int = 12
const VALUE_CHARS: int = WIDTH_CHARS - CAPTION_CHARS

## The short interest list's ticker column: narrower than a caption, so the
## percent and its FLAGGED or SQUEEZED fit beside it.
const SHORT_TICKER_CHARS: int = 7

## The holdings list: `SideHoldingRow`'s columns, the box and SELL under one
## empty heading.
const HOLDING_WIDTHS: Array[int] = [
	SideHoldingRow.MARK_CHARS, SideHoldingRow.SYM_CHARS, SideHoldingRow.HELD_CHARS,
	SideHoldingRow.BOX_CHARS + SideHoldingRow.SELL_CHARS,
]
const HOLDING_MOVE: int = 0
const HOLDING_SYM: int = 1
const HOLDING_HELD: int = 2

## The rankings: `SideRankingRow`'s columns; 0 is "what is left", the name.
const RANKING_WIDTHS: Array[int] = [0, SideRankingRow.NET_WORTH_CHARS, SideRankingRow.READY_CHARS]
const RANKING_NAME: int = 0
const RANKING_NET_WORTH: int = 1

## The REPAY line's button, in characters.
const REPAY_BUTTON_CHARS: int = 6

## The heading over the move marks while the list is not sorted by them: the
## owner's sprite, drawn as it is. Sorted by them, it is hidden and the cell
## shows the sort mark alone.
const MOVE_HEADING: Texture2D = preload("res://assets/sprites/holdings-panel/column-header_all.png")

## Where it goes in the heading's cell: it is 10 pixels tall in a 12-pixel
## line, so one pixel down leaves a clear pixel above it and a clear pixel
## between it and the rule under the heading.
const MOVE_HEADING_AT: Vector2i = Vector2i(0, 1)

const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")
const HoldingRowScene: PackedScene = preload("res://src/ui/widgets/side_holding_row.tscn")
const RankingRowScene: PackedScene = preload("res://src/ui/widgets/side_ranking_row.tscn")


var _page: Page = Page.HOLDINGS
var _pages: Dictionary[Page, Control] = {}
var _holding_rows: Dictionary[StringName, SideHoldingRow] = {}
var _desk_rows: Array[CellRow] = []
var _context: TradeContext

## What each list is sorted by. Presentation only, like the Exchange's sort.
var _holding_sort: TableSort = TableSort.new([HOLDING_MOVE, HOLDING_HELD], true)
var _ranking_sort: TableSort = TableSort.new([RANKING_NET_WORTH])
var _desk_sort: TableSort = TableSort.new([1])
var _short_sort: TableSort = TableSort.new([1])

## What the rankings were last drawn from, so a heading click can redraw them.
var _ranking_order: Array[StringName] = []
var _local_id: StringName = &""
var _host_id: StringName = &""
## What the chatter was last drawn for, from `MarketTab.shown_key`.
var _chatter_key: String = ""

@onready var _holdings_page: VBoxContainer = %HoldingsPage
@onready var _rankings_page: VBoxContainer = %RankingsPage
@onready var _desk_page: VBoxContainer = %DeskPage
@onready var _cash_row: CellRow = %CashRow
@onready var _stalks_row: CellRow = %StalksRow
@onready var _net_row: CellRow = %NetRow
@onready var _loan_row: CellRow = %LoanRow
@onready var _power_row: CellRow = %BuyingPowerRow
@onready var _equity_row: CellRow = %EquityRow
@onready var _repay_row: PanelContainer = %RepayRow
@onready var _repay_caption: Label = %RepayCaption
@onready var _repay_field: LineEdit = %RepayAmount
@onready var _repay_button: Button = %RepayButton
@onready var _holdings_header: CellRow = %HoldingsHeader
@onready var _holdings_list: VBoxContainer = %HoldingsList
@onready var _holdings_none: Label = %HoldingsNone
@onready var _ranking_header: CellRow = %RankingHeader
@onready var _ranking_list: VBoxContainer = %RankingList
@onready var _desk_title: Label = %DeskTitle
@onready var _desk_header: CellRow = %DeskHeader
@onready var _short_header: CellRow = %ShortHeader
@onready var _desk_list: VBoxContainer = %DeskList
@onready var _short_title: Label = %ShortTitle
@onready var _short_none: Label = %ShortNone
@onready var _short_list: VBoxContainer = %ShortList
@onready var _chatter_rule: HSeparator = %ChatterRule
@onready var _chatter_title: Label = %ChatterTitle
@onready var _chatter_list: VBoxContainer = %ChatterList


func _ready() -> void:
	# Exactly the content, its padding, and the scroll bar's reserve.
	custom_minimum_size.x = LINE_WIDTH + int(get_v_scroll_bar().get_combined_minimum_size().x)
	_pages = {
		Page.HOLDINGS: _holdings_page,
		Page.RANKINGS: _rankings_page,
		Page.DESK: _desk_page,
	}
	for row: CellRow in _money_rows():
		row.configure([CAPTION_CHARS, VALUE_CHARS], [CellRow.LEFT, CellRow.RIGHT])
		row.show_as_row()
		row.set_cell_variation(0, &"Faint")
	_cash_row.set_cell(0, "CASH")
	_stalks_row.set_cell(0, "STALKS")
	_stalks_row.set_cell_tooltip(0, TermTips.STALKS_VALUE)
	_net_row.set_cell(0, "NET")
	_net_row.set_cell_tooltip(0, TermTips.NET_WORTH)
	_loan_row.set_cell(0, "LOAN")
	_loan_row.set_cell_variation(1, &"Bear")
	_power_row.set_cell(0, "BUYING POWER")
	_power_row.set_cell_tooltip(0, TermTips.BUYING_POWER)
	_power_row.visible = false
	_equity_row.visible = false
	_repay_caption.custom_minimum_size.x = CAPTION_CHARS * CellRow.CELL_WIDTH
	_repay_button.custom_minimum_size.x = REPAY_BUTTON_CHARS * CellRow.CELL_WIDTH
	_build_headers()
	_repay_field.text_changed.connect(_on_repay_amount_changed)
	_repay_field.text_submitted.connect(_on_repay_amount_submitted)
	_repay_button.pressed.connect(_on_repay_button_pressed)
	_desk_title.tooltip_text = TermTips.fit(TermTips.DESK)
	_short_title.tooltip_text = TermTips.fit(TermTips.short_interest())
	_chatter_title.tooltip_text = TermTips.fit(TermTips.NPC_CHATTER)
	show_page(Page.HOLDINGS)


## The four heading lines. Each list's columns are the widths its lines use.
func _build_headers() -> void:
	_holdings_header.configure(HOLDING_WIDTHS, [CellRow.LEFT, CellRow.LEFT, CellRow.RIGHT, CellRow.LEFT])
	_holdings_header.show_as_header(["", "SYM", "HELD", ""])
	_holdings_header.set_cell_sortable(HOLDING_MOVE, "How each moved this year.")
	_holdings_header.set_cell_sortable(HOLDING_SYM, TermTips.SYM)
	_holdings_header.set_cell_sortable(HOLDING_HELD, TermTips.HELD)
	_holdings_header.cell_pressed.connect(_on_holdings_header_cell_pressed)
	_show_holding_sort()

	_ranking_header.configure(RANKING_WIDTHS, [CellRow.LEFT, CellRow.RIGHT, CellRow.CENTRE])
	_ranking_header.show_as_header(["PLAYER", "NET WORTH", "READY"])
	_ranking_header.set_cell_sortable(RANKING_NAME)
	_ranking_header.set_cell_sortable(RANKING_NET_WORTH, TermTips.NET_WORTH)
	_ranking_header.cell_pressed.connect(_on_ranking_header_cell_pressed)

	_desk_header.configure([CAPTION_CHARS, VALUE_CHARS], [CellRow.LEFT, CellRow.RIGHT])
	_desk_header.show_as_header(["STRATEGY", "RETURN"])
	_desk_header.set_cell_sortable(0)
	_desk_header.set_cell_sortable(1)
	_desk_header.cell_pressed.connect(_on_desk_header_cell_pressed)

	_short_header.configure(_short_widths(), [CellRow.LEFT, CellRow.RIGHT])
	_short_header.show_as_header(["SYM", "SHORT"])
	_short_header.set_cell_sortable(0, TermTips.SYM)
	_short_header.set_cell_sortable(1)
	_short_header.cell_pressed.connect(_on_short_header_cell_pressed)


func _short_widths() -> Array[int]:
	return [SHORT_TICKER_CHARS, WIDTH_CHARS - SHORT_TICKER_CHARS]


func show_page(page: Page) -> void:
	_page = page
	for each: Page in _pages:
		_pages[each].visible = each == page


func current_page() -> Page:
	return _page


## Redraws all three pages.
func refresh(
	context: TradeContext,
	ranking_order: Array[StringName],
	local_id: StringName,
	host_id: StringName,
) -> void:
	_context = context
	var state: GameState = context.state
	var player: PlayerState = context.player
	_ranking_order = ranking_order
	_local_id = local_id
	_host_id = host_id
	if player != null:
		_show_money(_cash_row, player.cash)
		_show_money(_net_row, player.net_worth)
		_loan_row.visible = player.owes() > 0
		_show_money(_loan_row, player.owes())
		_refresh_margin(state, player)
	_refresh_holdings(state)
	_refresh_rankings(state)
	_refresh_desk(state)
	_refresh_short_interest(state)
	_refresh_chatter(state)


## A money line's figure: whole while it fits its column with a character to
## spare, else shortened, with the whole figure on its hover.
func _show_money(row: CellRow, amount: int) -> void:
	var shown: String = Palette.short_money(amount, VALUE_CHARS - 1)
	row.set_cell(1, shown)
	var tip: String = ""
	if shown != Palette.format_money(amount):
		tip = Palette.format_money(amount)
	row.set_cell_tooltip(1, tip)


## The margin lines (margin-trading-study.md §12 A, C): LOAN reads MARGIN
## OWED, BUYING POWER shows whenever the match has margin, and STALKS and
## EQUITY % show while anything is owed, EQUITY % turning into MARGIN CALL in
## `Danger` while a call is open. All hidden in a match without margin.
##
## While something is owed the lines read as a sum from the top (D343): CASH
## plus STALKS less MARGIN OWED is NET, and NET over STALKS is EQUITY %.
## BUYING POWER is not part of the sum, so it sits under it, beside REPAY.
func _refresh_margin(state: GameState, player: PlayerState) -> void:
	var margin_on: bool = state.settings != null and state.settings.margin_enabled
	_power_row.visible = margin_on
	_equity_row.visible = margin_on and player.margin_owed > 0
	_stalks_row.visible = _equity_row.visible
	_show_money(_stalks_row, TradeRules.holdings_value(player, state))
	_repay_row.visible = _equity_row.visible
	_refresh_repay(player)
	if not margin_on:
		_loan_row.set_cell(0, "LOAN")
		_loan_row.set_cell_tooltip(0, "")
		return
	_loan_row.set_cell(0, "MARGIN OWED")
	_loan_row.set_cell_tooltip(0, TermTips.MARGIN_OWED)
	_show_money(_power_row, MarginRules.buying_power(player, state))
	var percent: String = "%d%%" % MarginRules.equity_percent(player, state)
	if MarginRules.is_in_call(player, state):
		_equity_row.set_texts(["MARGIN CALL", percent])
		_equity_row.set_cell_variation(0, &"Danger")
		_equity_row.set_cell_variation(1, &"Danger")
		_equity_row.set_cell_tooltip(0, TermTips.MARGIN_CALL)
	else:
		_equity_row.set_texts(["EQUITY %", percent])
		_equity_row.set_cell_variation(0, &"Faint")
		_equity_row.set_cell_variation(1, &"")
		_equity_row.set_cell_tooltip(0, TermTips.EQUITY_PERCENT)


## The REPAY line under BUYING POWER (owner, manual run of AU): repaying without
## opening the MARGIN dialog. The box offers, greyed, the most that can be
## repaid now; PAY stays greyed until something repayable is typed.
func _refresh_repay(player: PlayerState) -> void:
	if not _repay_row.visible:
		_repay_field.text = ""
		return
	_repay_field.placeholder_text = str(MarginRules.most_repayable(player))
	_validate_repay()


func _validate_repay() -> void:
	var player: PlayerState = null
	if _context != null:
		player = _context.player
	var amount: int = _repay_field.text.strip_edges().to_int()
	if player == null or amount <= 0:
		_repay_button.disabled = true
		_repay_button.tooltip_text = ""
		_repay_field.theme_type_variation = &""
		return
	var reason: String = MarginRules.validate_repay(player, amount)
	_repay_button.disabled = not reason.is_empty()
	_repay_button.tooltip_text = TermTips.fit(reason)
	_repay_field.theme_type_variation = &""
	if not reason.is_empty():
		_repay_field.theme_type_variation = &"InvalidLineEdit"


## The REPAY line, for tests.
func repay_row() -> PanelContainer:
	return _repay_row


func repay_field() -> LineEdit:
	return _repay_field


func repay_button() -> Button:
	return _repay_button


## The HOLDINGS page's money lines as text, top to bottom, for tests: cash,
## net, and whichever of the stalks, loan and margin lines are showing.
func money_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	for row: CellRow in _money_rows():
		if row.visible:
			lines.append(row.line_text())
	return lines


## The money lines in their order on screen.
func _money_rows() -> Array[CellRow]:
	return [_cash_row, _stalks_row, _loan_row, _net_row, _equity_row, _power_row]


## The variation of the EQUITY % line's caption: `Danger` in a margin call.
func equity_caption_variation() -> StringName:
	return _equity_row.cell_variation(0)


func clear_amounts() -> void:
	for row: SideHoldingRow in _holding_rows.values():
		row.clear_amount()


# ------------------------------------------------------------- holdings

## The holdings, in the order bought unless a heading has been clicked.
func _refresh_holdings(state: GameState) -> void:
	var held_ids: Array[StringName] = _holdings_in_order(state)
	for stalk_id: StringName in _holding_rows.keys():
		if not held_ids.has(stalk_id):
			var gone: SideHoldingRow = _holding_rows[stalk_id]
			_holding_rows.erase(stalk_id)
			_holdings_list.remove_child(gone)
			gone.queue_free()
	for index: int in held_ids.size():
		var stalk_id: StringName = held_ids[index]
		var row: SideHoldingRow = _holding_rows.get(stalk_id)
		if row == null:
			row = HoldingRowScene.instantiate()
			_holdings_list.add_child(row)
			row.sell_requested.connect(_on_row_sell_requested)
			row.amount_changed.connect(_on_row_amount_changed)
			row.info_requested.connect(_on_row_info_requested)
			_holding_rows[stalk_id] = row
		_holdings_list.move_child(row, index)
		row.display(
			state.stalk_by_id(stalk_id), _context.held(stalk_id),
			MarketReadouts.year_move_percent(state, stalk_id),
			PerformanceReadouts.of_stalk(_context.player, state, stalk_id),
		)
		_context.prepare_holding(row, stalk_id)
	_holdings_none.visible = held_ids.is_empty()


## What the player holds: the order bought (`PlayerState.holdings` keeps it),
## then sorted by the clicked heading, ties and missing moves keeping it.
func _holdings_in_order(state: GameState) -> Array[StringName]:
	var bought: Array[StringName] = []
	var values: Array[Array] = []
	if _context.player != null:
		for stalk_id: StringName in _context.player.holdings:
			if _context.held(stalk_id) <= 0 or state.stalk_by_id(stalk_id) == null:
				continue
			bought.append(stalk_id)
			values.append([
				MarketReadouts.year_move_percent(state, stalk_id),
				String(state.stalk_by_id(stalk_id).definition.ticker),
				_context.held(stalk_id),
			])
	var ordered: Array[StringName] = []
	for index: int in _holding_sort.order(values):
		ordered.append(bought[index])
	return ordered


## The holdings' headings: SYM and HELD marked as every sorted heading is, and
## the move column by its own sprite - all three marks while unsorted, the
## large triangle in green for highest first, flipped and red for lowest.
func _show_holding_sort() -> void:
	_holdings_header.show_sort(_holding_sort.column, _holding_sort.descending)
	# Sorted by move, the sprite gives way to the sort mark every other
	# sorted heading carries (the owner, 2026-12-08).
	if _holding_sort.column == HOLDING_MOVE:
		_holdings_header.set_cell_icon(HOLDING_MOVE, null)
	else:
		_holdings_header.set_cell_icon(HOLDING_MOVE, MOVE_HEADING, Color.WHITE, false, MOVE_HEADING_AT)


# ------------------------------------------------------------- rankings

## The players, best first unless a heading has been clicked.
func _refresh_rankings(state: GameState) -> void:
	for child: Node in _ranking_list.get_children():
		_ranking_list.remove_child(child)
		child.queue_free()
	var ranked: Array[PlayerState] = []
	var values: Array[Array] = []
	for player_id: StringName in _ranking_order:
		var player: PlayerState = state.player_by_id(player_id)
		if player == null:
			continue
		ranked.append(player)
		values.append([player.display_name.to_lower(), player.net_worth])
	for index: int in _ranking_sort.order(values):
		var player: PlayerState = ranked[index]
		var row: SideRankingRow = RankingRowScene.instantiate()
		_ranking_list.add_child(row)
		row.display(
			player, player.id == _local_id, player.is_ready, player.id == _host_id,
			RankingHoldings.tooltip_section(state, player),
		)


# ----------------------------------------------------------------- desk

## Each strategy's return, best first unless a heading has been clicked.
func _refresh_desk(state: GameState) -> void:
	var returns: Dictionary[NpcStrategy.Value, float] = MarketReadouts.desk_returns(state)
	var best_first: Array[NpcStrategy.Value] = MarketReadouts.strategies_by_return(state)
	var values: Array[Array] = []
	for strategy: NpcStrategy.Value in best_first:
		values.append([_strategy_words(strategy), returns[strategy]])
	var order: Array[int] = _desk_sort.order(values)
	while _desk_rows.size() < order.size():
		var row: CellRow = CellRowScene.instantiate()
		_desk_list.add_child(row)
		row.configure([CAPTION_CHARS, VALUE_CHARS], [CellRow.LEFT, CellRow.RIGHT])
		_desk_rows.append(row)
	for index: int in order.size():
		var strategy: NpcStrategy.Value = best_first[order[index]]
		var row: CellRow = _desk_rows[index]
		row.show_as_line(index)
		row.set_texts([_strategy_words(strategy), Palette.format_percent_change(returns[strategy])])
		row.set_cell_colour(1, Palette.for_percent(returns[strategy]))
		row.set_cell_tooltip(0, TermTips.strategy(strategy))


func _strategy_words(strategy: NpcStrategy.Value) -> String:
	return Palette.sentence_case(NpcStrategy.name_of(strategy).to_lower())


## What the desk is short, most first unless a heading has been clicked.
func _refresh_short_interest(state: GameState) -> void:
	for child: Node in _short_list.get_children():
		_short_list.remove_child(child)
		child.queue_free()
	var shorted: Array[Array] = MarketReadouts.short_interest(state)
	_short_none.visible = shorted.is_empty()
	_short_header.visible = not shorted.is_empty()
	var values: Array[Array] = []
	for entry: Array in shorted:
		values.append([
			String(state.stalk_by_id(entry[0]).definition.ticker),
			MarketReadouts.short_interest_percent(state, entry[0]),
		])
	var order: Array[int] = _short_sort.order(values)
	for index: int in order.size():
		var entry: Array = shorted[order[index]]
		var stalk: StalkState = state.stalk_by_id(entry[0])
		var row: CellRow = CellRowScene.instantiate()
		_short_list.add_child(row)
		row.configure(_short_widths(), [CellRow.LEFT, CellRow.RIGHT])
		row.show_as_line(index)
		row.set_texts([String(stalk.definition.ticker), short_interest_words(state, entry[0])])
		row.set_cell_tooltip(0, stalk.definition.display_name)
		# Clicking the entry opens the company on the Company tab (D222).
		row.key = entry[0]
		row.set_clickable(true)
		row.pressed.connect(_on_short_row_pressed)
		row.set_cell_tooltip(1, "%d stalks sold short" % entry[1])


## What the desk said about last year, a desk at a time, in the order they
## acted. **A desk whose traders all said the very same line is one entry**,
## its role faint, "Contrarian", then the line (D442); any other desk is an
## entry per trader, its name faint, "A. Contrarian (Contrarian)", then its
## line. Each line is wrapped to the panel, every ticker in it a link to its
## company (`ChatterLine`), and a dark rule stands before each entry but the
## first. No chatter, no heading and no rule above it: an empty slot shows
## nothing (design §8.2).
##
## The chatter is the year's, so it is drawn once per year rather than on every
## broadcast, like the Market tab (D350).
func _refresh_chatter(state: GameState) -> void:
	var key: String = MarketTab.shown_key(state, &"")
	if key == _chatter_key:
		return
	_chatter_key = key
	for child: Node in _chatter_list.get_children():
		_chatter_list.remove_child(child)
		child.queue_free()
	var news: YearNews = NewsSelector.latest(state)
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	if news != null and latest != null and latest.desk != null:
		for members: Array[StringName] in desks_in_order(state, latest.desk.trader_ids):
			var first: NpcTraderState = state.market.desk.trader_by_id(members[0])
			if said_as_one(members, news.chatter):
				_add_chatter_entry(state, trader_role(first.definition), members[0], news, latest)
				continue
			for trader_id: StringName in members:
				if news.chatter.has(trader_id):
					var trader: NpcTraderState = state.market.desk.trader_by_id(trader_id)
					_add_chatter_entry(state, trader_caption(trader.definition), trader_id, news, latest)
	var lines: Array[ChatterLine] = chatter_line_nodes()
	if not lines.is_empty():
		# Room under the last line, so its underlined tickers stay clear of
		# the panel's frame (D442).
		lines[-1].keeps_bottom_gap = true
	var any: bool = _chatter_list.get_child_count() > 0
	_chatter_rule.visible = any
	_chatter_title.visible = any
	_chatter_list.visible = any


## `trader_ids` split into desks, one per strategy, each desk's traders in
## their order there, the desks in the order their first trader stands.
static func desks_in_order(state: GameState, trader_ids: Array[StringName]) -> Array[Array]:
	var desks: Array[Array] = []
	var by_strategy: Dictionary[NpcStrategy.Value, int] = {}
	for trader_id: StringName in trader_ids:
		var trader: NpcTraderState = state.market.desk.trader_by_id(trader_id)
		if trader == null:
			continue
		var strategy: NpcStrategy.Value = trader.strategy
		if not by_strategy.has(strategy):
			by_strategy[strategy] = desks.size()
			var members: Array[StringName] = []
			desks.append(members)
		desks[by_strategy[strategy]].append(trader_id)
	return desks


## Whether a desk said one thing (D442): two or more traders, every one of
## them with a line, and every line the same, word for word. A desk whose
## traders only bought different amounts of the same stalks says one thing;
## one that bought, where another of them only held, does not.
static func said_as_one(members: Array[StringName], chatter: Dictionary[StringName, String]) -> bool:
	if members.size() < 2:
		return false
	for trader_id: StringName in members:
		if not chatter.has(trader_id) or chatter[trader_id] != chatter[members[0]]:
			return false
	return true


## One entry: `caption`, faint, then `trader_id`'s line, its tickers links.
func _add_chatter_entry(
	state: GameState,
	caption_text: String,
	trader_id: StringName,
	news: YearNews,
	latest: EarningsYearResult,
) -> void:
	if _chatter_list.get_child_count() > 0:
		_chatter_list.add_child(Dividers.minor())
	var caption: Label = Label.new()
	caption.text = caption_text
	caption.theme_type_variation = &"TableNote"
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size.x = LINE_WIDTH
	_chatter_list.add_child(caption)
	var links: Dictionary[String, StringName] = {}
	var traded: Array[StringName] = latest.desk.traded_by(trader_id, true)
	traded.append_array(latest.desk.traded_by(trader_id, false))
	for stalk_id: StringName in traded:
		var row: StalkState = state.stalk_by_id(stalk_id)
		if row != null:
			links[row.definition.board_symbol()] = stalk_id
	var line: ChatterLine = ChatterLine.new()
	_chatter_list.add_child(line)
	line.show_line(news.chatter[trader_id], links, LINE_WIDTH)
	line.company_requested.connect(_on_chatter_line_company_requested)


# ------------------------------------------------------------ for tests

## The chatter as shown: caption, line, caption, line, the rules between them
## left out (`chatter_rule_count`). Empty when hidden.
func chatter_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	if not _chatter_list.visible:
		return lines
	for child: Node in _chatter_list.get_children():
		if child is Label:
			lines.append((child as Label).text)
		elif child is ChatterLine:
			lines.append((child as ChatterLine).words())
	return lines


## The chatter's lines, in order, captions left out.
func chatter_line_nodes() -> Array[ChatterLine]:
	var found: Array[ChatterLine] = []
	for child: Node in _chatter_list.get_children():
		if child is ChatterLine:
			found.append(child as ChatterLine)
	return found


## How many dark rules divide the chatter: one between each two entries.
func chatter_rule_count() -> int:
	var count: int = 0
	for child: Node in _chatter_list.get_children():
		if child is HSeparator and (child as HSeparator).theme_type_variation == Dividers.MINOR:
			count += 1
	return count


func holding_row(stalk_id: StringName) -> SideHoldingRow:
	return _holding_rows.get(stalk_id)


func holding_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for child: Node in _holdings_list.get_children():
		ids.append((child as SideHoldingRow).stalk_id())
	return ids


## The four heading lines, for tests.
func holdings_header() -> CellRow:
	return _holdings_header


func ranking_header() -> CellRow:
	return _ranking_header


func desk_header() -> CellRow:
	return _desk_header


func short_header() -> CellRow:
	return _short_header


## The desk's lines as rows, top to bottom. For tests.
func desk_rows() -> Array[CellRow]:
	return _desk_rows


## A money line by its caption cell's text, for tests: "CASH", "NET".
func money_row(caption: String) -> CellRow:
	for row: CellRow in _money_rows():
		if row.cell_text(0) == caption:
			return row
	return null


func ranking_row_count() -> int:
	return _ranking_list.get_child_count()


## The ranking row at `index`, best first. For tests.
func ranking_row(index: int) -> SideRankingRow:
	return _ranking_list.get_child(index)


func desk_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	for row: CellRow in _desk_rows:
		lines.append(row.line_text())
	return lines


## A trader as the desk and the Company tab name it: its name, then its desk
## role in brackets, "A. Value (Value)" (the owner's format, decisions.md
## D255). The role is the strategy as the DESK page writes it.
static func trader_caption(trader: NpcTraderDefinition) -> String:
	return "%s (%s)" % [trader.display_name, trader_role(trader)]


## A trader's desk role alone, as `trader_caption` writes it: "Contrarian".
static func trader_role(trader: NpcTraderDefinition) -> String:
	return Palette.sentence_case(NpcStrategy.name_of(trader.strategy).to_lower())


## A company's short interest as the desk and the Company tab show it: the
## percent of its shares sold short, then FLAGGED or SQUEEZED (D213).
static func short_interest_words(state: GameState, company_id: StringName) -> String:
	var words: String = Palette.format_percent(MarketReadouts.short_interest_percent(state, company_id))
	match MarketReadouts.short_status(state, company_id):
		MarketReadouts.ShortStatus.FLAGGED:
			words += " FLAGGED"
		MarketReadouts.ShortStatus.SQUEEZED:
			words += " SQUEEZED"
	return words


func short_interest_rows() -> Array[CellRow]:
	var rows: Array[CellRow] = []
	for child: Node in _short_list.get_children():
		rows.append(child as CellRow)
	return rows


func short_interest_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	for child: Node in _short_list.get_children():
		lines.append((child as CellRow).line_text())
	return lines


func cash_text() -> String:
	return _cash_row.cell_text(1)


# ------------------------------------------------------------- handlers

func _on_row_sell_requested(stalk_id: StringName, shares: int) -> void:
	sell_requested.emit(stalk_id, shares)


func _on_row_amount_changed(stalk_id: StringName, _shares: int) -> void:
	var row: SideHoldingRow = _holding_rows.get(stalk_id)
	if row != null and _context != null:
		_context.check_holding(row, stalk_id)


func _on_row_info_requested(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)


func _on_repay_amount_changed(_text: String) -> void:
	_validate_repay()


## Enter in the box does what PAY does, when PAY would.
func _on_repay_amount_submitted(_text: String) -> void:
	_validate_repay()
	if not _repay_button.disabled:
		_on_repay_button_pressed()


## Asks once and empties the box: the year's state comes back through refresh,
## and a refusal is shown on the message line.
func _on_repay_button_pressed() -> void:
	var amount: int = _repay_field.text.strip_edges().to_int()
	_repay_field.text = ""
	_validate_repay()
	repay_requested.emit(amount)


func _on_short_row_pressed(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)


## A ticker in the chatter was clicked: its company, on the Company tab (D442).
func _on_chatter_line_company_requested(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)


func _on_holdings_header_cell_pressed(index: int) -> void:
	_holding_sort.press(index)
	_show_holding_sort()
	if _context != null:
		_refresh_holdings(_context.state)


func _on_ranking_header_cell_pressed(index: int) -> void:
	_ranking_sort.press(index)
	_ranking_header.show_sort(_ranking_sort.column, _ranking_sort.descending)
	if _context != null:
		_refresh_rankings(_context.state)


func _on_desk_header_cell_pressed(index: int) -> void:
	_desk_sort.press(index)
	_desk_header.show_sort(_desk_sort.column, _desk_sort.descending)
	if _context != null:
		_refresh_desk(_context.state)


func _on_short_header_cell_pressed(index: int) -> void:
	_short_sort.press(index)
	_short_header.show_sort(_short_sort.column, _short_sort.descending)
	if _context != null:
		_refresh_short_interest(_context.state)
