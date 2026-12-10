extends EarningsYearResolver
## The real StalkleHeads year, `EarningsYearResolver`, with the balance tool's
## levers applied through its two seams. For the balance tool only; nothing in
## the game may use it (decisions.md D144, D150).
##
## Replaced S2's `stand_in_year.gd` in S3 (decisions.md D161). Everything the
## year does - industries, earnings, the market news, the
## identity, the index, the derived mood, bankruptcy, splits, dividends, the
## settlement - is the game's own code. This file changes only:
##
## - **the regime roll**, when a regime lever is set: one roll, drawn here, then
##   the growth roll from that regime's band. Same two draws as the real path,
##   made a year early like it (decisions.md D205);
## - **the industry performance a company is valued on**, when the premium lever
##   is set, shifted so the multiple comes out as if the premium table had the
##   override (`Levers.valuation_performance`);
## - **the growth roll**, when the retention-slope lever is set, rescaled so
##   the real retention factor gives the slope's growth (`Levers.retained_roll`);
## - **the flow clamp**, through the resolver's `flow_limit_fraction` seam;
## - **the squeeze chance**, when that lever is set, still 0 in a year with
##   nothing flagged; and **the squeeze's size**, its lift per point of short
##   interest (D213). Its on/off switch is whether a template is passed.
##
## - **the market-wide swings** of the study (`Levers.tide_swing`,
##   `Levers.sentiment_gain`): both reach every company's multiple through the
##   same performance seam as the premium. The tide's roll is drawn here, once
##   a year, from its own generator, so the match's other draws are unchanged.
##
## - **the cheap-stock rules** of the study (`Levers.news_percent`,
##   `distress_margin`, `dividends_on_holding`, `fail_below`). The game has no
##   seam for these, so they are applied around three of the resolver's own
##   steps, each of which still runs unchanged: DISTRESS's margin is corrected
##   after earnings season and before anything is priced
##   (`_end_or_hold_squeezes`); the news line is swapped for one in coins of
##   the same percent while the prices settle (`_settle_prices`); a price
##   under the floor is set to 0 before the index is moved, so the index, the
##   mood and the bankruptcy pass all see a failed company (`_move_index`);
##   and the dividends are topped up after the year (`advance_year`).
##
## With every lever at its default both seams call straight through, and
## `test_balance_smoke.gd` checks the override path reproduces that exactly.


const Levers := preload("res://tools/balance/levers.gd")

var levers: Levers

## The market's tide this year, in points of industry performance (see
## `Levers.tide_swing`). 0 with no tide.
var tide: float = 0.0
var _tide_rng: RandomNumberGenerator = null

## The dividend each row owes per share this year before any rounding, when
## `Levers.dividends_on_holding` is set. What a strategy ranks dividends by.
var owed_per_share: Dictionary[StringName, float] = {}

## The year being resolved, kept from `_end_or_hold_squeezes` for the floor.
## Reverse splits made so far (`Levers.reverse_split_below`), for the audit.
var reverse_splits: int = 0

## Shares swapped for one in a reverse split.
const REVERSE_FACTOR: int = 10

var _collapse_rng: RandomNumberGenerator = null
var _year: YearInProgress = null
var _result: EarningsYearResult = null


func _init(
	overrides: Levers = null,
	short_squeeze: SpecialEventDefinition = null,
) -> void:
	super(short_squeeze)
	levers = overrides
	if levers == null:
		levers = Levers.new()


## The year, after moving the tide. The tide moves before anything is priced,
## so the news's moves-without-it and the prices use the same figure.
func advance_year(state: GameState, rng: RandomNumberGenerator) -> EarningsYearResult:
	if levers.tide_swing > 0:
		if _tide_rng == null:
			_tide_rng = RandomNumberGenerator.new()
			_tide_rng.seed = hash("balance tide %d" % state.settings.rng_seed)
		var roll: int = _tide_rng.randi_range(-levers.tide_swing, levers.tide_swing)
		tide = clampf(tide * levers.tide_keep + float(roll), -levers.tide_limit, levers.tide_limit)
	var result: EarningsYearResult = super(state, rng)
	if levers.dividends_on_holding:
		_top_up_dividends(state, result)
	if levers.reverse_split_below > 0:
		_reverse_split(state)
	return result


## DISTRESS's margin target, corrected. `CompanyState.move_accounts` has just
## moved margin a third of the way to the published target; a third of the
## difference between the targets makes it the lever's. Here because this is
## the resolver's first step after earnings season and before any pricing.
func _end_or_hold_squeezes(state: GameState, result: EarningsYearResult, year: YearInProgress) -> void:
	_year = year
	_result = result
	var published: float = RegimeRules.MARGIN_TARGET[EarningsRegime.Value.DISTRESS]
	if levers.distress_margin != published:
		for company: CompanyState in year.alive:
			if company.regime == EarningsRegime.Value.DISTRESS:
				company.margin_percent += (levers.distress_margin - published) / RegimeRules.MARGIN_DIVISOR
				company.profit = company.revenue * company.margin_percent / 100.0
	super(state, result, year)


