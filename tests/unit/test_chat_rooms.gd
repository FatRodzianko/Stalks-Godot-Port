extends GutTest
## Chat rooms on the host, with no network (docs/messages-chatrooms-plan.md
## phase R1, decisions.md D279): making a room, inviting, removing, leaving,
## who runs a room after its creator leaves, the limits, and the relay rule
## for a message to a room.
##
## Every refusal is checked for a reason, because the host's reason is what a
## player's own machine shows beside the button that asked.


const NOW: int = 50000


## Five players, p0 to p4. p4 is away, which does not stop an invite.
func _five_players() -> GameState:
	var state: GameState = GameState.new(GameSettings.new())
	for index: int in 5:
		state.players.append(PlayerState.new(StringName("p%d" % index), "P%d" % index, 1000))
	state.players[4].is_away = true
	return state


func _ids(values: Array) -> Array[StringName]:
	var typed: Array[StringName] = []
	for value: Variant in values:
		typed.append(StringName(value))
	return typed


## A room run by p0 holding p0, p1 and p2, in that order.
func _room_of_three(rooms: ChatRooms, state: GameState) -> StringName:
	var change: ChatRooms.Change = rooms.create(&"p0", "Desk", _ids(["p1", "p2"]), state, NOW)
	assert_true(change.is_done(), change.reason)
	return change.room_id


# ------------------------------------------------------------------ creating

func test_a_room_holds_its_creator_first_then_the_invitees() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var change: ChatRooms.Change = rooms.create(&"p0", "Desk", _ids(["p1", "p4"]), state, NOW)
	assert_true(change.is_done(), change.reason)
	var room: ChatRooms.Room = rooms.room(change.room_id)
	assert_eq(room.name, "Desk")
	assert_eq(room.creator_id, &"p0")
	assert_eq(room.members, _ids(["p0", "p1", "p4"]), "an away player can be invited")


func test_a_room_id_starts_with_the_prefix_and_fits_the_id_limit() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	assert_true(ChatRooms.is_room_id(room_id))
	assert_true(String(room_id).length() <= MessageRules.MAX_ID_LENGTH)
	assert_false(ChatRooms.is_room_id(&"p0"))
	assert_false(ChatRooms.is_room_id(MessageRules.ALL_PLAYERS))


func test_creating_says_so_then_each_invitee_has_joined() -> void:
	# Not "invited" as well: the owner's two lines are for an invite later.
	var rooms := ChatRooms.new()
	var change: ChatRooms.Change = rooms.create(&"p0", "Desk", _ids(["p1", "p2"]), _five_players(), NOW)
	assert_eq(change.events.size(), 3)
	assert_eq(change.events[0].kind, ChatRooms.EventKind.CREATED)
	assert_eq(change.events[0].actor_id, &"p0")
	assert_eq(change.events[1].kind, ChatRooms.EventKind.JOINED)
	assert_eq(change.events[1].actor_id, &"p1")
	assert_eq(change.events[2].kind, ChatRooms.EventKind.JOINED)
	assert_eq(change.events[2].actor_id, &"p2")


func test_a_room_of_the_creator_alone_is_allowed() -> void:
	var rooms := ChatRooms.new()
	var change: ChatRooms.Change = rooms.create(&"p0", "Just me", _ids([]), _five_players(), NOW)
	assert_true(change.is_done(), change.reason)
	assert_eq(rooms.room(change.room_id).members, _ids(["p0"]))


func test_ids_are_never_reused() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var first: StringName = rooms.create(&"p0", "A", _ids([]), state, NOW).room_id
	assert_true(rooms.leave(&"p0", first, NOW).dissolved)
	var second: StringName = rooms.create(&"p0", "B", _ids([]), state, NOW).room_id
	assert_ne(second, first)


func test_the_name_is_cleaned() -> void:
	var rooms := ChatRooms.new()
	var change: ChatRooms.Change = rooms.create(&"p0", "  Bull\npen\u0001  ", _ids([]), _five_players(), NOW)
	assert_eq(rooms.room(change.room_id).name, "Bull pen")


