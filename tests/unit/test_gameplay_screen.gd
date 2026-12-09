extends GutTest
## Scene-tree tests driving the real gameplay screen.
##
## These instantiate the actual .tscn, inject a session, and interact through the
## real controls — typing into a LineEdit and pressing a Button — rather than
## calling the session directly. That is what makes them worth having: they prove
## the *wiring* works, which no amount of simulation testing can.
##
## See docs/testing.md.

const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")

var _screen: Control
var _session: LocalSession


## What was in the real settings file before these tests ran.
##
## Several of them write to it, and it is shared with the game. The third time
## this guard has been needed in this suite, after `test_crt_overlay.gd` and
## `test_stage.gd`: without it a test inherits however the machine was last
## played and passes or fails on that.
var _saved_user: UserSettings


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	var known: UserSettings = UserSettings.load_from()
	known.show_news = true
	known.save_to()

	var library: ContentLibrary = ContentLibrary.load_from()

	var settings: GameSettings = GameSettings.new()
	settings.max_years = 10
	settings.player_count = 1
	settings.rng_seed = 20261114
	_session = LocalSession.create(settings, library)

	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)

	# A match opens at Year 0 with trading closed. Ready up once so these tests
	# start where a player actually trades.
	_session.set_ready(&"p0", true)


func after_each() -> void:
	_saved_user.save_to()


## The board goes read-only once you have readied up.
##
## `TradeRules` is what actually refuses the trade; this is the other half,
## which stops a player being invited to press something that will be refused.
## A single-player game is the sharpest version of the test: readying ends the
## year immediately, so the only way to observe the state is to look at the
## controls on the way through. See decisions.md D97.
func test_readying_up_greys_out_the_board() -> void:
	# A fresh year, with the player not yet ready and a stalk worth buying.
	var stalk: StalkState = _first_tradable_stalk()
	assert_not_null(stalk, "the fixture should have something to trade")

	var row: StalkRow = _stalk_row_for(stalk.id)
	assert_not_null(row, "the board should have a row for it")
	assert_false(row.buy_is_blocked(), "buying is open before readying")

	_player().is_ready = true
	_screen.refresh()

	assert_true(row.buy_is_blocked(), "and closed once ready")


func _stalk_row_for(stalk_id: StringName) -> StalkRow:
	for node: Node in _screen.get_node("%StalkList").get_children():
		var row: StalkRow = node as StalkRow
		if row != null and row.stalk_id() == stalk_id:
			return row
	return null


func _left_press() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	return click


# ------------------------------------------------------- the bar does not move

## The board laid out at the 640x360 design size, with year 0 readied.
##
## A `LocalSession` only ever holds one player, whatever `player_count` says
## (that is the lobby's limit, not a roster), so this was misnamed "two
## players" and readied a `p1` that does not exist. docs/test-audit.md FU12.
func _board_at_design_size() -> Control:
	var library: ContentLibrary = ContentLibrary.load_from()
	var settings: GameSettings = GameSettings.new()
	settings.max_years = 10
	settings.player_count = 2
	settings.loans_enabled = true
	settings.rng_seed = 555

	var session: LocalSession = LocalSession.create(settings, library)
	var screen: Control = ScreenScene.instantiate()
	screen.setup(session)
	add_child_autofree(session)
	add_child_autofree(screen)
	screen.size = Vector2(640, 360)

	for player: PlayerState in session.state().players:
		session.set_ready(player.id, true)
	return screen


## Asking for a yeehaw must not resize the panel it lives in.
##
## The button's caption changes and a note appears beside it, and the top bar is
## a row — so without a floor on the width, the yeehaw corner grows and shoves
## the event text along with it. Reported from play on 2026-11-17: the event
## text visibly re-flows the moment somebody asks.
func test_asking_for_a_yeehaw_does_not_move_the_event_text() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var bar: Control = screen.get_node("Root/TopBar")
	var yeehaw: Control = screen.get_node("Root/TopBar/YeehawPanel")
	var event: Control = screen.get_node("Root/TopBar/EventPanel")
	var yeehaw_before: float = yeehaw.size.x
	var event_before: float = event.size.x
	var bar_height_before: float = bar.size.y

	# Asked for by somebody who is not in this game, because a `LocalSession`
	# only ever has the one player - the count on the settings is the lobby's
	# limit, not a roster. The screen then writes "Somebody wants a yeehaw!",
	# which is the shape of the note that does the damage: in a real game it
	# carries a player's name and gets longer still.
	(screen.session() as LocalSession).state().yeehaw_requested_by = &"someone"
	screen.refresh()
	await wait_process_frames(2)

	assert_eq(yeehaw.size.x, yeehaw_before, "the yeehaw corner keeps its width")
	assert_eq(event.size.x, event_before, "so the event text does not re-flow")
	# The other axis, which is where the first fix for this pushed the problem.
	# The note wraps to a second line inside the narrow panel rather than making
	# the panel wider, so the button above it must give up the height instead of
	# the bar growing.
	assert_eq(bar.size.y, bar_height_before, "and the top bar keeps its height")


## The message and both buttons share the bar's middle, loan or no loan.
##
## Reported from play on 2026-11-22: a one-line message ("Dividends $375") sat
## on the second of four reserved lines, above the middle, and the LOANS button
## jumped half a line up whenever "Min" appeared under it. The message is now
## centred in its two lines, and the button is the middle of three fixed lines
## (a blank one above, "Min" below, both always present). D175.
func test_the_message_and_both_buttons_share_the_bar_middle() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)
	var session: LocalSession = screen.session()
	var bar: Control = screen.get_node("Root/BottomBar/Bar")
	var info: Label = screen.get_node("%InfoLabel")
	var loan: Control = screen.get_node("%LoanButton")
	var ready_button: Control = screen.get_node("%ReadyButton")
	var height_before: float = bar.size.y

	for owed: bool in [false, true]:
		if owed:
			# Year 0 is closed to trading and borrowing.
			session.set_ready(&"p0", true)
			session.request_loan(&"p0", LoanRules.max_loan_for(session.state().player_by_id(&"p0")))
			screen.refresh()
			await wait_process_frames(2)
			assert_ne((screen.get_node("%LoanMinLabel") as Label).text, "", "the Min line shows")
		var middle: float = bar.global_position.y + bar.size.y * 0.5
		assert_eq(info.vertical_alignment, VERTICAL_ALIGNMENT_CENTER, "text centred in its lines")
		assert_almost_eq(info.global_position.y + info.size.y * 0.5, middle, 1.0,
			"message centred, owed=%s" % owed)
		assert_almost_eq(loan.global_position.y + loan.size.y * 0.5, middle, 1.0,
			"loan button centred, owed=%s" % owed)
		assert_almost_eq(ready_button.global_position.y + ready_button.size.y * 0.5, middle, 1.0,
			"ready button centred, owed=%s" % owed)
	assert_eq(bar.size.y, height_before, "and the bar keeps its height")


