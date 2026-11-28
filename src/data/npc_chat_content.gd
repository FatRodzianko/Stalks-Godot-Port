class_name NpcChatContent
extends RefCounted
## Every desk-trader chat reply (`NpcChatLine`), loaded from the books in
## src/data/chat/, and the check that they are fit to use
## (docs/npc-chat-feasibility.md §5, decisions.md D240).
##
## **Kept apart from `ContentLibrary` on purpose.** Nothing in a match reads
## these lines yet, and `ContentLibrary` is what a match loads; adding them
## there would put unused files into every match's content. When the chat is
## built, this moves into `ContentLibrary.load_fundamentals` and its check
## into `validate()`, as the news did.
##
## The check follows D31: it collects every problem rather than stopping at
## the first, so one run lists everything an author has to fix.


const CHAT_DIR: String = "res://src/data/chat"

## Every line from every book, sorted by id. Empty until `load_dir` runs.
var lines: Array[NpcChatLine] = []

## Files that could not be loaded, or that held something other than an
## `NpcChatBook`. Reported by `validate`.
var load_errors: Array[String] = []


## Reads every `.tres` in `dir_path`, in file-name order.
static func load_dir(dir_path: String = CHAT_DIR) -> NpcChatContent:
	var content := NpcChatContent.new()
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		content.load_errors.append("chat: cannot open %s" % dir_path)
		return content
	var names: PackedStringArray = []
	for file_name: String in dir.get_files():
		if file_name.ends_with(".tres"):
			names.append(file_name)
	names.sort()
	for file_name: String in names:
		var path: String = "%s/%s" % [dir_path, file_name]
		var book: NpcChatBook = load(path) as NpcChatBook
		if book == null:
			content.load_errors.append("chat: %s is not an NpcChatBook" % path)
			continue
		content.lines.append_array(book.lines)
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
## a gap the player would see.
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
		for slot: String in _slots_in(line.text):
			if not NpcChatLine.slots_for(line.topic).has(slot):
				problems.append("%s: %s is not a slot of %s" % [
					label, slot, NpcChatLine.topic_label(line.topic),
				])
		if line.npc_id == &"":
			covered[_slot_key(line.topic, line.strategy, line.case)] = true

	for topic: NpcChatLine.Topic in NpcChatLine.Topic.values():
		for strategy: NpcStrategy.Value in NpcStrategy.ALL:
			for value: NpcChatLine.Case in NpcChatLine.cases_for(topic, strategy):
				if not covered.has(_slot_key(topic, strategy, value)):
					problems.append("chat: no line for %s" % NpcChatLine.placeholder_for(
						topic, strategy, value,
					).trim_suffix(": placeholder"))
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


static func _by_id(a: NpcChatLine, b: NpcChatLine) -> bool:
	return String(a.id) < String(b.id)
