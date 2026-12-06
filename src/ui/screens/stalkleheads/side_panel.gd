class_name SidePanel
extends ScrollContainer
## The StalkleHeads tabs' right-hand panel: **HOLDINGS** (cash, net worth, any
## loan, and every company you hold, with a box and SELL), **RANKINGS**, and
## **THE DESK** (each NPC strategy's return, short interest, and each trader's
## chatter about last year, when it has any - phase S8). One page at a
## time; `MarketTabs` owns the three buttons that choose it, whether the panel
## shows at all, and the bright frame that sets it apart from the tab beneath
## (decisions.md D183, D184).
##
## On the desk page a bright rule divides THE DESK, SHORT INTEREST and CHATTER,
## and a dark one each trader's chatter from the next (`Dividers`, D254).
##
## Asked for after the first play test: HELD on the board alone made a player
## hunt for what they owned. The base game lists your stalks beside the board,
## and this does the same **with the base game's own row** (`HoldingRow`, made
## compact: ticker for name, no ALL), so it looks and sells the same way.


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

## The panel's width in characters: a compact `HoldingRow` - ticker, count, box
## and SELL - with room for the scroll bar.
const WIDTH_CHARS: int = 26

## The two-column lines (cash, the desk, short interest), in characters.
const CAPTION_CHARS: int = 12
const VALUE_CHARS: int = 12

## The short interest list's ticker column: narrower than a caption, so the
## percent and its FLAGGED or SQUEEZED fit beside it.
const SHORT_TICKER_CHARS: int = 7

## The width chatter wraps at: the two columns above it.
const CHATTER_WIDTH: int = (CAPTION_CHARS + VALUE_CHARS) * CellRow.CELL_WIDTH

const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")
const HoldingRowScene: PackedScene = preload("res://src/ui/widgets/holding_row.tscn")
const RankingRowScene: PackedScene = preload("res://src/ui/widgets/ranking_row.tscn")


var _page: Page = Page.HOLDINGS
var _pages: Dictionary[Page, Control] = {}
var _holding_rows: Dictionary[StringName, HoldingRow] = {}
var _desk_rows: Array[CellRow] = []
var _context: TradeContext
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
@onready var _repay_row: HBoxContainer = %RepayRow
@onready var _repay_field: LineEdit = %RepayAmount
@onready var _repay_button: Button = %RepayButton
@onready var _holdings_header: HoldingRow = %HoldingsHeader
@onready var _holdings_list: VBoxContainer = %HoldingsList
@onready var _holdings_none: Label = %HoldingsNone
@onready var _ranking_list: VBoxContainer = %RankingList
@onready var _desk_title: Label = %DeskTitle
@onready var _desk_list: VBoxContainer = %DeskList
@onready var _short_title: Label = %ShortTitle
@onready var _short_none: Label = %ShortNone
@onready var _short_list: VBoxContainer = %ShortList
@onready var _chatter_rule: HSeparator = %ChatterRule
@onready var _chatter_title: Label = %ChatterTitle
@onready var _chatter_list: VBoxContainer = %ChatterList


func _ready() -> void:
	custom_minimum_size.x = WIDTH_CHARS * CellRow.CELL_WIDTH
	_pages = {
		Page.HOLDINGS: _holdings_page,
		Page.RANKINGS: _rankings_page,
		Page.DESK: _desk_page,
	}
	for row: CellRow in _money_rows():
		row.configure([CAPTION_CHARS, VALUE_CHARS], [CellRow.LEFT, CellRow.RIGHT])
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
	_holdings_header.set_compact()
	_holdings_header.configure_as_header()
	_repay_field.text_changed.connect(_on_repay_amount_changed)
	_repay_field.text_submitted.connect(_on_repay_amount_submitted)
	_repay_button.pressed.connect(_on_repay_button_pressed)
	_desk_title.tooltip_text = TermTips.fit(TermTips.DESK)
	_short_title.tooltip_text = TermTips.fit(TermTips.short_interest())
	_chatter_title.tooltip_text = TermTips.fit(TermTips.NPC_CHATTER)
	show_page(Page.HOLDINGS)