## The top bar is the same height whatever the year's event says.
##
## The same rule D63 set for the bottom bar, applied to the top one: a panel
## that is tall only when it has a lot to say shoves everything below it up and
## down as the years pass. The reserve is three lines of description plus the
## effect line, held whether or not they are used.
func test_the_top_bar_holds_one_height_for_every_event() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var bar: Control = screen.get_node("Root/TopBar")
	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text("")
	await wait_process_frames(1)
	var empty_height: float = bar.size.y

	for event: SpecialEventDefinition in ContentLibrary.load_from().all_events():
		flavour.set_full_text(event.flavour_text)
		await wait_process_frames(1)
		assert_eq(
			bar.size.y, empty_height,
			"the bar moved for %s" % event.id
		)


## Every description reaches the player in full, whatever its length.
##
## **The strip along the top no longer has to hold it.** Since the news panel
## was added (decisions.md D101) the strip is a reminder of news already
## delivered, so it clips at two lines and scrolls on hover. Twenty of the
## ninety clip there, by design. What must never be cut is the panel, and this
## is what says so.
func test_every_description_reaches_the_player_whole() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var panel: NewsPanel = screen.news_panel()
	assert_not_null(panel, "the screen builds one")

	for event: SpecialEventDefinition in ContentLibrary.load_from().all_events():
		panel.show_news(event.flavour_text, "Something fell by 10")
		await wait_process_frames(1)
		assert_eq(
			panel.description_text(), event.flavour_text,
			"%s was altered on the way to the panel" % event.id
		)


# ----------------------------------------------------- the year's news panel

func test_a_quiet_year_still_gets_a_panel_and_says_so() -> void:
	# Every year, so the rhythm never changes. A year with nothing in it says
	# nothing happened rather than being silently skipped, which would read as
	# the panel being broken.
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var panel: NewsPanel = screen.news_panel()
	panel.show_news("", "")

	assert_true(panel.is_open())
	assert_eq(panel.description_text(), NewsPanel.NOTHING_HAPPENED)


func test_the_close_button_gets_rid_of_it() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var panel: NewsPanel = screen.news_panel()
	panel.show_news("Monorail train cars installed with no brakes.", "")
	await wait_process_frames(1)
	watch_signals(panel)

	(panel.get_node("%CloseButton") as Button).pressed.emit()

	assert_false(panel.is_open())
	assert_signal_emitted(panel, "dismissed")


func test_closing_it_twice_only_counts_once() -> void:
	# A click and the button can land in the same frame.
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var panel: NewsPanel = screen.news_panel()
	panel.show_news("Monorail train cars installed with no brakes.", "")
	watch_signals(panel)

	panel.close()
	panel.close()

	assert_signal_emit_count(panel, "dismissed", 1)


## It is meant to be in the way. A panel the board can be used around is one
## that gets ignored, which is the fault it exists to fix.
func test_it_blocks_the_board_behind_it() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	assert_eq(
		screen.news_panel().mouse_filter, Control.MOUSE_FILTER_STOP,
		"it takes the clicks rather than letting them through"
	)


## The scroll wheel neither closes it nor reaches the board behind (AU): Godot
## sends each notch as a mouse button press, and the first used to close it.
func test_the_scroll_wheel_does_not_close_it() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)
	var panel: NewsPanel = screen.news_panel()
	panel.show_news("Monorail train cars installed with no brakes.", "")
	for button: MouseButton in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var notch := InputEventMouseButton.new()
		notch.button_index = button
		notch.pressed = true
		panel._gui_input(notch)
	assert_true(panel.is_open(), "still open after the wheel")

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	panel._gui_input(click)
	assert_false(panel.is_open(), "a click still closes it")


# ------------------------------------------ not showing the news again

## Remembered, and saved on the tick, not on the close.
##
## A player who ticks the box and then quits another way - Alt+F4 on a
## fullscreen window - still gets what they asked for next time.
func test_ticking_dont_show_again_is_remembered() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)
	var panel: NewsPanel = screen.news_panel()
	panel.show_news("Monorail train cars installed with no brakes.", "")

	panel.dont_show_again_box().button_pressed = true

	assert_true(panel.is_open(), "still open")
	assert_false(UserSettings.load_from().show_news, "and already saved")
	assert_false(NewsPanel.is_wanted())


## The box shows the setting as it stands (decisions.md D183): clear while
## the news is wanted...
func test_the_box_is_clear_while_the_news_is_wanted() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)
	var panel: NewsPanel = screen.news_panel()

	panel.show_news("Monorail train cars installed with no brakes.", "")
	panel.dont_show_again_box().button_pressed = true
	panel.close()

	var stored: UserSettings = UserSettings.load_from()
	stored.show_news = true
	stored.save_to()
	panel.show_news("Monorail train cars installed with no brakes.", "")

	assert_false(panel.dont_show_again_box().button_pressed)


## ...and ticked when the player turned it off and opened it by hand, so
## closing it again keeps their choice without touching the box.
func test_the_box_is_ticked_when_the_news_was_turned_off() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)
	var panel: NewsPanel = screen.news_panel()
	var stored: UserSettings = UserSettings.load_from()
	stored.show_news = false
	stored.save_to()

	panel.show_news("Monorail train cars installed with no brakes.", "")
	assert_true(panel.dont_show_again_box().button_pressed)
	panel.close()
	assert_false(UserSettings.load_from().show_news, "still off after closing")


## Settings is the way back. Without it the tick box is a one-way door.
func test_settings_can_turn_the_news_back_on() -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.show_news = false
	stored.save_to()

	var panel: SettingsPanel = preload(
		"res://src/ui/widgets/settings_panel.tscn"
	).instantiate()
	add_child_autofree(panel)
	await wait_process_frames(1)

	var box: CheckBox = panel.get_node("%NewsCheck")
	assert_false(box.button_pressed, "it shows the setting as it stands")

	box.button_pressed = true

	assert_true(UserSettings.load_from().show_news)


