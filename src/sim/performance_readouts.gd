class_name PerformanceReadouts
extends RefCounted
## Every figure the PERFORMANCE tab and a holding's hover show (decisions.md
## D458), worked out from a player's `HoldingRecord`s, today's prices and the
## history. `MarketReadouts` is the same thing for the market.
##
## **Everything here is about one player, and reads only.** Money is `int`, a
## percentage is a float, and `NONE` is a figure that does not exist: the gain
## on a stalk that is no longer held.


const NONE: float = MarketReadouts.NONE


## What one line of a table adds up: a stalk, an industry, or all of them.
class Figures:
	extends RefCounted
	var held: int = 0
	var cost: int = 0
	var worth: int = 0
	var sold_gain: int = 0
	var dividends: int = 0
	var last_year: int = 0

	## A cost is above zero while anything is held.
	func is_open() -> bool:
		return cost > 0

	func gain() -> int:
		return MoneyRules.plus(worth, -cost)

	func gain_percent() -> float:
		if not is_open():
			return NONE
		return float(gain()) * 100.0 / float(cost)

	func average_cost() -> float:
		if held <= 0:
			return NONE
		return float(cost) / float(held)

	func total() -> int:
		return MoneyRules.plus(gain(), MoneyRules.plus(sold_gain, dividends))

	func add(other: Figures) -> void:
		held = MoneyRules.plus(held, other.held)
		cost = MoneyRules.plus(cost, other.cost)
		worth = MoneyRules.plus(worth, other.worth)
		sold_gain = MoneyRules.plus(sold_gain, other.sold_gain)
		dividends = MoneyRules.plus(dividends, other.dividends)
		last_year = MoneyRules.plus(last_year, other.last_year)


## One stalk's figures, or null for one the player has never bought.
static func of_stalk(player: PlayerState, state: GameState, stalk_id: StringName) -> Figures:
	var record: HoldingRecord = player.records.get(stalk_id)
	if record == null:
		return null
	var figures: Figures = Figures.new()
	figures.held = player.shares_of(stalk_id)
	figures.cost = record.cost
	figures.worth = PerformanceRules.worth_of(player, state, stalk_id)
	figures.sold_gain = record.sold_gain
	figures.dividends = record.dividends
	figures.last_year = record.last_year
	return figures


## Every stalk the player has ever bought, together.
static func of_everything(player: PlayerState, state: GameState) -> Figures:
	var all: Figures = Figures.new()
	for stalk_id: StringName in player.records:
		all.add(of_stalk(player, state, stalk_id))
	return all


## The companies of one industry together, or null if the player has never
## bought one.
static func of_industry(player: PlayerState, state: GameState, industry_id: StringName) -> Figures:
	var group: Figures = null
	for company: CompanyState in MarketReadouts.industry_members(state, industry_id):
		if not player.records.has(company.id):
			continue
		if group == null:
			group = Figures.new()
		group.add(of_stalk(player, state, company.id))
	return group


## `amount` as a share of the player's stalks and cash together, in percent.
## What is owed is not taken off: it is a share of what the player has.
static func weight_percent(player: PlayerState, state: GameState, amount: int) -> float:
	var everything: int = MoneyRules.plus(TradeRules.holdings_value(player, state), player.cash)
	if everything <= 0:
		return 0.0
	return float(amount) * 100.0 / float(everything)


# ------------------------------------------------------------ the summary

## The holding worth the most, or an empty id when the player has more in cash
## than in any one of them.
static func largest_holding(player: PlayerState, state: GameState) -> StringName:
	var largest: StringName = &""
	var worth: int = player.cash
	for stalk_id: StringName in player.held_stalk_ids():
		if PerformanceRules.worth_of(player, state, stalk_id) > worth:
			largest = stalk_id
			worth = PerformanceRules.worth_of(player, state, stalk_id)
	return largest


