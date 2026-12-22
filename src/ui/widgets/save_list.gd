class_name SaveList
extends VBoxContainer
## The title screen's list of saved games (decisions.md D452), shown in place
## of the game settings when LOAD GAME is pressed.
##
## Built like the online game list (`LobbyBrowser`): a scrolling column of
## rows, a faint note when there is nothing to show. It lists and it passes
## on what was pressed. Loading a game and deleting a save both belong to the
## screen host (`Main`), which owns the session and the confirmation panels.


signal load_requested(path: String)

signal delete_requested(path: String, save_name: String)

signal back_requested


const SaveRowScene: PackedScene = preload("res://src/ui/widgets/save_row.tscn")


@onready var _empty_note: Label = %EmptyNote
@onready var _rows: VBoxContainer = %Rows
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_back_button.pressed.connect(_on_back_button_pressed)


## Reads the saves of `kind` from disk and shows them, newest first.
func refresh(kind: String) -> void:
	show_entries(SaveGame.entries(kind))


## Shows these entries. Separate from `refresh` so a test can show a list
## without files.
func show_entries(entries: Array[SaveGame.Entry]) -> void:
	_clear()
	_empty_note.visible = entries.is_empty()
	for entry: SaveGame.Entry in entries:
		var row: SaveRow = SaveRowScene.instantiate()
		_rows.add_child(row)
		row.display(entry)
		row.load_requested.connect(_on_row_load_requested)
		row.delete_requested.connect(_on_row_delete_requested)


## The rows on show. For tests.
func rows() -> Array[Node]:
	return _rows.get_children()


## Removes rows at once rather than only queueing them, so a refresh never
## shows a row twice for a frame (architecture.md §6).
func _clear() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()


func _on_row_load_requested(path: String) -> void:
	load_requested.emit(path)


func _on_row_delete_requested(path: String, save_name: String) -> void:
	delete_requested.emit(path, save_name)


func _on_back_button_pressed() -> void:
	back_requested.emit()
