class_name Main
extends MarginContainer
## The screen host: holds exactly one screen at a time and moves between them.
##
## This exists so screens stay ignorant of each other. The menu does not know
## about the playing screen, and the playing screen does not know what happens
## after a match — each emits intent and this decides.
##
## It also owns the session, so a session outlives the screen that displays it
## long enough for the result screen to read the finished state.


const MenuScene: PackedScene = preload("res://src/ui/screens/main_menu/main_menu.tscn")
const GameplayScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")
const GameOverScene: PackedScene = preload("res://src/ui/screens/game_over/game_over_screen.tscn")
const LobbyScene: PackedScene = preload("res://src/ui/screens/lobby/lobby_screen.tscn")
const ConfirmPanelScene: PackedScene = preload("res://src/ui/widgets/confirm_panel.tscn")
const PauseMenuScene: PackedScene = preload("res://src/ui/widgets/pause_menu.tscn")
const GlossaryPointerScene: PackedScene = preload("res://src/ui/widgets/glossary_pointer.tscn")
const DevOverlayScene: PackedScene = preload("res://src/ui/widgets/dev_overlay.tscn")
const SplashScene: PackedScene = preload("res://src/ui/screens/splash/splash_screen.tscn")
const ContentProblemsPanelScene: PackedScene = preload("res://src/ui/widgets/content_problems_panel.tscn")
const MigrationNoticeScene: PackedScene = preload("res://src/ui/widgets/migration_notice.tscn")

## Well above anything the game draws, so the development overlay is never
## underneath a screen. Godot sorts canvas layers by this number.
const DEV_OVERLAY_LAYER: int = 128

## How long a desk trader "types" its answer to a message, in seconds (D262):
## a pause, then a little more for each character of the reply, up to a cap.
## About 1.6 seconds for a 25-character reply.
const TRADER_REPLY_DELAY_SEC: float = 0.6
const TRADER_TYPING_SEC_PER_CHARACTER: float = 0.04
const TRADER_TYPING_MAX_SEC: float = 4.0

var _screen: Control

## The live session, whichever kind it is. Typed as the interface, not
## `LocalSession`, so hosting and joining need no second code path here.
var _session: GameSession

var _last_settings: GameSettings

## Kept so the lobby can tell the host what port to share.
var _listening_port: int = 0

## What this process was launched with, for the `--ready` / `--autostart`
## conveniences. MENU unless flags were given.
var _launch: LaunchArgs = LaunchArgs.new()

## The lobby `--ready` should press the button on. Held because the handler is
## a named method rather than a closure that could capture it.
var _automated_lobby: LobbyScreen

## Steam, created the first time somebody asks for it and kept for the life of
## the process. Never an autoload: a game played offline, and every test run,
## must never touch Steam at all. See docs/decisions.md D59.
var _steam: SteamService

## Steam portraits for the lobby and the MESSAGES tab (D277). Made with the
## first screen that wants it once Steam exists; null before that and in every
## game that never touches Steam.
var _avatars: AvatarCache

## Set while Steam is being asked for a lobby to host in, and cleared when it
## answers. Held here because the menu that supplied them is swapped away
## before the answer arrives.
var _pending_host_settings: GameSettings

## An online save waiting for its Steam lobby, and its content (D452). Like
## `_pending_host_settings`, kept here because the title screen is gone by the
## time Steam answers.
var _pending_load: SaveGame.Loaded
var _pending_load_library: ContentLibrary

## The "leave the game?" overlay, built the first time Escape is pressed during
## a match and kept afterwards. Null until then, so a session that never asks
## never pays for it.
var _leave_prompt: ConfirmPanel

## The pause overlay, built the first time Escape is pressed during a match.
var _pause_menu: PauseMenu

## Gives the pointer the help cursor over a glossary term (D416, D423).
## Always there; a right-click does something only in a match.
var _glossary_pointer: GlossaryPointer

## The "quit to desktop?" overlay, built the first time that button is pressed
## during a match. Separate from `_leave_prompt` because the two yeses do
## different things.
var _quit_prompt: ConfirmPanel

## The direct-connection panel, in development builds only. Null otherwise.
var _dev_overlay: DevOverlay

## What this process was launched to do, held while the splash plays. Read
## once, by `_open_first_screen`.
var _pending_invite: int = 0
var _pending_launch: LaunchArgs = LaunchArgs.new()

## The layer it sits on, so it can be hidden away from the title screen.
var _dev_layer: CanvasLayer

## The words over the frozen screen while a match moves to a new host, built
## the first time a host walks out. Null until then. See docs/decisions.md D337.
var _migration_notice: MigrationNotice

## The news and chat lines with a mistake, as last loaded, and the panel that
## lists them (D440). The panel is null until there is something to list.
var _line_problems: Array[String] = []
var _content_problems: ContentProblemsPanel

## "Replace the save named ...?", made the first time a save would replace
## another, and the name waiting on the answer (D452).
var _replace_prompt: ConfirmPanel
var _pending_save_name: String = ""

## "Delete the save named ...?", and the file waiting on the answer.
var _delete_prompt: ConfirmPanel
var _pending_delete_path: String = ""


func _ready() -> void:
	# Godot closes the window the moment it is asked unless told otherwise.
	# This game has a Steam lobby to shut and a peer to close first — see
	# `_notification` and docs/decisions.md D71.
	get_tree().auto_accept_quit = false

	apply_stored_display()
	add_dev_overlay_if_wanted()
	_glossary_pointer = GlossaryPointerScene.instantiate()
	add_child(_glossary_pointer)
	_glossary_pointer.term_requested.connect(_on_glossary_pointer_term_requested)
	warm_up_steam()

	# An invite accepted while the game was closed launches it with
	# `+connect_lobby <id>`, and that has to work in a release build — which
	# is why it is not a `LaunchArgs` flag. See docs/decisions.md D69.
	_pending_invite = SteamService.lobby_from_command_line(OS.get_cmdline_args())
	_pending_launch = LaunchArgs.from_command_line()

	if _splash_is_wanted():
		show_splash()
		return
	_open_first_screen()


## Puts the saved resolution and fullscreen state onto the window.
##
## **Runs before anything is shown**, so a player never sees one frame of the
## default window before it jumps to their own size.
##
## `DisplayMode` does nothing under the headless display server, so a test
## that instantiates `Main` does not put the test runner fullscreen.
func apply_stored_display() -> void:
	var stored: UserSettings = UserSettings.load_from()
	DisplayMode.apply(get_window(), stored.resolution, stored.fullscreen)


## Whether to show the studio logo before anything else.
##
## **Not in a test or a headless run**, which have no display to show it on.
##
## **Not when the game was launched into something.** An accepted invite is a
## player asking for one particular lobby, and `--host` / `--join` are the
## development flags used to put two windows up in a hurry — several times a
## minute, on a bad afternoon. A logo in front of either is a toll.
func _splash_is_wanted() -> bool:
	if not DisplayMode.has_a_real_window():
		return false
	if _pending_invite != 0:
		return false
	return _pending_launch.mode == LaunchArgs.Mode.MENU


## Shows the studio logo. Public so it can be looked at without restarting the
## game.
func show_splash() -> void:
	var splash: SplashScreen = SplashScene.instantiate()
	splash.finished.connect(_on_splash_finished)
	_swap(splash)


func _on_splash_finished() -> void:
	_open_first_screen()


## Whatever the game was launched to do: join an invited lobby, obey a
## development flag, or show the menu.
func _open_first_screen() -> void:
	if _pending_invite != 0:
		var lobby: int = _pending_invite
		_pending_invite = 0
		join_online_game(lobby)
		return
	apply_launch_args(_pending_launch)


## Starts Steam now rather than the first time somebody opens Join Game.
##
## **The fault this fixes.** Initialising Steam takes long enough to see, and it
## was happening on the click that opens the lobby list, so the panel visibly
## stalled the first time it was opened in a session. Reported from play. At
## launch the same pause hides inside the time the window takes to appear.
##
## **Why it was not already done.** D59 ruled out making `SteamService` an
## autoload, because an autoload would initialise Steam for every run including
## every test. That is still right, and it ruled out slightly more than it
## needed to: the service can be started early in a real game without being an
## autoload.
##
## **Does nothing under the headless display server**, which is the whole test
## suite. The suite has to pass on a machine with no Steam client and no plugin
## (D14), so a run that instantiates `Main` must not reach for Steam.
##
## **The answer is deliberately thrown away.** Steam being closed is an
## ordinary thing, not a failure to report, and the player finds out when they
## go looking for a game — the browser already explains it there. Announcing it
## at launch would be reporting a problem nobody has yet.
func warm_up_steam() -> void:
	if not DisplayMode.has_a_real_window():
		return
	steam_service().start()


## Pins the direct-connection panel to the corner, in development builds only.
##
## `OS.is_debug_build()` is false in anything the `Windows Release` preset
## produces, so a player who bought the game never sees it.
##
## **It goes on a `CanvasLayer` of its own, and that matters twice.** The first
## version made it an ordinary child of this node, which is a
## `MarginContainer`, and it was unusable: a container lays out its `Control`
## children, so the panel was stretched to fill the screen instead of sitting
## where its offsets said, and every screen swap added the new screen *after*
## it, so the screen drew on top and swallowed the clicks. A `CanvasLayer` is
## not a `Control`, so no container touches it, and a high `layer` draws above
## everything regardless of child order. This is the same arrangement as the
## separate canvas such overlays get in Unity.
##
## **It shows on the title screen only**, like the Unity original that this
## follows: a session can only be started from there, and in a match it would
## be sitting over the board.
func add_dev_overlay_if_wanted() -> void:
	if not OS.is_debug_build():
		return

	_dev_layer = CanvasLayer.new()
	_dev_layer.layer = DEV_OVERLAY_LAYER
	add_child(_dev_layer)

	_dev_overlay = DevOverlayScene.instantiate()
	_dev_overlay.host_requested.connect(_on_dev_host_requested)
	_dev_overlay.join_requested.connect(_on_dev_join_requested)
	_dev_layer.add_child(_dev_overlay)


## The direct-connection panel, or null in a release build. For tests.
func dev_overlay() -> DevOverlay:
	return _dev_overlay


## Obeys `--host` / `--join` if they were given, otherwise shows the menu.
##
## Separate from `_ready` and taking its arguments explicitly so the behaviour can
## be tested without a command line. `from_command_line()` returns MENU in a
## release build, so a shipped game always lands here on the menu.
func apply_launch_args(launch: LaunchArgs) -> void:
	_launch = launch
	match launch.mode:
		LaunchArgs.Mode.HOST:
			_report_launch_problem(
				host_match(launch.host_settings(), launch.resolved_name(), launch.port)
			)
		LaunchArgs.Mode.JOIN:
			_report_launch_problem(
				join_match(launch.address, launch.port, launch.resolved_name())
			)
		_:
			show_menu()


