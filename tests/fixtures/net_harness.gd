class_name NetHarness
extends Node
## Stands a host and a client up in **one process** so networked behaviour can be
## tested headlessly, in the ordinary suite.
##
## Lives outside tests/unit so GUT does not scan it for tests.
##
## How it works, and why it has to work this way (established by the spike
## recorded in docs/architecture.md §5.2):
##
## 1. Each side gets its own subtree — `HostWorld` and `ClientWorld` — and its own
##    `MultiplayerAPI`, registered with `SceneTree.set_multiplayer(api, path)`.
##    One process cannot otherwise hold two peers, because a tree has a single
##    default API.
## 2. **The session's path relative to its API's root must match on both sides.**
##    Godot resolves an RPC by that relative path, so both sessions are mounted as
##    `Session` directly under their own world node. The world names differ and
##    that is fine; what is below them may not.
## 3. A non-default API is **not polled by the engine**, so this node polls both
##    by hand every frame. In the real game there is one API, the tree's own, and
##    Godot polls it — this is a test-harness concern only.
##
## Typical use:
## ```gdscript
## var harness: NetHarness = NetHarness.new()
## add_child_autofree(harness)
## assert_eq(harness.start(StalksFixture.make_settings(), library), "")
## assert_true(await harness.await_join(self), "client should connect")
## ```


## How long `await_join` waits before giving up. Generous: a loaded CI machine is
## slower than a desktop, and a flaky networking test is worse than a slow one.
const JOIN_TIMEOUT_SECONDS: float = 5.0


var host: HostSession
var client: ClientSession

var _host_world: Node
var _client_world: Node
var _host_api: MultiplayerAPI
var _client_api: MultiplayerAPI
## Kept so teardown can close them without going through the nodes: by the time
## `_exit_tree` runs, the sessions are already detached and `Node.multiplayer`
## no longer resolves.
var _peers: Array[MultiplayerPeer] = []

## APIs for any extra clients a test mounts, each with its own world.
var _extra_apis: Array[MultiplayerAPI] = []

var _port: int = 0

## What carries the host's side. Set before `start` to use something other than
## a plain `EnetTransport`; it is given the harness's port.
var host_transport_for: Callable = _plain_transport


## Builds both sides and connects them. Returns an error string, empty on success.
##
## The host takes the first slot and the client the second, as they would in a
## real lobby: the host exists from the start and the client is seated when it
## introduces itself.
## `host_steam_id` and `guest_steam_id` default to 0, which is what a direct
## connection really has and what every test that is not about reclaiming a seat
## wants: `_slot_to_reclaim` refuses 0 outright, so a harness with no Steam ids
## cannot accidentally hand somebody else's portfolio to an arrival (D105).
## A test about coming back sets them, and then the ENet harness exercises the
## whole reclaim path without Steam being involved at all.
func start(
	settings: GameSettings,
	library: ContentLibrary,
	host_name: String = "Host",
	guest_name: String = "Guest",
	host_steam_id: int = 0,
	guest_steam_id: int = 0,
) -> String:
	# Every harness takes a port of its own from `TestPorts`, which no other
	# test in this run is given. There is no retry on a failed bind: ENet logs
	# an engine error when one fails, and GUT fails the test for that error
	# whatever happens next, so a retry could only hide the cause
	# (docs/test-audit.md FW28).
	_port = TestPorts.next(TestPorts.HARNESS_BASE)
	var host_result: Dictionary = HostSession.host(
		host_transport_for.call(_port), settings, library, host_name, host_steam_id
	)
	if not String(host_result["error"]).is_empty():
		return String(host_result["error"])
	host = host_result["session"]

	var client_result: Dictionary = ClientSession.join(
		EnetTransport.new(_port), library, guest_name, guest_steam_id
	)
	if not String(client_result["error"]).is_empty():
		return String(client_result["error"])
	client = client_result["session"]

	# Order matters: the node must be in the tree before its API exists, and the
	# API must exist before a peer can be attached to it.
	_host_world = _mount("HostWorld", host)
	_client_world = _mount("ClientWorld", client)
	_host_api = _register_api(_host_world)
	_client_api = _register_api(_client_world)

	host.attach_peer(host_result["peer"])
	client.attach_peer(client_result["peer"])
	_peers = [host_result["peer"], client_result["peer"]]
	return ""


## As `start`, with the host carrying on a saved game (`HostSession.from_save`,
## D452) instead of opening a new one. The client is somebody arriving at its
## lobby, with `guest_steam_id` as the account the host sees.
func start_from_save(
	loaded: SaveGame.Loaded,
	library: ContentLibrary,
	guest_name: String = "Guest",
	guest_steam_id: int = 0,
	host_steam_id: int = 0,
) -> String:
	_port = TestPorts.next(TestPorts.HARNESS_BASE)
	var host_result: Dictionary = HostSession.from_save(
		host_transport_for.call(_port), loaded, library, host_steam_id
	)
	if not String(host_result["error"]).is_empty():
		return String(host_result["error"])
	host = host_result["session"]

	var client_result: Dictionary = ClientSession.join(
		EnetTransport.new(_port), library, guest_name, guest_steam_id
	)
	if not String(client_result["error"]).is_empty():
		return String(client_result["error"])
	client = client_result["session"]

	_host_world = _mount("HostWorld", host)
	_client_world = _mount("ClientWorld", client)
	_host_api = _register_api(_host_world)
	_client_api = _register_api(_client_world)

	host.attach_peer(host_result["peer"])
	client.attach_peer(client_result["peer"])
	_peers = [host_result["peer"], client_result["peer"]]
	return ""


