class_name LobbyScreen
extends MarginContainer
## The waiting room: who is here, who is ready, and the host's Start button.
##
## Serves both sides. The difference is small and entirely about what you are
## allowed to do — only the host can start, and only the host knows the port
## worth sharing — so one screen with two modes beats two screens that would
## drift apart.
##
## Like every screen it emits intent and knows nothing about what happens next.
## It reads the session it is given and never mutates the match.


## The player wants to invite somebody. Only shown for an online game, and
## the screen does not know how inviting works — it says it was asked.
signal invite_requested

## The player asked to leave. The screen host decides whether that means closing
## a server or disconnecting a client.
signal leave_requested

## The connection ended without the player asking — the host closed the game, or
## removed this player from the lobby. Carries text to show them on the way out.
signal connection_ended(reason: String)

## The host of a game loaded from a save asked to list it publicly (D452).
## The screen does not know how; the screen host asks Steam.
signal make_public_requested

## The host pressed Start, or the client was told the match began. Either way the
## screen host swaps in the playing screen.
signal play_requested


const LobbyRowScene: PackedScene = preload("res://src/ui/widgets/lobby_row.tscn")


@onready var _title: Label = %Title
@onready var _subtitle: Label = %Subtitle
@onready var _player_list: VBoxContainer = %PlayerList
@onready var _ready_button: Button = %ReadyButton
@onready var _start_button: Button = %StartButton
@onready var _leave_button: Button = %LeaveButton
@onready var _invite_button: Button = %InviteButton
@onready var _make_public_button: Button = %MakePublicButton
@onready var _add_bot_button: Button = %AddBotButton
@onready var _status: Label = %Status

var _session: GameSession

## The same session, narrowed. Exactly one of these is non-null, and which one
## decides what this screen lets you do.
var _host: HostSession
var _client: ClientSession

## The port the host is listening on, shown so the host can tell people where to
## connect. Zero on a client, which has no use for it.
var _listening_port: int = 0

## The Steam portraits (audit 17.7), shared with the MESSAGES tab and owned by
## the screen host (D277). Null for every test that does not hand one in, which
## is why every use of it is guarded. It keeps what has arrived, because the
## player list is rebuilt from scratch on every change - somebody readying up
## throws away every row - and asking Steam each time would be a request per
## player per keystroke-sized event.
var _avatars: AvatarCache

## Set when `offer_invites` is called before the button exists. See `_ready`.
var _offer_invites_when_ready: bool = false

## Set when `offer_make_public` is called before the button exists.
var _offer_public_when_ready: bool = false


func _ready() -> void:
	_ready_button.pressed.connect(_on_ready_pressed)
	_start_button.pressed.connect(_on_start_pressed)
	_leave_button.pressed.connect(_on_leave_button_pressed)
	_invite_button.pressed.connect(_on_invite_button_pressed)
	_make_public_button.pressed.connect(_on_make_public_button_pressed)
	_add_bot_button.pressed.connect(_on_add_bot_button_pressed)
	# **So the card does not change size when somebody joins.** The status
	# line wraps to a second line as soon as it has a name in it, and the
	# whole lobby jumped downwards when it did. Reported from play
	# 2026-11-20. See docs/decisions.md D125.
	ReservedLines.reserve(_status)
	if _offer_invites_when_ready:
		_invite_button.visible = true
	if _offer_public_when_ready:
		_make_public_button.visible = true
	if _session != null:
		_attach()


## Hands the screen its session. Call before adding it to the tree, or straight
## after — both work.
##
## The session is passed as a `GameSession` and narrowed here, so the screen host
## does not need two code paths for hosting and joining.
func setup(
	session: GameSession, listening_port: int = 0, avatars: AvatarCache = null
) -> void:
	_session = session
	_avatars = avatars
	_host = session as HostSession
	_client = session as ClientSession
	_listening_port = listening_port
	if is_node_ready():
		_attach()


## Shows the invite button. Off unless the screen host says otherwise,
## because a local game has nobody to invite through.
##
## Any member of a Steam lobby may invite, not just the host, so this is not
## tied to hosting.
func offer_invites() -> void:
	if is_node_ready():
		_invite_button.visible = true
	else:
		_offer_invites_when_ready = true


