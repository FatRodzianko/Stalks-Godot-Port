extends GutTest
## A small fixed-seed version of the StalkleHeads balance tool, so a change that
## breaks balance badly fails somewhere a person sees it without remembering to
## run anything. See docs/stalkleheads-design.md §12.1 and docs/testing.md.
##
## **The bands are deliberately loose.** Thirty matches is far too few to measure
## P2-P4; `tools/balance_report.gd` does that over hundreds. These only catch a
## market that has gone badly wrong: no splits, everyone bankrupt, a bull rate
## of 95%, one strategy winning nearly every match. P4 itself (under 30% at ten
## years) is the tool's to report, not this file's to assert.
##
## Runs the same code as the tool, which since S3 is the game's own
## `EarningsYearResolver` (through tools/balance/lever_year.gd).


const BalanceMatch := preload("res://tools/balance/balance_match.gd")
const Levers := preload("res://tools/balance/levers.gd")
const LeverDesk := preload("res://tools/balance/lever_desk.gd")
const LeverImpact := preload("res://tools/balance/lever_impact.gd")
const LeverYear := preload("res://tools/balance/lever_year.gd")

const SEEDS: int = 30
const YEARS: int = 10

var _library: ContentLibrary
var _runs: Array[BalanceMatch.Result] = []


func before_all() -> void:
	_library = ContentLibrary.load_from()
	_library.load_fundamentals()
	_runs = []
	for match_seed: int in SEEDS:
		_runs.append(BalanceMatch.play(_library, match_seed, YEARS, BalanceMatch.ALL_STRATEGIES))


func test_the_content_the_tool_plays_on_is_valid() -> void:
	assert_true(_library.is_valid(), "%s" % [_library.errors])


func test_the_same_seed_plays_the_same_match() -> void:
	var again: BalanceMatch.Result = BalanceMatch.play(_library, 7, YEARS, BalanceMatch.ALL_STRATEGIES)
	assert_eq(again.net_worth, _runs[7].net_worth)
	assert_eq(again.final_prices, _runs[7].final_prices)


func test_choosing_strategies_does_not_change_the_market() -> void:
	# RANDOM draws from its own stream (decisions.md D145), so running a subset
	# leaves the market, and so HOLD's result, exactly as it was - as long as
	# the players' own trades do not feed the flow term.
	var fewer: Array[StringName] = [&"HOLD", &"BOND"]
	var every: BalanceMatch.Result = BalanceMatch.play(
		_library, 3, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_DESK
	)
	var subset: BalanceMatch.Result = BalanceMatch.play(_library, 3, YEARS, fewer, BalanceMatch.FLOW_DESK)
	assert_eq(subset.final_prices, every.final_prices)
	assert_eq(subset.net_worth[&"HOLD"], every.net_worth[&"HOLD"])


func test_the_players_trades_feed_flow_by_default() -> void:
	var desk_only: BalanceMatch.Result = BalanceMatch.play(
		_library, 3, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_DESK
	)
	assert_ne(desk_only.final_prices, _runs[3].final_prices)


func test_without_flow_or_squeeze_the_desk_moves_no_price() -> void:
	# FLOW_NONE: the desk trades and FOLLOW reads it, but its trading reaches no
	# price. With the squeeze off too, nothing the desk does reaches the market,
	# so who is playing makes no difference to it.
	var levers: Levers = Levers.new()
	levers.squeeze = false
	var every: BalanceMatch.Result = BalanceMatch.play(
		_library, 5, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_NONE, levers
	)
	var alone: BalanceMatch.Result = BalanceMatch.play(
		_library, 5, YEARS, [&"HOLD"] as Array[StringName], BalanceMatch.FLOW_NONE, levers
	)
	assert_eq(every.final_prices, alone.final_prices)
	assert_eq(every.squeezes, 0)


func test_follow_plays_and_the_desk_has_a_best_trader() -> void:
	for run: BalanceMatch.Result in _runs:
		assert_true(run.net_worth.has(&"FOLLOW"))
		assert_ne(run.best_npc_strategy, "")


func test_the_bond_player_earns_the_coupon_and_nothing_else() -> void:
	# 10,000 at 100 a share, the coupon reinvested each year. The price never
	# moves, and the coupon is 1 to 5 a share with the market tide (D389), so
	# ten years end between 1% and 5% a year compounded, and not on one
	# figure in every match.
	var seen: Dictionary[int, bool] = {}
	for run: BalanceMatch.Result in _runs:
		assert_between(run.net_worth[&"BOND"], 11046, 16289)
		seen[run.net_worth[&"BOND"]] = true
	assert_gt(seen.size(), 1, "the rate moves with the match")


