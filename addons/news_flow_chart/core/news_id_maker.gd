class_name NewsIdMaker
extends RefCounted
## Writes the id of a new news item, so nobody types one
## (docs/news-flow-chart.md §3.3).
##
## An id is a prefix that says what the item was made as, then a number:
##
## | Kind | Prefix |
## |---|---|
## | Market news | `mkt_<mood>_<moves>` |
## | Industry headline | `ind_<industry or any>_<moves>` |
## | Company news | `cnews_<company or any>_<moves>`; for any company of one industry `cnews_in_<industry>_<moves>` (D243) |
## | Whisper about a company or an industry | `whisp_<about>_<outcomes>` |
## | Squeeze or crash whisper | `whisp_<squeeze or crash>` |
## | Chatter | `chat_<trader id, or the strategy>_<situation>` |
##
## The number is one more than the highest ever used with that prefix,
## counting the live items **and the retired ids**, so a deleted item's id is
## never given out again. An id is made once and then fixed: changing an item's
## mood later does not rename it, because other items' `requires` lists name it.
##
## `<moves>` is every move ticked, from Crash to Surge, joined with `_`:
## `mkt_bear_crash_down_1`. None ticked, or all five, is `any` (D242).
## `<outcomes>` is the same for a whisper: `whisp_company_falls_sharply_falls_1`
## (named `much_worse` and so on before D249; old ids are kept, never renamed).


## The id for `line`, given every id taken: live items and retired ones.
##
## `marker`, when given, goes between the prefix and the number:
## `mkt_bear_crash_p1`. The remote news editor marks its ids with `p`
## (`NewsInbox.ID_MARKER`): it cannot see lines added on the PC and not yet
## committed, so it numbers its own apart and cannot collide with them
## (decisions.md D356). Marked and unmarked ids are counted separately.
static func next_id(line: Resource, taken: Array[StringName], marker: String = "") -> StringName:
	return next_id_after(prefix_for(line), taken, marker)


## `next_id` for a prefix already worked out, such as that of a desk trader's
## chat reply (`ChatRequest.make_line`), which is not a news item.
static func next_id_after(stem: String, taken: Array[StringName], marker: String = "") -> StringName:
	var prefix: String = "%s_%s" % [stem, marker]
	# A plain prefix match, not a regex: an id may hold characters a regex
	# would read as syntax (D358).
	var highest: int = 0
	for id: StringName in taken:
		var text: String = String(id)
		if not text.begins_with(prefix):
			continue
		var number: String = text.substr(prefix.length())
		if not number.is_empty() and number.is_valid_int() and not number.begins_with("-") and not number.begins_with("+"):
			highest = maxi(highest, number.to_int())
	return StringName("%s%d" % [prefix, highest + 1])


## The part of the id before the number, from the item's own fields.
static func prefix_for(line: Resource) -> String:
	if line is MarketNews:
		var market: MarketNews = line as MarketNews
		return "mkt_%s_%s" % [_name(NewsBands.Mood, market.mood), _names(NewsBands.Move, market.moves)]
	if line is IndustryReport:
		var report: IndustryReport = line as IndustryReport
		return "ind_%s_%s" % [_subject(report.industry_id), _names(NewsBands.Move, report.moves)]
	if line is CompanyNews:
		var company: CompanyNews = line as CompanyNews
		if company.company_id.is_empty() and not company.industry_id.is_empty():
			return "cnews_in_%s_%s" % [company.industry_id, _names(NewsBands.Move, company.moves)]
		return "cnews_%s_%s" % [_subject(company.company_id), _names(NewsBands.Move, company.moves)]
	if line is Whisper:
		var whisper: Whisper = line as Whisper
		var about: String = _name(NewsBands.Subject, whisper.about)
		if whisper.about == NewsBands.Subject.SQUEEZE or whisper.about == NewsBands.Subject.CRASH:
			return "whisp_%s" % about
		return "whisp_%s_%s" % [about, _names(NewsBands.Outlook, whisper.outcomes)]
	var chatter: NpcChatter = line as NpcChatter
	var speaker: String = String(chatter.npc_id)
	if speaker.is_empty():
		speaker = _name(NpcStrategy.Value, chatter.strategy)
	return "chat_%s_%s" % [speaker, _name(NpcTraderDefinition.Situation, chatter.situation)]


## An enum value's name in lower case: `NewsBands.Move.CRASH` is `crash`.
static func _name(enum_type: Dictionary, value: int) -> String:
	for key: String in enum_type.keys():
		if enum_type[key] == value:
			return key.to_lower()
	return str(value)


## The bands in `bits`, each by `_name`, joined with `_`; `any` for none or
## all five.
static func _names(enum_type: Dictionary, bits: int) -> String:
	var bands: Array[int] = NewsBands.bands_in(bits)
	if bands.is_empty() or bands.size() == enum_type.size() - 1:
		return "any"
	var words: PackedStringArray = []
	for band: int in bands:
		words.append(_name(enum_type, band))
	return "_".join(words)


static func _subject(id: StringName) -> String:
	if id.is_empty():
		return "any"
	return String(id)
