extends GutTest
## Trader chat, phase C1: `NpcChatResponder` (docs/npc-chat-feasibility.md §8,
## decisions.md D256). Pure: no scene, no session, no network.
##
## Most tests swap the shipped replies for lines that say which slot they
## were chosen for, "TOPIC|case|STRATEGY", so a reply shows what the responder
## understood. The keywords are always the shipped ones, so what is tested is
## how the game will really read a message.


const SEED: int = 4242
const YEARS: int = 12


var _played: WireMatch


func before_all() -> void:
	_played = WireMatch.start(SEED, 3, YEARS + 5)
	_played.play(YEARS)


func _state() -> GameState:
	return _played.state


func _money(amount: int) -> String:
	return "$%d" % amount


## The shipped keywords, with one line per slot that names the slot.
func _labelled() -> NpcChatContent:
	var content: NpcChatContent = NpcChatContent.load_dir()
	content.lines.clear()
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				var line := NpcChatLine.new()
				line.id = StringName("t_%d_%d_%d" % [strategy, topic, value])
				line.topic = topic
				line.case = value
				line.strategy = strategy
				line.text = _label(topic, value, strategy)
				content.lines.append(line)
	return content


func _label(topic: NpcChatLine.Topic, value: NpcChatLine.Case, strategy: NpcStrategy.Value) -> String:
	return "%s|%s|%s" % [
		NpcChatLine.topic_label(topic), NpcChatLine.case_label(value), NpcStrategy.name_of(strategy),
	]


func _responder(content: NpcChatContent = null) -> NpcChatResponder:
	if content == null:
		content = _labelled()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	return NpcChatResponder.new(content, rng, _money)


func _understood(text: String) -> NpcChatLine.Topic:
	return _responder().understand(text, _state()).topic


func _stalk_by_ticker(ticker: String) -> StalkState:
	for row: StalkState in _state().stalks:
		if String(row.definition.ticker) == ticker:
			return row
	return null


func _trader(strategy: NpcStrategy.Value) -> NpcTraderState:
	for trader: NpcTraderState in _state().market.desk.traders:
		if trader.strategy == strategy:
			return trader
	return null


func _latest_desk() -> NpcDeskYear:
	return (_state().latest_result() as EarningsYearResult).desk


# ------------------------------------------------------------------ words

func test_words_are_lower_case_without_apostrophes_or_punctuation() -> void:
	assert_eq(NpcChatResponder.words_of("What's up, GINK??"), PackedStringArray(["whats", "up", "gink"]))
	assert_eq(NpcChatResponder.words_of("  PG&Enron!"), PackedStringArray(["pg", "enron"]))
	assert_eq(NpcChatResponder.words_of("<(' ')>"), PackedStringArray())


# ------------------------------------------------------------------ topics

func test_each_topic_is_understood_from_its_keywords() -> void:
	assert_eq(_understood("hello"), NpcChatLine.Topic.GREETING)
	assert_eq(_understood("are you a bot?"), NpcChatLine.Topic.WHO_ARE_YOU)
	assert_eq(_understood("what is your strategy"), NpcChatLine.Topic.STRATEGY)
	assert_eq(_understood("what did you do last year"), NpcChatLine.Topic.LAST_MOVE)
	assert_eq(_understood("what do you own"), NpcChatLine.Topic.HOLDINGS)
	assert_eq(_understood("how is the market"), NpcChatLine.Topic.MARKET)
	assert_eq(_understood("what should I get"), NpcChatLine.Topic.TIP)
	assert_eq(_understood("thoughts on my move?"), NpcChatLine.Topic.MY_TRADES)
	assert_eq(_understood("thanks, bye"), NpcChatLine.Topic.SIGN_OFF)


func test_nothing_recognised_is_not_understood() -> void:
	assert_eq(_understood("asdf qwerty"), NpcChatLine.Topic.NOT_UNDERSTOOD)
	assert_eq(_understood(""), NpcChatLine.Topic.NOT_UNDERSTOOD)


func test_a_question_beats_a_greeting_and_my_trade_beats_last_move() -> void:
	assert_eq(_understood("hi, what do you own?"), NpcChatLine.Topic.HOLDINGS)
	assert_eq(_understood("what did you think of my trade"), NpcChatLine.Topic.MY_TRADES)


