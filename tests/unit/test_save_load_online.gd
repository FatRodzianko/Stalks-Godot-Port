extends GutTest
## A hosted game saved and loaded (decisions.md D452, phase 2): the host's
## save, and the lobby a loaded game opens in, where every seat but the host's
## is held for the Steam account that played it.
##
## Steam is not reachable from a test (docs/testing.md, "No test may touch
## Steam"). The accounts are what `VouchingTransport` says each arrival is, in
## the order they arrive, which is what `SteamTransport.account_of` does for
## real (D447). So the rule is tested, and Steam's own part is not: whether an
## invite reaches an invite-only lobby, and whether MAKE PUBLIC lists it.
##
## That a loaded game plays on exactly as it would have is
## `test_save_load.gd`'s job. A loaded host builds its match with the same
## `LocalSession.resume_authority`, which is checked here only by the random
## stream and the bags coming back.


const HOST_STEAM: int = 101
const GUEST_STEAM: int = 202
const CY_STEAM: int = 303
const STRANGER_STEAM: int = 909

const MainScene: PackedScene = preload("res://src/ui/screens/main/main.tscn")
const LobbyScene: PackedScene = preload("res://src/ui/screens/lobby/lobby_screen.tscn")


func before_each() -> void:
	SaveGame.folder = SaveGame.FOLDER.get_base_dir().path_join(
		"test_run/%d/online_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	)


func after_each() -> void:
	if DirAccess.dir_exists_absolute(SaveGame.folder):
		for file_name: String in DirAccess.get_files_at(SaveGame.folder):
			DirAccess.remove_absolute(SaveGame.folder.path_join(file_name))
		DirAccess.remove_absolute(SaveGame.folder)


# ------------------------------------------------------------------ helpers

## A three-seat hosted match played `years` years with trades, saved as an
## online game and loaded back, as LOAD GAME on HOST ONLINE does.
func _saved(years: int = 2) -> SaveGame.Loaded:
	var settings: GameSettings = GameSettings.new()
	settings.rng_seed = 4242
	settings.player_count = 3
	settings.max_years = 10
	settings.loans_enabled = true
	settings.game_name = "Friday"
	var library: ContentLibrary = FixedContent.for_mode(settings.mode)
	var names: Array[String] = ["Host", "Guest", "Cy"]
	var authority: MatchAuthority = LocalSession.build_authority(settings, library, names)
	authority.state.players[0].steam_id = HOST_STEAM
	authority.state.players[1].steam_id = GUEST_STEAM
	authority.state.players[2].steam_id = CY_STEAM
	for _year: int in years:
		WireMatch.trade(authority)
		for player: PlayerState in authority.state.players:
			authority.set_ready(player.id, true)
		authority.advance_year()
	var data: Dictionary = SaveGame.record(
		authority.state, authority.rng_state(), authority.draw_record(), &"p0",
		SaveGame.KIND_ONLINE, "Friday", 1000,
	)
	assert_eq(SaveGame.write(data), "", "it is written")
	var read_back: Dictionary = SaveGame.read(SaveGame.path_for("Friday"))
	var loaded: SaveGame.Loaded = SaveGame.restore(read_back, FixedContent.for_mode(SaveGame.mode_of(read_back)))
	assert_eq(loaded.problem, "", "it loads")
	return loaded


## A loaded game's lobby, with a client arriving as `steam_id`.
func _lobby(loaded: SaveGame.Loaded, steam_id: int, guest_name: String = "Arrival") -> NetHarness:
	var harness: NetHarness = NetHarness.new()
	add_child_autofree(harness)
	var vouching: Callable = func(for_port: int) -> Transport:
		var transport: VouchingTransport = VouchingTransport.new(for_port)
		transport.accounts = [steam_id]
		return transport
	harness.host_transport_for = vouching
	var library: ContentLibrary = FixedContent.for_mode(loaded.state.settings.mode)
	assert_eq(harness.start_from_save(loaded, library, guest_name, steam_id, HOST_STEAM), "")
	return harness


func _cash(loaded: SaveGame.Loaded, player_id: StringName) -> int:
	return loaded.state.player_by_id(player_id).cash


# ------------------------------------------------------------------ the host

func test_a_loaded_host_keeps_its_own_seat_and_holds_the_others() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var library: ContentLibrary = FixedContent.for_mode(loaded.state.settings.mode)
	var result: Dictionary = HostSession.from_save(StubTransport.new(), loaded, library, HOST_STEAM)
	assert_eq(String(result["error"]), "")
	var host: HostSession = result["session"]
	if host == null:
		return
	autofree(host)
	assert_true(host.is_resumed())
	assert_true(host.lobby_is_open(), "it opens in a lobby")
	assert_eq(host.state().year, 2, "at the saved year")
	assert_false(host.state().player_by_id(&"p0").is_away, "the host is here")
	assert_true(host.is_seat_held(&"p1"))
	assert_true(host.is_seat_held(&"p2"))
	assert_eq(host.rng_state(), loaded.rng_state, "the random stream carries on")
	assert_false(host.waiting_on().has("Guest"), "nobody away is waited on")
	assert_false(host.waiting_on().has("Cy"))


func test_a_host_saves_an_online_game_once_it_has_started() -> void:
	var harness: NetHarness = NetHarness.new()
	add_child_autofree(harness)
	assert_eq(harness.start(StalksFixture.make_settings(), FixedContent.base()), "")
	assert_true(await harness.await_join(self))
	assert_false(harness.host.can_save(), "not from the lobby")
	assert_eq(harness.host.save_record("x"), {})
	assert_false(harness.client.can_save(), "never on a client yet")

	await harness.begin_match(self)

	assert_true(harness.host.can_save())
	var data: Dictionary = harness.host.save_record("Hosted")
	assert_eq(String(data.get("kind", "")), SaveGame.KIND_ONLINE)
	assert_eq(SaveGame.write(data), "")
	var entries: Array[SaveGame.Entry] = SaveGame.entries(SaveGame.KIND_ONLINE)
	assert_eq(entries.size(), 1)
	if not entries.is_empty():
		assert_eq(entries[0].players, 2)
	assert_eq(SaveGame.entries(SaveGame.KIND_SINGLE).size(), 0, "not a solo save")


# ------------------------------------------------------------------- seats

func test_a_player_who_was_in_the_game_gets_their_own_seat_back() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var guest_cash: int = _cash(loaded, &"p1")
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM, "Somebody")
	assert_true(await harness.await_join(self), "seated")
	assert_eq(harness.client.local_player_id(), &"p1", "their own seat")
	var seat: PlayerState = harness.host.state().player_by_id(&"p1")
	assert_false(seat.is_away)
	assert_eq(seat.cash, guest_cash, "with its money")
	assert_eq(seat.display_name, "Guest", "and its name, not the one they typed")
	assert_true(harness.host.is_seat_held(&"p2"), "the other seat still held")
	assert_true(harness.host.lobby_is_open(), "still in the lobby")
	assert_eq(harness.client.state().year, 2, "they see the saved year")


