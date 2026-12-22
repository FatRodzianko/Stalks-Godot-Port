class_name GameSession
extends Node
## What the UI talks to. Owns "who is playing and who is allowed to do what",
## and hides whether the game is local, hosted, or joined.
##
## Abstract — see LocalSession for the offline implementation, and
## docs/architecture.md §5.
##
## **This is a Node, not a RefCounted.** The later HostSession and ClientSession
## need to issue `@rpc` calls, which requires being in the scene tree with a
## MultiplayerAPI. Making the base class a Node now means the UI's contract does
## not change when multiplayer arrives. See docs/decisions.md D32.
##
## The UI never reads rules and never mutates state. It calls a `request_*`
## method and waits for a signal. In a hosted game those requests become RPCs and
## the signals fire when the host answers; the UI cannot tell the difference.


## A year advance completed. Carries everything that happened, so the UI can
## present it without re-deriving anything.
signal year_resolved(result: YearResult)

## A player's cash, holdings or loan changed outside a year advance — normally
## because they bought, sold, borrowed or paid.
signal player_changed(player_id: StringName)

## A request was refused. `reason` is player-facing text, already written for
## display. The UI shows it; it does not interpret it.
signal action_rejected(player_id: StringName, reason: String)

## A player readied up or un-readied. The UI uses this to show who is waiting.
signal ready_state_changed(player_id: StringName, is_ready: bool)

## The match ended. `winners` may hold more than one id — ties are possible.
signal game_over(winners: Array[StringName])

## Somebody asked for a yeehaw. Every player hears about it, including the asker,
## so their own UI can show that the ask went out.
signal yeehaw_requested(player_id: StringName)

## Somebody gave one. Every player hears about it and plays the sound — see
## docs/game-rules.md §10. `clip` is which yeehaw to play, picked once where
## the yeehaw was given (the host, or this machine offline) by
## `_pick_yeehaw_clip`, and carried to every player so all hear the same one.
signal yeehaw_given(giver_id: StringName, receiver_id: StringName, clip: int)

## The host has reopened the lobby and is willing to play again. The result
## screen turns this into a way in; nothing else listens.
signal rematch_offered

## Somebody asked the host for another game. Host-side only — a client is never
## told who else asked, because nothing it could do with that is a rule. The
## host's result screen uses it to name them.
signal rematch_requested(player_id: StringName)

## This machine now has a seat in the rematch lobby, so the screen host should
## show the lobby. See `networked_session.gd` for why this is its own signal.
signal rematch_joined

## The finished match is being played on past its end (D308, D332). Fires on
## the machine that pressed JUST ONE MORE TURN and, in a networked match, on
## every client the host tells. Nothing moves anybody: a client's result screen
## changes its buttons and waits for Play On.
signal match_continued

## Somebody asked the host to play the finished match on. Host-side only, like
## `rematch_requested`, and just as advisory: it names them and gates nothing.
signal play_on_requested(player_id: StringName)


## The shared music player changed: its track, its state, shuffle or the
## order (docs/music-player-plan.md, D290). Read `music()` for what it is now.
signal music_changed


## What a music control asks for (`request_music`). The wire carries the
## number, so the order here is part of the protocol: add to the end.
enum MusicRequest { PLAY, PAUSE, STOP, NEXT, BACK, SELECT, SHUFFLE, MOVE }


## What a room request says in a game with nobody else in it.
const NO_ROOMS_OFFLINE: String = "Chat rooms need other players."


## This machine's private messages (decisions.md D192). Lives on the session
## because the session is what receives them; never part of `state()`.
var _messages: MessageBook = MessageBook.new()

## This machine's own send limit. The host has a looser one of its own.
var _send_limit: MessageLimiter = MessageLimiter.new(
	MessageRules.SEND_LIMIT, MessageRules.WINDOW_MSEC
)

## The shared music player (D289, D290). On the host, and offline, this copy
## decides; on a client it mirrors what the host sends. Made on first use.
## Never part of `state()`.
var _music: MusicDeck = null

## Shuffle's own random numbers, never the match's (D289). Unseeded: which
## track shuffle picks is not part of any match and nothing replays it.
var _music_rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Which yeehaw clip plays, its own random numbers and never the match's
## (D333). Unseeded, like `_music_rng`: the clip is presentation, nothing
## replays it, and drawing from the match's generator would change every
## price after the first yeehaw. Made on first use.
var _yeehaw_rng: RandomNumberGenerator = null