## The year's market news line read as a percent of its company's price
## before the year, rounded to whole coins. The line itself is put back, so
## the record and the next draw see the one that was drawn.
func _settle_prices(state: GameState, result: EarningsYearResult, year: YearInProgress) -> void:
	var drawn: MarketNews = result.market_news
	if levers.news_percent and drawn != null and year.before.has(drawn.target_company):
		var scaled: MarketNews = drawn.duplicate()
		var was: int = year.before[drawn.target_company].price
		scaled.amount = roundi(float(was) * float(drawn.amount) / 100.0)
		result.market_news = scaled
	super(state, result, year)
	result.market_news = drawn


## The floor: a price above 0 and below `Levers.fail_below` becomes 0 here,
## after the prices are set and before the index moves, and the index move is
## worked out again with the company counted as failed.
func _move_index(state: GameState, move: float, changes: Dictionary[StringName, StalkYearChange]) -> void:
	var floored: bool = false
	if levers.fail_below > 0 and _year != null:
		for company: CompanyState in _year.alive:
			if company.price > 0 and company.price < levers.fail_below:
				company.price = 0
				floored = true
	if levers.distress_years_fail > 0 and _year != null:
		# `years_in_regime` is 0 in a regime's first year.
		for company: CompanyState in _year.alive:
			var stuck: bool = (
				company.regime == EarningsRegime.Value.DISTRESS
				and company.years_in_regime >= levers.distress_years_fail - 1
			)
			if stuck and company.price > 0:
				company.price = 0
				floored = true
	var acts: bool = levers.distress_drain > 0 or levers.collapse_chance > 0 or levers.distress_loss > 0
	if acts and _year != null:
		if _collapse_rng == null:
			_collapse_rng = RandomNumberGenerator.new()
			_collapse_rng.seed = hash("balance collapse %d" % state.settings.rng_seed)
		for company: CompanyState in _year.alive:
			if company.regime != EarningsRegime.Value.DISTRESS or company.price <= 0:
				continue
			var years: int = company.years_in_regime + 1
			var price: int = maxi(0, company.price - levers.distress_drain * years)
			if levers.distress_loss > 0:
				price = maxi(0, price - levers.distress_loss)
				# The loss is the company's, not only the price's: next year's
				# price is worked out from these.
				var kept: float = float(price) / float(company.price)
				company.revenue *= kept
				company.profit *= kept
				company.fair_value *= kept
			if levers.collapse_chance > 0:
				if _collapse_rng.randi_range(1, 100) <= levers.collapse_chance * years:
					price = 0
			if price == company.price:
				continue
			var taken: int = company.price - price
			company.price = price
			var row: StalkState = state.stalk_by_id(company.id)
			row.price = price
			row.last_yearly_change -= taken
			changes[company.id].base_delta -= taken
			changes[company.id].price_after = price
			floored = true
	if floored:
		move = index_move_percent(_year.before, _year.alive)
		_result.index_move_percent = move
	if levers.index_by_value and _year != null:
		move = value_move_percent(_year.before, _year.alive)
		_result.index_move_percent = move
	super(state, move, changes)


## `Levers.index_by_value`: the percentage change in the total value (price x
## shares) of the companies alive at the start of the year. Called before the
## splits, so both sides count the same shares; a failed company is worth 0.
static func value_move_percent(
	before: Dictionary[StringName, CompanyState],
	alive: Array[CompanyState],
) -> float:
	var was: float = 0.0
	var now: float = 0.0
	for company: CompanyState in alive:
		var start: CompanyState = before[company.id]
		if start.price <= 0:
			continue
		was += float(start.price) * float(start.shares_outstanding)
		now += float(maxi(0, company.price)) * float(company.shares_outstanding)
	if was <= 0.0:
		return 0.0
	return (now - was) * 100.0 / was


## `Levers.reverse_split_below`, after the year: the mirror of
## `CompanyState.split_if_above` and the resolver's `_apply_splits`. Ten
## shares become one at ten times the price, for the company, every holder
## and every short seller; shares that do not make a whole new one are bought
## (or, for a short seller, bought back) at the old price. The desk's trades
## this year, already recorded as next year's flow, are in old shares and are
## divided too.
func _reverse_split(state: GameState) -> void:
	var market: EarningsMarket = state.market
	for company: CompanyState in market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		if row.is_bankrupt or company.price <= 0 or company.price >= levers.reverse_split_below:
			continue
		if company.shares_outstanding < REVERSE_FACTOR:
			continue
		var old_price: int = company.price
		company.price = old_price * REVERSE_FACTOR
		@warning_ignore("integer_division")
		company.shares_outstanding = company.shares_outstanding / REVERSE_FACTOR
		company.fair_value *= float(REVERSE_FACTOR)
		company.event_carry *= float(REVERSE_FACTOR)
		company.flow *= float(REVERSE_FACTOR)
		company.squeeze_premium *= REVERSE_FACTOR
		row.price = company.price
		row.last_yearly_change *= REVERSE_FACTOR
		for player: PlayerState in state.players:
			var held: int = player.shares_of(company.id)
			if held > 0:
				@warning_ignore("integer_division")
				player.set_shares(company.id, held / REVERSE_FACTOR)
				player.cash = MoneyRules.plus(player.cash, (held % REVERSE_FACTOR) * old_price)
		for trader: NpcTraderState in market.desk.traders:
			var owned: int = trader.shares_of(company.id)
			if owned > 0:
				@warning_ignore("integer_division")
				trader.set_shares(company.id, owned / REVERSE_FACTOR)
				trader.cash += (owned % REVERSE_FACTOR) * old_price
			var owed: int = trader.short_of(company.id)
			if owed > 0:
				@warning_ignore("integer_division")
				trader.set_short(company.id, owed / REVERSE_FACTOR)
				trader.cash -= (owed % REVERSE_FACTOR) * old_price
		if market.net_shares_traded.has(company.id):
			@warning_ignore("integer_division")
			market.net_shares_traded[company.id] = market.net_shares_traded[company.id] / REVERSE_FACTOR
		reverse_splits += 1


