extends GutTest
## StalkleHeads phase S8: the news (docs/stalkleheads-design.md §8;
## decisions.md D199-D203, and D205 for whispers).
##
## Three things are under test:
##
## - **the content and its validator** - what ships loads clean, every slot
##   that can come up has a line to fill it, and each kind of mistake an author
##   can make is reported rather than producing a line that never fires;
## - **the selector** - the bands, the bag, the preference for specific lines,
##   the empty slot, the chatter; the whispers - next year's draws kept and
##   used, each whisper's truth, its source's odds, the line it is heard as;
## - **determinism** - the same match makes the same news; a client, a
##   rejoiner and a host that took over make the host's news; and choosing it
##   never moves the match.


const SEED: int = 4242
const YEARS: int = 30


func _library() -> ContentLibrary:
	return MatchSetup.load_library(GameMode.Value.STALKLEHEADS)


## A match played on the test's own book (`_own_book`), so what it draws does
## not change when news is written. Most tests below then choose the news
## again from lines of their own (`_rechoose`); the match only has to be the
## same every time.
func _played(seed_value: int = SEED, years: int = YEARS) -> WireMatch:
	return _played_on(_content(_own_book()), seed_value, years)


## A match played on the shipped books, for the tests that compare two copies
## of a match (host and client, before and after) and so hold for any news.
## Never for a test that needs a particular line or a particular year.
func _played_shipped(seed_value: int = SEED, years: int = YEARS) -> WireMatch:
	var played: WireMatch = WireMatch.start(seed_value, 3, years)
	played.play(years)
	return played


func _all_news(state: GameState) -> PackedStringArray:
	var lines: PackedStringArray = []
	for year: int in range(1, state.year + 1):
		for line: String in NewsSelector.news_for(state, year).all_lines():
			lines.append("%d %s" % [year, line])
	for round: WhisperRound in NewsSelector.whisper_history(state):
		lines.append_array(round.all_lines())
	# And what each player heard on top of it (D245).
	for player: PlayerState in state.players:
		for round: WhisperRound in NewsSelector.whisper_history(state, player.id):
			lines.append("%s heard:" % player.id)
			lines.append_array(round.all_lines())
	return lines


## The bit of each band in `bands` (D242).
func _bits(bands: Array) -> Array[int]:
	var bits: Array[int] = []
	for band: int in bands:
		bits.append(NewsBands.bit(band))
	return bits


## A fresh library whose news is only `lines`, everything else shipped.
func _with_news(library: ContentLibrary, book: NewsBook) -> NewsContent:
	library.news = NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	return library.news


## An industry headline for energy alone, whatever its mood and move: one is
## drawn for energy every year, so it is what the bag tests watch.
func _energy_headline(id: String) -> IndustryReport:
	var line: IndustryReport = IndustryReport.new()
	line.id = StringName(id)
	line.industry_id = &"energy"
	line.text = id
	return line


func _has_error(library: ContentLibrary, fragment: String) -> bool:
	for error: String in library.news_problems:
		if error.contains(fragment):
			return true
	return false


## The news of a played match, with its market's news replaced and every
## year's cached news cleared, so it is chosen again from `content`.
func _rechoose(state: GameState, content: NewsContent) -> void:
	state.market.news = content
	state.market.whisper_rounds.clear()
	state.market.personal_whisper_rounds.clear()
	for result: YearResult in state.history:
		(result as EarningsYearResult).news = null


## A small book of the test's own, for tests that need particular draws from a
## played match: a company and an industry whisper for every outcome, each
## naming its subject, a squeeze and a crash whisper, and three market news
## lines that fit any year and move nothing.
##
## Why not the shipped books: market news is drawn with the match's own
## generator, so every line written for `src/data/news/` changes which years
## draw what, and which squeezes, whispers and leaders a seed brings. Tests
## pinned to those draws broke each time news was written (docs/testing.md).
func _own_book() -> NewsBook:
	var book: NewsBook = NewsBook.new()
	for outcome: NewsBands.Outlook in WhisperRules.OUTCOMES:
		book.whispers.append(_whisper("company_%d" % outcome, NewsBands.Subject.COMPANY, outcome, &"", "ANY {company}"))
		book.whispers.append(_whisper("industry_%d" % outcome, NewsBands.Subject.INDUSTRY, outcome, &"", "IND {industry}"))
	for kind: NewsBands.Subject in [NewsBands.Subject.SQUEEZE, NewsBands.Subject.CRASH]:
		var special: Whisper = _whisper("special_%d" % kind, kind, NewsBands.Outlook.HOLDS, &"", "SQUEEZE {company}")
		special.outcomes = 0
		book.whispers.append(special)
	for index: int in 3:
		var market: MarketNews = MarketNews.new()
		market.id = StringName("market_%d" % index)
		market.headline = "MARKET %d" % index
		book.market_news.append(market)
	return book


## `book` as a match's news, with the shipped traders' own chatter. Traders
## live in `src/data/traders/`, which the phone does not write to.
func _content(book: NewsBook) -> NewsContent:
	return NewsContent.build([book] as Array[NewsBook], _library().traders)


## `_played`, on `news` instead of the shipped books.
func _played_on(news: NewsContent, seed_value: int = SEED, years: int = YEARS) -> WireMatch:
	var played: WireMatch = WireMatch.start(seed_value, 3, years, false, news)
	played.play(years)
	return played


# ---------------------------------------------------------------- content

func test_the_shipped_news_loads_and_validates_clean() -> void:
	var library: ContentLibrary = _library()
	assert_eq(library.errors, [] as Array[String])
	assert_eq(library.news_problems, [] as Array[String])
	assert_same(library.playable_news(), library.news, "nothing is left out")
	assert_eq(library.warnings, [] as Array[String])
	# No count of lines: news is written all the time, and a count here only
	# ever failed because somebody added some. It was D209's check that the
	# twelve old headlines all moved over, which they did.
	for line: MarketNews in library.news.market_news:
		assert_false(line.headline.begins_with("MARKET HEADLINE"), "%s lost its old prefix" % line.id)
		if line.amount != 0:
			assert_true(
				line.target_company != &"" or line.target_industry != &"",
				"%s moves a price, so it names what it moves" % line.id
			)
	# At least, never exactly: the owner keeps adding company news, and an
	# exact count here failed on the 86th line (D211, D346).
	assert_gte(library.news.company_news.size(), 5 + 8 * 10, "one per move, and every ported event (D211)")
	assert_gte(library.news.whispers.size(), 12, "at least five outcomes for a company and an industry, a squeeze and a crash")
	assert_eq(library.news.chatter.size(), 24 * 7, "every trader's seven lines (D258)")


func test_every_base_event_of_a_stalkleheads_company_is_its_company_news() -> void:
	# D211: two per move band, by size, bear events low and bull events high.
	var library: ContentLibrary = _library()
	var by_id: Dictionary[StringName, CompanyNews] = {}
	for line: CompanyNews in library.news.company_news:
		by_id[line.id] = line
	var ported: int = 0
	for company: CompanyProfile in library.companies:
		var row: StalkDefinition = library.stalk_by_id(company.id)
		if row == null:
			continue
		var bands: Dictionary[NewsBands.Move, int] = {}
		for event: SpecialEventDefinition in row.all_events():
			var line: CompanyNews = by_id.get(StringName("cnews_%s" % event.id), null)
			assert_not_null(line, "%s is company news" % event.id)
			if line == null:
				continue
			ported += 1
			assert_eq(line.company_id, company.id)
			assert_eq(line.text, event.flavour_text)
			if event.price_change < 0:
				assert_true(line.moves in _bits([NewsBands.Move.CRASH, NewsBands.Move.DOWN, NewsBands.Move.FLAT]), "%s" % event.id)
			else:
				assert_true(line.moves in _bits([NewsBands.Move.SURGE, NewsBands.Move.UP, NewsBands.Move.FLAT]), "%s" % event.id)
			var move: NewsBands.Move = NewsBands.bands_in(line.moves)[0] as NewsBands.Move
			bands[move] = bands.get(move, 0) + 1
		if not bands.is_empty():
			for move: NewsBands.Move in [NewsBands.Move.CRASH, NewsBands.Move.DOWN, NewsBands.Move.FLAT, NewsBands.Move.UP, NewsBands.Move.SURGE]:
				assert_eq(bands.get(move, 0), 2, "%s has two lines for move %d" % [company.id, move])
	assert_eq(ported, 80)


## §8.3's budget: every slot that can come up has at least one line, so a
## match with the shipped content is never silent for want of writing. Stays
## true whatever the words become.
func test_every_slot_that_can_come_up_has_a_line() -> void:
	var library: ContentLibrary = _library()
	var news: NewsContent = library.news
	for mood: NewsBands.Mood in [NewsBands.Mood.BULL, NewsBands.Mood.BEAR]:
		var moves: Array[NewsBands.Move] = [NewsBands.Move.FLAT, NewsBands.Move.UP, NewsBands.Move.SURGE]
		if mood == NewsBands.Mood.BEAR:
			moves = [NewsBands.Move.FLAT, NewsBands.Move.DOWN, NewsBands.Move.CRASH]
		for move: NewsBands.Move in moves:
			var found: bool = false
			for line: MarketNews in news.market_news:
				found = found or ((line.mood in [mood, NewsBands.Mood.ANY]) and NewsBands.fits(line.moves, move))
			assert_true(found, "market news for %d %d" % [mood, move])
	var all_moves: Array[NewsBands.Move] = [NewsBands.Move.CRASH, NewsBands.Move.DOWN, NewsBands.Move.FLAT, NewsBands.Move.UP, NewsBands.Move.SURGE]
	for move: NewsBands.Move in all_moves:
		var company_found: bool = false
		for line: CompanyNews in news.company_news:
			company_found = company_found or (line.company_id.is_empty() and NewsBands.fits(line.moves, move))
		assert_true(company_found, "company news for any company on %d" % move)
	for industry: IndustryDefinition in library.industries:
		for move: NewsBands.Move in [NewsBands.Move.CRASH, NewsBands.Move.DOWN, NewsBands.Move.FLAT, NewsBands.Move.UP, NewsBands.Move.SURGE]:
			var found: bool = false
			for line: IndustryReport in news.industry_reports:
				var fits_industry: bool = line.industry_id in [industry.id, &""]
				found = found or (fits_industry and NewsBands.fits(line.moves, move))
			assert_true(found, "a report for %s %d" % [industry.id, move])
	for about: NewsBands.Subject in [NewsBands.Subject.SQUEEZE, NewsBands.Subject.CRASH]:
		var found: bool = false
		for line: Whisper in news.whispers:
			found = found or (line.about == about and line.subject.is_empty())
		assert_true(found, "a whisper for any %d" % about)
	for about: NewsBands.Subject in [NewsBands.Subject.COMPANY, NewsBands.Subject.INDUSTRY]:
		for outcome: NewsBands.Outlook in WhisperRules.OUTCOMES:
			var found: bool = false
			for line: Whisper in news.whispers:
				found = found or (line.about == about and NewsBands.fits(line.outcomes, outcome) and line.subject.is_empty())
			assert_true(found, "a whisper about any %d for %d" % [about, outcome])


func test_the_validator_reports_every_kind_of_mistake() -> void:
	var library: ContentLibrary = _library()
	var book: NewsBook = NewsBook.new()
	var report: IndustryReport = IndustryReport.new()
	report.id = &"r1"
	report.industry_id = &"energee"
	report.text = "x"
	book.industry_reports.append(report)
	var gossip: CompanyNews = CompanyNews.new()
	gossip.id = &"e1"
	gossip.company_id = &"nobody"
	gossip.text = "IN THE NEWS: {compnay}"
	book.company_news.append(gossip)
	var lie: Whisper = Whisper.new()
	lie.id = &"w1"
	lie.about = NewsBands.Subject.INDUSTRY
	lie.subject = &"stryker"
	lie.outcomes = NewsBands.bit(NewsBands.Outlook.ANY)
	lie.text = "{company}"
	book.whispers.append(lie)
	var chatter: NpcChatter = NpcChatter.new()
	chatter.id = &"c1"
	chatter.npc_id = &"nobody_1"
	chatter.text = ""
	book.chatter.append(chatter)
	var headline: MarketNews = StalksFixture.make_market_news(&"e1", &"", 0, NewsBands.Mood.BULL, NewsBands.Move.UP)
	headline.set("moves", 99)
	book.market_news.append(headline)
	var both: MarketNews = StalksFixture.make_market_news(&"m2", &"stryker", 5, NewsBands.Mood.ANY, NewsBands.Move.ANY, &"energy")
	book.market_news.append(both)
	var ghost: MarketNews = StalksFixture.make_market_news(&"m3", &"nobody_inc", 5)
	book.market_news.append(ghost)
	var aimless: MarketNews = StalksFixture.make_market_news(&"m4", &"", 5)
	aimless.requires = [&"m4", &"no_such_line"] as Array[StringName]
	book.market_news.append(aimless)
	_with_news(library, book)
	library.validate()

	assert_true(library.is_valid(), "a bad line does not refuse the content (D440)")
	assert_eq(library.playable_news().size(), 0, "and no match uses one")
	assert_true(_has_error(library, "names industry energee"), "an industry that does not exist")
	assert_true(_has_error(library, "names company nobody"), "a company that does not exist")
	assert_true(_has_error(library, "uses {compnay}"), "a misspelt token")
	assert_true(_has_error(library, "uses {company}"), "a token the kind of line does not fill")
	assert_true(_has_error(library, "w1 has no outcome"), "a whisper that foretells nothing")
	assert_true(_has_error(library, "stryker, which is not an industry"), "a subject of the wrong kind")
	assert_true(_has_error(library, "names trader nobody_1"), "a trader that does not exist")
	assert_true(_has_error(library, "c1 has no text"), "an empty line")
	assert_true(_has_error(library, "Duplicate news id: e1"), "two lines with one id")
	assert_true(_has_error(library, "unknown moves (99)"), "a band that does not exist")
	assert_true(_has_error(library, "m2 names both a company and an industry"), "two targets")
	assert_true(_has_error(library, "names company nobody_inc"), "a target that does not exist")
	assert_true(_has_error(library, "m4 has an amount but nothing"), "an amount with no target")
	assert_true(_has_error(library, "m4 requires itself"), "a line that waits for itself")
	assert_true(_has_error(library, "requires no_such_line"), "a requirement that is not a line")


