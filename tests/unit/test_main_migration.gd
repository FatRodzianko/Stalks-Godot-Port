extends GutTest
## What `Main` does when it is told the host has gone.
##
## **This is the file that should have existed first.** `test_lobby_migration`
## covers the decision - who takes over - and `test_host_migration` covers
## continuing a match from a client's copy. Both passed throughout three
## successive faults reported from play, because every one of them was in the
## orchestration between those two pieces: noticing, waiting, tearing down,
## retrying, and the order of it. That code never calls the Steam API. It only
## acts on answers that come from it, and those are faked here
## (`StubSteamService`).
##
## What is still out of reach is the transport: there is no Steam plugin in a
## test run, so a session that would really be built cannot be. Most tests below
## therefore stop at the decision they are about. The last section swaps the
## transport for ENet on loopback and goes the whole way: reconnecting to a new
## host, and a new host keeping the music and messages. See decisions.md D108
## and docs/testing.md.


const ME: int = 9001
const DEPARTED: int = 9002
const SOMEBODY: int = 9003
const LOBBY: int = 4242

const MainScene: PackedScene = preload("res://src/ui/screens/main/main.tscn")


## Counts the subtrees given a multiplayer API of their own, so no two tests
## in a run share a path: a registration cannot be removed (see
## `NetHarness._exit_tree`).
static var _worlds: int = 0

var _main: Main
var _steam: StubSteamService
var _transports: StubTransportSource

## Only the tests that run over a real network set these.
var _pump: ApiPump
var _new_host_peer: MultiplayerPeer
var _stale_session_id: int = 0


func before_each() -> void:
	_main = MainScene.instantiate()
	add_child_autofree(_main)

	_steam = StubSteamService.new()
	_steam.name = "StubSteam"
	_steam.me = ME
	_steam.lobby = LOBBY
	_main.add_child(_steam)
	_main._steam = _steam

	# Never the real one: an uninitialised Steam API takes the process down
	# rather than returning an error. See `SteamTransportSource`.
	_transports = StubTransportSource.new()
	_main._steam_transports = _transports

	# A client in a lobby hosted by the player who is about to leave.
	_main._session = _joined_client()
	_main.add_child(_main._session)
	_main._online_host_steam_id = DEPARTED


func after_each() -> void:
	# A session built during a test sets a peer on the tree's own
	# MultiplayerAPI. Left there it would reach the next test.
	if _main != null and _main._session != null:
		_main._discard_session(true)
	# The new host a network test stood up in a world of its own.
	if _new_host_peer != null:
		_new_host_peer.close()
	_new_host_peer = null
	_pump = null
	_stale_session_id = 0
	# Taking over a match remembers it for REJOIN GAME. Forgotten here so the
	# next test does not start with a record this one wrote (docs/test-audit.md
	# FM2). The file is the test run's own (D316), never the player's.
	LastMatch.forget()


## A client session that believes it is connected, because it is: it joined the
## host that is about to walk out.
func _joined_client() -> ClientSession:
	var session: ClientSession = ClientSession.new()
	session.name = NetworkedSession.NODE_NAME
	session._state = StalksFixture.make_state(10, 2)
	session._state.settings.game_name = "Friday night"
	session._local_player_id = &"p1"
	session._has_joined = true
	return session


## One turn of the migration clock, long enough to reach a poll.
func _tick() -> void:
	_main._process(Main.MIGRATION_POLL_SECONDS + 0.01)


func _host_leaves() -> void:
	_main._on_steam_lobby_member_left(DEPARTED)


# ----------------------------------------------------------------- noticing it

func test_the_host_leaving_starts_a_migration() -> void:
	_host_leaves()

	assert_not_null(_main._migration, "a migration should be under way")


func test_somebody_else_leaving_is_not_a_migration() -> void:
	_main._on_steam_lobby_member_left(SOMEBODY)

	assert_null(_main._migration, "only the host leaving matters")


## Without a Steam lobby there is nothing to hand on, so it ends as it always
## did rather than waiting twenty seconds for an answer that cannot come.
func test_a_game_with_no_steam_lobby_does_not_try_to_migrate() -> void:
	_steam.lobby = 0

	_host_leaves()

	assert_null(_main._migration)


