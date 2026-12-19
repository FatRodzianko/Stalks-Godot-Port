class_name NewsPanel
extends Control
## The year's special event, put in front of the player when the year turns.
##
## **Why this exists.** The event description lives in a strip along the top of
## the board, where it is easy to miss entirely - and it is the one thing each
## year that changes the market under you. Reported from play on 2026-11-17.
## Showing it in the middle of the screen once a year makes it news rather than
## furniture. See docs/decisions.md D101.
##
## **This is new, not a port.** The original game had nothing like it; the event
## only ever appeared in its top strip. Recorded in original-game-audit.md §18
## with the rest of the things this port added.
##
## **It appears every year**, which in practice means every year: there is one
## event a year and the pool refills, so a year with none needs all nine
## targetable stalks bankrupt at once. That case still gets a panel saying so,
## rather than being silently skipped - in the one game where everything has
## already gone wrong, a missing panel would read as a second thing broken.
##
## **It scrolls when it must** (decisions.md D342). A long news item under a
## StalkleHeads year in review ran off the bottom of the screen. So the title
## and the year in review's heading stay at the top, Don't show again and Close
## stay at the bottom, and everything between them is in a `FittedScroll`
## that is only as tall as it needs to be, up to what the screen has room for.
## The scroll bar shows only when the content is taller than that. Until D379
## this had its own copy of that sum, which fitted twice and then stopped: a
## year in review whose text was laid out later kept a scroll taller than its
## content, an empty band above Don't show again.
##
## **With a year in review, a dark rule parts the news from Don't show again**
## (D379), the rule that is under the headline. A base-game panel has none and
## is drawn as before.
##
## Built as a widget rather than Godot's `AcceptDialog` for the same reason
## `ConfirmPanel` is: that opens a real operating-system window, which escapes
## the 640x360 viewport and breaks the pixel grid (decisions.md D40).


## The player has read it and closed it.
signal dismissed

## A company named in what the news did was clicked (decisions.md D444). The
## panel does not close itself: whoever opens the page closes it.
signal company_requested(stalk_id: StringName)


## What the game calls a year with nothing in it. The same sentence the top
## strip uses, so the two never disagree.
const NOTHING_HAPPENED: String = "No special event this year."


## How wide the dialog is while it carries a year digest, in pixels: the
## digest's three columns (design §6.3, decisions.md D344).
const DIGEST_WIDTH: int = YearDigestPanel.WIDE_CHARS * CellRow.CELL_WIDTH

## Space kept free above and below the dialog when it is as tall as the screen
## allows, in pixels, so its border is never at the screen's edge.
const SCREEN_MARGIN: int = 8


@onready var _dialog: PanelContainer = %Dialog
@onready var _header_slot: VBoxContainer = %HeaderSlot
@onready var _header_rule: HSeparator = %HeaderRule
@onready var _scroll: FittedScroll = %Scroll
## True when `show_news` had no news to show and said so.
var _quiet: bool = false

@onready var _scroll_body: VBoxContainer = %ScrollBody
@onready var _digest_slot: VBoxContainer = %DigestSlot
@onready var _news_rule: HSeparator = %NewsRule
@onready var _foot_rule: HSeparator = %FootRule
@onready var _description: Label = %Description
@onready var _headline_rule: HSeparator = %HeadlineRule
@onready var _body: Label = %Body
@onready var _effect: NewsEffectLine = %Effect
@onready var _squeeze_text: Label = %SqueezeText
@onready var _squeeze_effects: ColoredLines = %SqueezeEffects
@onready var _close_button: Button = %CloseButton
@onready var _dont_show_again: CheckBox = %DontShowAgain


func _ready() -> void:
	_close_button.pressed.connect(close)
	_dont_show_again.toggled.connect(_on_dont_show_again_toggled)
	_effect.company_requested.connect(_on_effect_company_requested)
	_squeeze_effects.company_requested.connect(_on_effect_company_requested)
	_scroll.setup(_dialog, self)
	hide()


## Whether a player has asked not to see this again.
##
## Read from the settings file rather than remembered in the panel, because the
## answer outlives the match: "the rest of the game, and future games".
static func is_wanted() -> bool:
	return UserSettings.load_from().show_news


## Saves the choice the moment it is made, not on closing.
##
## A player who ticks the box and then shuts the game down another way - Alt+F4
## on a fullscreen window, say - still gets what they asked for next time.
func _on_dont_show_again_toggled(dont: bool) -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.show_news = not dont
	stored.save_to()


