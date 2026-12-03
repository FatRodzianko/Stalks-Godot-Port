extends GutTest
## The suggested messages in a desk trader's chat (decisions.md D263). Each must
## be read, by the shipped keywords, as the topic it is offered for.


var _played: WireMatch


func before_all() -> void:
	_played = WireMatch.start(4242, 3, 15)
	_played.play(2)


func _money(amount: int) -> String:
	return str(amount)


func _responder() -> NpcChatResponder:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	return NpcChatResponder.new(NpcChatContent.load_dir(), rng, _money)


func test_one_suggestion_for_each_topic_but_off_topic_and_not_understood() -> void:
	assert_eq(NpcChatSuggestions.TEXTS.size(), NpcChatSuggestions.TOPICS.size())
	for topic: NpcChatLine.Topic in NpcChatKeywords.ORDER:
		if topic != NpcChatLine.Topic.OFF_TOPIC:
			assert_true(NpcChatSuggestions.TOPICS.has(topic), NpcChatLine.topic_label(topic))
	assert_true(NpcChatSuggestions.TOPICS.has(NpcChatLine.Topic.COMPANY))
	assert_false(NpcChatSuggestions.TOPICS.has(NpcChatLine.Topic.OFF_TOPIC))
	assert_false(NpcChatSuggestions.TOPICS.has(NpcChatLine.Topic.NOT_UNDERSTOOD))


func test_every_suggestion_is_read_as_its_topic() -> void:
	var state: GameState = _played.state
	var texts: PackedStringArray = NpcChatSuggestions.for_board(state)
	assert_eq(texts.size(), NpcChatSuggestions.TOPICS.size())
	var responder: NpcChatResponder = _responder()
	for index: int in texts.size():
		var found: NpcChatResponder.Understood = responder.understand(texts[index], state)
		assert_eq(
			found.topic, NpcChatSuggestions.TOPICS[index],
			"%s should be %s" % [texts[index], NpcChatLine.topic_label(NpcChatSuggestions.TOPICS[index])],
		)


func test_the_company_suggestion_names_the_top_company_of_the_board() -> void:
	var state: GameState = _played.state
	var top: StalkState = state.stalks[0]
	var texts: PackedStringArray = NpcChatSuggestions.for_board(state)
	# Found by its topic, not a fixed position (docs/test-audit.md FN11).
	var index: int = NpcChatSuggestions.TOPICS.find(NpcChatLine.Topic.COMPANY)
	assert_eq(texts[index], "what do you think of %s" % String(top.definition.ticker))
	var found: NpcChatResponder.Understood = _responder().understand(texts[index], state)
	assert_eq(found.company_id, top.id)


func test_an_empty_board_leaves_the_company_suggestion_out() -> void:
	var texts: PackedStringArray = NpcChatSuggestions.for_board(GameState.new())
	assert_eq(texts.size(), NpcChatSuggestions.TEXTS.size() - 1)
	for text: String in texts:
		assert_false(text.contains("%s"), text)
