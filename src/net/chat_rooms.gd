class_name ChatRooms
extends RefCounted
## Named chat rooms: who is in each, who runs it, and every rule about changing
## that (docs/messages-chatrooms-plan.md part 2, decisions.md D279).
##
## **The host holds the rooms.** A room is a chat with a chosen set of players,
## more than a private chat and less than ALL PLAYERS. Unlike ALL PLAYERS it has
## state - a name, a creator, a member list - and in a host-authoritative game
## the host is who keeps it. Every change is a request from a player, checked
## here exactly as the host checks a trade: the caller passes the player id it
## worked out from the peer (D45), never one from the packet.
##
## **Like messages, rooms are not part of the game.** They are never in
## `GameState`, never touch the seeded random stream, and never travel in a
## snapshot. `GameState` is only read, to know who is in the match.
##
## **The permission rule** is the plan's option 1: the creator invites and
## kicks, and nobody else does. Everybody may leave. When the creator leaves,
## the member who joined earliest runs the room; when the last member leaves,
## the room is gone.
##
## Every change answers with a `Change`: why it was refused, or what happened -
## the room's id and the plain events ("Ann invited Bob.", "Bob has joined.") the room shows. Holds
## no node and knows no screen or network.


## What happened to a room, for the faint line its members see.
enum EventKind {
	CREATED,      ## `actor` made the room.
	INVITED,      ## `actor` (the creator) invited `target`.
	JOINED,       ## `actor` is in the room now: after INVITED, or at its creation.
	REMOVED,      ## `actor` (the creator) took `target` out.
	LEFT,         ## `actor` left.
	HANDED_OVER,  ## `target` is the Admin now, because its creator left.
}


## Every room id starts with this. No player id ("p0" to "p9"), the ALL
## PLAYERS room ("*all") or a desk trader's id does, so a room can never be
## mistaken for any of them.
const ROOM_PREFIX: String = "#"

## Longest room name, in characters, after `MessageRules.clean`. Matches the
## lobby's name box; the chat's bar scrolls whatever does not fit.
const MAX_NAME_LENGTH: int = 24

## How many rooms one player may run at once, so nobody fills everybody's
## list. The owner's number (D286).
const MAX_OWNED: int = 10

## How many rooms a match may have. Above MAX_OWNED, or one player could use
## up the match's rooms on their own (D286); the list on the right scrolls.
const MAX_ROOMS: int = 20

## Room changes (create, invite, kick, leave) per player per window, separate
## from the message limit, so adding and removing cannot be used as spam.
const CHANGE_LIMIT: int = 5

## The room-change limit's window, in milliseconds.
const CHANGE_WINDOW_MSEC: int = 10000


## One room. `members` is in the order they joined, the creator first when the
## room is made; that order decides who runs it when the creator leaves.
class Room:
	extends RefCounted

	var id: StringName = &""
	var name: String = ""
	var creator_id: StringName = &""
	var members: Array[StringName] = []

	func copy() -> Room:
		var twin: Room = Room.new()
		twin.id = id
		twin.name = name
		twin.creator_id = creator_id
		twin.members = members.duplicate()
		return twin


## One thing that happened, for a line in the room.
class Event:
	extends RefCounted

	var kind: EventKind = EventKind.CREATED
	var actor_id: StringName = &""
	var target_id: StringName = &""

	func _init(event_kind: EventKind, actor: StringName, target: StringName = &"") -> void:
		kind = event_kind
		actor_id = actor
		target_id = target


## The answer to a request. `reason` empty means it was done.
class Change:
	extends RefCounted

	## Why the request was refused, or empty when it was done.
	var reason: String = ""
	## The room the request was about; for a create, the new room's id.
	var room_id: StringName = &""
	## What happened, in order, for the room's members to see.
	var events: Array[Event] = []
	## Whether the room is gone, because its last member left.
	var dissolved: bool = false

	func is_done() -> bool:
		return reason.is_empty()


var _rooms: Dictionary[StringName, Room] = {}
## Counts up and is never reused, so an id always means the same room.
var _next_number: int = 1
var _change_limit: MessageLimiter = MessageLimiter.new(CHANGE_LIMIT, CHANGE_WINDOW_MSEC)


## Whether `other_id` is shaped like a room's id. Says nothing about whether
## that room exists.
static func is_room_id(other_id: StringName) -> bool:
	return String(other_id).begins_with(ROOM_PREFIX)


## Why `raw` cannot be a room's name, or an empty string. The same check the
## host makes, so a player's own machine can say so before asking.
static func why_not_name(raw: String) -> String:
	var name: String = MessageRules.clean(raw)
	if name.is_empty():
		return "A room needs a name."
	if name.length() > MAX_NAME_LENGTH:
		return "A room's name is at most %d characters." % MAX_NAME_LENGTH
	return ""


