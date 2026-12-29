class_name BotView
extends RefCounted
## Everything a bot is allowed to know when it decides what to do.
##
## **This is how a bot is kept fair.** `BotPlayer` decides from one of these and
## never from the match itself, so it cannot use what a person could not see:
## how a stalk's price is rolled, next year's draws, or how far the random
## stream has run. Every figure here is on the board, or is the bot's own money.
##
## Before adding a field, find where a person reads it on screen. If they
## cannot, it does not belong here. See docs/decisions.md D462.


## One stalk, as the board shows it. Stalks that can no longer be bought are
## left out of `rows`.
class Row:
	extends RefCounted

	var id: StringName = &""
	var price: int = 0
	## The board's CHG column.
	var last_change: int = 0
	var bull_dividend: int = 0
	var bear_dividend: int = 0
	## The bond: a price that never moves.
	var is_static: bool = false
	## How many this bot holds.
	var held: int = 0

	# StalkleHeads only: the figures on the COMPANY tab. The growth is this
	# year's earnings against last year's, NAN after a loss.
	var is_company: bool = false
	var earnings_per_share: float = 0.0
	var profit_growth_percent: float = NAN
	var dividend_tenths: int = 0


var year: int = 0
var max_years: int = 0
var cash: int = 0

## The least this bot must pay on its loan this year, or 0 if nothing is due.
var payment_due: int = 0

## The most this bot could borrow now, or 0 if it may not take a loan.
var loan_limit: int = 0

## StalkleHeads only: the mood on the MARKET tab was a bear.
var last_year_was_bear: bool = false

var rows: Array[Row] = []


static func of(player: PlayerState, state: GameState) -> BotView:
	var view: BotView = BotView.new()
	view.year = state.year
	view.cash = player.cash
	if state.settings != null:
		view.max_years = state.settings.max_years
	if player.has_outstanding_loan() and not player.loan.paid_this_year:
		view.payment_due = player.loan.min_payment
	var limit: int = LoanRules.max_loan_for(player)
	if LoanRules.validate_take_loan(player, limit, state).is_empty():
		view.loan_limit = limit

	for stalk: StalkState in state.stalks:
		if not stalk.has_value():
			continue
		var row: Row = Row.new()
		row.id = stalk.id
		row.price = stalk.price
		row.last_change = stalk.last_yearly_change
		row.bull_dividend = stalk.definition.bull_dividend
		row.bear_dividend = stalk.definition.bear_dividend
		row.is_static = stalk.is_price_static()
		row.held = player.shares_of(stalk.id)
		view.rows.append(row)

	if state.market != null:
		view.last_year_was_bear = state.market.last_mood == MarketMood.Value.BEAR
		for company: CompanyState in state.market.companies:
			var shown: Row = view.row_of(company.id)
			if shown == null:
				continue
			shown.is_company = true
			shown.earnings_per_share = company.earnings_per_share()
			shown.profit_growth_percent = company.profit_growth_percent()
			shown.dividend_tenths = company.dividend_tenths()
	return view


## The row for one stalk, or null if it can no longer be bought.
func row_of(stalk_id: StringName) -> Row:
	for row: Row in rows:
		if row.id == stalk_id:
			return row
	return null


## Cash and stalks together. What is owed on a loan is not taken off, because
## borrowed money is there to be spent.
func assets() -> int:
	var total: int = cash
	for row: Row in rows:
		total = MoneyRules.plus(total, MoneyRules.times(row.price, row.held))
	return total
