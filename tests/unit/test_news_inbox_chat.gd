extends GutTest
## The Chat tab of the remote news editor, Godot's side (tools/news_inbox/,
## decisions.md D441): the help shown for every kind of desk-trader reply, the
## request checks, and writing a reply into its strategy's book. The page
## itself is checked by hand; docs/testing.md says how.
##
## Nothing here touches src/data/chat/: books are written and loaded only in
## this run's own scratch folder (D318).


var _scratch_dir: String = UserSettings.file_path.get_base_dir().path_join("news_inbox_chat_test")
var _library: ContentLibrary = null


func before_all() -> void:
	_library = FixedContent.base()
	_library.load_fundamentals()


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(_scratch_dir)


func after_each() -> void:
	for file_name: String in DirAccess.get_files_at(_scratch_dir):
		DirAccess.remove_absolute(_scratch_dir.path_join(file_name))
	DirAccess.remove_absolute(_scratch_dir)


func _page() -> Dictionary:
	var coverage: ContentCoverage = ContentCoverage.new(
		_library.companies, _library.industries, _library.news, _library.chat,
	)
	return ChatPageData.data(coverage, _library)


func _add(strategy: String, topic: String, case: String, text: String) -> ChatRequest:
	return ChatRequest.parse(JSON.stringify({
		"kind": "chat", "action": "add", "fields": {"text": text},
		"chat_slot": {"strategy": strategy, "topic": topic, "case": case},
	}))


# ------------------------------------------------------------------ the help

func test_every_kind_of_reply_has_help_an_example_and_its_slots() -> void:
	var page: Dictionary = _page()
	assert_eq((page["strategies"] as Array).size(), NpcStrategy.ALL.size())
	var kinds: int = 0
	for strategy: Dictionary in page["strategies"]:
		assert_ne(strategy["rule"], "", strategy["key"])
		assert_false((strategy["traders"] as Array).is_empty(), strategy["key"])
		for type: Dictionary in strategy["types"]:
			kinds += 1
			var label: String = "%s %s" % [strategy["key"], type["label"]]
			assert_ne(type["asked"], "", label)
			if type["case"] != "ANY":
				assert_ne(type["when"], "", label)
			assert_ne(type["example"]["player"], "", label)
			assert_ne(type["example"]["reply"], "", label)
			for slot: Dictionary in type["slots"]:
				assert_ne(slot["meaning"], "", "%s %s" % [label, slot["slot"]])
				assert_false(String(slot["sample"]).contains("{"), "%s %s has a sample" % [label, slot["slot"]])
				assert_true((page["longest"] as Dictionary).has(slot["slot"]), "%s has a longest value" % slot["slot"])
	var expected: int = 0
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
			expected += NpcChatLine.cases_for(topic, strategy).size()
	assert_eq(kinds, expected, "every kind of reply the game has")


## The slots offered are ones the game's own check accepts: a line made of all
## of them, and each example reply, raises no problem of its own.
func test_the_offered_slots_and_the_examples_pass_the_games_check() -> void:
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				var offered: Array[String] = ChatHelp.slots(topic, strategy, value)
				var reply: String = ChatHelp.example(topic, strategy, value)["reply"]
				var label: String = NpcChatLine.placeholder_for(topic, strategy, value)
				for slot: String in NpcChatLine.slots_in(reply):
					assert_has(offered, slot, "%s example" % label)
				var content: NpcChatContent = NpcChatContent.new()
				for text: String in [" ".join(offered), reply]:
					var line: NpcChatLine = NpcChatLine.new()
					line.id = StringName("line_%d" % content.lines.size())
					line.topic = topic
					line.strategy = strategy
					line.case = value
					line.text = text
					content.lines.append(line)
				for problem: String in content.validate([] as Array[StringName]):
					assert_false(problem.begins_with("chat line_"), "%s: %s" % [label, problem])


## Every example question really asks its topic in the game, and names a
## company when it has to.
func test_every_example_question_asks_its_topic() -> void:
	var state: GameState = EarningsMarket.new_game_state(_library, GameSettings.new())
	var responder: NpcChatResponder = NpcChatResponder.new(_library.chat, _rng(), Palette.format_money)
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				var question: String = ChatHelp.example(topic, strategy, value)["player"]
				var found: NpcChatResponder.Understood = responder.understand(question, state)
				assert_eq(found.topic, topic, question)
				if strategy == NpcStrategy.Value.INDEXER and value == NpcChatLine.Case.LIKES:
					assert_eq(found.company_id, EarningsMarket.INDEX_ID, question)


