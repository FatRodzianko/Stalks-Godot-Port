class_name NewsBookTextWriter
extends RefCounted
## Changes a news or chat book's `.tres` file **as text**, exactly as the Godot editor
## would have written it, touching nothing else in the file (decisions.md D356).
##
## **Why text and not `ResourceSaver`.** A save from a headless script (not the
## editor) rewrites the whole file: it drops every `uid` and renames every
## `ext_resource` id, so every `script = ExtResource(...)` line changes. A
## remote change saved that way would conflict with any local edit to the same
## book. Probed on 2026-12-06; see docs/news-flow-chart.md §1.1.
##
## **How it stays what the editor writes.** Values are encoded with
## `var_to_str`, the encoder `.tres` files use. Fields are written in the
## script's own order and left out when they hold their default, as the editor
## does. A new item's block goes where the editor would put it: after the last
## item of its list (its movement conditions just before it), and the
## `[resource]` list line gains one `SubResource`. The editor then re-saves such
## a file byte for byte (checked by hand: docs/testing.md, "Remote news
## editor").
##
## Pure text in, text out: no file access, so it is tested on strings.


const TEXT: StringName = &"text"
const ERROR: StringName = &"error"

## The `NewsBook` lists, in the order the editor writes their lines in
## `[resource]`: the order the script declares them.
const LIST_ORDER: Array[StringName] = [
	&"market_news", &"industry_reports", &"company_news", &"whispers", &"chatter",
]

## The order the editor writes the lists' item **blocks** in: by name, not by
## declaration (seen in every shipped book: company news blocks come before
## market news ones in market.tres, while its `[resource]` lists market news
## first). Checked by re-saving from the editor, 2026-12-06.
const BLOCK_ORDER: Array[StringName] = [
	&"chatter", &"company_news", &"industry_reports", &"market_news", &"whispers",
]

const MOVE_CONDITION_SCRIPT: String = "res://src/data/move_condition.gd"

## The list a chat book keeps its replies in (D441).
const CHAT_LIST: StringName = &"lines"

## The section headers a news or chat book may hold (D358). Anything else, above all a
## `GDScript` sub-resource, whose code Godot would run on loading the book, is
## refused by `unsafe_reason`. A book the editor has never saved has no uids.
const SAFE_HEADERS: Array[String] = [
	r'^\[gd_resource type="Resource" script_class="(NewsBook|NpcChatBook)" format=3( uid="uid://[a-z0-9]+")?\]$',
	r'^\[ext_resource type="Script"( uid="uid://[a-z0-9]+")? path="res://src/data/[a-z_]+\.gd" id="[A-Za-z0-9_]+"\]$',
	r'^\[sub_resource type="Resource" id="[A-Za-z0-9_-]+"\]$',
	r'^\[resource\]$',
]

## What a news id may be made of before it goes into a block's id, which
## `var_to_str` does not escape.
const ID_PATTERN: String = "^[a-z0-9_-]+$"


