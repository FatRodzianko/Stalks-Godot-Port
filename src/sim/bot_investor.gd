class_name BotInvestor
extends RefCounted
## What a bot wants to hold in StalkleHeads. All static, all pure. `BotPlayer`
## turns it into trades. See docs/decisions.md D463 and docs/game-rules.md §18.
##
## Reads a `BotView` and nothing else, so it knows what a player can see.


## How far chance can move a company's score, up or down. Smaller than the base
## game's, because here the figures mean something.
const WHIM: float = 0.08

## Added to a company already held, so a bot does not swap everything every year.
const LOYALTY: float = 0.12

## The least a chosen company counts for when the money is shared out.
const LEAST_WEIGHT: float = 0.05


## Dollars to have in each stalk, by id. What is not listed is not wanted.
static func holdings_wanted(
	who: BotStyle, view: BotView, rng: RandomNumberGenerator
) -> Dictionary[StringName, int]:
	var wanted: Dictionary[StringName, int] = {}
	var to_invest: int = BotPlayer.percent_of(view.assets(), 100 - who.reserve_percent)

	if view.last_year_was_bear and view.row_of(EarningsMarket.BOND_ID) != null:
		var in_bond: int = BotPlayer.percent_of(to_invest, who.bond_percent_after_a_bear_year)
		if in_bond > 0:
			wanted[EarningsMarket.BOND_ID] = in_bond
			to_invest -= in_bond
	if view.row_of(EarningsMarket.INDEX_ID) != null:
		var in_fund: int = BotPlayer.percent_of(to_invest, who.fund_percent)
		if in_fund > 0:
			wanted[EarningsMarket.INDEX_ID] = in_fund
			to_invest -= in_fund

	# More money goes into the companies that suit the bot better.
	var best: Array[Array] = _companies_by_score(who, view, rng).slice(0, who.companies_held)
	var total: float = 0.0
	for entry: Array in best:
		total += maxf(LEAST_WEIGHT, entry[0])
	for entry: Array in best:
		wanted[entry[1]] = int(to_invest * maxf(LEAST_WEIGHT, entry[0]) / total)
	return wanted


static func _companies_by_score(
	who: BotStyle, view: BotView, rng: RandomNumberGenerator
) -> Array[Array]:
	var first: Dictionary[StringName, float] = scores(who.first, view)
	var second: Dictionary[StringName, float] = scores(who.second, view)
	var scored: Array[Array] = []
	for row: BotView.Row in view.rows:
		if not row.is_company:
			continue
		# Drawn for every company, so one with no score does not shift the rest.
		var whim: float = rng.randf_range(-WHIM, WHIM)
		if not first.has(row.id) and not second.has(row.id):
			continue
		var from_first: float = first.get(row.id, 0.0) * who.first_percent
		var from_second: float = second.get(row.id, 0.0) * (100 - who.first_percent)
		var score: float = (from_first + from_second) / 100.0 + whim
		if row.held > 0:
			score += LOYALTY
		scored.append([score, row.id])
	scored.sort_custom(BotPlayer.best_then_id)
	return scored


## How well each company suits one strategy: 1 for the best, 0 for the worst, the
## rest spread evenly between. A company the strategy cannot judge is left out,
## as the desk's traders leave it out (`NpcDesk.target_for`).
static func scores(strategy: NpcStrategy.Value, view: BotView) -> Dictionary[StringName, float]:
	var measured: Array[Array] = []
	for row: BotView.Row in view.rows:
		if not row.is_company:
			continue
		var figure: float = _figure(strategy, row)
		if not is_nan(figure):
			measured.append([figure, row.id])
	measured.sort_custom(BotPlayer.best_then_id)

	var result: Dictionary[StringName, float] = {}
	var last: int = maxi(1, measured.size() - 1)
	for index: int in measured.size():
		result[measured[index][1]] = 1.0 - float(index) / last
	return result


## The figure a strategy goes by, higher being better, or NAN if this company
## has none.
static func _figure(strategy: NpcStrategy.Value, row: BotView.Row) -> float:
	match strategy:
		NpcStrategy.Value.VALUE:
			if row.earnings_per_share <= 0.0:
				return NAN
			return -row.price / row.earnings_per_share
		NpcStrategy.Value.MOMENTUM:
			return float(row.last_change)
		NpcStrategy.Value.CONTRARIAN:
			return -float(row.last_change)
		NpcStrategy.Value.INCOME:
			return float(row.dividend_tenths) / row.price
		NpcStrategy.Value.GROWTH:
			return row.profit_growth_percent
	return NAN