func _on_invite_button_pressed() -> void:
	invite_requested.emit()


## Shows MAKE PUBLIC: for the host of a game loaded from a save, whose lobby
## starts invite-only (D452). Hidden again once pressed.
func offer_make_public() -> void:
	if is_node_ready():
		_make_public_button.visible = true
	else:
		_offer_public_when_ready = true


## Whether MAKE PUBLIC is on offer. For tests.
func make_public_is_offered() -> bool:
	return _make_public_button.visible


func _on_make_public_button_pressed() -> void:
	_make_public_button.visible = false
	make_public_requested.emit()


func is_hosting() -> bool:
	return _host != null


## Public so a test can read the list without reaching into the tree.
func player_rows() -> Array[Node]:
	return _player_list.get_children()


func refresh() -> void:
	if _session == null or not is_inside_tree():
		# Belt and braces alongside `_detach`: building rows outside the tree
		# gives them no `_ready`, and every `@onready` in them stays null.
		return

	# The match's own name, which both ends have: it travels with the settings
	# in the opening snapshot. It used to read "LOBBY" or "JOINED" — a word
	# for which side of the connection you were on, which is not news to you
	# and is not what a heading is for.
	_title.text = _match_name()
	# The transport says how to be joined — a port now, a Steam invite later.
	# This screen does not know which, and should not grow a branch for it.
	if is_hosting() and not _host.joining_hint().is_empty():
		_subtitle.text = _host.joining_hint()
	else:
		_subtitle.text = "Waiting for the host to start"

	_rebuild_list()

	# The host does not ready up. Pressing Start *is* their readiness, and a
	# second control that means the same thing but does nothing is worse than no
	# control at all — which is what it was.
	_ready_button.visible = not is_hosting()
	_start_button.visible = is_hosting()
	# A loaded game has its seats already, so there each empty one has an ADD
	# BOT of its own (D464).
	_add_bot_button.visible = is_hosting() and not _host.is_resumed()

	if is_hosting():
		_refresh_for_host()
	else:
		_refresh_for_guest()


## The host's view: Start, and an honest count of who is waiting.
##
## Start is never disabled by other players' readiness. A single idle player
## would otherwise hold the game shut with nothing the host could do about it,
## which is the deadlock this project has now walked into three times. The host
## is told what they are about to do instead of being stopped from doing it.
func _refresh_for_host() -> void:
	var waiting: PackedStringArray = _host.waiting_on()
	_start_button.disabled = not _host.why_not_start().is_empty()
	_add_bot_button.disabled = not _host.why_not_add_bot().is_empty()

	var held: PackedStringArray = _held_seats()
	if not waiting.is_empty():
		# Named rather than counted, and paired with the way out: the host can
		# remove somebody who has wandered off rather than waiting indefinitely.
		_status.text = (
			"Waiting on %s. Remove them with X if they have gone."
			% Palette.list_names(waiting)
		)
	elif not held.is_empty():
		# A game loaded from a save (D452). Placeholder wording.
		_status.text = (
			"Seats held for %s. They can join after the start, or FREE SEAT gives a seat to someone else."
			% Palette.list_names(held)
		)
	elif _has_free_seats():
		_status.text = "Freed seats go to the next players who join. You can start without them."
	elif _session.state().players.size() < 2:
		_status.text = "Nobody else has joined yet. You can start on your own."
	else:
		_status.text = "Everybody is ready."


## Names of the players whose seats are held for them in a loaded game.
func _held_seats() -> PackedStringArray:
	var held: PackedStringArray = []
	if _host == null or not _host.is_resumed():
		return held
	for player: PlayerState in _session.state().players:
		if _host.is_seat_held(player.id):
			held.append(player.display_name)
	return held


## Whether a loaded game has a seat freed for somebody new and not yet taken.
func _has_free_seats() -> bool:
	if _host == null or not _host.is_resumed():
		return false
	for player: PlayerState in _session.state().players:
		if player.is_away and not _host.is_seat_held(player.id):
			return true
	return false


## What this match is called, in capitals to match the rest of the headings.
## Falls back to a plain word only if a match somehow arrived unnamed, which
## `Main` is supposed to prevent.
func _match_name() -> String:
	if _client != null and not _client.has_joined():
		return "CONNECTING"
	var settings: GameSettings = _session.state().settings
	if settings == null or settings.game_name.strip_edges().is_empty():
		return "LOBBY"
	return settings.game_name.strip_edges().to_upper()


