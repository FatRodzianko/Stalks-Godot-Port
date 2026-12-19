extends GutTest
## StalkleHeads phase S7, the half with no screen: the figures the tabs show
## (`MarketReadouts`), the year digest (`YearDigest`), the per-year record the
## history keeps (`EarningsYearResult.companies_after`) and the text charts
## (`TextChart`), and the short squeeze in words (`YearEventText`). See
## docs/stalkleheads-design.md §6.3, §7 and decisions.md D179, D213, D220.
##
## Each readout is checked against an independent working-out from the raw
## state, over seeded matches, so a readout that drifts from what it claims to
## be fails here rather than on screen.


const SEED: int = 4242

## The two industries of the hand-built history (FH7).
const TOOLS: StringName = &"hand_tools"
const OTHER: StringName = &"hand_other"


func _match(years: int, seed_value: int = SEED) -> WireMatch:
	var played: WireMatch = WireMatch.start(seed_value, 3, 30)
	played.play(years)
	return played


# --------------------------------------------------------- the year record

## Every year records every company as it ended the year: the record's price
## is the board's closing price, splits and failures included.
func test_each_year_records_every_company_as_it_closed() -> void:
	var played: WireMatch = WireMatch.start(11, 3, 30)
	for _year: int in 25:
		var result: EarningsYearResult = WireMatch.play_year(played.authority)
		assert_eq(result.companies_after.size(), played.state.market.companies.size())
		for change: StalkYearChange in result.stalk_changes:
			var record: CompanyState = result.companies_after.get(change.stalk_id)
			if record == null:
				continue
			assert_eq(record.price, change.price_after, "%s year %d" % [change.stalk_id, result.year])
		assert_eq(result.fund_level_after, played.state.market.fund_level)


## The record is a copy: the next year moving the company does not move it.
func test_a_years_record_does_not_move_with_later_years() -> void:
	var played: WireMatch = WireMatch.start(SEED, 3, 30)
	var first: EarningsYearResult = WireMatch.play_year(played.authority)
	var company_id: StringName = played.state.market.companies[0].id
	var revenue: float = first.companies_after[company_id].revenue
	played.play(3)
	assert_eq(first.companies_after[company_id].revenue, revenue)


## Year 0 is the profile's opening figures; later years are their records.
func test_company_in_year_reads_year_zero_from_the_profile() -> void:
	var played: WireMatch = _match(4)
	var company: CompanyState = played.state.market.companies[0]
	var opening: CompanyState = MarketReadouts.company_in_year(played.state, company.id, 0)
	assert_eq(opening.price, CompanyState.new(company.profile).price)
	var latest: CompanyState = MarketReadouts.company_in_year(played.state, company.id, 4)
	assert_eq(latest.revenue, company.revenue)
	assert_null(MarketReadouts.company_in_year(played.state, company.id, 5), "a year not played")


func test_company_history_is_the_latest_years_oldest_first() -> void:
	var played: WireMatch = _match(7)
	var company_id: StringName = played.state.market.companies[2].id
	var series: Array[CompanyState] = MarketReadouts.company_history(played.state, company_id, 5)
	assert_eq(series.size(), 5)
	assert_eq(MarketReadouts.history_years(played.state, 5), [3, 4, 5, 6, 7] as Array[int])
	assert_eq(series[4].revenue, played.state.market.company_by_id(company_id).revenue)

	var early: WireMatch = _match(1)
	assert_eq(MarketReadouts.company_history(early.state, company_id, 5).size(), 2, "years 0 and 1")


# --------------------------------------------------------------- P/E

func test_a_pe_without_earnings_is_no_figure() -> void:
	assert_almost_eq(MarketReadouts.price_earnings(120, 8.0), 15.0, 0.0001)
	assert_true(is_nan(MarketReadouts.price_earnings(120, 0.0)))
	assert_true(is_nan(MarketReadouts.price_earnings(120, -2.5)), "a loss-maker has no P/E")
	assert_true(is_nan(MarketReadouts.price_earnings(0, 8.0)), "nor a failed company")


## The industry average is the mean of its living members' P/Es, worked out
## here from the board prices and the accounts directly.
func test_the_industry_average_pe_is_its_members_mean() -> void:
	var played: WireMatch = _match(6)
	var state: GameState = played.state
	for industry: IndustryState in state.market.industries:
		var total: float = 0.0
		var counted: int = 0
		for company: CompanyState in state.market.companies:
			if company.profile.industry != industry.id:
				continue
			var row: StalkState = state.stalk_by_id(company.id)
			var eps: float = company.profit / float(company.shares_outstanding)
			if row.is_bankrupt or eps <= 0.0:
				continue
			total += float(row.price) / eps
			counted += 1
		var expected: float = NAN if counted == 0 else total / float(counted)
		var actual: float = MarketReadouts.industry_average_pe(state, industry.id)
		if counted == 0:
			assert_true(is_nan(actual), String(industry.id))
		else:
			assert_almost_eq(actual, expected, 0.0001, String(industry.id))


# ------------------------------------------- one year's record, by hand
#
# The company charts read a past year through `dividend_in` and
# `industry_average_pe_in`. These build the history themselves, so every
# expected figure is written out here, not worked out by the code under test
# and not drawn from the shipped companies (docs/test-audit.md FH7, D320).

