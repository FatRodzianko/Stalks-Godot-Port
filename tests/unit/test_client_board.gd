extends GutTest
## The client's side of starting and leaving a match.
##
## Every test here exists because of a bug found by actually playing two windows,
## not by reasoning about the code. The common thread: `Main` had only ever been
## tested as a *host*, so nothing exercised the client's path from lobby to board.


const GameplayScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")
const LobbyScene: PackedScene = preload("res://src/ui/screens/lobby/lobby_screen.tscn")
const MainScene: PackedScene = preload("res://src/ui/screens/main/main.tscn")

var _library: ContentLibrary
var _harness: NetHarness
## The lobby a test swaps out, and how many state pushes reached the client
## after it had left the tree.
var _swapped_lobby: LobbyScreen
var _pushes_after_swap: int = 0


func before_all() -> void:
	_library = FixedContent.base()


func after_each() -> void:
	if _harness != null and is_instance_valid(_harness):
		_harness.queue_free()
	_harness = null


func _started_match() -> bool:
	_harness = NetHarness.new()
	add_child(_harness)
	if not _harness.start(StalksFixture.make_settings(), _library).is_empty():
		fail_test("harness did not start")
		return false
	if not await _harness.await_join(self):
		fail_test("the client did not connect")
		return false
	await _harness.begin_match(self)
	return true


# --------------------------------------------------------- the board, as a client

func test_the_board_builds_and_fills_for_a_client() -> void:
	if not await _started_match():
		return

	var board: GameplayScreen = GameplayScene.instantiate()
	board.setup(_harness.client)
	add_child_autofree(board)
	await wait_process_frames(2)

	assert_eq(board.get_node("%StalkList").get_child_count(), 10, "every stalk")
	assert_eq(board.get_node("%RankingList").get_child_count(), 2, "both players")
	assert_ne(board.get_node("%CashLabel").text, "", "the client's own cash")