func _rng() -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 441
	return rng


func test_the_page_counts_chat_as_the_coverage_report_does() -> void:
	var coverage: ContentCoverage = ContentCoverage.new(
		_library.companies, _library.industries, _library.news, _library.chat,
	)
	var roles: Array[Dictionary] = coverage.chat_roles()
	var strategies: Array = _page()["strategies"]
	for index: int in roles.size():
		var done: int = 0
		for type: Dictionary in strategies[index]["types"]:
			if type["state"] == CoveragePage.STATE_NAMES[ContentCoverage.State.DONE]:
				done += 1
		assert_eq(done, roles[index]["done"], roles[index]["role"])
		assert_eq((strategies[index]["types"] as Array).size(), roles[index]["slots"], roles[index]["role"])


func test_the_page_data_holds_every_reply() -> void:
	var lines: Dictionary = _page()["lines"]
	assert_eq(lines.size(), _library.chat.lines.size())
	for line: NpcChatLine in _library.chat.lines:
		assert_eq(lines[String(line.id)]["text"], line.text, String(line.id))


# -------------------------------------------------------------- the requests

func test_a_chat_request_is_told_from_a_news_one() -> void:
	assert_true(ChatRequest.is_chat("{\"kind\": \"chat\"}"))
	assert_false(ChatRequest.is_chat("{\"action\": \"edit\", \"id\": \"mkt_x_1\"}"))
	assert_false(ChatRequest.is_chat("not json"))


func test_a_request_is_refused_unless_it_names_a_kind_of_reply_that_exists() -> void:
	assert_eq(_add("INCOME", "LAST_MOVE", "BOUGHT", "Words").error, "")
	assert_eq(_add("SHORT", "LAST_MOVE", "SHORTED", "Words").error, "")
	for slot: Array in [
		["INCOME", "LAST_MOVE", "SHORTED"], ["SHORT", "COMPANY", "LIKES"], ["INCOME", "GREETING", "BULL"],
		["income", "GREETING", "ANY"], ["", "", ""], ["INCOME\"]\n[resource]", "GREETING", "ANY"],
	]:
		assert_ne(_add(slot[0], slot[1], slot[2], "Words").error, "", str(slot).c_escape())
	for json: String in [
		"[]", "{\"kind\": \"chat\", \"action\": \"delete\", \"fields\": {\"text\": \"x\"}}",
		"{\"kind\": \"chat\", \"action\": \"add\", \"fields\": {\"text\": \"x\"}}",
		"{\"kind\": \"chat\", \"action\": \"edit\", \"id\": \"a\\\"]\", \"seen\": {\"text\": \"x\"}, \"fields\": {\"text\": \"x\"}}",
		"{\"kind\": \"chat\", \"action\": \"edit\", \"id\": \"chat_x_1\", \"fields\": {\"text\": \"x\"}}",
	]:
		assert_ne(ChatRequest.parse(json).error, "", json)


func test_only_words_the_game_can_say_are_taken() -> void:
	for text: String in ["", "   ", "GREETING (VALUE): placeholder", "x".repeat(MessageRules.MAX_LENGTH + 1)]:
		assert_ne(_add("VALUE", "GREETING", "ANY", text).error, "", text.left(40))
	var long_slots: String = "x".repeat(MessageRules.MAX_LENGTH) + "{player}"
	assert_eq(_add("VALUE", "GREETING", "ANY", long_slots).error, "", "a slot's own letters are not counted")
	var other_field: ChatRequest = ChatRequest.parse(JSON.stringify({
		"kind": "chat", "action": "add", "fields": {"text": "x", "npc_id": "value_1"},
		"chat_slot": {"strategy": "VALUE", "topic": "GREETING", "case": "ANY"},
	}))
	assert_ne(other_field.error, "", "only the words may be set")


