extends GutTest
## Bots in a hosted match (docs/decisions.md D464): the host adds and plays
## them, a person comes before a bot, and a bot outlives the host who added it.
##
## Joining and playing run over a real socket (`NetHarness`). Taking over and
## loading need no guest, so those use a stub transport.


const HOST_STEAM: int = 101
const GUEST_STEAM: int = 202
const CY_STEAM: int = 303
const STRANGER_STEAM: int = 909

const LobbyScene: PackedScene = preload("res://src/ui/screens/lobby/lobby_screen.tscn")


# ------------------------------------------------------------------ helpers

func _settings(mode: GameMode.Value, player_count: int = 4) -> GameSettings:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.rng_seed = 4242
	settings.max_years = 10
	settings.loans_enabled = true
	settings.player_count = player_count
	return settings


## A lobby of four with a host and `bots` bots in it, and a guest on the way in.
func _lobby(bots: int, mode: GameMode.Value = GameMode.Value.BASE) -> NetHarness:
	var harness: NetHarness = NetHarness.new()
	add_child_autofree(harness)
	assert_eq(harness.start(_settings(mode), FixedContent.for_mode(mode)), "")
	for _bot: int in bots:
		assert_eq(harness.host.add_bot(), "")
	return harness


func _names(state: GameState) -> Array[String]:
	var names: Array[String] = []
	for player: PlayerState in state.players:
		names.append(player.display_name)
	return names


## Everything about every player that a bot's choices could change.
func _positions(state: GameState) -> Array[String]:
	var lines: Array[String] = []
	for player: PlayerState in state.players:
		lines.append("%s %d %d %d %s" % [
			player.id, player.cash, player.net_worth, player.owes(), var_to_str(player.holdings),
		])
	return lines


## A match played alone with three bots for `years` years, saved and read back.
func _saved_with_bots(session: LocalSession, mode: GameMode.Value) -> SaveGame.Loaded:
	var loaded: SaveGame.Loaded = SaveGame.restore(SaveGame.record(
		session.state(), session._authority.rng_state(), session._authority.draw_record(),
		&"p0", SaveGame.KIND_ONLINE, "Friday", 1000,
	), FixedContent.for_mode(mode))
	assert_eq(loaded.problem, "", "it loads")
	return loaded


func _alone_with_bots(mode: GameMode.Value, years: int) -> LocalSession:
	var settings: GameSettings = _settings(mode)
	settings.bot_count = 3
	var session: LocalSession = LocalSession.create(settings, FixedContent.for_mode(mode))
	add_child_autofree(session)
	for _year: int in years:
		session.set_ready(&"p0", true)
	return session


## A loaded hosted game of Host, Guest, Cy (both away) and Bot 1, two years in.
func _loaded_game() -> SaveGame.Loaded:
	var loaded: SaveGame.Loaded = _saved_with_bots(
		_alone_with_bots(GameMode.Value.BASE, 2), GameMode.Value.BASE
	)
	var accounts: Array[int] = [HOST_STEAM, GUEST_STEAM, CY_STEAM]
	var names: Array[String] = ["Host", "Guest", "Cy"]
	for index: int in accounts.size():
		var player: PlayerState = loaded.state.players[index]
		player.is_bot = false
		player.steam_id = accounts[index]
		player.display_name = names[index]
	loaded.state.players[3].display_name = "Bot 1"
	return loaded


func _loaded_host(loaded: SaveGame.Loaded) -> HostSession:
	var result: Dictionary = HostSession.from_save(
		StubTransport.new(), loaded, FixedContent.base(), HOST_STEAM
	)
	assert_eq(String(result["error"]), "")
	var host: HostSession = result["session"]
	autofree(host)
	return host


# ------------------------------------------------------------------- the lobby

func test_a_person_joining_a_full_lobby_takes_the_last_bots_place() -> void:
	var harness: NetHarness = _lobby(3)
	assert_ne(harness.host.add_bot(), "", "four is the limit, bots included")
	assert_true(await harness.await_join(self), "the guest is not turned away")
	await harness.settle(self)
	var expected: Array[String] = ["Host", "Bot 1", "Bot 2", "Guest"]
	assert_eq(_names(harness.host.state()), expected)
	assert_eq(_names(harness.client.state()), expected, "and the guest sees the same")
	assert_true(harness.client.state().players[1].is_bot)
	assert_eq(harness.host.waiting_on(), PackedStringArray(["Guest"]), "never on a bot")


func test_a_removed_bot_leaves_and_its_name_is_used_again() -> void:
	var harness: NetHarness = _lobby(2)
	assert_true(await harness.await_join(self))
	assert_eq(harness.host.kick_player(&"p1"), "")
	await harness.settle(self)
	assert_eq(_names(harness.client.state()), ["Host", "Bot 2", "Guest"] as Array[String])
	assert_eq(harness.host.add_bot(), "")
	assert_eq(harness.host.state().players.back().display_name, "Bot 1")


