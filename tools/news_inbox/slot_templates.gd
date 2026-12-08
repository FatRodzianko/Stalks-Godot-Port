class_name SlotTemplates
extends RefCounted
## For one cell of the content coverage page (decisions.md D346): a new, empty
## news line that fills it once its words are written (decisions.md D356). The
## remote news editor's form starts from this line; the owner adds only the
## words, and for market news the effect amount.
##
## **One place for the mapping.** Which fields make a line fill a slot is
## `ContentCoverage`'s rule. This is its inverse, and the two must agree, so
## `tests/unit/test_news_inbox.gd` builds the line for **every** cell of every
## company and industry, adds it to the content, counts again, and expects
## that cell to read DONE. If the coverage rules change and this does not, that
## test fails (D60).
##
## **The paired company news rows** (D361) get a line only for a market line
## to pair with, `pair`, one of `pair_candidates`: the company news line then
## names that market line in `requires_same_year`, which is all a pair is
## (`ContentCoverage`'s pairing rule).
##
## Rows this does not make a line for, and why:
## - a paired row with no market line to pair with;
## - a cell that is not needed: market news on its own flat move (D355), a
##   whisper telling holds (D364);
## - desk-trader chat replies: they live in the traders' own files.
##
## Pure logic: no nodes, no file access.


## The kinds a request may name, as the page names them.
const KIND_NAMES: Dictionary[NewsKind.Value, String] = {
	NewsKind.Value.MARKET: "market_news",
	NewsKind.Value.INDUSTRY: "industry_report",
	NewsKind.Value.COMPANY: "company_news",
	NewsKind.Value.WHISPER: "whisper",
}

## A new market line's effect amount, by the move its cell is for (D369):
## crash -10, down -5, flat 5, up 10, surge 15. Only where it starts: the
## owner can change it before saving.
const DEFAULT_AMOUNTS: Dictionary[NewsBands.Move, int] = {
	NewsBands.Move.CRASH: -10,
	NewsBands.Move.DOWN: -5,
	NewsBands.Move.FLAT: 5,
	NewsBands.Move.UP: 10,
	NewsBands.Move.SURGE: 15,
}


## The new line for `cell` (0 to 4) of the row `row_key` of `subject`, or null
## when this row or cell is not written this way. `subject_is_industry` says
## whether `subject` is an industry id; for the generic squeeze rows it is
## ignored. `companies` gives a company's industry. `pair` is the market line
## a paired row's line goes with, and is needed for those rows only.
static func make_line(
	row_key: StringName,
	subject: StringName,
	subject_is_industry: bool,
	cell: int,
	companies: Array[CompanyProfile],
	pair: StringName = &"",
) -> Resource:
	if cell < 0 or cell >= ContentCoverage.MOVES.size():
		return null
	var move: NewsBands.Move = ContentCoverage.MOVES[cell]
	match row_key:
		ContentCoverage.MARKET_MOVE:
			var market: MarketNews = _market_at(subject, subject_is_industry)
			market.mood = ContentCoverage.MARKET_MOODS[cell]
			market.moves = NewsBands.bit(move)
			market.amount = DEFAULT_AMOUNTS[move]
			return market
		ContentCoverage.MARKET_OWN_MOVE:
			if move == ContentCoverage.OWN_MOVE_NOT_NEEDED:
				return null
			var own: MarketNews = _market_at(subject, subject_is_industry)
			own.move_conditions = [_condition(MoveCondition.Target.ITS_SUBJECT, &"", move)]
			own.amount = DEFAULT_AMOUNTS[move]
			return own
		ContentCoverage.COMPANY_OWN_MOVE:
			if subject_is_industry:
				return null
			var company: CompanyNews = CompanyNews.new()
			company.company_id = subject
			company.moves = NewsBands.bit(move)
			return company
		ContentCoverage.COMPANY_PAIRED_MARKET, ContentCoverage.COMPANY_PAIRED_OWN:
			if subject_is_industry or pair.is_empty():
				return null
			if row_key == ContentCoverage.COMPANY_PAIRED_OWN and move == ContentCoverage.OWN_MOVE_NOT_NEEDED:
				return null
			var paired: CompanyNews = CompanyNews.new()
			paired.company_id = subject
			paired.requires_same_year = [pair]
			return paired
		ContentCoverage.COMPANY_INDUSTRY_MOVE:
			if subject_is_industry:
				return null
			var on_industry: CompanyNews = CompanyNews.new()
			on_industry.company_id = subject
			on_industry.move_conditions = [_condition(MoveCondition.Target.ITS_INDUSTRY, &"", move)]
			return on_industry
		ContentCoverage.INDUSTRY_OWN_MOVE:
			if not subject_is_industry:
				return null
			var report: IndustryReport = IndustryReport.new()
			report.industry_id = subject
			report.moves = NewsBands.bit(move)
			return report
		ContentCoverage.INDUSTRY_COMPANY_MOVE:
			var profile: CompanyProfile = _company(companies, subject)
			if subject_is_industry or profile == null:
				return null
			var about_company: IndustryReport = IndustryReport.new()
			about_company.industry_id = profile.industry
			about_company.move_conditions = [_condition(MoveCondition.Target.COMPANY, subject, move)]
			return about_company
		ContentCoverage.WHISPER:
			if cell + 1 == ContentCoverage.WHISPER_NOT_NEEDED:
				return null
			var whisper: Whisper = Whisper.new()
			if subject_is_industry:
				whisper.about = NewsBands.Subject.INDUSTRY
			else:
				whisper.about = NewsBands.Subject.COMPANY
			whisper.subject = subject
			whisper.outcomes = NewsBands.bit(cell + 1)
			return whisper
		ContentCoverage.SQUEEZE_WHISPER:
			var squeeze: Whisper = Whisper.new()
			squeeze.about = NewsBands.Subject.SQUEEZE
			return squeeze
		ContentCoverage.SQUEEZE_ENDS_WHISPER:
			var ends: Whisper = Whisper.new()
			ends.about = NewsBands.Subject.CRASH
			return ends
	return null