func show_page(page: Page) -> void:
	_page = page
	for each: Page in _pages:
		_pages[each].visible = each == page


func current_page() -> Page:
	return _page


## Redraws all three pages. `board_order` is the Exchange's row order, which
## the holdings follow.
func refresh(
	context: TradeContext,
	board_order: Array[StringName],
	ranking_order: Array[StringName],
	local_id: StringName,
	host_id: StringName,
) -> void:
	_context = context
	var state: GameState = context.state
	var player: PlayerState = context.player
	if player != null:
		_cash_row.set_cell(1, Palette.format_money(player.cash))
		_net_row.set_cell(1, Palette.format_money(player.net_worth))
		_loan_row.visible = player.owes() > 0
		_loan_row.set_cell(1, Palette.format_money(player.owes()))
		_refresh_margin(state, player)
	_refresh_holdings(state, board_order)
	_refresh_rankings(state, ranking_order, local_id, host_id)
	_refresh_desk(state)
	_refresh_short_interest(state)
	_refresh_chatter(state)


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
	_stalks_row.set_cell(1, Palette.format_money(TradeRules.holdings_value(player, state)))
	_repay_row.visible = _equity_row.visible
	_refresh_repay(player)
	if not margin_on:
		_loan_row.set_cell(0, "LOAN")
		_loan_row.set_cell_tooltip(0, "")
		return
	_loan_row.set_cell(0, "MARGIN OWED")
	_loan_row.set_cell_tooltip(0, TermTips.MARGIN_OWED)
	_power_row.set_cell(1, Palette.format_money(MarginRules.buying_power(player, state)))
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
func repay_row() -> HBoxContainer:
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
	for row: HoldingRow in _holding_rows.values():
		row.clear_amount()


# ------------------------------------------------------------- holdings

func _refresh_holdings(state: GameState, board_order: Array[StringName]) -> void:
	var held_ids: Array[StringName] = []
	for stalk_id: StringName in board_order:
		if _context.held(stalk_id) > 0:
			held_ids.append(stalk_id)
	for stalk_id: StringName in _holding_rows.keys():
		if not held_ids.has(stalk_id):
			var gone: HoldingRow = _holding_rows[stalk_id]
			_holding_rows.erase(stalk_id)
			_holdings_list.remove_child(gone)
			gone.queue_free()
	for index: int in held_ids.size():
		var stalk_id: StringName = held_ids[index]
		var row: HoldingRow = _holding_rows.get(stalk_id)
		if row == null:
			row = HoldingRowScene.instantiate()
			_holdings_list.add_child(row)
			row.set_compact()
			row.sell_requested.connect(_on_row_sell_requested)
			row.amount_changed.connect(_on_row_amount_changed)
			row.info_requested.connect(_on_row_info_requested)
			_holding_rows[stalk_id] = row
		_holdings_list.move_child(row, index)
		row.display(
			state.stalk_by_id(stalk_id), _context.held(stalk_id),
			MarketReadouts.year_move_percent(state, stalk_id),
		)
		_context.prepare_holding(row, stalk_id)
	_holdings_none.visible = held_ids.is_empty()


# ------------------------------------------------------------- rankings

func _refresh_rankings(
	state: GameState,
	ranking_order: Array[StringName],
	local_id: StringName,
	host_id: StringName,
) -> void:
	for child: Node in _ranking_list.get_children():
		_ranking_list.remove_child(child)
		child.queue_free()
	for player_id: StringName in ranking_order:
		var ranked: PlayerState = state.player_by_id(player_id)
		if ranked == null:
			continue
		var row: RankingRow = RankingRowScene.instantiate()
		_ranking_list.add_child(row)
		row.display(
			ranked, ranked.id == local_id, ranked.is_ready, ranked.id == host_id,
			RankingHoldings.tooltip_section(state, ranked),
		)


# ----------------------------------------------------------------- desk

