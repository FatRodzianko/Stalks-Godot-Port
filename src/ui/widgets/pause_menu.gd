class_name PauseMenu
extends Control
## The overlay Escape puts over a match.
##
## **It pauses nothing**, and neither did the original's. A year only advances
## when every player presses Ready, so there is no clock to stop — and in a
## multiplayer game stopping one would be a way to stall everybody else. What
## this is for is the three things a player mid-match otherwise cannot do:
## change a setting, leave to the title screen, and close the game. It also
## holds two things to read: the match year by year (D308), and a glossary of
## the financial terms the game uses (D415).
##
## It used to say so on screen, in a written-for-the-purpose line. Removed on
## 2026-11-16: the game's voice belongs to its author and is not something to
## improvise around, and a panel headed PAUSED that pauses nothing is a quirk
## a player works out in one match anyway.
##
## **Why it has to exist at all.** In fullscreen there is no window to close.
## Without this, and without the title screen's quit button, the only way out
## of a running match is Alt+F4.
##
## **Settings is a button, not a row of controls.** The original's pause menu
## had a Settings button that swapped in the same panel as the title screen,
## and this does the same with the same `SettingsPanel` widget — sound,
## resolution and fullscreen. A volume slider sitting on the pause menu by
## itself was the first attempt and it answered only a third of the question.
##
## It decides nothing. Each button says what was asked for and the screen host
## does it — including the leave confirmation, which lives there because the
## session this would abandon lives there too.


## Close this and carry on playing.
signal resume_requested

## Go back to the title screen. The host asks before acting: leaving a match
## cannot be undone.
signal leave_requested

## Close the game. The host asks first, for the same reason it asks about
## leaving: both are a press away from ending the session you are in.
signal quit_requested

## Show the result screen. Offered only in a match played on past its end
## (D308), which never reaches that screen by itself.
signal results_requested

## Save the match under this name (D452). The screen host checks for a save of
## the same name, asks before replacing it, and writes the file; it answers
## with `show_save_result`.
signal save_requested(save_name: String)


## What the save page says under the name until something has been saved.
## Placeholder wording, for the owner to reword.
const SAVE_NOTE: String = "Saved on this computer. A save with the same name is replaced."


@onready var _buttons_page: VBoxContainer = %ButtonsPage
@onready var _settings_page: VBoxContainer = %SettingsPage
@onready var _resume_button: Button = %ResumeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _leave_button: Button = %LeaveButton
@onready var _quit_button: Button = %QuitButton
@onready var _back_button: Button = %BackButton
@onready var _settings: SettingsPanel = %Settings
@onready var _history_button: Button = %HistoryButton
@onready var _results_button: Button = %ResultsButton
@onready var _history_page: VBoxContainer = %HistoryPage
@onready var _history_header_slot: MarginContainer = %HistoryHeaderSlot
@onready var _history_list: VBoxContainer = %HistoryList
@onready var _history_back_button: Button = %HistoryBackButton
@onready var _glossary_button: Button = %GlossaryButton
@onready var _glossary_page: VBoxContainer = %GlossaryPage
@onready var _glossary_scroll: ScrollContainer = %GlossaryScroll
@onready var _glossary_list: VBoxContainer = %GlossaryList
@onready var _glossary_back_button: Button = %GlossaryBackButton
@onready var _save_button: Button = %SaveButton
@onready var _save_page: VBoxContainer = %SavePage
@onready var _save_name_field: LineEdit = %SaveNameField
@onready var _save_note: Label = %SaveNote
@onready var _save_confirm_button: Button = %SaveConfirmButton
@onready var _save_back_button: Button = %SaveBackButton

## The match under this menu, for its year-by-year page. Read when the page is
## shown, never copied, so the page is always up to date.
var _state: GameState = null
var _player_id: StringName = &""


