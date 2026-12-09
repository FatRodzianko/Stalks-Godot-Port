class_name WipeOutPanel
extends Control
## YOU WERE WIPED OUT: shown over the board in the year a player's margin
## account wipes them out (D274), so the player sees why rather than finding
## themselves bankrupt with one line of news to go on.
##
## It shows what was held at the year's start and at its end, holding by
## holding, then the cash, the total, what was owed and the equity: the line
## that went to nothing. The holdings are striped by turns and scroll when
## there are more than the screen has room for; the captions above them and
## the four totals below, under the bright `SectionRule`, stay in view (D376).
## Every figure comes from the year's `MarginYearChange`; this computes nothing
## but the differences it prints.
##
## The table is narrow (D377): long figures and share counts are shortened,
## and the name column is only as wide as the longest name in this report.
## The words above the table shorten the same figures the table does, and
## anything shortened gives the whole figure on its hover (D378).
##
## Like the other overlays it knows nothing about the screen behind it: the
## screen hands it the year's record and the state, for the stalks' names.


## The player closed it.
signal closed


const WipeOutRowScene: PackedScene = preload("res://src/ui/widgets/wipe_out_row.tscn")

## The characters a share count has room for before it is shortened: "99999".
const SHARES_CHARS: int = 5
## Room enough that nothing is shortened: the whole figures, for a hover.
const WHOLE: int = 99


@onready var _why: Label = %Why
@onready var _dialog: PanelContainer = %Dialog
@onready var _head: VBoxContainer = %Head
@onready var _scroll: FittedScroll = %Scroll
@onready var _rows: VBoxContainer = %Rows
@onready var _totals: VBoxContainer = %Totals
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	_close_button.pressed.connect(hide_panel)
	_scroll.setup(_dialog, self)
	visible = false


## Shows the report for one wiped-out year.
func show_report(change: MarginYearChange, state: GameState) -> void:
	_why.text = _why_text(change, WipeOutRow.MONEY_CHARS)
	var whole_why: String = _why_text(change, WHOLE)
	if whole_why == _why.text:
		_why.tooltip_text = ""
	else:
		_why.tooltip_text = TermTips.fit(whole_why)
	for box: VBoxContainer in [_head, _rows, _totals]:
		for row: Node in box.get_children():
			box.remove_child(row)
			row.queue_free()

	_add_row(_head).show_captions("", "Year start", "Year end", "Change")
	for line: MarginYearChange.WipeOutLine in change.wipe_out_lines():
		_add_line().show_money(
			_holding_name(line, state, SHARES_CHARS), line.value_before(), line.value_after(),
			_colour_of_change(line.change()), &"", _holding_name(line, state, WHOLE),
		)
	# The bright rule that parts the news panel's sections, so the totals read
	# as a section apart from the holdings above them (owner, 2026-12-08).
	var section_rule: HSeparator = HSeparator.new()
	section_rule.theme_type_variation = &"SectionRule"
	_totals.add_child(section_rule)
	_add_row(_totals).show_money("Cash", change.cash_before, change.cash_at_wipe_out,
		_colour_of_change(change.cash_at_wipe_out - change.cash_before))
	var worth_before: int = change.worth_before()
	var worth_after: int = change.worth_at_wipe_out()
	_add_row(_totals).show_money("Stalks and cash", worth_before, worth_after,
		_colour_of_change(worth_after - worth_before))
	# Owing more is the bad direction, so a rise is coloured as a loss.
	_add_row(_totals).show_money("Owed", change.owed_at_start, change.owed_at_wipe_out,
		_colour_of_change(change.owed_at_start - change.owed_at_wipe_out))
	var equity_before: int = worth_before - change.owed_at_start
	var equity_after: int = worth_after - change.owed_at_wipe_out
	# The year-end equity is the figure that did it: always red.
	_add_row(_totals).show_money("Equity", equity_before, equity_after,
		_colour_of_change(equity_after - equity_before), &"Danger")

	_fit_the_name_column()
	visible = true
	_scroll.fit_soon()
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


## The hover of the words: the same words with every figure whole.
func why_hover() -> String:
	return _why.tooltip_text


