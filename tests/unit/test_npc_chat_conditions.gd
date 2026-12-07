extends GutTest
## Trader chat: lines made more specific by `conditions` (decisions.md D368).
## A line with conditions is said only when they all hold, the most specific
## lines win, and a line without any is always the fallback. Pure: no scene,
## no session, no network.
##
## As in test_npc_chat_responder.gd, the replies are swapped for lines that say
## what they are, so a reply shows which line was picked.


const SEED: int = 4242
const YEARS: int = 6


var _played: WireMatch


func before_all() -> void:
	_played = WireMatch.start(SEED, 3, YEARS + 5)
	_played.play(YEARS)


func _state() -> GameState:
	return _played.state


func _money(amount: int) -> String:
	return "$%d" % amount


## The shipped keywords, with one plain line per slot saying `plain`.
func _content() -> NpcChatContent:
	var content: NpcChatContent = NpcChatContent.load_dir()
	content.lines.clear()
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				content.lines.append(_line("t_%d_%d_%d" % [strategy, topic, value], topic, value, strategy, "plain", []))
	return content


func _line(
	id: String,
	topic: NpcChatLine.Topic,
	value: NpcChatLine.Case,
	strategy: NpcStrategy.Value,
	text: String,
	conditions: Array[String],
	npc_id: StringName = &"",
) -> NpcChatLine:
	var line := NpcChatLine.new()
	line.id = StringName(id)
	line.topic = topic
	line.case = value
	line.strategy = strategy
	line.text = text
	line.npc_id = npc_id
	line.conditions = PackedStringArray(conditions)
	return line


func _greeting(id: String, text: String, conditions: Array[String], npc_id: StringName = &"") -> NpcChatLine:
	return _line(id, NpcChatLine.Topic.GREETING, NpcChatLine.Case.ANY, _trader().strategy, text, conditions, npc_id)


func _responder(content: NpcChatContent) -> NpcChatResponder:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	return NpcChatResponder.new(content, rng, _money)


func _trader() -> NpcTraderState:
	return _state().market.desk.traders[0]


func _mood() -> String:
	if NpcChatResponder.market_case(_state()) == NpcChatLine.Case.BEAR:
		return "bear"
	return "bull"


func _other_mood() -> String:
	if _mood() == "bear":
		return "bull"
	return "bear"


func _ids() -> Array[StringName]:
	var trader_ids: Array[StringName] = []
	for trader: NpcTraderState in _state().market.desk.traders:
		trader_ids.append(trader.id)
	return trader_ids


# ------------------------------------------------------------- selection

func test_a_line_whose_conditions_hold_is_said_over_a_plain_one() -> void:
	var content: NpcChatContent = _content()
	content.lines.append(_greeting("x_mood", "mood", ["mood=" + _mood()]))
	var responder: NpcChatResponder = _responder(content)
	for _turn: int in 3:
		assert_eq(responder.reply(_trader().id, "hi", _state(), &"p0"), "mood")


func test_a_line_whose_conditions_do_not_hold_falls_back_to_the_plain_one() -> void:
	var content: NpcChatContent = _content()
	content.lines.append(_greeting("x_mood", "mood", ["mood=" + _other_mood()]))
	assert_eq(_responder(content).reply(_trader().id, "hi", _state(), &"p0"), "plain")


func test_the_line_with_the_most_conditions_that_hold_wins() -> void:
	var content: NpcChatContent = _content()
	content.lines.append(_greeting("x_one", "one", ["mood=" + _mood()]))
	content.lines.append(_greeting("x_two", "two", ["mood=" + _mood(), "stage=middle"]))
	content.lines.append(_greeting("x_three_wrong", "wrong", ["mood=" + _mood(), "stage=middle", "asked_before=yes"]))
	assert_eq(_responder(content).reply(_trader().id, "hi", _state(), &"p0"), "two")


func test_lines_equally_specific_share_a_bag() -> void:
	var content: NpcChatContent = _content()
	content.lines.append(_greeting("x_a", "a", ["stage=middle"]))
	content.lines.append(_greeting("x_b", "b", ["mood=" + _mood()]))
	var responder: NpcChatResponder = _responder(content)
	var said: Array[String] = []
	for _turn: int in 2:
		said.append(responder.reply(_trader().id, "hi", _state(), &"p0"))
	said.sort()
	assert_eq(said, ["a", "b"] as Array[String], "each said once before either repeats")