# -------------------------------------------------------------- D108, the fault

## **The bug that shipped: a migration that ended before it began.**
##
## The session still mounted when the host leaves is a client that has joined -
## it joined the host who just left. The reconnect check asked "is the client
## connected?" and got yes on the very first poll, so the migration declared
## success and stopped. In play that looked like no migration at all: the lobby
## kept showing the departed player as host until the dead connection timed
## out, and anybody trying to rejoin sat on "connecting" because nobody had
## taken over.
func test_the_session_the_departed_host_left_is_not_mistaken_for_success() -> void:
	_host_leaves()
	assert_true(
		(_main._session as ClientSession).has_joined(),
		"the test means nothing unless the stale session claims to be connected",
	)

	_tick()

	assert_not_null(_main._migration, "the migration must still be looking for a host")


## Steam has not named an owner yet, which it does not for a moment or two.
func test_it_keeps_waiting_while_steam_has_not_decided() -> void:
	_steam.owner_steam_id = 0
	_host_leaves()

	_tick()
	_tick()

	assert_not_null(_main._migration)
	assert_lt(_main._hosting_in, 0.0, "and it is not hosting yet")


## Steam naming the departed player is Steam not having noticed yet.
func test_steam_still_naming_the_departed_host_is_not_an_answer() -> void:
	_steam.owner_steam_id = DEPARTED
	_host_leaves()

	_tick()

	assert_not_null(_main._migration)
	assert_lt(_main._hosting_in, 0.0)


# ------------------------------------------------------------ being made the host

## The old connection goes first and the listen socket follows a moment later,
## never in the same frame - see D107, and `NEW_HOST_START_SECONDS`.
func test_being_made_the_owner_tears_the_old_session_down_and_waits() -> void:
	_steam.owner_steam_id = ME
	_host_leaves()

	_tick()

	assert_null(_main._session, "the old connection should be gone")
	assert_gt(_main._hosting_in, 0.0, "and hosting should be a moment away")


## It is the lobby being taken over, so this process stays in it. Leaving would
## be leaving the game it is trying to rescue.
func test_standing_down_to_host_stays_in_the_steam_lobby() -> void:
	_steam.owner_steam_id = ME
	_host_leaves()

	_tick()

	assert_false(_steam.calls.has(&"leave"), "it must not leave the lobby")
	assert_false(_steam.calls.has(&"leave_as_host"))


# --------------------------------------------------------- following somebody else

## One attempt is not enough (D107): every poll makes another until one lands.
func test_being_told_somebody_else_hosts_makes_an_attempt() -> void:
	_steam.owner_steam_id = SOMEBODY
	_host_leaves()

	_tick()

	assert_true(_transports.built.has(&"client"), "it should have tried to reconnect")
	assert_not_null(_main._migration, "and be ready to try again")


## An attempt that fails is not the end of it: the next poll makes another.
func test_a_failed_attempt_does_not_end_the_migration() -> void:
	_transports.failure = "no socket"
	_steam.owner_steam_id = SOMEBODY
	_host_leaves()

	_tick()
	_tick()
	_tick()

	assert_not_null(_main._migration, "still trying")
	assert_gt(_transports.built.size(), 1, "and it tried more than once")


func test_an_attempt_keeps_this_process_in_the_steam_lobby() -> void:
	_steam.owner_steam_id = SOMEBODY
	_host_leaves()

	_tick()

	assert_false(
		_steam.calls.has(&"leave"),
		"the lobby is where the new host is, not something to leave",
	)


# -------------------------------------------------------------------- giving up

## The lobby may simply be gone. Twenty seconds, then the player is told,
## rather than waiting for ever (D68, D104).
func test_it_gives_up_after_the_deadline() -> void:
	_steam.owner_steam_id = 0
	_host_leaves()

	_main._process(LobbyMigration.GIVE_UP_SECONDS + 1.0)

	assert_null(_main._migration, "the migration should be over")


## While a migration is running the session's own notice that the connection
## died must not reach the player: it is the same departure, arriving twice,
## and acting on the second drops them onto the title screen mid-rescue.
func test_the_dying_connection_does_not_cancel_the_migration() -> void:
	_host_leaves()

	_main._on_connection_ended("The host closed the game.")

	assert_not_null(_main._migration, "the migration should survive it")


