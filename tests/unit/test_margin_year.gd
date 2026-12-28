extends GutTest
## Trading on margin in a StalkleHeads year (phase M2 of
## docs/margin-trading-study.md): the year end in `YearSettlement`, the forced
## sale at step 0 of `EarningsYearResolver.advance_year`, the order flow from
## both, the actions in `MatchAuthority`, and the year digest's record.
## MarginRules' own arithmetic is test_margin_rules.gd.
##
## Margin is switched on here by setting `GameSettings.margin_enabled` directly,
## so each test chooses it without going through the lobby. In a real match,
## `MatchSetup.apply_mode_rules` turns it on from the Loans switch (phase M4,
## decisions.md D265). Every RNG is seeded.


var _library: ContentLibrary


func before_all() -> void:
	_library = FixedContent.base()
	_library.load_fundamentals()


# --------------------------------------------------------------------- helpers

func _state(margin: bool, max_years: int = 10, player_count: int = 2) -> GameState:
	var settings: GameSettings = StalksFixture.make_settings(max_years)
	settings.margin_enabled = margin
	var state: GameState = EarningsMarket.new_game_state(_library, settings)
	for index: int in player_count:
		state.players.append(PlayerState.new(StringName("p%d" % index), "P%d" % index, 10000))
	return state


## A match one year in, so trading is open and every price is a real one.
func _one_year_in(margin: bool = true, max_years: int = 10) -> Array:
	var state: GameState = _state(margin, max_years)
	var resolver: EarningsYearResolver = EarningsYearResolver.new(_library.short_squeeze)
	var rng: RandomNumberGenerator = StalksFixture.rng(41)
	resolver.open_match(state, rng)
	resolver.advance_year(state, rng)
	return [state, resolver, rng]


## The two living companies with the highest prices, highest first.
func _two_dear_rows(state: GameState) -> Array[StalkState]:
	var rows: Array[StalkState] = []
	for company: CompanyState in state.market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		if row != null and row.has_value() and not row.is_price_static():
			rows.append(row)
	rows.sort_custom(_dearer_first)
	return [rows[0], rows[1]]


static func _dearer_first(a: StalkState, b: StalkState) -> bool:
	if a.price != b.price:
		return a.price > b.price
	return a.id < b.id


## Puts `player` in an open call: 20 of the dearest row and 20 of the next, no
## cash, and owed enough that equity is 20% of holdings; flagged as called at
## the last year end.
func _put_in_call(state: GameState, player: PlayerState) -> void:
	var rows: Array[StalkState] = _two_dear_rows(state)
	player.holdings.clear()
	player.set_shares(rows[0].id, 20)
	player.set_shares(rows[1].id, 20)
	player.cash = 0
	var held: int = TradeRules.holdings_value(player, state)
	@warning_ignore("integer_division")
	player.margin_owed = held * 80 / 100
	player.margin_call = true
	assert_true(MarginRules.is_in_call(player, state), "set-up: an open call")


# ----------------------------------------------------- nobody borrowing

func test_margin_on_with_nobody_borrowing_plays_exactly_the_same_match() -> void:
	var off: GameState = _state(false)
	var on: GameState = _state(true)
	var off_resolver: EarningsYearResolver = EarningsYearResolver.new(_library.short_squeeze)
	var on_resolver: EarningsYearResolver = EarningsYearResolver.new(_library.short_squeeze)
	var off_rng: RandomNumberGenerator = StalksFixture.rng(7)
	var on_rng: RandomNumberGenerator = StalksFixture.rng(7)
	off_resolver.open_match(off, off_rng)
	on_resolver.open_match(on, on_rng)
	for year: int in 10:
		var a: EarningsYearResult = off_resolver.advance_year(off, off_rng)
		var b: EarningsYearResult = on_resolver.advance_year(on, on_rng)
		assert_eq(b.net_worths, a.net_worths, "year %d" % (year + 1))
		assert_true(b.margin_changes.is_empty(), "nothing owed, nothing recorded")
	for index: int in off.stalks.size():
		assert_eq(on.stalks[index].price, off.stalks[index].price, String(off.stalks[index].id))
	assert_eq(on_rng.state, off_rng.state, "no extra draw")


# ----------------------------------------------------------- the year end

