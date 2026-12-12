extends GutTest
## The StalkleHeads year pipeline (phase S3): `EarningsYearResolver`, its board
## and market (`EarningsMarket`), and the back half it shares with the base game
## (`YearSettlement`). See docs/stalkleheads-design.md §3, §4, §10.2 and §12.1.
##
## Every test that draws from an RNG seeds it. `_new_state` holds no market
## news, so nothing moves a price but the market itself; a test that needs a
## particular market news line passes it in, and `_shipped_state` has the
## shipped ones (D209).


var _library: ContentLibrary


func before_all() -> void:
	_library = ContentLibrary.load_from()
	_library.load_fundamentals()


# --------------------------------------------------------------------- helpers

func _new_state(max_years: int = 10, player_count: int = 1, market_news: Array[MarketNews] = []) -> GameState:
	var state: GameState = _shipped_state(max_years, player_count)
	state.market.news = StalksFixture.news_with_market(_library.news, market_news)
	return state


func _shipped_state(max_years: int = 10, player_count: int = 1) -> GameState:
	var state: GameState = EarningsMarket.new_game_state(_library, StalksFixture.make_settings(max_years))
	for index: int in player_count:
		state.players.append(PlayerState.new(StringName("p%d" % index), "P%d" % index, 10000))
	return state


func _shipped_resolver() -> EarningsYearResolver:
	return EarningsYearResolver.new(_library.short_squeeze)


func _quiet_resolver() -> EarningsYearResolver:
	return EarningsYearResolver.new()


## A company that will price at or below zero this year: its earnings are wiped
## out, so fair value hits its -40 floor and nothing can lift it back above 0.
func _doom(state: GameState, company_id: StringName) -> void:
	var company: CompanyState = state.market.company_by_id(company_id)
	company.revenue = 1000000.0
	company.margin_percent = -90.0
	company.profit = -1000000.0
	company.regime = EarningsRegime.Value.DISTRESS


## Runs `years` years with the shipped news and returns every result.
func _run(seed_value: int, years: int, state: GameState = null) -> Array[EarningsYearResult]:
	if state == null:
		state = _shipped_state(years)
	var resolver: EarningsYearResolver = _shipped_resolver()
	var rng: RandomNumberGenerator = StalksFixture.rng(seed_value)
	var results: Array[EarningsYearResult] = []
	for year: int in years:
		results.append(resolver.advance_year(state, rng))
	return results


func _record(state: GameState, result: EarningsYearResult) -> String:
	var parts: PackedStringArray = ["y%d %s %.6f" % [result.year, MarketMood.label(result.mood), result.index_move_percent]]
	if result.market_news != null:
		parts.append(String(result.market_news.id))
	for row: StalkState in state.stalks:
		parts.append("%s=%d" % [row.id, row.price])
	for company: CompanyState in state.market.companies:
		parts.append("%s:%s:%.6f" % [company.id, EarningsRegime.name_of(company.regime), company.revenue])
	return " ".join(parts)


# ----------------------------------------------------------------- the board

func test_the_board_is_every_company_then_the_bond_then_the_index() -> void:
	var state: GameState = _new_state()
	assert_eq(state.stalks.size(), _library.companies.size() + 2, "20 rows on the shipped roster")
	for index: int in _library.companies.size():
		assert_eq(state.stalks[index].id, _library.companies[index].id, "companies first, in id order")
	assert_eq(state.stalks[-2].id, EarningsMarket.BOND_ID)
	assert_eq(state.stalks[-1].id, EarningsMarket.INDEX_ID)


func test_every_company_row_opens_at_its_own_price() -> void:
	var state: GameState = _new_state()
	for company: CompanyState in state.market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		assert_eq(row.price, company.price, "%s" % company.id)
		assert_eq(company.price, int(company.profile.starting_earnings_per_share * ValuationRules.BASE_MULTIPLE),
			"%s opens at EPS x 12.5" % company.id)


func test_a_company_the_base_game_ships_keeps_its_shared_definition() -> void:
	var state: GameState = _new_state()
	assert_eq(state.stalk_by_id(&"springfield").definition, _library.stalk_by_id(&"springfield"))


func test_a_company_the_base_game_lacks_gets_a_definition_from_its_profile() -> void:
	var state: GameState = _new_state()
	var profile: CompanyProfile = _library.company_by_id(&"landlords")
	var row: StalkState = state.stalk_by_id(&"landlords")
	assert_not_null(row)
	assert_eq(row.definition.display_name, profile.display_name)
	assert_eq(row.definition.ticker, profile.ticker)
	assert_true(row.definition.all_events().is_empty(), "no events of its own")
	assert_false(row.is_price_static())


func test_the_index_opens_at_its_authored_price() -> void:
	var state: GameState = _new_state()
	var definition: StalkDefinition = _library.stalk_by_id(EarningsMarket.INDEX_ID)
	assert_eq(state.stalk_by_id(EarningsMarket.INDEX_ID).price, definition.starting_price)
	assert_eq(state.market.index_level, float(definition.starting_price))


func test_a_base_game_state_has_no_market() -> void:
	assert_null(StalksFixture.make_state(10, 1).market)


# ------------------------------------------------------- the shared back half

func test_the_settlement_computes_net_worth_standings_and_closes_the_year() -> void:
	var state: GameState = StalksFixture.make_state(10, 2)
	state.players[0].cash = 500
	state.players[1].cash = 900
	state.players[0].is_ready = true
	var result: YearResult = YearResult.new()

	YearSettlement.settle(state, result)

	assert_eq(result.net_worths[state.players[0].id], 500)
	assert_eq(result.rankings[0], state.players[1].id, "richest first")
	assert_false(state.players[0].is_ready, "ready flags cleared")
	assert_eq(state.history.back(), result, "the year is appended to the history")
	assert_false(state.is_over)