## Across the wire: the host buys, and the client's rankings say so when the
## client hovers the host - the stalk, never the share count (D105, D336).
func test_a_client_sees_what_the_host_owns_in_the_rankings() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = GameplayScene.instantiate()
	board.setup(_harness.client)
	add_child_autofree(board)
	await wait_process_frames(2)

	# Year 0 has trading closed; both ready to open year 1.
	_harness.client.set_ready(&"p1", true)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)

	var stalk: StalkState = null
	for candidate: StalkState in _harness.host.state().stalks:
		if candidate.has_value() and not candidate.definition.investors_are_anonymous:
			stalk = candidate
			break
	_harness.host.request_buy(&"p0", stalk.id, 4)
	await _harness.settle(self)
	await wait_process_frames(2)
	assert_eq(_harness.host.state().player_by_id(&"p0").shares_of(stalk.id), 4, "the host bought")

	var host_row: RankingRow = null
	var order: Array[StringName] = _harness.client.state().latest_result().rankings
	host_row = board.ranking_row(order.find(&"p0"))
	var tip: String = host_row.tooltip().replace("
", " ")
	assert_true(tip.begins_with("Host"), "the host's row: %s" % tip)
	assert_true(tip.contains(stalk.definition.display_name), "got: %s" % tip)
	assert_false(tip.contains("4 "), "never how many: %s" % tip)


# ------------------------------------------------- a swapped-out screen goes quiet
#
# The bug behind "the client didn't load anything". `Main` swaps screens with
# `remove_child` plus `queue_free`, and `queue_free` is deferred. `start_match`
# sends `match_started` and then a state broadcast, so the client swapped to the
# board on the first and the second reached the lobby that was already on its way
# out. It rebuilt its rows while detached from the tree, where `_ready` never
# runs on them, and died on a null `@onready` node.
#
# These reproduce that exact sequence. Both were written vacuous the first time
# — they poked the session with a buy at year 0, which is rejected, and a
# rejection broadcasts nothing — so they passed with the fix removed. They now
# fail without it.

## A connected lobby that has not started yet.
func _joined_lobby() -> bool:
	_harness = NetHarness.new()
	add_child(_harness)
	if not _harness.start(StalksFixture.make_settings(), _library).is_empty():
		fail_test("harness did not start")
		return false
	if not await _harness.await_join(self):
		fail_test("the client did not connect")
		return false
	return true


func test_a_lobby_swapped_out_on_start_ignores_the_state_that_follows() -> void:
	if not await _joined_lobby():
		return

	var lobby: LobbyScreen = LobbyScene.instantiate()
	add_child(lobby)
	lobby.setup(_harness.client)
	assert_gt(lobby.player_rows().size(), 0, "live to begin with")

	# Exactly what Main does: the lobby leaves the tree the moment the match
	# starts, and the state broadcast arrives immediately afterwards.
	_swapped_lobby = lobby
	_pushes_after_swap = 0
	lobby.play_requested.connect(_on_lobby_play_requested)
	_harness.client.player_changed.connect(_on_client_player_changed)

	_harness.client.set_ready(&"p1", true)
	await _harness.settle(self)
	_harness.host.start_match()
	await _harness.settle(self)

	# The scenario really happened: the lobby was swapped out, and a state push
	# reached the client after that (docs/test-audit.md FW21). The guard itself
	# is that the push did not error on the detached lobby.
	assert_false(lobby.is_inside_tree(), "the match started and the lobby left the tree")
	assert_gt(_pushes_after_swap, 0, "a state push arrived after the lobby left")
	_harness.client.player_changed.disconnect(_on_client_player_changed)
	_swapped_lobby = null
	lobby.free()


func _on_lobby_play_requested() -> void:
	remove_child(_swapped_lobby)


func _on_client_player_changed(_player_id: StringName) -> void:
	if _swapped_lobby != null and not _swapped_lobby.is_inside_tree():
		_pushes_after_swap += 1


func test_a_board_out_of_the_tree_ignores_a_trade() -> void:
	# The same exposure on the playing screen, which swaps to the game-over
	# screen the same way. Not seen in play; fixed alongside.
	if not await _started_match():
		return
	# Year 1, so a buy is actually allowed and actually broadcasts.
	_harness.client.set_ready(&"p1", true)
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)
	assert_true(_harness.host.state().is_trading_open(), "the test needs an open market")

	var board: GameplayScreen = GameplayScene.instantiate()
	board.setup(_harness.client)
	add_child(board)
	await wait_process_frames(1)

	remove_child(board)
	watch_signals(_harness.client)
	_harness.host.request_buy(&"p0", _harness.host.state().stalks[0].id, 1)
	await _harness.settle(self)

	assert_signal_emitted(_harness.client, "player_changed", "the trade reached the client")
	assert_false(
		_harness.client.player_changed.is_connected(board._on_player_changed),
		"a detached board must not react",
	)
	board.free()


func test_a_lobby_still_in_the_tree_keeps_reacting() -> void:
	# Guards the fix from going too far: detaching on exit must not stop a live
	# screen from updating.
	if not await _joined_lobby():
		return

	var lobby: LobbyScreen = LobbyScene.instantiate()
	add_child_autofree(lobby)
	lobby.setup(_harness.host, 1234)
	assert_eq(lobby.player_rows().size(), 2)

	assert_eq(_harness.host.kick_player(&"p1"), "")
	await _harness.settle(self, 30)

	assert_eq(lobby.player_rows().size(), 1, "a live lobby should still update")


# ------------------------------------------------------- being removed from a lobby

func test_a_kicked_client_is_told_the_lobby_has_ended() -> void:
	# It used to only write the reason into the status line, leaving the player
	# sitting in a lobby they were no longer part of, still looking at a list of
	# players they could not see any more.
	_harness = NetHarness.new()
	add_child(_harness)
	assert_eq(_harness.start(StalksFixture.make_settings(), _library), "")
	if not await _harness.await_join(self):
		return

	var guest: LobbyScreen = LobbyScene.instantiate()
	add_child_autofree(guest)
	guest.setup(_harness.client)

	var endings: Array[String] = []
	guest.connection_ended.connect(func(reason: String) -> void: endings.append(reason))

	assert_eq(_harness.host.kick_player(&"p1"), "")
	await _harness.settle(self, 30)

	assert_eq(endings.size(), 1, "the screen should end, not just annotate itself")
	if endings.size() == 1:
		assert_string_contains(endings[0].to_lower(), "removed you")


