extends GutTest
## The content coverage tool (tools/content_coverage/, decisions.md D346): how
## each slot of the owner's list is decided from the lines that exist. Most
## tests build a tiny world in memory - one industry, two companies, a few
## lines - so each rule is checked on its own; the last few read the real
## content and the real requirements file.


const CRASH: int = 0
const DOWN: int = 1
const FLAT: int = 2
const UP: int = 3
const SURGE: int = 4

var _industry: IndustryDefinition
var _cat: CompanyProfile
var _dog: CompanyProfile
var _news: NewsContent
var _chat: NpcChatContent


func before_each() -> void:
	_industry = IndustryDefinition.new()
	_industry.id = &"pets"
	_industry.display_name = "Pets"
	_cat = _company(&"cat", "Cat Co")
	_dog = _company(&"dog", "Dog Co")
	_news = NewsContent.new()
	_chat = NpcChatContent.new()


# ----------------------------------------------------------- placeholders

func test_placeholder_text_is_recognised() -> void:
	for text: String in [
		"", "   ", "IN THE NEWS: {company}, crash", "INDUSTRY REPORT: energy, down",
		"{industry}, rises sharply", "{company}, squeeze ends",
		"LAST MOVE (VALUE, bought): placeholder",
	]:
		assert_true(ContentCoverage.is_placeholder(text), "placeholder: '%s'" % text)


func test_written_text_is_not_a_placeholder() -> void:
	for text: String in [
		"Another boring year in {industry}",
		"{company} is looking flat as a pancake",
		"The news is in: nothing happened",
	]:
		assert_false(ContentCoverage.is_placeholder(text), "written: '%s'" % text)


# ----------------------------------------------------------- the four states

func test_a_line_for_the_company_fills_its_move() -> void:
	_news.company_news.append(_company_news(&"c1", &"cat", _bit(UP), "Written"))
	var row: Dictionary = _row(_coverage().company_rows(_cat), ContentCoverage.COMPANY_OWN_MOVE)
	assert_eq(_states(row), [_missing(), _missing(), _missing(), _done(), _missing()])
	assert_eq(row["cells"][UP]["ids"], ["c1"])


func test_only_placeholder_text_is_a_placeholder() -> void:
	_news.company_news.append(_company_news(&"c1", &"cat", _bit(UP), "IN THE NEWS: {company}, up"))
	var row: Dictionary = _row(_coverage().company_rows(_cat), ContentCoverage.COMPANY_OWN_MOVE)
	assert_eq(row["cells"][UP]["state"], ContentCoverage.State.PLACEHOLDER)


func test_a_line_for_any_company_is_generic_not_done() -> void:
	_news.company_news.append(_company_news(&"c1", &"", _bit(UP), "{company} did well"))
	var row: Dictionary = _row(_coverage().company_rows(_cat), ContentCoverage.COMPANY_OWN_MOVE)
	assert_eq(row["cells"][UP]["state"], ContentCoverage.State.GENERIC)


func test_a_line_for_another_company_does_not_count() -> void:
	_news.company_news.append(_company_news(&"c1", &"dog", _bit(UP), "Written"))
	var row: Dictionary = _row(_coverage().company_rows(_cat), ContentCoverage.COMPANY_OWN_MOVE)
	assert_eq(row["cells"][UP]["state"], ContentCoverage.State.MISSING)


func test_a_line_left_on_any_move_fills_no_move_slot() -> void:
	_news.company_news.append(_company_news(&"c1", &"cat", 0, "Written"))
	var row: Dictionary = _row(_coverage().company_rows(_cat), ContentCoverage.COMPANY_OWN_MOVE)
	assert_eq(_states(row), [_missing(), _missing(), _missing(), _missing(), _missing()])


# ----------------------------------------------------------- market news