# ------------------------------------------------ more of a clipped description

func test_a_short_description_offers_nothing_more() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text("Monorail train cars installed with no brakes.")
	await wait_process_frames(1)

	assert_false(flavour.overflows(), "it all fits")


func test_a_clipped_description_offers_more_and_reopens_the_panel() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var long: String = (
		"After a hard day's night working (drinking and playing cards in the "
		+ "back of a strip club), your tummy grumbles and you need to poo. "
		+ "It's the first poo in a week, and you've been eating nothing but "
		+ "cured meats during that time."
	)
	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text(long)
	await wait_process_frames(1)
	assert_true(flavour.overflows(), "the strip cannot hold it")

	var panel: NewsPanel = screen.news_panel()
	panel.close()
	flavour.more_requested.emit()

	assert_true(panel.is_open(), "clicking it brings the panel back")
	assert_eq(panel.description_text(), long, "with the whole description")


## **The marker is in the text, which is what was asked for three times.**
##
## It was a column in a container first, which narrowed every line of the
## description; then an overlay, which sat on top of them. Both failed for the
## same reason - a `Label` wraps every line to one width, so there is no way to
## leave room on the last line only. In the text there is no box to align and
## nothing to cover. See decisions.md D107a.
func test_a_clipped_description_ends_with_the_marker_in_its_own_text() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text(_too_long_for_the_strip())
	await wait_process_frames(1)

	assert_true(flavour.overflows(), "the test needs a description that is cut")
	assert_true(
		flavour.text.contains(flavour.marker_markup()),
		"the marker should be in the strip's own text",
	)
	assert_true(
		flavour.marker_markup().contains("[color="),
		"and its word should be picked out from the description's colour",
	)
	assert_eq(
		flavour.get_node_or_null("%MoreButton"),
		null,
		"and there should be no button beside it",
	)


## The marker ends the last visible line rather than starting a new one.
func test_the_marker_ends_the_last_line_the_strip_shows() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text(_too_long_for_the_strip())
	await wait_process_frames(1)

	var lines: PackedStringArray = flavour.text.split("\n")
	assert_eq(lines.size(), flavour.max_lines_visible, "two lines, no more")
	assert_true(
		lines[lines.size() - 1].ends_with("[/url]"),
		"the marker should close the last line",
	)
	assert_false(lines[0].contains(ScrollingLabel.MARKER), "and not the first")


## Line and marker together still fit, which is the whole reason this widget
## does its own wrapping.
func test_the_marker_does_not_push_the_line_past_the_strip() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text(_too_long_for_the_strip())
	await wait_process_frames(1)

	var room: int = flavour.characters_per_line()
	assert_gt(room, 0, "the test needs a measured width")
	for line: String in flavour.text.split("\n"):
		var visible: String = line.replace(
			flavour.marker_markup(), ScrollingLabel.MARKER
		)
		assert_lte(visible.length(), room, "line too long: %s" % visible)


## A description that fits is left alone - no marker, nothing to click.
func test_a_description_that_fits_carries_no_marker() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text("Monorail train cars installed with no brakes.")
	await wait_process_frames(1)

	assert_false(flavour.overflows())
	assert_false(flavour.text.contains(ScrollingLabel.MARKER_WORD))


## Long enough to need a third line at any width the strip is ever given.
func _too_long_for_the_strip() -> String:
	return (
		"After a hard day's night working (drinking and playing cards in the "
		+ "back of a strip club), your tummy grumbles and you need to poo. "
		+ "It's the first poo in a week, and you've been eating nothing but "
		+ "cured meats during that time."
	)


# ------------------------------------------------------- a company's details

func test_opening_a_stalk_shows_its_name_and_description() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	_screen.show_stalk_details(stalk.id)

	var panel: StalkPanel = _screen.stalk_panel()
	assert_true(panel.is_open())
	assert_eq(
		(panel.get_node("%StalkName") as Label).text,
		stalk.definition.display_name
	)
	assert_eq(panel.description_text(), stalk.definition.description)


func test_a_stalk_nobody_holds_says_so() -> void:
	var stalk: StalkState = _first_named_stalk()
	_screen.show_stalk_details(stalk.id)

	assert_eq(_screen.stalk_panel().investors_text(), StalkPanel.NOBODY)


func test_a_holder_is_listed_as_an_investor() -> void:
	var stalk: StalkState = _first_named_stalk()
	_player().set_shares(stalk.id, 3)

	_screen.show_stalk_details(stalk.id)

	assert_eq(
		_screen.stalk_panel().investors_text(), _player().display_name
	)


## Names only, which is the whole rule. A client is told who is in a company
## and not how deep. See decisions.md D103.
func test_the_investor_list_never_says_how_much() -> void:
	var stalk: StalkState = _first_named_stalk()
	_player().set_shares(stalk.id, 4242)

	_screen.show_stalk_details(stalk.id)

	assert_false(
		_screen.stalk_panel().investors_text().contains("4242"),
		"the size of a position is nobody else's business"
	)


func test_selling_out_takes_you_off_the_investor_list() -> void:
	var stalk: StalkState = _first_named_stalk()
	_player().set_shares(stalk.id, 3)
	_player().set_shares(stalk.id, 0)

	_screen.show_stalk_details(stalk.id)

	assert_eq(_screen.stalk_panel().investors_text(), StalkPanel.NOBODY)


## Clicking the row is how it opens, and the row carries the id rather than
## itself so the screen never has to reach back into a widget.
func test_clicking_a_row_asks_for_its_details() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	var row: StalkRow = _stalk_row_for(stalk.id)
	assert_not_null(row)
	watch_signals(row)
	assert_false(_screen.stalk_panel().is_open(), "nothing is open before the click")

	# A real left press through the row's input handler, and then the screen's
	# answer to it, so both the click path and the wiring are exercised. The
	# old version emitted the signal itself (docs/test-audit.md FU1).
	row._gui_input(_left_press())

	assert_signal_emitted_with_parameters(row, "info_requested", [stalk.id])
	var panel: StalkPanel = _screen.stalk_panel()
	assert_true(panel.is_open(), "the click should open the company's details")
	assert_eq(
		(panel.get_node("%StalkName") as Label).text,
		stalk.definition.display_name,
		"the details shown should be the clicked company's"
	)


