extends GutTest
## StalkleHeads company fundamentals: earnings, industries, valuation, the price
## identity, the split and dividends. See docs/stalkleheads-design.md §3.3-§3.6
## and §3.10a, and decisions.md D129-D135.


const G: EarningsRegime.Value = EarningsRegime.Value.GROWTH
const ST: EarningsRegime.Value = EarningsRegime.Value.STEADY
const SL: EarningsRegime.Value = EarningsRegime.Value.SLOWING
const DE: EarningsRegime.Value = EarningsRegime.Value.DECLINE
const DI: EarningsRegime.Value = EarningsRegime.Value.DISTRESS


func _profile(eps: float = 8.0, policy: int = 35, beta: int = 100, quality: int = 50) -> CompanyProfile:
	var profile: CompanyProfile = CompanyProfile.new()
	profile.id = &"test_company"
	profile.display_name = "Test Company"
	profile.ticker = &"TEST"
	profile.industry = &"test_industry"
	profile.starting_earnings_per_share = eps
	profile.payout_policy_percent = policy
	profile.industry_beta_percent = beta
	profile.quality = quality
	return profile


# ----------------------------------------------------------------- year 0

func test_a_company_opens_steady_at_eps_times_the_base_multiple() -> void:
	var company: CompanyState = CompanyState.new(_profile(9.6))
	assert_eq(company.regime, ST)
	assert_eq(company.years_in_regime, 0)
	assert_eq(company.multiple, 12.5)
	assert_eq(company.price, 120)
	assert_almost_eq(company.earnings_per_share(), 9.6, 0.000001)
	assert_eq(company.event_carry, 0.0)
	assert_eq(company.flow, 0.0)
	assert_eq(company.shares_outstanding, 1000)
	assert_almost_eq(company.revenue, 80000.0, 0.001, "profit 9,600 at a 12% margin")


# --------------------------------------------------------------- earnings

func test_margin_moves_one_third_of_the_way_to_its_target() -> void:
	var company: CompanyState = CompanyState.new(_profile())
	company.regime = DI
	company.move_accounts(-30, 0.0, 10)
	assert_almost_eq(company.margin_percent, 12.0 + (1.0 - 12.0) / 3.0, 0.000001)
	company.move_accounts(-30, 0.0, 10)
	assert_almost_eq(company.margin_percent, 8.3333333 + (1.0 - 8.3333333) / 3.0, 0.0001)


func test_revenue_moves_by_own_growth_plus_the_industry_through_beta() -> void:
	var company: CompanyState = CompanyState.new(_profile(8.0, 35, 150))
	var before: float = company.revenue
	company.regime = ST
	company.move_accounts(4, -10.0, 10)
	# own +4, industry -10 at beta 150 -> -15; total -11%.
	assert_almost_eq(company.revenue_growth_percent, -11.0, 0.000001)
	assert_almost_eq(company.revenue, before * 0.89, 0.001)
	assert_almost_eq(company.profit, company.revenue * company.margin_percent / 100.0, 0.000001)


func test_the_damping_ladder_scales_own_growth_in_long_matches() -> void:
	var short_match: CompanyState = CompanyState.new(_profile())
	var long_match: CompanyState = CompanyState.new(_profile())
	var longest: CompanyState = CompanyState.new(_profile())
	short_match.move_accounts(30, 0.0, 19)
	long_match.move_accounts(30, 0.0, 20)
	longest.move_accounts(30, 0.0, 50)
	assert_almost_eq(short_match.revenue_growth_percent, 30.0, 0.000001)
	assert_almost_eq(long_match.revenue_growth_percent, 24.0, 0.000001)
	assert_almost_eq(longest.revenue_growth_percent, 15.0, 0.000001)