func test_market_move_slots_need_the_matching_mood() -> void:
	_news.market_news.append(_market(&"m_bull_crash", &"cat", NewsBands.Mood.BULL, _bit(CRASH)))
	_news.market_news.append(_market(&"m_bear_down", &"cat", NewsBands.Mood.BEAR, _bit(DOWN)))
	_news.market_news.append(_market(&"m_any_up", &"cat", NewsBands.Mood.ANY, _bit(UP)))
	_news.market_news.append(_market(&"m_bear_flat", &"cat", NewsBands.Mood.BEAR, _bit(FLAT)))
	var row: Dictionary = _row(_coverage().company_rows(_cat), ContentCoverage.MARKET_MOVE)
	assert_eq(_states(row), [_missing(), _done(), _done(), _done(), _missing()],
		"bull:crash is not bear:crash; any mood fits up; either mood fits flat")


func test_own_move_slots_need_a_condition_on_the_company_and_any_market() -> void:
	var on_self: MarketNews = _market(&"m_self", &"cat", NewsBands.Mood.ANY, 0)
	on_self.move_conditions = [_condition(MoveCondition.Target.ITS_SUBJECT, &"", _bit(SURGE))]
	var by_name: MarketNews = _market(&"m_name", &"cat", NewsBands.Mood.ANY, 0)
	by_name.move_conditions = [_condition(MoveCondition.Target.COMPANY, &"cat", _bit(CRASH))]
	var with_mood: MarketNews = _market(&"m_mood", &"cat", NewsBands.Mood.BULL, 0)
	with_mood.move_conditions = [_condition(MoveCondition.Target.ITS_SUBJECT, &"", _bit(UP))]
	_news.market_news.append_array([on_self, by_name, with_mood])
	var row: Dictionary = _row(_coverage().company_rows(_cat), ContentCoverage.MARKET_OWN_MOVE)
	assert_eq(_states(row), [_done(), _missing(), _not_needed(), _missing(), _done()],
		"a line with a mood is not an any:any line; flat is not needed")


func test_own_move_flat_is_not_needed_and_counts_nowhere() -> void:
	# D355: market news on a subject's own flat move is not on the owner's list.
	var before: Array[int] = _coverage().totals()
	var flat: MarketNews = _market(&"m_flat", &"cat", NewsBands.Mood.ANY, 0)
	flat.move_conditions = [_condition(MoveCondition.Target.ITS_SUBJECT, &"", _bit(FLAT))]
	_news.market_news.append(flat)
	var coverage: ContentCoverage = _coverage()
	var rows: Array[Dictionary] = coverage.company_rows(_cat)
	var own: Dictionary = _row(rows, ContentCoverage.MARKET_OWN_MOVE)["cells"][FLAT]
	assert_eq(own["state"], ContentCoverage.State.NOT_NEEDED)
	assert_eq(own["ids"], ["m_flat"], "a line written anyway is still listed")
	assert_eq(_row(rows, ContentCoverage.COMPANY_PAIRED_OWN)["cells"][FLAT]["state"], ContentCoverage.State.NOT_NEEDED,
		"no paired slot for a slot that is not needed")
	assert_eq(_row(coverage.industry_rows(_industry), ContentCoverage.MARKET_OWN_MOVE)["cells"][FLAT]["state"],
		ContentCoverage.State.NOT_NEEDED)
	assert_eq(coverage.totals(), before, "neither written nor required")

func test_market_news_aimed_at_an_industry_fills_the_industry_not_its_companies() -> void:
	var line: MarketNews = _market(&"m_pets", &"", NewsBands.Mood.BEAR, _bit(CRASH))
	line.target_industry = &"pets"
	_news.market_news.append(line)
	var coverage: ContentCoverage = _coverage()
	assert_eq(_row(coverage.industry_rows(_industry), ContentCoverage.MARKET_MOVE)["cells"][CRASH]["state"],
		ContentCoverage.State.DONE)
	assert_eq(_row(coverage.company_rows(_cat), ContentCoverage.MARKET_MOVE)["cells"][CRASH]["state"],
		ContentCoverage.State.MISSING)


# ----------------------------------------------------------- industry news and whispers