## A failed auto-host or auto-join falls back to the menu with the reason on it.
## Leaving a blank screen would be a miserable way to discover that a port is
## busy.
func _report_launch_problem(problem: String) -> void:
	if problem.is_empty():
		return
	show_menu()
	_report_to_menu(problem)


# ------------------------------------------------------------------- escape
#
# Until this existed the only way out of a match was to close the window, which
# made every test of a second game a restart of the whole program.

## Escape means "back out of where I am".
##
## This lives on the screen host rather than on each screen because what to back
## out *to* is the host's business — the screens deliberately know nothing about
## one another.
##
## Overlays get first refusal. Godot delivers unhandled input from the deepest
## node upwards, so a confirmation or the loan panel, both of which are
## descendants of the current screen, takes Escape and marks it handled before
## it reaches here.
func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode != KEY_ESCAPE:
		return
	if _screen == null or _screen is MainMenu:
		# Already as far back as there is. Left unhandled on purpose, so Escape
		# stays available to anything else that wants it on the title screen.
		return

	accept_event()
	if _session == null:
		# The Steam browser and the result screen hold nothing that can be lost,
		# so backing out of them needs no ceremony.
		show_menu()
		return
	show_pause_menu()


## A right-click on a term opens the glossary at it (D416). In a match only:
## the glossary is a page of the pause menu, which needs a match under it.
func _on_glossary_pointer_term_requested(term: String) -> void:
	if _session == null:
		return
	show_pause_menu()
	_pause_menu.show_glossary_at(term)


## The glossary's pointer watcher. For tests.
func glossary_pointer() -> GlossaryPointer:
	return _glossary_pointer


## Opens the pause overlay over a match.
##
## **Escape used to go straight to "leave the game?"**, which made the only key
## that does anything mid-match a key that offers to end your game. It now
## opens a menu, and leaving is one choice on it — behind the same
## confirmation as before.
func show_pause_menu() -> void:
	if _pause_menu == null:
		_pause_menu = PauseMenuScene.instantiate()
		add_child(_pause_menu)
		_pause_menu.leave_requested.connect(_ask_about_leaving)
		_pause_menu.quit_requested.connect(_ask_about_quitting)
		_pause_menu.results_requested.connect(show_results)
		_pause_menu.save_requested.connect(_on_save_requested)
	_pause_menu.show_match(_session.state(), _session.local_player_id())
	# Any session holding the whole match: alone, a host, or a client once the
	# host has sent the event bags (D452, D454).
	_pause_menu.offer_save(_session.can_save())
	# Each screen swap adds the new screen last, which would cover this.
	move_child(_pause_menu, -1)
	_pause_menu.open()


## Leaving a match in progress is a real decision, so it asks first.
##
## **It is no longer irreversible**, which is why the wording stops short of
## saying so: REJOIN GAME on the title screen takes you back in, and your seat
## keeps playing while you are gone (decisions.md D110, D111). What it costs is
## the years that resolve without you, which is reason enough to ask.
func _ask_about_leaving() -> void:
	if _leave_prompt == null:
		_leave_prompt = ConfirmPanelScene.instantiate()
		add_child(_leave_prompt)
		_leave_prompt.confirmed.connect(_on_leave_confirmed)
	# Every screen swap adds the new screen as the last child, which would put
	# it over the top of this one. Raising it here keeps it on top without the
	# swap having to know the prompt exists.
	move_child(_leave_prompt, -1)
	_leave_prompt.ask(
		"Leave the game and go back to the title screen?",
		"Leave",
		"Keep playing",
	)


func _on_leave_confirmed() -> void:
	show_menu()


## Quitting to desktop from inside a match asks first.
##
## **Exit to Desktop sits two buttons under one that already asks**, and until
## 2026-11-19 it closed the game on the press. A misclick ended the session,
## which the owner met in play. There is no argument for the asymmetry: both
## buttons end the match you are in, and one of them also ends the program.
##
## **The window's X still does not ask**, and that is not an inconsistency.
## D71's reasoning holds for it exactly: a confirmation in front of a window
## that is already going away is an argument with somebody who has finished.
## What changed is that this is a button inside a menu, reachable by accident,
## which the X is not.
##
## Its own panel rather than the leave prompt's, because `confirmed` is
## connected once and for all and swapping the handler on a shared panel is how
## a yes ends up doing the wrong thing.
func _ask_about_quitting() -> void:
	if _quit_prompt == null:
		_quit_prompt = ConfirmPanelScene.instantiate()
		add_child(_quit_prompt)
		_quit_prompt.confirmed.connect(quit_to_desktop)
	# Raised above whatever was added last, for the same reason the leave
	# prompt is.
	move_child(_quit_prompt, -1)
	_quit_prompt.ask(
		"Leave the game and quit to desktop?",
		"Quit",
		"Keep playing",
	)


## SAVE on the escape menu's save page (D452). A save with the same name is
## replaced, so that case asks first, in its own panel for the reason the quit
## prompt has its own.
func _on_save_requested(save_name: String) -> void:
	var cleaned: String = SaveGame.clean_name(save_name)
	if cleaned.is_empty():
		_pause_menu.show_save_result("Give the save a name.")
		return
	if not SaveGame.exists(cleaned):
		_write_save(cleaned)
		return
	_pending_save_name = cleaned
	if _replace_prompt == null:
		_replace_prompt = ConfirmPanelScene.instantiate()
		add_child(_replace_prompt)
		_replace_prompt.confirmed.connect(_on_replace_confirmed)
	move_child(_replace_prompt, -1)
	_replace_prompt.ask(
		"Replace the save named \"%s\"?" % cleaned,
		"Replace",
		"Cancel",
	)


func _on_replace_confirmed() -> void:
	_write_save(_pending_save_name)


func _write_save(save_name: String) -> void:
	if _session == null or not _session.can_save() or _pause_menu == null:
		return
	var problem: String = SaveGame.write(_session.save_record(save_name))
	if problem.is_empty():
		_pause_menu.show_save_result("Saved as \"%s\"." % save_name, true)
	else:
		_pause_menu.show_save_result(problem)


## The "replace this save?" overlay, or null if no save has ever been about
## to replace another. For tests.
func replace_prompt() -> ConfirmPanel:
	return _replace_prompt


## The "delete this save?" overlay, or null if none has been asked about. For
## tests.
func delete_prompt() -> ConfirmPanel:
	return _delete_prompt


## LOAD on a saved game (D452): the save is read, its game's content loaded,
## and the match carried on where it was saved. A finished match opens on its
## result screen, where it was saved from; anything else on the board.
##
## Public so a test can load a game without the list.
func load_saved_game(path: String) -> void:
	var data: Dictionary = SaveGame.read(path)
	if data.is_empty():
		_report_to_menu("That save could not be read.")
		return
	var library: ContentLibrary = _loaded_library(SaveGame.mode_of(data))
	if library == null:
		_report_to_menu("The game's content could not be loaded.")
		return
	var loaded: SaveGame.Loaded = SaveGame.restore(data, library)
	if not loaded.problem.is_empty():
		_report_to_menu(loaded.problem)
		return
	if loaded.kind == SaveGame.KIND_ONLINE:
		_host_loaded_online(loaded, library)
		return
	var session: LocalSession = LocalSession.from_save(loaded, library)
	if session == null:
		_report_to_menu("That save was made with different content.")
		return

	_discard_session()
	_last_settings = loaded.state.settings
	_mount_session(session)
	if loaded.state.is_over:
		show_results()
	else:
		_show_gameplay()
	_show_content_problems()


## LOAD on a hosted game (D452): asks Steam for an invite-only lobby, and
## carries on in `_on_steam_lobby_created`, as HOST ONLINE does.
func _host_loaded_online(loaded: SaveGame.Loaded, library: ContentLibrary) -> void:
	var service: SteamService = steam_service()
	if not service.is_running():
		var problem: String = service.start()
		if not problem.is_empty():
			_report_to_menu(problem)
			return
	_pending_host_settings = null
	_pending_load = loaded
	_pending_load_library = library
	if not service.lobby_created.is_connected(_on_steam_lobby_created):
		service.lobby_created.connect(_on_steam_lobby_created)
	_watch_the_service(service)
	var menu: MainMenu = _screen as MainMenu
	if menu != null:
		menu.show_status("Creating a lobby...")
	var settings: GameSettings = loaded.state.settings
	# Room for every saved seat, whatever the saved limit says.
	var seats: int = maxi(settings.player_count, loaded.state.players.size())
	service.create_lobby(
		clampi(seats, 1, HostSession.MAX_PLAYERS), settings.game_name, true, settings
	)


## Opens a loaded game's lobby inside a Steam lobby that exists (D452).
## Returns an error string, empty on success.
func host_saved_steam_match(
	lobby_id: int, loaded: SaveGame.Loaded, library: ContentLibrary
) -> String:
	_is_online_match = true
	return _host_saved(_steam_transports.host_in(lobby_id), loaded, library, local_steam_id())


## Opens a loaded game's lobby on a direct connection, for tests and the
## development overlay. Returns an error string, empty on success.
func host_saved_match(loaded: SaveGame.Loaded, library: ContentLibrary, port: int) -> String:
	_is_online_match = false
	var problem: String = _host_saved(EnetTransport.new(port), loaded, library, 0)
	if problem.is_empty():
		_listening_port = port
	return problem


func _host_saved(
	transport: Transport, loaded: SaveGame.Loaded, library: ContentLibrary, steam_id: int
) -> String:
	var online: bool = _is_online_match
	_discard_session()
	_is_online_match = online
	var result: Dictionary = HostSession.from_save(transport, loaded, library, steam_id)
	if not String(result["error"]).is_empty():
		return String(result["error"])
	_last_settings = loaded.state.settings
	_listening_port = 0
	var session: HostSession = result["session"]
	_mount_session(session)
	session.attach_peer(result["peer"])
	_show_lobby()
	_show_content_problems()
	return ""


## MAKE PUBLIC in a loaded game's lobby (D452).
func _on_make_public_requested() -> void:
	if _steam != null and _steam.is_running():
		_steam.make_lobby_public()