func test_main_returns_to_the_menu_when_a_connection_ends() -> void:
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)

	main._on_connection_ended("The host removed you from the lobby.")

	var menu: MainMenu = main.current_screen() as MainMenu
	assert_not_null(menu, "it should go back to the menu")
	if menu == null:
		return
	assert_true(
		menu.get_node("%ContentWarning").visible,
		"carrying the reason, or the player has no idea what happened",
	)
	var told: String = menu.get_node("%ContentWarning").text.to_lower()
	assert_string_contains(told, "removed you", "say what happened")
	assert_string_contains(told, "title screen", "and say where they have ended up")


# ---------------------------------------------- can a client actually play?
#
# Reported from a real two-window game: "I could join the lobby, but couldn't
# interact with the game at all." Nothing drove the client's board through its
# own controls, so there was nothing to catch it.

func _client_board() -> GameplayScreen:
	var board: GameplayScreen = GameplayScene.instantiate()
	board.setup(_harness.client)
	add_child_autofree(board)
	await wait_process_frames(2)
	return board


func test_a_client_can_ready_up_from_the_board() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()

	var ready_button: Button = board.get_node("%ReadyButton")
	ready_button.pressed.emit()
	await _harness.settle(self)

	assert_true(
		_harness.host.state().player_by_id(&"p1").is_ready,
		"the host should have recorded the client's readiness",
	)


func test_a_clients_board_opens_for_trading_in_year_one() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()

	# Both ready, so the year advances.
	board.get_node("%ReadyButton").pressed.emit()
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)
	await wait_process_frames(2)

	assert_eq(_harness.client.state().year, 1, "the client should have advanced too")

	var first_row: StalkRow = board.get_node("%StalkList").get_child(0)
	var buy_button: Button = first_row.get_node("%BuyButton")
	var amount: LineEdit = first_row.get_node("%Amount")
	assert_false(buy_button.disabled, "a client should be able to buy in year 1")
	assert_true(amount.editable, "and type an amount")


func test_a_client_can_buy_through_the_real_controls() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()
	board.get_node("%ReadyButton").pressed.emit()
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)
	await wait_process_frames(2)

	var first_row: StalkRow = board.get_node("%StalkList").get_child(0)
	var amount: LineEdit = first_row.get_node("%Amount")
	amount.text = "2"
	amount.text_changed.emit("2")
	first_row.get_node("%BuyButton").pressed.emit()
	await _harness.settle(self)

	assert_eq(
		_harness.host.state().player_by_id(&"p1").shares_of(first_row.stalk_id()), 2,
		"the host should have applied the client's purchase",
	)


# ------------------------------------------------ the board must answer a press
#
# "Couldn't interact with the game at all." The board never connected
# `ready_state_changed`, so pressing Ready changed nothing on screen: the button
# kept its old label, the rankings did not update, and no message appeared. In a
# solo game the year advances instantly, so it never showed.

func test_the_board_says_you_are_ready_after_you_press_it() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()
	var ready_button: Button = board.get_node("%ReadyButton")
	assert_eq(ready_button.text, "Ready for New Year")

	ready_button.pressed.emit()
	await _harness.settle(self)

	assert_eq(ready_button.text, "Waiting...", "the button must acknowledge the press")


func test_the_board_names_who_it_is_waiting_for() -> void:
	# A screen that simply stops responding reads as broken rather than waiting.
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()

	board.get_node("%ReadyButton").pressed.emit()
	await _harness.settle(self)

	assert_string_contains(board.get_node("%InfoLabel").text, "Host")


func test_readying_up_can_be_undone_from_the_board() -> void:
	# Readying by accident would otherwise trap you waiting for a year you did
	# not want to start.
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()
	var ready_button: Button = board.get_node("%ReadyButton")

	ready_button.pressed.emit()
	await _harness.settle(self)
	assert_true(_harness.host.state().player_by_id(&"p1").is_ready)

	ready_button.pressed.emit()
	await _harness.settle(self)

	assert_false(_harness.host.state().player_by_id(&"p1").is_ready, "un-readied")
	assert_eq(ready_button.text, "Ready for New Year", "and the button says so")


func test_the_board_shows_another_players_readiness() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()

	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)

	var host_row: RankingRow = null
	for row: RankingRow in board.get_node("%RankingList").get_children():
		if row.get_node("%Name").text.contains("Host"):
			host_row = row
	assert_not_null(host_row, "the host should be in the rankings")
	if host_row == null:
		return
	# Found by contains rather than begins_with because the host carries a
	# tag after their name — which a client can see too, since the roster
	# order travels with the snapshot.
	assert_string_contains(host_row.get_node("%Name").text, "(Host)",
		"a client should be able to tell who is hosting")
	# The dot is green when ready, red when not. Asserting the colour rather
	# than a label because that is what a player actually reads here.
	assert_eq(
		host_row.get_node("%ReadyDot").modulate, Palette.BULL,
		"the other player's dot should turn ready",
	)


