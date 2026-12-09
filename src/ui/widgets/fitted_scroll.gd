class_name FittedScroll
extends ScrollContainer
## A scrolling part of a dialog that is as tall as what it holds, until the
## screen has no more room, and scrolls from there (decisions.md D376).
##
## A `ScrollContainer` asks for no height of its own, so left alone it would
## show nothing. The dialog that owns one calls `fit` whenever it shows new
## content, and again one layout later (`fit_soon`), because wrapped text only
## knows its height once it has been laid out at its width.
##
## The news panel did this first (D342), with its own copy of the sum until
## D379; the margin dialogs needed it next: the wipe-out report, what a margin
## call sold, and the ARE YOU SURE? question. All four use this now.
##
## It holds one child, as every `ScrollContainer` does.

## Pixels kept clear above and below the dialog, as the news panel keeps.
const SCREEN_MARGIN: int = 8

## The dialog this is part of, and the full-screen overlay the dialog is
## centered in: what `fit` measures against.
var _dialog: Control
var _screen: Control


## Says which dialog this is part of and which overlay that is centered in.
## Call once, from the dialog's `_ready`.
func setup(dialog: Control, screen: Control) -> void:
	_dialog = dialog
	_screen = screen
	_screen.resized.connect(fit)
	# Wrapped text changes height when it is given its width, which is after
	# the first fit; its container says so, and this fits again.
	_content().minimum_size_changed.connect(fit)
	# The same goes for the rest of the dialog: a wrapped question above this
	# changes the room that is left when it is laid out.
	_dialog.minimum_size_changed.connect(fit)


## Makes this as tall as its content, or as tall as the screen leaves room
## for if that is less.
func fit() -> void:
	if _dialog == null or not _screen.visible or get_child_count() == 0:
		return
	var content: Vector2 = _content().get_combined_minimum_size()
	var others: float = _dialog.get_combined_minimum_size().y - custom_minimum_size.y
	var room: float = maxf(_screen.size.y - others - SCREEN_MARGIN * 2, 0.0)
	var height: float = minf(content.y, room)
	if height != custom_minimum_size.y:
		custom_minimum_size.y = height


## Fits now and again after the next layout. Starts from the top.
func fit_soon() -> void:
	scroll_vertical = 0
	fit()
	fit.call_deferred()


## Whether the content is taller than the room it has. For tests.
func is_scrolling() -> bool:
	if get_child_count() == 0:
		return false
	return _content().get_combined_minimum_size().y > custom_minimum_size.y


func _content() -> Control:
	for child: Node in get_children():
		var control: Control = child as Control
		if control != null and not (control is ScrollBar):
			return control
	return null
