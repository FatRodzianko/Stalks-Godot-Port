extends GutTest
## Movement conditions on news lines (decisions.md D302, `MoveCondition`,
## `NewsMoves`): a line may ask that an industry or a company - a named one,
## or the line's own subject or its industry - moved a certain way, and any one
## condition that holds is enough.
##
## Under test: the check itself on hand-made moves; that each kind of line is
## drawn only in the years its conditions hold, read from the right year (this
## year's for what is shown this year, market news before its dollars, the year
## just played for a whisper); that the validator refuses each kind of
## mistake; and that a condition survives being saved in a book.


const SEED: int = 4242

const UP_OR_SURGE: int = 8 | 16
const CRASH_OR_DOWN: int = 1 | 2


func _played(years: int) -> WireMatch:
	var played: WireMatch = WireMatch.start(SEED, 3, years)
	played.play(years)
	return played


func _condition(target: MoveCondition.Target, target_id: StringName, bits: int) -> MoveCondition:
	var condition: MoveCondition = MoveCondition.new()
	condition.target = target
	condition.target_id = target_id
	condition.moves = bits
	return condition


## Puts `book` in as the match's only news and clears every year's news, so it
## is chosen again from it. No trader's own chatter: only the book's lines.
func _rechoose(state: GameState, book: NewsBook) -> void:
	state.market.news = NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	state.market.whisper_rounds.clear()
	state.market.personal_whisper_rounds.clear()
	for result: YearResult in state.history:
		(result as EarningsYearResult).news = null


func _fits(bits: int, percent: float) -> bool:
	return NewsBands.fits(bits, NewsSelector.move_band(percent))


# ------------------------------------------------------------- the check


func _moves() -> NewsMoves:
	var moves: NewsMoves = NewsMoves.new()
	moves.industry_moves = {&"energy": 20.0, &"tech": -5.0}
	moves.company_moves = {&"oil": -40.0, &"chip": 1.0}
	return moves


func test_a_line_with_no_conditions_is_always_allowed() -> void:
	var line: IndustryReport = IndustryReport.new()
	assert_true(_moves().allows(line, &"", &"energy"))


func test_any_one_condition_that_holds_is_enough() -> void:
	var line: IndustryReport = IndustryReport.new()
	line.move_conditions.append(_condition(MoveCondition.Target.INDUSTRY, &"tech", UP_OR_SURGE))
	assert_false(_moves().allows(line, &"", &""), "tech fell")
	line.move_conditions.append(_condition(MoveCondition.Target.INDUSTRY, &"energy", UP_OR_SURGE))
	assert_true(_moves().allows(line, &"", &""), "but energy surged")


func test_each_target_reads_its_own_move() -> void:
	var moves: NewsMoves = _moves()
	var surge: int = NewsBands.bit(NewsBands.Move.SURGE)
	var crash: int = NewsBands.bit(NewsBands.Move.CRASH)
	var flat: int = NewsBands.bit(NewsBands.Move.FLAT)
	assert_true(moves.holds(_condition(MoveCondition.Target.INDUSTRY, &"energy", surge), &"", &""))
	assert_true(moves.holds(_condition(MoveCondition.Target.COMPANY, &"oil", crash), &"", &""))
	assert_false(moves.holds(_condition(MoveCondition.Target.COMPANY, &"energy", surge), &"", &""),
		"a company condition never reads an industry")
	var its: MoveCondition = _condition(MoveCondition.Target.ITS_SUBJECT, &"", flat)
	assert_true(moves.holds(its, &"chip", &"tech"), "a company line's own subject is its company")
	assert_false(moves.holds(its, &"", &"tech"), "an industry line's own subject is its industry")
	var its_industry: MoveCondition = _condition(MoveCondition.Target.ITS_INDUSTRY, &"", surge)
	assert_true(moves.holds(its_industry, &"oil", &"energy"))
	assert_false(moves.holds(its_industry, &"", &""), "no subject: nothing to read")
	assert_false(moves.holds(_condition(MoveCondition.Target.COMPANY, &"gone", crash), &"", &""),
		"a company not trading has no move")