## Added to the music's clock. A test seam only: it lets a test reach the end
## of a track without waiting for it. Always 0 in play.
var music_time_shift_msec: int = 0

## The content this match was built from. A joining client's is topped up in
## place once the host's settings say which mode it is (`MatchSetup`), so it is
## read when needed rather than copied at the start.
var _library: ContentLibrary = null

## The desk traders' chat (docs/npc-chat-feasibility.md §8, phase C3, D260).
## Made on the first message to a trader, and again if the library's chat was
## replaced since. Never part of the match.
var _chat: NpcChatResponder = null
var _chat_content: NpcChatContent = null

## How the chat writes money. The game's one helper for it is the UI's
## (`Palette.format_money`), which this layer may not reach, so the screen host
## hands it in (`use_money_format`).
var _format_money: Callable = Callable()

## How the chat writes a percent move (`Palette.format_percent_change`), handed
## in the same way (`use_percent_format`).
var _format_percent: Callable = Callable()

## This player's latest trade this year, for "what do you think of my trade?"
## (MY_TRADES). Told by the gameplay screen as trades are confirmed
## (`note_own_trade`); a trade from an earlier year counts as none.
var _own_trade_id: StringName = &""
var _own_trade_shares: int = 0
var _own_trade_year: int = -1

## How long a desk trader "types" before its reply shows, in seconds (D262):
## `trader_reply_delay_sec`, plus `trader_typing_sec_per_character` for each
## character of the reply, never more than `trader_typing_max_sec`. All zero
## answers at once, which is what tests rely on; the screen host sets the real
## pause (`Main`). The reply is worked out when the message is sent and only
## shown later, with the book saying the trader is typing until then.
var trader_reply_delay_sec: float = 0.0
var trader_typing_sec_per_character: float = 0.0
var trader_typing_max_sec: float = 0.0


## The live match state. Read-only as far as the UI is concerned: look at it to
## render, never write to it.
func state() -> GameState:
	push_error("GameSession.state is abstract")
	return null


## The player this machine controls.
func local_player_id() -> StringName:
	push_error("GameSession.local_player_id is abstract")
	return &""


## Whether `player_id` is controlled from this machine. Always true in a local
## game; in a hosted one it gates which controls are interactive.
func controls(player_id: StringName) -> bool:
	return player_id == local_player_id()


# ------------------------------------------------------------------ the requests
#
# Each takes the acting player's id explicitly rather than assuming the local
# one, because the host executes requests on behalf of other players too.

## `allow_borrow` is the player's Buy on margin switch (decisions.md D268): a
## BUY over cash borrows the rest only when it is on. Meaningless without margin.
func request_buy(_player_id: StringName, _stalk_id: StringName, _shares: int, _allow_borrow: bool = false) -> void:
	push_error("GameSession.request_buy is abstract")


func request_sell(_player_id: StringName, _stalk_id: StringName, _shares: int) -> void:
	push_error("GameSession.request_sell is abstract")


func request_loan(_player_id: StringName, _amount: int) -> void:
	push_error("GameSession.request_loan is abstract")


func pay_loan(_player_id: StringName, _amount: int) -> void:
	push_error("GameSession.pay_loan is abstract")


## Borrows cash on margin (MarginRules.borrow).
func request_margin_borrow(_player_id: StringName, _amount: int) -> void:
	push_error("GameSession.request_margin_borrow is abstract")


## Repays margin from cash (MarginRules.repay).
func request_margin_repay(_player_id: StringName, _amount: int) -> void:
	push_error("GameSession.request_margin_repay is abstract")


func set_ready(_player_id: StringName, _is_ready: bool) -> void:
	push_error("GameSession.set_ready is abstract")


## "Can I get a yeehaw?" — notifies everybody else, and nothing more.
func request_yeehaw(_player_id: StringName) -> void:
	push_error("GameSession.request_yeehaw is abstract")


## Answers whoever is currently asking. There is no receiver argument on
## purpose: one request is pending at a time, so a giver cannot pick a target,
## and a client therefore cannot forge either end of the gesture.
func give_yeehaw(_giver_id: StringName) -> void:
	push_error("GameSession.give_yeehaw is abstract")


# ------------------------------------------------------------------ messages
#
# Private, text-only, and outside the game: the host passes each message to its
# one recipient and keeps nothing. See docs/decisions.md D192 and D193.

## This machine's conversations. Read it to render; the session writes it.
func messages() -> MessageBook:
	return _messages