func test_a_name_of_24_characters_is_allowed_and_25_is_refused() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var longest: String = "x".repeat(ChatRooms.MAX_NAME_LENGTH)
	assert_true(rooms.create(&"p0", longest, _ids([]), state, NOW).is_done())
	assert_ne(rooms.create(&"p1", longest + "x", _ids([]), state, NOW).reason, "")


func test_an_empty_name_is_refused() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	assert_ne(rooms.create(&"p0", "", _ids([]), state, NOW).reason, "")
	assert_ne(rooms.create(&"p0", "   \n\u0002", _ids([]), state, NOW).reason, "", "nothing left after cleaning")
	assert_eq(rooms.count(), 0)


func test_a_creator_not_in_the_match_is_refused() -> void:
	var rooms := ChatRooms.new()
	assert_ne(rooms.create(&"p9", "Desk", _ids([]), _five_players(), NOW).reason, "")
	assert_ne(rooms.create(&"", "Desk", _ids([]), _five_players(), NOW).reason, "")
	assert_ne(rooms.create(&"p0", "Desk", _ids([]), null, NOW).reason, "", "no match")


func test_inviting_yourself_is_refused() -> void:
	var rooms := ChatRooms.new()
	assert_ne(rooms.create(&"p0", "Desk", _ids(["p0"]), _five_players(), NOW).reason, "")


func test_an_invitee_not_in_the_match_is_refused() -> void:
	var rooms := ChatRooms.new()
	assert_ne(rooms.create(&"p0", "Desk", _ids(["p7"]), _five_players(), NOW).reason, "")


func test_a_desk_trader_cannot_be_invited() -> void:
	# Traders answer on the asker's own machine (D260), so a room has nobody to
	# answer for them. A trader is not a player in the match, and is refused.
	var rooms := ChatRooms.new()
	assert_ne(rooms.create(&"p0", "Desk", _ids(["value_1"]), _five_players(), NOW).reason, "")


func test_a_player_named_twice_is_refused() -> void:
	var rooms := ChatRooms.new()
	assert_ne(rooms.create(&"p0", "Desk", _ids(["p1", "p1"]), _five_players(), NOW).reason, "")


func test_a_player_may_run_max_owned_rooms_and_not_one_more() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	for index: int in ChatRooms.MAX_OWNED:
		assert_true(rooms.create(&"p0", "Room %d" % index, _ids([]), state, NOW + index * 5000).is_done())
	var one_more: ChatRooms.Change = rooms.create(&"p0", "One more", _ids([]), state, NOW + 20000)
	# The owned limit's own text, not just any refusal (docs/test-audit.md FN3).
	assert_string_contains(one_more.reason, "You run")
	assert_true(rooms.create(&"p1", "Somebody else's", _ids([]), state, NOW).is_done(), "the limit is per player")


func test_a_match_may_have_max_rooms_and_not_one_more() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	for index: int in ChatRooms.MAX_ROOMS:
		var creator: StringName = StringName("p%d" % (index % 5))
		assert_true(rooms.create(creator, "Room %d" % index, _ids([]), state, NOW).is_done())
	assert_eq(rooms.count(), ChatRooms.MAX_ROOMS)
	assert_string_contains(rooms.create(&"p4", "One more", _ids([]), state, NOW + 60000).reason, "This match has")


# ----------------------------------------------------------------- inviting

func test_the_creator_invites_and_the_player_joins_at_the_end() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	var change: ChatRooms.Change = rooms.invite(&"p0", room_id, &"p3", state, NOW)
	assert_true(change.is_done(), change.reason)
	assert_eq(rooms.room(room_id).members, _ids(["p0", "p1", "p2", "p3"]))
	assert_eq(change.events.size(), 2, "invited, then joined")
	assert_eq(change.events[0].kind, ChatRooms.EventKind.INVITED)
	assert_eq(change.events[0].actor_id, &"p0")
	assert_eq(change.events[0].target_id, &"p3")
	assert_eq(change.events[1].kind, ChatRooms.EventKind.JOINED)
	assert_eq(change.events[1].actor_id, &"p3")


func test_only_the_creator_invites() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	assert_ne(rooms.invite(&"p1", room_id, &"p3", state, NOW).reason, "", "a member who is not the creator")
	assert_ne(rooms.invite(&"p3", room_id, &"p4", state, NOW).reason, "", "somebody outside the room")
	assert_false(rooms.is_member(room_id, &"p3"))
	assert_false(rooms.is_member(room_id, &"p4"))


