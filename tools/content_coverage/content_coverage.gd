class_name ContentCoverage
extends RefCounted
## What StalkleHeads writing is done and what is still to write, worked out
## from the content files themselves (decisions.md D346). The owner's list of
## what each company and industry needs is turned into **slots**: one news line,
## whisper or chat reply for one subject and one move. This class decides, for
## each slot, whether a line fills it. `tools/content_coverage.gd` runs it and
## writes the page; docs/development.md, "Checking what is left to write",
## explains how to read it.
##
## **Why it is computed, not tracked.** Every line already says which company,
## industry and moves it is for. A list kept by hand beside the files would
## copy those facts and drift from them (D60). This reads them.
##
## A slot is one of:
## - DONE: a line written for this subject fits it.
## - PLACEHOLDER: the only lines for this subject that fit still hold their
##   placeholder text (`is_placeholder`).
## - GENERIC: nothing for this subject, but a line for any company (or any
##   company of its industry, or any industry) fits. The game would show it,
##   but it is not this subject's own, so it does not count.
## - MISSING: nothing fits at all.
## - NOT_NEEDED: the owner's list has no slot here, so it counts nowhere.
##   Two cases: market news on a subject's own **flat** move (D355), and a
##   whisper telling **holds** (D364: a whisper never says it). Its `ids`
##   still lists any line written for it.
##
## **Chains are left out.** A line linked to another by `requires` or
## `requires_same_year`, at either end, is part of a story of its own and
## fills no slot. One exception, a **pair**: a company news line whose only
## link is a same-year link to a market news line for the same company,
## where that market line has no `requires` and nothing else links to it. The
## market line then fills its slot as usual, and the company line fills the
## matching optional PAIRED slot.
##
## Pure logic: no nodes, no file access. The caller loads the content.


enum State { DONE, PLACEHOLDER, GENERIC, MISSING, NOT_NEEDED }

## Each row's key, as `requirements.cfg` names it.
const MARKET_MOVE: StringName = &"market_news_market_move"
const MARKET_OWN_MOVE: StringName = &"market_news_own_move"
const COMPANY_OWN_MOVE: StringName = &"company_news_own_move"
const COMPANY_PAIRED_MARKET: StringName = &"company_news_paired_market_move"
const COMPANY_PAIRED_OWN: StringName = &"company_news_paired_own_move"
const COMPANY_INDUSTRY_MOVE: StringName = &"company_news_industry_move"
const INDUSTRY_OWN_MOVE: StringName = &"industry_news_own_move"
const INDUSTRY_COMPANY_MOVE: StringName = &"industry_news_company_move"
const WHISPER: StringName = &"whisper"
const SQUEEZE_WHISPER: StringName = &"squeeze_whisper"
const SQUEEZE_ENDS_WHISPER: StringName = &"squeeze_ends_whisper"
const CHAT: StringName = &"chat_reply"

## Each row key's name for its kind of line, as the totals list it. A row's own
## label can be narrower ("Industry news · Meowly move").
const KIND_LABELS: Dictionary[StringName, String] = {
	MARKET_MOVE: "Market news · market move",
	MARKET_OWN_MOVE: "Market news · own move",
	COMPANY_OWN_MOVE: "Company news · own move",
	COMPANY_PAIRED_MARKET: "Company news · paired with market move",
	COMPANY_PAIRED_OWN: "Company news · paired with own move",
	COMPANY_INDUSTRY_MOVE: "Company news · its industry's move",
	INDUSTRY_OWN_MOVE: "Industry news · industry move",
	INDUSTRY_COMPANY_MOVE: "Industry news · company move",
	WHISPER: "Whispers",
	SQUEEZE_WHISPER: "Squeeze whispers",
	SQUEEZE_ENDS_WHISPER: "Squeeze-ends whispers",
}

## How many lines of each generic whisper the owner asked for.
const GENERIC_WHISPERS: int = 5

## The five moves in `NewsBands.Move` order, without ANY.
const MOVES: Array[NewsBands.Move] = [
	NewsBands.Move.CRASH, NewsBands.Move.DOWN, NewsBands.Move.FLAT,
	NewsBands.Move.UP, NewsBands.Move.SURGE,
]