## The column header is a row in header mode; clicking it opens nothing.
func test_clicking_the_board_header_asks_for_nothing() -> void:
	var header: StalkRow = (_screen.get_node("%BoardHeaderSlot") as Node).get_child(0)
	watch_signals(header)

	header._gui_input(_left_press())

	assert_signal_not_emitted(header, "info_requested")
	assert_false(_screen.stalk_panel().is_open())


## Clicking the name opens the company, rather than being eaten by the name.
##
## Reported from play: the name is the most obvious part of a row to click and
## it did nothing, because the label consumed the click to pin its own
## scrolling. The row takes clicks and the name passes them through; those two
## filters are the whole mechanism, so they are what this asserts. See
## decisions.md D103.
func test_the_name_lets_a_click_reach_the_row() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	var row: StalkRow = _stalk_row_for(stalk.id)
	assert_not_null(row)

	assert_eq(row.mouse_filter, Control.MOUSE_FILTER_STOP, "the row hears clicks")
	assert_eq(
		(row.get_node("%Name") as Control).mouse_filter,
		Control.MOUSE_FILTER_PASS,
		"and the name does not swallow them"
	)


## The rankings' hover says what a player owns, and says it live: a buy shows
## at once, without waiting for the year to end (decisions.md D336).
func test_the_rankings_tooltip_lists_a_purchase_straight_away() -> void:
	var stalk: StalkState = _first_named_stalk()
	assert_false(
		_screen.ranking_row(0).tooltip().contains(stalk.definition.display_name),
		"not before buying",
	)
	_session.request_buy(&"p0", stalk.id, 7)

	var tip: String = _screen.ranking_row(0).tooltip().replace("
", " ")
	assert_true(tip.contains(stalk.definition.display_name), "got: %s" % tip)
	assert_false(tip.contains(str(_player().shares_of(stalk.id))), "never how many: %s" % tip)


## A company that does list its investors.
##
## `_first_tradable_stalk` returns BERRY BONDS, which deliberately does not -
## so a test about the investor list has to ask for something else or it is
## testing the anonymity instead.
func _first_named_stalk() -> StalkState:
	for stalk: StalkState in _session.state().stalks:
		if stalk.has_value() and not stalk.definition.investors_are_anonymous:
			return stalk
	return null


## BERRY BONDS keeps its investors to itself.
##
## It is the risk-free instrument everybody parks money in, and who is sitting
## in the safe haven is nobody's business. Driven by a flag on the resource
## rather than a check against the id in code - the original's hardcoded
## BERRY BONDS name check is the mistake this project avoids. See D103.
func test_berry_bonds_never_names_its_investors() -> void:
	var berry: StalkState = _session.state().stalk_by_id(&"berry_bonds")
	assert_not_null(berry, "the fixture has it")
	assert_true(berry.definition.investors_are_anonymous)

	_player().set_shares(berry.id, 50)
	_screen.show_stalk_details(berry.id)

	assert_eq(_screen.stalk_panel().investors_text(), StalkPanel.ANONYMOUS)


## The same whether or not anybody is in it, so the message cannot be read as
## an answer to the question it is withholding.
func test_an_anonymous_company_says_the_same_with_nobody_in_it() -> void:
	_screen.show_stalk_details(&"berry_bonds")

	assert_eq(_screen.stalk_panel().investors_text(), StalkPanel.ANONYMOUS)


func _player() -> PlayerState:
	return _session.state().player_by_id(&"p0")


func _first_tradable_stalk() -> StalkState:
	for stalk: StalkState in _session.state().stalks:
		if stalk.has_value():
			return stalk
	return null


## Types into a row's amount field and presses its Buy button, the way a player
## would. `text_changed` has to be emitted by hand because setting `text` in code
## deliberately does not fire it.
func _buy_through_the_ui(row: StalkRow, amount: String) -> void:
	var field: LineEdit = row.get_node("%Amount")
	field.text = amount
	field.text_changed.emit(amount)
	(row.get_node("%BuyButton") as Button).pressed.emit()


func _sell_through_the_ui(row: HoldingRow, amount: String) -> void:
	var field: LineEdit = row.get_node("%Amount")
	field.text = amount
	field.text_changed.emit(amount)
	(row.get_node("%SellButton") as Button).pressed.emit()


# ------------------------------------------------------------------ construction

func test_the_screen_builds_a_row_for_every_stalk() -> void:
	for stalk: StalkState in _session.state().stalks:
		assert_not_null(_screen.stalk_row_for(stalk.id), "no row for %s" % stalk.id)


func test_the_header_shows_the_year_and_the_players_money() -> void:
	assert_eq((_screen.get_node("%YearLabel") as Label).text, "Year: 1/10")
	assert_eq((_screen.get_node("%CashLabel") as Label).text, "$10,000")
	assert_eq((_screen.get_node("%NetWorthLabel") as Label).text, "$10,000")


func test_holdings_start_empty_with_an_explanation() -> void:
	assert_eq(_screen.holding_row_count(), 0)
	assert_true((_screen.get_node("%HoldingsEmpty") as Label).visible,
		"an empty board should say what to do, not just be blank")


func test_the_standings_list_the_player() -> void:
	assert_eq((_screen.get_node("%RankingList") as VBoxContainer).get_child_count(), 1)


func test_the_board_shows_prices_from_the_simulation() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	var row: StalkRow = _screen.stalk_row_for(stalk.id)
	assert_eq((row.get_node("%Price") as Label).text, str(stalk.price))


# ------------------------------------------------------------------------ buying

func test_buying_through_the_ui_updates_holdings_and_cash() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	var price: int = stalk.price
	var row: StalkRow = _screen.stalk_row_for(stalk.id)

	_buy_through_the_ui(row, "5")

	assert_eq(_player().shares_of(stalk.id), 5, "the simulation should hold 5 shares")
	assert_eq(_screen.holding_row_count(), 1, "the holdings board should show the position")
	assert_eq((_screen.get_node("%CashLabel") as Label).text,
		Palette.format_money(10000 - price * 5),
		"the header should show the reduced cash")
	assert_false((_screen.get_node("%HoldingsEmpty") as Label).visible)


func test_the_holdings_row_shows_how_many_are_owned() -> void:
	# Columns match the original: name and number owned. The price is not
	# repeated here — it is on the Available Stalks board. See ui-reference.md.
	var stalk: StalkState = _first_tradable_stalk()
	_buy_through_the_ui(_screen.stalk_row_for(stalk.id), "4")

	var row: HoldingRow = _screen.holding_row_for(stalk.id)
	assert_not_null(row)
	assert_eq((row.get_node("%Owned") as Label).text, "4")


func test_an_unaffordable_purchase_tells_the_player_why() -> void:
	# The original failed silently here. See docs/game-rules.md §11.
	var stalk: StalkState = _first_tradable_stalk()
	_buy_through_the_ui(_screen.stalk_row_for(stalk.id), "99999")

	assert_false(_screen.current_message().is_empty(),
		"a refused purchase must say something")
	assert_eq(_player().shares_of(stalk.id), 0)


func test_pressing_buy_with_an_empty_field_prompts_rather_than_failing_silently() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	(_screen.stalk_row_for(stalk.id).get_node("%BuyButton") as Button).pressed.emit()
	assert_false(_screen.current_message().is_empty())


func test_the_buy_button_disables_live_while_typing_an_unaffordable_amount() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	var row: StalkRow = _screen.stalk_row_for(stalk.id)
	var field: LineEdit = row.get_node("%Amount")
	var button: Button = row.get_node("%BuyButton")

	field.text = "5"
	field.text_changed.emit("5")
	assert_false(button.disabled, "an affordable amount should stay enabled")

	field.text = "99999"
	field.text_changed.emit("99999")
	assert_true(button.disabled, "an unaffordable amount should disable the control")
	assert_false(button.tooltip_text.is_empty(), "and explain itself on hover")

	field.text = ""
	field.text_changed.emit("")
	assert_false(button.disabled, "an empty field is not an error")


func test_the_affordable_maximum_is_shown_as_a_hint() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	var row: StalkRow = _screen.stalk_row_for(stalk.id)
	var expected: int = TradeRules.max_affordable(_player(), stalk)
	assert_eq((row.get_node("%Amount") as LineEdit).placeholder_text, str(expected),
		"just the number: the field is too narrow for \"max N\" plus digits")


func test_the_amount_field_clears_after_a_successful_buy() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	var row: StalkRow = _screen.stalk_row_for(stalk.id)
	_buy_through_the_ui(row, "3")
	assert_eq((row.get_node("%Amount") as LineEdit).text, "",
		"a stale amount left in the field invites a double purchase")


# ----------------------------------------------------------------------- selling

func test_selling_through_the_ui_returns_cash() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	_buy_through_the_ui(_screen.stalk_row_for(stalk.id), "6")
	var cash_after_buy: int = _player().cash

	_sell_through_the_ui(_screen.holding_row_for(stalk.id), "6")

	assert_eq(_player().shares_of(stalk.id), 0)
	assert_gt(_player().cash, cash_after_buy)
	assert_eq(_screen.holding_row_count(), 0, "a closed position should leave the board")


func test_sell_all_closes_the_whole_position() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	_buy_through_the_ui(_screen.stalk_row_for(stalk.id), "7")

	var row: HoldingRow = _screen.holding_row_for(stalk.id)
	(row.get_node("%SellAllButton") as Button).pressed.emit()

	assert_eq(_player().shares_of(stalk.id), 0)
	assert_eq(_screen.holding_row_count(), 0)


func test_overselling_is_refused_with_a_message() -> void:
	var stalk: StalkState = _first_tradable_stalk()
	_buy_through_the_ui(_screen.stalk_row_for(stalk.id), "2")
	_sell_through_the_ui(_screen.holding_row_for(stalk.id), "10")

	assert_false(_screen.current_message().is_empty())
	assert_eq(_player().shares_of(stalk.id), 2, "the position should be untouched")


# ---------------------------------------------------------------- advancing time

func test_the_ready_button_advances_the_year_and_redraws() -> void:
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()

	assert_eq(_session.state().year, 2)
	assert_eq((_screen.get_node("%YearLabel") as Label).text, "Year: 2/10")
	assert_false((_screen.get_node("%MoodLabel") as Label).text.is_empty(),
		"the year's mood should be on screen")


func test_the_event_panel_always_holds_its_space() -> void:
	# It stays visible whether or not an event fired, so the rest of the screen
	# does not jump down when one does. That jumping was a reported bug.
	#
	# `visible` alone could not fail: the screen never writes the panel's own
	# flag. Being shown in the tree and still saying something is what the
	# player sees. docs/test-audit.md FU11.
	var panel: PanelContainer = _screen.get_node("%EventPanel")
	var effect: Label = _screen.get_node("%EventEffect")
	assert_true(panel.is_visible_in_tree(), "the panel should be present before any advance")
	assert_false(effect.text.is_empty(), "it should say something rather than sit blank")

	for i: int in 3:
		(_screen.get_node("%ReadyButton") as Button).pressed.emit()
		assert_true(panel.is_visible_in_tree(), "the panel should never disappear")
		assert_false(effect.text.is_empty(), "nor go blank, year %d" % _session.state().year)


func test_a_special_event_is_shown_when_one_fires() -> void:
	var flavour: ScrollingLabel = _screen.get_node("%EventFlavour")
	var effect: Label = _screen.get_node("%EventEffect")

	# With 45 events per pool one fires almost every year, but loop rather than
	# assume.
	var fired: bool = false
	var guard: int = 0
	while not fired and guard < 9:
		(_screen.get_node("%ReadyButton") as Button).pressed.emit()
		guard += 1
		fired = not flavour.full_text().is_empty()

	assert_true(fired, "an event should have fired within nine years")
	assert_true(effect.text.contains("by"),
		"the effect line should name the movement, got: %s" % effect.text)


func test_the_year_summary_reports_dividends_splits_and_bankruptcies() -> void:
	# These all happen in the simulation and used to be invisible, which made a
	# doubled share count look like a bug.
	var stalk: StalkState = _first_tradable_stalk()
	_buy_through_the_ui(_screen.stalk_row_for(stalk.id), "20")

	var mentioned: bool = false
	var guard: int = 0
	while not mentioned and guard < 10:
		(_screen.get_node("%ReadyButton") as Button).pressed.emit()
		guard += 1
		var summary: String = _screen.year_summary_text()
		mentioned = (
			summary.contains("Dividends")
			or summary.contains("Split")
			or summary.contains("Bankrupt")
		)

	assert_true(mentioned,
		"ten years with a position should have produced something to report")


func test_prices_on_the_board_track_the_simulation_after_a_year() -> void:
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()

	for stalk: StalkState in _session.state().stalks:
		var row: StalkRow = _screen.stalk_row_for(stalk.id)
		var shown: String = (row.get_node("%Price") as Label).text
		var expected: String = (
			"BANKRUPT!!!" if stalk.is_bankrupt else str(stalk.price)
		)
		assert_eq(shown, expected, "%s price on screen" % stalk.id)


func test_the_board_header_columns_line_up_with_the_rows() -> void:
	# A reported bug: the header was built by hand and had one fewer child than
	# the rows, so it lost less to separations and every column sat 20px off.
	# The header is now the row widget in header mode, and the scrollbar width is
	# compensated for. This test is what stops either regressing. Laid out at
	# 640 x 360, the only size a screen ever is (D126, docs/test-audit.md FU8).
	_screen.size = Vector2(640, 360)
	await get_tree().process_frame
	await get_tree().process_frame

	var header: StalkRow = (_screen.get_node("%BoardHeaderSlot") as Node).get_child(0)
	var row: StalkRow = _screen.stalk_row_for(_session.state().stalks[0].id)
	var header_cols: Node = header.get_node("Row")
	var row_cols: Node = row.get_node("Row")

	assert_eq(header_cols.get_child_count(), row_cols.get_child_count(),
		"header and row must have the same columns")

	for i: int in header_cols.get_child_count():
		var h: Control = header_cols.get_child(i)
		var r: Control = row_cols.get_child(i)
		assert_almost_eq(h.position.x, r.position.x, 1.0,
			"column %s is horizontally offset" % h.name)
		assert_almost_eq(h.size.x, r.size.x, 1.0,
			"column %s is a different width" % h.name)


func test_long_stalk_names_are_not_hard_clipped() -> void:
	# "My Pillow, Your Pillow, We're All Pillows!" overflowed its column and was
	# simply cut. It now trims with an ellipsis and keeps the full name on hover.
	for stalk: StalkState in _session.state().stalks:
		var row: StalkRow = _screen.stalk_row_for(stalk.id)
		var label: Label = row.get_node("%Name")
		assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS,
			"%s name should ellipsize rather than clip" % stalk.id)
		assert_eq(label.tooltip_text, TermTips.fit(stalk.definition.display_name),
			"the full name should always be available on hover")


