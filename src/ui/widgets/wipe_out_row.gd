class_name WipeOutRow
extends HBoxContainer
## One line of the wipe-out report (`WipeOutPanel`): a name, a figure at the
## year's start, one at its end, and the change. Shows what it is given and
## computes nothing; the figures come from `MarginYearChange`.


@onready var _holding: Label = %Holding
@onready var _before: Label = %Before
@onready var _after: Label = %After
@onready var _change: Label = %Change


## The column captions, faint, as every table's headings are.
func show_captions(holding: String, before: String, after: String, change: String) -> void:
	_show(holding, before, after, change)
	for label: Label in [_holding, _before, _after, _change]:
		label.theme_type_variation = &"Faint"


## Money in each column. `change_variation` colours the change (Bull, Bear or
## Danger); `after_variation` the year-end figure, for the equity line.
func show_money(
	holding: String, before: int, after: int, change_variation: StringName,
	after_variation: StringName = &""
) -> void:
	var change: int = after - before
	var signed: String = Palette.format_money(change)
	if change > 0:
		signed = "+" + signed
	_show(holding, Palette.format_money(before), Palette.format_money(after), signed)
	_after.theme_type_variation = after_variation
	_change.theme_type_variation = change_variation


func holding_text() -> String:
	return _holding.text


func after_text() -> String:
	return _after.text


func change_text() -> String:
	return _change.text


func _show(holding: String, before: String, after: String, change: String) -> void:
	_holding.text = holding
	_before.text = before
	_after.text = after
	_change.text = change