## A condition on a company reads a company's edges, one on an industry an
## industry's (D429): a 20% fall is DOWN for a company and CRASH for an
## industry.
func test_a_company_condition_uses_the_company_edges() -> void:
	var moves: NewsMoves = NewsMoves.new()
	moves.industry_moves = {&"energy": -20.0}
	moves.company_moves = {&"oil": -20.0}
	var crash: int = NewsBands.bit(NewsBands.Move.CRASH)
	var down: int = NewsBands.bit(NewsBands.Move.DOWN)
	assert_true(moves.holds(_condition(MoveCondition.Target.INDUSTRY, &"energy", crash), &"", &""))
	assert_false(moves.holds(_condition(MoveCondition.Target.COMPANY, &"oil", crash), &"", &""))
	assert_true(moves.holds(_condition(MoveCondition.Target.COMPANY, &"oil", down), &"", &""))
	var its: MoveCondition = _condition(MoveCondition.Target.ITS_SUBJECT, &"", down)
	assert_true(moves.holds(its, &"oil", &"energy"), "a company line's own subject reads the company's edges")


# --------------------------------------------------------- the selection


func test_an_industry_headline_is_drawn_only_in_a_year_its_condition_holds() -> void:
	var played: WireMatch = _played(12)
	var book: NewsBook = NewsBook.new()
	var line: IndustryReport = IndustryReport.new()
	line.id = &"energy_up"
	line.text = "ENERGY UP"
	line.move_conditions.append(_condition(MoveCondition.Target.INDUSTRY, &"energy", UP_OR_SURGE))
	book.industry_reports.append(line)
	_rechoose(played.state, book)
	var drawn: int = 0
	var skipped: int = 0
	for year: int in range(1, 13):
		var news: YearNews = NewsSelector.news_for(played.state, year)
		var result: EarningsYearResult = MarketReadouts.result_for_year(played.state, year)
		var energy_rose: bool = _fits(UP_OR_SURGE, result.industry_performance[&"energy"])
		for industry: StringName in result.industry_performance:
			assert_eq(news.industry_reports.has(industry), energy_rose, "year %d %s" % [year, industry])
		if energy_rose:
			drawn += 1
		else:
			skipped += 1
	assert_gt(drawn, 0, "energy rose in some year")
	assert_gt(skipped, 0, "and not in another")


func test_company_news_on_its_own_move_or_its_industrys() -> void:
	var played: WireMatch = _played(12)
	var book: NewsBook = NewsBook.new()
	var own: CompanyNews = CompanyNews.new()
	own.id = &"own_fell"
	own.text = "OWN FELL"
	own.move_conditions.append(_condition(MoveCondition.Target.ITS_SUBJECT, &"", CRASH_OR_DOWN))
	book.company_news.append(own)
	var industry: CompanyNews = CompanyNews.new()
	industry.id = &"industry_fell"
	industry.text = "INDUSTRY FELL"
	industry.move_conditions.append(_condition(MoveCondition.Target.ITS_INDUSTRY, &"", CRASH_OR_DOWN))
	book.company_news.append(industry)
	_rechoose(played.state, book)
	var checked: int = 0
	for year: int in range(1, 13):
		var news: YearNews = NewsSelector.news_for(played.state, year)
		var result: EarningsYearResult = MarketReadouts.result_for_year(played.state, year)
		for company: CompanyState in played.state.market.companies:
			if not result.regimes.has(company.id):
				continue
			var own_fell: bool = _fits(CRASH_OR_DOWN, NewsSelector.company_move_percent(result, company.id))
			var industry_fell: bool = _fits(CRASH_OR_DOWN, result.industry_performance[company.profile.industry])
			var shown: String = news.company_news.get(company.id, "")
			var label: String = "year %d %s" % [year, company.id]
			if not own_fell and not industry_fell:
				assert_eq(shown, "", label)
			elif own_fell and not industry_fell:
				assert_eq(shown, "OWN FELL", label)
			elif industry_fell and not own_fell:
				assert_eq(shown, "INDUSTRY FELL", label)
			else:
				assert_true(shown == "OWN FELL" or shown == "INDUSTRY FELL", label)
			checked += 1
	assert_gt(checked, 0)


