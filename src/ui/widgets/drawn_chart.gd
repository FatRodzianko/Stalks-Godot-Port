class_name DrawnChart
extends Control
## A chart drawn with lines and rectangles rather than written as text: a line
## chart, a candlestick chart or a bar chart, by year (decisions.md D188).
##
## **Why drawn.** Text charts (`TextChart`, D181) are eighth-block characters on
## the grid, which suit bars but cannot draw a line between two points or a
## candle's body between two prices. Godot draws those directly in `_draw()`
## (`draw_line`, `draw_rect`), with no art and no plugin, so the owner's line
## and candlestick charts cost a widget rather than a graphics library.
## Everything still comes from the shared Theme (the `DrawnChart` type), and
## the lines are whole pixels so the CRT effect treats them like text.
##
## Where things go is `ChartGeometry`'s arithmetic, tested on its own; this
## widget only draws what that decides. Every figure arrives already derived
## (`MarketReadouts`), with the year captions and a tooltip for each year;
## resting the mouse over a year shows its tooltip.
##
## A series may contain NAN for a year with no figure - a P/E with no earnings.
## A line breaks there rather than dropping to zero.
##
## **How wide a year is.** The plot is divided into one slot per year shown,
## unless `set_minimum_slots` asks for more: then each year is as wide as it
## would be with that many, the years fill from the left, and the chart grows
## rightward as years are added instead of stretching its first few across
## the whole width (decisions.md D264). Once there are more years than the
## minimum, they share the width as before. The line along the bottom (or
## zero) stops at the end of the latest year rather than running on across
## the empty slots.
##
## **Text axes.** `set_text_axes` writes the axes as characters instead of
## drawing them - "|" down the side, "+" at the corner, "-" along the bottom
## or zero line, the values to the left on the same rows - the way the
## industry chart's text axes look (decisions.md D338). The plot is then made
## a whole number of text rows tall, so the rows meet its top and bottom. The
## Company tab's charts use it; the Market tab's index chart does not.
##
## **Lining up with a neighbour.** `set_plot_bottom` puts the bottom of the
## plot, where that line is drawn, on a given row of the chart, so it can sit
## on the same row as a line beside it (the Company tab's ledger, D264).


enum Kind { NONE, LINES, CANDLES, BARS }

## The type in the Theme that holds the chart's colours and font.
const THEME_TYPE: StringName = &"DrawnChart"

## Each series' colour, by its index, as the Theme names them.
const SERIES_COLOURS: Array[StringName] = [&"series_1", &"series_2"]

## A point on a line is drawn as a square this many pixels across.
const POINT_SIZE: int = 3

## Pixels from the middle of the font's "-" down to its baseline: a row is
## written this far below the pixel row its "-" has to land on. Measured on
## the game's font (Terminus) at its size; a different font needs it measured
## again (tools/company_chart_shot.gd shows it).
const MINUS_RISE: int = 4


var _kind: Kind = Kind.NONE
var _series: Array[PackedFloat32Array] = []
var _names: PackedStringArray = []
var _captions: PackedStringArray = []
var _tips: PackedStringArray = []
var _message: String = ""

## A signed bar chart (`show_signed_bars`): each bar in the gain or loss
## colour by its sign, and only the latest years that fit with every year
## written under its bar.
var _signed: bool = false

## The fewest slots the plot is divided into (`set_minimum_slots`); 0 for
## one slot per year shown.
var _minimum_slots: int = 0

## The row of the chart the plot's bottom line is drawn on
## (`set_plot_bottom`); -1 for as low as the captions allow.
var _plot_bottom: int = -1

## Whether the axes are written as characters (`set_text_axes`).
var _text_axes: bool = false

## Everything `show_signed_bars` was given, before trimming to what fits.
var _all_values: PackedFloat32Array = []
var _all_captions: PackedStringArray = []
var _all_tips: PackedStringArray = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(_on_resized)


## One line per series (oldest year first), each in its own colour, with a
## legend naming them when there is more than one.
func show_lines(
	series: Array[PackedFloat32Array],
	names: PackedStringArray,
	captions: PackedStringArray,
	tips: PackedStringArray,
) -> void:
	_show(Kind.LINES, series, names, captions, tips)


## A candle per year from its opening price to its closing one: green when it
## closed higher, red when lower. There are no wicks - the match has one price
## a year, so a year has no high or low of its own (decisions.md D188).
func show_candles(
	opens: PackedFloat32Array,
	closes: PackedFloat32Array,
	captions: PackedStringArray,
	tips: PackedStringArray,
) -> void:
	var series: Array[PackedFloat32Array] = [opens, closes]
	_show(Kind.CANDLES, series, PackedStringArray(), captions, tips)


