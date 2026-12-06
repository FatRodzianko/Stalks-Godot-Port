extends GutTest
## The News Flow tab's filter (docs/news-flow-chart.md §7.1, Phase 5):
## `NewsFilter`, pure logic, on news items made here. Which items each kind,
## subject, mood and move lets through, and what **Include (any)** adds. The
## tab's use of it is in `test_news_flow_chart_ui.gd`.


func _market(id: String, mood: NewsBands.Mood, move: NewsBands.Move, company: StringName = &"", industry: StringName = &"") -> MarketNews:
	var line: MarketNews = MarketNews.new()
	line.id = StringName(id)
	line.mood = mood
	line.moves = NewsBands.bit(move)
	line.target_company = company
	line.target_industry = industry
	return line


func _headline(id: String, industry: StringName, mood: NewsBands.Mood = NewsBands.Mood.ANY, move: NewsBands.Move = NewsBands.Move.ANY) -> IndustryReport:
	var line: IndustryReport = IndustryReport.new()
	line.id = StringName(id)
	line.industry_id = industry
	line.mood = mood
	line.moves = NewsBands.bit(move)
	return line


func _company_news(id: String, company: StringName, move: NewsBands.Move = NewsBands.Move.ANY) -> CompanyNews:
	var line: CompanyNews = CompanyNews.new()
	line.id = StringName(id)
	line.company_id = company
	line.moves = NewsBands.bit(move)
	return line


func _whisper(id: String, about: NewsBands.Subject, subject: StringName) -> Whisper:
	var line: Whisper = Whisper.new()
	line.id = StringName(id)
	line.about = about
	line.subject = subject
	return line


func _chatter(id: String) -> NpcChatter:
	var line: NpcChatter = NpcChatter.new()
	line.id = StringName(id)
	return line


## One of everything the filter tells apart.
func _lines() -> Array[Resource]:
	var lines: Array[Resource] = [
		_market("mkt_bull_up_1", NewsBands.Mood.BULL, NewsBands.Move.UP, &"", &"consumer"),
		_market("mkt_bear_crash_1", NewsBands.Mood.BEAR, NewsBands.Move.CRASH, &"boobtube"),
		_market("mkt_any_any_1", NewsBands.Mood.ANY, NewsBands.Move.ANY),
		_headline("ind_consumer_down_1", &"consumer", NewsBands.Mood.BEAR, NewsBands.Move.DOWN),
		_headline("ind_any_up_1", &"", NewsBands.Mood.ANY, NewsBands.Move.UP),
		_headline("ind_tech_up_1", &"tech", NewsBands.Mood.BULL, NewsBands.Move.UP),
		_company_news("cnews_boobtube_crash_1", &"boobtube", NewsBands.Move.CRASH),
		_company_news("cnews_any_crash_1", &"", NewsBands.Move.CRASH),
		_company_news("cnews_pillows_up_1", &"pillows", NewsBands.Move.UP),
		_whisper("whisp_industry_worse_1", NewsBands.Subject.INDUSTRY, &"consumer"),
		_whisper("whisp_industry_worse_2", NewsBands.Subject.INDUSTRY, &""),
		_whisper("whisp_company_worse_1", NewsBands.Subject.COMPANY, &"boobtube"),
		_whisper("whisp_squeeze_1", NewsBands.Subject.SQUEEZE, &""),
		_chatter("chat_value_bought_1"),
	]
	return lines


func _matching(filter: NewsFilter) -> PackedStringArray:
	var found: PackedStringArray = []
	for line: Resource in _lines():
		if filter.matches(line):
			found.append(String(line.get("id")))
	found.sort()
	return found


func _sorted(ids: Array[String]) -> PackedStringArray:
	var sorted: PackedStringArray = PackedStringArray(ids)
	sorted.sort()
	return sorted


func test_an_empty_filter_lets_everything_through() -> void:
	var filter: NewsFilter = NewsFilter.new()
	assert_true(filter.is_empty())
	assert_eq(_matching(filter).size(), _lines().size())


