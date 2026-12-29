class_name MessagesTab
extends HBoxContainer
## The MESSAGES tab: private messages between the players in this match
## (decisions.md D192).
##
## On the right, ALL PLAYERS - a room every message in which goes to everybody
## else in the match (D195), shown when there is anybody else - then every
## player in the match **including this one**, each with the unread dot the
## MESSAGES tab itself carries (StatusDot). Clicking a name opens the chat with
## that player; this player's own name opens notes, which are kept on this
## machine and never sent.
##
## **Blocking** (D196): a chat with one other player has BLOCK at its top.
## Their messages are then dropped on this machine, and their name in the list
## is greyed (theme variation `BlockedName`) and says "(blocked)".
## Nobody else is told.
##
## **Two chats at once.** A first name opens one chat across the left side, a
## second opens a second beside it. A third replaces whichever of the two was
## used less recently - clicked, typed in or sent from - so the one being
## talked in stays put. Clicking a name that is already open only marks it
## used.
##
## **The desk traders** (trader chat C4, decisions.md D261) are listed under
## the players, beneath the heading `DESK_CAPTION`, one name each, in desk
## order. A message to one is answered on this machine (`GameSession`, D260).
## A trader's chat has no BLOCK, and its bar gives the trader's name and
## desk role, so the player knows which reading of the market is answering.
##
## **The bar at the top of each chat** (D275) is built here as a `ChatHeading`,
## because this is what knows whether a chat is with a player, a trader, your
## notes or ALL PLAYERS. The words are in the constants below.
##
## **Chat rooms** (decisions.md D279-D281) are listed under the heading
## `ROOMS_CAPTION`, after the players and before the desk, from this
## machine's copy of them in the book. A right-click on the list opens
## `RoomMenu`: Create Chat Room on a name or the list's empty space, Block or
## Unblock on another player's name (D284), Members...
## and Leave Room on a room; a right-click on a room's bar offers Leave Room.
## Creating is a panel shown in place of the chats until it is closed; a
## room's MEMBERS is a small box pinned to the top right of its lines
## (`RoomMembersPanel`), and LEAVE is beside the button. Every request goes out as a signal; the
## screen asks the session and hands the answer back (`show_room_result`). A
## room made here opens as soon as the host sends it. Offline there are no
## rooms (`set_rooms_enabled`), and a right-click does nothing.
##
## Open chats are read: whatever arrives in one while this tab is showing is
## marked read as it is drawn, so its dot never lights.
##
## Holds which chats are open and nothing else. The lines come from the
## MessageBook it is handed, the names from the state.


signal message_submitted(recipient_id: StringName, text: String)

## Drawing an open chat marked lines read, so the MESSAGES dot may go out.
signal lines_read

## Chat room requests (D281), for the screen to put to the session.
signal room_create_requested(room_name: String, invitee_ids: Array[StringName])
signal room_invite_requested(room_id: StringName, player_id: StringName)
signal room_kick_requested(room_id: StringName, player_id: StringName)
signal room_leave_requested(room_id: StringName)


## The picture in a desk trader's square (D278): the owner's robot, drawn at
## 16 x 16 in the theme's colors and used as drawn.
const BOT_AVATAR: Texture2D = preload("res://assets/sprites/bot_avatar.png")

## How many chats can be open side by side.
const MAX_OPEN: int = 2

## The room's name in the list, the owner's words (D195).
const ALL_PLAYERS_CAPTION: String = "ALL PLAYERS"

## The heading over the traders: the same word as the side panel's page about
## them, kept by the owner (D261).
const DESK_CAPTION: String = "DESK"

## The heading over the chat rooms, the owner's words (Q7, D281).
const ROOMS_CAPTION: String = "CHAT ROOMS"

## The bar's name for your notes, kept from the header it replaced (D192).
const NOTES_CAPTION: String = "Notes - only you see these"

## The bar's name for the ALL PLAYERS room (D275; "Chat with all players"
## before the bar).
const ALL_PLAYERS_TITLE: String = "All players"

