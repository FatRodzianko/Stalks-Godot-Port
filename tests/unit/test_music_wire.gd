extends GutTest
## The shared music player over real ENet, in this process
## (docs/music-player-plan.md §4 and §5, phase M3, decisions.md D290).
##
## The rules are in test_music_deck.gd. This file is what the wire adds: a
## control on either machine reaches both; the host checks every request; a
## refused reorder snaps back; an arrival is handed the music where it is;
## the host, and only the host, ends a track.
##
## Every session here plays a short catalog of its own, five ten-second tracks
## named like the real ones, because the real music is not in every checkout
## (D287). The host is p0, the harness's client p1.


const A: StringName = &"01 A.mp3"
const B: StringName = &"02 B.mp3"
const C: StringName = &"03 C.mp3"
const D: StringName = &"04 D.mp3"
const E: StringName = &"05 E.mp3"
const LENGTH: int = 10_000

const HOST_ACCOUNT: int = 76561190000000021
const GUEST_ACCOUNT: int = 76561190000000022

var _library: ContentLibrary
var _harness: NetHarness
var _third: ClientSession


func before_all() -> void:
	_library = FixedContent.base()


func after_each() -> void:
	if _harness != null and is_instance_valid(_harness):
		_harness.queue_free()
	_harness = null
	_third = null


static func _catalog() -> SoundtrackCatalog:
	var catalog: SoundtrackCatalog = SoundtrackCatalog.new()
	catalog.folder = "res://tests/fixtures/"
	for id: StringName in [A, B, C, D, E]:
		catalog.track_ids.append(String(id))
		catalog.lengths_msec.append(LENGTH)
	return catalog


func _list(values: Array) -> Array[StringName]:
	var typed: Array[StringName] = []
	for value: Variant in values:
		typed.append(StringName(value))
	return typed


## Host and one client, both on the short catalog. Returns whether it got there.
func _connect() -> bool:
	_harness = NetHarness.new()
	add_child(_harness)
	var error: String = _harness.start(StalksFixture.make_settings(), _library, "Host", "Guest")
	if not error.is_empty():
		fail_test("harness did not start: %s" % error)
		return false
	_harness.host.use_soundtrack(_catalog())
	_harness.client.use_soundtrack(_catalog())
	if not await _harness.await_join(self):
		fail_test("the client did not join")
		return false
	await _harness.settle(self)
	return true


## A third player arriving now. Their catalog is set before they connect, so
## what the host sends on arrival lands in it.
func _add_third() -> bool:
	var joining: Dictionary = ClientSession.join(
		EnetTransport.new(_harness.port()), _library, "Third"
	)
	_third = joining["session"]
	_third.use_soundtrack(_catalog())
	_harness.attach_extra_client(_third, joining["peer"])
	await wait_until(_third.has_joined, NetHarness.JOIN_TIMEOUT_SECONDS)
	if not _third.has_joined():
		fail_test("the third client did not join")
		return false
	await _harness.settle(self)
	return true


# ------------------------------------------------------------ controls

func test_a_clients_play_starts_the_music_on_both_machines() -> void:
	if not await _connect():
		return
	assert_eq(_harness.client.request_music(GameSession.MusicRequest.PLAY), "")
	assert_eq(_harness.client.music().status(), MusicDeck.Status.STOPPED, "a client waits for the host")
	await _harness.settle(self)
	assert_eq(_harness.host.music().status(), MusicDeck.Status.PLAYING)
	assert_eq(_harness.client.music().status(), MusicDeck.Status.PLAYING)
	assert_eq(_harness.client.music().current(), E, "the top of the list")


func test_the_hosts_controls_reach_the_client() -> void:
	if not await _connect():
		return
	_harness.host.request_music(GameSession.MusicRequest.SELECT, C)
	await _harness.settle(self)
	assert_eq(_harness.client.music().current(), C)
	assert_eq(_harness.client.music().status(), MusicDeck.Status.PLAYING)
	_harness.host.request_music(GameSession.MusicRequest.PAUSE)
	await _harness.settle(self)
	assert_eq(_harness.client.music().status(), MusicDeck.Status.PAUSED)
	_harness.host.request_music(GameSession.MusicRequest.STOP)
	await _harness.settle(self)
	assert_eq(_harness.client.music().status(), MusicDeck.Status.STOPPED)