func test_market_news_reads_this_years_moves_before_its_dollars() -> void:
	var played: WireMatch = _played(4)
	var state: GameState = played.state
	var company: CompanyState = state.market.companies[0]
	var book: NewsBook = NewsBook.new()
	var line: MarketNews = MarketNews.new()
	line.id = &"needs_energy"
	line.headline = "NEEDS ENERGY"
	line.move_conditions.append(_condition(MoveCondition.Target.INDUSTRY, &"energy", UP_OR_SURGE))
	book.market_news.append(line)
	var own: MarketNews = MarketNews.new()
	own.id = &"needs_own_crash"
	own.headline = "NEEDS OWN CRASH"
	own.target_company = company.id
	own.amount = 5
	own.move_conditions.append(_condition(MoveCondition.Target.ITS_SUBJECT, &"", NewsBands.bit(NewsBands.Move.CRASH)))
	book.market_news.append(own)
	state.market.news = NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	var rng: RandomNumberGenerator = StalksFixture.rng(1)
	var shown: Dictionary[StringName, int] = {}

	var quiet: MovesBeforeNews = MovesBeforeNews.of_index_move(0.0)
	quiet.industry_moves = {&"energy": 0.0}
	quiet.company_moves = {company.id: 0.0}
	assert_null(MarketNewsRules.draw(state, shown, rng, quiet), "neither condition holds")

	var energy_up: MovesBeforeNews = MovesBeforeNews.of_index_move(0.0)
	energy_up.industry_moves = {&"energy": 10.0}
	energy_up.company_moves = {company.id: 0.0}
	assert_eq(MarketNewsRules.draw(state, shown, rng, energy_up).id, &"needs_energy")

	var crashed: MovesBeforeNews = MovesBeforeNews.of_index_move(0.0)
	crashed.industry_moves = {&"energy": 0.0}
	crashed.company_moves = {company.id: -40.0}
	assert_eq(MarketNewsRules.draw(state, shown, rng, crashed).id, &"needs_own_crash",
		"its own subject is the company it hits")

	# Before its dollars, in played years: the line asks that its company fell
	# and adds enough to turn the fall into a rise, so read after its dollars
	# it could never be drawn.
	own.move_conditions = [_condition(MoveCondition.Target.ITS_SUBJECT, &"", CRASH_OR_DOWN)]
	own.amount = 60
	book.market_news = [own]
	var match_: WireMatch = WireMatch.start(
		SEED, 3, 12, false, NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	)
	match_.play(12)
	var drawn: int = 0
	for year: int in range(1, 13):
		var result: EarningsYearResult = MarketReadouts.result_for_year(match_.state, year)
		if not result.regimes.has(company.id):
			break
		var ledger: PriceLedger = result.ledger_for(company.id)
		if result.market_news == null:
			assert_false(_fits(CRASH_OR_DOWN, NewsSelector.company_move_percent(result, company.id)),
				"year %d: it fell, so the line was due" % year)
			continue
		drawn += 1
		assert_lt(ledger.price_after - ledger.this_years_event, ledger.price_before, "year %d: fell without the news" % year)
	assert_gt(drawn, 0, "set-up: the company fell in some year")


func test_the_resolver_hands_market_news_the_industries_moves() -> void:
	var book: NewsBook = NewsBook.new()
	var line: MarketNews = StalksFixture.make_market_news(&"needs_energy")
	line.move_conditions.append(_condition(MoveCondition.Target.INDUSTRY, &"energy", UP_OR_SURGE))
	book.market_news.append(line)
	var played: WireMatch = WireMatch.start(
		SEED, 3, 12, false, NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	)
	played.play(12)
	var drawn: int = 0
	for year: int in range(1, 13):
		var result: EarningsYearResult = MarketReadouts.result_for_year(played.state, year)
		var energy_rose: bool = _fits(UP_OR_SURGE, result.industry_performance[&"energy"])
		assert_eq(result.market_news != null, energy_rose, "year %d" % year)
		drawn += int(energy_rose)
	assert_between(drawn, 1, 11, "set-up: energy rose in some years and not in others")