func test_no_bot_joins_a_match_that_has_started() -> void:
	var harness: NetHarness = _lobby(1)
	assert_true(await harness.await_join(self))
	await harness.begin_match(self)
	assert_ne(harness.host.add_bot(), "")
	assert_ne(harness.host.kick_player(&"p1"), "", "nor leaves one")
	assert_eq(harness.host.state().players.size(), 3)


# ----------------------------------------------------------------- the match

func test_every_machine_sees_the_bots_trades_and_only_people_are_waited_on() -> void:
	for mode: GameMode.Value in GameMode.ALL:
		var harness: NetHarness = _lobby(2, mode)
		assert_true(await harness.await_join(self))
		await harness.begin_match(self)
		for year: int in range(1, 5):
			harness.host.set_ready(&"p0", true)
			assert_eq(harness.host.state().year, year - 1, "the guest is still waited on")
			harness.client.set_ready(harness.client.local_player_id(), true)
			await harness.settle(self)
			assert_eq(harness.host.state().year, year)
			assert_eq(harness.client.state().year, year)
			assert_eq(_positions(harness.client.state()), _positions(harness.host.state()))
		for bot_id: StringName in [&"p1", &"p2"]:
			assert_gt(harness.client.state().player_by_id(bot_id).held_stalk_ids().size(), 0)


func test_a_bot_cannot_be_messaged_or_put_in_a_room() -> void:
	var harness: NetHarness = _lobby(1)
	assert_true(await harness.await_join(self))
	await harness.begin_match(self)
	assert_ne(harness.host.send_message(&"p1", "hello"), "")
	assert_ne(harness.host.create_room("Tips", [&"p1"] as Array[StringName]), "")
	assert_eq(harness.host.create_room("Tips", [&"p2"] as Array[StringName]), "", "a person can")


# ------------------------------------------------------- when the host walks out

## The next host plays the bots exactly as the last one would have.
func test_bots_play_on_unchanged_under_a_new_host() -> void:
	for mode: GameMode.Value in GameMode.ALL:
		var before: LocalSession = _alone_with_bots(mode, 3)
		var loaded: SaveGame.Loaded = _saved_with_bots(before, mode)
		var result: Dictionary = HostSession.take_over(
			StubTransport.new(), loaded.state, FixedContent.for_mode(mode), &"p0",
			loaded.rng_state, loaded.draw_record,
		)
		assert_eq(String(result["error"]), "")
		var after: HostSession = result["session"]
		autofree(after)
		for player: PlayerState in after.state().players:
			assert_false(player.is_away, "%s is here" % player.id)
		for _year: int in 3:
			before.set_ready(&"p0", true)
			after._authority.set_ready(&"p0", true)
			assert_true(after.state().all_players_ready())
			after._advance()
			assert_eq(_positions(after.state()), _positions(before.state()))


# --------------------------------------------------------------- the rematch

func test_a_rematch_brings_the_bots_and_a_fresh_start_for_them() -> void:
	for mode: GameMode.Value in GameMode.ALL:
		var harness: NetHarness = _lobby(2, mode)
		assert_true(await harness.await_join(self))
		await harness.begin_match(self)
		harness.host.set_ready(&"p0", true)
		harness.client.set_ready(harness.client.local_player_id(), true)
		await harness.settle(self)
		harness.host.state().is_over = true
		harness.host._broadcast_state(&"")
		await harness.settle(self)

		harness.host.offer_rematch()
		var bots: Array[String] = ["Host", "Bot 1", "Bot 2"]
		assert_eq(_names(harness.host.state()), bots)
		assert_true(harness.host.state().players[1].is_bot)
		assert_true(harness.host.state().players[1].holdings.is_empty())
		# Full, so the returning guest has to be let in ahead of a bot.
		assert_eq(harness.host.add_bot(), "")
		await harness.settle(self)
		harness.client.join_rematch()
		await harness.settle(self, 10)
		var seated: Array[String] = ["Host", "Bot 1", "Bot 2", "Guest"]
		assert_eq(_names(harness.client.state()), seated)

		await harness.begin_match(self)
		harness.host.set_ready(&"p0", true)
		harness.client.set_ready(harness.client.local_player_id(), true)
		await harness.settle(self)
		assert_eq(harness.client.state().year, 1, "the new match plays")
		assert_gt(harness.client.state().player_by_id(&"p1").held_stalk_ids().size(), 0)
		assert_eq(_positions(harness.client.state()), _positions(harness.host.state()))


# ------------------------------------------------------------- a loaded game

