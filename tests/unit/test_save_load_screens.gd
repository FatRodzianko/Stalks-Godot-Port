extends GutTest
## SAVE GAME on the escape menu and LOAD GAME on the title screen (D452),
## driven through `Main` the way a player drives them. That the game loaded is
## the game saved is `test_save_load.gd`'s job; this is about the screens: the
## buttons are where they should be, a save of the same name asks first, a
## delete asks first, and a loaded game opens where it was saved.


const MainScene: PackedScene = preload("res://src/ui/screens/main/main.tscn")
const MenuScene: PackedScene = preload("res://src/ui/screens/main_menu/main_menu.tscn")


func before_each() -> void:
	# This test's own folder inside the run's (test_run_setup.gd).
	SaveGame.folder = "user://test_run/%d/screens_%d" % [OS.get_process_id(), Time.get_ticks_usec()]


func after_each() -> void:
	if DirAccess.dir_exists_absolute(SaveGame.folder):
		for file_name: String in DirAccess.get_files_at(SaveGame.folder):
			DirAccess.remove_absolute(SaveGame.folder.path_join(file_name))
		DirAccess.remove_absolute(SaveGame.folder)


func _press(node: Node, name: String) -> void:
	(node.get_node("%" + name) as Button).pressed.emit()


func _playing(years: int = 0) -> Main:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	host.start_match(StalksFixture.seeded(GameSettings.new()))
	var session: GameSession = host.session()
	for _year: int in years:
		session.set_ready(session.local_player_id(), true)
	return host


## Saves through the escape menu, as typed into its page.
func _save_from_menu(host: Main, save_name: String) -> void:
	host.show_pause_menu()
	_press(host.pause_menu(), "SaveButton")
	host.pause_menu().save_name_field().text = save_name
	_press(host.pause_menu(), "SaveConfirmButton")


# ------------------------------------------------------------------- saving

func test_a_game_played_alone_offers_save_game() -> void:
	var host: Main = _playing()
	host.show_pause_menu()
	assert_true(host.pause_menu().save_is_offered())


func test_save_game_offers_a_name_saying_the_game_and_year() -> void:
	var host: Main = _playing(2)
	host.show_pause_menu()
	_press(host.pause_menu(), "SaveButton")
	assert_true(host.pause_menu().is_showing_save_page())
	assert_eq(host.pause_menu().save_name_field().text, SaveGame.default_name(host.session().state()))


func test_saving_writes_the_game_and_says_so() -> void:
	var host: Main = _playing(3)
	_save_from_menu(host, "Friday")
	assert_true(SaveGame.exists("Friday"))
	assert_string_contains(host.pause_menu().save_note(), "Friday")
	assert_eq(host.pause_menu().save_note_style(), &"Caution", "said in yellow")
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE)[0].year, 3)


func test_a_save_needs_a_name() -> void:
	var host: Main = _playing()
	_save_from_menu(host, "   ")
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE).size(), 0)
	assert_ne(host.pause_menu().save_note(), "", "and the page says why")


func test_saving_over_a_save_of_the_same_name_asks_first() -> void:
	var host: Main = _playing(1)
	_save_from_menu(host, "Friday")
	var session: GameSession = host.session()
	session.set_ready(session.local_player_id(), true)
	_save_from_menu(host, "Friday")

	assert_not_null(host.replace_prompt(), "the question was raised")
	if host.replace_prompt() == null:
		return
	assert_true(host.replace_prompt().is_open())
	var cancel: Button = host.replace_prompt().find_child("CancelButton", true, false)
	assert_eq(cancel.text, "Cancel")
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE)[0].year, 1, "nothing replaced before the answer")

	_press(host.replace_prompt(), "ConfirmButton")
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE)[0].year, 2, "replaced on yes")


func test_keeping_the_old_save_writes_nothing() -> void:
	var host: Main = _playing(1)
	_save_from_menu(host, "Friday")
	var session: GameSession = host.session()
	session.set_ready(session.local_player_id(), true)
	_save_from_menu(host, "Friday")
	if host.replace_prompt() == null:
		assert_true(false, "no question to answer")
		return
	_press(host.replace_prompt(), "CancelButton")
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE)[0].year, 1)


# ------------------------------------------------------------------ loading

func _menu() -> MainMenu:
	var menu: MainMenu = MenuScene.instantiate()
	add_child_autofree(menu)
	return menu


func test_load_game_is_offered_on_single_player_and_host_online() -> void:
	var menu: MainMenu = _menu()
	menu.show_mode(MainMenu.Mode.SINGLE)
	assert_true((menu.get_node("%LoadButton") as Control).is_visible_in_tree())
	menu.show_mode(MainMenu.Mode.HOST)
	assert_true((menu.get_node("%LoadButton") as Control).is_visible_in_tree())
	menu.show_mode(MainMenu.Mode.JOIN)
	assert_false((menu.get_node("%LoadButton") as Control).is_visible_in_tree())


