extends GutTest
## The yearly bull/bear decision. See docs/game-rules.md §4.2.


func test_shipped_weighting_is_seven_to_five() -> void:
	# The original encodes a 12-element array of 7 bull and 5 bear, i.e. 58.33%.
	# Seeded, so this assertion is stable rather than flaky.
	# The weights are read from GameSettings' defaults, which is what a match
	# uses; literal 7 and 5 here would pass whatever the defaults said
	# (docs/test-audit.md FS10).
	var settings: GameSettings = GameSettings.new()
	assert_eq(settings.bull_weight, 7, "the shipped bull weight")
	assert_eq(settings.bear_weight, 5, "the shipped bear weight")
	var rng: RandomNumberGenerator = StalksFixture.rng(12345)
	var trials: int = 60000
	var bull: int = 0
	for i: int in trials:
		if MarketMood.pick(settings.bull_weight, settings.bear_weight, rng) == MarketMood.Value.BULL:
			bull += 1

	var percent: float = 100.0 * bull / trials
	assert_almost_eq(percent, 58.33, 1.0,
		"expected ~58.33%% bull, got %.2f%%" % percent)


func test_all_bull_weighting_never_returns_bear() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(1)
	for i: int in 500:
		assert_eq(MarketMood.pick(1, 0, rng), MarketMood.Value.BULL)


func test_all_bear_weighting_never_returns_bull() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(1)
	for i: int in 500:
		assert_eq(MarketMood.pick(0, 1, rng), MarketMood.Value.BEAR)
