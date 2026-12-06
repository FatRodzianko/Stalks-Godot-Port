class_name NewsSnapshot
extends RefCounted
## Every news line's stored fields as text, keyed by id, so two loads of the
## content can be compared field by field (decisions.md D356). The remote news
## editor takes one before it writes and one after, in a fresh Godot process,
## and accepts the change only if the one line it meant to touch is the only
## one that differs.


## id -> the line's fields as text.
static func of(news: NewsContent) -> Dictionary[String, String]:
	var found: Dictionary[String, String] = {}
	for line: Resource in news.all_lines():
		found[String(line.get("id"))] = line_text(line)
	return found


## One line's fields, in its script's order, as `name=value` lines. Movement
## conditions are written out field by field, not as objects.
static func line_text(line: Resource) -> String:
	var parts: PackedStringArray = []
	for property: Dictionary in NewsItemSummary.stored_properties(line):
		var field: StringName = property["name"]
		var value: Variant = line.get(field)
		if field == &"move_conditions":
			var conditions: PackedStringArray = []
			for condition: Variant in value:
				conditions.append(line_text(condition as Resource).replace("\n", ";"))
			parts.append("%s=[%s]" % [field, " | ".join(conditions)])
		else:
			parts.append("%s=%s" % [field, var_to_str(value)])
	return "\n".join(parts)
