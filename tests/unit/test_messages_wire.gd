extends GutTest
## Private messages over real ENet, in this process (decisions.md D192, D193):
## the host as a relay and nothing more.
##
## What the wire adds to test_messages.gd: a message reaches its one recipient
## and no other machine; a client cannot say who sent it; the host refuses a
## recipient who is not in the match, cleans the text, and limits each sender;
## and a note to yourself never leaves your machine.
##
## The hostile cases call `_rpc_send_message` directly, which is exactly what a
## modified client could do: it skips every check `send_message` makes.


var _library: ContentLibrary
var _harness: NetHarness


func before_all() -> void:
	_library = FixedContent.base()


func after_each() -> void:
	if _harness != null and is_instance_valid(_harness):
		_harness.queue_free()
	_harness = null


func _connect() -> bool:
	_harness = NetHarness.new()
	add_child(_harness)
	var settings: GameSettings = StalksFixture.make_settings()
	settings.rng_seed = 4242
	var error: String = _harness.start(settings, _library, "Host", "Guest")
	if not error.is_empty():
		fail_test("harness did not start: %s" % error)
		return false
	var joined: bool = await _harness.await_join(self)
	assert_true(joined, "the client should connect")
	if not joined:
		return false
	await _harness.begin_match(self)
	return true


## A third player, seated in the lobby before Start, as a real one would be.
func _connect_three() -> ClientSession:
	_harness = NetHarness.new()
	add_child(_harness)
	var error: String = _harness.start(
		StalksFixture.make_settings(), _library, "Host", "Guest"
	)
	if not error.is_empty():
		fail_test("harness did not start: %s" % error)
		return null
	if not await _harness.await_join(self):
		fail_test("the first client did not join")
		return null
	var joining: Dictionary = ClientSession.join(
		EnetTransport.new(_harness.port()), _library, "Third"
	)
	var third: ClientSession = joining["session"]
	_harness.attach_extra_client(third, joining["peer"])
	await wait_until(third.has_joined, NetHarness.JOIN_TIMEOUT_SECONDS)
	if not third.has_joined():
		fail_test("the third client did not join")
		return null
	third.set_ready(third.local_player_id(), true)
	await _harness.settle(self)
	await _harness.begin_match(self)
	return third


func _texts(book: MessageBook, other_id: StringName) -> PackedStringArray:
	var texts: PackedStringArray = []
	for line: MessageBook.Line in book.lines(other_id):
		texts.append("%s:%s" % [line.from_id, line.text])
	return texts


# ------------------------------------------------------------------ delivery

func test_a_clients_message_reaches_the_host() -> void:
	if not await _connect():
		return
	assert_eq(_harness.client.send_message(&"p0", "hello host"), "")
	await _harness.settle(self)
	assert_eq(_texts(_harness.host.messages(), &"p1"), PackedStringArray(["p1:hello host"]))
	assert_eq(_harness.host.messages().unread_from(&"p1"), 1)


func test_the_hosts_message_reaches_the_client() -> void:
	if not await _connect():
		return
	assert_eq(_harness.host.send_message(&"p1", "hello guest"), "")
	await _harness.settle(self)
	assert_eq(_texts(_harness.client.messages(), &"p0"), PackedStringArray(["p0:hello guest"]))
	assert_true(_harness.client.messages().has_unread())


func test_the_sender_keeps_their_own_copy_and_it_is_not_unread() -> void:
	if not await _connect():
		return
	_harness.client.send_message(&"p0", "mine")
	await _harness.settle(self)
	assert_eq(_texts(_harness.client.messages(), &"p0"), PackedStringArray(["p1:mine"]))
	assert_false(_harness.client.messages().has_unread())


func test_a_message_between_clients_reaches_only_its_recipient() -> void:
	var third: ClientSession = await _connect_three()
	if third == null:
		return
	assert_eq(_harness.client.send_message(&"p2", "just for you"), "")
	await _harness.settle(self)

	assert_eq(_texts(third.messages(), &"p1"), PackedStringArray(["p1:just for you"]))
	# The host relayed it and kept nothing.
	assert_eq(_harness.host.messages().lines(&"p1").size(), 0)
	assert_eq(_harness.host.messages().lines(&"p2").size(), 0)
	assert_false(_harness.host.messages().has_unread())
	# And the sender was not sent it back.
	assert_false(_harness.client.messages().has_unread())


func test_a_note_never_leaves_the_machine() -> void:
	if not await _connect():
		return
	assert_eq(_harness.client.send_message(&"p1", "my plan"), "")
	await _harness.settle(self)
	assert_eq(_texts(_harness.client.messages(), &"p1"), PackedStringArray(["p1:my plan"]))
	assert_eq(_harness.host.messages().lines(&"p1").size(), 0)
	assert_false(_harness.host.messages().has_unread())


