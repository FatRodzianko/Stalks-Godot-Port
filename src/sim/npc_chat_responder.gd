class_name NpcChatResponder
extends RefCounted
## A desk trader's reply to a message a player typed to it: the trader chat of
## docs/npc-chat-feasibility.md §8, phase C1 (decisions.md D240, D256).
##
## **Every reply is a line the owner wrote**, an `NpcChatLine`, with its slots
## filled from the game. Four steps, each its own function and each tested:
##
## 1. **Topic, from the words** (`understand`): a company named in the message
##    makes it a COMPANY question; otherwise the first topic in
##    `NpcChatKeywords.ORDER` with a keyword among the words; otherwise
##    NOT_UNDERSTOOD.
## 2. **Case, from the state**: what the trader did last year, what it holds,
##    its stance on a company (`stance`), the market's mood, how the asker's
##    last trade looks to it.
## 3. **Line, from the content**: the trader's own lines for that slot if any
##    of them can be said, else its strategy's; among those, the ones with the
##    most `conditions` that all hold (`facts`, decisions.md D368). They are
##    drawn without replacement (the news's bag), so a line repeats only after
##    every other line that could be said has been.
## 4. **Slots, filled.** Nothing the player typed is ever put in one. Every
##    slot and where its value comes from: docs/text-slots.md.
##
## **Pure, and outside the game.** It reads the `GameState` it is handed and
## changes nothing in it; its only random draws are from the generator it is
## given, which is never the match's. It reads only what every machine has
## (the board, the replayed desk and its year records), so a trader cannot let
## slip anything the host knows early, such as next year's draws (D205).
## Messages are not part of the game (D192), so nothing here needs to agree
## between machines: two players asking one trader may get different lines.


## What a message was understood as.
class Understood:
	extends RefCounted
	var topic: NpcChatLine.Topic = NpcChatLine.Topic.NOT_UNDERSTOOD
	## The company named, for a COMPANY question.
	var company_id: StringName = &""


## A word of a company's name counts as naming it only when it is at least this
## long and no other name has it: "pillow" names My Pillow, Your Pillow, We're
## All Pillows!, but "your" and "from" name nothing, being too short.
const NAME_WORD_MIN_LENGTH: int = 5


var _content: NpcChatContent
var _rng: RandomNumberGenerator
var _format_money: Callable
var _format_percent: Callable
var _keyword_topics: Dictionary[String, NpcChatLine.Topic] = {}
## The lines not yet said, per trader and per set of lines that could be said,
## keyed as `_draw` writes it.
var _bags: Dictionary[String, Array] = {}
## The topics each player has asked each trader, for `asked_before`: a key
## `asker|trader|topic` for each. Kept only while this responder lives.
var _asked: Dictionary[String, bool] = {}
## The company the reply being worked out is about, for `company_move`; set
## wherever `{company}` is, empty when the reply names none.
var _subject: StringName = &""


## `rng` is the chat's own, never the match's. `format_money` turns a whole
## amount into the text the game shows for money, and `format_percent` a
## percent move (`Palette.format_percent_change`, `+7%`); they are handed in
## because the game's one helper for each is the UI's, which a `src/sim/` class
## may not reach. Without `format_percent`, a move is written as a signed whole
## number and `%`, which is what the game's helper writes too.
func _init(
	content: NpcChatContent,
	rng: RandomNumberGenerator,
	format_money: Callable,
	format_percent: Callable = Callable(),
) -> void:
	_content = content
	_rng = rng
	_format_money = format_money
	_format_percent = format_percent
	if not _format_percent.is_valid():
		_format_percent = _bare_percent
	for entry: NpcChatKeywords in content.keywords:
		for word: String in entry.words:
			_keyword_topics[word] = entry.topic