## The letter in the square of the ALL PLAYERS bar and every chat room's bar
## (Q3, the owner's answer, D286), as a player without a portrait has their
## name's first letter.
const ROOM_LETTER: String = "A"

## After a player's name in the bar, as the list writes them.
const BLOCKED_MARK: String = "(blocked)"
const AWAY_MARK: String = "(away)"


## The chat in each panel, left to right. At most MAX_OPEN.
var _open: Array[StringName] = []
## The open chat used most recently, which a third chat will not replace.
var _last_used: StringName = &""
var _buttons: Dictionary[StringName, Button] = {}
var _roster: Array[StringName] = []
## The desk traders in the list, by id, in desk order.
var _traders: Dictionary[StringName, NpcTraderDefinition] = {}
var _desk_heading: Label = null
var _rooms_heading: Label = null
## Whether this game has chat rooms at all (`GameSession.has_chat_rooms`).
var _rooms_enabled: bool = false
## The rooms the list last showed, to see a new one arrive.
var _known_rooms: Array[StringName] = []
## A room was asked for here and has not arrived: the next new one this player
## made is opened.
var _awaiting_new_room: bool = false

var _state: GameState
var _local_id: StringName = &""
var _book: MessageBook
## Steam portraits for the bars (D277), null without Steam.
var _avatars: AvatarCache

@onready var _first_chat: ChatPanel = %FirstChat
@onready var _second_chat: ChatPanel = %SecondChat
@onready var _no_chat: Label = %NoChat
@onready var _player_list: VBoxContainer = %PlayerList
@onready var _player_column: VBoxContainer = %PlayerColumn
@onready var _create_panel: RoomCreatePanel = %RoomCreatePanel
@onready var _members_panel: RoomMembersPanel = %RoomMembersPanel
@onready var _room_menu: RoomMenu = %RoomMenu


func _ready() -> void:
	for panel: ChatPanel in _panels():
		panel.message_submitted.connect(_on_chat_message_submitted)
		panel.used.connect(_on_chat_used)
		panel.block_toggled.connect(_on_chat_block_toggled)
		panel.members_requested.connect(show_members)
		panel.leave_requested.connect(_on_chat_leave_requested)
		panel.room_menu_requested.connect(_on_chat_room_menu_requested)
	_player_column.gui_input.connect(_on_player_column_gui_input)
	_room_menu.item_chosen.connect(_on_room_menu_item_chosen)
	_create_panel.create_confirmed.connect(_on_create_panel_create_confirmed)
	_create_panel.cancelled.connect(_on_room_panel_closed)
	_members_panel.invite_chosen.connect(_on_members_panel_invite_chosen)
	_members_panel.kick_chosen.connect(_on_members_panel_kick_chosen)
	_members_panel.closed.connect(_on_room_panel_closed)


## Whether the room controls are offered: only in a game with other machines.
func set_rooms_enabled(enabled: bool) -> void:
	_rooms_enabled = enabled


## The Steam portraits the bars show. A portrait that arrives later redraws
## the open chats, if this tab is showing.
func set_avatars(avatars: AvatarCache) -> void:
	_avatars = avatars
	if _avatars != null and not _avatars.avatar_arrived.is_connected(_on_avatars_avatar_arrived):
		_avatars.avatar_arrived.connect(_on_avatars_avatar_arrived)


## Redraws the list and the open chats, and marks the open chats read. Called
## only while this tab is showing, because marking read means "seen".
func refresh(state: GameState, local_id: StringName, book: MessageBook) -> void:
	_state = state
	_local_id = local_id
	_book = book
	if _state == null or _book == null:
		return
	_rebuild_list_if_needed()
	_open_a_room_just_made()
	var read_any: bool = false
	for player_id: StringName in _open:
		if _book.mark_read(player_id):
			read_any = true
	_draw_chats()
	_draw_members()
	_draw_dots()
	if read_any:
		lines_read.emit()


