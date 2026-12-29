class_name MainMenu
extends MarginContainer
## The title screen: four things you can do, across the top.
##
## **SINGLE PLAYER** and **HOST ONLINE** are the same panel. Both configure a
## match — game mode, years, starting cash, loans, seed — and the only
## difference is that an online game also has a name, a player limit and a
## privacy setting, and takes your display name from Steam rather than from a
## field. They are two buttons rather than one Create Game with a choice inside it, because "what
## do you want to do" is the question a title screen exists to ask, and burying
## half the answer a level down made it worse.
##
## **JOIN GAME** is the list of online games, loaded when the tab is picked.
## No settings here at all — the host owns those and sends them with the
## opening state (architecture.md §5.3), so offering them to a joiner would be
## a lie.
##
## **SETTINGS** is the shared `SettingsPanel`, the same widget the in-match
## pause menu shows.
##
## **The panel never changes size.** Every tab draws into a card of one fixed
## size, so the title, the tab bar and the quit button stay exactly where they
## are as you move between them. Furniture that jumps around as you click is
## the thing this layout exists to prevent.
##
## **Direct host and join by address is not here.** It is a development tool,
## it means nothing to somebody who bought the game on Steam, and it used to
## take up a third of this screen. See `dev_overlay.gd`.
##
## This screen emits intent and builds nothing. It does not know what a session
## is.


## Play on your own, right now.
signal start_requested(settings: GameSettings)

## Host a game other people reach through Steam. No player name: Steam
## supplies it, and a second place to set it is a second place to disagree.
signal host_online_requested(settings: GameSettings)

## The player opened Join Game. The screen host answers by handing the browser
## a Steam service, because Steam is started once per process and this screen
## does not own it.
signal browse_online_requested

## The player picked a game from the list.
signal join_online_requested(lobby_id: int)

## The player asked to go back into the match they dropped out of. Which match
## that is, and whether it is still there, is the screen host's business — this
## screen only knows that a button was pressed.
signal rejoin_requested

## Close the game. The screen host owns shutting the session down, so this
## only says that the player asked.
signal quit_requested

## The player picked a saved game to load (D452). The screen host reads it and
## builds the match; this screen only knows which file was chosen.
signal load_requested(path: String)

## The player asked to delete a save. The screen host asks first and deletes;
## this screen only passes on which one.
signal delete_save_requested(path: String, save_name: String)


## Which panel is showing.
enum Mode { SINGLE, HOST, JOIN, SETTINGS }


@onready var _single_tab: Button = %SinglePlayerTab
@onready var _host_tab: Button = %HostOnlineTab
@onready var _join_tab: Button = %JoinTab
@onready var _settings_tab: Button = %SettingsTab

@onready var _game_box: VBoxContainer = %GameBox
@onready var _join_box: VBoxContainer = %JoinBox
@onready var _settings_box: VBoxContainer = %SettingsBox
@onready var _load_box: VBoxContainer = %LoadBox
@onready var _saves: SaveList = %Saves
@onready var _load_button: Button = %LoadButton

@onready var _name_label: Label = %NameLabel
@onready var _name_field: LineEdit = %NameField
@onready var _game_name_label: Label = %GameNameLabel
@onready var _game_name_field: LineEdit = %GameNameField
@onready var _game_mode_option: OptionButton = %GameModeOption
@onready var _years_spin: SpinBox = %YearsSpin
@onready var _cash_spin: SpinBox = %CashSpin
@onready var _players_label: Label = %PlayersLabel
@onready var _players_spin: SpinBox = %PlayersSpin
@onready var _bots_label: Label = %BotsLabel
@onready var _bots_spin: SpinBox = %BotsSpin
@onready var _loans_label: Label = %LoansLabel
@onready var _loans_check: CheckBox = %LoansCheck
@onready var _privacy_label: Label = %PrivacyLabel
@onready var _invite_only_check: CheckBox = %InviteOnlyCheck
@onready var _seed_field: LineEdit = %SeedField
@onready var _start_button: Button = %StartButton

@onready var _browser: LobbyBrowser = %Browser
@onready var _settings: SettingsPanel = %Settings
@onready var _message: Label = %ContentWarning
@onready var _quit_button: Button = %QuitButton
@onready var _rejoin_button: Button = %RejoinButton
@onready var _supporter_note: Label = %SupporterNote
@onready var _version_label: Label = %VersionLabel


var _mode: Mode = Mode.SINGLE