func test_the_market_still_moves_like_a_market() -> void:
	var splits: float = 0.0
	var bankruptcies: float = 0.0
	var bull_years: float = 0.0
	for run: BalanceMatch.Result in _runs:
		splits += run.splits
		bankruptcies += run.bankruptcies
		bull_years += run.bull_years
	var count: float = float(SEEDS)
	assert_between(splits / count, 0.5, 5.0, "splits per match")
	assert_between(bankruptcies / count, 0.0, 2.0, "bankruptcies per match")
	assert_between(bull_years / (count * YEARS), 0.40, 0.72, "bull-year rate")


func test_no_strategy_wins_nearly_every_match() -> void:
	var wins: Dictionary[StringName, int] = {}
	for run: BalanceMatch.Result in _runs:
		var best: int = run.net_worth.values().max()
		for strategy: StringName in run.net_worth:
			if run.net_worth[strategy] == best:
				wins[strategy] = wins.get(strategy, 0) + 1
	for strategy: StringName in wins:
		assert_lt(float(wins[strategy]) / float(SEEDS), 0.75, "%s win share" % strategy)


func test_the_player_who_reads_nothing_is_not_ruined() -> void:
	# P3, loosely: RANDOM's median keeps at least half the starting cash.
	assert_gt(_median(&"RANDOM"), GameSettings.new().starting_cash / 2)


func test_reading_beats_not_reading() -> void:
	# P2, loosely: the best reader's median is above the no-reader's.
	var readers: Array[StringName] = [&"LOWPE", &"HIGHPE", &"TREND", &"MOMENTUM", &"CONTRARIAN", &"INCOME"]
	var best: int = 0
	for strategy: StringName in readers:
		best = maxi(best, _median(strategy))
	assert_gt(best, _median(&"RANDOM"))


func _median(strategy: StringName) -> int:
	var values: Array[int] = []
	for run: BalanceMatch.Result in _runs:
		values.append(run.net_worth[strategy])
	values.sort()
	return values[values.size() / 2]


func test_a_lever_set_to_its_published_value_changes_nothing() -> void:
	# The sweep's override path (levers.gd) re-implements the regime roll and
	# reaches the premium through reprice's performance argument. Set to the
	# published values it must reproduce the real path exactly (D150).
	var levers: Levers = Levers.new()
	levers.growth_stay = int(RegimeRules.TRANSITION[EarningsRegime.Value.GROWTH][0])
	levers.ageing = RegimeRules.AGEING_POINTS
	levers.premium = Levers.scaled_premium(1.0)
	levers.retention_slope = 1.0
	levers.flow_limit = PriceIdentity.FLOW_LIMIT_FRACTION
	levers.flow_limit_at_99 = PriceIdentity.FLOW_LIMIT_FRACTION
	levers.flag_at = ShortInterestRules.FLAG_AT_PERCENT
	for match_seed: int in [0, 7, 19]:
		var forced: BalanceMatch.Result = BalanceMatch.play(
			_library, match_seed, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
		)
		assert_eq(forced.net_worth, _runs[match_seed].net_worth, "seed %d" % match_seed)
		assert_eq(forced.final_prices, _runs[match_seed].final_prices, "seed %d" % match_seed)


func test_a_lever_that_moves_does_move_the_market() -> void:
	var levers: Levers = Levers.new()
	levers.growth_stay = 26
	var moved: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
	)
	assert_ne(moved.final_prices, _runs[0].final_prices)


func test_the_s9_levers_each_move_the_market() -> void:
	# D232: the income slope, the flow clamp and the flag threshold.
	var slope: Levers = Levers.new()
	slope.retention_slope = 0.5
	var clamp: Levers = Levers.new()
	clamp.flow_limit = 0.0
	var flag: Levers = Levers.new()
	flag.flag_at = 3.0
	# A lever moves the market if it changes at least one of the fixed seeds:
	# whether a company crosses the flag threshold in a given seed depends on
	# the shipped news, so no one seed is guaranteed to show it.
	for levers: Levers in [slope, clamp, flag]:
		var moved_any: bool = false
		for match_seed: int in SEEDS:
			var moved: BalanceMatch.Result = BalanceMatch.play(
				_library, match_seed, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
			)
			if moved.final_prices != _runs[match_seed].final_prices:
				moved_any = true
				break
		assert_true(moved_any, levers.describe())


