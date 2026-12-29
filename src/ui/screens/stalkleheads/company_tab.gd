class_name CompanyTab
extends VBoxContainer
## Tab 4 of a StalkleHeads match: one company in depth
## (docs/stalkleheads-design.md §7.5). Opened by clicking its row on the
## Exchange, the gesture the base game's details panel already uses
## (decisions.md D103). `<` and `>` step through the companies in the match's
## own order, which does not follow the board's sort; **COMPANIES** opens a list
## of them all over the tab, to jump straight to one (decisions.md D184).
##
## What it shows:
##
## - the name, industry and **earnings regime, named** - "SLOWING, 2nd year"
##   (§14 q8) - and the description;
## - **five years of earnings**: revenue, expenses, profit, margin, earnings per
##   share, price and P/E, with a mark under a year it split - or, chosen with
##   the buttons above it, **a chart** of the whole match: the price as candles,
##   revenue and profit, the margin, earnings and dividend per share, or the
##   P/E against its industry's (decisions.md D188). Each year on a chart is
##   as wide as it would be with the whole match drawn, up to
##   `CHART_YEARS_AT_MOST` years, so a chart grows rightward year by year
##   instead of stretching its first years across the width (D264);
## - **why the price moved** - the ledger widget, every point attributed;
## - its earnings yield against BERRY BONDS' rate;
## - **its news** (phase S8, design §8): the year's earnings commentary on it,
##   then any current whisper about it or its industry, each with its source
##   (§8.4, decisions.md D205), as `NewsSelector` chose them. No news, no NEWS
##   heading: an empty slot shows nothing (§8.2);
## - **who holds it**: the players, by name only (D103), and the NPC traders who
##   traded it last year, **each by name** (§14 q11), each with what it said
##   about it (its chatter, faint, under its line), and short interest.
##
## Beside the name line: how many shares you hold (HELD, as the board says
## it), and a trade box.
##
## **The title line is pinned**: COMPANIES, `<`, the name and `>` stay at the
## top while everything under them scrolls, so a long NPC table never hides
## which company it is about (decisions.md D185).
##
## **Bright rules divide its sections** (decisions.md D254): under the title
## line; under the name line and description; under the earnings, the ledger
## and the yield; under NEWS (inside its section, so it goes when NEWS does);
## then the investors and the NPC table. In the NPC table a dark rule divides
## each trader, with its chatter, from the next (`Dividers`).
##
## **The index fund has a page of its own** (decisions.md D406), built as the
## bond's is. TABLE: its price, its move and its dividend in each of the last
## five years. PRICE: its price as a line over the whole match, the line the
## Market tab draws. Beside it THE PRICE: last year's, this year's and the
## change (`LedgerWidget.show_fund_price`). Under them COMPANIES IN THE FUND:
## every living company by ticker, its share of the fund and its price.
##
## **A failed company's page stops at the year it failed** (decisions.md D405):
## its name reads "- BANKRUPT" in the Theme's red heading, it has no trade box,
## and its table, charts and ledger are that year's in every later year.
##
## **The bond has a page of its own** (decisions.md D403). Where a company has
## its earnings: the rate BERRY BONDS paid in each of the last five years as a
## grid, or with the RATE button as a line over the whole match. Where a
## company has "why the price moved": last year's rate, this year's and the
## change (`LedgerWidget.show_rate`). It has no yield line and no news.


## `<` or `>` was pressed. The host holds the state, so it redraws.
signal company_changed(stalk_id: StringName)

## COMPANIES was pressed: show or hide the list of companies.
signal picker_requested

signal buy_requested(stalk_id: StringName, shares: int)
signal sell_requested(stalk_id: StringName, shares: int)


const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")
const WhisperRowScene: PackedScene = preload("res://src/ui/widgets/whisper_row.tscn")

## The heading over the whispers in NEWS, as on the Market tab.
const WHISPERS_HEADING: String = "WHISPERS FROM THE AVENUE"

## The earnings table: a caption column, then one column per year.
##
## It is drawn as a grid (D307): every cell has one character of padding each
## side and a dark line on its right and bottom (`GridCell`), and every other
## line has a stripe behind it (`GridRowStripe`). So a width here is the text
## plus two: a year column holds seven characters, "Year 20" or a
## seven-figure revenue, and the caption column holds "Earnings/share".
const YEARS_SHOWN: int = 5
const CAPTION_CHARS: int = 16
const YEAR_CHARS: int = 9

const SPLIT_MARK: String = "^split"

## The earnings grid's line styles (D307): the year line, closed on top and
## left; then the figures, plain and striped by turns, closed on the left.
const GRID_HEAD: StringName = &"GridHead"
const GRID_ROW: StringName = &"GridRow"
const GRID_ROW_STRIPE: StringName = &"GridRowStripe"

## What the earnings area shows: the table, or one of the charts.
## `RATE` is the bond's only chart; the other five are a company's.
enum View { TABLE, PRICE, SALES, MARGIN, PER_SHARE, PE, RATE }

const VIEW_CAPTIONS: Dictionary[View, String] = {
	View.TABLE: "TABLE",
	View.PRICE: "PRICE",
	View.SALES: "SALES",
	View.MARGIN: "MARGIN",
	View.PER_SHARE: "PER SHARE",
	View.PE: "P/E",
	View.RATE: "RATE",
}

const VIEW_TIPS: Dictionary[View, String] = {
	View.TABLE: "The last five years of earnings, as figures.",
	View.PRICE: "The price each year as a candle, from where it opened to where it closed: green if it rose, red if it fell. Adjusted for splits.",
	View.SALES: "Revenue and profit each year.",
	View.MARGIN: "Profit as a percentage of revenue, each year.",
	View.PER_SHARE: "Earnings per share and dividend per share each year. Adjusted for splits.",
	View.PE: "This company's P/E each year, against its industry's average.",
	View.RATE: "The rate BERRY BONDS paid each year.",
}

## The TABLE button's tooltip on the bond's page.
const BOND_TABLE_TIP: String = "The rate BERRY BONDS paid in each of the last five years."