func test_the_retention_factor_applies_to_positive_growth_only() -> void:
	assert_almost_eq(DividendRules.retained_growth(25.0, 0), 33.75, 0.000001)
	assert_almost_eq(DividendRules.retained_growth(25.0, 35), 25.0, 0.000001)
	assert_almost_eq(DividendRules.retained_growth(25.0, 80), 13.75, 0.000001)
	assert_eq(DividendRules.retained_growth(-10.0, 80), -10.0, "a high payer shrinks no slower")
	assert_eq(DividendRules.retained_growth(-10.0, 0), -10.0)
	assert_eq(DividendRules.retained_growth(0.0, 0), 0.0)


func test_retention_reaches_revenue_but_not_the_industry_share() -> void:
	var payer: CompanyState = CompanyState.new(_profile(8.0, 80))
	payer.move_accounts(20, 10.0, 10)
	# own 20 * 0.55 = 11, industry +10 untouched.
	assert_almost_eq(payer.revenue_growth_percent, 21.0, 0.000001)


## The draws that ship (D205): `EarningsYearResolver.draw_ahead` makes next
## year's draws a year early, one swing per industry in id order, then
## `draw_company_earnings` for each living company in the market's order: a
## regime roll and a growth roll from the landed regime's band. A twin RNG
## replays that contract by hand. docs/test-audit.md FE4.
func test_next_years_draws_are_one_swing_per_industry_then_two_per_living_company() -> void:
	var resolver: EarningsYearResolver = EarningsYearResolver.new()
	for seed_value: int in 40:
		var state: GameState = _draw_state([&"b_industry", &"a_industry"], 3)
		var companies: Array[CompanyState] = state.market.companies
		for index: int in companies.size():
			companies[index].regime = EarningsRegime.ALL[(seed_value + index) % 5]
			companies[index].years_in_regime = (seed_value + index) % 3
		state.stalk_by_id(companies[1].id).is_bankrupt = true

		var rng: RandomNumberGenerator = StalksFixture.rng(seed_value)
		var twin: RandomNumberGenerator = StalksFixture.rng(seed_value)
		var draws: KeptDraws = resolver.draw_ahead(state, rng)

		assert_eq(draws.industry_rolls[&"a_industry"],
			twin.randi_range(-IndustryState.SWING, IndustryState.SWING), "seed %d" % seed_value)
		assert_eq(draws.industry_rolls[&"b_industry"],
			twin.randi_range(-IndustryState.SWING, IndustryState.SWING), "seed %d" % seed_value)
		for company: CompanyState in [companies[0], companies[2]]:
			var landed: EarningsRegime.Value = RegimeRules.regime_for_roll(
				company.regime, twin.randi_range(1, 100), company.profile.quality, company.years_in_regime
			)
			var band: Vector2i = RegimeRules.GROWTH_BAND[landed]
			assert_eq(draws.regimes[company.id], landed, "seed %d" % seed_value)
			assert_eq(draws.growth_rolls[company.id], twin.randi_range(band.x, band.y), "seed %d" % seed_value)
		assert_false(draws.regimes.has(companies[1].id), "a bankrupt company draws nothing")
		assert_eq(draws.tide_roll, twin.randi_range(-ValuationRules.TIDE_SWING, ValuationRules.TIDE_SWING),
			"seed %d: the market tide's roll, last" % seed_value)
		assert_eq(rng.state, twin.state, "seed %d: no other draw" % seed_value)


func test_years_in_regime_counts_up_and_resets_on_change() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(7)
	var company: CompanyState = CompanyState.new(_profile())
	for year: int in 60:
		var was: EarningsRegime.Value = company.regime
		var aged: int = company.years_in_regime
		company.advance_earnings(0.0, 99, rng)
		if company.regime == was:
			assert_eq(company.years_in_regime, aged + 1)
		else:
			assert_eq(company.years_in_regime, 0)


# ------------------------------------------------- a year in DISTRESS (D384)

