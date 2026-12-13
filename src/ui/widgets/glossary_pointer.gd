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
## **The mark is a bare "?" in the game's font** (decisions.md D420). A box
## round it (D417) and Windows' help cursor (D419) were both tried and
## rejected by the owner. It can land on the text under the pointer.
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


## The system arrow's width, in the screen's own pixels. The mark starts just
## right of it. Windows' standard arrow; a larger pointer set in Windows will
## overlap the mark.
const POINTER_SCREEN_WIDTH: float = 12.0

## The gap between the arrow and the mark, in the game's pixels.
const MARK_GAP: int = 1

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
	# With the tooltip, not before it: the tooltip is what says the thing under
	# the pointer is a term. Gone once the glossary has been asked for, until
	# the pointer next moves.
	var wanted: bool = not _term.is_empty() and not _asked and _a_tooltip_is_showing()
	# Placed once, when it appears, and then left where it is, as the tooltip
	# is. Following the pointer looked choppy: the mark moves in the game's
	# pixels and a frame late, the arrow in the monitor's and at once (D421).
	if wanted and not _mark.visible:
		_mark.position = _mark_position(_at, _mark.size, size, _screen_pixels_per_pixel())
	_mark.visible = wanted


## The term whose "?" is showing, or "". For tests and the shot tool.
func term() -> String:
	return _term


## Where the mark goes for a pointer at `at`: beside the arrow, standing on
## the tooltip like a tab, on whole pixels, and moved back inside a screen of `screen` if it would leave.
## `enlargement` is how many of the monitor's pixels one of the game's covers,
## since the arrow is drawn by Windows and does not grow with the game.
static func _mark_position(
	at: Vector2, mark: Vector2, screen: Vector2, enlargement: float
) -> Vector2:
	var arrow: float = ceilf(POINTER_SCREEN_WIDTH / maxf(enlargement, 1.0))
	# Its foot rests on the tooltip's top edge, which is this far below the tip.
	var drop: Vector2 = ProjectSettings.get_setting("display/mouse_cursor/tooltip_position_offset")
	var wanted: Vector2 = (at + Vector2(arrow + MARK_GAP, drop.y - mark.y)).round()
	var limit: Vector2 = (screen - mark).max(Vector2.ZERO)
	return wanted.clamp(Vector2.ZERO, limit)


## How much the game's picture is enlarged on the monitor (`Stage` does it).
func _screen_pixels_per_pixel() -> float:
	return get_viewport().get_screen_transform().get_scale().x


## Godot shows a tooltip in a small window of its own inside the game's
## picture, styled `TooltipPanel`. There is no question to ask Godot directly.
func _a_tooltip_is_showing() -> bool:
	for window: Window in get_viewport().get_embedded_subwindows():
		if window.visible and window.theme_type_variation == &"TooltipPanel":
			return true
	return false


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
