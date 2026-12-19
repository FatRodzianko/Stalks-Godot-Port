class_name NewsEffectLine
extends ChatterLine
## One line saying what the year's news did, "Seed Genes fell by 5", in the
## color of its direction, with **the company's name a link**: underlined, and
## a click asks for that company's page (decisions.md D444). On the Market
## tab's THIS YEAR'S NEWS and in the news panel.
##
## It is a `ChatterLine` in the `WhisperRich` style, which has a `Label`'s font,
## size and line gap and no padding, so it stands exactly where the `Label` it
## replaced stood. The link comes with the words, as markup built from the
## company's id (`YearEventText.effect_markup`); no name is searched for here.
##
## **A click beside the name is not this line's.** The news panel closes on a
## click anywhere, so only a click on the name may stop here. Everything else
## goes on to whatever is behind.


func _init() -> void:
	super()
	theme_type_variation = &"WhisperRich"
	gui_input.connect(_on_gui_input)


## Shows `markup`, colored by the direction of `change`. Empty hides the line.
func show_effect(markup: String, change: int) -> void:
	add_theme_color_override(&"default_color", Palette.for_change(change))
	_show_markup(markup)


## Shows `words` as they are, with no link, in the ordinary color.
func show_plain(words: String) -> void:
	remove_theme_color_override(&"default_color")
	_show_markup(escaped(words))


## The color the line is drawn in. For tests.
func line_color() -> Color:
	return get_theme_color(&"default_color")


func _show_markup(markup: String) -> void:
	text = markup
	visible = not markup.is_empty()
	_queue_fit()


## Keeps a mouse event to itself only over the link. Asked of the cursor, which
## Godot turns into a hand over a link and nowhere else: its
## `meta_hover_started` also fires on the blank space beside a centered line.
func _on_gui_input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse == null:
		return
	mouse_filter = Control.MOUSE_FILTER_PASS
	if get_cursor_shape(mouse.position) != mouse_default_cursor_shape:
		mouse_filter = Control.MOUSE_FILTER_STOP