func test_the_share_of_revenue_kept_in_distress_is_price_less_the_loss_over_price() -> void:
	assert_almost_eq(CompanyState.kept_in_distress(200, 2), 0.99, 0.000001)
	assert_almost_eq(CompanyState.kept_in_distress(10, 2), 0.8, 0.000001)
	assert_almost_eq(CompanyState.kept_in_distress(3, 2), 1.0 / 3.0, 0.000001)
	assert_eq(CompanyState.kept_in_distress(2, 2), 0.0, "priced at the loss: nothing left")
	assert_eq(CompanyState.kept_in_distress(1, 2), 0.0, "priced under the loss: never below nothing")
	assert_eq(CompanyState.kept_in_distress(10, 0), 1.0, "no loss, nothing taken")
	assert_eq(CompanyState.kept_in_distress(0, 2), 1.0, "no price to measure it on")


func test_a_year_in_distress_cuts_revenue_by_the_loss_over_last_years_price() -> void:
	var company: CompanyState = CompanyState.new(_profile())
	company.price = 10
	var plain: CompanyState = company.copy()
	plain.replay_earnings(DI, -20, 0.0, 10, 0)
	company.replay_earnings(DI, -20, 0.0, 10, 2)

	assert_almost_eq(company.revenue, plain.revenue * 0.8, 0.0001)
	assert_almost_eq(company.margin_percent, plain.margin_percent, 0.000001, "the margin is not touched")
	assert_almost_eq(company.profit, company.revenue * company.margin_percent / 100.0, 0.0001)
	# The growth figure is the year's real change in revenue, cut included.
	assert_almost_eq(company.revenue_growth_percent, (100.0 + plain.revenue_growth_percent) * 0.8 - 100.0, 0.0001)
	assert_eq(company.price, 10, "earnings season does not set the price")


func test_the_games_own_loss_is_the_published_constant() -> void:
	var company: CompanyState = CompanyState.new(_profile())
	company.price = 10
	var stated: CompanyState = company.copy()
	company.replay_earnings(DI, -20, 0.0, 10)
	stated.replay_earnings(DI, -20, 0.0, 10, RegimeRules.DISTRESS_LOSS)
	assert_eq(company.revenue, stated.revenue)
	assert_gt(RegimeRules.DISTRESS_LOSS, 0)


func test_a_company_outside_distress_loses_nothing() -> void:
	for regime: EarningsRegime.Value in [G, ST, SL, DE]:
		var company: CompanyState = CompanyState.new(_profile())
		company.price = 3
		var plain: CompanyState = company.copy()
		plain.replay_earnings(regime, 0, 0.0, 10, 0)
		company.replay_earnings(regime, 0, 0.0, 10, 2)
		assert_eq(company.revenue, plain.revenue)
		assert_eq(company.revenue_growth_percent, plain.revenue_growth_percent)


func test_a_company_priced_at_or_under_the_loss_has_no_revenue_and_is_worthless() -> void:
	for price: int in [1, 2]:
		var company: CompanyState = CompanyState.new(_profile())
		company.price = price
		assert_false(company.is_worthless())
		company.replay_earnings(DI, -20, 0.0, 10, 2)
		assert_eq(company.revenue, 0.0)
		assert_eq(company.profit, 0.0)
		assert_almost_eq(company.revenue_growth_percent, -100.0, 0.000001)
		assert_true(company.is_worthless(), "no revenue left, whatever its price still says")


# ---------------------------------------------------------------- industries

func test_an_industry_roll_is_persistent_and_leans_with_sentiment() -> void:
	# Same seed, so the same raw roll; only the carried and tilt terms differ.
	var plain: float = IndustryState.next_performance(0.0, 0.0, StalksFixture.rng(3))
	var carried: float = IndustryState.next_performance(-20.0, 0.0, StalksFixture.rng(3))
	var tilted: float = IndustryState.next_performance(0.0, 20.0, StalksFixture.rng(3))
	if absf(plain) < 20.0:
		assert_almost_eq(carried - plain, -8.0, 0.000001, "40% of last year's -20 carried")
		assert_almost_eq(tilted - plain, 2.0, 0.000001, "10% of a +20 market")
	else:
		fail_test("seed 3 should give a roll inside the clamp; pick another seed")


