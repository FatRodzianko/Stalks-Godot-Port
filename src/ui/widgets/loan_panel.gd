class_name LoanPanel
extends Control
## The loan dialog: terms, how much can be borrowed, what is owed, and the
## controls to borrow or pay.
##
## Shown as an overlay on the playing screen. Like every other widget it holds no
## rules — it asks the session what is allowed and emits intent outward.
##
## The payment prompt here is **advisory and never blocking**. A player may close
## this panel with a payment outstanding, ready up, and take the penalty. That is
## deliberate: the game must never penalise a player for something it hid from
## them, but it must also never take the choice away. See docs/game-rules.md §9.5.
##
## **The margin account** (margin-trading-study.md §10, §12 B and B2) is the same
## dialog in a second mode, chosen by the match's `margin_enabled`: the same
## boxes, other words. BORROW is always there except in a margin call, the
## payment half is REPAY with no minimum, and the big button repays all that
## cash allows. It also carries the **Buy on margin** switch (D268), which the
## screen owns: it is off at the start of every match, and this panel only
## shows it and reports a click.


signal borrow_requested(amount: int)
signal payment_requested(amount: int)

## The player clicked the Buy on margin switch.
signal buy_on_margin_toggled(on: bool)

## The margin figures' colours (D274). Equity % is green at or above
## EQUITY_GOOD_PERCENT, yellow down to the level a call clears at
## (MarginRules.CLEAR_AT_PERCENT, where READY starts warning), red below it.
## A fall line is green when the stalks would have to fall FALL_GOOD_PERCENT or
## more to reach it, yellow down to FALL_CLOSE_PERCENT, red closer than that.
## Presentation only: no rule depends on them.
const EQUITY_GOOD_PERCENT: int = 55
const FALL_GOOD_PERCENT: int = 40
const FALL_CLOSE_PERCENT: int = 20

## The tooltip of the switch that turns the margin sale report on and off.
const SALES_SWITCH_TIP: String = (
	"After a year, list what a margin call sold for you. Kept between games."
)


@onready var _title_label: Label = %Title
@onready var _terms_label: Label = %Terms
@onready var _switch: CheckBox = %BuyOnMargin
@onready var _sales_switch: CheckBox = %ShowMarginSales
@onready var _pay_label: Label = %PayLabel
@onready var _status_label: Label = %Status
@onready var _borrow_box: VBoxContainer = %BorrowBox
@onready var _borrow_field: LineEdit = %BorrowAmount
@onready var _borrow_button: Button = %BorrowButton
@onready var _max_button: Button = %MaxButton
@onready var _pay_box: VBoxContainer = %PayBox
@onready var _pay_field: LineEdit = %PayAmount
@onready var _pay_button: Button = %PayButton
@onready var _pay_minimum_button: Button = %PayMinimumButton
@onready var _repay_max_button: Button = %RepayMaxButton
@onready var _close_button: Button = %CloseButton
@onready var _warning_label: Label = %Warning
@onready var _figures: VBoxContainer = %Figures
@onready var _owed_value: Label = %OwedValue
@onready var _equity_value: Label = %EquityValue
@onready var _stalks_value: Label = %StalksValue
@onready var _equity_percent_value: Label = %EquityPercentValue
@onready var _buying_power_value: Label = %BuyingPowerValue
@onready var _borrowing_max_value: Label = %BorrowingMaxValue
@onready var _call_fall_value: Label = %CallFallValue
@onready var _wipe_out_fall_value: Label = %WipeOutFallValue

var _session: GameSession

## The screen's Buy on margin switch, as last told (`set_buy_on_margin`).
var _buy_on_margin: bool = false


func _ready() -> void:
	_borrow_button.pressed.connect(_on_borrow_pressed)
	_max_button.pressed.connect(_on_max_pressed)
	_pay_button.pressed.connect(_on_pay_pressed)
	_pay_minimum_button.pressed.connect(_on_pay_minimum_pressed)
	_repay_max_button.pressed.connect(_on_repay_max_pressed)
	_close_button.pressed.connect(hide_panel)
	_borrow_field.text_changed.connect(_on_borrow_amount_changed)
	_pay_field.text_changed.connect(_on_pay_amount_changed)
	_switch.toggled.connect(_on_switch_toggled)
	_sales_switch.toggled.connect(_on_sales_switch_toggled)


func setup(session: GameSession) -> void:
	_session = session


## What the screen's Buy on margin switch is. The panel does not keep it: the
## screen does, so it starts off in every match.
func set_buy_on_margin(on: bool) -> void:
	_buy_on_margin = on
	if _switch != null:
		_switch.set_pressed_no_signal(on)


