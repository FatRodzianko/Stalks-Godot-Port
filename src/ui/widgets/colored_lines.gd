class_name ColoredLines
extends VBoxContainer
## Lines of text one under another, each in the color of its own direction:
## green for a rise, red for a fall.
##
## Made for what a year's short squeezes did. A squeeze that fires rises, one
## that ends falls, and one that holds drifts either way, so one block of text
## in one color said the wrong thing about some of its lines (decisions.md
## D398). A `Label` has one color, so each line is its own.
##
## The container keeps the Theme's ordinary spacing, which is the spacing
## between the lines of one wrapped `Label`, so a line here sits where it sat
## when the lines were one block.


## True to center each line, as the news panel does.
@export var centered: bool = false


## Shows `texts`, the line at each place colored by the change at that place.
## No lines hides the whole of it.
func show_lines(texts: PackedStringArray, changes: PackedInt32Array) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for index: int in texts.size():
		var label: Label = Label.new()
		label.text = texts[index]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if centered:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Palette.for_change(changes[index]))
		add_child(label)
	visible = not texts.is_empty()


## The lines as shown, top to bottom. For tests.
func lines_text() -> PackedStringArray:
	var out: PackedStringArray = []
	for child: Node in get_children():
		out.append((child as Label).text)
	return out


## The color of the line at `index`. For tests.
func line_color(index: int) -> Color:
	return (get_child(index) as Label).get_theme_color("font_color")
