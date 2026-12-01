class_name MessageBook
extends RefCounted
## This machine's private messages: one conversation per other player, plus
## notes to yourself, and which conversations have unread lines.
##
## **Held only here, in memory.** Nothing in it is sent anywhere, saved to
## disk, or part of the match. Each player's machine keeps its own. A host
## migration hands this machine's book to its next session (D197); a player who
## rejoins starts with an empty one. That is a known limit, not a fault
## (decisions.md D192).
##
## A conversation is keyed by **the other player's id**: what you sent to Ann
## and what Ann sent you are one list, in order. Your notes are keyed by your
## own id, and the ALL PLAYERS room by `MessageRules.ALL_PLAYERS` (D195).
## A chat room's conversation is keyed by its room id (`#r1`, D279).
##
## **Its copy of each chat room this player is in** sits here too: name,
## creator and members, as the host last sent them. The host's `ChatRooms` is
## the record; this copy is what the screen draws and what lets a member put
## the room back on a new host after a migration. A room's conversation also
## holds its event lines ("Ann invited Bob."), as lines with an `event` and no
## text.
##
## **Blocking lives here, and only here** (D196). A blocked player's messages
## are dropped on arrival, in private chats and in the room alike. Nobody else
## is told - not the host, not the blocked player - so there is nothing to
## sync and nothing that could tell them. It lasts as long as the book.


## A line was added, a player was blocked or unblocked, a desk trader started
## or stopped typing, a chat room arrived, changed or went, or the book was cleared. Marking a conversation read does not fire it: that is the reader's
## own act, and the reader redraws.
signal changed


## Oldest lines are dropped beyond this, per conversation, so a long match
## cannot grow the book without bound.
const MAX_LINES: int = 200


## One line of a conversation: who wrote it, and what they wrote. In a chat
## room, a line can instead be something that happened (`event`), written by
## the host and not by any player; its `from_id` is empty and it has no text.
class Line:
	extends RefCounted
	var from_id: StringName
	var text: String
	var event: ChatRooms.Event = null

	func _init(writer_id: StringName, body: String) -> void:
		from_id = writer_id
		text = body


var _chats: Dictionary[StringName, Array] = {}
var _unread: Dictionary[StringName, int] = {}
var _blocked: Dictionary[StringName, bool] = {}
## Replies a desk trader is still "typing", by trader (D262). A count, because
## a second message can be sent before the first is answered.
var _typing: Dictionary[StringName, int] = {}
## This player's copy of each chat room they are in, by room id (D279).
var _rooms: Dictionary[StringName, ChatRooms.Room] = {}


## Something this machine's player wrote to `recipient_id` - or a note, when
## `recipient_id` is `writer_id`. Never unread.
func record_sent(writer_id: StringName, recipient_id: StringName, text: String) -> void:
	_append(recipient_id, Line.new(writer_id, text))
	changed.emit()


## A message from `sender_id`, as it arrived. `chat_id` is where it was
## sent: empty for this player alone, `MessageRules.ALL_PLAYERS` for that
## room, or a chat room's id. Cleaned again here: the host cleans first, and
## this is the second check before anything is shown. Dropped, without a
## trace, when the sender is blocked; dropped too when it names a chat room
## this book does not hold with the sender in it, or anything else.
func record_received(sender_id: StringName, raw: String, chat_id: StringName = &"") -> void:
	if is_blocked(sender_id):
		return
	var text: String = MessageRules.clean(raw)
	if text.is_empty():
		return
	if chat_id.is_empty():
		chat_id = sender_id
	elif ChatRooms.is_room_id(chat_id):
		if not is_room_member(chat_id, sender_id):
			return
	elif chat_id != MessageRules.ALL_PLAYERS:
		return
	_append(chat_id, Line.new(sender_id, text))
	_unread[chat_id] = _unread.get(chat_id, 0) + 1
	changed.emit()


