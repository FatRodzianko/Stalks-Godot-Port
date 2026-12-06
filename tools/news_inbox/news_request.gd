class_name NewsRequest
extends RefCounted
## One request from the remote news editor's page (decisions.md D356), read
## from JSON and checked before anything is built from it. The page is public
## and anyone holding the owner's token could send anything, so nothing in a
## request is trusted: it names a slot or an id, never a file, and may set only
## the fields the owner writes.
##
## Two shapes:
##
##     {"action": "add", "slot": {"row": "<row key>", "subject": "<id>",
##      "subject_kind": "company" | "industry" | "none", "cell": 0-4,
##      "pair": "<market news id>"}, "fields": {...}}
##
## `pair` is for the paired company news rows only (D361).
##     {"action": "edit", "id": "<news id>", "fields": {...}, "seen": {...}}
##
## `fields` may hold only `OWNER_FIELDS` for the line's kind. An edit's `seen`
## holds the values the page showed when the owner opened the line: if the
## line has changed since (an edit made on the PC and pushed, say), the edit
## is refused rather than written over it (`stale_reason`, D360). Any news
## line may be edited (D360); before that only placeholders and inbox lines.
##
## **Every name is checked against `NAME_PATTERN`** (D358). A row key, subject
## or id ends up in the book's text, in places `var_to_str` does not escape (a
## block's id is built from the news id, which is built from the subject).
## A quote or newline there could write a section of its own into the book,
## such as a script Godot would run when it loads the content. `apply_request`
## then also requires the subject to be a real company or industry, and
## `NewsBookTextWriter.unsafe_reason` checks the whole result before it is
## written.


const ADD: String = "add"
const EDIT: String = "edit"

## The fields the owner writes, per kind. Everything else is fixed by the slot.
const OWNER_FIELDS: Dictionary[NewsKind.Value, Array] = {
	NewsKind.Value.MARKET: [&"headline", &"text", &"amount", &"plays_once"],
	NewsKind.Value.INDUSTRY: [&"text", &"plays_once"],
	NewsKind.Value.COMPANY: [&"text", &"plays_once"],
	NewsKind.Value.WHISPER: [&"text", &"plays_once"],
}

## The largest effect, either way, a market news amount may have. Generous:
## a check against typing an extra digit, not a game rule.
const MAX_AMOUNT: int = 999

## What a row key, a subject or a news id may be made of: the characters the
## content's own ids use (`easy-breezy-air` has dashes).
const NAME_PATTERN: String = "^[a-z0-9_-]{1,64}$"


var action: String = ""
var row: StringName = &""
var subject: StringName = &""
var subject_is_industry: bool = false
var cell: int = -1
## For a paired row: the market line the new line goes with.
var pair: StringName = &""
var id: StringName = &""
var fields: Dictionary = {}
## An edit's values as the page last saw them. Empty when not sent.
var seen: Dictionary = {}
## Empty when the request is well formed; otherwise why not.
var error: String = ""


## Reads `json`. Check `error` before using the result.
static func parse(json: String) -> NewsRequest:
	var request: NewsRequest = NewsRequest.new()
	var parsed: Variant = quiet_parse(json)
	if not parsed is Dictionary:
		request.error = "The request is not a JSON object."
		return request
	var data: Dictionary = parsed
	request.action = str(data.get("action", ""))
	var given: Variant = data.get("fields", {})
	if not given is Dictionary:
		request.error = "The request's fields are not an object."
		return request
	request.fields = given
	if request.action == ADD:
		var slot: Variant = data.get("slot", null)
		if not slot is Dictionary:
			request.error = "An add request needs a slot."
			return request
		var slot_data: Dictionary = slot
		request.row = StringName(str(slot_data.get("row", "")))
		request.subject = StringName(str(slot_data.get("subject", "")))
		var subject_kind: String = str(slot_data.get("subject_kind", ""))
		if not subject_kind in ["company", "industry", "none"]:
			request.error = "The slot's subject kind must be company, industry or none."
			return request
		request.subject_is_industry = subject_kind == "industry"
		var cell_value: Variant = slot_data.get("cell", -1)
		if not (cell_value is float or cell_value is int):
			request.error = "The slot's cell must be a number."
			return request
		request.cell = int(cell_value)
		request.pair = StringName(str(slot_data.get("pair", "")))
		if not is_name(request.row):
			request.error = "The slot's row is not a row key."
		elif not request.subject.is_empty() and not is_name(request.subject):
			request.error = "The slot's subject is not an id."
		elif not request.pair.is_empty() and not is_name(request.pair):
			request.error = "The slot's pair is not a news id."
	elif request.action == EDIT:
		request.id = StringName(str(data.get("id", "")))
		var seen_value: Variant = data.get("seen", {})
		if not seen_value is Dictionary:
			request.error = "The request's seen values are not an object."
			return request
		request.seen = seen_value
		if not is_name(request.id):
			request.error = "An edit request needs a news id."
	else:
		request.error = "The action must be add or edit."
	return request


