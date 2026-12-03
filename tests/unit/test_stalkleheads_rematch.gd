extends GutTest
## A StalkleHeads rematch starts from nothing the last match left behind: a
## fresh market, a fresh NPC desk, year one's draws made afresh on the new seed,
## and every margin account cleared.
##
## `test_rematch.gd` covers the rematch itself (D124) on the base game. In
## StalkleHeads a match carries much more than prices: a market of companies
## and industries, a desk of NPC traders with cash, holdings and shorts, next
## year's draws kept a year early (D205) and margin accounts (D265). The reset
## that throws all of that away is `HostSession.offer_rematch`, which rebuilds
## the match with `LocalSession.build_authority` on a copy of the settings with
## the seed cleared. So that is the level these tests drive: a real host and
## client over a loopback socket (`NetHarness`), a match played to its end with
## both players borrowing on margin, then a rematch offered and joined.
##
## "Fresh" is checked two ways: against the finished match (the new pieces are
## not the old ones, and the old ones had moved), and against a match built
## from scratch on the rematch's own seed (the new pieces equal those).
## docs/test-audit.md, StalkleHeads economy gap 4.


## Long enough for a desk to trade and margin to be carried into a year end,
## short enough to play over a socket in a few frames.
const MAX_YEARS: int = 2
## How long a step over the socket may take before the test gives up on it.
const WAIT_SECONDS: float = 5.0

var _library: ContentLibrary
var _harness: NetHarness
## The finished match, as the host held it just before the rematch.
var _old_state: GameState
## The draws the finished match played its first year on.
var _old_year_one: KeptDraws


func before_all() -> void:
	_library = MatchSetup.load_library(GameMode.Value.STALKLEHEADS)


func after_each() -> void:
	if _harness != null:
		_harness.queue_free()
		_harness = null
	_old_state = null
	_old_year_one = null


# ------------------------------------------------------------------- helpers

func _settings() -> GameSettings:
	var settings: GameSettings = StalksFixture.make_settings(MAX_YEARS)
	settings.mode = GameMode.Value.STALKLEHEADS
	# The lobby's Loans switch: a margin account in this mode (D265).
	settings.loans_enabled = true
	return settings


## Plays a two-player StalkleHeads match to its end, both players buying on
## margin in year 1, then offers a rematch and seats the client in it.
## False, with a failed assertion, if any step did not happen.
func _played_then_rematched() -> bool:
	assert_true(_library.is_valid(), "the StalkleHeads content must load")
	_harness = NetHarness.new()
	add_child(_harness)
	var problem: String = _harness.start(_settings(), _library)
	assert_eq(problem, "", "the harness should start")
	if not problem.is_empty():
		return false
	if not await _harness.await_join(self):
		assert_true(false, "the client should have joined")
		return false
	await _harness.begin_match(self)

	if not await _advance_a_year():
		return false
	if not await _both_buy_on_margin():
		return false
	var advances: int = 0
	while not _harness.host.state().is_over and advances < StalksFixture.LOOP_CAP:
		if not await _advance_a_year():
			return false
		advances += 1
	assert_true(_harness.host.state().is_over, "the match should have ended")

	_old_state = _harness.host.state()
	_old_year_one = KeptDraws.of_year(_old_state.history[0] as EarningsYearResult)

	_harness.host.offer_rematch()
	await wait_until(_client_is_told_of_the_rematch, WAIT_SECONDS)
	_harness.client.join_rematch()
	await wait_until(_client_is_seated_in_the_rematch, WAIT_SECONDS)
	assert_true(_client_is_seated_in_the_rematch(), "the client should be seated in the rematch")
	return _client_is_seated_in_the_rematch()


## Both players ready; waits until both ends have the next year.
func _advance_a_year() -> bool:
	var target: int = _harness.host.state().year + 1
	_harness.client.set_ready(&"p1", true)
	_harness.host.set_ready(&"p0", true)
	await wait_until(_both_ends_reached.bind(target), WAIT_SECONDS)
	assert_true(_both_ends_reached(target), "year %d should have been reached on both ends" % target)
	return _both_ends_reached(target)


## Each player buys more meowly than their cash covers, borrowing the rest.
func _both_buy_on_margin() -> bool:
	var state: GameState = _harness.host.state()
	var meowly: StalkState = state.stalk_by_id(&"meowly")
	for player_id: StringName in [&"p0", &"p1"]:
		var player: PlayerState = state.player_by_id(player_id)
		var shares: int = MarginRules.max_affordable_on_margin(player, meowly, state)
		if player_id == &"p0":
			_harness.host.request_buy(player_id, &"meowly", shares, true)
		else:
			_harness.client.request_buy(player_id, &"meowly", shares, true)
	await wait_until(_both_borrowed, WAIT_SECONDS)
	assert_true(_both_borrowed(), "both players should have borrowed on margin")
	return _both_borrowed()


func _both_ends_reached(year: int) -> bool:
	var client_state: GameState = _harness.client.state()
	return _harness.host.state().year >= year and client_state != null and client_state.year >= year


func _both_borrowed() -> bool:
	var state: GameState = _harness.host.state()
	return state.player_by_id(&"p0").margin_owed > 0 and state.player_by_id(&"p1").margin_owed > 0


func _client_is_told_of_the_rematch() -> bool:
	return _harness.client.rematch_is_offered()


func _client_is_seated_in_the_rematch() -> bool:
	var host_state: GameState = _harness.host.state()
	var client_state: GameState = _harness.client.state()
	return (
		host_state.player_by_id(&"p1") != null
		and client_state != null
		and client_state.year == 0
		and client_state.player_by_id(&"p1") != null
	)


