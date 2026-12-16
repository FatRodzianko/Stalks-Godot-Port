extends GutTest
## Desk-trader chat replies: the content and its validator only
## (docs/npc-chat-feasibility.md §5, decisions.md D240). Nothing here plays a
## match: the replies in play are tested in test_npc_chat_responder.gd, and
## the send path and the tab in test_messages.gd.
##
## What ships must load clean and cover every slot, and each mistake an author
## can make while rewriting a placeholder must be reported rather than reach
## the screen.


func _trader_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.STALKLEHEADS)
	for trader: NpcTraderDefinition in library.traders:
		ids.append(trader.id)
	return ids


func _shipped() -> NpcChatContent:
	return NpcChatContent.load_dir()


## A complete, valid set of general lines, built in memory, to break one way
## at a time.
func _complete() -> NpcChatContent:
	var content := NpcChatContent.new()
	content.keywords = NpcChatContent.load_dir().keywords
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				var line := NpcChatLine.new()
				line.id = StringName("t_%d_%d_%d" % [strategy, topic, value])
				line.topic = topic
				line.case = value
				line.strategy = strategy
				line.text = "written"
				content.lines.append(line)
	return content


func _line(content: NpcChatContent, topic: NpcChatLine.Topic) -> NpcChatLine:
	for line: NpcChatLine in content.lines:
		if line.topic == topic and line.strategy == NpcStrategy.Value.VALUE:
			return line
	return null


func test_the_shipped_lines_load_and_validate_clean() -> void:
	var content: NpcChatContent = _shipped()
	assert_eq(content.validate(_trader_ids()), [] as Array[String])
	assert_gt(content.lines.size(), 0)


func test_every_slot_ships_with_at_least_one_general_line() -> void:
	# The count the feasibility document gives the owner: 20 slots a strategy,
	# 19 for SHORT, which cannot hold a company long. Slots are counted, not
	# lines: a slot may have as many lines as the owner writes.
	var content: NpcChatContent = _shipped()
	var slots: int = 0
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				slots += 1
				assert_gt(
					content.lines_for(topic, strategy, value).size(), 0,
					NpcChatLine.placeholder_for(topic, strategy, value),
				)
	assert_eq(slots, 7 * 20 + 19)


func test_a_placeholder_names_its_topic_strategy_and_case() -> void:
	assert_eq(
		NpcChatLine.placeholder_for(
			NpcChatLine.Topic.LAST_MOVE, NpcStrategy.Value.VALUE, NpcChatLine.Case.BOUGHT,
		),
		"LAST MOVE (VALUE, bought): placeholder",
	)
	assert_eq(
		NpcChatLine.placeholder_for(
			NpcChatLine.Topic.GREETING, NpcStrategy.Value.SHORT, NpcChatLine.Case.ANY,
		),
		"GREETING (SHORT): placeholder",
	)


func test_a_complete_set_validates_clean() -> void:
	assert_eq(_complete().validate(_trader_ids()), [] as Array[String])


func test_a_missing_slot_is_reported() -> void:
	var content: NpcChatContent = _complete()
	content.lines.erase(_line(content, NpcChatLine.Topic.TIP))
	assert_eq(content.validate(_trader_ids()), ["chat: no line for TIP (VALUE)"] as Array[String])


func test_a_trader_line_does_not_cover_its_strategy() -> void:
	var content: NpcChatContent = _complete()
	_line(content, NpcChatLine.Topic.TIP).npc_id = &"value_1"
	assert_eq(content.validate(_trader_ids()), ["chat: no line for TIP (VALUE)"] as Array[String])


func test_a_case_the_topic_does_not_use_is_reported() -> void:
	var content: NpcChatContent = _complete()
	var line: NpcChatLine = _line(content, NpcChatLine.Topic.GREETING)
	var spare: NpcChatLine = line.duplicate()
	spare.id = &"spare"
	spare.case = NpcChatLine.Case.BULL
	content.lines.append(spare)
	assert_eq(
		content.validate(_trader_ids()),
		["chat spare: case bull is not one GREETING uses for VALUE"] as Array[String],
	)


func test_a_short_trader_cannot_like_a_company() -> void:
	var cases: Array[NpcChatLine.Case] = NpcChatLine.cases_for(
		NpcChatLine.Topic.COMPANY, NpcStrategy.Value.SHORT,
	)
	assert_false(cases.has(NpcChatLine.Case.LIKES))


func test_a_slot_the_topic_does_not_fill_is_reported() -> void:
	var content: NpcChatContent = _complete()
	var line: NpcChatLine = _line(content, NpcChatLine.Topic.GREETING)
	line.text = "{company}, {trader}"
	assert_eq(
		content.validate(_trader_ids()),
		["chat %s: {company} is not a slot of GREETING" % line.id] as Array[String],
	)