func test_a_stranger_is_turned_away_while_every_seat_is_held() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var harness: NetHarness = _lobby(loaded, STRANGER_STEAM)
	watch_signals(harness.client)
	await wait_for_signal(harness.client.connection_lost, NetHarness.JOIN_TIMEOUT_SECONDS)
	var refusal: String = harness.host.why_not_rejoin(STRANGER_STEAM)
	assert_ne(refusal, "", "the host has a reason")
	assert_signal_emitted_with_parameters(harness.client, "connection_lost", [refusal])
	assert_false(harness.client.has_joined(), "not seated")
	assert_true(harness.host.is_seat_held(&"p1"))
	assert_true(harness.host.is_seat_held(&"p2"))
	assert_eq(harness.host.state().players.size(), 3, "no seat was made for them")


func test_a_freed_seat_goes_to_a_stranger_with_its_money_under_their_name() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var cy_cash: int = _cash(loaded, &"p2")
	var library: ContentLibrary = FixedContent.for_mode(loaded.state.settings.mode)
	var harness: NetHarness = NetHarness.new()
	add_child_autofree(harness)
	var vouching: Callable = func(for_port: int) -> Transport:
		var transport: VouchingTransport = VouchingTransport.new(for_port)
		transport.accounts = [STRANGER_STEAM]
		return transport
	harness.host_transport_for = vouching
	# Cy's seat freed before anybody arrives. `start_from_save` connects at
	# once, so it is freed in the saved state, as FREE SEAT leaves it.
	loaded.state.player_by_id(&"p2").steam_id = 0
	assert_eq(harness.start_from_save(loaded, library, "Dee", STRANGER_STEAM, HOST_STEAM), "")
	assert_true(await harness.await_join(self), "seated")
	assert_eq(harness.client.local_player_id(), &"p2", "in the freed seat")
	var seat: PlayerState = harness.host.state().player_by_id(&"p2")
	assert_eq(seat.cash, cy_cash, "with its money")
	assert_eq(seat.display_name, "Dee", "under their own name")
	assert_eq(seat.steam_id, STRANGER_STEAM, "and now theirs to come back to")
	assert_true(harness.host.is_seat_held(&"p1"), "the held seat was not given away")


