extends GutTest
## The "?" over a glossary term, and the right-click that opens the glossary
## at it (decisions.md D416).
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


func test_the_mark_sits_up_and_right_of_the_pointer_on_whole_pixels() -> void:
	var at: Vector2 = GlossaryPointer._mark_position(
		Vector2(100.4, 100.6), Vector2(6, 12), Vector2(640, 360)
	)
	assert_eq(at, Vector2(109, 90))


func test_the_mark_stays_inside_the_screen() -> void:
	var screen: Vector2 = Vector2(640, 360)
	var mark: Vector2 = Vector2(6, 12)
	assert_eq(GlossaryPointer._mark_position(Vector2(639, 2), mark, screen), Vector2(634, 0))
	assert_eq(GlossaryPointer._mark_position(Vector2(0, 359), mark, screen), Vector2(9, 348))


func test_the_mark_is_hidden_until_a_term_is_under_the_pointer() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	await wait_process_frames(2)
	assert_false((host.glossary_pointer().get_node("%Mark") as Label).visible)
	assert_eq(host.glossary_pointer().term(), "")


func test_the_pointer_takes_no_clicks() -> void:
	var host: Main = MainScene.instantiate()
	add_child_autofree(host)
	assert_eq(host.glossary_pointer().mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(
		(host.glossary_pointer().get_node("%Mark") as Label).mouse_filter,
		Control.MOUSE_FILTER_IGNORE,
	)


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