## The index fund's page (D406): its grid's lines and their tooltips, and
## its chart's tooltip.
const FUND_HEADING: String = "MY MUTUALS"
const FUND_LINE_CAPTIONS: Array[String] = ["Price", "Change", "Dividend"]
const FUND_LINE_TIPS: Array[String] = [
	"The fund's price at the end of the year.",
	"How far the price moved that year.",
	"Dollars paid that year for every stalk held.",
]
const FUND_TABLE_TIP: String = "The fund's price, its move and its dividend in each of the last five years."
const FUND_CHART_TIP: String = "The fund's price at the end of each year. Adjusted for splits."

## COMPANIES IN THE FUND's columns (D406), in characters: the company's
## ticker under SYM, 6 wide as in the company list, its share of the fund, and
## its price. The ticker and not the name, at the owner's word.
const FUND_LIST_CHARS: Array[int] = [6, ACTION_CHARS, POSITION_CHARS]
const FUND_LIST_CAPTIONS: Array[String] = ["SYM", "SHARE", "PRICE"]
## COMPANIES IN THE FUND's columns (D408): all three sort.
const FUND_LIST_SYM: int = 0
const FUND_LIST_SHARE: int = 1
const FUND_LIST_PRICE: int = 2
const FUND_SHARE_TIP: String = "How much of the fund this company is: its price times its shares, out of every company's."

## A failed company's name on its page (D405), and the Theme looks of a
## living and a failed company's name.
const FAILED_NAME: String = "%s - BANKRUPT"
const NAME_STYLE: StringName = &"SubHeading"
const FAILED_NAME_STYLE: StringName = &"DangerHeading"

## The bond's page (D403): the grid's heading and its two lines.
const BOND_HEADING: String = "BERRY BONDS"
const BOND_LINE_CAPTIONS: Array[String] = ["Rate", "Paid/stalk"]
const BOND_LINE_TIPS: Array[String] = [
	"What BERRY BONDS paid that year, as a percentage of its price.",
	"Dollars paid that year for every stalk held.",
]

## The charts take the table's place, so they take its width: the caption
## column and five year columns. Their height is the table's, measured once its
## rows exist, so switching between them moves nothing below (manual-testing.md
## K2).
const CHART_WIDTH: int = (CAPTION_CHARS + YEARS_SHOWN * YEAR_CHARS) * 6

## How wide a year is on the charts (D264): as if the chart held the whole
## match, but never narrower than this many years would make it, so year 1 of
## a forty-year match is not a sliver. A match longer than this widens the
## chart's years again once it has played more than this many.
const CHART_YEARS_AT_MOST: int = 20

## Shown instead of the price chart before a year has been played.
const NO_YEARS_YET: String = "Charts start once a year has been played."

enum Line { REVENUE, EXPENSES, PROFIT, MARGIN, EPS, PRICE, PE }

const LINE_CAPTIONS: Dictionary[Line, String] = {
	Line.REVENUE: "Revenue",
	Line.EXPENSES: "Expenses",
	Line.PROFIT: "Profit",
	Line.MARGIN: "Margin",
	Line.EPS: "Earnings/share",
	Line.PRICE: "Price",
	Line.PE: "P/E",
}

## NPC ACTIVITY's columns, in characters: the trader's name, what it did last
## year, and what it holds now. Fixed widths rather than a name column that
## takes the rest of the line, so the three sit together and read across
## (manual-testing.md G3). 30 holds the longest placeholder name; a longer one
## is clipped and shown whole in its tooltip.
const TRADER_CHARS: int = 30
const ACTION_CHARS: int = 10
const POSITION_CHARS: int = 10

## NPC ACTIVITY's sortable columns.
const ACTIVITY_TRADER: int = 0
const ACTIVITY_NOW: int = 2

## Puts a trader's chatter under its name rather than level with it.
const CHATTER_INDENT: String = "  "

## The least width a whisper's words wrap at, beside its source column.
const WHISPER_TEXT_WIDTH: int = CHART_WIDTH - 90

## The line under the name: ticker, industry, then the regime phrase.
const IDENTITY_WIDTHS: Array[int] = [6, 20, 0]

## What each line of the earnings table means (`TermTips`).
const LINE_TIPS: Dictionary[Line, String] = {
	Line.REVENUE: TermTips.REVENUE,
	Line.EXPENSES: TermTips.EXPENSES,
	Line.PROFIT: TermTips.PROFIT,
	Line.MARGIN: TermTips.MARGIN,
	Line.EPS: TermTips.EPS,
	Line.PRICE: TermTips.PRICE,
	Line.PE: TermTips.PE,
}


## The board row on show. Presentation only.
var _stalk_id: StringName = &""
var _company_ids: Array[StringName] = []

var _year_row: CellRow
var _lines: Dictionary[Line, CellRow] = {}
var _split_row: CellRow
## The bond's two lines of the grid, hidden on every other page.
var _bond_lines: Array[CellRow] = []
var _fund_lines: Array[CellRow] = []
var _context: TradeContext

## What NPC ACTIVITY is sorted by. Presentation only.
var _activity_sort: TableSort = TableSort.new([ACTIVITY_NOW])
## What COMPANIES IN THE FUND is sorted by (D408): the largest share first
## until a heading is clicked. Presentation only.
var _fund_sort: TableSort = TableSort.new([FUND_LIST_SHARE, FUND_LIST_PRICE])
var _view: View = View.TABLE
var _view_buttons: Dictionary[View, Button] = {}

@onready var _pick: Button = %PickButton
@onready var _previous: Button = %PreviousButton
@onready var _next: Button = %NextButton
@onready var _name: Label = %CompanyName
@onready var _identity: CellRow = %Identity
@onready var _held_label: Label = %HeldLabel
@onready var _trade: TradeBox = %Trade
@onready var _description: Label = %Description
@onready var _views: HBoxContainer = %Views
@onready var _earnings: VBoxContainer = %Earnings
@onready var _chart: DrawnChart = %CompanyChart
@onready var _ledger: LedgerWidget = %Ledger
@onready var _yield: Label = %YieldLine
@onready var _investors: Label = %Investors
@onready var _activity: VBoxContainer = %Activity
@onready var _short_line: Label = %ShortLine
@onready var _news_section: VBoxContainer = %NewsSection
@onready var _fund_section: VBoxContainer = %FundSection
@onready var _fund_companies: VBoxContainer = %FundCompanies
@onready var _company_news: VBoxContainer = %CompanyNews