## Makes a room called `raw_name`, run by `creator_id`, holding the creator and
## `invitee_ids`. The invitees may be away; they must be players in `state`,
## not the creator and not named twice. A room of the creator alone is allowed.
func create(
	creator_id: StringName, raw_name: String, invitee_ids: Array[StringName],
	state: GameState, now_msec: int
) -> Change:
	var change := Change.new()
	change.reason = _why_not_create(creator_id, raw_name, invitee_ids, state)
	if change.reason.is_empty() and not _change_limit.allow(creator_id, now_msec):
		change.reason = "Too many room changes. Wait a few seconds."
	if not change.is_done():
		return change
	var room := Room.new()
	room.id = StringName("%sr%d" % [ROOM_PREFIX, _next_number])
	_next_number += 1
	room.name = MessageRules.clean(raw_name)
	room.creator_id = creator_id
	room.members.append(creator_id)
	room.members.append_array(invitee_ids)
	_rooms[room.id] = room
	change.room_id = room.id
	change.events.append(Event.new(EventKind.CREATED, creator_id))
	for invitee_id: StringName in invitee_ids:
		change.events.append(Event.new(EventKind.JOINED, invitee_id))
	return change


## Puts `player_id` in the room. Only its creator may.
func invite(
	sender_id: StringName, room_id: StringName, player_id: StringName,
	state: GameState, now_msec: int
) -> Change:
	var change := Change.new()
	change.room_id = room_id
	change.reason = _why_not_invite(sender_id, room_id, player_id, state)
	if change.reason.is_empty() and not _change_limit.allow(sender_id, now_msec):
		change.reason = "Too many room changes. Wait a few seconds."
	if not change.is_done():
		return change
	_rooms[room_id].members.append(player_id)
	change.events.append(Event.new(EventKind.INVITED, sender_id, player_id))
	change.events.append(Event.new(EventKind.JOINED, player_id))
	return change


## Takes `player_id` out of the room. Only its creator may, and never
## themself: the creator leaves instead.
func kick(sender_id: StringName, room_id: StringName, player_id: StringName, now_msec: int) -> Change:
	var change := Change.new()
	change.room_id = room_id
	change.reason = _why_not_kick(sender_id, room_id, player_id)
	if change.reason.is_empty() and not _change_limit.allow(sender_id, now_msec):
		change.reason = "Too many room changes. Wait a few seconds."
	if not change.is_done():
		return change
	_rooms[room_id].members.erase(player_id)
	change.events.append(Event.new(EventKind.REMOVED, sender_id, player_id))
	return change


## Takes `sender_id` out of the room. Anybody in it may. A creator leaving
## hands the room to the member who joined earliest; the last member leaving
## ends it.
func leave(sender_id: StringName, room_id: StringName, now_msec: int) -> Change:
	var change := Change.new()
	change.room_id = room_id
	if not is_member(room_id, sender_id):
		change.reason = "You are not in that room."
	elif not _change_limit.allow(sender_id, now_msec):
		change.reason = "Too many room changes. Wait a few seconds."
	if not change.is_done():
		return change
	var room: Room = _rooms[room_id]
	room.members.erase(sender_id)
	change.events.append(Event.new(EventKind.LEFT, sender_id))
	if room.members.is_empty():
		_rooms.erase(room_id)
		change.dissolved = true
	elif room.creator_id == sender_id:
		room.creator_id = room.members[0]
		change.events.append(Event.new(EventKind.HANDED_OVER, sender_id, room.creator_id))
	return change


## Puts a room back on a new host after a migration (plan 3.5): the old host's
## rooms went with it, and every member still holds a copy. `sender_id` is the
## member sending theirs, worked out from the peer as always.
##
## **Only the room's creator may put it back**, or, when the creator was the
## host who left (`departed_host_id`), the first other member in its list, who
## then runs it. Anything a restore can do, a create and invites could have
## done, so a member who reorders the list to be first gains nothing they
## could not have had. The first restore of an id wins; later ones are refused.
##
## Keeps the room's id, so every member's conversation still matches it, and
## new rooms are numbered past it. Not rate limited: a returning creator may
## have several rooms to put back at once, and each success uses up one of the
## match's MAX_ROOMS. Reports no events: nothing happened in the room.
func restore(
	sender_id: StringName, room_id: StringName, raw_name: String,
	creator_id: StringName, member_ids: Array[StringName],
	departed_host_id: StringName, state: GameState
) -> Change:
	var change := Change.new()
	change.room_id = room_id
	change.reason = _why_not_restore(sender_id, room_id, raw_name, creator_id, member_ids, departed_host_id, state)
	if not change.is_done():
		return change
	var room := Room.new()
	room.id = room_id
	room.name = MessageRules.clean(raw_name)
	room.creator_id = sender_id
	room.members = member_ids.duplicate()
	_rooms[room_id] = room
	_next_number = maxi(_next_number, _number_of(room_id) + 1)
	return change


## Whether `player_id` is in the room. False for a room that does not exist.
func is_member(room_id: StringName, player_id: StringName) -> bool:
	var room: Room = _rooms.get(room_id, null)
	return room != null and room.members.has(player_id)


