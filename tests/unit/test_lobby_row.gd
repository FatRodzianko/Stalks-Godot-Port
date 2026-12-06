extends GutTest
## What a game in the browser tells you before you commit to it.
##
## The original published the year limit and whether loans were on as Steam
## lobby data for exactly this purpose, and the port's row showed neither
## (audit 17.5). Starting cash is published too, which the original never did —
## a joiner could not tell a 10,000 game from a 150 one until they were already
## in the lobby, where nothing shows the settings either.


const RowScene: PackedScene = preload("res://src/ui/widgets/steam_lobby_row.tscn")
const BrowserScene: PackedScene = preload("res://src/ui/widgets/lobby_browser.tscn")


func _row(lobby: Dictionary) -> SteamLobbyRow:
	var row: SteamLobbyRow = RowScene.instantiate()
	add_child_autofree(row)
	row.display(lobby)
	return row


func _detail(lobby: Dictionary) -> String:
	return (_row(lobby).get_node("%Detail") as Label).text


func _full_lobby() -> Dictionary:
	return {
		"id": 7,
		"name": "Friday night",
		"players": 2,
		"capacity": 4,
		"years": 25,
		"cash": 10000,
		"loans": SteamService.LOANS_ON,
		"wire": NetworkedSession.wire_fingerprint(),
	}


func test_a_row_says_how_long_the_match_is() -> void:
	assert_string_contains(_detail(_full_lobby()), "25 years")


func test_a_row_says_what_you_start_with() -> void:
	assert_string_contains(_detail(_full_lobby()), "10,000")


func test_a_row_says_loans_are_on() -> void:
	assert_string_contains(_detail(_full_lobby()), "Loans")


func test_a_row_says_loans_are_off() -> void:
	var lobby: Dictionary = _full_lobby()
	lobby["loans"] = SteamService.LOANS_OFF

	assert_string_contains(_detail(lobby), "No loans")


func test_the_starting_cash_is_capitalized() -> void:
	assert_string_contains(_detail(_full_lobby()), "Start $10,000")


## In StalkleHeads the Loans switch turns on margin (D274), so the row says
## margin, as the host's setup screen does.
func test_a_stalkleheads_row_says_margin_is_on() -> void:
	var lobby: Dictionary = _full_lobby()
	lobby["mode"] = GameMode.LOBBY_STALKLEHEADS
	var detail: String = _detail(lobby)

	assert_string_contains(detail, "Margin")
	assert_false(detail.contains("oans"), "and never mentions loans")


func test_a_stalkleheads_row_says_margin_is_off() -> void:
	var lobby: Dictionary = _full_lobby()
	lobby["mode"] = GameMode.LOBBY_STALKLEHEADS
	lobby["loans"] = SteamService.LOANS_OFF

	assert_string_contains(_detail(lobby), "No margin")


func test_a_base_game_row_still_says_loans() -> void:
	var lobby: Dictionary = _full_lobby()
	lobby["mode"] = GameMode.LOBBY_BASE

	assert_string_contains(_detail(lobby), "Loans")


func test_the_name_and_the_count_are_still_there() -> void:
	var row: SteamLobbyRow = _row(_full_lobby())

	assert_eq((row.get_node("%Name") as Label).text, "Friday night")
	assert_eq((row.get_node("%Players") as Label).text, "2/4")


## A lobby made by a build that predates this publishes none of it. A row that
## claimed ten years because that is the usual answer would be worse than a row
## that says nothing. It does say it is another build, which it is (D351).
func test_a_lobby_that_published_nothing_claims_nothing() -> void:
	var lobby: Dictionary = {
		"id": 7, "name": "Older build", "players": 1, "capacity": 4,
	}

	assert_eq(_detail(lobby), SteamLobbyRow.DIFFERENT_VERSION)


