class_name ColoredLines
extends VBoxContainer
## Lines of text one under another, each in the color of its own direction:
## green for a rise, red for a fall.
##
## Made for what a year's short squeezes did. A squeeze that fires rises, one
## that ends falls, and one that holds drifts either way, so one block of text
## in one color said the wrong thing about some of its lines (decisions.md
## D398). So each line is its own `NewsEffectLine`, whose company is a link
## (D444).
##
## The container keeps the Theme's ordinary spacing, which is the spacing
## between the lines of one wrapped `Label`, so a line here sits where it sat
## when the lines were one block.


## A company named in a line was clicked.
signal company_requested(stalk_id: StringName)


## True to center each line, as the news panel does.
@export var centered: bool = false


## Shows `markups` (`YearEventText.squeeze_markups`), the line at each place
## colored by the change at that place. No lines hides the whole of it.
func show_lines(markups: PackedStringArray, changes: PackedInt32Array) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for index: int in markups.size():
		var line: NewsEffectLine = NewsEffectLine.new()
		if centered:
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.company_requested.connect(_on_line_company_requested)
		add_child(line)
		line.show_effect(markups[index], changes[index])
	visible = not markups.is_empty()


## The lines as shown, top to bottom. For tests.
func lines_text() -> PackedStringArray:
	var out: PackedStringArray = []
	for child: Node in get_children():
		out.append((child as NewsEffectLine).words())
	return out


## The color of the line at `index`. For tests.
func line_color(index: int) -> Color:
	return line_at(index).line_color()


## The line at `index`. For tests.
func line_at(index: int) -> NewsEffectLine:
	return get_child(index) as NewsEffectLine


func _on_line_company_requested(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)