func test_a_traders_own_line_still_beats_a_more_specific_general_one() -> void:
	var content: NpcChatContent = _content()
	content.lines.append(_greeting("x_own", "own", [], _trader().id))
	content.lines.append(_greeting("x_general", "general", ["mood=" + _mood(), "stage=middle"]))
	assert_eq(_responder(content).reply(_trader().id, "hi", _state(), &"p0"), "own")


func test_a_traders_own_lines_that_cannot_be_said_leave_it_to_the_general_ones() -> void:
	var content: NpcChatContent = _content()
	content.lines.append(_greeting("x_own", "own", ["mood=" + _other_mood()], _trader().id))
	assert_eq(_responder(content).reply(_trader().id, "hi", _state(), &"p0"), "plain")


func test_asked_before_is_per_player_trader_and_topic() -> void:
	var content: NpcChatContent = _content()
	content.lines.append(_greeting("x_again", "again", ["asked_before=yes"]))
	var responder: NpcChatResponder = _responder(content)
	var other: StringName = _state().market.desk.traders[1].id
	assert_eq(responder.reply(_trader().id, "hi", _state(), &"p0"), "plain")
	assert_eq(responder.reply(_trader().id, "hi", _state(), &"p0"), "again")
	assert_eq(responder.reply(_trader().id, "hi", _state(), &"p1"), "plain", "another player")
	assert_eq(responder.reply(_trader().id, "what is your strategy", _state(), &"p0"), "plain", "another topic")
	assert_eq(responder.reply(other, "hi", _state(), &"p0"), "plain", "another trader")


# ------------------------------------------------------------------ facts

func test_stage_is_opening_before_year_one_and_middle_after() -> void:
	var fresh: WireMatch = WireMatch.start(SEED, 3, 10)
	var responder: NpcChatResponder = _responder(_content())
	var trader_id: StringName = fresh.state.market.desk.traders[0].id
	var before: Dictionary[String, String] = responder.facts(fresh.state, trader_id, &"p0", NpcChatLine.Topic.GREETING, &"")
	assert_eq(before["stage"], "opening")
	assert_false(before.has("asker_leads"), "no standings before year 1")
	assert_eq(responder.facts(_state(), _trader().id, &"p0", NpcChatLine.Topic.GREETING, &"")["stage"], "middle")


func test_stage_is_final_in_the_last_year_and_over_after_it() -> void:
	var short: WireMatch = WireMatch.start(SEED, 3, 3)
	var responder: NpcChatResponder = _responder(_content())
	var trader_id: StringName = short.state.market.desk.traders[0].id
	while short.state.year < short.state.settings.max_years:
		short.play(1)
	assert_false(short.state.is_over)
	assert_eq(responder.facts(short.state, trader_id, &"p0", NpcChatLine.Topic.GREETING, &"")["stage"], "final")
	short.play(1)
	assert_true(short.state.is_over)
	assert_eq(responder.facts(short.state, trader_id, &"p0", NpcChatLine.Topic.GREETING, &"")["stage"], "over")


func test_asker_leads_follows_the_standings() -> void:
	var responder: NpcChatResponder = _responder(_content())
	var leaders: Array[StringName] = TradeRules.winners(_state().players)
	for player: PlayerState in _state().players:
		var expected: String = "no"
		if leaders.has(player.id):
			expected = "yes"
		var known: Dictionary[String, String] = responder.facts(_state(), _trader().id, player.id, NpcChatLine.Topic.GREETING, &"")
		assert_eq(known["asker_leads"], expected, String(player.id))


func test_company_move_is_the_companys_move_last_year() -> void:
	var responder: NpcChatResponder = _responder(_content())
	var latest: EarningsYearResult = _state().latest_result() as EarningsYearResult
	var seen: Dictionary[String, bool] = {}
	for row: StalkState in _state().stalks:
		if not latest.ledgers.has(row.id):
			continue
		var move: float = NewsSelector.company_move_percent(latest, row.id)
		var expected: String = "flat"
		if move > 0.0:
			expected = "up"
		elif move < 0.0:
			expected = "down"
		var known: Dictionary[String, String] = responder.facts(_state(), _trader().id, &"p0", NpcChatLine.Topic.COMPANY, row.id)
		assert_eq(known["company_move"], expected, String(row.id))
		seen[expected] = true
	assert_true(seen.has("up") and seen.has("down"), "the match has risers and fallers")
	assert_false(responder.facts(_state(), _trader().id, &"p0", NpcChatLine.Topic.GREETING, &"").has("company_move"))