## A loop longer than one line is as stuck as a line that requires itself:
## none of the lines in it could ever be shown (docs/news-flow-chart.md §1.1).
func test_the_validator_refuses_a_loop_of_requires() -> void:
	var library: ContentLibrary = _library()
	var book: NewsBook = NewsBook.new()
	for id: String in ["a", "b", "c", "d"]:
		book.industry_reports.append(_energy_headline(id))
	book.industry_reports[0].requires = [&"c"] as Array[StringName]
	book.industry_reports[1].requires = [&"a"] as Array[StringName]
	book.industry_reports[2].requires = [&"b"] as Array[StringName]
	book.industry_reports[3].requires = [&"a"] as Array[StringName]
	_with_news(library, book)
	library.validate()

	assert_true(_has_error(library, "loop (a requires c, c requires b, b requires a)"), "the three-line loop, named once")
	var loops: int = 0
	for error: String in library.news_problems:
		if error.contains("loop"):
			loops += 1
	assert_eq(loops, 1, "d only follows the loop; it is not in it")


func test_requires_loops_finds_each_loop_once_and_skips_a_line_that_requires_itself() -> void:
	var book: NewsBook = NewsBook.new()
	for id: String in ["x", "y", "p", "q", "solo", "free"]:
		book.industry_reports.append(_energy_headline(id))
	book.industry_reports[0].requires = [&"y"] as Array[StringName]
	book.industry_reports[1].requires = [&"x"] as Array[StringName]
	book.industry_reports[2].requires = [&"q", &"no_such_line"] as Array[StringName]
	book.industry_reports[3].requires = [&"p"] as Array[StringName]
	book.industry_reports[4].requires = [&"solo"] as Array[StringName]
	var content: NewsContent = NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	var loops: Array[Array] = content.requires_loops()
	assert_eq(str(loops), str([[&"p", &"q"], [&"x", &"y"]]), "two loops, each from its smallest id, in id order")


func test_a_bad_line_and_what_requires_it_are_left_out_of_a_match() -> void:
	var library: ContentLibrary = _library()
	var book: NewsBook = NewsBook.new()
	for id: String in ["bad", "follows", "follows_that", "fine"]:
		book.industry_reports.append(_energy_headline(id))
	book.industry_reports[0].text = "{comapny}"
	book.industry_reports[1].requires = [&"bad"] as Array[StringName]
	book.industry_reports[2].requires = [&"follows"] as Array[StringName]
	var bad_market: MarketNews = StalksFixture.make_market_news(&"bad_market", &"nobody_inc", 5)
	book.market_news.append(bad_market)
	var unclosed: MarketNews = StalksFixture.make_market_news(&"unclosed", &"", 0)
	unclosed.headline = "{company"
	book.market_news.append(unclosed)
	_with_news(library, book)
	library.validate()

	assert_true(library.is_valid())
	var left: Array[StringName] = []
	for line: Resource in library.playable_news().all_lines():
		left.append(line.get("id"))
	assert_eq(left, [&"fine"] as Array[StringName])
	assert_eq(library.news.size(), 6, "the tools still see every line")
	assert_true(_has_error(library, "follows is skipped because it requires bad"))
	assert_true(_has_error(library, "follows_that is skipped because it requires follows"))
	assert_true(_has_error(library, "unclosed has a { or }"))
	assert_eq(library.all_problems(), library.news_problems, "the page and the phone's check still list them")


func test_of_two_lines_with_one_id_the_first_is_kept() -> void:
	var library: ContentLibrary = _library()
	var book: NewsBook = NewsBook.new()
	book.industry_reports.append(_energy_headline("twin"))
	book.industry_reports.append(_energy_headline("twin"))
	_with_news(library, book)
	library.validate()
	assert_eq(library.playable_news().size(), 1)


func test_two_machines_with_the_same_bad_line_have_the_same_content_key() -> void:
	var keys: Array[int] = []
	for machine: int in 2:
		var library: ContentLibrary = _library()
		var book: NewsBook = _own_book()
		var bad: MarketNews = StalksFixture.make_market_news(&"bad_market", &"nobody_inc", 5)
		book.market_news.append(bad)
		_with_news(library, book)
		library.validate()
		var played: WireMatch = WireMatch.start(SEED, 2, 10, false, library.playable_news())
		played.play(10)
		keys.append(played.state.market.content_key)
		for result: YearResult in played.state.history:
			var news: MarketNews = (result as EarningsYearResult).market_news
			assert_true(news == null or news.id != &"bad_market", "never drawn")
	assert_eq(keys[0], keys[1])


func test_the_validator_refuses_a_retired_id() -> void:
	var library: ContentLibrary = _library()
	var book: NewsBook = NewsBook.new()
	book.industry_reports.append(_energy_headline("reborn"))
	_with_news(library, book)
	library.retired_news_ids = [&"reborn", &"long_gone"] as Array[StringName]
	library.validate()

	assert_true(_has_error(library, "reborn has a retired id"), "a live line with a deleted line's id")
	assert_false(_has_error(library, "long_gone"), "a retired id nobody uses is fine")