## How many industries the player holds a company of. The fund and the bond
## belong to none.
static func industries_held(player: PlayerState, state: GameState) -> int:
	var count: int = 0
	for industry: IndustryState in state.market.industries:
		for company: CompanyState in MarketReadouts.industry_members(state, industry.id):
			if player.invests_in(company.id):
				count += 1
				break
	return count


## The stalk that has made the player the most over the whole match, sold ones
## included. It has to have made something: an empty id when none has.
static func best_stalk(player: PlayerState, state: GameState) -> StringName:
	return _furthest_stalk(player, state, 1)


## The stalk that has lost the player the most, or an empty id when none has
## lost anything. So one stalk is never both best and worst.
static func worst_stalk(player: PlayerState, state: GameState) -> StringName:
	return _furthest_stalk(player, state, -1)


## All the interest added to what the player borrowed on margin.
static func interest_paid(player: PlayerState, state: GameState) -> int:
	var paid: int = 0
	for result: YearResult in state.history:
		var change: MarginYearChange = result.margin_change_for(player.id)
		if change != null:
			paid = MoneyRules.plus(paid, change.interest_added)
	return paid


# ------------------------------------------------- against the market

## How far the player's net worth is from the cash they started with, in
## percent. Nobody adds or takes out money during a match, so this is the
## whole of their return.
static func return_percent(player: PlayerState, state: GameState) -> float:
	return _return_on_start(state, float(player.net_worth))


static func market_return_percent(state: GameState) -> float:
	var line: Array[float] = market_worths(state)
	if line.is_empty():
		return 0.0
	return _return_on_start(state, line[line.size() - 1])


## What the starting cash would be worth at the end of each year from year 1,
## put into My Mutuals and Me Inc. when trading opened, with every dividend put
## back in. Year 1's prices are the first anybody can buy at, so that is where
## it starts, and before then there is nothing to compare: empty.
static func market_worths(state: GameState) -> Array[float]:
	var line: Array[float] = []
	var worth: float = float(state.settings.starting_cash)
	for year: int in range(1, state.year + 1):
		var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
		if result == null:
			break
		var change: StalkYearChange = result.change_for(EarningsMarket.INDEX_ID)
		if year > 1 and change != null and change.price_before > 0:
			var units: float = 2.0 if change.did_split else 1.0
			var tenths: int = result.dividend_tenths.get(EarningsMarket.INDEX_ID, 0)
			var owed: float = float(tenths) / float(DividendRules.TENTHS)
			worth *= units * (float(change.price_after) + owed) / float(change.price_before)
		line.append(worth)
	return line


# --------------------------------------------------------------- by year

## The player's net worth at the end of `year`.
static func net_worth_in(player: PlayerState, state: GameState, year: int) -> int:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if result == null:
		return 0
	return result.net_worths.get(player.id, 0)


## What the player's stalks did in `year`: all zeros in a year they had none.
static func stalks_year_in(player: PlayerState, state: GameState, year: int) -> YearResult.StalksYear:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if result == null or not result.stalks_years.has(player.id):
		return YearResult.StalksYear.new()
	return result.stalks_years[player.id]


## The part of `stalks_year_in`'s gain that was dividends. The rest is prices, a
## bankruptcy being a price that fell to nothing. 0 in a year with no gain on
## record, so the two never disagree.
static func dividends_in(player: PlayerState, state: GameState, year: int) -> int:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if result == null or not result.stalks_years.has(player.id):
		return 0
	return result.dividends.get(player.id, 0)


static func _return_on_start(state: GameState, worth: float) -> float:
	var start: float = float(state.settings.starting_cash)
	if start <= 0.0:
		return 0.0
	return (worth - start) * 100.0 / start


## The stalk whose total is furthest from zero on one side: `side` 1 for the
## largest gain, -1 for the largest loss. The first bought wins a tie.
static func _furthest_stalk(player: PlayerState, state: GameState, side: int) -> StringName:
	var furthest: StringName = &""
	var most: int = 0
	for stalk_id: StringName in player.records:
		var made: int = of_stalk(player, state, stalk_id).total() * side
		if made > most:
			furthest = stalk_id
			most = made
	return furthest