# ------------------------------------- the closed connection arriving first
#
# **The fault found in play on 2026-12-20** (D449). The departing host closes
# its connections and then leaves the Steam lobby, and over Steam's relay
# (D448) the closed connection reached the client first. The client took it as
# the game ending and went to the title screen, so Steam's report that followed
# had nothing left to migrate. Either message now starts the same migration.

## What the session reports when the host closed the connection on it after a
## welcome: `ClientSession._on_server_disconnected` with no refusal.
func _host_connection_closes() -> void:
	(_main._session as ClientSession)._host_went_away = true
	_main._on_connection_ended("The host closed the game.")


func _menu_problem() -> String:
	var menu: MainMenu = _main._screen as MainMenu
	if menu == null:
		return ""
	return menu._message.text


func test_the_host_connection_closing_first_starts_a_migration() -> void:
	_host_connection_closes()

	assert_not_null(_main._migration, "a migration should be under way")
	assert_eq(_menu_problem(), "", "nobody was told the game ended")


func test_steams_report_after_the_closed_connection_changes_nothing() -> void:
	_host_connection_closes()
	var migration: LobbyMigration = _main._migration

	_host_leaves()

	assert_same(_main._migration, migration, "the same migration carries on")


func test_steams_report_first_then_the_closed_connection_still_works() -> void:
	_host_leaves()
	var migration: LobbyMigration = _main._migration

	_host_connection_closes()

	assert_same(_main._migration, migration, "the same migration carries on")


## The order does not change the outcome: Steam named this player, so it hosts.
func test_a_closed_connection_first_still_ends_with_this_process_hosting() -> void:
	_steam.owner_steam_id = ME
	_host_connection_closes()
	_tick()
	_tick()

	assert_true(_main._session is HostSession, "this process should be hosting")


## With three or more players every client gets its own closed connection and
## asks Steam the same question. One that is not named follows whoever is.
func test_a_closed_connection_first_still_follows_somebody_else() -> void:
	_steam.owner_steam_id = SOMEBODY
	_host_connection_closes()

	_tick()

	assert_true(_transports.built.has(&"client"), "it should have tried the new host")


func _client_that(joined: bool, refused_with: String) -> ClientSession:
	var client: ClientSession = autofree(ClientSession.new())
	client._has_joined = joined
	client._refusal = refused_with
	client._on_server_disconnected()
	return client


func test_the_session_says_the_host_went_away_after_a_welcome() -> void:
	assert_true(_client_that(true, "").host_went_away())


func test_a_refusal_or_kick_is_not_the_host_going_away() -> void:
	assert_false(_client_that(true, "Removed.").host_went_away())


func test_a_join_that_never_landed_is_not_the_host_going_away() -> void:
	assert_false(_client_that(false, "").host_went_away())


## A kick or a refusal sets a reason, and is not the host leaving.
func test_a_kick_does_not_start_a_migration() -> void:
	_main._on_connection_ended("You were removed from the game.")

	assert_null(_main._migration)
	assert_string_contains(_menu_problem(), "You were removed from the game.")


## A direct game has no Steam host to hand on from, so it ends as before.
func test_a_direct_game_closing_does_not_start_a_migration() -> void:
	_main._online_host_steam_id = 0

	_host_connection_closes()

	assert_null(_main._migration)
	assert_string_contains(_menu_problem(), "The host closed the game.")


## **This player's own connection dropped**: the host never left, so Steam
## still lists them, and the owner is not going to change. Given up on sooner
## than the full twenty seconds, with the session's own reason.
func test_a_host_still_in_the_lobby_is_given_up_on_sooner() -> void:
	_steam.owner_steam_id = DEPARTED
	_steam.members = [ME, DEPARTED]
	_host_connection_closes()

	_main._process(LobbyMigration.STILL_LISTED_SECONDS + 0.5)

	assert_null(_main._migration, "it should have given up")
	assert_string_contains(_menu_problem(), "The host closed the game.")