func _hand_profile(id: StringName, industry: StringName) -> CompanyProfile:
	var profile: CompanyProfile = CompanyProfile.new()
	profile.id = id
	profile.industry = industry
	profile.shares_outstanding = 100
	return profile


## Four companies: three in TOOLS, one in OTHER, at year 0 only.
func _hand_state() -> GameState:
	var state: GameState = GameState.new()
	state.market = EarningsMarket.new()
	for id: StringName in [&"hand_a", &"hand_b", &"hand_c"]:
		state.market.companies.append(CompanyState.new(_hand_profile(id, TOOLS)))
	state.market.companies.append(CompanyState.new(_hand_profile(&"hand_d", OTHER)))
	return state


## Appends `year`'s result with each company at `figures[id]` =
## [price, profit, shares] and `dividends` as paid.
func _add_year(state: GameState, year: int, figures: Dictionary, dividends: Dictionary[StringName, int]) -> void:
	var result: EarningsYearResult = EarningsYearResult.new()
	result.year = year
	result.dividend_tenths = dividends
	for company: CompanyState in state.market.companies:
		var record: CompanyState = CompanyState.new(company.profile)
		var row: Array = figures[company.id]
		record.price = row[0]
		record.profit = row[1]
		record.shares_outstanding = row[2]
		result.companies_after[company.id] = record
	state.history.append(result)
	state.year = year


func test_the_dividend_in_a_year_is_what_that_year_paid() -> void:
	var state: GameState = _hand_state()
	var flat: Dictionary = {
		&"hand_a": [100, 1000.0, 100], &"hand_b": [100, 1000.0, 100],
		&"hand_c": [100, 1000.0, 100], &"hand_d": [100, 1000.0, 100],
	}
	_add_year(state, 1, flat, {&"hand_a": 3, &"hand_d": 7} as Dictionary[StringName, int])
	_add_year(state, 2, flat, {&"hand_a": 5} as Dictionary[StringName, int])
	assert_eq(MarketReadouts.dividend_in(state, &"hand_a", 0), 0, "year 0 paid none")
	assert_eq(MarketReadouts.dividend_in(state, &"hand_a", 1), 3)
	assert_eq(MarketReadouts.dividend_in(state, &"hand_a", 2), 5)
	assert_eq(MarketReadouts.dividend_in(state, &"hand_d", 1), 7)
	assert_eq(MarketReadouts.dividend_in(state, &"hand_d", 2), 0, "nothing paid that year")
	assert_eq(MarketReadouts.dividend_in(state, &"hand_b", 1), 0, "a company that paid nothing")
	assert_eq(MarketReadouts.dividend_in(state, &"hand_a", 3), 0, "a year not played")


## The mean of that year's P/Es in the industry, leaving out a company with no
## earnings and every company of another industry.
func test_an_industrys_pe_in_a_year_is_its_earners_mean() -> void:
	var state: GameState = _hand_state()
	# Year 1: a at 100 / (1000 / 100) = 10, b at 60 / (200 / 100) = 30, c a
	# loss-maker, d (another industry) at 50. TOOLS: (10 + 30) / 2 = 20.
	_add_year(state, 1, {
		&"hand_a": [100, 1000.0, 100], &"hand_b": [60, 200.0, 100],
		&"hand_c": [80, -50.0, 100], &"hand_d": [500, 1000.0, 100],
	}, {} as Dictionary[StringName, int])
	# Year 2: a at 200 / 10 = 20, b at 120 / 4 = 30 (its shares doubled), c
	# with no earnings at all. TOOLS: (20 + 30) / 2 = 25.
	_add_year(state, 2, {
		&"hand_a": [200, 1000.0, 100], &"hand_b": [120, 800.0, 200],
		&"hand_c": [80, 0.0, 100], &"hand_d": [500, 1000.0, 100],
	}, {} as Dictionary[StringName, int])
	assert_almost_eq(MarketReadouts.industry_average_pe_in(state, TOOLS, 1), 20.0, 0.0001)
	assert_almost_eq(MarketReadouts.industry_average_pe_in(state, TOOLS, 2), 25.0, 0.0001)
	assert_almost_eq(MarketReadouts.industry_average_pe_in(state, OTHER, 1), 50.0, 0.0001)
	assert_true(is_nan(MarketReadouts.industry_average_pe_in(state, TOOLS, 3)), "a year not played")


## An industry whose only company earned nothing has no average at all.
func test_an_industry_with_no_earner_has_no_pe_that_year() -> void:
	var state: GameState = _hand_state()
	_add_year(state, 1, {
		&"hand_a": [100, 1000.0, 100], &"hand_b": [100, 1000.0, 100],
		&"hand_c": [100, 1000.0, 100], &"hand_d": [500, -10.0, 100],
	}, {} as Dictionary[StringName, int])
	assert_true(is_nan(MarketReadouts.industry_average_pe_in(state, OTHER, 1)))


func test_market_share_sums_to_a_hundred_within_an_industry() -> void:
	var played: WireMatch = _match(9)
	for industry: IndustryState in played.state.market.industries:
		var total: float = 0.0
		for company: CompanyState in MarketReadouts.living_members(played.state, industry.id):
			total += MarketReadouts.market_share_percent(played.state, company)
		if not MarketReadouts.living_members(played.state, industry.id).is_empty():
			assert_almost_eq(total, 100.0, 0.001, String(industry.id))


