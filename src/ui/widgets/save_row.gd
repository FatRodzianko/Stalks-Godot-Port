class_name SaveRow
extends PanelContainer
## One saved game in the title screen's load list (decisions.md D452).
##
## Built like the online game list's row (`SteamLobbyRow`): a name, a faint
## line saying what kind of game it is, and a button. The X to delete it is
## the lobby row's remove button, which is how this game already offers to
## take something out of a list.
##
## Knows nothing about files. It shows the `SaveGame.Entry` it is handed and
## says which button was pressed; the list and the screen host decide.


signal load_requested(path: String)

signal delete_requested(path: String, save_name: String)


const MONTHS: Array[String] = [
	"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]


@onready var _name_label: Label = %Name
@onready var _detail_label: Label = %Detail
@onready var _saved_label: Label = %Saved
@onready var _load_button: Button = %LoadButton
@onready var _delete_button: Button = %DeleteButton

var _path: String = ""
var _name: String = ""


## Godot calls this once, when the row has been created and added to the
## screen. It only wires the buttons to their handlers.
func _ready() -> void:
	_load_button.pressed.connect(_on_load_button_pressed)
	_delete_button.pressed.connect(_on_delete_button_pressed)


func display(entry: SaveGame.Entry) -> void:
	_path = entry.path
	_name = entry.name
	_name_label.text = entry.name
	_detail_label.text = describe(entry)
	_saved_label.text = when(entry.saved_at) if entry.saved_at > 0 else ""
	# A save that cannot be loaded says why, and offers only to be deleted.
	_load_button.disabled = not entry.problem.is_empty()


## The second line: what kind of game it is and how far it got, or why it
## cannot be loaded. Public so a test can read it without a row on screen.
##
## The same order as the online game list's row (`SteamLobbyRow.describe`):
## the game first, because that is the biggest difference between two saves.
static func describe(entry: SaveGame.Entry) -> String:
	if not entry.problem.is_empty():
		return entry.problem
	var parts: Array[String] = [GameMode.label(entry.mode)]
	var year: String = "Year %d of %d" % [entry.year, entry.max_years]
	if entry.continued:
		year += ", played on"
	parts.append(year)
	if entry.players == 1:
		parts.append("Single player")
	else:
		parts.append("%d players" % entry.players)
	var means_margin: bool = MatchSetup.loans_switch_means_margin(entry.mode)
	if entry.margin_enabled:
		parts.append("Margin")
	elif entry.loans_enabled:
		parts.append("Loans")
	elif means_margin:
		parts.append("No margin")
	else:
		parts.append("No loans")
	return "  ".join(parts)


## When it was saved, in this computer's time: "Dec 21". The day only, as the
## mockup had it: with the time as well the row's second line was cut short,
## and the list is newest first, so two saves of one day are still in order.
static func when(saved_at: int) -> String:
	var bias_minutes: int = int(Time.get_time_zone_from_system().get("bias", 0))
	var local: Dictionary = Time.get_datetime_dict_from_unix_time(saved_at + bias_minutes * 60)
	return "%s %d" % [MONTHS[clampi(int(local["month"]) - 1, 0, 11)], int(local["day"])]


func save_path() -> String:
	return _path


func _on_load_button_pressed() -> void:
	load_requested.emit(_path)


func _on_delete_button_pressed() -> void:
	delete_requested.emit(_path, _name)