func test_skip_and_shuffle_from_a_client() -> void:
	if not await _connect():
		return
	_harness.client.request_music(GameSession.MusicRequest.PLAY)
	_harness.client.request_music(GameSession.MusicRequest.NEXT)
	_harness.client.request_music(GameSession.MusicRequest.SHUFFLE, &"", 1)
	await _harness.settle(self)
	assert_eq(_harness.host.music().current(), D)
	assert_true(_harness.host.music().is_shuffling(), "shuffle is shared")
	assert_true(_harness.client.music().is_shuffling())
	assert_eq(_harness.client.music().current(), D)


func test_the_client_is_told_the_hosts_position() -> void:
	if not await _connect():
		return
	_harness.host.request_music(GameSession.MusicRequest.PLAY)
	_harness.host.request_music(GameSession.MusicRequest.PAUSE)
	var held: int = _harness.host.music_position_msec()
	_harness.host.music_time_shift_msec = 4000
	_harness.host.request_music(GameSession.MusicRequest.PLAY)
	await _harness.settle(self)
	var on_client: int = _harness.client.music_position_msec()
	assert_gte(on_client, held, "picks up where the host is")
	# A real-time bound: the position runs on the wall clock during the settle,
	# so only a machine stalled for two seconds could fail this.
	assert_lt(on_client, held + 2000, "roughly: no more than the time since")


func test_an_unknown_track_is_refused_by_the_host() -> void:
	if not await _connect():
		return
	_harness.client._rpc_music_request.rpc_id(
		NetworkedSession.HOST_PEER_ID, GameSession.MusicRequest.SELECT, "99 Nope.mp3", 0
	)
	await _harness.settle(self)
	assert_eq(_harness.host.music().status(), MusicDeck.Status.STOPPED)
	assert_eq(_harness.host.music().current(), E)


func test_a_nonsense_control_is_refused() -> void:
	if not await _connect():
		return
	_harness.client._rpc_music_request.rpc_id(NetworkedSession.HOST_PEER_ID, 77, "", 0)
	await _harness.settle(self)
	assert_eq(_harness.host.music().status(), MusicDeck.Status.STOPPED)


func test_an_overlong_id_is_dropped_before_anything_is_looked_up() -> void:
	if not await _connect():
		return
	watch_signals(_harness.client)
	_harness.client._rpc_music_request.rpc_id(
		NetworkedSession.HOST_PEER_ID, GameSession.MusicRequest.SELECT, "x".repeat(500), 0
	)
	await _harness.settle(self)
	assert_eq(_harness.host.music().status(), MusicDeck.Status.STOPPED)
	# A short unknown id is looked up, refused, and answered with the music as
	# it stands. This one gets no answer.
	assert_signal_not_emitted(_harness.client, "music_changed")


# ------------------------------------------------------------- the order

func test_a_clients_move_shows_at_once_and_reaches_the_host() -> void:
	if not await _connect():
		return
	assert_eq(_harness.client.request_music(GameSession.MusicRequest.MOVE, A, 0), "")
	assert_eq(_harness.client.music().order()[0], A, "the dragging player sees it now")
	await _harness.settle(self)
	assert_eq(_harness.host.music().order(), _list([A, E, D, C, B]))
	assert_eq(_harness.client.music().order(), _list([A, E, D, C, B]))


func test_a_refused_move_snaps_back_to_the_hosts_list() -> void:
	if not await _connect():
		return
	# Use up the limit, then move: shown at once, dropped by the host, and the
	# host's list comes back.
	for index: int in HostSession.MUSIC_LIMIT:
		_harness.client.request_music(GameSession.MusicRequest.PLAY)
	_harness.client.request_music(GameSession.MusicRequest.MOVE, A, 0)
	assert_eq(_harness.client.music().order()[0], A)
	await _harness.settle(self)
	assert_eq(_harness.host.music().order(), _list([E, D, C, B, A]), "never applied")
	assert_eq(_harness.client.music().order(), _list([E, D, C, B, A]), "snapped back")


func test_two_players_moving_at_once_both_land() -> void:
	if not await _connect():
		return
	if not await _add_third():
		return
	_harness.client.request_music(GameSession.MusicRequest.MOVE, A, 0)
	_third.request_music(GameSession.MusicRequest.MOVE, B, 0)
	await _harness.settle(self)
	var host_order: Array[StringName] = _harness.host.music().order()
	# No track lost or doubled by the two moves (docs/test-audit.md FW26).
	var names: PackedStringArray = []
	for track: StringName in host_order:
		names.append(String(track))
	names.sort()
	assert_eq(names, PackedStringArray([A, B, C, D, E]))
	assert_true(host_order.find(A) <= 1 and host_order.find(B) <= 1, "both moved up: %s" % [host_order])
	assert_eq(_harness.client.music().order(), host_order, "everybody ends with the host's")
	assert_eq(_third.music().order(), host_order)