func test_industry_performance_is_clamped_to_thirty() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(11)
	var outside: int = 0
	for i: int in 2000:
		var value: float = IndustryState.next_performance(30.0, 20.0, rng)
		if value > 30.0 or value < -30.0:
			outside += 1
	assert_eq(outside, 0)
	assert_eq(IndustryState.next_performance(100.0, 20.0, StalksFixture.rng(1)), 30.0)
	assert_eq(IndustryState.next_performance(-100.0, -20.0, StalksFixture.rng(1)), -30.0)


## Next year's swings are drawn in id order however the market holds its
## industries, so a seed draws the same match on every peer. Checked on the
## shipped path, `EarningsYearResolver.draw_ahead` (D205), against a twin RNG
## drawing in id order. docs/test-audit.md FE3.
func test_industries_draw_in_id_order_whatever_order_they_are_held_in() -> void:
	var resolver: EarningsYearResolver = EarningsYearResolver.new()
	var held: GameState = _draw_state([&"tech", &"energy", &"food"], 0)
	var reversed: GameState = _draw_state([&"food", &"energy", &"tech"], 0)
	var rng: RandomNumberGenerator = StalksFixture.rng(99)
	var other_rng: RandomNumberGenerator = StalksFixture.rng(99)
	var twin: RandomNumberGenerator = StalksFixture.rng(99)

	var held_draws: KeptDraws = resolver.draw_ahead(held, rng)
	var reversed_draws: KeptDraws = resolver.draw_ahead(reversed, other_rng)

	for industry_id: StringName in [&"energy", &"food", &"tech"]:
		var expected: int = twin.randi_range(-IndustryState.SWING, IndustryState.SWING)
		assert_eq(held_draws.industry_rolls[industry_id], expected, String(industry_id))
		assert_eq(reversed_draws.industry_rolls[industry_id], expected, String(industry_id))
	twin.randi_range(-ValuationRules.TIDE_SWING, ValuationRules.TIDE_SWING)
	assert_eq(rng.state, twin.state)
	assert_eq(other_rng.state, twin.state)


func test_one_industry_draws_once() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(5)
	var twin: RandomNumberGenerator = StalksFixture.rng(5)
	var draws: KeptDraws = EarningsYearResolver.new().draw_ahead(_draw_state([&"solo"], 0), rng)
	assert_eq(draws.industry_rolls[&"solo"], twin.randi_range(-IndustryState.SWING, IndustryState.SWING))
	assert_eq(draws.tide_roll, twin.randi_range(-ValuationRules.TIDE_SWING, ValuationRules.TIDE_SWING))
	assert_eq(rng.state, twin.state)


## The market tide (D387): a walk held within its limit, and a year's tide
## reaches every company's multiple alike and no company's revenue.
func test_the_market_tide_walks_within_its_limit() -> void:
	assert_eq(ValuationRules.tide_after(0.0, 30), 30.0)
	assert_eq(ValuationRules.tide_after(30.0, -50), -20.0, "the move stays: last year's plus the roll")
	assert_eq(ValuationRules.tide_after(100.0, 50), ValuationRules.TIDE_LIMIT)
	assert_eq(ValuationRules.tide_after(-100.0, -50), -ValuationRules.TIDE_LIMIT)


func test_the_market_tide_moves_the_multiple_and_not_the_accounts() -> void:
	var still: CompanyState = CompanyState.new(_profile())
	var lifted: CompanyState = CompanyState.new(_profile())
	still.reprice(0.0, 10.0, 0, 0)
	lifted.reprice(0.0, 10.0, 0, 0, PriceIdentity.FLOW_LIMIT_FRACTION, 50.0)
	assert_almost_eq(lifted.market_standing, IndustryState.standing_for(50.0), 0.000001)
	assert_almost_eq(lifted.multiple - still.multiple, lifted.market_standing, 0.000001,
		"the tide is turns of multiple, as an industry's standing is")
	assert_eq(lifted.industry_standing, still.industry_standing, "and is not the industry's")
	assert_eq(lifted.revenue, still.revenue)
	assert_eq(lifted.profit, still.profit)
	assert_gt(lifted.price, still.price)

	var rebuilt: CompanyState = lifted.copy()
	rebuilt.derive_readouts(0.0, 10.0, false, 50.0)
	assert_almost_eq(rebuilt.multiple, lifted.multiple, 0.000001, "a client rebuilds the same valuation")
	assert_almost_eq(rebuilt.fair_value, lifted.fair_value, 0.000001)