func test_the_year_end_charges_interest_and_net_worth_subtracts_what_is_owed() -> void:
	var setup: Array = _one_year_in()
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	MarginRules.borrow(player, 1249)
	var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	var change: MarginYearChange = result.margin_change_for(player.id)
	assert_not_null(change)
	assert_eq(change.interest_added, 99, "8% of 1,249, truncated")
	assert_eq(player.margin_owed, 1348)
	assert_eq(result.net_worths[player.id], TradeRules.net_worth(player, state))
	assert_eq(player.net_worth, TradeRules.holdings_value(player, state) + player.cash - 1348)
	assert_null(result.margin_change_for(&"p1"), "the other player owes nothing")


func test_a_year_end_below_the_line_makes_a_call() -> void:
	# Owing a fixed 80% of holdings, seed 41 wiped the player out, so the test
	# never saw a call (docs/test-audit.md FE1). Instead, a twin match plays the
	# same year owing nothing, which gives the holdings' value after the year,
	# and the real match owes enough that equity lands near 15% of that: below
	# the 30% call line and above a wipe-out, whatever the seed does to prices.
	var twin_setup: Array = _one_year_in()
	var twin_state: GameState = twin_setup[0]
	var twin_player: PlayerState = twin_state.players[0]
	_put_in_call(twin_state, twin_player)
	twin_player.margin_call = false
	twin_player.margin_owed = 0
	(twin_setup[1] as EarningsYearResolver).advance_year(twin_state, twin_setup[2])
	var held_after: int = TradeRules.holdings_value(twin_player, twin_state)
	assert_gt(held_after, 0, "set-up: the two rows still have value after the year")

	var setup: Array = _one_year_in()
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	_put_in_call(state, player)
	player.margin_call = false
	# Owed after 8% interest is about 85% of the holdings after the year.
	@warning_ignore("integer_division")
	player.margin_owed = held_after * 85 / (100 + MarginRules.INTEREST_PERCENT)
	var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	for index: int in state.stalks.size():
		assert_eq(state.stalks[index].price, twin_state.stalks[index].price,
			"set-up: what is owed does not move %s" % state.stalks[index].id)

	var change: MarginYearChange = result.margin_change_for(player.id)
	assert_not_null(change)
	if change == null:
		return
	assert_false(change.wiped_out, "equity stays above zero")
	assert_false(player.is_bankrupt)
	assert_between(change.equity_percent, 1, MarginRules.CALL_BELOW_PERCENT - 1,
		"equity is below the call line")
	assert_true(change.in_call, "a year end below the line makes a call")
	assert_true(player.margin_call, "the player is flagged as called")
	assert_gt(change.call_amount, 0, "a call asks for something")
	assert_eq(change.call_amount, MarginRules.call_amount(player, state))


# ------------------------------------------------------- the forced sale

func test_a_call_settled_in_the_window_sells_nothing() -> void:
	var setup: Array = _one_year_in()
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	_put_in_call(state, player)
	var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(player, state)
	for sale: MarginYearChange.Sale in plan:
		TradeRules.apply_sell(player, state.stalk_by_id(sale.stalk_id), sale.shares)
	assert_false(MarginRules.is_in_call(player, state), "settled by selling")
	var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	var change: MarginYearChange = result.margin_change_for(player.id)
	assert_not_null(change, "interest is still charged")
	assert_true(change.forced_sales.is_empty())


func test_a_call_not_settled_is_sold_for_at_the_prices_the_player_saw_and_enters_the_flow() -> void:
	var setup: Array = _one_year_in()
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	_put_in_call(state, player)
	var owed_before: int = player.margin_owed
	var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(player, state)
	assert_false(plan.is_empty())
	var sold_id: StringName = plan[0].stalk_id
	var price_seen: int = state.stalk_by_id(sold_id).price
	var flow_before: int = state.market.net_shares_traded.get(sold_id, 0)
	var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	var change: MarginYearChange = result.margin_change_for(player.id)
	assert_eq(change.forced_sales.size(), plan.size())
	assert_eq(change.forced_sales[0].stalk_id, sold_id, "the largest holding first")
	assert_eq(change.forced_sales[0].shares, plan[0].shares)
	assert_eq(change.forced_sales[0].price, price_seen, "at last year's closing price")
	assert_eq(change.owed_before, owed_before)
	assert_eq(
		result.net_shares_priced.get(sold_id, 0), flow_before - plan[0].shares,
		"the sale is this year's flow, like any trade in the window",
	)