## The market row a paired row pairs with, or empty for any other row.
static func market_row_of(row_key: StringName) -> StringName:
	match row_key:
		ContentCoverage.COMPANY_PAIRED_MARKET:
			return ContentCoverage.MARKET_MOVE
		ContentCoverage.COMPANY_PAIRED_OWN:
			return ContentCoverage.MARKET_OWN_MOVE
	return &""


## The market lines a new paired line for `company` may go with, from
## `market_ids`, the lines in the market cell beside it: aimed at the company
## itself, linked to nothing, and with nothing linked to them yet. A second
## line linked to the same market line would break the pair, so a market line
## that has one is not offered (`ContentCoverage`'s pairing rule).
static func pair_candidates(news: NewsContent, market_ids: Array, company: StringName) -> Array[String]:
	var linked: Dictionary[StringName, bool] = {}
	for line: Resource in news.all_lines():
		for field: StringName in [&"requires", &"requires_same_year"]:
			var links: Variant = line.get(field)
			if links is Array:
				for id: Variant in links:
					linked[StringName(str(id))] = true
	var candidates: Array[String] = []
	for line: MarketNews in news.market_news:
		if not market_ids.has(String(line.id)) or line.target_company != company or linked.has(line.id):
			continue
		# Market news has no same-year links of its own, only `requires`.
		if not line.requires.is_empty():
			continue
		candidates.append(String(line.id))
	return candidates


## What the page shows of a cell's line before the words are written: its
## kind (`KIND_NAMES`), the fields the slot fixes as one line of text, the
## `{tokens}` its text may use, and for market news `defaults`, the amount the
## form starts with. Empty when `line` is null.
static func describe(line: Resource) -> Dictionary:
	if line == null:
		return {}
	var kind: NewsKind.Value = NewsKind.of(line) as NewsKind.Value
	# The amount is only where the form starts (D369), not a field the slot
	# fixes, so it is left out of `fixed` and sent as `defaults`.
	var fixed_line: Resource = line
	var defaults: Dictionary = {}
	if line is MarketNews:
		defaults["amount"] = (line as MarketNews).amount
		fixed_line = line.duplicate()
		fixed_line.set("amount", 0)
	var shown: Dictionary = {
		"kind": KIND_NAMES[kind],
		"fixed": NewsItemSummary.conditions(fixed_line),
		"tokens": tokens_for(line),
	}
	if not defaults.is_empty():
		shown["defaults"] = defaults
	return shown


## The `{tokens}` a line's text may use: the ones the content validator
## accepts for its kind (`ContentLibrary._validate_news`). A market headline
## takes none.
static func tokens_for(line: Resource) -> Array[String]:
	var industry_only: Array[String] = [NewsSelector.INDUSTRY_TOKEN]
	var company_and_industry: Array[String] = [NewsSelector.COMPANY_TOKEN, NewsSelector.INDUSTRY_TOKEN]
	if line is IndustryReport:
		return industry_only
	if line is Whisper and (line as Whisper).about == NewsBands.Subject.INDUSTRY:
		return industry_only
	return company_and_industry


static func _market_at(subject: StringName, subject_is_industry: bool) -> MarketNews:
	var market: MarketNews = MarketNews.new()
	if subject_is_industry:
		market.target_industry = subject
	else:
		market.target_company = subject
	return market


static func _condition(target: MoveCondition.Target, target_id: StringName, move: NewsBands.Move) -> MoveCondition:
	var condition: MoveCondition = MoveCondition.new()
	condition.target = target
	condition.target_id = target_id
	condition.moves = NewsBands.bit(move)
	return condition


static func _company(companies: Array[CompanyProfile], id: StringName) -> CompanyProfile:
	for company: CompanyProfile in companies:
		if company.id == id:
			return company
	return null