## Takes over the book a previous session on this machine kept, so a host
## migration does not wipe this player's conversations and blocks (D197). Only
## for the same player in the same match: the book is keyed by player id, and
## the ids mean the same people only while the seats do. Call it before a
## screen reads `messages()`, because a screen holds on to the book it was given.
func adopt_messages(book: MessageBook) -> void:
	_messages = book
	# The old session's pauses died with it, so their replies never come.
	_messages.clear_typing()


## Sends `raw` from this machine's player to `recipient_id`, or writes it as a
## note when the recipient is this player. Returns why it was not sent, or an
## empty string - and what was sent is in `messages()` straight away.
##
## These are the same checks the host makes, run first so a refusal can be
## shown beside the send box. The host makes them again (D45): this is a
## courtesy, not the security.
func send_message(recipient_id: StringName, raw: String) -> String:
	var writer_id: StringName = local_player_id()
	if writer_id.is_empty():
		return "Not connected."
	var text: String = MessageRules.clean(raw)
	if text.is_empty():
		return "Nothing to send."
	if recipient_id == writer_id:
		_messages.record_sent(writer_id, writer_id, text)
		return ""
	if is_trader(recipient_id):
		return _message_trader(writer_id, recipient_id, text)
	var reason: String = ""
	if ChatRooms.is_room_id(recipient_id):
		# This machine's copy of the room stands in for the host's (D279).
		if not _messages.is_room_member(recipient_id, writer_id):
			reason = "You are not in that room."
	else:
		reason = MessageRules.why_not_relay(writer_id, recipient_id, state())
	if not reason.is_empty():
		return reason
	if recipient_id != MessageRules.ALL_PLAYERS and not ChatRooms.is_room_id(recipient_id):
		var recipient: PlayerState = state().player_by_id(recipient_id)
		if recipient.is_away:
			return "%s is not here, so it would not arrive." % recipient.display_name
	if not _send_limit.allow(writer_id, _now_msec()):
		return "Too many messages. Wait a few seconds."
	_messages.record_sent(writer_id, recipient_id, text)
	_deliver_message(recipient_id, text)
	return ""


# --------------------------------------------------------------- chat rooms
#
# Named rooms of chosen players (decisions.md D279). The host holds them and
# checks every change; each of these returns why it was refused here, or an
# empty string once it is on its way. A refusal from the host comes back as
# `action_rejected`. Offline there is nobody to share a room with.

## Whether this game can have chat rooms: only one with other machines in it.
## The screen offers the room controls only when it can.
func has_chat_rooms() -> bool:
	return false


## Makes a room called `raw_name` with this player and `invitee_ids` in it.
func create_room(_raw_name: String, _invitee_ids: Array[StringName]) -> String:
	return NO_ROOMS_OFFLINE


## Puts `player_id` in a room this player runs.
func invite_to_room(_room_id: StringName, _player_id: StringName) -> String:
	return NO_ROOMS_OFFLINE


## Takes `player_id` out of a room this player runs.
func kick_from_room(_room_id: StringName, _player_id: StringName) -> String:
	return NO_ROOMS_OFFLINE


## Takes this player out of a room.
func leave_room(_room_id: StringName) -> String:
	return NO_ROOMS_OFFLINE


## Why this player may not ask to change `room_id` this way, judged from this
## machine's copy of the room; empty when it may ask. The host judges again.
func _why_not_room_request(room_id: StringName, must_run_it: bool) -> String:
	var copy: ChatRooms.Room = _messages.room(room_id)
	if copy == null or not copy.members.has(local_player_id()):
		return "You are not in that room."
	if must_run_it and copy.creator_id != local_player_id():
		return "Only the room's creator can do that."
	return ""


## Whether `other_id` is a desk trader of this match, which a message can be
## sent to and which answers on this machine. No trader id can look like a
## player's (`p0` to `p9`) or the room's.
func is_trader(other_id: StringName) -> bool:
	var game: GameState = state()
	if game == null or game.market == null or game.market.desk == null:
		return false
	return game.market.desk.trader_by_id(other_id) != null


## Hands the chat the game's money formatter (`Palette.format_money`). Called
## by the screen host when it mounts the session. Without it, money in a
## trader's reply is a bare number.
func use_money_format(format_money: Callable) -> void:
	_format_money = format_money


## Hands the chat the game's percent formatter
## (`Palette.format_percent_change`), for MARKET's move slots. Without it, the
## responder writes the same text itself (`NpcChatResponder._bare_percent`).
func use_percent_format(format_percent: Callable) -> void:
	_format_percent = format_percent