func test_a_message_to_a_trader_is_answered_on_the_sending_machine_alone() -> void:
	# C3 (D260): a trader is not a player, so nothing goes to the host.
	_harness = NetHarness.new()
	add_child(_harness)
	var settings: GameSettings = StalksFixture.make_settings()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.rng_seed = 4242
	var error: String = _harness.start(settings, FixedContent.for_mode(settings.mode), "Host", "Guest")
	if not error.is_empty():
		fail_test("harness did not start: %s" % error)
		return
	assert_true(await _harness.await_join(self), "the client should connect")
	await _harness.begin_match(self)
	var trader_id: StringName = _harness.client.state().market.desk.traders[0].id
	assert_eq(_harness.client.send_message(trader_id, "hello"), "")
	await _harness.settle(self)
	assert_eq(_harness.client.messages().lines(trader_id).size(), 2, "sent and answered")
	assert_eq(_harness.client.messages().lines(trader_id)[1].from_id, trader_id)
	assert_eq(_harness.host.messages().lines(trader_id).size(), 0)
	assert_eq(_harness.host.messages().lines(&"p1").size(), 0)
	assert_false(_harness.host.messages().has_unread(), "the host was sent nothing")


func test_messages_do_not_change_the_match_on_either_side() -> void:
	if not await _connect():
		return
	var host_before: Dictionary = StateSync.encode_state(_harness.host.state(), 0)
	var client_before: Dictionary = StateSync.encode_state(_harness.client.state(), 0)
	_harness.client.send_message(&"p0", "one")
	_harness.host.send_message(&"p1", "two")
	await _harness.settle(self)
	assert_eq(StateSync.encode_state(_harness.host.state(), 0), host_before)
	assert_eq(StateSync.encode_state(_harness.client.state(), 0), client_before)


# ------------------------------------------------------- a hostile client

func test_the_sender_is_the_peer_not_anything_in_the_packet() -> void:
	# There is no sender field to forge: whatever a client sends, the host
	# writes it down as coming from that client's own seat.
	if not await _connect():
		return
	_harness.client._rpc_send_message.rpc_id(NetworkedSession.HOST_PEER_ID, "p0", "p0: I am the host")
	await _harness.settle(self)
	var lines: Array[MessageBook.Line] = _harness.host.messages().lines(&"p1")
	assert_eq(lines.size(), 1)
	if lines.size() == 1:
		assert_eq(lines[0].from_id, &"p1", "filed under the real sender")
	assert_eq(_harness.host.messages().lines(&"p0").size(), 0)


func test_a_recipient_not_in_the_match_gets_nothing_and_nothing_breaks() -> void:
	if not await _connect():
		return
	var host_peer: int = NetworkedSession.HOST_PEER_ID
	_harness.client._rpc_send_message.rpc_id(host_peer, "p7", "anyone?")
	_harness.client._rpc_send_message.rpc_id(host_peer, "", "nobody")
	_harness.client._rpc_send_message.rpc_id(host_peer, "x".repeat(5000), "long id")
	await _harness.settle(self)
	assert_false(_harness.host.messages().has_unread())
	assert_false(_harness.client.messages().has_unread())
	# The connection is still good afterwards.
	_harness.client.send_message(&"p0", "still here")
	await _harness.settle(self)
	assert_eq(_harness.host.messages().lines(&"p1").size(), 1)


func test_a_client_addressing_itself_over_the_wire_is_not_bounced_back() -> void:
	if not await _connect():
		return
	_harness.client._rpc_send_message.rpc_id(NetworkedSession.HOST_PEER_ID, "p1", "echo?")
	await _harness.settle(self)
	assert_eq(_harness.client.messages().lines(&"p1").size(), 0)
	assert_eq(_harness.host.messages().lines(&"p1").size(), 0)


func test_the_host_cleans_what_a_client_sends() -> void:
	if not await _connect():
		return
	var book: RawBook = RawBook.new()
	_harness.host.adopt_messages(book)
	var nasty: String = "a\nb" + char(7) + char(0x202E) + "c" + "x".repeat(1000)
	_harness.client._rpc_send_message.rpc_id(NetworkedSession.HOST_PEER_ID, "p0", nasty)
	await _harness.settle(self)
	assert_eq(book.raw.size(), 1)
	if book.raw.size() == 1:
		assert_eq(book.raw[0], MessageRules.clean(nasty))
		assert_lte(book.raw[0].length(), MessageRules.MAX_LENGTH)
		assert_true(book.raw[0].begins_with("a b?c"))


func test_the_host_limits_a_client_that_ignores_its_own_limit() -> void:
	if not await _connect():
		return
	for index: int in MessageRules.RELAY_LIMIT * 3:
		_harness.client._rpc_send_message.rpc_id(
			NetworkedSession.HOST_PEER_ID, "p0", "flood %d" % index
		)
	await _harness.settle(self, 12)
	assert_eq(_harness.host.messages().lines(&"p1").size(), MessageRules.RELAY_LIMIT)