func test_the_retired_ids_file_ships_and_skips_comments() -> void:
	assert_true(FileAccess.file_exists(ContentLibrary.RETIRED_NEWS_IDS_PATH), "the list is in the repository")
	assert_eq(_library().news_problems, [] as Array[String], "the shipped news uses no retired id")
	var path: String = "user://test_retired_ids.txt"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("# a comment

  mkt_bear_crash_9  
ind_any_up_3
")
	file.close()
	assert_eq(str(ContentLibrary.read_retired_news_ids(path)), str([&"mkt_bear_crash_9", &"ind_any_up_3"]))
	DirAccess.remove_absolute(path)
	assert_true(ContentLibrary.read_retired_news_ids("user://no_such_file.txt").is_empty(), "no file, no retired ids")


## The transition matrix half of this test summed the constant itself and never
## reached the validator; that check is now tested with broken matrices in
## test_content_library.gd (docs/test-audit.md FN4).
func test_a_strategy_nobody_follows_is_a_warning_not_an_error() -> void:
	var library: ContentLibrary = _library()
	var kept: Array[NpcTraderDefinition] = []
	for trader: NpcTraderDefinition in library.traders:
		if trader.strategy != NpcStrategy.Value.PANIC:
			kept.append(trader)
	library.traders = kept
	library.news = NewsContent.build([] as Array[NewsBook], kept)
	library.validate()
	assert_true(library.is_valid(), "a strategy nobody follows is allowed")
	assert_true(library.warnings.has("No trader follows the PANIC strategy."))


func test_a_traders_own_chatter_becomes_a_news_line() -> void:
	var library: ContentLibrary = _library()
	var found: NpcChatter = null
	for line: NpcChatter in library.news.chatter:
		if line.id == &"value_1_bought":
			found = line
	assert_not_null(found)
	assert_eq(found.npc_id, &"value_1")
	assert_eq(found.situation, NpcTraderDefinition.Situation.BOUGHT)
	var trader: NpcTraderDefinition = null
	for each: NpcTraderDefinition in library.traders:
		if each.id == &"value_1":
			trader = each
	assert_eq(found.text, trader.chatter_bought)
	assert_eq(found.strategy, trader.strategy)


func test_chatter_names_the_tickers_a_trader_traded() -> void:
	# D255: the placeholders are "Bought {bought}" and so on, filled with the
	# tickers the desk record says the trader traded, in board order.
	var played: WireMatch = _played()
	var state: GameState = played.state
	var checked: Dictionary[NpcTraderDefinition.Situation, int] = {}
	for year: int in range(1, state.year + 1):
		var desk: NpcDeskYear = MarketReadouts.result_for_year(state, year).desk
		var chatter: Dictionary = NewsSelector.news_for(state, year).chatter
		assert_eq(chatter.size(), desk.trader_ids.size(), "one line for every trader, in year %d" % year)
		for trader_id: StringName in desk.trader_ids:
			var situation: NpcTraderDefinition.Situation = desk.actions[trader_id]
			var buys: Array[StringName] = desk.traded_by(trader_id, true)
			var sells: Array[StringName] = desk.traded_by(trader_id, false)
			var expected: String = "Held"
			match situation:
				NpcTraderDefinition.Situation.BOUGHT:
					expected = "Bought %s" % _symbols(state, buys)
				NpcTraderDefinition.Situation.SOLD:
					expected = "Sold %s" % _symbols(state, sells)
				NpcTraderDefinition.Situation.SHORTED:
					expected = "Shorted %s" % _symbols(state, sells)
				NpcTraderDefinition.Situation.COVERED:
					expected = "Covered %s" % _symbols(state, buys)
				NpcTraderDefinition.Situation.SWITCHED:
					expected = "Sold %s, bought %s" % [_symbols(state, sells), _symbols(state, buys)]
				NpcTraderDefinition.Situation.COVERED_AND_SHORTED:
					expected = "Covered %s, shorted %s" % [_symbols(state, buys), _symbols(state, sells)]
			assert_eq(chatter.get(trader_id, ""), expected, "%s in year %d" % [trader_id, year])
			checked[situation] = checked.get(situation, 0) + 1
	assert_true(checked.has(NpcTraderDefinition.Situation.BOUGHT), "somebody bought")
	assert_true(checked.has(NpcTraderDefinition.Situation.SHORTED), "somebody shorted")
	assert_true(checked.has(NpcTraderDefinition.Situation.SWITCHED), "somebody switched")


func _symbols(state: GameState, stalk_ids: Array[StringName]) -> String:
	var symbols: PackedStringArray = []
	for row: StalkState in state.stalks:
		if stalk_ids.has(row.id):
			symbols.append(row.definition.board_symbol())
	return ", ".join(symbols)


# ------------------------------------------------------------------ bands

func test_move_bands_have_the_designs_edges() -> void:
	assert_eq(NewsSelector.move_band(-15.0), NewsBands.Move.CRASH)
	assert_eq(NewsSelector.move_band(-14.9), NewsBands.Move.DOWN)
	assert_eq(NewsSelector.move_band(-3.1), NewsBands.Move.DOWN)
	assert_eq(NewsSelector.move_band(-3.0), NewsBands.Move.FLAT)
	assert_eq(NewsSelector.move_band(3.0), NewsBands.Move.FLAT)
	assert_eq(NewsSelector.move_band(3.1), NewsBands.Move.UP)
	assert_eq(NewsSelector.move_band(14.9), NewsBands.Move.UP)
	assert_eq(NewsSelector.move_band(15.0), NewsBands.Move.SURGE)


## The market index's own CRASH and SURGE edges (D401); DOWN, FLAT and UP as
## everything else's.
func test_market_move_bands_crash_and_surge_at_25() -> void:
	assert_eq(NewsSelector.market_move_band(-25.0), NewsBands.Move.CRASH)
	assert_eq(NewsSelector.market_move_band(-24.9), NewsBands.Move.DOWN)
	assert_eq(NewsSelector.market_move_band(-15.0), NewsBands.Move.DOWN)
	assert_eq(NewsSelector.market_move_band(-3.1), NewsBands.Move.DOWN)
	assert_eq(NewsSelector.market_move_band(-3.0), NewsBands.Move.FLAT)
	assert_eq(NewsSelector.market_move_band(3.0), NewsBands.Move.FLAT)
	assert_eq(NewsSelector.market_move_band(3.1), NewsBands.Move.UP)
	assert_eq(NewsSelector.market_move_band(15.0), NewsBands.Move.UP)
	assert_eq(NewsSelector.market_move_band(24.9), NewsBands.Move.UP)
	assert_eq(NewsSelector.market_move_band(25.0), NewsBands.Move.SURGE)


## A company's own CRASH and SURGE edges (D429); DOWN, FLAT and UP as
## everything else's.
func test_company_move_bands_crash_and_surge_at_35() -> void:
	assert_eq(NewsSelector.company_move_band(-35.0), NewsBands.Move.CRASH)
	assert_eq(NewsSelector.company_move_band(-34.9), NewsBands.Move.DOWN)
	assert_eq(NewsSelector.company_move_band(-25.0), NewsBands.Move.DOWN)
	assert_eq(NewsSelector.company_move_band(-3.0), NewsBands.Move.FLAT)
	assert_eq(NewsSelector.company_move_band(3.0), NewsBands.Move.FLAT)
	assert_eq(NewsSelector.company_move_band(25.0), NewsBands.Move.UP)
	assert_eq(NewsSelector.company_move_band(34.9), NewsBands.Move.UP)
	assert_eq(NewsSelector.company_move_band(35.0), NewsBands.Move.SURGE)
	assert_eq(NewsSelector.company_move_band(-100.0), NewsBands.Move.CRASH, "a failed company crashed")


## Market news is chosen by the market's edges: a year the index falls 20%
## draws a DOWN line, not a CRASH one, though 20% is a crash for a company.
func test_market_news_reads_a_fall_of_20_as_down() -> void:
	var played: WireMatch = _played(SEED, 6)
	var state: GameState = played.state
	var this_year: MovesBeforeNews = MovesBeforeNews.of_index_move(-20.0)
	var crash: MarketNews = MarketNews.new()
	crash.id = &"crash_line"
	crash.headline = "CRASH"
	crash.moves = NewsBands.bit(NewsBands.Move.CRASH)
	var down: MarketNews = MarketNews.new()
	down.id = &"down_line"
	down.headline = "DOWN"
	down.moves = NewsBands.bit(NewsBands.Move.DOWN)
	var book: NewsBook = NewsBook.new()
	book.market_news.append(crash)
	book.market_news.append(down)
	state.market.news = NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	var drawn: MarketNews = MarketNewsRules.draw(state, {} as Dictionary[StringName, int], rng, this_year)
	assert_not_null(drawn)
	assert_eq(drawn.id, &"down_line")


func test_surprise_bands_measure_from_what_was_expected() -> void:
	assert_eq(NewsSelector.surprise_band(2.0, 10.0), NewsBands.Surprise.MUCH_WORSE)
	assert_eq(NewsSelector.surprise_band(5.0, 10.0), NewsBands.Surprise.WORSE)
	assert_eq(NewsSelector.surprise_band(10.0, 10.0), NewsBands.Surprise.AS_EXPECTED)
	assert_eq(NewsSelector.surprise_band(14.0, 10.0), NewsBands.Surprise.BETTER)
	assert_eq(NewsSelector.surprise_band(18.0, 10.0), NewsBands.Surprise.MUCH_BETTER)


func test_the_expectation_is_damped_and_retained_like_real_growth() -> void:
	# GROWTH's band is 17-37, middle 27. Payout 0 retains it all.
	assert_eq(NewsSelector.expected_growth(EarningsRegime.Value.GROWTH, 0, 10), 27.0 * DividendRules.retention_factor(0))
	assert_eq(NewsSelector.expected_growth(EarningsRegime.Value.GROWTH, 0, 99), 13.5 * DividendRules.retention_factor(0))
	# DISTRESS shrinks; retention leaves a shrink alone.
	assert_eq(NewsSelector.expected_growth(EarningsRegime.Value.DISTRESS, 80, 10), -28.0)


func test_a_company_in_distress_is_expected_to_pay_the_years_loss() -> void:
	# DISTRESS expects -28: 72 of every 100 left. The year's loss
	# (RegimeRules.DISTRESS_LOSS, 3 dollars of the price) takes its share of
	# that, exactly as CompanyState.replay_earnings takes it from real growth.
	var loss: int = RegimeRules.DISTRESS_LOSS
	var kept_at_ten: float = CompanyState.kept_in_distress(10, loss)
	assert_almost_eq(
		NewsSelector.expected_growth(EarningsRegime.Value.DISTRESS, 80, 10, 10), 72.0 * kept_at_ten - 100.0, 0.000001
	)
	var kept_at_hundred: float = CompanyState.kept_in_distress(100, loss)
	assert_almost_eq(
		NewsSelector.expected_growth(EarningsRegime.Value.DISTRESS, 80, 10, 100), 72.0 * kept_at_hundred - 100.0, 0.000001
	)
	assert_eq(
		NewsSelector.expected_growth(EarningsRegime.Value.DISTRESS, 80, 10, loss), -100.0,
		"priced at the loss: expected to lose everything"
	)


func test_an_average_year_in_distress_reads_as_expected_at_any_price() -> void:
	# The bug this guards: a cheap company in DISTRESS rolling the middle of
	# its band read "far worse than expected", because its real growth had the
	# loss in it and the expectation did not.
	for price: int in [5, 10, 25, 100]:
		var kept: float = CompanyState.kept_in_distress(price, RegimeRules.DISTRESS_LOSS)
		var real_growth: float = 72.0 * kept - 100.0
		var expected: float = NewsSelector.expected_growth(EarningsRegime.Value.DISTRESS, 80, 10, price)
		assert_eq(
			NewsSelector.surprise_band(real_growth, expected), NewsBands.Surprise.AS_EXPECTED, "price %d" % price
		)


func test_the_loss_is_left_out_of_every_other_regimes_expectation() -> void:
	for regime: EarningsRegime.Value in [
		EarningsRegime.Value.GROWTH, EarningsRegime.Value.STEADY,
		EarningsRegime.Value.SLOWING, EarningsRegime.Value.DECLINE,
	]:
		assert_eq(
			NewsSelector.expected_growth(regime, 40, 10, 10), NewsSelector.expected_growth(regime, 40, 10),
			"regime %d" % regime
		)


# --------------------------------------------------------------- the bag

func test_a_line_drawn_fewer_times_is_drawn_first() -> void:
	var played: WireMatch = _played(SEED, 3)
	var book: NewsBook = NewsBook.new()
	for id: String in ["a", "b", "c"]:
		book.industry_reports.append(_energy_headline(id))
	_rechoose(played.state, _with_news(played.library, book))
	var result: EarningsYearResult = played.state.history[0]
	var counts: Dictionary[StringName, int] = {&"a": 1, &"b": 0, &"c": 1}
	assert_eq(NewsSelector.select(played.state, result, counts).industry_reports[&"energy"], "b")


func test_no_line_repeats_until_every_line_has_had_its_turn() -> void:
	var played: WireMatch = _played(SEED, 12)
	var book: NewsBook = NewsBook.new()
	for id: String in ["a", "b", "c", "d"]:
		book.industry_reports.append(_energy_headline(id))
	_rechoose(played.state, _with_news(played.library, book))
	var seen: PackedStringArray = []
	for year: int in range(1, 13):
		seen.append(NewsSelector.news_for(played.state, year).industry_reports[&"energy"])
	for cycle: int in 3:
		var slice: PackedStringArray = seen.slice(cycle * 4, cycle * 4 + 4)
		slice.sort()
		assert_eq(slice, PackedStringArray(["a", "b", "c", "d"]), "cycle %d" % cycle)


func test_a_slot_nothing_matches_stays_empty() -> void:
	var played: WireMatch = _played(SEED, 5)
	var book: NewsBook = NewsBook.new()
	var never: CompanyNews = CompanyNews.new()
	never.id = &"never"
	never.company_id = &"stryker"
	never.moves = NewsBands.bit(NewsBands.Move.CRASH)
	never.requires = [&"never_shown"] as Array[StringName]
	never.text = "never"
	book.company_news.append(never)
	_rechoose(played.state, _with_news(played.library, book))
	for year: int in range(1, 6):
		var news: YearNews = NewsSelector.news_for(played.state, year)
		assert_true(news.company_news.is_empty(), "year %d" % year)
		assert_true(news.industry_reports.is_empty())
		var round: WhisperRound = NewsSelector.whispers_for(played.state, year)
		assert_true(round == null or round.lines.is_empty(), "heard after year %d" % year)
		assert_true(news.chatter.is_empty())
		assert_false(news.earnings.is_empty(), "the reports need no lines (D215)")
		assert_false(news.industry_years.is_empty())
		assert_false(news.industry_outlooks.is_empty())


func test_a_line_for_this_industry_beats_a_general_one() -> void:
	var played: WireMatch = _played(SEED, 4)
	var book: NewsBook = NewsBook.new()
	var general: IndustryReport = IndustryReport.new()
	general.id = &"any_industry"
	general.text = "ANY {industry}"
	book.industry_reports.append(general)
	var energy: IndustryReport = IndustryReport.new()
	energy.id = &"energy_only"
	energy.industry_id = &"energy"
	energy.text = "ENERGY"
	book.industry_reports.append(energy)
	_rechoose(played.state, _with_news(played.library, book))
	for year: int in range(1, 5):
		var news: YearNews = NewsSelector.news_for(played.state, year)
		assert_eq(news.industry_reports[&"energy"], "ENERGY")
		assert_eq(news.industry_reports[&"food"], "ANY Food", "the token is filled in")


## D215: every company with an earnings season gets its EARNINGS report every
## year, naming it, its revenue change and its regime.
func test_every_company_gets_an_earnings_report_naming_its_numbers() -> void:
	var played: WireMatch = _played()
	var state: GameState = played.state
	var failed: int = 0
	for year: int in range(1, YEARS + 1):
		var news: YearNews = NewsSelector.news_for(state, year)
		var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
		for company_id: StringName in result.regimes:
			if not result.companies_after.has(company_id):
				continue
			var after: CompanyState = result.companies_after[company_id]
			var name: String = state.stalk_by_id(company_id).definition.display_name
			var price_before: int = 0
			if result.ledger_for(company_id) != null:
				price_before = result.ledger_for(company_id).price_before
			var growth: float = NewsSelector.expected_growth(
				result.regimes[company_id],
				state.market.company_by_id(company_id).profile.payout_policy_percent,
				state.settings.max_years,
				price_before,
			)
			# D405: a company that failed this year gets the one sentence instead.
			if result.bankrupt_ids().has(company_id):
				assert_eq(news.earnings.get(company_id, ""), "%s has gone bankrupt." % name)
				failed += 1
				continue
			var expected: String = ReportWriter.earnings_sentence(
				name, after.revenue_growth_percent, news.earnings_surprise[company_id], result.regimes[company_id], growth)
			assert_string_contains(expected, "(%s)" % ReportWriter.signed_percent(growth))
			assert_eq(news.earnings.get(company_id, ""), expected, "%s in year %d" % [company_id, year])
			assert_true(expected.begins_with(ReportWriter.possessive(name) + " revenue "), expected)
	assert_gt(failed, 0, "set-up: some company failed in this match")


## D215: the reports' wording, word for word.
func test_the_report_writer_says_what_happened_in_plain_words() -> void:
	assert_eq(ReportWriter.earnings_sentence("Mafia HUD Scam", -14.4, NewsBands.Surprise.MUCH_WORSE, EarningsRegime.Value.DISTRESS, -3.4),
		"Mafia HUD Scam's revenue fell 14%, far worse than expected (-3%). The company is in distress and losing revenue.")
	assert_eq(ReportWriter.earnings_sentence("Easy Breezy Airways", 8.6, NewsBands.Surprise.BETTER, EarningsRegime.Value.GROWTH, 4.5),
		"Easy Breezy Airways' revenue rose 9%, better than expected (+5%). The company is growing.")
	assert_eq(ReportWriter.earnings_sentence("BoobTube", 0.4, NewsBands.Surprise.AS_EXPECTED, EarningsRegime.Value.STEADY, 0.2),
		"BoobTube's revenue held steady, as expected (0%). The company is steady.")
	assert_eq(ReportWriter.signed_percent(-24.6), "-25%")
	assert_eq(ReportWriter.signed_percent(-0.4), "0%", "no minus sign on a rounded nothing")
	assert_eq(ReportWriter.year_sentence("Consumer Goods", NewsBands.Move.DOWN, NewsBands.Surprise.WORSE, NewsBands.Move.CRASH),
		"Consumer Goods fell again, worse than expected.", "a crash then a fall is the same way")
	assert_eq(ReportWriter.year_sentence("Energy", NewsBands.Move.UP, NewsBands.Surprise.BETTER, NewsBands.Move.ANY),
		"Energy rose, better than expected.", "no again without a last year")
	assert_eq(ReportWriter.year_sentence("Food", NewsBands.Move.FLAT, NewsBands.Surprise.AS_EXPECTED, NewsBands.Move.UP),
		"Food held steady, as expected.")
	assert_eq(ReportWriter.outlook_sentence(NewsBands.Move.SURGE), "Expected to surge next year.")
	for move: NewsBands.Move in [NewsBands.Move.CRASH, NewsBands.Move.DOWN, NewsBands.Move.FLAT, NewsBands.Move.UP, NewsBands.Move.SURGE]:
		for surprise: NewsBands.Surprise in [NewsBands.Surprise.MUCH_WORSE, NewsBands.Surprise.WORSE, NewsBands.Surprise.AS_EXPECTED, NewsBands.Surprise.BETTER, NewsBands.Surprise.MUCH_BETTER]:
			assert_false(ReportWriter.year_sentence("X", move, surprise, NewsBands.Move.ANY).is_empty())
		assert_false(ReportWriter.outlook_sentence(move).is_empty())
	for regime: EarningsRegime.Value in EarningsRegime.ALL:
		assert_true(ReportWriter.earnings_sentence("X", 1.0, NewsBands.Surprise.AS_EXPECTED, regime, 1.0).ends_with("."))


# ------------------------------------------------------------- whispers

## Every round of a played match, from the start to the last year with one.
func _rounds(state: GameState) -> Array[WhisperRound]:
	return NewsSelector.whisper_history(state)


func _whisper(id: String, about: NewsBands.Subject, outcome: NewsBands.Outlook, subject: StringName, text: String) -> Whisper:
	var line: Whisper = Whisper.new()
	line.id = StringName(id)
	line.about = about
	line.outcomes = NewsBands.bit(outcome)
	line.subject = subject
	line.text = text
	return line


## Each source tells the true outcome, one band off and further off as often as
## design §8.4's table says. 20,000 seeded draws per source, within 2 points.
## Truths other than HOLDS, which has no exact band to tell (D364).
func test_each_source_bends_the_truth_as_often_as_its_odds_say() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(77)
	var truths: Array[NewsBands.Outlook] = WhisperRules.OUTCOMES.duplicate()
	truths.erase(NewsBands.Outlook.HOLDS)
	for source: WhisperRules.Source in WhisperRules.ALL_SOURCES:
		var tally: Array[int] = [0, 0, 0]
		var draws: int = 20000
		for index: int in draws:
			var truth: NewsBands.Outlook = truths[index % truths.size()]
			var said: NewsBands.Outlook = WhisperRules.distort(truth, source, rng)
			tally[mini(WhisperRules.distance(said, truth), 2)] += 1
		var odds: Vector2i = WhisperRules.ODDS[source]
		var name: String = WhisperRules.SOURCE_NAMES[source]
		assert_almost_eq(tally[0] * 100.0 / draws, float(odds.x), 2.0, "%s true" % name)
		assert_almost_eq(tally[1] * 100.0 / draws, float(odds.y), 2.0, "%s one off" % name)
		assert_almost_eq(tally[2] * 100.0 / draws, float(100 - odds.x - odds.y), 2.0, "%s further" % name)
	# Rock Solid is never two bands out.
	for index: int in 5000:
		var said: NewsBands.Outlook = WhisperRules.distort(NewsBands.Outlook.HOLDS, WhisperRules.Source.ROCK_SOLID, rng)
		assert_true(WhisperRules.distance(said, NewsBands.Outlook.HOLDS) <= 1)


## D364: a whisper never says HOLDS, whatever the truth and the source.
## When the truth is HOLDS it is always wrong: one band off, or two for a
## source that rolls further off.
func test_a_whisper_never_says_holds() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(11)
	var seen: Dictionary[NewsBands.Outlook, bool] = {}
	for source: WhisperRules.Source in WhisperRules.ALL_SOURCES:
		for index: int in 2000:
			var truth: NewsBands.Outlook = WhisperRules.OUTCOMES[index % WhisperRules.OUTCOMES.size()]
			var said: NewsBands.Outlook = WhisperRules.distort(truth, source, rng)
			assert_ne(said, NewsBands.Outlook.HOLDS, "%s told holds" % WhisperRules.SOURCE_NAMES[source])
			if truth == NewsBands.Outlook.HOLDS:
				seen[said] = true
	assert_eq(seen.size(), 4, "a flat year is told as each of the other four")
	for index: int in 2000:
		var said: NewsBands.Outlook = WhisperRules.distort(NewsBands.Outlook.HOLDS, WhisperRules.Source.ROCK_SOLID, rng)
		assert_true(said in [NewsBands.Outlook.FALLS, NewsBands.Outlook.RISES], "Rock Solid is one band off")


## One band off from an end can only go one way; two off picks among those far
## enough away.
func test_a_bent_outcome_stays_on_the_scale() -> void:
	var rng: RandomNumberGenerator = StalksFixture.rng(3)
	var seen_far: Dictionary[NewsBands.Outlook, bool] = {}
	for index: int in 3000:
		var near: NewsBands.Outlook = WhisperRules.distort(NewsBands.Outlook.RISES_SHARPLY, WhisperRules.Source.ROCK_SOLID, rng)
		assert_true(near in [NewsBands.Outlook.RISES_SHARPLY, NewsBands.Outlook.RISES])
		var said: NewsBands.Outlook = WhisperRules.distort(NewsBands.Outlook.HOLDS, WhisperRules.Source.GOSSIP, rng)
		if WhisperRules.distance(said, NewsBands.Outlook.HOLDS) >= 2:
			seen_far[said] = true
	assert_eq(seen_far.size(), 2, "both ends, and nothing else")
	assert_true(seen_far.has(NewsBands.Outlook.FALLS_SHARPLY) and seen_far.has(NewsBands.Outlook.RISES_SHARPLY))


## The draws a year uses are the ones kept for it the year before, and the
## first year's are made when the match is opened (D205).
func test_next_years_draws_are_kept_and_then_used() -> void:
	var played: WireMatch = WireMatch.start(SEED, 3, 12)
	assert_not_null(played.state.market.next_draws, "drawn before year 1")
	for _year: int in 12:
		var kept: KeptDraws = played.state.market.next_draws.copy()
		var result: EarningsYearResult = WireMatch.play_year(played.authority)
		assert_eq(result.industry_rolls, kept.industry_rolls, "year %d industries" % result.year)
		assert_eq(result.regimes, kept.regimes, "year %d regimes" % result.year)
		assert_eq(result.growth_rolls, kept.growth_rolls, "year %d growth" % result.year)
	assert_not_null(played.state.market.next_draws, "the final year keeps the settling year's draws (D219)")
	WireMatch.play_year(played.authority)
	assert_true(played.state.is_over)
	assert_null(played.state.market.next_draws, "nothing is drawn after the match is settled")


## Whispers are heard from the end of year 1, and at the end of the final year
## too, about the year that settles the match (D219).
## Nobody can trade in year 0, so there are no whispers then (D207).
func test_whispers_start_after_year_one_and_run_to_the_final_year() -> void:
	var fresh: WireMatch = WireMatch.start(SEED, 3, 5, false, _content(_own_book()))
	assert_null(NewsSelector.latest_whispers(fresh.state), "none in year 0")
	assert_eq(_rounds(fresh.state).size(), 0)
	fresh.play(1)
	var first: WhisperRound = NewsSelector.latest_whispers(fresh.state)
	assert_not_null(first)
	assert_eq(first.year, 1)
	assert_eq(first.about_year(), 2)
	# A squeeze or crash whisper may come on top (D218), so the ordinary ones
	# are counted: the shared round's, and no player's own.
	assert_eq(_ordinary(first).size(), NewsSelector.SHARED_WHISPERS_PER_YEAR, "the shared round alone")
	for line: WhisperRound.Line in first.lines:
		assert_eq(line.heard_by, &"", "no player named")
	assert_false(first.is_settled(fresh.state))
	fresh.play(4)
	assert_not_null(NewsSelector.whispers_for(fresh.state, 5), "the final year has whispers: year 6 settles the match (D219)")
	assert_null(NewsSelector.whispers_for(fresh.state, 0))
	assert_eq(_rounds(fresh.state).size(), 5, "rounds 1 to 5")
	assert_true(first.is_settled(fresh.state))


## The truth a whisper carries is next year's real outcome, worked out again
## here from the year's record (D249): a company's change in value - fair value
## times shares - from the end of the year it was heard to the end of the next,
## an industry's performance next year; and the band each falls in.
func test_a_whispers_truth_is_what_next_year_brought() -> void:
	var played: WireMatch = _played()
	var state: GameState = played.state
	var companies: int = 0
	var industries: int = 0
	var bands: Dictionary[NewsBands.Outlook, int] = {}
	for round: WhisperRound in _rounds(state):
		var next: EarningsYearResult = MarketReadouts.result_for_year(state, round.about_year())
		if next == null:
			continue  # the final year's round, about the settling year, not played here
		assert_true(round.lines.size() <= NewsSelector.SHARED_WHISPERS_PER_YEAR + 1, "the shared whisper, and a squeeze whisper on top")
		var subjects: Dictionary[StringName, bool] = {}
		for line: WhisperRound.Line in round.lines:
			assert_false(subjects.has(line.subject), "two whispers about one subject")
			subjects[line.subject] = true
			if line.is_about_squeeze():
				continue
			var change: float = 0.0
			var expected: NewsBands.Outlook
			if line.about == NewsBands.Subject.INDUSTRY:
				industries += 1
				change = next.industry_performance[line.subject]
				expected = WhisperRules.band_for(change, WhisperRules.INDUSTRY_EDGES)
				# The words need not name the industry: "There's no more oil" is
				# fine as written, because resting the mouse on any whisper says
				# in plain words what it is about (D319).
				var industry_name: String = state.market.industry_by_id(line.subject).definition.display_name
				assert_true(
					WhisperRow.plain_claim(line, state).begins_with(industry_name),
					"the tooltip names the industry: %s" % line.text,
				)
			else:
				var after: CompanyState = next.companies_after[line.subject]
				if after.price <= 0:
					continue  # failed next year: no fair value is left to compare
				companies += 1
				var now: CompanyState = MarketReadouts.company_in_year(state, line.subject, round.year)
				change = (after.fair_value * after.shares_outstanding) / (now.fair_value * now.shares_outstanding) * 100.0 - 100.0
				expected = WhisperRules.band_for(change, WhisperRules.COMPANY_EDGES)
				assert_true(line.text.contains(state.stalk_by_id(line.subject).definition.display_name))
			assert_almost_eq(line.change_percent, change, 0.001, "%s heard in year %d" % [line.subject, round.year])
			assert_eq(line.truth, expected, "%s heard in year %d" % [line.subject, round.year])
			bands[expected] = bands.get(expected, 0) + 1
	assert_gt(companies, 0)
	assert_gt(industries, 0)
	assert_gte(bands.size(), 4, "the bands all come up")


## D249: the bands' edges, inclusive at the HOLDS side as the move bands are.
func test_a_whispers_band_edges() -> void:
	var edges: Vector2 = WhisperRules.COMPANY_EDGES
	assert_eq(WhisperRules.band_for(-20.0, edges), NewsBands.Outlook.FALLS_SHARPLY)
	assert_eq(WhisperRules.band_for(-19.9, edges), NewsBands.Outlook.FALLS)
	assert_eq(WhisperRules.band_for(-5.0, edges), NewsBands.Outlook.HOLDS)
	assert_eq(WhisperRules.band_for(5.0, edges), NewsBands.Outlook.HOLDS)
	assert_eq(WhisperRules.band_for(5.1, edges), NewsBands.Outlook.RISES)
	assert_eq(WhisperRules.band_for(20.0, edges), NewsBands.Outlook.RISES_SHARPLY)
	assert_eq(WhisperRules.band_for(-10.0, WhisperRules.INDUSTRY_EDGES), NewsBands.Outlook.FALLS_SHARPLY)
	assert_eq(WhisperRules.band_for(3.0, WhisperRules.INDUSTRY_EDGES), NewsBands.Outlook.HOLDS)
	assert_eq(WhisperRules.band_for(9.0, WhisperRules.INDUSTRY_EDGES), NewsBands.Outlook.RISES)


## D249: working a whisper's truth out runs a copy, and leaves the company it
## copied exactly as it was.
func test_working_out_a_whispers_truth_changes_nothing() -> void:
	var played: WireMatch = _played_shipped(SEED, 6)
	var state: GameState = played.state
	var before: PackedStringArray = WireMatch.state_lines(state)
	var now: CompanyState = MarketReadouts.company_in_year(state, state.market.companies[0].id, 5)
	var record: String = str(now.fair_value) + str(now.profit) + str(now.regime)
	state.market.whisper_rounds.clear()
	state.market.personal_whisper_rounds.clear()
	for player: PlayerState in state.players:
		NewsSelector.whisper_history(state, player.id)
	assert_eq(str(now.fair_value) + str(now.profit) + str(now.regime), record)
	assert_eq(WireMatch.first_difference(before, WireMatch.state_lines(state)), "")


## A match whose one SHORT trader is 400 shares short of stryker, one year in.
func _shorted_year_one(library: ContentLibrary, seed_value: int) -> GameState:
	var state: GameState = EarningsMarket.new_game_state(library, StalksFixture.make_settings(10))
	state.players.append(PlayerState.new(&"p0", "P0", 10000))
	var trader: NpcTraderDefinition = NpcTraderDefinition.new()
	trader.id = &"short_x"
	trader.display_name = "NPC NAME: test"
	trader.strategy = NpcStrategy.Value.SHORT
	trader.starting_cash = 8000
	trader.conviction = 45
	state.market.desk = NpcDesk.from_definitions([trader] as Array[NpcTraderDefinition])
	state.market.desk.traders[0].set_short(&"stryker", 400)
	EarningsYearResolver.new(library.short_squeeze).advance_year(state, StalksFixture.rng(seed_value))
	return state


## D214: a flagged company makes a squeeze whisper and a squeezed one a crash
## whisper, always Questionable; next year says whether it happened. D218: it
## comes on top of the two ordinary whispers, not in place of one.
func test_squeeze_and_crash_whispers_come_on_top_of_the_two_from_a_questionable_source() -> void:
	var library: ContentLibrary = _library()
	var seen: Dictionary[NewsBands.Subject, int] = {}
	var held: int = 0
	for seed_value: int in 80:
		var state: GameState = _shorted_year_one(library, seed_value)
		var kind: NewsBands.Subject = NewsBands.Subject.CRASH
		var subject: StringName = NewsSelector.squeezed_at_end_of(state, 1)
		if not subject.is_empty():
			var crash_heard: bool = false
			for line: WhisperRound.Line in NewsSelector.whispers_for(state, 1).lines:
				crash_heard = crash_heard or line.about == NewsBands.Subject.CRASH
			if not crash_heard:
				# D220: the crash whisper is heard only as often as the end is likely.
				held += 1
				continue
		if subject.is_empty():
			# Not squeezed: short stryker again at the year's end, as a desk might.
			state.market.desk.traders[0].set_short(&"stryker", 400)
			state.market.whisper_rounds.clear()
			var flagged: Array[StringName] = NewsSelector.flagged_at_end_of(state, 1)
			if flagged.is_empty():
				continue
			kind = NewsBands.Subject.SQUEEZE
			subject = flagged[0]
		var round: WhisperRound = NewsSelector.whispers_for(state, 1)
		assert_eq(round.lines.size(), NewsSelector.SHARED_WHISPERS_PER_YEAR + 1, "seed %d" % seed_value)
		var special: Array[WhisperRound.Line] = []
		for line: WhisperRound.Line in round.lines:
			if line.is_about_squeeze():
				special.append(line)
			else:
				assert_ne(line.subject, subject, "the other whisper is about something else")
		assert_eq(special.size(), 1, "seed %d: one squeeze or crash whisper" % seed_value)
		if special.size() != 1:
			continue
		var heard: WhisperRound.Line = special[0]
		assert_eq(heard.about, kind, "seed %d" % seed_value)
		assert_eq(heard.subject, subject)
		assert_eq(heard.source, WhisperRules.Source.QUESTIONABLE)
		assert_true(heard.text.contains(state.stalk_by_id(subject).definition.display_name), heard.text)
		seen[kind] = seen.get(kind, 0) + 1

		EarningsYearResolver.new(library.short_squeeze).advance_year(state, StalksFixture.rng(seed_value + 1000))
		var next: EarningsYearResult = MarketReadouts.result_for_year(state, 2)
		var happened: bool = next.squeeze_target() == subject
		if kind == NewsBands.Subject.CRASH:
			happened = next.squeeze_moves.get(subject, 0) < 0
		assert_eq(NewsSelector.squeeze_whisper_came_true(state, round, heard), happened, "seed %d" % seed_value)
	assert_gt(seen.get(NewsBands.Subject.SQUEEZE, 0), 0, "some seed left stryker flagged")
	assert_gt(seen.get(NewsBands.Subject.CRASH, 0), 0, "some seed made a crash whisper")
	assert_gt(held, 0, "and some squeezed seed did not")


## D220: the crash whisper is heard as often as the squeeze would end next
## year - a roll of 1-100 at most the end chance for the squeezed company's
## fuel left at the year's end and that year's mood. One squeezed year is
## found by searching seeds; its record's fuel and mood are then set to five
## cases whose chances are written out here (D220's formula: 15 + 70% of the
## shorts covered, 10 more after a bear year or fewer after a bull one,
## within 5-95). Every roll over a fixed run of seeds is checked against its
## chance, so `<` for `<=`, the wrong company's fuel or the wrong year's mood
## fails, and the rate heard is the chance.
func test_the_crash_whisper_is_heard_as_often_as_the_squeeze_would_end() -> void:
	var library: ContentLibrary = _library()
	var state: GameState = null
	for seed_value: int in 80:
		var candidate: GameState = _shorted_year_one(library, seed_value)
		if not NewsSelector.squeezed_at_end_of(candidate, 1).is_empty():
			state = candidate
			break
	assert_not_null(state, "some seed squeezed stryker in year 1")
	if state == null:
		return
	var subject: StringName = NewsSelector.squeezed_at_end_of(state, 1)
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, 1)
	var record: CompanyState = result.companies_after[subject]
	# The live company is left at another fuel, so reading it instead of the
	# year's record gives another chance.
	state.market.company_by_id(subject).squeeze_remaining_percent = 50
	var bull: MarketMood.Value = MarketMood.Value.BULL
	var bear: MarketMood.Value = MarketMood.Value.BEAR
	# [fuel left %, the year's mood, the chance in %]
	var cases: Array[Array] = [[100, bull, 5], [70, bull, 26], [70, bear, 46], [30, bull, 54], [0, bear, 95]]
	const ROLLS: int = 1000
	for case: Array in cases:
		record.squeeze_remaining_percent = case[0]
		result.mood = case[1]
		var chance: int = case[2]
		var label: String = "fuel %d%%, %s" % [case[0], MarketMood.Value.keys()[case[1]]]
		var heard: int = 0
		var wrong: int = 0
		var first_wrong: String = ""
		var at_the_edge: int = 0
		for roll_seed: int in ROLLS:
			var roll: int = StalksFixture.rng(roll_seed).randi_range(1, 100)
			var said: StringName = NewsSelector.crash_whisper_subject(state, 1, StalksFixture.rng(roll_seed))
			var expected: StringName = &""
			if roll <= chance:
				expected = subject
			if roll == chance:
				at_the_edge += 1
			if said == subject:
				heard += 1
			if said != expected:
				wrong += 1
				if first_wrong.is_empty():
					first_wrong = "roll %d heard %s" % [roll, said]
		assert_eq(wrong, 0, "%s: every roll at most %d heard, none above (%s)" % [label, chance, first_wrong])
		assert_gt(at_the_edge, 0, "%s: some roll landed on the chance itself" % label)
		assert_almost_eq(float(heard) * 100.0 / float(ROLLS), float(chance), 4.0, label)