func test_a_kind_alone_lets_through_only_that_kind() -> void:
	var filter: NewsFilter = NewsFilter.new()
	filter.kind = NewsKind.Value.INDUSTRY
	assert_eq(_matching(filter), _sorted(["ind_any_up_1", "ind_consumer_down_1", "ind_tech_up_1"]))
	filter.kind = NewsKind.Value.CHATTER
	assert_eq(_matching(filter), _sorted(["chat_value_bought_1"]))


func test_an_industry_is_its_market_news_its_headlines_and_its_whispers() -> void:
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"consumer"
	filter.subject_is_industry = true
	assert_eq(_matching(filter), _sorted(["ind_consumer_down_1", "mkt_bull_up_1", "whisp_industry_worse_1"]))


func test_a_company_is_its_market_news_its_company_news_and_its_whispers() -> void:
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"boobtube"
	assert_eq(_matching(filter), _sorted(["cnews_boobtube_crash_1", "mkt_bear_crash_1", "whisp_company_worse_1"]))


func test_include_any_adds_what_could_be_about_the_subject() -> void:
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"boobtube"
	filter.include_any = true
	assert_eq(_matching(filter), _sorted([
		"cnews_any_crash_1", "cnews_boobtube_crash_1", "mkt_bear_crash_1", "whisp_company_worse_1", "whisp_squeeze_1",
	]), "market news with no target hits nothing, so it is not let in")
	filter.subject = &"consumer"
	filter.subject_is_industry = true
	assert_eq(_matching(filter), _sorted([
		"ind_any_up_1", "ind_consumer_down_1", "mkt_bull_up_1", "whisp_industry_worse_1", "whisp_industry_worse_2",
	]))


func test_a_mood_lets_through_only_the_kinds_that_have_one() -> void:
	var filter: NewsFilter = NewsFilter.new()
	filter.mood = NewsBands.Mood.BEAR
	assert_eq(_matching(filter), _sorted(["ind_consumer_down_1", "mkt_bear_crash_1"]))
	filter.include_any = true
	assert_eq(_matching(filter), _sorted(["ind_any_up_1", "ind_consumer_down_1", "mkt_any_any_1", "mkt_bear_crash_1"]))


func test_a_move_takes_in_company_news_but_not_whispers_or_chatter() -> void:
	var filter: NewsFilter = NewsFilter.new()
	filter.move = NewsBands.Move.CRASH
	assert_eq(_matching(filter), _sorted(["cnews_any_crash_1", "cnews_boobtube_crash_1", "mkt_bear_crash_1"]))


func test_every_part_must_match_at_once() -> void:
	var filter: NewsFilter = NewsFilter.new()
	filter.kind = NewsKind.Value.COMPANY
	filter.move = NewsBands.Move.CRASH
	filter.subject = &"boobtube"
	assert_eq(_matching(filter), _sorted(["cnews_boobtube_crash_1"]))
	filter.mood = NewsBands.Mood.BULL
	assert_eq(_matching(filter).size(), 0, "company news has no mood")


func test_a_chain_matches_when_any_member_does() -> void:
	var lines: Array[Resource] = _lines()
	var graph: NewsGraph = NewsGraph.from_lines(lines)
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"pillows"
	assert_true(filter.matches_any(graph, [&"mkt_bull_up_1", &"cnews_pillows_up_1"] as Array[StringName]))
	assert_false(filter.matches_any(graph, [&"mkt_bull_up_1", &"ind_tech_up_1"] as Array[StringName]))
	assert_eq(filter.matching_ids(graph, graph.ids()), [&"cnews_pillows_up_1"] as Array[StringName])