func test_a_company_named_beats_every_keyword() -> void:
	var gink: StalkState = _stalk_by_ticker("GINK")
	var found: NpcChatResponder.Understood = _responder().understand("hi, should I buy gink?", _state())
	assert_eq(found.topic, NpcChatLine.Topic.COMPANY)
	assert_eq(found.company_id, gink.id)


func test_a_company_is_named_by_ticker_whole_name_or_a_word_only_it_has() -> void:
	var responder: NpcChatResponder = _responder()
	var pillow: StalkState = _stalk_by_ticker("PLLW")
	var enron: StalkState = _stalk_by_ticker("PGEN")
	var index: StalkState = _stalk_by_ticker("MUTLX")
	assert_eq(responder.understand("PLLW", _state()).company_id, pillow.id)
	assert_eq(responder.understand("what about the pillows one", _state()).company_id, pillow.id)
	assert_eq(responder.understand("thoughts on PG&Enron", _state()).company_id, enron.id)
	assert_eq(responder.understand("my mutuals and me inc.", _state()).company_id, index.id)


func test_a_keyword_or_a_short_word_never_names_a_company() -> void:
	# "my" is in "My Mutuals and Me Inc." and a keyword; "me" is too short.
	assert_eq(_understood("my"), NpcChatLine.Topic.MY_TRADES)
	assert_eq(_responder().understand("me and you", _state()).company_id, &"")
	# A word of a company's name inside another word is not that word.
	assert_eq(_responder().understand("ginkgo", _state()).company_id, &"")


# ------------------------------------------------------------------- cases

func test_last_move_says_what_the_desk_record_says_the_trader_did() -> void:
	var responder: NpcChatResponder = _responder()
	var desk: NpcDeskYear = _latest_desk()
	for trader: NpcTraderState in _state().market.desk.traders:
		var action: NpcTraderDefinition.Situation = desk.actions[trader.id]
		var reply: String = responder.reply(trader.id, "what did you do", _state(), &"p0")
		var word: String = MarketReadouts.situation_word(action)
		assert_eq(reply, "LAST MOVE|%s|%s" % [word, NpcStrategy.name_of(trader.strategy)], String(trader.id))


func test_last_move_names_the_company_and_shares_traded() -> void:
	var content: NpcChatContent = _labelled()
	for line: NpcChatLine in content.lines:
		if line.topic == NpcChatLine.Topic.LAST_MOVE:
			line.text = "{company}/{shares}"
	var responder: NpcChatResponder = _responder(content)
	var desk: NpcDeskYear = _latest_desk()
	var checked: int = 0
	for trader: NpcTraderState in _state().market.desk.traders:
		var action: NpcTraderDefinition.Situation = desk.actions[trader.id]
		if action != NpcTraderDefinition.Situation.BOUGHT and action != NpcTraderDefinition.Situation.SWITCHED:
			continue
		var target: StringName = desk.targets[trader.id]
		var shares: int = desk.trades[trader.id][target]
		var reply: String = responder.reply(trader.id, "what did you buy last year", _state(), &"p0")
		assert_eq(reply, "%s/%d" % [_state().stalk_by_id(target).definition.display_name, shares])
		checked += 1
	assert_gt(checked, 0, "somebody bought in the latest year")


func test_a_held_line_names_the_largest_holding() -> void:
	# D439. The desk record is changed so that every trader traded nothing.
	var played: WireMatch = WireMatch.start(SEED, 3, 10)
	played.play(3)
	var desk: NpcDeskYear = (played.state.latest_result() as EarningsYearResult).desk
	var content: NpcChatContent = _labelled()
	for line: NpcChatLine in content.lines:
		if line.case == NpcChatLine.Case.HELD or line.case == NpcChatLine.Case.HOLDS_SOME:
			line.text = "{company}/{shares}"
	var responder: NpcChatResponder = _responder(content)
	var named: int = 0
	for trader: NpcTraderState in played.state.market.desk.traders:
		desk.actions[trader.id] = NpcTraderDefinition.Situation.HELD
		var reply: String = responder.reply(trader.id, "what did you do", played.state, &"p0")
		if trader.held_ids().is_empty() and trader.shorted_ids().is_empty():
			assert_eq(reply, _label(NpcChatLine.Topic.STRATEGY, NpcChatLine.Case.ANY, trader.strategy))
			continue
		assert_eq(reply, responder.reply(trader.id, "what do you own", played.state, &"p0"))
		named += 1
	assert_gt(named, 0, "somebody holds something")