## The line heard is one written for the outcome its source told, never for
## the truth when they differ.
func test_the_line_heard_is_written_for_what_the_source_told() -> void:
	var played: WireMatch = _played()
	var by_id: Dictionary[StringName, Whisper] = {}
	for line: Whisper in played.state.market.news.whispers:
		by_id[line.id] = line
	var bent: int = 0
	for round: WhisperRound in _rounds(played.state):
		for line: WhisperRound.Line in round.lines:
			assert_true(NewsBands.fits(by_id[line.id].outcomes, line.said))
			assert_eq(by_id[line.id].about, line.about)
			if line.said != line.truth:
				bent += 1
	assert_gt(bent, 0, "some whispers are wrong")


## A round's subject is drawn before any line is, so adding lines written for
## one company does not change which subjects come up: the company whispered
## about first with the general lines is whispered about again here. (The
## same book plays the match and is chosen from again, with those lines added,
## so the squeeze whisper ahead of the subject draws the same.)
func test_a_whisper_written_for_one_subject_beats_a_general_one() -> void:
	var book: NewsBook = _own_book()
	var played: WireMatch = _played_on(_content(book), SEED, 20)
	var chosen: StringName = &""
	for round: WhisperRound in _rounds(played.state):
		for line: WhisperRound.Line in round.lines:
			if chosen.is_empty() and line.about == NewsBands.Subject.COMPANY:
				chosen = line.subject
	assert_ne(chosen, &"", "a company is whispered about")
	for outcome: NewsBands.Outlook in WhisperRules.OUTCOMES:
		book.whispers.append(_whisper("ss_%d" % outcome, NewsBands.Subject.COMPANY, outcome, chosen, "ONE COMPANY ONLY"))
	_rechoose(played.state, _with_news(played.library, book))
	var own: int = 0
	for round: WhisperRound in _rounds(played.state):
		for line: WhisperRound.Line in round.lines:
			if line.is_about_squeeze():
				continue
			if line.subject == chosen:
				own += 1
				assert_eq(line.text, "ONE COMPANY ONLY")
			elif line.about == NewsBands.Subject.COMPANY:
				assert_eq(line.text, "ANY %s" % played.state.stalk_by_id(line.subject).definition.display_name)
			else:
				assert_true(line.text.begins_with("IND "))
	assert_gt(own, 0)