func test_a_retention_slope_rescales_positive_growth_rolls_only() -> void:
	var levers: Levers = Levers.new()
	levers.retention_slope = 0.5
	# Policy 80: published retention 0.55, half the slope 0.775.
	assert_eq(levers.retained_roll(20, 80), roundi(20.0 * 0.775 / 0.55))
	# Policy 0: published 1.35, half the slope 1.175.
	assert_eq(levers.retained_roll(20, 0), roundi(20.0 * 1.175 / 1.35))
	assert_eq(levers.retained_roll(20, 35), 20, "the neutral policy is unchanged")
	assert_eq(levers.retained_roll(-10, 80), -10, "negative growth is never retained")
	assert_eq(Levers.new().retained_roll(20, 80), 20, "unset changes nothing")


func test_the_long_match_flow_clamp_scales_from_ten_years() -> void:
	var levers: Levers = Levers.new()
	levers.flow_limit_at_99 = 0.0
	assert_eq(levers.flow_limit_for(10), PriceIdentity.FLOW_LIMIT_FRACTION)
	assert_almost_eq(levers.flow_limit_for(99), 0.0, 0.000001)
	assert_almost_eq(levers.flow_limit_for(54), 0.05 * 45.0 / 89.0, 0.000001)


func test_whisper_plays_only_when_named_and_holds_the_bond_before_any_whisper() -> void:
	# D234: WHISPER is not one of the default ten, so the baseline keeps its players.
	assert_false(BalanceMatch.ALL_STRATEGIES.has(&"WHISPER"))
	assert_true(BalanceMatch.KNOWN_STRATEGIES.has(&"WHISPER"))
	var one_year: BalanceMatch.Result = BalanceMatch.play(_library, 3, 1, [&"WHISPER"], BalanceMatch.FLOW_NONE)
	# Year 1 has no whispers (D207), so it holds the bond and earns its coupon.
	var bond_only: BalanceMatch.Result = BalanceMatch.play(_library, 3, 1, [&"BOND"], BalanceMatch.FLOW_NONE)
	assert_eq(one_year.net_worth[&"WHISPER"], bond_only.net_worth[&"BOND"])
	var played: BalanceMatch.Result = BalanceMatch.play(_library, 3, YEARS, [&"WHISPER", &"RANDOM"])
	assert_true(played.net_worth.has(&"WHISPER"))
	assert_gt(played.net_worth[&"WHISPER"], 0)


func test_the_whisper_levers_at_their_published_values_change_nothing() -> void:
	# D236, D248: the tool's own rounds, through the game's select_whispers and
	# select_personal_whispers with the published counts, odds and squeeze
	# whisper, are the game's rounds, the personal ones included.
	var levers: Levers = Levers.new()
	levers.whisper_count = NewsSelector.SHARED_WHISPERS_PER_YEAR
	levers.personal_whisper_count = NewsSelector.PERSONAL_WHISPERS_PER_YEAR
	levers.whisper_odds = [65, 40, 30, 20, 10]
	assert_eq(levers.whisper_odds_table(), WhisperRules.ODDS)
	var players: Array[StringName] = [&"WHISPER", &"WHISPER2", &"TREND", &"BOND"]
	for match_seed: int in [2, 11]:
		var real: BalanceMatch.Result = BalanceMatch.play(_library, match_seed, YEARS, players)
		var forced: BalanceMatch.Result = BalanceMatch.play(
			_library, match_seed, YEARS, players, BalanceMatch.FLOW_ALL, levers
		)
		assert_eq(forced.net_worth, real.net_worth, "seed %d" % match_seed)


