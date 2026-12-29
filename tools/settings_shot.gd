extends Control
## Opens the title screen's SETTINGS tab so its layout can be looked at.
##
## Run with Godot's Movie Maker; see tools/loan_shot.gd for the command. Add
## `-- --tab=single` for the SINGLE PLAYER tab instead, with its Loans box
## (the checkboxes, D313), or `-- --tab=game_list` for that tab with the Game
## dropdown's list open (its radio marks, D315).
## `-- --tab=pause` starts a solo match and opens the escape menu's settings
## instead: the same `SettingsPanel`, in the pause menu's box.
## `-- --tab=pause_menu` shows the escape menu's buttons, and `-- --tab=glossary`,
## `-- --tab=glossary_mid` and `-- --tab=glossary_end` its glossary page at the
## top, scrolled part way and at the end (D415).
## `-- --tab=glossary_hover` and `-- --tab=glossary_jump` rest the pointer on a
## glossary term and right-click it, which opens the glossary there (D416);
## see `_play_the_glossary_pointer`. The system's arrow is not in the pictures.
## `-- --heading` rests on the Exchange's P/E heading, `-- --figure` on an
## industry's average.
## `-- --tab=save_page` opens the escape menu's save page (D452), and
## `-- --tab=saves` the title screen's list of saved games, filled from a few
## saves written to a temporary folder that is emptied on the way out.
## `-- --tab=save_done` saves from that page, through the real path, and shows
## what it says after; `-- --tab=save_replace` saves the same name twice, which
## opens the "replace this save?" prompt.
## `-- --tab=host_saves` is that list on HOST ONLINE, with hosted saves.
## `-- --tab=lobby` opens a new game's lobby, and `-- --tab=loaded_lobby` a
## hosted save's (D452), on a direct connection, with three seats held and one
## of them freed. MAKE PUBLIC and INVITE are switched on as a Steam lobby has
## them.

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

## Where `--tab=saves` writes its saves: never the player's own folder.
const SHOT_SAVES: String = "user://settings_shot_saves"

var _stage: Stage
var _frames: int = 0

## Where the glossary frames put the pointer, in the window.
var _pointer_at: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage = StageScene.instantiate()
	add_child(_stage)
	# This reads the machine's own settings file, and the glossary frames click.
	# With "Jiggle Physics" on there, the click would set the picture wobbling
	# (D433), so it is switched off here whatever the file says.
	_stage.crt_overlay().enable_jiggle(false, 0)