func _ready() -> void:
	_pick.pressed.connect(_on_pick_pressed)
	_previous.pressed.connect(_on_previous_pressed)
	_next.pressed.connect(_on_next_pressed)
	_identity.configure(IDENTITY_WIDTHS)
	_identity.set_cell_variation(0, &"Faint")
	_identity.set_cell_variation(1, &"Faint")
	_identity.set_cell_tooltip(2, TermTips.REGIME)
	_yield.mouse_filter = Control.MOUSE_FILTER_PASS
	_yield.tooltip_text = TermTips.fit(TermTips.EARNINGS_YIELD)
	_trade.buy_requested.connect(_on_trade_buy_requested)
	_trade.sell_requested.connect(_on_trade_sell_requested)
	_trade.amount_changed.connect(_on_trade_amount_changed)
	# The description has no line limit: this tab is the only place it is
	# shown, so it grows and pushes the rest down (manual-testing.md H2).

	var widths: Array[int] = [CAPTION_CHARS]
	var aligns: Array[int] = [CellRow.LEFT]
	for _year: int in YEARS_SHOWN:
		widths.append(YEAR_CHARS)
		aligns.append(CellRow.RIGHT)
	_year_row = _add_earnings_row(widths, aligns)
	_year_row.set_cell(0, "EARNINGS")
	_year_row.set_framed(GRID_HEAD)
	_year_row.set_row_variation(&"GridCellFaint")
	_year_row.set_cell_variation(0, &"GridCellHeading")
	for line: Line in LINE_CAPTIONS:
		var row: CellRow = _add_earnings_row(widths, aligns)
		row.set_cell(0, LINE_CAPTIONS[line])
		row.set_framed(grid_row_style(_lines.size()))
		row.set_row_variation(&"GridCell")
		row.set_cell_variation(0, &"GridCellFaint")
		row.set_cell_tooltip(0, LINE_TIPS[line])
		_lines[line] = row
	for index: int in BOND_LINE_CAPTIONS.size():
		var bond_row: CellRow = _add_earnings_row(widths, aligns)
		bond_row.set_cell(0, BOND_LINE_CAPTIONS[index])
		bond_row.set_framed(grid_row_style(index))
		bond_row.set_row_variation(&"GridCell")
		bond_row.set_cell_variation(0, &"GridCellFaint")
		bond_row.set_cell_tooltip(0, BOND_LINE_TIPS[index])
		# Hidden before the chart is sized, so the chart is a company table tall.
		bond_row.visible = false
		_bond_lines.append(bond_row)
	for index: int in FUND_LINE_CAPTIONS.size():
		var fund_row: CellRow = _add_earnings_row(widths, aligns)
		fund_row.set_cell(0, FUND_LINE_CAPTIONS[index])
		fund_row.set_framed(grid_row_style(index))
		fund_row.set_row_variation(&"GridCell")
		fund_row.set_cell_variation(0, &"GridCellFaint")
		fund_row.set_cell_tooltip(0, FUND_LINE_TIPS[index])
		fund_row.visible = false
		_fund_lines.append(fund_row)
	# Under the grid, not in it: padded the same so a mark sits under its year.
	_split_row = _add_earnings_row(widths, aligns)
	_split_row.set_row_variation(&"GridCellPadded")

	_chart.custom_minimum_size = Vector2(CHART_WIDTH, _earnings.get_combined_minimum_size().y)
	_chart.set_text_axes(true)
	var group: ButtonGroup = ButtonGroup.new()
	for view: View in VIEW_CAPTIONS:
		var button: Button = Button.new()
		button.text = VIEW_CAPTIONS[view]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = TermTips.fit(VIEW_TIPS[view])
		button.pressed.connect(_on_view_button_pressed.bind(view))
		_views.add_child(button)
		_view_buttons[view] = button
	_view_buttons[View.TABLE].set_pressed_no_signal(true)
	_line_up_chart_with_ledger()


## The company to show, drawn at the next refresh.
func show_company(stalk_id: StringName) -> void:
	_stalk_id = stalk_id


func clear_amount() -> void:
	_trade.clear_amount()