func test_the_squeeze_chance_curve_follows_its_two_points() -> void:
	# D271. 25 at 10% or less, 50 at 75% or more, a straight line between.
	var levers: Levers = Levers.new()
	levers.squeeze_chance_curve = [Vector2(10, 25), Vector2(75, 50)]
	assert_eq(levers.squeeze_chance_for(5.0), 25)
	assert_eq(levers.squeeze_chance_for(10.0), 25)
	assert_eq(levers.squeeze_chance_for(42.5), 37)
	assert_eq(levers.squeeze_chance_for(75.0), 50)
	assert_eq(levers.squeeze_chance_for(90.0), 50)
	# The year still needs a flag: with nothing flagged the chance is 0.
	var year: EarningsYearResolver = LeverYear.new(levers)
	assert_eq(year.squeeze_chance_percent(false, 80.0), 0)
	assert_eq(year.squeeze_chance_percent(true, 80.0), 50)
	# The published rule as a curve (D272) reproduces the real matches.
	var flat: Levers = Levers.new()
	flat.squeeze_chance_curve = [
		Vector2(ShortInterestRules.FLAG_AT_PERCENT, ShortInterestRules.SQUEEZE_CHANCE_PERCENT),
		Vector2(ShortInterestRules.SQUEEZE_CHANCE_MAX_AT_PERCENT, ShortInterestRules.SQUEEZE_CHANCE_MAX_PERCENT),
	]
	for match_seed: int in [0, 7, 19]:
		var forced: BalanceMatch.Result = BalanceMatch.play(
			_library, match_seed, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, flat
		)
		assert_eq(forced.final_prices, _runs[match_seed].final_prices, "seed %d" % match_seed)


func test_weighted_sources_are_picked_by_weight_with_one_draw() -> void:
	# D237. Only Rock Solid weighted: always Rock Solid.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	for _i: int in 50:
		assert_eq(WhisperRules.roll_source(rng, [1, 0, 0, 0, 0]), WhisperRules.Source.ROCK_SOLID)
	# Weighted 1:3 between the first two, roughly that often.
	var counts: Dictionary[WhisperRules.Source, int] = {}
	for _i: int in 4000:
		var source: WhisperRules.Source = WhisperRules.roll_source(rng, [1, 3, 0, 0, 0])
		counts[source] = counts.get(source, 0) + 1
	assert_eq(counts.size(), 2)
	assert_almost_eq(float(counts[WhisperRules.Source.ROCK_SOLID]) / 4000.0, 0.25, 0.03)
	# One draw either way, so the rest of a round's stream is not shifted.
	var a: RandomNumberGenerator = RandomNumberGenerator.new()
	var b: RandomNumberGenerator = RandomNumberGenerator.new()
	a.seed = 3
	b.seed = 3
	WhisperRules.roll_source(a)
	WhisperRules.roll_source(b, [5, 15, 25, 30, 25])
	assert_eq(a.randi(), b.randi())


func test_a_whisper_lever_that_moves_changes_what_whisper_holds() -> void:
	var players: Array[StringName] = [&"WHISPER", &"BOND"]
	var silent: Levers = Levers.new()
	silent.whisper_count = 0
	silent.personal_whisper_count = 0
	silent.squeeze_whispers = false
	var real: BalanceMatch.Result = BalanceMatch.play(_library, 5, YEARS, players, BalanceMatch.FLOW_NONE)
	var none: BalanceMatch.Result = BalanceMatch.play(_library, 5, YEARS, players, BalanceMatch.FLOW_NONE, silent)
	# With nothing to hear, WHISPER holds the bond every year.
	assert_eq(none.net_worth[&"WHISPER"], none.net_worth[&"BOND"])
	assert_ne(real.net_worth[&"WHISPER"], none.net_worth[&"WHISPER"])


## D248: with no personal whisper WHISPER hears less, and so plays differently;
## two WHISPER players hear different personal whispers, and so differ too.
func test_the_personal_whisper_lever_and_a_second_reader() -> void:
	var players: Array[StringName] = [&"WHISPER", &"WHISPER2", &"BOND"]
	var shared_only: Levers = Levers.new()
	shared_only.personal_whisper_count = 0
	var real: BalanceMatch.Result = BalanceMatch.play(_library, 5, YEARS, players, BalanceMatch.FLOW_NONE)
	var shared: BalanceMatch.Result = BalanceMatch.play(_library, 5, YEARS, players, BalanceMatch.FLOW_NONE, shared_only)
	assert_ne(real.net_worth[&"WHISPER"], shared.net_worth[&"WHISPER"])
	assert_ne(real.net_worth[&"WHISPER"], real.net_worth[&"WHISPER2"], "each hears their own")
	assert_eq(shared.net_worth[&"WHISPER"], shared.net_worth[&"WHISPER2"], "hearing only the shared ones, they play alike")