func _process(_delta: float) -> void:
	_frames += 1
	# The list opens once the tab has been laid out, or it opens in the corner.
	if _frames == 6 and OS.get_cmdline_user_args().has("--tab=game_list"):
		var shown: MainMenu = _stage.game().current_screen() as MainMenu
		(shown.get_node("%GameModeOption") as OptionButton).show_popup()
	if _frames == 6 and OS.get_cmdline_user_args().has("--tab=glossary_mid"):
		for child: Node in _stage.game().get_children():
			if child is PauseMenu:
				(child as PauseMenu).glossary_scroll().scroll_vertical = 1010
	if _frames == 6 and OS.get_cmdline_user_args().has("--tab=glossary_end"):
		for child: Node in _stage.game().get_children():
			if child is PauseMenu:
				(child as PauseMenu).glossary_scroll().scroll_vertical = 100000
	_play_the_glossary_pointer()
	if _frames != 3:
		return
	# The studio splash is what is on screen at frame 3 in any run with a real
	# window, and this has one. Before it existed the title screen was already
	# up by now, the cast below quietly returned null, and this tool rendered
	# the wrong tab without saying so. Asking for the menu outright is what
	# stops the next thing added in front of it breaking this again.
	_stage.game().show_menu()
	var pause_args: PackedStringArray = OS.get_cmdline_user_args()
	if pause_args.has("--tab=save_page"):
		var solo: GameSettings = GameSettings.new()
		solo.player_count = 1
		solo.rng_seed = 777
		_stage.game().start_match(solo)
		_stage.game().show_pause_menu()
		_stage.game().pause_menu().show_save_page()
		return
	if pause_args.has("--tab=save_done") or pause_args.has("--tab=save_replace"):
		SaveGame.folder = SHOT_SAVES
		_empty_shot_saves()
		var saving: GameSettings = GameSettings.new()
		saving.player_count = 1
		saving.rng_seed = 777
		_stage.game().start_match(saving)
		_stage.game().show_pause_menu()
		var menu: PauseMenu = _stage.game().pause_menu()
		menu.show_save_page()
		# Through the real save path: the first saves, the second asks to replace.
		menu.save_requested.emit("Solo run")
		if pause_args.has("--tab=save_replace"):
			menu.save_requested.emit("Solo run")
		return
	if pause_args.has("--tab=saves"):
		_write_shot_saves()
		var listing: MainMenu = _stage.game().current_screen() as MainMenu
		listing.show_saves()
		return
	if pause_args.has("--tab=host_saves"):
		_write_shot_saves(SaveGame.KIND_ONLINE)
		var hosted: MainMenu = _stage.game().current_screen() as MainMenu
		hosted.show_mode(MainMenu.Mode.HOST)
		hosted.show_saves()
		return
	if pause_args.has("--tab=lobby"):
		var fresh: GameSettings = GameSettings.new()
		fresh.game_name = "Friday night"
		fresh.player_count = 4
		fresh.rng_seed = 777
		_stage.game().host_match(fresh, "Ann", 42987)
		return
	if pause_args.has("--tab=loaded_lobby"):
		_open_loaded_lobby()
		return
	if pause_args.has("--tab=pause_menu") or pause_args.has("--tab=glossary") or pause_args.has("--tab=glossary_mid") or pause_args.has("--tab=glossary_end"):
		var match_settings: GameSettings = GameSettings.new()
		match_settings.player_count = 1
		match_settings.rng_seed = 777
		_stage.game().start_match(match_settings)
		_stage.game().show_pause_menu()
		for child: Node in _stage.game().get_children():
			if child is PauseMenu and not pause_args.has("--tab=pause_menu"):
				(child as PauseMenu).show_glossary()
		return
	if pause_args.has("--tab=glossary_hover") or pause_args.has("--tab=glossary_jump"):
		var stalkleheads: GameSettings = GameSettings.new()
		stalkleheads.mode = GameMode.Value.STALKLEHEADS
		stalkleheads.player_count = 1
		stalkleheads.rng_seed = 777
		_stage.game().start_match(stalkleheads)
		return
	if OS.get_cmdline_user_args().has("--tab=pause"):
		var settings: GameSettings = GameSettings.new()
		settings.player_count = 1
		settings.rng_seed = 777
		_stage.game().start_match(settings)
		_stage.game().show_pause_menu()
		for child: Node in _stage.game().get_children():
			if child is PauseMenu:
				(child as PauseMenu).show_settings()
		return
	var menu: MainMenu = _stage.game().current_screen() as MainMenu
	if menu != null:
		var mode: MainMenu.Mode = MainMenu.Mode.SETTINGS
		var args: PackedStringArray = OS.get_cmdline_user_args()
		if args.has("--tab=single") or args.has("--tab=game_list"):
			mode = MainMenu.Mode.SINGLE
		menu.show_mode(mode)


## `-- --tab=glossary_hover`: the pointer rests on the first P/E heading, so
## the pointer is over a term. `-- --tab=glossary_jump`: it then right-clicks, and the
## glossary opens at that term. Run these with `--quit-after 20`.
func _play_the_glossary_pointer() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.has("--tab=glossary_hover") and not args.has("--tab=glossary_jump"):
		return
	var game: Main = _stage.game()
	if _frames == 7:
		var target: Control = _first_linked(game, "Price-earnings (P/E) ratio")
		if args.has("--heading"):
			target = _heading(game, "P/E")
		if args.has("--figure"):
			# An industry's average: a spot with nothing to its right.
			var all: Array[Control] = []
			_all_linked(game, "Price-earnings (P/E) ratio", all)
			target = all[1]
		if target == null:
			push_error("no control links to the P/E term")
			return
		# Through the window, as a real mouse goes: an event pushed straight
		# into the game's viewport does not set which control is hovered.
		var holder: Control = game.get_viewport().get_parent() as Control
		var scale_up: Vector2 = holder.size / Vector2(game.get_viewport().get_visible_rect().size)
		_pointer_at = holder.get_global_transform() * (target.get_global_rect().get_center().round() * scale_up)
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.position = _pointer_at
		motion.global_position = _pointer_at
		Input.parse_input_event(motion)
		# A red dot where the pointer's tip is: the system arrow is not in
		# the pictures.
		var tip: ColorRect = ColorRect.new()
		tip.color = Color.RED
		tip.size = Vector2.ONE
		tip.position = target.get_global_rect().get_center().round()
		tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Under the pointer's own overlay, which lays nothing out.
		game.glossary_pointer().add_child(tip)
	if _frames == 10 and args.has("--tab=glossary_jump"):
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.pressed = true
		click.position = _pointer_at
		click.global_position = _pointer_at
		Input.parse_input_event(click)


