extends GutTest
## Trading on margin, on screen (margin-trading-study.md phase M4, §12; decisions.md
## D265-D270, D273): the real playing screen with a StalkleHeads match whose Loans
## switch was on, which `MatchSetup` turns into a margin account.
##
## What a person would check by looking: the bottom bar says MARGIN and the year's
## interest; the side panel's margin lines; the dialog's states (nothing owed, owed,
## at the limit, in a call); the Buy on margin switch, off at the start, and the
## first borrowing BUY's question with its Don't show again box; READY's question in
## a call; the year in review's own section; and that it all fits the picture.


const ScreenScene: PackedScene = preload("res://src/ui/screens/gameplay/gameplay_screen.tscn")
const SettingsScene: PackedScene = preload("res://src/ui/widgets/settings_panel.tscn")

const SEED: int = 20261129

var _screen: GameplayScreen
var _session: LocalSession
var _saved_user: UserSettings


func before_each() -> void:
	_saved_user = UserSettings.load_from()
	var known: UserSettings = UserSettings.load_from()
	known.show_news = true
	known.confirm_margin_buys = true
	known.show_margin_sales = true
	known.save_to()


func after_each() -> void:
	_saved_user.save_to()


## A one-player StalkleHeads match at year 1, Loans on in the lobby.
func _start(mode: GameMode.Value = GameMode.Value.STALKLEHEADS, loans: bool = true) -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = mode
	settings.max_years = 20
	settings.player_count = 1
	settings.loans_enabled = loans
	settings.rng_seed = SEED
	_session = LocalSession.create(settings, MatchSetup.load_library(mode))
	_screen = ScreenScene.instantiate()
	_screen.setup(_session)
	add_child_autofree(_screen)
	add_child_autofree(_session)
	_session.set_ready(&"p0", true)
	_close_news()


func _close_news() -> void:
	if _screen.news_panel() != null:
		_screen.news_panel().close()


func _state() -> GameState:
	return _session.state()


func _player() -> PlayerState:
	return _state().player_by_id(&"p0")


## The dearest company still trading, so a few shares cost more than cash.
func _dear_company() -> StalkState:
	var best: StalkState = null
	for company: CompanyState in _state().market.companies:
		var row: StalkState = _state().stalk_by_id(company.id)
		if row.is_bankrupt or row.price <= 0:
			continue
		if best == null or row.price > best.price:
			best = row
	return best


## Shares of `row` that cost more than cash but stay within buying power.
func _over_cash(row: StalkState) -> int:
	@warning_ignore("integer_division")
	return _player().cash / row.price + 1


## Holds `row`, owes 80% of the holding and has no cash, called at the last year
## end: equity is 20% of holdings, below the 30% line, so the call is open.
func _put_in_call(row: StalkState) -> void:
	var player: PlayerState = _player()
	player.set_shares(row.id, 100)
	player.cash = 0
	@warning_ignore("integer_division")
	player.margin_owed = row.price * 100 * 80 / 100
	player.margin_call = true
	player.net_worth = TradeRules.net_worth(player, _state())
	_screen.refresh()


func _row(stalk_id: StringName) -> CompanyRow:
	return _screen.market_tabs().exchange().row_for(stalk_id)


func _message(panel: ConfirmPanel) -> String:
	return (panel.get_node("%Message") as Label).text


func _press(panel: ConfirmPanel, button: String) -> void:
	(panel.get_node(button) as Button).pressed.emit()


func _open_margin_panel() -> LoanPanel:
	(_screen.get_node("%LoanButton") as Button).pressed.emit()
	return _screen.loan_panel()


# ------------------------------------------------------------------ setup

func test_stalkleheads_with_loans_on_gets_a_margin_account_instead() -> void:
	_start()
	assert_true(_state().settings.margin_enabled)
	assert_false(_state().settings.loans_enabled, "the loans are replaced (D265)")


func test_stalkleheads_with_loans_off_has_neither() -> void:
	_start(GameMode.Value.STALKLEHEADS, false)
	assert_false(_state().settings.margin_enabled)
	assert_false(_state().settings.loans_enabled)


func test_the_base_game_keeps_its_loans() -> void:
	_start(GameMode.Value.BASE)
	assert_false(_state().settings.margin_enabled)
	assert_true(_state().settings.loans_enabled)


## A rematch runs the mode's rules on the same settings again.
func test_turning_margin_on_twice_gives_the_same_settings() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.mode = GameMode.Value.STALKLEHEADS
	settings.loans_enabled = true
	MatchSetup.apply_mode_rules(settings)
	MatchSetup.apply_mode_rules(settings)
	assert_true(settings.margin_enabled)
	assert_false(settings.loans_enabled)


# ------------------------------------------------------------- bottom bar

func test_the_bottom_bar_says_margin_and_the_years_interest() -> void:
	_start()
	assert_eq(_screen.loan_button_text(), "MARGIN")
	assert_eq(_screen.loan_minimum_text(), "", "nothing owed, no interest")
	assert_eq(_screen.loan_nag_text(), "")

	_session.request_margin_borrow(&"p0", 1000)

	assert_eq(_screen.loan_minimum_text(), "Int. $80", "8% of 1,000; the period marks it as short")
	assert_eq(_screen.loan_nag_text(), "", "no call")


func test_a_call_is_on_the_reminder_line() -> void:
	_start()
	var row: StalkState = _dear_company()
	_put_in_call(row)
	var amount: int = MarginRules.call_amount(_player(), _state())
	assert_gt(amount, 0)
	assert_eq(
		_screen.loan_nag_text(),
		"MARGIN CALL: sell %s of stalks by READY, or they are sold." % Palette.format_money(amount),
	)


# ------------------------------------------------------------- side panel

func test_the_side_panel_shows_buying_power_and_no_margin_owed_at_first() -> void:
	_start()
	var lines: PackedStringArray = _screen.market_tabs().side_panel().money_lines()
	assert_eq(lines.size(), 3, "cash, net and buying power: %s" % [lines])
	assert_string_contains(lines[2], "BUYING POWER")
	assert_string_contains(lines[2], Palette.format_money(MarginRules.buying_power(_player(), _state())))