func refresh(context: TradeContext) -> void:
	_context = context
	var state: GameState = context.state
	_company_ids.clear()
	for row: StalkState in state.stalks:
		_company_ids.append(row.id)
	if _stalk_id.is_empty() or not _company_ids.has(_stalk_id):
		if _company_ids.is_empty():
			return
		_stalk_id = _company_ids[0]

	var stalk: StalkState = state.stalk_by_id(_stalk_id)
	var company: CompanyState = state.market.company_by_id(_stalk_id)
	# A failed company's page (D405): its name says so, in the Theme's red
	# heading; it cannot be traded, so the trade box is gone; and its table,
	# charts and ledger stop at the year it failed.
	var failed_year: int = MarketReadouts.failed_in_year(state, _stalk_id)
	var has_failed: bool = failed_year >= 0
	_name.text = stalk.definition.display_name
	_name.theme_type_variation = NAME_STYLE
	if has_failed:
		_name.text = FAILED_NAME % stalk.definition.display_name
		_name.theme_type_variation = FAILED_NAME_STYLE
	_name.tooltip_text = TermTips.fit(_name.text)
	_description.text = stalk.definition.description
	_held_label.text = "HELD %d " % context.held(_stalk_id)
	_trade.visible = not has_failed
	# The line keeps the trade box's height, so nothing below it moves.
	_held_label.custom_minimum_size.y = _trade.get_combined_minimum_size().y if has_failed else 0.0
	context.prepare(_trade, _stalk_id)

	var is_bond: bool = _stalk_id == EarningsMarket.BOND_ID
	var is_fund: bool = _stalk_id == EarningsMarket.INDEX_ID
	var view: View = _view_in_use()
	_views.visible = true
	for each: View in _view_buttons:
		_view_buttons[each].visible = _page_has(each)
		_view_buttons[each].set_pressed_no_signal(each == view)
	var table_tip: String = VIEW_TIPS[View.TABLE]
	var price_tip: String = VIEW_TIPS[View.PRICE]
	var heading: String = "EARNINGS"
	if is_bond:
		table_tip = BOND_TABLE_TIP
		heading = BOND_HEADING
	elif is_fund:
		table_tip = FUND_TABLE_TIP
		price_tip = FUND_CHART_TIP
		heading = FUND_HEADING
	_view_buttons[View.TABLE].tooltip_text = TermTips.fit(table_tip)
	_view_buttons[View.PRICE].tooltip_text = TermTips.fit(price_tip)
	_earnings.visible = view == View.TABLE
	_chart.visible = view != View.TABLE
	for line: Line in _lines:
		_lines[line].visible = not is_bond and not is_fund
	for bond_row: CellRow in _bond_lines:
		bond_row.visible = is_bond
	for fund_row: CellRow in _fund_lines:
		fund_row.visible = is_fund
	_year_row.set_cell(0, heading)
	# The bond's and the fund's tables are short: they keep the chart's height,
	# so choosing a chart moves nothing below.
	_earnings.custom_minimum_size.y = _chart.custom_minimum_size.y if is_bond or is_fund else 0.0
	if is_bond:
		_identity.set_texts([String(stalk.definition.ticker), "", ""])
		_identity.set_cell_tooltip(2, TermTips.REGIME)
		_show_bond(state)
		_yield.text = ""
	elif is_fund:
		_identity.set_texts([String(stalk.definition.ticker), "", ""])
		_identity.set_cell_tooltip(2, TermTips.REGIME)
		_show_fund(state)
		_yield.text = ""
	elif company == null:
		_identity.set_texts([String(stalk.definition.ticker), "", ""])
		_identity.set_cell_tooltip(2, TermTips.REGIME)
		_show_no_earnings()
		_ledger.show_nothing()
		_yield.text = ""
	else:
		var industry: IndustryState = state.market.industry_by_id(company.profile.industry)
		var industry_name: String = ""
		if industry != null:
			industry_name = industry.definition.display_name
		var regime: String = MarketReadouts.regime_caption(state, company)
		_identity.set_texts([String(stalk.definition.ticker), industry_name, regime])
		# A failed company has no regime label, so it gets no DISTRESS lines.
		var in_distress: bool = company.regime == EarningsRegime.Value.DISTRESS and not regime.is_empty()
		_identity.set_cell_tooltip(2, TermTips.regime(in_distress))
		_show_earnings(state, company, failed_year)
		_show_chart(state, company, failed_year)
		var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
		if has_failed:
			latest = MarketReadouts.result_for_year(state, failed_year)
		var ledger: PriceLedger = null
		if latest != null:
			ledger = latest.ledger_for(_stalk_id)
		_ledger.show_ledger(ledger)
		_yield.text = "Earnings yield %s  against BERRY BONDS at %s" % [
			Palette.format_percent_decimal(MarketReadouts.earnings_yield_percent(state, company)),
			Palette.format_percent_decimal(MarketReadouts.risk_free_percent(state)),
		]

	_show_news(state)
	_show_fund_companies(state, is_fund)
	_show_investors(state, stalk)
	_show_activity(state, stalk, company)


# ------------------------------------------------------------- earnings

## How many years the charts are laid out for (D264): the match's length, at
## most `CHART_YEARS_AT_MOST`.
static func chart_span_years(state: GameState) -> int:
	if state.settings == null:
		return 0
	return mini(state.settings.max_years, CHART_YEARS_AT_MOST)


## The style of the earnings grid's figure line at `index` (0 is Revenue):
## every second line is striped, starting with the second.
static func grid_row_style(index: int) -> StringName:
	if index % 2 == 1:
		return GRID_ROW_STRIPE
	return GRID_ROW


func _add_earnings_row(widths: Array[int], aligns: Array[int]) -> CellRow:
	var row: CellRow = CellRowScene.instantiate()
	_earnings.add_child(row)
	row.configure(widths, aligns)
	# As wide as its cells, so the grid's lines and stripes end with the table.
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return row


func _show_earnings(state: GameState, company: CompanyState, until_year: int) -> void:
	var records: Array[CompanyState] = MarketReadouts.company_history(state, company.id, YEARS_SHOWN, until_year)
	var years: Array[int] = MarketReadouts.history_years(state, YEARS_SHOWN, until_year)
	_show_year_columns(records.size())
	for column: int in records.size():
		var cell: int = column + 1
		var record: CompanyState = records[column]
		_year_row.set_cell(cell, "Year %d" % years[column])
		_lines[Line.REVENUE].set_cell(cell, Palette.format_decimal(record.revenue, 0))
		_lines[Line.EXPENSES].set_cell(cell, Palette.format_decimal(MarketReadouts.expenses(record), 0))
		_lines[Line.PROFIT].set_cell(cell, Palette.format_decimal(record.profit, 0))
		_lines[Line.MARGIN].set_cell(cell, Palette.format_percent(record.margin_percent))
		_lines[Line.EPS].set_cell(cell, Palette.format_decimal(record.earnings_per_share(), 2))
		_lines[Line.PRICE].set_cell(cell, str(record.price))
		_lines[Line.PE].set_cell(cell, Palette.format_decimal(
			MarketReadouts.price_earnings(record.price, record.earnings_per_share()), 1
		))
		_split_row.set_cell(cell, SPLIT_MARK if record.did_split else "")