func test_the_settlement_ends_the_game_after_the_final_year() -> void:
	var state: GameState = StalksFixture.make_state(2, 1)
	state.year = 3
	var result: YearResult = YearResult.new()
	YearSettlement.settle(state, result)
	assert_true(state.is_over)
	assert_true(result.is_final_year)
	assert_eq(result.winners, [state.players[0].id] as Array[StringName])


func test_the_settlement_skips_loans_when_they_are_off() -> void:
	var state: GameState = StalksFixture.make_state(10, 1)
	StalksFixture.give_loan(state.players[0], 1000)
	var result: YearResult = YearResult.new()
	YearSettlement.settle(state, result)
	assert_true(result.loan_changes.is_empty())


func test_the_earnings_pipeline_runs_the_same_loans() -> void:
	var state: GameState = _new_state()
	state.settings.loans_enabled = true
	var loan: LoanState = StalksFixture.give_loan(state.players[0], 1000)
	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(1))
	var change: LoanYearChange = result.loan_change_for(state.players[0].id)
	assert_not_null(change, "the loan was assessed")
	assert_eq(loan.balance, int(1000 * (1.0 + LoanRules.ANNUAL_RATE)), "first year is interest only")


func test_the_earnings_pipeline_ends_the_game_like_the_base_game() -> void:
	var results: Array[EarningsYearResult] = _run(4, 3, _new_state(2))
	assert_false(results[1].is_final_year)
	assert_true(results[2].is_final_year, "a 2-year match settles into year 3 and ends")
	assert_false(results[2].winners.is_empty())


func test_net_worth_is_read_from_the_posted_prices() -> void:
	var state: GameState = _new_state()
	var player: PlayerState = state.players[0]
	player.set_shares(&"springfield", 10)
	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(2))
	assert_eq(result.net_worths[player.id], TradeRules.net_worth(player, state))
	assert_eq(state.stalk_by_id(&"springfield").price, state.market.company_by_id(&"springfield").price)


# ------------------------------------------------------------- determinism

func test_the_same_seed_reproduces_a_whole_match() -> void:
	var records: Array[String] = []
	for attempt: int in 2:
		var state: GameState = _new_state(15)
		var resolver: EarningsYearResolver = _shipped_resolver()
		var rng: RandomNumberGenerator = StalksFixture.rng(31)
		var lines: PackedStringArray = []
		for year: int in 15:
			lines.append(_record(state, resolver.advance_year(state, rng)))
		records.append("\n".join(lines))
	assert_eq(records[0], records[1])


func test_a_different_seed_plays_a_different_match() -> void:
	var a: GameState = _new_state()
	var b: GameState = _new_state()
	_run(1, 5, a)
	_run(2, 5, b)
	assert_ne(_record(a, a.history.back()), _record(b, b.history.back()))


# ------------------------------------------------------------ the ledger, P1

func test_every_ledger_balances_and_is_the_yearly_change() -> void:
	var checked: int = 0
	for seed_value: int in 20:
		var state: GameState = _new_state(15)
		for result: EarningsYearResult in _run(seed_value, 15, state):
			for company_id: StringName in result.ledgers:
				var ledger: PriceLedger = result.ledgers[company_id]
				var change: StalkYearChange = result.change_for(company_id)
				assert_true(ledger.is_balanced(), "seed %d year %d %s: %s" % [seed_value, result.year, company_id, ledger])
				assert_eq(change.price_before, ledger.price_before)
				assert_eq(change.total_delta(), ledger.price_after - ledger.price_before,
					"base + event is the whole pre-split move")
				assert_eq(change.event_delta, ledger.this_years_event)
				checked += 1
	assert_gt(checked, 3000, "the check reached every company in every year")


func test_yearly_change_includes_the_event() -> void:
	# §14 q7: in this mode the board's Yearly Change is the whole move, and the
	# ledger is what breaks it down. The base game's excludes the event.
	var news: Array[MarketNews] = [StalksFixture.make_market_news(&"up", &"springfield", 20)]
	var state: GameState = _new_state(10, 1, news)
	var before: int = state.stalk_by_id(&"springfield").price
	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(5))
	var ledger: PriceLedger = result.ledger_for(&"springfield")
	var row: StalkState = state.stalk_by_id(&"springfield")

	assert_eq(result.market_news.id, &"up")
	assert_between(ledger.this_years_event, 19, 21, "the event's line, within one dollar of truncation")
	assert_eq(row.last_yearly_change, ledger.price_after - before, "the event is inside Yearly Change")
	assert_eq(row.last_yearly_change, ledger.total())


func test_a_company_with_no_event_has_no_event_line() -> void:
	var result: EarningsYearResult = _quiet_resolver().advance_year(_new_state(), StalksFixture.rng(5))
	for company_id: StringName in result.ledgers:
		assert_eq(result.ledgers[company_id].this_years_event, 0)
		assert_eq(result.change_for(company_id).event_delta, 0)


# ------------------------------------------------- the derived mood (§3.1)

func test_the_mood_is_bull_exactly_when_the_index_rose() -> void:
	var bulls: int = 0
	var bears: int = 0
	for seed_value: int in 30:
		for result: EarningsYearResult in _run(seed_value, 10):
			assert_eq(result.mood, EarningsYearResolver.mood_for(result.index_move_percent))
			if result.index_move_percent > 0.0:
				assert_eq(result.mood, MarketMood.Value.BULL)
				bulls += 1
			else:
				assert_eq(result.mood, MarketMood.Value.BEAR)
				bears += 1
	assert_gt(bulls, 0, "both moods occur")
	assert_gt(bears, 0, "both moods occur")