func test_the_side_panel_shows_what_is_owed_and_equity() -> void:
	_start()
	var row: StalkState = _dear_company()
	_session.request_buy(&"p0", row.id, 1)
	_session.request_margin_borrow(&"p0", 500)

	var lines: PackedStringArray = _screen.market_tabs().side_panel().money_lines()

	assert_eq(lines.size(), 6, "%s" % [lines])
	assert_string_contains(lines[2], "MARGIN OWED")
	assert_string_contains(lines[2], "$500")
	assert_string_contains(lines[4], "EQUITY %")
	assert_string_contains(lines[4], "%d%%" % MarginRules.equity_percent(_player(), _state()))
	assert_eq(_screen.market_tabs().side_panel().equity_caption_variation(), &"Faint")


## While something is owed the lines read as a sum from the top (D343): CASH
## plus STALKS less MARGIN OWED is NET, NET over STALKS is EQUITY %, and BUYING
## POWER comes last.
func test_the_side_panel_reads_as_a_sum_while_owing() -> void:
	_start()
	_session.request_buy(&"p0", _dear_company().id, 1)
	_session.request_margin_borrow(&"p0", 500)
	var player: PlayerState = _player()
	var stalks: int = TradeRules.holdings_value(player, _state())

	var lines: PackedStringArray = _screen.market_tabs().side_panel().money_lines()

	var captions: PackedStringArray = ["CASH", "STALKS", "MARGIN OWED", "NET", "EQUITY %", "BUYING POWER"]
	assert_eq(lines.size(), captions.size(), "%s" % [lines])
	for index: int in mini(lines.size(), captions.size()):
		assert_true(lines[index].begins_with(captions[index]), "line %d is %s: %s" % [index, captions[index], lines])
	assert_string_contains(lines[0], Palette.format_money(player.cash))
	assert_string_contains(lines[1], Palette.format_money(stalks))
	assert_eq(player.cash + stalks - player.margin_owed, player.net_worth, "the sum adds up")
	assert_string_contains(lines[3], Palette.format_money(player.net_worth))
	@warning_ignore("integer_division")
	assert_string_contains(lines[4], "%d%%" % (player.net_worth * 100 / stalks))


func test_equity_turns_into_margin_call_in_danger() -> void:
	_start()
	_put_in_call(_dear_company())
	var lines: PackedStringArray = _screen.market_tabs().side_panel().money_lines()
	assert_string_contains(lines[4], "MARGIN CALL")
	assert_string_contains(lines[4], "20%")
	assert_eq(_screen.market_tabs().side_panel().equity_caption_variation(), &"Danger")


# ------------------------------------------------------------- the dialog

func test_the_dialog_with_nothing_owed() -> void:
	_start()
	var panel: LoanPanel = _open_margin_panel()
	assert_eq(panel.title_text(), "Margin Account")
	assert_true(panel.is_borrow_shown())
	assert_false(panel.is_repay_shown(), "nothing to repay")
	assert_true(panel.buy_on_margin_switch().visible)
	assert_false(panel.buy_on_margin_switch().button_pressed, "off at the start of the match")
	assert_string_contains(panel.figures_text(), "Owed: $0")
	assert_string_contains(panel.figures_text(), "Borrowing max: %s" % Palette.format_money(
		MarginRules.borrowing_room(_player(), _state())
	))
	assert_eq(panel.figure_label("EquityPercent").theme_type_variation, &"Bull", "owing nothing is safe")
	assert_eq(panel.figure_label("CallFall").text, Palette.NO_FIGURE, "no line while nothing is owed")
	assert_eq(panel.figure_label("WipeOutFall").text, Palette.NO_FIGURE)
	assert_eq(panel.warning_text(), "")


## The figures are a list, one to a row, in the owner's order (manual run of AU).
func test_the_figures_are_one_to_a_row_in_order() -> void:
	_start()
	var panel: LoanPanel = _open_margin_panel()
	var captions: Array[String] = []
	for line: String in panel.figures_text().split("\n"):
		captions.append(line.get_slice(":", 0))
	assert_eq(captions, [
		"Owed", "Equity", "Stalks", "Equity %", "Buying power", "Borrowing max",
		"Fall to before margin call", "Fall to before wipe-out",
	] as Array[String])
	assert_eq(panel.status_text(), "", "the old two-line status is not used for margin")


func test_the_dialog_while_owing_shows_the_cushion() -> void:
	_start()
	var row: StalkState = _dear_company()
	var shares: int = _player().cash / row.price
	_session.request_buy(&"p0", row.id, shares)
	_session.request_margin_borrow(&"p0", 2000)
	_session.request_buy(&"p0", row.id, 2000 / row.price)
	var panel: LoanPanel = _open_margin_panel()

	assert_true(panel.is_repay_shown())
	assert_true(panel.is_borrow_shown())
	var floor_value: int = MarginRules.holdings_at_call(_player())
	assert_gt(floor_value, 0, "cash no longer covers what is owed")
	assert_eq(panel.figure_label("CallFall").text, "%s (-%d%%)" % [
		Palette.format_money(floor_value), MarginRules.call_fall_percent(_player(), _state()),
	])
	assert_eq(panel.figure_label("WipeOutFall").text, "%s (-%d%%)" % [
		Palette.format_money(MarginRules.holdings_at_wipe_out(_player())),
		MarginRules.wipe_out_fall_percent(_player(), _state()),
	])
	assert_eq(panel.warning_text(), "", "the lines are figures now, not a sentence")
	assert_lt(_player().cash, _player().margin_owed)
	assert_eq(panel.repay_max_button().text, "Repay Max", "cash does not cover it all")