func test_a_rebuilt_growth_row_still_sums_to_100() -> void:
	for stay: int in [0, 26, 34, 42, 50, 58, 70, 100]:
		var row: Array[int] = Levers.growth_row(stay)
		var total: int = 0
		for weight: int in row:
			total += weight
		assert_eq(total, 100, "stay %d: %s" % [stay, row])
		assert_eq(row[0], stay)
	var published: Array = RegimeRules.TRANSITION[EarningsRegime.Value.GROWTH]
	assert_eq(Levers.growth_row(int(published[0])), published, "the published row comes back unchanged")


func test_the_short_target_lever_at_its_published_rule_changes_nothing() -> void:
	# The lever desk replaces the real one only off the published rule, and
	# its seam calls straight through for every other strategy (D168, D169).
	var levers: Levers = Levers.new()
	levers.short_target = LeverDesk.SHORT_HIGHPE
	var same: BalanceMatch.Result = BalanceMatch.play(
		_library, 4, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
	)
	assert_eq(same.net_worth, _runs[4].net_worth)
	assert_eq(same.final_prices, _runs[4].final_prices)


func test_the_slowest_short_target_bets_against_the_slowest_grower() -> void:
	var state: GameState = EarningsMarket.new_game_state(_library, GameSettings.new())
	for company: CompanyState in state.market.companies:
		company.profit_before_season = 1000.0
		company.profit = 1000.0
	state.market.company_by_id(&"monorail").profit = 600.0
	var desk: LeverDesk = LeverDesk.new()
	desk.short_target = LeverDesk.SHORT_SLOWEST
	assert_eq(desk.choose_target(NpcStrategy.Value.SHORT, state, 0), &"monorail")
	assert_eq(
		desk.choose_target(NpcStrategy.Value.VALUE, state, 0),
		NpcDesk.target_for(NpcStrategy.Value.VALUE, state, 0),
		"every other strategy is the real one",
	)
	var levers: Levers = Levers.new()
	levers.short_target = LeverDesk.SHORT_SLOWEST
	var moved: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
	)
	assert_ne(moved.final_prices, _runs[0].final_prices)


# ----------------------------------------------------- margin (study phase M0)
# The tool's own model of the accepted margin rules (docs/margin-trading-study.md
# §5 (b), decisions.md D266). The game has no margin account until phase M1.


func test_no_borrowing_plays_exactly_the_matches_it_plays_today() -> void:
	# Leverage 1 is off: the other margin numbers then reach nothing.
	var levers: Levers = Levers.new()
	levers.margin = 1.0
	levers.margin_rate = 0.5
	levers.margin_call = 0.9
	levers.margin_clear = 0.95
	assert_false(levers.changes_margin())
	for match_seed: int in [0, 7, 19]:
		var same: BalanceMatch.Result = BalanceMatch.play(
			_library, match_seed, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
		)
		assert_eq(same.net_worth, _runs[match_seed].net_worth, "seed %d" % match_seed)
		assert_eq(same.final_prices, _runs[match_seed].final_prices, "seed %d" % match_seed)
		assert_true(same.margin_owed.is_empty(), "nobody borrows")


func test_a_levered_match_is_reproducible_and_differs_from_an_unlevered_one() -> void:
	var levers: Levers = Levers.new()
	levers.margin = 1.5
	levers.margin_who = [&"TREND", &"HOLD"]
	var first: BalanceMatch.Result = BalanceMatch.play(
		_library, 3, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
	)
	var again: BalanceMatch.Result = BalanceMatch.play(
		_library, 3, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
	)
	assert_eq(again.net_worth, first.net_worth)
	assert_eq(again.margin_owed, first.margin_owed)
	assert_eq(again.margin_calls, first.margin_calls)
	assert_ne(first.net_worth[&"TREND"], _runs[3].net_worth[&"TREND"])
	assert_eq(first.margin_owed.keys().size(), 2, "only the two named strategies borrow")


func test_borrowing_to_hold_the_bond_loses_at_8_percent() -> void:
	# Study §5 (b) rule 11: the rate is above the bond's 3% yield, so the bond
	# bought on margin ends below the 13,426 it earns unlevered.
	var levers: Levers = Levers.new()
	levers.margin = 1.5
	levers.margin_who = [&"BOND"]
	var levered: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, [&"BOND"] as Array[StringName], BalanceMatch.FLOW_ALL, levers
	)
	assert_lt(levered.net_worth[&"BOND"], 13426)