func test_a_flat_year_is_a_bear_year() -> void:
	assert_eq(EarningsYearResolver.mood_for(0.0), MarketMood.Value.BEAR)
	assert_eq(EarningsYearResolver.mood_for(0.001), MarketMood.Value.BULL)


func test_sentiment_is_last_years_index_move_clamped() -> void:
	var state: GameState = _new_state(20)
	var results: Array[EarningsYearResult] = _run(11, 20, state)
	assert_eq(results[0].sentiment_used, 0.0, "nothing to lean on in year 1")
	for index: int in range(1, results.size()):
		var expected: float = clampf(results[index - 1].index_move_percent, -20.0, 20.0)
		assert_almost_eq(results[index].sentiment_used, expected, 0.000001, "year %d" % results[index].year)
	assert_almost_eq(state.market.sentiment, clampf(results[-1].index_move_percent, -20.0, 20.0), 0.000001)


func test_prices_are_valued_on_last_years_sentiment_not_this_years() -> void:
	# The no-circularity check (§12.1): every multiple this year was built from
	# the sentiment carried in, never from this year's own index move.
	var state: GameState = _new_state(12)
	var resolver: EarningsYearResolver = _shipped_resolver()
	var rng: RandomNumberGenerator = StalksFixture.rng(12)
	for year: int in 12:
		var carried_in: float = state.market.sentiment
		var result: EarningsYearResult = resolver.advance_year(state, rng)
		for company_id: StringName in result.ledgers:
			# A company that failed this year was valued like the rest, then had
			# its valuation cleared when it failed (decisions.md D176).
			if state.stalk_by_id(company_id).is_bankrupt:
				continue
			var company: CompanyState = state.market.company_by_id(company_id)
			assert_eq(company.sentiment, carried_in, "year %d %s" % [result.year, company_id])


func test_the_mood_label_moves_no_price_outside_a_squeeze() -> void:
	# Flip last year's label and keep its number. Since D301 the market news is
	# chosen from this year's moves, not last year's label, so the one reader
	# left before prices is a running squeeze's end chance and drift (D220).
	# The quiet resolver has no squeeze template, so no squeeze starts: with
	# that channel shut on purpose, every price must be identical.
	var a: GameState = _new_state()
	var b: GameState = _new_state()
	var resolver_a: EarningsYearResolver = _quiet_resolver()
	var resolver_b: EarningsYearResolver = _quiet_resolver()
	var rng_a: RandomNumberGenerator = StalksFixture.rng(21)
	var rng_b: RandomNumberGenerator = StalksFixture.rng(21)
	for year: int in 6:
		resolver_a.advance_year(a, rng_a)
		resolver_b.advance_year(b, rng_b)
		if b.market.last_mood == MarketMood.Value.BULL:
			b.market.last_mood = MarketMood.Value.BEAR
		else:
			b.market.last_mood = MarketMood.Value.BULL
	for index: int in a.stalks.size():
		assert_eq(a.stalks[index].price, b.stalks[index].price, "%s" % a.stalks[index].id)


func test_the_derived_bull_rate_stays_in_its_band() -> void:
	# The guard on §3.1's feedback loop: a future edit to either sentiment gain
	# can quietly inflate the whole market. The design measured 55.4% with the
	# probe's events; S3 measures it on the shipped ones (decisions.md D161).
	var bulls: int = 0
	var years: int = 0
	for seed_value: int in 200:
		for result: EarningsYearResult in _run(seed_value, 10):
			years += 1
			if result.mood == MarketMood.Value.BULL:
				bulls += 1
	var rate: float = float(bulls) / float(years)
	assert_between(rate, 0.45, 0.65, "bull rate %.3f" % rate)


# ----------------------------------------------------- market news (D209, D210)

## D301: market news is chosen by the year it is shown in. With lines that
## move nothing, the mood it was chosen by is the year's own mood, in year 1
## too, in bull years and bear years alike.
func test_the_market_news_comes_from_this_years_mood() -> void:
	var seen: Dictionary[MarketMood.Value, int] = {}
	for seed_value: int in 12:
		var news: Array[MarketNews] = [
			StalksFixture.make_market_news(&"good", &"", 0, NewsBands.Mood.BULL),
			StalksFixture.make_market_news(&"bad", &"", 0, NewsBands.Mood.BEAR),
		]
		var state: GameState = _new_state(10, 1, news)
		var resolver: EarningsYearResolver = _quiet_resolver()
		var rng: RandomNumberGenerator = StalksFixture.rng(seed_value)
		for year: int in 3:
			var result: EarningsYearResult = resolver.advance_year(state, rng)
			assert_eq(result.event_bag, result.mood, "seed %d year %d" % [seed_value, result.year])
			var wanted: StringName = &"good" if result.mood == MarketMood.Value.BULL else &"bad"
			assert_eq(result.market_news.id, wanted, "seed %d year %d" % [seed_value, result.year])
			seen[result.mood] = seen.get(result.mood, 0) + 1
	assert_true(seen.has(MarketMood.Value.BULL) and seen.has(MarketMood.Value.BEAR), "both moods: %s" % seen)


## D301: last year's mood no longer chooses it.
func test_last_years_mood_does_not_choose_the_market_news() -> void:
	var news: Array[MarketNews] = [
		StalksFixture.make_market_news(&"good", &"", 0, NewsBands.Mood.BULL),
		StalksFixture.make_market_news(&"bad", &"", 0, NewsBands.Mood.BEAR),
	]
	var a: GameState = _new_state(10, 1, news)
	var b: GameState = _new_state(10, 1, news)
	b.market.last_mood = MarketMood.Value.BEAR
	var first: EarningsYearResult = _quiet_resolver().advance_year(a, StalksFixture.rng(3))
	var second: EarningsYearResult = _quiet_resolver().advance_year(b, StalksFixture.rng(3))
	assert_eq(first.market_news.id, second.market_news.id)