func _ready() -> void:
	_resume_button.pressed.connect(_on_resume_pressed)
	_settings_button.pressed.connect(show_settings)
	_leave_button.pressed.connect(_on_leave_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	_back_button.pressed.connect(show_buttons)
	_history_button.pressed.connect(show_history)
	_history_back_button.pressed.connect(show_buttons)
	_results_button.pressed.connect(_on_results_pressed)
	_glossary_button.pressed.connect(show_glossary)
	_glossary_back_button.pressed.connect(show_buttons)
	_save_button.pressed.connect(show_save_page)
	_save_back_button.pressed.connect(show_buttons)
	_save_confirm_button.pressed.connect(_on_save_confirm_button_pressed)
	_save_name_field.text_submitted.connect(_on_save_name_field_text_submitted)
	YearHistory.add_header(_history_header_slot)
	close()


## Shows the menu, always on its first page.
##
## Reopening on whatever page it was left on would mean Escape sometimes
## produced a settings panel and sometimes a menu, for no reason the player
## could see.
func open() -> void:
	show_buttons()
	visible = true
	# The harmless button takes focus, so Enter or Space on a keyboard cannot
	# land on the one that ends the match.
	_resume_button.grab_focus()


func close() -> void:
	visible = false


## Tells the menu which match it is over, before `open`. RESULTS shows only in a
## match played on past its end (D308); the year-by-year page is in every match.
func show_match(state: GameState, player_id: StringName) -> void:
	_state = state
	_player_id = player_id
	_results_button.visible = state != null and state.continued


func is_open() -> bool:
	return visible


## Shows SAVE GAME, for a match this player can save. Only a game played alone
## until the host's half of saving is built (save-load plan, phase 2); a client
## never, because the host holds the match.
func offer_save(can_save: bool) -> void:
	_save_button.visible = can_save


## Whether SAVE GAME is on offer. For tests.
func save_is_offered() -> bool:
	return _save_button.visible


## Swaps in the save page, with a name already offered: the game and its year
## (`SaveGame.default_name`), which the player can keep or type over.
func show_save_page() -> void:
	_buttons_page.visible = false
	_settings_page.visible = false
	_history_page.visible = false
	_glossary_page.visible = false
	_save_page.visible = true
	_save_name_field.text = SaveGame.default_name(_state)
	show_save_result(SAVE_NOTE)
	_save_name_field.grab_focus()
	_save_name_field.select_all()


## True when the save page is the one on display.
func is_showing_save_page() -> bool:
	return _save_page.visible


## What happened to a save: written, or why not. The screen host's answer to
## `save_requested`. A save that was written says so in yellow (`Caution`), so
## the player sees that something happened; anything else stays `Faint`.
func show_save_result(message: String, saved: bool = false) -> void:
	_save_note.text = message
	if saved:
		_save_note.theme_type_variation = &"Caution"
	else:
		_save_note.theme_type_variation = &"Faint"


## The save note's look, by Theme type variation. For tests.
func save_note_style() -> StringName:
	return _save_note.theme_type_variation


## The save page's name field. For tests.
func save_name_field() -> LineEdit:
	return _save_name_field


## What the save page says under the name. For tests.
func save_note() -> String:
	return _save_note.text


func _on_save_confirm_button_pressed() -> void:
	save_requested.emit(_save_name_field.text)


func _on_save_name_field_text_submitted(_text: String) -> void:
	_on_save_confirm_button_pressed()


## True when the settings page is the one on display.
func is_showing_settings() -> bool:
	return _settings_page.visible


## True when the year-by-year page is the one on display.
func is_showing_history() -> bool:
	return _history_page.visible


func show_buttons() -> void:
	_save_page.visible = false
	_buttons_page.visible = true
	_settings_page.visible = false
	_history_page.visible = false
	_glossary_page.visible = false


## Swaps in the glossary of financial terms, always from its top (D415).
## Built like the year-by-year page: a list filled on the way in, in a scroll
## box, with BACK under it.
func show_glossary() -> void:
	_save_page.visible = false
	GlossaryList.fill(_glossary_list)
	_glossary_scroll.scroll_vertical = 0
	_buttons_page.visible = false
	_settings_page.visible = false
	_history_page.visible = false
	_glossary_page.visible = true
	_glossary_back_button.grab_focus()


## The glossary with `term` as the first line of its window (D416): what a
## right-click on a term in the game opens. A term the list does not have
## leaves the page at its top. The list is laid out a frame after it is
## filled, so the scroll waits for that.
func show_glossary_at(term: String) -> void:
	show_glossary()
	await get_tree().process_frame
	if not is_showing_glossary():
		return
	for row: Node in _glossary_list.get_children():
		var label: Label = row as Label
		if label != null and label.text == term:
			_glossary_scroll.scroll_vertical = int(label.position.y)
			return


## True when the glossary is the page on display.
func is_showing_glossary() -> bool:
	return _glossary_page.visible


## The glossary's scroll box. For the shot tool and tests.
func glossary_scroll() -> ScrollContainer:
	return _glossary_scroll


## Everything on the glossary page, in order. For tests.
func glossary_rows() -> Array[Node]:
	return _glossary_list.get_children()


## Swaps in the year-by-year list: the same list as the result screen's YEAR BY
## YEAR tab, filled fresh from the match each time, so a player can follow the
## years of a match still being played - the owner's request alongside D308.
func show_history() -> void:
	_save_page.visible = false
	YearHistory.fill(_history_list, _state, _player_id)
	_buttons_page.visible = false
	_settings_page.visible = false
	_history_page.visible = true
	_history_back_button.grab_focus()


## The rows on the year-by-year page. For tests.
func history_rows() -> Array[Node]:
	return _history_list.get_children()


## Whether RESULTS is on offer. For tests.
func results_is_offered() -> bool:
	return _results_button.visible


## Swaps in the shared settings panel.
##
## Refreshed on the way in because the title screen shows the same controls and
## may have changed something since this was last opened.
func show_settings() -> void:
	_save_page.visible = false
	_settings.refresh()
	_buttons_page.visible = false
	_history_page.visible = false
	_settings_page.visible = true
	_back_button.grab_focus()


## The settings panel. For tests.
func settings_panel() -> SettingsPanel:
	return _settings


func _on_resume_pressed() -> void:
	close()
	resume_requested.emit()


func _on_results_pressed() -> void:
	close()
	results_requested.emit()


func _on_leave_pressed() -> void:
	close()
	leave_requested.emit()


## Closes on the way out, like the leave button, because the screen host asks
## before acting now and the question should not come up behind this menu. It
## used to leave itself open on the grounds that the game was about to go away
## anyway, which stopped being true when the press stopped being final.
func _on_quit_pressed() -> void:
	close()
	quit_requested.emit()


## Escape backs out one step: from settings, the year-by-year page or the glossary to the
## buttons, from the buttons to the game. The key that opens the menu is the key that gets rid of it.
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_ESCAPE:
		return
	accept_event()
	if is_showing_settings() or is_showing_history() or is_showing_glossary():
		show_buttons()
		return
	_on_resume_pressed()