## Opens the chat with `player_id`, by the rule in the class notes.
func open_chat(player_id: StringName) -> void:
	if not _open.has(player_id):
		if _open.size() < MAX_OPEN:
			_open.append(player_id)
		else:
			var replaced: int = 0
			if _open[0] == _last_used:
				replaced = 1
			_open[replaced] = player_id
	_last_used = player_id
	refresh(_state, _local_id, _book)


## Opens the right-click menu for `chat_id` (empty for the list's empty space)
## at `at`, with the items that apply. Nothing offline.
func open_room_menu(chat_id: StringName, at: Vector2) -> void:
	if not _rooms_enabled:
		return
	var items: Array[RoomMenu.Item] = []
	if not chat_id.is_empty():
		items.append(RoomMenu.Item.OPEN_CHAT)
	if ChatRooms.is_room_id(chat_id):
		items.append(RoomMenu.Item.MEMBERS)
		items.append(RoomMenu.Item.LEAVE_ROOM)
	else:
		items.append(RoomMenu.Item.CREATE_ROOM)
	if _is_player_chat(chat_id) and _state != null and _state.player_by_id(chat_id) != null:
		if _book != null and _book.is_blocked(chat_id):
			items.append(RoomMenu.Item.UNBLOCK)
		else:
			items.append(RoomMenu.Item.BLOCK)
	_room_menu.open_at(chat_id, items, at)


## Shows the panel for making a room, with `ticked` ticked if it is another
## player. Every other player is offered, away or not; traders never are.
func show_create_room(ticked: StringName) -> void:
	if _state == null:
		return
	var names: Dictionary[StringName, String] = {}
	for player: PlayerState in _state.people():
		if player.id != _local_id:
			names[player.id] = player.display_name
	_members_panel.close()
	_create_panel.open(names, ticked)
	_draw_chats()


## Shows who is in `room_id` under its MEMBERS button, with KICK and INVITE
## for its creator, opening the room's chat first if it is not open.
func show_members(room_id: StringName) -> void:
	if _book == null or _state == null or _book.room(room_id) == null:
		return
	_create_panel.hide()
	if not _open.has(room_id):
		open_chat(room_id)
	_members_panel.show_room(
		_book.room(room_id), _state.people(), _local_id, chat_with(room_id).message_box()
	)
	_draw_chats()


## What became of a room request. A room that was made closes the create
## panel and opens when it arrives; leaving closes the members panel. A
## refusal is shown on the panel that asked. Returns whether it was shown
## here, so the screen can show it elsewhere when no panel is open.
func show_room_result(reason: String) -> bool:
	if _create_panel.visible:
		if reason.is_empty():
			_create_panel.hide()
			_awaiting_new_room = true
			_draw_chats()
		else:
			_create_panel.show_refusal(reason)
		return true
	if _members_panel.visible:
		_members_panel.show_refusal(reason)
		return true
	return reason.is_empty()


func room_menu() -> RoomMenu:
	return _room_menu


func create_panel() -> RoomCreatePanel:
	return _create_panel


func members_panel() -> RoomMembersPanel:
	return _members_panel


## The heading over the rooms, or null when there are none. For tests.
func rooms_heading() -> Label:
	return _rooms_heading


## What became of a message typed in the chat with `recipient_id`.
func show_send_result(recipient_id: StringName, reason: String) -> void:
	var panel: ChatPanel = chat_with(recipient_id)
	if panel != null:
		panel.show_send_result(reason)


func open_chats() -> Array[StringName]:
	return _open.duplicate()


func last_used() -> StringName:
	return _last_used


func player_button(player_id: StringName) -> Button:
	return _buttons.get(player_id, null)


## The panel showing the chat with `player_id`, or null.
func chat_with(player_id: StringName) -> ChatPanel:
	var index: int = _open.find(player_id)
	if index < 0:
		return null
	return _panels()[index]


func _panels() -> Array[ChatPanel]:
	return [_first_chat, _second_chat]


## The heading over the traders, or null when there are none. For tests.
func desk_heading() -> Label:
	return _desk_heading