## `text` with `line` added as a new item of its kind. `line` has its id. The
## result's `TEXT` is the new file, or its `ERROR` says why not.
static func append_line(text: String, line: Resource) -> Dictionary:
	var list_name: StringName = _list_of(line)
	if list_name.is_empty():
		return _failed("That is not a news item or a chat reply.")
	var news_id: String = String(line.get("id"))
	if RegEx.create_from_string(ID_PATTERN).search(news_id) == null:
		return _failed("The new line's id is not safe to write.")
	if not find_item(text, StringName(news_id)).is_empty():
		return _failed("The book already has a line %s." % news_id)
	var all: Array[Dictionary] = sections(text)
	var resource: Dictionary = _resource_section(text, all)
	if resource.is_empty():
		return _failed("The book has no [resource] section.")

	# Every edit is an insertion or replacement at an offset into `text`.
	# They are applied from the end of the file backwards, so no offset moves.
	var edits: Array[Dictionary] = []
	var ext_ids: Dictionary[String, String] = _ext_ids(text, all)
	var line_script: String = (line.get_script() as Script).resource_path
	var conditions: Array = _conditions_of(line)
	var needed: Array[String] = [line_script]
	if not conditions.is_empty():
		needed.append(MOVE_CONDITION_SCRIPT)
	var new_ext: PackedStringArray = []
	for path: String in needed:
		if ext_ids.has(path):
			continue
		var ext_id: String = "%d_inbox" % (ext_ids.size() + 1)
		var uid: String = ResourceUID.id_to_text(ResourceLoader.get_resource_uid(path))
		new_ext.append('[ext_resource type="Script" uid="%s" path="%s" id="%s"]' % [uid, path, ext_id])
		ext_ids[path] = ext_id
	if not new_ext.is_empty():
		edits.append({&"at": _after_last_ext(text, all), &"cut": 0, &"put": "\n".join(new_ext) + "\n"})

	var blocks: String = ""
	var condition_ids: Array[String] = []
	for index: int in conditions.size():
		var condition_id: String = "Resource_%s_c%d" % [news_id, index + 1]
		condition_ids.append(condition_id)
		blocks += _block(condition_id, conditions[index], ext_ids, [] as Array[String])
	var item_id: String = "Resource_%s" % news_id
	blocks += _block(item_id, line, ext_ids, condition_ids)
	edits.append({&"at": _block_position(text, all, resource, list_name), &"cut": 0, &"put": blocks})

	var props: Array[Dictionary] = properties(text, resource)
	var existing: Dictionary = _prop_named(props, list_name)
	if existing.is_empty():
		var value: String = 'Array[ExtResource("%s")]([SubResource("%s")])' % [ext_ids[line_script], item_id]
		edits.append({&"at": _list_line_position(props, list_name), &"cut": 0, &"put": "%s = %s\n" % [list_name, value]})
	else:
		var close: int = existing[&"value_end"] - 2
		if text.substr(close, 2) != "])":
			return _failed("The %s list in the book is not in the form expected." % list_name)
		edits.append({&"at": close, &"cut": 0, &"put": ', SubResource("%s")' % item_id})
	return {TEXT: _apply(text, edits), ERROR: ""}


## `text` with fields of the item `id` set to `values` (field -> value).
## `template` is any item of the same kind, read for the order and defaults of
## its fields. A field set to its default is removed, as the editor would.
static func set_fields(text: String, id: StringName, values: Dictionary, template: Resource) -> Dictionary:
	var section: Dictionary = find_item(text, id)
	if section.is_empty():
		return _failed("There is no line %s in the book." % id)
	var order: Array[StringName] = _field_order(template)
	var script: Script = template.get_script() as Script
	var props: Array[Dictionary] = properties(text, section)
	var edits: Array[Dictionary] = []
	for field: StringName in values:
		if not order.has(field):
			return _failed("The line has no field %s." % field)
		var value: Variant = values[field]
		var is_default: bool = value == script.get_property_default_value(field)
		var existing: Dictionary = _prop_named(props, field)
		if not existing.is_empty():
			if is_default:
				edits.append({&"at": existing[&"start"], &"cut": existing[&"value_end"] + 1 - existing[&"start"], &"put": ""})
			else:
				var from: int = existing[&"value_start"]
				edits.append({&"at": from, &"cut": existing[&"value_end"] - from, &"put": var_to_str(value)})
		elif not is_default:
			var at: int = _new_field_position(text, section, props, field, order)
			edits.append({&"at": at, &"cut": 0, &"put": "%s = %s\n" % [field, var_to_str(value)]})
	return {TEXT: _apply(text, edits), ERROR: ""}


## The section of the item whose `id` is `id`, or empty.
static func find_item(text: String, id: StringName) -> Dictionary:
	var wanted: String = var_to_str(id)
	for section: Dictionary in sections(text):
		if not String(section[&"header"]).begins_with("[sub_resource"):
			continue
		var found: Dictionary = _prop_named(properties(text, section), &"id")
		if not found.is_empty() and text.substr(found[&"value_start"], found[&"value_end"] - found[&"value_start"]) == wanted:
			return section
	return {}


## Why `text` is not safe to write as a news book, or "" when it is: every
## section must be one `SAFE_HEADERS` allows. Run on the whole result before
## it is written, so a mistake anywhere upstream cannot put a script in a book.
static func unsafe_reason(text: String) -> String:
	var allowed: Array[RegEx] = []
	for pattern: String in SAFE_HEADERS:
		allowed.append(RegEx.create_from_string(pattern))
	for section: Dictionary in sections(text):
		var header: String = section[&"header"]
		var safe: bool = false
		for regex: RegEx in allowed:
			if regex.search(header) != null:
				safe = true
		if not safe:
			return "Refused: the book would hold a section that is not news or chat (%s)." % header.left(60).c_escape()
	return ""