func test_industry_news_on_a_company_move_needs_a_condition_naming_it() -> void:
	var report: IndustryReport = _report(&"r1", &"pets", 0)
	report.move_conditions = [_condition(MoveCondition.Target.COMPANY, &"cat", _bit(DOWN) | _bit(CRASH))]
	_news.industry_reports.append(report)
	var coverage: ContentCoverage = _coverage()
	var cat_row: Dictionary = _row(coverage.company_rows(_cat), ContentCoverage.INDUSTRY_COMPANY_MOVE)
	var dog_row: Dictionary = _row(coverage.company_rows(_dog), ContentCoverage.INDUSTRY_COMPANY_MOVE)
	assert_eq(_states(cat_row), [_done(), _done(), _missing(), _missing(), _missing()])
	assert_eq(_states(dog_row), [_missing(), _missing(), _missing(), _missing(), _missing()])


func test_an_industry_lists_a_company_move_row_for_each_member() -> void:
	var keys: Array[StringName] = []
	for row: Dictionary in _coverage().industry_rows(_industry):
		keys.append(row["key"])
	assert_eq(keys.count(ContentCoverage.INDUSTRY_COMPANY_MOVE), 2)


func test_whispers_fill_their_outcomes_and_generic_ones_respect_the_industry() -> void:
	_news.whispers.append(_whisper(&"w_cat", NewsBands.Subject.COMPANY, &"cat", &"", _bit(CRASH)))
	_news.whispers.append(_whisper(&"w_pets", NewsBands.Subject.COMPANY, &"", &"pets", _bit(UP)))
	_news.whispers.append(_whisper(&"w_other", NewsBands.Subject.COMPANY, &"", &"cars", _bit(FLAT)))
	var row: Dictionary = _row(_coverage().company_rows(_cat), ContentCoverage.WHISPER)
	assert_eq(_states(row), [_done(), _missing(), _not_needed(), _generic(), _missing()])


func test_a_whisper_telling_holds_is_not_needed_and_counts_nowhere() -> void:
	# D364: a whisper never tells holds, for a company or an industry.
	var before: Array[int] = _coverage().totals()
	_news.whispers.append(_whisper(&"w_cat_flat", NewsBands.Subject.COMPANY, &"cat", &"", _bit(FLAT)))
	_news.whispers.append(_whisper(&"w_pets_flat", NewsBands.Subject.INDUSTRY, &"pets", &"", _bit(FLAT)))
	var coverage: ContentCoverage = _coverage()
	var company: Dictionary = _row(coverage.company_rows(_cat), ContentCoverage.WHISPER)["cells"][FLAT]
	var industry: Dictionary = _row(coverage.industry_rows(_industry), ContentCoverage.WHISPER)["cells"][FLAT]
	assert_eq(company["state"], ContentCoverage.State.NOT_NEEDED)
	assert_eq(company["ids"], ["w_cat_flat"], "a line written anyway is still listed")
	assert_eq(industry["state"], ContentCoverage.State.NOT_NEEDED)
	assert_eq(industry["ids"], ["w_pets_flat"])
	assert_eq(coverage.totals(), before, "neither written nor required")


func test_generic_squeeze_whispers_fill_numbered_slots() -> void:
	_news.whispers.append(_whisper(&"s1", NewsBands.Subject.SQUEEZE, &"", &"", 0))
	_news.whispers.append(_whisper(&"s2", NewsBands.Subject.SQUEEZE, &"", &"", 0))
	_news.whispers.append(_whisper(&"e1", NewsBands.Subject.CRASH, &"", &"", 0, "{company}, squeeze ends"))
	var rows: Array[Dictionary] = _coverage().global_rows()
	assert_eq(_states(_row(rows, ContentCoverage.SQUEEZE_WHISPER)), [_done(), _done(), _missing(), _missing(), _missing()])
	assert_eq(_states(_row(rows, ContentCoverage.SQUEEZE_ENDS_WHISPER)), [_placeholder(), _missing(), _missing(), _missing(), _missing()])


# ----------------------------------------------------------- chains and pairs

