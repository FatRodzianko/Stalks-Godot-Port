extends GutTest
## StalkleHeads phase S6: a match over the wire (docs/stalkleheads-design.md §9,
## §11 S6; decisions.md D176-D178).
##
## **The one property everything here is a case of:** a client's copy of a
## StalkleHeads match, built from what the host sent, is the host's match -
## every company field, every derived readout, every year's result - to the
## last bit of every float. Compared as lines of text (`WireMatch`), so a
## failure names the field that parted.
##
## The cases are the ways a copy is made:
##
## - **every snapshot** in a long match, applied to a fresh replica that loaded
##   only the base game's content, as a joining client does;
## - **every live year**, replayed from the replica's market before the year;
## - **a whole history**, replayed from year 0 on a player who was not there;
## - **a host migration**, where the replica becomes the host and the match must
##   go on to make exactly the years the departed host would have made;
## - **over ENet**, through the real sessions, to prove the order a client
##   applies things in.
##
## And the refusals: content that does not match, and blocks that are short or
## point outside what they index.


const SEEDS: Array[int] = [11, 4242, 90210]
const YEARS: int = 60
## How many seeds `test_a_failed_company_has_no_valuation` tries.
const FAILURE_SEEDS_TRIED: int = 20
## Extra seeds for the margin hand-over, so at least two reach a forced sale
## whatever the news draws (D301 moved seed 4242 off one; D347 moved more,
## since chained market news now plays differently).
const MORE_MARGIN_SEEDS: Array[int] = [7, 2024, 31337, 99, 123, 555]


# ------------------------------------------------------------------ helpers

func _client_library() -> ContentLibrary:
	# A joining client loads the base game's content and learns the mode from
	# the first snapshot (decisions.md D171), so the tests do the same.
	return ContentLibrary.load_from()


## A fresh replica holding the host's match as a welcome would leave it.
func _welcomed(host: GameState, library: ContentLibrary) -> GameState:
	var replica: GameState = GameState.new(GameSettings.new())
	assert_eq(StateSync.apply_state(replica, StateSync.encode_state(host, 0), library), "")
	assert_eq(StateSync.apply_history(replica, StateSync.encode_history(host), library), "")
	return replica


func _assert_same(host: PackedStringArray, replica: PackedStringArray, what: String) -> bool:
	var difference: String = WireMatch.first_difference(host, replica)
	assert_eq(difference, "", what)
	return difference.is_empty()


# ------------------------------------------------------------ the snapshot

## Every year of three long matches, a snapshot onto a fresh replica, which
## must hold the host's market exactly - derived readouts included. This is the
## test of `CompanyState.derive_readouts` against `reprice`.
func test_every_snapshot_rebuilds_the_hosts_market_exactly() -> void:
	var splits: int = 0
	var failures: int = 0
	for seed_value: int in SEEDS:
		var played: WireMatch = WireMatch.start(seed_value)
		for _year: int in YEARS:
			var replica: GameState = GameState.new(GameSettings.new())
			assert_eq(
				StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), _client_library()), ""
			)
			if not _assert_same(
				WireMatch.state_lines(played.state), WireMatch.state_lines(replica),
				"seed %d year %d" % [seed_value, played.state.year],
			):
				return
			if played.state.is_over:
				break
			var result: EarningsYearResult = WireMatch.play_year(played.authority)
			for change: StalkYearChange in result.stalk_changes:
				splits += int(change.did_split)
				failures += int(change.went_bankrupt)
	# The comparison only means something if the matches split and failed
	# companies, which are where a derivation could go wrong.
	assert_gt(splits, 0, "the matches should include splits")
	assert_gt(failures, 0, "and bankruptcies")


## Year 0, before any earnings season, is the profiles' own figures; a replica
## that derived them instead would be a float's width out.
func test_a_year_zero_snapshot_is_the_profiles_market() -> void:
	var played: WireMatch = WireMatch.start(4242)
	var replica: GameState = GameState.new(GameSettings.new())
	StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), _client_library())

	_assert_same(WireMatch.state_lines(played.state), WireMatch.state_lines(replica), "year 0")