# --------------------------------------------------------------- yeehaw, both ways
#
# Reported: "one player presses 'Can I get a yeehaw?' and there's a message, but
# the button does not change to 'give' for the other player." A pending request
# was a passing signal, so there was nothing left to answer. It is match state
# now, exactly as the original kept it. See docs/game-rules.md 10.

func test_asking_turns_the_other_players_button_into_give() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()
	var button: Button = board.get_node("%YeehawButton")
	assert_eq(button.text, "Can I Get a Yeehaw?")

	_harness.host.request_yeehaw(&"p0")
	await _harness.settle(self)

	assert_eq(button.text, "Give Yeehaw", "the client should be offered the answer")
	assert_false(button.disabled, "and be able to press it")


func test_the_asker_cannot_answer_their_own_ask() -> void:
	# The original hid the button for the asker. This disables it instead, to
	# keep the top bar from reflowing (D37), with the reason in the tooltip.
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()

	_harness.client.request_yeehaw(&"p1")
	await _harness.settle(self)

	var button: Button = board.get_node("%YeehawButton")
	assert_eq(button.text, "Give Yeehaw")
	assert_true(button.disabled, "you cannot yeehaw yourself")
	assert_string_contains(button.tooltip_text.to_lower(), "yourself")


func test_pressing_give_answers_the_request_for_everybody() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()
	var given: Array = []
	_harness.host.yeehaw_given.connect(
		func(giver: StringName, receiver: StringName, _clip: int) -> void: given.append([giver, receiver])
	)

	_harness.host.request_yeehaw(&"p0")
	await _harness.settle(self)
	board.get_node("%YeehawButton").pressed.emit()
	await _harness.settle(self)

	assert_eq(given, [[&"p1", &"p0"]], "the client gave one to the host")
	assert_false(_harness.host.state().is_yeehaw_pending(), "and the ask is answered")
	assert_eq(
		board.get_node("%YeehawButton").text, "Can I Get a Yeehaw?",
		"the button should go back to asking",
	)


func test_only_one_request_is_pending_at_a_time() -> void:
	if not await _started_match():
		return
	_harness.host.request_yeehaw(&"p0")
	await _harness.settle(self)

	var refusals: Array[String] = []
	_harness.client.action_rejected.connect(
		func(_id: StringName, reason: String) -> void: refusals.append(reason)
	)
	_harness.client.request_yeehaw(&"p1")
	await _harness.settle(self)

	assert_eq(_harness.host.state().yeehaw_requested_by, &"p0", "the first ask stands")
	assert_eq(refusals.size(), 1, "and the second is refused")


func test_an_unanswered_request_does_not_outlive_the_year() -> void:
	# The original left it pending forever, so one ignored ask locked the button
	# into "Give Yeehaw" for the rest of the match. See D52.
	if not await _started_match():
		return
	_harness.host.request_yeehaw(&"p0")
	await _harness.settle(self)
	assert_true(_harness.host.state().is_yeehaw_pending())

	_harness.client.set_ready(&"p1", true)
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)

	assert_eq(_harness.host.state().year, 1)
	assert_false(_harness.host.state().is_yeehaw_pending(), "a new year clears it")
	assert_false(_harness.client.state().is_yeehaw_pending(), "on both sides")


# ------------------------------------------------- a client must see the news
#
# Reported: a client never saw "Host wants a yeehaw!", though it saw its own
# dividend messages. The host follows every broadcast with a state push, and the
# board cleared its message line on any state change — so on a client the
# message was wiped in the same frame it appeared. Hosting hid it, because the
# host never pushes state to itself.

func test_a_client_sees_a_message_about_another_players_yeehaw() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()

	_harness.host.request_yeehaw(&"p0")
	await _harness.settle(self)

	assert_string_contains(board.current_message(), "Host")


func test_a_client_sees_a_message_when_a_yeehaw_is_given() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _client_board()

	_harness.client.request_yeehaw(&"p1")
	await _harness.settle(self)
	_harness.host.give_yeehaw(&"p0")
	await _harness.settle(self)

	# Names the giver, which the client's own "you asked" message does not.
	assert_string_contains(board.current_message(), "Host")