func show_panel() -> void:
	visible = true
	refresh()


func hide_panel() -> void:
	visible = false
	_borrow_field.text = ""
	_pay_field.text = ""
	_warning_label.text = ""


func is_showing() -> bool:
	return visible


## Escape closes the panel, like the confirmation overlay.
##
## It also stops Escape reaching the screen host, which would otherwise offer to
## leave the match while the player was only trying to shut a panel. Godot
## delivers unhandled input upwards from the deepest node, so marking it handled
## here is enough.
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_ESCAPE:
		return
	accept_event()
	hide_panel()


## Shows a refusal inside the panel.
##
## The screen behind this is covered, so its message line cannot be read while
## the panel is open — a refused borrow used to report its reason somewhere the
## player could not see.
func show_problem(reason: String) -> void:
	_warning_label.text = reason
	_warning_label.theme_type_variation = &"Danger"


## A loan taken this year, before any year-end has processed it.
##
## The counter starts at TERM_YEARS + 1 and is decremented by the first year-end
## pass, so this is exactly "no year has closed since you borrowed". See
## docs/decisions.md D28.
static func _is_brand_new(loan: LoanState) -> bool:
	return loan.years_remaining > LoanRules.TERM_YEARS


## Redraws from current state. The two halves are mutually exclusive: a player
## either has no loan and may borrow, or has one and may pay.
func refresh() -> void:
	if _session == null:
		return
	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	if player == null:
		return

	# Any refusal on screen belongs to the last attempt, not to this redraw.
	_warning_label.theme_type_variation = &""

	if _is_margin():
		_refresh_margin(player)
		_validate_borrow()
		_validate_pay()
		return

	_title_label.text = "Loans"
	_pay_label.text = "MAKE A PAYMENT"
	_pay_button.text = "Pay"
	_pay_button.theme_type_variation = &""
	_pay_minimum_button.visible = true
	_repay_max_button.visible = false
	_switch.visible = false
	_sales_switch.visible = false
	_status_label.visible = true
	_figures.visible = false
	_terms_label.text = _terms_text()

	# The two halves are mutually exclusive: a player either has no loan and may
	# borrow, or has one and may pay.
	var ever_borrowed: bool = player.loan != null
	_borrow_box.visible = not ever_borrowed
	_pay_box.visible = player.has_outstanding_loan()

	if player.has_outstanding_loan():
		_show_repayment(player.loan)
	elif ever_borrowed:
		_show_settled()
	else:
		_show_borrowing(player)

	_validate_borrow()
	_validate_pay()


## The standing terms, which never change. Separated out because it is four
## lines of string building that say nothing about the player's situation.
func _terms_text() -> String:
	return (
		"Terms: %d years at %d%% interest, compounded yearly. " % [
			LoanRules.TERM_YEARS, int(LoanRules.ANNUAL_RATE * 100.0),
		]
		+ "You may borrow up to %d%% of your net worth, minimum %s. " % [
			LoanRules.max_loan_percent(), Palette.format_money(LoanRules.MIN_PRINCIPAL),
		]
		+ "One loan per game — even after you pay it off."
	)


## A loan that is still owed: what is outstanding, and what happens if it is
## not paid.
func _show_repayment(loan: LoanState) -> void:
	_status_label.text = (
		"Owed %s · minimum payment %s · %d years remaining · %d missed"
		% [
			Palette.format_money(loan.balance),
			Palette.format_money(loan.min_payment),
			loan.years_remaining,
			loan.missed_payments,
		]
	)
	if loan.paid_this_year:
		_status_label.text += "  (paid this year)"

	_pay_field.placeholder_text = "min %d" % loan.min_payment
	_pay_minimum_button.text = "Pay minimum (%s)" % Palette.format_money(loan.min_payment)
	_pay_minimum_button.disabled = loan.paid_this_year
	_pay_minimum_button.tooltip_text = TermTips.fit(_why_minimum_is_disabled(loan))
	_warning_label.text = _consequence_of_not_paying(loan)


## A greyed-out button with no reason given reads as broken. There are two
## reasons it can be off, and they mean different things.
func _why_minimum_is_disabled(loan: LoanState) -> String:
	if not loan.paid_this_year:
		return ""
	if _is_brand_new(loan):
		return "Your first payment is due next year."
	return "Already paid for this year."


