extends GutTest
## The help cursor over a glossary term, and the right-click that opens the
## glossary at it (decisions.md D416, D423).
##
## What is not here: the pointer itself. Which control the pointer is over is
## Godot's to say, and it says so only for a real pointer in a real window, so
## `GlossaryPointer.term_at` is given the control directly. The manual test
## (docs/manual-testing.md, section CR) covers the rest.


const MainScene: PackedScene = preload("res://src/ui/screens/main/main.tscn")
const PauseScene: PackedScene = preload("res://src/ui/widgets/pause_menu.tscn")


func _label(tooltip: String) -> Label:
	var label: Label = Label.new()
	label.tooltip_text = tooltip
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child_autofree(label)
	return label


func test_a_linked_tooltip_gives_its_term() -> void:
	assert_eq(GlossaryLinks.term_for(TermTips.PE), "Price-earnings (P/E) ratio")
	assert_eq(GlossaryLinks.term_for(TermTips.NET_WORTH), "Net worth")


func test_a_wrapped_tooltip_still_gives_its_term() -> void:
	# Tooltips are wrapped by `TermTips.fit` before they are set.
	var wrapped: String = TermTips.fit(TermTips.INDEX_LEVEL)
	assert_ne(wrapped, TermTips.INDEX_LEVEL, "the fixture really is wrapped")
	assert_eq(GlossaryLinks.term_for(wrapped), "Market index")


func test_other_text_gives_no_term() -> void:
	assert_eq(GlossaryLinks.term_for(""), "")
	assert_eq(GlossaryLinks.term_for("Close the game."), "")
	assert_eq(GlossaryLinks.term_for(TermTips.BREADTH), "", "a tooltip with no glossary entry")


## A link to a term the glossary does not have would open it at its top and
## say nothing.
func test_every_linked_term_is_in_the_glossary() -> void:
	var terms: PackedStringArray = GlossaryLinks.linked_terms()
	assert_gt(terms.size(), 0)
	for term: String in terms:
		assert_true(GlossaryList.has_term(term), "%s is a glossary heading" % term)


func test_the_pointer_reads_the_control_it_is_over() -> void:
	var label: Label = _label(TermTips.fit(TermTips.DIVIDEND))
	assert_eq(GlossaryPointer.term_at(label, Vector2(2, 2)), "Dividend")


func test_the_pointer_reads_a_parents_tooltip_as_godot_does() -> void:
	var parent: Label = _label(TermTips.EPS)
	var child: Control = Control.new()
	parent.add_child(child)
	assert_eq(GlossaryPointer.term_at(child, Vector2(2, 2)), "Earnings per share (EPS)")


func test_the_pointer_finds_nothing_over_plain_controls() -> void:
	assert_eq(GlossaryPointer.term_at(_label(""), Vector2(2, 2)), "")
	assert_eq(GlossaryPointer.term_at(null, Vector2(2, 2)), "")


## Found in play on 2026-12-13: the P/E heading showed no "?", because a
## sortable heading's tooltip has "Click to sort." after the term's text.
func test_a_sortable_headings_tooltip_gives_its_term() -> void:
	var exchange: String = TermTips.fit("%s\nClick to sort, within each industry." % TermTips.PE)
	assert_eq(GlossaryLinks.term_for(exchange), "Price-earnings (P/E) ratio")
	var kit: String = TermTips.fit(TermTips.NET_WORTH + "\nClick to sort.")
	assert_eq(GlossaryLinks.term_for(kit), "Net worth")


func test_the_real_exchange_headings_are_linked() -> void:
	var row: CompanyRow = (load("res://src/ui/widgets/company_row.tscn") as PackedScene).instantiate()
	add_child_autofree(row)
	row.configure_as_header()
	var found: PackedStringArray = PackedStringArray()
	for label: Node in row.find_children("*", "Label", true, false):
		var at: Vector2 = (label as Label).size / 2.0
		var term: String = GlossaryLinks.term_for((label as Label).get_tooltip(at))
		if not term.is_empty() and not found.has(term):
			found.append(term)
	for term: String in ["Price-earnings (P/E) ratio", "Earnings per share (EPS)", "Dividend"]:
		assert_true(found.has(term), "%s heading is linked" % term)