func test_a_bankrupt_stalk_is_marked_and_cannot_be_bought() -> void:
	# Play out a full match and check any stalk that failed is presented as such.
	var loop_guard: int = 0
	while not _session.state().is_over:
		loop_guard += 1
		if loop_guard > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		(_screen.get_node("%ReadyButton") as Button).pressed.emit()

	var found_bankrupt: bool = false
	for stalk: StalkState in _session.state().stalks:
		if not stalk.is_bankrupt:
			continue
		found_bankrupt = true
		var row: StalkRow = _screen.stalk_row_for(stalk.id)
		# The controls stay in the tree so the columns keep their width, but the
		# price reads BANKRUPT and buying is refused.
		assert_eq((row.get_node("%Price") as Label).text, "BANKRUPT!!!",
			"%s should be marked bankrupt" % stalk.id)
		assert_true((row.get_node("%BuyButton") as Button).disabled,
			"a bankrupt stalk must not be buyable")

	# The seed bankrupts two stalks today; if a content or seed change ever
	# stops that, this must fail rather than pass with nothing checked.
	# docs/test-audit.md FU10.
	assert_true(found_bankrupt, "the seed should bankrupt a stalk, or nothing was checked")


func test_the_screen_announces_the_finished_match_outward() -> void:
	# The screen no longer writes a game-over line itself; it tells whoever owns
	# it, which shows the result screen. Keeps the screens ignorant of each other.
	watch_signals(_screen)
	var loop_guard: int = 0
	while not _session.state().is_over:
		loop_guard += 1
		if loop_guard > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		(_screen.get_node("%ReadyButton") as Button).pressed.emit()

	assert_signal_emitted(_screen, "match_finished")
	var params: Array = get_signal_parameters(_screen, "match_finished", 0)
	assert_eq((params[0] as Array)[0], &"p0", "the only player wins")
	assert_true((_screen.get_node("%ReadyButton") as Button).disabled,
		"there is nothing left to ready up for")


