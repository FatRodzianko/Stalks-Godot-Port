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
## Rows this does not make a line for, and why:
## - the paired company news rows: their line needs a same-year link to the
##   market line in the paired cell, which is chain design and belongs in the
##   News Flow Chart;
## - a cell that is not needed (D355);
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


## The new line for `cell` (0 to 4) of the row `row_key` of `subject`, or null
## when this row or cell is not written this way. `subject_is_industry` says
## whether `subject` is an industry id; for the generic squeeze rows it is
## ignored. `companies` gives a company's industry.
static func make_line(
	row_key: StringName,
	subject: StringName,
	subject_is_industry: bool,
	cell: int,
	companies: Array[CompanyProfile],
) -> Resource:
	if cell < 0 or cell >= ContentCoverage.MOVES.size():
		return null
	var move: NewsBands.Move = ContentCoverage.MOVES[cell]
	match row_key:
		ContentCoverage.MARKET_MOVE:
			var market: MarketNews = _market_at(subject, subject_is_industry)
			market.mood = ContentCoverage.MARKET_MOODS[cell]
			market.moves = NewsBands.bit(move)
			return market
		ContentCoverage.MARKET_OWN_MOVE:
			if move == ContentCoverage.OWN_MOVE_NOT_NEEDED:
				return null
			var own: MarketNews = _market_at(subject, subject_is_industry)
			own.move_conditions = [_condition(MoveCondition.Target.ITS_SUBJECT, &"", move)]
			return own
		ContentCoverage.COMPANY_OWN_MOVE:
			if subject_is_industry:
				return null
			var company: CompanyNews = CompanyNews.new()
			company.company_id = subject
			company.moves = NewsBands.bit(move)
			return company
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


## What the page shows of a cell's line before the words are written: its
## kind (`KIND_NAMES`), the fields the slot fixes as one line of text, and the
## `{tokens}` its text may use. Empty when `line` is null.
static func describe(line: Resource) -> Dictionary:
	if line == null:
		return {}
	var kind: NewsKind.Value = NewsKind.of(line) as NewsKind.Value
	return {
		"kind": KIND_NAMES[kind],
		"fixed": NewsItemSummary.conditions(line),
		"tokens": tokens_for(line),
	}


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