## Puts the chart chosen with the buttons on the chart, over the whole match.
func _show_chart(state: GameState, company: CompanyState, until_year: int) -> void:
	if _view_in_use() == View.TABLE:
		return
	var records: Array[CompanyState] = MarketReadouts.company_history(state, company.id, state.year + 1, until_year)
	var years: Array[int] = MarketReadouts.history_years(state, state.year + 1, until_year)
	if records.is_empty():
		_chart.show_message(NO_YEARS_YET)
		return
	var shares_now: int = records[records.size() - 1].shares_outstanding
	# Every chart starts at year 0 except PRICE, whose first candle is year 1.
	var span: int = chart_span_years(state)
	_chart.set_minimum_slots(span if _view == View.PRICE else span + 1)
	var captions: PackedStringArray = []
	var tips: PackedStringArray = []
	match _view:
		View.PRICE:
			if records.size() < 2:
				_chart.show_message(NO_YEARS_YET)
				return
			var opens: PackedFloat32Array = []
			var closes: PackedFloat32Array = []
			for index: int in range(1, records.size()):
				var before: CompanyState = records[index - 1]
				var after: CompanyState = records[index]
				opens.append(MarketReadouts.per_share_adjusted(before.price, before.shares_outstanding, shares_now))
				closes.append(MarketReadouts.per_share_adjusted(after.price, after.shares_outstanding, shares_now))
				captions.append(str(years[index]))
				var tip: String = "Year %d\nPrice %d -> %d" % [years[index], before.price, after.price]
				if after.did_split:
					tip += "\nSplit this year"
				tips.append(tip)
			_chart.show_candles(opens, closes, captions, tips)
		View.SALES:
			var revenue: PackedFloat32Array = []
			var profit: PackedFloat32Array = []
			for index: int in records.size():
				var record: CompanyState = records[index]
				revenue.append(record.revenue)
				profit.append(record.profit)
				captions.append(str(years[index]))
				tips.append("Year %d\nRevenue %s\nProfit %s" % [
					years[index],
					Palette.format_decimal(record.revenue, 0),
					Palette.format_decimal(record.profit, 0),
				])
			var sales: Array[PackedFloat32Array] = [revenue, profit]
			_chart.show_bars(sales, PackedStringArray(["Revenue", "Profit"]), captions, tips)
		View.MARGIN:
			var margin: PackedFloat32Array = []
			for index: int in records.size():
				margin.append(records[index].margin_percent)
				captions.append(str(years[index]))
				tips.append("Year %d\nMargin %s" % [years[index], Palette.format_percent(records[index].margin_percent)])
			var margins: Array[PackedFloat32Array] = [margin]
			_chart.show_lines(margins, PackedStringArray(["Margin"]), captions, tips)
		View.PER_SHARE:
			var eps: PackedFloat32Array = []
			var dividend: PackedFloat32Array = []
			for index: int in records.size():
				var record: CompanyState = records[index]
				var paid: int = MarketReadouts.dividend_in(state, company.id, years[index])
				eps.append(MarketReadouts.per_share_adjusted(record.earnings_per_share(), record.shares_outstanding, shares_now))
				dividend.append(MarketReadouts.per_share_adjusted(
					float(paid) / float(DividendRules.TENTHS), record.shares_outstanding, shares_now
				))
				captions.append(str(years[index]))
				tips.append("Year %d\nEarnings/share %s\nDividend %s" % [
					years[index], Palette.format_decimal(record.earnings_per_share(), 2), Palette.format_dividend(paid),
				])
			var per_share: Array[PackedFloat32Array] = [eps, dividend]
			_chart.show_bars(per_share, PackedStringArray(["Earnings/share", "Dividend"]), captions, tips)
		View.PE:
			var own: PackedFloat32Array = []
			var industry: PackedFloat32Array = []
			for index: int in records.size():
				var record: CompanyState = records[index]
				var pe: float = MarketReadouts.price_earnings(record.price, record.earnings_per_share())
				var average: float = MarketReadouts.industry_average_pe_in(state, company.profile.industry, years[index])
				own.append(pe)
				industry.append(average)
				captions.append(str(years[index]))
				tips.append("Year %d\nP/E %s\nIndustry %s" % [
					years[index], Palette.format_decimal(pe, 1), Palette.format_decimal(average, 1),
				])
			var pes: Array[PackedFloat32Array] = [own, industry]
			_chart.show_lines(pes, PackedStringArray(["P/E", "Industry"]), captions, tips)


func _show_no_earnings() -> void:
	_show_year_columns(0)


## The table or chart in use on this page: the bond has TABLE and RATE, a
## company everything but RATE. A choice the page does not have reads as TABLE.
func _view_in_use() -> View:
	if not _page_has(_view):
		return View.TABLE
	return _view


## Whether the page now shown offers `view`: the bond TABLE and RATE, the
## index fund TABLE and PRICE (D406), a company everything but RATE.
func _page_has(view: View) -> bool:
	if view == View.TABLE:
		return true
	if _stalk_id == EarningsMarket.BOND_ID:
		return view == View.RATE
	if _stalk_id == EarningsMarket.INDEX_ID:
		return view == View.PRICE
	return view != View.RATE