func test_before_year_one_a_held_line_naming_a_company_gets_the_strategy() -> void:
	var fresh: WireMatch = WireMatch.start(SEED, 3, 10)
	var content: NpcChatContent = _labelled()
	for line: NpcChatLine in content.lines:
		if line.case == NpcChatLine.Case.HELD:
			line.text = "Kept {company}."
	var trader: NpcTraderState = fresh.state.market.desk.traders[0]
	assert_eq(
		_responder(content).reply(trader.id, "what did you do", fresh.state, &"p0"),
		_label(NpcChatLine.Topic.STRATEGY, NpcChatLine.Case.ANY, trader.strategy),
	)


func test_a_line_with_a_mistake_is_never_said() -> void:
	# D439: a misspelled slot, a slot never closed, and no text. With a good
	# line beside it, that one is said; with none, the STRATEGY line.
	var trader: NpcTraderState = _trader(NpcStrategy.Value.VALUE)
	for mistake: String in ["Hi {plyer}", "Hi {player", " "]:
		var content: NpcChatContent = _labelled()
		var greeting: NpcChatLine = null
		for line: NpcChatLine in content.lines:
			if line.topic == NpcChatLine.Topic.GREETING and line.strategy == trader.strategy:
				greeting = line
		greeting.text = mistake
		assert_eq(
			_responder(content).reply(trader.id, "hi", _state(), &"p0"),
			_label(NpcChatLine.Topic.STRATEGY, NpcChatLine.Case.ANY, trader.strategy), mistake,
		)
		var good: NpcChatLine = greeting.duplicate()
		good.text = "good"
		content.lines.append(good)
		var responder: NpcChatResponder = _responder(content)
		for attempt: int in 4:
			assert_eq(responder.reply(trader.id, "hi", _state(), &"p0"), "good", mistake)


func test_lines_sharing_an_id_still_answer_their_own_question() -> void:
	var trader: NpcTraderState = _trader(NpcStrategy.Value.VALUE)
	var content: NpcChatContent = _labelled()
	for line: NpcChatLine in content.lines.duplicate():
		line.id = &""
		content.lines.append(line.duplicate())
	var responder: NpcChatResponder = _responder(content)
	for attempt: int in 3:
		assert_string_starts_with(responder.reply(trader.id, "hi", _state(), &"p0"), "GREETING|")
		assert_string_starts_with(responder.reply(trader.id, "bye", _state(), &"p0"), "SIGN OFF|")


func test_holdings_say_whether_anything_is_held() -> void:
	var responder: NpcChatResponder = _responder()
	for trader: NpcTraderState in _state().market.desk.traders:
		var holds: bool = not (trader.held_ids().is_empty() and trader.shorted_ids().is_empty())
		var expected: String = "holds none"
		if holds:
			expected = "holds some"
		var reply: String = responder.reply(trader.id, "what do you own", _state(), &"p0")
		assert_eq(reply, "HOLDINGS|%s|%s" % [expected, NpcStrategy.name_of(trader.strategy)])


func test_stance_likes_what_is_held_and_dislikes_what_is_shorted() -> void:
	var liked: int = 0
	var disliked: int = 0
	for trader: NpcTraderState in _state().market.desk.traders:
		for stalk_id: StringName in trader.held_ids():
			assert_eq(NpcChatResponder.stance(_state(), trader, stalk_id), NpcChatLine.Case.LIKES)
			liked += 1
		for company_id: StringName in trader.shorted_ids():
			assert_eq(NpcChatResponder.stance(_state(), trader, company_id), NpcChatLine.Case.DISLIKES)
			disliked += 1
	assert_gt(liked, 0)
	assert_gt(disliked, 0)


func test_stance_is_neutral_on_a_company_untouched() -> void:
	var trader: NpcTraderState = _trader(NpcStrategy.Value.INDEXER)
	var bond: StalkState = _stalk_by_ticker("BERRY")
	assert_eq(trader.shares_of(bond.id), 0, "an indexer never holds the bond")
	assert_eq(NpcChatResponder.stance(_state(), trader, bond.id), NpcChatLine.Case.NEUTRAL)