## A replica already holding a market gets it overwritten, not merged.
func test_a_snapshot_overwrites_a_replica_that_already_has_a_market() -> void:
	var played: WireMatch = WireMatch.start(11)
	var replica: GameState = _welcomed(played.state, _client_library())
	played.play(12)

	StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), _client_library())

	_assert_same(WireMatch.state_lines(played.state), WireMatch.state_lines(replica), "year 12")


# ---------------------------------------------------------- the live year

## A client present for the whole match: each year arrives as its inputs, is
## replayed from the replica's market before the year, and then the snapshot
## lands. The replayed result must be the host's result, ledgers and all.
func test_every_live_year_replays_to_the_hosts_result() -> void:
	var library: ContentLibrary = _client_library()
	for seed_value: int in SEEDS:
		var played: WireMatch = WireMatch.start(seed_value)
		var replica: GameState = _welcomed(played.state, library)
		for _year: int in YEARS:
			if played.state.is_over:
				break
			var result: EarningsYearResult = WireMatch.play_year(played.authority)
			var data: Dictionary = StateSync.encode_year_result(result, played.state)
			var replayed: YearResult = StateSync.decode_live_year(replica, data, library)
			assert_not_null(replayed)
			StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), library)
			if not _assert_same(
				WireMatch.result_lines(result), WireMatch.result_lines(replayed),
				"seed %d year %d result" % [seed_value, result.year],
			):
				return
			if not _assert_same(
				WireMatch.state_lines(played.state), WireMatch.state_lines(replica),
				"seed %d year %d state" % [seed_value, result.year],
			):
				return


## The year record carries inputs, not outcomes: no row changes and no mood.
func test_a_year_travels_as_its_inputs() -> void:
	var played: WireMatch = WireMatch.start(4242)
	var result: EarningsYearResult = WireMatch.play_year(played.authority)

	var data: Dictionary = StateSync.encode_year_result(result, played.state)

	assert_false(data.has("stalk_changes"), "the changes are the replay's to rebuild")
	assert_false(data.has("mood"), "and so is the mood")
	assert_true(data["inputs"] is PackedInt32Array, "the inputs are one packed block")


# ---------------------------------------------------------------- rejoining

## A player who was not there: the whole record, replayed from year 0, must be
## the host's record year for year.
func test_a_welcomed_history_is_the_hosts_year_for_year() -> void:
	for seed_value: int in SEEDS:
		var played: WireMatch = WireMatch.start(seed_value)
		played.play(YEARS)

		var replica: GameState = _welcomed(played.state, _client_library())

		assert_eq(replica.history.size(), played.state.history.size())
		for index: int in played.state.history.size():
			if not _assert_same(
				WireMatch.result_lines(played.state.history[index]),
				WireMatch.result_lines(replica.history[index]),
				"seed %d history year %d" % [seed_value, index + 1],
			):
				return


## A rejoining player and one who never left end up holding the same match.
func test_a_rejoiner_holds_the_same_match_as_a_player_who_stayed() -> void:
	var library: ContentLibrary = _client_library()
	var played: WireMatch = WireMatch.start(90210)
	var stayed: GameState = _welcomed(played.state, library)
	for _year: int in 25:
		var result: EarningsYearResult = WireMatch.play_year(played.authority)
		var replayed: YearResult = StateSync.decode_live_year(
			stayed, StateSync.encode_year_result(result, played.state), library
		)
		StateSync.apply_state(stayed, StateSync.encode_state(played.state, 0), library)
		stayed.history.append(replayed)

	var rejoined: GameState = _welcomed(played.state, library)

	_assert_same(WireMatch.state_lines(stayed), WireMatch.state_lines(rejoined), "state")
	for index: int in stayed.history.size():
		_assert_same(
			WireMatch.result_lines(stayed.history[index]),
			WireMatch.result_lines(rejoined.history[index]),
			"year %d" % (index + 1),
		)


