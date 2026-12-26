class_name SideHoldingRow
extends HoldingRow
## One of the player's positions in StalkleHeads' HOLDINGS panel: how it moved
## this year, its ticker, how many are held, and a box and SELL
## (decisions.md D371).
##
## **It is the base game's `HoldingRow`, laid out for the panel**: this scene
## has the same named parts, so everything that row does - selling, the hover,
## the refusals `TradeContext` sets - is that script's and is not written
## twice. The base game's own board keeps `holding_row.tscn` untouched.
##
## What this adds is the layout and the move mark:
##
## | Mark | SYM | HELD | box | SELL |
## |---|---|---|---|---|
## | 2 | 6 | 6 | 7 | 6 |
##
## in characters, 27 in all, the panel's width (`SidePanel.WIDTH_CHARS`). Every
## cell is exactly its width and clips, so no figure can widen the panel; a
## count too long for HELD is shortened (`Palette.short_number`) and its hover
## gives it whole.
##
## **The mark** is the year's move in one of the news's five bands
## (`NewsSelector.company_move_band`), drawn with the owner's sprites as they are:
## the large triangle for a surge or a crash, the small one for an ordinary
## move, the bar for a flat year; green and up, red and flipped for down. The
## index's row uses the market's own edges (`NewsSelector.market_move_band`,
## decisions.md D401), so its mark agrees with the year's market news.


## The columns, in characters.
const MARK_CHARS: int = 2
const SYM_CHARS: int = 6
const HELD_CHARS: int = 6
const BOX_CHARS: int = 7
const SELL_CHARS: int = 6

const TRIANGLE: Texture2D = preload("res://assets/sprites/holdings-panel/triangle_up_white.png")
const TRIANGLE_SMALL: Texture2D = preload("res://assets/sprites/holdings-panel/triangle-smaller_up_white.png")
const BAR: Texture2D = preload("res://assets/sprites/holdings-panel/flat_bar_white.png")

@onready var _mark_slot: Control = %MarkSlot
@onready var _mark: TextureRect = %Mark


## A script that writes its own `_ready` replaces the one it extends, so
## `HoldingRow`'s, which connects SELL and the box, is called by name.
func _ready() -> void:
	super._ready()
	set_compact()
	_mark_slot.custom_minimum_size.x = MARK_CHARS * CellRow.CELL_WIDTH
	_name_label.custom_minimum_size.x = SYM_CHARS * CellRow.CELL_WIDTH
	_owned_label.custom_minimum_size.x = HELD_CHARS * CellRow.CELL_WIDTH
	_amount_field.custom_minimum_size.x = BOX_CHARS * CellRow.CELL_WIDTH
	_sell_button.custom_minimum_size.x = SELL_CHARS * CellRow.CELL_WIDTH
	_mark.visible = false


func display(
	stalk: StalkState, shares_held: int, year_move: float = NAN,
	figures: PerformanceReadouts.Figures = null,
) -> void:
	super.display(stalk, shares_held, year_move, figures)
	# SYM beside it is left-aligned and a ticker leaves its last character
	# clear, so a count may fill HELD.
	_owned_label.text = Palette.short_number(shares_held, HELD_CHARS)
	_owned_label.tooltip_text = ""
	if _owned_label.text != str(shares_held):
		_owned_label.tooltip_text = TermTips.fit("%d stalks" % shares_held)
	_amount_field.placeholder_text = Palette.short_number(shares_held, BOX_CHARS - 1)
	_show_mark(year_move, stalk != null and stalk.id == EarningsMarket.INDEX_ID)


## The mark for a year's move, or none before the first year ends. The slot
## is as tall as the row; the text line starts where the SYM label does.
func _show_mark(year_move: float, is_index: bool) -> void:
	_mark.visible = not is_nan(year_move)
	if is_nan(year_move):
		return
	_mark.texture = mark_texture(year_move, is_index)
	_mark.flip_v = mark_is_flipped(year_move, is_index)
	_mark.self_modulate = mark_color(year_move, is_index)
	_mark.position = Vector2(CellRow.ROW_PADDING, SortMark.CAPITALS_TOP)


# ------------------------------------------------------------ for tests

func mark() -> TextureRect:
	return _mark


func held_text() -> String:
	return _owned_label.text


func held_tooltip() -> String:
	return _owned_label.tooltip_text


## Each cell's left and right edge on screen, mark first.
func cell_edges() -> Array[Vector2]:
	var edges: Array[Vector2] = []
	for cell: Control in [_mark_slot, _name_label, _owned_label, _amount_field, _sell_button]:
		edges.append(Vector2(cell.global_position.x, cell.global_position.x + cell.size.x))
	return edges


# ------------------------------------------------------------- the mark

## The band a holding's mark is drawn for: the market's for the index
## (`is_index`), a company's for everything else (D429), so the mark agrees
## with the holding's own news.
static func mark_band(year_move: float, is_index: bool = false) -> NewsBands.Move:
	if is_index:
		return NewsSelector.market_move_band(year_move)
	return NewsSelector.company_move_band(year_move)


static func mark_texture(year_move: float, is_index: bool = false) -> Texture2D:
	match mark_band(year_move, is_index):
		NewsBands.Move.SURGE, NewsBands.Move.CRASH:
			return TRIANGLE
		NewsBands.Move.UP, NewsBands.Move.DOWN:
			return TRIANGLE_SMALL
	return BAR


static func mark_is_flipped(year_move: float, is_index: bool = false) -> bool:
	var band: NewsBands.Move = mark_band(year_move, is_index)
	return band == NewsBands.Move.DOWN or band == NewsBands.Move.CRASH


## A flat year's bar is white when the move rounds to nothing, and faintly
## green or red when it rounds to a point or two, as the hover's figure is.
static func mark_color(year_move: float, is_index: bool = false) -> Color:
	match mark_band(year_move, is_index):
		NewsBands.Move.SURGE:
			return Palette.BULL
		NewsBands.Move.UP:
			return Palette.BULL_SLIGHT
		NewsBands.Move.DOWN:
			return Palette.BEAR_SLIGHT
		NewsBands.Move.CRASH:
			return Palette.BEAR
	if roundi(year_move) > 0:
		return Palette.BULL_SLIGHT
	if roundi(year_move) < 0:
		return Palette.BEAR_SLIGHT
	return Palette.TEXT
