class_name ChatRequest
extends RefCounted
## One request from the remote news editor's Chat tab (decisions.md D441): a
## desk-trader reply to add or to change. As with `NewsRequest`, nothing in it
## is trusted: it names a kind of reply or an id, never a file, and may set
## only the words.
##
##     {"kind": "chat", "action": "add", "chat_slot": {"strategy": "INCOME",
##      "topic": "LAST_MOVE", "case": "BOUGHT"}, "fields": {"text": "..."}}
##     {"kind": "chat", "action": "edit", "id": "<chat line id>",
##      "fields": {"text": "..."}, "seen": {"text": "..."}}
##
## The strategy, topic and case must be names of the game's own enums, so none
## of them can carry anything into the book's text. A line's `conditions` and
## `npc_id` are kept as they are; a new line has neither.


const KIND: String = "chat"
const TEXT: StringName = &"text"


var action: String = ""
var strategy: NpcStrategy.Value = NpcStrategy.Value.VALUE
var topic: NpcChatLine.Topic = NpcChatLine.Topic.GREETING
var case: NpcChatLine.Case = NpcChatLine.Case.ANY
var id: StringName = &""
var text: String = ""
## An edit's words as the page last showed them.
var seen: String = ""
## Empty when the request is well formed; otherwise why not.
var error: String = ""


## True when `json` is a request of this kind rather than a news one.
static func is_chat(json: String) -> bool:
	var parsed: Variant = NewsRequest.quiet_parse(json)
	return parsed is Dictionary and str((parsed as Dictionary).get("kind", "")) == KIND


## Reads `json`. Check `error` before using the result.
static func parse(json: String) -> ChatRequest:
	var request: ChatRequest = ChatRequest.new()
	var parsed: Variant = NewsRequest.quiet_parse(json)
	if not parsed is Dictionary:
		request.error = "The request is not a JSON object."
		return request
	var data: Dictionary = parsed
	request.action = str(data.get("action", ""))
	request.error = request._read_text(data.get("fields", {}))
	if not request.error.is_empty():
		return request
	if request.action == NewsRequest.ADD:
		request.error = request._read_slot(data.get("chat_slot", null))
	elif request.action == NewsRequest.EDIT:
		request.error = request._read_edit(str(data.get("id", "")), data.get("seen", null))
	else:
		request.error = "The action must be add or edit."
	return request


## The book a strategy's replies are in.
static func book_path(of_strategy: NpcStrategy.Value) -> String:
	return "%s/%s.tres" % [NpcChatContent.CHAT_DIR, NpcStrategy.name_of(of_strategy).to_lower()]


## A new line for the request's kind of reply, with an id no line in `taken`
## has: `chat_income_last_move_bought_p1`. The `p` keeps it apart from ids given
## on the PC, as for news (`NewsIdMaker.next_id`).
func make_line(taken: Array[StringName]) -> NpcChatLine:
	var line: NpcChatLine = NpcChatLine.new()
	line.strategy = strategy
	line.topic = topic
	line.case = case
	line.text = text
	var stem: String = "chat_%s_%s" % [NpcStrategy.name_of(strategy), NpcChatLine.Topic.find_key(topic)]
	if case != NpcChatLine.Case.ANY:
		stem += "_%s" % NpcChatLine.Case.find_key(case)
	line.id = NewsIdMaker.next_id_after(stem.to_lower(), taken, NewsInbox.ID_MARKER)
	return line


## Why the edit must not be written over `line`, or "" when it may: its words
## must still be the ones the page showed (as `NewsRequest.stale_reason`).
func stale_reason(line: NpcChatLine) -> String:
	if line.text == seen:
		return ""
	return "%s was changed after this page loaded it (on the PC, perhaps). Tap ⟳ at the top to load it again, check the line, and edit it again." % line.id


## Reads and checks the words. Only what is wrong for any kind of reply is
## checked here; a slot this kind cannot fill, or a character the game cannot
## show, is the content check's to find, in `verify_request.gd`.
func _read_text(fields: Variant) -> String:
	if not fields is Dictionary:
		return "The request's fields are not an object."
	for key: Variant in fields:
		if str(key) != String(TEXT):
			return "Only a chat reply's words are written here."
	var given: Variant = (fields as Dictionary).get("text", null)
	if not given is String:
		return "The reply must be text."
	text = (given as String).strip_edges()
	if text.length() > NewsInbox.MAX_TEXT:
		return "The reply is longer than %d characters." % NewsInbox.MAX_TEXT
	if text.is_empty():
		return "The reply is empty."
	if ContentCoverage.is_placeholder(text):
		return "The reply still reads as a placeholder."
	var bare: String = text
	for slot: String in NpcChatLine.slots_in(text):
		bare = bare.replace(slot, "")
	if bare.length() > MessageRules.MAX_LENGTH:
		return "The reply is longer than %d characters, so the game would cut it off." % MessageRules.MAX_LENGTH
	return ""


func _read_slot(given: Variant) -> String:
	if not given is Dictionary:
		return "An add request needs a kind of reply."
	var slot: Dictionary = given
	var strategy_name: String = str(slot.get("strategy", ""))
	var topic_name: String = str(slot.get("topic", ""))
	var case_name: String = str(slot.get("case", ""))
	if not NpcStrategy.Value.has(strategy_name):
		return "There is no such trader type."
	if not NpcChatLine.Topic.has(topic_name) or not NpcChatLine.Case.has(case_name):
		return "There is no such kind of reply."
	strategy = NpcStrategy.Value[strategy_name]
	topic = NpcChatLine.Topic[topic_name]
	case = NpcChatLine.Case[case_name]
	if not NpcChatLine.cases_for(topic, strategy).has(case):
		return "%s traders have no reply of that kind." % strategy_name
	return ""


func _read_edit(given_id: String, given_seen: Variant) -> String:
	if not NewsRequest.is_name(given_id):
		return "An edit request needs a chat reply's id."
	id = StringName(given_id)
	if not given_seen is Dictionary or not (given_seen as Dictionary).get("text", null) is String:
		return "An edit request needs the words the page showed."
	seen = (given_seen as Dictionary)["text"]
	return ""