## The reply of `trader_id` to `text`, which `asker_id` typed and which has
## already been cleaned as any message is (`MessageRules.clean`).
## `last_trade_id` and `last_trade_shares` are the asker's most recent trade this
## year, shares negative for a sale; an empty id when they have not traded.
## Empty only when the trader is not on the desk, or neither its slot nor
## STRATEGY has a line that can be said, which the tests do not allow in
## shipped content.
func reply(
	trader_id: StringName,
	text: String,
	state: GameState,
	asker_id: StringName,
	last_trade_id: StringName = &"",
	last_trade_shares: int = 0,
) -> String:
	var trader: NpcTraderState = state.market.desk.trader_by_id(trader_id)
	if trader == null:
		return ""
	var understood: Understood = understand(text, state)
	var topic: NpcChatLine.Topic = understood.topic
	_subject = &""
	var value: NpcChatLine.Case = NpcChatLine.Case.ANY
	var slots: Dictionary[String, String] = {
		"{trader}": trader.definition.display_name,
		"{player}": _player_name(state, asker_id),
	}
	match topic:
		NpcChatLine.Topic.LAST_MOVE:
			value = _last_move(state, trader, slots)
		NpcChatLine.Topic.HOLDINGS:
			value = _holdings(state, trader, slots)
		NpcChatLine.Topic.COMPANY:
			value = stance(state, trader, understood.company_id)
			_company_slots(state, understood.company_id, slots)
		NpcChatLine.Topic.MARKET:
			value = market_case(state)
			_year_slots(state, slots)
		NpcChatLine.Topic.TIP:
			var pick: StringName = tip_for(state, trader)
			if pick == &"":
				topic = NpcChatLine.Topic.STRATEGY
			else:
				_company_slots(state, pick, slots)
		NpcChatLine.Topic.MY_TRADES:
			value = _my_trades(state, trader, last_trade_id, last_trade_shares, slots)
	var known: Dictionary[String, String] = facts(state, trader_id, asker_id, topic, _subject)
	var line: NpcChatLine = _draw(trader, topic, value, slots, known)
	# No line can be said: each names something this moment does not have, such
	# as last year's figures before year 1 (D438), or has a mistake in it
	# (D439). It answers with how it trades, as TIP does.
	if line == null and topic != NpcChatLine.Topic.STRATEGY:
		topic = NpcChatLine.Topic.STRATEGY
		known = facts(state, trader_id, asker_id, topic, _subject)
		line = _draw(trader, topic, NpcChatLine.Case.ANY, slots, known)
	if line == null:
		return ""
	_asked[_asked_key(asker_id, trader_id, topic)] = true
	return _fill(line.text, slots)


## The facts a line's `conditions` are tested against, for a reply on `topic`
## from `trader_id` to `asker_id` about `company_id` (empty for none). What
## each fact means is `NpcChatLine.FACTS`; a fact not known is left out.
## Like everything here, read only from what every machine has.
func facts(
	state: GameState,
	trader_id: StringName,
	asker_id: StringName,
	topic: NpcChatLine.Topic,
	company_id: StringName,
) -> Dictionary[String, String]:
	var known: Dictionary[String, String] = {}
	var latest: YearResult = state.latest_result()
	known["stage"] = _stage(state)
	known["mood"] = "bull"
	if market_case(state) == NpcChatLine.Case.BEAR:
		known["mood"] = "bear"
	known["asked_before"] = "no"
	if _asked.has(_asked_key(asker_id, trader_id, topic)):
		known["asked_before"] = "yes"
	if latest != null:
		known["asker_leads"] = "no"
		if TradeRules.winners(state.players).has(asker_id):
			known["asker_leads"] = "yes"
	var earnings: EarningsYearResult = latest as EarningsYearResult
	if company_id != &"" and earnings != null and earnings.ledgers.has(company_id):
		var move: float = NewsSelector.company_move_percent(earnings, company_id)
		known["company_move"] = "flat"
		if move > 0.0:
			known["company_move"] = "up"
		elif move < 0.0:
			known["company_move"] = "down"
	return known