## A year moves the tide by the roll kept the year before, values every
## company on it, and a replayed year lands on the same tide.
func test_a_year_moves_the_tide_by_its_kept_roll() -> void:
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.STALKLEHEADS)
	var settings: GameSettings = StalksFixture.make_settings(10)
	settings.mode = GameMode.Value.STALKLEHEADS
	var state: GameState = EarningsMarket.new_game_state(library, settings)
	var resolver: EarningsYearResolver = EarningsYearResolver.new()
	var rng: RandomNumberGenerator = StalksFixture.rng(11)
	resolver.open_match(state, rng)
	var tide: float = 0.0
	for year: int in 6:
		var roll: int = state.market.next_draws.tide_roll
		var before: GameState = EarningsMarket.replay_state(state)
		var result: EarningsYearResult = resolver.advance_year(state, rng)
		tide = ValuationRules.tide_after(tide, roll)
		assert_eq(result.tide_roll, roll, "year %d uses the roll kept for it" % (year + 1))
		assert_eq(state.market.tide, tide)
		for company: CompanyState in state.market.companies:
			if not state.stalk_by_id(company.id).is_bankrupt:
				assert_almost_eq(company.market_standing, IndustryState.standing_for(tide), 0.000001)
		resolver.replay_year(before, result)
		assert_eq(before.market.tide, tide, "a client replaying the year has the host's tide")


## A hand-made market for `draw_ahead`: industries held in the order given and
## `company_count` companies, each with a board row so it counts as living.
## Built here rather than from the shipped roster, so adding content cannot
## change what these tests draw (D320).
func _draw_state(industry_ids: Array[StringName], company_count: int) -> GameState:
	var state: GameState = GameState.new(StalksFixture.make_settings(10))
	var market: EarningsMarket = EarningsMarket.new()
	for industry_id: StringName in industry_ids:
		var definition: IndustryDefinition = IndustryDefinition.new()
		definition.id = industry_id
		market.industries.append(IndustryState.new(definition))
	for index: int in company_count:
		var profile: CompanyProfile = _profile(8.0, 35, 100, 20 + index * 30)
		profile.id = StringName("company_%d" % index)
		market.companies.append(CompanyState.new(profile))
		var row: StalkDefinition = StalkDefinition.new()
		row.id = profile.id
		state.stalks.append(StalkState.new(row))
	state.market = market
	return state


func test_standing_is_six_hundredths_of_performance() -> void:
	assert_almost_eq(IndustryState.standing_for(20.0), 1.2, 0.000001)
	assert_almost_eq(IndustryState.standing_for(-30.0), -1.8, 0.000001)


# ---------------------------------------------------------------- valuation

func test_the_multiple_composes_from_its_four_terms() -> void:
	# 12.5 + 10 * 0.02 + 1.2 + 1.2 (GROWTH's premium, D151)
	assert_almost_eq(ValuationRules.multiple(10.0, 1.2, G), 15.1, 0.000001)
	assert_almost_eq(ValuationRules.multiple(0.0, 0.0, ST), 12.5, 0.000001)
	assert_almost_eq(ValuationRules.multiple(-5.0, -0.6, DI), 12.5 - 0.1 - 0.6 - 1.4, 0.000001)
	assert_almost_eq(ValuationRules.multiple(0.0, 0.0, SL), 12.74, 0.000001)
	assert_almost_eq(ValuationRules.multiple(0.0, 0.0, DE), 11.9, 0.000001)