## Blocks or unblocks `player_id`. Blocking also marks their chat read, so
## nothing from them is left lighting a dot. What they already said stays.
func set_blocked(player_id: StringName, blocked: bool) -> void:
	if blocked:
		_blocked[player_id] = true
		_unread.erase(player_id)
	else:
		_blocked.erase(player_id)
	changed.emit()


func is_blocked(player_id: StringName) -> bool:
	return _blocked.get(player_id, false)


## The conversation with `other_id`, oldest first.
func lines(other_id: StringName) -> Array[Line]:
	var found: Array[Line] = []
	found.assign(_chats.get(other_id, []))
	return found


## How many lines from `other_id` have not been seen.
func unread_from(other_id: StringName) -> int:
	return _unread.get(other_id, 0)


## Whether any conversation has an unread line.
func has_unread() -> bool:
	for other_id: StringName in _unread:
		if _unread[other_id] > 0:
			return true
	return false


## Marks the conversation with `other_id` as seen. Returns whether anything
## was unread.
func mark_read(other_id: StringName) -> bool:
	var had_unread: bool = _unread.get(other_id, 0) > 0
	_unread.erase(other_id)
	return had_unread


## A desk trader started (`typing`) or finished one reply to this player.
func set_typing(trader_id: StringName, typing: bool) -> void:
	var count: int = _typing.get(trader_id, 0)
	if typing:
		count += 1
	else:
		count -= 1
	if count > 0:
		_typing[trader_id] = count
	else:
		_typing.erase(trader_id)
	changed.emit()


## Whether `other_id` is a desk trader with a reply on its way.
func is_typing(other_id: StringName) -> bool:
	return _typing.has(other_id)


## Forgets every reply on its way, for a book whose session is gone and so
## will never deliver them (D197, D262).
func clear_typing() -> void:
	if _typing.is_empty():
		return
	_typing.clear()
	changed.emit()


## Takes the host's word for a chat room this player is in: a new room, or
## its name, creator or members changing. Kept as a copy.
func set_room(room: ChatRooms.Room) -> void:
	_rooms[room.id] = room.copy()
	changed.emit()


## Forgets a chat room this player has left or was taken out of, with its
## conversation: they are no longer in it, and its pane closes.
func forget_room(room_id: StringName) -> void:
	if not _rooms.has(room_id):
		return
	_rooms.erase(room_id)
	_chats.erase(room_id)
	_unread.erase(room_id)
	changed.emit()


## Something that happened in a chat room, as a line of its conversation.
## Unread unless this player did it (`by_me`). Ignored for a room this book
## does not hold.
func record_event(room_id: StringName, event: ChatRooms.Event, by_me: bool) -> void:
	if not _rooms.has(room_id):
		return
	var line := Line.new(&"", "")
	line.event = event
	_append(room_id, line)
	if not by_me:
		_unread[room_id] = _unread.get(room_id, 0) + 1
	changed.emit()


## A copy of this player's record of a chat room, or null.
func room(room_id: StringName) -> ChatRooms.Room:
	var found: ChatRooms.Room = _rooms.get(room_id, null)
	if found == null:
		return null
	return found.copy()


## The chat rooms this player is in, in the order they arrived.
func room_ids() -> Array[StringName]:
	var found: Array[StringName] = []
	found.assign(_rooms.keys())
	return found


## Whether this book's copy has `player_id` in the chat room.
func is_room_member(room_id: StringName, player_id: StringName) -> bool:
	var found: ChatRooms.Room = _rooms.get(room_id, null)
	return found != null and found.members.has(player_id)


## Forgets everything. A rematch starts a new book, because its seats need not
## be the same people as the last match's.
func clear() -> void:
	_chats.clear()
	_unread.clear()
	_blocked.clear()
	_typing.clear()
	_rooms.clear()
	changed.emit()


func _append(other_id: StringName, line: Line) -> void:
	if not _chats.has(other_id):
		_chats[other_id] = []
	var chat: Array = _chats[other_id]
	chat.append(line)
	while chat.size() > MAX_LINES:
		chat.pop_front()