func test_both_ends_of_a_chain_fill_nothing() -> void:
	var first: CompanyNews = _company_news(&"first", &"cat", _bit(UP), "Written")
	var later: CompanyNews = _company_news(&"later", &"cat", _bit(DOWN), "Written")
	later.requires = [&"first"]
	_news.company_news.append_array([first, later])
	var coverage: ContentCoverage = _coverage()
	assert_true(coverage.is_chained(&"first"))
	assert_true(coverage.is_chained(&"later"))
	var row: Dictionary = _row(coverage.company_rows(_cat), ContentCoverage.COMPANY_OWN_MOVE)
	assert_eq(_states(row), [_missing(), _missing(), _missing(), _missing(), _missing()])


func test_a_same_year_pair_fills_the_market_slot_and_the_optional_paired_slot() -> void:
	var market: MarketNews = _market(&"m1", &"cat", NewsBands.Mood.BULL, _bit(UP))
	var paired: CompanyNews = _company_news(&"c1", &"cat", _bit(UP), "Written")
	paired.requires_same_year = [&"m1"]
	_news.market_news.append(market)
	_news.company_news.append(paired)
	var coverage: ContentCoverage = _coverage()
	assert_false(coverage.is_chained(&"m1"))
	assert_eq(coverage.paired_with(&"c1"), &"m1")
	var rows: Array[Dictionary] = coverage.company_rows(_cat)
	assert_eq(_row(rows, ContentCoverage.MARKET_MOVE)["cells"][UP]["state"], ContentCoverage.State.DONE)
	assert_eq(_row(rows, ContentCoverage.COMPANY_PAIRED_MARKET)["cells"][UP]["state"], ContentCoverage.State.DONE)
	assert_eq(_row(rows, ContentCoverage.COMPANY_OWN_MOVE)["cells"][UP]["state"], ContentCoverage.State.MISSING,
		"a paired line is not also an own-move line")


func test_a_pair_whose_market_line_is_also_followed_up_is_a_chain() -> void:
	var market: MarketNews = _market(&"m1", &"cat", NewsBands.Mood.BULL, _bit(UP))
	var paired: CompanyNews = _company_news(&"c1", &"cat", _bit(UP), "Written")
	paired.requires_same_year = [&"m1"]
	var sequel: MarketNews = _market(&"m2", &"cat", NewsBands.Mood.BULL, _bit(SURGE))
	sequel.requires = [&"m1"]
	_news.market_news.append_array([market, sequel])
	_news.company_news.append(paired)
	var coverage: ContentCoverage = _coverage()
	assert_true(coverage.is_chained(&"m1"))
	assert_true(coverage.is_chained(&"c1"))
	assert_eq(coverage.paired_with(&"c1"), &"")


func test_a_pair_for_another_company_is_a_chain() -> void:
	var market: MarketNews = _market(&"m1", &"dog", NewsBands.Mood.BULL, _bit(UP))
	var paired: CompanyNews = _company_news(&"c1", &"cat", _bit(UP), "Written")
	paired.requires_same_year = [&"m1"]
	_news.market_news.append(market)
	_news.company_news.append(paired)
	assert_true(_coverage().is_chained(&"c1"))


# ----------------------------------------------------------- requirements and totals

func test_an_optional_row_counts_toward_nothing() -> void:
	var paired: CompanyNews = _company_news(&"c1", &"cat", _bit(UP), "Written")
	paired.requires_same_year = [&"m1"]
	_news.market_news.append(_market(&"m1", &"cat", NewsBands.Mood.BULL, _bit(UP)))
	_news.company_news.append(paired)
	var all_required: Array[int] = _coverage().totals()
	var paired_optional: Array[int] = _coverage({ContentCoverage.COMPANY_PAIRED_MARKET: false}).totals()
	assert_eq(all_required[0] - paired_optional[0], 1, "one fewer written")
	assert_eq(all_required[1] - paired_optional[1], 10, "two companies' five slots fewer required")