func test_free_seat_clears_whose_seat_it_was() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM)
	assert_true(await harness.await_join(self))
	var host: HostSession = harness.host

	assert_ne(host.free_seat(&"p0"), "", "not the host's own seat")
	assert_eq(host.state().player_by_id(&"p0").steam_id, HOST_STEAM, "still theirs")
	assert_ne(host.free_seat(&"p1"), "", "not the seat of somebody here")
	assert_eq(host.state().player_by_id(&"p1").steam_id, GUEST_STEAM, "still theirs")
	assert_eq(host.free_seat(&"p2"), "")
	assert_false(host.is_seat_held(&"p2"))
	assert_eq(host.state().player_by_id(&"p2").steam_id, 0)
	await harness.settle(self)
	assert_eq(harness.client.state().player_by_id(&"p2").steam_id, 0, "the guests see it freed")


func test_seats_are_freed_only_before_the_start() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM)
	assert_true(await harness.await_join(self))
	await harness.begin_match(self)
	assert_ne(harness.host.free_seat(&"p2"), "", "refused")
	assert_true(harness.host.is_seat_held(&"p2"))
	assert_eq(harness.host.state().player_by_id(&"p2").steam_id, CY_STEAM, "still Cy's")


func test_leaving_a_loaded_lobby_keeps_the_seat() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM)
	assert_true(await harness.await_join(self))
	assert_true(await harness.drop_client(self), "the host noticed")
	assert_not_null(harness.host.state().player_by_id(&"p1"), "not forgotten")
	assert_true(harness.host.is_seat_held(&"p1"), "held for them again")


func test_the_host_starts_with_a_seat_held_and_its_player_comes_back_later() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM)
	assert_true(await harness.await_join(self))
	await harness.begin_match(self)
	assert_false(harness.host.lobby_is_open(), "started")
	assert_true(harness.host.state().player_by_id(&"p2").is_away, "Cy plays away")

	# Cy arrives after the start, as somebody returning to a running match.
	var cy_result: Dictionary = ClientSession.join(
		EnetTransport.new(harness.port()), FixedContent.base(), "Cy", CY_STEAM
	)
	var cy: ClientSession = cy_result["session"]
	# The host's transport answers accounts in arrival order; the guest's has
	# been used, so give it Cy's.
	(harness.host._transport as VouchingTransport).accounts = [CY_STEAM]
	harness.attach_extra_client(cy, cy_result["peer"])
	await wait_until(cy.has_joined, NetHarness.JOIN_TIMEOUT_SECONDS)
	assert_true(cy.has_joined(), "seated after the start")
	assert_eq(cy.local_player_id(), &"p2", "in their own seat")
	assert_false(harness.host.state().player_by_id(&"p2").is_away)


func test_a_finished_loaded_game_waits_on_nobody() -> void:
	var loaded: SaveGame.Loaded = _saved(11)
	assert_true(loaded.state.is_over, "the saved game had ended")
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM)
	assert_true(await harness.await_join(self))
	assert_eq(harness.host.waiting_on().size(), 0)
	assert_eq(harness.host.why_not_start(), "", "nothing to be ready for")


# ------------------------------------------------------------------- lobby

func _lobby_screen(session: GameSession) -> LobbyScreen:
	var screen: LobbyScreen = LobbyScene.instantiate()
	add_child_autofree(screen)
	screen.setup(session)
	return screen


func _row_for(screen: LobbyScreen, player_id: StringName) -> LobbyRow:
	for node: Node in screen.player_rows():
		var row: LobbyRow = node as LobbyRow
		if row != null and row.player_id() == player_id:
			return row
	return null


func test_held_seats_show_as_held_and_away_with_free_seat_for_the_host() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM)
	assert_true(await harness.await_join(self))
	harness.client.set_ready(&"p1", true)
	await harness.settle(self)
	var screen: LobbyScreen = _lobby_screen(harness.host)
	assert_eq(harness.host.why_not_start(), "", "START with a seat still held")
	var cy: LobbyRow = _row_for(screen, &"p2")
	assert_not_null(cy)
	if cy == null:
		return
	assert_string_contains((cy.get_node("%Tag") as Label).text, "SEAT HELD")
	assert_eq((cy.get_node("%Ready") as Label).text, "AWAY")
	assert_true((cy.get_node("%FreeSeat") as Control).visible, "the host may free it")
	assert_false((cy.get_node("%Kick") as Control).visible, "nobody to remove")
	var guest: LobbyRow = _row_for(screen, &"p1")
	assert_false((guest.get_node("%FreeSeat") as Control).visible, "a player who is here")
	assert_string_contains(screen.get_node("%Status").text, "Cy")

	(cy.get_node("%FreeSeat") as Button).pressed.emit()

	cy = _row_for(screen, &"p2")
	assert_string_contains((cy.get_node("%Tag") as Label).text, "SEAT FREE")
	assert_false((cy.get_node("%FreeSeat") as Control).visible)