func _first_linked(node: Node, term: String) -> Control:
	var control: Control = node as Control
	if control != null and control.is_visible_in_tree() and GlossaryLinks.term_for(control.tooltip_text) == term:
		return control
	for child: Node in node.get_children():
		var found: Control = _first_linked(child, term)
		if found != null:
			return found
	return null


func _all_linked(node: Node, term: String, into: Array[Control]) -> void:
	var control: Control = node as Control
	if control != null and control.is_visible_in_tree() and GlossaryLinks.term_for(control.tooltip_text) == term:
		into.append(control)
	for child: Node in node.get_children():
		_all_linked(child, term, into)


## The first visible label reading `caption`: with `-- --heading`, the pointer
## rests on the Exchange's P/E heading and not on a figure.
func _heading(node: Node, caption: String) -> Control:
	var label: Label = node as Label
	if label != null and label.is_visible_in_tree() and label.text.strip_edges() == caption:
		return label
	for child: Node in node.get_children():
		var found: Control = _heading(child, caption)
		if found != null:
			return found
	return null


## Three saves for `--tab=saves`: the base game part way, StalkleHeads with
## margin, and one played on past its end. Written to `SHOT_SAVES`.
func _write_shot_saves(kind: String = SaveGame.KIND_SINGLE) -> void:
	SaveGame.folder = SHOT_SAVES
	_empty_shot_saves()
	var games: Array = [
		["Solo run", GameMode.Value.BASE, 20, 3, false],
		["Friday night", GameMode.Value.STALKLEHEADS, 10, 7, false],
		["Long one", GameMode.Value.STALKLEHEADS, 4, 6, true],
	]
	var saved_at: int = 1766400000
	for game: Array in games:
		var settings: GameSettings = GameSettings.new()
		settings.mode = game[1]
		settings.max_years = int(game[2])
		settings.loans_enabled = true
		settings.rng_seed = 777
		var library: ContentLibrary = MatchSetup.load_library(settings.mode)
		var names: Array[String] = ["You"]
		if kind == SaveGame.KIND_ONLINE:
			names = ["Ann", "Bob", "Cy", "Dee"]
		var authority: MatchAuthority = LocalSession.build_authority(settings, library, names)
		for _year: int in int(game[3]):
			if authority.state.is_over:
				authority.continue_match()
			authority.set_ready(&"p0", true)
			authority.advance_year()
			authority.set_ready(&"p0", false)
		saved_at -= 86400
		SaveGame.write(SaveGame.record(
			authority.state, authority.rng_state(), authority.draw_record(), &"p0",
			kind, String(game[0]), saved_at,
		))


## A hosted save of four, loaded into its lobby: Bob's seat held, Cy's given to
## a bot, Dee's freed.
func _open_loaded_lobby() -> void:
	SaveGame.folder = SHOT_SAVES
	_empty_shot_saves()
	var settings: GameSettings = GameSettings.new()
	settings.game_name = "Friday night"
	settings.player_count = 4
	settings.loans_enabled = true
	settings.rng_seed = 777
	var library: ContentLibrary = MatchSetup.load_library(settings.mode)
	var names: Array[String] = ["Ann", "Bob", "Cy", "Dee"]
	var authority: MatchAuthority = LocalSession.build_authority(settings, library, names)
	for index: int in authority.state.players.size():
		authority.state.players[index].steam_id = 1000 + index
	for _year: int in 7:
		for player: PlayerState in authority.state.players:
			authority.set_ready(player.id, true)
		authority.advance_year()
	SaveGame.write(SaveGame.record(
		authority.state, authority.rng_state(), authority.draw_record(), &"p0",
		SaveGame.KIND_ONLINE, "Friday night", 1766400000,
	))
	var data: Dictionary = SaveGame.read(SaveGame.path_for("Friday night"))
	var loaded: SaveGame.Loaded = SaveGame.restore(data, library)
	_stage.game().host_saved_match(loaded, library, 42988)
	var host: HostSession = _stage.game().session() as HostSession
	host.free_seat(&"p3")
	host.give_seat_to_bot(&"p2")
	var lobby: LobbyScreen = _stage.game().current_screen() as LobbyScreen
	lobby.offer_invites()
	lobby.offer_make_public()
	lobby.refresh()


func _empty_shot_saves() -> void:
	if not DirAccess.dir_exists_absolute(SHOT_SAVES):
		return
	for file_name: String in DirAccess.get_files_at(SHOT_SAVES):
		DirAccess.remove_absolute(SHOT_SAVES.path_join(file_name))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and SaveGame.folder == SHOT_SAVES:
		_empty_shot_saves()
		DirAccess.remove_absolute(SHOT_SAVES)
