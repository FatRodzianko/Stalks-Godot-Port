class_name MusicTrackRow
extends HBoxContainer
## One track in the MUSIC tab's list: a symbol for the current track, the file
## name, and its length (docs/music-player-plan.md §3.4, decisions.md D291).
##
## **Double-click plays it; drag reorders.** Both use Godot's own machinery:
## a double-click is a mouse event with `double_click` set, and a drag is
## `_get_drag_data` on the row it starts from and `_drop_data` on the row it
## lands on. The row knows nothing of the list's order or the network: it says
## what happened and the tab works out the move.
##
## **Where a drop lands** is above or below the row under the pointer,
## whichever half it is in. While a drag is over the row, a 1 px line in the
## accent color is drawn on that edge.
##
## **The name scrolls on hover** when it is too long for the row (the owner,
## 2026-12-01): it is a `MarqueeLabel`, which passes clicks through, so the
## double-click and the drag still reach the row.


## The player double-clicked this row.
signal play_requested(track_id: StringName)

## A row was dropped on this one: `dragged_id` should go just above it, or just
## below it when `below`.
signal dropped_on(dragged_id: StringName, target_id: StringName, below: bool)


## What a drag from a row carries, so a drop can tell it from anything else
## dragged in the game.
const DRAG_KEY: String = "music_track"


var _track_id: StringName = &""

## Where a drag hovering over this row would land: -1 above, 1 below, 0 none.
var _drop_edge: int = 0

@onready var _icon: TextureRect = %Icon
@onready var _name: MarqueeLabel = %Name
@onready var _length: Label = %Length


func _ready() -> void:
	gui_input.connect(_on_gui_input)
	mouse_exited.connect(_clear_drop_edge)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_clear_drop_edge()


## What this row shows. `marker` is the symbol for the current track: PLAY or
## PAUSE, or -1 for none.
func show_track(track_id: StringName, length_msec: int, marker: int) -> void:
	_track_id = track_id
	_name.set_full_text(String(track_id))
	_length.text = SoundtrackCatalog.format_time(length_msec)
	if marker < 0:
		_icon.texture = null
		_name.theme_type_variation = &""
	else:
		_icon.texture = MusicIcon.texture(marker as MusicIcon.Shape, Palette.ACCENT)
		_name.theme_type_variation = &"Bull"


func track_id() -> StringName:
	return _track_id


## The name's label. For tests.
func name_label() -> MarqueeLabel:
	return _name


## The symbol's rect. For tests.
func marker() -> TextureRect:
	return _icon


## -1 above, 1 below, 0 when no drag is over the row. For tests.
func drop_edge() -> int:
	return _drop_edge


# --------------------------------------------------------------- drag and drop

func _get_drag_data(_at_position: Vector2) -> Variant:
	var preview: PanelContainer = PanelContainer.new()
	preview.theme_type_variation = &"PopoverBox"
	var label: Label = Label.new()
	label.text = String(_track_id)
	preview.add_child(label)
	set_drag_preview(preview)
	modulate.a = 0.35
	return {DRAG_KEY: String(_track_id)}


func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not _is_track(data):
		return false
	var edge: int = 1 if at_position.y >= size.y / 2.0 else -1
	if edge != _drop_edge:
		_drop_edge = edge
		queue_redraw()
	return true


func _drop_data(at_position: Vector2, data: Variant) -> void:
	if not _is_track(data):
		return
	var dragged: StringName = StringName((data as Dictionary)[DRAG_KEY])
	_clear_drop_edge()
	dropped_on.emit(dragged, _track_id, at_position.y >= size.y / 2.0)


func _draw() -> void:
	if _drop_edge == 0:
		return
	var y: float = 0.0
	if _drop_edge > 0:
		y = size.y - 1.0
	draw_rect(Rect2(0.0, y, size.x, 1.0), Palette.ACCENT)


# ----------------------------------------------------------------- internals

func _on_gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.pressed and click.double_click:
		play_requested.emit(_track_id)
		accept_event()


func _clear_drop_edge() -> void:
	modulate.a = 1.0
	if _drop_edge != 0:
		_drop_edge = 0
		queue_redraw()


static func _is_track(data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).has(DRAG_KEY)