func test_a_guest_sees_held_seats_without_free_seat() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM)
	assert_true(await harness.await_join(self))
	var screen: LobbyScreen = _lobby_screen(harness.client)
	var cy: LobbyRow = _row_for(screen, &"p2")
	assert_not_null(cy)
	if cy == null:
		return
	assert_string_contains((cy.get_node("%Tag") as Label).text, "SEAT HELD")
	assert_false((cy.get_node("%FreeSeat") as Control).visible)


func test_make_public_is_offered_once() -> void:
	var loaded: SaveGame.Loaded = _saved()
	var harness: NetHarness = _lobby(loaded, GUEST_STEAM)
	assert_true(await harness.await_join(self))
	var screen: LobbyScreen = _lobby_screen(harness.host)
	assert_false(screen.make_public_is_offered(), "not unless the screen host says so")
	screen.offer_make_public()
	assert_true(screen.make_public_is_offered())
	watch_signals(screen)
	(screen.get_node("%MakePublicButton") as Button).pressed.emit()
	assert_signal_emitted(screen, "make_public_requested")
	assert_false(screen.make_public_is_offered(), "gone once pressed")


# -------------------------------------------------------------------- Main

func _main_with_steam() -> Array:
	var main: Main = MainScene.instantiate()
	add_child_autofree(main)
	var steam: StubSteamService = StubSteamService.new()
	steam.name = "StubSteam"
	steam.me = HOST_STEAM
	steam.lobby = 4242
	main.add_child(steam)
	main._steam = steam
	main._steam_transports = StubTransportSource.new()
	return [main, steam]


func test_loading_an_online_save_opens_an_invite_only_lobby() -> void:
	_saved()
	var made: Array = _main_with_steam()
	var main: Main = made[0]
	var steam: StubSteamService = made[1]
	main.show_menu()

	main.load_saved_game(SaveGame.path_for("Friday"))

	assert_true(steam.calls.has(&"create"), "a lobby was asked for")
	assert_true(steam.created_invite_only, "invite-only")
	assert_eq(steam.created_seats, 3, "a place for every saved seat")
	steam.lobby_created.emit(4242)

	assert_true(main.current_screen() is LobbyScreen, "the loaded lobby")
	var host: HostSession = main.session() as HostSession
	assert_not_null(host)
	if host == null:
		return
	assert_true(host.is_resumed())
	assert_eq(host.state().player_by_id(&"p0").steam_id, HOST_STEAM)
	var lobby: LobbyScreen = main.current_screen()
	assert_true(lobby.make_public_is_offered())
	(lobby.get_node("%MakePublicButton") as Button).pressed.emit()
	assert_true(steam.calls.has(&"make_public"), "MAKE PUBLIC asks Steam")
	main._discard_session(true)


func test_load_game_on_host_online_lists_only_hosted_games() -> void:
	_saved()
	var made: Array = _main_with_steam()
	var main: Main = made[0]
	main.show_menu()
	var menu: MainMenu = main.current_screen()
	menu.show_mode(MainMenu.Mode.SINGLE)
	menu.show_saves()
	assert_eq(menu.save_list().rows().size(), 0, "not on SINGLE PLAYER")
	menu.show_mode(MainMenu.Mode.HOST)
	assert_true((menu.get_node("%LoadButton") as Control).is_visible_in_tree(), "LOAD GAME on HOST ONLINE")
	menu.show_saves()
	assert_eq(menu.save_list().rows().size(), 1, "the hosted game")


func test_a_started_finished_game_opens_on_its_result_screen() -> void:
	_saved(11)
	var made: Array = _main_with_steam()
	var main: Main = made[0]
	var steam: StubSteamService = made[1]
	main.show_menu()
	main.load_saved_game(SaveGame.path_for("Friday"))
	steam.lobby_created.emit(4242)
	var host: HostSession = main.session() as HostSession
	if host == null:
		assert_true(false, "no lobby")
		return
	host.start_match()
	assert_true(main.current_screen() is GameOverScreen)
	main._discard_session(true)


# ---------------------------------------------------- a client's save (D454)

