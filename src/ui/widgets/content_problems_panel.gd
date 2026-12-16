class_name ContentProblemsPanel
extends Control
## NEWS AND CHAT PROBLEMS: every news and chat line with a mistake in it, shown
## over a match as it starts, in development builds only (decisions.md D440).
##
## A match leaves such a line out rather than refusing to start, so without
## this a mistake would go unseen. `Main` decides when to show it; the words
## are the content checker's own (`ContentLibrary.line_problems`).
##
## Laid out as `MarginSalePanel` is: the list scrolls when it is longer than
## the screen has room for, and Close stays in view.


@onready var _problems: Label = %Problems
@onready var _dialog: PanelContainer = %Dialog
@onready var _scroll: FittedScroll = %Scroll
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	_close_button.pressed.connect(hide_panel)
	_scroll.setup(_dialog, self)
	visible = false


func show_problems(problems: Array[String]) -> void:
	# A blank line between them: most take two lines or more.
	_problems.text = "\n\n".join(problems)
	visible = true
	_scroll.fit_soon()
	_close_button.grab_focus()


func hide_panel() -> void:
	visible = false


## Escape closes it, as it closes every overlay, and goes no further.
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_ESCAPE:
		return
	accept_event()
	hide_panel()


# ------------------------------------------------------------------- for tests

func problems_text() -> String:
	return _problems.text


func scroll() -> FittedScroll:
	return _scroll


func close_button() -> Button:
	return _close_button