func test_a_host_still_listed_is_waited_for_a_while_first() -> void:
	_steam.owner_steam_id = DEPARTED
	_steam.members = [ME, DEPARTED]
	_host_connection_closes()

	_main._process(LobbyMigration.STILL_LISTED_SECONDS - 2.0)

	assert_not_null(_main._migration, "Steam's report may still be coming")


## A host who has left the lobby is waited for the full time, as before.
func test_a_host_no_longer_listed_is_waited_for_the_full_time() -> void:
	_steam.owner_steam_id = 0
	_steam.members = [ME]
	_host_connection_closes()

	_main._process(LobbyMigration.STILL_LISTED_SECONDS + 0.5)

	assert_not_null(_main._migration, "still waiting for Steam to name somebody")


# ------------------------------------------------ taking a lobby over, in full
#
# These run the whole sequence: noticing, standing down, the pause, and
# hosting. They are reachable only because the transport is a seam
# (`SteamTransportSource`) - the real one crashes a test run.

## Stands down and then hosts, which takes two turns of the clock by design.
func _take_the_lobby_over() -> void:
	_steam.owner_steam_id = ME
	_host_leaves()
	_tick()
	_tick()


func test_taking_over_a_lobby_ends_with_this_process_hosting() -> void:
	_take_the_lobby_over()

	assert_true(_main._session is HostSession, "it should be the host now")
	assert_null(_main._migration, "and the migration should be over")


## **The fault reported from play as "the lobby isn't in the list".** The
## player who left shut the lobby down on their way out, so whoever takes it
## over has to advertise it again. See decisions.md D106.
func test_taking_over_a_lobby_puts_it_back_in_the_browser() -> void:
	_take_the_lobby_over()

	assert_true(_steam.calls.has(&"reopen"), "the lobby should be advertised again")
	assert_false(_steam.calls.has(&"hide"), "a lobby that has not started is not hidden")


## The people rejoin by themselves; nobody else would bring the bots (D464).
func test_a_lobbys_bots_survive_the_handover() -> void:
	_main._session.state().settings.player_count = 4
	LocalSession.add_bots(_main._session.state(), 2)
	_take_the_lobby_over()

	var state: GameState = _main._session.state()
	assert_eq(state.players.size() - state.people().size(), 2)


## **The fault reported from play as "the lobby is just called LOBBY".** The
## settings come from the copy of the match this client was already holding,
## so the game keeps the name the player who left gave it.
func test_the_lobbys_name_survives_the_handover() -> void:
	_take_the_lobby_over()

	assert_eq(_main._session.state().settings.game_name, "Friday night")


## A match under way goes the other way: unlisted, because it cannot be
## joined fresh, but still reachable by somebody coming back for their seat.
func test_taking_over_a_match_hides_it_from_the_browser_instead() -> void:
	_main._show_the_screen_for(_main._session.state(), true)

	_take_the_lobby_over()

	assert_true(_steam.calls.has(&"hide"), "a match under way is not advertised")
	assert_false(_steam.calls.has(&"reopen"))


## The transport failing is a normal outcome, not a crash: the player is told
## and put back on the menu.
func test_a_transport_that_will_not_open_gives_up_cleanly() -> void:
	_transports.failure = "no socket"

	_take_the_lobby_over()

	assert_null(_main._migration, "the migration should be over")
	assert_false(_main._session is HostSession, "and nothing should be hosting")


## A lobby that somehow arrived unnamed gets a name rather than the lobby
## screen's last resort, which is the bare word "LOBBY".
##
## This is a guard, not a reproduction: the name reported as lost in play came
## back as "LOBBY" because nothing had migrated at all (D108), and a handover
## carries the name across (the test above). This stops the *other* way of
## getting there.
func test_an_unnamed_lobby_is_given_a_name_rather_than_headed_LOBBY() -> void:
	_main._session.state().settings.game_name = ""

	_take_the_lobby_over()

	assert_ne(
		_main._session.state().settings.game_name.strip_edges(),
		"",
		"the new host should name the match",
	)


# --------------------------------------------- a handover during the results
#
# The fault reported from play: a match ended, everybody was reading the final
# standings, the host left - and the remaining player was put into a *lobby*
# for the game they had just finished, named after it, with a Play button that
# would start it over. A finished match is still a match to be carried over;
# only the screen it is shown on differs. See docs/decisions.md D122.