## Pays every holder the difference between `int(shares * owed per share)`
## and what the year paid, `shares * int(owed per share)`. The index owes the
## average of what its living companies owe. Short sellers are left as paid.
func _top_up_dividends(state: GameState, result: EarningsYearResult) -> void:
	var market: EarningsMarket = state.market
	owed_per_share = {}
	var total: float = 0.0
	var count: int = 0
	for company: CompanyState in market.companies:
		if not state.stalk_by_id(company.id).has_value():
			continue
		var ratio: float = DividendRules.payout_ratio(company.profile.payout_policy_percent, company.regime)
		var owed: float = maxf(0.0, company.earnings_per_share() * ratio)
		owed_per_share[company.id] = owed
		total += owed
		count += 1
	var index_row: StalkState = state.stalk_by_id(EarningsMarket.INDEX_ID)
	if index_row != null and index_row.has_value() and count > 0:
		owed_per_share[EarningsMarket.INDEX_ID] = total / float(count)
	for row_id: StringName in owed_per_share:
		var paid: int = result.dividend_per_share.get(row_id, 0)
		for player: PlayerState in state.players:
			var held: int = player.shares_of(row_id)
			var extra: int = int(float(held) * owed_per_share[row_id]) - held * paid
			if extra > 0:
				player.cash = MoneyRules.plus(player.cash, extra)
				result.dividends[player.id] = result.dividends.get(player.id, 0) + extra
		for trader: NpcTraderState in market.desk.traders:
			var owned: int = trader.shares_of(row_id)
			var more: int = int(float(owned) * owed_per_share[row_id]) - owned * paid
			if more > 0:
				trader.cash += more


func draw_company_earnings(
	market: EarningsMarket,
	company: CompanyState,
	match_years: int,
	rng: RandomNumberGenerator,
) -> Vector2i:
	var drawn: Vector2i
	if not levers.changes_regimes():
		drawn = super(market, company, match_years, rng)
	else:
		var roll: int = rng.randi_range(1, 100)
		var next: EarningsRegime.Value = levers.regime_for_roll(
			company.regime, roll, company.profile.quality, company.years_in_regime
		)
		var band: Vector2i = RegimeRules.GROWTH_BAND[next]
		drawn = Vector2i(int(next), rng.randi_range(band.x, band.y))
	drawn.y = levers.retained_roll(drawn.y, company.profile.payout_policy_percent)
	drawn.y += levers.growth_shift
	if drawn.x == int(EarningsRegime.Value.DISTRESS):
		drawn.y += levers.distress_shift
	return drawn


func flow_limit_fraction(state: GameState) -> float:
	return levers.flow_limit_for(state.settings.max_years)


func squeeze_chance_percent(any_flagged: bool, top_short_percent: float = 0.0) -> int:
	if not any_flagged:
		return super(any_flagged, top_short_percent)
	if not levers.squeeze_chance_curve.is_empty():
		return levers.squeeze_chance_for(top_short_percent)
	if levers.squeeze_chance < 0:
		return super(any_flagged, top_short_percent)
	return levers.squeeze_chance


func valuation_performance(market: EarningsMarket, company: CompanyState) -> float:
	var performance: float = levers.valuation_performance(company.regime, market.performance_of(company))
	# Standing is performance * STANDING_GAIN, so points of performance are
	# turns of multiple / STANDING_GAIN, as the premium lever uses it.
	performance += tide
	if levers.sentiment_gain != 1.0:
		var extra_turns: float = (
			(levers.sentiment_gain - 1.0) * ValuationRules.clamp_sentiment(market.sentiment)
			* ValuationRules.SENTIMENT_GAIN
		)
		performance += extra_turns / IndustryState.STANDING_GAIN
	return performance


## The squeeze's lift, at the lever's percent per point of short interest when
## it is set, capped as the rule caps it.
func squeeze_spike(price: int, short_percent: float) -> int:
	if levers.squeeze_size < 0:
		return super(price, short_percent)
	if price <= 0 or short_percent <= 0.0:
		return 0
	var lift: float = minf(ShortInterestRules.SPIKE_MAX_PERCENT, short_percent * float(levers.squeeze_size))
	return int(float(price) * lift / 100.0)