func test_a_borrower_never_ends_below_zero_and_a_wipe_out_ends_at_zero() -> void:
	var levers: Levers = Levers.new()
	levers.margin = 3.0
	levers.margin_rate = 0.3
	var wiped_any: bool = false
	for match_seed: int in 8:
		var run: BalanceMatch.Result = BalanceMatch.play(
			_library, match_seed, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
		)
		for strategy: StringName in run.wiped_out:
			assert_gte(run.margin_owed[strategy], 0, "%s owes nothing negative" % strategy)
			if run.wiped_out[strategy]:
				wiped_any = true
				assert_eq(run.net_worth[strategy], 0, "%s wiped out, seed %d" % [strategy, match_seed])
				assert_eq(run.margin_owed[strategy], 0, "the rest is written off")
	assert_true(wiped_any, "3x at 30% wipes somebody out in eight matches")


func test_a_forced_sale_sells_the_largest_holding_first_back_to_40_percent() -> void:
	# The figures of study §12 C's kind: holdings 5,500, owed 4,000, no cash, so
	# equity 1,500 is 27% of holdings. Back to 40% needs 1,750 sold and repaid;
	# the larger holding goes first, 52 shares at 34 (1,750 / 34 rounded up).
	var state: GameState = EarningsMarket.new_game_state(_library, GameSettings.new())
	var big: StalkState = state.stalks[0]
	var small: StalkState = state.stalks[1]
	big.price = 34
	small.price = 35
	var player: PlayerState = PlayerState.new(&"P", "P", 0)
	player.set_shares(big.id, 100)
	player.set_shares(small.id, 60)
	var owed: Dictionary[StringName, int] = {&"P": 4000}
	var flow: Dictionary[StringName, int] = {}
	assert_true(BalanceMatch._forced_sale(player, state, 0.40, owed, flow))
	assert_eq(player.shares_of(big.id), 48)
	assert_eq(player.shares_of(small.id), 60, "the smaller holding is untouched")
	assert_eq(owed[&"P"], 4000 - 52 * 34)
	assert_eq(player.cash, 0, "all of the sale repaid")
	assert_eq(flow[big.id], -52, "the sale enters the flow")
	var held: int = TradeRules.holdings_value(player, state)
	var equity: int = player.cash + held - owed[&"P"]
	assert_eq(equity, 1500, "selling and repaying leaves equity as it was")
	assert_gte(float(equity) / float(held), 0.40)
	assert_false(BalanceMatch._forced_sale(player, state, 0.40, owed, flow), "nothing more to sell")


## D304: the reputation levers. Off, the tool's rounds are every source at its
## starting word; on with the game's thresholds, the tool's rounds are the
## game's own, reputation included.
func test_the_reputation_levers() -> void:
	var levers: Levers = Levers.new()
	assert_false(levers.changes_whispers())
	assert_eq(levers.reputation_on(), SourceReputation.ENABLED)
	assert_eq(levers.reputation_climb_at(), SourceReputation.CLIMB_AT)
	assert_eq(levers.reputation_drop_at(), SourceReputation.DROP_AT)
	assert_eq(levers.reputation_heard_by_word(), SourceReputation.HEARD_BY_WORD)
	levers.reputation = 0
	assert_true(levers.changes_whispers())
	assert_false(levers.reputation_on())
	levers.reputation = 1
	levers.reputation_climb = 60
	levers.reputation_drop = 10
	levers.reputation_heard = 0
	assert_eq(levers.reputation_climb_at(), 60)
	assert_eq(levers.reputation_drop_at(), 10)
	assert_false(levers.reputation_heard_by_word())
	assert_string_contains(levers.describe(), "reputation on")