func test_another_players_trade_does_not_clear_your_typing() -> void:
	# The amount field was reset on every state change, so a half-typed quantity
	# vanished whenever anybody else bought anything.
	if not await _started_match():
		return
	_harness.client.set_ready(&"p1", true)
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)
	var board: GameplayScreen = await _client_board()

	var row: StalkRow = board.get_node("%StalkList").get_child(0)
	var amount: LineEdit = row.get_node("%Amount")
	amount.text = "3"
	amount.text_changed.emit("3")

	_harness.host.request_buy(&"p0", _harness.host.state().stalks[1].id, 1)
	await _harness.settle(self)

	assert_eq(amount.text, "3", "somebody else trading must not clear your field")


func test_your_own_trade_does_clear_your_typing() -> void:
	# The behaviour the clearing was there for in the first place.
	if not await _started_match():
		return
	_harness.client.set_ready(&"p1", true)
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)
	var board: GameplayScreen = await _client_board()

	var row: StalkRow = board.get_node("%StalkList").get_child(0)
	var amount: LineEdit = row.get_node("%Amount")
	amount.text = "1"
	amount.text_changed.emit("1")
	row.get_node("%BuyButton").pressed.emit()
	await _harness.settle(self)

	assert_eq(amount.text, "", "your own purchase should clear the field")


func test_another_players_trade_does_not_clear_your_sell_typing() -> void:
	# Regression, code audit 2026-12-05 (D349). The SELL twin of the test
	# above: HOLDINGS was rebuilt on every refresh, so a half-typed sell
	# quantity vanished whenever anybody else traded or readied up.
	var amount: LineEdit = await _typed_into_a_holding("1")
	if amount == null:
		return

	_harness.host.request_buy(&"p0", _harness.host.state().stalks[3].id, 1)
	await _harness.settle(self)

	assert_true(is_instance_valid(amount), "the row should be kept, not rebuilt")
	assert_eq(amount.text, "1", "somebody else trading must not clear your field")


func test_your_own_trade_does_clear_your_sell_typing() -> void:
	var amount: LineEdit = await _typed_into_a_holding("1")
	if amount == null:
		return

	var other: StringName = _harness.client.state().stalks[3].id
	_harness.client.request_buy(&"p1", other, 1)
	await _harness.settle(self)

	assert_eq(amount.text, "", "your own trade should clear the field")


## Starts a match where the client holds 2 shares, opens its board, and types
## `text` into the first holding's SELL box. Null if the match did not start.
func _typed_into_a_holding(text: String) -> LineEdit:
	if not await _started_match():
		return null
	_harness.client.set_ready(&"p1", true)
	await _harness.settle(self)
	_harness.host.set_ready(&"p0", true)
	await _harness.settle(self)

	var held: StringName = &""
	for stalk: StalkState in _harness.client.state().stalks:
		if stalk.has_value():
			held = stalk.id
			break
	_harness.client.request_buy(&"p1", held, 2)
	await _harness.settle(self)

	var board: GameplayScreen = await _client_board()
	var row: HoldingRow = board.holding_row_for(held)
	assert_not_null(row, "the client should hold the stalk it bought")
	if row == null:
		return null
	var amount: LineEdit = row.get_node("%Amount")
	amount.text = text
	amount.text_changed.emit(text)
	return amount


# ------------------------------------------- the host going away, mid-match
#
# Reported from a two-machine game: when the host left, the client was left on
# a board that looked live and answered every click with "Not connected."
# It should be told the host has gone, and put back on the title screen.
#
# "Not connected" is what a client says when it tries to act with no seat. The
# playing screen was the one screen that never listened for the connection
# being lost — the lobby did, from the day a kick was added, but nothing
# connected the same signal once the match was under way.

func test_a_playing_client_is_told_when_the_host_goes_away() -> void:
	if not await _started_match():
		return

	var board: GameplayScreen = GameplayScene.instantiate()
	board.setup(_harness.client)
	add_child_autofree(board)
	await wait_process_frames(2)

	var endings: Array[String] = []
	board.connection_ended.connect(func(reason: String) -> void: endings.append(reason))

	_harness.host.close()
	await _harness.settle(self, 60)

	assert_eq(endings.size(), 1, "the board should end, not sit there refusing clicks")
	if endings.is_empty():
		return
	assert_string_contains(endings[0].to_lower(), "host")