## Puts the results page up over a finished match, which is where these players
## are when the host walks out.
func _the_match_has_finished() -> void:
	_main._session.state().is_over = true
	_main.show_results()


func test_the_results_page_is_up_before_the_host_leaves() -> void:
	_the_match_has_finished()

	assert_true(_main.current_screen() is GameOverScreen, "the test needs the results up")


## **The fault itself.** `_migrating_in_match` was `_screen is GameplayScreen`,
## which is false on the results page, and that one answer sent the whole
## handover down the re-host-a-lobby branch.
func test_a_finished_match_is_still_a_match_to_carry_over() -> void:
	_the_match_has_finished()

	_host_leaves()

	assert_true(
		_main._migrating_in_match,
		"a player reading the results is in a match, not in a lobby",
	)


func test_taking_over_during_the_results_stays_on_the_results() -> void:
	_the_match_has_finished()

	_take_the_lobby_over()

	assert_true(_main._session is HostSession, "it should be hosting the finished match")
	assert_true(
		_main.current_screen() is GameOverScreen,
		"the new host should still be reading the standings, not sitting in a lobby",
	)


## A finished match is not a lobby to advertise, and not merely one to unlist
## either: it is over, and a player who was away when it ended must not be
## offered a game to go back into (D115).
func test_taking_over_during_the_results_marks_the_lobby_finished() -> void:
	_the_match_has_finished()

	_take_the_lobby_over()

	assert_true(_steam.calls.has(&"mark_finished"), "the lobby should be marked over")
	assert_false(_steam.calls.has(&"reopen"), "and never put back in the browser")


# ------------------------------------------------- which screen, in the abstract
#
# `_show_the_screen_for` is the whole rule in one place. Driven directly here
# because one of its three answers cannot yet be reached by playing: it needs a
# client holding a lobby it joined *after* a match ended, which nothing
# produces until there is a rematch. Written as a three-way all the same, so
# that whatever reaches it finds the rule already correct. See decisions.md D122.

func test_a_match_under_way_shows_the_board() -> void:
	_main._show_the_screen_for(_main._session.state(), true)

	assert_true(_main.current_screen() is GameplayScreen)


func test_a_finished_match_shows_the_results_whatever_else_is_true() -> void:
	_main._session.state().is_over = true

	# `true` is what a reconnecting seat-holder is told (D116), and it must not
	# win over the match being over.
	_main._show_the_screen_for(_main._session.state(), true)

	assert_true(_main.current_screen() is GameOverScreen)


func test_a_match_that_has_not_started_shows_the_lobby() -> void:
	_main._show_the_screen_for(_main._session.state(), false)

	assert_true(_main.current_screen() is LobbyScreen)


# ------------------------------------------------------------ the result screen
#
# Play again starts a *single-player* match from the finished settings. In a
# networked game that walked out on everybody still reading the result, and on
# the host it tore the session down around them. The original has no rematch at
# all (audit 12). See decisions.md D122.

func test_a_networked_result_screen_does_not_offer_play_again() -> void:
	_the_match_has_finished()
	var over: GameOverScreen = _main.current_screen() as GameOverScreen

	assert_false(
		(over.get_node("%PlayAgainButton") as Button).visible,
		"Play again would drop a networked player into a solo game",
	)


# ------------------------------------------------------- questions left hanging
#
# Both confirmation prompts are children of `Main` rather than of the screen
# that asked, so one left open across a swap sat over the next screen with its
# yes still wired to the old one. Nothing could reach it before - a screen
# changed only when the player pressed something, and these take the keyboard
# while they are up - but a host walking out while somebody is deciding whether
# to leave can. Found and left by the session that built REJOIN GAME; reachable
# because of the swap added above.

func test_a_screen_swap_takes_an_open_question_with_it() -> void:
	_main._ask_about_leaving()
	assert_true(_main._leave_prompt.is_open(), "the test needs the question up")

	_main.show_results()

	assert_false(
		_main._leave_prompt.is_open(),
		"a question about the old screen must not sit over the new one",
	)