## A heading that sorts shows the plain cursor, not the pointing hand, so the
## help cursor on the ones with a glossary term is not a change of hand to
## pointer (D423). Zero is the plain cursor.
func test_the_exchanges_sortable_headings_show_the_plain_cursor() -> void:
	var row: CompanyRow = (load("res://src/ui/widgets/company_row.tscn") as PackedScene).instantiate()
	add_child_autofree(row)
	row.configure_as_header()
	for label: Node in row.find_children("*", "Label", true, false):
		assert_eq((label as Label).mouse_default_cursor_shape, 0, String(label.name))


func test_the_kits_sortable_headings_show_the_plain_cursor() -> void:
	var row: CellRow = (load("res://src/ui/widgets/cell_row.tscn") as PackedScene).instantiate()
	add_child_autofree(row)
	row.configure([6, 6])
	row.show_as_header(["P/E", "NAME"])
	row.set_cell_sortable(0, TermTips.PE)
	var sortable: Array[Label] = []
	for label: Node in row.find_children("*", "Label", true, false):
		if (label as Label).mouse_filter == Control.MOUSE_FILTER_STOP:
			sortable.append(label as Label)
	assert_eq(sortable.size(), 1, "one heading takes the click")
	assert_eq(sortable[0].mouse_default_cursor_shape, 0)


func test_text_that_only_contains_a_linked_text_gives_no_term() -> void:
	assert_eq(GlossaryLinks.term_for("Note: " + TermTips.PE), "")


func test_a_term_gets_the_help_cursor() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	var label: Label = _label(TermTips.DIVIDEND)

	host.glossary_pointer().show_help_on(label)

	assert_eq(label.mouse_default_cursor_shape, Control.CURSOR_HELP)


## A sortable heading shows the pointing hand. It must have it back when the
## pointer leaves, or it would say "help" for the rest of the match.
func test_a_control_gets_its_own_cursor_back() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	var heading: Label = _label(TermTips.PE)
	heading.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var other: Label = _label(TermTips.EPS)

	host.glossary_pointer().show_help_on(heading)
	host.glossary_pointer().show_help_on(other)

	assert_eq(heading.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND)
	assert_eq(other.mouse_default_cursor_shape, Control.CURSOR_HELP)

	host.glossary_pointer().show_help_on(null)

	assert_eq(other.mouse_default_cursor_shape, Control.CURSOR_ARROW)


func test_a_freed_control_does_not_break_the_next_one() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	var gone: Label = Label.new()
	add_child(gone)
	host.glossary_pointer().show_help_on(gone)
	gone.free()

	var next: Label = _label(TermTips.EPS)
	host.glossary_pointer().show_help_on(next)

	assert_eq(next.mouse_default_cursor_shape, Control.CURSOR_HELP)


func test_nothing_is_under_the_pointer_at_the_start() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	await wait_process_frames(2)
	assert_eq(host.glossary_pointer().term(), "")


func test_the_pointer_takes_no_clicks() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	assert_eq(host.glossary_pointer().mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_asking_for_a_term_in_a_match_opens_the_glossary_at_it() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	host.start_match(StalksFixture.seeded(GameSettings.new()))

	host.glossary_pointer().term_requested.emit("Dividend")
	await wait_process_frames(3)

	assert_true(host.pause_menu().is_open())
	assert_true(host.pause_menu().is_showing_glossary())
	assert_gt(host.pause_menu().glossary_scroll().scroll_vertical, 0, "scrolled to the term")


func test_asking_for_a_term_outside_a_match_does_nothing() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	host.show_menu()

	host.glossary_pointer().term_requested.emit("Dividend")
	await wait_process_frames(2)

	assert_null(host.pause_menu(), "no pause menu was built")


func test_the_glossary_opens_with_the_term_as_its_first_line() -> void:
	var menu: PauseMenu = PauseScene.instantiate()
	add_child_autofree(menu)
	menu.open()

	menu.show_glossary_at("Yield")
	await wait_process_frames(3)

	var first: Label = null
	for row: Node in menu.glossary_rows():
		var label: Label = row as Label
		if label != null and label.text == "Yield":
			first = label
	assert_not_null(first)
	assert_eq(menu.glossary_scroll().scroll_vertical, int(first.position.y))


func test_a_term_the_glossary_lacks_leaves_it_at_its_top() -> void:
	var menu: PauseMenu = PauseScene.instantiate()
	add_child_autofree(menu)
	menu.open()

	menu.show_glossary_at("No such term")
	await wait_process_frames(3)

	assert_true(menu.is_showing_glossary())
	assert_eq(menu.glossary_scroll().scroll_vertical, 0)