func test_sentiment_is_clamped_to_twenty_before_it_reaches_the_multiple() -> void:
	assert_almost_eq(ValuationRules.multiple(100.0, 0.0, ST), 12.9, 0.000001)
	assert_almost_eq(ValuationRules.multiple(-100.0, 0.0, ST), 12.1, 0.000001)


func test_the_multiple_clamps_to_four_and_thirty() -> void:
	assert_eq(ValuationRules.multiple(0.0, 40.0, G), 30.0)
	assert_eq(ValuationRules.multiple(0.0, -40.0, DI), 4.0)


func test_fair_value_is_eps_times_the_multiple_and_clamps() -> void:
	assert_almost_eq(ValuationRules.fair_value(8.0, 14.5), 116.0, 0.000001)
	assert_eq(ValuationRules.fair_value(100.0, 30.0), 1200.0)
	assert_eq(ValuationRules.fair_value(-10.0, 12.5), -40.0)


# ---------------------------------------------------------- the price identity

func test_the_price_is_one_truncation_of_the_three_terms() -> void:
	assert_eq(PriceIdentity.price_of(99.9, 0.0, 0.0), 99)
	assert_eq(PriceIdentity.price_of(100.0, 5.5, -2.25), 103)
	assert_eq(PriceIdentity.price_of(-0.5, 0.0, 0.0), 0, "toward zero, like int / int")
	assert_eq(PriceIdentity.price_of(-3.5, 0.0, 0.0), -3)


func test_event_carry_halves_each_year_and_adds_this_years_event() -> void:
	assert_eq(PriceIdentity.carry_after(0.0, -12), -12.0)
	assert_eq(PriceIdentity.carry_after(-12.0, 0), -6.0)
	assert_eq(PriceIdentity.carry_after(-6.0, 10), 7.0)


func test_flow_persists_at_seventy_percent() -> void:
	assert_almost_eq(PriceIdentity.flow_after(4.0, 0, 1000, 100.0), 2.8, 0.000001)


func test_flow_gains_point_five_five_per_percent_of_shares_traded() -> void:
	# 10 of 1,000 shares is 1%.
	assert_almost_eq(PriceIdentity.flow_after(0.0, 10, 1000, 100.0), 0.55, 0.000001)
	assert_almost_eq(PriceIdentity.flow_after(0.0, -10, 1000, 100.0), -0.55, 0.000001)


func test_the_flow_clamp_is_five_percent_of_fair_value() -> void:
	# Asserted as a constant: §2.4 measured 18% restores the dominant strategy.
	assert_eq(PriceIdentity.FLOW_LIMIT_FRACTION, 0.05)
	assert_eq(PriceIdentity.flow_after(0.0, 1_000_000, 1000, 120.0), 6.0)
	assert_eq(PriceIdentity.flow_after(0.0, -1_000_000, 1000, 120.0), -6.0)
	assert_eq(PriceIdentity.flow_after(50.0, 0, 1000, 120.0), 6.0, "old flow is clamped too")


func test_a_desk_buying_every_share_cannot_push_past_the_clamp() -> void:
	var company: CompanyState = CompanyState.new(_profile(8.0))
	for year: int in 10:
		company.reprice(0.0, 0.0, 0, company.shares_outstanding * 10)
		assert_true(company.flow <= company.fair_value * 0.05 + 0.000001)
	assert_eq(company.flow, PriceIdentity.flow_limit(company.fair_value), "held at the clamp")


func test_a_player_share_and_an_npc_share_count_the_same() -> void:
	# The identity takes one net figure; there is no way to tell it who traded.
	# 30 NPC shares bought + 20 player shares bought == 50 shares bought.
	var mixed: float = PriceIdentity.flow_after(0.0, 30 + 20, 1000, 100.0)
	var single: float = PriceIdentity.flow_after(0.0, 50, 1000, 100.0)
	assert_eq(mixed, single)


