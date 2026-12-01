class_name RoomMenu
extends Control
## The small menu a right-click on the MESSAGES list opens
## (docs/messages-chatrooms-plan.md 3.2, decisions.md D281): Open Chat and
## Create Chat Room, and Block or Unblock, on another player's name (D284);
## Open Chat, Members... and Leave Room on a chat room.
##
## **A widget, not a Godot `PopupMenu`.** A popup is a window of its own; this
## stays inside the game's 640 x 360 picture and takes the shared theme. It
## covers the whole screen with an invisible catcher, so a click anywhere
## outside the menu closes it, as a menu should, and the click goes no
## further.
##
## Knows nothing about rooms: it is handed the items to show and says which
## was chosen, for which chat.


## `item` was clicked in the menu opened for `chat_id` (empty for the list's
## empty space). The menu has already closed.
signal item_chosen(item: Item, chat_id: StringName)


enum Item { OPEN_CHAT, CREATE_ROOM, MEMBERS, LEAVE_ROOM, BLOCK, UNBLOCK }


## Each item's words: the owner's for Create Chat Room (Q7) and Block and
## Unblock (D284), the plan's for the rest, kept by the owner.
const CAPTIONS: Dictionary[Item, String] = {
	Item.OPEN_CHAT: "Open Chat",
	Item.CREATE_ROOM: "Create Chat Room",
	Item.MEMBERS: "Members...",
	Item.LEAVE_ROOM: "Leave Room",
	Item.BLOCK: "Block",
	Item.UNBLOCK: "Unblock",
}


var _chat_id: StringName = &""

@onready var _menu: PanelContainer = %Menu
@onready var _items: VBoxContainer = %Items


func _ready() -> void:
	hide()
	gui_input.connect(_on_gui_input)


## Shows `items` for `chat_id`, with the menu's corner at `at` (where the
## player clicked, in the screen's coordinates), moved in so all of it shows.
func open_at(chat_id: StringName, items: Array[Item], at: Vector2) -> void:
	_chat_id = chat_id
	for child: Node in _items.get_children():
		_items.remove_child(child)
		child.queue_free()
	for item: Item in items:
		var button: Button = Button.new()
		button.text = CAPTIONS[item]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_item_pressed.bind(item))
		_items.add_child(button)
	show()
	_menu.reset_size()
	var room: Vector2 = get_viewport_rect().size - _menu.get_combined_minimum_size()
	_menu.position = at.clamp(Vector2.ZERO, room.max(Vector2.ZERO))


func close() -> void:
	hide()


## The words of the items showing, for tests.
func captions() -> PackedStringArray:
	var words: PackedStringArray = []
	for child: Node in _items.get_children():
		words.append((child as Button).text)
	return words


## Presses the item with `caption`, as a click would. For tests.
func choose(caption: String) -> void:
	for child: Node in _items.get_children():
		var button: Button = child as Button
		if button.text == caption:
			button.pressed.emit()
			return


func chat_id() -> StringName:
	return _chat_id


func _on_item_pressed(item: Item) -> void:
	hide()
	item_chosen.emit(item, _chat_id)


## A click on the catcher is a click outside the menu: close, and keep it.
func _on_gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed:
		hide()
		accept_event()