## The move market news on a subject's own move is not needed for: a subject
## holding flat is not news worth a market headline (decisions.md D355).
const OWN_MOVE_NOT_NEEDED: NewsBands.Move = NewsBands.Move.FLAT

## The whisper outcome no slot is needed for: a whisper never tells it
## (`WhisperRules.distort`, decisions.md D364), so no line for it is shown.
const WHISPER_NOT_NEEDED: NewsBands.Outlook = NewsBands.Outlook.HOLDS

## The mood each market-move slot is written for: a crash or a fall is a bear
## year's, a rise a bull year's, and a flat year either. A line whose mood is
## ANY fits every one of them.
const MARKET_MOODS: Array[NewsBands.Mood] = [
	NewsBands.Mood.BEAR, NewsBands.Mood.BEAR, NewsBands.Mood.ANY,
	NewsBands.Mood.BULL, NewsBands.Mood.BULL,
]

## Text a placeholder starts with. News placeholders name their slot in capitals
## (`INDUSTRY REPORT: energy, down`), as docs/stalkleheads-design.md §8.3 says.
const PLACEHOLDER_PREFIXES: Array[String] = [
	"IN THE NEWS:", "INDUSTRY REPORT:", "MARKET NEWS:",
]


var _companies: Array[CompanyProfile] = []
var _industries: Array[IndustryDefinition] = []
var _news: NewsContent
var _chat: NpcChatContent
var _required: Dictionary[StringName, bool] = {}

## Ids of lines in a chain, which fill no slot.
var _chained: Dictionary[StringName, bool] = {}
## Company news id -> the market news id it is paired with.
var _paired: Dictionary[StringName, StringName] = {}


## `required` maps a row key to whether it counts. A row it leaves out counts.
func _init(
	companies: Array[CompanyProfile],
	industries: Array[IndustryDefinition],
	news: NewsContent,
	chat: NpcChatContent,
	required: Dictionary[StringName, bool] = {},
) -> void:
	_companies = companies
	_industries = industries
	_news = news
	_chat = chat
	_required = required
	_find_chains()


## True when `text` is still a placeholder rather than the owner's words:
## empty, a news placeholder naming its slot (`IN THE NEWS: {company}, crash`,
## `{industry}, rises sharply`) or a chat placeholder
## (`GREETING (VALUE): placeholder`, from `NpcChatLine.placeholder_for`).
static func is_placeholder(text: String) -> bool:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return true
	if trimmed.ends_with(": placeholder"):
		return true
	for prefix: String in PLACEHOLDER_PREFIXES:
		if trimmed.begins_with(prefix):
			return true
	var pattern: RegEx = RegEx.create_from_string("^\\{(company|industry)\\}, [a-z ]+$")
	return pattern.search(trimmed) != null


## True when `id` is part of a chain and so fills no slot.
func is_chained(id: StringName) -> bool:
	return _chained.has(id)


## The market news id a company news line is paired with, or empty.
func paired_with(company_news_id: StringName) -> StringName:
	return _paired.get(company_news_id, &"")


## Whether a row counts toward the totals.
func is_required(key: StringName) -> bool:
	return _required.get(key, true)


## The rows for one company: each a Dictionary with `label`, `key`, `kind`
## (`KIND_LABELS`), `required` and `cells`, five cells in move (or outcome)
## order. A cell is a Dictionary with `state` (a `State`) and `ids`, the ids
## of the lines that put it in that state.
func company_rows(company: CompanyProfile) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var market_move: Array[Dictionary] = _market_move_cells(company.id, &"")
	var market_own: Array[Dictionary] = _market_own_cells(company.id, &"")
	rows.append(_row("Market news · market move", MARKET_MOVE, market_move))
	rows.append(_row("Market news · its own move", MARKET_OWN_MOVE, market_own))
	rows.append(_row("Company news · its own move", COMPANY_OWN_MOVE, _company_own_cells(company)))
	rows.append(_row("Company news · paired with market move", COMPANY_PAIRED_MARKET, _paired_cells(market_move)))
	rows.append(_row("Company news · paired with its own move", COMPANY_PAIRED_OWN, _paired_cells(market_own)))
	rows.append(_row("Company news · its industry's move", COMPANY_INDUSTRY_MOVE, _company_industry_cells(company)))
	rows.append(_row("Industry news · this company's move", INDUSTRY_COMPANY_MOVE, _industry_company_cells(company)))
	rows.append(_row("Whisper · next year's outcome", WHISPER, _company_whisper_cells(company)))
	return rows