func test_a_loaded_games_bot_is_here_and_its_seat_is_not_given_away() -> void:
	var host: HostSession = _loaded_host(_loaded_game())
	assert_false(host.is_away(&"p3"))
	assert_false(host.waiting_on().has("Bot 1"))
	assert_ne(host.why_not_rejoin(STRANGER_STEAM), "", "a stranger does not displace it")
	assert_ne(host.add_bot(), "", "and no seat is added to a match under way")


func test_a_bot_takes_an_absent_players_seat_and_everything_in_it() -> void:
	var host: HostSession = _loaded_host(_loaded_game())
	var seat: PlayerState = host.state().player_by_id(&"p1")
	var cash: int = seat.cash
	var held: Dictionary[StringName, int] = seat.holdings.duplicate()
	assert_eq(host.give_seat_to_bot(&"p1"), "")
	assert_true(seat.is_bot)
	assert_false(seat.is_away)
	assert_eq(seat.display_name, "Bot 2")
	assert_eq(seat.cash, cash)
	assert_eq(seat.holdings, held)
	assert_ne(host.why_not_rejoin(GUEST_STEAM), "", "it is no longer kept for them")
	assert_ne(host.give_seat_to_bot(&"p0"), "", "never the seat of somebody who is here")


func test_a_freed_bots_seat_goes_to_the_next_person() -> void:
	var loaded: SaveGame.Loaded = _loaded_game()
	var cash: int = loaded.state.player_by_id(&"p3").cash
	var harness: NetHarness = NetHarness.new()
	add_child_autofree(harness)
	var vouching: Callable = func(for_port: int) -> Transport:
		var transport: VouchingTransport = VouchingTransport.new(for_port)
		transport.accounts = [STRANGER_STEAM]
		return transport
	harness.host_transport_for = vouching
	assert_eq(harness.start_from_save(
		loaded, FixedContent.base(), "Dee", STRANGER_STEAM, HOST_STEAM
	), "")
	assert_eq(harness.host.free_seat(&"p3"), "")
	assert_true(await harness.await_join(self), "seated")
	assert_eq(harness.client.local_player_id(), &"p3")
	var seat: PlayerState = harness.host.state().player_by_id(&"p3")
	assert_eq(seat.display_name, "Dee")
	assert_eq(seat.cash, cash)
	assert_false(seat.is_bot, "a person plays it now")

	await harness.begin_match(self)
	harness.host.set_ready(&"p0", true)
	assert_eq(harness.host.state().year, 2, "and is waited on")


# ---------------------------------------------------------------- the buttons

func _screen(session: GameSession) -> LobbyScreen:
	var screen: LobbyScreen = LobbyScene.instantiate()
	add_child_autofree(screen)
	screen.setup(session)
	return screen


func _button(screen: LobbyScreen, player_id: StringName, button: String) -> Button:
	for node: Node in screen.player_rows():
		var row: LobbyRow = node as LobbyRow
		if row.player_id() == player_id:
			return row.get_node("%" + button) as Button
	return null


func test_the_host_adds_and_removes_bots_and_a_guest_cannot() -> void:
	var harness: NetHarness = _lobby(1)
	assert_true(await harness.await_join(self))
	await harness.settle(self)
	var screen: LobbyScreen = _screen(harness.host)
	var guest_screen: LobbyScreen = _screen(harness.client)
	var add: Button = screen.get_node("%AddBotButton") as Button
	assert_true(add.visible)
	assert_false(add.disabled)
	assert_false((guest_screen.get_node("%AddBotButton") as Button).visible)
	assert_false(_button(guest_screen, &"p1", "Kick").visible)

	add.pressed.emit()
	assert_eq(harness.host.state().players.size(), 4)
	assert_true(add.disabled, "the game is full")
	_button(screen, &"p1", "Kick").pressed.emit()
	assert_eq(harness.host.state().players.size(), 3)
	assert_false(add.disabled)


func test_a_loaded_lobby_swaps_bots_in_and_out_seat_by_seat() -> void:
	var host: HostSession = _loaded_host(_loaded_game())
	var screen: LobbyScreen = _screen(host)
	assert_false((screen.get_node("%AddBotButton") as Button).visible)
	assert_false(_button(screen, &"p0", "AddBot").visible, "the host's own seat")
	assert_false(_button(screen, &"p3", "Kick").visible, "a seat in the match stays")

	_button(screen, &"p1", "AddBot").pressed.emit()
	assert_true(host.state().player_by_id(&"p1").is_bot)
	assert_false(_button(screen, &"p1", "AddBot").visible)
	_button(screen, &"p1", "FreeSeat").pressed.emit()
	assert_false(host.state().player_by_id(&"p1").is_bot)
	assert_true(_button(screen, &"p1", "AddBot").visible, "and a bot can have it again")