## The market tide (D387) and the bond's rate that follows it (D389) are part
## of the match a rejoiner is handed: at every year of a long match, a fresh
## replica has the host's tide and shows the host's rate for the bond.
func test_a_rejoiner_has_the_hosts_tide_and_bond_rate() -> void:
	var library: ContentLibrary = _client_library()
	var played: WireMatch = WireMatch.start(90210)
	var tides: Dictionary[float, bool] = {}
	var rates: Dictionary[int, bool] = {}
	for _year: int in 25:
		WireMatch.play_year(played.authority)
		var rejoined: GameState = _welcomed(played.state, library)
		var host_market: EarningsMarket = played.state.market
		var rejoined_market: EarningsMarket = rejoined.market
		var host_rate: int = MarketReadouts.dividend_shown(played.state, EarningsMarket.BOND_ID)
		assert_eq(rejoined_market.tide, host_market.tide, "tide, year %d" % played.state.year)
		assert_eq(
			MarketReadouts.dividend_shown(rejoined, EarningsMarket.BOND_ID), host_rate,
			"bond rate, year %d" % played.state.year,
		)
		tides[host_market.tide] = true
		rates[host_rate] = true
	# The comparison only means something if both moved during the match.
	assert_gt(tides.size(), 1, "the tide should have moved")
	assert_gt(rates.size(), 1, "and the bond's rate with it")


# ------------------------------------------------------- trading on margin
#
# margin-trading-study.md phase M3: the same properties, on a match where the
# scripted players borrow (`WireMatch.start(..., true)`). The account, the call
# flag (D273), the forced sale and the wipe-out must all reach a client exactly,
# and a host that takes over must make the same forced sale.

## A margin match long enough that something happens to an account: the
## first year a player is in a call after the year end, or -1.
func _first_call(played: WireMatch, years: int) -> int:
	for _year: int in years:
		if played.state.is_over:
			return -1
		WireMatch.play_year(played.authority)
		for player: PlayerState in played.state.players:
			if player.margin_call:
				return played.state.year
	return -1


## Every snapshot and every live year of margin matches: the client's
## account and call are the host's, and so is every year's margin record.
##
## `SEEDS` are always played. `MORE_MARGIN_SEEDS` are played only until a call,
## a forced sale and a wipe-out have each happened, so the test keeps covering
## all three when new news lines change how a seed plays (b7d745c left none of
## `SEEDS` with a forced sale), without playing more matches than it needs.
func test_on_margin_every_snapshot_and_year_is_the_hosts() -> void:
	var library: ContentLibrary = _client_library()
	var calls: int = 0
	var forced: int = 0
	var wiped: int = 0
	for seed_value: int in SEEDS + MORE_MARGIN_SEEDS:
		if not SEEDS.has(seed_value) and calls > 0 and forced > 0 and wiped > 0:
			break
		var played: WireMatch = WireMatch.start(seed_value, 3, 99, true)
		var replica: GameState = _welcomed(played.state, library)
		assert_true(replica.settings.margin_enabled, "the setting reaches the client")
		for _year: int in 30:
			if played.state.is_over:
				break
			var result: EarningsYearResult = WireMatch.play_year(played.authority)
			var data: Dictionary = StateSync.encode_year_result(result, played.state)
			var replayed: YearResult = StateSync.decode_live_year(replica, data, library)
			assert_not_null(replayed)
			StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), library)
			for change: MarginYearChange in result.margin_changes:
				calls += int(change.in_call)
				forced += int(not change.forced_sales.is_empty())
				wiped += int(change.wiped_out)
			if not _assert_same(
				WireMatch.result_lines(result), WireMatch.result_lines(replayed),
				"seed %d year %d result" % [seed_value, result.year],
			):
				return
			if not _assert_same(
				WireMatch.state_lines(played.state), WireMatch.state_lines(replica),
				"seed %d year %d state" % [seed_value, result.year],
			):
				return
	# The test is only worth something if the matches did what it is about.
	assert_gt(calls, 0, "some player was in a call")
	assert_gt(forced, 0, "some call was sold for")
	assert_gt(wiped, 0, "some player was wiped out")