## The X on a saved game. Deleting cannot be undone, so it asks first.
func _on_delete_save_requested(path: String, save_name: String) -> void:
	_pending_delete_path = path
	if _delete_prompt == null:
		_delete_prompt = ConfirmPanelScene.instantiate()
		add_child(_delete_prompt)
		_delete_prompt.confirmed.connect(_on_delete_confirmed)
	move_child(_delete_prompt, -1)
	_delete_prompt.ask(
		"Delete the save named \"%s\"? This cannot be undone." % save_name,
		"Delete",
		"Cancel",
	)


func _on_delete_confirmed() -> void:
	SaveGame.delete(_pending_delete_path)
	var menu: MainMenu = _screen as MainMenu
	if menu != null:
		menu.refresh_saves()


## Hands the asking to Steam's own friend picker, which knows who is online.
func _on_invite_requested() -> void:
	if _steam != null and _steam.is_running():
		_steam.open_invite_overlay()


## The "leave the game?" overlay, or null if Escape has never been pressed
## during a match. For tests, and for anything that needs to know whether a
## question is already on screen.
func leave_prompt() -> ConfirmPanel:
	return _leave_prompt


## The pause overlay, or null if Escape has never been pressed during a match.
## For tests.
func pause_menu() -> PauseMenu:
	return _pause_menu


## The "quit to desktop?" overlay, or null if that button has never been
## pressed during a match. For tests.
func quit_prompt() -> ConfirmPanel:
	return _quit_prompt


## The "migrating to new host" overlay, or null if no host has ever walked out
## on this process. For tests.
func migration_notice() -> MigrationNotice:
	return _migration_notice


func show_menu() -> void:
	# Any rejoin that was in flight is not any more. Left set, the next game
	# picked out of the browser would be treated as a return to a match in
	# progress and land on the board instead of in the lobby.
	_rejoining = false
	_discard_session()
	# Whatever happened on the way here - a migration given up on, a lost
	# connection - the title screen is silent (docs/music-player-plan.md §4.7).
	Audio.stop_music()
	var menu: MainMenu = MenuScene.instantiate()
	menu.start_requested.connect(_on_start_requested)
	menu.host_online_requested.connect(_on_host_online_requested)
	menu.browse_online_requested.connect(_on_browse_online_requested)
	menu.join_online_requested.connect(join_online_game)
	menu.rejoin_requested.connect(_on_rejoin_requested)
	menu.quit_requested.connect(quit_to_desktop)
	menu.load_requested.connect(load_saved_game)
	menu.delete_save_requested.connect(_on_delete_save_requested)
	_swap(menu)
	# After the swap: the label is a child of the menu, which has to be in the
	# tree before its scene-unique names resolve.
	menu.show_supporter_note(_steam != null and _steam.owns_supporter_dlc())
	# **Hidden until Steam says the game is still there.** Remembering a lobby
	# is not knowing it is alive, and a button that fails when pressed is worse
	# than one that was never offered. See `_ask_whether_the_remembered_match_is_still_there`.
	menu.offer_rejoin(false)
	_ask_whether_the_remembered_match_is_still_there()


## Starts a match. Public so a test can begin one without driving the menu.
func start_match(settings: GameSettings) -> void:
	_discard_session()
	_last_settings = settings

	var library: ContentLibrary = _loaded_library(settings.mode)
	if library == null:
		return

	_mount_session(LocalSession.create(settings, library))
	_show_gameplay()
	_show_content_problems()


func current_screen() -> Control:
	return _screen


func session() -> GameSession:
	return _session


# -------------------------------------------------------------------- networked
#
# Hosting and joining both end in the same place: a session, mounted here, and
# the lobby screen watching it. What differs is only how the session is built.

## Opens a lobby and shows it. Returns an error string, empty on success.
func host_match(settings: GameSettings, player_name: String, port: int) -> String:
	_discard_session()
	_name_the_match(settings, player_name)
	_last_settings = settings

	var library: ContentLibrary = _loaded_library(settings.mode)
	if library == null:
		return BROKEN_CONTENT

	_is_online_match = false
	var result: Dictionary = HostSession.host(
		EnetTransport.new(port), settings, library, player_name
	)
	if not String(result["error"]).is_empty():
		return String(result["error"])

	_listening_port = port
	var session: HostSession = result["session"]
	_mount_session(session)
	session.attach_peer(result["peer"])
	_show_lobby()
	_show_content_problems()
	return ""


## Connects to somebody else's lobby. An empty return means the socket opened —
## the connection itself is asynchronous and reported by the lobby screen.
func join_match(address: String, port: int, player_name: String) -> String:
	_discard_session()

	var library: ContentLibrary = _loaded_library()
	if library == null:
		return BROKEN_CONTENT

	_is_online_match = false
	var result: Dictionary = ClientSession.join(
		EnetTransport.new(port, address), library, player_name
	)
	if not String(result["error"]).is_empty():
		return String(result["error"])

	_listening_port = 0
	var session: ClientSession = result["session"]
	_mount_session(session)
	session.attach_peer(result["peer"])
	_show_lobby()
	return ""


## Steam, started on first use. Public so a test can see whether anything has
## touched it.
func steam_service() -> SteamService:
	if _steam == null:
		_steam = SteamService.new()
		_steam.name = "SteamService"
		add_child(_steam)
	return _steam


## The shared Steam portraits, or null when Steam has never been started (D277).
## Never made before Steam is, so a cache never ends up without the service.
func _avatar_cache() -> AvatarCache:
	if _avatars == null and _steam != null:
		_avatars = AvatarCache.new(_steam)
	return _avatars


## This player's Steam account, or 0 when Steam is not running.
##
## Carried into an online match so the lobby can show avatars (audit 17.7).
## Nothing else reads it, and a direct connection never has one.
func local_steam_id() -> int:
	if _steam == null or not _steam.is_running():
		return 0
	return _steam.local_steam_id()


## Hands the title screen's lobby list a Steam service.
##
## **The list lives on the title screen now**, under Join Game, rather than on
## a screen of its own reached by a button. Steam is still started here,
## because it is initialised once per process and outlives any screen, and the
## browser has to come up and explain itself on a machine with no Steam at all
## (D14) rather than be refused by the menu.
func show_online_games() -> void:
	var menu: MainMenu = _screen as MainMenu
	if menu == null:
		return
	var service: SteamService = steam_service()
	_watch_the_service(service)
	menu.show_online_games(service)


## Hosts inside a Steam lobby that already exists. Whoever asked for the lobby
## waited for Steam to answer, so by here there is nothing left to wait for.
func host_steam_match(lobby_id: int, settings: GameSettings, player_name: String) -> String:
	_discard_session()
	_name_the_match(settings, player_name)
	_last_settings = settings

	var library: ContentLibrary = _loaded_library(settings.mode)
	if library == null:
		return BROKEN_CONTENT

	_is_online_match = true
	var result: Dictionary = HostSession.host(
		_steam_transports.host_in(lobby_id),
		settings,
		library,
		player_name,
		local_steam_id(),
	)
	if not String(result["error"]).is_empty():
		return String(result["error"])

	_listening_port = 0
	var session: HostSession = result["session"]
	_mount_session(session)
	session.attach_peer(result["peer"])
	_show_lobby()
	_show_content_problems()
	return ""


## Joins a Steam host, whether this is a first join or a reconnection after the
## host changed.
##
## `reconnecting` means this is a return to a match rather than an arrival at a
## new one — one of several attempts at a host that has just taken over, or a
## player pressing REJOIN GAME. It changes two things. The Steam lobby is
## **kept**, because it is the lobby the match is in rather than one being left
## behind. And no screen is swapped: whatever is on screen stays until a welcome
## actually arrives, because a half-built session would otherwise put an empty
## lobby or an empty market up on every attempt. The caller shows the right
## screen when the welcome lands — `_process` for a migration,
## `_on_rejoin_landed` for a rejoin.
func join_steam_match(
	lobby_id: int,
	owner_steam_id: int,
	player_name: String,
	reconnecting: bool = false,
) -> String:
	_discard_session(reconnecting)
	_online_host_steam_id = owner_steam_id

	var library: ContentLibrary = _loaded_library()
	if library == null:
		return BROKEN_CONTENT

	_is_online_match = true
	var result: Dictionary = ClientSession.join(
		_steam_transports.client_to(lobby_id, owner_steam_id),
		library,
		player_name,
		local_steam_id(),
	)
	if not String(result["error"]).is_empty():
		return String(result["error"])

	_listening_port = 0
	var session: ClientSession = result["session"]
	_mount_session(session)
	session.attach_peer(result["peer"])
	if reconnecting:
		return ""
	_show_lobby()
	return ""


# ------------------------------------------------------------- hosting online
#
# Creating a Steam lobby is asynchronous: ask, then wait for Steam to call
# back with an id. That wait lives here rather than in the Transport (D59),
# and it lives in `Main` rather than on a screen because the screen it was
# asked from is gone by the time the answer arrives.

## Host a game other people reach through Steam, with the settings from Create
## Game. The lobby does not exist yet, so this asks for one and continues in
## `_on_steam_lobby_created`.
func _on_host_online_requested(settings: GameSettings) -> void:
	_pending_host_settings = settings
	_pending_load = null

	var service: SteamService = steam_service()
	if not service.is_running():
		var problem: String = service.start()
		if not problem.is_empty():
			_report_to_menu(problem)
			return

	if not service.lobby_created.is_connected(_on_steam_lobby_created):
		service.lobby_created.connect(_on_steam_lobby_created)
	_watch_the_service(service)

	# Steam takes a moment, and a button that does nothing visible reads as
	# broken.
	var menu: MainMenu = _screen as MainMenu
	if menu != null:
		menu.show_status("Creating a lobby...")

	# Ten players including the host, matching the match limit. The lobby
	# carries the host's chosen name so the browser can show it.
	# The host's chosen limit, clamped to what a match can actually hold. The
	# port used to pass the maximum unconditionally, so a host who wanted a
	# three-player game could not stop a fourth joining (audit 17.4).
	service.create_lobby(
		clampi(settings.player_count, 1, HostSession.MAX_PLAYERS),
		settings.game_name,
		settings.invite_only,
		settings,
	)


## Listens to the Steam service. Connected once, from wherever Steam is first
## needed, because these answers can arrive when no screen is expecting them:
## an invite accepted mid-menu, a host leaving mid-lobby.
##
## **`lobby_failed` belongs here, and used to be connected only when hosting.**
## A join Steam refused emitted its reason - "That game no longer exists.",
## worded with some care in `SteamService._why_refused` - to nobody at all, so
## picking a stale game out of the browser reported nothing and looked like a
## button that did not work. Found while building REJOIN GAME, which must fail
## with a sentence rather than in silence. See docs/decisions.md D112.
func _watch_the_service(service: SteamService) -> void:
	if service.lobby_member_left.is_connected(_on_steam_lobby_member_left):
		return
	service.lobby_member_left.connect(_on_steam_lobby_member_left)
	service.lobby_joined.connect(_on_steam_lobby_joined)
	service.lobby_failed.connect(_on_steam_lobby_failed)
	service.lobby_details.connect(_on_steam_lobby_details)
	service.invited_to.connect(_on_steam_invited_to)