## A copy of the room, or null when there is no such room. A copy, so nothing
## outside can change a room without going through the rules.
func room(room_id: StringName) -> Room:
	var found: Room = _rooms.get(room_id, null)
	if found == null:
		return null
	return found.copy()


## The ids of every room `player_id` is in, oldest first.
func rooms_of(player_id: StringName) -> Array[StringName]:
	var found: Array[StringName] = []
	for room_id: StringName in _rooms:
		if _rooms[room_id].members.has(player_id):
			found.append(room_id)
	return found


## How many rooms there are.
func count() -> int:
	return _rooms.size()


## Forgets every room, for a rematch (rooms go with the message book, D192).
func clear() -> void:
	_rooms.clear()


## Whether this id is a person in the match. A bot reads no messages, so it
## has no place in a room (D464).
static func _is_person(state: GameState, player_id: StringName) -> bool:
	var player: PlayerState = state.player_by_id(player_id)
	return player != null and not player.is_bot


func _why_not_create(
	creator_id: StringName, raw_name: String, invitee_ids: Array[StringName], state: GameState
) -> String:
	if state == null:
		return "No game in progress."
	if creator_id.is_empty() or state.player_by_id(creator_id) == null:
		return "Unknown player."
	var naming: String = why_not_name(raw_name)
	if not naming.is_empty():
		return naming
	for invitee_id: StringName in invitee_ids:
		if invitee_id == creator_id:
			return "You are in the room already."
		if not _is_person(state, invitee_id):
			return "Only players can be invited."
		if invitee_ids.count(invitee_id) > 1:
			return "A player is named twice."
	if _rooms.size() >= MAX_ROOMS:
		return "This match has %d rooms already." % MAX_ROOMS
	if _owned_by(creator_id) >= MAX_OWNED:
		return "You run %d rooms already." % MAX_OWNED
	return ""


func _why_not_invite(
	sender_id: StringName, room_id: StringName, player_id: StringName, state: GameState
) -> String:
	var room: Room = _rooms.get(room_id, null)
	if room == null or not room.members.has(sender_id):
		return "You are not in that room."
	if room.creator_id != sender_id:
		return "Only the room's creator can invite."
	if state == null or not _is_person(state, player_id):
		return "Only players can be invited."
	if room.members.has(player_id):
		return "They are in the room already."
	return ""


func _why_not_kick(sender_id: StringName, room_id: StringName, player_id: StringName) -> String:
	var room: Room = _rooms.get(room_id, null)
	if room == null or not room.members.has(sender_id):
		return "You are not in that room."
	if room.creator_id != sender_id:
		return "Only the room's creator can remove a player."
	if player_id == sender_id:
		return "Leave the room instead."
	if not room.members.has(player_id):
		return "They are not in the room."
	return ""


func _why_not_restore(
	sender_id: StringName, room_id: StringName, raw_name: String,
	creator_id: StringName, member_ids: Array[StringName],
	departed_host_id: StringName, state: GameState
) -> String:
	if state == null or state.player_by_id(sender_id) == null:
		return "Unknown player."
	if _number_of(room_id) < 1:
		return "Not a room."
	if _rooms.has(room_id):
		return "That room is back already."
	if not member_ids.has(sender_id):
		return "You are not in that room."
	if creator_id != sender_id:
		if creator_id.is_empty() or creator_id != departed_host_id:
			return "Only the room's creator can put it back."
		if _first_member_besides(member_ids, departed_host_id) != sender_id:
			return "Another member puts this room back."
	var naming: String = why_not_name(raw_name)
	if not naming.is_empty():
		return naming
	for member_id: StringName in member_ids:
		if not _is_person(state, member_id):
			return "Only players can be in a room."
		if member_ids.count(member_id) > 1:
			return "A player is named twice."
	if _rooms.size() >= MAX_ROOMS:
		return "This match has %d rooms already." % MAX_ROOMS
	return ""


static func _first_member_besides(member_ids: Array[StringName], left_out: StringName) -> StringName:
	for member_id: StringName in member_ids:
		if member_id != left_out:
			return member_id
	return &""


## The number in a room id made here ("#r12" is 12), or -1 for anything else.
static func _number_of(room_id: StringName) -> int:
	var text: String = String(room_id)
	var prefix: String = ROOM_PREFIX + "r"
	if text.length() > MessageRules.MAX_ID_LENGTH or not text.begins_with(prefix):
		return -1
	var digits: String = text.substr(prefix.length())
	if digits.is_empty() or not digits.is_valid_int() or digits.begins_with("0") or digits.begins_with("-") or digits.begins_with("+"):
		return -1
	return digits.to_int()


func _owned_by(player_id: StringName) -> int:
	var owned: int = 0
	for room_id: StringName in _rooms:
		if _rooms[room_id].creator_id == player_id:
			owned += 1
	return owned
