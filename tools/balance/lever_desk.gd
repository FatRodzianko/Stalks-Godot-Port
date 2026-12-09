extends NpcDesk
## The game's NPC desk, `NpcDesk`, with the balance tool's SHORT-target lever
## applied through its one seam, `choose_target`. For the balance tool only;
## nothing in the game may use it (decisions.md D150, D168, D169).
##
## Two SHORT targets:
##
## - `highpe`, the published rule since D169: the highest P/E, positive
##   earnings only, ties to the lowest id. With this the desk is exactly the
##   game's.
## - `slowest`, the rule S4 first shipped (D164): the company whose profit grew
##   slowest last season, from a positive base, ties to the lowest id.
##
## Also the flag threshold (`flag_at`), through `flagged_companies`.
##
## And price impact (tools/balance/lever_impact.gd): with `impact` set, the
## desk's trades pay for their size, through `_trade_long` and `_trade_short`,
## which are copies of the real desk's with only the price changed. With
## `impact` null they are the real desk's.
##
## Every other strategy and the draws are the real desk's.


const LeverImpact := preload("res://tools/balance/lever_impact.gd")

const SHORT_HIGHPE: StringName = &"highpe"
const SHORT_SLOWEST: StringName = &"slowest"
const SHORT_TARGETS: Array[StringName] = [SHORT_HIGHPE, SHORT_SLOWEST]

var short_target: StringName = SHORT_HIGHPE

## The flag threshold in percent of shares outstanding; -1 = the published
## `ShortInterestRules.FLAG_AT_PERCENT` (decisions.md D232).
var flag_at: float = -1.0

## The crowd's short positions, by company, added to the desk's short interest
## when `Levers.crowd_shorts` is set (tools/balance/lever_crowd.gd). Updated
## after the crowd trades, so a year reads last year's, as it reads the desk's.
var crowd_short: Dictionary[StringName, int] = {}

## Price impact on the desk's own trades; null = none.
var impact: LeverImpact = null


## As `NpcDesk.short_interest`, plus the crowd's shorts.
func short_interest(company_id: StringName) -> int:
	return super(company_id) + crowd_short.get(company_id, 0)


## As `NpcDesk.flagged_companies`, at this desk's threshold.
func flagged_companies(state: GameState) -> Array[StringName]:
	if flag_at < 0.0 and crowd_short.is_empty():
		return super(state)
	var scored: Array[Array] = []
	for company: CompanyState in state.market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		if row == null or row.is_bankrupt or company.in_squeeze():
			continue
		var interest: int = short_interest(company.id)
		var percent: float = ShortInterestRules.percent_of(interest, company.shares_outstanding)
		var threshold: float = flag_at
		if threshold < 0.0:
			threshold = ShortInterestRules.FLAG_AT_PERCENT
		if interest > 0 and percent >= threshold:
			scored.append([-percent, company.id])
	scored.sort_custom(_score_then_id)
	var flagged: Array[StringName] = []
	for entry: Array in scored:
		flagged.append(entry[1])
	return flagged


func choose_target(strategy: NpcStrategy.Value, state: GameState, pick: int) -> StringName:
	if strategy != NpcStrategy.Value.SHORT or short_target == SHORT_HIGHPE:
		return super(strategy, state, pick)
	var worst: StringName = &""
	var worst_growth: float = 0.0
	for company: CompanyState in state.market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		if row == null or row.is_bankrupt or row.price <= 0:
			continue
		var growth: float = company.profit_growth_percent()
		if is_nan(growth):
			continue
		# Companies are in id order, so strictly less keeps ties at the lowest id.
		if worst == &"" or growth < worst_growth:
			worst = company.id
			worst_growth = growth
	return worst


## As `NpcDesk._trade_long`, with every trade paying `impact`.
func _trade_long(
	trader: NpcTraderState,
	target: StringName,
	appetite: int,
	state: GameState,
	year: NpcDeskYear,
) -> NpcTraderDefinition.Situation:
	if impact == null:
		return super(trader, target, appetite, state, year)
	if target == &"":
		return NpcTraderDefinition.Situation.HELD

	var sold: bool = false
	for stalk_id: StringName in trader.held_ids():
		if stalk_id == target:
			continue
		var held: int = trader.shares_of(stalk_id)
		var row: StalkState = state.stalk_by_id(stalk_id)
		if row != null and row.price > 0:
			trader.cash += held * row.price - impact.trade(trader.id, stalk_id, row.price, held, state)
			year.add_trade(trader.id, stalk_id, -held)
			sold = true
		trader.set_shares(stalk_id, 0)

	var price: int = state.stalk_by_id(target).price
	var bought: int = 0
	if price > 0 and trader.cash > 0:
		@warning_ignore("integer_division")
		var spend: int = trader.cash * trader.definition.conviction * appetite / 10000
		bought = impact.affordable(trader.id, target, price, spend, state)
	if bought > 0:
		trader.cash -= bought * price + impact.trade(trader.id, target, price, bought, state)
		trader.set_shares(target, trader.shares_of(target) + bought)
		year.add_trade(trader.id, target, bought)
		if sold:
			return NpcTraderDefinition.Situation.SWITCHED
		return NpcTraderDefinition.Situation.BOUGHT
	if sold:
		return NpcTraderDefinition.Situation.SOLD
	return NpcTraderDefinition.Situation.HELD


## As `NpcDesk._trade_short`, with every trade paying `impact`.
func _trade_short(
	trader: NpcTraderState,
	target: StringName,
	appetite: int,
	state: GameState,
	year: NpcDeskYear,
) -> NpcTraderDefinition.Situation:
	if impact == null:
		return super(trader, target, appetite, state, year)
	var covered: bool = false
	for company_id: StringName in trader.shorted_ids():
		if company_id == target:
			continue
		var squeezed: CompanyState = state.market.company_by_id(company_id)
		var squeezing: bool = squeezed != null and squeezed.in_squeeze()
		if target == &"" and not squeezing:
			continue
		var owed: int = trader.short_of(company_id)
		var buying: int = owed
		if squeezing:
			buying = ShortInterestRules.cover_now(owed, _squeeze_cover_percent, squeezed.squeeze_remaining_percent)
		var row: StalkState = state.stalk_by_id(company_id)
		if row != null and row.price > 0:
			trader.cash -= buying * row.price + impact.trade(trader.id, company_id, row.price, buying, state)
			year.add_trade(trader.id, company_id, buying)
			covered = true
			trader.set_short(company_id, owed - buying)
		else:
			trader.set_short(company_id, 0)
	if target == &"":
		if covered:
			return NpcTraderDefinition.Situation.COVERED
		return NpcTraderDefinition.Situation.HELD

	var price: int = state.stalk_by_id(target).price
	var wanted: int = 0
	var worth: int = trader.worth(state)
	if worth > 0:
		@warning_ignore("integer_division")
		wanted = worth * trader.definition.conviction * appetite / 10000 / price
	var change: int = wanted - trader.short_of(target)
	if change > 0:
		trader.cash += change * price - impact.trade(trader.id, target, price, change, state)
		trader.set_short(target, wanted)
		year.add_trade(trader.id, target, -change)
		if covered:
			return NpcTraderDefinition.Situation.COVERED_AND_SHORTED
		return NpcTraderDefinition.Situation.SHORTED
	if change < 0:
		trader.cash += change * price - impact.trade(trader.id, target, price, -change, state)
		trader.set_short(target, wanted)
		year.add_trade(trader.id, target, -change)
		covered = true
	if covered:
		return NpcTraderDefinition.Situation.COVERED
	return NpcTraderDefinition.Situation.HELD