## The industries' revenue shares of the whole market sum to a hundred too.
func test_industry_revenue_shares_sum_to_a_hundred() -> void:
	var played: WireMatch = _match(5)
	var total: float = 0.0
	for industry: IndustryState in played.state.market.industries:
		total += MarketReadouts.industry_revenue_share_percent(played.state, industry.id)
	assert_almost_eq(total, 100.0, 0.001)


func test_industry_compound_move_compounds_its_years() -> void:
	var played: WireMatch = _match(6)
	var industry_id: StringName = played.state.market.industries[0].id
	var factor: float = 1.0
	for year: int in [4, 5, 6]:
		factor *= 1.0 + MarketReadouts.result_for_year(played.state, year).industry_performance[industry_id] / 100.0
	assert_almost_eq(
		MarketReadouts.industry_compound_percent(played.state, industry_id, 3),
		(factor - 1.0) * 100.0, 0.0001,
	)


# ---------------------------------------------------------------- regime

## §14 q8: the regime is named on screen, counting its first year as the 1st.
func test_the_regime_caption_counts_from_the_first_year() -> void:
	var played: WireMatch = _match(3)
	var company: CompanyState = played.state.market.companies[0]
	company.regime = EarningsRegime.Value.SLOWING
	company.years_in_regime = 1
	assert_eq(MarketReadouts.regime_caption(played.state, company), "SLOWING, 2nd year")
	company.years_in_regime = 0
	assert_eq(MarketReadouts.regime_caption(played.state, company), "SLOWING, 1st year")


func test_ordinals() -> void:
	var expected: Dictionary[int, String] = {
		1: "1st", 2: "2nd", 3: "3rd", 4: "4th", 11: "11th", 12: "12th",
		13: "13th", 21: "21st", 22: "22nd", 101: "101st", 111: "111th",
	}
	for value: int in expected:
		assert_eq(MarketReadouts.ordinal(value), expected[value])


# ----------------------------------------------------------------- market

func test_the_index_levels_start_at_the_rows_opening_price() -> void:
	var played: WireMatch = _match(5)
	var levels: Array[float] = MarketReadouts.fund_levels(played.state)
	assert_eq(levels.size(), 6, "years 0 to 5")
	var index_row: StalkState = played.state.stalk_by_id(EarningsMarket.INDEX_ID)
	assert_eq(levels[0], float(index_row.definition.starting_price))
	assert_eq(int(levels[5]), index_row.price)


## (D410) The market index is the fund's level with each of the fund's splits
## put back: the same as the fund's level until the fund splits, and never
## halved after.
func test_the_market_index_never_splits() -> void:
	var splits_seen: int = 0
	for seed_value: int in range(1, 40):
		var state: GameState = _match(15, seed_value).state
		var fund: Array[float] = MarketReadouts.fund_levels(state)
		var index: Array[float] = MarketReadouts.market_index_levels(state)
		assert_eq(index.size(), fund.size())
		var times: float = 1.0
		for year: int in fund.size():
			if MarketReadouts.fund_split_in(state, year):
				times *= 2.0
				splits_seen += 1
				var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
				var grown: float = index[year - 1] * (100.0 + result.index_move_percent) / 100.0
				assert_almost_eq(index[year], grown, 0.001, "a split year moves by the index move alone")
			assert_almost_eq(index[year], fund[year] * times, 0.0001, "seed %d year %d" % [seed_value, year])
	assert_gt(splits_seen, 0, "expected a fund split in the searched matches")


func test_breadth_counts_the_companies_that_rose() -> void:
	var played: WireMatch = _match(4)
	var latest: EarningsYearResult = played.state.latest_result()
	var rose: int = 0
	for change: StalkYearChange in latest.stalk_changes:
		if latest.ledgers.has(change.stalk_id) and change.price_after > change.price_before:
			rose += 1
	var breadth: Vector2i = MarketReadouts.breadth(played.state)
	assert_eq(breadth.x, rose)
	assert_eq(breadth.y, latest.ledgers.size())


func test_bull_years_counts_the_latest_moods() -> void:
	var played: WireMatch = _match(12)
	var bull: int = 0
	for result: YearResult in played.state.history.slice(2):
		bull += int(result.mood == MarketMood.Value.BULL)
	assert_eq(MarketReadouts.bull_years(played.state, 10), Vector2i(bull, 10))


## The market P/E of a past year is what `market_pe` gave then, so the
## change on the year is this year's less last year's. The bond's rate
## changes by what is shown now less what the latest year paid (D389).
func test_the_market_pe_of_a_past_year_is_what_it_was_then() -> void:
	var opening: WireMatch = _match(0)
	assert_eq(MarketReadouts.market_pe_change(opening.state), 0.0, "nothing to compare before year 1")
	assert_eq(MarketReadouts.bond_rate_change_tenths(opening.state), 0)
	var before: float = NAN
	for years: int in [3, 4]:
		var played: WireMatch = _match(years)
		var now: float = MarketReadouts.market_pe(played.state)
		assert_almost_eq(MarketReadouts.market_pe_in_year(played.state, years), now, 0.000001, "year %d" % years)
		if not is_nan(before):
			assert_almost_eq(MarketReadouts.market_pe_in_year(played.state, years - 1), before, 0.000001)
			assert_almost_eq(MarketReadouts.market_pe_change(played.state), now - before, 0.000001)
		before = now
		var paid: int = (played.state.latest_result() as EarningsYearResult).dividend_tenths[EarningsMarket.BOND_ID]
		assert_eq(MarketReadouts.bond_rate_before_tenths(played.state), paid, "year %d" % years)
		assert_eq(
			MarketReadouts.bond_rate_change_tenths(played.state),
			MarketReadouts.dividend_shown(played.state, EarningsMarket.BOND_ID) - paid,
		)