## A player who leaves while in a call and is welcomed back sees the call, and
## the whole record of what margin did, year for year.
##
## The match is the first of the margin seeds in which somebody is called. It
## used to be seed 4242 alone, and new news content changed that seed's prices
## so nobody was called any more: a red test with no fault in the code. Which
## seed calls somebody depends on the news, so the test looks for one.
func test_a_rejoiner_sees_their_margin_call() -> void:
	var played: WireMatch = null
	for seed_value: int in SEEDS + MORE_MARGIN_SEEDS:
		var candidate: WireMatch = WireMatch.start(seed_value, 3, 99, true)
		if _first_call(candidate, 40) > 0:
			played = candidate
			break
	assert_not_null(played, "one of the margin seeds puts somebody in a call")
	if played == null:
		return

	var rejoined: GameState = _welcomed(played.state, _client_library())

	for player: PlayerState in played.state.players:
		var copy: PlayerState = rejoined.player_by_id(player.id)
		assert_eq(copy.margin_owed, player.margin_owed, "%s owes the same" % player.id)
		assert_eq(copy.margin_call, player.margin_call, "%s has the same call" % player.id)
		assert_eq(
			MarginRules.call_amount(copy, rejoined), MarginRules.call_amount(player, played.state),
			"and the same amount to settle it",
		)
	for index: int in played.state.history.size():
		_assert_same(
			WireMatch.result_lines(played.state.history[index]),
			WireMatch.result_lines(rejoined.history[index]),
			"year %d" % (index + 1),
		)


## A host leaves with a player in a call: the client that takes over must make
## the forced sale the old host would have made, and every year after it.
func test_a_promoted_host_enforces_the_same_margin_call() -> void:
	var taken_over: int = 0
	for seed_value: int in SEEDS + MORE_MARGIN_SEEDS:
		var played: WireMatch = WireMatch.start(seed_value, 3, 99, true)
		var year: int = _first_call(played, 60)
		# Not every seed calls somebody (one goes straight to a wipe-out); the
		# count after the loop makes sure most do.
		if year < 0:
			continue
		var replica: GameState = _welcomed(played.state, _client_library())

		var promoted: MatchAuthority = _take_over(replica, played.authority.rng_state())

		var expected: EarningsYearResult = WireMatch.play_year(played.authority)
		var actual: EarningsYearResult = WireMatch.play_year(promoted)
		var sold: bool = false
		for change: MarginYearChange in expected.margin_changes:
			sold = sold or not change.forced_sales.is_empty()
		# A call can end with nothing to sell (MarginRules.forced_sale_plan);
		# such a seed tests no forced sale, so it is not counted.
		if not sold:
			continue
		taken_over += 1
		if not _assert_same(
			WireMatch.result_lines(expected), WireMatch.result_lines(actual),
			"seed %d year %d result" % [seed_value, expected.year],
		):
			return
		for _more: int in 10:
			if played.state.is_over:
				break
			expected = WireMatch.play_year(played.authority)
			actual = WireMatch.play_year(promoted)
			if not _assert_same(
				WireMatch.result_lines(expected), WireMatch.result_lines(actual),
				"seed %d year %d result" % [seed_value, expected.year],
			):
				return
		_assert_same(
			WireMatch.state_lines(played.state, false), WireMatch.state_lines(promoted.state, false),
			"seed %d state" % seed_value,
		)
	assert_gt(taken_over, 1, "at least two seeds handed a match over mid-call")


# --------------------------------------------------------------- migration

## **The round trip that matters.** The host plays ten years; a client welcomed
## then becomes the host; both go on with the same trades. Every year after the
## handover must be the year the departed host would have made - prices, desk,
## events, players, the lot.
func test_a_promoted_host_makes_the_years_the_old_host_would_have() -> void:
	for seed_value: int in SEEDS:
		var played: WireMatch = WireMatch.start(seed_value)
		played.play(10)
		var replica: GameState = _welcomed(played.state, _client_library())

		var promoted: MatchAuthority = _take_over(replica, played.authority.rng_state())

		for _year: int in 30:
			if played.state.is_over:
				break
			var expected: EarningsYearResult = WireMatch.play_year(played.authority)
			var actual: EarningsYearResult = WireMatch.play_year(promoted)
			if not _assert_same(
				WireMatch.result_lines(expected), WireMatch.result_lines(actual),
				"seed %d year %d result" % [seed_value, expected.year],
			):
				return
			# Presence is left out: a new host marks everybody but itself away
			# until they reconnect, on purpose (D105).
			if not _assert_same(
				WireMatch.state_lines(played.state, false), WireMatch.state_lines(promoted.state, false),
				"seed %d year %d state" % [seed_value, expected.year],
			):
				return


