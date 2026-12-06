class_name ChatPanel
extends PanelContainer
## One conversation on the Messages tab: who it is with, what has been said
## (scrolling once it is long), and a box to say more (decisions.md D192).
##
## **The bar at the top** (D275) is one framed 16 x 16 square, the name, a
## faint word after it, and BLOCK where it applies. The square holds a letter
## until there is a picture for it. The name is a `MarqueeLabel`, the board's
## ticker: cut at the edge and scrolled to its end on hover.
##
## **The lines sit in a dark box** (D276, theme variation `MessageBox`): the
## screen's darkest color inside a 1 px border, so what has been said is set
## apart from the bar above and the send box below.
##
## **Every line is a plain `Label`.** A Label has no markup of any kind - no
## BBCode, no links, no meta tags - so a message reading `[url]...[/url]` or
## `\server\share` is drawn as exactly those characters and nothing on screen
## can be clicked to open it. That is half of the security (D193); the other
## half is `MessageRules.clean`, which has already run twice before a line
## reaches here.
##
## **A chat room** (D281) has MEMBERS and, on the far right, LEAVE in
## its bar; MEMBERS stays lit while the room's members are showing. A
## right-click anywhere else on the bar asks for the room's menu. Its lines
## include what
## happened in it ("Ann invited Bob."), drawn faint. Those are written by the
## host, never by a player, so nobody can forge one.
##
## Knows nothing about sessions. It shows what it is handed and reports what
## the player typed; the screen decides whether it was sent.


## The player typed `text` for `recipient_id` and pressed SEND or Enter.
signal message_submitted(recipient_id: StringName, text: String)

## The player started typing in this chat, which makes it the one to keep
## open when a third is opened (MessagesTab).
signal used(recipient_id: StringName)

## The player pressed BLOCK or UNBLOCK at the top of this chat (D196).
signal block_toggled(player_id: StringName, blocked: bool)

## The player pressed MEMBERS at the top of a chat room's chat (D281).
signal members_requested(room_id: StringName)

## The player pressed LEAVE at the top of a chat room's chat (D281).
signal leave_requested(room_id: StringName)

## The player right-clicked a chat room's bar, away from its buttons, at `at`
## on the screen (D281).
signal room_menu_requested(room_id: StringName, at: Vector2)


## Before a line's text, for lines this machine's player wrote.
const YOU: String = "You"

## The block button's two captions, the owner's words (D196).
const BLOCK_CAPTION: String = "BLOCK"
const UNBLOCK_CAPTION: String = "UNBLOCK"

## The typing line's dots: one, two, three, then one again, this many times a
## second (D262).
const TYPING_DOTS_PER_SECOND: float = 3.0
const TYPING_MAX_DOTS: int = 3

## Typed alone in the box, opens the list of suggested messages, in a chat that
## has them (D263).
const SUGGESTIONS_COMMAND: String = "/?"

## A chat room's lines about what happened in it (D281): the owner's "X
## invited Y." and "Y has joined." (Q10), and the plan's wording for the rest.
## They explain; the owner may reword them.
const EVENT_WORDS: Dictionary[ChatRooms.EventKind, String] = {
	ChatRooms.EventKind.CREATED: "%s created the room.",
	ChatRooms.EventKind.INVITED: "%s invited %s.",
	ChatRooms.EventKind.JOINED: "%s has joined.",
	ChatRooms.EventKind.REMOVED: "%s removed %s.",
	ChatRooms.EventKind.LEFT: "%s left.",
	ChatRooms.EventKind.HANDED_OVER: "%s is the Admin now.",
}


var _recipient_id: StringName = &""
## The lines drawn, in order, and the Label drawn for each. A new message adds
## one Label rather than redrawing them all (D354): see `_draw_lines`.
var _drawn_lines: Array[MessageBook.Line] = []
var _drawn_labels: Array[Label] = []
## The names and the local player the lines were drawn with, hashed.
## Either changing redraws everything: both are in the words.
var _drawn_for: int = 0
var _is_blocked: bool = false
## Who is typing in this chat, or empty; the dots are added as time passes.
var _typing_name: String = ""
var _typing_elapsed: float = 0.0
## The messages offered in this chat, empty for none, and which one Up and
## Down have reached while the list is open.
var _suggestions: PackedStringArray = []
var _suggestion_index: int = 0

