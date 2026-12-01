class_name RoomCreatePanel
extends PanelContainer
## Making a chat room (docs/messages-chatrooms-plan.md 3.2, decisions.md
## D281): a name, a tick box for every other player, CREATE and CANCEL.
##
## Shown in place of the chats on the MESSAGES tab. Away players are listed
## too: they join at once like anybody, and see the room when they are back.
## Desk traders are never offered (D279): the tab hands in players only.
##
## Checks the name with the host's own rule (`ChatRooms.why_not_name`) so an
## empty or overlong name is refused here, at once. Everything else is the
## host's to decide; a refusal from it is shown with `show_refusal`.


## CREATE was pressed with a name that passes the name rule.
signal create_confirmed(room_name: String, invitee_ids: Array[StringName])

## CANCEL was pressed.
signal cancelled


## The panel's title, the menu's words for it (Q7).
const TITLE: String = "Create Chat Room"


var _boxes: Dictionary[StringName, CheckBox] = {}

@onready var _title: Label = %Title
@onready var _name_field: LineEdit = %NameField
@onready var _invitees: VBoxContainer = %Invitees
@onready var _refusal: Label = %Refusal
@onready var _create_button: Button = %CreateButton
@onready var _cancel_button: Button = %CancelButton


func _ready() -> void:
	_title.text = TITLE
	_name_field.max_length = ChatRooms.MAX_NAME_LENGTH
	_create_button.pressed.connect(_on_create_button_pressed)
	_cancel_button.pressed.connect(_on_cancel_button_pressed)
	_name_field.text_submitted.connect(_on_name_field_text_submitted)


## Empties the panel and lists `names` (player id to the name to show, in the
## order to show them) with `ticked` already ticked, if it is listed.
func open(names: Dictionary[StringName, String], ticked: StringName) -> void:
	_name_field.clear()
	_refusal.visible = false
	for child: Node in _invitees.get_children():
		_invitees.remove_child(child)
		child.queue_free()
	_boxes.clear()
	for player_id: StringName in names:
		var box: CheckBox = CheckBox.new()
		box.text = names[player_id]
		box.focus_mode = Control.FOCUS_NONE
		box.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		box.button_pressed = player_id == ticked
		_invitees.add_child(box)
		_boxes[player_id] = box
	show()
	_name_field.grab_focus()


## Shows why the room was not made, keeping what was typed and ticked.
func show_refusal(reason: String) -> void:
	_refusal.text = reason
	_refusal.visible = not reason.is_empty()


func refusal_text() -> String:
	return _refusal.text if _refusal.visible else ""


func name_field() -> LineEdit:
	return _name_field


## The players offered, in order, for tests.
func offered_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_boxes.keys())
	return ids


## The tick box for `player_id`, or null.
func box_for(player_id: StringName) -> CheckBox:
	return _boxes.get(player_id, null)


## The players ticked, in the order listed.
func ticked_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for player_id: StringName in _boxes:
		if _boxes[player_id].button_pressed:
			ids.append(player_id)
	return ids


func create_button() -> Button:
	return _create_button


func cancel_button() -> Button:
	return _cancel_button


func _on_create_button_pressed() -> void:
	var reason: String = ChatRooms.why_not_name(_name_field.text)
	if not reason.is_empty():
		show_refusal(reason)
		return
	show_refusal("")
	create_confirmed.emit(_name_field.text, ticked_ids())


func _on_name_field_text_submitted(_text: String) -> void:
	_on_create_button_pressed()


func _on_cancel_button_pressed() -> void:
	hide()
	cancelled.emit()
