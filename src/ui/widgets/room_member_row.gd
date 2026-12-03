class_name RoomMemberRow
extends HBoxContainer
## One player in the MEMBERS box of a chat room (decisions.md D281): their
## name, a faint mark after it ("Admin"), and the one thing that can be done about them
## there - KICK for a member, INVITE for somebody outside - or nothing.


## The row's button was pressed. Carries the player's id, not the row.
signal action_pressed(player_id: StringName)


var _player_id: StringName = &""

@onready var _name: Label = %Name
@onready var _marks: Label = %Marks
@onready var _action: Button = %Action


func _ready() -> void:
	_action.pressed.connect(_on_action_pressed)


## `action` is the button's caption, or empty for no button.
func show_player(player_id: StringName, player_name: String, marks: String, action: String) -> void:
	_player_id = player_id
	_name.text = player_name
	_name.tooltip_text = TermTips.fit(player_name)
	_marks.text = marks
	_marks.visible = not marks.is_empty()
	_action.text = action
	_action.visible = not action.is_empty()


func player_id() -> StringName:
	return _player_id


## The button's caption, empty when there is no button.
func action_text() -> String:
	return _action.text if _action.visible else ""


## The faint mark after the name, empty for none.
func mark_text() -> String:
	return _marks.text if _marks.visible else ""


func action_button() -> Button:
	return _action


func _on_action_pressed() -> void:
	action_pressed.emit(_player_id)