func test_every_row_has_identical_column_geometry() -> void:
	# A LineEdit's minimum width grows with its placeholder text, so rows whose
	# "max N" hints differ in length were silently getting different column
	# widths — the board looked ragged for a reason nothing in the scene showed.
	# Pinned here because it is invisible in the scene files.
	_screen.size = Vector2(640, 360)
	await get_tree().process_frame
	await get_tree().process_frame

	var reference: Array = []
	for stalk: StalkState in _session.state().stalks:
		var columns: Node = _screen.stalk_row_for(stalk.id).get_node("Row")
		var widths: Array = []
		for child: Node in columns.get_children():
			widths.append(roundf((child as Control).size.x))
		if reference.is_empty():
			reference = widths
		else:
			assert_eq(widths, reference,
				"%s has different column widths from the first row" % stalk.id)


func test_the_final_year_button_says_what_it_does() -> void:
	var loop_guard: int = 0
	while _session.state().year < _session.state().settings.max_years:
		loop_guard += 1
		if loop_guard > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		(_screen.get_node("%ReadyButton") as Button).pressed.emit()

	assert_eq((_screen.get_node("%ReadyButton") as Button).text, "Finish Year 10",
		"the last advance is different and should say so")


func test_what_is_on_screen_matches_a_headless_simulation_of_the_same_seed() -> void:
	# The Phase 4 acceptance criterion: the UI invents nothing.
	var loop_guard_2: int = 0
	while not _session.state().is_over:
		loop_guard_2 += 1
		if loop_guard_2 > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		(_screen.get_node("%ReadyButton") as Button).pressed.emit()

	var library: ContentLibrary = ContentLibrary.load_from()
	var settings: GameSettings = GameSettings.new()
	settings.max_years = 10
	settings.rng_seed = 20261114
	var headless: LocalSession = LocalSession.create(settings, library)
	add_child_autofree(headless)
	var loop_guard: int = 0
	while not headless.state().is_over:
		loop_guard += 1
		if loop_guard > StalksFixture.LOOP_CAP:
			fail_test("never finished: a match that does not end, or a year that does not advance")
			break
		headless.set_ready(&"p0", true)

	assert_eq(
		_session.state().player_by_id(&"p0").net_worth,
		headless.state().player_by_id(&"p0").net_worth,
		"the same seed played through the UI and headlessly must agree"
	)
	for stalk: StalkState in _session.state().stalks:
		assert_eq(stalk.price, headless.state().stalk_by_id(stalk.id).price,
			"%s price should match the headless run" % stalk.id)


