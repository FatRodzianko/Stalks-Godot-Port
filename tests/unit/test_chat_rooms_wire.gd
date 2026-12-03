extends GutTest
## Chat rooms over real ENet, in this process (docs/messages-chatrooms-plan.md
## phase R2, decisions.md D279 and D280).
##
## The rules themselves are in test_chat_rooms.gd. This file is what the wire
## adds: a room and everything said in it reaches its members and nobody else;
## a client cannot change a room it may not change, even by calling the RPC
## directly as a modified client could; a returning player gets their rooms
## back; and after a migration the members put the rooms back on the new host.
##
## Three players throughout unless a test says otherwise: the host is p0, the
## harness's client p1, and `_third` p2.


const HOST_ACCOUNT: int = 76561190000000011
const GUEST_ACCOUNT: int = 76561190000000012


var _library: ContentLibrary
var _harness: NetHarness
var _third: ClientSession


func before_all() -> void:
	_library = ContentLibrary.load_from()


func after_each() -> void:
	if _harness != null and is_instance_valid(_harness):
		_harness.queue_free()
	_harness = null
	_third = null


## A match under way with three players. Returns whether it got there.
func _connect_three(host_account: int = 0, guest_account: int = 0) -> bool:
	_harness = NetHarness.new()
	add_child(_harness)
	var error: String = _harness.start(
		StalksFixture.make_settings(), _library, "Host", "Guest", host_account, guest_account
	)
	if not error.is_empty():
		fail_test("harness did not start: %s" % error)
		return false
	if not await _harness.await_join(self):
		fail_test("the first client did not join")
		return false
	var joining: Dictionary = ClientSession.join(
		EnetTransport.new(_harness.port()), _library, "Third"
	)
	_third = joining["session"]
	_harness.attach_extra_client(_third, joining["peer"])
	await wait_until(_third.has_joined, NetHarness.JOIN_TIMEOUT_SECONDS)
	if not _third.has_joined():
		fail_test("the third client did not join")
		return false
	_third.set_ready(_third.local_player_id(), true)
	await _harness.settle(self)
	await _harness.begin_match(self)
	return true


func _ids(values: Array) -> Array[StringName]:
	var typed: Array[StringName] = []
	for value: Variant in values:
		typed.append(StringName(value))
	return typed


## The only room in `book`, or an empty id.
func _only_room(book: MessageBook) -> StringName:
	var ids: Array[StringName] = book.room_ids()
	if ids.size() != 1:
		return &""
	return ids[0]


func _texts(book: MessageBook, chat_id: StringName) -> PackedStringArray:
	var texts: PackedStringArray = []
	for line: MessageBook.Line in book.lines(chat_id):
		if line.event == null:
			texts.append("%s:%s" % [line.from_id, line.text])
	return texts


func _event_kinds(book: MessageBook, chat_id: StringName) -> Array[int]:
	var kinds: Array[int] = []
	for line: MessageBook.Line in book.lines(chat_id):
		if line.event != null:
			kinds.append(line.event.kind)
	return kinds


## Named, because an anonymous function connected to a signal is what
## test_conventions.gd exists to stop.
func _on_rejected_for_testing(_player_id: StringName, reason: String, seen: Array[String]) -> void:
	seen.append(reason)


# ------------------------------------------------------------ making a room

func test_a_clients_room_reaches_its_members_and_nobody_else() -> void:
	if not await _connect_three():
		return
	assert_eq(_harness.client.create_room("Desk", _ids(["p0"])), "")
	await _harness.settle(self)

	var room_id: StringName = _only_room(_harness.client.messages())
	assert_true(ChatRooms.is_room_id(room_id), "the creator has it")
	var on_host: ChatRooms.Room = _harness.host.messages().room(room_id)
	assert_not_null(on_host, "the invited host has it")
	assert_eq(on_host.name, "Desk")
	assert_eq(on_host.creator_id, &"p1")
	assert_eq(on_host.members, _ids(["p1", "p0"]))
	assert_eq(_third.messages().room_ids().size(), 0, "a non-member hears nothing of it")


