class_name LedgerWidget
extends VBoxContainer
## Why a company's price moved this year, every point of it attributed and
## summing to the total (docs/stalkleheads-design.md §7.5, §3.5).
##
## "The mode's thesis in one widget": if a player asks why something went down,
## this is the answer, and it is arithmetic rather than a story. The lines are
## `PriceLedger`'s, in the design's order, plus the flow line the design's sketch
## left out - order flow is published in the ledger (§15 Q), so it is shown.
## The six lines add up to Total. A short squeeze's part of the move is in
## "This event" (`PriceLedger.event_total`, decisions.md D412).
##
## **The event is in the total.** In this mode Yearly Change includes the
## year's event (§14 q7, decisions.md D158), and this is where it is broken
## back out: the board's CHG is this widget's total.
##
## Every line is always present, zero or not, so the widget is the same height
## every year and nothing below it moves (decisions.md D125).
##
## **On the bond's page it shows the rate instead** (`show_rate`, D403): the
## bond's price never moves, so there is nothing to attribute. **On the index
## fund's page it shows the price** the same way (`show_fund_price`, D406): the
## fund moves with every company at once, not for six causes of its own.
##
## **Drawn as the other striped tables are** (the table kit, D371, D372): each
## line has a rule under it and every other one is shaded. Total is a line of
## the same table, so its caption and figure stand under the others', with the
## rule under Flow above it and its own below.


const CellRowScene: PackedScene = preload("res://src/ui/widgets/cell_row.tscn")

## Each line's caption, in order. Explanatory names, not voice.
const CAPTIONS: Array[String] = [
	"Earnings", "Multiple", "Industry", "This event", "Last, faded", "Flow",
]

## What each line means, in the same order (`TermTips`).
const TIPS: Array[String] = [
	TermTips.LEDGER_EARNINGS, TermTips.LEDGER_MULTIPLE, TermTips.LEDGER_INDUSTRY,
	TermTips.LEDGER_EVENT, TermTips.LEDGER_FADED, TermTips.LEDGER_FLOW,
]

const CAPTION_CHARS: int = 13
const VALUE_CHARS: int = 6


## The heading over a company's ledger, and over the bond's rate (D403).
const TITLE: String = "WHY THE PRICE MOVED"
const RATE_TITLE: String = "THE RATE"
const RATE_CAPTIONS: Array[String] = ["Last year", "This year", "Change"]
const RATE_NOTE: String = "It is lower when the market is high and higher when the market is low."
## The same three lines for the index fund's price (D406).
const FUND_TITLE: String = "THE PRICE"
const FUND_NOTE: String = "It moves with the total value of every company on the exchange."


@onready var _title: Label = %Title
@onready var _note: Label = %Note
@onready var _move: CellRow = %Move
@onready var _lines: VBoxContainer = %Lines
@onready var _total: CellRow = %Total

var _rows: Array[CellRow] = []


func _ready() -> void:
	_move.configure([CAPTION_CHARS, VALUE_CHARS], [CellRow.LEFT, CellRow.RIGHT])
	_move.show_as_row()
	_total.configure([CAPTION_CHARS, VALUE_CHARS], [CellRow.LEFT, CellRow.RIGHT])
	_total.show_as_line(CAPTIONS.size())
	_move.set_cell_tooltip(1, TermTips.YEAR_ON_YEAR)
	for index: int in CAPTIONS.size():
		var row: CellRow = CellRowScene.instantiate()
		_lines.add_child(row)
		row.configure([CAPTION_CHARS, VALUE_CHARS], [CellRow.LEFT, CellRow.RIGHT])
		row.show_as_line(index)
		row.set_cell(0, "  " + CAPTIONS[index])
		row.set_cell_variation(0, &"Faint")
		row.set_cell_tooltip(0, TIPS[index])
		_rows.append(row)
	show_nothing()


## A company with no year behind it yet, or not a company at all.
func show_nothing() -> void:
	_show_as_ledger()
	_move.set_texts(["", ""])
	for row: CellRow in _rows:
		row.set_cell(1, "")
	_total.set_texts(["  Total", ""])