## Bars from zero, one per series side by side in each year, with a legend
## when there is more than one series.
func show_bars(
	series: Array[PackedFloat32Array],
	names: PackedStringArray,
	captions: PackedStringArray,
	tips: PackedStringArray,
) -> void:
	_show(Kind.BARS, series, names, captions, tips)


## One bar per year from zero, in the gain colour above it and the loss colour
## below. Only the latest years that fit are drawn, so that every year keeps its
## caption: how many depends on the chart's width, and is worked out again
## when it is resized (`years_shown`).
func show_signed_bars(
	values: PackedFloat32Array,
	captions: PackedStringArray,
	tips: PackedStringArray,
) -> void:
	_all_values = values
	_all_captions = captions
	_all_tips = tips
	_show(Kind.BARS, [], PackedStringArray(), PackedStringArray(), PackedStringArray())
	_signed = true
	_fit_signed()


## Divides the plot into at least `count` slots, each year taking one from
## the left, so a chart with few years does not stretch them (D264). Kept
## until changed; 0 goes back to one slot per year shown.
func set_minimum_slots(count: int) -> void:
	_minimum_slots = maxi(0, count)
	queue_redraw()


## Draws the plot's bottom line on row `row` of the chart (counted from its
## top), raising the plot and its captions to meet it; never lower than the
## captions allow. -1 goes back to as low as they allow.
func set_plot_bottom(row: int) -> void:
	_plot_bottom = row
	queue_redraw()


## Writes the axes as text characters, and makes the plot a whole number of
## text rows tall (D338). Kept until changed.
func set_text_axes(on: bool) -> void:
	_text_axes = on
	_fit_signed()
	queue_redraw()


func has_text_axes() -> bool:
	return _text_axes


## How many slots the plot is divided into: one per year shown, or the
## minimum when that is more.
func slot_count() -> int:
	return maxi(_minimum_slots, _captions.size())


## How many years a signed bar chart is showing: all of them, or the latest
## that fit.
func years_shown() -> int:
	return _captions.size()


## No chart, and a line saying why: no years played yet, say.
func show_message(text: String) -> void:
	_show(Kind.NONE, [], PackedStringArray(), PackedStringArray(), PackedStringArray())
	_message = text
	queue_redraw()


func kind() -> Kind:
	return _kind


func series() -> Array[PackedFloat32Array]:
	return _series


func captions() -> PackedStringArray:
	return _captions


func message() -> String:
	return _message


## What the chart shows, as text: its kind and every figure. Two players
## looking at the same year see the same summary, so a test can compare them.
func summary() -> String:
	var parts: PackedStringArray = [Kind.keys()[_kind], _message]
	for values: PackedFloat32Array in _series:
		var shown: PackedStringArray = []
		for value: float in values:
			shown.append(ChartGeometry.label(value))
		parts.append(" ".join(shown))
	parts.append(" ".join(_captions))
	return "\n".join(parts)


## The plot's rectangle, where the slots are. For tests.
func plot_rect() -> Rect2i:
	var plot: Rect2i = ChartGeometry.plot_rect(size, _has_legend(), _text_axes)
	if _plot_bottom >= 0:
		plot.size.y = clampi(_plot_bottom - plot.position.y, 1, plot.size.y)
	if _text_axes:
		plot = ChartGeometry.snap_to_rows(plot)
	return plot


## Where the line along the bottom (or zero) ends: the right edge of the
## latest year's slot, or of the plot when the years fill it.
func line_end_x() -> int:
	var plot: Rect2i = plot_rect()
	var used: int = _captions.size()
	if used <= 0:
		return plot.end.x
	var width: int = ChartGeometry.slot_width(slot_count(), plot)
	return mini(plot.end.x, plot.position.x + used * width)


func _get_tooltip(at_position: Vector2) -> String:
	var index: int = ChartGeometry.slot_at(at_position.x, slot_count(), plot_rect())
	if index < 0 or index >= _tips.size():
		return ""
	return TermTips.fit(_tips[index])


func _draw() -> void:
	var font: Font = get_theme_font(&"font", THEME_TYPE)
	var font_size: int = get_theme_font_size(&"font_size", THEME_TYPE)
	var label_colour: Color = get_theme_color(&"label", THEME_TYPE)
	if _kind == Kind.NONE:
		if not _message.is_empty():
			draw_string(font, Vector2(0, ChartGeometry.LINE_HEIGHT), _message,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, label_colour)
		return

	var plot: Rect2i = plot_rect()
	var scale: Vector2 = ChartGeometry.value_range(_series, _kind == Kind.BARS)
	if _text_axes:
		_draw_text_axes(plot, scale, font, font_size)
	else:
		_draw_axes(plot, scale, font, font_size)
	match _kind:
		Kind.LINES:
			_draw_lines(plot, scale)
		Kind.CANDLES:
			_draw_candles(plot, scale)
		Kind.BARS:
			_draw_bars(plot, scale)
	_draw_captions(plot, font, font_size, label_colour)
	if _has_legend():
		_draw_legend(font, font_size, label_colour)


