class_name RoomMembersPanel
extends PanelContainer
## Who is in a chat room, and what can be done about it
## (docs/messages-chatrooms-plan.md 3.2, mockup 10, decisions.md D281).
##
## Two lists: the members, with KICK beside each for the room's creator, and
## the players outside the room, with INVITE beside each for the creator. Only
## the creator invites and removes (D279), so for anybody else the rows have no
## buttons. LEAVE ROOM is for everybody. CLOSE puts the chats back.
##
## Shown in place of the chats on the MESSAGES tab, and redrawn whenever the
## room changes, so an invite or a removal shows as soon as the host says so.
## Knows nothing about sessions; it says what was pressed.


signal invite_chosen(room_id: StringName, player_id: StringName)
signal kick_chosen(room_id: StringName, player_id: StringName)
signal leave_chosen(room_id: StringName)
signal closed


## The buttons' words, the plan's, kept by the owner (Q7).
const INVITE_CAPTION: String = "INVITE"
const KICK_CAPTION: String = "KICK"

## Faint words after a name.
const CREATOR_MARK: String = "(creator)"
const YOU_MARK: String = "(you)"
const AWAY_MARK: String = "(away)"

const RowScene: PackedScene = preload("res://src/ui/widgets/room_member_row.tscn")


var _room_id: StringName = &""

@onready var _title: MarqueeLabel = %Title
@onready var _members: VBoxContainer = %Members
@onready var _others_caption: Label = %OthersCaption
@onready var _others: VBoxContainer = %Others
@onready var _refusal: Label = %Refusal
@onready var _leave_button: Button = %LeaveButton
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	_leave_button.pressed.connect(_on_leave_button_pressed)
	_close_button.pressed.connect(_on_close_button_pressed)


## Draws `room` for the player `local_id`. `players` is everybody in the
## match, in roster order, for the names, the away marks and the list of
## those outside the room.
func show_room(room: ChatRooms.Room, players: Array[PlayerState], local_id: StringName) -> void:
	if room.id != _room_id:
		_room_id = room.id
		show_refusal("")
	_title.set_full_text(room.name)
	var runs_it: bool = room.creator_id == local_id
	var by_id: Dictionary[StringName, PlayerState] = {}
	for player: PlayerState in players:
		by_id[player.id] = player
	_clear(_members)
	_clear(_others)
	for member_id: StringName in room.members:
		var action: String = ""
		if runs_it and member_id != local_id:
			action = KICK_CAPTION
		_add_row(_members, by_id.get(member_id, null), member_id, room.creator_id, local_id, action)
	for player: PlayerState in players:
		if room.members.has(player.id):
			continue
		var invite: String = INVITE_CAPTION if runs_it else ""
		_add_row(_others, player, player.id, room.creator_id, local_id, invite)
	_others_caption.visible = _others.get_child_count() > 0
	show()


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


func leave_button() -> Button:
	return _leave_button


func close_button() -> Button:
	return _close_button


func _add_row(
	list: VBoxContainer, player: PlayerState, player_id: StringName,
	creator_id: StringName, local_id: StringName, action: String
) -> void:
	var player_name: String = "?"
	var marks: PackedStringArray = []
	if player != null:
		player_name = player.display_name
		if player.is_away:
			marks.append(AWAY_MARK)
	if player_id == creator_id:
		marks.append(CREATOR_MARK)
	if player_id == local_id:
		marks.append(YOU_MARK)
	var row: RoomMemberRow = RowScene.instantiate()
	list.add_child(row)
	row.show_player(player_id, player_name, " ".join(marks), action)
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


func _on_leave_button_pressed() -> void:
	leave_chosen.emit(_room_id)


func _on_close_button_pressed() -> void:
	hide()
	closed.emit()
