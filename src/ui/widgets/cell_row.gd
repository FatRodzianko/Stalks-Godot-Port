class_name CellRow
extends PanelContainer
## One line of a text table: a row of labels, each a whole number of characters
## wide. Every table on the StalkleHeads tabs that is only text - the desk, short
## interest, the market figures, the industries, a company's earnings - is a
## list of these (CLAUDE.md: a repeated row is one reusable scene).
##
## **Widths are in characters, not pixels.** The screen is a 106 x 30 grid of
## 6 x 12 cells (docs/ui-reference.md), so a column is "seven wide", and this
## multiplies by `CELL_WIDTH`. Cells sit edge to edge with no separation
## (`TightHBox`), so a table's columns are exactly the sum of their widths and
## line up with any other table built the same way. A width of 0 means "take
## what is left", for a name column.
##
## A row may be clickable: it then emits `pressed` with its `key`, which is an
## id, never the row itself (CLAUDE.md: signals carry data, not nodes).


## Somebody clicked a clickable row.
signal pressed(key: StringName)

## Somebody clicked a cell made clickable with `set_cell_clickable`: a sortable
## heading, say.
signal cell_pressed(index: int)


## Pixels per character at the game's font size (docs/ui-reference.md).
const CELL_WIDTH: int = 6

## How a cell lines its text up.
const LEFT: int = HORIZONTAL_ALIGNMENT_LEFT
const RIGHT: int = HORIZONTAL_ALIGNMENT_RIGHT
const CENTRE: int = HORIZONTAL_ALIGNMENT_CENTER

## The ordinary pointer, Godot's cursor shape 0, for a row that is not
## clickable. Written as a number because the conventions check reserves the
## shape's name as a placeholder marker (test_conventions.gd).
const PLAIN_CURSOR: Control.CursorShape = 0 as Control.CursorShape


## What this row stands for - a company id, an industry id - sent with
## `pressed`.
var key: StringName = &""

var _clickable: bool = false
var _labels: Array[Label] = []

## Cells whose tooltip shows only while their text is cut off, by cell: the
## whole text (`set_cell_tooltip_when_clipped`, D345).
var _clip_tips: Dictionary[int, String] = {}

## Cells drawn as links, underlined, by cell (`set_cell_link`, D345).
var _links: Dictionary[int, bool] = {}

@onready var _cells: HBoxContainer = %Cells


## Builds the row's cells: one per entry in `widths` (characters, 0 to expand),
## aligned by the matching entry in `aligns` (LEFT when missing). Call once,
## before setting any text.
func configure(widths: Array[int], aligns: Array[int] = []) -> void:
	for label: Label in _labels:
		_cells.remove_child(label)
		label.queue_free()
	_labels.clear()
	_clip_tips.clear()
	_links.clear()
	for index: int in widths.size():
		var label: Label = Label.new()
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.custom_minimum_size.x = widths[index] * CELL_WIDTH
		if widths[index] == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.horizontal_alignment = LEFT
		if index < aligns.size():
			label.horizontal_alignment = aligns[index] as HorizontalAlignment
		_cells.add_child(label)
		_labels.append(label)


## Sets every cell's text, in order. Extra texts are ignored; missing ones
## leave their cell empty.
func set_texts(texts: PackedStringArray) -> void:
	for index: int in _labels.size():
		var text: String = ""
		if index < texts.size():
			text = texts[index]
		_labels[index].text = text


func set_cell(index: int, text: String) -> void:
	if index >= 0 and index < _labels.size():
		_labels[index].text = text


## Shows or hides one cell. A hidden cell takes no width, so the cells after
## it close up: a table can grow a column at a time (D307).
func set_cell_shown(index: int, shown: bool) -> void:
	if index >= 0 and index < _labels.size():
		_labels[index].visible = shown


func cell_shown(index: int) -> bool:
	if index >= 0 and index < _labels.size():
		return _labels[index].visible
	return false


## A theme type variation for one cell: `Faint`, `Bull`, `SubHeading`.
func set_cell_variation(index: int, variation: StringName) -> void:
	if index >= 0 and index < _labels.size():
		_labels[index].theme_type_variation = variation


func cell_variation(index: int) -> StringName:
	if index >= 0 and index < _labels.size():
		return _labels[index].theme_type_variation
	return &""


## A cell's colour for a dynamic reason the theme cannot express - a move is
## green or red by its sign (Palette's rule, not a per-node override in a
## scene file).
func set_cell_colour(index: int, colour: Color) -> void:
	if index >= 0 and index < _labels.size():
		_labels[index].add_theme_color_override("font_color", colour)


## A cell's tooltip: what a term means (`TermTips`), or a name a short code
## stands for, wrapped to `TermTips.MAX_CHARS`. The cell then takes the mouse
## so the tooltip can show, passing clicks on to the row.
func set_cell_tooltip(index: int, text: String) -> void:
	if index >= 0 and index < _labels.size():
		_labels[index].tooltip_text = TermTips.fit(text)
		_labels[index].mouse_filter = Control.MOUSE_FILTER_PASS


## A tooltip that shows only while the cell's text is cut off, and then holds
## the whole of it (D345). A tooltip that repeats what is already on screen
## says nothing (D187), so a figure that fits has none. Checked as the pointer
## arrives, since whether it fits depends on the width the row was laid out at.
func set_cell_tooltip_when_clipped(index: int, text: String) -> void:
	if index < 0 or index >= _labels.size():
		return
	var label: Label = _labels[index]
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	if not _clip_tips.has(index):
		label.mouse_entered.connect(_on_clip_tip_cell_mouse_entered.bind(index))
	_clip_tips[index] = text
	label.tooltip_text = ""