# ----------------------------------------------------------- arriving

func test_an_arrival_gets_the_order_and_the_music_where_it_is() -> void:
	if not await _connect():
		return
	_harness.host.request_music(GameSession.MusicRequest.MOVE, B, 0)
	_harness.host.request_music(GameSession.MusicRequest.SELECT, C)
	_harness.host.music_time_shift_msec = 3000
	if not await _add_third():
		return
	assert_eq(_third.music().order(), _harness.host.music().order())
	assert_eq(_third.music().current(), C)
	assert_eq(_third.music().status(), MusicDeck.Status.PLAYING)
	assert_gte(_third.music_position_msec(), 3000, "partway in, not from the start")


func test_a_returning_player_gets_the_music_back() -> void:
	_harness = NetHarness.new()
	add_child(_harness)
	var problem: String = _harness.start(
		StalksFixture.make_settings(), _library, "Host", "Guest", HOST_ACCOUNT, GUEST_ACCOUNT
	)
	assert_eq(problem, "")
	_harness.host.use_soundtrack(_catalog())
	_harness.client.use_soundtrack(_catalog())
	if not await _harness.await_join(self):
		fail_test("the client did not join")
		return
	await _harness.begin_match(self)
	_harness.host.request_music(GameSession.MusicRequest.SELECT, B)
	await _harness.settle(self)
	if not await _harness.drop_client(self):
		fail_test("the drop was not noticed")
		return
	_harness.host.request_music(GameSession.MusicRequest.NEXT)

	var returning: Dictionary = ClientSession.join(
		EnetTransport.new(_harness.port()), _library, "Guest", GUEST_ACCOUNT
	)
	var back: ClientSession = returning["session"]
	back.use_soundtrack(_catalog())
	_harness.attach_extra_client(back, returning["peer"])
	await _harness.settle(self, 30)

	assert_true(back.has_joined())
	assert_eq(back.music().current(), A, "the track the host moved on to while they were gone")
	assert_eq(back.music().status(), MusicDeck.Status.PLAYING)


# ---------------------------------------------------- a track ending

func test_the_host_ends_a_track_and_everybody_moves_on() -> void:
	if not await _connect():
		return
	_harness.host.request_music(GameSession.MusicRequest.PLAY)
	await _harness.settle(self)
	_harness.host.music_time_shift_msec = LENGTH + 100
	await _harness.settle(self)
	assert_eq(_harness.host.music().current(), D)
	assert_eq(_harness.client.music().current(), D)
	assert_eq(_harness.client.music().status(), MusicDeck.Status.PLAYING)


func test_a_client_reaching_the_end_first_waits_for_the_host() -> void:
	if not await _connect():
		return
	_harness.host.request_music(GameSession.MusicRequest.PLAY)
	await _harness.settle(self)
	_harness.client.music_time_shift_msec = LENGTH * 3
	await _harness.settle(self)
	assert_eq(_harness.client.music().current(), E, "a client never advances")
	assert_eq(_harness.host.music().current(), E)


# ------------------------------------------------------------ offline

func test_a_solo_game_plays_and_ends_tracks_by_itself() -> void:
	var settings: GameSettings = StalksFixture.make_settings()
	var solo: GameSession = LocalSession.create(settings, _library)
	add_child_autofree(solo)
	solo.use_soundtrack(_catalog())
	assert_eq(solo.request_music(GameSession.MusicRequest.PLAY), "")
	assert_eq(solo.music().status(), MusicDeck.Status.PLAYING)
	solo.music_time_shift_msec = LENGTH + 1
	await wait_physics_frames(2)
	assert_eq(solo.music().current(), D)


func test_a_new_host_carries_on_from_its_own_copy() -> void:
	var settings: GameSettings = StalksFixture.make_settings()
	var mirror: MusicDeck = MusicDeck.new(_catalog(), StalksFixture.rng(1))
	mirror.move(A, 0)
	mirror.select(C, 0)
	var host: GameSession = LocalSession.create(settings, _library)
	add_child_autofree(host)
	host.use_soundtrack(_catalog())
	host.adopt_music(mirror)
	assert_eq(host.music().order(), mirror.order())
	assert_eq(host.music().current(), C)
	assert_eq(host.music().status(), MusicDeck.Status.PLAYING)