func _refresh_for_guest() -> void:
	# Until the host answers there is no seat, no roster and nothing to be
	# ready for. Saying so beats a Ready button that refuses every press,
	# which is what a joining client used to be given.
	if _client != null and not _client.has_joined():
		_ready_button.disabled = true
		_ready_button.text = "READY"
		_status.text = "Connecting to the host..."
		return
	_ready_button.disabled = false

	# A finished game loaded from a save has no year to be ready for (D452).
	if _session.state().is_over:
		_ready_button.visible = false
		_status.text = "The host decides when to begin."
		return

	var local: PlayerState = _session.state().player_by_id(_session.local_player_id())
	var is_ready: bool = local != null and local.is_ready
	if is_ready:
		_ready_button.text = "NOT READY"
		_status.text = "The host decides when to begin."
	else:
		_ready_button.text = "READY"
		_status.text = "Tell the host you are ready."




func _attach() -> void:
	if not _session.ready_state_changed.is_connected(_on_ready_state_changed):
		_session.ready_state_changed.connect(_on_ready_state_changed)
		_session.player_changed.connect(_on_player_changed)
		_session.action_rejected.connect(_on_action_rejected)

	if _host != null:
		_host.player_joined.connect(_on_roster_changed)
		_host.player_left.connect(_on_roster_changed)
		_host.match_started.connect(_on_match_started)
	if _client != null:
		_client.match_started.connect(_on_match_started)
		_client.connection_lost.connect(_on_connection_lost)

	refresh()


## Stops listening the moment this screen leaves the tree.
##
## **This is not tidiness, it is a crash fix.** `Main` swaps screens with
## `remove_child` plus `queue_free`, and `queue_free` is deferred — so without
## this, a screen that has already been replaced is still connected to the
## session and still reacts to the next signal. It then rebuilds its rows while
## detached from the tree, where `_ready` never runs on them, and every
## `@onready` node in a new row is null.
##
## That is exactly what happened when the host pressed Start: the client swapped
## to the board on `match_started`, then the state broadcast that follows
## immediately after reached the dead lobby and took the client down with it.
func _detach() -> void:
	if _session == null:
		return
	if _session.ready_state_changed.is_connected(_on_ready_state_changed):
		_session.ready_state_changed.disconnect(_on_ready_state_changed)
		_session.player_changed.disconnect(_on_player_changed)
		_session.action_rejected.disconnect(_on_action_rejected)
	if _host != null:
		_host.player_joined.disconnect(_on_roster_changed)
		_host.player_left.disconnect(_on_roster_changed)
		_host.match_started.disconnect(_on_match_started)
	if _client != null:
		_client.match_started.disconnect(_on_match_started)
		_client.connection_lost.disconnect(_on_connection_lost)


func _exit_tree() -> void:
	_detach()


## One row per player, rebuilt wholesale.
##
## Rebuilding rather than diffing because a lobby list is at most ten rows and
## changes a handful of times; the simplest correct thing is the right thing here.
func _rebuild_list() -> void:
	_clear_list()
	var players: Array[PlayerState] = _session.state().players
	var host_id: StringName = _session.state().host_player_id()
	var is_loaded: bool = is_hosting() and _host.is_resumed()
	for index: int in players.size():
		var player: PlayerState = players[index]
		var row: LobbyRow = LobbyRowScene.instantiate()
		_player_list.add_child(row)
		var is_you: bool = player.id == _session.local_player_id()
		# A loaded game's bot has a place in the match, so its seat is freed,
		# not removed.
		var can_kick: bool = is_hosting() and not is_you and not (is_loaded and player.is_bot)
		row.display(player, is_you, player.id == host_id, can_kick, is_loaded)
		row.kick_requested.connect(_on_kick_requested)
		row.free_requested.connect(_on_free_requested)
		row.bot_requested.connect(_on_bot_requested)
		_ask_for_avatar(player.steam_id)


## Removes rows immediately rather than only queueing them. `queue_free()` is
## deferred to the end of the frame, so a rebuild that only queued would briefly
## show every row twice — the trap documented in architecture.md §6 and already
## caught once on the holdings board.
func _clear_list() -> void:
	for child: Node in _player_list.get_children():
		_player_list.remove_child(child)
		child.queue_free()