## The market news travels by id beside the year's inputs (D209): a client
## holds the same line as the host for every year, so the bag a promoted host
## draws from next is the one the old host would have drawn from.
func test_every_year_s_market_news_reaches_the_client_by_id() -> void:
	var played: WireMatch = WireMatch.start(4242)
	played.play(10)
	var replica: GameState = _welcomed(played.state, _client_library())
	var drawn: int = 0
	for index: int in played.state.history.size():
		var sent: MarketNews = (played.state.history[index] as EarningsYearResult).market_news
		var held: MarketNews = (replica.history[index] as EarningsYearResult).market_news
		if sent == null:
			assert_null(held, "year %d" % (index + 1))
			continue
		drawn += 1
		assert_not_null(held, "year %d" % (index + 1))
		if held != null:
			assert_eq(held.id, sent.id, "year %d" % (index + 1))
	assert_gt(drawn, 0, "the shipped content drew some market news")


## A StalkleHeads replica is allowed to take over as host - the base game's
## rule (D105), held in this mode. That the new host's draws are the ones the
## old host would have made is test_a_promoted_host_makes_the_years_the_old_host_would_have.
func test_a_stalkleheads_match_can_change_hosts() -> void:
	var played: WireMatch = WireMatch.start(11)
	played.play(3)
	var replica: GameState = _welcomed(played.state, _client_library())

	assert_eq(MatchSetup.why_not_take_over(replica), "")


func _take_over(replica: GameState, rng_state: int) -> MatchAuthority:
	var opened: Dictionary = HostSession.take_over(
		StubTransport.new(), replica, MatchSetup.load_library(GameMode.Value.STALKLEHEADS),
		&"p1", rng_state,
	)
	assert_eq(String(opened["error"]), "", "take-over should succeed")
	var session: HostSession = opened["session"]
	autofree(session)
	return session._authority


# ------------------------------------------------------------ over ENet

## The same property through the real sessions on a loopback socket: the
## welcome, the trade snapshots and the year packets, in the order
## `ClientSession` applies them. This is what catches a client that applied the
## snapshot before replaying the year, which the in-process tests cannot.
func test_over_enet_the_client_holds_the_hosts_match() -> void:
	var harness: NetHarness = NetHarness.new()
	add_child_autofree(harness)
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.rng_seed = 4242
	settings.max_years = 10
	settings.loans_enabled = true
	var error: String = harness.start(settings, MatchSetup.load_library(settings.mode))
	assert_eq(error, "", "the harness should start")
	if not error.is_empty():
		return
	assert_true(await harness.await_join(self), "the client should join")
	await harness.begin_match(self)

	for year: int in 4:
		var row: StalkState = harness.host.state().stalks[year * 2]
		harness.client.request_buy(&"p1", row.id, 3 + year)
		await harness.settle(self)
		harness.client.set_ready(&"p1", true)
		await harness.settle(self)
		harness.host.set_ready(&"p0", true)
		await harness.settle(self)

	var host: GameState = harness.host.state()
	var client: GameState = harness.client.state()
	assert_eq(host.year, 4, "four years should have passed")
	_assert_same(WireMatch.state_lines(host, false), WireMatch.state_lines(client, false), "state")
	assert_eq(client.history.size(), host.history.size())
	for index: int in mini(host.history.size(), client.history.size()):
		_assert_same(
			WireMatch.result_lines(host.history[index]),
			WireMatch.result_lines(client.history[index]),
			"year %d" % (index + 1),
		)