func test_a_company_question_picks_the_line_for_how_that_company_moved() -> void:
	var content: NpcChatContent = _content()
	var trader: NpcTraderState = _trader()
	var latest: EarningsYearResult = _state().latest_result() as EarningsYearResult
	var row: StalkState = null
	for candidate: StalkState in _state().stalks:
		if row == null and latest.ledgers.has(candidate.id):
			row = candidate
	var value: NpcChatLine.Case = NpcChatResponder.stance(_state(), trader, row.id)
	var move: String = _responder(content).facts(_state(), trader.id, &"p0", NpcChatLine.Topic.COMPANY, row.id)["company_move"]
	content.lines.append(_line("x_move", NpcChatLine.Topic.COMPANY, value, trader.strategy, "moved", ["company_move=" + move]))
	assert_eq(_responder(content).reply(trader.id, String(row.definition.ticker), _state(), &"p0"), "moved")


# -------------------------------------------------------------- validator

func test_shipped_chat_has_no_condition_problems() -> void:
	assert_eq(NpcChatContent.load_dir().validate(_ids()), [] as Array[String])


func test_the_validator_refuses_bad_conditions() -> void:
	var content: NpcChatContent = _content()
	var strategy: NpcStrategy.Value = NpcStrategy.Value.VALUE
	content.lines.append(_line("bad_form", NpcChatLine.Topic.GREETING, NpcChatLine.Case.ANY, strategy, "x", ["mood bear"]))
	content.lines.append(_line("bad_fact", NpcChatLine.Topic.GREETING, NpcChatLine.Case.ANY, strategy, "x", ["weather=rain"]))
	content.lines.append(_line("bad_value", NpcChatLine.Topic.GREETING, NpcChatLine.Case.ANY, strategy, "x", ["mood=crab"]))
	content.lines.append(_line("bad_topic", NpcChatLine.Topic.GREETING, NpcChatLine.Case.ANY, strategy, "x", ["company_move=up"]))
	content.lines.append(_line("bad_twice", NpcChatLine.Topic.GREETING, NpcChatLine.Case.ANY, strategy, "x", ["mood=bull", "mood=bear"]))
	content.lines.append(_line("good", NpcChatLine.Topic.COMPANY, NpcChatLine.Case.LIKES, strategy, "x", ["company_move=up", "asker_leads=no"]))
	var problems: Array[String] = content.validate(_ids())
	var joined: String = "\n".join(PackedStringArray(problems))
	for id: String in ["bad_form", "bad_fact", "bad_value", "bad_topic", "bad_twice"]:
		assert_string_contains(joined, "chat %s:" % id)
	assert_false(joined.contains("chat good:"), joined)
	assert_eq(problems.size(), 5, joined)


func test_a_line_with_conditions_never_covers_a_slot() -> void:
	var content: NpcChatContent = _content()
	for line: NpcChatLine in content.lines:
		if line.topic == NpcChatLine.Topic.GREETING and line.strategy == NpcStrategy.Value.VALUE:
			line.conditions = PackedStringArray(["mood=bull"])
	var problems: Array[String] = content.validate(_ids())
	assert_eq(problems, ["chat: no line for GREETING (VALUE)"] as Array[String])


func test_the_conditions_tooltip_lists_every_fact_and_value() -> void:
	# The Inspector shows the doc comment above `conditions` as its tooltip,
	# so it must keep up with FACTS.
	var source: String = FileAccess.get_file_as_string("res://src/data/npc_chat_line.gd")
	var end: int = source.find("@export var conditions")
	var start: int = source.rfind("\n\n", end)
	var tooltip: String = source.substr(start, end - start)
	for fact: String in NpcChatLine.FACTS:
		var values: Array = NpcChatLine.FACTS[fact]
		assert_string_contains(tooltip, "%s=%s" % [fact, " / ".join(PackedStringArray(values))])
