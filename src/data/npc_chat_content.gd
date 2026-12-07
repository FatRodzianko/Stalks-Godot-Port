class_name NpcChatContent
extends RefCounted
## Every desk-trader chat reply (`NpcChatLine`), loaded from the books in
## src/data/chat/, and the check that they are fit to use
## (docs/npc-chat-feasibility.md §5, decisions.md D240).
##
## **Loaded with the rest of StalkleHeads' content** (phase C2, decisions.md
## D259): `ContentLibrary.load_fundamentals` reads the books into
## `ContentLibrary.chat` with `from_books`, and its `validate()` adds this
## check's problems to its own. The base game never loads it. `load_dir` is the
## same thing on its own, for the tests.
##
## The check follows D31: it collects every problem rather than stopping at
## the first, so one run lists everything an author has to fix.


const CHAT_DIR: String = "res://src/data/chat"

## Every line from every book, sorted by id. Empty until `load_dir` runs.
var lines: Array[NpcChatLine] = []

## Every book's keyword lists (`NpcChatKeywords`), in file order.
var keywords: Array[NpcChatKeywords] = []

## Files that could not be loaded, or that held something other than an
## `NpcChatBook`. Reported by `validate`.
var load_errors: Array[String] = []


## Reads every book in `dir_path`, in file-name order, through the same loader
## as the rest of the content, so an exported build (which renames `.tres`
## files) loads it too.
static func load_dir(dir_path: String = CHAT_DIR) -> NpcChatContent:
	var problems: Array[String] = []
	var books: Array[NpcChatBook] = []
	for resource: Resource in ContentLibrary.load_all(dir_path, problems):
		var book: NpcChatBook = resource as NpcChatBook
		if book == null:
			problems.append("chat: %s is not an NpcChatBook" % resource.resource_path)
			continue
		books.append(book)
	var content: NpcChatContent = from_books(books)
	for problem: String in problems:
		content.load_errors.append(problem)
	return content


## Every line and keyword list in `books`, the lines sorted by id.
static func from_books(books: Array[NpcChatBook]) -> NpcChatContent:
	var content := NpcChatContent.new()
	for book: NpcChatBook in books:
		content.lines.append_array(book.lines)
		content.keywords.append_array(book.keywords)
	content.lines.sort_custom(_by_id)
	return content


## Every problem with the lines, or an empty list. `trader_ids` are the desk's
## traders, which a line's `npc_id` must name.
##
## Checked: every id present and unique; every `case` one its topic uses for
## that strategy (`NpcChatLine.cases_for`); every `npc_id` a real trader; no
## empty text; no slot its topic does not fill (it would reach the screen as
## written); and **every topic, strategy and case has at least one general
## line**, because a trader with nothing to say for a question it was asked is
## a gap the player would see. A line must also be **plain printable ASCII**:
## a reply goes into the message book, which turns anything else into `?`
## (`MessageRules.clean`, D193), so a curly quote would show as a question mark.
##
## And **every strategy has a MARKET / bull line that uses no year slot**
## (`NpcChatLine.YEAR_SLOTS`): before year 1 is played the market is answered
## as bull, and a line that names last year's figures is skipped, because
## there are none yet (D298). Without one, the question would go unanswered.
##
## And **every condition** is one `NpcChatLine.condition_problem` accepts,
## with no fact tested twice in one line. **Only a line without conditions
## counts towards a slot being covered**: one with conditions is said only some
## of the time, so it is never all a slot has (D368).
##
## And the keywords (`_validate_keywords`).
func validate(trader_ids: Array[StringName]) -> Array[String]:
	var problems: Array[String] = load_errors.duplicate()
	var seen: Dictionary[StringName, bool] = {}
	var covered: Dictionary[String, bool] = {}
	for line: NpcChatLine in lines:
		var label: String = "chat %s" % line.id
		if line.id == &"":
			problems.append("chat: a line has no id (text: %s)" % line.text)
		elif seen.has(line.id):
			problems.append("%s: id used twice" % label)
		seen[line.id] = true

		if line.npc_id != &"" and not trader_ids.has(line.npc_id):
			problems.append("%s: npc_id %s is not a trader" % [label, line.npc_id])
		if not NpcChatLine.cases_for(line.topic, line.strategy).has(line.case):
			problems.append("%s: case %s is not one %s uses for %s" % [
				label,
				NpcChatLine.case_label(line.case),
				NpcChatLine.topic_label(line.topic),
				NpcStrategy.name_of(line.strategy),
			])
		if line.text.strip_edges().is_empty():
			problems.append("%s: text is empty" % label)
		var outside: String = _first_outside_ascii(line.text)
		if not outside.is_empty():
			problems.append("%s: %s is not plain ASCII and would show as ?" % [label, outside])
		for slot: String in _slots_in(line.text):
			if not NpcChatLine.slots_for(line.topic).has(slot):
				problems.append("%s: %s is not a slot of %s" % [
					label, slot, NpcChatLine.topic_label(line.topic),
				])
		var tested: Dictionary[String, bool] = {}
		for condition: String in line.conditions:
			var problem: String = NpcChatLine.condition_problem(condition, line.topic)
			if not problem.is_empty():
				problems.append("%s: condition %s" % [label, problem])
				continue
			var fact: String = condition.split("=")[0]
			if tested.has(fact):
				problems.append("%s: condition %s is tested twice" % [label, fact])
			tested[fact] = true
		if line.npc_id == &"" and line.conditions.is_empty():
			covered[_slot_key(line.topic, line.strategy, line.case)] = true
			if not NpcChatLine.uses_year_slots(line.text):
				covered[_slot_key(line.topic, line.strategy, line.case) + "/before"] = true

	for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
		for strategy: NpcStrategy.Value in NpcStrategy.ALL:
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				if not covered.has(_slot_key(topic, strategy, value)):
					problems.append("chat: no line for %s" % NpcChatLine.placeholder_for(
						topic, strategy, value,
					).trim_suffix(": placeholder"))
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		var bull_key: String = _slot_key(NpcChatLine.Topic.MARKET, strategy, NpcChatLine.Case.BULL)
		if covered.has(bull_key) and not covered.has(bull_key + "/before"):
			problems.append("chat: no line for %s without a year slot, to say before year 1" % NpcChatLine.placeholder_for(
				NpcChatLine.Topic.MARKET, strategy, NpcChatLine.Case.BULL,
			).trim_suffix(": placeholder"))
	problems.append_array(_validate_keywords())
	return problems