## Margin through the real sessions: a client borrows, buys over cash with and
## without the switch, and repays. Before each request the client's pre-check
## must give the host's verdict, and after it the two copies must agree.
func test_over_enet_margin_requests_reach_the_host() -> void:
	var harness: NetHarness = NetHarness.new()
	add_child_autofree(harness)
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.rng_seed = 4242
	settings.max_years = 10
	settings.margin_enabled = true
	var error: String = harness.start(settings, MatchSetup.load_library(settings.mode))
	assert_eq(error, "", "the harness should start")
	if not error.is_empty():
		return
	assert_true(await harness.await_join(self), "the client should join")
	await harness.begin_match(self)
	# Trading opens in year 1.
	harness.client.set_ready(&"p1", true)
	await harness.settle(self)
	harness.host.set_ready(&"p0", true)
	await harness.settle(self)

	var host: GameState = harness.host.state()
	assert_eq(host.year, 1)
	assert_true(harness.client.state().settings.margin_enabled, "the client knows the match has margin")
	var me: PlayerState = host.player_by_id(&"p1")
	var row: StalkState = host.stalks[0]
	var over_cash: int = me.cash / row.price + 2

	# Over cash with the switch off: refused on both, nothing changes.
	assert_eq(
		harness.client.why_not_buy(&"p1", row.id, over_cash, false),
		harness.host.why_not_buy(&"p1", row.id, over_cash, false),
	)
	assert_ne(harness.client.why_not_buy(&"p1", row.id, over_cash, false), "")
	harness.client.request_buy(&"p1", row.id, over_cash, false)
	await harness.settle(self)
	assert_eq(me.margin_owed, 0, "the switch off never borrows")
	assert_eq(me.shares_of(row.id), 0)

	# The same BUY with the switch on borrows the shortfall.
	assert_eq(harness.client.why_not_buy(&"p1", row.id, over_cash, true), "")
	assert_eq(harness.host.why_not_buy(&"p1", row.id, over_cash, true), "")
	harness.client.request_buy(&"p1", row.id, over_cash, true)
	await harness.settle(self)
	assert_eq(me.shares_of(row.id), over_cash)
	assert_gt(me.margin_owed, 0, "the switch on borrowed the rest")

	# Borrowing cash, then repaying some of it.
	assert_eq(harness.client.why_not_margin_borrow(&"p1", 300), harness.host.why_not_margin_borrow(&"p1", 300))
	var owed: int = me.margin_owed
	harness.client.request_margin_borrow(&"p1", 300)
	await harness.settle(self)
	assert_eq(me.margin_owed, owed + 300)
	assert_eq(harness.client.why_not_margin_repay(&"p1", 200), harness.host.why_not_margin_repay(&"p1", 200))
	harness.client.request_margin_repay(&"p1", 200)
	await harness.settle(self)
	assert_eq(me.margin_owed, owed + 100)

	# A borrow beyond the limit: the same refusal on both.
	var too_much: int = MarginRules.owed_limit(me, host) + 1
	assert_ne(harness.host.why_not_margin_borrow(&"p1", too_much), "")
	assert_eq(
		harness.client.why_not_margin_borrow(&"p1", too_much),
		harness.host.why_not_margin_borrow(&"p1", too_much),
	)

	_assert_same(
		WireMatch.state_lines(host, false), WireMatch.state_lines(harness.client.state(), false),
		"state after the margin requests",
	)


# ----------------------------------------------------------------- refusals

func test_a_snapshot_from_different_content_is_refused() -> void:
	var played: WireMatch = WireMatch.start(11)
	var data: Dictionary = StateSync.encode_state(played.state, 0)
	data["market"]["content"] = int(data["market"]["content"]) + 1

	var problem: String = StateSync.apply_state(GameState.new(GameSettings.new()), data, _client_library())

	assert_eq(problem, MarketSync.MISMATCH)


func test_a_short_company_block_is_refused() -> void:
	var played: WireMatch = WireMatch.start(11)
	var data: Dictionary = StateSync.encode_state(played.state, 0)
	var companies: PackedInt32Array = data["market"]["companies"]
	companies.resize(companies.size() - 1)
	data["market"]["companies"] = companies

	var problem: String = StateSync.apply_state(GameState.new(GameSettings.new()), data, _client_library())

	assert_eq(problem, MarketSync.MALFORMED)