## The preview READY's question shows (D311) is the sale the year makes: the
## same holdings, shares and prices, and the same total, for several calls of
## different depth. Both come from `MarginRules.forced_sale_plan`; this is the
## check that the year does not sell anything the plan did not say.
func test_the_preview_is_exactly_the_sale_the_year_makes() -> void:
	for owed_percent: int in [72, 80, 90, 99]:
		var setup: Array = _one_year_in()
		var state: GameState = setup[0]
		var player: PlayerState = state.players[0]
		_put_in_call(state, player)
		var held: int = TradeRules.holdings_value(player, state)
		@warning_ignore("integer_division")
		player.margin_owed = held * owed_percent / 100
		var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(player, state)
		var value: int = MarginRules.forced_sale_value(player, state)
		var preview: PackedStringArray = MarginSaleText.lines(plan, state)
		assert_false(plan.is_empty(), "owing %d%%: a sale" % owed_percent)

		var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
		var sold: Array[MarginYearChange.Sale] = result.margin_change_for(player.id).forced_sales
		assert_eq(sold.size(), plan.size(), "owing %d%%: as many sales" % owed_percent)
		for index: int in mini(sold.size(), plan.size()):
			assert_eq(sold[index].stalk_id, plan[index].stalk_id)
			assert_eq(sold[index].shares, plan[index].shares)
			assert_eq(sold[index].price, plan[index].price)
		assert_eq(MarginSaleText.total(sold), value, "owing %d%%: the same total" % owed_percent)
		assert_eq(MarginSaleText.lines(sold, state), preview, "owing %d%%: the same words" % owed_percent)


func test_an_away_player_is_sold_for_like_anyone_else() -> void:
	var setup: Array = _one_year_in()
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	_put_in_call(state, player)
	player.is_away = true
	var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(player, state)
	var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	var change: MarginYearChange = result.margin_change_for(player.id)
	# The year does not wait for them, and neither does the call: the same sale
	# as anyone's, only what the call needs. (What the year's prices then do to
	# the rest is the year's business; this seed goes on to wipe them out.)
	assert_eq(change.forced_sales.size(), plan.size())
	for index: int in plan.size():
		assert_eq(change.forced_sales[index].stalk_id, plan[index].stalk_id)
		assert_eq(change.forced_sales[index].shares, plan[index].shares)


func test_a_wipe_out_bankrupts_and_its_sales_are_next_years_flow() -> void:
	var setup: Array = _one_year_in()
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	var row: StalkState = _two_dear_rows(state)[0]
	player.holdings.clear()
	player.set_shares(row.id, 10)
	player.cash = 0
	player.margin_owed = 1000000
	var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	var change: MarginYearChange = result.margin_change_for(player.id)
	assert_true(change.wiped_out)
	assert_true(player.is_bankrupt)
	assert_eq(player.margin_owed, 0)
	assert_eq(result.net_worths[player.id], 0)
	assert_gt(change.written_off, 0)
	# What the report shows (D274): the start, the end, and the debt.
	var opening_price: int = change.holdings_before[0].price
	assert_eq(change.holdings_before.size(), 1)
	assert_eq(change.holdings_before[0].shares, 10)
	assert_eq(change.cash_before, 0)
	assert_eq(change.owed_at_start, 1000000)
	assert_eq(change.owed_at_wipe_out, 1000000 + change.interest_added)
	assert_eq(change.worth_before(), 10 * opening_price)
	assert_eq(change.owed_at_wipe_out - change.worth_at_wipe_out(), change.written_off,
		"what the sale and the cash could not repay was written off")
	var lines: Array[MarginYearChange.WipeOutLine] = change.wipe_out_lines()
	assert_eq(lines.size(), 1)
	assert_eq(lines[0].value_before(), 10 * opening_price)
	if row.has_value():
		assert_eq(lines[0].value_after(), change.wipe_out_sales[0].proceeds())
	else:
		assert_eq(lines[0].value_after(), 0, "bankrupt in the year: nothing to sell")
	# A split in the year doubles what was held before it is sold.
	var sold: int = 10
	if row.did_split:
		sold = 20
	if row.has_value():
		assert_eq(change.wipe_out_sales[0].shares, sold)
		assert_eq(
			state.market.net_shares_traded.get(row.id, 0),
			result.desk.net_shares.get(row.id, 0) - sold,
			"the desk's trades and the wipe-out's, both next year's flow",
		)