## D301: the news is chosen by the year without its own dollars. Two runs of
## one seed: one whose only line moves nothing, one whose only line is a bull
## line taking 60 dollars off every company of Springfield's industry. The second
## is chosen by the first run's mood, whatever its dollars then do to the index.
func test_the_market_news_is_chosen_before_its_own_dollars() -> void:
	var industry: StringName = _library.company_by_id(&"springfield").industry
	var checked: int = 0
	for seed_value: int in 30:
		var calm: GameState = _new_state(10, 1, [StalksFixture.make_market_news(&"calm")] as Array[MarketNews])
		var calm_result: EarningsYearResult = _quiet_resolver().advance_year(calm, StalksFixture.rng(seed_value))
		if calm_result.mood != MarketMood.Value.BULL:
			continue
		var heavy: MarketNews = StalksFixture.make_market_news(&"heavy", &"", -60, NewsBands.Mood.BULL, NewsBands.Move.ANY, industry)
		var hit: GameState = _new_state(10, 1, [heavy] as Array[MarketNews])
		var hit_result: EarningsYearResult = _quiet_resolver().advance_year(hit, StalksFixture.rng(seed_value))
		assert_not_null(hit_result.market_news, "seed %d: drawn in a bull year" % seed_value)
		assert_eq(hit_result.event_bag, MarketMood.Value.BULL, "seed %d" % seed_value)
		assert_lt(hit_result.index_move_percent, calm_result.index_move_percent, "seed %d: its dollars are in the index" % seed_value)
		checked += 1
	assert_gt(checked, 3)


func test_over_a_match_the_shipped_news_fits_the_mood_it_was_chosen_by() -> void:
	var results: Array[EarningsYearResult] = _run(8, 20)
	var drawn: int = 0
	for result: EarningsYearResult in results:
		var news: MarketNews = result.market_news
		if news == null:
			continue
		drawn += 1
		if news.mood != NewsBands.Mood.ANY:
			assert_eq(news.mood, NewsSelector.mood_band(result.event_bag), "year %d: %s" % [result.year, news.id])
		if news.amount == 0 or not news.has_target():
			# Nothing moved by the news, so the year's move is the one it was chosen by.
			assert_true(NewsBands.fits(news.moves, NewsSelector.market_move_band(result.index_move_percent)), "year %d: %s" % [result.year, news.id])
	assert_gt(drawn, 0, "the shipped market news was drawn")


func test_the_market_news_is_drawn_before_prices_and_is_in_them() -> void:
	# Same seed, same year, the same draws: one line that moves pgenron and
	# one that moves nothing. The only difference is the news's own line.
	var with_news: GameState = _new_state(10, 1, [StalksFixture.make_market_news(&"crash", &"pgenron", -25)] as Array[MarketNews])
	var without: GameState = _new_state(10, 1, [StalksFixture.make_market_news(&"calm")] as Array[MarketNews])
	var hit: EarningsYearResult = _quiet_resolver().advance_year(with_news, StalksFixture.rng(9))
	_quiet_resolver().advance_year(without, StalksFixture.rng(9))
	var moved: int = with_news.stalk_by_id(&"pgenron").price - without.stalk_by_id(&"pgenron").price
	assert_eq(moved, hit.ledger_for(&"pgenron").this_years_event)
	assert_between(moved, -26, -24)


func test_market_news_aimed_at_a_bankrupt_company_is_not_drawn() -> void:
	var state: GameState = _new_state(10, 1, [StalksFixture.make_market_news(&"late", &"stryker", 10)] as Array[MarketNews])
	state.stalk_by_id(&"stryker").is_bankrupt = true
	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(3))
	assert_null(result.market_news)


func test_industry_news_gives_every_living_member_the_same_amount() -> void:
	var industry: StringName = _library.company_by_id(&"springfield").industry
	var state: GameState = _new_state(10, 1, [
		StalksFixture.make_market_news(&"boom", &"", 15, NewsBands.Mood.ANY, NewsBands.Move.ANY, industry),
	] as Array[MarketNews])
	var members: Array[StringName] = []
	for company: CompanyState in state.market.companies:
		if company.profile.industry == industry:
			members.append(company.id)
	assert_gt(members.size(), 1, "an industry with more than one member")
	var dead: StringName = members[0]
	state.stalk_by_id(dead).is_bankrupt = true
	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(4))
	assert_eq(result.market_news.id, &"boom")
	var hits: Dictionary[StringName, int] = MarketNewsRules.hits(state, result.market_news)
	assert_false(hits.has(dead), "a bankrupt member gets nothing")
	for company_id: StringName in result.ledgers:
		var line: int = result.ledgers[company_id].this_years_event
		if members.has(company_id) and company_id != dead:
			assert_true(hits.has(company_id), "%s is hit" % company_id)
			assert_between(line, 14, 16, "%s gets the amount" % company_id)
		else:
			assert_eq(line, 0, "%s is not in the industry" % company_id)