func test_main_listens_for_the_board_losing_its_connection() -> void:
	# The other half of the chain. A board that emitted into nothing would look
	# exactly like the test above passing, so this checks that the screen host
	# is on the other end of the signal. What it then does with it is
	# test_main_returns_to_the_menu_when_a_connection_ends, above.
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	main.start_match(StalksFixture.make_settings())

	var board: GameplayScreen = main.current_screen() as GameplayScreen
	assert_not_null(board, "a match should put the board on screen")
	if board == null:
		return
	assert_gt(board.connection_ended.get_connections().size(), 0,
		"nobody is listening for the board losing its connection")


func test_the_host_is_told_when_a_player_leaves_mid_match() -> void:
	# The mirror of the above. The host keeps playing — that part already
	# worked — but the player simply vanished from the standings, which
	# reads as a fault rather than as somebody leaving.
	if not await _started_match():
		return

	var board: GameplayScreen = GameplayScene.instantiate()
	board.setup(_harness.host)
	add_child_autofree(board)
	await wait_process_frames(2)

	var who: String = _harness.host.state().player_by_id(&"p1").display_name
	_harness.client.close()
	await _harness.settle(self, 60)

	assert_string_contains(board.current_message().to_lower(), who.to_lower())
	assert_string_contains(board.current_message().to_lower(), "left")


# ------------------------------------------- the years before this client came
#
# A client builds its year-by-year record from the broadcasts it is present
# for, so a player who arrives mid-match - rejoining, or reconnecting after a
# migration - used to end the game with a record that started wherever they
# happened to turn up. The welcome carries the whole thing now. D118.

## A client session off the tree, welcomed by hand the way the host's RPC does.
func _welcomed_client(history: Array) -> ClientSession:
	var session: ClientSession = ClientSession.new()
	session.name = NetworkedSession.NODE_NAME
	session._library = _library
	session._state = GameState.new(null)
	add_child_autofree(session)

	var played: GameState = StalksFixture.make_state(10, 2)
	session._on_welcomed(&"p1", StateSync.encode_state(played), history)
	return session


## The years a host has played, in a match this client has only just entered.
func _two_years_of_history() -> Array:
	var played: GameState = StalksFixture.make_state(10, 2)
	var resolver: YearResolver = StalksFixture.real_resolver(_library.stalks)
	var rng: RandomNumberGenerator = StalksFixture.rng(11)
	resolver.advance_year(played, rng)
	resolver.advance_year(played, rng)
	return StateSync.encode_history(played)


func test_a_client_welcomed_mid_match_gets_the_years_it_missed() -> void:
	var session: ClientSession = _welcomed_client(_two_years_of_history())

	assert_eq(
		session.state().history.size(),
		2,
		"the year-by-year page should show the whole match, not just the rest of it",
	)


## The page reads `history` in order, so the order has to survive the wire.
func test_the_years_it_missed_arrive_in_order() -> void:
	var session: ClientSession = _welcomed_client(_two_years_of_history())

	var years: Array[int] = []
	for result: YearResult in session.state().history:
		years.append(result.year)

	assert_eq(years, [1, 2] as Array[int])


## A first join has nothing behind it, and must not be broken by the new
## argument.
func test_a_client_joining_a_fresh_lobby_has_an_empty_record() -> void:
	var session: ClientSession = _welcomed_client([] as Array)

	assert_eq(session.state().history.size(), 0)
	assert_true(session.has_joined(), "and is welcomed all the same")


# --------------------------------------------- the host noticing a player return
#
# `_reclaim_slot` clears the away flag on the host's own state and
# `_broadcast_state` tells every client - but it skips the host's own peer, so
# nothing redrew the host's rankings. A rejoined player kept a grey dot on the
# host's screen until something unrelated forced a refresh, usually another
# player readying up. Reported from play. D120.

func _host_board() -> GameplayScreen:
	var board: GameplayScreen = GameplayScene.instantiate()
	board.setup(_harness.host)
	add_child_autofree(board)
	await wait_process_frames(2)
	return board


## Marks the client's player away on the host, as a dropped peer does.
func _away_on_the_host() -> PlayerState:
	var player: PlayerState = _harness.host.state().player_by_id(&"p1")
	player.is_away = true
	return player