## D409: the fund's prices restated for its own splits. A year before a split
## reads half; the split year's own price is the board's; and the price before
## the split is the one the year's move was measured to.
func test_the_funds_prices_are_adjusted_for_its_splits() -> void:
	var split_years_seen: int = 0
	for seed_value: int in range(1, 40):
		var played: WireMatch = _match(15, seed_value)
		var state: GameState = played.state
		var levels: Array[int] = MarketReadouts.fund_prices(state)
		var adjusted: Array[float] = MarketReadouts.fund_prices_adjusted(state)
		assert_eq(levels[levels.size() - 1], state.stalk_by_id(EarningsMarket.INDEX_ID).price, "the last is the board's price now")
		assert_eq(adjusted.size(), levels.size())
		var splits_after: int = 0
		for year: int in range(levels.size() - 1, -1, -1):
			assert_almost_eq(adjusted[year], float(levels[year]) / pow(2.0, splits_after), 0.0001, "seed %d year %d" % [seed_value, year])
			if year == 0:
				assert_false(MarketReadouts.fund_split_in(state, year))
				continue
			var change: StalkYearChange = MarketReadouts.result_for_year(state, year).change_for(EarningsMarket.INDEX_ID)
			assert_eq(MarketReadouts.fund_split_in(state, year), change.did_split)
			if change.did_split:
				splits_after += 1
				split_years_seen += 1
				var before_split: int = MarketReadouts.fund_price_before_split(state, year)
				assert_gt(before_split, PriceIdentity.SPLIT_ABOVE, "it split because it was above the line")
				assert_eq(PriceIdentity.split_price(before_split), change.price_after)
			else:
				assert_eq(MarketReadouts.fund_price_before_split(state, year), change.price_after)
		if split_years_seen >= 3:
			break
	assert_gt(split_years_seen, 0, "set-up: the fund split in some match")


## D406: what the index fund is made of: every living company, its share its
## value out of all of theirs, the largest first, summing to 100.
func test_the_funds_holdings_are_every_living_company_by_value() -> void:
	var opening: WireMatch = _match(0)
	assert_eq(MarketReadouts.fund_holdings(opening.state).size(), opening.state.market.companies.size())
	var failed_seen: int = 0
	for seed_value: int in range(1, 5):
		var state: GameState = _match(20, seed_value).state
		var holdings: Array[Array] = MarketReadouts.fund_holdings(state)
		var total_value: float = 0.0
		var living: int = 0
		for company: CompanyState in state.market.companies:
			if state.stalk_by_id(company.id).is_bankrupt:
				failed_seen += 1
				continue
			living += 1
			total_value += float(company.price) * float(company.shares_outstanding)
		assert_eq(holdings.size(), living, "seed %d" % seed_value)
		var sum: float = 0.0
		for index: int in holdings.size():
			var company: CompanyState = state.market.company_by_id(holdings[index][0])
			assert_false(state.stalk_by_id(company.id).is_bankrupt)
			assert_almost_eq(
				holdings[index][1] as float,
				float(company.price) * float(company.shares_outstanding) * 100.0 / total_value,
				0.000001,
			)
			if index > 0:
				assert_true(holdings[index - 1][1] >= holdings[index][1], "largest first")
			sum += holdings[index][1]
		assert_almost_eq(sum, 100.0, 0.0001)
	assert_gt(failed_seen, 0, "set-up: some company had failed and was left out")


## D405: the year a company failed in is on record; its ledger that year ends
## at 0; and its history can be read up to that year from any later one.
func test_a_failed_companys_record_stops_at_the_year_it_failed() -> void:
	var checked: int = 0
	for seed_value: int in range(1, 9):
		var played: WireMatch = _match(20, seed_value)
		var state: GameState = played.state
		for company: CompanyState in state.market.companies:
			var year: int = MarketReadouts.failed_in_year(state, company.id)
			if not state.stalk_by_id(company.id).is_bankrupt:
				assert_eq(year, -1, "%s has not failed" % company.id)
				continue
			checked += 1
			assert_between(year, 1, 20)
			var ledger: PriceLedger = MarketReadouts.result_for_year(state, year).ledger_for(company.id)
			assert_eq(ledger.price_after, 0, "seed %d %s" % [seed_value, company.id])
			assert_true(ledger.is_balanced(), str(ledger))
			var history: Array[CompanyState] = MarketReadouts.company_history(state, company.id, 5, year)
			var years: Array[int] = MarketReadouts.history_years(state, 5, year)
			assert_eq(history.size(), years.size())
			assert_eq(years[years.size() - 1], year)
			assert_eq(history[history.size() - 1].price, 0)
			assert_gt(history[history.size() - 2].price, 0, "the year before it was alive")
	assert_gt(checked, 0, "set-up: some company failed")
	var opening: WireMatch = _match(3)
	assert_eq(MarketReadouts.history_years(opening.state, 5), [0, 1, 2, 3] as Array[int])