func test_market_fills_the_year_slots() -> void:
	var content: NpcChatContent = _complete()
	var line: NpcChatLine = null
	for each: NpcChatLine in content.lines:
		if each.topic == NpcChatLine.Topic.MARKET and each.case == NpcChatLine.Case.BEAR:
			line = each
	line.text = "{mood} {move} {gainer} {gainer_move} {loser} {loser_move} {trader} {player}"
	assert_eq(content.validate(_trader_ids()), [] as Array[String])


func test_no_other_topic_fills_a_year_slot() -> void:
	for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
		if topic == NpcChatLine.Topic.MARKET:
			continue
		for slot: String in NpcChatLine.YEAR_SLOTS:
			assert_false(NpcChatLine.slots_for(topic).has(slot), "%s %s" % [NpcChatLine.topic_label(topic), slot])


func test_every_market_line_may_use_year_slots() -> void:
	# Bull lines too: before year 1 the trader answers with STRATEGY (D438).
	var content: NpcChatContent = _complete()
	for line: NpcChatLine in content.lines:
		if line.topic == NpcChatLine.Topic.MARKET:
			line.text = "Moved {move}."
	assert_eq(content.validate(_trader_ids()), [] as Array[String])


func test_a_slot_the_case_never_has_is_reported() -> void:
	var content: NpcChatContent = _complete()
	var line: NpcChatLine = null
	for each: NpcChatLine in content.lines:
		if each.case == NpcChatLine.Case.HOLDS_NONE:
			line = each
	line.text = "Not even {company}."
	assert_eq(
		content.validate(_trader_ids()),
		["chat %s: {company} is never filled for case holds none, so the line is never said" % line.id] as Array[String],
	)


func test_a_held_line_may_name_what_is_held() -> void:
	var content: NpcChatContent = _complete()
	for line: NpcChatLine in content.lines:
		if line.case == NpcChatLine.Case.HELD:
			line.text = "Kept {shares} of {company}."
	assert_eq(content.validate(_trader_ids()), [] as Array[String])


func test_a_brace_outside_a_slot_is_reported() -> void:
	var content: NpcChatContent = _complete()
	var line: NpcChatLine = _line(content, NpcChatLine.Topic.TIP)
	line.text = "Buy {company"
	assert_eq(
		content.validate(_trader_ids()),
		["chat %s: a { or } is not part of a {slot}" % line.id] as Array[String],
	)


func test_an_unknown_trader_duplicate_id_and_empty_text_are_reported() -> void:
	var content: NpcChatContent = _complete()
	var line: NpcChatLine = _line(content, NpcChatLine.Topic.GREETING)
	var spare: NpcChatLine = line.duplicate()
	spare.npc_id = &"nobody"
	spare.text = " "
	content.lines.append(spare)
	var problems: Array[String] = content.validate(_trader_ids())
	assert_has(problems, "chat %s: id used twice" % line.id)
	assert_has(problems, "chat %s: npc_id nobody is not a trader" % line.id)
	assert_has(problems, "chat %s: text is empty" % line.id)
	assert_eq(problems.size(), 3)


func test_a_line_outside_plain_ascii_is_reported() -> void:
	var content: NpcChatContent = _complete()
	var line: NpcChatLine = _line(content, NpcChatLine.Topic.GREETING)
	line.text = "It’s me"
	assert_eq(
		content.validate(_trader_ids()),
		["chat %s: U+2019 is not plain ASCII and would show as ?" % line.id] as Array[String],
	)


func test_the_shipped_keywords_cover_every_topic_that_has_them() -> void:
	var covered: Dictionary[NpcChatLine.Topic, bool] = {}
	for entry: NpcChatKeywords in _shipped().keywords:
		if not entry.words.is_empty():
			covered[entry.topic] = true
	for topic: NpcChatLine.Topic in NpcChatKeywords.ORDER:
		assert_true(covered.has(topic), NpcChatLine.topic_label(topic))


func test_no_off_topic_word_is_a_company_word_or_ticker() -> void:
	var company_words: Dictionary[String, bool] = {}
	var library: ContentLibrary = MatchSetup.load_library(GameMode.Value.STALKLEHEADS)
	for stalk: StalkDefinition in library.stalks:
		company_words[String(stalk.ticker).to_lower()] = true
		for word: String in NpcChatResponder.words_of(stalk.display_name):
			company_words[word] = true
	for entry: NpcChatKeywords in _shipped().keywords:
		if entry.topic == NpcChatLine.Topic.OFF_TOPIC:
			for word: String in entry.words:
				assert_false(company_words.has(word), "%s would stop naming a company" % word)