## One button per conversation: ALL PLAYERS when anybody else is in the
## match, then each player in roster order, then the heading and each chat
## room this player is in, then the heading and each desk trader. Rebuilt only
## when that list changes: a room arriving or going, never an away player, who
## keeps their seat.
func _rebuild_list_if_needed() -> void:
	var ids: Array[StringName] = []
	if _state.people().size() > 1:
		ids.append(MessageRules.ALL_PLAYERS)
	for player: PlayerState in _state.people():
		ids.append(player.id)
	ids.append_array(_book.room_ids())
	var traders: Dictionary[StringName, NpcTraderDefinition] = {}
	if _state.market != null and _state.market.desk != null:
		for trader: NpcTraderState in _state.market.desk.traders:
			ids.append(trader.id)
			traders[trader.id] = trader.definition
	if ids == _roster:
		return
	_roster = ids
	_traders = traders
	for child: Node in _player_list.get_children():
		_player_list.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_desk_heading = null
	_rooms_heading = null
	for chat_id: StringName in _roster:
		if ChatRooms.is_room_id(chat_id) and _rooms_heading == null:
			_rooms_heading = Label.new()
			_rooms_heading.theme_type_variation = &"SubHeading"
			_rooms_heading.text = ROOMS_CAPTION
			_player_list.add_child(_rooms_heading)
		if _traders.has(chat_id) and _desk_heading == null:
			_desk_heading = Label.new()
			_desk_heading.theme_type_variation = &"SubHeading"
			_desk_heading.text = DESK_CAPTION
			_player_list.add_child(_desk_heading)
		var button: Button = Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.clip_text = true
		button.pressed.connect(_on_player_button_pressed.bind(chat_id))
		button.gui_input.connect(_on_list_button_gui_input.bind(chat_id, button))
		_player_list.add_child(button)
		_buttons[chat_id] = button
	for player_id: StringName in _open.duplicate():
		if not _roster.has(player_id):
			_open.erase(player_id)


func _draw_chats() -> void:
	var names: Dictionary[StringName, String] = {}
	for player: PlayerState in _state.people():
		names[player.id] = player.display_name
	for trader_id: StringName in _traders:
		names[trader_id] = _traders[trader_id].display_name
	var panels: Array[ChatPanel] = _panels()
	if _create_panel.visible:
		# Making a room stands in for the chats until it is done.
		for panel: ChatPanel in panels:
			panel.visible = false
		_no_chat.visible = false
		return
	for index: int in panels.size():
		var panel: ChatPanel = panels[index]
		panel.visible = index < _open.size()
		if not panel.visible:
			continue
		var other_id: StringName = _open[index]
		panel.show_chat(
			other_id, _heading_for(other_id, names), other_id == _local_id,
			_book.lines(other_id), names, _local_id,
		)
		panel.show_members_open(_members_panel.visible and _members_panel.room_id() == other_id)
		if _is_player_chat(other_id):
			panel.show_block_state(_book.is_blocked(other_id))
		if _traders.has(other_id):
			panel.show_suggestions(NpcChatSuggestions.for_board(_state))
		else:
			panel.show_suggestions(PackedStringArray())
		if _book.is_typing(other_id):
			panel.show_typing(names.get(other_id, "?"))
		else:
			panel.show_typing("")
	_no_chat.visible = _open.is_empty()


## Redraws the open MEMBERS box as the room changes, and closes it when the
## room has gone or its chat has closed.
func _draw_members() -> void:
	if not _members_panel.visible:
		return
	var room_id: StringName = _members_panel.room_id()
	var room: ChatRooms.Room = _book.room(room_id)
	if room == null or not _open.has(room_id):
		_members_panel.close()
		return
	_members_panel.show_room(room, _state.people(), _local_id, chat_with(room_id).message_box())