@onready var _title: MarqueeLabel = %Title
@onready var _detail: Label = %Detail
@onready var _letter: Label = %Letter
@onready var _avatar: TextureRect = %Avatar
@onready var _block_button: Button = %BlockButton
@onready var _members_button: Button = %MembersButton
@onready var _leave_button: Button = %LeaveButton
@onready var _message_box: PanelContainer = %MessageBox
@onready var _header: HBoxContainer = %Header
@onready var _scroll: ScrollContainer = %Scroll
@onready var _lines: VBoxContainer = %Lines
@onready var _empty: Label = %Empty
@onready var _field: LineEdit = %Field
@onready var _send_button: Button = %SendButton
@onready var _refusal: Label = %Refusal
@onready var _typing: Label = %Typing
@onready var _suggest_button: Button = %SuggestButton
@onready var _suggestion_box: PanelContainer = %Suggestions
@onready var _suggestion_list: VBoxContainer = %SuggestionList


func _ready() -> void:
	_field.max_length = MessageRules.MAX_LENGTH
	_send_button.pressed.connect(_on_send_button_pressed)
	_block_button.pressed.connect(_on_block_button_pressed)
	_members_button.pressed.connect(_on_members_button_pressed)
	_leave_button.pressed.connect(_on_leave_button_pressed)
	_header.gui_input.connect(_on_header_gui_input)
	_field.text_submitted.connect(_on_field_text_submitted)
	_field.focus_entered.connect(_on_field_focus_entered)
	_field.text_changed.connect(_on_field_text_changed)
	_field.gui_input.connect(_on_field_gui_input)
	_suggest_button.pressed.connect(_on_suggest_button_pressed)
	_scroll.get_v_scroll_bar().changed.connect(_on_scroll_bar_changed)
	set_process(false)


## Only runs while somebody is typing, to move the dots.
func _process(delta: float) -> void:
	_typing_elapsed += delta
	_draw_typing()


## Shows the conversation with `recipient_id`, under `heading`. `names` maps
## every player id to the name to write before their lines; this machine's
## player is "You".
##
## Call `show_block_state` as well for a chat with one other player; a note or
## the ALL PLAYERS room has nobody to block, and shows no button.
func show_chat(
	recipient_id: StringName,
	heading: ChatHeading,
	is_note: bool,
	lines: Array[MessageBook.Line],
	names: Dictionary[StringName, String],
	local_id: StringName,
) -> void:
	if recipient_id != _recipient_id:
		_recipient_id = recipient_id
		_field.clear()
		_refusal.visible = false
		_forget_drawn_lines()
		close_suggestions()
	_draw_heading(heading)
	_block_button.visible = false
	_members_button.visible = ChatRooms.is_room_id(recipient_id)
	_leave_button.visible = _members_button.visible
	if is_note:
		_field.placeholder_text = "Type a note"
	else:
		_field.placeholder_text = "Type a message"

	_draw_lines(lines, names, local_id)
	_empty.visible = lines.is_empty()


## Brings the drawn lines up to `lines`, doing as little as it can.
##
## **A new message adds one Label.** Every line used to be freed and drawn
## again for each new one: with a full conversation of 200 lines that was
## about 100 ms per message, rebuilding and laying out 200 word-wrapped
## Labels (code audit 2026-12-05, D354). A conversation only changes in two
## ways between draws: lines are added at the end, and once it is full, the
## oldest drop off the front (`MessageBook._append`). Both are done in place.
## Anything else - a line missing from the middle, other names - is drawn
## again from scratch, which is always right.
func _draw_lines(
	lines: Array[MessageBook.Line],
	names: Dictionary[StringName, String],
	local_id: StringName,
) -> void:
	var drawn_for: int = [names, local_id].hash()
	if drawn_for != _drawn_for:
		_forget_drawn_lines()
		_drawn_for = drawn_for
	var dropped: int = _drawn_lines.size()
	if not lines.is_empty():
		var first: int = _drawn_lines.find(lines[0])
		if first >= 0:
			dropped = first
	var kept: int = _drawn_lines.size() - dropped
	for index: int in mini(kept, lines.size()):
		if _drawn_lines[dropped + index] != lines[index]:
			_forget_drawn_lines()
			_draw_lines(lines, names, local_id)
			return
	if kept > lines.size():
		_forget_drawn_lines()
		_draw_lines(lines, names, local_id)
		return

	for index: int in dropped:
		_lines.remove_child(_drawn_labels[index])
		_drawn_labels[index].queue_free()
	_drawn_lines = _drawn_lines.slice(dropped)
	_drawn_labels = _drawn_labels.slice(dropped)
	for index: int in range(kept, lines.size()):
		var label: Label = _line_label(lines[index], names, local_id)
		_lines.add_child(label)
		_drawn_lines.append(lines[index])
		_drawn_labels.append(label)


## Frees every drawn line, so the next draw starts from nothing.
func _forget_drawn_lines() -> void:
	for label: Label in _drawn_labels:
		_lines.remove_child(label)
		label.queue_free()
	_drawn_lines.clear()
	_drawn_labels.clear()


