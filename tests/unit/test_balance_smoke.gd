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

const SEEDS: int = 30
const YEARS: int = 10

var _library: ContentLibrary
var _runs: Array[BalanceMatch.Result] = []


func before_all() -> void:
	_library = FixedContent.base()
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
	assert_between(bankruptcies / count, 0.3, 2.0, "bankruptcies per match")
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
	# P2, loosely: each of these two readers' medians is above the no-reader's.
	# Named, not the best of all six: the best of six medians beats one by luck.
	for strategy: StringName in [&"TREND", &"INCOME"]:
		assert_gt(_median(strategy), _median(&"RANDOM"), String(strategy))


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


# ----------------------------------------------------- margin (study phase M0)
# The tool's own model of the accepted margin rules (docs/margin-trading-study.md
# §5 (b), decisions.md D266). The game has no margin account until phase M1.