## A match built from nothing on the rematch's own seed: what the rematch
## should equal.
func _fresh_on_the_rematch_seed() -> GameState:
	var settings: GameSettings = _settings()
	settings.rng_seed = _harness.host.state().settings.rng_seed
	return LocalSession.build_authority(settings, _library, ["Host"] as Array[String]).state


# ------------------------------------------------------------------ the market

func test_a_stalkleheads_rematch_is_a_fresh_market() -> void:
	if not await _played_then_rematched():
		return
	var state: GameState = _harness.host.state()
	var fresh: GameState = _fresh_on_the_rematch_seed()

	assert_ne(state, _old_state, "a new match, not the old one reopened")
	assert_ne(state.market, _old_state.market, "and a new market")
	assert_eq(state.year, 0, "the rematch starts at year 0")
	assert_true(state.history.is_empty(), "with no years behind it")
	assert_false(state.is_over, "not over")
	assert_false(state.continued, "and not being played on (D308)")
	assert_true(state.market.net_shares_traded.is_empty(), "no flow carried into year 1")
	assert_true(state.market.whisper_rounds.is_empty(), "no whispers heard yet")

	var moved: int = 0
	for company: CompanyState in state.market.companies:
		var old: CompanyState = _old_state.market.company_by_id(company.id)
		var expected: CompanyState = fresh.market.company_by_id(company.id)
		if old.price != expected.price or old.regime != expected.regime:
			moved += 1
		assert_eq(company.price, expected.price, "%s opens at its starting price" % company.id)
		assert_eq(state.stalk_by_id(company.id).price, expected.price, "%s's board row too" % company.id)
		assert_eq(company.regime, expected.regime, "%s starts in its first regime" % company.id)
		assert_eq(company.shares_outstanding, expected.shares_outstanding, "%s has no splits behind it" % company.id)
	assert_gt(moved, 0, "the finished match had moved its companies, so this checks something")
	assert_eq(int(state.market.index_level), int(fresh.market.index_level), "the index starts at its opening level")
	assert_eq(state.market.sentiment, fresh.market.sentiment, "no sentiment carried over")


# -------------------------------------------------------------------- the desk

func test_a_stalkleheads_rematch_has_a_fresh_desk() -> void:
	if not await _played_then_rematched():
		return
	var desk: NpcDesk = _harness.host.state().market.desk

	assert_ne(desk, _old_state.market.desk, "a new desk, not the old one")
	var old_traded: int = 0
	for trader: NpcTraderState in _old_state.market.desk.traders:
		if trader.cash != trader.definition.starting_cash or not trader.held_ids().is_empty():
			old_traded += 1
	assert_gt(old_traded, 0, "the finished match's desk had traded, so this checks something")

	assert_eq(desk.traders.size(), _library.traders.size(), "every trader is at the desk")
	for trader: NpcTraderState in desk.traders:
		assert_eq(trader.cash, trader.definition.starting_cash, "%s starts with its own cash" % trader.id)
		assert_true(trader.held_ids().is_empty(), "%s holds nothing" % trader.id)
		assert_true(trader.shorted_ids().is_empty(), "%s is short of nothing" % trader.id)


# ------------------------------------------------------------------- the draws

## Year 1's industry and earnings draws are made before year 0 is shown and
## kept on the market (D205). A rematch must hold them, and they must be the
## new seed's, not the old match's year 1 dealt again.
func test_a_stalkleheads_rematch_draws_year_one_afresh() -> void:
	if not await _played_then_rematched():
		return
	var draws: KeptDraws = _harness.host.state().market.next_draws
	var fresh: KeptDraws = _fresh_on_the_rematch_seed().market.next_draws

	assert_not_null(draws, "the rematch holds year 1's draws before year 0 is shown")
	if draws == null:
		return
	assert_eq_deep(draws.industry_rolls, fresh.industry_rolls)
	assert_eq_deep(draws.regimes, fresh.regimes)
	assert_eq_deep(draws.growth_rolls, fresh.growth_rolls)
	assert_ne(
		str(draws.industry_rolls) + str(draws.growth_rolls),
		str(_old_year_one.industry_rolls) + str(_old_year_one.growth_rolls),
		"a rematch is a new market, not the old match's first year dealt again",
	)


# ------------------------------------------------------------------- margin

func test_a_stalkleheads_rematch_clears_every_margin_account() -> void:
	if not await _played_then_rematched():
		return
	var state: GameState = _harness.host.state()

	var old_owed: int = 0
	for player: PlayerState in _old_state.players:
		old_owed += player.margin_owed
	assert_gt(old_owed, 0, "the finished match ended with margin owed, so this checks something")

	assert_true(state.settings.margin_enabled, "the rematch still has margin accounts")
	assert_false(state.settings.loans_enabled, "and still no loans (D265)")
	for player_id: StringName in [&"p0", &"p1"]:
		var player: PlayerState = state.player_by_id(player_id)
		assert_eq(player.margin_owed, 0, "%s owes nothing" % player_id)
		assert_false(player.margin_call, "%s is in no call" % player_id)
		assert_eq(player.cash, state.settings.starting_cash, "%s starts from the starting cash" % player_id)
		assert_true(player.held_stalk_ids().is_empty(), "%s holds nothing" % player_id)

	var replica: PlayerState = _harness.client.state().player_by_id(&"p1")
	assert_eq(replica.margin_owed, 0, "the client's own copy says it owes nothing too")
	assert_false(replica.margin_call, "and is in no call")