## True once Join Game has asked for the lobby list. Asking twice would start
## Steam twice; never asking would leave the list empty.
var _browser_started: bool = false


func _ready() -> void:
	_single_tab.pressed.connect(_on_single_tab_pressed)
	_host_tab.pressed.connect(_on_host_tab_pressed)
	_join_tab.pressed.connect(_on_join_tab_pressed)
	_settings_tab.pressed.connect(_on_settings_tab_pressed)
	_start_button.pressed.connect(_on_start_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	_rejoin_button.pressed.connect(_on_rejoin_pressed)
	_browser.join_requested.connect(_on_browser_join_requested)
	_load_button.pressed.connect(show_saves)
	_saves.load_requested.connect(_on_saves_load_requested)
	_saves.delete_requested.connect(_on_saves_delete_requested)
	_saves.back_requested.connect(_on_saves_back_requested)

	# The game modes, named in one place (`GameMode.label`). Each item's id is
	# the mode's own value, so reading the choice back never depends on the
	# order they are listed in.
	_game_mode_option.clear()
	for game_mode: GameMode.Value in GameMode.ALL:
		_game_mode_option.add_item(GameMode.label(game_mode), int(game_mode))
	_game_mode_option.select(_game_mode_option.get_item_index(int(GameMode.Value.BASE)))
	_game_mode_option.item_selected.connect(_on_game_mode_option_item_selected)
	_refresh_loans_wording()

	_version_label.text = version_text()

	show_mode(Mode.SINGLE)

	# If the authored content is broken the game cannot be trusted, so say so
	# here rather than starting a match that misbehaves.
	var library: ContentLibrary = ContentLibrary.load_from()
	if library.is_valid():
		return
	show_problem("Content problem: %s" % library.errors[0])
	_start_button.disabled = true
	for error: String in library.errors:
		push_error("Content error: %s" % error)


# ---------------------------------------------------------------------- tabs

## Switches panel. Public so a test can pick one without clicking.
func show_mode(mode: Mode) -> void:
	_mode = mode

	var configuring: bool = mode == Mode.SINGLE or mode == Mode.HOST
	_game_box.visible = configuring
	_load_box.visible = false
	_join_box.visible = mode == Mode.JOIN
	_settings_box.visible = mode == Mode.SETTINGS

	_single_tab.button_pressed = mode == Mode.SINGLE
	_host_tab.button_pressed = mode == Mode.HOST
	_join_tab.button_pressed = mode == Mode.JOIN
	_settings_tab.button_pressed = mode == Mode.SETTINGS

	if configuring:
		_show_fields_for(mode)
	if mode == Mode.SETTINGS:
		# The pause menu shows the same settings and may have changed them.
		_settings.refresh()
	if mode == Mode.JOIN and not _browser_started:
		_browser_started = true
		browse_online_requested.emit()


## Which fields belong to which kind of game.
##
## **An online game names you from Steam**, so a name field there would be a
## control that silently does nothing. **A single-player game has no second
## player**, so a limit and a privacy setting would be decoration. Everything
## else — years, cash, loans, seed — is a setting of the *match* and is the
## same either way, which is why these are one panel and not two.
func _show_fields_for(mode: Mode) -> void:
	var online: bool = mode == Mode.HOST

	_name_label.visible = not online
	_name_field.visible = not online
	_game_name_label.visible = online
	_game_name_field.visible = online
	_players_label.visible = online
	_players_spin.visible = online
	_refresh_bots_field()
	_privacy_label.visible = online
	_invite_only_check.visible = online

	# On both tabs: SINGLE PLAYER lists solo saves, HOST ONLINE the games
	# this player hosted (D452).
	_load_button.visible = true

	if online:
		_start_button.text = "HOST ONLINE"
		return
	_start_button.text = "START"


func current_mode() -> Mode:
	return _mode


## Swaps the game settings for the list of saved games (D452), under the tab
## that is already selected. The settings come back with BACK, or with any
## tab. Public so a test can open it without clicking.
func show_saves() -> void:
	_game_box.visible = false
	_load_box.visible = true
	_saves.refresh(_save_kind())


## Whether the list of saves is the page on show.
func is_showing_saves() -> bool:
	return _load_box.visible


## Reads the list from disk again: after a save has been deleted.
func refresh_saves() -> void:
	_saves.refresh(_save_kind())


## Which saves this tab lists: a solo save loads only alone, a hosted one
## only online (D452).
func _save_kind() -> String:
	if _mode == Mode.HOST:
		return SaveGame.KIND_ONLINE
	return SaveGame.KIND_SINGLE


## The list of saves. For tests.
func save_list() -> SaveList:
	return _saves


func _on_saves_load_requested(path: String) -> void:
	load_requested.emit(path)


func _on_saves_delete_requested(path: String, save_name: String) -> void:
	delete_save_requested.emit(path, save_name)


func _on_saves_back_requested() -> void:
	show_mode(_mode)


## The settings panel, shared with the pause menu. For tests.
func settings_panel() -> SettingsPanel:
	return _settings


## The lobby list. For tests.
func lobby_browser() -> LobbyBrowser:
	return _browser


## Shows the supporter thank-you, if this player has earned one.
##
## Called by the screen host, which owns Steam, rather than asked for here —
## the title screen must come up identically with Steam closed, and a screen
## that reaches for Steam on its own cannot promise that.
##
## **Hidden unless told otherwise**, so the ordinary case needs no call at all.
func show_supporter_note(owns_dlc: bool) -> void:
	_supporter_note.visible = owns_dlc


## The game's version as the title screen shows it, such as "v1.0.0". It is kept
## in one place, `config/version` in project.godot, and an export writes the same
## number into the .exe's properties (decisions.md D445).
static func version_text() -> String:
	return "v%s" % ProjectSettings.get_setting("application/config/version", "")


## Shows REJOIN GAME, for a player who dropped out of a match that is still
## being played.
##
## **Hidden unless told otherwise**, like the supporter note, because most title
## screens have nothing to go back to and a button that explains itself only by
## failing is worse than no button. Whether there is a match is the screen
## host's question to answer: it owns the record of the last one
## (`LastMatch`), and this screen must come up identically with Steam closed.
##
## It sits opposite QUIT TO DESKTOP on the same row — the two things you can do
## with a title screen that are not starting a game.
func offer_rejoin(can_rejoin: bool) -> void:
	_rejoin_button.visible = can_rejoin


## Gives the lobby list a Steam service to work with. Called by the screen host
## in answer to `browse_online_requested`, because Steam is started once per
## process and belongs there.
func show_online_games(service: SteamService) -> void:
	_browser.setup(service)


# ------------------------------------------------------------------- choices

## Picks a game mode, as choosing it from the Game list would. Public so a test
## can choose one without opening the list.
func choose_game_mode(game_mode: GameMode.Value) -> void:
	_game_mode_option.select(_game_mode_option.get_item_index(int(game_mode)))
	_refresh_loans_wording()
	_refresh_bots_field()


## The Loans row's words for the chosen game. One switch, `loans_enabled`, either
## way: in StalkleHeads it turns on margin accounts instead of loans
## (`MatchSetup.apply_mode_rules`, decisions.md D274), so it says so there.
func _refresh_loans_wording() -> void:
	if MatchSetup.loans_switch_means_margin(GameMode.from_int(_game_mode_option.get_selected_id())):
		_loans_label.text = "Margin"
		_loans_check.text = "Enable Margin Accounts"
	else:
		_loans_label.text = "Loans"
		_loans_check.text = "Enabled from year 2"


## The words of the Loans row. For tests.
func loans_wording() -> PackedStringArray:
	return PackedStringArray([_loans_label.text, _loans_check.text])


## Bots are set here only for a game played alone: online, the host adds them in
## the lobby. StalkleHeads bots are not built yet (docs/decisions.md D462).
func _refresh_bots_field() -> void:
	var offered: bool = _offers_bots()
	_bots_label.visible = offered
	_bots_spin.visible = offered


func _offers_bots() -> bool:
	var game_mode: GameMode.Value = GameMode.from_int(_game_mode_option.get_selected_id())
	return _mode == Mode.SINGLE and game_mode == GameMode.Value.BASE


## The settings the player chose. Public so a test can read them back.
func chosen_settings() -> GameSettings:
	var settings: GameSettings = GameSettings.new()
	# Blank is allowed and means "name it after the host", which `Main` fills
	# in once it knows who that is — which, for an online game, is the Steam
	# account rather than anything typed here.
	settings.game_name = _game_name_field.text.strip_edges()
	settings.mode = GameMode.from_int(_game_mode_option.get_selected_id())
	settings.max_years = int(_years_spin.value)
	settings.starting_cash = clampi(
		int(_cash_spin.value),
		GameSettings.MIN_STARTING_CASH,
		GameSettings.MAX_STARTING_CASH,
	)
	settings.loans_enabled = _loans_check.button_pressed

	# A single-player game is one player whatever the hidden control says, and
	# a private lobby means nothing without a lobby.
	if _mode == Mode.HOST:
		settings.player_count = int(_players_spin.value)
		settings.invite_only = _invite_only_check.button_pressed
	else:
		settings.player_count = 1
		settings.invite_only = false

	if _offers_bots():
		settings.bot_count = int(_bots_spin.value)

	# A blank or non-numeric seed means "choose one", which LocalSession does
	# and records, so every match stays reproducible afterwards.
	var typed: String = _seed_field.text.strip_edges()
	if typed.is_valid_int():
		settings.rng_seed = typed.to_int()
	else:
		settings.rng_seed = 0
	return settings


## The name typed, or a sensible stand-in. The host sanitises it again on
## arrival — this is convenience, not validation (`HostSession.sanitised_name`).
##
## **Single-player only.** An online game names you from your Steam account, so
## this field has no say there. It used to: a rebuilt menu dropped the persona
## lookup, so every player in a Steam game showed up as "Player". See
## docs/decisions.md D66.
func chosen_name() -> String:
	var typed: String = _name_field.text.strip_edges()
	if typed.is_empty():
		return "Player"
	return typed


# ------------------------------------------------------------------ messages
#
# **The message sits at the foot of the window, not in the centred column.**
# It used to be the last row of `Shell`, between the panel and the quit button,
# which made it part of what `CenterContainer` was centring: showing a message
# made the column taller, so the title and panel rose and QUIT TO DESKTOP sank
# the moment anything was said. Reported from play on 2026-11-20, from
# "Creating a lobby..." — the one message you are guaranteed to see.
#
# So it is a sibling of `Centre` instead, shrunk to the bottom of the screen.
# A sibling inside a `MarginContainer` gets the same rectangle as `Centre`
# rather than a share of it, so it takes no space from the column and cannot
# move it, however long the text is. The window is a fixed 1280x720
# (`project.godot`), drawn from a 640x360 picture, so the room below the column
# is the same 33 pixels for every player.
#
# **It is not held at two lines' height**, the way the labels in D125 are.
# There is very little room down there: the interface is laid out at 640x360
# (`src/ui/stage.gd`) and the centred column fills 33 to 327 of it, so the gap
# below the quit button is 33 pixels and a reserved second line spends most of
# it on nothing. Left to find its own height and pinned to the bottom, a
# one-line message sits clear of the button and a two-line one grows upwards
# into the gap and exactly fills it.

## Shows a failure — a port already in use, an unreachable host, Steam not
## running — on the screen the player is still looking at.
func show_problem(problem: String) -> void:
	_message.theme_type_variation = &"Danger"
	_message.text = problem
	_message.visible = not problem.is_empty()


## Shows something that is not a failure, in the same place.
func show_status(status: String) -> void:
	_message.theme_type_variation = &"Faint"
	_message.text = status
	_message.visible = not status.is_empty()


# ------------------------------------------------------------------ pressing

func _on_game_mode_option_item_selected(_index: int) -> void:
	_refresh_loans_wording()
	_refresh_bots_field()


func _on_single_tab_pressed() -> void:
	show_mode(Mode.SINGLE)


func _on_host_tab_pressed() -> void:
	show_mode(Mode.HOST)


func _on_join_tab_pressed() -> void:
	show_mode(Mode.JOIN)


func _on_settings_tab_pressed() -> void:
	show_mode(Mode.SETTINGS)


## One button, two meanings, decided by which tab is open. The alternative was
## two buttons with one always hidden, which is the same thing with more nodes
## and a second label to keep in step.
func _on_start_pressed() -> void:
	if _mode == Mode.HOST:
		host_online_requested.emit(chosen_settings())
		return
	start_requested.emit(chosen_settings())


func _on_browser_join_requested(lobby_id: int) -> void:
	join_online_requested.emit(lobby_id)


## No confirmation. Pressing a button labelled QUIT TO DESKTOP on a title
## screen is not something anybody does by accident, and there is no match to
## lose from here.
func _on_quit_pressed() -> void:
	quit_requested.emit()


## No confirmation here either: rejoining a game you were already in takes
## nothing away from you, and there is nothing on this screen to lose.
func _on_rejoin_pressed() -> void:
	rejoin_requested.emit()