## The bar over the chat with `other_id`: the name, the faint words after it,
## and the letter in its square (D275).
func _heading_for(other_id: StringName, names: Dictionary[StringName, String]) -> ChatHeading:
	if other_id == MessageRules.ALL_PLAYERS:
		return ChatHeading.new(ALL_PLAYERS_TITLE, "", ROOM_LETTER)
	if ChatRooms.is_room_id(other_id):
		var room: ChatRooms.Room = _book.room(other_id)
		return ChatHeading.new(room.name if room != null else "?", "", ROOM_LETTER)
	if _traders.has(other_id):
		var trader: NpcTraderDefinition = _traders[other_id]
		var desk: ChatHeading = ChatHeading.new(
			trader.display_name, SidePanel.trader_role(trader),
			ChatHeading.letter_of(trader.display_name),
		)
		desk.picture = BOT_AVATAR
		return desk
	var player_name: String = names.get(other_id, "?")
	var player: PlayerState = _state.player_by_id(other_id)
	if other_id == _local_id:
		var notes: ChatHeading = ChatHeading.new(NOTES_CAPTION, "", ChatHeading.letter_of(player_name))
		notes.picture = _portrait_of(player)
		return notes
	var marks: PackedStringArray = []
	if player != null and player.is_away:
		marks.append(AWAY_MARK)
	if _book.is_blocked(other_id):
		marks.append(BLOCKED_MARK)
	var heading: ChatHeading = ChatHeading.new(
		player_name, " ".join(marks), ChatHeading.letter_of(player_name)
	)
	heading.picture = _portrait_of(player)
	return heading


## `player`'s Steam portrait, or null: no Steam, no account (id 0), or not
## arrived yet. Asking is what fetches it.
func _portrait_of(player: PlayerState) -> Texture2D:
	if _avatars == null or player == null:
		return null
	return _avatars.texture_for(player.steam_id)


func _draw_dots() -> void:
	var room: Button = _buttons.get(MessageRules.ALL_PLAYERS, null)
	if room != null:
		var room_unread: int = _book.unread_from(MessageRules.ALL_PLAYERS)
		room.text = ALL_PLAYERS_CAPTION
		room.icon = StatusDot.unread(room_unread > 0)
		room.set_pressed_no_signal(_open.has(MessageRules.ALL_PLAYERS))
		room.tooltip_text = TermTips.fit("Everybody else in the match sees these")
	for room_id: StringName in _book.room_ids():
		var room_button: Button = _buttons.get(room_id, null)
		var room_copy: ChatRooms.Room = _book.room(room_id)
		if room_button == null or room_copy == null:
			continue
		room_button.text = room_copy.name
		room_button.icon = StatusDot.unread(_book.unread_from(room_id) > 0)
		room_button.set_pressed_no_signal(_open.has(room_id))
		room_button.tooltip_text = TermTips.fit("%s: %d in the room" % [room_copy.name, room_copy.members.size()])
	for player: PlayerState in _state.people():
		var button: Button = _buttons.get(player.id, null)
		if button == null:
			continue
		var unread: int = _book.unread_from(player.id)
		var label: String = player.display_name
		if player.id == _local_id:
			# Not "You (you)" in a game where the name already says it.
			if player.display_name.to_lower() != "you":
				label += " (you)"
		elif player.is_away:
			label += " " + AWAY_MARK
		var blocked: bool = _book.is_blocked(player.id)
		if blocked:
			label += " " + BLOCKED_MARK
			button.theme_type_variation = &"BlockedName"
		else:
			button.theme_type_variation = &""
		button.text = label
		button.icon = StatusDot.unread(unread > 0)
		button.set_pressed_no_signal(_open.has(player.id))
		if player.id == _local_id:
			button.tooltip_text = "Your notes"
		elif unread > 0:
			button.tooltip_text = TermTips.fit("%s: %d unread" % [player.display_name, unread])
		else:
			button.tooltip_text = TermTips.fit(player.display_name)
	for trader_id: StringName in _traders:
		var trader_button: Button = _buttons.get(trader_id, null)
		if trader_button == null:
			continue
		var trader_unread: int = _book.unread_from(trader_id)
		trader_button.text = _traders[trader_id].display_name
		trader_button.icon = StatusDot.unread(trader_unread > 0)
		trader_button.set_pressed_no_signal(_open.has(trader_id))
		trader_button.tooltip_text = TermTips.fit(SidePanel.trader_caption(_traders[trader_id]))