## The price-impact study (lever_impact.gd): the extra a trade pays for its
## size. One company of 1,000 shares at 100, strength 0.10, at most 0.50.
func test_price_impact_charges_for_size() -> void:
	var state: GameState = EarningsMarket.new_game_state(_library, GameSettings.new())
	var company: CompanyState = state.market.companies[0]
	assert_eq(company.shares_outstanding, 1000, "the shipped companies have 1,000 shares")
	var impact: LeverImpact = LeverImpact.new(0.10, 0.50)
	# 112 shares: 0.10 * 112^2 / 1000 = 1.2544 of a price, 126 dollars rounded up.
	assert_eq(impact.extra_for(&"P", company.id, 100, 112, state), 126)
	# 10,000 shares: the move reaches 0.50 at 2,500 shares, so
	# 0.10 * 2500^2 / 1000 + 0.50 * 7500 = 4,375 prices.
	assert_eq(impact.extra_for(&"P", company.id, 100, 10000, state), 437500)
	assert_eq(impact.affordable(&"P", company.id, 100, 11326, state), 112, "the budget buys exactly 112")
	assert_eq(impact.affordable(&"P", company.id, 100, 11325, state), 111)
	# Size is counted through the window: a second order pays where the first stopped.
	assert_eq(impact.trade(&"P", company.id, 100, 112, state), 126)
	assert_gt(impact.extra_for(&"P", company.id, 100, 112, state), 126)
	assert_eq(impact.extra_for(&"Q", company.id, 100, 112, state), 126, "another trader's size is its own")
	impact.new_window()
	assert_eq(impact.extra_for(&"P", company.id, 100, 112, state), 126, "a new window starts at 0")
	assert_eq(impact.extra_for(&"P", EarningsMarket.BOND_ID, 100, 112, state), 0, "the bond has no size")
	assert_eq(LeverImpact.new(0.0).extra_for(&"P", company.id, 100, 112, state), 0, "strength 0 is free")


## Trading only the difference, with no impact, is the published match: the
## same holdings at the same prices reach the same net worth.
func test_trading_the_difference_alone_changes_nothing() -> void:
	var levers: Levers = Levers.new()
	levers.net_trades = true
	for match_seed: int in [0, 7]:
		var netted: BalanceMatch.Result = BalanceMatch.play(
			_library, match_seed, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
		)
		assert_eq(netted.final_prices, _runs[match_seed].final_prices, "seed %d" % match_seed)
	var priced: Levers = Levers.new()
	priced.impact = 0.10
	var moved: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, priced
	)
	assert_gt(moved.impact_player_extra, 0, "the players pay for size")
	assert_gt(moved.impact_desk_extra, 0, "so does the desk")


## The market-news lever: `none` draws no market news; `even` gives every
## company the same five lines and nothing else, so the news that moves a
## price is never an industry's and never a story's.
func test_the_market_news_lever() -> void:
	var none: Levers = Levers.new()
	none.market_news = &"none"
	var quiet: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, none
	)
	assert_eq(quiet.news_years, 0, "no market news moves a price")
	var even_news: NewsContent = BalanceMatch._news_with(_library, &"even")
	assert_eq(even_news.market_news.size(), 5 * _library.companies.size())
	var total: int = 0
	for line: MarketNews in even_news.market_news:
		assert_ne(line.target_company, &"", "every even line names a company")
		total += line.amount
	assert_eq(total, 15 * _library.companies.size(), "-10 -5 +5 +10 +15 for each")
	assert_eq(even_news.company_news, _library.news.company_news, "the other news is the library's")
	var even: Levers = Levers.new()
	even.market_news = &"even"
	var spread: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, even
	)
	assert_gt(spread.news_years, 0)
	for company_id: StringName in spread.news_hits:
		assert_lte(spread.news_hits[company_id], spread.news_years, "one company a year")
	assert_true(_library.news.market_news.size() > 0, "the library's own list is left alone")


## The market-wide swing levers of the study: a tide and a stronger sentiment
## each move the market, the tide is the same match after match for a seed,
## and the two market timers play only when named.
func test_the_market_swing_levers() -> void:
	assert_gt(_runs[0].together_years, 0, "every match measures how far the companies move together")
	assert_between(_runs[0].together / float(_runs[0].together_years), 0.5, 1.0)
	# The game has a tide of its own (D387), so the lever is a different one.
	var tide: Levers = Levers.new()
	tide.tide_swing = 80
	tide.tide_limit = 160.0
	var first: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, tide
	)
	var again: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, tide
	)
	assert_ne(first.final_prices, _runs[0].final_prices, "a tide moves prices")
	assert_eq(first.final_prices, again.final_prices, "and is the same for the same seed")
	var gain: Levers = Levers.new()
	gain.sentiment_gain = 4.0
	var louder: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, gain
	)
	assert_ne(louder.final_prices, _runs[0].final_prices, "a stronger sentiment moves prices")
	assert_false(&"DIPPER" in BalanceMatch.ALL_STRATEGIES)
	assert_false(&"RIDER" in BalanceMatch.ALL_STRATEGIES)
	assert_false(&"REBOUND" in BalanceMatch.ALL_STRATEGIES)
	assert_false(&"INDEX" in BalanceMatch.ALL_STRATEGIES)
	assert_false(&"PENNY" in BalanceMatch.ALL_STRATEGIES)
	assert_false(&"PENNY10" in BalanceMatch.ALL_STRATEGIES)
	var timers: Array[StringName] = [&"BOND", &"DIPPER", &"RIDER"]
	var timed: BalanceMatch.Result = BalanceMatch.play(_library, 0, YEARS, timers)
	assert_gt(timed.net_worth[&"DIPPER"], 0)
	assert_gt(timed.net_worth[&"RIDER"], 0)
	assert_ne(timed.net_worth[&"DIPPER"], timed.net_worth[&"RIDER"], "they hold opposite things after year 1")