## The Label for one line: an event in faint type, the player's own lines
## muted, and everybody else's after their name.
func _line_label(
	line: MessageBook.Line,
	names: Dictionary[StringName, String],
	local_id: StringName,
) -> Label:
	var label: Label = Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if line.event != null:
		label.theme_type_variation = &"Faint"
		label.text = event_text(line.event, names)
		return label
	var writer: String = YOU
	if line.from_id != local_id:
		writer = names.get(line.from_id, "?")
	else:
		label.theme_type_variation = &"Muted"
	label.text = "%s: %s" % [writer, line.text]
	return label


## What a chat room's event line says, with names from `names` ("?" for one
## it lacks). Names, not "You": "You has joined." would not read.
static func event_text(event: ChatRooms.Event, names: Dictionary[StringName, String]) -> String:
	var words: String = EVENT_WORDS.get(event.kind, "")
	var actor: String = names.get(event.actor_id, "?")
	if event.kind == ChatRooms.EventKind.INVITED or event.kind == ChatRooms.EventKind.REMOVED:
		return words % [actor, names.get(event.target_id, "?")]
	if event.kind == ChatRooms.EventKind.HANDED_OVER:
		return words % names.get(event.target_id, "?")
	return words % actor


func _draw_heading(heading: ChatHeading) -> void:
	_title.set_full_text(heading.name)
	_detail.text = heading.detail
	_detail.visible = not heading.detail.is_empty()
	_letter.text = heading.letter
	_avatar.texture = heading.picture
	_avatar.visible = heading.picture != null
	_letter.visible = heading.picture == null


## Shows `writer_name` followed by moving dots under the conversation, as a
## desk trader "types" its reply (D262). An empty name hides it.
func show_typing(writer_name: String) -> void:
	if writer_name == _typing_name:
		return
	_typing_name = writer_name
	_typing_elapsed = 0.0
	_typing.visible = not writer_name.is_empty()
	set_process(_typing.visible)
	_draw_typing()


## The typing line as drawn, empty while hidden.
func typing_text() -> String:
	if not _typing.visible:
		return ""
	return _typing.text


func _draw_typing() -> void:
	var dots: int = int(_typing_elapsed * TYPING_DOTS_PER_SECOND) % TYPING_MAX_DOTS + 1
	_typing.text = _typing_name + ".".repeat(dots)


## The messages to offer in this chat (D263): a ? button beside SEND, and a
## list opened by it or by typing `/?`. Empty takes both away.
func show_suggestions(texts: PackedStringArray) -> void:
	if not texts.is_empty():
		_field.placeholder_text = "Type here, or %s for ideas" % SUGGESTIONS_COMMAND
	if texts == _suggestions:
		return
	_suggestions = texts
	_suggest_button.visible = not texts.is_empty()
	close_suggestions()


## Opens the list, with the first suggestion reached.
func open_suggestions() -> void:
	if _suggestions.is_empty():
		return
	for child: Node in _suggestion_list.get_children():
		_suggestion_list.remove_child(child)
		child.queue_free()
	for index: int in _suggestions.size():
		var button: Button = Button.new()
		button.text = _suggestions[index]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.theme_type_variation = &"SuggestionItem"
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_on_suggestion_pressed.bind(index))
		_suggestion_list.add_child(button)
	_suggestion_index = 0
	_suggestion_box.visible = true
	_draw_suggestion_index()


func close_suggestions() -> void:
	_suggestion_box.visible = false


func suggestions_open() -> bool:
	return _suggestion_box.visible


## The suggestions as listed, for tests.
func suggestion_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child: Node in _suggestion_list.get_children():
		buttons.append(child as Button)
	return buttons


func suggest_button() -> Button:
	return _suggest_button


## Puts suggestion `index` in the box, ready to send, and closes the list.
## Nothing is sent: the player presses Enter or SEND.
func choose_suggestion(index: int) -> void:
	if index < 0 or index >= _suggestions.size():
		return
	_field.text = _suggestions[index]
	_field.caret_column = _field.text.length()
	close_suggestions()
	_field.grab_focus()


func _draw_suggestion_index() -> void:
	var buttons: Array[Button] = suggestion_buttons()
	for index: int in buttons.size():
		buttons[index].set_pressed_no_signal(index == _suggestion_index)


## Shows BLOCK or UNBLOCK for the player this chat is with.
func show_block_state(is_blocked: bool) -> void:
	_is_blocked = is_blocked
	_block_button.visible = true
	if is_blocked:
		_block_button.text = UNBLOCK_CAPTION
		_block_button.tooltip_text = "Show their messages again"
	else:
		_block_button.text = BLOCK_CAPTION
		_block_button.tooltip_text = TermTips.fit("Drop their messages. They are not told.")


func block_button() -> Button:
	return _block_button