## 32-bit reals would arrive as different numbers; refused rather than used.
func test_reals_narrower_than_64_bits_are_refused() -> void:
	var played: WireMatch = WireMatch.start(11)
	var data: Dictionary = StateSync.encode_state(played.state, 0)
	var narrow: PackedFloat32Array = []
	for value: float in data["market"]["reals"] as PackedFloat64Array:
		narrow.append(value)
	data["market"]["reals"] = narrow

	var problem: String = StateSync.apply_state(GameState.new(GameSettings.new()), data, _client_library())

	assert_eq(problem, MarketSync.MALFORMED)


## A trader's holding pointing past the end of the board is refused, not read.
func test_a_desk_entry_outside_the_board_is_refused() -> void:
	var played: WireMatch = WireMatch.start(11)
	played.play(2)
	var data: Dictionary = StateSync.encode_state(played.state, 0)
	var desk: PackedInt32Array = data["market"]["desk"]
	# The first trader: cash, then its holdings count, then a (row, shares).
	desk[1] = 1
	desk.insert(2, 999)
	desk.insert(3, 5)
	data["market"]["desk"] = desk

	var problem: String = StateSync.apply_state(GameState.new(GameSettings.new()), data, _client_library())

	assert_eq(problem, MarketSync.MALFORMED)


func test_a_truncated_year_record_is_refused() -> void:
	var played: WireMatch = WireMatch.start(11)
	var replica: GameState = _welcomed(played.state, _client_library())
	var result: EarningsYearResult = WireMatch.play_year(played.authority)
	var data: Dictionary = StateSync.encode_year_result(result, played.state)
	var inputs: PackedInt32Array = data["inputs"]
	inputs.resize(inputs.size() - 2)
	data["inputs"] = inputs

	assert_null(StateSync.decode_live_year(replica, data, _client_library()))


func test_a_history_with_a_broken_year_is_refused_whole() -> void:
	var played: WireMatch = WireMatch.start(11)
	played.play(4)
	var history: Array = StateSync.encode_history(played.state)
	var inputs: PackedInt32Array = history[2]["inputs"]
	inputs.resize(3)
	history[2]["inputs"] = inputs
	var replica: GameState = GameState.new(GameSettings.new())
	StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), _client_library())

	var problem: String = StateSync.apply_history(replica, history, _client_library())

	assert_ne(problem, "")
	assert_eq(replica.history.size(), 0, "no half a record")


# ---------------------------------------------------------- the payload

## The welcome a rejoining player gets after a full 99-year, ten-player match
## must stay far inside one Steam message (512 KB as documented; design §9.2).
## tools/wire_report.gd is where the real figures come from (D178); this is the
## tripwire that notices if a change makes them grow a lot.
func test_a_99_year_welcome_stays_far_inside_one_steam_message() -> void:
	var played: WireMatch = WireMatch.start(4242, 10)
	played.play(99)

	var snapshot: int = var_to_bytes(StateSync.encode_state(played.state, 0)).size()
	var history: int = var_to_bytes(StateSync.encode_history(played.state)).size()

	assert_lt(snapshot, 16 * 1024, "the per-trade snapshot (measured 15.9 KB, D458)")
	assert_lt(snapshot + history, 256 * 1024, "the welcome (measured 231 KB, D458)")


# ------------------------------------------------------- the packing rules

func test_integers_go_32_bit_until_one_does_not_fit() -> void:
	assert_true(MarketSync.pack([1, -2, 2147483647] as Array[int]) is PackedInt32Array)
	assert_true(MarketSync.pack([1, 2147483648] as Array[int]) is PackedInt64Array)
	assert_true(MarketSync.pack([-2147483649] as Array[int]) is PackedInt64Array)


func test_either_width_reads_back_the_same() -> void:
	assert_eq(MarketSync.ints_of(PackedInt32Array([3, -4])), PackedInt64Array([3, -4]))
	assert_eq(MarketSync.ints_of(PackedInt64Array([3, -4])), PackedInt64Array([3, -4]))
	assert_eq(MarketSync.ints_of("nonsense"), PackedInt64Array())


## The packed layout is the wire format. Changing a width without changing the
## other end is a silent disagreement about what every number means.
func test_the_layout_widths_are_pinned() -> void:
	assert_eq(MarketSync.COMPANY_REALS, 6)
	assert_eq(MarketSync.COMPANY_INTS, 9, "with the squeeze's premium and years left (D213)")
	assert_eq(MarketSync.MARKET_REALS, 4)
	assert_eq(MarketSync.YEAR_COMPANY_INTS, 3)
	assert_eq(MarketSync.YEAR_TRADER_INTS, 3)


