extends GutTest
## The margin dialogs with as much in them as a match can put there
## (decisions.md D376): a player holding every company, wiped out or sold for
## a call. Each dialog must stay inside the 640 x 360 picture with its buttons
## in view, scrolling its list when the list is the part that is too long.
##
## Found by rendering them stressed (tools/stalkleheads_shot_panels.gd): the
## wipe-out report with twenty holdings ran off the top and bottom of the
## screen, taking its Close button with it.


const WipeOutScene: PackedScene = preload("res://src/ui/widgets/wipe_out_panel.tscn")
const SaleScene: PackedScene = preload("res://src/ui/widgets/margin_sale_panel.tscn")
const ConfirmScene: PackedScene = preload("res://src/ui/widgets/confirm_panel.tscn")
const LoanScene: PackedScene = preload("res://src/ui/widgets/loan_panel.tscn")

const PICTURE: Vector2 = Vector2(640, 360)
const SHARES: int = 99999

var _session: LocalSession
var _saved_user: UserSettings


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.max_years = 10
	settings.player_count = 1
	settings.loans_enabled = true
	settings.rng_seed = 20261208
	_session = LocalSession.create(settings, MatchSetup.load_library(settings.mode))
	add_child_autofree(_session)


func after_each() -> void:
	_saved_user.save_to()


## The panel, in a holder the size of the game's picture.
func _in_the_picture(panel: Control) -> Control:
	var holder: Control = Control.new()
	holder.size = PICTURE
	add_child_autofree(holder)
	holder.add_child(panel)
	return panel


## A sale of `SHARES` of each of the first `count` companies.
func _sales(count: int) -> Array[MarginYearChange.Sale]:
	var sales: Array[MarginYearChange.Sale] = []
	var stalks: Array[StalkState] = _session.state().stalks
	for index: int in mini(count, stalks.size()):
		sales.append(MarginYearChange.Sale.make(stalks[index].id, SHARES, stalks[index].price))
	return sales


func _assert_inside_the_picture(control: Control, what: String) -> void:
	var rect: Rect2 = control.get_global_rect()
	assert_true(rect.position.y >= 0.0, "%s starts at y %d" % [what, rect.position.y])
	assert_true(rect.end.y <= PICTURE.y, "%s ends at y %d" % [what, rect.end.y])
	assert_true(rect.position.x >= 0.0, "%s starts at x %d" % [what, rect.position.x])
	assert_true(rect.end.x <= PICTURE.x, "%s ends at x %d" % [what, rect.end.x])


func _wipe_out(holdings: int) -> WipeOutPanel:
	var panel: WipeOutPanel = _in_the_picture(WipeOutScene.instantiate())
	var change: MarginYearChange = MarginYearChange.new()
	change.wiped_out = true
	change.holdings_before = _sales(holdings)
	change.wipe_out_sales = _sales(holdings)
	change.owed_at_start = 196373036
	change.owed_at_wipe_out = 212082878
	change.interest_added = 15709842
	change.written_off = 38484614
	panel.show_report(change, _session.state())
	return panel


func test_a_wipe_out_of_every_company_scrolls_its_holdings() -> void:
	var panel: WipeOutPanel = _wipe_out(_session.state().stalks.size())
	await wait_physics_frames(3)

	assert_true(panel.scroll().is_scrolling(), "twenty holdings are more than the picture holds")
	_assert_inside_the_picture(panel.get_node("%Dialog"), "the report")
	_assert_inside_the_picture(panel.close_button(), "Close")
	var rows: PackedStringArray = panel.rows_text()
	assert_eq(rows.size(), _session.state().stalks.size() + 4, "every holding, then the four totals")
	assert_string_starts_with(rows[-1], "Equity: ")
	_assert_inside_the_picture(panel.get_node("%Totals"), "the totals, which do not scroll")


func test_a_small_wipe_out_does_not_scroll() -> void:
	var panel: WipeOutPanel = _wipe_out(3)
	await wait_physics_frames(3)

	assert_false(panel.scroll().is_scrolling(), "no bar when everything fits")


## The report was 506 wide with a 454-wide table of mostly empty columns
## (owner, 2026-12-09). D377: a 430-wide text and a table of narrow columns.
func test_the_wipe_out_report_is_narrow() -> void:
	var panel: WipeOutPanel = _wipe_out(3)
	await wait_physics_frames(3)

	assert_lt(panel.dialog().size.x, 440.0, "the report, 506 before")
	assert_lt((panel.get_node("%Head") as Control).size.x, 320.0, "the table, 454 before")
	assert_lt((panel.get_node("%Totals") as Control).size.x, 320.0)
	# A caption wider than its column pushes itself out of line with the figures.
	var rows: Array[WipeOutRow] = panel.rows()
	for column: String in ["%Before", "%After", "%Change"]:
		var caption: Control = rows[0].get_node(column)
		for row: WipeOutRow in rows:
			var figure: Control = row.get_node(column)
			assert_eq(figure.get_global_rect().end.x, caption.get_global_rect().end.x, "%s lines up" % column)