## `stage`, as `NpcChatLine.FACTS` says.
static func _stage(state: GameState) -> String:
	if state.latest_result() == null:
		return "opening"
	if state.is_over or state.continued or state.has_passed_final_year():
		return "over"
	if state.settings != null and state.year == state.settings.max_years:
		return "final"
	return "middle"


static func _asked_key(asker_id: StringName, trader_id: StringName, topic: NpcChatLine.Topic) -> String:
	return "%s|%s|%d" % [asker_id, trader_id, topic]


## Step 1: what `text` asks, by the rule in the class notes.
func understand(text: String, state: GameState) -> Understood:
	var found := Understood.new()
	var words: PackedStringArray = words_of(text)
	var company_id: StringName = company_named(words, state)
	if company_id != &"":
		found.topic = NpcChatLine.Topic.COMPANY
		found.company_id = company_id
		return found
	for topic: NpcChatLine.Topic in NpcChatKeywords.ORDER:
		for word: String in words:
			if _keyword_topics.get(word, -1) == topic:
				found.topic = topic
				return found
	return found


## The company `words` name, or `&""`. A company is named by its whole name
## (its words in order), its ticker, or one of its words that is long enough and
## in no other name (`NAME_WORD_MIN_LENGTH`). The whole name beats a single
## word, so a name inside another is still told apart; a keyword never counts
## as a name word or a ticker. Ties go to the row higher on the board.
func company_named(words: PackedStringArray, state: GameState) -> StringName:
	var names: Dictionary[StringName, PackedStringArray] = {}
	var used: Dictionary[String, int] = {}
	for row: StalkState in state.stalks:
		var name_words: PackedStringArray = words_of(row.definition.display_name)
		names[row.id] = name_words
		var seen: Dictionary[String, bool] = {}
		for word: String in name_words:
			if not seen.has(word):
				seen[word] = true
				used[word] = used.get(word, 0) + 1

	var best_id: StringName = &""
	var best_score: int = 0
	for row: StalkState in state.stalks:
		var name_words: PackedStringArray = names[row.id]
		var score: int = 0
		if not name_words.is_empty() and _contains_run(words, name_words):
			score = name_words.size() + 1
		elif _is_a_name(String(row.definition.ticker).to_lower(), words):
			score = 1
		else:
			for word: String in name_words:
				if word.length() >= NAME_WORD_MIN_LENGTH and used[word] == 1 and _is_a_name(word, words):
					score = 1
		if score > best_score:
			best_score = score
			best_id = row.id
	return best_id


## Step 2 for COMPANY, and the start of MY_TRADES: how `trader` stands on
## `company_id`. LIKES when it holds it; DISLIKES when it is short it, or a long
## trader sold it last year; NEUTRAL otherwise. A SHORT trader never holds a
## company, so never LIKES one.
static func stance(state: GameState, trader: NpcTraderState, company_id: StringName) -> NpcChatLine.Case:
	if trader.shares_of(company_id) > 0:
		return NpcChatLine.Case.LIKES
	if trader.short_of(company_id) > 0:
		return NpcChatLine.Case.DISLIKES
	var desk: NpcDeskYear = _latest_desk(state)
	if desk != null and not NpcStrategy.is_short(trader.strategy):
		if desk.traded_by(trader.id, false).has(company_id):
			return NpcChatLine.Case.DISLIKES
	return NpcChatLine.Case.NEUTRAL


## Step 2 for MARKET: the mood of the latest year played; BULL before any has
## been, as the market news is in year 1.
static func market_case(state: GameState) -> NpcChatLine.Case:
	var latest: YearResult = state.latest_result()
	if latest != null and latest.mood == MarketMood.Value.BEAR:
		return NpcChatLine.Case.BEAR
	return NpcChatLine.Case.BULL


## Step 2 for TIP: what the trader's own rule picks on the board as it stands
## (`NpcDesk.target_for`), or `&""` when it picks nothing - and for PANIC in a
## bull year, whose pick is a random draw the chat cannot repeat. A reply then
## falls back to STRATEGY.
static func tip_for(state: GameState, trader: NpcTraderState) -> StringName:
	if trader.strategy == NpcStrategy.Value.PANIC and market_case(state) == NpcChatLine.Case.BULL:
		return &""
	return NpcDesk.target_for(trader.strategy, state, 0)