func test_a_company_question_fills_the_company_industry_and_price() -> void:
	var content: NpcChatContent = _labelled()
	for line: NpcChatLine in content.lines:
		if line.topic == NpcChatLine.Topic.COMPANY:
			line.text = "{company}/{industry}/{price}"
	var gink: StalkState = _stalk_by_ticker("GINK")
	var company: CompanyState = _state().market.company_by_id(gink.id)
	var industry_name: String = ""
	for industry: IndustryState in _state().market.industries:
		if industry.id == company.profile.industry:
			industry_name = industry.definition.display_name
	var reply: String = _responder(content).reply(_trader(NpcStrategy.Value.VALUE).id, "GINK?", _state(), &"p0")
	assert_eq(reply, "%s/%s/$%d" % [gink.definition.display_name, industry_name, gink.price])


func test_the_market_reply_follows_the_latest_mood() -> void:
	var expected: String = "bull"
	if _state().latest_result().mood == MarketMood.Value.BEAR:
		expected = "bear"
	var trader: NpcTraderState = _trader(NpcStrategy.Value.MOMENTUM)
	assert_eq(_responder().reply(trader.id, "market?", _state(), &"p0"), "MARKET|%s|MOMENTUM" % expected)


func test_the_market_is_bull_before_any_year() -> void:
	var fresh: WireMatch = WireMatch.start(SEED, 3, 10)
	assert_eq(NpcChatResponder.market_case(fresh.state), NpcChatLine.Case.BULL)


func _market_lines(text: String) -> NpcChatContent:
	var content: NpcChatContent = _labelled()
	for line: NpcChatLine in content.lines:
		if line.topic == NpcChatLine.Topic.MARKET:
			line.text = text
	return content


func _percent(value: float) -> String:
	return "%d%%" % roundi(value)


func test_market_year_slots_are_the_latest_year() -> void:
	var latest: EarningsYearResult = _state().latest_result() as EarningsYearResult
	var mood: String = "bull"
	if latest.mood == MarketMood.Value.BEAR:
		mood = "bear"
	var gainer: StringName = &""
	var loser: StringName = &""
	var best: float = -INF
	var worst: float = INF
	for row: StalkState in _state().stalks:
		if not latest.ledgers.has(row.id):
			continue
		var move: float = NewsSelector.company_move_percent(latest, row.id)
		if move > best:
			best = move
			gainer = row.id
		if move < worst:
			worst = move
			loser = row.id
	assert_ne(gainer, loser)
	var content: NpcChatContent = _market_lines("{mood}|{move}|{gainer}|{gainer_move}|{loser}|{loser_move}")
	var rng := StalksFixture.rng(SEED)
	var responder := NpcChatResponder.new(content, rng, _money, _percent)
	var reply: String = responder.reply(_trader(NpcStrategy.Value.VALUE).id, "market?", _state(), &"p0")
	assert_eq(reply, "|".join([
		mood,
		_percent(latest.index_move_percent),
		_state().stalk_by_id(gainer).definition.display_name,
		_percent(best),
		_state().stalk_by_id(loser).definition.display_name,
		_percent(worst),
	]))


func test_without_a_percent_format_a_move_is_signed_whole_percent() -> void:
	var latest: EarningsYearResult = _state().latest_result() as EarningsYearResult
	var reply: String = _responder(_market_lines("{move}")).reply(
		_trader(NpcStrategy.Value.VALUE).id, "market?", _state(), &"p0",
	)
	assert_eq(reply, Palette.format_percent_change(latest.index_move_percent))


func test_before_year_one_a_market_line_with_a_year_slot_is_never_said() -> void:
	var fresh: WireMatch = WireMatch.start(SEED, 3, 10)
	var content: NpcChatContent = _market_lines("Up {move}.")
	for line: NpcChatLine in content.lines.duplicate():
		if line.topic == NpcChatLine.Topic.MARKET and line.case == NpcChatLine.Case.BULL:
			var plain: NpcChatLine = line.duplicate()
			plain.id = StringName(String(line.id) + "_plain")
			plain.text = "Nothing yet."
			content.lines.append(plain)
	var responder: NpcChatResponder = _responder(content)
	var trader: NpcTraderState = fresh.state.market.desk.traders[0]
	for attempt: int in 6:
		assert_eq(responder.reply(trader.id, "market?", fresh.state, &"p0"), "Nothing yet.")