## Makes one cell a link to something (a company's page, D345): underlined in
## its own color, the pointing hand over it, and clicks emit `cell_pressed`.
## `on` false leaves it plain text that takes no clicks, for a line with
## nothing to link to this time.
func set_cell_link(index: int, on: bool) -> void:
	if index < 0 or index >= _labels.size():
		return
	var label: Label = _labels[index]
	if not _links.has(index):
		label.gui_input.connect(_on_cell_input.bind(index))
		label.draw.connect(_on_link_cell_drawn.bind(index))
	_links[index] = on
	if on:
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.mouse_default_cursor_shape = PLAIN_CURSOR
	label.queue_redraw()


## Gives a `set_cell_tooltip_when_clipped` cell its tooltip if its text is cut
## off at its present width, and none if it fits. Run as the pointer arrives;
## public so a test can do what the pointer does.
func refresh_clip_tooltip(index: int) -> void:
	if index < 0 or index >= _labels.size() or not _clip_tips.has(index):
		return
	var tip: String = ""
	if cell_overflows(index):
		tip = _clip_tips[index]
	_labels[index].tooltip_text = TermTips.fit(tip)


## Whether a cell is a live link now. For tests.
func is_cell_link(index: int) -> bool:
	return _links.get(index, false)


## Makes one cell take clicks on its own, emitting `cell_pressed` with its
## index, with the pointing hand over it.
func set_cell_clickable(index: int) -> void:
	if index < 0 or index >= _labels.size():
		return
	var label: Label = _labels[index]
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	label.gui_input.connect(_on_cell_input.bind(index))


## Every cell in the row the same variation: a heading row, say.
func set_row_variation(variation: StringName) -> void:
	for label: Label in _labels:
		label.theme_type_variation = variation


## Shows the row as a framed card (a header, a selected line) or bare.
func set_framed(variation: StringName) -> void:
	theme_type_variation = variation


func set_clickable(clickable: bool) -> void:
	_clickable = clickable
	mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not clickable:
		mouse_default_cursor_shape = PLAIN_CURSOR


func cell_text(index: int) -> String:
	if index < 0 or index >= _labels.size():
		return ""
	return _labels[index].text


## Whether a cell's text is wider than the room inside it, its padding taken
## off, so the label clips it. For tests: a column that is too narrow shows
## here before anybody sees "Year 13Year 14" on screen (D307).
func cell_overflows(index: int) -> bool:
	if index < 0 or index >= _labels.size():
		return false
	var label: Label = _labels[index]
	var font: Font = label.get_theme_font(&"font")
	var font_size: int = label.get_theme_font_size(&"font_size")
	var text_width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var room: float = label.size.x
	var style: StyleBox = label.get_theme_stylebox(&"normal")
	if style != null:
		room -= style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)
	return text_width > room


## One character of the cell's padding, on each side, or none (D307).
func cell_padding(index: int) -> Vector2:
	if index < 0 or index >= _labels.size():
		return Vector2.ZERO
	var style: StyleBox = _labels[index].get_theme_stylebox(&"normal")
	if style == null:
		return Vector2.ZERO
	return Vector2(style.get_margin(SIDE_LEFT), style.get_margin(SIDE_RIGHT))


func cell_count() -> int:
	return _labels.size()


## Where a cell's left edge is on screen, so a test can check that two tables'
## columns line up (D344).
func cell_left(index: int) -> float:
	if index < 0 or index >= _labels.size():
		return 0.0
	return _labels[index].global_position.x


## A cell's tooltip, as it shows. For tests.
func cell_tooltip(index: int) -> String:
	if index < 0 or index >= _labels.size():
		return ""
	return _labels[index].tooltip_text


## The whole row as one line, cells joined by a space. For tests.
func line_text() -> String:
	var texts: PackedStringArray = []
	for label: Label in _labels:
		texts.append(label.text)
	return " ".join(texts).strip_edges()


func _gui_input(event: InputEvent) -> void:
	if not _clickable:
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	pressed.emit(key)


func _on_cell_input(event: InputEvent, index: int) -> void:
	if _links.has(index) and not _links[index]:
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	cell_pressed.emit(index)


func _on_clip_tip_cell_mouse_entered(index: int) -> void:
	refresh_clip_tooltip(index)


## The link's underline, as wide as the text shows, in the cell's font color.
## A `Label` cannot underline, and the cell stays a `Label` so it lines up with
## every other cell; the whisper links that are underlined use a
## `RichTextLabel` instead (D299). Placed where the font says an underline goes,
## as the `RichTextLabel` places it, so the two look alike: in this font one
## pixel row below the baseline, leaving a clear row under the letters.
func _on_link_cell_drawn(index: int) -> void:
	if index >= _labels.size() or not _links.get(index, false):
		return
	var label: Label = _labels[index]
	if label.text.is_empty():
		return
	var font: Font = label.get_theme_font(&"font")
	var font_size: int = label.get_theme_font_size(&"font_size")
	var left: float = 0.0
	var top: float = 0.0
	var room: float = label.size.x
	var style: StyleBox = label.get_theme_stylebox(&"normal")
	if style != null:
		left = style.get_margin(SIDE_LEFT)
		top = style.get_margin(SIDE_TOP)
		room -= left + style.get_margin(SIDE_RIGHT)
	var width: float = minf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, room)
	# Drawn at a half pixel so the one-pixel line fills one row rather than
	# straddling two and smearing up against the letters (the owner, D345).
	var below: float = roundf(font.get_underline_position(font_size))
	var y: float = top + font.get_ascent(font_size) + below + 0.5
	label.draw_line(Vector2(left, y), Vector2(left + width, y), label.get_theme_color(&"font_color"), 1.0)