## `text` as words: lower case, apostrophes dropped ("what's" is `whats`),
## split on anything that is not a letter or a digit.
static func words_of(text: String) -> PackedStringArray:
	var words: PackedStringArray = []
	var current: String = ""
	for character: String in text.to_lower().replace("'", ""):
		var code: int = character.unicode_at(0)
		var is_letter: bool = code >= 0x61 and code <= 0x7A
		var is_digit: bool = code >= 0x30 and code <= 0x39
		if is_letter or is_digit:
			current += character
		elif not current.is_empty():
			words.append(current)
			current = ""
	if not current.is_empty():
		words.append(current)
	return words


# ------------------------------------------------------------------ cases

func _last_move(state: GameState, trader: NpcTraderState, slots: Dictionary[String, String]) -> NpcChatLine.Case:
	var desk: NpcDeskYear = _latest_desk(state)
	if desk == null:
		_holdings(state, trader, slots)
		return NpcChatLine.Case.HELD
	var action: NpcTraderDefinition.Situation = _as_single_move(desk.actions.get(trader.id, NpcTraderDefinition.Situation.HELD))
	var traded: Array[StringName] = []
	match action:
		NpcTraderDefinition.Situation.BOUGHT, NpcTraderDefinition.Situation.COVERED:
			traded = desk.traded_by(trader.id, true)
		NpcTraderDefinition.Situation.SOLD, NpcTraderDefinition.Situation.SHORTED:
			traded = desk.traded_by(trader.id, false)
	if not traded.is_empty():
		var by_stalk: Dictionary = desk.trades[trader.id]
		slots["{company}"] = _stalk_name(state, traded[0])
		slots["{shares}"] = str(absi(int(by_stalk[traded[0]])))
		_subject = traded[0]
	match action:
		NpcTraderDefinition.Situation.BOUGHT:
			return NpcChatLine.Case.BOUGHT
		NpcTraderDefinition.Situation.SOLD:
			return NpcChatLine.Case.SOLD
		NpcTraderDefinition.Situation.SHORTED:
			return NpcChatLine.Case.SHORTED
		NpcTraderDefinition.Situation.COVERED:
			return NpcChatLine.Case.COVERED
	# It traded nothing, so the line may name what it kept (D439). With nothing
	# held the slots stay unset, and a line using them is not said.
	_holdings(state, trader, slots)
	return NpcChatLine.Case.HELD


## A switch answers as what it bought and a covered-and-shorted as what it
## shorted: LAST_MOVE has no case of its own for them, and the new position is
## the move worth talking about (D258).
static func _as_single_move(action: NpcTraderDefinition.Situation) -> NpcTraderDefinition.Situation:
	match action:
		NpcTraderDefinition.Situation.SWITCHED:
			return NpcTraderDefinition.Situation.BOUGHT
		NpcTraderDefinition.Situation.COVERED_AND_SHORTED:
			return NpcTraderDefinition.Situation.SHORTED
	return action


## HOLDS_SOME or HOLDS_NONE; `{company}` and `{shares}` are its largest
## position by value, long or short.
func _holdings(state: GameState, trader: NpcTraderState, slots: Dictionary[String, String]) -> NpcChatLine.Case:
	var best_id: StringName = &""
	var best_shares: int = 0
	var best_value: int = -1
	var positions: Dictionary[StringName, int] = {}
	for stalk_id: StringName in trader.held_ids():
		positions[stalk_id] = trader.shares_of(stalk_id)
	for company_id: StringName in trader.shorted_ids():
		positions[company_id] = trader.short_of(company_id)
	for row: StalkState in state.stalks:
		if not positions.has(row.id):
			continue
		var value: int = positions[row.id] * maxi(row.price, 0)
		if value > best_value:
			best_value = value
			best_id = row.id
			best_shares = positions[row.id]
	if best_id == &"":
		return NpcChatLine.Case.HOLDS_NONE
	slots["{company}"] = _stalk_name(state, best_id)
	slots["{shares}"] = str(best_shares)
	_subject = best_id
	return NpcChatLine.Case.HOLDS_SOME