## Presses the ready button as a player would. Only for the `--ready` launch
## flag: a scripted run that called the session directly would miss anything
## wrong with the button itself.
func press_ready_for_testing() -> void:
	_ready_button.pressed.emit()


## Only a guest reaches this — the host's button is hidden.
func _on_ready_pressed() -> void:
	var local: PlayerState = _session.state().player_by_id(_session.local_player_id())
	var now_ready: bool = local == null or not local.is_ready
	_session.set_ready(_session.local_player_id(), now_ready)
	# A client's own flag is confirmed by the host, so the button settles when
	# `ready_state_changed` comes back rather than guessing here.
	refresh()


func _on_start_pressed() -> void:
	if _host == null:
		return
	var problem: String = _host.why_not_start()
	if problem.is_empty():
		_host.start_match()
	else:
		# The button is disabled in this state, so this is belt and braces — but
		# silence would be the wrong answer if it is ever reached.
		_status.text = problem


func _on_kick_requested(player_id: StringName) -> void:
	if _host == null:
		return
	var problem: String = _host.kick_player(player_id)
	if not problem.is_empty():
		_status.text = problem


func _on_free_requested(player_id: StringName) -> void:
	if _host == null:
		return
	var problem: String = _host.free_seat(player_id)
	refresh()
	if not problem.is_empty():
		_status.text = problem


func _on_add_bot_button_pressed() -> void:
	if _host == null:
		return
	var problem: String = _host.add_bot()
	if not problem.is_empty():
		_status.text = problem


func _on_bot_requested(player_id: StringName) -> void:
	if _host == null:
		return
	var problem: String = _host.give_seat_to_bot(player_id)
	if not problem.is_empty():
		_status.text = problem


func _on_ready_state_changed(_player_id: StringName, _is_ready: bool) -> void:
	refresh()


func _on_player_changed(_player_id: StringName) -> void:
	refresh()


func _on_roster_changed(_player_id: StringName) -> void:
	refresh()


func _on_action_rejected(_player_id: StringName, reason: String) -> void:
	_status.text = reason


## Being removed, or the host quitting, ends this screen rather than annotating
## it. Leaving a kicked player sitting in a lobby they are no longer part of —
## which is what this used to do — is worse than no message at all, because the
## list keeps showing players they cannot see any more.
## The player clicked LEAVE. What leaving means — closing a server or
## disconnecting a client — is the screen host's business, not this screen's.
func _on_leave_button_pressed() -> void:
	leave_requested.emit()


## The match has begun, either because this host started it or because the host
## told this client. Either way the screen host should show the board.
func _on_match_started() -> void:
	play_requested.emit()


func _on_connection_lost(reason: String) -> void:
	_status.text = reason
	_ready_button.disabled = true
	connection_ended.emit(reason)


## Shows a portrait already in hand, or asks for it.
##
## **Does nothing for id 0**, which is everybody on a direct connection, and
## nothing without the cache. A lobby with no portraits in it looks like a lobby
## with no portraits in it, which is correct for a local game.
func _ask_for_avatar(steam_id: int) -> void:
	if steam_id == 0 or _avatars == null:
		return
	if not _avatars.avatar_arrived.is_connected(_on_avatar_arrived):
		_avatars.avatar_arrived.connect(_on_avatar_arrived)
	var texture: Texture2D = _avatars.texture_for(steam_id)
	if texture != null:
		_show_avatar(steam_id, texture)


## A portrait arrived. It may belong to a row built since the request, or to no
## row at all if that player has left; the cache keeps it either way.
func _on_avatar_arrived(steam_id: int) -> void:
	_show_avatar(steam_id, _avatars.texture_for(steam_id))


## Offers the portrait to every row and lets each decide whether it is theirs.
##
## Cheaper than tracking which row wanted which: a lobby holds ten rows at the
## very most, and a row already knows its own account.
func _show_avatar(steam_id: int, texture: Texture2D) -> void:
	for child: Node in _player_list.get_children():
		var row: LobbyRow = child as LobbyRow
		if row != null:
			row.show_avatar(steam_id, texture)