func test_chat_counts_written_replies_per_role() -> void:
	_chat.lines.append(_chat_line(NpcChatLine.Topic.GREETING, NpcStrategy.Value.VALUE, "Hello there"))
	_chat.lines.append(_chat_line(NpcChatLine.Topic.SIGN_OFF, NpcStrategy.Value.VALUE, "SIGN OFF (VALUE): placeholder"))
	var roles: Array[Dictionary] = _coverage().chat_roles()
	assert_eq(roles.size(), NpcStrategy.ALL.size())
	assert_eq(roles[0]["role"], "VALUE")
	assert_eq(roles[0]["slots"], 20)
	assert_eq(roles[0]["done"], 1)


func test_the_requirements_file_reads_and_leaves_stretch_goals_optional() -> void:
	var required: Dictionary[StringName, bool] = CoveragePage.read_requirements(CoveragePage.REQUIREMENTS_PATH)
	for key: StringName in ContentCoverage.KIND_LABELS:
		assert_true(required.has(key), "requirements.cfg lists %s" % key)
	assert_false(required[ContentCoverage.COMPANY_PAIRED_MARKET])
	assert_false(required[ContentCoverage.COMPANY_PAIRED_OWN])
	assert_false(required[ContentCoverage.COMPANY_INDUSTRY_MOVE])
	assert_true(required[ContentCoverage.MARKET_MOVE])


func test_the_real_content_requires_the_owners_list() -> void:
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	var required: Dictionary[StringName, bool] = CoveragePage.read_requirements(CoveragePage.REQUIREMENTS_PATH)
	var coverage := ContentCoverage.new(library.companies, library.industries, library.news, library.chat, required)
	var chat_slots: int = 0
	for role: Dictionary in coverage.chat_roles():
		chat_slots += role["slots"]
	# 23 a company (9 market news - no own-move flat, D355 - 5 company news,
	# 5 industry news on its move, 4 whispers - no holds, D364), 18 an industry
	# (9 market news, 5 industry news, 4 whispers), 10 generic squeeze whispers
	# and every chat reply.
	var expected: int = library.companies.size() * 23 + library.industries.size() * 18 + 10 + chat_slots
	var totals: Array[int] = coverage.totals()
	assert_eq(totals[1], expected)
	assert_between(totals[0], 1, totals[1])


func test_the_page_carries_the_data_and_refuses_a_template_without_its_marker() -> void:
	var coverage: ContentCoverage = _coverage()
	var industries: Array[IndustryDefinition] = [_industry]
	var page_data: Dictionary = CoveragePage.data(coverage, industries, [] as Array[String], "now")
	var page: String = CoveragePage.render("<script>const DATA = /*DATA*/null;</script>", page_data)
	assert_true(page.contains("\"generated\":\"now\""))
	assert_true(page.contains("Cat Co"))
	assert_eq(CoveragePage.render("<p>no marker</p>", page_data), "")


# The report is published on the same origin as the phone news page and its
# token (decisions.md D362): no text in the data may end the page's script.
func test_the_page_data_cannot_close_its_script() -> void:
	var page_data: Dictionary = {"errors": ["Bad </script><script>alert(1)</script> & more"]}
	var page: String = CoveragePage.render("<script>const DATA = /*DATA*/null;</script>", page_data)
	assert_eq(page.count("</script>"), 1, "only the template's own closing tag")
	assert_false(page.contains("&"))
	var json: String = page.trim_prefix("<script>const DATA = ").trim_suffix(";</script>")
	var parsed: Variant = JSON.parse_string(json)
	assert_true(parsed is Dictionary)
	if parsed is Dictionary:
		var errors: Array = (parsed as Dictionary)["errors"]
		assert_eq(errors[0], page_data["errors"][0], "the escapes read back as the same text")


## The Overall table's sums (D366): the required kinds add up to the totals,
## chat last, an optional row listed but counted apart, and a company's
## industry-news row counted once, on the company.
func test_the_sums_by_kind_add_up_to_the_totals() -> void:
	var required: Dictionary[StringName, bool] = CoveragePage.read_requirements(CoveragePage.REQUIREMENTS_PATH)
	var coverage: ContentCoverage = _coverage(required)
	var industries: Array[IndustryDefinition] = [_industry]
	var kinds: Array[Dictionary] = CoveragePage.kinds(coverage, industries)
	var done: int = 0
	var total: int = 0
	var optional: int = 0
	for kind: Dictionary in kinds:
		if kind["required"]:
			done += kind["done"]
			total += kind["total"]
		else:
			optional += 1
	var totals: Array[int] = coverage.totals()
	assert_eq([done, total], [totals[0], totals[1]])
	assert_gt(optional, 0, "the optional paired rows are listed")
	assert_eq(kinds[-1]["label"], "Desk-trader chat replies")
	assert_true(CoveragePage.data(coverage, industries, [] as Array[String], "now").has("kinds"))


