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

const StageScene: PackedScene = preload("res://src/ui/stage.tscn")

var _stage: Stage
var _frames: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage = StageScene.instantiate()
	add_child(_stage)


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
	if _frames != 3:
		return
	# The studio splash is what is on screen at frame 3 in any run with a real
	# window, and this has one. Before it existed the title screen was already
	# up by now, the cast below quietly returned null, and this tool rendered
	# the wrong tab without saying so. Asking for the menu outright is what
	# stops the next thing added in front of it breaking this again.
	_stage.game().show_menu()
	var pause_args: PackedStringArray = OS.get_cmdline_user_args()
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