## Figures too long for a column are cut down, never left to run into the
## next column: 69 billion shares made the table wider than its panel.
func test_a_wipe_out_shortens_figures_too_long_for_their_columns() -> void:
	var panel: WipeOutPanel = _in_the_picture(WipeOutScene.instantiate())
	var stalk: StalkState = _session.state().stalks[0]
	var change: MarginYearChange = MarginYearChange.new()
	change.wiped_out = true
	change.holdings_before = [MarginYearChange.Sale.make(stalk.id, 69000000000, 95)]
	change.wipe_out_sales = [MarginYearChange.Sale.make(stalk.id, 69000000000, 40)]
	change.owed_at_start = 9999999
	change.owed_at_wipe_out = 10000000
	panel.show_report(change, _session.state())
	await wait_physics_frames(3)

	var rows: PackedStringArray = panel.rows_text()
	assert_eq(rows[0], "%s x69.0B: $2.76T (-$3.79T)" % stalk.definition.ticker)
	var first: WipeOutRow = panel.rows()[1]
	assert_eq(first.hover_of("Holding"), "%s x69000000000" % stalk.definition.ticker)
	assert_eq(first.hover_of("Before"), "$6,555,000,000,000")
	assert_eq(first.hover_of("After"), "$2,760,000,000,000")
	assert_eq(first.hover_of("Change"), "-$3,795,000,000,000")
	assert_string_contains(panel.why_text(), "worth a combined $2.76T.")
	assert_string_contains(panel.why_text(), "you owed $10.0M on")
	assert_string_contains(panel.why_hover().replace("\n", " "), "worth a combined $2,760,000,000,000.")
	assert_string_contains(panel.why_hover().replace("\n", " "), "you owed $10,000,000 on")
	assert_string_starts_with(rows[3], "Owed: $10.0M", "ten million is one character too long")
	assert_lt(panel.dialog().size.x, 440.0, "the report is no wider for it")
	for row: WipeOutRow in panel.rows():
		for label: Label in [row.get_node("%Before"), row.get_node("%After"), row.get_node("%Change")]:
			assert_true(
				label.get_minimum_size().x <= label.size.x,
				"'%s' fits its column" % label.text,
			)


## A figure that fits is printed whole: nothing is shortened for the sake of it.
func test_a_wipe_out_prints_figures_that_fit_in_full() -> void:
	var panel: WipeOutPanel = _in_the_picture(WipeOutScene.instantiate())
	var stalk: StalkState = _session.state().stalks[0]
	var change: MarginYearChange = MarginYearChange.new()
	change.wiped_out = true
	change.holdings_before = [MarginYearChange.Sale.make(stalk.id, 99999, 99)]
	change.wipe_out_sales = [MarginYearChange.Sale.make(stalk.id, 99999, 1)]
	change.owed_at_wipe_out = 9999999
	panel.show_report(change, _session.state())
	await wait_physics_frames(3)

	var rows: PackedStringArray = panel.rows_text()
	assert_eq(rows[0], "%s x99999: $99,999 (-$9,799,902)" % stalk.definition.ticker)
	assert_string_starts_with(rows[3], "Owed: $9,999,999")
	for cell: String in ["Holding", "Before", "After", "Change"]:
		assert_eq(panel.rows()[1].hover_of(cell), "", "nothing shortened, so no hover")


## A holding that split carries a note longer than the name column. The column
## widens to it, in every row alike, rather than cutting the note off.
func test_a_wipe_outs_name_column_widens_for_a_split_holding() -> void:
	var panel: WipeOutPanel = _in_the_picture(WipeOutScene.instantiate())
	var stalks: Array[StalkState] = _session.state().stalks
	var change: MarginYearChange = MarginYearChange.new()
	change.wiped_out = true
	change.holdings_before = [
		MarginYearChange.Sale.make(stalks[0].id, 96, 160), MarginYearChange.Sale.make(stalks[1].id, 5, 50),
	]
	change.wipe_out_sales = [
		MarginYearChange.Sale.make(stalks[0].id, 192, 40), MarginYearChange.Sale.make(stalks[1].id, 5, 20),
	]
	panel.show_report(change, _session.state())
	await wait_physics_frames(3)

	var widths: Array[float] = []
	for row: WipeOutRow in panel.rows():
		var name: Label = row.get_node("%Holding")
		widths.append(name.size.x)
		assert_true(name.get_minimum_size().x <= name.size.x, "'%s' shows whole" % name.text)
	assert_string_contains(panel.rows_text()[0], "x96, x192 after split")
	assert_gt(widths[0], float(WipeOutRow.NAME_WIDTH), "wider than the floor")
	assert_eq(widths.min(), widths.max(), "every row has the same name column")
	assert_lt(panel.dialog().size.x, 440.0, "and the report is no wider for it")