## Somebody left the Steam lobby. Only the host leaving matters, and it now
## starts a migration rather than ending the game. See docs/decisions.md D105.
##
## **This is the only thing that reports it over Steam.** A direct connection
## raises `server_disconnected` and the session acts on that; Steam's
## peer-to-peer session just goes quiet. Without this a client sat on a lobby
## or a board that had silently stopped being connected to anything, which is
## what `ClientSession`'s join timeout was written to catch — that timeout is
## now a backstop rather than the mechanism. See docs/decisions.md D68.
func _on_steam_lobby_member_left(steam_id: int) -> void:
	if steam_id == 0 or steam_id != _online_host_steam_id:
		return
	if _session == null or _session is HostSession:
		return
	_online_host_steam_id = 0
	print(MIGRATION_LOG, "Steam says host %d left the lobby." % steam_id)
	_begin_migration(steam_id)


# ------------------------------------------------------------- host migration
#
# The host walked out. Steam hands the lobby to one of the remaining members
# on its own, so nobody votes and nobody has to agree: every client asks Steam
# the same question until it answers, then either starts hosting or joins
# whoever Steam picked. `LobbyMigration` is that decision, tested on its own in
# test_lobby_migration.gd; this is the plumbing round it.
#
# See docs/decisions.md D105.

## Holds on to the match and starts asking Steam who owns the lobby now.
##
## **The match is kept, not re-fetched.** This client already holds a complete
## copy of it (`state_sync.gd`), which is the whole reason migration is
## possible: if this process turns out to be the new host, it promotes what it
## has rather than asking anybody for it.
##
## `if_nobody_takes_over` is what the player is told if it is given up on. A
## migration begun from a closed connection passes the session's own reason,
## because the host may never have left: this player's connection may be the
## one that dropped (D449).
func _begin_migration(
	departed_steam_id: int, if_nobody_takes_over: String = HOST_LEFT
) -> void:
	var client: ClientSession = _session as ClientSession
	var lobby_id: int = _steam.current_lobby() if _steam != null else 0
	if client == null or lobby_id == 0 or local_steam_id() == 0:
		# No Steam lobby to be handed on, or no account to be handed it. A
		# direct connection ends here, as it always did.
		_on_connection_ended(if_nobody_takes_over)
		return

	# **The results page counts as being in a match**, which is the fault this
	# answers: a player reading the final standings when the host walked out was
	# put back into a *lobby* for the match they had just finished — named after
	# it, and offering to start it again. A finished match is still a match to be
	# carried over; what changes is only which screen it is shown on, and that is
	# decided by `_show_the_screen_for` rather than here. See decisions.md D122.
	_migrating_in_match = _screen is GameplayScreen or _screen is GameOverScreen
	_migrating_state = client.state()
	_migrating_rng_state = client.rng_state()
	_migrating_draws = client.draw_record()
	_migrating_player_id = client.local_player_id()
	_migrating_messages = client.messages()
	_migrating_music = client.music()
	_migration = LobbyMigration.new(local_steam_id(), departed_steam_id)
	_migration_departed = departed_steam_id
	_migration_gave_up_reason = if_nobody_takes_over
	_reconnect_attempted = false
	print(MIGRATION_LOG, "host %d left lobby %d. Asking Steam who owns it now." % [
		departed_steam_id, lobby_id
	])
	print(MIGRATION_LOG, "this player is %d, in a %s." % [
		local_steam_id(), "match" if _migrating_in_match else "lobby"
	])
	_since_last_poll = MIGRATION_POLL_SECONDS
	_announce_the_migration(0)


func _process(delta: float) -> void:
	# Before the migration guard below, because the title screen's question is
	# asked when there is no migration at all - which is almost always.
	_tick_the_rejoin_check(delta)

	if _migration == null:
		return

	# Already decided to host, and waiting for the old peer to let go of the
	# port before putting a new one on it.
	if _hosting_in >= 0.0:
		_hosting_in -= delta
		if _hosting_in <= 0.0:
			_hosting_in = -1.0
			_start_hosting_the_moved_lobby()
		return

	_migration.wait(delta)
	_since_last_poll += delta
	if _since_last_poll < MIGRATION_POLL_SECONDS:
		return
	_since_last_poll = 0.0

	# An attempt that has landed ends the migration, so a connection made a
	# moment ago is not torn down to make another. Only an attempt made *by
	# this migration* counts: the session left over from the departed host is
	# also "joined", and taking that as success is the fault D108 was.
	if _reconnect_attempted:
		var client: ClientSession = _session as ClientSession
		if client != null and client.has_joined():
			_settle_in_behind_the_new_host()
			return

	var lobby_id: int = _steam.current_lobby() if _steam != null else 0
	var owner: int = _steam.lobby_owner(lobby_id) if lobby_id != 0 else 0
	var still_listed: bool = (
		lobby_id != 0 and _steam.is_lobby_member(lobby_id, _migration_departed)
	)
	var step: LobbyMigration.Step = _migration.next_step(owner, still_listed)
	if LobbyMigration.is_settled(step) and step != LobbyMigration.Step.GAVE_UP:
		_announce_the_migration(owner)
	if step == LobbyMigration.Step.BECOME_HOST:
		_stand_down_to_host(lobby_id)
	elif step == LobbyMigration.Step.JOIN_NEW_HOST:
		_try_the_new_host(lobby_id, owner)
	elif step == LobbyMigration.Step.GAVE_UP:
		_give_up_on_migration(_migration_gave_up_reason)


## Steam made this player the owner, so this process carries the match on.
## Closes the old connection and starts the clock on hosting.
##
## **The two halves are deliberately not in the same frame.** See
## `NEW_HOST_START_SECONDS`: a listen socket opened while the old peer is still
## letting go of the port comes up dead, and a dead listen socket looks exactly
## like a working game to the player holding it.
func _stand_down_to_host(lobby_id: int) -> void:
	print(MIGRATION_LOG, "Steam made this player the owner. Taking over.")
	_hosting_lobby = lobby_id
	_hosting_in = NEW_HOST_START_SECONDS
	# Keeps the Steam lobby: it is the thing being taken over, and leaving it
	# would be leaving the game this is trying to save.
	_discard_session(true)


func _start_hosting_the_moved_lobby() -> void:
	var lobby_id: int = _hosting_lobby
	_hosting_lobby = 0

	var mode: GameMode.Value = GameMode.Value.BASE
	if _migrating_state != null and _migrating_state.settings != null:
		mode = _migrating_state.settings.mode
	var library: ContentLibrary = _loaded_library(mode)
	if library == null:
		_give_up_on_migration(BROKEN_CONTENT)
		return

	var in_match: bool = _migrating_in_match
	var state: GameState = _migrating_state
	var rng_state: int = _migrating_rng_state
	var draws: Dictionary = _migrating_draws
	var my_player_id: StringName = _migrating_player_id
	var messages: MessageBook = _migrating_messages
	var music: MusicDeck = _migrating_music
	_end_migration()

	_is_online_match = true

	var result: Dictionary = {}
	if in_match:
		print(MIGRATION_LOG, "continuing the match from this client's own copy.")
		result = HostSession.take_over(
			_steam_transports.host_in(lobby_id),
			state,
			library,
			my_player_id,
			rng_state,
			draws,
		)
	else:
		# **A lobby is re-hosted, not taken over.** Nobody has a position yet,
		# so there is nothing to preserve and the others can simply rejoin as
		# they would any new game. The settings are the ones they were already
		# looking at, so the lobby they come back to is the same game.
		var settings: GameSettings = GameSettings.new()
		if state != null and state.settings != null:
			settings = state.settings
		# A lobby that somehow arrived unnamed would otherwise be headed
		# "LOBBY", which is the lobby screen's last resort rather than a name.
		_name_the_match(settings, _steam_name())
		_last_settings = settings
		result = HostSession.host(
			_steam_transports.host_in(lobby_id),
			settings,
			library,
			_steam_name(),
			local_steam_id(),
		)

	if not String(result["error"]).is_empty():
		_give_up_on_migration(String(result["error"]))
		return

	_listening_port = 0
	var session: HostSession = result["session"]
	# Same seat, same match, so the conversations carry on (D197). A re-hosted
	# lobby has had no match to talk in yet.
	if in_match and messages != null:
		session.adopt_messages(messages)
	if in_match:
		session.adopt_music(music)
	_mount_session(session)
	session.attach_peer(result["peer"])
	if not in_match and state != null:
		# A re-hosted lobby starts empty. The people come back by themselves;
		# the bots have to be put back (D464).
		for _bot: int in state.players.size() - state.people().size():
			session.add_bot()
	print(MIGRATION_LOG, "now hosting the moved %s as %s." % [
		"match" if in_match else "lobby", my_player_id
	])

	# **Now that this process owns the lobby, it has to say what the lobby
	# is.** The player who left may have shut it down on the way out, so a
	# migrated lobby has to be advertised again or nobody can find it - the
	# first fault reported from play (D106). A match that was already under way
	# wants the opposite: unlisted, but still reachable by somebody coming back
	# for their seat.
	#
	# **A finished match is a third case.** It is not joinable and it is not
	# going to be, so it is marked finished rather than merely unlisted — the
	# same thing `_on_match_finished` says, for the same reason: a player who
	# was away when it ended must not be offered a game to go back into (D115).
	# Without this a handover during the results quietly undid that.
	if _steam != null and _steam.is_running():
		var state_now: GameState = _session.state()
		if not in_match:
			_steam.reopen_lobby_to_the_browser(_last_settings)
		elif state_now != null and state_now.is_over:
			_steam.mark_lobby_finished()
		else:
			_steam.hide_lobby_from_the_browser()

	_show_the_screen_for(_session.state(), in_match)