## Every row after the captions, as "holding: start -> end (change)".
func rows_text() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for child: Node in _rows.get_children() + _totals.get_children():
		if child.get_child_count() == 0:
			continue
		var row: WipeOutRow = child.get_child(0) as WipeOutRow
		if row == null or row.holding_text().is_empty():
			continue
		lines.append("%s: %s (%s)" % [row.holding_text(), row.after_text(), row.change_text()])
	return lines


## Every row of the report, captions and totals included.
func rows() -> Array[WipeOutRow]:
	var found: Array[WipeOutRow] = []
	for child: Node in _head.get_children() + _rows.get_children() + _totals.get_children():
		if child.get_child_count() > 0 and child.get_child(0) is WipeOutRow:
			found.append(child.get_child(0) as WipeOutRow)
	return found


func dialog() -> PanelContainer:
	return _dialog


## The scrolling list of holdings.
func scroll() -> FittedScroll:
	return _scroll


func close_button() -> Button:
	return _close_button


# -------------------------------------------------------------------- private

## The owner's wording (manual run of AU), figures from the year's record,
## each in at most `room` characters.
func _why_text(change: MarginYearChange, room: int) -> String:
	var worth: int = change.worth_at_wipe_out()
	var text: String = (
		"At the end of the year, your stalks and cash were worth a combined %s. " % Palette.short_money(worth, room)
		+ "Including this year's interest of %s, you owed %s on your margin account. " % [
			Palette.short_money(change.interest_added, room), Palette.short_money(change.owed_at_wipe_out, room),
		]
		+ "Your equity was %s, meaning you owe more than you own. " % (
			Palette.short_money(worth - change.owed_at_wipe_out, room)
		)
		+ "All your stalks were sold and your cash was seized. You are bankrupt. You are worthless."
	)
	if change.written_off > 0:
		text += " The %s you could not repay has been written off, thanks to the generosity of your broker." % (
			Palette.short_money(change.written_off, room)
		)
	return text


## A row of the captions or the totals, with a faint rule under it so the eye
## can follow it across (owner, manual run of AU): the table kit's plain line.
func _add_row(box: VBoxContainer) -> WipeOutRow:
	return _add_framed(box, CellRow.LINE)


## A holding's row, in the scrolling list: striped by turns, as every list of
## the table kit is (owner, 2026-12-08).
func _add_line() -> WipeOutRow:
	if _rows.get_child_count() % 2 == 1:
		return _add_framed(_rows, CellRow.LINE_STRIPE)
	return _add_framed(_rows, CellRow.LINE)


## Every row sits in one of the kit's line frames, which all have the same
## padding, so the three parts of the table keep their columns in line.
func _add_framed(box: VBoxContainer, style: StringName) -> WipeOutRow:
	var frame: PanelContainer = PanelContainer.new()
	frame.theme_type_variation = style
	var row: WipeOutRow = WipeOutRowScene.instantiate()
	frame.add_child(row)
	box.add_child(frame)
	return row


## The name column is as wide as its longest name and never narrower than the
## row's own floor, the same in every row so the figures stay in line. Most
## reports sit at the floor; a holding that split or went bankrupt carries a
## note and widens it (D377).
func _fit_the_name_column() -> void:
	var width: int = WipeOutRow.NAME_WIDTH
	for row: WipeOutRow in rows():
		width = maxi(width, row.name_width())
	for row: WipeOutRow in rows():
		row.set_name_width(width)


## The ticker and the shares: "TEAM x100", a long count shortened ("x69.0B").
## A stalk that went bankrupt during the year says so, as it ends with nothing
## to sell.
func _holding_name(line: MarginYearChange.WipeOutLine, state: GameState, room: int) -> String:
	var stalk: StalkState = state.stalk_by_id(line.stalk_id)
	var name: String = String(line.stalk_id)
	if stalk != null:
		name = String(stalk.definition.ticker)
		if name.is_empty():
			name = stalk.definition.display_name
	var shares: String = "x%s" % Palette.short_number(line.shares_before, room)
	if line.shares_after > 0 and line.shares_after != line.shares_before:
		shares = "x%s, x%s after split" % [
			Palette.short_number(line.shares_before, room),
			Palette.short_number(line.shares_after, room),
		]
	if stalk != null and stalk.is_bankrupt:
		shares += ", bankrupt"
	return "%s %s" % [name, shares]


static func _colour_of_change(change: int) -> StringName:
	if change > 0:
		return &"Bull"
	if change < 0:
		return &"Bear"
	return &"Faint"