func test_a_whisper_reads_the_year_just_played() -> void:
	var played: WireMatch = _played(16)
	var book: NewsBook = NewsBook.new()
	for outcome: NewsBands.Outlook in WhisperRules.OUTCOMES:
		var company: Whisper = Whisper.new()
		company.id = StringName("company_%d" % outcome)
		company.about = NewsBands.Subject.COMPANY
		company.outcomes = NewsBands.bit(outcome)
		company.text = "ROSE"
		company.move_conditions.append(_condition(MoveCondition.Target.ITS_SUBJECT, &"", UP_OR_SURGE))
		book.whispers.append(company)
		var industry: Whisper = Whisper.new()
		industry.id = StringName("industry_%d" % outcome)
		industry.about = NewsBands.Subject.INDUSTRY
		industry.outcomes = NewsBands.bit(outcome)
		industry.text = "IND"
		book.whispers.append(industry)
	_rechoose(played.state, book)
	var heard: int = 0
	for round: WhisperRound in NewsSelector.whisper_history(played.state):
		var result: EarningsYearResult = MarketReadouts.result_for_year(played.state, round.year)
		for line: WhisperRound.Line in round.lines:
			if line.about != NewsBands.Subject.COMPANY:
				continue
			heard += 1
			assert_true(_fits(UP_OR_SURGE, NewsSelector.company_move_percent(result, line.subject)),
				"heard at the end of year %d about %s, which rose that year" % [round.year, line.subject])
	assert_gt(heard, 0, "some company whisper was heard")


func test_chatter_reads_the_company_its_trader_picked() -> void:
	var played: WireMatch = _played(8)
	var book: NewsBook = NewsBook.new()
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		for situation: NpcTraderDefinition.Situation in NpcTraderDefinition.Situation.values():
			var line: NpcChatter = NpcChatter.new()
			line.id = StringName("chat_%d_%d" % [strategy, situation])
			line.strategy = strategy
			line.situation = situation
			line.text = "ROSE"
			line.move_conditions.append(_condition(MoveCondition.Target.ITS_SUBJECT, &"", UP_OR_SURGE))
			book.chatter.append(line)
	_rechoose(played.state, book)
	var said: int = 0
	var silent: int = 0
	for year: int in range(1, 9):
		var news: YearNews = NewsSelector.news_for(played.state, year)
		var result: EarningsYearResult = MarketReadouts.result_for_year(played.state, year)
		for trader_id: StringName in result.desk.trader_ids:
			var picked: StringName = result.desk.targets.get(trader_id, &"")
			var rose: bool = result.regimes.has(picked) and _fits(UP_OR_SURGE, NewsSelector.company_move_percent(result, picked))
			assert_eq(news.chatter.has(trader_id), rose, "year %d %s picked %s" % [year, trader_id, picked])
			if rose:
				said += 1
			else:
				silent += 1
	assert_gt(said, 0)
	assert_gt(silent, 0)


# ----------------------------------------------------------- the validator


