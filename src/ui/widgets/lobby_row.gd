class_name LobbyRow
extends PanelContainer
## One player in the lobby list: their name, whether they are you, and whether
## they are ready.
##
## Knows nothing about the session or the screen holding it — it displays what it
## is given. The lobby screen decides what each row means.


## The host asked to remove this player. The lobby screen decides what that
## means; the row only knows the button was pressed.
signal kick_requested(player_id: StringName)

## The host asked to give this held seat to somebody else (D452).
signal free_requested(player_id: StringName)

## The host asked to give this empty seat to a bot (D464).
signal bot_requested(player_id: StringName)


@onready var _avatar: TextureRect = %Avatar
@onready var _name_label: Label = %Name
@onready var _tag_label: Label = %Tag
@onready var _ready_label: Label = %Ready
@onready var _kick_button: Button = %Kick
@onready var _free_button: Button = %FreeSeat
@onready var _bot_button: Button = %AddBot

var _player_id: StringName = &""

## Whose portrait this row is waiting for, or 0 if it wants none. Kept so an
## avatar arriving after the row was built can be matched to it.
var _steam_id: int = 0


## Godot calls this once, when the row has been created and added to the
## screen. Nothing to do with a player "readying up" — that is the game's own
## word, and this is Godot's. All it does is wire the button to its handler.
func _ready() -> void:
	_kick_button.pressed.connect(_on_kick_button_pressed)
	_free_button.pressed.connect(_on_free_button_pressed)
	_bot_button.pressed.connect(_on_bot_button_pressed)


## `is_you` marks the local player, and `is_host` marks player 0. Both are shown
## because in a lobby "which one am I" is the first thing anybody looks for.
##
## There is no "disconnected" state here on purpose: a player who drops is taken
## out of the roster this list is built from, so there is nothing to show. If a
## vacated slot ever becomes visible — a bot playing it, or a rejoin — that is
## when this grows a third state. See porting-plan Phase 8.
## `can_kick` shows the remove button. Only the host passes true, and never for
## their own row.
##
## **A loaded game's lobby has a third state** (D452): a seat whose player has
## not joined. Its row is faint, says SEAT HELD (kept for the player who had
## it) or SEAT FREE (freed for somebody else), and AWAY where READY would be.
## `can_free` is the host of a loaded game: it shows FREE SEAT on a held seat or
## a bot's, and ADD BOT on an empty one. The words are placeholders for the owner.
##
## **A bot** is tagged BOT and is always READY (D464).
func display(
	player: PlayerState,
	is_you: bool,
	is_host: bool,
	can_kick: bool = false,
	can_free: bool = false,
) -> void:
	_player_id = player.id
	_steam_id = player.steam_id
	var is_held: bool = player.is_away and player.steam_id != 0
	_kick_button.visible = can_kick and not player.is_away
	_free_button.visible = can_free and (is_held or player.is_bot)
	_bot_button.visible = can_free and player.is_away
	_name_label.text = player.display_name
	_name_label.theme_type_variation = &""
	if player.is_away:
		_name_label.theme_type_variation = &"Faint"
	# Hidden until a portrait arrives, so a local game — where nobody has a
	# Steam account — shows no gap where one would have been.
	_avatar.visible = false

	var tags: PackedStringArray = []
	if is_host:
		tags.append("HOST")
	if is_you:
		tags.append("YOU")
	if player.is_bot:
		tags.append("BOT")
	if is_held:
		tags.append("SEAT HELD")
	elif player.is_away:
		tags.append("SEAT FREE")
	_tag_label.text = " ".join(tags)
	_tag_label.visible = not tags.is_empty()

	if player.is_away:
		_ready_label.text = "AWAY"
		_ready_label.theme_type_variation = &"Faint"
	elif player.is_ready or player.is_bot:
		_ready_label.text = "READY"
		_ready_label.theme_type_variation = &"Bull"
	else:
		_ready_label.text = "WAITING"
		_ready_label.theme_type_variation = &"Faint"


func player_id() -> StringName:
	return _player_id


## The host clicked the X on this row. The row does not know what removing a
## player involves; it says who was clicked and the lobby screen decides.
func _on_kick_button_pressed() -> void:
	kick_requested.emit(_player_id)


## The host clicked FREE SEAT. The lobby screen asks the session.
func _on_free_button_pressed() -> void:
	free_requested.emit(_player_id)


## The host clicked ADD BOT on this seat. The lobby screen asks the session.
func _on_bot_button_pressed() -> void:
	bot_requested.emit(_player_id)


## Which Steam account this row is showing, or 0 for a player who has none.
func steam_id() -> int:
	return _steam_id


## Puts a portrait on this row.
##
## Takes the id as well as the picture and checks it, so a lobby screen can
## hand every row every avatar that arrives without keeping track of which row
## wanted which.
func show_avatar(for_steam_id: int, texture: Texture2D) -> void:
	if for_steam_id == 0 or for_steam_id != _steam_id or texture == null:
		return
	_avatar.texture = texture
	_avatar.visible = true