func test_a_follow_up_waits_for_an_earlier_year_then_comes_first() -> void:
	# D210: a line that requires another is not drawn the year that one is
	# shown, and is drawn ahead of every ordinary line once it may be. D347:
	# then it waits for its start to be shown again, and the start for it.
	var follow_up: MarketNews = StalksFixture.make_market_news(&"b_follow_up")
	follow_up.requires = [&"a_first"] as Array[StringName]
	var state: GameState = _new_state(10, 1, [StalksFixture.make_market_news(&"a_first"), follow_up] as Array[MarketNews])
	var resolver: EarningsYearResolver = _quiet_resolver()
	var rng: RandomNumberGenerator = StalksFixture.rng(5)
	assert_eq(resolver.advance_year(state, rng).market_news.id, &"a_first", "only a_first may be drawn in year 1")
	assert_eq(resolver.advance_year(state, rng).market_news.id, &"b_follow_up", "the follow-up comes first")
	for year: int in 4:
		var drawn: StringName = resolver.advance_year(state, rng).market_news.id
		var expected: StringName = &"a_first"
		if year % 2 == 1:
			expected = &"b_follow_up"
		assert_eq(drawn, expected, "the story takes turns, year %d" % state.year)


func test_a_requirement_never_shown_keeps_the_line_out() -> void:
	var waiting: MarketNews = StalksFixture.make_market_news(&"never")
	waiting.requires = [&"no_such_line"] as Array[StringName]
	var state: GameState = _new_state(10, 1, [waiting] as Array[MarketNews])
	var resolver: EarningsYearResolver = _quiet_resolver()
	var rng: RandomNumberGenerator = StalksFixture.rng(6)
	for year: int in 5:
		assert_null(resolver.advance_year(state, rng).market_news, "year %d" % (year + 1))


func test_the_index_is_never_hit_by_market_news() -> void:
	for result: EarningsYearResult in _run(14, 30):
		assert_false(result.ledgers.has(EarningsMarket.INDEX_ID), "the index has no ledger")
		if result.market_news != null:
			assert_ne(result.market_news.target_company, EarningsMarket.INDEX_ID)


# ------------------------------------------------------------------ the index

## Each company's shares now, by id: read before a year, they are the shares
## the index move counts on both sides of it (a split comes after).
func _shares_by_id(state: GameState) -> Dictionary[StringName, int]:
	var shares: Dictionary[StringName, int] = {}
	for company: CompanyState in state.market.companies:
		shares[company.id] = company.shares_outstanding
	return shares


func test_the_index_moves_by_the_pre_split_change_in_total_value() -> void:
	var saw_a_split: bool = false
	for seed_value: int in 10:
		var state: GameState = _new_state(20)
		var resolver: EarningsYearResolver = _shipped_resolver()
		var rng: RandomNumberGenerator = StalksFixture.rng(seed_value)
		for year: int in 20:
			var level_before: float = state.market.index_level
			var shares: Dictionary[StringName, int] = _shares_by_id(state)
			var result: EarningsYearResult = resolver.advance_year(state, rng)
			var was: float = 0.0
			var now: float = 0.0
			for company_id: StringName in result.ledgers:
				var ledger: PriceLedger = result.ledgers[company_id]
				was += float(ledger.price_before) * float(shares[company_id])
				if not result.change_for(company_id).went_bankrupt:
					now += float(ledger.price_after) * float(shares[company_id])
				if result.change_for(company_id).did_split:
					saw_a_split = true
			var expected: float = (now - was) * 100.0 / was
			assert_almost_eq(result.index_move_percent, expected, 0.000001)
			var index_change: StalkYearChange = result.change_for(EarningsMarket.INDEX_ID)
			var posted: int = int(level_before * (100.0 + expected) / 100.0)
			if not index_change.did_split:
				assert_eq(index_change.price_after, posted, "seed %d year %d" % [seed_value, result.year])
	assert_true(saw_a_split, "a constituent split somewhere, and the index was measured before it")


func test_a_bankrupt_constituent_is_worth_nothing_once_and_then_drops_out() -> void:
	var state: GameState = _new_state()
	_doom(state, &"meowly")
	var resolver: EarningsYearResolver = _quiet_resolver()
	var rng: RandomNumberGenerator = StalksFixture.rng(6)
	var shares: Dictionary[StringName, int] = _shares_by_id(state)

	var first: EarningsYearResult = resolver.advance_year(state, rng)
	assert_true(first.change_for(&"meowly").went_bankrupt)
	var was: float = 0.0
	var now: float = 0.0
	for company_id: StringName in first.ledgers:
		var ledger: PriceLedger = first.ledgers[company_id]
		# The failed company's value at the start still counts; its value now is 0.
		was += float(ledger.price_before) * float(shares[company_id])
		if company_id != &"meowly":
			now += float(ledger.price_after) * float(shares[company_id])
	assert_almost_eq(first.index_move_percent, (now - was) * 100.0 / was, 0.000001)

	var second: EarningsYearResult = resolver.advance_year(state, rng)
	assert_false(second.ledgers.has(&"meowly"), "a dead company is not a constituent any more")
	assert_eq(second.ledgers.size(), first.ledgers.size() - 1)


func test_the_index_survives_while_one_constituent_lives() -> void:
	var state: GameState = _new_state()
	for company: CompanyState in state.market.companies:
		if company.id != &"springfield":
			_doom(state, company.id)
	_quiet_resolver().advance_year(state, StalksFixture.rng(4))
	assert_false(state.stalk_by_id(&"springfield").is_bankrupt)
	assert_false(state.stalk_by_id(EarningsMarket.INDEX_ID).is_bankrupt)
	assert_gt(state.stalk_by_id(EarningsMarket.INDEX_ID).price, 0)


func test_the_index_fails_only_when_every_constituent_does() -> void:
	var state: GameState = _new_state()
	state.players[0].set_shares(EarningsMarket.INDEX_ID, 50)
	for company: CompanyState in state.market.companies:
		_doom(state, company.id)
	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(4))
	assert_almost_eq(result.index_move_percent, -100.0, 0.000001)
	assert_true(state.stalk_by_id(EarningsMarket.INDEX_ID).is_bankrupt)
	assert_true(result.change_for(EarningsMarket.INDEX_ID).went_bankrupt)
	assert_eq(state.players[0].shares_of(EarningsMarket.INDEX_ID), 0, "holders lose everything")