## AGREES when the asker bought what the trader likes or sold what it
## dislikes; DISAGREES otherwise, a company it has no view on included;
## NO_TRADES when the asker has not traded this year.
func _my_trades(
	state: GameState,
	trader: NpcTraderState,
	stalk_id: StringName,
	shares: int,
	slots: Dictionary[String, String],
) -> NpcChatLine.Case:
	if stalk_id == &"" or shares == 0:
		return NpcChatLine.Case.NO_TRADES
	slots["{company}"] = _stalk_name(state, stalk_id)
	_subject = stalk_id
	var view: NpcChatLine.Case = stance(state, trader, stalk_id)
	var bought: bool = shares > 0
	if view == NpcChatLine.Case.LIKES and bought:
		return NpcChatLine.Case.AGREES
	if view == NpcChatLine.Case.DISLIKES and not bought:
		return NpcChatLine.Case.AGREES
	return NpcChatLine.Case.DISAGREES


# ------------------------------------------------------------- lines, slots

## The next line of the slot for `trader`. Only lines whose `conditions` all
## hold in `known` can be said; of those, its own lines if any, else its
## strategy's; and of those, the ones with the most conditions (D368). Each is
## said once before any of the same set is said again.
##
## **A line with a slot missing from `slots` is left out**, as is an empty one,
## so a `{slot}` never reaches the screen as written (D439). That covers last
## year's figures before year 1 (D298), a company when there is none, and a
## misspelled slot alike.
##
## A bag is kept per set of lines that could be said, so a line with
## conditions, or one left out before year 1, never empties the bag of the
## lines said the rest of the time.
func _draw(
	trader: NpcTraderState,
	topic: NpcChatLine.Topic,
	value: NpcChatLine.Case,
	slots: Dictionary[String, String],
	known: Dictionary[String, String],
) -> NpcChatLine:
	var own: Array[NpcChatLine] = []
	var general: Array[NpcChatLine] = []
	for line: NpcChatLine in _content.lines:
		if line.topic != topic or line.case != value:
			continue
		if line.text.strip_edges().is_empty() or not _can_fill(line.text, slots):
			continue
		if not line.conditions_hold(known):
			continue
		if line.npc_id == trader.id:
			own.append(line)
		elif line.npc_id == &"" and line.strategy == trader.strategy:
			general.append(line)
	var chosen: Array[NpcChatLine] = _most_specific(general)
	if not own.is_empty():
		chosen = _most_specific(own)
	if chosen.is_empty():
		return null
	var ids: PackedStringArray = []
	for line: NpcChatLine in chosen:
		# Not `line.id`: one left empty, or used twice, would share a bag with
		# another slot's lines.
		ids.append(str(line.get_instance_id()))
	var key: String = "%s|%s" % [trader.id, ",".join(ids)]
	var bag: Array = _bags.get(key, [])
	if bag.is_empty():
		bag.assign(chosen)
		_shuffle(bag)
		_bags[key] = bag
	return bag.pop_back()


## The lines of `lines` with the most conditions, in the order given.
static func _most_specific(lines: Array[NpcChatLine]) -> Array[NpcChatLine]:
	var best: int = -1
	var found: Array[NpcChatLine] = []
	for line: NpcChatLine in lines:
		var count: int = line.conditions.size()
		if count > best:
			best = count
			found.clear()
		if count == best:
			found.append(line)
	return found


## Fisher-Yates with the chat's own generator, not `Array.shuffle()`, which
## would use the global one (D23).
func _shuffle(items: Array) -> void:
	for index: int in range(items.size() - 1, 0, -1):
		var other: int = _rng.randi_range(0, index)
		var held: Variant = items[index]
		items[index] = items[other]
		items[other] = held