func test_inviting_a_member_or_a_stranger_is_refused() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	assert_ne(rooms.invite(&"p0", room_id, &"p1", state, NOW).reason, "", "already in it")
	assert_ne(rooms.invite(&"p0", room_id, &"p9", state, NOW).reason, "", "not in the match")
	assert_ne(rooms.invite(&"p0", room_id, &"value_1", state, NOW).reason, "", "a desk trader")
	assert_ne(rooms.invite(&"p0", &"#r99", &"p3", state, NOW).reason, "", "no such room")


# ----------------------------------------------------------------- removing

func test_the_creator_removes_a_member() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	var change: ChatRooms.Change = rooms.kick(&"p0", room_id, &"p1", NOW)
	assert_true(change.is_done(), change.reason)
	assert_eq(rooms.room(room_id).members, _ids(["p0", "p2"]))
	assert_eq(change.events[0].kind, ChatRooms.EventKind.REMOVED)
	assert_eq(change.events[0].target_id, &"p1")


func test_only_the_creator_removes() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	assert_ne(rooms.kick(&"p1", room_id, &"p2", NOW).reason, "")
	assert_ne(rooms.kick(&"p3", room_id, &"p2", NOW).reason, "", "somebody outside the room")
	assert_true(rooms.is_member(room_id, &"p2"))


func test_the_creator_cannot_be_removed() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	assert_ne(rooms.kick(&"p1", room_id, &"p0", NOW).reason, "", "by a member")
	assert_ne(rooms.kick(&"p0", room_id, &"p0", NOW).reason, "", "by themself: they leave instead")
	assert_eq(rooms.room(room_id).creator_id, &"p0")


func test_removing_somebody_not_in_the_room_is_refused() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	assert_ne(rooms.kick(&"p0", room_id, &"p3", NOW).reason, "")


# ------------------------------------------------------------------ leaving

func test_a_member_leaves() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	var change: ChatRooms.Change = rooms.leave(&"p2", room_id, NOW)
	assert_true(change.is_done(), change.reason)
	assert_eq(rooms.room(room_id).members, _ids(["p0", "p1"]))
	assert_eq(change.events.size(), 1)
	assert_eq(change.events[0].kind, ChatRooms.EventKind.LEFT)
	assert_false(change.dissolved)


func test_a_creator_leaving_hands_the_room_to_the_earliest_member() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = rooms.create(&"p0", "Desk", _ids(["p3", "p1"]), state, NOW).room_id
	var change: ChatRooms.Change = rooms.leave(&"p0", room_id, NOW)
	assert_eq(rooms.room(room_id).creator_id, &"p3", "joined before p1")
	assert_eq(change.events[1].kind, ChatRooms.EventKind.HANDED_OVER)
	assert_eq(change.events[1].target_id, &"p3")
	assert_true(rooms.invite(&"p3", room_id, &"p2", state, NOW).is_done(), "the new creator may invite")
	assert_ne(rooms.invite(&"p0", room_id, &"p4", state, NOW).reason, "", "the old one may not")


func test_the_hand_over_follows_join_order_not_id_order() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = rooms.create(&"p0", "Desk", _ids(["p2"]), state, NOW).room_id
	rooms.invite(&"p0", room_id, &"p1", state, NOW)
	rooms.leave(&"p0", room_id, NOW)
	assert_eq(rooms.room(room_id).creator_id, &"p2")


func test_the_last_member_leaving_ends_the_room() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	rooms.leave(&"p1", room_id, NOW)
	rooms.leave(&"p2", room_id, NOW)
	var change: ChatRooms.Change = rooms.leave(&"p0", room_id, NOW)
	assert_true(change.dissolved)
	assert_null(rooms.room(room_id))
	assert_eq(rooms.count(), 0)


func test_leaving_a_room_you_are_not_in_is_refused() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	assert_ne(rooms.leave(&"p3", room_id, NOW).reason, "")
	assert_ne(rooms.leave(&"p0", &"#r99", NOW).reason, "")


