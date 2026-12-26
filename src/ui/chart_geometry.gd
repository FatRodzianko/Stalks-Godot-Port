class_name ChartGeometry
extends RefCounted
## Where things go on a drawn chart (`DrawnChart`): the arithmetic, kept apart
## from the drawing so it is tested by comparing numbers.
##
## **The layout.** A chart's area is split into a label column on the left (the
## scale's top and bottom values), a plot, and a caption row under it (the year
## numbers). The plot is divided into equal **slots**, one per year; a line's
## point, a candle and a pair of bars all sit in their year's slot, so every kind
## of chart lines up the same way. Positions are whole pixels, so one-pixel lines
## stay sharp on the 640 x 360 picture (docs/ui-reference.md).
##
## Only presentation lives here. The numbers come from `MarketReadouts`; this
## decides where they are drawn and nothing about what they mean.
##
## Pure: static functions, no nodes.


## The scale labels left of the plot, in characters of the 6 x 12 grid.
const LABEL_CHARS: int = 5

## One character cell, in pixels (`CellRow.CELL_WIDTH` and the font's height).
const CELL_WIDTH: int = 6
const LINE_HEIGHT: int = 12

## Space kept above the plot so the top value's label is not cut off, and
## between the plot and the captions.
const TOP_PAD: int = 6
const CAPTION_GAP: int = 2

## Between the labels and the plot's left edge, where the axis is drawn.
const AXIS_GAP: int = 3

## With text axes (`DrawnChart.set_text_axes`, decisions.md D338): pixels
## between the label column and the cell the axis characters are written in,
## so a label does not touch the "+" at the corner. The plot starts after
## that cell.
const TEXT_AXIS_GAP: int = 2


## The plot's rectangle inside a chart of `size`, leaving room for the labels
## on the left, the captions underneath and, with `has_legend`, a line of
## series names along the top.
##
## With `text_axes` the plot starts after the axis characters' cell
## (`text_axis_x`) instead of `AXIS_GAP` after the labels.
static func plot_rect(size: Vector2, has_legend: bool, text_axes: bool = false) -> Rect2i:
	var left: int = LABEL_CHARS * CELL_WIDTH + AXIS_GAP
	if text_axes:
		left = text_axis_x() + CELL_WIDTH
	var top: int = TOP_PAD
	if has_legend:
		top += LINE_HEIGHT
	var width: int = maxi(1, int(size.x) - left - 1)
	var height: int = maxi(1, int(size.y) - top - LINE_HEIGHT - CAPTION_GAP)
	return Rect2i(left, top, width, height)


## Where the cell holding a text axis's "|", "+" and "-" characters starts.
static func text_axis_x() -> int:
	return LABEL_CHARS * CELL_WIDTH + TEXT_AXIS_GAP


## `plot` made shorter from the top to a whole number of text rows, so a text
## axis's rows land on both its top and its bottom: the top value's label sits
## level with the top of the plot. The bottom does not move. At least one row.
static func snap_to_rows(plot: Rect2i) -> Rect2i:
	var whole: int = maxi(LINE_HEIGHT, plot.size.y - plot.size.y % LINE_HEIGHT)
	whole = mini(whole, plot.size.y)
	return Rect2i(plot.position.x, plot.end.y - whole, plot.size.x, whole)


## The pixel rows of a text axis, top first: one every `LINE_HEIGHT` up and
## down from `line_y` (the bottom line or the zero line), as far as the plot's
## `top` and `bottom` reach, give or take half a row. `line_y` is always one.
static func text_axis_rows(line_y: int, top: int, bottom: int) -> PackedInt32Array:
	@warning_ignore("integer_division")
	var half: int = LINE_HEIGHT / 2
	var rows: PackedInt32Array = []
	var y: int = line_y
	while y >= top - half:
		rows.insert(0, y)
		y -= LINE_HEIGHT
	y = line_y + LINE_HEIGHT
	while y <= bottom + half:
		rows.append(y)
		y += LINE_HEIGHT
	return rows


## How many "-" follow the "+" of a text axis to reach `end_x`, to the nearest
## whole character; at least one.
static func dash_count(end_x: int) -> int:
	var from: int = text_axis_x() + CELL_WIDTH
	@warning_ignore("integer_division")
	return maxi(1, (end_x - from + CELL_WIDTH / 2) / CELL_WIDTH)


## The scale: the smallest and largest of every value given, NAN left out.
## With `include_zero` the scale always reaches zero, for bars, which grow from
## it. A scale with no spread is widened by one either way so it can be drawn.
static func value_range(series: Array[PackedFloat32Array], include_zero: bool) -> Vector2:
	var low: float = INF
	var high: float = -INF
	for values: PackedFloat32Array in series:
		for value: float in values:
			if is_nan(value):
				continue
			low = minf(low, value)
			high = maxf(high, value)
	if low == INF:
		low = 0.0
		high = 1.0
	if include_zero:
		low = minf(low, 0.0)
		high = maxf(high, 0.0)
	if high <= low:
		low -= 1.0
		high += 1.0
	return Vector2(low, high)