func test_before_year_one_with_only_year_slot_lines_the_market_gets_the_strategy() -> void:
	# D438. Every trader, so every strategy; and once a year is in, the same
	# question gets the MARKET line again.
	var fresh: WireMatch = WireMatch.start(SEED, 3, 10)
	var responder: NpcChatResponder = _responder(_market_lines("Moved {move}."))
	for trader: NpcTraderState in fresh.state.market.desk.traders:
		assert_eq(
			responder.reply(trader.id, "market?", fresh.state, &"p0"),
			_label(NpcChatLine.Topic.STRATEGY, NpcChatLine.Case.ANY, trader.strategy),
		)
	fresh.play(1)
	for trader: NpcTraderState in fresh.state.market.desk.traders:
		assert_string_starts_with(responder.reply(trader.id, "market?", fresh.state, &"p0"), "Moved ")


func test_every_shipped_trader_answers_about_the_market_before_year_one() -> void:
	var fresh: WireMatch = WireMatch.start(SEED, 3, 10)
	var responder: NpcChatResponder = _responder(NpcChatContent.load_dir())
	for trader: NpcTraderState in fresh.state.market.desk.traders:
		var reply: String = responder.reply(trader.id, "market?", fresh.state, &"p0")
		assert_ne(reply, "", String(trader.id))
		assert_false(reply.contains("{"), reply)


func test_a_tip_is_what_the_traders_rule_picks_now() -> void:
	var content: NpcChatContent = _labelled()
	for line: NpcChatLine in content.lines:
		if line.topic == NpcChatLine.Topic.TIP:
			line.text = "{company}"
	var trader: NpcTraderState = _trader(NpcStrategy.Value.VALUE)
	var pick: StringName = NpcDesk.target_for(NpcStrategy.Value.VALUE, _state(), 0)
	assert_ne(pick, &"")
	assert_eq(
		_responder(content).reply(trader.id, "any tips?", _state(), &"p0"),
		_state().stalk_by_id(pick).definition.display_name,
	)


## The same match as `_played`, played one year at a time until the latest
## year's mood is `mood`, or null if it never is. Lets a test pick the mood
## it needs instead of taking whichever one the seed lands on.
func _played_to(mood: MarketMood.Value) -> WireMatch:
	var played: WireMatch = WireMatch.start(SEED, 3, YEARS + 5)
	var loop_guard: int = 0
	while not played.state.is_over:
		loop_guard += 1
		if loop_guard > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		WireMatch.play_year(played.authority)
		if played.state.latest_result().mood == mood:
			return played
	return null


func _panic_tip_reply(played: WireMatch) -> String:
	var trader: NpcTraderState = null
	for each: NpcTraderState in played.state.market.desk.traders:
		if each.strategy == NpcStrategy.Value.PANIC:
			trader = each
			break
	assert_not_null(trader, "the desk has a PANIC trader")
	if trader == null:
		return ""
	return _responder().reply(trader.id, "any tips?", played.state, &"p0")


# Both moods run every time, rather than whichever one the seed reaches
# (docs/test-audit.md FN8).
func test_panic_in_a_bull_year_answers_a_tip_with_its_strategy() -> void:
	var played: WireMatch = _played_to(MarketMood.Value.BULL)
	assert_not_null(played, "the seed plays a bull year")
	if played == null:
		return
	assert_eq(_panic_tip_reply(played), "STRATEGY|any|PANIC")


func test_panic_in_a_bear_year_answers_a_tip() -> void:
	var played: WireMatch = _played_to(MarketMood.Value.BEAR)
	assert_not_null(played, "the seed plays a bear year")
	if played == null:
		return
	assert_eq(_panic_tip_reply(played), "TIP|any|PANIC")