## The rows for one industry, its companies' industry-news rows included.
func industry_rows(industry: IndustryDefinition) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	rows.append(_row("Market news · market move", MARKET_MOVE, _market_move_cells(&"", industry.id)))
	rows.append(_row("Market news · its own move", MARKET_OWN_MOVE, _market_own_cells(&"", industry.id)))
	rows.append(_row("Industry news · its own move", INDUSTRY_OWN_MOVE, _industry_own_cells(industry)))
	for company: CompanyProfile in companies_of(industry.id):
		var label: String = "Industry news · %s move" % company.display_name
		rows.append(_row(label, INDUSTRY_COMPANY_MOVE, _industry_company_cells(company)))
	rows.append(_row("Whisper · next year's outcome", WHISPER, _industry_whisper_cells(industry)))
	return rows


## The rows that belong to no company or industry: the generic squeeze and
## squeeze-ends whispers.
func global_rows() -> Array[Dictionary]:
	var squeezes: Array[Whisper] = []
	var ends: Array[Whisper] = []
	for whisper: Whisper in _news.whispers:
		if is_chained(whisper.id):
			continue
		if whisper.about == NewsBands.Subject.SQUEEZE:
			squeezes.append(whisper)
		elif whisper.about == NewsBands.Subject.CRASH:
			ends.append(whisper)
	var rows: Array[Dictionary] = []
	rows.append(_row("Squeeze whispers", SQUEEZE_WHISPER, _counted_cells(squeezes)))
	rows.append(_row("Squeeze-ends whispers", SQUEEZE_ENDS_WHISPER, _counted_cells(ends)))
	return rows


## For each desk role, how many reply slots it has (`NpcChatLine.cases_for`
## over every topic) and how many hold written text: a Dictionary with `role`,
## `slots` and `done`, in `NpcStrategy.ALL` order.
func chat_roles() -> Array[Dictionary]:
	var roles: Array[Dictionary] = []
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		var slots: int = 0
		var done: int = 0
		for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				slots += 1
				if is_chat_written(topic, strategy, value):
					done += 1
		roles.append({
			"role": NpcStrategy.Value.keys()[strategy],
			"slots": slots,
			"done": done,
		})
	return roles


## The industry's companies, in display-name order.
func companies_of(industry_id: StringName) -> Array[CompanyProfile]:
	var members: Array[CompanyProfile] = []
	for company: CompanyProfile in sorted_companies():
		if company.industry == industry_id:
			members.append(company)
	return members


## Every company, in display-name order, the order the page lists them.
func sorted_companies() -> Array[CompanyProfile]:
	var sorted: Array[CompanyProfile] = _companies.duplicate()
	sorted.sort_custom(_by_display_name)
	return sorted


## Every line in a chain, for the page's note.
func chained_count() -> int:
	return _chained.size()


## Required slots done and required, over everything: `[done, required]`.
## Each company's industry-news row is counted once, on the company.
func totals() -> Array[int]:
	var done: int = 0
	var total: int = 0
	var rows: Array[Dictionary] = []
	for company: CompanyProfile in _companies:
		rows.append_array(company_rows(company))
	for industry: IndustryDefinition in _industries:
		for row: Dictionary in industry_rows(industry):
			if row["key"] != INDUSTRY_COMPANY_MOVE:
				rows.append(row)
	rows.append_array(global_rows())
	for row: Dictionary in rows:
		if not row["required"]:
			continue
		for cell: Dictionary in row["cells"]:
			if cell["state"] == State.NOT_NEEDED:
				continue
			total += 1
			if cell["state"] == State.DONE:
				done += 1
	for role: Dictionary in chat_roles():
		done += role["done"]
		total += role["slots"]
	return [done, total]


# ----------------------------------------------------------------- the rows

func _row(label: String, key: StringName, cells: Array[Dictionary]) -> Dictionary:
	return {
		"label": label,
		"key": key,
		"kind": KIND_LABELS[key],
		"required": is_required(key),
		"cells": cells,
	}


