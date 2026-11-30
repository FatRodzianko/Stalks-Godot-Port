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
	for i: int in range(1, _rows.get_child_count()):
		var row: WipeOutRow = _rows.get_child(i) as WipeOutRow
		lines.append("%s: %s (%s)" % [row.holding_text(), row.after_text(), row.change_text()])
	return lines


# -------------------------------------------------------------------- private

## Explains, so it is not the owner's wording and is theirs to change.
func _why_text(change: MarginYearChange) -> String:
	var worth: int = change.worth_at_wipe_out()
	var text: String = (
		"At the end of the year your stalks and cash were worth %s. " % Palette.format_money(worth)
		+ "With this year's interest of %s, you owed %s. " % [
			Palette.format_money(change.interest_added), Palette.format_money(change.owed_at_wipe_out),
		]
		+ "That left your equity, what you own less what you owe, at %s, " % (
			Palette.format_money(worth - change.owed_at_wipe_out)
		)
		+ "so everything was sold and you are bankrupt."
	)
	if change.written_off > 0:
		text += " The sale could not repay %s, which was written off." % Palette.format_money(change.written_off)
	return text


func _add_row() -> WipeOutRow:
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