func test_my_trades_agree_disagree_or_none() -> void:
	var trader: NpcTraderState = null
	for each: NpcTraderState in _state().market.desk.traders:
		if not each.held_ids().is_empty():
			trader = each
			break
	var held: StringName = trader.held_ids()[0]
	var name: String = NpcStrategy.name_of(trader.strategy)
	var responder: NpcChatResponder = _responder()
	assert_eq(responder.reply(trader.id, "my trade?", _state(), &"p0"), "MY TRADES|no trades|%s" % name)
	assert_eq(responder.reply(trader.id, "my trade?", _state(), &"p0", held, 10), "MY TRADES|agrees|%s" % name)
	assert_eq(responder.reply(trader.id, "my trade?", _state(), &"p0", held, -10), "MY TRADES|disagrees|%s" % name)


# ------------------------------------------------------------------- lines

func test_every_line_of_a_slot_is_said_before_any_is_repeated() -> void:
	var content: NpcChatContent = _labelled()
	for index: int in 2:
		var extra := NpcChatLine.new()
		extra.id = StringName("extra_%d" % index)
		extra.topic = NpcChatLine.Topic.GREETING
		extra.strategy = NpcStrategy.Value.VALUE
		extra.text = "extra %d" % index
		content.lines.append(extra)
	var responder: NpcChatResponder = _responder(content)
	var trader: NpcTraderState = _trader(NpcStrategy.Value.VALUE)
	var said: Dictionary[String, int] = {}
	for round: int in 3:
		said[responder.reply(trader.id, "hello", _state(), &"p0")] = round
	assert_eq(said.size(), 3, "three lines, three different replies")


func test_a_traders_own_line_is_said_before_its_strategys() -> void:
	var content: NpcChatContent = _labelled()
	var trader: NpcTraderState = _trader(NpcStrategy.Value.VALUE)
	var own := NpcChatLine.new()
	own.id = &"own"
	own.npc_id = trader.id
	own.topic = NpcChatLine.Topic.GREETING
	own.strategy = NpcStrategy.Value.VALUE
	own.text = "mine, {trader} to {player}"
	content.lines.append(own)
	var reply: String = _responder(content).reply(trader.id, "hello", _state(), &"p0")
	assert_eq(reply, "mine, %s to %s" % [
		trader.definition.display_name, _state().player_by_id(&"p0").display_name,
	])


func test_a_trader_not_on_the_desk_says_nothing() -> void:
	assert_eq(_responder().reply(&"nobody", "hello", _state(), &"p0"), "")


# ---------------------------------------------------- the rules that matter

func test_nothing_the_player_typed_is_ever_repeated() -> void:
	# Every reply is an authored line with game values in it. A marker word in
	# every message, whatever else it says, never comes back out.
	var responder: NpcChatResponder = NpcChatResponder.new(
		NpcChatContent.load_dir(), StalksFixture.rng(SEED), _money,
	)
	var vocabulary: PackedStringArray = [
		"hi", "my", "own", "market", "should", "bot", "bye", "did", "GINK", "pillow",
		"zqxjv", "the", "<(' ')>", "{company}", "{trader}", "strategy", "??",
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for attempt: int in 300:
		var words: PackedStringArray = ["zqxjv"]
		for count: int in rng.randi_range(0, 6):
			words.append(vocabulary[rng.randi_range(0, vocabulary.size() - 1)])
		var traders: Array[NpcTraderState] = _state().market.desk.traders
		var trader: NpcTraderState = traders[rng.randi_range(0, traders.size() - 1)]
		var reply: String = responder.reply(trader.id, " ".join(words), _state(), &"p0")
		assert_false(reply.is_empty(), "the shipped content answers everything")
		assert_false(reply.to_lower().contains("zqxjv"), reply)
		assert_false(reply.contains("{"), reply)


func test_asking_never_moves_the_match() -> void:
	var before: PackedStringArray = WireMatch.state_lines(_state())
	var responder: NpcChatResponder = NpcChatResponder.new(
		NpcChatContent.load_dir(), StalksFixture.rng(SEED), _money,
	)
	var messages: PackedStringArray = [
		"hello", "who are you", "strategy", "what did you do", "what do you own", "GINK",
		"market", "tip", "my trade", "bye", "asdf",
	]
	for trader: NpcTraderState in _state().market.desk.traders:
		for message: String in messages:
			responder.reply(trader.id, message, _state(), &"p0", trader.held_ids().front() if not trader.held_ids().is_empty() else &"", 5)
	var after: PackedStringArray = WireMatch.state_lines(_state())
	assert_eq(WireMatch.first_difference(before, after), "")