## Every section of a `.tres`: `header` (its first line), `start` and `end`
## (offsets; `end` is the next section's start). A `[` that opens a line inside
## a quoted string, such as news text with a line break, starts no section.
static func sections(text: String) -> Array[Dictionary]:
	var starts: Array[int] = []
	var in_string: bool = false
	var escaped: bool = false
	var at_line_start: bool = true
	for index: int in text.length():
		var character: String = text[index]
		if in_string:
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == "\"":
				in_string = false
			continue
		if character == "\"":
			in_string = true
		elif character == "[" and at_line_start:
			starts.append(index)
		at_line_start = character == "\n"
	var found: Array[Dictionary] = []
	for index: int in starts.size():
		var start: int = starts[index]
		var end: int = text.length()
		if index + 1 < starts.size():
			end = starts[index + 1]
		var header_end: int = text.find("\n", start)
		if header_end < 0 or header_end > end:
			header_end = end
		found.append({&"header": text.substr(start, header_end - start), &"start": start, &"end": end})
	return found


## The `key = value` lines of a section: `key`, and the offsets `start` (of
## the key), `value_start` and `value_end` (the newline after the value). A
## value may span lines inside a quoted string.
static func properties(text: String, section: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var end: int = section[&"end"]
	var at: int = text.find("\n", section[&"start"]) + 1
	while at > 0 and at < end:
		if text[at] == "\n":
			at += 1
			continue
		var equals: int = text.find(" = ", at)
		if equals < 0 or equals >= end:
			break
		var value_start: int = equals + 3
		var value_end: int = _value_end(text, value_start, end)
		found.append({
			&"key": StringName(text.substr(at, equals - at)),
			&"start": at,
			&"value_start": value_start,
			&"value_end": value_end,
		})
		at = value_end + 1
	return found


# --------------------------------------------------------------- rendering

## One `[sub_resource]` block, ending in its blank line.
static func _block(block_id: String, item: Resource, ext_ids: Dictionary[String, String], condition_ids: Array[String]) -> String:
	var script: Script = item.get_script() as Script
	var lines: PackedStringArray = [
		'[sub_resource type="Resource" id="%s"]' % block_id,
		'script = ExtResource("%s")' % ext_ids[script.resource_path],
	]
	for field: StringName in _field_order(item):
		var value: Variant = item.get(field)
		if value == script.get_property_default_value(field):
			continue
		if field == &"move_conditions":
			var refs: PackedStringArray = []
			for condition_id: String in condition_ids:
				refs.append('SubResource("%s")' % condition_id)
			lines.append('move_conditions = Array[ExtResource("%s")]([%s])' % [ext_ids[MOVE_CONDITION_SCRIPT], ", ".join(refs)])
			continue
		lines.append("%s = %s" % [field, var_to_str(value)])
	return "\n".join(lines) + "\n\n"


## The stored fields of `item`, in the script's order.
static func _field_order(item: Resource) -> Array[StringName]:
	var order: Array[StringName] = []
	for property: Dictionary in NewsItemSummary.stored_properties(item):
		order.append(StringName(property["name"]))
	return order


## The book's list `line` belongs in, or empty when it is no book's item.
static func _list_of(line: Resource) -> StringName:
	if line is NpcChatLine:
		return CHAT_LIST
	var kind: int = NewsKind.of(line)
	if kind < 0:
		return &""
	return NewsKind.list_name(kind)


static func _conditions_of(line: Resource) -> Array:
	var stored: Variant = line.get(&"move_conditions")
	if stored is Array:
		return stored
	return []


# --------------------------------------------------------------- positions

## Where a new item of the list `own_list` goes: after the last item of its list; with
## none, before the first block of a later list's first item; with none of
## those either, before `[resource]`.
static func _block_position(text: String, all: Array[Dictionary], resource: Dictionary, own_list: StringName) -> int:
	var props: Array[Dictionary] = properties(text, resource)
	var starts: Dictionary[String, Dictionary] = {}
	for section: Dictionary in all:
		var header: String = section[&"header"]
		if header.begins_with("[sub_resource"):
			starts[_attribute(header, "id")] = section
	var own: Array[String] = _refs(_value_of(text, _prop_named(props, own_list)))
	if not own.is_empty() and starts.has(own[-1]):
		return starts[own[-1]][&"end"]
	var after: bool = false
	for list_name: StringName in BLOCK_ORDER:
		if list_name == own_list:
			after = true
			continue
		if not after:
			continue
		var ids: Array[String] = _refs(_value_of(text, _prop_named(props, list_name)))
		if ids.is_empty() or not starts.has(ids[0]):
			continue
		var first: Dictionary = starts[ids[0]]
		var earliest: int = first[&"start"]
		for nested: String in _refs(text.substr(first[&"start"], first[&"end"] - first[&"start"])):
			if starts.has(nested):
				earliest = mini(earliest, starts[nested][&"start"])
		return earliest
	return resource[&"start"]


## Where a new list line goes in `[resource]`: after `script` and the lists
## written before it.
static func _list_line_position(props: Array[Dictionary], own_list: StringName) -> int:
	var position: int = -1
	var own_index: int = LIST_ORDER.find(own_list)
	for prop: Dictionary in props:
		var key: StringName = prop[&"key"]
		if key == &"script" or (LIST_ORDER.has(key) and LIST_ORDER.find(key) < own_index):
			position = prop[&"value_end"] + 1
	return position


## Where a field the block does not have yet goes: before the first field the
## script declares after it, or any `metadata/` line, or at the block's end.
static func _new_field_position(
	text: String, section: Dictionary, props: Array[Dictionary], field: StringName, order: Array[StringName],
) -> int:
	var own_index: int = order.find(field)
	for prop: Dictionary in props:
		var key: StringName = prop[&"key"]
		if String(key).begins_with("metadata/") or order.find(key) > own_index:
			return prop[&"start"]
	if props.is_empty():
		return text.find("\n", section[&"start"]) + 1
	return props[-1][&"value_end"] + 1


static func _after_last_ext(text: String, all: Array[Dictionary]) -> int:
	var position: int = -1
	for section: Dictionary in all:
		if String(section[&"header"]).begins_with("[ext_resource"):
			position = text.find("\n", section[&"start"]) + 1
	if position < 0:
		position = text.find("\n") + 2
	return position


# --------------------------------------------------------------- reading

static func _resource_section(_text: String, all: Array[Dictionary]) -> Dictionary:
	for section: Dictionary in all:
		if section[&"header"] == "[resource]":
			return section
	return {}


## Script path -> ext_resource id.
static func _ext_ids(_text: String, all: Array[Dictionary]) -> Dictionary[String, String]:
	var ids: Dictionary[String, String] = {}
	for section: Dictionary in all:
		var header: String = section[&"header"]
		if header.begins_with("[ext_resource"):
			ids[_attribute(header, "path")] = _attribute(header, "id")
	return ids


static func _attribute(header: String, name: String) -> String:
	var pattern: RegEx = RegEx.create_from_string(' %s="([^"]*)"' % name)
	var found: RegExMatch = pattern.search(header)
	if found == null:
		return ""
	return found.get_string(1)


## The `SubResource("...")` ids named in `value`, in order.
static func _refs(value: String) -> Array[String]:
	var ids: Array[String] = []
	var pattern: RegEx = RegEx.create_from_string('SubResource\\("([^"]+)"\\)')
	for found: RegExMatch in pattern.search_all(value):
		ids.append(found.get_string(1))
	return ids


static func _prop_named(props: Array[Dictionary], key: StringName) -> Dictionary:
	for prop: Dictionary in props:
		if prop[&"key"] == key:
			return prop
	return {}


static func _value_of(text: String, prop: Dictionary) -> String:
	if prop.is_empty():
		return ""
	return text.substr(prop[&"value_start"], prop[&"value_end"] - prop[&"value_start"])


## The offset of the newline ending a value that starts at `from`.
static func _value_end(text: String, from: int, limit: int) -> int:
	var in_string: bool = false
	var escaped: bool = false
	for index: int in range(from, limit):
		var character: String = text[index]
		if in_string:
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == "\"":
				in_string = false
		elif character == "\"":
			in_string = true
		elif character == "\n":
			return index
	return limit


static func _apply(text: String, edits: Array[Dictionary]) -> String:
	edits.sort_custom(_later_first)
	var result: String = text
	for edit: Dictionary in edits:
		var at: int = edit[&"at"]
		result = result.substr(0, at) + String(edit[&"put"]) + result.substr(at + int(edit[&"cut"]))
	return result


static func _later_first(a: Dictionary, b: Dictionary) -> bool:
	return int(a[&"at"]) > int(b[&"at"])


static func _failed(message: String) -> Dictionary:
	return {TEXT: "", ERROR: message}
