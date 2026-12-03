extends GutTest
## Special event selection: no repeats, refill on exhaustion, and skipping
## events whose target is already bankrupt. See docs/game-rules.md §5.


var _state: GameState
var _pool: EventPool


func before_each() -> void:
	var defs: Array[StalkDefinition] = StalksFixture.build_stalks()
	_state = StalksFixture.make_state(10, 1, defs)
	_pool = EventPool.new(StalksFixture.build_events(defs))


## A fixture check, not a content check: the shipped pools are
## test_content_library.gd's `test_event_pools_are_forty_five_each`.
func test_the_fixture_fills_each_mood_pool_with_forty_five() -> void:
	# StalksFixture builds 5 events per mood for each of the 9 non-static stalks.
	assert_eq(_pool.pool_size(MarketMood.Value.BULL), 45)
	assert_eq(_pool.pool_size(MarketMood.Value.BEAR), 45)


## A fixture check: the shipped content's is test_content_library.gd's
## `test_the_static_stalk_is_berry_bonds_and_carries_no_events`.
func test_the_fixture_gives_the_static_stalk_no_events() -> void:
	for event: SpecialEventDefinition in StalksFixture.build_events(
		StalksFixture.build_stalks()
	):
		assert_ne(event.target_stalk_id, &"berry_bonds",
			"BERRY BONDS must carry no special events")


func test_a_full_cycle_of_draws_yields_no_repeats() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(11)
	var seen: Dictionary[StringName, bool] = {}

	for i: int in 45:
		var drawn: SpecialEventDefinition = _pool.draw(MarketMood.Value.BULL, _state, rng)
		assert_not_null(drawn, "ran dry after %d draws" % i)
		if drawn != null:
			assert_false(seen.has(drawn.id), "event %s repeated within one cycle" % drawn.id)
			seen[drawn.id] = true

	assert_eq(seen.size(), 45, "did not see every event in the pool")


func test_the_bag_refills_once_exhausted() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(11)
	for i: int in 45:
		_pool.draw(MarketMood.Value.BULL, _state, rng)
	assert_eq(_pool.remaining(MarketMood.Value.BULL), 0, "bag should be empty")

	assert_not_null(_pool.draw(MarketMood.Value.BULL, _state, rng),
		"a 46th draw must refill rather than return null")


func test_a_long_game_keeps_drawing_past_pool_exhaustion() -> void:
	# A 99-year game has roughly 58 bull years against only 45 bull events, so
	# exhaustion is reachable in normal play.
	var rng: RandomNumberGenerator = StalksFixture.rng(3)
	for i: int in 200:
		assert_not_null(_pool.draw(MarketMood.Value.BULL, _state, rng),
			"draw %d returned null" % i)


func test_bull_draws_never_return_bear_events() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(8)
	for i: int in 60:
		var drawn: SpecialEventDefinition = _pool.draw(MarketMood.Value.BULL, _state, rng)
		if drawn != null:
			assert_eq(drawn.mood, MarketMood.Value.BULL)
			assert_gt(drawn.price_change, 0, "a bull event should raise the price")


func test_no_event_when_every_candidate_targets_a_bankrupt_stalk() -> void:
	var only_stryker: Array[SpecialEventDefinition] = [
		StalksFixture.make_event(&"a", &"stryker", MarketMood.Value.BULL, 10),
		StalksFixture.make_event(&"b", &"stryker", MarketMood.Value.BULL, 15),
	]
	var pool: EventPool = EventPool.new(only_stryker)
	_state.stalk_by_id(&"stryker").is_bankrupt = true

	assert_null(pool.draw(MarketMood.Value.BULL, _state, StalksFixture.rng(5)),
		"should decline to pick an event targeting a dead stalk")


func test_a_skipped_event_is_not_consumed() -> void:
	var only_stryker: Array[SpecialEventDefinition] = [
		StalksFixture.make_event(&"a", &"stryker", MarketMood.Value.BULL, 10),
		StalksFixture.make_event(&"b", &"stryker", MarketMood.Value.BULL, 15),
	]
	var pool: EventPool = EventPool.new(only_stryker)
	var stryker: StalkState = _state.stalk_by_id(&"stryker")

	stryker.is_bankrupt = true
	assert_null(pool.draw(MarketMood.Value.BULL, _state, StalksFixture.rng(5)))

	# Once the target is viable again, those same events must still be available.
	stryker.is_bankrupt = false
	assert_not_null(pool.draw(MarketMood.Value.BULL, _state, StalksFixture.rng(5)),
		"skipped events should have stayed in the bag")

	# The checks above cannot catch a skipped event being thrown away: `draw`
	# refills an empty bag, and refills again when nothing is viable, so the bag
	# comes back whole either way (docs/test-audit.md FS7). Here a viable event
	# sits beside the skipped ones, so the draw succeeds without a refill and the
	# bag left behind shows what was consumed. Several seeds, so that some
	# shuffles put a strYker event ahead of the MONORAIL one.
	var mixed: Array[SpecialEventDefinition] = [
		only_stryker[0],
		only_stryker[1],
		StalksFixture.make_event(&"c", &"monorail", MarketMood.Value.BULL, 5),
	]
	for seed_value: int in range(1, 11):
		var mixed_pool: EventPool = EventPool.new(mixed)
		stryker.is_bankrupt = true
		var drawn: SpecialEventDefinition = mixed_pool.draw(
			MarketMood.Value.BULL, _state, StalksFixture.rng(seed_value)
		)
		assert_eq(drawn, mixed[2], "seed %d: only MONORAIL's event is viable" % seed_value)
		assert_eq(mixed_pool.remaining(MarketMood.Value.BULL), 2,
			"seed %d: both skipped strYker events stay in the bag" % seed_value)

		stryker.is_bankrupt = false
		var later: SpecialEventDefinition = mixed_pool.draw(
			MarketMood.Value.BULL, _state, StalksFixture.rng(seed_value)
		)
		assert_true(later == mixed[0] or later == mixed[1],
			"seed %d: a skipped strYker event is drawn next" % seed_value)
		assert_eq(mixed_pool.remaining(MarketMood.Value.BULL), 1,
			"seed %d: drawn from the same bag, not a refill" % seed_value)


func test_an_empty_pool_simply_yields_no_event() -> void:
	var pool: EventPool = EventPool.new([])
	assert_null(pool.draw(MarketMood.Value.BULL, _state, StalksFixture.rng(1)))
	assert_eq(pool.pool_size(MarketMood.Value.BULL), 0)