# -------------------------------------------- more than one move (D242)

func test_a_set_of_bands_fits_each_band_ticked_and_none_means_any() -> void:
	var crash_or_down: int = NewsBands.bit(NewsBands.Move.CRASH) | NewsBands.bit(NewsBands.Move.DOWN)
	assert_eq(crash_or_down, 3)
	assert_true(NewsBands.fits(crash_or_down, NewsBands.Move.CRASH))
	assert_true(NewsBands.fits(crash_or_down, NewsBands.Move.DOWN))
	assert_false(NewsBands.fits(crash_or_down, NewsBands.Move.FLAT))
	assert_false(NewsBands.fits(crash_or_down, NewsBands.Move.SURGE))
	for move: NewsBands.Move in [NewsBands.Move.CRASH, NewsBands.Move.FLAT, NewsBands.Move.SURGE]:
		assert_true(NewsBands.fits(0, move), "none ticked is any")
		assert_true(NewsBands.fits(31, move), "all five ticked is any")
	assert_eq(NewsBands.bands_in(crash_or_down), [NewsBands.Move.CRASH, NewsBands.Move.DOWN] as Array[int])
	assert_eq(NewsBands.bit(NewsBands.Move.ANY), 0)
	assert_eq(NewsBands.bit(NewsBands.Outlook.RISES_SHARPLY), 16)


## The shipped books were converted from one move to a set of moves; each
## kept its one move, as one bit, so every match draws what it drew before.
## Lines may tick several moves (D242), and the owner's do, so only the
## whispers' rule is checked: a company or industry whisper means at least one
## outcome, a squeeze or crash whisper none. (This test once also required
## every news line to tick at most one move, to check the D242 conversion;
## that stopped being true the moment lines were written for several.)
func test_every_shipped_whisper_has_outcomes_only_if_it_is_about_a_subject() -> void:
	var news: NewsContent = _library().news
	for line: Whisper in news.whispers:
		var count: int = NewsBands.bands_in(line.outcomes).size()
		if line.about == NewsBands.Subject.COMPANY or line.about == NewsBands.Subject.INDUSTRY:
			assert_gte(count, 1, "%s" % line.id)
		else:
			assert_eq(count, 0, "%s: a squeeze or crash whisper has no outcome" % line.id)


func test_company_news_with_two_moves_is_drawn_in_a_year_of_either() -> void:
	var played: WireMatch = _played(SEED, 12)
	var book: NewsBook = NewsBook.new()
	var falling: CompanyNews = CompanyNews.new()
	falling.id = &"falling"
	falling.moves = NewsBands.bit(NewsBands.Move.CRASH) | NewsBands.bit(NewsBands.Move.DOWN)
	falling.text = "FALLING"
	book.company_news.append(falling)
	var other: CompanyNews = CompanyNews.new()
	other.id = &"other"
	other.moves = NewsBands.bit(NewsBands.Move.FLAT) | NewsBands.bit(NewsBands.Move.UP) | NewsBands.bit(NewsBands.Move.SURGE)
	other.text = "OTHER"
	book.company_news.append(other)
	_rechoose(played.state, _with_news(played.library, book))
	var fell: int = 0
	for year: int in range(1, 13):
		var news: YearNews = NewsSelector.news_for(played.state, year)
		var result: EarningsYearResult = MarketReadouts.result_for_year(played.state, year)
		for company_id: StringName in news.company_news:
			var move: NewsBands.Move = NewsSelector.company_move_band(NewsSelector.company_move_percent(result, company_id))
			var falling_year: bool = move == NewsBands.Move.CRASH or move == NewsBands.Move.DOWN
			if falling_year:
				fell += 1
				assert_eq(news.company_news[company_id], "FALLING", "year %d %s" % [year, company_id])
			else:
				assert_eq(news.company_news[company_id], "OTHER", "year %d %s" % [year, company_id])
	assert_gt(fell, 0, "some company fell")


func test_a_whisper_with_two_outcomes_is_heard_for_either() -> void:
	var played: WireMatch = _played(SEED, 20)
	var book: NewsBook = NewsBook.new()
	var bad: int = NewsBands.bit(NewsBands.Outlook.FALLS_SHARPLY) | NewsBands.bit(NewsBands.Outlook.FALLS)
	var rest: int = NewsBands.bit(NewsBands.Outlook.HOLDS) | NewsBands.bit(NewsBands.Outlook.RISES) | NewsBands.bit(NewsBands.Outlook.RISES_SHARPLY)
	for about: NewsBands.Subject in [NewsBands.Subject.COMPANY, NewsBands.Subject.INDUSTRY]:
		var bad_line: Whisper = _whisper("bad_%d" % about, about, NewsBands.Outlook.ANY, &"", "BAD")
		bad_line.outcomes = bad
		book.whispers.append(bad_line)
		var rest_line: Whisper = _whisper("rest_%d" % about, about, NewsBands.Outlook.ANY, &"", "REST")
		rest_line.outcomes = rest
		book.whispers.append(rest_line)
	_rechoose(played.state, _with_news(played.library, book))
	var heard_bad: int = 0
	var heard: int = 0
	for round: WhisperRound in NewsSelector.whisper_history(played.state, &"p0"):
		for line: WhisperRound.Line in round.lines:
			heard += 1
			if line.said == NewsBands.Outlook.FALLS_SHARPLY or line.said == NewsBands.Outlook.FALLS:
				heard_bad += 1
				assert_eq(line.text, "BAD")
			else:
				assert_eq(line.text, "REST")
	assert_gt(heard_bad, 0)
	assert_eq(heard, 2 * _rounds(played.state).size(), "every slot found a line: the shared one and p0's own")