func _refresh_desk(state: GameState) -> void:
	var returns: Dictionary[NpcStrategy.Value, float] = MarketReadouts.desk_returns(state)
	var order: Array[NpcStrategy.Value] = MarketReadouts.strategies_by_return(state)
	while _desk_rows.size() < order.size():
		var row: CellRow = CellRowScene.instantiate()
		_desk_list.add_child(row)
		row.configure([CAPTION_CHARS, VALUE_CHARS], [CellRow.LEFT, CellRow.RIGHT])
		_desk_rows.append(row)
	for index: int in order.size():
		var strategy: NpcStrategy.Value = order[index]
		var row: CellRow = _desk_rows[index]
		row.set_texts([Palette.sentence_case(NpcStrategy.name_of(strategy).to_lower()), Palette.format_percent_change(returns[strategy])])
		row.set_cell_colour(1, Palette.for_percent(returns[strategy]))
		row.set_cell_tooltip(0, TermTips.strategy(strategy))


func _refresh_short_interest(state: GameState) -> void:
	for child: Node in _short_list.get_children():
		_short_list.remove_child(child)
		child.queue_free()
	var shorted: Array[Array] = MarketReadouts.short_interest(state)
	_short_none.visible = shorted.is_empty()
	for entry: Array in shorted:
		var stalk: StalkState = state.stalk_by_id(entry[0])
		var row: CellRow = CellRowScene.instantiate()
		_short_list.add_child(row)
		row.configure([SHORT_TICKER_CHARS, CAPTION_CHARS + VALUE_CHARS - SHORT_TICKER_CHARS], [CellRow.LEFT, CellRow.RIGHT])
		row.set_texts([String(stalk.definition.ticker), short_interest_words(state, entry[0])])
		row.set_cell_tooltip(0, stalk.definition.display_name)
		# Clicking the entry opens the company on the Company tab (D222).
		row.key = entry[0]
		row.set_clickable(true)
		row.pressed.connect(_on_short_row_pressed)
		row.set_cell_tooltip(1, "%d shares sold short" % entry[1])


## Each trader that said something about last year, in the order they acted:
## its name, faint, then the line, wrapped to the panel, and a dark rule
## before the next trader's name. No chatter, no heading and no rule above it:
## an empty slot shows nothing (design §8.2).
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
		for trader_id: StringName in latest.desk.trader_ids:
			if not news.chatter.has(trader_id):
				continue
			var trader: NpcTraderState = state.market.desk.trader_by_id(trader_id)
			if _chatter_list.get_child_count() > 0:
				_chatter_list.add_child(Dividers.minor())
			var caption: Label = Label.new()
			caption.text = trader_caption(trader.definition)
			caption.theme_type_variation = &"Faint"
			caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			caption.custom_minimum_size.x = CHATTER_WIDTH
			_chatter_list.add_child(caption)
			var line: Label = Label.new()
			line.text = news.chatter[trader_id]
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.custom_minimum_size.x = CHATTER_WIDTH
			_chatter_list.add_child(line)
	var any: bool = _chatter_list.get_child_count() > 0
	_chatter_rule.visible = any
	_chatter_title.visible = any
	_chatter_list.visible = any


# ------------------------------------------------------------ for tests

## The chatter as shown: name, line, name, line, the rules between them left
## out (`chatter_rule_count`). Empty when hidden.
func chatter_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	if not _chatter_list.visible:
		return lines
	for child: Node in _chatter_list.get_children():
		if child is Label:
			lines.append((child as Label).text)
	return lines


## How many dark rules divide the chatter: one between each two traders.
func chatter_rule_count() -> int:
	var count: int = 0
	for child: Node in _chatter_list.get_children():
		if child is HSeparator and (child as HSeparator).theme_type_variation == Dividers.MINOR:
			count += 1
	return count


func holding_row(stalk_id: StringName) -> HoldingRow:
	return _holding_rows.get(stalk_id)


func holding_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for child: Node in _holdings_list.get_children():
		ids.append((child as HoldingRow).stalk_id())
	return ids


func ranking_row_count() -> int:
	return _ranking_list.get_child_count()


## The ranking row at `index`, best first. For tests.
func ranking_row(index: int) -> RankingRow:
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
	var row: HoldingRow = _holding_rows.get(stalk_id)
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