## The index fund's page (D406): its price, its move and its dividend in
## each of the last years as a grid or, with PRICE, its price as a line over
## the whole match; and beside it last year's price against this year's.
func _show_fund(state: GameState) -> void:
	# The board's price each year, not the unrounded level (D409).
	var levels: Array[int] = MarketReadouts.fund_prices(state)
	var years: Array[int] = MarketReadouts.history_years(state, YEARS_SHOWN)
	_show_year_columns(years.size())
	for column: int in years.size():
		var cell: int = column + 1
		var year: int = years[column]
		var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
		_year_row.set_cell(cell, "Year %d" % year)
		_fund_lines[0].set_cell(cell, str(levels[year]))
		_fund_lines[1].set_cell(cell, "" if result == null else Palette.format_percent_change(result.index_move_percent))
		_fund_lines[2].set_cell(cell, "" if result == null else Palette.format_dividend(MarketReadouts.dividend_in(state, _stalk_id, year)))
		# A year the fund's price split is marked as a company's is (D188): the
		# price halved while the move reads as it was before the split.
		var change: StalkYearChange = null if result == null else result.change_for(_stalk_id)
		_split_row.set_cell(cell, SPLIT_MARK if change != null and change.did_split else "")
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	var before: int = 0
	var move: float = 0.0
	if latest != null:
		before = levels[state.year - 1]
		move = latest.index_move_percent
	# (D409) In a split year "This year" is the price before the split, the
	# one the change is measured to, as a company's ledger shows it.
	var now: int = levels[state.year]
	if latest != null:
		now = MarketReadouts.fund_price_before_split(state, state.year)
	_ledger.show_fund_price(before, now, move, latest != null)
	if _view_in_use() != View.PRICE:
		return
	_chart.set_minimum_slots(chart_span_years(state) + 1)
	var prices: PackedFloat32Array = []
	var captions: PackedStringArray = []
	var tips: PackedStringArray = []
	# (D409) Adjusted for the fund's own splits, as a company's chart is.
	var adjusted: Array[float] = MarketReadouts.fund_prices_adjusted(state)
	for year: int in levels.size():
		prices.append(adjusted[year])
		captions.append(str(year))
		var tip: String = "Year %d\nPrice %d" % [year, levels[year]]
		if MarketReadouts.fund_split_in(state, year):
			tip += "\nSplit this year"
		tips.append(tip)
	var series: Array[PackedFloat32Array] = [prices]
	_chart.show_lines(series, PackedStringArray(["Price"]), captions, tips)


## The bond's page (D403): the rate it paid in each of the last years as a
## grid or, with RATE, as a line over the whole match; and beside it last
## year's rate against this year's. Year 0 paid nothing, so it has no column
## and no point on the chart.
func _show_bond(state: GameState) -> void:
	var years: Array[int] = []
	for year: int in MarketReadouts.history_years(state, YEARS_SHOWN):
		if year >= 1:
			years.append(year)
	_show_year_columns(years.size())
	for column: int in years.size():
		var cell: int = column + 1
		_year_row.set_cell(cell, "Year %d" % years[column])
		_bond_lines[0].set_cell(cell, Palette.format_percent_decimal(MarketReadouts.bond_rate_percent_in(state, years[column])))
		_bond_lines[1].set_cell(cell, Palette.format_dividend(MarketReadouts.dividend_in(state, EarningsMarket.BOND_ID, years[column])))
	_ledger.show_rate(
		MarketReadouts.bond_rate_percent_in(state, state.year),
		MarketReadouts.risk_free_percent(state),
		MarketReadouts.bond_rate_change_tenths(state),
		state.year >= 1,
	)
	if _view_in_use() != View.RATE:
		return
	if state.year < 1:
		_chart.show_message(NO_YEARS_YET)
		return
	_chart.set_minimum_slots(chart_span_years(state))
	var rates: PackedFloat32Array = []
	var captions: PackedStringArray = []
	var tips: PackedStringArray = []
	for year: int in range(1, state.year + 1):
		var rate: float = MarketReadouts.bond_rate_percent_in(state, year)
		rates.append(rate)
		captions.append(str(year))
		tips.append("Year %d\nRate %s" % [year, Palette.format_percent_decimal(rate)])
	var series: Array[PackedFloat32Array] = [rates]
	_chart.show_lines(series, PackedStringArray(["Rate"]), captions, tips)


## The index fund's page (D406): every living company, the largest share of
## the fund first, a dark rule between two as in NPC ACTIVITY.
func _show_fund_companies(state: GameState, is_fund: bool) -> void:
	for child: Node in _fund_companies.get_children():
		_fund_companies.remove_child(child)
		child.queue_free()
	_fund_section.visible = is_fund
	if not is_fund:
		return
	var heading: CellRow = _add_fund_row()
	heading.show_as_header(PackedStringArray(FUND_LIST_CAPTIONS))
	heading.set_cell_sortable(FUND_LIST_SYM, TermTips.SYM)
	heading.set_cell_sortable(FUND_LIST_SHARE, FUND_SHARE_TIP)
	heading.set_cell_sortable(FUND_LIST_PRICE)
	if not _fund_sort.is_sorted():
		_fund_sort.press(FUND_LIST_SHARE)
	heading.show_sort(_fund_sort.column, _fund_sort.descending)
	heading.cell_pressed.connect(_on_fund_heading_cell_pressed)
	var holdings: Array[Array] = MarketReadouts.fund_holdings(state)
	var values: Array[Array] = []
	for holding: Array in holdings:
		var held_row: StalkState = state.stalk_by_id(holding[0])
		values.append([String(held_row.definition.ticker).to_lower(), holding[1], held_row.price])
	var order: Array[int] = _fund_sort.order(values)
	for index: int in order.size():
		var holding: Array = holdings[order[index]]
		var row_state: StalkState = state.stalk_by_id(holding[0])
		if index > 0:
			_fund_companies.add_child(Dividers.minor())
		var row: CellRow = _add_fund_row()
		row.show_as_row()
		row.set_cell_tooltip(0, row_state.definition.display_name)
		row.set_texts([
			String(row_state.definition.ticker),
			Palette.format_percent_decimal(holding[1]),
			str(row_state.price),
		])


func _add_fund_row() -> CellRow:
	var row: CellRow = CellRowScene.instantiate()
	_fund_companies.add_child(row)
	row.configure(FUND_LIST_CHARS, [CellRow.LEFT, CellRow.RIGHT, CellRow.RIGHT])
	return row


## Shows the first `count` year columns and hides the rest, emptied (D307):
## a year with no figures yet has no column, rather than a blank one. The
## table grows a column a year, up to `YEARS_SHOWN`.
func _show_year_columns(count: int) -> void:
	var rows: Array[CellRow] = earnings_rows()
	rows.append(_split_row)
	rows.append_array(_bond_lines)
	rows.append_array(_fund_lines)
	for column: int in YEARS_SHOWN:
		var cell: int = column + 1
		for row: CellRow in rows:
			row.set_cell_shown(cell, column < count)
			if column >= count:
				row.set_cell(cell, "")


# ------------------------------------------------------------------ news