func test_the_validator_refuses_each_kind_of_mistake() -> void:
	var library: ContentLibrary = FixedContent.stalkleheads()
	var book: NewsBook = NewsBook.new()
	var line: IndustryReport = IndustryReport.new()
	line.id = &"bad_conditions"
	line.text = "Words"
	line.move_conditions.append(_condition(MoveCondition.Target.INDUSTRY, &"no_such_industry", UP_OR_SURGE))
	line.move_conditions.append(_condition(MoveCondition.Target.COMPANY, &"no_such_company", UP_OR_SURGE))
	line.move_conditions.append(_condition(MoveCondition.Target.INDUSTRY, &"energy", 0))
	line.move_conditions.append(_condition(MoveCondition.Target.ITS_SUBJECT, &"energy", UP_OR_SURGE))
	line.move_conditions.append(null)
	book.industry_reports.append(line)
	var market: MarketNews = MarketNews.new()
	market.id = &"no_subject"
	market.headline = "Words"
	market.move_conditions.append(_condition(MoveCondition.Target.ITS_INDUSTRY, &"", UP_OR_SURGE))
	book.market_news.append(market)
	var fine: CompanyNews = CompanyNews.new()
	fine.id = &"fine"
	fine.text = "Words"
	fine.move_conditions.append(_condition(MoveCondition.Target.ITS_INDUSTRY, &"", UP_OR_SURGE))
	fine.move_conditions.append(_condition(MoveCondition.Target.INDUSTRY, &"energy", UP_OR_SURGE))
	book.company_news.append(fine)
	library.news = NewsContent.build([book] as Array[NewsBook], [] as Array[NpcTraderDefinition])
	library.validate()
	var expected: Array[String] = [
		"bad_conditions has a movement condition on industry no_such_industry",
		"bad_conditions has a movement condition on company no_such_company",
		"bad_conditions has a movement condition with no move ticked",
		"bad_conditions has a movement condition on its own subject that also names energy",
		"bad_conditions has an empty movement condition",
		"no_subject has a movement condition on its own subject, but it hits nothing",
	]
	for fragment: String in expected:
		assert_true(library.news_problems.any(_contains.bind(fragment)), fragment)
	assert_false(library.news_problems.any(_contains.bind("News fine ")), "a good line is not reported")


func _contains(error: String, fragment: String) -> bool:
	return error.contains(fragment)


func test_a_condition_is_saved_in_its_book_and_read_back() -> void:
	# This run's own folder (test_run_setup.gd), so two runs cannot collide.
	var path: String = SaveGame.folder.get_base_dir().path_join("move_condition_test_book.tres")
	var book: NewsBook = NewsBook.new()
	var line: CompanyNews = CompanyNews.new()
	line.id = &"saved"
	line.text = "Words"
	line.move_conditions.append(_condition(MoveCondition.Target.COMPANY, &"oil", CRASH_OR_DOWN))
	book.company_news.append(line)
	assert_eq(ResourceSaver.save(book, path), OK)
	var loaded: NewsBook = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as NewsBook
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var condition: MoveCondition = loaded.company_news[0].move_conditions[0]
	assert_eq(condition.target, MoveCondition.Target.COMPANY)
	assert_eq(condition.target_id, &"oil")
	assert_eq(condition.moves, CRASH_OR_DOWN)


# ------------------------------------------------------- the News Flow tool


func test_the_tools_target_choice_and_a_new_condition_agree() -> void:
	for choice: StringName in [&"its", &"its_industry", &"industry:energy", &"company:oil"]:
		var made: MoveCondition = NewsFieldChoices.make_condition(choice, UP_OR_SURGE)
		assert_eq(NewsFieldChoices.condition_choice(made), choice)
		assert_eq(made.moves, UP_OR_SURGE)
	var library: ContentLibrary = NewsFieldChoices.library_from_files()
	var choices: Array[NewsFieldChoices.Choice] = NewsFieldChoices.condition_target_choices(library)
	assert_eq(choices.size(), 2 + library.industries.size() + library.companies.size())


func test_a_condition_reads_as_words() -> void:
	var conditions: Array[MoveCondition] = [
		_condition(MoveCondition.Target.INDUSTRY, &"energy", UP_OR_SURGE),
		_condition(MoveCondition.Target.ITS_SUBJECT, &"", CRASH_OR_DOWN),
	]
	assert_eq(NewsItemSummary.conditions_text(conditions), "energy: Up, Surge or its own: Crash, Down")
	var line: CompanyNews = CompanyNews.new()
	line.move_conditions = conditions
	assert_string_contains(NewsItemSummary.conditions(line), "Needs: energy: Up, Surge or its own: Crash, Down")
	assert_false(NewsItemSummary.conditions(CompanyNews.new()).contains("Needs"), "none, not shown")