func test_leaving_frees_a_place_under_the_owned_limit() -> void:
	# Fills p0's limit first, so the create after leaving can only succeed if
	# leaving freed a place (docs/test-audit.md FN1). The first room has p1 in
	# it, so leaving hands it over rather than ending it. Creates are spaced
	# past the room-change limit.
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var first: StringName = rooms.create(&"p0", "Room 0", _ids(["p1"]), state, NOW).room_id
	for index: int in range(1, ChatRooms.MAX_OWNED):
		assert_true(rooms.create(&"p0", "Room %d" % index, _ids([]), state, NOW + index * 5000).is_done())
	var later: int = NOW + ChatRooms.MAX_OWNED * 5000
	assert_string_contains(rooms.create(&"p0", "Full", _ids([]), state, later).reason, "You run")
	assert_true(rooms.leave(&"p0", first, later + 5000).is_done())
	var after_leaving: ChatRooms.Change = rooms.create(&"p0", "Freed", _ids([]), state, later + 10000)
	assert_true(after_leaving.is_done(), after_leaving.reason)


# ------------------------------------------------------- the room-change limit

func test_the_sixth_change_in_ten_seconds_is_refused() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	rooms.invite(&"p0", room_id, &"p3", state, NOW + 1)
	rooms.kick(&"p0", room_id, &"p3", NOW + 2)
	rooms.invite(&"p0", room_id, &"p3", state, NOW + 3)
	rooms.kick(&"p0", room_id, &"p3", NOW + 4)
	var sixth: ChatRooms.Change = rooms.invite(&"p0", room_id, &"p3", state, NOW + 5)
	assert_string_contains(sixth.reason, "Too many room changes")
	assert_false(rooms.is_member(room_id, &"p3"))
	var later: ChatRooms.Change = rooms.invite(&"p0", room_id, &"p3", state, NOW + ChatRooms.CHANGE_WINDOW_MSEC)
	assert_true(later.is_done(), later.reason)


func test_a_refused_change_does_not_use_up_the_limit() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	for index: int in 10:
		rooms.create(&"p0", "", _ids([]), state, NOW)
	assert_true(rooms.create(&"p0", "Desk", _ids([]), state, NOW).is_done())


func test_the_limit_is_per_player() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	for index: int in 2:
		rooms.invite(&"p0", room_id, &"p3", state, NOW)
		rooms.kick(&"p0", room_id, &"p3", NOW)
	# p0's sixth change.
	assert_string_contains(rooms.invite(&"p0", room_id, &"p3", state, NOW).reason, "Too many room changes")
	assert_true(rooms.leave(&"p1", room_id, NOW).is_done(), "p1's first")


# -------------------------------------------------------------- reading rooms

func test_a_room_read_from_outside_is_a_copy() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	var copy: ChatRooms.Room = rooms.room(room_id)
	copy.members.append(&"p4")
	copy.creator_id = &"p4"
	assert_false(rooms.is_member(room_id, &"p4"))
	assert_eq(rooms.room(room_id).creator_id, &"p0")


func test_a_players_rooms_are_listed_oldest_first() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var first: StringName = rooms.create(&"p0", "A", _ids(["p1"]), state, NOW).room_id
	rooms.create(&"p2", "B", _ids([]), state, NOW)
	var third: StringName = rooms.create(&"p3", "C", _ids(["p1"]), state, NOW).room_id
	assert_eq(rooms.rooms_of(&"p1"), _ids([first, third]))
	assert_eq(rooms.rooms_of(&"p4"), _ids([]))


func test_clear_forgets_every_room() -> void:
	var rooms := ChatRooms.new()
	var room_id: StringName = _room_of_three(rooms, _five_players())
	rooms.clear()
	assert_eq(rooms.count(), 0)
	assert_false(rooms.is_member(room_id, &"p0"))


# ---------------------------------------------------- messages to a room

func test_a_member_may_send_to_the_room() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	assert_eq(MessageRules.why_not_relay(&"p1", room_id, state, rooms), "")


func test_somebody_outside_the_room_may_not_send_to_it() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	assert_ne(MessageRules.why_not_relay(&"p3", room_id, state, rooms), "")


func test_outside_a_room_looks_the_same_as_no_room() -> void:
	# So asking cannot tell a player which rooms exist.
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	assert_eq(
		MessageRules.why_not_relay(&"p3", room_id, state, rooms),
		MessageRules.why_not_relay(&"p3", &"#r99", state, rooms)
	)