## EARNINGS - the regime and how growth compared with what was expected, then
## the commentary under it - and IN THE NEWS (D211); then each current whisper
## this player heard about the company or its industry. A part with nothing to say is left out.
func _show_news(state: GameState) -> void:
	for child: Node in _company_news.get_children():
		_company_news.remove_child(child)
		child.queue_free()
	var news: YearNews = NewsSelector.latest(state)
	if news != null and news.earnings.has(_stalk_id):
		_add_news_heading("EARNINGS")
		_add_news_line(news.earnings[_stalk_id])
	if news != null and news.company_news.has(_stalk_id):
		_add_news_heading("IN THE NEWS")
		_add_news_line(news.company_news[_stalk_id])
	# The shared whispers and this player's own, never anyone else's (D247).
	var player_id: StringName = &""
	if _context != null and _context.player != null:
		player_id = _context.player.id
	var whispers: WhisperRound = NewsSelector.latest_whispers(state, player_id)
	var company: CompanyState = state.market.company_by_id(_stalk_id) if state.market != null else null
	if whispers != null and company != null:
		var about: Array[WhisperRound.Line] = whispers.lines_about(_stalk_id)
		about.append_array(whispers.lines_about(company.profile.industry))
		if not about.is_empty():
			_add_news_heading(WHISPERS_HEADING)
		for line: WhisperRound.Line in about:
			var row: WhisperRow = WhisperRowScene.instantiate()
			_company_news.add_child(row)
			row.show_whisper(line, WHISPER_TEXT_WIDTH, state, false)
	_news_section.visible = _company_news.get_child_count() > 0


func _add_news_heading(text: String) -> void:
	var heading: Label = Label.new()
	heading.text = text
	heading.theme_type_variation = &"Faint"
	_company_news.add_child(heading)


func _add_news_line(text: String) -> void:
	var line: Label = Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = CHART_WIDTH
	_company_news.add_child(line)


# ------------------------------------------------------------ who holds it

## Names only, as the base game's details panel shows them (decisions.md D103).
func _show_investors(state: GameState, stalk: StalkState) -> void:
	var names: PackedStringArray = []
	for player: PlayerState in state.players:
		if player.invests_in(stalk.id):
			names.append(player.display_name)
	# The same whether or not anybody holds it: a different line when nobody
	# does would give away what is being kept private (decisions.md D103).
	if stalk.definition.investors_are_anonymous:
		_investors.text = "Anonymous"
	elif names.is_empty():
		_investors.text = "None"
	else:
		_investors.text = "\n".join(names)


## The traders who picked this company last year, by name (§14 q11), as a
## table: TRADER, what it did LAST YEAR, and what it holds NOW - a number of
## shares, or "short" and the shares it has sold short (decisions.md D184).
## (D407) The fund and the bond are traded too: the INDEXER traders buy the
## fund and the PANIC traders the bond in a bear year, so the table is filled
## for whatever the page shows. Short interest is a company's only.
func _show_activity(state: GameState, stalk: StalkState, company: CompanyState) -> void:
	for child: Node in _activity.get_children():
		_activity.remove_child(child)
		child.queue_free()
	_short_line.text = ""
	if stalk == null:
		return
	var entries: Array[Array] = MarketReadouts.desk_activity(state, _stalk_id)
	if entries.is_empty():
		var nobody: CellRow = _add_activity_row()
		nobody.show_as_row()
		nobody.set_texts(["None"])
		return
	var heading: CellRow = _add_activity_row()
	heading.show_as_header(["TRADER", "LAST YEAR", "NOW"])
	heading.set_cell_sortable(ACTIVITY_TRADER)
	heading.set_cell_tooltip(1, TermTips.NPC_LAST_YEAR)
	heading.set_cell_sortable(ACTIVITY_NOW, TermTips.NPC_NOW)
	heading.show_sort(_activity_sort.column, _activity_sort.descending)
	heading.cell_pressed.connect(_on_activity_heading_cell_pressed)
	# The order they acted in, unless a heading has been clicked. NOW sorts by
	# what is held, a short position counting below nothing.
	var values: Array[Array] = []
	for entry: Array in entries:
		var name: String = state.market.desk.trader_by_id(entry[0]).definition.display_name.to_lower()
		values.append([name, null, entry[2] - entry[3]])
	var order: Array[int] = _activity_sort.order(values)
	var news: YearNews = NewsSelector.latest(state)
	for index: int in order.size():
		var entry: Array = entries[order[index]]
		var trader: NpcTraderState = state.market.desk.trader_by_id(entry[0])
		if index > 0:
			_activity.add_child(Dividers.minor())
		var row: CellRow = _add_activity_row()
		row.show_as_row()
		row.set_texts([
			SidePanel.trader_caption(trader.definition),
			Palette.sentence_case(MarketReadouts.situation_word(entry[1])),
			Palette.sentence_case(MarketReadouts.position_caption(entry[2], entry[3])),
		])
		row.set_cell_variation(1, &"Faint")
		if news != null and news.chatter.has(trader.id):
			_add_chatter_line(news.chatter[trader.id])
	if company == null:
		return
	var shorted: int = state.market.desk.short_interest(company.id)
	_short_line.tooltip_text = TermTips.fit(TermTips.short_interest())
	if shorted > 0:
		_short_line.text = "Short interest %s" % SidePanel.short_interest_words(state, company.id)


## A trader's chatter under its line: faint, indented, wrapped to the table.
func _add_chatter_line(text: String) -> void:
	var line: Label = Label.new()
	line.text = CHATTER_INDENT + text
	line.theme_type_variation = &"TableNote"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = (TRADER_CHARS + ACTION_CHARS + POSITION_CHARS) * CellRow.CELL_WIDTH + 2 * CellRow.ROW_PADDING
	line.tooltip_text = TermTips.fit(TermTips.NPC_CHATTER)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	_activity.add_child(line)


func _add_activity_row() -> CellRow:
	var row: CellRow = CellRowScene.instantiate()
	_activity.add_child(row)
	row.configure([TRADER_CHARS, ACTION_CHARS, POSITION_CHARS], [CellRow.LEFT, CellRow.LEFT, CellRow.RIGHT])
	return row