## Records one of this player's own trades, confirmed: `shares` negative for a
## sale. Only the latest counts, and only until a year is played.
func note_own_trade(stalk_id: StringName, shares: int) -> void:
	var game: GameState = state()
	if game == null:
		return
	_own_trade_id = stalk_id
	_own_trade_shares = shares
	_own_trade_year = game.year


## A message to a desk trader: the same cleaning and send limit as any other,
## then the trader's reply, worked out here. Nothing is sent to another
## machine - the host never sees it - so it works the same offline, hosting or
## joined (D260).
func _message_trader(writer_id: StringName, trader_id: StringName, text: String) -> String:
	if not _send_limit.allow(writer_id, _now_msec()):
		return "Too many messages. Wait a few seconds."
	_messages.record_sent(writer_id, trader_id, text)
	var answer: String = _trader_reply(writer_id, trader_id, text)
	if answer.is_empty():
		return ""
	var seconds: float = typing_seconds(
		answer.length(), trader_reply_delay_sec,
		trader_typing_sec_per_character, trader_typing_max_sec,
	)
	if seconds <= 0.0 or not is_inside_tree():
		_messages.record_received(trader_id, answer)
		return ""
	_messages.set_typing(trader_id, true)
	# A freed session's timer finds nothing connected: Godot drops an object's
	# connections when it is freed, so a reply never lands in a later match.
	var pause: SceneTreeTimer = get_tree().create_timer(seconds)
	pause.timeout.connect(_deliver_trader_reply.bind(_messages, trader_id, answer))
	return ""


## How long a reply of `characters` characters takes to "type": `base`, plus
## `per_character` for each one, capped at `most` when `most` is above zero.
static func typing_seconds(characters: int, base: float, per_character: float, most: float) -> float:
	var seconds: float = base + per_character * characters
	if most > 0.0:
		seconds = minf(seconds, most)
	return seconds


## Puts a trader's reply in the book it was asked in, after its pause. The
## book is bound when the pause starts, so a reply belongs to that book even
## if another is adopted meanwhile.
func _deliver_trader_reply(book: MessageBook, trader_id: StringName, answer: String) -> void:
	book.set_typing(trader_id, false)
	book.record_received(trader_id, answer)


func _trader_reply(writer_id: StringName, trader_id: StringName, text: String) -> String:
	if _library == null:
		return ""
	if _chat == null or _chat_content != _library.chat:
		_chat_content = _library.chat
		var chat_rng := RandomNumberGenerator.new()
		chat_rng.randomize()
		var format_money: Callable = _format_money
		if not format_money.is_valid():
			format_money = _bare_money
		_chat = NpcChatResponder.new(_chat_content, chat_rng, format_money, _format_percent)
	var game: GameState = state()
	var trade_id: StringName = &""
	var trade_shares: int = 0
	if _own_trade_year == game.year:
		trade_id = _own_trade_id
		trade_shares = _own_trade_shares
	return _chat.reply(trader_id, text, game, writer_id, trade_id, trade_shares)


## Money as a bare number, for a session nobody handed a formatter.
static func _bare_money(amount: int) -> String:
	return str(amount)


## Puts an already-checked message on its way. Nowhere to go offline: a local
## game has no other machine (hot-seat play is not supported).
func _deliver_message(_recipient_id: StringName, _text: String) -> void:
	pass


# ------------------------------------------------------------------ music
#
# One shared player for the match (docs/music-player-plan.md). Every control
# is a `request_music`. Offline and on the host it is applied here at once;
# a client sends it to the host and waits, except for a move, which it shows
# at once and lets the host's order replace (§4.3). The host ends tracks on
# time from `_process`.

## The match's music player. Read it to draw the MUSIC tab; never change it
## directly - ask through `request_music`.
func music() -> MusicDeck:
	if _music == null:
		_music_rng.randomize()
		_music = MusicDeck.new(SoundtrackCatalog.load_default(), _music_rng)
	return _music


## Replaces the soundtrack with `catalog`, from the top. For tests, which use a
## short catalog of their own because the real music is not in every checkout.
func use_soundtrack(catalog: SoundtrackCatalog) -> void:
	_music = MusicDeck.new(catalog, _music_rng)
	music_changed.emit()


## The music's clock, in milliseconds. What every `MusicDeck` call is given.
func music_now_msec() -> int:
	return _now_msec() + music_time_shift_msec


## Where the current track is now, by the deck's clock.
func music_position_msec() -> int:
	return music().position_msec(music_now_msec())