## Market news aimed at `company_id` (or every company of `industry_id`) for
## the market's mood and move: bear:crash, bear:down, any:flat, bull:up,
## bull:surge. It must tick a move; a line that leaves the move on any is
## an own-move line or no slot's.
func _market_move_cells(company_id: StringName, industry_id: StringName) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for index: int in MOVES.size():
		var own: Array[Resource] = []
		for line: MarketNews in _news.market_news:
			if is_chained(line.id) or not _aims_at(line, company_id, industry_id):
				continue
			if line.moves == 0 or not NewsBands.fits(line.moves, MOVES[index]):
				continue
			if not _mood_fits(line.mood, MARKET_MOODS[index]):
				continue
			own.append(line)
		cells.append(_cell(own, []))
	return cells


## Market news aimed at the subject, with the market's mood and move left on
## any, and a move condition on the subject itself for this move. The flat
## cell is not needed (`OWN_MOVE_NOT_NEEDED`).
func _market_own_cells(company_id: StringName, industry_id: StringName) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for move: NewsBands.Move in MOVES:
		var own: Array[Resource] = []
		for line: MarketNews in _news.market_news:
			if is_chained(line.id) or not _aims_at(line, company_id, industry_id):
				continue
			if line.moves != 0 or line.mood != NewsBands.Mood.ANY:
				continue
			if _condition_on_self(line.move_conditions, move, company_id, industry_id):
				own.append(line)
		if move == OWN_MOVE_NOT_NEEDED:
			cells.append({"state": State.NOT_NEEDED, "ids": _ids(own, false)})
		else:
			cells.append(_cell(own, []))
	return cells


func _company_own_cells(company: CompanyProfile) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for move: NewsBands.Move in MOVES:
		var own: Array[Resource] = []
		var generic: Array[Resource] = []
		for line: CompanyNews in _news.company_news:
			if is_chained(line.id) or _paired.has(line.id):
				continue
			if line.moves == 0 or not NewsBands.fits(line.moves, move):
				continue
			if line.company_id == company.id:
				own.append(line)
			elif line.company_id == &"" and line.industry_id in [&"", company.industry]:
				generic.append(line)
		cells.append(_cell(own, generic))
	return cells


## The company news paired with whatever fills each of `market_cells`. A
## market slot that is not needed has no paired slot either.
func _paired_cells(market_cells: Array[Dictionary]) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for market_cell: Dictionary in market_cells:
		if market_cell["state"] == State.NOT_NEEDED:
			cells.append({"state": State.NOT_NEEDED, "ids": [] as Array[String]})
			continue
		var own: Array[Resource] = []
		if market_cell["state"] == State.DONE:
			var market_ids: Array = market_cell["ids"]
			for line: CompanyNews in _news.company_news:
				if _paired.has(line.id) and market_ids.has(String(_paired[line.id])):
					own.append(line)
		cells.append(_cell(own, []))
	return cells


## Company news for the company with a move condition on its industry.
func _company_industry_cells(company: CompanyProfile) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for move: NewsBands.Move in MOVES:
		var own: Array[Resource] = []
		for line: CompanyNews in _news.company_news:
			if is_chained(line.id) or _paired.has(line.id) or line.company_id != company.id:
				continue
			for condition: MoveCondition in line.move_conditions:
				if not NewsBands.fits(condition.moves, move) or condition.moves == 0:
					continue
				var on_industry: bool = condition.target == MoveCondition.Target.ITS_INDUSTRY
				if condition.target == MoveCondition.Target.INDUSTRY and condition.target_id == company.industry:
					on_industry = true
				if on_industry:
					own.append(line)
					break
		cells.append(_cell(own, []))
	return cells


## An industry report for the company's industry with a move condition on the
## company by name.
func _industry_company_cells(company: CompanyProfile) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for move: NewsBands.Move in MOVES:
		var own: Array[Resource] = []
		for line: IndustryReport in _news.industry_reports:
			if is_chained(line.id) or line.industry_id != company.industry:
				continue
			for condition: MoveCondition in line.move_conditions:
				if condition.target != MoveCondition.Target.COMPANY or condition.target_id != company.id:
					continue
				if condition.moves != 0 and NewsBands.fits(condition.moves, move):
					own.append(line)
					break
		cells.append(_cell(own, []))
	return cells