func test_the_host_board_redraws_when_a_player_comes_back() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _host_board()
	var player: PlayerState = _away_on_the_host()
	board.refresh()
	await wait_process_frames(1)
	assert_string_contains(_rankings_name_tags(board), "away")

	# What the reclaim path emits once the returning peer is seated again.
	player.is_away = false
	_harness.host.player_joined.emit(&"p1")
	await wait_process_frames(1)

	assert_false(
		_rankings_name_tags(board).contains("away"),
		"the host's rankings should stop calling them away: %s" % _rankings_name_tags(board),
	)


## Every name in the rankings, tags included, as one string.
func _rankings_name_tags(board: GameplayScreen) -> String:
	var names: PackedStringArray = []
	for row: RankingRow in board.get_node("%RankingList").get_children():
		names.append(row.get_node("%Name").text)
	return " | ".join(names)


func test_the_host_is_told_a_player_rejoined() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _host_board()
	_away_on_the_host().is_away = false

	_harness.host.player_joined.emit(&"p1")
	await wait_process_frames(1)

	assert_string_contains(board.current_message().to_lower(), "rejoined")


## The message names whoever came back, the way the leaving one does.
func test_the_rejoin_message_names_the_player() -> void:
	if not await _started_match():
		return
	var board: GameplayScreen = await _host_board()
	var who: String = _harness.host.display_name_of(&"p1")
	assert_false(who.is_empty(), "the test needs a named player")

	_harness.host.player_joined.emit(&"p1")
	await wait_process_frames(1)

	assert_string_contains(board.current_message(), who)


# ------------------------------------------- the event strip on a rebuilt board
#
# The strip was written only by the year-resolved signal, so a board built
# after a year had turned started blank and stayed blank until the next one.
# A rejoining player saw no event text, and neither did a new host, because
# migrating rebuilds the board. D121.

## A state whose last year carried a special event, as a rejoining client's
## replica does once the welcome brings the history (D118).
func _state_with_an_event_behind_it() -> GameState:
	var played: GameState = StalksFixture.make_state(10, 2)
	var resolver: YearResolver = StalksFixture.real_resolver(_library.stalks)
	var rng: RandomNumberGenerator = StalksFixture.rng(3)
	var guard: int = 0
	while guard < 12:
		resolver.advance_year(played, rng)
		guard += 1
		if played.latest_result().event != null:
			return played
	fail_test("no special event fired in twelve years")
	return played


## A board built fresh on a session that is already mid-match.
func _board_on_a_match_in_progress() -> GameplayScreen:
	var played: GameState = _state_with_an_event_behind_it()
	var session: LocalSession = LocalSession.create(
		StalksFixture.make_settings(), _library
	)
	add_child_autofree(session)
	# Stand in for a welcome, or for take_over promoting a client's own copy:
	# a session holding a match that has already run.
	session._authority.state = played

	var board: GameplayScreen = GameplayScene.instantiate()
	board.setup(session)
	add_child_autofree(board)
	await wait_process_frames(2)
	return board


func test_a_board_built_mid_match_shows_the_years_event() -> void:
	var board: GameplayScreen = await _board_on_a_match_in_progress()

	assert_false(
		board.get_node("%EventFlavour").full_text().is_empty(),
		"a rebuilt board should carry the year's event, not a blank strip",
	)


func test_the_rebuilt_strip_says_what_the_event_did() -> void:
	var board: GameplayScreen = await _board_on_a_match_in_progress()

	assert_string_contains(
		(board.get_node("%EventEffect") as Label).text.to_lower(),
		" by ",
		"the effect line should name the movement",
	)


## `refresh()` runs on every broadcast, so it must not keep snatching a long
## description back to its first line while somebody is reading it.
func test_refreshing_does_not_restart_a_description_being_read() -> void:
	var board: GameplayScreen = await _board_on_a_match_in_progress()
	var flavour: ScrollingLabel = board.get_node("%EventFlavour")
	flavour.set_full_text("word ".repeat(400))
	flavour.mouse_entered.emit()
	flavour.step()
	var moved_to: int = flavour.lines_skipped()
	assert_gt(moved_to, 0, "the test needs it scrolled first")

	board.refresh()
	await wait_process_frames(1)

	assert_eq(flavour.lines_skipped(), moved_to, "the scroll position should hold")
