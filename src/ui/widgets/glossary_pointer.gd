class_name GlossaryPointer
extends Control
## The "?" beside the pointer over a glossary term (decisions.md D416).
##
## It covers the whole game and takes no clicks. Each frame it asks which
## control the pointer is over, reads that control's tooltip and asks
## `GlossaryLinks` whether the glossary has the term. If so it shows a "?" by
## the pointer, and a right-click says which term was asked for. It opens
## nothing itself: the screen host does.
##
## **Why one watcher and not a signal from every label.** Tooltips are set at
## over a hundred places in some thirty files. Asking Godot what is under the
## pointer needs none of them changed, and a tooltip added later is linked by
## one line in `GlossaryLinks`.
##
## **The mark is the one thing here placed by coordinates.** It follows the
## pointer, which no container can do. It is kept on whole pixels and inside
## the screen.


## A right-click on a term the glossary has. `term` is its heading there.
signal term_requested(term: String)


## Where the mark sits from the pointer's tip, in whole pixels: right of it and
## above, clear of the tooltip, which opens below.
const MARK_OFFSET: Vector2 = Vector2(9, -11)

@onready var _mark: Label = %Mark

var _at: Vector2 = Vector2.ZERO
var _term: String = ""
var _asked: bool = false


func _ready() -> void:
	_mark.visible = false


func _input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_at = motion.position
		_asked = false
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	if _term.is_empty():
		return
	# Not marked as handled: the click goes on to the control, which is what
	# makes Godot put its tooltip away.
	_asked = true
	term_requested.emit(_term)


func _process(_delta: float) -> void:
	_term = _term_under_the_pointer()
	# Gone once the glossary has been asked for, until the pointer next moves.
	_mark.visible = not _term.is_empty() and not _asked
	if _mark.visible:
		_mark.position = _mark_position(_at, _mark.size, size)


## The term whose "?" is showing, or "". For tests and the shot tool.
func term() -> String:
	return _term


## Where the mark goes for a pointer at `at`: up and to the right of it, on
## whole pixels, and moved back inside a screen of `screen` if it would leave.
static func _mark_position(at: Vector2, mark: Vector2, screen: Vector2) -> Vector2:
	var wanted: Vector2 = (at + MARK_OFFSET).round()
	var limit: Vector2 = (screen - mark).max(Vector2.ZERO)
	return wanted.clamp(Vector2.ZERO, limit)


func _term_under_the_pointer() -> String:
	return term_at(get_viewport().gui_get_hovered_control(), _at)


## The glossary term for `hovered` with the pointer at `at` (in the game's own
## coordinates), or "". Godot shows the tooltip of the control under the
## pointer, or of the nearest parent that has one. This walks the same way.
static func term_at(hovered: Control, at: Vector2) -> String:
	var control: Control = hovered
	while control != null:
		var local: Vector2 = control.get_global_transform().affine_inverse() * at
		var tooltip: String = control.get_tooltip(local)
		if not tooltip.is_empty():
			return GlossaryLinks.term_for(tooltip)
		control = control.get_parent() as Control
	return ""