func test_the_index_pays_the_average_of_its_constituents_dividends() -> void:
	for result: EarningsYearResult in _run(16, 10):
		var total: int = 0
		var count: int = 0
		for company: CompanyProfile in _library.companies:
			if result.change_for(company.id).price_after > 0:
				total += result.dividend_tenths[company.id]
				count += 1
		@warning_ignore("integer_division")
		var expected: int = total / count
		assert_eq(result.dividend_tenths[EarningsMarket.INDEX_ID], expected, "year %d" % result.year)


func test_index_move_counts_only_companies_alive_at_the_start_of_the_year() -> void:
	var a: CompanyState = CompanyState.new(_library.company_by_id(&"springfield"))
	var b: CompanyState = CompanyState.new(_library.company_by_id(&"stryker"))
	# Already bankrupt at the start of the year: priced 0 then and now. It is
	# passed in, so the `was <= 0` skip the title names is what leaves it out
	# of the mean (docs/test-audit.md FE11).
	var c: CompanyState = CompanyState.new(_library.company_by_id(&"meowly"))
	c.price = 0
	var before: Dictionary[StringName, CompanyState] = {a.id: a.copy(), b.id: b.copy(), c.id: c.copy()}
	a.price = int(before[a.id].price * 1.1)
	b.price = -3
	# b failed this year: its starting value counts and its value now is 0.
	var was: float = (
		float(before[a.id].price) * float(a.shares_outstanding)
		+ float(before[b.id].price) * float(b.shares_outstanding)
	)
	var now: float = float(a.price) * float(a.shares_outstanding)
	var expected: float = (now - was) * 100.0 / was
	assert_almost_eq(EarningsYearResolver.index_move_percent(before, [a, b, c] as Array[CompanyState]), expected, 0.000001)
	assert_eq(EarningsYearResolver.index_move_percent({}, [] as Array[CompanyState]), 0.0, "no constituents, no move")


## The regression test for decisions.md D383. Under the plain mean of the
## moves, the cheap company's +100% and the dear one's 0% made the index rise
## 50%. By value the index rises by the cheap company's share of the whole.
func test_a_cheap_company_doubling_moves_the_index_by_its_share_of_the_value() -> void:
	var cheap: CompanyState = CompanyState.new(_library.company_by_id(&"springfield"))
	var dear: CompanyState = CompanyState.new(_library.company_by_id(&"stryker"))
	cheap.price = 2
	cheap.shares_outstanding = 1000
	dear.price = 200
	dear.shares_outstanding = 1000
	var before: Dictionary[StringName, CompanyState] = {cheap.id: cheap.copy(), dear.id: dear.copy()}
	cheap.price = 4
	var move: float = EarningsYearResolver.index_move_percent(before, [cheap, dear] as Array[CompanyState])
	assert_almost_eq(move, 2000.0 * 100.0 / 202000.0, 0.000001)

	# A split after the year doubles the shares and halves the price; the index
	# is measured before it, on the same shares both sides.
	dear.price = 400
	move = EarningsYearResolver.index_move_percent(before, [cheap, dear] as Array[CompanyState])
	assert_almost_eq(move, (4000.0 + 400000.0 - 202000.0) * 100.0 / 202000.0, 0.000001)


func test_a_dividend_under_a_dollar_a_share_is_paid_on_the_whole_holding() -> void:
	# The regression test for D385: in whole dollars per share this holder was
	# paid nothing, however many shares it held.
	var state: GameState = _new_state()
	state.players[0].set_shares(&"teamsters", 1000)
	var seen: bool = false
	var resolver: EarningsYearResolver = _quiet_resolver()
	var rng: RandomNumberGenerator = StalksFixture.rng(10)
	for year: int in 10:
		var result: EarningsYearResult = resolver.advance_year(state, rng)
		var held: int = state.players[0].shares_of(&"teamsters")
		var owed: int = result.dividend_tenths[&"teamsters"]
		@warning_ignore("integer_division")
		assert_eq(result.dividends[state.players[0].id], held * owed / 10, "year %d" % result.year)
		if owed % 10 != 0 and held > 0:
			seen = true
	assert_true(seen, "some year's dividend should have a fraction of a dollar in it")


# ------------------------------------------------- a year in DISTRESS (D384)

## The year's draws with `company_id` sent into DISTRESS on a growth roll of -20.
func _distress_year(state: GameState, resolver: EarningsYearResolver, company_id: StringName) -> void:
	var draws: KeptDraws = resolver.draw_ahead(state, StalksFixture.rng(11))
	draws.regimes[company_id] = EarningsRegime.Value.DISTRESS
	draws.growth_rolls[company_id] = -20
	state.market.next_draws = draws


func test_a_company_in_distress_priced_at_the_loss_fails_even_with_good_news_in_its_price() -> void:
	var state: GameState = _new_state()
	var resolver: EarningsYearResolver = _quiet_resolver()
	var company: CompanyState = state.market.company_by_id(&"springfield")
	company.price = RegimeRules.DISTRESS_LOSS
	state.stalk_by_id(company.id).price = company.price
	# Good news from last year, still half in the price: without the rule on
	# revenue this alone would hold the company above 0.
	company.event_carry = 40.0
	_distress_year(state, resolver, company.id)

	var result: EarningsYearResult = resolver.advance_year(state, StalksFixture.rng(12))

	assert_eq(company.revenue, 0.0)
	assert_true(state.stalk_by_id(company.id).is_bankrupt)
	assert_eq(state.stalk_by_id(company.id).price, 0)
	assert_true(result.change_for(company.id).went_bankrupt)