## Spelled out rather than left to be discovered. The escalation is 10%, then
## 15%, then seizure — see docs/game-rules.md 9.3. The figures come from
## `LoanRules`, so the warning says what the year end will charge (D327).
func _consequence_of_not_paying(loan: LoanState) -> String:
	# The commonest confusion: the pay controls appear the instant you borrow,
	# which looks like a demand for money you have only just received.
	if loan.paid_this_year and _is_brand_new(loan):
		return (
			"Nothing is due yet — your first payment is next year. "
			+ "You may still pay early, but never less than the minimum."
		)
	var missed: int = loan.missed_payments
	if missed > 0:
		return "%s %s" % [_missed_so_far(missed), _what_the_next_miss_does(missed)]
	if not loan.paid_this_year:
		if LoanRules.next_miss_seizes(0):
			return "Missing this payment seizes everything you own."
		return "Missing this payment adds %d%% to the balance." % LoanRules.next_miss_penalty_percent(0)
	return "Paid for this year. You may still pay more."


func _missed_so_far(missed: int) -> String:
	if missed == 1:
		return "One payment missed."
	if missed == 2:
		return "Two payments missed."
	return "%d payments missed." % missed


## "A second adds 15% to the balance." or "A third seizes everything you own."
func _what_the_next_miss_does(missed: int) -> String:
	var next: String = "A %s" % Palette.ordinal_word(missed + 1)
	if LoanRules.next_miss_seizes(missed):
		return "%s seizes everything you own." % next
	return "%s adds %d%% to the balance." % [next, LoanRules.next_miss_penalty_percent(missed)]


## Borrowed once and cleared. One loan per game, so there is nothing to offer.
func _show_settled() -> void:
	_status_label.text = "Your loan is settled. You cannot take another this game."
	_warning_label.text = ""


## Never borrowed: what is available, and why it might not be.
func _show_borrowing(player: PlayerState) -> void:
	var maximum: int = LoanRules.max_loan_for(player)
	_status_label.text = "You may borrow up to %s." % Palette.format_money(maximum)
	_borrow_field.placeholder_text = "max %d" % maximum
	_warning_label.text = _session.why_not_loan(
		_session.local_player_id(), LoanRules.MIN_PRINCIPAL
	)
	_max_button.disabled = maximum < LoanRules.MIN_PRINCIPAL


# ------------------------------------------------------------- the margin mode

func _is_margin() -> bool:
	var game: GameState = _session.state()
	return game != null and game.settings != null and game.settings.margin_enabled


## The margin account: what is owed against what is held, what more may be
## borrowed, and the cushion or the call (study §12 B, B2). Every figure comes
## from `MarginRules`; this only writes them down.
func _refresh_margin(player: PlayerState) -> void:
	var game: GameState = _session.state()
	_title_label.text = "Margin Account"
	_pay_label.text = "REPAY"
	_pay_button.text = "Repay"
	# The repay row is laid out as the borrow row is: amount, a button that
	# fills it in, and the button that acts, highlighted (manual run of AU).
	_pay_button.theme_type_variation = &"PrimaryButton"
	_pay_minimum_button.visible = false
	_repay_max_button.visible = true
	_terms_label.text = _margin_terms_text()
	_switch.visible = true
	_switch.tooltip_text = TermTips.fit(TermTips.BUY_ON_MARGIN)
	_switch.set_pressed_no_signal(_buy_on_margin)
	# The way back from the margin sale report's Don't show again (D312). Kept
	# between games, unlike Buy on margin, so it is read from the settings file.
	_sales_switch.visible = true
	_sales_switch.tooltip_text = TermTips.fit(SALES_SWITCH_TIP)
	_sales_switch.set_pressed_no_signal(UserSettings.load_from().show_margin_sales)

	var in_call: bool = MarginRules.is_in_call(player, game)
	var room: int = MarginRules.borrowing_room(player, game)
	_borrow_box.visible = not in_call and not player.is_bankrupt
	_pay_box.visible = player.margin_owed > 0

	# The figures, one to a row, the three that measure danger coloured by how
	# close it is (owner, manual run of AU).
	_status_label.visible = false
	_figures.visible = true
	_owed_value.text = Palette.format_money(player.margin_owed)
	_equity_value.text = Palette.format_money(MarginRules.equity(player, game))
	_stalks_value.text = Palette.format_money(TradeRules.holdings_value(player, game))
	var percent: int = MarginRules.equity_percent(player, game)
	_equity_percent_value.text = "%d%%" % percent
	_equity_percent_value.theme_type_variation = _equity_colour(percent, player.margin_owed > 0, in_call)
	_buying_power_value.text = Palette.format_money(MarginRules.buying_power(player, game))
	_borrowing_max_value.text = Palette.format_money(room)
	_show_fall_line(
		_call_fall_value, player, in_call,
		MarginRules.holdings_at_call(player), MarginRules.call_fall_percent(player, game)
	)
	_show_fall_line(
		_wipe_out_fall_value, player, false,
		MarginRules.holdings_at_wipe_out(player), MarginRules.wipe_out_fall_percent(player, game)
	)

	if in_call:
		_warning_label.text = (
			"MARGIN CALL. Sell %s of stalks by the end of this year, to bring your equity back to %d%%. " % [
				Palette.format_money(MarginRules.call_amount(player, game)),
				MarginRules.CLEAR_AT_PERCENT,
			]
			+ "If you do not, stalks are sold for you at this year's prices, largest holding first."
		)
		_warning_label.theme_type_variation = &"Danger"
	else:
		_warning_label.text = ""

	_borrow_field.placeholder_text = "max %d" % room
	_max_button.disabled = room <= 0
	_pay_field.placeholder_text = "any amount"
	# "Repay All" only when cash covers everything owed; otherwise it fills in
	# what cash allows, and says Max, so nobody thinks the debt is cleared.
	var most: int = MarginRules.most_repayable(player)
	_repay_max_button.text = "Repay All"
	if player.cash < player.margin_owed:
		_repay_max_button.text = "Repay Max"
	_repay_max_button.disabled = most <= 0
	_repay_max_button.tooltip_text = ""
	if most <= 0:
		_repay_max_button.tooltip_text = TermTips.fit("You have no cash to repay with. Sell stalks first.")


