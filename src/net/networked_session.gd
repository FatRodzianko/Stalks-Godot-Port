class_name NetworkedSession
extends GameSession
## The wire. Declares every RPC the game uses, for both sides, in one place.
##
## **Why both sides share one script.** Godot routes an RPC by node path and
## method name: a call made on the host's `Session` node runs the method of that
## name on the client's `Session` node. So the two ends must agree exactly on the
## set of remote methods and their modes. Declaring them once here, and having
## HostSession and ClientSession override ordinary (non-`@rpc`) handlers instead,
## makes that agreement structural rather than something to keep in step by hand.
## See docs/decisions.md D44.
##
## **The node must be named the same on both sides** for the same reason — hence
## NODE_NAME, which both factories apply. The spike that established this is
## recorded in docs/architecture.md §5.2.
##
## **Every client-to-host RPC is `any_peer` and carries no player id.** Who is
## acting is derived from the sender's peer id, which a client cannot forge. A
## client therefore has no way to even express "act as somebody else" — the
## strongest form of the authority check, because it removes the attack rather
## than validating against it. See docs/decisions.md D45.


## Both ends must mount the session node under this name. See the class docs.
const NODE_NAME: StringName = &"Session"

## Ten players maximum, so nine clients plus the host. See docs/game-rules.md §2.
const MAX_CLIENTS: int = 9


## The peer id that is always the host in Godot's multiplayer.
const HOST_PEER_ID: int = 1


# ------------------------------------------------------- client → host (requests)
#
# Mode is stated explicitly on every one of these, never left to a default.
# Economy traffic is `reliable`: losing a buy is not acceptable.