func test_an_edit_of_a_reply_that_changed_since_is_refused() -> void:
	var line: NpcChatLine = NpcChatLine.new()
	line.id = &"chat_value_greeting_1"
	line.text = "Newer words"
	var edit: Dictionary = {
		"kind": "chat", "action": "edit", "id": "chat_value_greeting_1",
		"fields": {"text": "Phone words"}, "seen": {"text": "Old words"},
	}
	assert_string_contains(ChatRequest.parse(JSON.stringify(edit)).stale_reason(line), "changed after this page loaded it")
	edit["seen"] = {"text": "Newer words"}
	assert_eq(ChatRequest.parse(JSON.stringify(edit)).stale_reason(line), "")


func test_a_new_reply_gets_an_id_of_its_own() -> void:
	var request: ChatRequest = _add("INCOME", "LAST_MOVE", "BOUGHT", "Words")
	assert_eq(request.make_line([] as Array[StringName]).id, &"chat_income_last_move_bought_p1")
	var taken: Array[StringName] = [&"chat_income_last_move_bought_1", &"chat_income_last_move_bought_p4"]
	assert_eq(request.make_line(taken).id, &"chat_income_last_move_bought_p5")
	assert_eq(_add("VALUE", "GREETING", "ANY", "Hi").make_line(taken).id, &"chat_value_greeting_p1")


# ----------------------------------------------------------------- the books

func test_every_shipped_chat_book_passes_the_section_check_and_holds_its_strategy() -> void:
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		var path: String = ChatRequest.book_path(strategy)
		assert_eq(NewsBookTextWriter.unsafe_reason(FileAccess.get_file_as_string(path)), "", path)
		for line: NpcChatLine in (load(path) as NpcChatBook).lines:
			assert_eq(line.strategy, strategy, "%s in %s" % [line.id, path])


## Written into a copy of a shipped book: the new reply loads back, and every
## other one is as it was.
func test_an_added_reply_loads_back_and_the_rest_is_unchanged() -> void:
	var before: String = FileAccess.get_file_as_string(ChatRequest.book_path(NpcStrategy.Value.SHORT))
	var line: NpcChatLine = _add("SHORT", "COMPANY", "DISLIKES", "He said \"{company}\" \\ {price}").make_line([] as Array[StringName])
	var written: Dictionary = NewsBookTextWriter.append_line(before, line)
	assert_eq(written[NewsBookTextWriter.ERROR], "")
	assert_eq(NewsBookTextWriter.unsafe_reason(written[NewsBookTextWriter.TEXT]), "")
	var old_book: NpcChatBook = _load_copy("before.tres", before)
	var new_book: NpcChatBook = _load_copy("after.tres", written[NewsBookTextWriter.TEXT])
	assert_eq(new_book.lines.size(), old_book.lines.size() + 1)
	for index: int in old_book.lines.size():
		assert_eq(NewsSnapshot.line_text(new_book.lines[index]), NewsSnapshot.line_text(old_book.lines[index]))
	assert_eq(NewsSnapshot.line_text(new_book.lines[-1]), NewsSnapshot.line_text(line))


func test_an_edit_changes_only_the_words_of_that_reply() -> void:
	var before: String = FileAccess.get_file_as_string(ChatRequest.book_path(NpcStrategy.Value.SHORT))
	var old_book: NpcChatBook = _load_copy("before.tres", before)
	var target: NpcChatLine = old_book.lines[3]
	var written: Dictionary = NewsBookTextWriter.set_fields(before, target.id, {ChatRequest.TEXT: "New words"}, target)
	assert_eq(written[NewsBookTextWriter.ERROR], "")
	var new_book: NpcChatBook = _load_copy("after.tres", written[NewsBookTextWriter.TEXT])
	assert_eq(new_book.lines.size(), old_book.lines.size())
	for index: int in old_book.lines.size():
		if index == 3:
			assert_eq(new_book.lines[index].text, "New words")
			new_book.lines[index].text = target.text
		assert_eq(NewsSnapshot.line_text(new_book.lines[index]), NewsSnapshot.line_text(old_book.lines[index]))


func _load_copy(file_name: String, text: String) -> NpcChatBook:
	var path: String = _scratch_dir.path_join(file_name)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	# Without its uid, which belongs to the shipped book.
	file.store_string(RegEx.create_from_string(" uid=\"uid://[a-z0-9]+\"\\]").sub(text, "]"))
	file.close()
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as NpcChatBook