func test_market_news_with_two_moves_is_drawn_in_a_year_of_either() -> void:
	var played: WireMatch = _played(SEED, 6)
	var state: GameState = played.state
	var this_year: MovesBeforeNews = MovesBeforeNews.of_index_move(5.0)
	var last: NewsBands.Move = NewsSelector.market_move_band(this_year.index_move_percent)
	var other: NewsBands.Move = NewsBands.Move.SURGE
	var fits: MarketNews = MarketNews.new()
	fits.id = &"fits"
	fits.headline = "FITS"
	fits.moves = NewsBands.bit(last) | NewsBands.bit(other)
	var misses: MarketNews = MarketNews.new()
	misses.id = &"misses"
	misses.headline = "MISSES"
	misses.moves = NewsBands.bit(other)
	var book: NewsBook = NewsBook.new()
	book.market_news.append(fits)
	book.market_news.append(misses)
	state.market.news = NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	var drawn: MarketNews = MarketNewsRules.draw(state, {} as Dictionary[StringName, int], rng, this_year)
	assert_not_null(drawn)
	assert_eq(drawn.id, &"fits")


# ------------------------------------- any company of one industry (D243)

## The ids of the companies in `industry`.
func _companies_of(state: GameState, industry: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for company: CompanyState in state.market.companies:
		if company.profile.industry == industry:
			ids.append(company.id)
	return ids


func test_company_news_for_an_industry_beats_any_company_and_loses_to_its_own() -> void:
	var played: WireMatch = _played(SEED, 6)
	var energy: Array[StringName] = _companies_of(played.state, &"energy")
	assert_gt(energy.size(), 1, "the test needs two energy companies")
	var book: NewsBook = NewsBook.new()
	var general: CompanyNews = CompanyNews.new()
	general.id = &"general"
	general.text = "ANY"
	book.company_news.append(general)
	var of_energy: CompanyNews = CompanyNews.new()
	of_energy.id = &"of_energy"
	of_energy.industry_id = &"energy"
	of_energy.text = "ENERGY {company}"
	book.company_news.append(of_energy)
	var own: CompanyNews = CompanyNews.new()
	own.id = &"own"
	own.company_id = energy[0]
	own.text = "OWN"
	book.company_news.append(own)
	_rechoose(played.state, _with_news(played.library, book))
	for year: int in range(1, 7):
		var news: YearNews = NewsSelector.news_for(played.state, year)
		for company_id: StringName in news.company_news:
			var text: String = news.company_news[company_id]
			if company_id == energy[0]:
				assert_eq(text, "OWN", "year %d: its own line first" % year)
			elif energy.has(company_id):
				assert_eq(text, "ENERGY %s" % played.state.stalk_by_id(company_id).definition.display_name, "year %d" % year)
			else:
				assert_eq(text, "ANY", "year %d %s: not an energy company" % [year, company_id])


func test_a_whisper_for_any_company_of_an_industry_is_said_only_of_its_companies() -> void:
	var played: WireMatch = _played(SEED, 20)
	var energy: Array[StringName] = _companies_of(played.state, &"energy")
	var book: NewsBook = NewsBook.new()
	for outcome: NewsBands.Outlook in WhisperRules.OUTCOMES:
		book.whispers.append(_whisper("general_%d" % outcome, NewsBands.Subject.COMPANY, outcome, &"", "ANY"))
		var of_energy: Whisper = _whisper("energy_%d" % outcome, NewsBands.Subject.COMPANY, outcome, &"", "ENERGY")
		of_energy.subject_industry = &"energy"
		book.whispers.append(of_energy)
		book.whispers.append(_whisper("ind_%d" % outcome, NewsBands.Subject.INDUSTRY, outcome, &"", "IND"))
	_rechoose(played.state, _with_news(played.library, book))
	var heard_energy: int = 0
	for round: WhisperRound in _rounds(played.state):
		for line: WhisperRound.Line in round.lines:
			if line.about != NewsBands.Subject.COMPANY:
				continue
			if energy.has(line.subject):
				heard_energy += 1
				assert_eq(line.text, "ENERGY")
			else:
				assert_eq(line.text, "ANY")
	assert_gt(heard_energy, 0, "an energy company was whispered about")


func test_the_validator_checks_lines_for_any_company_of_an_industry() -> void:
	var library: ContentLibrary = _library()
	var book: NewsBook = NewsBook.new()
	var both: CompanyNews = CompanyNews.new()
	both.id = &"both"
	both.company_id = &"stryker"
	both.industry_id = &"energy"
	both.text = "x"
	book.company_news.append(both)
	var nowhere: CompanyNews = CompanyNews.new()
	nowhere.id = &"nowhere"
	nowhere.industry_id = &"energee"
	nowhere.text = "x"
	book.company_news.append(nowhere)
	var industry_whisper: Whisper = _whisper("iw", NewsBands.Subject.INDUSTRY, NewsBands.Outlook.FALLS, &"", "x")
	industry_whisper.subject_industry = &"energy"
	book.whispers.append(industry_whisper)
	var fine: Whisper = _whisper("fine", NewsBands.Subject.COMPANY, NewsBands.Outlook.FALLS, &"", "x")
	fine.subject_industry = &"energy"
	book.whispers.append(fine)
	_with_news(library, book)
	library.validate()
	assert_true(_has_error(library, "both names company stryker and any company of energy"))
	assert_true(_has_error(library, "nowhere is for any company of energee, which is not an industry"))
	assert_true(_has_error(library, "iw is an industry whisper"))
	assert_false(_has_error(library, "fine "), "a company whisper for any energy company is fine")


# --------------------------------------------------------------- chatter

func test_a_strategy_line_speaks_for_a_trader_with_none_and_fills_its_tokens() -> void:
	var played: WireMatch = _played(SEED, 5)
	var book: NewsBook = NewsBook.new()
	for situation: NpcTraderDefinition.Situation in NpcTraderDefinition.Situation.values():
		var line: NpcChatter = NpcChatter.new()
		line.id = StringName("value_%d" % situation)
		line.strategy = NpcStrategy.Value.VALUE
		line.situation = situation
		line.text = "{trader} on {company}"
		book.chatter.append(line)
	_rechoose(played.state, _with_news(played.library, book))
	var state: GameState = played.state
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, 5)
	var news: YearNews = NewsSelector.news_for(state, 5)
	for trader_id: StringName in result.desk.trader_ids:
		var trader: NpcTraderDefinition = state.market.desk.trader_by_id(trader_id).definition
		if trader.strategy != NpcStrategy.Value.VALUE:
			assert_false(news.chatter.has(trader_id))
			continue
		var target: StalkState = state.stalk_by_id(result.desk.targets[trader_id])
		var company_name: String = target.definition.display_name if target != null else ""
		assert_eq(news.chatter[trader_id], "%s on %s" % [trader.display_name, company_name])


# ---------------------------------------- shared and personal whispers (W1)

## The ordinary whispers of a round, the squeeze and crash whispers left out.
func _ordinary(round: WhisperRound) -> Array[WhisperRound.Line]:
	var lines: Array[WhisperRound.Line] = []
	for line: WhisperRound.Line in round.lines:
		if not line.is_about_squeeze():
			lines.append(line)
	return lines


## Design §8.5, D245: every player hears the shared whisper and one of their
## own, about something else, on top of any squeeze whisper.
func test_each_player_hears_the_shared_whisper_and_one_of_their_own() -> void:
	var played: WireMatch = _played(SEED, 12)
	var state: GameState = played.state
	for year: int in range(1, 12):
		var shared: WhisperRound = NewsSelector.whispers_for(state, year)
		assert_eq(_ordinary(shared).size(), NewsSelector.SHARED_WHISPERS_PER_YEAR, "year %d" % year)
		for player: PlayerState in state.players:
			var heard: WhisperRound = NewsSelector.whispers_for(state, year, player.id)
			var ordinary: Array[WhisperRound.Line] = _ordinary(heard)
			assert_eq(ordinary.size(), 2, "the shared whisper and their own, year %d" % year)
			assert_eq(heard.lines.size(), shared.lines.size() + 1)
			var subjects: Dictionary[StringName, bool] = {}
			for line: WhisperRound.Line in heard.lines:
				assert_false(subjects.has(line.subject), "their own is about something else")
				subjects[line.subject] = true
			for line: WhisperRound.Line in shared.lines:
				assert_true(line in heard.lines, "every shared whisper is heard by everyone")
			var own: WhisperRound = NewsSelector.personal_whispers_for(state, year, player.id)
			assert_eq(own.lines.size(), 1)
			assert_eq(own.lines[0].heard_by, player.id)
			assert_false(own.lines[0].is_about_squeeze())


## D245: the shared whisper is the first of the two whispers heard before W1,
## so a seed's shared whisper did not change.
func test_the_shared_whisper_is_the_old_first_whisper() -> void:
	var played: WireMatch = _played(SEED, 12)
	var state: GameState = played.state
	var counts: Dictionary[StringName, int] = {}
	for year: int in range(1, 12):
		var old: WhisperRound = NewsSelector.select_whispers(
			state, year, NewsSelector.draws_about(state, year + 1), counts,
			NewsSelector.shown_through(state, year - 1), 2,
			WhisperRules.ODDS, true, WhisperRules.SOURCE_WEIGHTS, NewsSelector.reputation_for_round(state, year),
		)
		var shared: WhisperRound = NewsSelector.whispers_for(state, year)
		assert_eq(shared.all_lines()[0], old.all_lines()[0], "year %d" % year)
		for id: StringName in shared.drawn:
			counts[id] = counts.get(id, 0) + 1


## D245: a personal whisper depends on the year, the draws and its player's
## id, and on nothing else: not on the order players are asked about, nor on
## who else is still in the match.
func test_a_personal_whisper_does_not_depend_on_the_other_players() -> void:
	var played: WireMatch = _played(SEED, 12)
	var state: GameState = played.state
	var before: PackedStringArray = []
	for round: WhisperRound in NewsSelector.whisper_history(state, &"p1"):
		before.append_array(round.all_lines())
	state.market.personal_whisper_rounds.clear()
	NewsSelector.whisper_history(state, &"p2")
	NewsSelector.whisper_history(state, &"p0")
	state.players.remove_at(2)
	state.players.remove_at(0)
	var after: PackedStringArray = []
	for round: WhisperRound in NewsSelector.whisper_history(state, &"p1"):
		after.append_array(round.all_lines())
	assert_eq(after, before)


## D245, D246: players hear different personal whispers, and the order of a
## round does not say which whisper is whose: each player's own comes first in
## some rounds and second in others.
func test_players_hear_different_whispers_in_an_order_that_tells_nothing() -> void:
	var played: WireMatch = _played()
	var state: GameState = played.state
	var differ: int = 0
	var places: Dictionary[int, int] = {}
	for year: int in range(1, YEARS):
		var mine: WhisperRound = NewsSelector.personal_whispers_for(state, year, &"p0")
		var yours: WhisperRound = NewsSelector.personal_whispers_for(state, year, &"p1")
		if mine.all_lines() != yours.all_lines():
			differ += 1
		places[mine.place] = places.get(mine.place, 0) + 1
		var heard: Array[WhisperRound.Line] = _ordinary(NewsSelector.whispers_for(state, year, &"p0"))
		assert_eq(heard[mine.place], mine.lines[0], "placed where its generator said, year %d" % year)
	assert_gt(differ, YEARS / 2, "two players mostly hear different personal whispers")
	assert_gt(places.get(0, 0), 0, "sometimes first")
	assert_gt(places.get(1, 0), 0, "sometimes second")


## Design §8.5: a player alone in a match hears both whispers too.
func test_a_lone_player_hears_both_whispers() -> void:
	var played: WireMatch = WireMatch.start(SEED, 1, 6)
	played.play(5)
	for year: int in range(1, 6):
		assert_eq(_ordinary(NewsSelector.whispers_for(played.state, year, &"p0")).size(), 2, "year %d" % year)


## D247: what a news line may require counts only the shared whispers, so
## the news every peer draws cannot depend on anyone's personal whisper.
func test_personal_whispers_never_change_the_news() -> void:
	var quiet: WireMatch = _played_shipped(SEED, 12)
	var reading: WireMatch = _played_shipped(SEED, 12)
	for player: PlayerState in reading.state.players:
		NewsSelector.whisper_history(reading.state, player.id)
	var a: PackedStringArray = []
	var b: PackedStringArray = []
	for year: int in range(1, 13):
		a.append_array(NewsSelector.news_for(quiet.state, year).all_lines())
		b.append_array(NewsSelector.news_for(reading.state, year).all_lines())
		a.append_array(NewsSelector.whispers_for(quiet.state, year).all_lines())
		b.append_array(NewsSelector.whispers_for(reading.state, year).all_lines())
	assert_eq(a, b)


# ------------------------------------------------------------ determinism

func test_the_same_match_makes_the_same_news() -> void:
	assert_eq(_all_news(_played_shipped().state), _all_news(_played_shipped().state))


func test_choosing_the_news_never_moves_the_match() -> void:
	var quiet: WireMatch = WireMatch.start(SEED, 3, YEARS)
	var reading: WireMatch = WireMatch.start(SEED, 3, YEARS)
	for _year: int in YEARS:
		WireMatch.play_year(quiet.authority)
		WireMatch.play_year(reading.authority)
		NewsSelector.latest(reading.state)
		NewsSelector.latest_whispers(reading.state)
		NewsSelector.latest_whispers(reading.state, &"p1")
	assert_eq(WireMatch.first_difference(WireMatch.state_lines(quiet.state), WireMatch.state_lines(reading.state)), "")