## A holding whose company went bankrupt in the year says so after its shares.
## It had nothing left to sell, so it is among the holdings and not among the
## sales. The note widens the name column as a split's does (D377).
func test_a_wipe_out_notes_a_holding_that_went_bankrupt() -> void:
	var panel: WipeOutPanel = _in_the_picture(WipeOutScene.instantiate())
	var stalks: Array[StalkState] = _session.state().stalks
	stalks[0].is_bankrupt = true
	var change: MarginYearChange = MarginYearChange.new()
	change.wiped_out = true
	change.holdings_before = [
		MarginYearChange.Sale.make(stalks[0].id, 96, 160), MarginYearChange.Sale.make(stalks[1].id, 5, 50),
	]
	change.wipe_out_sales = [MarginYearChange.Sale.make(stalks[1].id, 5, 20)]
	panel.show_report(change, _session.state())
	await wait_physics_frames(3)

	var texts: PackedStringArray = panel.rows_text()
	assert_string_contains(texts[0], "x96, bankrupt")
	assert_false(texts[1].contains("bankrupt"), "only the bankrupt holding carries the note")
	var widths: Array[float] = []
	for row: WipeOutRow in panel.rows():
		var name: Label = row.get_node("%Holding")
		widths.append(name.size.x)
		assert_true(name.get_minimum_size().x <= name.size.x, "'%s' shows whole" % name.text)
	assert_gt(widths[0], float(WipeOutRow.NAME_WIDTH), "wider than the floor")
	assert_eq(widths.min(), widths.max(), "every row has the same name column")
	assert_lt(panel.dialog().size.x, 440.0, "and the report is no wider for it")
	_assert_inside_the_picture(panel.dialog(), "the report")


## Close sits in the middle, as on the news and the sale report (owner,
## 2026-12-08). It was on the right, copied from the MARGIN dialog.
func test_the_wipe_out_reports_close_is_centered() -> void:
	var panel: WipeOutPanel = _wipe_out(3)
	await wait_physics_frames(3)

	var dialog: Rect2 = (panel.get_node("%Dialog") as Control).get_global_rect()
	var button: Rect2 = panel.close_button().get_global_rect()
	assert_almost_eq(button.get_center().x, dialog.get_center().x, 1.0)


func test_a_sale_of_every_company_scrolls_its_list() -> void:
	var panel: MarginSalePanel = _in_the_picture(SaleScene.instantiate())
	var change: MarginYearChange = MarginYearChange.new()
	change.forced_sales = _sales(_session.state().stalks.size())
	panel.show_report(change, _session.state())
	await wait_physics_frames(3)

	assert_true(panel.scroll().is_scrolling())
	assert_eq(panel.sales_lines().size(), _session.state().stalks.size(), "every sale is still listed")
	_assert_inside_the_picture(panel.get_node("%Dialog"), "the report")
	_assert_inside_the_picture(panel.close_button(), "Close")
	_assert_inside_the_picture(panel.get_node("%Total"), "the total, which does not scroll")


func test_a_short_sale_does_not_scroll() -> void:
	var panel: MarginSalePanel = _in_the_picture(SaleScene.instantiate())
	var change: MarginYearChange = MarginYearChange.new()
	change.forced_sales = _sales(2)
	panel.show_report(change, _session.state())
	await wait_physics_frames(3)

	assert_false(panel.scroll().is_scrolling())


## READY with a call open lists every holding the call would sell. Only the
## list scrolls: the question above it and the buttons below stay in view.
func test_a_long_list_under_a_question_scrolls_and_the_question_does_not() -> void:
	var panel: ConfirmPanel = _in_the_picture(ConfirmScene.instantiate())
	var lines: PackedStringArray = MarginSaleText.lines(_sales(_session.state().stalks.size()), _session.state())
	panel.ask_with_details("You have a margin call.", lines, "Ready anyway", "Go back")
	await wait_physics_frames(3)

	assert_true(panel.scroll().is_scrolling())
	assert_eq(panel.details_lines(), lines, "every line is still listed")
	assert_false(panel.scroll().is_ancestor_of(panel.get_node("%Message")), "the question is not in the scroll")
	_assert_inside_the_picture(panel.get_node("%Dialog"), "the question")
	_assert_inside_the_picture(panel.get_node("%Message"), "the question's words")
	_assert_inside_the_picture(panel.get_node("%ConfirmButton"), "Ready anyway")
	_assert_inside_the_picture(panel.get_node("%CancelButton"), "Go back")