# ------------------------------------------------- reading the rest by hovering

## Hovering has to move the text, and soon enough to look deliberate.
##
## Reported as "it does not scroll on mouse over": it did, after three idle
## steps of the timer - nearly five seconds - which is indistinguishable from
## nothing happening. See decisions.md D100.
func test_hovering_a_clipped_description_moves_it_on() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text(_too_long_for_the_strip())
	await wait_process_frames(1)
	var first: String = flavour.text

	flavour.mouse_entered.emit()
	assert_true(flavour.is_scrolling(), "hovering should start it")

	flavour.step()

	assert_eq(flavour.lines_skipped(), 1, "the very first step should move a line")
	assert_ne(flavour.text, first, "and the strip should be showing something else")


func test_leaving_a_clipped_description_puts_it_back() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text(_too_long_for_the_strip())
	await wait_process_frames(1)
	var first: String = flavour.text

	flavour.mouse_entered.emit()
	flavour.step()
	flavour.mouse_exited.emit()

	assert_false(flavour.is_scrolling())
	assert_eq(flavour.lines_skipped(), 0, "back to the top")
	assert_eq(flavour.text, first)


## It can only be hovered if it takes the mouse at all, which a plain `Label`
## does not by default.
func test_the_description_takes_the_mouse() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")

	assert_eq(flavour.mouse_filter, Control.MOUSE_FILTER_STOP)


## The tooltip is gone. It repeated the description on one unwrapped line, so
## the only descriptions worth hovering were the ones it could not show -
## redundant where it worked and useless where it was needed.
func test_a_clipped_description_has_no_tooltip() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)

	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	flavour.set_full_text(_too_long_for_the_strip())
	await wait_process_frames(1)

	assert_eq(flavour.tooltip_text, "")


# ------------------------------------------------- a list that scrolls says so

## Found in play on 2026-11-22 (manual-testing.md C2): a StalkleHeads board has
## twenty rows and scrolls, but its bar was 2px of dark grey on near-black, so
## the only sign was a row cut off at the bottom. Every list's bar comes from
## the shared Theme, so the Theme is what is checked. See decisions.md D173.
func test_a_scroll_bar_is_wide_enough_and_stands_out_from_its_track() -> void:
	var theme: Theme = load("res://assets/themes/stalks_theme.tres")
	var grabber: StyleBoxFlat = theme.get_stylebox("grabber", "VScrollBar") as StyleBoxFlat
	var track: StyleBoxFlat = theme.get_stylebox("scroll", "VScrollBar") as StyleBoxFlat

	assert_gte(grabber.get_minimum_size().x, 4.0, "thin, but wider than a hairline")
	assert_gt(grabber.bg_color.get_luminance() - track.bg_color.get_luminance(), 0.25,
		"the grabber is clearly lighter than the track it runs in")


## Asked for on 2026-11-22: a bar on a list with nothing below the fold reads as
## "there is more", which is the opposite of the fault D173 fixed. Each list
## uses `SCROLL_MODE_RESERVE`: the bar shows only when the rows overflow, but
## its width is held either way, so the header inset (D36) stays exact. See
## decisions.md D174.
func test_a_scroll_bar_shows_only_when_its_list_overflows() -> void:
	# At 640 x 360, the only size a screen ever is (D126), and squashed below
	# it for the overflow half (docs/test-audit.md FU8).
	var scroll: ScrollContainer = _screen.get_node("%StalkScroll")
	_screen.size = Vector2(640, 360)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(scroll.get_v_scroll_bar().visible, "the base board fits: no bar")

	_screen.size = Vector2(640, 200)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(scroll.get_v_scroll_bar().visible, "a squashed board overflows: bar")


func test_every_list_reserves_its_scroll_bar_width() -> void:
	# Show-always (2) puts a bar on a list that cannot scroll; auto (1) hides
	# the bar and gives its width back, which knocks the headers out by 4px.
	# Reserve (4) is the only mode that does neither.
	#
	# Each scene is instanced and every ScrollContainer in it is read, rather
	# than scanning the text for `vertical_scroll_mode` lines: the default mode
	# (auto, the one ruled out) is never written to a .tscn, so a text scan
	# skipped exactly the containers it was meant to catch. docs/test-audit.md
	# FU4.
	#
	# The stricter check found four containers left at auto. The music list had
	# a header outside its scroll, the case D174 exists for, and now reserves
	# its bar (D331). The other three have no header outside the scroll, so
	# nothing can fall out of line and they stay at auto; they are listed by
	# name, and any other container left at auto still fails.
	#
	# The news panel's scroll (D342) is at auto on purpose: the bar shows only
	# when the year is too long for the screen. It has no header of columns
	# outside it for the bar to push out of line.
	#
	# The sale report's list and the list under a question (D376) are at auto
	# for the same reason, and neither has a header. The wipe-out report's
	# holdings do have captions outside their scroll, so that one reserves.
	var no_header_outside: Array[String] = [
		"res://src/ui/widgets/news_panel.tscn: Centre/Dialog/Body/Scroll",
		"res://src/ui/widgets/margin_sale_panel.tscn: Centre/Dialog/Body/Scroll",
		"res://src/ui/widgets/confirm_panel.tscn: Centre/Dialog/Body/Scroll",
		"res://src/ui/screens/game_over/game_over_screen.tscn: Centre/Card/Body/Pages/RankingScroll",
		"res://src/ui/screens/stalkleheads/company_picker.tscn: .",
		"res://src/ui/screens/stalkleheads/market_tabs.tscn: Body/PickerLayer/PickerRow/PickerFrame/CompanyPicker",
		"res://src/ui/screens/stalkleheads/company_tab.tscn: Scroll",
		"res://src/ui/screens/stalkleheads/market_tabs.tscn: Body/PagesRow/Pages/CompanyTab/Scroll",
	]
	var dir_paths: Array[String] = ["res://src/ui/screens/", "res://src/ui/widgets/"]
	var checked: int = 0
	for path: String in _tscn_files_under(dir_paths):
		var scene: PackedScene = load(path) as PackedScene
		var root: Node = scene.instantiate()
		for scroll: ScrollContainer in _scroll_containers_in(root):
			if no_header_outside.has("%s: %s" % [path, root.get_path_to(scroll)]):
				continue
			checked += 1
			assert_eq(scroll.vertical_scroll_mode, ScrollContainer.SCROLL_MODE_RESERVE,
				"%s: %s" % [path, root.get_path_to(scroll)])
		root.free()
	assert_gte(checked, 6, "found the lists")