## Only open chats show portraits, and only while the tab is showing does it
## draw; `refresh` asks again the next time it is shown.
func _on_avatars_avatar_arrived(_steam_id: int) -> void:
	if is_visible_in_tree() and _state != null and _book != null:
		_draw_chats()


func _on_player_button_pressed(player_id: StringName) -> void:
	open_chat(player_id)


## A chat with exactly one other player, who could be blocked.
func _is_player_chat(other_id: StringName) -> bool:
	return (
		other_id != _local_id and other_id != MessageRules.ALL_PLAYERS
		and not _traders.has(other_id) and not ChatRooms.is_room_id(other_id)
	)


## Opens the room this player asked for, once the host has sent it: the first
## room in the book that was not there before and that this player runs.
func _open_a_room_just_made() -> void:
	var now: Array[StringName] = _book.room_ids()
	if _awaiting_new_room:
		for room_id: StringName in now:
			var room: ChatRooms.Room = _book.room(room_id)
			if not _known_rooms.has(room_id) and room.creator_id == _local_id:
				_awaiting_new_room = false
				_known_rooms = now
				open_chat(room_id)
				return
	_known_rooms = now


func _on_list_button_gui_input(event: InputEvent, chat_id: StringName, button: Button) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	button.accept_event()
	open_room_menu(chat_id, get_global_mouse_position())


func _on_player_column_gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	open_room_menu(&"", get_global_mouse_position())


func _on_room_menu_item_chosen(item: RoomMenu.Item, chat_id: StringName) -> void:
	match item:
		RoomMenu.Item.OPEN_CHAT:
			open_chat(chat_id)
		RoomMenu.Item.CREATE_ROOM:
			show_create_room(chat_id)
		RoomMenu.Item.MEMBERS:
			show_members(chat_id)
		RoomMenu.Item.LEAVE_ROOM:
			room_leave_requested.emit(chat_id)
		RoomMenu.Item.BLOCK:
			_on_chat_block_toggled(chat_id, true)
		RoomMenu.Item.UNBLOCK:
			_on_chat_block_toggled(chat_id, false)


func _on_create_panel_create_confirmed(room_name: String, invitee_ids: Array[StringName]) -> void:
	room_create_requested.emit(room_name, invitee_ids)


func _on_members_panel_invite_chosen(room_id: StringName, player_id: StringName) -> void:
	room_invite_requested.emit(room_id, player_id)


func _on_members_panel_kick_chosen(room_id: StringName, player_id: StringName) -> void:
	room_kick_requested.emit(room_id, player_id)


func _on_chat_leave_requested(room_id: StringName) -> void:
	room_leave_requested.emit(room_id)


func _on_chat_room_menu_requested(room_id: StringName, at: Vector2) -> void:
	if not _rooms_enabled:
		return
	var items: Array[RoomMenu.Item] = [RoomMenu.Item.LEAVE_ROOM]
	_room_menu.open_at(room_id, items, at)


## CANCEL, CLOSE or a click outside: the chats come back, MEMBERS goes dark.
func _on_room_panel_closed() -> void:
	if _state != null and _book != null:
		_draw_chats()


func _on_chat_message_submitted(recipient_id: StringName, text: String) -> void:
	message_submitted.emit(recipient_id, text)


func _on_chat_used(recipient_id: StringName) -> void:
	_last_used = recipient_id


## Blocking is this machine's alone (D196), so the tab writes it straight into
## the book, as it marks chats read; the book's `changed` redraws the tab.
func _on_chat_block_toggled(player_id: StringName, blocked: bool) -> void:
	if _book != null:
		_book.set_blocked(player_id, blocked)