## The pixel row for `value` on a scale of `low` to `high` drawn in `plot`:
## `high` at the top edge, `low` at the bottom one.
static func y_for(value: float, scale: Vector2, plot: Rect2i) -> int:
	var fraction: float = (value - scale.x) / (scale.y - scale.x)
	return plot.position.y + plot.size.y - roundi(fraction * float(plot.size.y))


## How wide each year's slot is, in whole pixels.
static func slot_width(count: int, plot: Rect2i) -> int:
	if count <= 0:
		return plot.size.x
	@warning_ignore("integer_division")
	return maxi(1, plot.size.x / count)


## The middle of slot `index` of `count`, in pixels.
static func slot_centre(index: int, count: int, plot: Rect2i) -> int:
	var width: int = slot_width(count, plot)
	@warning_ignore("integer_division")
	return plot.position.x + index * width + width / 2


## Which slot an x position falls in, or -1 outside the plot. For tooltips.
static func slot_at(x: float, count: int, plot: Rect2i) -> int:
	if count <= 0 or x < plot.position.x:
		return -1
	@warning_ignore("integer_division")
	var index: int = int(x - plot.position.x) / slot_width(count, plot)
	if index >= count:
		return -1
	return index


## A candle's body from `open` to `close` in slot `index`: two thirds of the
## slot wide, at least one pixel tall so a year that did not move still shows.
static func candle_rect(index: int, count: int, open: float, close: float, scale: Vector2, plot: Rect2i) -> Rect2i:
	var width: int = slot_width(count, plot)
	@warning_ignore("integer_division")
	var body: int = clampi(width * 2 / 3, 1, width)
	@warning_ignore("integer_division")
	var left: int = slot_centre(index, count, plot) - body / 2
	var top: int = mini(y_for(open, scale, plot), y_for(close, scale, plot))
	var bottom: int = maxi(y_for(open, scale, plot), y_for(close, scale, plot))
	return Rect2i(left, top, body, maxi(1, bottom - top))


## Bar `which` of `of_count` side by side in slot `index`, from zero to
## `value`. Together the bars take two thirds of the slot.
static func bar_rect(index: int, count: int, which: int, of_count: int, value: float, scale: Vector2, plot: Rect2i) -> Rect2i:
	var width: int = slot_width(count, plot)
	@warning_ignore("integer_division")
	var group: int = clampi(width * 2 / 3, of_count, width)
	@warning_ignore("integer_division")
	var bar: int = maxi(1, group / of_count)
	@warning_ignore("integer_division")
	var left: int = slot_centre(index, count, plot) - group / 2 + which * bar
	var zero: int = y_for(0.0, scale, plot)
	var end: int = y_for(value, scale, plot)
	return Rect2i(left, mini(zero, end), bar, maxi(1, absi(end - zero)))


## How many slots fit in `plot` with a caption of `caption_chars` under every
## one, at least 1.
static func slots_that_fit(caption_chars: int, plot: Rect2i) -> int:
	@warning_ignore("integer_division")
	return maxi(1, plot.size.x / ((caption_chars + 1) * CELL_WIDTH))


## Every how many years a caption is written, so captions `caption_chars`
## long never touch: 1 when they all fit, 2 for every other year, and so on.
static func caption_step(count: int, caption_chars: int, plot: Rect2i) -> int:
	var needed: int = (caption_chars + 1) * CELL_WIDTH
	var width: int = slot_width(count, plot)
	@warning_ignore("integer_division")
	return maxi(1, (needed + width - 1) / width)


## A scale label in at most `LABEL_CHARS` characters: whole numbers from 100
## up, thousands as "12k", one decimal from 10, two below - and a value that is
## already whole, a price of 8, written as one. From a million up, millions,
## billions and so on, "1.9M" while that fits and "-12M" when it does not
## (decisions.md D458): in thousands, 10,612,000 was "10612k", and the axis cut
## off the "k".
static func label(value: float) -> String:
	var size: float = absf(value)
	if value == roundf(value) and size < 10000.0:
		return str(roundi(value))
	if roundi(size / 1000.0) >= 1000:
		return _large_label(value)
	if size >= 10000.0:
		return "%dk" % roundi(value / 1000.0)
	if size >= 100.0:
		return str(roundi(value))
	if size >= 10.0:
		return "%.1f" % value
	return "%.2f" % value


## The label of a value that rounds to a million or more either way. At the
## most money there can be (`MoneyRules.CEILING`) it is "4000Q".
static func _large_label(value: float) -> String:
	var units: PackedStringArray = ["M", "B", "T", "Q"]
	var size: float = value / 1000000.0
	var unit: int = 0
	while unit < units.size() - 1 and absi(roundi(size)) >= 1000:
		size /= 1000.0
		unit += 1
	var text: String = "%.1f%s" % [size, units[unit]]
	if text.length() <= LABEL_CHARS:
		return text
	return "%d%s" % [roundi(size), units[unit]]
