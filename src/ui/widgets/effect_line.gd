class_name EffectLine
extends HBoxContainer
## The top strip's one line of what the year's events did, each effect in the
## color of its own direction (decisions.md D398).
##
## The line can hold several effects: the market news', then each short
## squeeze's. It used to be one `Label` in the first effect's color, so a
## squeeze that rose showed red after news that fell. A `Label` has one color,
## so each effect is its own `Label`, side by side with no gap between them.
##
## **The line is still one line, cut with an ellipsis when it is too long.**
## Every part but the last is given exactly the width of its words. The first
## part that does not fit takes the room that is left and is cut there, and
## the parts after it are hidden.
##
## The first part is the `Label` the scene defines as this node's only child.
## The others are made here as copies of its settings.


## What goes between two effects. It belongs to the effect before it.
const SEPARATOR: String = "; "

var _texts: PackedStringArray = []


func _ready() -> void:
	resized.connect(_fit)


## One line in the Theme's ordinary color: for "nothing happened".
func show_plain(text: String) -> void:
	_show([text] as PackedStringArray)
	_part(0).remove_theme_color_override("font_color")


## The effects in `texts`, each colored by the change at its place.
func show_parts(texts: PackedStringArray, changes: PackedInt32Array) -> void:
	_show(texts)
	for index: int in texts.size():
		_part(index).add_theme_color_override("font_color", Palette.for_change(changes[index]))


## The whole line as written, whatever is cut on screen.
func line_text() -> String:
	return SEPARATOR.join(_texts)


## How many effects the line holds.
func part_count() -> int:
	return _texts.size()


## The color of the effect at `index`. For tests.
func part_color(index: int) -> Color:
	return _part(index).get_theme_color("font_color")


func _show(texts: PackedStringArray) -> void:
	_texts = texts
	while get_child_count() < texts.size():
		var label: Label = Label.new()
		label.text_overrun_behavior = _part(0).text_overrun_behavior
		label.mouse_filter = _part(0).mouse_filter
		add_child(label)
	for index: int in get_child_count():
		var shown: String = ""
		if index < texts.size():
			shown = texts[index]
			if index < texts.size() - 1:
				shown += SEPARATOR
		_part(index).text = shown
	_fit()


func _part(index: int) -> Label:
	return get_child(index) as Label


## Gives each part its width. Before the line has a width of its own, every
## part is taken to fit.
func _fit() -> void:
	var room: float = INF
	if size.x > 0.0:
		room = size.x
	var cut: bool = false
	for index: int in get_child_count():
		var label: Label = _part(index)
		var is_last: bool = index == _texts.size() - 1
		label.visible = index < _texts.size() and not cut
		if not label.visible:
			continue
		var width: float = _width_of(label)
		if is_last or width > room:
			label.custom_minimum_size.x = 0.0
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cut = true
		else:
			label.custom_minimum_size.x = width
			label.size_flags_horizontal = Control.SIZE_FILL
			room -= width


func _width_of(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	return ceilf(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x)