## Steam picked somebody else, so this process reconnects to them.
## Tries the new host, and will try again.
##
## **One attempt is not enough**, which is the other half of the fault reported
## from play. Steam needs a moment to route to a host that has only just
## started listening, and an attempt that lands too early fails for good - the
## client sits on "connecting" until its own join timeout gives up. So every
## poll makes another attempt, until one connects or the twenty seconds run
## out. The owner's Unity game does the same, calling `JoinSteamHost` once a
## second for the whole of its reconnect window.
##
## A failure here is not the end of the migration: the next poll tries again.
func _try_the_new_host(lobby_id: int, owner_steam_id: int) -> void:
	# No screen change and the Steam lobby is kept, because this may be one of
	# several attempts and the lobby is where the new host is.
	_reconnect_attempted = true
	print(MIGRATION_LOG, "Steam says %d hosts now. Trying to reach them." % owner_steam_id)
	join_steam_match(lobby_id, owner_steam_id, _steam_name(), true)


## An attempt landed: the new host has welcomed this client back.
##
## **What this player expected is not consulted.** The new host serves whatever
## it holds, which need not be what this client was looking at a moment ago, so
## the screen is chosen from the state that actually arrived. See
## `_show_the_screen_for`.
func _settle_in_behind_the_new_host() -> void:
	print(MIGRATION_LOG, "reconnected to the new host.")
	var client: ClientSession = _session as ClientSession
	var messages: MessageBook = _migrating_messages
	var my_player_id: StringName = _migrating_player_id
	_end_migration()
	if client == null:
		show_menu()
		return
	# Back in the same seat, so this player's conversations come with them
	# (D197). Before the screen is built, because the screen keeps the book it
	# is handed.
	if messages != null and client.local_player_id() == my_player_id:
		client.adopt_messages(messages)
	_show_the_screen_for(client.state(), client.match_is_on())


## Puts a player back on the screen their match calls for, after a handover.
##
## **Three cases, and the screen they were on before is not one of them.** It
## used to be two, read off the old screen's class, which was right only because
## nothing could then produce the third: a client holding a lobby it joined
## after a match ended. The moment anything can — a rematch is the obvious one —
## a two-way answer sends somebody to a board for a game that has not started.
## So the rule is written out in full here, in one place, even though the third
## branch is currently unreachable in play. See docs/decisions.md D122.
##
## `is_over` is first because it outranks the other two: a finished match is
## shown as a result whether or not the host also said the match was on, and a
## reconnecting seat-holder is told both (`host_session.gd`, D116).
##
## `match_is_on` is the host's own word for it rather than anything derived,
## because year 0 is a real year and a lobby's state is indistinguishable from a
## match that has only just begun.
func _show_the_screen_for(state: GameState, match_is_on: bool) -> void:
	if state != null and state.is_over:
		show_results()
	elif match_is_on:
		_show_gameplay()
	else:
		_show_lobby()


## Steam never named an owner, or the new session could not be built. Either
## way the game is over for this player, which is what used to happen the
## moment the host left.
func _give_up_on_migration(reason: String) -> void:
	print(MIGRATION_LOG, "giving up: %s" % reason)
	_end_migration()
	_on_connection_ended(reason)


## Puts the owner's words over the frozen screen (D337): "Migrating to new
## host..." while Steam has not named anybody (`owner_steam_id` 0), and "<name>
## will now host. Migrating..." once it has.
##
## **The new host sees its own name in the second sentence.** No other words
## for that screen have been given, the sentence is still true there, and the
## owner chose to keep it (D337).
##
## A Control child of this node, raised to the top, like the pause menu: it
## has to sit over whichever screen froze, and the board, the lobby and the
## results all freeze alike.
func _announce_the_migration(owner_steam_id: int) -> void:
	if _migration_notice == null:
		_migration_notice = MigrationNoticeScene.instantiate()
		add_child(_migration_notice)
	move_child(_migration_notice, -1)
	if owner_steam_id == 0:
		_migration_notice.show_waiting()
	else:
		_migration_notice.show_new_host(
			LobbyMigration.new_host_name(_migrating_state, owner_steam_id)
		)


## Every way out of a migration comes through `_end_migration` - the match
## resumed here, resumed behind somebody else, or was given up on - so this is
## the one place the notice is taken down.
func _end_migration() -> void:
	if _migration_notice != null:
		_migration_notice.hide_notice()
	_migration = null
	_migration_departed = 0
	_migration_gave_up_reason = HOST_LEFT
	_hosting_in = -1.0
	_hosting_lobby = 0
	_reconnect_attempted = false
	_migrating_state = null
	_migrating_rng_state = 0
	_migrating_draws = {}
	_migrating_player_id = &""
	_migrating_messages = null
	_migrating_music = null
	_migrating_in_match = false


## Steam has made the lobby. Now there is something to host in.
func _on_steam_lobby_created(lobby_id: int) -> void:
	if _pending_load != null:
		var loaded: SaveGame.Loaded = _pending_load
		var library: ContentLibrary = _pending_load_library
		_pending_load = null
		_pending_load_library = null
		var load_problem: String = host_saved_steam_match(lobby_id, loaded, library)
		if load_problem.is_empty():
			return
		show_menu()
		_report_to_menu(load_problem)
		return
	if _pending_host_settings == null:
		return
	var settings: GameSettings = _pending_host_settings
	_pending_host_settings = null

	var problem: String = host_steam_match(lobby_id, settings, _steam_name())
	if problem.is_empty():
		return
	show_menu()
	_report_to_menu(problem)


func _on_steam_lobby_failed(reason: String) -> void:
	_pending_host_settings = null
	_pending_load = null
	_pending_load_library = null
	# Whatever was being waited for is not coming, so nothing downstream should
	# still believe a join or a rejoin is in flight.
	_pending_join_lobby = 0
	_rejoining = false
	if _screen is MainMenu:
		_report_to_menu(reason)
		return
	show_menu()
	_report_to_menu(reason)


func _on_browse_online_requested() -> void:
	show_online_games()


## Who this process connected to when joining an online game, so that Steam
## reporting them leaving can be recognised as the host going away.
##
## Recorded rather than read back from `getLobbyOwner`: when a lobby's owner
## leaves, **Steam promotes another member to owner automatically**, so by the
## time the departure is reported the lobby already belongs to somebody else.
## Steam lobby ownership and being this game's host are different things, and
## only the second one matters here. See docs/decisions.md D68.
var _online_host_steam_id: int = 0

## Where a Steam match's transport comes from. Replaced in tests, which must
## never reach the Steam API - see `SteamTransportSource`.
var _steam_transports: SteamTransportSource = SteamTransportSource.new()

## A host migration under way, or null when there is none.
##
## Everything below it is the match as it stood when the host left, held on to
## while Steam decides who takes over. A `GameState` is RefCounted, so keeping
## this reference is what stops the departing session taking the match with it.
## See docs/decisions.md D105.
var _migration: LobbyMigration = null

## Who left, and what to tell the player if nobody takes over. See
## `_begin_migration`.
var _migration_departed: int = 0
var _migration_gave_up_reason: String = HOST_LEFT
var _migrating_state: GameState = null
var _migrating_rng_state: int = 0
## And its event bags (D454).
var _migrating_draws: Dictionary = {}
var _migrating_player_id: StringName = &""

## This machine's messages, kept from the departing session so the one that
## replaces it can carry on with them (D197). Nothing crosses the wire: each
## machine keeps its own, as it always did.
var _migrating_messages: MessageBook = null

## This machine's copy of the music player, for the same reason: a new host
## carries the match's music on from it (docs/music-player-plan.md §4.6).
var _migrating_music: MusicDeck = null

## Whether the match had actually started. A lobby has no position to preserve,
## so it migrates by re-hosting; a match in progress is taken over.
var _migrating_in_match: bool = false

## Steam is asked who owns the lobby on a timer rather than every frame, and
## every ask is also another attempt to reconnect. One second, the owner's
## Unity game's `ReconnectRetrySeconds`.
const MIGRATION_POLL_SECONDS: float = 1.0
var _since_last_poll: float = 0.0

## How long to let the old connection die before opening a listen socket in its
## place. Half a second, the owner's Unity game's `NewHostStartDelaySeconds`.
##
## **This is not politeness, it is the fault reported from play.** Closing a
## Steam peer and hosting in the same frame produced a host that reported no
## error, played perfectly well by itself, and accepted no connections at all -
## the virtual port was still held by the peer that was on its way out. The
## Unity game carries the same constant for the same reason.
const NEW_HOST_START_SECONDS: float = 0.5

## Prefix on the migration's own log lines.
##
## **Migration is the one thing in this game that cannot be watched.** It
## happens on somebody else's machine, in the seconds after a host walks out,
## and every visible symptom of it going wrong looks like a symptom of
## something else - a board that stops updating, a player who cannot connect, a
## game that carries on single-handed. Three faults were diagnosed from
## guesswork before this existed. These lines land in the log file (see
## development.md §10), which is the only account of what actually happened.
const MIGRATION_LOG: String = "[migration] "

## What a player is told when the host left and nobody could take over.
const HOST_LEFT: String = "The host left the game."


## Counting down to opening that listen socket, or negative when not.
var _hosting_in: float = -1.0
var _hosting_lobby: int = 0

## Whether this migration has actually tried to reconnect yet.
##
## **Without this the migration ends the instant it starts.** The session still
## mounted when the host leaves is a client that has joined - it joined the
## host who just left - so "is the client connected?" answers yes before
## anything has been attempted, and the migration congratulates itself and
## stops. The symptom is a lobby that never migrates, still showing the
## departed player as host, until the dead connection finally times out. See
## docs/decisions.md D108.
var _reconnect_attempted: bool = false

## Whether the match on screen is being carried by Steam. Decides whether a
## lobby offers to invite anybody: there is nothing to invite through on a
## local game.
var _is_online_match: bool = false

## The Steam lobby we have asked to be let into, or 0. Held because the answer
## arrives on a signal with no memory of who asked.
var _pending_join_lobby: int = 0

## Reports what the local player earns in the match on screen. Replaced with
## each new match, so it never reports against a session that has ended.
var _achievements: AchievementReporter


## The player's Steam display name.
##
## **An online game names you from your Steam account**, never from the title
## screen's name field. That field exists for local games, where there is no
## account to ask. The rebuilt menu briefly used it for both, so a Steam game
## showed everybody as "Player" — or as whatever had been typed for an earlier
## local game, which was worse, because it looked deliberate. See
## docs/decisions.md D66.
func _steam_name() -> String:
	var persona: String = ""
	if _steam != null:
		persona = _steam.persona_name().strip_edges()
	if persona.is_empty():
		return "Player"
	return persona