func _show(
	chart_kind: Kind,
	series: Array[PackedFloat32Array],
	names: PackedStringArray,
	captions: PackedStringArray,
	tips: PackedStringArray,
) -> void:
	_kind = chart_kind
	_signed = false
	_series = series
	_names = names
	_captions = captions
	_tips = tips
	_message = ""
	queue_redraw()


## Trims a signed bar chart to the latest years that fit at the current width.
func _fit_signed() -> void:
	if not _signed:
		return
	var longest: int = 1
	for caption: String in _all_captions:
		longest = maxi(longest, caption.length())
	# Before its first layout the chart has no room for even one caption: show
	# every year until `resized` says how many fit.
	var first: int = 0
	var plot: Rect2i = plot_rect()
	if plot.size.x >= (longest + 1) * ChartGeometry.CELL_WIDTH:
		var fit: int = ChartGeometry.slots_that_fit(longest, plot)
		first = maxi(0, _all_values.size() - fit)
	_series = [_all_values.slice(first)]
	_captions = _all_captions.slice(first)
	_tips = _all_tips.slice(first)
	queue_redraw()


func _on_resized() -> void:
	_fit_signed()


func _has_legend() -> bool:
	return _names.size() > 1


func _series_colour(index: int) -> Color:
	return get_theme_color(SERIES_COLOURS[index % SERIES_COLOURS.size()], THEME_TYPE)


## The axis down the left, a line along zero (or the bottom), and the scale's
## top and bottom values written beside it.
func _draw_axes(plot: Rect2i, scale: Vector2, font: Font, font_size: int) -> void:
	var axis: Color = get_theme_color(&"axis", THEME_TYPE)
	var label_colour: Color = get_theme_color(&"label", THEME_TYPE)
	var left: float = plot.position.x - 1.5
	var bottom: int = plot.position.y + plot.size.y
	draw_line(Vector2(left, plot.position.y), Vector2(left, bottom), axis)
	var base: int = bottom
	if scale.x < 0.0 and scale.y > 0.0:
		base = ChartGeometry.y_for(0.0, scale, plot)
	draw_line(Vector2(left, base + 0.5), Vector2(line_end_x(), base + 0.5), axis)

	var label_width: int = ChartGeometry.LABEL_CHARS * ChartGeometry.CELL_WIDTH
	var ascent: float = font.get_ascent(font_size)
	var half: float = ascent / 2.0
	draw_string(font, Vector2(0, plot.position.y + half), ChartGeometry.label(scale.y),
		HORIZONTAL_ALIGNMENT_RIGHT, label_width, font_size, label_colour)
	draw_string(font, Vector2(0, bottom + half), ChartGeometry.label(scale.x),
		HORIZONTAL_ALIGNMENT_RIGHT, label_width, font_size, label_colour)


