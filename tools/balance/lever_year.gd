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
## With every lever at its default both seams call straight through, and
## `test_balance_smoke.gd` checks the override path reproduces that exactly.


const Levers := preload("res://tools/balance/levers.gd")

var levers: Levers

## The market's tide this year, in points of industry performance (see
## `Levers.tide_swing`). 0 with no tide.
var tide: float = 0.0
var _tide_rng: RandomNumberGenerator = null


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
	return super(state, rng)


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