func _industry_own_cells(industry: IndustryDefinition) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for move: NewsBands.Move in MOVES:
		var own: Array[Resource] = []
		var generic: Array[Resource] = []
		for line: IndustryReport in _news.industry_reports:
			if is_chained(line.id) or line.moves == 0 or not NewsBands.fits(line.moves, move):
				continue
			if line.industry_id == industry.id:
				own.append(line)
			elif line.industry_id == &"":
				generic.append(line)
		cells.append(_cell(own, generic))
	return cells


## Whisper outcomes run in the same bit order as moves (`NewsBands.Outlook`),
## so the five cells are Falls sharply to Rises sharply. The Holds cell is not
## needed (`WHISPER_NOT_NEEDED`).
func _company_whisper_cells(company: CompanyProfile) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for index: int in MOVES.size():
		var outcome: int = index + 1
		var own: Array[Resource] = []
		var generic: Array[Resource] = []
		for line: Whisper in _news.whispers:
			if is_chained(line.id) or line.about != NewsBands.Subject.COMPANY:
				continue
			if line.outcomes == 0 or not NewsBands.fits(line.outcomes, outcome):
				continue
			if line.subject == company.id:
				own.append(line)
			elif line.subject == &"" and line.subject_industry in [&"", company.industry]:
				generic.append(line)
		cells.append(_whisper_cell(outcome, own, generic))
	return cells


func _industry_whisper_cells(industry: IndustryDefinition) -> Array[Dictionary]:
	var cells: Array[Dictionary] = []
	for index: int in MOVES.size():
		var outcome: int = index + 1
		var own: Array[Resource] = []
		var generic: Array[Resource] = []
		for line: Whisper in _news.whispers:
			if is_chained(line.id) or line.about != NewsBands.Subject.INDUSTRY:
				continue
			if line.outcomes == 0 or not NewsBands.fits(line.outcomes, outcome):
				continue
			if line.subject == industry.id:
				own.append(line)
			elif line.subject == &"":
				generic.append(line)
		cells.append(_whisper_cell(outcome, own, generic))
	return cells


## One whisper cell: not needed for `WHISPER_NOT_NEEDED`, listing any line
## written for it all the same; otherwise filled as any other cell.
func _whisper_cell(outcome: int, own: Array[Resource], generic: Array[Resource]) -> Dictionary:
	if outcome == WHISPER_NOT_NEEDED:
		return {"state": State.NOT_NEEDED, "ids": _ids(own, false)}
	return _cell(own, generic)


## Five numbered cells for a generic kind: the first written lines fill them
## in id order; with none written, a placeholder shows in the first.
func _counted_cells(lines: Array[Whisper]) -> Array[Dictionary]:
	var written: Array[Resource] = []
	var placeholders: Array[Resource] = []
	for line: Whisper in lines:
		if is_placeholder(line.text):
			placeholders.append(line)
		else:
			written.append(line)
	var cells: Array[Dictionary] = []
	for index: int in GENERIC_WHISPERS:
		if index < written.size():
			cells.append(_cell([written[index]], []))
		elif index == 0:
			cells.append(_cell(placeholders, []))
		else:
			cells.append(_cell([], []))
	return cells


## One cell from the lines that fit it: those for the subject itself, and
## those for any subject.
func _cell(own: Array, generic: Array) -> Dictionary:
	var written: Array[String] = _ids(own, false)
	if not written.is_empty():
		return {"state": State.DONE, "ids": written}
	if not own.is_empty():
		return {"state": State.PLACEHOLDER, "ids": _ids(own, true)}
	var generic_written: Array[String] = _ids(generic, false)
	if not generic_written.is_empty():
		return {"state": State.GENERIC, "ids": generic_written}
	if not generic.is_empty():
		return {"state": State.PLACEHOLDER, "ids": _ids(generic, true)}
	return {"state": State.MISSING, "ids": [] as Array[String]}


## The ids of `lines` whose text is (or is not) a placeholder.
func _ids(lines: Array, placeholders: bool) -> Array[String]:
	var ids: Array[String] = []
	for line: Resource in lines:
		if is_placeholder(words_of(line)) == placeholders:
			ids.append(String(line.get("id")))
	return ids