## True when `name` is safe to put in a book's text as part of an id.
static func is_name(name: String) -> bool:
	return RegEx.create_from_string(NAME_PATTERN).search(name) != null


## `json` parsed, or null when it is not JSON. Unlike `JSON.parse_string`,
## prints no engine error: a bad request is an answer for the page, not a
## fault in the tool.
static func quiet_parse(json: String) -> Variant:
	var parser: JSON = JSON.new()
	if parser.parse(json) != OK:
		return null
	return parser.data


## Sets the owner's fields on `line`. Returns why not, or "" when done. A
## field outside `OWNER_FIELDS`, a wrong type or too long a text is refused.
func apply_to(line: Resource) -> String:
	var kind: int = NewsKind.of(line)
	if not OWNER_FIELDS.has(kind):
		return "This tool does not write %s." % NewsKind.display_name(kind).to_lower()
	var allowed: Array = OWNER_FIELDS[kind]
	for key: Variant in fields:
		var field: StringName = StringName(str(key))
		if not allowed.has(field):
			return "A %s's %s is not written here." % [NewsKind.display_name(kind).to_lower(), field]
		var value: Variant = fields[key]
		match field:
			&"headline", &"text":
				if not value is String:
					return "%s must be text." % String(field).capitalize()
				var words: String = (value as String).strip_edges()
				if words.length() > NewsInbox.MAX_TEXT:
					return "%s is longer than %d characters." % [String(field).capitalize(), NewsInbox.MAX_TEXT]
				line.set(field, words)
			&"amount":
				if not (value is float or value is int) or float(value) != floorf(float(value)):
					return "The amount must be a whole number."
				# Checked as a float first: int() of a huge float wraps round
				# to a negative number, which would slip past absi().
				if absf(float(value)) > MAX_AMOUNT or absi(int(value)) > MAX_AMOUNT:
					return "The amount must be between -%d and %d." % [MAX_AMOUNT, MAX_AMOUNT]
				line.set(field, int(value))
			&"plays_once":
				if not value is bool:
					return "Plays once must be true or false."
				line.set(field, value)
	return ""


## Why the edit must not be written, or "" when it may: each field it changes
## must still hold the value the page saw. Otherwise the line changed after
## the page loaded it, and writing would throw that change away. Call before
## `apply_to`.
func stale_reason(line: Resource) -> String:
	for key: Variant in fields:
		if not seen.has(key):
			continue
		if not same_value(line.get(StringName(str(key))), seen[key]):
			return "%s was changed after this page loaded it (on the PC, perhaps). Tap ⟳ at the top to load it again, check the line, and edit it again." % line.get("id")
	return ""


## True when `current`, a line's field, equals `shown`, the same value after a
## trip through JSON (where every number is a float).
static func same_value(current: Variant, shown: Variant) -> bool:
	if current is int:
		return (shown is float or shown is int) and float(shown) == float(current)
	if current is bool:
		return shown is bool and shown == current
	return str(current) == str(shown)
