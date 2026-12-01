class_name RoomMembersPanel
extends Control
## Who is in a chat room: a small box pinned to the top right corner of the
## room's lines, under its MEMBERS button (decisions.md D281-D283, the owner's
## mockups of 2026-12-01).
##
## The members, the creator marked "Admin" and nobody else marked. Only the
## creator invites and removes (D279), so only the creator sees KICK beside
## each other member and, under a line, the players outside the room with
## INVITE beside each. KICK, INVITE and CLOSE are made one width, the widest
## of them, so they line up. Leaving is on the room's bar, not here.
##
## **A widget over the screen, like `RoomMenu`.** The root covers the whole
## screen with an invisible catcher: a click anywhere outside the box closes
## it, and that includes the MEMBERS button, which therefore opens and closes
## it. CLOSE closes it too. While open it follows the corner it is pinned
## to, so it stays put when the layout moves. Redrawn whenever the room changes.
## Knows nothing about sessions; it says what was pressed.


signal invite_chosen(room_id: StringName, player_id: StringName)
signal kick_chosen(room_id: StringName, player_id: StringName)
## Closed by CLOSE or a click outside it.
signal closed


## The buttons' words, the plan's, kept by the owner (Q7).
const INVITE_CAPTION: String = "INVITE"
const KICK_CAPTION: String = "KICK"

## The faint word after the creator's name, the owner's (2026-12-01).
const ADMIN_MARK: String = "Admin"

const RowScene: PackedScene = preload("res://src/ui/widgets/room_member_row.tscn")


var _room_id: StringName = &""
## What the box is pinned to: their top right corners meet.
var _anchor: Control = null

@onready var _box: PanelContainer = %Box
@onready var _members: VBoxContainer = %Members
@onready var _rule: HSeparator = %Rule
@onready var _others: VBoxContainer = %Others
@onready var _refusal: Label = %Refusal
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	hide()
	set_process(false)
	gui_input.connect(_on_gui_input)
	_close_button.pressed.connect(_on_close_button_pressed)


## Draws `room` for the player `local_id`, pinned to `anchor`'s top right
## corner. `players`
## is everybody in the match, in roster order, for the names and the list of
## those outside the room.
func show_room(
	room: ChatRooms.Room, players: Array[PlayerState], local_id: StringName, anchor: Control
) -> void:
	if room.id != _room_id:
		_room_id = room.id
		show_refusal("")
	_anchor = anchor
	var runs_it: bool = room.creator_id == local_id
	var names: Dictionary[StringName, String] = {}
	for player: PlayerState in players:
		names[player.id] = player.display_name
	_clear(_members)
	_clear(_others)
	for member_id: StringName in room.members:
		var mark: String = ADMIN_MARK if member_id == room.creator_id else ""
		var action: String = ""
		if runs_it and member_id != local_id:
			action = KICK_CAPTION
		_add_row(_members, member_id, names.get(member_id, "?"), mark, action)
	if runs_it:
		for player: PlayerState in players:
			if not room.members.has(player.id):
				_add_row(_others, player.id, player.display_name, "", INVITE_CAPTION)
	_rule.visible = _others.get_child_count() > 0
	_others.visible = _rule.visible
	_even_out_buttons()
	show()
	set_process(true)
	_place()


func close() -> void:
	if visible:
		hide()
		set_process(false)
		closed.emit()


func room_id() -> StringName:
	return _room_id


## Shows why a request was refused; empty hides it.
func show_refusal(reason: String) -> void:
	_refusal.text = reason
	_refusal.visible = not reason.is_empty()


func refusal_text() -> String:
	return _refusal.text if _refusal.visible else ""


## The member rows, then the rows for those outside, for tests.
func member_rows() -> Array[RoomMemberRow]:
	return _rows_of(_members)


func other_rows() -> Array[RoomMemberRow]:
	return _rows_of(_others)


func close_button() -> Button:
	return _close_button


## The buttons showing. Made one width.
func buttons() -> Array[Button]:
	var showing: Array[Button] = [_close_button]
	for row: RoomMemberRow in member_rows() + other_rows():
		if not row.action_text().is_empty():
			showing.append(row.action_button())
	return showing


## The box itself, for tests and screenshots.
func box() -> PanelContainer:
	return _box


func _process(_delta: float) -> void:
	_place()


## Top right corner on the anchor's, moved in so all of it shows.
func _place() -> void:
	if _anchor == null:
		return
	_box.reset_size()
	var size_now: Vector2 = _box.get_combined_minimum_size()
	var under: Rect2 = _anchor.get_global_rect()
	var at: Vector2 = Vector2(under.end.x - size_now.x, under.position.y)
	var room: Vector2 = get_viewport_rect().size - size_now
	_box.position = at.clamp(Vector2.ZERO, room.max(Vector2.ZERO))


## Every button showing as wide as the widest.
func _even_out_buttons() -> void:
	var showing: Array[Button] = buttons()
	var widest: float = 0.0
	for button: Button in showing:
		button.custom_minimum_size.x = 0.0
		widest = maxf(widest, button.get_combined_minimum_size().x)
	for button: Button in showing:
		button.custom_minimum_size.x = widest


func _add_row(
	list: VBoxContainer, player_id: StringName, player_name: String, mark: String, action: String
) -> void:
	var row: RoomMemberRow = RowScene.instantiate()
	list.add_child(row)
	row.show_player(player_id, player_name, mark, action)
	if action == KICK_CAPTION:
		row.action_pressed.connect(_on_row_kick_pressed)
	elif action == INVITE_CAPTION:
		row.action_pressed.connect(_on_row_invite_pressed)


func _clear(list: VBoxContainer) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()


func _rows_of(list: VBoxContainer) -> Array[RoomMemberRow]:
	var rows: Array[RoomMemberRow] = []
	for child: Node in list.get_children():
		rows.append(child as RoomMemberRow)
	return rows


func _on_row_kick_pressed(player_id: StringName) -> void:
	kick_chosen.emit(_room_id, player_id)


func _on_row_invite_pressed(player_id: StringName) -> void:
	invite_chosen.emit(_room_id, player_id)


func _on_close_button_pressed() -> void:
	close()


## A click on the catcher is a click outside the box: close, and keep it.
func _on_gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed:
		accept_event()
		close()