## One control pressed by this machine's player: `kind` is a `MusicRequest`;
## `track_id` is for SELECT and MOVE; `value` is MOVE's index, or 1 and 0 for
## SHUFFLE on and off. Returns why it was refused, or empty.
func request_music(kind: MusicRequest, track_id: StringName = &"", value: int = 0) -> String:
	var reason: String = _apply_music_request(kind, track_id, value)
	if reason.is_empty():
		music_changed.emit()
		_publish_music(kind == MusicRequest.MOVE)
	return reason


## A new host's deck, from the mirror it held as a client: the match's music
## carries on from where this machine had it (§4.6).
func adopt_music(deck: MusicDeck) -> void:
	if deck == null:
		return
	music().adopt(deck, music_now_msec())
	music_changed.emit()


## Whether this machine's deck decides: offline and on the host. A client's
## only mirrors.
func _decides_music() -> bool:
	return true


## The host, and a solo game, end tracks on time: the next one starts when the
## deck's clock says the current one is over, not when the speakers stop.
func _process(_delta: float) -> void:
	if _music == null or not _decides_music():
		return
	if _music.advance_if_ended(music_now_msec()):
		music_changed.emit()
		_publish_music(false)


## Applies one request to this machine's deck. Shared by a local request and
## a client's request arriving at the host.
func _apply_music_request(kind: int, track_id: StringName, value: int) -> String:
	var deck: MusicDeck = music()
	var now: int = music_now_msec()
	match kind:
		MusicRequest.PLAY:
			return deck.play(now)
		MusicRequest.PAUSE:
			return deck.pause(now)
		MusicRequest.STOP:
			return deck.stop(now)
		MusicRequest.NEXT:
			return deck.skip(true, now)
		MusicRequest.BACK:
			return deck.skip(false, now)
		MusicRequest.SELECT:
			return deck.select(track_id, now)
		MusicRequest.SHUFFLE:
			return deck.set_shuffle(value != 0)
		MusicRequest.MOVE:
			return deck.move(track_id, value)
	return "That is not a music control."


## Tells the other machines what the deck is now. Nobody to tell offline.
func _publish_music(_with_order: bool) -> void:
	pass


## The clock both rate limits read.
func _now_msec() -> int:
	return Time.get_ticks_msec()


# ------------------------------------------------------------------ the rematch
#
# A rematch is the host reopening the lobby after a match has ended, with the
# same settings and a new seed. Players who want one join that lobby; players
# who do not stay on the result screen and are simply not in the next match.
#
# Nothing here is a rule, so nothing is validated: the host decides when to
# offer and when to press Play, and the only authority check is that a client
# cannot do either. Doing nothing is the right answer for a solo game, which is
# why these are empty rather than abstract. See docs/decisions.md D124.

# ------------------------------------------------------------- saving (D452)
#
# A save is written by whoever holds the whole match: a solo game, or a host.
# A client holds every number but not the base game's event bags, so it does
# not save yet (save-load plan, phase 3).

## Whether SAVE GAME is offered on this machine. False on a client.
func can_save() -> bool:
	return false


## This match as a save record (`SaveGame.record`), named `save_name`. Empty
## where `can_save` is false.
func save_record(_save_name: String) -> Dictionary:
	return {}


## Whether this machine can put a playable board up for a finished match: JUST
## ONE MORE TURN on a solo game or a host, Play On on a client once the host has
## played on ("just one more turn", D308, D332). True as well in a match that is
## already being played on, where pressing it is the way back to the board.
func can_continue_match() -> bool:
	return false


## Plays the finished match on. Does nothing where `can_continue_match` is false,
## or where the match is already being played on. On a client it does nothing
## at all: only the host plays a match on, and a client's Play On is a change of
## screen, which is `Main`'s.
func continue_match() -> void:
	pass


## Whether the host has played this match on, said to a client that has not
## gone back to the board yet. The result screen and the final board turn it
## into a note naming the host. False on the host and in a solo game.
func play_on_is_offered() -> bool:
	return false


## Asks the host to play the finished match on. Advisory: it names the asker on
## the host's result screen and gates nothing, exactly as `ask_for_rematch`.
func ask_to_play_on() -> void:
	pass


## Display names of the players who have asked to play on, in roster order.
## Empty on a client, which is never told who else asked.
func play_on_asked_for_by() -> PackedStringArray:
	return PackedStringArray()


## Whether this session can offer a rematch — true only on a networked host.
func can_offer_rematch() -> bool:
	return false


## Whether the host has offered one that this machine could join.
func rematch_is_offered() -> bool:
	return false