func test_the_flow_bound_never_inverts_for_a_negative_fair_value() -> void:
	assert_almost_eq(PriceIdentity.flow_after(0.0, 1000, 1000, -40.0), 2.0, 0.000001)


func test_reprice_sets_the_price_from_the_identity() -> void:
	var company: CompanyState = CompanyState.new(_profile(8.0))
	company.reprice(10.0, 20.0, -12, 30)
	assert_almost_eq(company.multiple, 12.5 + 0.2 + 1.2 + 0.0, 0.000001)
	assert_almost_eq(company.fair_value, 8.0 * company.multiple, 0.000001)
	assert_eq(company.event_carry, -12.0)
	assert_almost_eq(company.flow, 3.0 * 0.55, 0.000001)
	assert_eq(company.price, int(company.fair_value + company.event_carry + company.flow))


# --------------------------------------------------------------------- split

func test_the_split_is_value_neutral_and_the_identity_still_holds() -> void:
	var company: CompanyState = CompanyState.new(_profile(25.6))
	company.event_carry = 8.0
	company.flow = 4.0
	company.price = PriceIdentity.price_of(company.fair_value, company.event_carry, company.flow)
	assert_eq(company.price, 332)
	var eps_before: float = company.earnings_per_share()
	var market_cap: int = company.price * company.shares_outstanding

	assert_true(company.split_if_above())
	assert_eq(company.price, 166)
	assert_eq(company.shares_outstanding, 2000)
	assert_almost_eq(company.earnings_per_share(), eps_before / 2.0, 0.000001)
	assert_almost_eq(company.fair_value, 160.0, 0.000001)
	assert_eq(company.event_carry, 4.0)
	assert_eq(company.flow, 2.0)
	assert_eq(company.price * company.shares_outstanding, market_cap)
	assert_eq(company.price, PriceIdentity.price_of(company.fair_value, company.event_carry, company.flow))
	assert_true(company.did_split)


func test_the_design_documents_worked_split() -> void:
	# §3.6: price 320, eps 25.60, multiple 12.5 -> eps 12.80, fair 160, price 160.
	var company: CompanyState = CompanyState.new(_profile(25.6))
	assert_eq(company.price, 320)
	company.split_if_above()
	assert_eq(company.price, 160)
	assert_almost_eq(company.earnings_per_share(), 12.8, 0.000001)
	company.reprice(0.0, 0.0, 0, 0)
	assert_eq(company.price, 160, "repricing after the split changes nothing")


func test_an_odd_price_rounds_up_and_sits_at_most_one_above_the_identity() -> void:
	var company: CompanyState = CompanyState.new(_profile(26.68))
	assert_eq(company.price, 333)
	company.split_if_above()
	assert_eq(company.price, 167, "rounding up, as D22")
	var identity: int = PriceIdentity.price_of(company.fair_value, company.event_carry, company.flow)
	assert_true(company.price - identity >= 0 and company.price - identity <= 1)


func test_three_hundred_does_not_split_and_three_hundred_and_one_does() -> void:
	var at: CompanyState = CompanyState.new(_profile(24.0))
	assert_eq(at.price, 300)
	assert_false(at.split_if_above())
	assert_eq(at.price, 300)
	var above: CompanyState = CompanyState.new(_profile(24.1))
	assert_eq(above.price, 301)
	assert_true(above.split_if_above())


# ------------------------------------------------------------------ dividends

func test_a_policy_of_zero_never_pays() -> void:
	for regime: EarningsRegime.Value in EarningsRegime.ALL:
		for eps: float in [0.5, 3.0, 9.6, 40.0, 250.0]:
			assert_eq(DividendRules.dividend_tenths(eps, 0, regime), 0)


func test_distress_never_pays_whatever_the_policy() -> void:
	for policy: int in [0, 35, 80, 100]:
		assert_eq(DividendRules.dividend_tenths(50.0, policy, DI), 0)