## D403: the rate the bond paid in a year is what that year's record says it
## paid a share, over its price of 100. Year 0 paid nothing.
func test_the_bonds_rate_in_a_past_year() -> void:
	var played: WireMatch = _match(5)
	assert_eq(MarketReadouts.bond_rate_percent_in(played.state, 0), 0.0)
	for year: int in range(1, 6):
		var paid: int = MarketReadouts.result_for_year(played.state, year).dividend_tenths[EarningsMarket.BOND_ID]
		assert_almost_eq(MarketReadouts.bond_rate_percent_in(played.state, year), float(paid) / 10.0, 0.000001, "year %d" % year)
	assert_almost_eq(
		MarketReadouts.bond_rate_percent_in(played.state, 5),
		float(MarketReadouts.bond_rate_before_tenths(played.state)) / 10.0,
		0.000001,
	)


## The board's DIV is what the row paid last year; at year 0, what it would.
## The bond's is what it will pay for the year now open (D389).
func test_the_dividend_shown_is_last_years_payout() -> void:
	var opening: WireMatch = _match(0)
	var company: CompanyState = opening.state.market.companies[0]
	assert_eq(MarketReadouts.dividend_shown(opening.state, company.id), company.dividend_tenths())

	var played: WireMatch = _match(5)
	var latest: EarningsYearResult = played.state.latest_result()
	for row: StalkState in played.state.stalks:
		if row.is_bankrupt:
			assert_eq(MarketReadouts.dividend_shown(played.state, row.id), 0)
		elif row.id == EarningsMarket.BOND_ID:
			var coming: int = EarningsMarket.bond_coupon_tenths_at(row.definition, played.state.market.tide)
			assert_eq(MarketReadouts.dividend_shown(played.state, row.id), coming)
			assert_almost_eq(MarketReadouts.risk_free_percent(played.state), float(coming) / 10.0, 0.000001,
				"and the risk-free rate is that coupon on the bond's price of 100")
		else:
			assert_eq(MarketReadouts.dividend_shown(played.state, row.id), latest.dividend_tenths[row.id])


# ------------------------------------------------------------------- desk

## Before the desk has traded, every strategy is where it started: 0%.
func test_the_desk_returns_nothing_before_it_trades() -> void:
	var opening: WireMatch = _match(0)
	var returns: Dictionary[NpcStrategy.Value, float] = MarketReadouts.desk_returns(opening.state)
	assert_eq(returns.size(), NpcStrategy.ALL.size())
	for strategy: NpcStrategy.Value in returns:
		assert_eq(returns[strategy], 0.0)


func test_a_strategys_return_is_its_traders_worth_against_their_start() -> void:
	var played: WireMatch = _match(8)
	var returns: Dictionary[NpcStrategy.Value, float] = MarketReadouts.desk_returns(played.state)
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		var worth: int = 0
		var started: int = 0
		for trader: NpcTraderState in played.state.market.desk.traders:
			if trader.strategy == strategy:
				worth += trader.worth(played.state)
				started += trader.definition.starting_cash
		assert_almost_eq(returns[strategy], float(worth - started) * 100.0 / float(started), 0.0001)
	var order: Array[NpcStrategy.Value] = MarketReadouts.strategies_by_return(played.state)
	for index: int in order.size() - 1:
		assert_true(returns[order[index]] >= returns[order[index + 1]], "best first")


func test_short_interest_lists_what_the_desk_is_short_most_first() -> void:
	var found: bool = false
	for seed_value: int in [11, 4242, 90210]:
		var played: WireMatch = _match(10, seed_value)
		var rows: Array[Array] = MarketReadouts.short_interest(played.state)
		for index: int in rows.size():
			assert_eq(rows[index][1], played.state.market.desk.short_interest(rows[index][0]))
			if index > 0:
				assert_true(rows[index - 1][1] >= rows[index][1])
		found = found or not rows.is_empty()
	assert_true(found, "some match should have short interest to show")


## The Company tab names the traders who picked a company last year.
func test_desk_activity_is_the_traders_whose_pick_it_was() -> void:
	var played: WireMatch = _match(6)
	var latest: EarningsYearResult = played.state.latest_result()
	var named: int = 0
	for company: CompanyState in played.state.market.companies:
		for entry: Array in MarketReadouts.desk_activity(played.state, company.id):
			assert_eq(latest.desk.targets[entry[0]], company.id)
			named += 1
	assert_gt(named, 0, "the desk should have picked something")


# ----------------------------------------------------------------- digest

func test_there_is_no_digest_before_year_one() -> void:
	assert_null(YearDigest.for_latest_year(_match(0).state))


func test_the_digest_reports_the_years_market_and_industries() -> void:
	var played: WireMatch = _match(5)
	var latest: EarningsYearResult = played.state.latest_result()
	var digest: YearDigest = YearDigest.for_latest_year(played.state)
	assert_eq(digest.year, 5)
	assert_eq(digest.index_move_percent, latest.index_move_percent)
	assert_eq(digest.mood, latest.mood)
	assert_eq(digest.industries.size(), played.state.market.industries.size())
	for entry: Array in digest.industries:
		assert_eq(entry[2], latest.industry_performance[entry[0]])