func test_everyone_owing_has_the_year_start_recorded_and_nobody_else() -> void:
	var setup: Array = _one_year_in()
	var state: GameState = setup[0]
	var owing: PlayerState = state.players[0]
	var row: StalkState = _two_dear_rows(state)[0]
	owing.set_shares(row.id, 3)
	owing.margin_owed = 100
	var cash: int = owing.cash
	var price: int = row.price
	var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	var change: MarginYearChange = result.margin_change_for(owing.id)
	assert_eq(change.holdings_before.size(), 1)
	assert_eq(change.holdings_before[0].price, price, "the price the player saw")
	assert_eq(change.cash_before, cash)
	assert_eq(change.owed_at_start, 100)
	assert_false(change.wiped_out)
	assert_null(result.margin_change_for(state.players[1].id), "owing nothing, no record")


func test_a_call_at_the_final_year_end_ends_the_match_with_what_is_owed_subtracted() -> void:
	# A twin that owes nothing gives the holdings' value after the year, as in
	# test_a_year_end_below_the_line_makes_a_call, so the debt ends in a call.
	var twin_setup: Array = _one_year_in(true, 1)
	var twin_state: GameState = twin_setup[0]
	_put_in_call(twin_state, twin_state.players[0])
	twin_state.players[0].margin_call = false
	twin_state.players[0].margin_owed = 0
	(twin_setup[1] as EarningsYearResolver).advance_year(twin_state, twin_setup[2])
	var held_after: int = TradeRules.holdings_value(twin_state.players[0], twin_state)

	var setup: Array = _one_year_in(true, 1)
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	_put_in_call(state, player)
	player.margin_call = false
	@warning_ignore("integer_division")
	player.margin_owed = held_after * 85 / (100 + MarginRules.INTEREST_PERCENT)
	var result: EarningsYearResult = (setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	assert_true(state.is_over)
	assert_true(result.is_final_year)
	assert_true(result.margin_change_for(player.id).in_call, "called at the final year end")
	assert_false(player.is_bankrupt)
	assert_gt(player.margin_owed, 0)
	assert_eq(result.net_worths[player.id], held_after + player.cash - player.margin_owed, "ranked on equity")


# ------------------------------------------------------------- the actions

func _authority(setup: Array) -> MatchAuthority:
	return MatchAuthority.new(setup[0], setup[1], setup[2])


func test_buy_borrows_only_when_the_request_allows_it() -> void:
	var setup: Array = _one_year_in()
	var authority: MatchAuthority = _authority(setup)
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	var row: StalkState = _two_dear_rows(state)[0]
	@warning_ignore("integer_division")
	var shares: int = player.cash / row.price + 1
	# The desk's own trades this year are already in the entry, so the check is
	# on the change, not on the total (docs/test-audit.md FE6).
	var traded_before: int = state.market.net_shares_traded.get(row.id, 0)
	assert_eq(
		authority.buy(player.id, row.id, shares, false),
		TradeRules.unaffordable_reason(row.price * shares, player.cash),
		"switch off: refused as today",
	)
	assert_eq(player.margin_owed, 0)
	assert_eq(state.market.net_shares_traded.get(row.id, 0), traded_before,
		"a refused buy records no trade")
	var cash_before: int = player.cash
	assert_eq(authority.buy(player.id, row.id, shares, true), "")
	assert_eq(player.margin_owed, row.price * shares - cash_before, "only the shortfall")
	assert_eq(player.cash, 0)
	assert_eq(state.market.net_shares_traded.get(row.id, 0), traded_before + shares,
		"a trade like any other")


func test_buy_is_refused_in_an_open_call_and_over_buying_power() -> void:
	var setup: Array = _one_year_in()
	var authority: MatchAuthority = _authority(setup)
	var state: GameState = setup[0]
	var row: StalkState = _two_dear_rows(state)[1]
	var other: PlayerState = state.players[1]
	@warning_ignore("integer_division")
	var too_many: int = MarginRules.buying_power(other, state) / row.price + 1
	assert_ne(authority.buy(other.id, row.id, too_many, true), "")
	_put_in_call(state, state.players[0])
	assert_eq(authority.buy(&"p0", row.id, 1, true), MarginRules.CALL_REASON)
	assert_eq(authority.sell(&"p0", row.id, 1), "", "selling is never refused for a call")


func test_borrow_and_repay_through_the_authority() -> void:
	var setup: Array = _one_year_in()
	var authority: MatchAuthority = _authority(setup)
	var player: PlayerState = (setup[0] as GameState).players[0]
	var net_before: int = player.net_worth
	assert_eq(authority.borrow_on_margin(player.id, 2000), "")
	assert_eq(player.margin_owed, 2000)
	assert_eq(player.net_worth, net_before, "borrowing leaves net worth")
	assert_ne(authority.borrow_on_margin(player.id, 100000), "")
	assert_eq(authority.repay_margin(player.id, 500), "")
	assert_eq(player.margin_owed, 1500)
	assert_ne(authority.repay_margin(&"nobody", 1), "")


func test_with_margin_off_the_authority_buys_exactly_as_before() -> void:
	var setup: Array = _one_year_in(false)
	var authority: MatchAuthority = _authority(setup)
	var state: GameState = setup[0]
	var player: PlayerState = state.players[0]
	var row: StalkState = _two_dear_rows(state)[0]
	@warning_ignore("integer_division")
	var shares: int = player.cash / row.price + 1
	# The desk's own trades this year are already in the entry, so the check is
	# on the change, not on the total (docs/test-audit.md FE6).
	var traded_before: int = state.market.net_shares_traded.get(row.id, 0)
	assert_eq(
		authority.buy(player.id, row.id, shares, true),
		TradeRules.validate_buy(player, row, shares, state),
		"allow_borrow means nothing without margin",
	)
	assert_eq(authority.borrow_on_margin(player.id, 100), "Margin is not available in this game.")


# --------------------------------------------------------------- the digest

func test_the_digest_gives_each_player_only_their_own_record() -> void:
	var setup: Array = _one_year_in()
	var state: GameState = setup[0]
	MarginRules.borrow(state.players[0], 1000)
	(setup[1] as EarningsYearResolver).advance_year(state, setup[2])
	var digest: YearDigest = YearDigest.for_latest_year(state)
	assert_not_null(digest.margin_for(&"p0"))
	assert_eq(digest.margin_for(&"p0").interest_added, 80)
	assert_null(digest.margin_for(&"p1"))


# ------------------------------------------------------- a whole match

func test_a_seeded_match_with_a_borrower_runs_to_the_end() -> void:
	var state: GameState = _state(true, 10)
	var resolver: EarningsYearResolver = EarningsYearResolver.new(_library.short_squeeze)
	var rng: RandomNumberGenerator = StalksFixture.rng(19)
	var authority: MatchAuthority = MatchAuthority.new(state, resolver, rng)
	resolver.open_match(state, rng)
	authority.advance_year()
	var borrower: PlayerState = state.players[0]
	var borrowing_buys: int = 0
	var loop_guard: int = 0
	while not state.is_over:
		loop_guard += 1
		if loop_guard > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		if not borrower.is_bankrupt:
			# Sell everything, then buy the dearest row with all of buying power.
			for held_id: StringName in borrower.held_stalk_ids():
				authority.sell(borrower.id, held_id, borrower.shares_of(held_id))
			var row: StalkState = _two_dear_rows(state)[0]
			@warning_ignore("integer_division")
			var shares: int = MarginRules.buying_power(borrower, state) / row.price
			var owed_before: int = borrower.margin_owed
			if shares > 0:
				authority.buy(borrower.id, row.id, shares, true)
			# Checked straight after a buy that borrowed, while prices stand
			# still. Interest and falling prices can leave owed above the limit
			# with no new borrowing, so only a buy that borrowed is held to it.
			# The old bound, twice the limit plus 100,000 after the year, could
			# not be reached from 10,000 of cash (docs/test-audit.md FE5).
			if borrower.margin_owed > owed_before:
				borrowing_buys += 1
				assert_lte(borrower.margin_owed, MarginRules.owed_limit(borrower, state),
					"year %d: a buy never borrows past the limit" % state.year)
		authority.advance_year()
		assert_gte(borrower.margin_owed, 0)
	assert_gt(borrowing_buys, 0, "set-up: the borrower did borrow to buy")
	assert_eq(state.year, 11)
	var last: YearResult = state.latest_result()
	assert_eq(last.net_worths[borrower.id], TradeRules.net_worth(borrower, state))