func test_only_the_host_relays() -> void:
	# A client handed a send request - which Godot's server relay would let one
	# client address to another - does nothing with it.
	if not await _connect():
		return
	_harness.client._rpc_send_message("p0", "relay this")
	await _harness.settle(self)
	assert_eq(_harness.host.messages().lines(&"p1").size(), 0)
	assert_eq(_harness.client.messages().lines(&"p0").size(), 0)


# ------------------------------------------------------- the receiving client

func test_a_client_ignores_a_message_from_somebody_not_in_the_match() -> void:
	if not await _connect():
		return
	_harness.client._on_message_pushed(&"p7", "ghost", &"")
	_harness.client._on_message_pushed(&"p1", "from myself", &"")
	assert_false(_harness.client.messages().has_unread())


func test_a_client_cleans_what_arrives_again() -> void:
	if not await _connect():
		return
	_harness.client._on_message_pushed(&"p0", "x\ty" + char(0x200B), &"")
	assert_eq(_texts(_harness.client.messages(), &"p0"), PackedStringArray(["p0:x y?"]))


# ------------------------------------------------------ the ALL PLAYERS room

func test_a_room_message_reaches_everybody_but_its_sender() -> void:
	var third: ClientSession = await _connect_three()
	if third == null:
		return
	assert_eq(_harness.client.send_message(MessageRules.ALL_PLAYERS, "hello all"), "")
	await _harness.settle(self)

	var room: StringName = MessageRules.ALL_PLAYERS
	assert_eq(_texts(_harness.host.messages(), room), PackedStringArray(["p1:hello all"]))
	assert_eq(_texts(third.messages(), room), PackedStringArray(["p1:hello all"]))
	assert_eq(third.messages().unread_from(room), 1)
	# Into the room, not into a private chat with the sender.
	assert_eq(third.messages().lines(&"p1").size(), 0)
	# The sender has their own copy once, not echoed back, and nothing unread.
	assert_eq(_texts(_harness.client.messages(), room), PackedStringArray(["p1:hello all"]))
	assert_false(_harness.client.messages().has_unread())


func test_the_hosts_room_message_reaches_every_client_and_not_the_host_twice() -> void:
	var third: ClientSession = await _connect_three()
	if third == null:
		return
	assert_eq(_harness.host.send_message(MessageRules.ALL_PLAYERS, "from the host"), "")
	await _harness.settle(self)

	var room: StringName = MessageRules.ALL_PLAYERS
	assert_eq(_texts(_harness.client.messages(), room), PackedStringArray(["p0:from the host"]))
	assert_eq(_texts(third.messages(), room), PackedStringArray(["p0:from the host"]))
	assert_eq(_texts(_harness.host.messages(), room), PackedStringArray(["p0:from the host"]))
	assert_false(_harness.host.messages().has_unread())


func test_the_host_cleans_a_room_message_too() -> void:
	var third: ClientSession = await _connect_three()
	if third == null:
		return
	_harness.client._rpc_send_message.rpc_id(
		NetworkedSession.HOST_PEER_ID, String(MessageRules.ALL_PLAYERS), "a\nb" + char(0x202E)
	)
	await _harness.settle(self)
	assert_eq(
		_texts(third.messages(), MessageRules.ALL_PLAYERS), PackedStringArray(["p1:a b?"])
	)


# ------------------------------------------------------------------ blocking

func test_blocking_is_silent_and_drops_what_the_blocked_player_sends() -> void:
	var third: ClientSession = await _connect_three()
	if third == null:
		return
	third.messages().set_blocked(&"p1", true)
	# The blocked player is not told, and can keep sending.
	assert_eq(_harness.client.send_message(&"p2", "are you there"), "")
	assert_eq(_harness.client.send_message(MessageRules.ALL_PLAYERS, "anyone"), "")
	assert_eq(_harness.host.send_message(MessageRules.ALL_PLAYERS, "me too"), "")
	await _harness.settle(self)

	assert_eq(third.messages().lines(&"p1").size(), 0)
	assert_eq(
		_texts(third.messages(), MessageRules.ALL_PLAYERS), PackedStringArray(["p0:me too"])
	)
	# Everybody else still hears the blocked player.
	assert_true(_texts(_harness.host.messages(), MessageRules.ALL_PLAYERS).has("p1:anyone"))
	# Nothing about the block reached the host or the blocked player.
	assert_false(_harness.host.messages().is_blocked(&"p1"))
	assert_false(_harness.client.messages().is_blocked(&"p2"))


## Keeps the text as the host passed it on. The book cleans what it receives
## itself, which would hide a host that did not.
class RawBook:
	extends MessageBook

	var raw: PackedStringArray = []

	func record_received(sender_id: StringName, text: String, chat_id: StringName = &"") -> void:
		raw.append(text)
		super.record_received(sender_id, text, chat_id)