## Puts the year's news up.
##
## `description` is the event's own text and `effect` is what it did to which
## stalk. Both empty means a quiet year, and the panel says so.
##
## `body` is for news with a headline: `description` is then the headline and
## `body` the text under it, with a dark rule between them (decisions.md D344).
## Without a headline, or without text under it, there is one block and no
## rule.
##
## `effect_change` colors the effect line by its direction, as the top strip
## does: green above 0, red below, plain at 0 (decisions.md D398).
##
## `effect_markup` is `effect` with its company a link (D444,
## `YearEventText.effect_markup`). The base game gives none: it has no company
## pages, so its line is plain words.
func show_news(
	description: String, effect: String, body: String = "", effect_change: int = 0, effect_markup: String = ""
) -> void:
	var quiet: bool = description.strip_edges().is_empty()
	_quiet = quiet
	_description.visible = true
	_description.text = NOTHING_HAPPENED if quiet else description
	_squeeze_text.visible = false
	_squeeze_effects.show_lines([] as PackedStringArray, [] as PackedInt32Array)
	var has_body: bool = not quiet and not body.strip_edges().is_empty()
	_body.text = body if has_body else ""
	_body.visible = has_body
	_headline_rule.visible = has_body
	if effect_change == 0:
		_effect.show_plain(effect.strip_edges())
	elif effect_markup.is_empty():
		_effect.show_effect(NewsEffectLine.escaped(effect), effect_change)
	else:
		_effect.show_effect(effect_markup, effect_change)

	# Shows the setting as it is. It used to open unticked every time (D101),
	# but a player who had turned the panel off and opened it by hand then saw
	# the box clear, and had to tick and untick it to keep their choice
	# (play test, 2026-11-22, decisions.md D183).
	_dont_show_again.set_pressed_no_signal(not is_wanted())

	show()
	_scroll.fit_soon()
	# Wrapped text only knows its height once it has been laid out at its
	# width, so the fit is made again after the next layout pass.
	# The close button takes focus, so Enter or Space gets rid of it without
	# the player having to find the mouse. Not the tick box, which Space would
	# then toggle by accident.
	_close_button.grab_focus()


## Puts a StalkleHeads year digest above the year's event, for every year from
## now on (design §6.3: "in StalkleHeads it carries more"). The panel keeps
## owning when it opens and the Don't-show-again choice; the digest is only
## more to read once it does. A base-game match never calls this, and its
## panel is unchanged.
## A bright rule separates the digest from the year's event below it (D342),
## and a dark one the event from Don't show again (D379).
func set_digest(digest: Control) -> void:
	for child: Node in _digest_slot.get_children():
		_digest_slot.remove_child(child)
		child.queue_free()
	_digest_slot.add_child(digest)
	_digest_slot.visible = true
	_news_rule.visible = true
	_foot_rule.visible = true
	_dialog.custom_minimum_size.x = DIGEST_WIDTH


## Moves the digest's own heading row to the top of the dialog, above a bright
## rule, so it stays in view while the rest scrolls (D342). Called after
## `set_digest`, once the digest is ready and its row can be found. The row is
## moved, not copied: the digest still fills it each year.
func set_header(header: Control) -> void:
	header.reparent(_header_slot, false)
	_header_slot.visible = true
	_header_rule.visible = true


## Whether the content is taller than the room it has. For tests.
func is_scrolling() -> bool:
	return _scroll.is_scrolling()


func _on_effect_company_requested(stalk_id: StringName) -> void:
	company_requested.emit(stalk_id)


func close() -> void:
	if not visible:
		return
	hide()
	dismissed.emit()


func is_open() -> bool:
	return visible


## Puts a short squeeze under the news just shown by `show_news`: its sentence,
## colored by `sentence_change`, then what each squeeze did (`effects`, markup
## with each company a link, D444), one line each in
## the color of the change at its place (decisions.md D398). In a year with no
## market news the sentence stands where the news would.
func show_squeeze(
	sentence: String, sentence_change: int, effects: PackedStringArray, changes: PackedInt32Array
) -> void:
	var has_sentence: bool = not sentence.strip_edges().is_empty()
	_squeeze_text.text = sentence
	_squeeze_text.visible = has_sentence
	_squeeze_text.add_theme_color_override("font_color", Palette.for_change(sentence_change))
	_squeeze_effects.show_lines(effects, changes)
	if has_sentence and _quiet:
		_description.visible = false


## The squeeze's sentence and what it did, as shown, top to bottom. For tests.
func squeeze_texts() -> PackedStringArray:
	var out: PackedStringArray = []
	if _squeeze_text.visible:
		out.append(_squeeze_text.text)
	if _squeeze_effects.visible:
		out.append_array(_squeeze_effects.lines_text())
	return out


## The text on display, the headline and the text under it a line apart. For
## tests.
func description_text() -> String:
	if _body.visible:
		return "%s\n%s" % [_description.text, _body.text]
	return _description.text


## Whether the dark rule between the headline and its text shows. For tests.
func has_headline_rule() -> bool:
	return _headline_rule.visible


## **Clicking anywhere closes it, not only the button.**
##
## The button is there to be obvious the first time. After that this is read
## once a year, every year, and hunting for a small target each time would be a
## toll. The whole panel takes mouse input, so a click that lands on the dim,
## on the text, or on the heading all do the same thing.
##
## **The scroll wheel is not a click.** Godot reports each wheel notch as a
## mouse button press, so the first notch used to close the panel and the next
## ones scrolled whatever list was behind it. The wheel is now swallowed while
## the panel is open: it neither closes it nor reaches the screen behind.
func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null:
		return
	accept_event()
	if not click.pressed or _is_wheel(click.button_index):
		return
	close()


static func _is_wheel(button: MouseButton) -> bool:
	return button in [
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT,
	]


## The scrolling part. For tests.
func scroll() -> ScrollContainer:
	return _scroll


## The parts that stay put: the heading slot and the footer. For tests.
func header_slot() -> VBoxContainer:
	return _header_slot


## The tick box. For tests.
func dont_show_again_box() -> CheckBox:
	return _dont_show_again


## Escape closes it too, matching every other panel in the game.
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_ESCAPE:
		return
	accept_event()
	close()