func test_a_dear_company_in_distress_loses_a_sliver_and_lives() -> void:
	var state: GameState = _new_state()
	var resolver: EarningsYearResolver = _quiet_resolver()
	var company: CompanyState = state.market.company_by_id(&"springfield")
	var price: int = company.price
	assert_gt(price, 20, "the shipped company starts well above the loss")
	var plain: CompanyState = company.copy()
	_distress_year(state, resolver, company.id)

	resolver.advance_year(state, StalksFixture.rng(12))
	# The same season without the loss, on this year's industry figure.
	plain.replay_earnings(EarningsRegime.Value.DISTRESS, -20, state.market.performance_of(company), 10, 0)

	var kept: float = float(price - RegimeRules.DISTRESS_LOSS) / float(price)
	assert_almost_eq(company.revenue, plain.revenue * kept, plain.revenue * 0.000001)
	assert_false(state.stalk_by_id(company.id).is_bankrupt)


# ----------------------------------------------------- the bond as yardstick

## The bond's price never moves. What it pays does (D389): each year pays the
## rate the market tide stood at while that year's trading was open, so it is
## known before the year is played.
func test_the_bond_never_moves_and_pays_the_rate_announced_for_the_year() -> void:
	var state: GameState = _new_state(30)
	state.players[0].set_shares(EarningsMarket.BOND_ID, 10)
	var bond: StalkDefinition = _library.stalk_by_id(EarningsMarket.BOND_ID)
	var resolver: EarningsYearResolver = _shipped_resolver()
	var rng: RandomNumberGenerator = StalksFixture.rng(17)
	var rates: Dictionary[int, bool] = {}
	for year: int in 30:
		var announced: int = EarningsMarket.bond_coupon_tenths_at(bond, state.market.tide)
		assert_eq(MarketReadouts.dividend_shown(state, EarningsMarket.BOND_ID), announced, "what the board shows")
		var cash: int = state.players[0].cash
		var result: EarningsYearResult = resolver.advance_year(state, rng)
		var change: StalkYearChange = result.change_for(EarningsMarket.BOND_ID)
		assert_eq(change.price_after, 100)
		assert_false(change.did_split)
		assert_false(change.went_bankrupt)
		assert_eq(result.dividend_tenths[EarningsMarket.BOND_ID], announced, "year %d" % result.year)
		assert_eq(state.players[0].cash - cash, DividendRules.paid_on(10, announced))
		rates[announced] = true
	assert_eq(state.players[0].shares_of(EarningsMarket.BOND_ID), 10)
	assert_gt(rates.size(), 3, "and over thirty years the rate moves")


func test_the_bonds_rate_runs_from_one_to_five_against_the_tide() -> void:
	var bond: StalkDefinition = _library.stalk_by_id(EarningsMarket.BOND_ID)
	assert_eq(EarningsMarket.bond_coupon_tenths_at(bond, 0.0), 30, "3 at rest")
	assert_eq(EarningsMarket.bond_coupon_tenths_at(bond, ValuationRules.TIDE_LIMIT), 10, "1 with the market at its highest")
	assert_eq(EarningsMarket.bond_coupon_tenths_at(bond, -ValuationRules.TIDE_LIMIT), 50, "5 with it at its lowest")
	assert_eq(EarningsMarket.bond_coupon_tenths_at(bond, -60.0), 40)
	assert_almost_eq(EarningsMarket.risk_free_yield_percent_at(bond, -60.0), 4.0, 0.000001)


func test_the_bond_is_the_risk_free_rate_the_base_multiple_is_measured_against() -> void:
	var bond: StalkDefinition = _library.stalk_by_id(EarningsMarket.BOND_ID)
	assert_eq(EarningsMarket.bond_coupon(bond), bond.bear_dividend, "the coupon is the same in both moods")
	assert_almost_eq(EarningsMarket.risk_free_yield_percent(bond), 3.0, 0.000001)
	assert_almost_eq(EarningsMarket.earnings_yield_percent(ValuationRules.BASE_MULTIPLE), 8.0, 0.000001)
	assert_almost_eq(EarningsMarket.equity_premium_percent(bond), 5.0, 0.000001,
		"12.5x pays five points over the bond (§3.4)")


# ---------------------------------------------------- bankruptcy, splits, pay

func test_bankruptcy_is_one_pass_and_wipes_out_holders() -> void:
	var state: GameState = _new_state()
	state.players[0].set_shares(&"monorail", 40)
	_doom(state, &"monorail")
	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(7))
	var row: StalkState = state.stalk_by_id(&"monorail")
	assert_true(row.is_bankrupt)
	assert_eq(row.price, 0)
	assert_eq(result.change_for(&"monorail").price_after, 0)
	assert_true(result.bankrupt_ids().has(&"monorail"))
	assert_eq(state.players[0].shares_of(&"monorail"), 0)
	assert_eq(result.dividend_tenths[&"monorail"], 0)


func test_a_bankrupt_company_is_never_advanced_again() -> void:
	var state: GameState = _new_state()
	_doom(state, &"monorail")
	var resolver: EarningsYearResolver = _quiet_resolver()
	var rng: RandomNumberGenerator = StalksFixture.rng(7)
	resolver.advance_year(state, rng)
	var frozen: float = state.market.company_by_id(&"monorail").revenue
	resolver.advance_year(state, rng)
	assert_eq(state.market.company_by_id(&"monorail").revenue, frozen)
	assert_eq(state.stalk_by_id(&"monorail").price, 0)