## Equity % in green, yellow or red (EQUITY_GOOD_PERCENT). Owing nothing is
## no danger at all, whatever the figure; a call is always red.
func _equity_colour(percent: int, owing: bool, in_call: bool) -> StringName:
	if in_call:
		return &"Danger"
	if not owing or percent >= EQUITY_GOOD_PERCENT:
		return &"Bull"
	if percent >= MarginRules.CLEAR_AT_PERCENT:
		return &"Caution"
	return &"Danger"


## One fall line: the value the stalks can fall to, and how far that is in
## percent, coloured by that distance (FALL_GOOD_PERCENT). Nothing owed shows
## no figure; cash that covers what is owed shows "None", since no fall can
## reach the line; `reached` (a call already open) shows "Now".
func _show_fall_line(
	label: Label, player: PlayerState, reached: bool, floor_value: int, fall_percent: int
) -> void:
	if player.margin_owed <= 0:
		label.text = Palette.NO_FIGURE
		label.theme_type_variation = &"Faint"
	elif reached:
		label.text = "Now"
		label.theme_type_variation = &"Danger"
	elif floor_value <= 0:
		label.text = "None"
		label.theme_type_variation = &"Bull"
	else:
		label.text = "%s (-%d%%)" % [Palette.format_money(floor_value), fall_percent]
		label.theme_type_variation = _fall_colour(fall_percent)


func _fall_colour(fall_percent: int) -> StringName:
	if fall_percent >= FALL_GOOD_PERCENT:
		return &"Bull"
	if fall_percent >= FALL_CLOSE_PERCENT:
		return &"Caution"
	return &"Danger"


## The standing terms, from the rules' own constants (study §12 B).
func _margin_terms_text() -> String:
	var per_hundred: int = 100 + MarginRules.MAX_OWED_PERCENT_OF_EQUITY
	# The owner's wording (manual run of AU), with the figures read from the rules.
	return (
		"Borrow against everything you own, up to %d%% of your equity. " % MarginRules.MAX_OWED_PERCENT_OF_EQUITY
		+ "You can buy up to $%d worth of stalks for every $100 you own. " % per_hundred
		+ "Interest is %d%% a year, added to what you owe at year end. " % MarginRules.INTEREST_PERCENT
		+ "No minimum payment required, and no fixed loan term.\n\n"
		+ "If your equity falls below %d%% of your stalks' value at the end of the year, there will be a margin call. " % MarginRules.CALL_BELOW_PERCENT
		+ "You must sell stalks until equity is back to %d%% by year end. " % MarginRules.CLEAR_AT_PERCENT
		+ "If you don't, stalks will be sold for you, starting with your largest holding.\n\n"
		# Added after a wipe-out arrived with no warning (D274); explains, so it
		# is not the owner's wording and is theirs to change.
		+ "If your stalks fall so far that they are worth less than you owe at the end of the year, "
		+ "you are wiped out: everything is sold and you are bankrupt. "
		+ "One bad year can do this without a margin call first."
	)