func test_without_the_hosts_rooms_every_room_is_refused() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	assert_ne(MessageRules.why_not_relay(&"p1", room_id, state), "")


func test_a_removed_member_may_no_longer_send() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	var room_id: StringName = _room_of_three(rooms, state)
	rooms.kick(&"p0", room_id, &"p1", NOW)
	assert_ne(MessageRules.why_not_relay(&"p1", room_id, state, rooms), "")


# --------------------------------------------- putting a room back (migration)

func test_the_creator_puts_a_room_back_with_its_id() -> void:
	var rooms := ChatRooms.new()
	var change: ChatRooms.Change = rooms.restore(&"p1", &"#r4", "Desk", &"p1", _ids(["p1", "p2"]), &"p0", _five_players())
	assert_true(change.is_done(), change.reason)
	var room: ChatRooms.Room = rooms.room(&"#r4")
	assert_eq(room.creator_id, &"p1")
	assert_eq(room.members, _ids(["p1", "p2"]))
	assert_eq(change.events.size(), 0, "nothing happened in the room")


func test_a_room_the_departed_host_ran_passes_to_its_first_other_member() -> void:
	var rooms := ChatRooms.new()
	var members: Array[StringName] = _ids(["p0", "p3", "p1"])
	var state: GameState = _five_players()
	assert_ne(rooms.restore(&"p1", &"#r2", "Desk", &"p0", members, &"p0", state).reason, "", "not first")
	var change: ChatRooms.Change = rooms.restore(&"p3", &"#r2", "Desk", &"p0", members, &"p0", state)
	assert_true(change.is_done(), change.reason)
	assert_eq(rooms.room(&"#r2").creator_id, &"p3")
	assert_eq(rooms.room(&"#r2").members, members, "the departed host stays a member, away")


func test_only_the_creator_may_put_back_a_room_whose_creator_is_still_here() -> void:
	var rooms := ChatRooms.new()
	assert_ne(rooms.restore(&"p2", &"#r1", "Desk", &"p1", _ids(["p1", "p2"]), &"p0", _five_players()).reason, "")
	assert_null(rooms.room(&"#r1"))


func test_a_restore_is_refused_for_a_bad_room() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	assert_ne(rooms.restore(&"p1", &"#r1", "Desk", &"p1", _ids(["p2"]), &"", state).reason, "", "sender not in it")
	assert_ne(rooms.restore(&"p1", &"#x1", "Desk", &"p1", _ids(["p1"]), &"", state).reason, "", "not an id made here")
	assert_ne(rooms.restore(&"p1", &"#r01", "Desk", &"p1", _ids(["p1"]), &"", state).reason, "")
	assert_ne(rooms.restore(&"p1", &"#r1", "", &"p1", _ids(["p1"]), &"", state).reason, "", "no name")
	assert_ne(rooms.restore(&"p1", &"#r1", "Desk", &"p1", _ids(["p1", "p9"]), &"", state).reason, "", "a stranger")
	assert_ne(rooms.restore(&"p1", &"#r1", "Desk", &"p1", _ids(["p1", "p1"]), &"", state).reason, "", "twice")
	assert_ne(rooms.restore(&"p1", &"#r1", "Desk", &"", _ids(["p1"]), &"", state).reason, "", "no creator, nobody departed")
	assert_eq(rooms.count(), 0)


func test_the_first_restore_of_an_id_wins() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	assert_true(rooms.restore(&"p1", &"#r3", "Desk", &"p1", _ids(["p1", "p2"]), &"", state).is_done())
	assert_ne(rooms.restore(&"p1", &"#r3", "Other", &"p1", _ids(["p1", "p4"]), &"", state).reason, "")
	assert_eq(rooms.room(&"#r3").name, "Desk")


func test_new_rooms_are_numbered_past_a_restored_one() -> void:
	var rooms := ChatRooms.new()
	var state: GameState = _five_players()
	rooms.restore(&"p1", &"#r7", "Desk", &"p1", _ids(["p1"]), &"", state)
	assert_eq(rooms.create(&"p2", "New", _ids([]), state, NOW).room_id, &"#r8")


