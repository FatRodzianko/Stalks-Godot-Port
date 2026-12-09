class_name WipeOutRow
extends HBoxContainer
## One line of the wipe-out report (`WipeOutPanel`): a name, a figure at the
## year's start, one at its end, and the change. Shows what it is given and
## computes nothing; the figures come from `MarginYearChange`.
##
## The columns are narrow (D377): a figure too long for its column is cut down
## with the game's one shortener, "$24.3M", as the side panel's figures are,
## and its hover gives the whole figure (D378).
## The name column is as wide as `NAME_WIDTH` unless the panel finds a longer
## name and widens every row to it (`set_name_width`).


## The name column's least width: a ticker and a share count, "TEAM x99.9K".
const NAME_WIDTH: int = 90
## The characters a year-start or year-end figure has room for, "$9,999,999":
## the length of the caption over it, "Year start", which sets the column.
const MONEY_CHARS: int = 10
## The change has one more, for its sign.
const CHANGE_CHARS: int = 11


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
## `whole_holding` is the name with nothing shortened, for its hover; leave it
## empty when the name is already whole.
func show_money(
	holding: String, before: int, after: int, change_variation: StringName,
	after_variation: StringName = &"", whole_holding: String = ""
) -> void:
	var change: int = after - before
	var signed: String = Palette.short_money(change, CHANGE_CHARS)
	if change > 0:
		signed = "+" + Palette.short_money(change, CHANGE_CHARS - 1)
	_show(
		holding, Palette.short_money(before, MONEY_CHARS),
		Palette.short_money(after, MONEY_CHARS), signed,
	)
	var whole_change: String = Palette.format_money(change)
	if change > 0:
		whole_change = "+" + whole_change
	_set_hover(_holding, whole_holding)
	_set_hover(_before, Palette.format_money(before))
	_set_hover(_after, Palette.format_money(after))
	_set_hover(_change, whole_change)
	_after.theme_type_variation = after_variation
	_change.theme_type_variation = change_variation


## The width the name needs to show whole.
func name_width() -> int:
	return ceili(_holding.get_minimum_size().x)


## Every row of one report is given the same name column, so they line up.
func set_name_width(width: int) -> void:
	_holding.custom_minimum_size.x = width


## The hover of one of the row's cells, by its node name ("Before").
func hover_of(cell: String) -> String:
	return (get_node("%" + cell) as Label).tooltip_text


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


## A cell's hover is its whole text, and only when the cell shows it shortened.
func _set_hover(label: Label, whole: String) -> void:
	if whole.is_empty() or whole == label.text:
		label.tooltip_text = ""
	else:
		label.tooltip_text = TermTips.fit(whole)