## The surprise is the living company whose profit grew most, worked out here.
func test_the_digests_surprise_is_the_biggest_profit_growth() -> void:
	for seed_value: int in [11, 4242, 90210]:
		var played: WireMatch = _match(6, seed_value)
		var best_id: StringName = &""
		var best: float = 0.0
		for company: CompanyState in played.state.market.companies:
			if played.state.stalk_by_id(company.id).is_bankrupt:
				continue
			if company.profit_before_season <= 0.0:
				continue
			var growth: float = (company.profit - company.profit_before_season) * 100.0 / company.profit_before_season
			if growth > best:
				best = growth
				best_id = company.id
		var digest: YearDigest = YearDigest.for_latest_year(played.state)
		assert_eq(digest.surprise_id, best_id, "seed %d" % seed_value)


## The dividend cut is the biggest fall in a company's dividend per share.
func test_the_digests_dividend_cut_is_the_biggest_fall() -> void:
	for seed_value: int in [11, 4242, 90210]:
		var played: WireMatch = _match(7, seed_value)
		var now: EarningsYearResult = played.state.latest_result()
		var before: EarningsYearResult = MarketReadouts.result_for_year(played.state, 6)
		var worst: int = 0
		for company_id: StringName in now.ledgers:
			worst = maxi(worst, before.dividend_tenths.get(company_id, 0) - now.dividend_tenths[company_id])
		var digest: YearDigest = YearDigest.for_latest_year(played.state)
		if worst == 0:
			assert_eq(digest.dividend_cut_id, &"", "no cut, no line")
		else:
			assert_eq(digest.dividend_before - digest.dividend_after, worst, "seed %d" % seed_value)


func test_the_digests_desk_pick_is_what_the_desk_bought_most_of() -> void:
	var played: WireMatch = _match(4)
	var latest: EarningsYearResult = played.state.latest_result()
	var most: int = 0
	for stalk_id: StringName in latest.desk.net_shares:
		most = maxi(most, latest.desk.net_shares[stalk_id])
	var digest: YearDigest = YearDigest.for_latest_year(played.state)
	assert_eq(digest.desk_pick_shares, most)
	if most > 0:
		assert_eq(latest.desk.net_shares[digest.desk_pick_id], most)


# ------------------------------------------------------------------ charts

## §12.1: "a chart is a string, so assert the string".
func test_a_bar_chart_is_this_string() -> void:
	var chart: String = TextChart.bars([100.0, 120.0, 140.0] as Array[float], ["0", "1", "2"], 9, 2)
	var expected: PackedStringArray = [
		"  140|   ▁▁ ██",
		"  100|▁▁ ██ ██",
		"     +--------",
		"      0  1  2",
	]
	assert_eq(chart, "\n".join(expected))


func test_a_bar_chart_shows_the_latest_values_that_fit() -> void:
	var values: Array[float] = []
	var captions: PackedStringArray = []
	for year: int in 20:
		values.append(float(100 + year))
		captions.append(str(year))
	var chart: String = TextChart.bars(values, captions, 38, 7)
	assert_eq(TextChart.bars_that_fit(38), 13)
	assert_true(chart.ends_with("7  8  9  10 11 12 13 14 15 16 17 18 19"), chart)
	assert_eq(chart.split("\n").size(), 9, "seven rows, the axis, the captions")


func test_a_flat_series_still_draws() -> void:
	var chart: String = TextChart.bars([100.0, 100.0] as Array[float], ["1", "2"], 6, 1)
	assert_eq(chart.split("\n")[0], "  101|▁▁ ▁▁")


func test_a_signed_chart_hangs_losses_below_the_axis() -> void:
	var chart: String = TextChart.signed_bars([10.0, -10.0, -5.0] as Array[float], ["1", "2", "3"], 9, 1)
	var expected: PackedStringArray = [
		"   10|██",
		"    0+--------",
		"  -10|   ██ ▀▀",
		"      1  2  3",
	]
	assert_eq(chart, "\n".join(expected))


func test_a_share_bar_is_at_least_one_cell_and_at_most_its_length() -> void:
	assert_eq(TextChart.share_bar(0.0, 10), "")
	assert_eq(TextChart.share_bar(2.0, 10), "▄", "a small share is not drawn as none")
	assert_eq(TextChart.share_bar(38.0, 10), "▄▄▄▄")
	assert_eq(TextChart.share_bar(100.0, 10), "▄▄▄▄▄▄▄▄▄▄")


func test_a_traders_position_reads_short_held_or_nothing() -> void:
	assert_eq(MarketReadouts.position_caption(0, 239), "short 239")
	assert_eq(MarketReadouts.position_caption(120, 0), "120")
	assert_eq(MarketReadouts.position_caption(0, 0), "-")


func test_a_percent_change_is_of_the_starting_figure() -> void:
	assert_almost_eq(MarketReadouts.percent_change(80, 100), 25.0, 0.0001)
	assert_almost_eq(MarketReadouts.percent_change(100, 80), -20.0, 0.0001)
	assert_eq(MarketReadouts.percent_change(50, 50), 0.0)
	assert_true(is_nan(MarketReadouts.percent_change(0, 10)), "nothing to start from")


## A sim function, so it is tested beside the rest of MarketReadouts rather
## in the chart widget's file (docs/test-audit.md FU26).
func test_a_split_is_restated_on_todays_shares() -> void:
	assert_almost_eq(MarketReadouts.per_share_adjusted(200.0, 1000, 2000), 100.0, 0.001)
	assert_almost_eq(MarketReadouts.per_share_adjusted(8.0, 1000, 1000), 8.0, 0.001)
	assert_true(is_nan(MarketReadouts.per_share_adjusted(NAN, 1000, 2000)))


# ------------------------------------------------------------- formatting