## The words that decide whether a line is written. Market news may leave its
## event text empty, so its headline is what counts.
static func words_of(line: Resource) -> String:
	if line is MarketNews:
		return (line as MarketNews).headline
	return String(line.get("text"))


# ----------------------------------------------------------------- matching

func _aims_at(line: MarketNews, company_id: StringName, industry_id: StringName) -> bool:
	if company_id != &"":
		return line.target_company == company_id
	return line.target_industry == industry_id


static func _mood_fits(line_mood: NewsBands.Mood, slot_mood: NewsBands.Mood) -> bool:
	return line_mood == NewsBands.Mood.ANY or slot_mood == NewsBands.Mood.ANY or line_mood == slot_mood


## True when one of `conditions` reads the subject itself - by "Its subject"
## or by name (for an industry, "Its industry" too) - and fits `move`.
static func _condition_on_self(
	conditions: Array[MoveCondition],
	move: NewsBands.Move,
	company_id: StringName,
	industry_id: StringName,
) -> bool:
	for condition: MoveCondition in conditions:
		if condition.moves == 0 or not NewsBands.fits(condition.moves, move):
			continue
		match condition.target:
			MoveCondition.Target.ITS_SUBJECT:
				return true
			MoveCondition.Target.COMPANY:
				if company_id != &"" and condition.target_id == company_id:
					return true
			MoveCondition.Target.INDUSTRY:
				if industry_id != &"" and condition.target_id == industry_id:
					return true
			MoveCondition.Target.ITS_INDUSTRY:
				if industry_id != &"":
					return true
	return false


func is_chat_written(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> bool:
	for line: NpcChatLine in _chat.lines:
		if line.topic == topic and line.strategy == strategy and line.case == value:
			# A line with conditions is an optional extra, never the slot's
			# own line (decisions.md D368).
			if not line.conditions.is_empty():
				continue
			if not is_placeholder(line.text):
				return true
	return false


# ----------------------------------------------------------------- chains

## Marks every line in a chain, then lifts the pairs out of it.
func _find_chains() -> void:
	var lines: Array[Resource] = []
	lines.append_array(_news.market_news)
	lines.append_array(_news.industry_reports)
	lines.append_array(_news.company_news)
	lines.append_array(_news.whispers)
	lines.append_array(_news.chatter)
	var by_id: Dictionary[StringName, Resource] = {}
	var required_later: Dictionary[StringName, bool] = {}
	var linked_same_year: Dictionary[StringName, int] = {}
	for line: Resource in lines:
		by_id[line.get("id")] = line
		var requires: Array[StringName] = _links(line, &"requires")
		var same_year: Array[StringName] = _links(line, &"requires_same_year")
		if requires.is_empty() and same_year.is_empty():
			continue
		_chained[line.get("id")] = true
		for id: StringName in requires:
			_chained[id] = true
			required_later[id] = true
		for id: StringName in same_year:
			_chained[id] = true
			linked_same_year[id] = linked_same_year.get(id, 0) + 1

	for line: CompanyNews in _news.company_news:
		var same_year: Array[StringName] = _links(line, &"requires_same_year")
		if same_year.size() != 1 or not _links(line, &"requires").is_empty():
			continue
		var market: MarketNews = by_id.get(same_year[0]) as MarketNews
		if market == null or line.company_id == &"" or market.target_company != line.company_id:
			continue
		if not _links(market, &"requires").is_empty() or not _links(market, &"requires_same_year").is_empty():
			continue
		if required_later.has(market.id) or linked_same_year.get(market.id, 0) != 1:
			continue
		_paired[line.id] = market.id
		_chained.erase(line.id)
		_chained.erase(market.id)


## A line's `requires` or `requires_same_year`, or none for a kind without it.
static func _links(line: Resource, field: StringName) -> Array[StringName]:
	var links: Array[StringName] = []
	var stored: Variant = line.get(field)
	if stored is Array:
		for id: Variant in stored:
			links.append(StringName(id))
	return links


static func _by_display_name(a: CompanyProfile, b: CompanyProfile) -> bool:
	return a.display_name.to_lower() < b.display_name.to_lower()