## Gets into a Steam lobby and then into the match inside it.
##
## Public and taking only a lobby id, because there are three ways to arrive
## here and only one of them has a screen attached: picking a game from the
## list, accepting an invite while the game is running, and being launched by
## an invite from cold. See docs/decisions.md D69.
##
## Joining is asynchronous — the owner cannot be read until Steam says we are
## in — so this asks and continues in `_on_steam_lobby_joined`.
func join_online_game(lobby_id: int) -> void:
	if lobby_id == 0:
		return
	_pending_join_lobby = lobby_id

	var service: SteamService = steam_service()
	if not service.is_running():
		var problem: String = service.start()
		if not problem.is_empty():
			_pending_join_lobby = 0
			show_menu()
			_report_to_menu(problem)
			return

	_watch_the_service(service)
	service.join_lobby(lobby_id)


## Steam has let us into the lobby. Now there is an owner to connect to.
func _on_steam_lobby_joined(lobby_id: int) -> void:
	if _pending_join_lobby != lobby_id:
		return
	_pending_join_lobby = 0

	if _rejoining:
		_rejoin_the_match(lobby_id)
		return

	var problem: String = join_steam_match(
		lobby_id, _steam.lobby_owner(lobby_id), _steam_name()
	)
	if problem.is_empty():
		return
	show_menu()
	_report_to_menu(problem)


# ----------------------------------------------------------------- rejoining
#
# A player who dropped out of a match gets back into it from the title screen.
# The host side of this already existed for host migration: `_slot_to_reclaim`
# matches an arriving Steam ID against the roster and hands back the seat it
# belongs to, with the position the match has gone on building for it (D110).
#
# What was missing was a way to arrive. A match in progress is deliberately
# absent from the lobby browser (D67), so there was no route to it from inside
# the game. There is nothing to invent, though: the lobby is unlisted and still
# joinable (D106), so a remembered lobby id is the whole mechanism. See
# docs/decisions.md D111.

## Whether a rejoin is in flight, which decides what `_on_steam_lobby_joined`
## does with the lobby and which screen the welcome lands on.
var _rejoining: bool = false

## Where the remembered match is kept. Replaced in tests, which must not write
## over the player's own record - running the suite would otherwise either wipe
## a match they meant to go back to or invent one that does not exist. The same
## kind of seam as `_steam_transports`. Starts from `LastMatch.file_path`, which
## the test run has already moved, so a test that forgets to set this still
## cannot reach the player's file (D316).
var _last_match_path: String = LastMatch.file_path


# ------------------------------------------- is the remembered game still on?
#
# **Remembering a lobby is not knowing it is still there**, and the first
# version behaved as though it were. Reported from play on 2026-11-18, after
# the feature itself worked: a player who left a game they were the last one in
# came back to a title screen still offering it, pressed the button, and was
# told the game no longer exists. The record outlived the match and nothing
# ever asked.
#
# So the record is a candidate and Steam is the authority. `requestLobbyData`
# answers for a lobby this process is not in, which is the only way to tell a
# match still being played from one that ended - neither is in the browser.
# The button appears when the answer comes back good, and goes away again when
# it stops being. See docs/decisions.md D115.

## How often the title screen re-asks. Five seconds, so a match that ends while
## somebody is sitting on the menu takes the button away promptly, and a Steam
## hiccup that hid it puts it back just as promptly.
const REJOIN_CHECK_SECONDS: float = 5.0
var _since_rejoin_check: float = 0.0


## Asks Steam whether the remembered lobby is still a game worth offering.
##
## **Three answers, and only one of them offers the button.** It is still being
## played, so offer it. It is definitely gone - the lobby no longer exists, or
## its match is over - so forget the record and stop offering it for good.
## Or Steam did not answer, which is not evidence of anything: leave the record
## alone and try again on the next tick. Failing closed that way means a player
## never presses a button that cannot work, and a flicker of a bad connection
## costs them five seconds rather than their seat.
func _ask_whether_the_remembered_match_is_still_there() -> void:
	_since_rejoin_check = 0.0
	if not LastMatch.load_from(_last_match_path).exists():
		return
	if _steam == null or not _steam.is_running():
		# Nothing to ask, and nothing proved: with Steam closed they could not
		# rejoin anything anyway, so the button stays off and the record stays.
		return
	# **The title screen is the one place that needs Steam without having asked
	# for it.** Everywhere else reaches the service through hosting, browsing or
	# joining, each of which connects the signals on the way past. A cold start
	# lands here first, and without this the question goes out and the answer
	# has nowhere to arrive.
	_watch_the_service(_steam)
	_steam.request_lobby_details(LastMatch.load_from(_last_match_path).lobby_id)


## Steam answered. Show the button, or throw the record away.
func _on_steam_lobby_details(lobby_id: int, exists: bool, state: String) -> void:
	var remembered: LastMatch = LastMatch.load_from(_last_match_path)
	if not remembered.exists() or remembered.lobby_id != lobby_id:
		# An answer about something else, or about a match already forgotten.
		return

	if exists and state != SteamService.STATE_OVER:
		_offer_rejoin_on_the_menu(true)
		return

	# The lobby is gone, or everybody in it is looking at a result screen.
	# Either way there is no game to go back into, and this is the one kind of
	# failure that is worth acting on - see `LastMatch.forget`.
	LastMatch.forget(_last_match_path)
	_offer_rejoin_on_the_menu(false)


## Shows or hides the button, if the title screen is still what is on screen.
## The answer can arrive after the player has moved on, and a menu that is no
## longer there has nothing to show.
func _offer_rejoin_on_the_menu(can_rejoin: bool) -> void:
	var menu: MainMenu = _screen as MainMenu
	if menu != null:
		menu.offer_rejoin(can_rejoin)


## Keeps the question current while the player sits on the title screen, so a
## match that ends out there takes its button with it.
##
## Does nothing anywhere else: there is no button on any other screen, and a
## rejoin already under way is not something to second-guess.
func _tick_the_rejoin_check(delta: float) -> void:
	if not (_screen is MainMenu) or _rejoining:
		return
	_since_rejoin_check += delta
	if _since_rejoin_check < REJOIN_CHECK_SECONDS:
		return
	_ask_whether_the_remembered_match_is_still_there()


## The player pressed REJOIN GAME.
##
## Nothing is checked about whether the match is still there. Steam answers that
## when the lobby is joined, and the host answers whether the seat is still this
## player's; both refusals arrive as a sentence on the title screen. Guessing
## here would only be a second, worse opinion.
func _on_rejoin_requested() -> void:
	var remembered: LastMatch = LastMatch.load_from(_last_match_path)
	if not remembered.exists():
		return

	_rejoining = true
	# Steam takes a moment to let anybody into a lobby, and a button that does
	# nothing visible reads as broken.
	var menu: MainMenu = _screen as MainMenu
	if menu != null:
		if remembered.game_name.strip_edges().is_empty():
			menu.show_status("Rejoining...")
		else:
			menu.show_status("Rejoining %s..." % remembered.game_name)

	join_online_game(remembered.lobby_id)


## In the lobby, and the match inside it is the one to get back into.
##
## **The lobby owner is read now rather than remembered**, so a match that has
## changed hands since this player left is rejoined through whoever is hosting
## it today. That falls out of migration having been built first: Steam names
## the owner and the new host is the owner (D104).
func _rejoin_the_match(lobby_id: int) -> void:
	var problem: String = join_steam_match(
		lobby_id, _steam.lobby_owner(lobby_id), _steam_name(), true
	)
	if not problem.is_empty():
		_give_up_on_rejoin(problem)
		return

	var client: ClientSession = _session as ClientSession
	if client == null:
		_give_up_on_rejoin("Could not rejoin that game.")
		return
	client.joined.connect(_on_rejoin_landed)
	client.connection_lost.connect(_give_up_on_rejoin)


## The host welcomed this player back, so put the board up.
##
## **The board, not the lobby.** A match is only remembered once it has reached
## the playing screen (`_remember_this_match`), so there is no lobby for a
## rejoin to land in: the host has closed it and `_slot_to_reclaim` is the only
## way back in. A player whose match has finished never gets here — the host
## turns them away with a reason instead.
func _on_rejoin_landed(_player_id: StringName) -> void:
	_rejoining = false
	_stop_watching_the_rejoin()
	_show_gameplay()


## Steam would not let us in, the host would not have us back, or the welcome
## never came. The reason goes on the title screen.
##
## The remembered match is **not** forgotten here. A relay having a bad minute
## would otherwise destroy the only route back into a game that is still being
## played, and a button that says "That game no longer exists." is the smaller
## problem. See `LastMatch.forget`.
func _give_up_on_rejoin(reason: String) -> void:
	_rejoining = false
	_stop_watching_the_rejoin()
	_on_connection_ended(reason)


## Takes the rejoin's handlers off the session, because from here on it is an
## ordinary client and the playing screen reports its own lost connections.
## Left connected, a disconnect an hour later would be answered twice.
func _stop_watching_the_rejoin() -> void:
	var client: ClientSession = _session as ClientSession
	if client == null:
		return
	if client.joined.is_connected(_on_rejoin_landed):
		client.joined.disconnect(_on_rejoin_landed)
	if client.connection_lost.is_connected(_give_up_on_rejoin):
		client.connection_lost.disconnect(_give_up_on_rejoin)


## Writes down which Steam lobby this match is in, so the title screen can offer
## to come back to it.
##
## **Every route into the playing screen passes through `_show_gameplay`** -
## hosting, joining, a migrated host, a migrated client, a rejoin - which is why
## this is called from there and not from each of them. A solo game writes
## nothing: there is no lobby, and nothing to rejoin.
##
## An existing record is overwritten, so the offer always names the most recent
## match. Starting a solo game deliberately does not clear it: the seat in the
## online match is still there, and the owner's model is that it keeps playing
## without you.
func _remember_this_match() -> void:
	if not _is_online_match or _steam == null or not _steam.is_running():
		return
	var lobby_id: int = _steam.current_lobby()
	if lobby_id == 0:
		return

	var name_of_game: String = ""
	if _session != null and _session.state() != null:
		var settings: GameSettings = _session.state().settings
		if settings != null:
			name_of_game = settings.game_name
	LastMatch.remember(lobby_id, name_of_game, _last_match_path)


## Somebody accepted an invitation while the game was already running.
func _on_steam_invited_to(lobby_id: int) -> void:
	join_online_game(lobby_id)