func _plain_transport(for_port: int) -> Transport:
	return EnetTransport.new(for_port)


## Pumps both peers until the client has joined, or the timeout expires. Returns
## whether it joined.
##
## Takes the GutTest so it can use GUT's own awaiter, which keeps a hung
## connection from stalling the whole suite.
func await_join(test: GutTest) -> bool:
	await test.wait_until(func() -> bool: return client.has_joined(), JOIN_TIMEOUT_SECONDS)
	return client.has_joined()


## Pumps both peers for `frames` frames, so that a request and its reply have time
## to cross. Two frames is enough for a round trip over loopback; the default is
## deliberately more than enough.
##
## Process frames specifically, because that is where `_process` polls the two
## APIs — waiting on physics frames would advance a clock that moves no packets.
func settle(test: GutTest, frames: int = 6) -> void:
	await test.wait_process_frames(frames)


## Closes the client's socket and waits for the host to notice.
##
## Closing the peer is what a crash or a pulled cable looks like from the host's
## side, which is the case worth testing — a clean "I am leaving" message does not
## exist in this game yet.
## Waits on the host having *noticed*, which the two drops show differently. A
## lobby drop forgets the player outright, because there is no position to keep
## and nobody waiting on them. An in-match drop leaves them in the match and
## marks them away (D110), so the thing to wait on there is the flag, not the
## player disappearing — which is what this used to wait on, and why it had to
## change.
func drop_client(test: GutTest) -> bool:
	if client != null:
		client.close()
	var noticed: Callable = func() -> bool:
		var player: PlayerState = host.state().player_by_id(&"p1")
		return player == null or player.is_away
	await test.wait_until(noticed, JOIN_TIMEOUT_SECONDS)
	return noticed.call()


## Takes the lobby through to a running match the way a real one goes: every
## guest readies up, then the host presses Start.
##
## Start refuses until everybody is ready (D49), so readying is not optional
## scene-setting — it is how a match begins.
func begin_match(test: GutTest) -> void:
	if client != null and client.has_joined():
		client.set_ready(client.local_player_id(), true)
		await settle(test)
	host.start_match()
	await settle(test)


## The port this harness bound, for a test that wants to connect a third peer.
func port() -> int:
	return _port


## Mounts an additional client in **its own world with its own API**, exactly as
## the first two are.
##
## It cannot share the first client's world. Two sessions under one API would be
## siblings, so only one of them could be named `Session`, and the host's RPCs
## resolve by that relative path — the second would fail with "Failed to get path
## from RPC". That is requirement 2 at the top of this file, met the hard way.
func attach_extra_client(extra: ClientSession, peer: MultiplayerPeer) -> void:
	var world: Node = _mount("ExtraWorld%d" % _extra_apis.size(), extra)
	var api: MultiplayerAPI = _register_api(world)
	_extra_apis.append(api)
	extra.attach_peer(peer)
	_peers.append(peer)


## Both APIs are polled here because the engine only polls the tree's default one.
func _process(_delta: float) -> void:
	if _host_api != null:
		_host_api.poll()
	if _client_api != null:
		_client_api.poll()
	for api: MultiplayerAPI in _extra_apis:
		api.poll()


func _mount(world_name: String, session: NetworkedSession) -> Node:
	var world: Node = Node.new()
	world.name = world_name
	add_child(world)
	world.add_child(session)
	return world


## A fresh API rooted at `world`, so everything under it talks over that peer.
## The node must already be in the tree: `get_path()` on a detached node fails.
func _register_api(world: Node) -> MultiplayerAPI:
	var api: MultiplayerAPI = MultiplayerAPI.create_default_interface()
	get_tree().set_multiplayer(api, world.get_path())
	return api


## Closes both peers. Called automatically when the harness leaves the tree, so a
## test that frees it needs no teardown of its own.
##
## Two things this deliberately does NOT do:
##
## - It does not go through `host.close()` / `client.close()`. Children are
##   detached before `_exit_tree` runs here, and `Node.multiplayer` resolves by
##   node path, so those calls would be operating on a node with no API. The
##   peers are closed directly instead.
## - It does not unregister the APIs. `SceneTree.set_multiplayer` rejects a null
##   interface outright, and the engine exposes no removal, so the registration
##   for this harness's (now freed) subtree paths simply stays behind. It is inert
##   — nothing resolves to a freed node — and clearing the peer is what actually
##   releases the socket.
func _exit_tree() -> void:
	var apis: Array[MultiplayerAPI] = [_host_api, _client_api]
	apis.append_array(_extra_apis)
	for api: MultiplayerAPI in apis:
		if api != null:
			api.multiplayer_peer = null
	for peer: MultiplayerPeer in _peers:
		if peer != null:
			peer.close()
	_peers.clear()
