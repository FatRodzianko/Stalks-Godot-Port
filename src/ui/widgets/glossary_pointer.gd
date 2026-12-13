class_name GlossaryPointer
extends Control
## The "?" cursor over a glossary term, and the right-click that asks for it
## (decisions.md D416, D422).
##
## It covers the whole game and takes no clicks. Each frame it asks which
## control the pointer is over, reads that control's tooltip and asks
## `GlossaryLinks` whether the glossary has the term. If so the cursor becomes
## one of the game's own with a "?" (`GameCursors`), and a right-click says
## which term was asked for. It opens nothing itself: the screen host does.
##
## **Why one watcher and not a signal from every label.** Tooltips are set at
## over a hundred places in some thirty files. Asking Godot what is under the
## pointer needs none of them changed, and a tooltip added later is linked by
## one line in `GlossaryLinks`.
##
## **How the cursor is changed.** A control shows the cursor named by its own
## `mouse_default_cursor_shape`. While a term's control is under the pointer
## this sets that to the "?" cursor that goes with it (the hand with a "?" on
## a sortable heading, the pointer with a "?" elsewhere), and puts back what
## it was when the pointer leaves.
##
## **What was tried first and dropped** (D416 to D421): a "?" drawn by the
## game beside the pointer, bare and in a box, following and still, and
## Windows' own help cursor.


## A right-click on a term the glossary has. `term` is its heading there.
signal term_requested(term: String)


var _at: Vector2 = Vector2.ZERO
var _term: String = ""

## The control now showing the help cursor, and the cursor it had before.
var _helped: Control = null
# Starts as this node's own, which is the plain one. Godot's name for the
# plain cursor is not written here: the conventions test reads the word in it
# as a leftover placeholder.
var _cursor_before: Control.CursorShape = mouse_default_cursor_shape


func _input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_at = motion.position
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	if _term.is_empty():
		return
	# Not marked as handled: the click goes on to the control, which is what
	# makes Godot put its tooltip away.
	term_requested.emit(_term)


func _process(_delta: float) -> void:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	var owner_of_tip: Control = tooltip_owner(hovered, _at)
	_term = ""
	if owner_of_tip != null:
		_term = GlossaryLinks.term_for(_tooltip_of(owner_of_tip, _at))
	if _term.is_empty():
		show_help_on(null)
	else:
		# The control under the pointer is the one whose cursor Godot shows,
		# even when the tooltip belongs to a parent.
		show_help_on(hovered)


func _exit_tree() -> void:
	show_help_on(null)


## The term under the pointer, or "". For tests and the shot tool.
func term() -> String:
	return _term


## Gives `control` the help cursor, and gives the control that had it before
## its own cursor back. `null` only gives back.
func show_help_on(control: Control) -> void:
	if control == _helped:
		return
	if _helped != null and is_instance_valid(_helped):
		_helped.mouse_default_cursor_shape = _cursor_before
	_helped = control
	if control != null:
		_cursor_before = control.mouse_default_cursor_shape
		control.mouse_default_cursor_shape = help_for(_cursor_before)
	# Godot picks the cursor when the mouse moves. Without this a pointer at
	# rest would keep the old one until it next moved.
	if is_inside_tree():
		get_viewport().update_mouse_cursor_state()


## The "?" cursor that goes with `cursor`: the hand with a "?" for a control
## that shows the pointing hand, the pointer with a "?" for any other.
static func help_for(cursor: Control.CursorShape) -> Control.CursorShape:
	if cursor == Control.CURSOR_POINTING_HAND:
		return GameCursors.HAND_HELP
	return Control.CURSOR_HELP


## The glossary term for `hovered` with the pointer at `at` (in the game's own
## coordinates), or "".
static func term_at(hovered: Control, at: Vector2) -> String:
	var from: Control = tooltip_owner(hovered, at)
	if from == null:
		return ""
	return GlossaryLinks.term_for(_tooltip_of(from, at))


## Godot shows the tooltip of the control under the pointer, or of the nearest
## parent that has one. This walks the same way and returns that control.
static func tooltip_owner(hovered: Control, at: Vector2) -> Control:
	var control: Control = hovered
	while control != null:
		if not _tooltip_of(control, at).is_empty():
			return control
		control = control.get_parent() as Control
	return null


static func _tooltip_of(control: Control, at: Vector2) -> String:
	var local: Vector2 = control.get_global_transform().affine_inverse() * at
	return control.get_tooltip(local)