# ---------------------------------------------------------------- for tests

## Shows the table or a chart, as pressing its button would.
func select_view(view: View) -> void:
	# Setting a button pressed without its signal does not release the rest of
	# its group, so each is set by hand.
	for each: View in _view_buttons:
		_view_buttons[each].set_pressed_no_signal(each == view)
	_on_view_button_pressed(view)


func shown_view() -> View:
	return _view


func company_chart() -> DrawnChart:
	return _chart


func shown_id() -> StringName:
	return _stalk_id


## The name on the title line, and its Theme look, for tests (D405).
func name_text() -> String:
	return _name.text


func name_style() -> StringName:
	return _name.theme_type_variation


func trade_box() -> TradeBox:
	return _trade


## How far down the list of companies starts: below the title line.
func title_height() -> float:
	return _pick.get_parent_control().get_combined_minimum_size().y


func pick_button() -> Button:
	return _pick


func held_text() -> String:
	return _held_label.text.strip_edges()


func identity_text() -> String:
	return _identity.line_text()


func earnings_line(line: Line) -> String:
	return _lines[line].line_text()


## The fund's three lines of the grid, Price, Change and Dividend, and the
## lines of COMPANIES IN THE FUND, its heading first, for tests (D406).
func fund_rows() -> Array[CellRow]:
	return _fund_lines


func fund_company_rows() -> Array[CellRow]:
	var rows: Array[CellRow] = []
	for child: Node in _fund_companies.get_children():
		if child is CellRow:
			rows.append(child as CellRow)
	return rows


## The bond's two lines of the grid, Rate then Paid/share, for tests (D403).
func bond_rows() -> Array[CellRow]:
	return _bond_lines


## The earnings grid's lines, the year line first, for tests (D307).
func earnings_rows() -> Array[CellRow]:
	var rows: Array[CellRow] = [_year_row]
	for line: Line in _lines:
		rows.append(_lines[line])
	return rows


func years_line() -> String:
	return _year_row.line_text()


func split_line() -> String:
	return _split_row.line_text()


func ledger() -> LedgerWidget:
	return _ledger


func investors_text() -> String:
	return _investors.text


## The NPC table, a line per row, chatter left out (`chatter_lines`).
func activity_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	for child: Node in _activity.get_children():
		if child is CellRow:
			lines.append((child as CellRow).line_text())
	return lines


## The chatter under the NPC table's rows, in order, indent removed.
func chatter_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	for child: Node in _activity.get_children():
		if child is Label:
			lines.append((child as Label).text.trim_prefix(CHATTER_INDENT))
	return lines


## How many dark rules divide the NPC table: one between each two traders.
func activity_rule_count() -> int:
	var count: int = 0
	for child: Node in _activity.get_children():
		if child is HSeparator and (child as HSeparator).theme_type_variation == Dividers.MINOR:
			count += 1
	return count


## The NEWS section as shown, top to bottom: each heading and line, and each
## whisper as `source | words`. Empty when the section is hidden.
func news_lines() -> PackedStringArray:
	var lines: PackedStringArray = []
	if not _news_section.visible:
		return lines
	for child: Node in _company_news.get_children():
		if child is WhisperRow:
			var row: WhisperRow = child
			lines.append("%s | %s" % [row.source_text(), row.whisper_text()])
		else:
			lines.append((child as Label).text)
	return lines


## The plain claim each whisper in NEWS shows when the mouse rests on it
## (D239), in the order shown.
func whisper_claims() -> PackedStringArray:
	var claims: PackedStringArray = []
	for child: Node in _company_news.get_children():
		if child is WhisperRow:
			claims.append((child as WhisperRow).claim_text())
	return claims


## The companies the whispers in NEWS link to, in the order shown: empty
## for each, since the page is already that company's (D299).
func whisper_links() -> Array[StringName]:
	var links: Array[StringName] = []
	for child: Node in _company_news.get_children():
		if child is WhisperRow:
			links.append((child as WhisperRow).linked_company_id())
	return links


## Puts the chart's bottom line on the same row as the line under the
## ledger's Total, beside it (D264). Both are measured from the top of the row
## they share: the ledger is the same height every year (D125) and its Total,
## underlined on its last pixel row, is its last line; the chart starts under
## the view buttons.
func _line_up_chart_with_ledger() -> void:
	var underline: int = int(_ledger.get_combined_minimum_size().y) - 1
	var area: Control = _chart.get_parent_control()
	var chart_top: int = int(_views.get_combined_minimum_size().y) + area.get_theme_constant(&"separation")
	_chart.set_plot_bottom(underline - chart_top)


# --------------------------------------------------------------- handlers

func _on_view_button_pressed(view: View) -> void:
	_view = view
	if _context != null:
		refresh(_context)


func _on_pick_pressed() -> void:
	picker_requested.emit()


func _on_previous_pressed() -> void:
	_step(-1)


func _on_next_pressed() -> void:
	_step(1)


## Walks the companies, wrapping at either end. Asks the host to redraw,
## because the state is the host's to hand in.
func _step(by: int) -> void:
	if _company_ids.is_empty():
		return
	var at: int = maxi(0, _company_ids.find(_stalk_id))
	_stalk_id = _company_ids[posmod(at + by, _company_ids.size())]
	company_changed.emit(_stalk_id)


func _on_trade_buy_requested(shares: int) -> void:
	buy_requested.emit(_stalk_id, shares)


func _on_trade_sell_requested(shares: int) -> void:
	sell_requested.emit(_stalk_id, shares)


func _on_trade_amount_changed(_shares: int) -> void:
	if _context != null:
		_context.check(_trade, _stalk_id)


func _on_fund_heading_cell_pressed(index: int) -> void:
	_fund_sort.press(index)
	if _context != null:
		refresh(_context)


func _on_activity_heading_cell_pressed(index: int) -> void:
	_activity_sort.press(index)
	if _context != null:
		refresh(_context)