func _show_lobby() -> void:
	var lobby: LobbyScreen = LobbyScene.instantiate()
	lobby.leave_requested.connect(show_menu)
	lobby.play_requested.connect(_on_play_requested)
	lobby.connection_ended.connect(_on_connection_ended)
	lobby.invite_requested.connect(_on_invite_requested)
	if _is_online_match:
		lobby.offer_invites()
		# A loaded game's lobby opens invite-only (D452).
		var host: HostSession = _session as HostSession
		if host != null and host.is_resumed():
			lobby.offer_make_public()
			lobby.make_public_requested.connect(_on_make_public_requested)
	_swap(lobby)
	# After the swap, so the screen is in the tree and its @onready nodes exist.
	lobby.setup(_session, _listening_port, _avatar_cache())
	_apply_lobby_automation(lobby)


## The `--ready` / `--autostart` development conveniences. Does nothing unless
## those flags were given, which they never are outside a debug build.
##
## `--ready` presses the lobby's own button rather than calling the session, so
## that a scripted two-process run exercises the same path a player does. An
## automation that takes a shortcut past the UI cannot reproduce a UI bug.
func _apply_lobby_automation(lobby: LobbyScreen) -> void:
	if _launch.auto_ready:
		var client: ClientSession = _session as ClientSession
		if client != null:
			_automated_lobby = lobby
			client.joined.connect(_on_automation_joined)

	if _launch.auto_start:
		var host: HostSession = _session as HostSession
		if host != null:
			host.ready_state_changed.connect(_on_automation_ready_changed)


## `--ready`: press the lobby's own button as soon as this client is seated.
func _on_automation_joined(_player_id: StringName) -> void:
	if _automated_lobby != null:
		_automated_lobby.press_ready_for_testing()


## `--autostart`: begin as soon as the gate allows it. Readiness is the only
## thing the gate waits on once somebody has joined, so this is the only moment
## worth re-checking.
func _on_automation_ready_changed(_player_id: StringName, _is_ready: bool) -> void:
	var host: HostSession = _session as HostSession
	if host == null:
		return
	if host.why_not_start().is_empty() and host.state().players.size() > 1:
		host.start_match()


## Kicked, or the host quit. Back to the menu, carrying the reason: a player
## left sitting in a lobby they are no longer part of has no idea what happened.
func _on_connection_ended(reason: String) -> void:
	if _migration != null:
		# **A migration already has this covered.** The same departure reaches
		# here twice: once from Steam, which starts the migration, and again
		# from the session when its connection to the departed host finally
		# gives out. Acting on the second would drop the player onto the title
		# screen while a new host was being found for them.
		return
	# **The closed connection can arrive first**, and over Steam's relay it
	# usually does (D449): the departing host closes its connections before it
	# leaves the lobby. It is the same departure, so it starts the same
	# migration, and Steam's report that follows is ignored by the guard above.
	var departed: int = _host_who_walked_out()
	if departed != 0:
		_online_host_steam_id = 0
		print(MIGRATION_LOG, "the connection to host %d closed." % departed)
		_begin_migration(departed, reason)
		return
	show_menu()
	# Says where they have ended up as well as why. Being dropped onto the title
	# screen with a bare "The host closed the game." reads as the game having
	# restarted itself.
	_report_to_menu("%s You are back at the title screen." % reason)


## The Steam account of a host whose connection closed on this client after
## welcoming it, or 0. Zero for a direct game (no Steam host), a kick or a
## refusal (the session says so), and a join that never landed.
func _host_who_walked_out() -> int:
	var client: ClientSession = _session as ClientSession
	if client == null or not client.host_went_away():
		return 0
	return _online_host_steam_id


## The lobby is done with: show the board. The session is untouched — the match
## has already begun as far as the host is concerned.
func _on_play_requested() -> void:
	# A started game should stop appearing in the list of games to join. Only
	# the host can say so, and only the host owns the Steam lobby. It stays
	# *joinable* - a player who drops comes back through this lobby and the
	# host decides whether they get their seat (D105).
	if _session is HostSession and _steam != null and _steam.is_running():
		_steam.hide_lobby_from_the_browser()
	# A finished game loaded from a save starts where it was saved: on its
	# result screen (D452).
	if _session != null and _session.state() != null and _session.state().is_over:
		_remember_this_match()
		show_results()
		return
	_show_gameplay()


## Builds and shows the playing screen.
##
## Solo and networked play both come through here, so a connection made for one
## cannot be missed by the other - which is how the playing screen came to be
## the only screen that did not notice the host leaving.
func _show_gameplay() -> void:
	# From here this match is one the title screen will offer to come back to.
	_remember_this_match()
	# **Every new game starts with the music muted** (the owner's rule): a
	# player whose music somebody else started hears nothing until they unmute.
	# Here because every match - new, rejoined, a rematch - is first shown here;
	# a migration is not, and keeps whatever the player had chosen.
	Audio.set_music_muted(true)
	var gameplay: GameplayScreen = GameplayScene.instantiate()
	gameplay.setup(_session, _avatar_cache())
	gameplay.match_finished.connect(_on_match_finished)
	gameplay.connection_ended.connect(_on_connection_ended)
	_swap(gameplay)


## Fills in a blank game name, so that by the time anybody is looking at a
## lobby it always has a heading. Done here rather than on the title screen
## because an online game is named after the Steam account, which the title
## screen has not asked Steam about.
func _name_the_match(settings: GameSettings, host_name: String) -> void:
	if not settings.game_name.strip_edges().is_empty():
		return
	settings.game_name = "%s's game" % host_name


## A session must be in the tree before `attach_peer`, because `multiplayer`
## resolves by node path — see architecture.md §5.2.
func _mount_session(session: GameSession) -> void:
	_session = session
	add_child(_session)
	_session.use_money_format(Palette.format_money)
	_session.use_percent_format(Palette.format_percent_change)
	_session.trader_reply_delay_sec = TRADER_REPLY_DELAY_SEC
	_session.trader_typing_sec_per_character = TRADER_TYPING_SEC_PER_CHARACTER
	_session.trader_typing_max_sec = TRADER_TYPING_MAX_SEC
	# Connected here rather than on the result screen, because the screen this
	# answer changes is not the one that asked: a client taking a seat in a
	# rematch lobby leaves the result screen behind. The rejoin's `joined`
	# connection is held here for the same reason.
	_session.rematch_joined.connect(_on_rematch_landed)
	# Here for the same reason: the news reaches clients on whatever screen
	# they are on, and what it changes - the lobby's state on Steam and the
	# record REJOIN GAME reads - belongs to no screen (D332).
	_session.match_continued.connect(_on_match_continued)
	_session.music_changed.connect(_follow_the_music)
	_follow_the_music()
	_watch_for_achievements()


## Makes the speakers do what the session's music player says (D290). The
## session decides; `Audio` plays. Called on every change, and once on mount
## for a session that arrives with music already playing (a migration).
func _follow_the_music() -> void:
	if _session == null:
		return
	var deck: MusicDeck = _session.music()
	var path: String = ""
	var gain: float = 0.0
	if not deck.is_empty():
		path = deck.catalog().path_of(deck.current())
		gain = deck.catalog().gain_db(deck.current())
	Audio.follow_music(path, deck.status(), _session.music_position_msec(), gain)


## Starts reporting the local player's achievements for this match.
##
## Created for every match, including a solo one: achievements are earned by
## playing, not by playing online. It does nothing when Steam is not running,
## which is why there is no condition here — one path rather than two.
func _watch_for_achievements() -> void:
	if _achievements != null:
		remove_child(_achievements)
		_achievements.queue_free()
	_achievements = AchievementReporter.new()
	_achievements.name = "Achievements"
	add_child(_achievements)
	_achievements.setup(_session, _steam)


## A busy port or an unreachable host is a normal thing for a player to run into,
## not a fault in the game, so it goes on the screen rather than into the log.
## `push_error` is reserved for things that mean the build is broken — bad
## content, say.
func _on_dev_host_requested(port: int, player_name: String, game: GameMode.Value) -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = game
	var problem: String = host_match(settings, player_name, port)
	if not problem.is_empty():
		_report_to_menu(problem)


func _on_dev_join_requested(address: String, port: int, player_name: String) -> void:
	var problem: String = join_match(address, port, player_name)
	if not problem.is_empty():
		_report_to_menu(problem)


## Puts a failure back on the menu, where the player still is. Nothing has been
## swapped at this point, so the menu is still the current screen.
func _report_to_menu(problem: String) -> void:
	var menu: MainMenu = _screen as MainMenu
	if menu != null:
		menu.show_problem(problem)


func _on_start_requested(settings: GameSettings) -> void:
	start_match(settings)


## The match is over, so there is nothing left to rejoin. Forgotten here rather
## than on the way out of the result screen, because closing the window from it
## should not leave a dead game on the title screen next time.
##
## **And the lobby is told, for the sake of whoever is not here to see this.**
## A player who was away when the match ended has a remembered lobby that is
## still alive - everybody else is in it, reading the result - so their title
## screen would offer a game that is over. Only the host's call does anything,
## because only the host owns the lobby. See docs/decisions.md D115.
func _on_match_finished(_winners: Array[StringName]) -> void:
	LastMatch.forget(_last_match_path)
	if _session is HostSession and _steam != null and _steam.is_running():
		_steam.mark_lobby_finished()
	show_results()


## Shows the result screen for the finished match.
##
## Public and separate from `_on_match_finished` because the player can leave
## it to look at the board and come back, so this is reached twice.
##
## The state is read from the session, which this node owns, so it is still
## alive after the playing screen goes away.
func show_results() -> void:
	if _session == null:
		show_menu()
		return

	var over: GameOverScreen = GameOverScene.instantiate()
	over.play_again_requested.connect(_on_play_again)
	over.menu_requested.connect(show_menu)
	over.view_board_requested.connect(show_final_board)
	over.continue_requested.connect(_on_continue_requested)
	over.play_on_ask_requested.connect(_on_play_on_ask_requested)
	# **Solo only.** `_on_play_again` starts a single-player match, which in a
	# networked game means walking out on everybody still reading the result —
	# and on the host, tearing the match down around them. See
	# `GameOverScreen.offer_play_again` and docs/decisions.md D122.
	over.offer_play_again(_session is LocalSession)
	over.rematch_offer_requested.connect(_on_rematch_offer_requested)
	over.rematch_ask_requested.connect(_on_rematch_ask_requested)
	over.rematch_join_requested.connect(_on_rematch_join_requested)
	over.setup(_session)
	_swap(over)
	over.display(_session.state(), _session.local_player_id())


## Puts the finished board back on screen, to be looked over rather than
## played.
##
## The original let you close its winner panel and study the board underneath;
## the port's result screen replaced the board instead of covering it, so
## getting back to it means rebuilding it (audit 17.9, D81). The session is
## still alive, so the board renders the match exactly as it ended.
func show_final_board() -> void:
	if _session == null:
		show_menu()
		return

	var gameplay: GameplayScreen = GameplayScene.instantiate()
	gameplay.setup(_session, _avatar_cache())
	gameplay.results_requested.connect(show_results)
	gameplay.connection_ended.connect(_on_connection_ended)
	_swap(gameplay)
	gameplay.show_as_final_board()