func test_a_short_list_under_a_question_does_not_scroll() -> void:
	var panel: ConfirmPanel = _in_the_picture(ConfirmScene.instantiate())
	panel.ask_with_details("You have a margin call.", PackedStringArray(["A: 1 share", "B: 2 shares"]), "Yes", "No")
	await wait_physics_frames(3)

	assert_true(panel.scroll().visible)
	assert_false(panel.scroll().is_scrolling())
	var details: Label = panel.get_node("%Details")
	assert_eq(panel.scroll().size.y, details.get_combined_minimum_size().y, "as tall as its two lines")
	assert_true(panel.scroll().size.y >= 24.0, "two lines of text show")


## The same panel asks every question in turn, so a list must show after a
## question that had none.
func test_a_list_shows_after_a_question_without_one() -> void:
	var panel: ConfirmPanel = _in_the_picture(ConfirmScene.instantiate())
	panel.ask_with_emphasis("You will be wiped out.", PackedStringArray(["wiped out"]), "Yes", "No")
	await wait_physics_frames(4)
	panel.hide_panel()
	await wait_physics_frames(4)
	panel.ask_with_details("You have a margin call.", PackedStringArray(["A: 1 share", "B: 2 shares"]), "Yes", "No")
	await wait_physics_frames(4)

	var details: Label = panel.get_node("%Details")
	assert_true(panel.scroll().visible)
	assert_eq(panel.scroll().size.y, details.get_combined_minimum_size().y)
	assert_true(panel.scroll().size.y >= 24.0, "two lines of text show")


## Every other question, in both game modes, has no list and no scroll at all.
func test_a_plain_question_has_no_list() -> void:
	var panel: ConfirmPanel = _in_the_picture(ConfirmScene.instantiate())
	panel.ask_with_details("First.", PackedStringArray(["A"]), "Yes", "No")
	panel.ask("Leave the match? You will not be able to come back.", "Leave", "Stay")
	await wait_physics_frames(3)

	assert_false(panel.scroll().visible)
	assert_eq(panel.details_lines().size(), 0, "the last question's list is gone")


## The holdings of a wipe-out are striped by turns, and the totals start under
## the dialog's bright rule (owner, 2026-12-08).
func test_a_wipe_outs_holdings_are_striped_and_the_totals_are_set_apart() -> void:
	var panel: WipeOutPanel = _wipe_out(4)
	var rows: Array[Node] = panel.get_node("%Rows").get_children()

	assert_eq(rows.size(), 4)
	for index: int in rows.size():
		var expected: StringName = CellRow.LINE
		if index % 2 == 1:
			expected = CellRow.LINE_STRIPE
		assert_eq((rows[index] as PanelContainer).theme_type_variation, expected, "holding %d" % index)
	var first: HSeparator = panel.get_node("%Totals").get_child(0) as HSeparator
	assert_not_null(first, "a rule before Cash")
	if first != null:
		assert_eq(first.theme_type_variation, &"SectionRule", "the bright rule, not the faint one")


## What was sold is shown as READY's question showed what would be: the same
## lines, centered (owner, 2026-12-08).
func test_the_sold_list_is_centered_as_the_questions_is() -> void:
	var sale: MarginSalePanel = _in_the_picture(SaleScene.instantiate())
	var question: ConfirmPanel = _in_the_picture(ConfirmScene.instantiate())

	var sold: Label = sale.get_node("%Sales")
	var asked: Label = question.get_node("%Details")
	assert_eq(sold.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	assert_eq(sold.horizontal_alignment, asked.horizontal_alignment)
	assert_eq((sale.get_node("%Total") as Label).horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)


## The MARGIN dialog's figures are striped by turns, with the table kit's own
## line styles (owner, 2026-12-08).
func test_the_margin_dialogs_figures_are_striped() -> void:
	var panel: LoanPanel = _in_the_picture(LoanScene.instantiate())
	var lines: Array[Node] = panel.get_node("%Figures").get_children()

	assert_eq(lines.size(), 8)
	for index: int in lines.size():
		var expected: StringName = CellRow.LINE
		if index % 2 == 1:
			expected = CellRow.LINE_STRIPE
		assert_eq((lines[index] as PanelContainer).theme_type_variation, expected, "line %d" % index)