func test_load_game_shows_the_saves_and_back_returns_to_the_settings() -> void:
	var host: Main = _playing(2)
	_save_from_menu(host, "Friday")
	var menu: MainMenu = _menu()
	_press(menu, "LoadButton")
	assert_true(menu.is_showing_saves())
	assert_eq(menu.save_list().rows().size(), 1)
	assert_false((menu.get_node("%StartButton") as Control).is_visible_in_tree())
	_press(menu.save_list(), "BackButton")
	assert_false(menu.is_showing_saves())
	assert_true((menu.get_node("%StartButton") as Control).is_visible_in_tree())


func test_an_empty_list_says_so() -> void:
	var menu: MainMenu = _menu()
	menu.show_saves()
	assert_true((menu.save_list().get_node("%EmptyNote") as Control).is_visible_in_tree())


func test_loading_opens_the_board_at_the_saved_year() -> void:
	var host: Main = _playing(4)
	_save_from_menu(host, "Friday")
	host.show_menu()

	host.load_saved_game(SaveGame.path_for("Friday"))

	assert_true(host.current_screen() is GameplayScreen, "on the board")
	assert_eq(host.session().state().year, 4)
	assert_true(host.session() is LocalSession)


func test_a_finished_game_loads_on_its_result_screen() -> void:
	var host: Main = _playing()
	var session: GameSession = host.session()
	for _year: int in session.state().settings.max_years + 1:
		session.set_ready(session.local_player_id(), true)
	assert_true(session.state().is_over, "the match has ended")
	_save_from_menu(host, "Done")
	host.show_menu()

	host.load_saved_game(SaveGame.path_for("Done"))

	assert_true(host.current_screen() is GameOverScreen)


func test_a_save_that_cannot_be_read_says_so_on_the_title_screen() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	host.show_menu()
	host.load_saved_game(SaveGame.folder.path_join("missing.save"))
	assert_true(host.current_screen() is MainMenu, "still on the title screen")
	var warning: Label = host.current_screen().get_node("%ContentWarning")
	assert_true(warning.visible, "with a sentence")


func test_deleting_a_save_asks_first() -> void:
	var host: Main = _playing()
	_save_from_menu(host, "Friday")
	host.show_menu()
	var menu: MainMenu = host.current_screen()
	menu.show_saves()
	var row: SaveRow = menu.save_list().rows()[0]
	_press(row, "DeleteButton")

	assert_not_null(host.delete_prompt(), "the question was raised")
	if host.delete_prompt() == null:
		return
	assert_true(SaveGame.exists("Friday"), "nothing deleted before the answer")
	var cancel: Button = host.delete_prompt().find_child("CancelButton", true, false)
	assert_eq(cancel.text, "Cancel")
	_press(host.delete_prompt(), "ConfirmButton")
	assert_false(SaveGame.exists("Friday"), "deleted on yes")
	assert_eq(menu.save_list().rows().size(), 0, "and gone from the list")


# --------------------------------------------------------------------- rows

func test_a_row_says_what_kind_of_game_it_is() -> void:
	var entry: SaveGame.Entry = SaveGame.Entry.new()
	entry.mode = GameMode.Value.STALKLEHEADS
	entry.year = 7
	entry.max_years = 10
	entry.players = 1
	entry.margin_enabled = true
	var described: String = SaveRow.describe(entry)
	assert_string_contains(described, GameMode.label(GameMode.Value.STALKLEHEADS))
	assert_string_contains(described, "7", "the year")
	assert_string_contains(described, "10", "of how many")
	entry.margin_enabled = false
	assert_ne(SaveRow.describe(entry), described, "margin or not is said")
	entry.margin_enabled = true
	entry.players = 3
	assert_ne(SaveRow.describe(entry), described, "alone or not is said")
	entry.players = 1
	entry.continued = true
	assert_ne(SaveRow.describe(entry), described, "played on is said")


func test_a_save_that_cannot_be_loaded_says_why_and_cannot_be_loaded() -> void:
	var menu: MainMenu = _menu()
	menu.show_saves()
	var entry: SaveGame.Entry = SaveGame.Entry.new()
	entry.name = "Old"
	entry.problem = "This save was made by a version of the game that saves differently."
	var entries: Array[SaveGame.Entry] = [entry]
	menu.save_list().show_entries(entries)
	var row: SaveRow = menu.save_list().rows()[0]
	assert_true((row.get_node("%LoadButton") as Button).disabled)
	assert_eq((row.get_node("%Detail") as Label).text, entry.problem)
