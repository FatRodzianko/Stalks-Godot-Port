class_name YearHistory
extends RefCounted
## The year-by-year list: one `HistoryRow` per year of a match, oldest first.
##
## **Shared by two screens.** The result screen's YEAR BY YEAR tab and the pause
## menu's HISTORY page both show it, and both fill their list through here, so
## the two can never describe a year differently (D308). It reads
## `state.history`, which every machine already keeps (D118), so it is up to
## date whenever it is filled - including the years of a match played on past
## its end.
##
## Presentation only: it words a year from its `YearResult` and decides nothing.
## No state. Every function is static.


const HistoryRowScene: PackedScene = preload("res://src/ui/widgets/history_row.tscn")


## Empties `list` and puts one row in it per year of `state.history`, showing
## `player_id`'s net worth at the end of each.
static func fill(list: Container, state: GameState, player_id: StringName) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()

	if state == null:
		return
	for result: YearResult in state.history:
		var row: HistoryRow = HistoryRowScene.instantiate()
		list.add_child(row)
		row.display(
			result.year,
			result.mood,
			result.net_worths.get(player_id, 0),
			summary_of(state, result),
		)


## Puts a row of column headings into `slot`, to sit above the list. Added to
## the tree first, because the row's labels exist only once it is ready.
static func add_header(slot: Container) -> void:
	var row: HistoryRow = HistoryRowScene.instantiate()
	slot.add_child(row)
	row.configure_as_header()


## A year in a phrase.
##
## The event first, because it is the thing with a name; then splits and
## bankruptcies, which are rarer and worth knowing about. A quiet year says so
## rather than leaving the column blank, which reads as missing data.
static func summary_of(state: GameState, result: YearResult) -> String:
	var parts: PackedStringArray = PackedStringArray()

	if result is EarningsYearResult:
		var words: YearEventText = YearEventText.of(state, result as EarningsYearResult)
		if not words.strip_effect().is_empty():
			parts.append(words.strip_effect())
	elif result.event != null:
		var target: StalkState = state.stalk_by_id(result.event.target_stalk_id)
		var target_name: String = String(result.event.target_stalk_id)
		if target != null:
			target_name = target.definition.display_name
		var direction: String = "fell"
		if result.event.price_change > 0:
			direction = "rose"
		parts.append("%s %s %d" % [target_name, direction, absi(result.event.price_change)])

	var splits: Array[StringName] = result.split_ids()
	if not splits.is_empty():
		parts.append("split: %s" % ", ".join(_names_of(state, splits)))

	var bankruptcies: Array[StringName] = result.bankrupt_ids()
	if not bankruptcies.is_empty():
		parts.append("bankrupt: %s" % ", ".join(_names_of(state, bankruptcies)))

	if parts.is_empty():
		# The owner's words, 2026-12-04.
		return "A quiet year..."
	return " — ".join(parts)


static func _names_of(state: GameState, stalk_ids: Array[StringName]) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for stalk_id: StringName in stalk_ids:
		var stalk: StalkState = state.stalk_by_id(stalk_id)
		if stalk != null:
			names.append(stalk.definition.display_name)
		else:
			names.append(String(stalk_id))
	return names