## The bond's rate study: with the lever the bond's holder is paid a coupon
## that follows the tide, and the two players who read the rate play.
func test_the_bond_rate_lever_moves_the_coupon() -> void:
	var tide: Levers = Levers.new()
	tide.tide_swing = 50
	tide.tide_limit = 120.0
	tide.bond_rate_swing = 0.0
	var rate: Levers = Levers.new()
	rate.tide_swing = 50
	rate.tide_limit = 120.0
	rate.bond_rate_swing = 2.0
	var savers: Array[StringName] = [&"BOND", &"SAVER", &"TSAVER"]
	var fixed: BalanceMatch.Result = BalanceMatch.play(_library, 0, YEARS, savers, BalanceMatch.FLOW_NONE, tide)
	var moving: BalanceMatch.Result = BalanceMatch.play(_library, 0, YEARS, savers, BalanceMatch.FLOW_NONE, rate)
	assert_ne(moving.net_worth[&"BOND"], fixed.net_worth[&"BOND"], "the bond's holder is paid differently")
	assert_eq(moving.final_prices, fixed.final_prices, "and no price moves for it")
	assert_gt(moving.net_worth[&"SAVER"], 0)
	assert_gt(moving.net_worth[&"TSAVER"], 0)
	assert_false(&"SAVER" in BalanceMatch.ALL_STRATEGIES)
	assert_false(&"TSAVER" in BalanceMatch.ALL_STRATEGIES)

	var resolver: LeverYear = LeverYear.new(rate)
	var state: GameState = EarningsMarket.new_game_state(_library, GameSettings.new())
	assert_eq(resolver.bond_rate_tenths(state), 30, "3 a share with the tide at rest")
	state.market.tide = 120.0
	assert_eq(resolver.bond_rate_tenths(state), 10, "1 a share with the tide at its top")
	state.market.tide = -60.0
	assert_eq(resolver.bond_rate_tenths(state), 40, "4 a share with the tide half way down")


## The cheap-stock rules of the study (docs/stalkleheads-market-audit.md):
## each one changes a match, and the floor leaves no company under it.
func test_the_cheap_stock_levers() -> void:
	var changed: Array[Levers] = []
	for index: int in 12:
		changed.append(Levers.new())
	changed[7].distress_years_fail = 1
	# High enough to catch a company in a match this short.
	changed[8].reverse_split_below = 60
	changed[9].distress_drain = 20
	changed[10].collapse_chance = 100
	changed[11].distress_loss = 20
	changed[5].growth_shift = 3
	changed[6].distress_shift = 15
	changed[0].news_percent = true
	changed[0].market_news = &"even"
	changed[1].distress_margin = -5.0
	changed[2].growth_shift = 2
	# A floor high enough to catch a company in a match this short.
	changed[3].fail_below = 60
	changed[4].growth_shift = -3
	var even: Levers = Levers.new()
	even.market_news = &"even"
	var with_even: BalanceMatch.Result = BalanceMatch.play(
		_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, even
	)
	for levers: Levers in changed:
		assert_true(levers.changes_anything(), levers.describe())
		var played: BalanceMatch.Result = BalanceMatch.play(
			_library, 0, YEARS, BalanceMatch.ALL_STRATEGIES, BalanceMatch.FLOW_ALL, levers
		)
		var baseline: BalanceMatch.Result = _runs[0]
		if levers.news_percent:
			baseline = with_even
		assert_ne(played.net_worth, baseline.net_worth, levers.describe())
		if levers.fail_below > 0:
			for price: int in played.final_prices:
				assert_true(price == 0 or price >= levers.fail_below, "no company ends under the floor")