func test_making_a_room_says_so_and_lights_the_invitees_dot_only() -> void:
	if not await _connect_three():
		return
	_harness.client.create_room("Desk", _ids(["p0"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.client.messages())
	var expected: Array[int] = [ChatRooms.EventKind.CREATED, ChatRooms.EventKind.JOINED]
	assert_eq(_event_kinds(_harness.host.messages(), room_id), expected)
	assert_eq(_event_kinds(_harness.client.messages(), room_id), expected)
	assert_gt(_harness.host.messages().unread_from(room_id), 0, "invited, so it shows")
	assert_eq(_harness.client.messages().unread_from(room_id), 0, "their own act")


func test_rooms_wait_for_the_match_to_start() -> void:
	_harness = NetHarness.new()
	add_child(_harness)
	assert_eq(_harness.start(StalksFixture.make_settings(), _library, "Host", "Guest"), "")
	if not await _harness.await_join(self):
		fail_test("the client did not join")
		return
	assert_ne(_harness.host.create_room("Lobby", _ids(["p1"])), "")
	assert_eq(_harness.host.messages().room_ids().size(), 0)


# --------------------------------------------------------- talking in a room

func test_a_room_message_reaches_the_other_members_only() -> void:
	if not await _connect_three():
		return
	_harness.client.create_room("Desk", _ids(["p0"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.client.messages())

	assert_eq(_harness.client.send_message(room_id, "buy low"), "")
	await _harness.settle(self)

	assert_eq(_texts(_harness.host.messages(), room_id), PackedStringArray(["p1:buy low"]))
	assert_eq(_texts(_harness.client.messages(), room_id), PackedStringArray(["p1:buy low"]), "the sender's own copy, once")
	assert_eq(_third.messages().lines(room_id).size(), 0)
	assert_false(_third.messages().has_unread())


func test_the_hosts_room_message_reaches_the_client_members() -> void:
	if not await _connect_three():
		return
	assert_eq(_harness.host.create_room("Desk", _ids(["p2"])), "")
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.host.messages())
	assert_eq(_harness.host.send_message(room_id, "sell high"), "")
	await _harness.settle(self)
	assert_eq(_texts(_third.messages(), room_id), PackedStringArray(["p0:sell high"]))
	assert_eq(_harness.client.messages().lines(room_id).size(), 0, "p1 is not in it")


func test_a_non_member_sending_straight_to_the_rpc_reaches_nobody() -> void:
	if not await _connect_three():
		return
	_harness.host.create_room("Desk", _ids(["p1"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.host.messages())
	assert_ne(_third.send_message(room_id, "let me in"), "", "refused on their own machine")

	_third._rpc_send_message.rpc_id(NetworkedSession.HOST_PEER_ID, String(room_id), "let me in")
	await _harness.settle(self)
	assert_eq(_texts(_harness.host.messages(), room_id).size(), 0)
	assert_eq(_texts(_harness.client.messages(), room_id).size(), 0)


# ------------------------------------------------------- who may change a room

func test_a_member_who_is_not_the_creator_cannot_invite_even_straight_to_the_rpc() -> void:
	if not await _connect_three():
		return
	_harness.host.create_room("Desk", _ids(["p1"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.host.messages())
	assert_ne(_harness.client.invite_to_room(room_id, &"p2"), "", "refused on their own machine")

	var rejected: Array[String] = []
	_harness.client.action_rejected.connect(_on_rejected_for_testing.bind(rejected))
	_harness.client._rpc_invite_to_room.rpc_id(NetworkedSession.HOST_PEER_ID, String(room_id), "p2")
	await _harness.settle(self)

	assert_eq(_third.messages().room_ids().size(), 0, "nobody was invited")
	assert_eq(_harness.host.messages().room(room_id).members, _ids(["p0", "p1"]))
	assert_eq(rejected.size(), 1, "the host says why")


func test_a_member_who_is_not_the_creator_cannot_remove_anybody() -> void:
	if not await _connect_three():
		return
	_harness.host.create_room("Desk", _ids(["p1", "p2"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.host.messages())

	_harness.client._rpc_kick_from_room.rpc_id(NetworkedSession.HOST_PEER_ID, String(room_id), "p2")
	_harness.client._rpc_kick_from_room.rpc_id(NetworkedSession.HOST_PEER_ID, String(room_id), "p0")
	await _harness.settle(self)

	assert_eq(_harness.host.messages().room(room_id).members, _ids(["p0", "p1", "p2"]))
	assert_not_null(_third.messages().room(room_id))


func test_a_client_handed_a_room_request_does_nothing() -> void:
	# What Godot's server relay would let one client address to another.
	if not await _connect_three():
		return
	_harness.client._rpc_create_room("Relayed", PackedStringArray(["p2"]))
	await _harness.settle(self)
	assert_eq(_harness.client.messages().room_ids().size(), 0)
	assert_eq(_third.messages().room_ids().size(), 0)


func test_an_id_longer_than_any_id_is_refused_before_anything_is_looked_up() -> void:
	if not await _connect_three():
		return
	_harness.client._rpc_create_room.rpc_id(
		NetworkedSession.HOST_PEER_ID, "Desk", PackedStringArray(["p0", "x".repeat(40)])
	)
	await _harness.settle(self)
	assert_eq(_harness.host.messages().room_ids().size(), 0)


func test_the_creator_removes_a_member_who_is_told_and_can_no_longer_send() -> void:
	if not await _connect_three():
		return
	_harness.host.create_room("Desk", _ids(["p1", "p2"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.host.messages())

	assert_eq(_harness.host.kick_from_room(room_id, &"p1"), "")
	await _harness.settle(self)

	assert_null(_harness.client.messages().room(room_id), "their copy is gone")
	assert_ne(_harness.client.send_message(room_id, "still here?"), "")
	assert_eq(_third.messages().room(room_id).members, _ids(["p0", "p2"]))
	assert_true(_event_kinds(_third.messages(), room_id).has(ChatRooms.EventKind.REMOVED))


func test_an_invite_reaches_the_invitee_with_the_rooms_lines() -> void:
	if not await _connect_three():
		return
	_harness.host.create_room("Desk", _ids(["p1"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.host.messages())

	assert_eq(_harness.host.invite_to_room(room_id, &"p2"), "")
	await _harness.settle(self)

	assert_eq(_third.messages().room(room_id).members, _ids(["p0", "p1", "p2"]))
	var on_client: Array[int] = _event_kinds(_harness.client.messages(), room_id)
	assert_eq(on_client.slice(-2), [ChatRooms.EventKind.INVITED, ChatRooms.EventKind.JOINED] as Array[int])
	assert_gt(_third.messages().unread_from(room_id), 0)


func test_a_creator_leaving_hands_the_room_on_everywhere() -> void:
	if not await _connect_three():
		return
	_harness.client.create_room("Desk", _ids(["p0", "p2"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.client.messages())

	assert_eq(_harness.client.leave_room(room_id), "")
	await _harness.settle(self)

	assert_null(_harness.client.messages().room(room_id))
	assert_eq(_harness.host.messages().room(room_id).creator_id, &"p0", "joined before p2")
	assert_eq(_third.messages().room(room_id).creator_id, &"p0")
	assert_true(_event_kinds(_third.messages(), room_id).has(ChatRooms.EventKind.HANDED_OVER))


func test_the_sixth_room_change_in_ten_seconds_is_refused() -> void:
	if not await _connect_three():
		return
	var rejected: Array[String] = []
	_harness.client.action_rejected.connect(_on_rejected_for_testing.bind(rejected))
	_harness.client.create_room("Desk", _ids(["p0"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.client.messages())
	for index: int in 2:
		_harness.client.invite_to_room(room_id, &"p2")
		await _harness.settle(self)
		_harness.client.kick_from_room(room_id, &"p2")
		await _harness.settle(self)
	assert_eq(rejected.size(), 0, "five changes are allowed")

	_harness.client.invite_to_room(room_id, &"p2")
	await _harness.settle(self)
	assert_eq(rejected.size(), 1)
	assert_eq(_third.messages().room_ids().size(), 0)


# ------------------------------------------------------- the receiving client

func test_a_client_ignores_a_room_it_is_not_in_or_with_a_stranger() -> void:
	if not await _connect_three():
		return
	_harness.client._on_room_pushed(&"#r1", "Not mine", &"p0", PackedStringArray(["p0", "p2"]))
	_harness.client._on_room_pushed(&"#r2", "Ghost", &"p1", PackedStringArray(["p1", "p7"]))
	_harness.client._on_room_pushed(&"p0", "Not a room", &"p1", PackedStringArray(["p1"]))
	assert_eq(_harness.client.messages().room_ids().size(), 0)


func test_a_client_drops_a_room_message_for_a_room_it_does_not_hold() -> void:
	if not await _connect_three():
		return
	_harness.client._on_message_pushed(&"p0", "psst", &"#r1")
	_harness.client._on_message_pushed(&"p0", "odd", &"p2")
	assert_false(_harness.client.messages().has_unread())


# -------------------------------------------------------------- coming back

func test_a_returning_player_gets_their_rooms_back() -> void:
	_harness = NetHarness.new()
	add_child(_harness)
	var problem: String = _harness.start(
		StalksFixture.make_settings(), _library, "Host", "Guest", HOST_ACCOUNT, GUEST_ACCOUNT
	)
	assert_eq(problem, "")
	if not await _harness.await_join(self):
		fail_test("the client did not join")
		return
	await _harness.begin_match(self)
	_harness.host.create_room("Desk", _ids(["p1"]))
	await _harness.settle(self)
	var room_id: StringName = _only_room(_harness.host.messages())
	if not await _harness.drop_client(self):
		fail_test("the drop was not noticed")
		return

	var returning: Dictionary = ClientSession.join(
		EnetTransport.new(_harness.port()), _library, "Guest", GUEST_ACCOUNT
	)
	var back: ClientSession = returning["session"]
	_harness.attach_extra_client(back, returning["peer"])
	await _harness.settle(self, 30)

	assert_true(back.has_joined())
	var copy: ChatRooms.Room = back.messages().room(room_id)
	assert_not_null(copy, "the room, without its history")
	assert_eq(copy.members, _ids(["p0", "p1"]))
	assert_eq(back.send_message(room_id, "back"), "")


# ------------------------------------------------- putting rooms back (migration)

## A copy of a room as a member's book would hold it.
func _book_with(room_id: StringName, creator_id: StringName, members: Array[StringName]) -> MessageBook:
	var room := ChatRooms.Room.new()
	room.id = room_id
	room.name = "Old desk"
	room.creator_id = creator_id
	room.members = members
	var book := MessageBook.new()
	book.set_room(room)
	return book


func test_a_creator_puts_their_room_back_and_a_plain_member_cannot() -> void:
	# The host here plays the new host after a migration, with no rooms. Its
	# clients adopt the books their old sessions kept, as `Main` has them do.
	if not await _connect_three():
		return
	var members: Array[StringName] = _ids(["p1", "p0", "p2"])
	_third.adopt_messages(_book_with(&"#r5", &"p1", members))
	await _harness.settle(self)
	assert_eq(_harness.host.messages().room_ids().size(), 0, "p2 did not make it")

	_harness.client.adopt_messages(_book_with(&"#r5", &"p1", members))
	await _harness.settle(self)
	var restored: ChatRooms.Room = _harness.host.messages().room(&"#r5")
	assert_not_null(restored, "the same id, so every member's history still matches")
	assert_eq(restored.creator_id, &"p1")
	assert_eq(restored.members, members)
	assert_eq(_third.messages().room(&"#r5").members, members)

	assert_eq(_harness.host.create_room("New", _ids([])), "")
	assert_true(_harness.host.messages().room_ids().has(&"#r6"), "new rooms are numbered past it")


func test_a_room_sent_back_twice_is_kept_once() -> void:
	if not await _connect_three():
		return
	var members: Array[StringName] = _ids(["p1", "p2"])
	_harness.client.adopt_messages(_book_with(&"#r2", &"p1", members))
	await _harness.settle(self)
	_harness.client.send_rooms_for_restoring()
	await _harness.settle(self)
	assert_eq(_third.messages().room_ids(), _ids(["#r2"]))

	# A room is keyed by its id, so the line above cannot show a duplicate. What
	# a second restore could do is replace the room, so send a different copy
	# of it straight to the host, as a modified client could; the first
	# restore must stand (docs/test-audit.md FW24).
	_harness.client._rpc_restore_room.rpc_id(
		NetworkedSession.HOST_PEER_ID, "#r2", "Renamed", "p1", PackedStringArray(["p1", "p2", "p0"])
	)
	await _harness.settle(self)
	# The host (p0) is not a member, so a member's copy is where the room shows.
	var kept: ChatRooms.Room = _third.messages().room(&"#r2")
	assert_not_null(kept)
	if kept == null:
		return
	assert_eq(kept.name, "Old desk", "the first copy stands")
	assert_eq(kept.members, members)
	assert_null(_harness.host.messages().room(&"#r2"), "and the host was not put in it")