func test_an_item_with_two_moves_matches_a_filter_for_either() -> void:
	var line: CompanyNews = _company_news("cnews_any_crash_down_1", &"")
	line.moves = NewsBands.bit(NewsBands.Move.CRASH) | NewsBands.bit(NewsBands.Move.DOWN)
	var filter: NewsFilter = NewsFilter.new()
	filter.move = NewsBands.Move.DOWN
	assert_true(filter.matches(line))
	filter.move = NewsBands.Move.CRASH
	assert_true(filter.matches(line))
	filter.move = NewsBands.Move.UP
	assert_false(filter.matches(line))
	line.moves = 31
	assert_false(filter.matches(line), "all five ticked is any, so it needs (any)")
	filter.include_any = true
	assert_true(filter.matches(line))



func test_lines_for_any_company_of_an_industry_match_it_and_its_companies_with_any() -> void:
	var news: CompanyNews = _company_news("cnews_in_energy_up_1", &"")
	news.industry_id = &"energy"
	var whisper: Whisper = _whisper("whisp_company_worse_9", NewsBands.Subject.COMPANY, &"")
	whisper.subject_industry = &"energy"
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"energy"
	filter.subject_is_industry = true
	assert_true(filter.matches(news))
	assert_true(filter.matches(whisper))
	filter = NewsFilter.new()
	filter.subject = &"springfield"
	filter.company_industry = &"energy"
	assert_false(filter.matches(news), "it could be about Springfield, so only with (any)")
	filter.include_any = true
	assert_true(filter.matches(news))
	assert_true(filter.matches(whisper))
	filter.company_industry = &"tech"
	assert_false(filter.matches(news), "never about a Tech company")


func _condition(target: MoveCondition.Target, target_id: StringName, move: NewsBands.Move) -> MoveCondition:
	var condition: MoveCondition = MoveCondition.new()
	condition.target = target
	condition.target_id = target_id
	condition.moves = NewsBands.bit(move)
	return condition


## D365: the filter missed `ind_tech_any_p5`, a Tech headline that needs
## BoobTube Flat, under the BoobTube subject.
func test_a_line_with_a_condition_on_a_company_matches_that_company() -> void:
	var line: IndustryReport = _headline("ind_tech_any_p5", &"tech")
	line.move_conditions = [_condition(MoveCondition.Target.COMPANY, &"boobtube", NewsBands.Move.FLAT)] as Array[MoveCondition]
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"boobtube"
	filter.company_industry = &"tech"
	assert_true(filter.matches(line))
	filter.kind = NewsKind.Value.INDUSTRY
	assert_true(filter.matches(line), "the kind still has to match, and does")
	filter.subject = &"meowly"
	assert_false(filter.matches(line), "a condition on BoobTube is not about another company")


func test_a_line_with_a_condition_on_an_industry_matches_that_industry() -> void:
	var line: CompanyNews = _company_news("cnews_pillows_up_9", &"pillows", NewsBands.Move.UP)
	line.move_conditions = [_condition(MoveCondition.Target.INDUSTRY, &"energy", NewsBands.Move.UP)] as Array[MoveCondition]
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"energy"
	filter.subject_is_industry = true
	assert_true(filter.matches(line))
	filter.subject_is_industry = false
	assert_false(filter.matches(line), "an industry condition does not name a company of the same id")


func test_a_condition_on_its_own_subject_or_industry_adds_nothing() -> void:
	var line: CompanyNews = _company_news("cnews_any_up_9", &"", NewsBands.Move.UP)
	line.move_conditions = [
		_condition(MoveCondition.Target.ITS_SUBJECT, &"", NewsBands.Move.UP),
		_condition(MoveCondition.Target.ITS_INDUSTRY, &"", NewsBands.Move.UP),
	] as Array[MoveCondition]
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"boobtube"
	filter.company_industry = &"tech"
	assert_false(filter.matches(line))


func test_chatter_with_a_condition_on_a_company_matches_it() -> void:
	var line: NpcChatter = _chatter("chat_value_bought_9")
	line.move_conditions = [_condition(MoveCondition.Target.COMPANY, &"boobtube", NewsBands.Move.SURGE)] as Array[MoveCondition]
	var filter: NewsFilter = NewsFilter.new()
	filter.subject = &"boobtube"
	assert_true(filter.matches(line))