## MEMBERS, shown in a chat room's bar.
func members_button() -> Button:
	return _members_button


## The dark box the lines are in. A room's MEMBERS box is pinned to its top
## right corner (D283).
func message_box() -> Control:
	return _message_box


## LEAVE, shown in a chat room's bar.
func leave_button() -> Button:
	return _leave_button


## Lights MEMBERS while the room's members are showing.
func show_members_open(is_open: bool) -> void:
	_members_button.set_pressed_no_signal(is_open)


## What became of the last thing typed: an empty `reason` means it went, so the
## box empties; otherwise the reason is shown and the text is kept.
func show_send_result(reason: String) -> void:
	_refusal.visible = not reason.is_empty()
	_refusal.text = "Not sent: %s" % reason
	if reason.is_empty():
		_field.clear()


func recipient_id() -> StringName:
	return _recipient_id


## The lines as drawn, for tests.
func line_texts() -> PackedStringArray:
	var texts: PackedStringArray = []
	for child: Node in _lines.get_children():
		if child != _empty:
			texts.append((child as Label).text)
	return texts


## The line controls themselves, for the test that every one is a Label.
func line_controls() -> Array[Control]:
	var controls: Array[Control] = []
	for child: Node in _lines.get_children():
		if child != _empty:
			controls.append(child as Control)
	return controls


## The name in the bar, in full, however much of it is showing.
func title_text() -> String:
	return _title.full_text()


## The faint words after the name, empty when there are none.
func detail_text() -> String:
	return _detail.text if _detail.visible else ""


## The picture in the bar's square, or null while it shows the letter.
func avatar_picture() -> Texture2D:
	return _avatar.texture if _avatar.visible else null


## The letter in the bar's square, empty when it is blank.
func avatar_letter() -> String:
	return _letter.text


## The name label itself, for the tests of cutting and scrolling.
func title_label() -> MarqueeLabel:
	return _title


func field() -> LineEdit:
	return _field


func send_button() -> Button:
	return _send_button


func refusal_text() -> String:
	return _refusal.text if _refusal.visible else ""


func _submit() -> void:
	if _field.text.strip_edges().is_empty():
		return
	used.emit(_recipient_id)
	message_submitted.emit(_recipient_id, _field.text)


func _on_block_button_pressed() -> void:
	block_toggled.emit(_recipient_id, not _is_blocked)


func _on_members_button_pressed() -> void:
	members_requested.emit(_recipient_id)


func _on_leave_button_pressed() -> void:
	leave_requested.emit(_recipient_id)


## A right-click on the bar that no button took: a room's menu.
func _on_header_gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_RIGHT:
		return
	if not ChatRooms.is_room_id(_recipient_id):
		return
	_header.accept_event()
	room_menu_requested.emit(_recipient_id, get_global_mouse_position())


## SEND puts the cursor back in the box, as Enter leaves it there
## (`keep_editing_on_text_submit` in the scene), so a second message can be
## typed straight away. SEND takes no focus itself, but clicking it ends the
## box's editing, so it has to be started again.
func _on_send_button_pressed() -> void:
	_submit()
	_field.grab_focus()
	_field.edit()


func _on_field_text_submitted(_text: String) -> void:
	_submit()


func _on_suggest_button_pressed() -> void:
	if suggestions_open():
		close_suggestions()
	else:
		open_suggestions()


func _on_suggestion_pressed(index: int) -> void:
	choose_suggestion(index)


## `/?` alone opens the list; typing anything else closes it.
func _on_field_text_changed(text: String) -> void:
	if _suggestions.is_empty():
		return
	if text.strip_edges() == SUGGESTIONS_COMMAND:
		open_suggestions()
	else:
		close_suggestions()


## While the list is open, Up and Down move through it, Enter chooses, and
## Escape closes it and clears the `/?`. Accepting the key here keeps it from
## the box, so Enter does not also send.
func _on_field_gui_input(event: InputEvent) -> void:
	if not suggestions_open():
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_DOWN:
			_suggestion_index = (_suggestion_index + 1) % _suggestions.size()
			_draw_suggestion_index()
		KEY_UP:
			_suggestion_index = (_suggestion_index + _suggestions.size() - 1) % _suggestions.size()
			_draw_suggestion_index()
		KEY_ENTER, KEY_KP_ENTER:
			choose_suggestion(_suggestion_index)
		KEY_ESCAPE:
			close_suggestions()
			if _field.text.strip_edges() == SUGGESTIONS_COMMAND:
				_field.clear()
		_:
			return
	_field.accept_event()


func _on_field_focus_entered() -> void:
	used.emit(_recipient_id)


## A new line made the history taller: keep the newest in view.
func _on_scroll_bar_changed() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
