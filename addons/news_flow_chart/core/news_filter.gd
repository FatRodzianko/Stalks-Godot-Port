class_name NewsFilter
extends RefCounted
## What the News Flow tab's Filter strip asks for, and whether a news item
## matches it (docs/news-flow-chart.md §7.1, Phase 5). The tool only: nothing
## the game reads.
##
## **Every part must match at once**: the kind, the subject, the mood and the
## move. A part left at its "all" value matches everything.
##
## - **Subject, an industry:** market news aimed at it, its industry headlines,
##   and industry whispers about it.
## - **Subject, a company:** market news aimed at it, its company news, and
##   company, squeeze and crash whispers about it.
## - **Mood and move** match only the kinds that have the field. Company news
##   has no mood, so asking for a mood leaves it out; whispers and chatter have
##   neither. Chatter has no subject, so asking for one leaves it out too.
## - **Include (any)** also lets in an item that leaves the field empty or at
##   ANY, so could be about the subject, mood or move without naming it:
##   `cnews_any_crash_1` for BoobTube, a mood of Any for Bear.
##
## Property access only (`get`), never a method on the item: in the editor the
## items are placeholders (decisions.md D224).


## Any kind: `kind` holds this, or a `NewsKind.Value`.
const ALL_KINDS: int = -1

var kind: int = ALL_KINDS
## A company or industry id, or empty for any subject.
var subject: StringName = &""
## True when `subject` is an industry id, false when it is a company id.
var subject_is_industry: bool = false
var mood: NewsBands.Mood = NewsBands.Mood.ANY
var move: NewsBands.Move = NewsBands.Move.ANY
var include_any: bool = false


## True when nothing is asked for, so every item matches.
func is_empty() -> bool:
	return kind == ALL_KINDS and subject.is_empty() and mood == NewsBands.Mood.ANY and move == NewsBands.Move.ANY


func matches(line: Resource) -> bool:
	var line_kind: int = NewsKind.of(line)
	if line_kind < 0:
		return false
	if kind != ALL_KINDS and line_kind != kind:
		return false
	if not subject.is_empty() and not _subject_matches(line, line_kind):
		return false
	if mood != NewsBands.Mood.ANY and not _band_matches(line, &"mood", mood, _has_mood(line_kind)):
		return false
	if move != NewsBands.Move.ANY and not _moves_match(line, _has_move(line_kind)):
		return false
	return true


## The ids in `ids` whose items in `graph` match, in the same order.
func matching_ids(graph: NewsGraph, ids: Array[StringName]) -> Array[StringName]:
	var found: Array[StringName] = []
	for id: StringName in ids:
		if matches(graph.line(id)):
			found.append(id)
	return found


## True when any item of `chain` matches: whether the chain list shows it.
func matches_any(graph: NewsGraph, chain: Array[StringName]) -> bool:
	for id: StringName in chain:
		if matches(graph.line(id)):
			return true
	return false


func _subject_matches(line: Resource, line_kind: int) -> bool:
	match line_kind:
		NewsKind.Value.MARKET:
			# Market news with no target is about nothing, not about anything.
			if subject_is_industry:
				return line.get("target_industry") == subject
			return line.get("target_company") == subject
		NewsKind.Value.INDUSTRY:
			return subject_is_industry and _names(line.get("industry_id"))
		NewsKind.Value.COMPANY:
			return not subject_is_industry and _names(line.get("company_id"))
		NewsKind.Value.WHISPER:
			var about_industry: bool = line.get("about") == NewsBands.Subject.INDUSTRY
			return about_industry == subject_is_industry and _names(line.get("subject"))
	return false


## True when a subject field names the subject, or is empty and (any) is let in.
func _names(value: Variant) -> bool:
	var id: StringName = StringName(str(value))
	if id == subject:
		return true
	return include_any and id.is_empty()


func _band_matches(line: Resource, field: StringName, wanted: int, has_field: bool) -> bool:
	if not has_field:
		return false
	var value: int = line.get(field)
	if value == wanted:
		return true
	return include_any and value == 0


## A set of moves (D242): it matches when the move asked for is ticked. None
## ticked, or all five, means any move, so it is let in only with (any).
func _moves_match(line: Resource, has_field: bool) -> bool:
	if not has_field:
		return false
	var bits: int = line.get("moves")
	var every: int = NewsBands.bit(NewsBands.Move.SURGE) * 2 - 1
	if bits == 0 or bits == every:
		return include_any
	return (bits & NewsBands.bit(move)) != 0


static func _has_mood(line_kind: int) -> bool:
	return line_kind == NewsKind.Value.MARKET or line_kind == NewsKind.Value.INDUSTRY


static func _has_move(line_kind: int) -> bool:
	return line_kind == NewsKind.Value.MARKET or line_kind == NewsKind.Value.INDUSTRY or line_kind == NewsKind.Value.COMPANY
