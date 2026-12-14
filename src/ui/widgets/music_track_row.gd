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


## The list's columns, in characters, which the tab's heading line shares
## (decisions.md D371): the current track's symbol, the name taking what is
## left (0), and the length.
const ICON_CHARS: int = 2
const LENGTH_CHARS: int = 8
const WIDTHS: Array[int] = [ICON_CHARS, 0, LENGTH_CHARS]

## The current track's symbol, in pixels (`MusicIcon`'s textures).
const ICON_WIDTH: int = 9

## Where the play mark's triangle starts in its 7 pixel wide texture. The
## texture sits 1 pixel into the 12 pixel column, so the triangle, 3 wide,
## takes columns 5 to 7 of it: 5 pixels before, 4 after. The spare pixel is
## on the side of its flat back, where a triangle's weight is.
const PLAY_MARK_LEFT: int = 4

## The play mark's texture is 8 pixels high, the height of a capital letter,
## and its triangle, 5 high, starts 2 down: 2 clear rows above it and 1 below.
## 8 and not `MusicIcon`'s 7, because the symbol's rect is a line of text, 12
## high, and a texture is centered in it: 7 leaves 2.5 pixels above, half a
## pixel off the grid, which is what made the old mark's slanted edges come
## out dim and uneven. 8 leaves 2, and the texture lies on the capitals.
const PLAY_MARK_HEIGHT: int = 8
const PLAY_MARK_TOP: int = 2

## What a drag from a row carries, so a drop can tell it from anything else
## dragged in the game.
const DRAG_KEY: String = "music_track"


var _track_id: StringName = &""

## Where a drag hovering over this row would land: -1 above, 1 below, 0 none.
var _drop_edge: int = 0

## Where this row stands in the list, from 0: every other line is striped.
var _position: int = 0

## The mouse is on this row: it lights, as a clickable table line does (D427).
var _hovered: bool = false

## The paused track's mark: the owner's sprite, 8 high for the reason the
## play mark is (`PLAY_MARK_HEIGHT`), in the accent color (D431).
const PAUSE_MARK: Texture2D = preload("res://assets/sprites/ui/music-player/pause_track-list.png")

static var _play_mark: ImageTexture = null
static var _pause_mark: ImageTexture = null

@onready var _icon: TextureRect = %Icon
@onready var _name: MarqueeLabel = %Name
@onready var _length: Label = %Length
@onready var _start_padding: Control = %StartPadding
@onready var _icon_gap: Control = %IconGap
@onready var _end_padding: Control = %EndPadding


## The row is drawn as a table line (`CellRow.show_as_line`): the same padding
## each side, a rule under it, a stripe behind every other one. It is not a
## `CellRow` because it is dragged and dropped, so it lays out the same
## columns itself and draws the Theme's line style behind them.
func _ready() -> void:
	var line: StyleBox = get_theme_stylebox(&"panel", CellRow.LINE)
	var text_height: float = _length.get_combined_minimum_size().y
	_start_padding.custom_minimum_size.x = CellRow.ROW_PADDING
	# The symbol is drawn as it is, ICON_WIDTH wide; the rest of its column is
	# the gap before the name.
	_icon.custom_minimum_size = Vector2(ICON_WIDTH, text_height)
	_icon_gap.custom_minimum_size.x = ICON_CHARS * CellRow.CELL_WIDTH - ICON_WIDTH
	_length.custom_minimum_size.x = LENGTH_CHARS * CellRow.CELL_WIDTH
	_end_padding.custom_minimum_size.x = CellRow.ROW_PADDING
	custom_minimum_size.y = text_height + line.get_margin(SIDE_BOTTOM)
	gui_input.connect(_on_gui_input)
	mouse_exited.connect(_clear_drop_edge)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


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
		if marker == MusicIcon.Shape.PLAY:
			_icon.texture = play_mark()
		else:
			_icon.texture = pause_mark()
		_name.theme_type_variation = &"Bull"


## The playing track's mark: the small triangle the holdings list and the
## sort mark use (`SortMark.TEXTURE`, the owner's sprite), turned a quarter
## turn to point right, in the accent color (decisions.md D430). The file is
## not changed: each of its pixels is copied, turned, when the game first
## needs the mark. A quarter turn moves whole pixels, so nothing is blurred.
## Pointing up the triangle is 5 wide and 3 high; turned, 3 wide and 5 high.
static func play_mark() -> ImageTexture:
	if _play_mark == null:
		var sprite: Image = SortMark.TEXTURE.get_image()
		var bottom: int = sprite.get_used_rect().end.y - 1
		var left: int = sprite.get_used_rect().position.x
		var image: Image = Image.create_empty(MusicIcon.SIZE, PLAY_MARK_HEIGHT, false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		for y: int in sprite.get_height():
			for x: int in sprite.get_width():
				if sprite.get_pixel(x, y).a > 0.0:
					# The sprite's bottom row becomes the mark's left column
					# and its top row the point, at the right.
					image.set_pixel(PLAY_MARK_LEFT + bottom - y, PLAY_MARK_TOP + x - left, Palette.ACCENT)
		_play_mark = ImageTexture.create_from_image(image)
	return _play_mark


static func pause_mark() -> ImageTexture:
	if _pause_mark == null:
		_pause_mark = MusicIcon.tinted(PAUSE_MARK.get_image(), Palette.ACCENT)
	return _pause_mark


func track_id() -> StringName:
	return _track_id


## Where the row stands in the list, from 0, so every other one is striped.
func set_position_in_list(position: int) -> void:
	if position != _position:
		_position = position
		queue_redraw()


func is_striped() -> bool:
	return _position % 2 == 1


## Whether the row is lit because the mouse is on it. For tests.
func is_lit() -> bool:
	return _hovered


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
	var style: StringName = CellRow.LINE
	if is_striped():
		style = CellRow.LINE_STRIPE
	if _hovered:
		style = CellRow.HOVER_LOOKS[style]
	draw_style_box(get_theme_stylebox(&"panel", style), Rect2(Vector2.ZERO, size))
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


func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	queue_redraw()


func _clear_drop_edge() -> void:
	modulate.a = 1.0
	if _drop_edge != 0:
		_drop_edge = 0
		queue_redraw()


static func _is_track(data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).has(DRAG_KEY)