# ---------------------------------------------- the base game is untouched

## A base-game snapshot has no market and its years no inputs: the wire the
## base game always had. The golden history proves the year is unchanged; this
## proves the bytes are.
func test_the_base_games_wire_carries_nothing_new() -> void:
	var library: ContentLibrary = ContentLibrary.load_from()
	var settings: GameSettings = GameSettings.new()
	settings.rng_seed = 4242
	var authority: MatchAuthority = LocalSession.build_authority(settings, library, ["You"] as Array[String])
	authority.set_ready(&"p0", true)
	var result: YearResult = authority.advance_year()

	var snapshot: Dictionary = StateSync.encode_state(authority.state, 0)
	var year: Dictionary = StateSync.encode_year_result(result, authority.state)

	# `continued` is the one key added since, on purpose: a match played on past
	# its end has to say so to every client (D332).
	assert_eq(
		snapshot.keys(),
		["year", "is_over", "continued", "rng_state", "hosted_by", "yeehaw_requested_by", "stalks", "players", "settings"],
	)
	# Margin (margin-trading-study.md M3) adds nothing where there is none.
	var player_keys: Array = (snapshot["players"] as Array)[0].keys()
	assert_false("margin_owed" in player_keys or "margin_call" in player_keys, "no margin account")
	assert_false((snapshot["settings"] as Dictionary).has("margin_enabled"), "no margin setting")
	assert_eq(
		year.keys(),
		["year", "mood", "event_id", "stalk_changes", "dividends", "loan_changes", "net_worths", "rankings", "winners", "is_final_year"],
	)


## A replica that held a StalkleHeads market and is sent a base-game snapshot
## (a rematch in the other mode) must not keep it.
func test_a_base_snapshot_clears_a_stale_market() -> void:
	var played: WireMatch = WireMatch.start(11)
	var replica: GameState = _welcomed(played.state, _client_library())
	var library: ContentLibrary = ContentLibrary.load_from()
	var base: MatchAuthority = LocalSession.build_authority(StalksFixture.seeded(GameSettings.new()), library, ["You"] as Array[String])

	StateSync.apply_state(replica, StateSync.encode_state(base.state, 0), library)

	assert_null(replica.market)


# ------------------------------------------------------- a failed company

## A failed company has no valuation, on the host as on a replica (D176).
##
## Which seed bankrupts a company depends on the shipped news, whose market
## news moves prices, so the test searches from 90210 rather than trusting
## one seed: a fixed seed stopped bankrupting anything when news was added.
func test_a_failed_company_has_no_valuation() -> void:
	var played: WireMatch = null
	var failed: CompanyState = null
	for candidate_seed: int in range(90210, 90210 + FAILURE_SEEDS_TRIED):
		played = WireMatch.start(candidate_seed)
		for _year: int in YEARS:
			WireMatch.play_year(played.authority)
			for company: CompanyState in played.state.market.companies:
				if played.state.stalk_by_id(company.id).is_bankrupt:
					failed = company
			if failed != null:
				break
		if failed != null:
			break
	assert_not_null(failed, "one of %d seeds should bankrupt a company" % FAILURE_SEEDS_TRIED)
	if failed == null:
		return
	assert_eq(failed.price, 0)
	assert_eq(failed.multiple, 0.0)
	assert_eq(failed.fair_value, 0.0)
	assert_false(failed.valuation_clamped)

	# The replica half the docstring names (docs/test-audit.md FW10).
	var replica: GameState = GameState.new(GameSettings.new())
	assert_eq(StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), _client_library()), "")
	var copy: CompanyState = null
	for company: CompanyState in replica.market.companies:
		if company.id == failed.id:
			copy = company
	assert_not_null(copy, "the replica has the failed company")
	if copy == null:
		return
	assert_eq(copy.price, 0)
	assert_eq(copy.multiple, 0.0)
	assert_eq(copy.fair_value, 0.0)
	assert_false(copy.valuation_clamped)