## Every keyword lower-case letters and digits; no word in two topics; no
## keywords for COMPANY (a company is named by its own name) or NOT_UNDERSTOOD
## (what nothing matched gets); and every topic in `NpcChatKeywords.ORDER` but
## OFF_TOPIC with at least one word, since a topic without one can never be
## asked. OFF_TOPIC may be empty until its words are written.
func _validate_keywords() -> Array[String]:
	var problems: Array[String] = []
	var topic_of: Dictionary[String, NpcChatLine.Topic] = {}
	var counted: Dictionary[NpcChatLine.Topic, int] = {}
	var word_pattern := RegEx.create_from_string("^[a-z0-9]+$")
	for entry: NpcChatKeywords in keywords:
		var topic_name: String = NpcChatLine.topic_label(entry.topic)
		if not NpcChatKeywords.ORDER.has(entry.topic):
			problems.append("chat keywords: %s cannot have keywords" % topic_name)
			continue
		for word: String in entry.words:
			if word_pattern.search(word) == null:
				problems.append("chat keywords: \"%s\" (%s) is not one lower-case word" % [word, topic_name])
			elif topic_of.has(word) and topic_of[word] != entry.topic:
				problems.append("chat keywords: \"%s\" is in %s and %s" % [
					word, NpcChatLine.topic_label(topic_of[word]), topic_name,
				])
			topic_of[word] = entry.topic
			counted[entry.topic] = counted.get(entry.topic, 0) + 1
	for topic: NpcChatLine.Topic in NpcChatKeywords.ORDER:
		if topic != NpcChatLine.Topic.OFF_TOPIC and counted.get(topic, 0) == 0:
			problems.append("chat keywords: %s has none, so it can never be asked" % NpcChatLine.topic_label(topic))
	return problems


## The general lines for one slot, in id order.
func lines_for(
	topic: NpcChatLine.Topic,
	strategy: NpcStrategy.Value,
	value: NpcChatLine.Case,
) -> Array[NpcChatLine]:
	var found: Array[NpcChatLine] = []
	for line: NpcChatLine in lines:
		if line.npc_id != &"":
			continue
		if line.topic == topic and line.strategy == strategy and line.case == value:
			found.append(line)
	return found


static func _slot_key(topic: int, strategy: int, value: int) -> String:
	return "%d/%d/%d" % [topic, strategy, value]


## Every `{word}` in `text`, braces included.
static func _slots_in(text: String) -> Array[String]:
	var found: Array[String] = []
	var pattern := RegEx.create_from_string("\\{[^{}]*\\}")
	for result: RegExMatch in pattern.search_all(text):
		found.append(result.get_string())
	return found


## The first character of `text` outside printable ASCII (0x20 to 0x7E), or
## an empty string.
static func _first_outside_ascii(text: String) -> String:
	for character: String in text:
		var code: int = character.unicode_at(0)
		if code < 0x20 or code > 0x7E:
			return "U+%04X" % code
	return ""


static func _by_id(a: NpcChatLine, b: NpcChatLine) -> bool:
	return String(a.id) < String(b.id)