func _company_slots(state: GameState, stalk_id: StringName, slots: Dictionary[String, String]) -> void:
	slots["{company}"] = _stalk_name(state, stalk_id)
	_subject = stalk_id
	slots["{industry}"] = ""
	slots["{price}"] = ""
	var row: StalkState = state.stalk_by_id(stalk_id)
	if row != null:
		slots["{price}"] = str(_format_money.call(row.price))
	var company: CompanyState = state.market.company_by_id(stalk_id)
	if company == null:
		return
	for industry: IndustryState in state.market.industries:
		if industry.id == company.profile.industry:
			slots["{industry}"] = industry.definition.display_name


## MARKET's year slots (`NpcChatLine.YEAR_SLOTS`), from the latest year
## played. Left unset before year 1, when no line using them is drawn (`reply`
## falls back to STRATEGY if that leaves none).
## Gainer and loser are among the companies alive at the start of the year (a
## company that went bankrupt in it is a -100% move); ties go to the company
## higher on the board. In a year where everything fell, the gainer is the one
## that fell least.
func _year_slots(state: GameState, slots: Dictionary[String, String]) -> void:
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	if latest == null:
		return
	slots["{mood}"] = "bull"
	if latest.mood == MarketMood.Value.BEAR:
		slots["{mood}"] = "bear"
	slots["{move}"] = str(_format_percent.call(latest.index_move_percent))
	var gainer: StringName = &""
	var loser: StringName = &""
	var best: float = 0.0
	var worst: float = 0.0
	for row: StalkState in state.stalks:
		if not latest.ledgers.has(row.id):
			continue
		var move: float = NewsSelector.company_move_percent(latest, row.id)
		if gainer == &"" or move > best:
			gainer = row.id
			best = move
		if loser == &"" or move < worst:
			loser = row.id
			worst = move
	slots["{gainer}"] = _stalk_name(state, gainer)
	slots["{gainer_move}"] = str(_format_percent.call(best))
	slots["{loser}"] = _stalk_name(state, loser)
	slots["{loser_move}"] = str(_format_percent.call(worst))


## True when every slot in `text` has a value in `slots`, and no brace is left
## over.
static func _can_fill(text: String, slots: Dictionary[String, String]) -> bool:
	if NpcChatLine.has_stray_brace(text):
		return false
	for slot: String in NpcChatLine.slots_in(text):
		if not slots.has(slot):
			return false
	return true


static func _fill(text: String, slots: Dictionary[String, String]) -> String:
	var filled: String = text
	for slot: String in slots:
		filled = filled.replace(slot, slots[slot])
	return filled


# ----------------------------------------------------------------- helpers

func _is_a_name(word: String, words: PackedStringArray) -> bool:
	return not word.is_empty() and not _keyword_topics.has(word) and words.has(word)


static func _contains_run(words: PackedStringArray, run: PackedStringArray) -> bool:
	for start: int in range(words.size() - run.size() + 1):
		var matched: bool = true
		for offset: int in run.size():
			if words[start + offset] != run[offset]:
				matched = false
				break
		if matched:
			return true
	return false


static func _latest_desk(state: GameState) -> NpcDeskYear:
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	if latest == null:
		return null
	return latest.desk


static func _stalk_name(state: GameState, stalk_id: StringName) -> String:
	var row: StalkState = state.stalk_by_id(stalk_id)
	if row == null:
		return ""
	return row.definition.display_name


## A percent move as a signed whole number, for a responder nobody handed the
## game's formatter: the same text `Palette.format_percent_change` writes.
static func _bare_percent(value: float) -> String:
	var whole: int = roundi(value)
	if whole > 0:
		return "+%d%%" % whole
	return "%d%%" % whole


static func _player_name(state: GameState, player_id: StringName) -> String:
	var player: PlayerState = state.player_by_id(player_id)
	if player == null:
		return ""
	return player.display_name