# ------------------------------------------------------- a rematch without you
#
# `start_match` broadcasts to every peer, not only the seated ones, so a player
# who declined the rematch is told it went ahead. That is wanted - their way in
# has to stop looking open, or it fails when pressed - but it must never move
# them. See docs/decisions.md D124.

func test_a_rematch_that_starts_without_you_leaves_you_on_the_results() -> void:
	_the_match_has_finished()
	var client: ClientSession = _main._session as ClientSession
	client._rematch_is_offered = true

	client._on_match_start_pushed()

	assert_true(
		_main.current_screen() is GameOverScreen,
		"a player who declined must not be dragged into the match anyway",
	)
	assert_false(
		client.rematch_is_offered(),
		"and the way in must stop looking open",
	)


# ------------------------------------------- the words over the frozen screen
#
# The owner's wording, shown while the match moves (D337). The first sentence
# until Steam names somebody, the second with their name once it has, and
# nothing once the match resumes or is given up on.

## The names come from the copy of the match this client holds, so each seat
## needs a Steam id to be found by.
func _name_the_seats() -> void:
	var state: GameState = _main._session.state()
	state.players[0].display_name = "Ada"
	state.players[0].steam_id = ME
	state.players[1].display_name = "Bert"
	state.players[1].steam_id = SOMEBODY


func test_the_host_leaving_says_it_is_migrating() -> void:
	_host_leaves()

	var notice: MigrationNotice = _main.migration_notice()
	assert_not_null(notice, "the notice should have been built")
	assert_true(notice.is_showing(), "and be on screen")
	assert_eq(notice.text(), MigrationNotice.WAITING_TEXT)


func test_while_steam_has_not_decided_it_still_says_migrating() -> void:
	_steam.owner_steam_id = 0
	_host_leaves()

	_tick()

	assert_eq(_main.migration_notice().text(), "Migrating to new host...")


## Steam still naming the departed host is not an answer, so no name either.
func test_the_departed_host_is_never_named_as_the_new_one() -> void:
	_name_the_seats()
	_steam.owner_steam_id = DEPARTED
	_host_leaves()

	_tick()

	assert_eq(_main.migration_notice().text(), MigrationNotice.WAITING_TEXT)


## The other clients' screens: somebody else was picked.
func test_once_somebody_else_is_picked_it_names_them() -> void:
	_name_the_seats()
	_steam.owner_steam_id = SOMEBODY
	_host_leaves()

	_tick()

	assert_true(_main.migration_notice().is_showing())
	assert_eq(_main.migration_notice().text(), MigrationNotice.NEW_HOST_TEXT % "Bert")


## The promoted player's own screen, in the half second before it hosts.
func test_the_new_host_sees_its_own_name() -> void:
	_name_the_seats()
	_steam.owner_steam_id = ME
	_host_leaves()

	_tick()

	assert_gt(_main._hosting_in, 0.0, "the test needs it between standing down and hosting")
	assert_true(_main.migration_notice().is_showing())
	assert_eq(_main.migration_notice().text(), "Ada will now host. Migrating...")


## A new owner missing from this client's copy is not announced by half.
func test_a_new_host_with_no_seat_keeps_the_first_message() -> void:
	_steam.owner_steam_id = SOMEBODY
	_host_leaves()

	_tick()

	assert_eq(_main.migration_notice().text(), MigrationNotice.WAITING_TEXT)


func test_the_notice_sits_over_the_frozen_screen() -> void:
	_main._show_the_screen_for(_main._session.state(), true)

	_host_leaves()

	var notice: MigrationNotice = _main.migration_notice()
	assert_eq(
		notice.get_index(),
		_main.get_child_count() - 1,
		"the notice should be the last child drawn, over the board",
	)


func test_the_notice_goes_once_this_process_hosts() -> void:
	_name_the_seats()
	_take_the_lobby_over()

	assert_true(_main._session is HostSession, "the test needs the handover done")
	assert_false(_main.migration_notice().is_showing(), "the match has resumed")


func test_the_notice_goes_when_the_migration_is_given_up_on() -> void:
	_steam.owner_steam_id = 0
	_host_leaves()

	_main._process(LobbyMigration.GIVE_UP_SECONDS + 1.0)

	assert_null(_main._migration, "the test needs the migration over")
	assert_false(_main.migration_notice().is_showing())