# ------------------------------------------------------------------- validation

func _validate_borrow() -> void:
	if not _borrow_box.visible:
		return
	var amount: int = _borrow_field.text.strip_edges().to_int()
	if amount <= 0:
		_borrow_button.disabled = true
		_borrow_button.tooltip_text = ""
		_borrow_field.theme_type_variation = &""
		return
	var reason: String = _session.why_not_loan(_session.local_player_id(), amount)
	if _is_margin():
		reason = _session.why_not_margin_borrow(_session.local_player_id(), amount)
	_borrow_button.disabled = not reason.is_empty()
	_borrow_button.tooltip_text = TermTips.fit(reason)
	_borrow_field.theme_type_variation = &"InvalidLineEdit" if not reason.is_empty() else &""


func _validate_pay() -> void:
	if not _pay_box.visible:
		return
	var game: GameState = _session.state()
	var player: PlayerState = game.player_by_id(_session.local_player_id())
	var amount: int = _pay_field.text.strip_edges().to_int()
	if amount <= 0 or player == null:
		_pay_button.disabled = true
		_pay_button.tooltip_text = ""
		_pay_field.theme_type_variation = &""
		return
	var reason: String = ""
	if _is_margin():
		reason = _session.why_not_margin_repay(_session.local_player_id(), amount)
	else:
		reason = LoanRules.validate_payment(player, amount)
	_pay_button.disabled = not reason.is_empty()
	_pay_button.tooltip_text = TermTips.fit(reason)
	_pay_field.theme_type_variation = &"InvalidLineEdit" if not reason.is_empty() else &""


# ---------------------------------------------------------------------- handlers

func _on_borrow_amount_changed(_text: String) -> void:
	_validate_borrow()


func _on_pay_amount_changed(_text: String) -> void:
	_validate_pay()


func _on_borrow_pressed() -> void:
	borrow_requested.emit(_borrow_field.text.strip_edges().to_int())


func _on_max_pressed() -> void:
	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	if player == null:
		return
	if _is_margin():
		_borrow_field.text = str(MarginRules.borrowing_room(player, _session.state()))
	else:
		_borrow_field.text = str(LoanRules.max_loan_for(player))
	_validate_borrow()


func _on_pay_pressed() -> void:
	payment_requested.emit(_pay_field.text.strip_edges().to_int())


## Fills in the most cash can repay, as Max does for borrowing. The player
## then presses Repay; nothing is repaid by this button.
func _on_repay_max_pressed() -> void:
	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	if player == null:
		return
	_pay_field.text = str(mini(player.cash, player.margin_owed))
	_validate_pay()


func _on_pay_minimum_pressed() -> void:
	var player: PlayerState = _session.state().player_by_id(_session.local_player_id())
	if player == null:
		return
	if player.loan == null:
		return
	payment_requested.emit(player.loan.min_payment)


## Saved at once, as the report's own Don't show again box is.
func _on_sales_switch_toggled(on: bool) -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.show_margin_sales = on
	stored.save_to()


func _on_switch_toggled(on: bool) -> void:
	_buy_on_margin = on
	buy_on_margin_toggled.emit(on)


# ------------------------------------------------------------------- for tests

func status_text() -> String:
	return _status_label.text


func warning_text() -> String:
	return _warning_label.text


## The margin figures as "Caption: value" lines, for tests. Empty when the
## figures are not shown (the base game's loans).
func figures_text() -> String:
	if not _figures.visible:
		return ""
	var lines: PackedStringArray = PackedStringArray()
	for line: Node in _figures.get_children():
		var cells: Array[Node] = line.get_child(0).get_children()
		lines.append("%s: %s" % [(cells[0] as Label).text, (cells[1] as Label).text])
	return "\n".join(lines)


## One margin figure's value label, by the row's name in the scene
## ("EquityPercent", "CallFall", ...), so tests can read its text and colour.
func figure_label(row: String) -> Label:
	return get_node("%" + row + "Value") as Label


func title_text() -> String:
	return _title_label.text


func is_borrow_shown() -> bool:
	return _borrow_box.visible


func is_repay_shown() -> bool:
	return _pay_box.visible


func repay_max_button() -> Button:
	return _repay_max_button


func repay_button() -> Button:
	return _pay_button


func repay_amount_text() -> String:
	return _pay_field.text


func margin_sales_switch() -> CheckBox:
	return _sales_switch


func buy_on_margin_switch() -> CheckBox:
	return _switch
