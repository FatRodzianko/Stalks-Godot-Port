extends GutTest
## Chained news plays once per run of its story (decisions.md D347):
## `ChainRules`, and how the market news draw and the selector use it.
##
## Most tests hand `ChainRules` a made-up history: for each line, the last
## year it was shown. Those are the whole input of the rule, so a test can put
## a story at any point without playing a match. Every test that draws seeds
## its generator.


var _library: ContentLibrary


func before_all() -> void:
	_library = FixedContent.base()
	_library.load_fundamentals()


# --------------------------------------------------------------------- helpers

func _line(id: StringName, requires: Array[StringName] = [], plays_once: bool = false) -> MarketNews:
	var line: MarketNews = StalksFixture.make_market_news(id)
	line.requires = requires
	line.plays_once = plays_once
	return line


func _content(lines: Array[MarketNews]) -> NewsContent:
	var content: NewsContent = NewsContent.new()
	content.market_news = lines
	return content


func _chains(lines: Array[MarketNews], last_shown: Dictionary[StringName, int]) -> ChainRules:
	return ChainRules.new(_content(lines), last_shown)


func _ids(lines: Array[Resource]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for line: Resource in lines:
		ids.append(line.get("id"))
	return ids


# ------------------------------------------------------- the owner's examples

func test_a_follower_cannot_run_ahead_of_what_it_requires() -> void:
	# down_2 shown once, crash_2 shown once after it: crash_2 waits for down_2.
	var down: MarketNews = _line(&"mkt_bear_down_2")
	var crash: MarketNews = _line(&"mkt_bear_crash_2", [&"mkt_bear_down_2"])
	var chains: ChainRules = _chains([down, crash], {&"mkt_bear_down_2": 1, &"mkt_bear_crash_2": 2})
	assert_false(chains.ready(crash), "crash_2 has had its turn for this run")
	assert_true(chains.ready(down), "the story is finished, so down_2 may start it again")


func test_a_start_cannot_restart_while_its_story_is_unfinished() -> void:
	var down: MarketNews = _line(&"mkt_bear_down_2")
	var crash: MarketNews = _line(&"mkt_bear_crash_2", [&"mkt_bear_down_2"])
	var chains: ChainRules = _chains([down, crash], {&"mkt_bear_down_2": 1})
	assert_false(chains.ready(down), "down_2 waits for crash_2")
	assert_true(chains.ready(crash))
	assert_true(chains.is_waiting_follow_up(crash), "and crash_2 comes first when it fits")


func test_a_follower_plays_again_once_its_start_has() -> void:
	var start: MarketNews = _line(&"a")
	var follower: MarketNews = _line(&"b", [&"a"])
	var chains: ChainRules = _chains([start, follower], {&"a": 3, &"b": 2})
	assert_true(chains.ready(follower), "a second run")
	assert_true(chains.is_waiting_follow_up(follower), "comes first in every run, not only the first")
	assert_false(chains.ready(start))


func test_a_follower_never_shown_needs_its_start_shown() -> void:
	var start: MarketNews = _line(&"a")
	var follower: MarketNews = _line(&"b", [&"a"])
	var chains: ChainRules = _chains([start, follower], {})
	assert_false(chains.ready(follower))
	assert_true(chains.ready(start))


# ------------------------------------------------------------------- shapes

func test_a_start_waits_for_every_link_further_down() -> void:
	var a: MarketNews = _line(&"a")
	var b: MarketNews = _line(&"b", [&"a"])
	var c: MarketNews = _line(&"c", [&"b"])
	var lines: Array[MarketNews] = [a, b, c]
	assert_false(_chains(lines, {&"a": 1, &"b": 2}).ready(a), "c has not played")
	assert_false(_chains(lines, {&"a": 1, &"b": 2}).ready(b), "nor may b repeat")
	assert_true(_chains(lines, {&"a": 1, &"b": 2}).ready(c))
	assert_true(_chains(lines, {&"a": 1, &"b": 2, &"c": 3}).ready(a), "the story is finished")


func test_a_start_waits_for_every_branch() -> void:
	var start: MarketNews = _line(&"s")
	var left: MarketNews = _line(&"f1", [&"s"])
	var right: MarketNews = _line(&"f2", [&"s"])
	var lines: Array[MarketNews] = [start, left, right]
	var one_told: ChainRules = _chains(lines, {&"s": 1, &"f1": 3})
	assert_false(one_told.ready(start), "f2 has not played")
	assert_true(one_told.ready(right))
	assert_false(one_told.ready(left))
	assert_true(_chains(lines, {&"s": 1, &"f1": 3, &"f2": 4}).ready(start))


func test_a_follower_of_two_waits_for_both_and_holds_both() -> void:
	var a: MarketNews = _line(&"a")
	var b: MarketNews = _line(&"b")
	var joined: MarketNews = _line(&"f", [&"a", &"b"])
	var lines: Array[MarketNews] = [a, b, joined]
	var half: ChainRules = _chains(lines, {&"a": 1})
	assert_false(half.ready(joined), "b has not been shown")
	assert_false(half.ready(a), "a waits for f")
	assert_true(half.ready(b))
	var both: ChainRules = _chains(lines, {&"a": 1, &"b": 2})
	assert_true(both.ready(joined))
	assert_false(both.ready(a))
	assert_false(both.ready(b))
	var done: ChainRules = _chains(lines, {&"a": 1, &"b": 2, &"f": 3})
	assert_true(done.ready(a))
	assert_true(done.ready(b))
	assert_false(done.ready(joined))


func test_a_story_that_never_ends_holds_its_start_to_the_end() -> void:
	# No time limit (D347): only the story's end frees its start.
	var start: MarketNews = _line(&"s")
	var follower: MarketNews = _line(&"f", [&"s"])
	assert_false(_chains([start, follower], {&"s": 1}).ready(start), "however many years later it is asked")


# --------------------------------------------------------------- plays once

func test_a_line_that_plays_once_is_never_drawn_again() -> void:
	var once: MarketNews = _line(&"once", [], true)
	assert_true(_chains([once], {}).ready(once))
	assert_false(_chains([once], {&"once": 4}).ready(once))


func test_a_start_that_plays_once_makes_the_story_play_once() -> void:
	var start: MarketNews = _line(&"s", [], true)
	var follower: MarketNews = _line(&"f", [&"s"])
	var lines: Array[MarketNews] = [start, follower]
	assert_true(_chains(lines, {&"s": 1}).ready(follower), "the story still plays out")
	var told: ChainRules = _chains(lines, {&"s": 1, &"f": 2})
	assert_false(told.ready(start))
	assert_false(told.ready(follower))


func test_a_spent_follower_does_not_hold_its_start() -> void:
	# The start repeats; its follower plays once and has. The start's second
	# run cannot be finished, so it must not be held for it.
	var start: MarketNews = _line(&"s")
	var follower: MarketNews = _line(&"f", [&"s"], true)
	var chains: ChainRules = _chains([start, follower], {&"s": 1, &"f": 2})
	assert_true(chains.ready(start))
	var second_run: ChainRules = _chains([start, follower], {&"s": 3, &"f": 2})
	assert_false(second_run.ready(follower), "spent")
	assert_true(second_run.ready(start), "not held for a link that can never play")


func test_a_link_cut_off_by_a_spent_one_does_not_hold_its_start() -> void:
	var start: MarketNews = _line(&"s")
	var middle: MarketNews = _line(&"m", [&"s"], true)
	var last: MarketNews = _line(&"l", [&"m"])
	var chains: ChainRules = _chains([start, middle, last], {&"s": 5, &"m": 2, &"l": 3})
	assert_false(chains.can_still_play(&"l"), "it needs m again, and m is spent")
	assert_true(chains.ready(start))


# -------------------------------------------------------------------- the bag

func test_a_freed_start_joins_the_fewest_drawn_at_equal_odds() -> void:
	var start: MarketNews = _line(&"s")
	var follower: MarketNews = _line(&"f", [&"s"])
	var x: MarketNews = _line(&"x")
	var y: MarketNews = _line(&"y")
	var chains: ChainRules = _chains([start, follower, x, y], {&"s": 1, &"f": 2})
	var pool: Array[Resource] = [start, x, y]
	assert_eq(_ids(chains.fewest_drawn(pool, {&"s": 1, &"x": 3, &"y": 3})), [&"s", &"x", &"y"] as Array[StringName],
		"held back, it is not picked alone")
	assert_eq(_ids(chains.fewest_drawn(pool, {&"s": 1, &"x": 3, &"y": 4})), [&"s", &"x"] as Array[StringName])
	assert_eq(_ids(chains.fewest_drawn(pool, {&"s": 5, &"x": 3, &"y": 3})), [&"x", &"y"] as Array[StringName],
		"drawn more than the rest, it waits like any line")


func test_the_bag_is_unchanged_for_lines_outside_chains() -> void:
	var x: MarketNews = _line(&"x")
	var y: MarketNews = _line(&"y")
	var chains: ChainRules = _chains([x, y], {})
	var pool: Array[Resource] = [x, y]
	assert_eq(_ids(chains.fewest_drawn(pool, {&"y": 1})), [&"x"] as Array[StringName])


func test_a_pool_of_only_starts_is_the_plain_bag() -> void:
	var a: MarketNews = _line(&"a")
	var b: MarketNews = _line(&"b")
	var chains: ChainRules = _chains([a, b, _line(&"fa", [&"a"]), _line(&"fb", [&"b"])], {})
	var pool: Array[Resource] = [a, b]
	assert_eq(_ids(chains.fewest_drawn(pool, {&"a": 1, &"b": 2})), [&"a"] as Array[StringName])


# ---------------------------------------------------------------- selector

func test_a_chain_line_is_drawn_at_most_once_a_year() -> void:
	# A general line can fill several slots of a year; a line in a chain or
	# one that plays once cannot.
	var once: MarketNews = _line(&"once", [], true)
	var pick: NewsSelector.Pick = NewsSelector.Pick.new({}, _chains([once], {}), StalksFixture.rng(1))
	var general: Array[Resource] = [once]
	assert_eq(pick.choose([], general).get("id"), &"once")
	assert_null(pick.choose([], general), "not again the same year")


func test_shown_through_holds_the_last_year_each_line_was_shown() -> void:
	var state: GameState = EarningsMarket.new_game_state(_library, StalksFixture.make_settings(10))
	state.players.append(PlayerState.new(&"p0", "P0", 10000))
	state.market.news = StalksFixture.news_with_market(_library.news, [_line(&"a"), _line(&"b")] as Array[MarketNews])
	var resolver: EarningsYearResolver = EarningsYearResolver.new(_library.short_squeeze)
	var rng: RandomNumberGenerator = StalksFixture.rng(3)
	var last_year_of: Dictionary[StringName, int] = {}
	for year: int in 6:
		var result: EarningsYearResult = resolver.advance_year(state, rng)
		if result.market_news != null:
			last_year_of[result.market_news.id] = result.year
	assert_eq(last_year_of.size(), 2, "set-up: both lines were drawn, so each more than once")
	var shown: Dictionary[StringName, int] = NewsSelector.shown_through(state, state.year)
	for id: StringName in last_year_of:
		assert_eq(shown.get(id, 0), last_year_of[id], String(id))


# ------------------------------------------------------------ whole matches

func test_made_up_chain_takes_turns_over_a_match() -> void:
	# The owner's case with lines that fit every year: a start, its follower
	# and a filler. Each year, the follower is never ahead of its start and the
	# start never more than one run ahead of its follower.
	var start: MarketNews = _line(&"a_start")
	var follower: MarketNews = _line(&"b_follow", [&"a_start"])
	var state: GameState = EarningsMarket.new_game_state(_library, StalksFixture.make_settings(20))
	state.players.append(PlayerState.new(&"p0", "P0", 10000))
	state.market.news = StalksFixture.news_with_market(_library.news, [start, follower, _line(&"c_filler")] as Array[MarketNews])
	var resolver: EarningsYearResolver = EarningsYearResolver.new()
	var rng: RandomNumberGenerator = StalksFixture.rng(7)
	var counts: Dictionary[StringName, int] = {}
	for year: int in 20:
		var news: MarketNews = resolver.advance_year(state, rng).market_news
		counts[news.id] = counts.get(news.id, 0) + 1
		var starts: int = counts.get(&"a_start", 0)
		var follows: int = counts.get(&"b_follow", 0)
		assert_between(starts - follows, 0, 1, "year %d" % (year + 1))
	assert_gt(counts.get(&"b_follow", 0), 1, "the story was told more than once")


func test_shipped_chains_never_run_ahead_or_restart_early() -> void:
	# Before D347, 178 of 300 twenty-year matches broke one of these.
	# Only market news is counted, so only a line whose whole story is market
	# news is held to it; and a follower that plays once lets its start return.
	var by_id: Dictionary[StringName, MarketNews] = {}
	for line: MarketNews in _library.news.market_news:
		by_id[line.id] = line
	var followers: Dictionary[StringName, Array] = {}
	for line: MarketNews in _library.news.market_news:
		if not line.requires.is_empty() and by_id.has_all(line.requires):
			followers[line.id] = line.requires
	var followed: int = 0
	for seed_value: int in 20:
		var state: GameState = EarningsMarket.new_game_state(_library, StalksFixture.make_settings(20))
		state.players.append(PlayerState.new(&"p0", "P0", 10000))
		var resolver: EarningsYearResolver = EarningsYearResolver.new(_library.short_squeeze)
		var rng: RandomNumberGenerator = StalksFixture.rng(seed_value)
		var counts: Dictionary[StringName, int] = {}
		for year: int in 20:
			var news: MarketNews = resolver.advance_year(state, rng).market_news
			if news == null:
				continue
			for follower: StringName in followers:
				if followers[follower].has(news.id) and not by_id[follower].plays_once:
					assert_true(counts.get(follower, 0) >= counts.get(news.id, 0),
						"seed %d year %d: %s restarted before %s" % [seed_value, year + 1, news.id, follower])
			counts[news.id] = counts.get(news.id, 0) + 1
			if followers.has(news.id):
				followed += 1
				for needed: StringName in followers[news.id]:
					assert_true(counts[news.id] <= counts.get(needed, 0),
						"seed %d year %d: %s ran ahead of %s" % [seed_value, year + 1, news.id, needed])
	assert_gt(followed, 0, "set-up: some chain came up")