## The repay row works as the borrow row does: the button fills in the amount,
## and only Repay repays (manual run of AU).
func test_repay_max_fills_in_and_only_repay_repays() -> void:
	_start()
	var row: StalkState = _dear_company()
	@warning_ignore("integer_division")
	_session.request_buy(&"p0", row.id, 2000 / row.price)
	_player().margin_owed = 50000
	_screen.refresh()
	var panel: LoanPanel = _open_margin_panel()
	var cash: int = _player().cash
	assert_true(panel.repay_button().disabled, "nothing typed yet")

	panel.repay_max_button().pressed.emit()

	assert_eq(panel.repay_amount_text(), str(cash), "the most cash can repay")
	assert_eq(_player().margin_owed, 50000, "nothing repaid yet")
	assert_false(panel.repay_button().disabled, "Repay is ready to press")
	assert_eq(panel.repay_button().theme_type_variation, &"PrimaryButton")

	panel.repay_button().pressed.emit()

	assert_eq(_player().margin_owed, 50000 - cash)
	assert_eq(_player().cash, 0)


func test_it_says_repay_all_only_when_cash_covers_everything() -> void:
	_start()
	_player().margin_owed = 100
	_screen.refresh()
	var panel: LoanPanel = _open_margin_panel()
	assert_eq(panel.repay_max_button().text, "Repay All")
	panel.repay_max_button().pressed.emit()
	assert_eq(panel.repay_amount_text(), "100", "all of it")


func test_the_dialog_at_the_limit_offers_nothing_more() -> void:
	_start()
	var room: int = MarginRules.borrowing_room(_player(), _state())
	_session.request_margin_borrow(&"p0", room)
	var panel: LoanPanel = _open_margin_panel()
	assert_eq(_player().margin_owed, room)
	assert_string_contains(panel.figures_text(), "Borrowing max: $0")
	assert_eq(_session.why_not_margin_borrow(&"p0", 1).is_empty(), false, "the limit is reached")


func test_the_dialog_in_a_call_hides_borrow_and_says_what_to_sell() -> void:
	_start()
	_put_in_call(_dear_company())
	var panel: LoanPanel = _open_margin_panel()
	assert_false(panel.is_borrow_shown(), "nothing can be borrowed in a call")
	assert_true(panel.is_repay_shown())
	assert_string_starts_with(panel.warning_text(), "MARGIN CALL. Sell %s of stalks" % Palette.format_money(
		MarginRules.call_amount(_player(), _state())
	))
	assert_eq(panel.figure_label("EquityPercent").theme_type_variation, &"Danger")
	assert_eq(panel.figure_label("CallFall").text, "Now")
	assert_eq(panel.figure_label("CallFall").theme_type_variation, &"Danger")


## Equity % and the fall lines go green, yellow, red as the danger nears
## (owner, manual run of AU). Owing is set directly so each band is exact.
func test_the_figures_are_coloured_by_how_close_the_danger_is() -> void:
	_start()
	var row: StalkState = _dear_company()
	@warning_ignore("integer_division")
	var shares: int = 4000 / row.price
	_session.request_buy(&"p0", row.id, shares)
	var held: int = TradeRules.holdings_value(_player(), _state())
	_player().cash = 0
	var panel: LoanPanel = _open_margin_panel()
	# [owed as a percent of holdings, Equity % colour, call line colour]
	for case: Array in [[20, &"Bull", &"Bull"], [50, &"Caution", &"Caution"], [64, &"Danger", &"Danger"]]:
		@warning_ignore("integer_division")
		_player().margin_owed = held * (case[0] as int) / 100
		panel.refresh()
		var percent: int = MarginRules.equity_percent(_player(), _state())
		assert_eq(panel.figure_label("EquityPercent").text, "%d%%" % percent)
		assert_eq(panel.figure_label("EquityPercent").theme_type_variation, case[1],
			"equity %d%%" % percent)
		assert_eq(panel.figure_label("CallFall").theme_type_variation, case[2],
			"a call %d%% away" % MarginRules.call_fall_percent(_player(), _state()))
	assert_false(MarginRules.is_in_call(_player(), _state()), "still short of a call")


func test_cash_that_covers_what_is_owed_shows_no_line() -> void:
	_start()
	_player().margin_owed = 100
	_screen.refresh()
	var panel: LoanPanel = _open_margin_panel()
	assert_eq(panel.figure_label("CallFall").text, "None")
	assert_eq(panel.figure_label("WipeOutFall").text, "None")
	assert_eq(panel.figure_label("WipeOutFall").theme_type_variation, &"Bull")


func test_borrowing_and_repaying_from_the_dialog() -> void:
	_start()
	var panel: LoanPanel = _open_margin_panel()
	panel.borrow_requested.emit(700)
	assert_eq(_player().margin_owed, 700)
	assert_false(panel.is_showing(), "an errand done closes the panel")
	assert_eq(_screen.current_message(), "Borrowed on margin. $700 owed.")

	panel = _open_margin_panel()
	panel.payment_requested.emit(200)
	assert_eq(_player().margin_owed, 500)
	assert_eq(_screen.current_message(), "Repaid. $500 still owed on margin.")


# ---------------------------------------------------- the switch and BUY

func test_with_the_switch_off_a_buy_over_cash_is_refused_as_before() -> void:
	_start()
	var row: StalkState = _dear_company()
	var shares: int = _over_cash(row)
	var box: CompanyRow = _row(row.id)
	box.type_amount(str(shares))
	assert_true(box.buy_is_blocked(), "the board greys it, as without margin")

	box.press_buy()

	assert_eq(_player().shares_of(row.id), 0)
	assert_eq(_player().margin_owed, 0, "the switch off never borrows")
	assert_false(_screen.margin_buy_confirm().is_open(), "and never asks")


## Every tooltip on the margin account's screens is wrapped at TermTips.MAX_CHARS,
## the standard every other tooltip keeps (D184): the dialog, its switch, the
## side panel and the bottom bar, owing and in a call.
func test_every_margin_tooltip_is_wrapped() -> void:
	_start()
	var row: StalkState = _dear_company()
	_player().margin_owed = 1000
	_player().cash = 0
	_screen.refresh()
	var panel: LoanPanel = _open_margin_panel()
	(panel.get_node("%BorrowAmount") as LineEdit).text = "999999"
	(panel.get_node("%BorrowAmount") as LineEdit).text_changed.emit("999999")
	_assert_tooltips_wrapped(_screen)
	panel.hide_panel()
	_put_in_call(row)
	_assert_tooltips_wrapped(_screen)