func test_a_split_doubles_holders_and_is_value_neutral() -> void:
	var state: GameState = _new_state()
	var company: CompanyState = state.market.company_by_id(&"farmsplus")
	company.profit = float(company.shares_outstanding) * 32.0
	company.revenue = company.profit * 100.0 / company.margin_percent
	var shares_before: int = company.shares_outstanding
	state.players[0].set_shares(&"farmsplus", 10)

	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(8))
	var ledger: PriceLedger = result.ledger_for(&"farmsplus")
	assert_gt(ledger.price_after, PriceIdentity.SPLIT_ABOVE, "it priced above 300 before splitting")
	assert_true(result.change_for(&"farmsplus").did_split)
	assert_eq(state.players[0].shares_of(&"farmsplus"), 20)
	assert_eq(company.shares_outstanding, shares_before * 2)
	assert_eq(state.stalk_by_id(&"farmsplus").price, PriceIdentity.split_price(ledger.price_after))
	assert_eq(state.stalk_by_id(&"farmsplus").price, company.price)
	var worth_if_unsplit: int = 10 * ledger.price_after
	assert_between(20 * company.price - worth_if_unsplit, 0, 20, "a split rounds up, so worth moves at most a dollar a share")


func test_dividends_are_paid_on_post_split_shares_from_earnings() -> void:
	var state: GameState = _new_state()
	var company: CompanyState = state.market.company_by_id(&"teamsters")
	# Earnings far enough above a split that no year's flow can keep it under.
	company.profit = float(company.shares_outstanding) * 40.0
	company.revenue = company.profit * 100.0 / company.margin_percent
	state.players[0].set_shares(&"teamsters", 10)
	var cash_before: int = state.players[0].cash

	var result: EarningsYearResult = _quiet_resolver().advance_year(state, StalksFixture.rng(10))
	assert_true(result.change_for(&"teamsters").did_split)
	assert_eq(result.dividend_tenths[&"teamsters"], company.dividend_tenths())
	assert_gt(company.dividend_tenths(), 0, "a big payer pays")
	assert_eq(result.dividends[state.players[0].id], DividendRules.paid_on(20, company.dividend_tenths()), "twenty shares, not ten")
	assert_eq(state.players[0].cash, cash_before + result.dividends[state.players[0].id])


func test_a_company_with_no_payout_policy_never_pays() -> void:
	for result: EarningsYearResult in _run(18, 15):
		assert_eq(result.dividend_tenths[&"stryker"], 0)
		assert_eq(result.dividend_tenths[&"meowly"], 0)


# ---------------------------------------------------------------- flow input

func test_net_shares_traded_feed_flow_and_are_then_cleared() -> void:
	# The desk refills the input at step 13 (test_npc_desk.gd covers that), so an
	# empty desk here keeps this test about the input alone.
	var state: GameState = _new_state()
	state.market.desk = NpcDesk.new()
	state.market.net_shares_traded = {&"pillows": 400}
	_quiet_resolver().advance_year(state, StalksFixture.rng(13))
	var company: CompanyState = state.market.company_by_id(&"pillows")
	assert_gt(company.flow, 0.0, "net buying pushes the price up")
	assert_lte(company.flow, PriceIdentity.flow_limit(company.fair_value) + 0.000001, "and is clamped")
	assert_eq(state.market.company_by_id(&"chichen").flow, 0.0, "nobody traded it")
	assert_true(state.market.net_shares_traded.is_empty(), "last year's trading is consumed once")


# --------------------------------------------------- the rules of the seam

func test_no_shared_pipeline_file_asks_which_mode_it_is() -> void:
	# §13.3: the moment a shared file says `if mode ==`, the modes are entangled
	# and the seam needs redesigning, not another branch. The base class both
	# resolvers extend is shared too, and a branch can test for a missing market
	# as well as a present one (docs/test-audit.md FE10).
	for path: String in [
		"res://src/sim/year_pipeline.gd",
		"res://src/sim/year_resolver.gd",
		"res://src/sim/year_settlement.gd",
		"res://src/sim/trade_rules.gd",
		"res://src/sim/loan_rules.gd",
		"res://src/sim/event_pool.gd",
		"res://src/sim/match_authority.gd",
	]:
		var text: String = FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s was read" % path)
		assert_false(text.contains("settings.mode"), "%s asks which mode it is" % path)
		assert_false(text.contains("market != null"), "%s branches on the StalkleHeads market" % path)
		assert_false(text.contains("market == null"), "%s branches on a missing market" % path)


func test_the_price_path_uses_no_transcendental_function() -> void:
	# §3.7: only + - * / and explicit rounding in the price path, because the
	# standard library's pow/exp/log are not guaranteed identical across
	# platforms and the price must be.
	for path: String in [
		"res://src/sim/earnings_year_resolver.gd",
		"res://src/sim/earnings_market.gd",
		"res://src/sim/company_state.gd",
		"res://src/sim/industry_state.gd",
		"res://src/sim/valuation_rules.gd",
		"res://src/sim/price_identity.gd",
		"res://src/sim/dividend_rules.gd",
		"res://src/sim/regime_rules.gd",
		# The squeeze's spike, end chance and drift, and the news dollars, all feed
		# the price (D213, D220, D209); docs/test-audit.md FE9.
		"res://src/sim/short_interest_rules.gd",
		"res://src/sim/market_news_rules.gd",
	]:
		var text: String = FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s was read" % path)
		for name: String in ["pow(", "exp(", "log(", "sqrt(", "sin(", "cos("]:
			assert_false(text.contains(name), "%s calls %s" % [path, name])
		# The power operator, looked for in code only: comments use ** for bold.
		var powers: PackedStringArray = []
		for line: String in text.split("\n"):
			if line.get_slice("#", 0).contains("**"):
				powers.append(line.strip_edges())
		assert_eq(powers, PackedStringArray(), "%s uses the ** operator" % path)