## Reopens the lobby for another match. Host only.
func offer_rematch() -> void:
	pass


## Asks the host for another game. Advisory: it names the asker on the host's
## result screen and gates nothing.
func ask_for_rematch() -> void:
	pass


## Takes a seat in the rematch the host has offered.
func join_rematch() -> void:
	pass


## Display names of the players who have asked for another game, in roster
## order. Empty on a client, which is never told who else asked.
func rematch_asked_for_by() -> PackedStringArray:
	return PackedStringArray()


# ------------------------------------------------------------- local pre-checks
#
# The UI calls these to grey out or red-flag a control before anything is sent.
# They run the SAME functions the authority runs, so a pre-check can never
# disagree with enforcement — see docs/architecture.md §5.1. They are
# presentation only: a client is never a second source of truth.

## Empty string means the action would be allowed.
func why_not_buy(player_id: StringName, stalk_id: StringName, shares: int, allow_borrow: bool = false) -> String:
	var game: GameState = state()
	if game == null:
		return "No game in progress."
	var player: PlayerState = game.player_by_id(player_id)
	var stalk: StalkState = game.stalk_by_id(stalk_id)
	if player == null or stalk == null:
		return "Unknown player or stalk."
	# The same branch MatchAuthority.buy takes.
	if game.settings != null and game.settings.margin_enabled:
		return MarginRules.validate_buy(player, stalk, shares, game, allow_borrow)
	return TradeRules.validate_buy(player, stalk, shares, game)


func why_not_margin_borrow(player_id: StringName, amount: int) -> String:
	var game: GameState = state()
	if game == null:
		return "No game in progress."
	var player: PlayerState = game.player_by_id(player_id)
	if player == null:
		return "Unknown player."
	return MarginRules.validate_borrow(player, amount, game)


func why_not_margin_repay(player_id: StringName, amount: int) -> String:
	var game: GameState = state()
	if game == null:
		return "No game in progress."
	var player: PlayerState = game.player_by_id(player_id)
	if player == null:
		return "Unknown player."
	return MarginRules.validate_repay(player, amount)


func why_not_sell(player_id: StringName, stalk_id: StringName, shares: int) -> String:
	var game: GameState = state()
	if game == null:
		return "No game in progress."
	var player: PlayerState = game.player_by_id(player_id)
	var stalk: StalkState = game.stalk_by_id(stalk_id)
	if player == null or stalk == null:
		return "Unknown player or stalk."
	return TradeRules.validate_sell(player, stalk, shares, game)


func why_not_loan(player_id: StringName, amount: int) -> String:
	var game: GameState = state()
	if game == null:
		return "No game in progress."
	var player: PlayerState = game.player_by_id(player_id)
	if player == null:
		return "Unknown player."
	return LoanRules.validate_take_loan(player, amount, game)


func why_not_request_yeehaw(player_id: StringName) -> String:
	var game: GameState = state()
	if game == null:
		return "No game in progress."
	return YeehawRules.validate_request(player_id, game)


func why_not_give_yeehaw(giver_id: StringName) -> String:
	var game: GameState = state()
	if game == null:
		return "No game in progress."
	return YeehawRules.validate_give(giver_id, game)


## Who is currently asking for a yeehaw, or an empty id. The UI reads this to
## decide whether its button asks for one or offers one.
func yeehaw_requested_by() -> StringName:
	var game: GameState = state()
	return game.yeehaw_requested_by if game != null else &""


## A random pick for the yeehaw about to be given: an index into
## `AudioService.YEEHAWS`. Called by whichever session decides (the host, or
## this machine offline), once per yeehaw, and sent with `yeehaw_given`.
##
## From `_yeehaw_rng`, never the match's generator (D333). Only the pool's
## size is read from the audio service, so the pick stays in range.
func _pick_yeehaw_clip() -> int:
	if _yeehaw_rng == null:
		_yeehaw_rng = RandomNumberGenerator.new()
		_yeehaw_rng.randomize()
	return _yeehaw_rng.randi_range(0, AudioService.YEEHAWS.size() - 1)


## The most shares of `stalk_id` that `player_id` could afford right now.
func max_affordable(player_id: StringName, stalk_id: StringName) -> int:
	var game: GameState = state()
	if game == null:
		return 0
	var player: PlayerState = game.player_by_id(player_id)
	var stalk: StalkState = game.stalk_by_id(stalk_id)
	if player == null or stalk == null:
		return 0
	return TradeRules.max_affordable(player, stalk)