func test_the_shared_formatter_prints_ratios_and_missing_figures() -> void:
	assert_eq(Palette.format_decimal(12.64, 1), "12.6")
	assert_eq(Palette.format_decimal(9.4, 2), "9.40")
	assert_eq(Palette.format_decimal(NAN, 1), "--")
	assert_eq(Palette.format_percent_change(6.4), "+6%")
	assert_eq(Palette.format_percent_change(-4.0), "-4%")
	assert_eq(Palette.format_percent_change(0.2), "0%")
	assert_eq(Palette.format_percent(38.4), "38%")
	assert_eq(Palette.format_percent_decimal(3.0), "3.0%")
	assert_eq(Palette.format_signed_decimal(0.84, 2), "+0.84")
	assert_eq(Palette.format_signed_decimal(-0.24, 2), "-0.24")
	assert_eq(Palette.format_signed_decimal(0.001, 2), "0.00", "no plus on a figure that prints as zero")


func test_several_waiting_players_are_listed_readably() -> void:
	# Shared with the playing screen, which says the same thing while waiting
	# for a year to start.
	assert_eq(Palette.list_names(PackedStringArray([])), "")
	assert_eq(Palette.list_names(PackedStringArray(["Ann"])), "Ann")
	assert_eq(Palette.list_names(PackedStringArray(["Ann", "Bob"])), "Ann and Bob")
	assert_eq(
		Palette.list_names(PackedStringArray(["Ann", "Bob", "Cal"])),
		"Ann, Bob and Cal",
	)


func test_an_ordinal_is_a_word_up_to_ten() -> void:
	assert_eq(Palette.ordinal_word(1), "first")
	assert_eq(Palette.ordinal_word(3), "third")
	assert_eq(Palette.ordinal_word(10), "tenth")
	assert_eq(Palette.ordinal_word(11), "11th")


# ------------------------------------------------- the squeeze in words

## `_hand_state` with a board row for each company, named "Hand A" to "Hand D",
## and squeeze words of the test's own whose company token is filled in.
func _squeeze_words_state() -> GameState:
	var state: GameState = _hand_state()
	for company: CompanyState in state.market.companies:
		var definition: StalkDefinition = StalkDefinition.new()
		definition.id = company.id
		definition.display_name = "Hand %s" % String(company.id).right(1).to_upper()
		state.stalks.append(StalkState.new(definition))
	var words: SpecialEventDefinition = SpecialEventDefinition.new()
	words.flavour_text = "Squeeze words for %s." % NewsSelector.COMPANY_TOKEN
	state.market.squeeze_words = words
	return state


## The year a squeeze fires: the template's words with the company named, and
## its lift (D213).
func test_a_squeeze_that_fires_is_its_words_and_its_lift() -> void:
	var state: GameState = _squeeze_words_state()
	var result: EarningsYearResult = EarningsYearResult.new()
	result.squeezed = true
	result.short_interest_flagged = [&"hand_b", &"hand_a"] as Array[StringName]
	result.squeeze_moves[&"hand_b"] = 40
	var words: YearEventText = YearEventText.of(state, result)
	assert_eq(words.squeeze_text, "Squeeze words for Hand B.")
	assert_eq(words.squeeze_effects, PackedStringArray(["Hand B increased by 40"]))
	assert_eq(words.squeeze_change, 40)
	assert_eq(words.strip_text(), "Squeeze words for Hand B.", "no market news: the squeeze's words")
	assert_eq(words.strip_effect(), "Hand B increased by 40")
	assert_false(words.is_empty())

	state.market.squeeze_words = null
	words = YearEventText.of(state, result)
	assert_eq(words.squeeze_text, "", "no template: unnamed")
	assert_eq(words.squeeze_effects, PackedStringArray(["Hand B increased by 40"]), "but still says what it did")


## A squeeze that ends says "Short squeeze over" with the whole lift off, one
## line a company in id order (D220).
func test_a_squeeze_that_ends_says_short_squeeze_over() -> void:
	var state: GameState = _squeeze_words_state()
	var result: EarningsYearResult = EarningsYearResult.new()
	result.squeeze_moves[&"hand_c"] = -30
	result.squeeze_moves[&"hand_a"] = -12
	var words: YearEventText = YearEventText.of(state, result)
	assert_eq(words.squeeze_text, "", "nothing fired this year")
	assert_eq(words.squeeze_effects, PackedStringArray([
		"Short squeeze over: Hand A fell by 12",
		"Short squeeze over: Hand C fell by 30",
	]))
	assert_eq(words.squeeze_change, -12, "colored by the first line")
	assert_eq(words.strip_effect(), "Short squeeze over: Hand A fell by 12; Short squeeze over: Hand C fell by 30")


## A squeeze that holds says "Short squeeze holds" and which way its lift
## drifted, one line a company in id order (D220).
func test_a_squeeze_that_holds_says_short_squeeze_holds() -> void:
	var state: GameState = _squeeze_words_state()
	var result: EarningsYearResult = EarningsYearResult.new()
	result.squeeze_drift_moves[&"hand_d"] = 7
	result.squeeze_drift_moves[&"hand_b"] = -5
	var words: YearEventText = YearEventText.of(state, result)
	assert_eq(words.squeeze_effects, PackedStringArray([
		"Short squeeze holds: Hand B fell by 5",
		"Short squeeze holds: Hand D increased by 7",
	]))
	assert_eq(words.squeeze_change, -5)

	# A drift of 0 still holds, and reads as rising by 0.
	result.squeeze_drift_moves.clear()
	result.squeeze_drift_moves[&"hand_a"] = 0
	words = YearEventText.of(state, result)
	assert_eq(words.squeeze_effects, PackedStringArray(["Short squeeze holds: Hand A increased by 0"]))