func _scroll_containers_in(root: Node) -> Array[ScrollContainer]:
	var found: Array[ScrollContainer] = []
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		var scroll: ScrollContainer = node as ScrollContainer
		if scroll != null:
			found.append(scroll)
		# Internal children are left out: a PopupMenu's own engine-built
		# ScrollContainer is not one of this game's lists.
		pending.append_array(node.get_children())
	return found


func _tscn_files_under(roots: Array[String]) -> Array[String]:
	var found: Array[String] = []
	var pending: Array[String] = roots.duplicate()
	while not pending.is_empty():
		var dir_path: String = pending.pop_back()
		for sub: String in DirAccess.get_directories_at(dir_path):
			pending.append(dir_path.path_join(sub))
		for file: String in DirAccess.get_files_at(dir_path):
			if file.ends_with(".tscn"):
				found.append(dir_path.path_join(file))
	return found


## Reported from play on 2026-11-22 with the Pillows cruiselines event: the
## strip crept a line at a time, "... MORE" jumped about on every step, and the
## words under it were never shown. It still moves a line at a time (the owner
## preferred that to whole pages), but the marker sits in one column on every
## step, and every word reaches the screen uncovered. D175.
func test_the_strip_shows_every_word_with_the_marker_held_still() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)
	var flavour: ScrollingLabel = screen.get_node("%EventFlavour")
	var description: String = (
		"Following the pandemic cruiselines replace all former pillows with 'My "
		+ "Pillow, Your Pillow, We're All Pillows' after experiments show no living "
		+ "thing can survive more than five minutes on the pillow's surface."
	)
	flavour.set_full_text(description)
	await wait_process_frames(1)
	assert_true(flavour.overflows(), "the test needs more than one page")

	var shown: PackedStringArray = []
	var marker_columns: Array[int] = []
	var steps: int = 0
	flavour.start_scrolling()
	while steps <= 10:
		var rows: PackedStringArray = flavour.text.split("\n")
		assert_eq(rows.size(), flavour.max_lines_visible, "every step fills the strip")
		marker_columns.append(rows[rows.size() - 1].find(flavour.marker_markup()))
		# The first view shows every row; each step after adds one new line at
		# the bottom.
		var first_new: int = 0 if steps == 0 else rows.size() - 1
		for i: int in range(first_new, rows.size()):
			shown.append(rows[i].replace(flavour.marker_markup(), "").strip_edges())
		steps += 1
		flavour.step()
		if flavour.lines_skipped() == 0:
			break
		assert_eq(flavour.lines_skipped(), steps, "one line per step")

	assert_gt(steps, 1, "it moved at least once")
	for column: int in marker_columns:
		assert_eq(column, marker_columns[0], "the marker never moves")
	assert_eq(" ".join(shown).split(" ", false), description.split(" ", false),
		"every word is shown, in order, none cut")


## Owner, 2026-12-09: the rankings heading read "PLAYERNETWORTH". The heading
## kept the dot's slot beside its READY caption, so it was a column wider than
## its rows and the name column had no room for PLAYER. D382.
func test_the_rankings_heading_stands_over_its_columns() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(3)
	var heading: RankingRow = screen.get_node("%RankingHeaderSlot").get_child(0)
	var row: RankingRow = screen.get_node("%RankingList").get_child(0)
	var player: Label = heading.get_node("%Name")
	var net_worth: Label = heading.get_node("%NetWorth")
	var font: Font = player.get_theme_font(&"font")
	var caption: float = font.get_string_size(player.text, HORIZONTAL_ALIGNMENT_LEFT, -1, player.get_theme_font_size(&"font_size")).x
	assert_true(caption <= player.size.x, "PLAYER fits its column (%d in %d)" % [caption, player.size.x])
	assert_true(player.global_position.x + caption < net_worth.global_position.x, "and stands clear of NETWORTH")
	assert_false((heading.get_node("%DotHolder") as Control).visible, "the heading has no dot slot")
	var ready_caption: Control = heading.get_node("%ReadyHeading")
	var dot_slot: Control = row.get_node("%DotHolder")
	assert_eq(ready_caption.global_position.x, dot_slot.global_position.x, "READY starts over the dots")
	assert_eq(ready_caption.size.x, dot_slot.size.x, "and is as wide as their column")
	assert_eq(net_worth.global_position.x, (row.get_node("%NetWorth") as Control).global_position.x, "NETWORTH is over the figures")


## Reported from play on 2026-11-22: "Dividends $40 · Bankrupt: strYker!!! ·
## Loan interest $140" wrapped with a quarter of the bar empty to its right.
## That space was an empty spacer left from when the buttons had no minimum
## widths (2026-11-14); they have had them since, so the spacer only stole room
## from the messages. The message column now runs up to the ready button. D175.
func test_the_messages_run_up_to_the_ready_button() -> void:
	var screen: Control = _board_at_design_size()
	await wait_process_frames(2)
	var bar: HBoxContainer = screen.get_node("Root/BottomBar/Bar")
	var info: Control = screen.get_node("%InfoLabel")
	var ready_button: Control = screen.get_node("%ReadyButton")
	var gap: float = ready_button.global_position.x - (info.global_position.x + info.size.x)
	# Each stands in its own framed box since D381, so the two frames' edges
	# are between them as well as the bar's own gap. Nothing else is.
	var messages_frame: PanelContainer = screen.get_node("%MessagesFrame")
	var ready_frame: PanelContainer = screen.get_node("%ReadyFrame")
	var frames: float = (
		messages_frame.get_theme_stylebox(&"panel").get_margin(SIDE_RIGHT)
		+ ready_frame.get_theme_stylebox(&"panel").get_margin(SIDE_LEFT)
	)
	assert_almost_eq(gap, float(bar.get_theme_constant("separation")) + frames, 1.0,
		"nothing sits between the messages and the ready button")