func test_the_notice_goes_when_hosting_fails() -> void:
	_transports.failure = "no socket"

	_take_the_lobby_over()

	assert_false(_main.migration_notice().is_showing())


# ------------------------------------------------------ over a real network
#
# Everything above stops at a decision, because the stub transport carries
# nothing. These go the whole way over real ENet sockets on loopback, with
# ports from `TestPorts`, so they reach the two ends of a handover nothing
# else does: a client settling in behind whoever Steam picked
# (`_settle_in_behind_the_new_host`), and a new host keeping the music and the
# conversations it held as a client (docs/test-audit.md, M gaps 1-3).
#
# **Main gets a multiplayer API of its own.** The new host it reconnects to
# lives in this same process, and one tree has one default API, so each end
# is rooted at its own node - `Main` here, a world node for the new host - as
# `NetHarness` does it. An RPC resolves by the session's path from its API's
# root, which is `Session` on both sides.

## A match three years in with three seats: the host who leaves, this player,
## and the one Steam names next. Built once for each end, because a take-over
## changes the copy it is handed.
func _three_seat_match() -> GameState:
	var state: GameState = StalksFixture.make_state(10, 3)
	state.settings.game_name = "Friday night"
	state.year = 3
	state.hosted_by = &"p0"
	state.players[0].steam_id = DEPARTED
	state.players[1].steam_id = ME
	state.players[2].steam_id = SOMEBODY
	return state


## Roots `Main` at a multiplayer API of its own and points its transports at
## ENet on `port`.
func _give_main_a_network(port: int) -> void:
	_worlds += 1
	_main.name = "Main%d" % _worlds
	var api: MultiplayerAPI = MultiplayerAPI.create_default_interface()
	get_tree().set_multiplayer(api, _main.get_path())
	var source: EnetSource = EnetSource.new()
	source.port = port
	_main._steam_transports = source
	_pump = ApiPump.new()
	_pump.apis.append(api)
	add_child_autofree(_pump)


## The player Steam names takes the match over from their own copy, in a
## world of its own, listening on `port`.
func _somebody_takes_over(port: int) -> void:
	var opened: Dictionary = HostSession.take_over(
		EnetTransport.new(port), _three_seat_match(), FixedContent.base(), &"p2", 0
	)
	assert_eq(String(opened["error"]), "", "the new host should open")
	var new_host: HostSession = opened["session"]
	var world: Node = Node.new()
	world.name = "NewHostWorld%d" % _worlds
	add_child_autofree(world)
	world.add_child(new_host)
	var api: MultiplayerAPI = MultiplayerAPI.create_default_interface()
	get_tree().set_multiplayer(api, world.get_path())
	_pump.apis.append(api)
	_new_host_peer = opened["peer"]
	new_host.attach_peer(_new_host_peer)


## This player, a client of the departed host, with a conversation open. The
## deck is built on a seeded RNG rather than the session's own, which
## randomizes.
func _this_player_mid_match() -> ClientSession:
	var client: ClientSession = _main._session as ClientSession
	client._state = _three_seat_match()
	client._local_player_id = &"p1"
	client._match_is_on = true
	client.messages().record_sent(&"p1", &"p2", "Sell before the split")
	client._music = MusicDeck.new(
		SoundtrackCatalog.load_default(), StalksFixture.rng(StalksFixture.TEST_SEED)
	)
	return client


## Puts a deck where a fresh one would not be: a reordered list and a track
## other than the first, playing. Returns the track it is on, which is neither
## the first in the list nor the first a fresh deck would start on.
func _move_the_music(deck: MusicDeck, now_msec: int) -> StringName:
	assert_gt(deck.order().size(), 3, "the test needs at least four tracks")
	var moved: StringName = deck.order()[2]
	assert_eq(deck.move(moved, 0), "")
	var playing: StringName = deck.order()[3]
	assert_eq(deck.select(playing, now_msec), "")
	return playing


## The new connection is the one that landed, not the session the departed
## host left behind, which also says it has joined (D108).
func _the_new_connection_has_landed() -> bool:
	var client: ClientSession = _main._session as ClientSession
	if client == null or client.get_instance_id() == _stale_session_id:
		return false
	return client.has_joined()