## D398: each squeeze line carries the dollars it moved by, so each takes the
## color of its own direction, and the strip's line comes as parts with theirs.
func test_each_squeeze_line_carries_its_own_change() -> void:
	var state: GameState = _squeeze_words_state()
	var result: EarningsYearResult = EarningsYearResult.new()
	result.squeezed = true
	result.short_interest_flagged = [&"hand_d"] as Array[StringName]
	result.squeeze_moves[&"hand_d"] = 25
	result.squeeze_moves[&"hand_a"] = -18
	result.squeeze_drift_moves[&"hand_c"] = 3
	result.squeeze_drift_moves[&"hand_b"] = -4
	var words: YearEventText = YearEventText.of(state, result)
	assert_eq(words.squeeze_changes, PackedInt32Array([25, -18, -4, 3]), "fires, ends, holds down, holds up")
	assert_eq(words.squeeze_changes.size(), words.squeeze_effects.size(), "one change a line")
	assert_eq(words.strip_parts(), words.squeeze_effects, "no market news, so the squeeze is all of the line")
	assert_eq(words.strip_changes(), words.squeeze_changes)
	assert_eq("; ".join(words.strip_parts()), words.strip_effect(), "the parts are the line")


## D444: the same lines as markup link the company by its id, one for each
## line; an industry is no link, and a "[" in a name is shown as written.
func test_the_effect_lines_link_their_company_by_id() -> void:
	var state: GameState = _squeeze_words_state()
	var result: EarningsYearResult = EarningsYearResult.new()
	result.market_news = MarketNews.new()
	result.market_news.headline = "Hand A in the headline."
	result.market_news.target_company = &"hand_a"
	result.market_news.amount = -5
	result.squeezed = true
	result.short_interest_flagged = [&"hand_d"] as Array[StringName]
	result.squeeze_moves[&"hand_d"] = 25
	result.squeeze_moves[&"hand_b"] = -18
	result.squeeze_drift_moves[&"hand_c"] = 3
	var words: YearEventText = YearEventText.of(state, result)
	assert_eq(words.headline, "Hand A in the headline.", "the headline stays plain")
	assert_eq(words.effect, "Hand A fell by 5")
	assert_eq(words.effect_markup, "[url=hand_a]Hand A[/url] fell by 5")
	assert_eq(words.squeeze_markups, PackedStringArray([
		"[url=hand_d]Hand D[/url] increased by 25",
		"Short squeeze over: [url=hand_b]Hand B[/url] fell by 18",
		"Short squeeze holds: [url=hand_c]Hand C[/url] increased by 3",
	]))

	result.market_news.target_company = &""
	result.market_news.target_industry = &"food"
	words = YearEventText.of(state, result)
	assert_string_starts_with(words.effect, "Every ")
	assert_eq(words.effect_markup, words.effect, "an industry has no page on this route")

	result.market_news.target_industry = &""
	result.market_news.target_company = &"hand_a"
	state.stalk_by_id(&"hand_a").definition = state.stalk_by_id(&"hand_a").definition.duplicate()
	state.stalk_by_id(&"hand_a").definition.display_name = "[b]Odd"
	words = YearEventText.of(state, result)
	assert_eq(words.effect_markup, "[url=hand_a][lb]b]Odd[/url] fell by 5")


## All three in one year come in a fixed order: the new lift, then each
## squeeze over, then each that held; the color is the lift's.
func test_a_squeeze_firing_ending_and_holding_in_one_year_reads_in_that_order() -> void:
	var state: GameState = _squeeze_words_state()
	var result: EarningsYearResult = EarningsYearResult.new()
	result.squeezed = true
	result.short_interest_flagged = [&"hand_d"] as Array[StringName]
	result.squeeze_moves[&"hand_d"] = 25
	result.squeeze_moves[&"hand_a"] = -18
	result.squeeze_drift_moves[&"hand_c"] = 3
	var words: YearEventText = YearEventText.of(state, result)
	assert_eq(words.squeeze_text, "Squeeze words for Hand D.")
	assert_eq(words.squeeze_effects, PackedStringArray([
		"Hand D increased by 25",
		"Short squeeze over: Hand A fell by 18",
		"Short squeeze holds: Hand C increased by 3",
	]))
	assert_eq(words.squeeze_change, 25)
	assert_eq(words.full_text(), "Squeeze words for Hand D.", "the panel shows the words, not the effects")
	assert_eq(words.text_under_headline(), "", "no headline, so nothing goes under one (D344)")


## D344: the news panel puts the text and the squeeze under the headline, below
## a rule.
func test_the_text_under_a_headline_is_the_body_then_the_squeeze() -> void:
	var words: YearEventText = YearEventText.new()
	words.headline = "Head."
	assert_eq(words.text_under_headline(), "", "a headline alone")
	words.body = "Body."
	words.squeeze_text = "Squeeze."
	assert_eq(words.text_under_headline(), "Body.\nSqueeze.")
	assert_eq(words.full_text(), "Head.\nBody.\nSqueeze.")