func test_the_name_check_is_the_one_create_uses() -> void:
	assert_eq(ChatRooms.why_not_name("Desk"), "")
	assert_ne(ChatRooms.why_not_name(""), "")
	assert_ne(ChatRooms.why_not_name("x".repeat(ChatRooms.MAX_NAME_LENGTH + 1)), "")


# ------------------------------------------------------- the book's copy of rooms

func _room(room_id: StringName, creator_id: StringName, members: Array[StringName]) -> ChatRooms.Room:
	var room := ChatRooms.Room.new()
	room.id = room_id
	room.name = "Desk"
	room.creator_id = creator_id
	room.members = members
	return room


func test_the_book_files_a_room_message_under_the_room() -> void:
	var book := MessageBook.new()
	book.set_room(_room(&"#r1", &"p0", _ids(["p0", "p1"])))
	book.record_received(&"p0", "hi room", &"#r1")
	assert_eq(book.lines(&"#r1").size(), 1)
	assert_eq(book.unread_from(&"#r1"), 1)
	assert_eq(book.lines(&"p0").size(), 0)


func test_the_book_drops_a_room_message_from_outside_the_room_or_for_no_room() -> void:
	var book := MessageBook.new()
	book.set_room(_room(&"#r1", &"p0", _ids(["p0", "p1"])))
	book.record_received(&"p2", "not a member", &"#r1")
	book.record_received(&"p0", "no such room", &"#r9")
	book.record_received(&"p0", "nonsense", &"p3")
	assert_false(book.has_unread())


func test_a_blocked_player_is_dropped_in_a_room_too() -> void:
	var book := MessageBook.new()
	book.set_room(_room(&"#r1", &"p0", _ids(["p0", "p1"])))
	book.set_blocked(&"p0", true)
	book.record_received(&"p0", "blocked", &"#r1")
	assert_eq(book.lines(&"#r1").size(), 0)


func test_forgetting_a_room_forgets_its_conversation() -> void:
	var book := MessageBook.new()
	book.set_room(_room(&"#r1", &"p0", _ids(["p0", "p1"])))
	book.record_received(&"p0", "hi", &"#r1")
	book.forget_room(&"#r1")
	assert_null(book.room(&"#r1"))
	assert_eq(book.lines(&"#r1").size(), 0)
	assert_false(book.has_unread())


func test_an_event_is_a_line_with_no_text_and_unread_unless_your_own() -> void:
	var book := MessageBook.new()
	book.set_room(_room(&"#r1", &"p0", _ids(["p0", "p1"])))
	book.record_event(&"#r1", ChatRooms.Event.new(ChatRooms.EventKind.LEFT, &"p0"), true)
	assert_eq(book.unread_from(&"#r1"), 0)
	book.record_event(&"#r1", ChatRooms.Event.new(ChatRooms.EventKind.JOINED, &"p2"), false)
	assert_eq(book.unread_from(&"#r1"), 1)
	var line: MessageBook.Line = book.lines(&"#r1")[1]
	assert_eq(line.event.kind, ChatRooms.EventKind.JOINED)
	assert_eq(line.text, "")
	book.record_event(&"#r9", ChatRooms.Event.new(ChatRooms.EventKind.JOINED, &"p2"), false)
	assert_eq(book.lines(&"#r9").size(), 0, "not for a room the book does not hold")


func test_the_books_copy_cannot_be_changed_from_outside() -> void:
	var book := MessageBook.new()
	var room: ChatRooms.Room = _room(&"#r1", &"p0", _ids(["p0", "p1"]))
	book.set_room(room)
	room.members.append(&"p4")
	book.room(&"#r1").members.append(&"p3")
	assert_eq(book.room(&"#r1").members, _ids(["p0", "p1"]))


func test_clearing_the_book_forgets_its_rooms() -> void:
	var book := MessageBook.new()
	book.set_room(_room(&"#r1", &"p0", _ids(["p0", "p1"])))
	book.clear()
	assert_eq(book.room_ids().size(), 0)


func test_offline_there_are_no_rooms() -> void:
	var session: LocalSession = autofree(LocalSession.new())
	assert_ne(session.create_room("Desk", _ids([])), "")
	assert_ne(session.leave_room(&"#r1"), "")