## A welcomed client, and so a rejoiner, works out the host's news year for
## year from the history it was sent; nothing about the news travels.
func test_a_welcomed_client_makes_the_hosts_news() -> void:
	var played: WireMatch = _played_shipped()
	var host_news: PackedStringArray = _all_news(played.state)
	var replica: GameState = GameState.new(GameSettings.new())
	var library: ContentLibrary = ContentLibrary.load_from()
	assert_eq(StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), library), "")
	assert_eq(StateSync.apply_history(replica, StateSync.encode_history(played.state), library), "")
	assert_eq(WireMatch.first_difference(host_news, _all_news(replica)), "")
	assert_gt(host_news.size(), YEARS * 20)


## A client that took the match over goes on making the news the departed host
## would have made.
func test_a_promoted_host_goes_on_making_the_same_news() -> void:
	var played: WireMatch = _played_shipped(SEED, 10)
	var replica: GameState = GameState.new(GameSettings.new())
	var library: ContentLibrary = ContentLibrary.load_from()
	StateSync.apply_state(replica, StateSync.encode_state(played.state, 0), library)
	StateSync.apply_history(replica, StateSync.encode_history(played.state), library)
	var opened: Dictionary = HostSession.take_over(
		StubTransport.new(), replica, MatchSetup.load_library(GameMode.Value.STALKLEHEADS),
		&"p1", played.authority.rng_state(),
	)
	assert_eq(String(opened["error"]), "", "take-over should succeed")
	var session: HostSession = opened["session"]
	autofree(session)
	var promoted: MatchAuthority = session._authority
	for _year: int in 10:
		WireMatch.play_year(played.authority)
		WireMatch.play_year(promoted)
	assert_eq(WireMatch.first_difference(_all_news(played.state), _all_news(replica)), "")


# ------------------------------------------------- required same year (D244)

## The id of the market news drawn in the most years of `state`, and those
## years: a leader that is drawn in some years and not others. The tests below
## play on `_own_book`, whose three market news lines share the years between
## them, so the busiest is drawn in several years and not in all.
func _busiest_market_news(state: GameState) -> Dictionary:
	var years_of: Dictionary[StringName, Array] = {}
	for result: YearResult in state.history:
		var earnings: EarningsYearResult = result as EarningsYearResult
		if earnings == null or earnings.year < 1 or earnings.market_news == null:
			continue
		var id: StringName = earnings.market_news.id
		if not years_of.has(id):
			years_of[id] = []
		years_of[id].append(earnings.year)
	var best: StringName = &""
	for id: StringName in years_of:
		if best.is_empty() or years_of[id].size() > years_of[best].size():
			best = id
	return {&"id": best, &"years": years_of.get(best, [])}


func test_a_same_year_follower_comes_every_year_its_leader_does_and_only_then() -> void:
	var played: WireMatch = _played()
	var busiest: Dictionary = _busiest_market_news(played.state)
	var leader: StringName = busiest[&"id"]
	var years: Array = busiest[&"years"]
	assert_gt(years.size(), 1, "the test needs a market news drawn in two years")
	assert_lt(years.size(), YEARS, "and not drawn in every year")
	var book: NewsBook = NewsBook.new()
	book.industry_reports.append(_energy_headline("own"))
	var follower: IndustryReport = _energy_headline("follower")
	follower.requires_same_year = [leader]
	book.industry_reports.append(follower)
	_rechoose(played.state, _with_news(played.library, book))
	for year: int in range(1, YEARS + 1):
		var news: YearNews = NewsSelector.news_for(played.state, year)
		if years.has(year):
			assert_eq(news.industry_reports[&"energy"], "follower", "year %d: drawn with its leader, ahead of the energy line" % year)
		else:
			assert_eq(news.industry_reports[&"energy"], "own", "year %d: never without its leader" % year)


func test_a_same_year_follower_whose_move_does_not_fit_is_skipped_that_year() -> void:
	var played: WireMatch = _played()
	var busiest: Dictionary = _busiest_market_news(played.state)
	var year: int = busiest[&"years"][0]
	var result: EarningsYearResult = MarketReadouts.result_for_year(played.state, year)
	var move: NewsBands.Move = NewsSelector.move_band(result.industry_performance[&"energy"])
	var book: NewsBook = NewsBook.new()
	book.industry_reports.append(_energy_headline("own"))
	var follower: IndustryReport = _energy_headline("follower")
	follower.requires_same_year = [busiest[&"id"]]
	follower.moves = 31 & ~NewsBands.bit(move)
	book.industry_reports.append(follower)
	_rechoose(played.state, _with_news(played.library, book))
	assert_eq(NewsSelector.news_for(played.state, year).industry_reports[&"energy"], "own",
		"its leader was drawn, but energy's move was not one it fits")


func test_an_any_company_follower_goes_to_its_market_news_target() -> void:
	var played: WireMatch = _played()
	var busiest: Dictionary = _busiest_market_news(played.state)
	var year: int = busiest[&"years"][0]
	var result: EarningsYearResult = MarketReadouts.result_for_year(played.state, year)
	var target: StringName = &""
	for company: CompanyState in played.state.market.companies:
		if result.regimes.has(company.id):
			target = company.id
			break
	var book: NewsBook = NewsBook.new()
	# A stand-in for the year's market news, with the same id, naming a target:
	# the selector reads a leader's target from the book.
	var stand_in: MarketNews = MarketNews.new()
	stand_in.id = busiest[&"id"]
	stand_in.headline = "x"
	stand_in.target_company = target
	book.market_news.append(stand_in)
	var general: CompanyNews = CompanyNews.new()
	general.id = &"general"
	general.text = "ANY"
	book.company_news.append(general)
	var follower: CompanyNews = CompanyNews.new()
	follower.id = &"follower"
	follower.text = "TARGET {company}"
	follower.requires_same_year = [stand_in.id]
	book.company_news.append(follower)
	_rechoose(played.state, _with_news(played.library, book))
	var news: YearNews = NewsSelector.news_for(played.state, year)
	for company_id: StringName in news.company_news:
		if company_id == target:
			assert_eq(news.company_news[company_id], "TARGET %s" % played.state.stalk_by_id(target).definition.display_name)
		else:
			assert_eq(news.company_news[company_id], "ANY", "%s is not its leader's target" % company_id)
	assert_eq(news.drawn.count(&"follower"), 1)


func test_a_same_year_chatter_line_is_drawn_at_most_once_a_year() -> void:
	var played: WireMatch = _played()
	var busiest: Dictionary = _busiest_market_news(played.state)
	var book: NewsBook = NewsBook.new()
	for situation: NpcTraderDefinition.Situation in NpcTraderDefinition.Situation.values():
		for strategy: NpcStrategy.Value in NpcStrategy.ALL:
			var line: NpcChatter = NpcChatter.new()
			line.id = StringName("follower_%d_%d" % [situation, strategy])
			line.situation = situation
			line.strategy = strategy
			line.text = "F"
			line.requires_same_year = [busiest[&"id"]]
			book.chatter.append(line)
	_rechoose(played.state, _with_news(played.library, book))
	var heard: int = 0
	for year: int in busiest[&"years"]:
		var news: YearNews = NewsSelector.news_for(played.state, year)
		for line: NpcChatter in book.chatter:
			assert_lte(news.drawn.count(line.id), 1, "year %d: %s once at most" % [year, line.id])
			heard += news.drawn.count(line.id)
	assert_gt(heard, 0, "some trader said one")


func test_the_validator_checks_same_year_links() -> void:
	var library: ContentLibrary = _library()
	var book: NewsBook = NewsBook.new()
	var market: MarketNews = MarketNews.new()
	market.id = &"lead_market"
	market.headline = "x"
	market.target_company = &"stryker"
	book.market_news.append(market)
	var other_market: MarketNews = MarketNews.new()
	other_market.id = &"lead_other"
	other_market.headline = "x"
	other_market.target_company = &"boobtube"
	book.market_news.append(other_market)
	var plain: MarketNews = MarketNews.new()
	plain.id = &"lead_plain"
	plain.headline = "x"
	book.market_news.append(plain)
	var company: CompanyNews = CompanyNews.new()
	company.id = &"company"
	company.company_id = &"stryker"
	company.text = "x"
	book.company_news.append(company)
	var backwards: IndustryReport = _energy_headline("backwards")
	backwards.requires_same_year = [&"company"]
	book.industry_reports.append(backwards)
	var missing: IndustryReport = _energy_headline("missing")
	missing.requires_same_year = [&"nothing_here"]
	book.industry_reports.append(missing)
	var itself: IndustryReport = _energy_headline("itself")
	itself.requires_same_year = [&"itself"]
	book.industry_reports.append(itself)
	var nowhere: CompanyNews = CompanyNews.new()
	nowhere.id = &"nowhere"
	nowhere.text = "x"
	nowhere.requires_same_year = [&"lead_plain"]
	book.company_news.append(nowhere)
	var torn: CompanyNews = CompanyNews.new()
	torn.id = &"torn"
	torn.text = "x"
	torn.requires_same_year = [&"lead_market", &"lead_other"]
	book.company_news.append(torn)
	var wrong_industry: CompanyNews = CompanyNews.new()
	wrong_industry.id = &"wrong_industry"
	wrong_industry.industry_id = &"tech"
	wrong_industry.text = "x"
	wrong_industry.requires_same_year = [&"lead_market"]
	book.company_news.append(wrong_industry)
	var fine: CompanyNews = CompanyNews.new()
	fine.id = &"fine"
	fine.text = "x"
	fine.requires_same_year = [&"lead_market"]
	book.company_news.append(fine)
	var looped: CompanyNews = CompanyNews.new()
	looped.id = &"looped"
	looped.company_id = &"stryker"
	looped.text = "x"
	looped.requires_same_year = [&"lead_plain"]
	book.company_news.append(looped)
	plain.requires = [&"looped"]
	_with_news(library, book)
	library.validate()
	assert_true(_has_error(library, "backwards requires company in the same year, but that is not drawn before it"))
	assert_true(_has_error(library, "missing requires nothing_here in the same year, which is not a news line"))
	assert_true(_has_error(library, "itself requires itself in the same year"))
	assert_true(_has_error(library, "nowhere names no subject, and nothing it requires in the same year names one"))
	assert_true(_has_error(library, "torn requires lines in the same year that name different targets (boobtube, stryker)"))
	assert_true(_has_error(library, "wrong_industry is for any company of tech, but stryker"))
	assert_true(_has_error(library, "wait for each other in a loop (lead_plain requires looped, looped requires lead_plain)"))
	assert_false(_has_error(library, "fine "), "any company, going to its leader's target")


## D252: each rating is one named source, the same every match: a book's
## names in order of reliability, or placeholders; every whisper carries the
## name of its source.
func test_each_source_has_one_name() -> void:
	var names: PackedStringArray = ["Ann", "Bo", "", "Di"]
	assert_eq(WhisperRules.source_name(WhisperRules.Source.ROCK_SOLID, names), "Ann")
	assert_eq(WhisperRules.source_name(WhisperRules.Source.CREDIBLE, names), "Bo")
	assert_eq(WhisperRules.source_name(WhisperRules.Source.HIT_OR_MISS, names), "C. Whisper", "a blank name is a placeholder")
	assert_eq(WhisperRules.source_name(WhisperRules.Source.QUESTIONABLE, names), "Di")
	assert_eq(WhisperRules.source_name(WhisperRules.Source.GOSSIP, names), "E. Whisper", "a missing name is a placeholder")
	var played: WireMatch = _played(SEED, 12)
	var state: GameState = played.state
	var seen: int = 0
	for year: int in range(1, 12):
		for player: PlayerState in state.players:
			for line: WhisperRound.Line in NewsSelector.whispers_for(state, year, player.id).lines:
				assert_eq(line.source_name, WhisperRules.source_name(line.person, state.market.news.source_names))
				seen += 1
	assert_gt(seen, 0)


