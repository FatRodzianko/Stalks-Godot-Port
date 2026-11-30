class_name WipeOutPanel
extends Control
## YOU WERE WIPED OUT: shown over the board in the year a player's margin
## account wipes them out (D274), so the player sees why rather than finding
## themselves bankrupt with one line of news to go on.
##
## It shows what was held at the year's start and at its end, holding by
## holding, then the cash, the total, what was owed and the equity: the line
## that went to nothing. Every figure comes from the year's `MarginYearChange`;
## this computes nothing but the differences it prints.
##
## Like the other overlays it knows nothing about the screen behind it: the
## screen hands it the year's record and the state, for the stalks' names.


## The player closed it.
signal closed


const WipeOutRowScene: PackedScene = preload("res://src/ui/widgets/wipe_out_row.tscn")


@onready var _why: Label = %Why
@onready var _rows: VBoxContainer = %Rows
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	_close_button.pressed.connect(hide_panel)
	visible = false


## Shows the report for one wiped-out year.
func show_report(change: MarginYearChange, state: GameState) -> void:
	_why.text = _why_text(change)
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()

	_add_row().show_captions("", "Year start", "Year end", "Change")
	for line: MarginYearChange.WipeOutLine in change.wipe_out_lines():
		_add_row().show_money(
			_holding_name(line, state), line.value_before(), line.value_after(),
			_colour_of_change(line.change()),
		)
	_add_row().show_money("Cash", change.cash_before, change.cash_at_wipe_out,
		_colour_of_change(change.cash_at_wipe_out - change.cash_before))
	var worth_before: int = change.worth_before()
	var worth_after: int = change.worth_at_wipe_out()
	_add_row().show_money("Stalks and cash", worth_before, worth_after,
		_colour_of_change(worth_after - worth_before))
	# Owing more is the bad direction, so a rise is coloured as a loss.
	_add_row().show_money("Owed", change.owed_at_start, change.owed_at_wipe_out,
		_colour_of_change(change.owed_at_start - change.owed_at_wipe_out))
	var equity_before: int = worth_before - change.owed_at_start
	var equity_after: int = worth_after - change.owed_at_wipe_out
	# The year-end equity is the figure that did it: always red.
	_add_row().show_money("Equity", equity_before, equity_after,
		_colour_of_change(equity_after - equity_before), &"Danger")

	visible = true
	_close_button.grab_focus()


func hide_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_showing() -> bool:
	return visible


## Escape closes it, as it closes every overlay, and goes no further.
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_ESCAPE:
		return
	accept_event()
	hide_panel()


# ------------------------------------------------------------------- for tests

func why_text() -> String:
	return _why.text


## Every row after the captions, as "holding: start -> end (change)".
func rows_text() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for child: Node in _rows.get_children():
		var row: WipeOutRow = child as WipeOutRow
		if row == null or row.holding_text().is_empty():
			continue
		lines.append("%s: %s (%s)" % [row.holding_text(), row.after_text(), row.change_text()])
	return lines


# -------------------------------------------------------------------- private

## The owner's wording (manual run of AU), figures from the year's record.
func _why_text(change: MarginYearChange) -> String:
	var worth: int = change.worth_at_wipe_out()
	var text: String = (
		"At the end of the year, your stalks and cash were worth a combined %s. " % Palette.format_money(worth)
		+ "Including this year's interest of %s, you owed %s on your margin account. " % [
			Palette.format_money(change.interest_added), Palette.format_money(change.owed_at_wipe_out),
		]
		+ "Your equity was %s, meaning you owe more than you own. " % (
			Palette.format_money(worth - change.owed_at_wipe_out)
		)
		+ "All your stalks were sold and your cash was seized. You are bankrupt. You are worthless."
	)
	if change.written_off > 0:
		text += " The %s you could not repay has been written off, thanks to the generosity of your broker." % (
			Palette.format_money(change.written_off)
		)
	return text


## A row of the table, under a faint rule so the eye can follow it across
## (owner, manual run of AU). The rule is built here, between rows, so the row
## scene stays one line of figures.
func _add_row() -> WipeOutRow:
	if _rows.get_child_count() > 0:
		var rule: HSeparator = HSeparator.new()
		rule.theme_type_variation = &"MinorRule"
		_rows.add_child(rule)
	var row: WipeOutRow = WipeOutRowScene.instantiate()
	_rows.add_child(row)
	return row


## The ticker and the shares: "TEAM x100". A stalk that went bankrupt during
## the year says so, as it ends with nothing to sell.
func _holding_name(line: MarginYearChange.WipeOutLine, state: GameState) -> String:
	var stalk: StalkState = state.stalk_by_id(line.stalk_id)
	var name: String = String(line.stalk_id)
	if stalk != null:
		name = String(stalk.definition.ticker)
		if name.is_empty():
			name = stalk.definition.display_name
	var shares: String = "x%d" % line.shares_before
	if line.shares_after > 0 and line.shares_after != line.shares_before:
		shares = "x%d, x%d after split" % [line.shares_before, line.shares_after]
	if stalk != null and stalk.is_bankrupt:
		shares += ", bankrupt"
	return "%s %s" % [name, shares]


static func _colour_of_change(change: int) -> StringName:
	if change > 0:
		return &"Bull"
	if change < 0:
		return &"Bear"
	return &"Faint"