func test_a_policy_of_35_reproduces_the_single_regime_table() -> void:
	# The policy is 35% scaled by the published regime table. STEADY pays the
	# policy exactly. The earlier single table (0.10 / 0.35 / 0.30 / 0.20 / 0)
	# is reproduced to within a hundredth, not exactly - see D135.
	var single: Dictionary[EarningsRegime.Value, float] = {
		G: 0.10, ST: 0.35, SL: 0.30, DE: 0.20, DI: 0.0,
	}
	for regime: EarningsRegime.Value in EarningsRegime.ALL:
		var ratio: float = DividendRules.payout_ratio(35, regime)
		assert_almost_eq(ratio, 0.35 * RegimeRules.PAYOUT_SCALE[regime], 0.0000001)
		assert_almost_eq(ratio, single[regime], 0.01, EarningsRegime.name_of(regime))
	assert_eq(DividendRules.payout_ratio(35, ST), 0.35)


func test_the_regime_scales_are_the_published_ones() -> void:
	assert_eq(RegimeRules.PAYOUT_SCALE[G], 0.30)
	assert_eq(RegimeRules.PAYOUT_SCALE[ST], 1.00)
	assert_eq(RegimeRules.PAYOUT_SCALE[SL], 0.85)
	assert_eq(RegimeRules.PAYOUT_SCALE[DE], 0.55)
	assert_eq(RegimeRules.PAYOUT_SCALE[DI], 0.0)


func test_the_dividend_is_kept_in_tenths_truncated_toward_zero() -> void:
	# 9.6 * 0.60 = 5.76
	assert_eq(DividendRules.dividend_tenths(9.6, 60, ST), 57)
	# 2.5 * 0.35 = 0.875: under a dollar a share, and still owed (D385). In
	# whole dollars this company paid nothing.
	assert_eq(DividendRules.dividend_tenths(2.5, 35, ST), 8)
	# 0.25 * 0.35 = 0.0875: under a tenth, so nothing.
	assert_eq(DividendRules.dividend_tenths(0.25, 35, ST), 0)
	assert_eq(DividendRules.dividend_tenths(-20.0, 80, ST), 0, "losses never charge a holder")


func test_a_holding_is_paid_in_whole_dollars_with_the_fraction_dropped_once() -> void:
	assert_eq(DividendRules.paid_on(10, 7), 7)
	assert_eq(DividendRules.paid_on(1, 7), 0, "one share at 0.7 is under a dollar")
	assert_eq(DividendRules.paid_on(3, 7), 2, "2.1, not three times nothing")
	assert_eq(DividendRules.paid_on(100, 57), 570)
	assert_eq(DividendRules.paid_on(7, 30), 21, "a whole-dollar dividend is as it was")
	assert_eq(DividendRules.paid_on(0, 30), 0)
	assert_eq(DividendRules.paid_on(MoneyRules.CEILING, 30), MoneyRules.CEILING / 10, "held at the money ceiling, never wrapped")


func test_a_dividend_is_written_to_one_place_and_none_as_a_plain_zero() -> void:
	assert_eq(Palette.format_dividend(7), "0.7")
	assert_eq(Palette.format_dividend(30), "3.0")
	assert_eq(Palette.format_dividend(125), "12.5")
	assert_eq(Palette.format_dividend(0), "0")


func test_the_retention_factor_values() -> void:
	assert_almost_eq(DividendRules.retention_factor(0), 1.35, 0.000001)
	assert_almost_eq(DividendRules.retention_factor(35), 1.00, 0.000001)
	assert_almost_eq(DividendRules.retention_factor(80), 0.55, 0.000001)


func test_a_company_pays_from_its_own_earnings_and_regime() -> void:
	var company: CompanyState = CompanyState.new(_profile(12.0, 80))
	assert_eq(company.dividend_tenths(), 96, "12 * 0.80 = 9.6")
	company.regime = G
	assert_eq(company.dividend_tenths(), 28, "12 * 0.80 * 0.30 = 2.88")