func _assert_tooltips_wrapped(node: Node) -> void:
	var control: Control = node as Control
	if control != null:
		for line: String in control.tooltip_text.split("\n"):
			assert_lte(line.length(), TermTips.MAX_CHARS, "%s: %s" % [control.get_path(), line])
	for child: Node in node.get_children():
		_assert_tooltips_wrapped(child)


## The greyed BUY's tooltip names the switch, and is wrapped like every other
## tooltip so it stays beside the pointer (AU, D268 addendum).
func test_the_greyed_buy_names_the_switch_in_a_wrapped_tooltip() -> void:
	_start()
	var row: StalkState = _dear_company()
	var box: CompanyRow = _row(row.id)
	box.type_amount(str(_over_cash(row)))
	var tip: String = (box.trade_box().get_node("%BuyButton") as Button).tooltip_text
	var cost: int = TradeRules.purchase_cost(row, _over_cash(row))
	assert_eq(tip.replace("\n", " "), GameplayScreen.SWITCH_HINT % [
		Palette.format_money(cost), Palette.format_money(_player().cash),
	])
	assert_eq(_session.why_not_buy(&"p0", row.id, _over_cash(row), false), TradeRules.unaffordable_reason(
		cost, _player().cash
	), "the host's refusal stays the plain one")
	for line: String in tip.split("\n"):
		assert_lte(line.length(), TermTips.MAX_CHARS, "line: %s" % line)


func test_switched_on_the_first_borrowing_buy_asks_and_go_back_borrows_nothing() -> void:
	_start()
	var row: StalkState = _dear_company()
	var shares: int = _over_cash(row)
	_open_margin_panel().buy_on_margin_switch().toggled.emit(true)
	assert_true(_screen.is_buying_on_margin())
	var box: CompanyRow = _row(row.id)
	box.type_amount(str(shares))
	assert_false(box.buy_is_blocked(), "within buying power, so the board allows it")

	box.press_buy()

	var confirm: ConfirmPanel = _screen.margin_buy_confirm()
	assert_true(confirm.is_open(), "the first borrowing BUY asks")
	var cost: int = TradeRules.purchase_cost(row, shares)
	assert_eq(_message(confirm), "This buy costs %s, but you only have %s in cash. You will need to borrow %s on margin, at 8%% interest per year, to complete this purchase." % [
		Palette.format_money(cost), Palette.format_money(_player().cash),
		Palette.format_money(cost - _player().cash),
	])
	assert_true((confirm.get_node("%DontShowAgain") as CheckBox).visible)
	assert_eq((confirm.get_node("%ConfirmButton") as Button).text, "Buy on margin")
	assert_eq((confirm.get_node("%CancelButton") as Button).text, "Go back")

	_press(confirm, "%CancelButton")

	assert_eq(_player().shares_of(row.id), 0, "nothing bought")
	assert_eq(_player().margin_owed, 0, "nothing borrowed")
	assert_true(UserSettings.load_from().confirm_margin_buys, "still asks next time")


func test_confirming_borrows_and_dont_show_again_stops_the_question() -> void:
	_start()
	var row: StalkState = _dear_company()
	_open_margin_panel().buy_on_margin_switch().toggled.emit(true)
	_screen.loan_panel().hide_panel()
	var shares: int = _over_cash(row)
	var cash: int = _player().cash
	var box: CompanyRow = _row(row.id)
	box.type_amount(str(shares))
	box.press_buy()
	var confirm: ConfirmPanel = _screen.margin_buy_confirm()
	(confirm.get_node("%DontShowAgain") as CheckBox).button_pressed = true

	_press(confirm, "%ConfirmButton")

	assert_eq(_player().shares_of(row.id), shares)
	assert_eq(_player().margin_owed, TradeRules.purchase_cost(row, shares) - cash, "borrowed only the shortfall")
	assert_false(UserSettings.load_from().confirm_margin_buys, "kept as a local setting")

	box.type_amount("1")
	box.press_buy()
	assert_false(confirm.is_open(), "a later borrowing BUY goes straight through")
	assert_eq(_player().shares_of(row.id), shares + 1)


func test_a_buy_within_cash_never_asks() -> void:
	_start()
	_open_margin_panel().buy_on_margin_switch().toggled.emit(true)
	var row: StalkState = _dear_company()
	_row(row.id).type_amount("1")
	_row(row.id).press_buy()
	assert_false(_screen.margin_buy_confirm().is_open())
	assert_eq(_player().shares_of(row.id), 1)
	assert_eq(_player().margin_owed, 0)


## Fourth request after AU: the box shows what cash buys while cash buys any;
## only where cash buys none, and the switch is on, does it show what buying
## power buys, in the margin colour. The tooltip carries the margin number
## while cash is shown.
func test_the_quantity_hint_shows_margin_only_where_cash_buys_none() -> void:
	_start()
	var row: StalkState = _dear_company()
	var box: TradeBox = _row(row.id).trade_box()
	var amount: LineEdit = box.get_node("%Amount")
	@warning_ignore("integer_division")
	var with_cash: int = _player().cash / row.price
	assert_gt(with_cash, 0)
	assert_eq(amount.placeholder_text, str(with_cash), "switch off: what cash buys")
	assert_eq(amount.tooltip_text, "Most you can afford: %d" % with_cash)

	_open_margin_panel().buy_on_margin_switch().toggled.emit(true)

	var with_margin: int = MarginRules.max_affordable_on_margin(_player(), row, _state())
	assert_eq(amount.placeholder_text, str(with_cash), "switch on, cash buys some: still cash")
	assert_false(box.is_margin_hint())
	assert_eq(amount.theme_type_variation, &"")
	assert_eq(amount.tooltip_text, "Most you can afford: %d\nOn margin: %d" % [with_cash, with_margin])

	_player().cash = row.price - 1
	_screen.refresh()

	with_margin = MarginRules.max_affordable_on_margin(_player(), row, _state())
	assert_gt(with_margin, 0)
	assert_eq(amount.placeholder_text, str(with_margin), "cash buys none: what buying power buys")
	assert_true(box.is_margin_hint())
	assert_eq(amount.theme_type_variation, &"MarginLineEdit")
	assert_eq(amount.get_theme_color("font_placeholder_color"), Palette.MARGIN_HINT, "a greyed red")
	assert_string_contains(amount.tooltip_text.replace("\n", " "), "on margin: %d" % with_margin)

	box.type_amount(str(with_margin))
	assert_false(box.buy_is_blocked(), "the number shown can be bought")
	box.type_amount(str(with_margin + 1))
	assert_true(box.buy_is_blocked(), "and one more cannot")