func show_ledger(ledger: PriceLedger) -> void:
	if ledger == null:
		show_nothing()
		return
	_show_as_ledger()
	# The year-on-year move as a percentage beside the two prices.
	var percent: float = MarketReadouts.percent_change(ledger.price_before, ledger.price_after)
	_move.set_texts([
		"%d -> %d" % [ledger.price_before, ledger.price_after],
		Palette.format_percent_change(percent),
	])
	_move.set_cell_colour(1, Palette.for_percent(percent))
	var values: Array[int] = [
		ledger.earnings,
		ledger.multiple_total(),
		ledger.industry_standing,
		ledger.event_total(),
		ledger.last_years_event_faded,
		ledger.flow,
	]
	for index: int in _rows.size():
		_rows[index].set_cell(1, Palette.format_change(values[index]))
		_rows[index].set_cell_colour(1, Palette.for_change(values[index]))
	_total.set_texts(["  Total", Palette.format_change(ledger.total())])
	_total.set_cell_colour(1, Palette.for_change(ledger.total()))


## The bond's page (decisions.md D403): last year's rate, this year's and how
## far it moved, as three lines of the same striped table, then what the rate
## follows, in the BERRY BONDS tooltip's words. `has_last_year` is false before
## year 1, when only this year's rate is known.
func show_rate(before_percent: float, now_percent: float, change_tenths: int, has_last_year: bool) -> void:
	var figures: Array[String] = ["", Palette.format_percent_decimal(now_percent), ""]
	if has_last_year:
		figures[0] = Palette.format_percent_decimal(before_percent)
		figures[2] = Palette.format_change_tenths(change_tenths)
	_show_three_lines(RATE_TITLE, RATE_NOTE, figures, Palette.for_change(change_tenths))


## The index fund's page (D406): last year's price, this year's and the
## year's move in percent. `has_last_year` is false before year 1.
func show_fund_price(before: int, now: int, move_percent: float, has_last_year: bool) -> void:
	var figures: Array[String] = ["", str(now), ""]
	if has_last_year:
		figures[0] = str(before)
		figures[2] = Palette.format_percent_change(move_percent)
	_show_three_lines(FUND_TITLE, FUND_NOTE, figures, Palette.for_percent(move_percent))


## Last year, this year and the change, as three lines of the ledger's table,
## under `title` and over `note`.
func _show_three_lines(title: String, note: String, figures: Array[String], change_colour: Color) -> void:
	_title.text = title
	_note.text = note
	_note.visible = true
	_move.visible = false
	_total.visible = false
	var colours: Array[Color] = [Palette.TEXT, Palette.TEXT, change_colour]
	for index: int in _rows.size():
		_rows[index].visible = index < RATE_CAPTIONS.size()
		if index < RATE_CAPTIONS.size():
			_rows[index].set_cell(0, "  " + RATE_CAPTIONS[index])
			_rows[index].set_cell_tooltip(0, "")
			_rows[index].set_cell(1, figures[index])
			_rows[index].set_cell_colour(1, colours[index])


## Puts the widget back as a company's ledger after `show_rate`.
func _show_as_ledger() -> void:
	_title.text = TITLE
	_note.visible = false
	_move.visible = true
	_total.visible = true
	for index: int in _rows.size():
		_rows[index].visible = true
		_rows[index].set_cell(0, "  " + CAPTIONS[index])
		_rows[index].set_cell_tooltip(0, TIPS[index])


func title_text() -> String:
	return _title.text


func note_text() -> String:
	return _note.text if _note.visible else ""


## Every line as text, for tests.
func lines_text() -> PackedStringArray:
	var lines: PackedStringArray = [_move.line_text()]
	for row: CellRow in _rows:
		lines.append(row.line_text())
	lines.append(_total.line_text())
	return lines


## The lines and Total, for tests.
func line_rows() -> Array[CellRow]:
	return _rows


func total_row() -> CellRow:
	return _total