## D252: the names come from the first book that gives any.
func test_the_first_book_with_names_names_the_sources() -> void:
	var first: NewsBook = NewsBook.new()
	var second: NewsBook = NewsBook.new()
	second.source_rock_solid = "A"
	second.source_credible = "B"
	second.source_hit_or_miss = "C"
	second.source_questionable = "D"
	second.source_gossip = "E"
	var third: NewsBook = NewsBook.new()
	third.source_rock_solid = "V"
	var content: NewsContent = NewsContent.build([first, second, third] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	assert_eq(content.source_names, PackedStringArray(["A", "B", "C", "D", "E"]))


# ------------------------------------------------------- reputation (D304)

## A line with the given outcome, from `person`, for the reputation tests.
func _told(person: WhisperRules.Source, said: NewsBands.Outlook, truth: NewsBands.Outlook) -> WhisperRound.Line:
	var line: WhisperRound.Line = WhisperRound.Line.new()
	line.person = person
	line.said = said
	line.truth = truth
	return line


## D304: exact band, right direction and wrong way, by the five bands.
func test_a_whisper_earns_credit_by_how_right_it_was() -> void:
	var o: Dictionary = {
		"fs": NewsBands.Outlook.FALLS_SHARPLY, "f": NewsBands.Outlook.FALLS, "h": NewsBands.Outlook.HOLDS,
		"r": NewsBands.Outlook.RISES, "rs": NewsBands.Outlook.RISES_SHARPLY,
	}
	var rock: WhisperRules.Source = WhisperRules.Source.ROCK_SOLID
	assert_eq(SourceReputation.credit_for(_told(rock, o["r"], o["r"])), SourceReputation.EXACT_CREDIT)
	assert_eq(SourceReputation.credit_for(_told(rock, o["h"], o["h"])), SourceReputation.EXACT_CREDIT)
	assert_eq(SourceReputation.credit_for(_told(rock, o["r"], o["rs"])), SourceReputation.DIRECTION_CREDIT)
	assert_eq(SourceReputation.credit_for(_told(rock, o["fs"], o["f"])), SourceReputation.DIRECTION_CREDIT)
	assert_eq(SourceReputation.credit_for(_told(rock, o["r"], o["h"])), -1, "said rise, it held")
	assert_eq(SourceReputation.credit_for(_told(rock, o["h"], o["f"])), -1, "said hold, it fell")
	assert_eq(SourceReputation.credit_for(_told(rock, o["f"], o["rs"])), -1, "the wrong way")


## D304: one miss drops Rock Solid; climbing back takes CLIMB_AT of credit;
## nobody falls below Gossip or climbs above Rock Solid; the table it came from
## is unchanged.
func test_a_source_falls_fast_and_climbs_slowly() -> void:
	var rock: WhisperRules.Source = WhisperRules.Source.ROCK_SOLID
	var gossip: WhisperRules.Source = WhisperRules.Source.GOSSIP
	var up: NewsBands.Outlook = NewsBands.Outlook.RISES
	var flat: NewsBands.Outlook = NewsBands.Outlook.HOLDS
	var start: SourceReputation = SourceReputation.fresh()
	var fallen: SourceReputation = start.after([_told(rock, up, flat)] as Array[WhisperRound.Line])
	assert_eq(fallen.word_of(rock), WhisperRules.Source.CREDIBLE, "one miss")
	assert_eq(start.word_of(rock), rock, "the old table is unchanged")
	var exact: WhisperRound.Line = _told(rock, up, up)
	var back: SourceReputation = fallen.after([exact] as Array[WhisperRound.Line])
	assert_eq(back.word_of(rock), WhisperRules.Source.CREDIBLE, "one exact whisper is not enough")
	back = back.after([exact] as Array[WhisperRound.Line])
	assert_eq(back.word_of(rock), rock, "two exact whispers climb a word")
	var high: SourceReputation = back.after([exact, exact, exact] as Array[WhisperRound.Line])
	assert_eq(high.word_of(rock), rock)
	assert_eq(high.meters[0], 0, "no credit banked above Rock Solid")
	var low: SourceReputation = start.after([_told(gossip, up, flat), _told(gossip, up, flat)] as Array[WhisperRound.Line])
	assert_eq(low.word_of(gossip), gossip)
	assert_eq(low.meters[4], 0, "no debt below Gossip")


## D304: a squeeze or crash whisper counts for nothing.
func test_a_squeeze_whisper_moves_no_reputation() -> void:
	var line: WhisperRound.Line = _told(WhisperRules.Source.QUESTIONABLE, NewsBands.Outlook.RISES, NewsBands.Outlook.FALLS)
	line.about = NewsBands.Subject.SQUEEZE
	assert_true(SourceReputation.fresh().after([line] as Array[WhisperRound.Line]).equals(SourceReputation.fresh()))


## D304: each person is heard as often as its word now; with every word where
## it started, the weights are the game's own, so the roll is the old draw.
func test_a_source_is_heard_as_often_as_its_word() -> void:
	var table: SourceReputation = SourceReputation.fresh()
	assert_eq(table.weights_by_person(WhisperRules.SOURCE_WEIGHTS), WhisperRules.SOURCE_WEIGHTS)
	table.words[0] = WhisperRules.Source.CREDIBLE
	var weights: Array[int] = WhisperRules.SOURCE_WEIGHTS
	assert_eq(table.weights_by_person(weights), [weights[1], weights[1], weights[2], weights[3], weights[4]] as Array[int])
	assert_eq(table.weights_by_person(weights, false), weights, "heard by who they started as")


## D304: over thirty years the host's tables are each the last one after
## every whisper of the round before, some word moves, and every ordinary
## whisper is bent by, and shown with, its person's word that round.
func test_every_round_uses_the_reputation_the_round_before_left() -> void:
	var played: WireMatch = _played()
	var state: GameState = played.state
	var moved: int = 0
	for year: int in range(NewsSelector.FIRST_WHISPER_YEAR, state.year):
		var table: SourceReputation = NewsSelector.reputation_for_round(state, year)
		if year == NewsSelector.FIRST_WHISPER_YEAR:
			assert_true(table.equals(SourceReputation.fresh()))
		var shared: WhisperRound = NewsSelector.shared_whispers_for(state, year)
		var expected: SourceReputation = table.after(NewsSelector.round_lines_for_everyone(state, year, shared))
		assert_true(NewsSelector.reputation_for_round(state, year + 1).equals(expected), "round %d" % (year + 1))
		moved += NewsSelector.reputation_for_round(state, year + 1).moved_from(table).size()
		for player: PlayerState in state.players:
			for line: WhisperRound.Line in NewsSelector.whispers_for(state, year, player.id).lines:
				assert_eq(line.source, table.word_of(line.person), "year %d" % year)
	assert_gt(moved, 0, "thirty years move some word")


## D304: with every source at its starting word the round is the one before
## D304, draw for draw: the off switch gives the old game.
func test_a_fresh_reputation_is_the_old_draw() -> void:
	var played: WireMatch = _played(SEED, 12)
	var state: GameState = played.state
	for year: int in range(1, 12):
		var draws: KeptDraws = NewsSelector.draws_about(state, year + 1)
		var counts: Dictionary[StringName, int] = {}
		var without: WhisperRound = NewsSelector.select_whispers(state, year, draws, counts, {})
		var fresh: WhisperRound = NewsSelector.select_whispers(
			state, year, draws, counts, {}, NewsSelector.SHARED_WHISPERS_PER_YEAR,
			WhisperRules.ODDS, true, WhisperRules.SOURCE_WEIGHTS, SourceReputation.fresh(),
		)
		assert_eq(fresh.all_lines(), without.all_lines(), "year %d" % year)


## D305: a book names each source in its own field, labelled by the rating
## that person starts at; a blank field is "", and a book naming none gives
## nothing, so the next book is read.
func test_a_book_names_each_source_by_its_starting_rating() -> void:
	var book: NewsBook = NewsBook.new()
	assert_eq(NewsContent.source_names_of(book), PackedStringArray(), "names none")
	book.source_credible = "  Bo "
	book.source_gossip = "Eve"
	assert_eq(NewsContent.source_names_of(book), PackedStringArray(["", "Bo", "", "", "Eve"]))
	var content: NewsContent = NewsContent.build([NewsBook.new(), book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	assert_eq(WhisperRules.source_name(WhisperRules.Source.CREDIBLE, content.source_names), "Bo")
	assert_eq(WhisperRules.source_name(WhisperRules.Source.ROCK_SOLID, content.source_names), "A. Whisper")
	assert_eq(NewsBook.SOURCE_FIELDS.size(), WhisperRules.ALL_SOURCES.size())


## D306: each source has a full name beside its display name; every whisper
## carries both, and a blank full name is empty.
func test_a_source_has_a_full_name_beside_its_display_name() -> void:
	var book: NewsBook = NewsBook.new()
	book.source_rock_solid = "S. Hog"
	book.source_rock_solid_full_name = "  Sam Hog "
	book.source_credible = "C. Bo"
	var content: NewsContent = NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	assert_eq(WhisperRules.source_name(WhisperRules.Source.ROCK_SOLID, content.source_names), "S. Hog")
	assert_eq(WhisperRules.source_full_name(WhisperRules.Source.ROCK_SOLID, content.source_full_names), "Sam Hog")
	assert_eq(WhisperRules.source_full_name(WhisperRules.Source.CREDIBLE, content.source_full_names), "")
	assert_eq(WhisperRules.source_full_name(WhisperRules.Source.GOSSIP, PackedStringArray()), "")
	assert_eq(NewsBook.SOURCE_FULL_NAME_FIELDS.size(), WhisperRules.ALL_SOURCES.size())
	var played: WireMatch = _played(SEED, 12)
	var state: GameState = played.state
	state.market.news.source_full_names = PackedStringArray(["Full A", "Full B", "Full C", "Full D", "Full E"])
	state.market.whisper_rounds.clear()
	state.market.personal_whisper_rounds.clear()
	var seen: int = 0
	for year: int in range(1, 12):
		for line: WhisperRound.Line in NewsSelector.whispers_for(state, year, state.players[0].id).lines:
			assert_eq(line.source_full_name, WhisperRules.source_full_name(line.person, state.market.news.source_full_names))
			assert_false(line.source_full_name.is_empty())
			seen += 1
	assert_gt(seen, 0)


## D306, D443: the source's tooltip is its full name, then how often its rating
## is correct, the rating said once; a rating moved since the start shows both
## on a line between. A squeeze whisper says its rating alone.
func test_a_sources_tooltip_says_how_its_word_has_moved() -> void:
	var line: WhisperRound.Line = WhisperRound.Line.new()
	line.person = WhisperRules.Source.ROCK_SOLID
	line.source = WhisperRules.Source.ROCK_SOLID
	var solid: String = WhisperRow.correct_words(line)
	assert_eq(WhisperRow.source_tooltip_words(line), solid)
	line.source_full_name = "Sam Hog"
	assert_eq(WhisperRow.source_tooltip_words(line), "Sam Hog\n" + solid)
	line.source = WhisperRules.Source.CREDIBLE
	var credible: String = WhisperRow.correct_words(line)
	assert_eq(WhisperRow.source_tooltip_words(line), "Sam Hog\nRock Solid -> Credible\n" + credible)
	line.source_full_name = ""
	assert_eq(WhisperRow.source_tooltip_words(line), "Rock Solid -> Credible\n" + credible)
	line.about = NewsBands.Subject.SQUEEZE
	assert_eq(WhisperRow.source_tooltip_words(line), "Rock Solid -> Credible")
	line.source = WhisperRules.Source.ROCK_SOLID
	line.source_full_name = "Sam Hog"
	assert_eq(WhisperRow.source_tooltip_words(line), "Sam Hog\nRock Solid")

## D443: the source's tooltip says how often its rating is correct, and says
## nothing for a squeeze or crash whisper.
func test_a_sources_tooltip_says_how_often_its_rating_is_correct() -> void:
	var expected: Dictionary[WhisperRules.Source, String] = {
		WhisperRules.Source.ROCK_SOLID: "ROCK SOLID: Correct 87% of the time",
		WhisperRules.Source.CREDIBLE: "CREDIBLE: Correct 65% of the time",
		WhisperRules.Source.HIT_OR_MISS: "HIT-OR-MISS: Correct 57% of the time",
		WhisperRules.Source.QUESTIONABLE: "QUESTIONABLE: Correct 48% of the time",
		WhisperRules.Source.GOSSIP: "GOSSIP: Correct 35% of the time",
	}
	var line: WhisperRound.Line = WhisperRound.Line.new()
	for source: WhisperRules.Source in WhisperRules.ALL_SOURCES:
		line.source = source
		assert_eq(WhisperRow.correct_words(line), expected[source])
	for about: NewsBands.Subject in [NewsBands.Subject.SQUEEZE, NewsBands.Subject.CRASH]:
		line.about = about
		assert_eq(WhisperRow.correct_words(line), "")


## D443: the percent shown is the percent that comes out. The flat years are
## counted over seeded matches; the rest is each source's own telling, over
## every true outcome that is not flat.
func test_the_percent_shown_for_a_rating_is_the_real_one() -> void:
	var told: int = 0
	var flat: int = 0
	for seed_value: int in range(1, 21):
		var state: GameState = _played(seed_value, 10).state
		for year: int in range(1, 10):
			for line: WhisperRound.Line in NewsSelector.round_lines_for_everyone(
				state, year, NewsSelector.shared_whispers_for(state, year)
			):
				if line.is_about_squeeze():
					continue
				told += 1
				if line.truth == NewsBands.Outlook.HOLDS:
					flat += 1
	assert_gt(told, 500)
	var flat_percent: float = 100.0 * flat / told
	assert_almost_eq(flat_percent, float(WhisperRules.FLAT_PERCENT), 4.0, "flat years, of %d whispers" % told)

	var rng: RandomNumberGenerator = StalksFixture.rng(443)
	for source: WhisperRules.Source in WhisperRules.ALL_SOURCES:
		var right: int = 0
		var tries: int = 0
		for truth: NewsBands.Outlook in WhisperRules.OUTCOMES:
			if truth == NewsBands.Outlook.HOLDS:
				continue
			for _try: int in 2000:
				var line: WhisperRound.Line = _told(source, WhisperRules.distort(truth, source, rng), truth)
				tries += 1
				if SourceReputation.credit_for(line) > 0:
					right += 1
		var real: float = 100.0 * right / tries * (100 - WhisperRules.FLAT_PERCENT) / 100.0
		assert_almost_eq(real, float(WhisperRules.correct_percent(source)), 2.0, WhisperRules.SOURCE_NAMES[source])