## Regression (owner, after AU): after settling a call, the box offered all
## cash would buy while BUY refused anything past the clearing level. Holdings
## 100 shares, cash 50 shares' worth, owed 95: equity 55 of 100 held, so 1,500
## of room at 40%, 37 shares, where cash buys 50.
func test_after_a_call_the_box_offers_only_what_keeps_forty_percent() -> void:
	_start()
	var row: StalkState = _dear_company()
	var player: PlayerState = _player()
	player.set_shares(row.id, 100)
	player.cash = row.price * 50
	player.margin_owed = row.price * 95
	player.margin_call = true
	player.net_worth = TradeRules.net_worth(player, _state())
	_screen.refresh()
	assert_false(MarginRules.is_in_call(player, _state()), "settled: 55%")

	var box: TradeBox = _row(row.id).trade_box()
	var amount: LineEdit = box.get_node("%Amount")
	assert_eq(amount.placeholder_text, "37")
	assert_eq(amount.tooltip_text, "Most you can buy: 37
" + TermTips.fit(MarginRules.CALL_LIMIT_HINT))
	box.type_amount("37")
	assert_false(box.buy_is_blocked(), "the number shown can be bought")
	box.type_amount("38")
	assert_true(box.buy_is_blocked(), "and one more cannot")


func test_the_switch_is_off_on_a_new_screen() -> void:
	_start()
	_open_margin_panel().buy_on_margin_switch().toggled.emit(true)
	var next: GameplayScreen = ScreenScene.instantiate()
	next.setup(_session)
	add_child_autofree(next)
	assert_false(next.is_buying_on_margin(), "off at the start of every match (D268)")


func test_a_buy_in_a_call_is_refused_with_its_reason() -> void:
	_start()
	var row: StalkState = _dear_company()
	_put_in_call(row)
	_open_margin_panel().buy_on_margin_switch().toggled.emit(true)
	assert_eq(_session.why_not_buy(&"p0", row.id, 1, true), MarginRules.CALL_REASON)
	assert_eq(_session.why_not_buy(&"p0", row.id, 1, false), MarginRules.CALL_REASON)
	_row(row.id).type_amount("1")
	assert_true(_row(row.id).buy_is_blocked())


# ---------------------------------------------------------------- READY

func test_ready_in_a_call_asks_and_says_what_will_be_sold() -> void:
	_start()
	_put_in_call(_dear_company())
	var year: int = _state().year
	var sold: int = MarginRules.forced_sale_value(_player(), _state())
	var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(_player(), _state())
	_screen.size = Vector2(640, 360)

	(_screen.get_node("%ReadyButton") as Button).pressed.emit()

	var confirm: ConfirmPanel = _screen.confirm_panel()
	assert_true(confirm.is_open())
	assert_eq(_state().year, year, "not until answered")
	assert_eq(_message(confirm), (
		"You have a margin call: Your equity is 20% of your stalks. "
		+ "A call comes whenever your equity drops below 30%. "
		+ "If you ready now and don't cover, %s of stalks will be sold at this year's prices, " % Palette.format_money(sold)
		+ "starting with your largest holdings. "
		+ "Your stalks will be sold until your equity is back up to 40%."
	))
	# The sale is a list under the question, which alone scrolls (D376).
	assert_eq(confirm.details_lines(), MarginSaleText.lines(plan, _state()))
	await wait_physics_frames(3)
	var list: Label = confirm.get_node("%Details")
	assert_true(confirm.scroll().visible)
	assert_eq(confirm.scroll().size.y, list.get_combined_minimum_size().y, "the list shows, whole")
	assert_eq((confirm.get_node("%ConfirmButton") as Button).text, "Ready anyway")

	_press(confirm, "%ConfirmButton")
	assert_eq(_state().year, year + 1, "never a block")


func test_go_back_from_ready_opens_the_margin_account() -> void:
	_start()
	_put_in_call(_dear_company())
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%CancelButton")
	assert_true(_screen.loan_panel().is_showing())
	assert_false(_player().is_ready)


# ------------------------------------------------------- year in review

func test_the_year_in_review_shows_the_forced_sale() -> void:
	_start()
	var row: StalkState = _dear_company()
	_put_in_call(row)
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%ConfirmButton")

	var lines: PackedStringArray = _screen.year_digest().lines_text()
	var text: String = "\n".join(lines)
	assert_string_contains(text, "YOUR MARGIN ACCOUNT")
	assert_string_contains(text, "Sold for the margin call")
	assert_string_contains(text, row.definition.board_symbol())
	assert_string_contains(text, "Margin owed")
	assert_string_contains(_screen.info_text(), "Margin call sale")


## READY's question lists each holding that would go (D311), and after the year
## the report lists the same lines: the preview and the sale cannot disagree.
func test_the_question_lists_the_sale_and_the_report_after_the_year_matches_it() -> void:
	_start()
	var row: StalkState = _dear_company()
	_put_in_call(row)
	var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(_player(), _state())
	var preview: PackedStringArray = MarginSaleText.lines(plan, _state())
	assert_eq(preview.size(), 1, "one holding, so one line")
	assert_string_starts_with(preview[0], "%s: %d shares at %s, " % [
		row.definition.board_symbol(), plan[0].shares, Palette.format_money(row.price),
	])

	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	assert_eq(_screen.confirm_panel().details_lines(), preview, "the question lists the sale")
	_press(_screen.confirm_panel(), "%ConfirmButton")

	var panel: MarginSalePanel = _screen.margin_sale_panel()
	assert_not_null(panel)
	if panel == null:
		return
	assert_true(panel.is_showing())
	assert_eq(panel.sales_lines(), preview, "what was sold is what was shown")
	var change: MarginYearChange = _state().history[-1].margin_change_for(&"p0")
	assert_eq(panel.total_text(), "Total: %s" % Palette.format_money(change.forced_sale_proceeds()))
	assert_false(panel.dont_show_again_box().button_pressed, "unticked the first time")
	assert_string_contains(panel.why_text(), "40%")


func test_dont_show_again_on_the_sale_report_is_kept_and_stops_it() -> void:
	_start()
	_put_in_call(_dear_company())
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%ConfirmButton")
	var panel: MarginSalePanel = _screen.margin_sale_panel()
	panel.dont_show_again_box().button_pressed = true
	assert_false(UserSettings.load_from().show_margin_sales, "saved the moment it is ticked")
	panel.hide_panel()

	# Called again, not covered again: no report this time.
	_close_news()
	_player().clear_holdings()
	_put_in_call(_dear_company())
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%ConfirmButton")
	assert_false(_state().history[-1].margin_change_for(&"p0").forced_sales.is_empty(), "set-up: sold again")
	assert_false(panel.is_showing())


func test_a_year_with_no_forced_sale_shows_no_report() -> void:
	_start()
	_session.request_margin_borrow(&"p0", 1000)
	_session.set_ready(&"p0", true)
	assert_null(_screen.margin_sale_panel())


## The MARGIN dialog is the way back from the report's Don't show again. Not
## Settings: the title screen's card is a fixed size and has no room (D312).
func test_the_margin_dialog_turns_the_sale_report_back_on() -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.show_margin_sales = false
	stored.save_to()
	_start()
	var panel: LoanPanel = _open_margin_panel()
	var check: CheckBox = panel.margin_sales_switch()
	assert_true(check.visible)
	assert_false(check.button_pressed, "shows the setting as it is")
	check.button_pressed = true
	assert_true(UserSettings.load_from().show_margin_sales)


func test_the_base_games_loan_dialog_has_no_sale_report_switch() -> void:
	_start(GameMode.Value.BASE)
	_session.set_ready(&"p0", true)
	_close_news()
	var panel: LoanPanel = _open_margin_panel()
	assert_false(panel.margin_sales_switch().visible)


func test_the_sale_report_fits_the_picture() -> void:
	_start()
	_put_in_call(_dear_company())
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%ConfirmButton")
	_screen.size = Vector2(640, 360)
	await wait_physics_frames(2)
	var dialog: Control = _screen.margin_sale_panel().get_node("Centre/Dialog")
	var size: Vector2 = dialog.get_combined_minimum_size()
	assert_true(size.x <= 640.0, "the report needs %d px across" % size.x)
	assert_true(size.y <= 360.0, "the report needs %d px down" % size.y)


## D339: the forced sale is announced in MARGIN CALLS, the section every player
## sees, above the player's own YOUR MARGIN ACCOUNT.
func test_the_forced_sale_is_announced_above_the_players_own_account() -> void:
	_start()
	var row: StalkState = _dear_company()
	_put_in_call(row)
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%ConfirmButton")

	var lines: PackedStringArray = _screen.year_digest().lines_text()
	var heading: int = lines.find(MarginAnnouncementText.HEADING)
	assert_true(heading >= 0, "the public section is there")
	var line: String = lines[heading + 1]
	assert_string_contains(line, _player().display_name)
	assert_string_contains(line, MarginAnnouncementText.SALE)
	assert_string_contains(line, row.definition.board_symbol())
	assert_true(heading < lines.find("YOUR MARGIN ACCOUNT"), "and above the private one")


## An announcement's detail can run past the line (a forced sale of several
## companies), so it is its own tooltip, but only while it is cut off (D345,
## D372), and wrapped as every tooltip is.
func test_an_announcements_detail_is_its_tooltip_only_when_cut_off() -> void:
	_start()
	var row: StalkState = _dear_company()
	_put_in_call(row)
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%ConfirmButton")
	await wait_physics_frames(3)

	var line: CellRow = _screen.year_digest().public_row(0)
	var detail: String = line.cell_text(2)
	assert_string_contains(detail, row.definition.board_symbol(), "set-up: the sale's detail")
	line.refresh_clip_tooltip(2)
	assert_false(line.cell_overflows(2), "set-up: one company's sale fits")
	assert_eq(line.cell_tooltip(2), "", "a detail that fits has no tooltip")
	var long: String = "%s, %s, %s, %s" % [detail, detail, detail, detail]
	line.set_texts([line.cell_text(0), line.cell_text(1), long])
	line.set_cell_tooltip_when_clipped(2, long)
	await wait_physics_frames(2)
	line.refresh_clip_tooltip(2)
	assert_true(line.cell_overflows(2), "set-up: four times as long is cut off")
	assert_eq(line.cell_tooltip(2), TermTips.fit(long))


## The Market tab's narrow copy says the same, each line in two: the name and
## the event, then the detail under them.
func test_the_market_tabs_copy_announces_it_in_two_lines() -> void:
	_start()
	var row: StalkState = _dear_company()
	_put_in_call(row)
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%ConfirmButton")

	_screen.market_tabs().select_tab(MarketTabs.Tab.MARKET)
	var lines: PackedStringArray = _screen.market_tabs().market_tab().review().lines_text()
	var heading: int = lines.find(MarginAnnouncementText.HEADING)
	assert_true(heading >= 0, "the public section is there")
	assert_string_contains(lines[heading + 1], MarginAnnouncementText.SALE)
	assert_false(lines[heading + 1].contains(row.definition.board_symbol()), "the detail is not on the first line")
	assert_string_contains(lines[heading + 2], row.definition.board_symbol())
	# D375: the section's bright rule is the only line over it, and a detail
	# too long for the line is whole in its tooltip, as in the news panel.
	var review: YearDigestPanel = _screen.market_tabs().market_tab().review()
	assert_false((review.get_node("%DividerC") as Control).visible, "no dark rule over the bright one")
	await wait_physics_frames(3)
	var detail_line: CellRow = review.public_row(1)
	var detail: String = detail_line.cell_text(1)
	detail_line.refresh_clip_tooltip(1)
	assert_eq(detail_line.cell_tooltip(1), "", "a detail that fits has no tooltip")
	var long: String = "%s, %s, %s, %s, %s" % [detail, detail, detail, detail, detail]
	detail_line.set_texts(["", long])
	detail_line.set_cell_tooltip_when_clipped(1, long)
	await wait_physics_frames(2)
	detail_line.refresh_clip_tooltip(1)
	assert_true(detail_line.cell_overflows(1), "set-up: five times as long is cut off")
	assert_eq(detail_line.cell_tooltip(1), TermTips.fit(long))


func test_a_year_with_only_interest_announces_nothing() -> void:
	_start()
	_session.request_margin_borrow(&"p0", 1000)
	_session.set_ready(&"p0", true)
	_close_news()
	var lines: PackedStringArray = _screen.year_digest().lines_text()
	assert_false(lines.has(MarginAnnouncementText.HEADING), "interest is not news")
	assert_true(lines.has("YOUR MARGIN ACCOUNT"), "set-up: the account did change")


func test_a_year_with_nothing_on_margin_has_no_section() -> void:
	_start()
	_session.set_ready(&"p0", true)
	_close_news()
	var text: String = "\n".join(_screen.year_digest().lines_text())
	assert_false(text.contains("YOUR MARGIN ACCOUNT"))


func test_interest_is_in_the_years_summary() -> void:
	_start()
	_session.request_margin_borrow(&"p0", 1000)
	_session.set_ready(&"p0", true)
	assert_string_contains(_screen.info_text(), "Margin interest $80")


# ---------------------------------------------------------------- fit

## D274: below 40% with no call, READY says how far a fall wipes the player
## out, and Go back opens the margin account. Above 40% it asks nothing.
func test_ready_below_the_clearing_level_warns_about_a_wipe_out() -> void:
	_start()
	var row: StalkState = _dear_company()
	var player: PlayerState = _player()
	player.set_shares(row.id, 100)
	player.cash = 0
	@warning_ignore("integer_division")
	player.margin_owed = row.price * 100 * 65 / 100
	player.net_worth = TradeRules.net_worth(player, _state())
	_screen.refresh()
	assert_lt(MarginRules.equity_percent(player, _state()), MarginRules.CLEAR_AT_PERCENT)
	var year: int = _state().year

	(_screen.get_node("%ReadyButton") as Button).pressed.emit()

	var confirm: ConfirmPanel = _screen.confirm_panel()
	assert_true(confirm.is_open())
	assert_eq(_state().year, year, "not until answered")
	# The owner's wording (manual run of AU).
	var held: int = TradeRules.holdings_value(player, _state())
	assert_lt(MarginRules.holdings_at_wipe_out(player), held, "a fall can still be survived")
	assert_string_contains(_message(confirm), "Your equity is %d%% of your stalks. You will be wiped out if your stalks fall by more than %d%%, or they have a combined value below %s. Everything will be sold and you will be bankrupt." % [
		MarginRules.equity_percent(player, _state()),
		MarginRules.wipe_out_fall_percent(player, _state()),
		Palette.format_money(MarginRules.holdings_at_wipe_out(player)),
	])
	assert_true(_message(confirm).contains("\n\nThere will be a margin call"), "a paragraph of its own")
	assert_true(confirm.is_emphasized(), "You will be wiped out, in red")
	var red: String = "[color=#%s]" % Palette.DANGER.to_html(false)
	assert_string_contains(confirm.rich_message_text(), red + "You will be wiped out[/color]")
	assert_string_contains(confirm.rich_message_text(), "more than %s%d%%[/color]" % [
		red, MarginRules.wipe_out_fall_percent(player, _state()),
	], "the fall in red too")
	assert_string_contains(confirm.rich_message_text(), "below %s%s[/color]" % [
		red, Palette.format_money(MarginRules.holdings_at_wipe_out(player)),
	], "and the value")
	_press(confirm, "%CancelButton")
	assert_true(_screen.loan_panel().is_showing(), "Go back opens the margin account")


## Owing so much that prices holding already makes a call once interest is
## added: no fall to name, so the question names the value to rise to.
func test_a_call_line_above_todays_value_is_named_as_a_rise() -> void:
	_start()
	var row: StalkState = _dear_company()
	var player: PlayerState = _player()
	player.set_shares(row.id, 100)
	player.cash = 0
	@warning_ignore("integer_division")
	player.margin_owed = row.price * 100 * 65 / 100
	player.net_worth = TradeRules.net_worth(player, _state())
	_screen.refresh()
	assert_eq(MarginRules.call_fall_percent(player, _state()), 0, "set-up: the line is above today's value")
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	assert_string_ends_with(_message(_screen.confirm_panel()),
		"There will be a margin call unless your stalks rise to at least %s this year." % (
			Palette.format_money(MarginRules.holdings_at_call(player))
		))


# ------------------------------------------------- REPAY on HOLDINGS

## Asked for in the manual run of AU: repay without opening MARGIN.
func test_holdings_repay_shows_only_while_owing() -> void:
	_start()
	var side: SidePanel = _screen.market_tabs().side_panel()
	assert_false(side.repay_row().visible, "nothing owed")
	_session.request_margin_borrow(&"p0", 1000)
	_screen.refresh()
	assert_true(side.repay_row().visible)
	assert_eq(side.repay_field().placeholder_text, str(MarginRules.most_repayable(_player())))
	assert_true(side.repay_button().disabled, "nothing typed")


func test_holdings_repay_pays_and_empties_the_box() -> void:
	_start()
	_session.request_margin_borrow(&"p0", 1000)
	_screen.refresh()
	var side: SidePanel = _screen.market_tabs().side_panel()
	side.repay_field().text = "400"
	side.repay_field().text_changed.emit("400")
	assert_false(side.repay_button().disabled)

	side.repay_button().pressed.emit()

	assert_eq(_player().margin_owed, 600)
	assert_eq(side.repay_field().text, "", "emptied")
	assert_eq(_screen.current_message(), "Repaid. $600 still owed on margin.")

	side.repay_field().text = "600"
	side.repay_field().text_submitted.emit("600")
	assert_eq(_player().margin_owed, 0, "Enter pays too")
	assert_false(side.repay_row().visible, "nothing left to repay")


func test_holdings_repay_refuses_more_than_cash() -> void:
	_start()
	_session.request_margin_borrow(&"p0", 1000)
	_screen.refresh()
	var side: SidePanel = _screen.market_tabs().side_panel()
	var too_much: String = str(_player().cash + 1)
	side.repay_field().text = too_much
	side.repay_field().text_changed.emit(too_much)
	assert_true(side.repay_button().disabled)
	assert_eq(side.repay_field().theme_type_variation, &"InvalidLineEdit")
	assert_string_starts_with(side.repay_button().tooltip_text, "A repayment of %s is more" % too_much)


## Every other question shows plain, with nothing in red.
func test_other_questions_are_not_emphasized() -> void:
	_start()
	_put_in_call(_dear_company())
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	assert_true(_screen.confirm_panel().is_open())
	assert_false(_screen.confirm_panel().is_emphasized())


## A wipe-out says so in front of the news, with the year that did it (owner,
## manual run of AU).
func test_a_wipe_out_shows_what_did_it() -> void:
	_start()
	var row: StalkState = _dear_company()
	var player: PlayerState = _player()
	player.set_shares(row.id, 100)
	player.cash = 0
	@warning_ignore("integer_division")
	player.margin_owed = row.price * 100 * 3
	player.net_worth = TradeRules.net_worth(player, _state())
	_screen.refresh()
	var start_value: int = row.price * 100

	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	_press(_screen.confirm_panel(), "%ConfirmButton")

	var change: MarginYearChange = _state().history[-1].margin_change_for(&"p0")
	assert_true(change.wiped_out, "owing three times the holding")
	var panel: WipeOutPanel = _screen.wipe_out_panel()
	assert_not_null(panel)
	if panel == null:
		return
	assert_true(panel.is_showing())
	assert_eq(_screen.get_child(-1), panel, "in front of the news")
	# The owner's wording (manual run of AU).
	assert_eq(panel.why_text(), (
		"At the end of the year, your stalks and cash were worth a combined %s. " % Palette.format_money(change.worth_at_wipe_out())
		+ "Including this year's interest of %s, you owed %s on your margin account. " % [
			Palette.format_money(change.interest_added), Palette.format_money(change.owed_at_wipe_out),
		]
		+ "Your equity was %s, meaning you owe more than you own. " % Palette.format_money(
			change.worth_at_wipe_out() - change.owed_at_wipe_out
		)
		+ "All your stalks were sold and your cash was seized. You are bankrupt. You are worthless. "
		+ "The %s you could not repay has been written off, thanks to the generosity of your broker." % (
			Palette.format_money(change.written_off)
		)
	))
	var rows: PackedStringArray = panel.rows_text()
	assert_string_starts_with(rows[0], "%s x100: " % String(row.definition.ticker))
	assert_eq(rows.size(), 5, "the holding, cash, the total, owed and equity")
	assert_string_starts_with(rows[3], "Owed: %s" % Palette.format_money(change.owed_at_wipe_out))
	assert_string_starts_with(rows[4], "Equity: %s" % Palette.format_money(
		change.worth_at_wipe_out() - change.owed_at_wipe_out
	))
	assert_eq(change.worth_before(), start_value)

	panel.hide_panel()
	assert_false(panel.is_showing())


func test_ready_above_the_clearing_level_asks_nothing() -> void:
	_start()
	var row: StalkState = _dear_company()
	var player: PlayerState = _player()
	player.set_shares(row.id, 100)
	player.cash = 0
	@warning_ignore("integer_division")
	player.margin_owed = row.price * 100 * 50 / 100
	_screen.refresh()
	var year: int = _state().year
	(_screen.get_node("%ReadyButton") as Button).pressed.emit()
	assert_false(_screen.confirm_panel().is_open())
	assert_eq(_state().year, year + 1)


## The new lines fit the 640 x 360 picture: the board with the margin lines and
## the call, and the dialog in a call, the longest it gets.
func test_the_margin_lines_and_dialog_fit_the_picture() -> void:
	_start()
	_put_in_call(_dear_company())
	_screen.size = Vector2(640, 360)
	await wait_physics_frames(2)
	var needed: Vector2 = _screen.get_combined_minimum_size()
	assert_true(needed.x <= 640.0, "the board needs %d px across" % needed.x)
	assert_true(needed.y <= 360.0, "the board needs %d px down" % needed.y)
	var panel: LoanPanel = _open_margin_panel()
	await wait_physics_frames(2)
	var dialog: Control = panel.get_node("Centre/Dialog")
	var size: Vector2 = dialog.get_combined_minimum_size()
	assert_true(size.x <= 640.0, "the dialog needs %d px across" % size.x)
	assert_true(size.y <= 360.0, "the dialog needs %d px down" % size.y)

	# Owing and clear of a call: both warning lines and the repay row.
	panel.hide_panel()
	_player().margin_call = false
	_player().cash = 100
	_screen.refresh()
	panel = _open_margin_panel()
	await wait_physics_frames(2)
	size = dialog.get_combined_minimum_size()
	assert_true(size.y <= 360.0, "owing, the dialog needs %d px down" % size.y)


## Settings is the way back from Don't show again.
func test_settings_turns_the_question_back_on() -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.confirm_margin_buys = false
	stored.save_to()
	var panel: SettingsPanel = SettingsScene.instantiate()
	add_child_autofree(panel)
	var check: CheckBox = panel.get_node("%MarginCheck")
	assert_false(check.button_pressed, "shows the setting as it is")
	check.button_pressed = true
	assert_true(UserSettings.load_from().confirm_margin_buys)