func test_a_lobby_that_published_only_some_of_it_shows_only_that() -> void:
	var lobby: Dictionary = {
		"id": 7, "name": "Half a lobby", "players": 1, "capacity": 4, "years": 12,
		"wire": NetworkedSession.wire_fingerprint(),
	}
	var detail: String = _detail(lobby)

	assert_string_contains(detail, "12 years")
	assert_false(detail.containsn("loans"), "nothing was said about loans")
	assert_false(detail.containsn("start"), "nor about starting cash")


## D351: another build's RPCs are numbered differently, so its lobby is marked
## and cannot be joined from the browser.
func test_a_lobby_from_another_build_says_so_and_cannot_be_joined() -> void:
	var lobby: Dictionary = _full_lobby()
	lobby["wire"] = "0123456789abcdef"

	assert_true(_detail(lobby).begins_with(SteamLobbyRow.DIFFERENT_VERSION), "first")
	assert_true((_row(lobby).get_node("%JoinButton") as Button).disabled)


func test_a_lobby_from_this_build_can_be_joined() -> void:
	var lobby: Dictionary = _full_lobby()

	assert_false(_detail(lobby).contains(SteamLobbyRow.DIFFERENT_VERSION))
	assert_false((_row(lobby).get_node("%JoinButton") as Button).disabled)


func test_a_full_game_cannot_be_joined() -> void:
	var lobby: Dictionary = _full_lobby()
	lobby["players"] = 4

	assert_true((_row(lobby).get_node("%JoinButton") as Button).disabled)


# ------------------------------------------------------------ the lobby list
#
# Searching the list the rows above sit in. Moved here from
# test_title_screen_shape.gd, which is about the title screen's layout
# (docs/test-audit.md FU19).

func _browser() -> LobbyBrowser:
	var browser: LobbyBrowser = BrowserScene.instantiate()
	add_child_autofree(browser)
	return browser


func _lobbies() -> Array[Dictionary]:
	return [
		{"id": 1, "name": "Friday night", "members": 2, "limit": 4},
		{"id": 2, "name": "FRIDAY REMATCH", "members": 1, "limit": 4},
		{"id": 3, "name": "Sunday roast", "members": 3, "limit": 10},
	] as Array[Dictionary]


func test_the_list_can_be_searched_by_name() -> void:
	# The original had a Search button beside the box. Filtering as you type is
	# the same feature without a button that re-asks a question you have
	# already answered.
	var browser: LobbyBrowser = _browser()
	browser._on_lobby_list(_lobbies())

	(browser.get_node("%SearchField") as LineEdit).text = "friday"
	browser._on_search_changed("friday")

	assert_eq(browser.lobby_rows().size(), 2, "case does not matter")


func test_clearing_the_search_puts_every_game_back() -> void:
	# The original's "did the player search" flag was cleared only on a path
	# the normal flow never reached, so once you had searched the filter went
	# on applying to every later refresh (audit 3.3).
	var browser: LobbyBrowser = _browser()
	browser._on_lobby_list(_lobbies())
	(browser.get_node("%SearchField") as LineEdit).text = "sunday"
	browser._on_search_changed("sunday")
	assert_eq(browser.lobby_rows().size(), 1)

	(browser.get_node("%SearchField") as LineEdit).text = ""
	browser._on_search_changed("")

	assert_eq(browser.lobby_rows().size(), 3)


func test_a_search_that_matches_nothing_says_so() -> void:
	var browser: LobbyBrowser = _browser()
	browser._on_lobby_list(_lobbies())
	(browser.get_node("%SearchField") as LineEdit).text = "zzz"
	browser._on_search_changed("zzz")

	assert_eq(browser.lobby_rows().size(), 0)
	assert_string_contains((browser.get_node("%Status") as Label).text, "zzz")


func test_a_refresh_keeps_whatever_is_in_the_search_box() -> void:
	var browser: LobbyBrowser = _browser()
	(browser.get_node("%SearchField") as LineEdit).text = "sunday"
	browser._on_lobby_list(_lobbies())

	assert_eq(browser.lobby_rows().size(), 1, "the box is read on every list")