## The axes as characters (D338): "|" on each row down the side, "+" and a run
## of "-" on the bottom line (or the zero line, when the scale crosses zero),
## and the top value, "0" and the bottom value written left of them. The rows
## are counted from that line, so its "-" lie on the pixel row it marks.
func _draw_text_axes(plot: Rect2i, scale: Vector2, font: Font, font_size: int) -> void:
	var axis: Color = get_theme_color(&"axis", THEME_TYPE)
	var label_colour: Color = get_theme_color(&"label", THEME_TYPE)
	var axis_x: int = ChartGeometry.text_axis_x()
	var label_width: int = ChartGeometry.LABEL_CHARS * ChartGeometry.CELL_WIDTH
	var crosses: bool = scale.x < 0.0 and scale.y > 0.0
	var line_y: int = plot.end.y
	if crosses:
		line_y = ChartGeometry.y_for(0.0, scale, plot)
	var rows: PackedInt32Array = ChartGeometry.text_axis_rows(line_y, plot.position.y, plot.end.y)
	var axis_line: String = TextChart.AXIS_CORNER + TextChart.AXIS_H.repeat(ChartGeometry.dash_count(line_end_x()))
	for row: int in rows:
		var baseline: float = row + MINUS_RISE
		var label: String = ""
		if row == rows[0]:
			label = ChartGeometry.label(scale.y)
		elif row == line_y and crosses:
			label = "0"
		elif row == rows[rows.size() - 1]:
			label = ChartGeometry.label(scale.x)
		var text: String = TextChart.AXIS_V
		if row == line_y:
			text = axis_line
		draw_string(font, Vector2(axis_x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, axis)
		if not label.is_empty():
			draw_string(font, Vector2(0, baseline), label, HORIZONTAL_ALIGNMENT_RIGHT, label_width, font_size, label_colour)


func _draw_lines(plot: Rect2i, scale: Vector2) -> void:
	var count: int = slot_count()
	for which: int in _series.size():
		var colour: Color = _series_colour(which)
		var run: PackedVector2Array = []
		for index: int in _series[which].size():
			var value: float = _series[which][index]
			if is_nan(value):
				_draw_run(run, colour)
				run = PackedVector2Array()
				continue
			var point: Vector2 = Vector2(
				ChartGeometry.slot_centre(index, count, plot),
				ChartGeometry.y_for(value, scale, plot),
			)
			run.append(point)
			@warning_ignore("integer_division")
			var corner: Vector2 = point - Vector2(POINT_SIZE / 2, POINT_SIZE / 2)
			draw_rect(Rect2(corner, Vector2(POINT_SIZE, POINT_SIZE)), colour)
		_draw_run(run, colour)


## One unbroken stretch of a line. Offset half a pixel so a one-pixel line
## covers whole pixels.
func _draw_run(run: PackedVector2Array, colour: Color) -> void:
	if run.size() < 2:
		return
	var shifted: PackedVector2Array = []
	for point: Vector2 in run:
		shifted.append(point + Vector2(0.5, 0.5))
	draw_polyline(shifted, colour)


func _draw_candles(plot: Rect2i, scale: Vector2) -> void:
	var count: int = slot_count()
	var opens: PackedFloat32Array = _series[0]
	var closes: PackedFloat32Array = _series[1]
	for index: int in mini(opens.size(), closes.size()):
		var rect: Rect2i = ChartGeometry.candle_rect(index, count, opens[index], closes[index], scale, plot)
		var colour: Color = get_theme_color(&"label", THEME_TYPE)
		if closes[index] > opens[index]:
			colour = get_theme_color(&"gain", THEME_TYPE)
		elif closes[index] < opens[index]:
			colour = get_theme_color(&"loss", THEME_TYPE)
		draw_rect(Rect2(rect), colour)


func _draw_bars(plot: Rect2i, scale: Vector2) -> void:
	var count: int = slot_count()
	for which: int in _series.size():
		var colour: Color = _series_colour(which)
		for index: int in _series[which].size():
			var value: float = _series[which][index]
			if is_nan(value):
				continue
			if _signed:
				colour = get_theme_color(&"gain" if value >= 0.0 else &"loss", THEME_TYPE)
			var rect: Rect2i = ChartGeometry.bar_rect(index, count, which, _series.size(), value, scale, plot)
			draw_rect(Rect2(rect), colour)


## The year captions under the plot, as many as fit without touching; the
## latest year is always written.
func _draw_captions(plot: Rect2i, font: Font, font_size: int, colour: Color) -> void:
	var count: int = _captions.size()
	var slots: int = slot_count()
	var longest: int = 1
	for caption: String in _captions:
		longest = maxi(longest, caption.length())
	var step: int = ChartGeometry.caption_step(slots, longest, plot)
	var width: int = (longest + 1) * ChartGeometry.CELL_WIDTH
	var baseline: float = plot.end.y + ChartGeometry.CAPTION_GAP + font.get_ascent(font_size)
	for index: int in count:
		var from_end: int = count - 1 - index
		if from_end % step != 0:
			continue
		@warning_ignore("integer_division")
		var left: int = ChartGeometry.slot_centre(index, slots, plot) - width / 2
		draw_string(font, Vector2(left, baseline), _captions[index],
			HORIZONTAL_ALIGNMENT_CENTER, width, font_size, colour)


## The series' names along the top, each after a square of its colour.
func _draw_legend(font: Font, font_size: int, colour: Color) -> void:
	var x: float = ChartGeometry.LABEL_CHARS * ChartGeometry.CELL_WIDTH + ChartGeometry.AXIS_GAP
	var baseline: float = font.get_ascent(font_size)
	for which: int in _names.size():
		draw_rect(Rect2(x, 3, ChartGeometry.CELL_WIDTH, ChartGeometry.CELL_WIDTH), _series_colour(which))
		x += ChartGeometry.CELL_WIDTH * 2
		draw_string(font, Vector2(x, baseline), _names[which], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
		x += (_names[which].length() + 2) * ChartGeometry.CELL_WIDTH