## Steam names somebody else; this player reconnects to them for real and
## settles in. Returns whether the connection landed.
func _follow_somebody_over_the_network() -> bool:
	var port: int = TestPorts.next(TestPorts.HARNESS_BASE)
	_give_main_a_network(port)
	_this_player_mid_match()
	_somebody_takes_over(port)
	_stale_session_id = _main._session.get_instance_id()
	_steam.owner_steam_id = SOMEBODY
	_host_leaves()

	_tick()
	await wait_until(_the_new_connection_has_landed, NetHarness.JOIN_TIMEOUT_SECONDS)
	if not _the_new_connection_has_landed():
		return false
	# The poll that notices it landed. The engine's own frames may already have
	# run it, and then this finds no migration and does nothing.
	_tick()
	return true


## This player is the one Steam names, and hosts the match on a real socket.
func _take_the_match_over_on_the_network() -> void:
	_give_main_a_network(TestPorts.next(TestPorts.HARNESS_BASE))
	_main._show_the_screen_for(_main._session.state(), true)
	_take_the_lobby_over()


func test_reconnecting_to_the_new_host_lands_on_the_board_of_the_same_match() -> void:
	var landed: bool = await _follow_somebody_over_the_network()

	assert_true(landed, "the client should reach the new host")
	assert_null(_main._migration, "the migration should be over")
	assert_true(_main.current_screen() is GameplayScreen, "back on the board")
	var client: ClientSession = _main._session as ClientSession
	assert_eq(client.local_player_id(), &"p1", "in the same seat")
	assert_eq(client.state().year, 3, "the same year")
	assert_eq(client.state().settings.game_name, "Friday night", "the same match")
	assert_eq(client.state().hosted_by, &"p2", "behind the new host")
	assert_false(_main.migration_notice().is_showing(), "and the notice gone")


## Same seat, same match, so the conversation comes along (D197).
func test_reconnecting_to_the_new_host_keeps_the_conversations() -> void:
	var landed: bool = await _follow_somebody_over_the_network()

	assert_true(landed, "the client should reach the new host")
	var lines: Array[MessageBook.Line] = _main._session.messages().lines(&"p2")
	assert_eq(lines.size(), 1, "the conversation should have come along")
	if lines.size() == 1:
		assert_eq(lines[0].text, "Sell before the split")


## The deck this player's client was mirroring is where the match's music
## carries on from, so a handover does not restart it (main.gd, `adopt_music`).
func test_a_new_host_keeps_the_music_it_was_hearing() -> void:
	var client: ClientSession = _this_player_mid_match()
	var playing: StringName = _move_the_music(client.music(), client.music_now_msec())
	var order: Array[StringName] = client.music().order()

	_take_the_match_over_on_the_network()

	assert_true(_main._session is HostSession, "it should be hosting")
	var deck: MusicDeck = _main._session.music()
	assert_eq(deck.current(), playing, "the same track")
	assert_eq(deck.status(), MusicDeck.Status.PLAYING, "still playing")
	assert_eq(deck.order(), order, "in the same order")


func test_a_new_host_keeps_the_conversations() -> void:
	_this_player_mid_match()

	_take_the_match_over_on_the_network()

	assert_true(_main._session is HostSession, "it should be hosting")
	var lines: Array[MessageBook.Line] = _main._session.messages().lines(&"p2")
	assert_eq(lines.size(), 1, "the conversation should have come along")


## Hands `Main` ENet transports on one port instead of Steam ones.
class EnetSource:
	extends SteamTransportSource

	var port: int = 0

	func host_in(_lobby_id: int) -> Transport:
		return EnetTransport.new(port)

	func client_to(_lobby_id: int, _owner_steam_id: int) -> Transport:
		return EnetTransport.new(port)


## Polls the APIs registered for a subtree, which the engine may not. Polling
## one twice in a frame is harmless.
class ApiPump:
	extends Node

	var apis: Array[MultiplayerAPI] = []

	func _process(_delta: float) -> void:
		for api: MultiplayerAPI in apis:
			api.poll()