func test_the_sums_by_kind_count_a_written_line() -> void:
	_news.company_news.append(_company_news(&"cnews_cat_crash_1", &"cat", _bit(CRASH), "Cat words"))
	var kinds_before: Array[Dictionary] = CoveragePage.kinds(_coverage(), [_industry] as Array[IndustryDefinition])
	var written: int = 0
	for kind: Dictionary in kinds_before:
		written += kind["done"]
	assert_eq(written, 1)


func test_the_shipped_template_has_its_marker() -> void:
	var template: String = FileAccess.get_file_as_string(CoveragePage.TEMPLATE_PATH)
	assert_true(template.contains(CoveragePage.DATA_MARKER))


# ----------------------------------------------------------- helpers

func _coverage(required: Dictionary[StringName, bool] = {}) -> ContentCoverage:
	var companies: Array[CompanyProfile] = [_cat, _dog]
	var industries: Array[IndustryDefinition] = [_industry]
	return ContentCoverage.new(companies, industries, _news, _chat, required)


func _company(id: StringName, name: String) -> CompanyProfile:
	var company := CompanyProfile.new()
	company.id = id
	company.display_name = name
	company.industry = &"pets"
	return company


func _bit(index: int) -> int:
	return 1 << index


func _market(id: StringName, company_id: StringName, mood: NewsBands.Mood, moves: int) -> MarketNews:
	var line := MarketNews.new()
	line.id = id
	line.target_company = company_id
	line.mood = mood
	line.moves = moves
	line.headline = "A headline"
	return line


func _company_news(id: StringName, company_id: StringName, moves: int, text: String) -> CompanyNews:
	var line := CompanyNews.new()
	line.id = id
	line.company_id = company_id
	line.moves = moves
	line.text = text
	return line


func _report(id: StringName, industry_id: StringName, moves: int) -> IndustryReport:
	var line := IndustryReport.new()
	line.id = id
	line.industry_id = industry_id
	line.moves = moves
	line.text = "Written"
	return line


func _whisper(
	id: StringName,
	about: NewsBands.Subject,
	subject: StringName,
	subject_industry: StringName,
	outcomes: int,
	text: String = "Written",
) -> Whisper:
	var line := Whisper.new()
	line.id = id
	line.about = about
	line.subject = subject
	line.subject_industry = subject_industry
	line.outcomes = outcomes
	line.text = text
	return line


func _condition(target: MoveCondition.Target, target_id: StringName, moves: int) -> MoveCondition:
	var condition := MoveCondition.new()
	condition.target = target
	condition.target_id = target_id
	condition.moves = moves
	return condition


func _chat_line(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, text: String) -> NpcChatLine:
	var line := NpcChatLine.new()
	line.topic = topic
	line.strategy = strategy
	line.text = text
	return line


func _row(rows: Array[Dictionary], key: StringName) -> Dictionary:
	for row: Dictionary in rows:
		if row["key"] == key:
			return row
	return {}


func _states(row: Dictionary) -> Array:
	var states: Array = []
	for cell: Dictionary in row["cells"]:
		states.append(cell["state"])
	return states


func _done() -> ContentCoverage.State:
	return ContentCoverage.State.DONE


func _missing() -> ContentCoverage.State:
	return ContentCoverage.State.MISSING


func _not_needed() -> ContentCoverage.State:
	return ContentCoverage.State.NOT_NEEDED


func _generic() -> ContentCoverage.State:
	return ContentCoverage.State.GENERIC


func _placeholder() -> ContentCoverage.State:
	return ContentCoverage.State.PLACEHOLDER