## JUST ONE MORE TURN, or a client's Play On: the finished match is played on
## past its end (D308, D332).
##
## The session makes the match playable again - on a solo game or a host; a
## client's copy is already playable once the host has said so - and this only
## puts a playable board back. **Not `_show_gameplay`**, which treats every
## board it shows as a new game: it mutes the music (the owner's rule for a new
## game). Playing on is the same game. Remembering it for REJOIN GAME is
## `_on_match_continued`'s, because a client must be able to come back even if
## it never pressed Play On.
##
## Reached from the result screen both when the match has just ended and,
## later, when the player opened the results from the pause menu of a match
## already being played on; `continue_match` does nothing the second time.
func _on_continue_requested() -> void:
	if _session == null or not _session.can_continue_match():
		return
	_session.continue_match()
	var gameplay: GameplayScreen = GameplayScene.instantiate()
	gameplay.setup(_session, _avatar_cache())
	gameplay.match_finished.connect(_on_match_finished)
	gameplay.connection_ended.connect(_on_connection_ended)
	_swap(gameplay)


# ------------------------------------------------------------------ the rematch
#
# The host reopens the lobby on a finished match and whoever wants another game
# comes back to it. Everything after the host presses Play is the path that was
# already there. See docs/decisions.md D124.

## The host wants another game. Reopening the lobby is a change to the match
## itself, so the session does it; this only follows the host's own screen.
##
## **The Steam lobby is advertised again**, because that is exactly what it is
## now: an open lobby. `_on_match_finished` had marked it over, which would
## otherwise tell anybody who quit to desktop that the game had finished, and
## keep it out of the browser. Pressing Play hides it again, through
## `_on_play_requested`, as it does for any lobby.
func _on_rematch_offer_requested() -> void:
	if _session == null or not _session.can_offer_rematch():
		return
	_session.offer_rematch()
	# The match being played here is the new one now. Left pointing at the
	# finished match's settings, a later handover out of this lobby would
	# re-advertise it from them.
	_last_settings = _session.state().settings
	# The reporter is kept for the next match — a rematch counts, and its wins
	# and losses should — but the holdings it is judging against are the
	# finished match's until something refreshes them. See D124.
	if _achievements != null:
		_achievements.forget_holdings()
	if _steam != null and _steam.is_running():
		_steam.reopen_lobby_to_the_browser(_session.state().settings)
	_show_lobby()


## The match has been played on, on this machine or by the host (D332).
##
## **A finished match's leftovers are undone**, so the continued match is a
## running one again everywhere outside it: `_on_match_finished` forgot the
## rejoin record and the host marked the Steam lobby over. From here a player
## who drops can come back with REJOIN GAME as in any match. Both calls do
## nothing in a solo game.
func _on_match_continued() -> void:
	_remember_this_match()
	if _session is HostSession and _steam != null and _steam.is_running():
		_steam.hide_lobby_from_the_browser()


## Request to Play On. As with a rematch, asking decides nothing (D332).
func _on_play_on_ask_requested() -> void:
	if _session != null:
		_session.ask_to_play_on()


## A client is asking for one. Nothing happens here beyond the asking: the host
## decides, and is under no obligation.
func _on_rematch_ask_requested() -> void:
	if _session != null:
		_session.ask_for_rematch()


## A client is taking up an offer. The screen does not change yet — the seat is
## the host's to give, and `_on_rematch_landed` shows the lobby when it arrives.
## The same treatment a rejoin gets, and for the same reason: a screen swapped
## before the welcome lands shows an empty lobby.
func _on_rematch_join_requested() -> void:
	if _session != null:
		_session.join_rematch()


## The host has given this client a seat in the rematch lobby.
##
## **Its own signal rather than `joined`**, which also fires on a first join, a
## rejoin and every migration reconnect — see `networked_session.gd`.
func _on_rematch_landed() -> void:
	_show_lobby()


func _on_play_again() -> void:
	if _last_settings == null:
		show_menu()
		return
	# A fresh seed, so "play again" is a new market rather than a replay. The
	# chosen seed, if the player typed one, is deliberately not reused.
	var settings: GameSettings = _last_settings.duplicate() as GameSettings
	settings.rng_seed = 0
	start_match(settings)


## The window was closed, or the OS asked the game to stop.
##
## **Does not ask.** Clicking the X is not a keystroke somebody hits by
## accident, and a confirmation in front of a window that is already going
## away is an argument with a player who has finished. Escape asks because it
## is reversible; this is not.
##
## What it does do is leave properly. Before this, closing the window skipped
## `_discard_session` entirely, so a host's Steam lobby was never marked shut
## and its peer was never closed — the lobby survived until Steam noticed it
## was empty. See docs/decisions.md D71.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	quit_to_desktop()


## Shuts the game down the way closing the window does.
##
## **A button for this is not optional.** Fullscreen has no window to close, so
## without one the only way out is Alt+F4 — which a player should never have to
## discover. The original had `Quit to Desktop` on the title screen and
## `Exit to Desktop` in the pause menu, and this is both of them.
##
## Goes through `_discard_session` for the same reason the close handler does:
## a host that vanishes without shutting its Steam lobby leaves that lobby
## standing until Steam notices it is empty. See docs/decisions.md D71.
func quit_to_desktop() -> void:
	_discard_session()
	get_tree().quit()


## Replaces the current screen. Removes the old one from the tree immediately
## rather than only queueing it, so nothing briefly sees two screens at once —
## the same deferred-free trap described in docs/architecture.md §6.
func _swap(next: Control) -> void:
	# A pause overlay belongs to the match under it. Leaving one open across a
	# swap would put it over the title screen, where none of its buttons mean
	# anything.
	if _pause_menu != null:
		_pause_menu.close()
	# **And the confirmations, for the same reason.** Both prompts are children
	# of this node rather than of the screen that asked, so a question left open
	# across a swap sat over the next screen with its yes still wired to the old
	# one. Nothing could reach it before: a screen changed only when the player
	# pressed something, and these take the keyboard while they are up. Host
	# migration can do it — the host walks out while somebody is deciding
	# whether to leave — and that is now a swap to the results as well as to a
	# board. Found by the session that built REJOIN GAME and left deliberately;
	# fixed here because this change is what made it reachable.
	if _leave_prompt != null:
		_leave_prompt.hide_panel()
	if _quit_prompt != null:
		_quit_prompt.hide_panel()
	# The migration notice belongs to the screen that froze. Every way a
	# migration ends takes it down before the next screen goes up; this is for
	# a swap that happens some other way, so it never sits over the title.
	if _migration_notice != null:
		_migration_notice.hide_notice()
	# The development overlay can only start a session, so it belongs on the
	# screen a session is started from and nowhere else.
	if _dev_layer != null:
		_dev_layer.visible = next is MainMenu
	if _screen != null:
		remove_child(_screen)
		_screen.queue_free()
	_screen = next
	add_child(next)
	# Still open when a lobby becomes a match: it stays until it is closed.
	if _content_problems != null:
		move_child(_content_problems, -1)


## What to tell a player whose install is damaged.
##
## It used to say "see the log", which is advice a player cannot take: there
## is no log window, and the file is somewhere they have never been told
## about. The detail still goes to the log for whoever is debugging; the
## sentence on screen is the one thing they can actually do about it.
const BROKEN_CONTENT: String = (
	"The game's content files are missing or damaged. "
	+ "Verifying or reinstalling the game should fix it."
)


## The validated content, or null with the problems already logged.
##
## `mode` is the game mode of the match about to be built, which decides how
## much content it needs (`MatchSetup.load_library`). A join passes nothing: it
## does not know the mode yet, and the client tops its library up when the
## host's settings arrive.
func _loaded_library(mode: GameMode.Value = GameMode.Value.BASE) -> ContentLibrary:
	var library: ContentLibrary = MatchSetup.load_library(mode)
	if library.is_valid():
		# A mistake in a line does not stop the match (D439, D440), but the
		# author sees it: here, and in `_show_content_problems`.
		_line_problems = library.line_problems()
		for problem: String in _line_problems:
			push_warning("News or chat problem: %s" % problem)
		return library
	for error: String in library.errors:
		push_error("Content error: %s" % error)
	return null


## Lists the news and chat lines with a mistake over the match being started,
## so whoever wrote one finds out (D440). **Development builds only**, as the
## direct-connection panel is: a player can do nothing about it.
func _show_content_problems() -> void:
	if _line_problems.is_empty() or not OS.is_debug_build():
		return
	if _content_problems == null:
		_content_problems = ContentProblemsPanelScene.instantiate()
		add_child(_content_problems)
	move_child(_content_problems, -1)
	_content_problems.show_problems(_line_problems)


## The list of lines with a mistake, or null if there has been none. For tests.
func content_problems_panel() -> ContentProblemsPanel:
	return _content_problems


## Closes any transport before freeing the session, so a lobby left behind does
## not hold its socket open and block the next attempt on the same port.
## Closes the live session.
##
## `keep_lobby` holds on to the Steam lobby, for the one case that needs it: a
## migration is a new session inside the *same* lobby, so leaving it would be
## leaving the game this is trying to rescue.
func _discard_session(keep_lobby: bool = false) -> void:
	if _session == null:
		return
	var networked: NetworkedSession = _session as NetworkedSession
	if networked != null:
		networked.close()
	# Leaving the match means leaving the Steam lobby too, or the browser would
	# keep listing a game nobody is in.
	#
	# **A host leaving is two different events** and `leave_lobby_as_host`
	# tells them apart: the last player out is a lobby dying, and should be
	# shut down as far as Steam allows (D68), while a host leaving other
	# players behind is a lobby changing hands, which must be left alone for
	# them to migrate into (D106).
	if _steam != null and _steam.is_running() and not keep_lobby:
		if _session is HostSession:
			# **The last player out takes the game with them.** Nobody else was
			# in the lobby, so there is nothing left to rejoin and no need to
			# ask Steam later - this process watched it happen. Without this a
			# player who hosted a game alone came back to a title screen still
			# offering it, which is how this was reported from play (D115).
			if _steam.leave_lobby_as_host():
				LastMatch.forget(_last_match_path)
		else:
			_steam.leave_lobby()
	_online_host_steam_id = 0
	remove_child(_session)
	_session.queue_free()
	_session = null
	_listening_port = 0