## A hosted match over the wire, `years` years in, the client buying each year.
func _played_over_the_wire(mode: GameMode.Value, years: int) -> NetHarness:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.rng_seed = 4242
	settings.max_years = 10
	settings.loans_enabled = true
	var harness: NetHarness = NetHarness.new()
	add_child_autofree(harness)
	assert_eq(harness.start(settings, FixedContent.for_mode(mode)), "")
	assert_true(await harness.await_join(self), "joined")
	assert_false(harness.client.can_save(), "not from the lobby")
	await harness.begin_match(self)
	for year: int in years:
		var row: StalkState = harness.host.state().stalks[(year * 2) % harness.host.state().stalks.size()]
		harness.client.request_buy(&"p1", row.id, 3 + year)
		await harness.settle(self)
		harness.client.set_ready(&"p1", true)
		await harness.settle(self)
		harness.host.set_ready(&"p0", true)
		await harness.settle(self)
	return harness


## Restores a record as LOAD GAME does, and resumes it.
func _resumed(data: Dictionary) -> MatchAuthority:
	var library: ContentLibrary = FixedContent.for_mode(SaveGame.mode_of(data))
	var loaded: SaveGame.Loaded = SaveGame.restore(data, library)
	assert_eq(loaded.problem, "", "it loads")
	if loaded.state == null:
		return null
	return LocalSession.resume_authority(loaded.state, library, loaded.rng_state, loaded.draw_record)


func _assert_same_lines(expected: PackedStringArray, actual: PackedStringArray, what: String) -> void:
	assert_eq(WireMatch.first_difference(expected, actual), "", what)


## Both copies play `years` more years with the same trades, then every
## field and every year is compared.
func _assert_same_future(a: MatchAuthority, b: MatchAuthority, years: int) -> void:
	for _year: int in years:
		for on: MatchAuthority in [a, b]:
			WireMatch.trade(on)
			for player: PlayerState in on.state.players:
				on.set_ready(player.id, true)
			on.advance_year()
			for player: PlayerState in on.state.players:
				on.set_ready(player.id, false)
	_assert_same_lines(WireMatch.state_lines(a.state), WireMatch.state_lines(b.state), "state")
	assert_eq(b.state.history.size(), a.state.history.size(), "as many years")
	for index: int in mini(a.state.history.size(), b.state.history.size()):
		_assert_same_lines(
			WireMatch.result_lines(a.state.history[index]),
			WireMatch.result_lines(b.state.history[index]),
			"year %d" % (index + 1),
		)


func test_the_host_sends_the_event_bags_with_the_match() -> void:
	var harness: NetHarness = await _played_over_the_wire(GameMode.Value.BASE, 3)
	var expected: Dictionary = harness.host._authority.draw_record()
	assert_false(expected.is_empty(), "the base game has bags to send")
	assert_eq(harness.client.draw_record(), expected, "the client holds the host's bags")


func test_a_client_can_save_once_the_match_is_under_way() -> void:
	var harness: NetHarness = await _played_over_the_wire(GameMode.Value.BASE, 1)
	assert_true(harness.client.can_save())
	var data: Dictionary = harness.client.save_record("Mine")
	assert_eq(String(data.get("kind", "")), SaveGame.KIND_ONLINE, "an online save")
	assert_eq(String(data.get("local_player", "")), "p1", "from the client's own seat")


## The heart of phase 3: what a client saves is the match the host would have
## saved, so loading either plays on identically. Without the bags in the
## snapshot the base game's case fails (checked by hand: D454).
func _assert_client_save_matches_host(mode: GameMode.Value) -> void:
	var harness: NetHarness = await _played_over_the_wire(mode, 3)
	var from_host: MatchAuthority = _resumed(harness.host.save_record("Host's"))
	var from_client: MatchAuthority = _resumed(harness.client.save_record("Client's"))
	if from_host == null or from_client == null:
		return
	_assert_same_future(from_host, from_client, 4)


func test_a_clients_base_game_save_is_the_hosts_match() -> void:
	await _assert_client_save_matches_host(GameMode.Value.BASE)


func test_a_clients_stalkleheads_save_is_the_hosts_match() -> void:
	await _assert_client_save_matches_host(GameMode.Value.STALKLEHEADS)


func test_a_new_host_keeps_the_event_bags() -> void:
	var harness: NetHarness = await _played_over_the_wire(GameMode.Value.BASE, 3)
	var client: ClientSession = harness.client
	var opened: Dictionary = HostSession.take_over(
		StubTransport.new(), client.state(), FixedContent.base(),
		client.local_player_id(), client.rng_state(), client.draw_record(),
	)
	var new_host: HostSession = opened["session"]
	assert_not_null(new_host)
	if new_host == null:
		return
	autofree(new_host)
	assert_eq(new_host._authority.draw_record(), harness.host._authority.draw_record(), "the same bags")