## Sent by a client immediately on connecting, carrying the name the player
## typed and, over Steam, the account it belongs to. The host assigns the slot.
##
## A slot is created when this arrives rather than when the socket connects, so
## that a player appears in the lobby already named instead of flickering through
## a placeholder.
##
## **`steam_id` is 0 for anyone not playing through Steam**, which is every
## direct connection. It is used for one thing — fetching an avatar for the
## lobby list (audit 17.7) — and no rule may branch on it.
##
## **The client states its own Steam ID rather than the host deriving it.** The
## host could ask the peer, but only when the transport happens to be Steam,
## and this has to work the same way over a direct connection where the answer
## is simply 0. A client could lie about it; the worst that buys is somebody
## else's avatar beside your name, which is not worth a round of validation.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_introduce(player_name: String, steam_id: int = 0) -> void:
	_on_introduced(_sender(), player_name, steam_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_buy(stalk_id: String, shares: int) -> void:
	_on_buy_requested(_sender(), StringName(stalk_id), shares, false)


## A BUY with the sender's Buy on margin switch on (D268). Its own RPC rather
## than a flag on `_rpc_buy`, so the base game's BUY is the bytes it always was.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_buy_on_margin(stalk_id: String, shares: int) -> void:
	_on_buy_requested(_sender(), StringName(stalk_id), shares, true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_sell(stalk_id: String, shares: int) -> void:
	_on_sell_requested(_sender(), StringName(stalk_id), shares)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_take_loan(amount: int) -> void:
	_on_loan_requested(_sender(), amount)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pay_loan(amount: int) -> void:
	_on_payment_requested(_sender(), amount)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_margin_borrow(amount: int) -> void:
	_on_margin_borrow_requested(_sender(), amount)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_margin_repay(amount: int) -> void:
	_on_margin_repay_requested(_sender(), amount)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_ready(is_ready: bool) -> void:
	_on_ready_requested(_sender(), is_ready)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ask_yeehaw() -> void:
	_on_yeehaw_asked(_sender())


## No arguments at all: the giver is the sender and the receiver is whoever is
## asking, so there is nothing for a client to put in this packet.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_give_yeehaw() -> void:
	_on_yeehaw_offered(_sender())


## "I would like another game." Advisory and nothing more: it puts the asker's
## name on the host's result screen and gates nothing. Only the host can start a
## rematch, because only the host can reopen the lobby.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_ask_for_rematch() -> void:
	_on_rematch_asked(_sender())


## "I would like to play this match on." The twin of `_rpc_ask_for_rematch`:
## advisory, no arguments, and it gates nothing. Only the host can play a match
## on. See docs/decisions.md D332.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_ask_to_play_on() -> void:
	_on_play_on_asked(_sender())


## "Put me in the rematch." Sent after the host has offered one.
##
## **Deliberately not a second `_rpc_introduce`.** Reusing that would get the
## seating and the Steam ID for free, but it carries a name — and the lobby is
## not a place to change your name (`HostSession._on_introduced`). After the
## reset the duplicate guard there no longer applies, so a second introduction
## would be honoured with whatever name it carried. This one cannot say
## anything. The host already knows who this peer is, from the finished match.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_want_rematch() -> void:
	_on_rematch_wanted(_sender())


## A private message for `recipient_id` (decisions.md D192). Carries no
## sender: the host takes that from the peer id, so a client cannot write as
## somebody else.
##
## **Only the host relays.** With Godot's default server relay a client can
## address an RPC to another client, so the check is here rather than left to
## the client's handler being empty.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_send_message(recipient_id: String, text: String) -> void:
	if not multiplayer.is_server():
		return
	if recipient_id.length() > MessageRules.MAX_ID_LENGTH:
		return
	_on_message_sent(_sender(), StringName(recipient_id), text)


# Chat rooms (decisions.md D279). Every one carries no sender, checks it is
# running on the host first, and refuses an id longer than any id can be
# before anything is looked up. The rules are in `ChatRooms`.

## "Make a room called `room_name` with me and these players in it."
@rpc("any_peer", "call_remote", "reliable")
func _rpc_create_room(room_name: String, invitee_ids: PackedStringArray) -> void:
	if not multiplayer.is_server():
		return
	var invitees: Array[StringName] = _short_ids(invitee_ids)
	if invitees.size() != invitee_ids.size():
		return
	_on_room_create_requested(_sender(), room_name, invitees)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_invite_to_room(room_id: String, player_id: String) -> void:
	if not multiplayer.is_server() or _short_ids([room_id, player_id]).size() != 2:
		return
	_on_room_invite_requested(_sender(), StringName(room_id), StringName(player_id))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_kick_from_room(room_id: String, player_id: String) -> void:
	if not multiplayer.is_server() or _short_ids([room_id, player_id]).size() != 2:
		return
	_on_room_kick_requested(_sender(), StringName(room_id), StringName(player_id))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_leave_room(room_id: String) -> void:
	if not multiplayer.is_server() or room_id.length() > MessageRules.MAX_ID_LENGTH:
		return
	_on_room_leave_requested(_sender(), StringName(room_id))


## "Put this room back": a member's copy, sent to a new host after a
## migration, which lost the old host's rooms (`ChatRooms.restore`).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_restore_room(
	room_id: String, room_name: String, creator_id: String, member_ids: PackedStringArray
) -> void:
	if not multiplayer.is_server():
		return
	if _short_ids([room_id, creator_id]).size() != 2:
		return
	var members: Array[StringName] = _short_ids(member_ids)
	if members.size() != member_ids.size():
		return
	_on_room_restore_requested(_sender(), StringName(room_id), room_name, StringName(creator_id), members)


# The shared music player (docs/music-player-plan.md §5, D290). One request
# for every control: `kind` is a `GameSession.MusicRequest`, `track_id` is for
# SELECT and MOVE, `value` is MOVE's index or SHUFFLE's on (1) and off (0).

@rpc("any_peer", "call_remote", "reliable")
func _rpc_music_request(kind: int, track_id: String, value: int) -> void:
	if not multiplayer.is_server():
		return
	if track_id.length() > SoundtrackCatalog.MAX_ID_LENGTH:
		return
	_on_music_requested(_sender(), kind, StringName(track_id), value)


# ------------------------------------------------------- host → client (results)

## `history_data` is every year resolved before this player arrived. Empty for
## somebody who was there from the start, and the whole match for a player
## rejoining or reconnecting after a migration. See docs/decisions.md D118.
@rpc("authority", "call_remote", "reliable")
func _rpc_welcome(player_id: String, state_data: Dictionary, history_data: Array) -> void:
	_on_welcomed(StringName(player_id), state_data, history_data)


## The host closed the lobby. A client's screen host swaps the lobby for the
## playing screen on this.
@rpc("authority", "call_remote", "reliable")
func _rpc_match_started() -> void:
	_on_match_start_pushed()


## The host refused the connection — the match is full, or already under way.
## Sent before the peer is disconnected so the player gets a reason rather than a
## silent failure.
@rpc("authority", "call_remote", "reliable")
func _rpc_turned_away(reason: String) -> void:
	_on_turned_away(reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_state(state_data: Dictionary, changed_player_id: String) -> void:
	_on_state_pushed(state_data, StringName(changed_player_id))


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	_on_rejection_pushed(reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_year(result_data: Dictionary, state_data: Dictionary) -> void:
	_on_year_pushed(result_data, state_data)


@rpc("authority", "call_remote", "reliable")
func _rpc_ready_changed(player_id: String, is_ready: bool) -> void:
	_on_ready_pushed(StringName(player_id), is_ready)


@rpc("authority", "call_remote", "reliable")
func _rpc_yeehaw_asked(player_id: String) -> void:
	_on_yeehaw_ask_pushed(StringName(player_id))


@rpc("authority", "call_remote", "reliable")
func _rpc_yeehaw_given(giver_id: String, receiver_id: String, clip: int) -> void:
	_on_yeehaw_given_pushed(StringName(giver_id), StringName(receiver_id), clip)


## The host has gone back to the lobby and is willing to play again. Every
## client hears it, including anyone who never asked for one.
@rpc("authority", "call_remote", "reliable")
func _rpc_rematch_offered() -> void:
	_on_rematch_offer_pushed()


## The host has played the finished match on (D332). Carries the match as it
## now stands - `continued`, the year after the last, every ready flag clear -
## so the client can show it without working anything out. The client stays on
## whatever screen it is on; Play On is what takes it to the board.
@rpc("authority", "call_remote", "reliable")
func _rpc_match_continued(state_data: Dictionary) -> void:
	_on_match_continue_pushed(state_data)


## This client now has a seat in the rematch lobby. Sent to one peer, straight
## after its welcome.
##
## **A separate packet rather than an inference**, for the same reason D116
## added `_rpc_match_started`: the welcome cannot say which situation it is. A
## client is welcomed when it first joins, when it rejoins, and on every
## migration reconnect, so `joined` alone would have `Main` guessing from which
## screen happens to be up and whether a migration is in flight — which is the
## shape of the fault D108 was.
@rpc("authority", "call_remote", "reliable")
func _rpc_rematch_joined() -> void:
	_on_rematch_join_pushed()


## A message for this player, passed on by the host. `sender_id` is the host's
## record of who sent it, never anything the sender wrote. `chat_id` says where
## it was sent: empty for this player alone, the ALL PLAYERS room (D195), or a
## chat room (D279).
@rpc("authority", "call_remote", "reliable")
func _rpc_message(sender_id: String, text: String, chat_id: String) -> void:
	if chat_id.length() > MessageRules.MAX_ID_LENGTH:
		return
	_on_message_pushed(StringName(sender_id), text, StringName(chat_id))


## A chat room this player is in, whole, each time anything about it changes.
## A whole copy every time: it is at most ten ids, and a copy cannot drift.
@rpc("authority", "call_remote", "reliable")
func _rpc_room(room_id: String, room_name: String, creator_id: String, member_ids: PackedStringArray) -> void:
	_on_room_pushed(StringName(room_id), room_name, StringName(creator_id), member_ids)


## The music player's state: the track, PLAYING/PAUSED/STOPPED
## (`MusicDeck.Status`), the host's position in it when this was sent, and
## shuffle. To everybody on any change; to one player after their welcome.
@rpc("authority", "call_remote", "reliable")
func _rpc_music_state(track_id: String, status: int, position_msec: int, shuffle: bool) -> void:
	if track_id.length() > SoundtrackCatalog.MAX_ID_LENGTH:
		return
	_on_music_state_pushed(StringName(track_id), status, position_msec, shuffle)


## The music list's order, whole. After any move; to one player after their
## welcome or after a refused move, which puts their list back (§4.3).
@rpc("authority", "call_remote", "reliable")
func _rpc_music_order(track_ids: PackedStringArray) -> void:
	_on_music_order_pushed(track_ids)


## This player is no longer in the room: they left or were taken out.
@rpc("authority", "call_remote", "reliable")
func _rpc_room_gone(room_id: String) -> void:
	_on_room_gone_pushed(StringName(room_id))


## Something happened in a room this player is in (`ChatRooms.EventKind`).
## `unread` is false for the player whose own request it was, so their own
## act does not light their dot.
@rpc("authority", "call_remote", "reliable")
func _rpc_room_event(room_id: String, kind: int, actor_id: String, target_id: String, unread: bool) -> void:
	_on_room_event_pushed(StringName(room_id), kind, StringName(actor_id), StringName(target_id), unread)


# ------------------------------------------------------------------- the handlers
#
# Plain methods, overridden by exactly one side. The other side never receives
# the call in the first place: an `authority` RPC cannot be sent by a client, and
# the host simply has nobody sending it the host-to-client ones. They are no-ops
# rather than errors so that a stray late packet during shutdown is harmless.

func _on_buy_requested(_peer: int, _stalk_id: StringName, _shares: int, _allow_borrow: bool) -> void:
	pass


func _on_sell_requested(_peer: int, _stalk_id: StringName, _shares: int) -> void:
	pass


func _on_loan_requested(_peer: int, _amount: int) -> void:
	pass


func _on_payment_requested(_peer: int, _amount: int) -> void:
	pass


func _on_margin_borrow_requested(_peer: int, _amount: int) -> void:
	pass


func _on_margin_repay_requested(_peer: int, _amount: int) -> void:
	pass


func _on_ready_requested(_peer: int, _is_ready: bool) -> void:
	pass


func _on_yeehaw_asked(_peer: int) -> void:
	pass


func _on_yeehaw_offered(_peer: int) -> void:
	pass


func _on_rematch_asked(_peer: int) -> void:
	pass


func _on_rematch_wanted(_peer: int) -> void:
	pass


func _on_play_on_asked(_peer: int) -> void:
	pass


func _on_introduced(_peer: int, _player_name: String, _steam_id: int = 0) -> void:
	pass


func _on_message_sent(_peer: int, _recipient_id: StringName, _text: String) -> void:
	pass


func _on_message_pushed(_sender_id: StringName, _text: String, _chat_id: StringName) -> void:
	pass


func _on_room_create_requested(_peer: int, _room_name: String, _invitee_ids: Array[StringName]) -> void:
	pass


func _on_room_invite_requested(_peer: int, _room_id: StringName, _player_id: StringName) -> void:
	pass


func _on_room_kick_requested(_peer: int, _room_id: StringName, _player_id: StringName) -> void:
	pass


func _on_room_leave_requested(_peer: int, _room_id: StringName) -> void:
	pass


func _on_room_restore_requested(
	_peer: int, _room_id: StringName, _room_name: String,
	_creator_id: StringName, _member_ids: Array[StringName]
) -> void:
	pass


func _on_room_pushed(
	_room_id: StringName, _room_name: String, _creator_id: StringName, _member_ids: PackedStringArray
) -> void:
	pass


func _on_room_gone_pushed(_room_id: StringName) -> void:
	pass


func _on_room_event_pushed(
	_room_id: StringName, _kind: int, _actor_id: StringName, _target_id: StringName, _unread: bool
) -> void:
	pass


func _on_music_requested(_peer: int, _kind: int, _track_id: StringName, _value: int) -> void:
	pass


func _on_music_state_pushed(_track_id: StringName, _status: int, _position_msec: int, _shuffle: bool) -> void:
	pass


func _on_music_order_pushed(_track_ids: PackedStringArray) -> void:
	pass


func _on_welcomed(
	_player_id: StringName, _state_data: Dictionary, _history_data: Array = []
) -> void:
	pass


func _on_match_start_pushed() -> void:
	pass


func _on_turned_away(_reason: String) -> void:
	pass


func _on_state_pushed(_state_data: Dictionary, _changed_player_id: StringName) -> void:
	pass


func _on_rejection_pushed(_reason: String) -> void:
	pass


func _on_year_pushed(_result_data: Dictionary, _state_data: Dictionary) -> void:
	pass


func _on_ready_pushed(_player_id: StringName, _is_ready: bool) -> void:
	pass


func _on_yeehaw_ask_pushed(_player_id: StringName) -> void:
	pass


func _on_yeehaw_given_pushed(_giver_id: StringName, _receiver_id: StringName, _clip: int) -> void:
	pass


func _on_rematch_offer_pushed() -> void:
	pass


func _on_rematch_join_pushed() -> void:
	pass


func _on_match_continue_pushed(_state_data: Dictionary) -> void:
	pass


# -------------------------------------------------------------------- internals

## A networked game has other machines to share a chat room with (D280).
func has_chat_rooms() -> bool:
	return true


## `ids` as ids, leaving out any longer than an id can be, so a caller that
## compares the sizes can refuse a packet with one in it. At most one more
## than a match's players: no list of ids is ever longer.
static func _short_ids(ids: PackedStringArray) -> Array[StringName]:
	var kept: Array[StringName] = []
	if ids.size() > MAX_CLIENTS + 1:
		return kept
	for id: String in ids:
		if id.length() <= MessageRules.MAX_ID_LENGTH:
			kept.append(StringName(id))
	return kept


## Who sent the RPC currently being handled. Zero outside an RPC.
func _sender() -> int:
	return multiplayer.get_remote_sender_id()


## Tears the transport down. Safe to call twice, and safe when no peer was ever
## set, so cleanup paths and tests do not have to check first.
func close() -> void:
	if multiplayer == null:
		return
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer != null:
		# `close` is on MultiplayerPeer itself, so this works for whatever
		# transport produced the peer — no `is ENetMultiplayerPeer` here.
		peer.close()
	multiplayer.multiplayer_peer = null
