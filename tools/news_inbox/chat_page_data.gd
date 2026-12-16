class_name ChatPageData
extends RefCounted
## The Chat tab's part of `coverage.json` (decisions.md D441): every kind of
## desk-trader reply with its help (`ChatHelp`), and every reply already
## written. Built by `export_page_data.gd`.


## The most characters the slots that are numbers can become, for the page's
## estimate of how long a filled reply gets. Generous guesses; the names'
## lengths are measured (`_longest`).
const NUMBER_LENGTHS: Dictionary[String, int] = {
	"{shares}": 6, "{price}": 6, "{mood}": 4, "{move}": 5, "{gainer_move}": 5, "{loser_move}": 5,
}

## Values for the page's "with sample values" line. The names come from the
## shipped content (`_sample`).
const SAMPLES: Dictionary[String, String] = {
	"{player}": "Player 1", "{shares}": "120", "{price}": "$42",
	"{mood}": "bull", "{move}": "+7%", "{gainer_move}": "+31%", "{loser_move}": "-9%",
}
const BEAR_SAMPLES: Dictionary[String, String] = {
	"{mood}": "bear", "{move}": "-12%", "{gainer_move}": "+4%", "{loser_move}": "-40%",
}

## The company the example questions name (`ChatHelp.QUESTIONS`), and another
## for the one that fell.
const SAMPLE_COMPANY: StringName = &"easy-breezy-air"
const SAMPLE_LOSER: StringName = &"boobtube"


## Everything the Chat tab shows.
static func data(coverage: ContentCoverage, library: ContentLibrary) -> Dictionary:
	var strategies: Array[Dictionary] = []
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		strategies.append(_strategy(strategy, coverage, library))
	var order: Array[String] = []
	for topic: NpcChatLine.Topic in NpcChatKeywords.ORDER:
		order.append(NpcChatLine.topic_label(topic))
	return {
		"strategies": strategies,
		"topic_order": order,
		"lines": _lines(library.chat),
		"longest": _longest(library),
		"max_length": MessageRules.MAX_LENGTH,
	}


static func _strategy(strategy: NpcStrategy.Value, coverage: ContentCoverage, library: ContentLibrary) -> Dictionary:
	var names: Array[String] = []
	for trader: NpcTraderDefinition in library.traders:
		if trader.strategy == strategy:
			names.append(trader.display_name)
	var types: Array[Dictionary] = []
	for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
		for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
			types.append(_type(topic, strategy, value, coverage, library))
	return {
		"key": NpcStrategy.name_of(strategy),
		"rule": ChatHelp.rule(strategy),
		"traders": names,
		"book": ChatRequest.book_path(strategy).get_file(),
		"types": types,
	}


## One kind of reply: its help, its state, and the ids of the lines it has.
static func _type(
	topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case,
	coverage: ContentCoverage, library: ContentLibrary,
) -> Dictionary:
	var ids: Array[String] = []
	for line: NpcChatLine in library.chat.lines:
		if line.topic == topic and line.strategy == strategy and line.case == value:
			ids.append(String(line.id))
	var state: ContentCoverage.State = ContentCoverage.State.MISSING
	if coverage.is_chat_written(topic, strategy, value):
		state = ContentCoverage.State.DONE
	elif not ids.is_empty():
		state = ContentCoverage.State.PLACEHOLDER
	var label: String = NpcChatLine.topic_label(topic)
	if value != NpcChatLine.Case.ANY:
		label += " · " + NpcChatLine.case_label(value)
	var words: Array[String] = []
	for entry: NpcChatKeywords in library.chat.keywords:
		if entry.topic == topic:
			words.append_array(entry.words)
	var slots: Array[Dictionary] = []
	for slot: String in ChatHelp.slots(topic, strategy, value):
		slots.append({
			"slot": slot,
			"meaning": ChatHelp.slot_meaning(slot, topic, strategy, value),
			"sample": _sample(slot, topic, strategy, value, library),
		})
	return {
		"topic": String(NpcChatLine.Topic.find_key(topic)),
		"case": String(NpcChatLine.Case.find_key(value)),
		"label": label,
		"asked": ChatHelp.ASKED[topic],
		"when": ChatHelp.when(topic, strategy, value),
		"notes": ChatHelp.notes(topic, strategy, value),
		"keywords": words,
		"example": ChatHelp.example(topic, strategy, value),
		"slots": slots,
		"state": CoveragePage.STATE_NAMES[state],
		"ids": ids,
	}


## Every reply, by id, with what an edit starts from.
static func _lines(chat: NpcChatContent) -> Dictionary:
	var found: Dictionary = {}
	for line: NpcChatLine in chat.lines:
		found[String(line.id)] = {
			"strategy": NpcStrategy.name_of(line.strategy),
			"topic": String(NpcChatLine.Topic.find_key(line.topic)),
			"case": String(NpcChatLine.Case.find_key(line.case)),
			"text": line.text,
			"placeholder": ContentCoverage.is_placeholder(line.text),
			"trader": String(line.npc_id),
			"conditions": Array(line.conditions),
		}
	return found


## A believable value for `slot` in a line of this kind.
static func _sample(
	slot: String, topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case,
	library: ContentLibrary,
) -> String:
	match slot:
		"{trader}":
			for trader: NpcTraderDefinition in library.traders:
				if trader.strategy == strategy:
					return trader.display_name
		"{company}":
			return _sample_company(topic, strategy, value, library)
		"{gainer}":
			return _company(SAMPLE_COMPANY, library).display_name
		"{loser}":
			return _company(SAMPLE_LOSER, library).display_name
		"{industry}":
			for industry: IndustryDefinition in library.industries:
				if industry.id == _company(SAMPLE_COMPANY, library).industry:
					return industry.display_name
	if value == NpcChatLine.Case.BEAR and BEAR_SAMPLES.has(slot):
		return BEAR_SAMPLES[slot]
	return SAMPLES.get(slot, slot)


## What `{company}` would be: the one thing an INDEXER trader holds, the bond a
## PANIC trader tips, any company otherwise.
static func _sample_company(
	topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case, library: ContentLibrary,
) -> String:
	if ChatHelp.always_the_index(topic, strategy, value):
		return library.stalk_by_id(EarningsMarket.INDEX_ID).display_name
	if strategy == NpcStrategy.Value.PANIC and topic == NpcChatLine.Topic.TIP:
		return library.stalk_by_id(EarningsMarket.BOND_ID).display_name
	return _company(SAMPLE_COMPANY, library).display_name


static func _company(id: StringName, library: ContentLibrary) -> CompanyProfile:
	for company: CompanyProfile in library.companies:
		if company.id == id:
			return company
	return library.companies[0]


## The most characters each slot can become.
static func _longest(library: ContentLibrary) -> Dictionary:
	var company: int = 0
	for profile: CompanyProfile in library.companies:
		company = maxi(company, profile.display_name.length())
	for id: StringName in [EarningsMarket.INDEX_ID, EarningsMarket.BOND_ID]:
		company = maxi(company, library.stalk_by_id(id).display_name.length())
	var industry: int = 0
	for definition: IndustryDefinition in library.industries:
		industry = maxi(industry, definition.display_name.length())
	var trader: int = 0
	for definition: NpcTraderDefinition in library.traders:
		trader = maxi(trader, definition.display_name.length())
	var found: Dictionary = {
		"{company}": company, "{gainer}": company, "{loser}": company,
		"{industry}": industry, "{trader}": trader, "{player}": HostSession.MAX_NAME_LENGTH,
	}
	found.merge(NUMBER_LENGTHS)
	return found