func _keywords(topic: NpcChatLine.Topic, words: PackedStringArray) -> NpcChatKeywords:
	var entry := NpcChatKeywords.new()
	entry.topic = topic
	entry.words = words
	return entry


func test_a_keyword_mistake_is_reported() -> void:
	var content: NpcChatContent = _complete()
	content.keywords.append(_keywords(NpcChatLine.Topic.MARKET, PackedStringArray(["hello", "Stocks", "two words"])))
	content.keywords.append(_keywords(NpcChatLine.Topic.COMPANY, PackedStringArray(["firm"])))
	var problems: Array[String] = content.validate(_trader_ids())
	assert_has(problems, "chat keywords: \"hello\" is in GREETING and MARKET")
	assert_has(problems, "chat keywords: \"Stocks\" (MARKET) is not one lower-case word")
	assert_has(problems, "chat keywords: \"two words\" (MARKET) is not one lower-case word")
	assert_has(problems, "chat keywords: COMPANY cannot have keywords")
	assert_eq(problems.size(), 4)


func test_a_topic_with_no_keywords_is_reported_but_off_topic_may_wait() -> void:
	var content: NpcChatContent = _complete()
	var kept: Array[NpcChatKeywords] = []
	for entry: NpcChatKeywords in content.keywords:
		if entry.topic != NpcChatLine.Topic.TIP:
			kept.append(entry)
	content.keywords = kept
	assert_eq(
		content.validate(_trader_ids()),
		["chat keywords: TIP has none, so it can never be asked"] as Array[String],
	)


func test_a_missing_folder_is_reported() -> void:
	var content: NpcChatContent = NpcChatContent.load_dir("res://no/such/folder")
	assert_eq(
		content.validate(_trader_ids())[0],
		"Cannot open content directory: res://no/such/folder",
	)


# ------------------------------------------------- in the library (C2, D259)

func _stalkleheads_library() -> ContentLibrary:
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals()
	return library


func test_the_library_loads_the_chat_with_the_stalkleheads_content() -> void:
	var library: ContentLibrary = _stalkleheads_library()
	assert_eq(library.errors, [] as Array[String])
	assert_eq(library.chat_problems, [] as Array[String], "the shipped chat is clean")
	assert_eq(library.chat.lines.size(), _shipped().lines.size())
	assert_gt(library.chat.lines.size(), 0)
	assert_eq(library.chat.keywords.size(), NpcChatKeywords.ORDER.size(), "one keyword list per topic that has them")


func test_the_base_game_loads_no_chat() -> void:
	var library: ContentLibrary = ContentLibrary.load_from()
	assert_eq(library.errors, [] as Array[String])
	assert_eq(library.chat.lines.size(), 0)
	assert_eq(library.chat.keywords.size(), 0)


func test_a_chat_problem_is_listed_but_does_not_refuse_the_content() -> void:
	# D439: one mistake in one line once stopped every StalkleHeads match.
	var library: ContentLibrary = _stalkleheads_library()
	var twin: NpcChatLine = library.chat.lines[0].duplicate()
	library.chat.lines.append(twin)
	library.validate()
	var problem: String = "chat %s: id used twice" % twin.id
	assert_eq(library.chat_problems, [problem] as Array[String])
	assert_has(library.all_problems(), problem, "the content pages still list it")
	assert_true(library.is_valid())
	library.chat.lines.erase(twin)
	library.validate()
	assert_eq(library.chat_problems, [] as Array[String], "checked afresh each time")


func test_a_file_in_the_chat_folder_that_is_not_a_chat_book_is_reported() -> void:
	var library: ContentLibrary = ContentLibrary.load_from()
	library.load_fundamentals(
		ContentLibrary.COMPANIES_DIR,
		ContentLibrary.INDUSTRIES_DIR,
		ContentLibrary.TRADERS_DIR,
		ContentLibrary.SHORT_SQUEEZE_PATH,
		ContentLibrary.NEWS_DIR,
		ContentLibrary.RETIRED_NEWS_IDS_PATH,
		ContentLibrary.TRADERS_DIR,
	)
	assert_has(library.chat_problems, "%s/value_1.tres is not an NpcChatBook" % ContentLibrary.TRADERS_DIR)
	assert_true(library.is_valid(), "and the match still starts (D439)")


func test_the_content_key_ignores_the_chat() -> void:
	# The chat moves nothing, so two players whose chat files differ can still
	# play together (§8.3): the key the lobby compares must not read it.
	var library: ContentLibrary = _stalkleheads_library()
	var with_chat: int = EarningsMarket.from_library(library).content_key
	library.chat = NpcChatContent.new()
	assert_eq(EarningsMarket.from_library(library).content_key, with_chat)
