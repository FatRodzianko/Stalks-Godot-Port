extends GutTest
## Trading on margin (MarginRules): the limit, buying power, the call and its
## settlement, interest, the forced sale and being wiped out. The rules are
## docs/margin-trading-study.md §5 (b); the worked figures are its mockups in
## §12 (A, C and E), so a reader can follow every number here back to a page.
##
## The stalks are the base game's fixture rows, used only as priced rows:
## MAFIA (index 4) stands in for the study's MAFIA, PILLOWS (3) for FARM and
## MONORAIL (6) for GINK.


var _state: GameState
var _player: PlayerState
var _mafia: StalkState
var _pillows: StalkState
var _monorail: StalkState


func before_each() -> void:
	_state = StalksFixture.make_state(10, 2)
	_state.settings.margin_enabled = true
	_state.year = 6
	_player = _state.players[0]
	_mafia = _state.stalk_by_id(&"mafia")
	_pillows = _state.stalk_by_id(&"pillows")
	_monorail = _state.stalk_by_id(&"monorail")


## Study §12 A: year 6, borrowed to the limit. Holdings 9,120 + 4,320 + 1,350 =
## 14,790; cash 210; owed 5,000; equity 10,000.
func _at_the_limit() -> void:
	_mafia.price = 76
	_pillows.price = 72
	_monorail.price = 45
	_player.set_shares(_mafia.id, 120)
	_player.set_shares(_pillows.id, 60)
	_player.set_shares(_monorail.id, 30)
	_player.cash = 210
	_player.margin_owed = 5000


## Study §12 C: the year 7 crash, before the year end's interest. Holdings
## 4,080 + 2,100 + 330 = 6,510; cash 210 plus 180 of dividends.
func _after_the_crash() -> void:
	_at_the_limit()
	_mafia.price = 34
	_pillows.price = 35
	_monorail.price = 11
	_player.cash = 390


# ----------------------------------------------------------- readouts (§12 A)

func test_equity_is_net_worth_with_margin_owed_taken_off() -> void:
	_at_the_limit()
	assert_eq(TradeRules.holdings_value(_player, _state), 14790)
	assert_eq(MarginRules.equity(_player, _state), 10000)
	assert_eq(_player.owes(), 5000, "owes() includes margin")
	assert_eq(TradeRules.net_worth(_player, _state), 10000)


func test_the_limit_is_half_of_equity_so_holdings_reach_one_and_a_half_times() -> void:
	_at_the_limit()
	assert_eq(MarginRules.owed_limit(_player, _state), 5000)
	assert_eq(MarginRules.borrowing_room(_player, _state), 0, "at the limit")
	assert_eq(MarginRules.buying_power(_player, _state), 210, "so buying power is cash")
	assert_eq(MarginRules.equity_percent(_player, _state), 67, "10,000 / 14,790, truncated")


func test_borrowing_room_from_nothing_owed() -> void:
	# 10,000 cash and nothing held: 5,000 may be borrowed, buying power 15,000.
	assert_eq(MarginRules.borrowing_room(_player, _state), 5000)
	assert_eq(MarginRules.buying_power(_player, _state), 15000)
	assert_eq(MarginRules.equity_percent(_player, _state), 100, "nothing held")


func test_the_limit_is_truncated_and_zero_with_no_equity() -> void:
	_player.cash = 1001
	assert_eq(MarginRules.owed_limit(_player, _state), 500, "half of 1,001, truncated")
	_player.cash = 100
	_player.margin_owed = 150
	assert_eq(MarginRules.owed_limit(_player, _state), 0)
	assert_eq(MarginRules.borrowing_room(_player, _state), 0)


# ---------------------------------------------------------------- borrowing

func test_borrowing_cash_leaves_equity_where_it_was() -> void:
	assert_eq(MarginRules.validate_borrow(_player, 3000, _state), "")
	MarginRules.borrow(_player, 3000)
	assert_eq(_player.cash, 13000)
	assert_eq(_player.margin_owed, 3000)
	assert_eq(MarginRules.equity(_player, _state), 10000)
	assert_eq(MarginRules.borrowing_room(_player, _state), 2000)


func test_borrowing_is_refused_past_the_limit_and_when_margin_is_off() -> void:
	assert_ne(MarginRules.validate_borrow(_player, 5001, _state), "")
	assert_eq(MarginRules.validate_borrow(_player, 5000, _state), "")
	assert_ne(MarginRules.validate_borrow(_player, 0, _state), "")
	_state.settings.margin_enabled = false
	assert_eq(MarginRules.validate_borrow(_player, 100, _state), "Margin is not available in this game.")


func test_borrowing_is_refused_when_trading_is_closed_or_bankrupt() -> void:
	_state.year = 0
	assert_eq(MarginRules.validate_borrow(_player, 100, _state), "Trading is closed.")
	_state.year = 6
	_player.is_bankrupt = true
	assert_eq(MarginRules.validate_borrow(_player, 100, _state), "You are bankrupt.")


func test_repaying_is_clamped_to_what_is_owed_and_limited_by_cash() -> void:
	_player.margin_owed = 400
	_player.cash = 1000
	assert_eq(MarginRules.validate_repay(_player, 1000), "")
	assert_eq(MarginRules.repay(_player, 1000), 400, "only what is owed")
	assert_eq(_player.margin_owed, 0)
	assert_eq(_player.cash, 600)
	assert_ne(MarginRules.validate_repay(_player, 10), "", "nothing owed")
	_player.margin_owed = 400
	assert_ne(MarginRules.validate_repay(_player, 601), "", "more than cash")
	assert_ne(MarginRules.validate_repay(_player, 0), "")


# -------------------------------------------------------------------- buying

func test_a_buy_within_cash_never_borrows() -> void:
	_mafia.price = 100
	assert_eq(MarginRules.validate_buy(_player, _mafia, 100, _state, true), "")
	assert_eq(MarginRules.buy(_player, _mafia, 100), 0)
	assert_eq(_player.cash, 0)
	assert_eq(_player.margin_owed, 0)


func test_with_the_switch_off_a_buy_over_cash_is_refused_as_today() -> void:
	# D268: BUY borrows only when the player has switched it on.
	_mafia.price = 101
	var refused: String = MarginRules.validate_buy(_player, _mafia, 100, _state, false)
	assert_eq(refused, TradeRules.unaffordable_reason(10100, 10000))
	assert_eq(refused, TradeRules.validate_buy(_player, _mafia, 100, _state))


func test_without_margin_a_buy_over_cash_never_mentions_it() -> void:
	_state.settings.margin_enabled = false
	_mafia.price = 101
	assert_eq(
		MarginRules.validate_buy(_player, _mafia, 100, _state, false),
		TradeRules.unaffordable_reason(10100, 10000),
	)


func test_with_the_switch_on_a_buy_borrows_only_the_shortfall() -> void:
	_mafia.price = 101
	assert_eq(MarginRules.borrowed_by_buy(_player, _mafia, 100), 100)
	assert_eq(MarginRules.validate_buy(_player, _mafia, 100, _state, true), "")
	assert_eq(MarginRules.buy(_player, _mafia, 100), 100)
	assert_eq(_player.cash, 0)
	assert_eq(_player.margin_owed, 100)
	assert_eq(_player.shares_of(_mafia.id), 100)
	assert_eq(MarginRules.equity(_player, _state), 10000, "buying leaves equity as it was")


func test_a_buy_over_buying_power_is_refused() -> void:
	_mafia.price = 100
	assert_eq(MarginRules.validate_buy(_player, _mafia, 150, _state, true), "", "exactly 15,000")
	assert_eq(
		MarginRules.validate_buy(_player, _mafia, 151, _state, true),
		"That costs 15100, and your buying power is 15000.",
	)


func test_borrowing_never_overrides_another_refusal() -> void:
	_mafia.is_bankrupt = true
	assert_eq(
		MarginRules.validate_buy(_player, _mafia, 1, _state, true),
		TradeRules.validate_buy(_player, _mafia, 1, _state),
	)
	_mafia.is_bankrupt = false
	_player.is_ready = true
	assert_eq(
		MarginRules.validate_buy(_player, _mafia, 1, _state, true),
		TradeRules.validate_buy(_player, _mafia, 1, _state),
	)


func test_with_margin_off_a_buy_is_exactly_trade_rules() -> void:
	_state.settings.margin_enabled = false
	_mafia.price = 101
	assert_eq(
		MarginRules.validate_buy(_player, _mafia, 100, _state, true),
		TradeRules.validate_buy(_player, _mafia, 100, _state),
	)


# ------------------------------------------------------- year end (§12 C)

func test_the_crash_year_end_charges_interest_and_makes_a_call() -> void:
	_after_the_crash()
	var change: MarginYearChange = MarginRules.year_end(_player, _state)
	assert_eq(change.owed_before, 5000)
	assert_eq(change.interest_added, 400, "8% of 5,000")
	assert_eq(_player.margin_owed, 5400)
	assert_eq(MarginRules.equity(_player, _state), 1500)
	assert_true(change.in_call)
	assert_true(_player.margin_call)
	assert_eq(change.equity_percent, 23, "1,500 / 6,510, truncated")
	assert_eq(change.call_amount, 2760, "(6,510 - S) x 40% = 1,500")
	assert_false(change.wiped_out)


func test_interest_is_truncated() -> void:
	_player.margin_owed = 1249
	var change: MarginYearChange = MarginRules.year_end(_player, _state)
	assert_eq(change.interest_added, 99, "8% of 1,249 is 99.92")
	assert_eq(_player.margin_owed, 1348)


func test_nothing_owed_means_no_change_and_no_call() -> void:
	_player.margin_call = true
	assert_null(MarginRules.year_end(_player, _state))
	assert_false(_player.margin_call)


func test_the_call_line_is_strictly_below_30_percent() -> void:
	# 1,000 held, no cash: owing 700 leaves equity 300, exactly 30%, not a call.
	_mafia.price = 100
	_player.set_shares(_mafia.id, 10)
	_player.cash = 0
	_player.margin_owed = 700
	assert_false(MarginRules.is_below_call_line(_player, _state), "exactly 30%")
	_player.margin_owed = 701
	assert_true(MarginRules.is_below_call_line(_player, _state), "29.9%")


func test_a_call_is_settled_at_exactly_40_percent() -> void:
	_mafia.price = 100
	_player.set_shares(_mafia.id, 10)
	_player.cash = 0
	_player.margin_owed = 600
	assert_true(MarginRules.is_call_settled(_player, _state), "exactly 40%")
	_player.margin_owed = 601
	assert_false(MarginRules.is_call_settled(_player, _state))


func test_a_year_end_above_the_line_ends_an_old_call() -> void:
	_at_the_limit()
	_player.margin_call = true
	var change: MarginYearChange = MarginRules.year_end(_player, _state)
	assert_false(change.in_call)
	assert_false(_player.margin_call)
	assert_eq(change.call_amount, 0)


# ------------------------------------------------------------ in the window

func test_an_open_call_refuses_buying_and_borrowing_but_not_selling() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	assert_true(MarginRules.is_in_call(_player, _state))
	assert_eq(MarginRules.validate_buy(_player, _pillows, 1, _state, false), MarginRules.CALL_REASON, "even within cash")
	assert_eq(MarginRules.validate_borrow(_player, 1, _state), MarginRules.CALL_REASON)
	assert_eq(MarginRules.borrowing_room(_player, _state), 0)
	assert_eq(TradeRules.validate_sell(_player, _mafia, 82, _state), "")


func test_selling_the_call_amount_settles_the_call_and_repaying_keeps_it_settled() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	TradeRules.apply_sell(_player, _mafia, 82)
	assert_false(MarginRules.is_in_call(_player, _state), "cash counts in equity, not in holdings")
	assert_eq(MarginRules.call_amount(_player, _state), 0)
	MarginRules.repay(_player, 2788)
	assert_eq(_player.margin_owed, 2612)
	assert_false(MarginRules.is_in_call(_player, _state))


func test_selling_part_of_the_call_amount_leaves_the_call_open() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	TradeRules.apply_sell(_player, _mafia, 40)
	assert_true(MarginRules.is_in_call(_player, _state))
	assert_eq(MarginRules.call_amount(_player, _state), 2760 - 40 * 34, "the rest still to sell")


func test_a_settled_call_refuses_a_buy_that_would_reopen_it() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	TradeRules.apply_sell(_player, _mafia, 82)
	# Holdings 3,722, equity 1,500: at most 3,750 may be held, so 28 more of
	# stalks keeps 40% and 29 does not. PILLOWS at 35: none can be bought.
	_monorail.price = 11
	assert_eq(MarginRules.validate_buy(_player, _monorail, 2, _state, false), "", "22 more keeps 40%")
	assert_eq(MarginRules.validate_buy(_player, _pillows, 1, _state, false), MarginRules.BACK_INTO_CALL_REASON)


## Regression (owner, after AU): the boxes offered what cash buys while BUY
## refused it. The limit is exactly what validate_buy allows.
func test_the_most_a_settled_call_may_buy_is_what_validate_buy_allows() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	TradeRules.apply_sell(_player, _mafia, 82)
	# As above: 28 of room. MONORAIL at 11: 2 shares; PILLOWS at 35: none.
	assert_eq(MarginRules.shares_within_call_limit(_player, _monorail, _state, 1000), 2)
	assert_eq(MarginRules.shares_within_call_limit(_player, _pillows, _state, 1000), 0)
	assert_eq(MarginRules.shares_within_call_limit(_player, _monorail, _state, 1), 1, "never more than asked")
	assert_eq(MarginRules.validate_buy(_player, _monorail, 2, _state, false), "")
	assert_eq(MarginRules.validate_buy(_player, _monorail, 3, _state, false), MarginRules.BACK_INTO_CALL_REASON)


func test_the_call_limit_is_none_in_an_open_call_and_absent_without_one() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	assert_true(MarginRules.is_in_call(_player, _state))
	assert_eq(MarginRules.shares_within_call_limit(_player, _monorail, _state, 50), 0, "every BUY refused")
	_player.margin_call = false
	assert_eq(MarginRules.shares_within_call_limit(_player, _monorail, _state, 50), 50, "not called: no limit")


# ------------------------------------------------ the forced sale (§12 E)

func test_the_forced_sale_sells_the_largest_holding_first_rounded_up() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(_player, _state)
	assert_eq(plan.size(), 1)
	assert_eq(plan[0].stalk_id, _mafia.id, "MAFIA, 4,080, the largest")
	assert_eq(plan[0].shares, 82, "2,760 / 34 = 81.2, rounded up")
	assert_eq(plan[0].proceeds(), 2788)
	assert_eq(_player.shares_of(_mafia.id), 120, "a plan changes nothing")


func test_carrying_out_the_forced_sale_repays_and_ends_the_call_at_40_percent() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	var sold: Array[MarginYearChange.Sale] = MarginRules.apply_forced_sale(_player, _state)
	assert_eq(sold.size(), 1)
	assert_eq(_player.shares_of(_mafia.id), 38)
	assert_eq(_player.margin_owed, 2612, "5,400 - 2,788, as §12 E")
	assert_eq(_player.cash, 390, "all of the sale repaid")
	assert_false(_player.margin_call)
	assert_eq(MarginRules.equity(_player, _state), 1500, "selling and repaying leaves equity")
	assert_eq(MarginRules.equity_percent(_player, _state), 40)


func test_the_forced_sale_moves_on_to_the_next_holding_and_breaks_ties_by_board_order() -> void:
	# Two holdings of 1,000 each, PILLOWS (index 3) before MAFIA (index 4) on the
	# board; owed 1,700, no cash: equity 300, to sell 2,000 - 750 = 1,250.
	_pillows.price = 100
	_mafia.price = 100
	_player.set_shares(_pillows.id, 10)
	_player.set_shares(_mafia.id, 10)
	_player.cash = 0
	_player.margin_owed = 1700
	_player.margin_call = true
	assert_eq(MarginRules.call_amount(_player, _state), 1250)
	var plan: Array[MarginYearChange.Sale] = MarginRules.forced_sale_plan(_player, _state)
	assert_eq(plan.size(), 2)
	assert_eq(plan[0].stalk_id, _pillows.id, "equal value: board order")
	assert_eq(plan[0].shares, 10, "all of it")
	assert_eq(plan[1].stalk_id, _mafia.id)
	assert_eq(plan[1].shares, 3, "250 more, at 100")


func test_rounding_up_past_what_is_owed_puts_the_surplus_in_cash() -> void:
	# One share at 1,000, owed 700, no cash: equity 300 is 30%, and settling
	# needs 250 sold. The one whole share raises 1,000: 700 repays everything
	# owed and 300 goes to cash.
	_mafia.price = 1000
	_player.set_shares(_mafia.id, 1)
	_player.cash = 0
	_player.margin_owed = 700
	_player.margin_call = true
	assert_eq(MarginRules.call_amount(_player, _state), 250)
	MarginRules.apply_forced_sale(_player, _state)
	assert_eq(_player.margin_owed, 0)
	assert_eq(_player.cash, 300)


func test_a_call_settled_in_the_window_sells_nothing_at_the_year_start() -> void:
	_after_the_crash()
	MarginRules.year_end(_player, _state)
	TradeRules.apply_sell(_player, _mafia, 82)
	assert_true(MarginRules.forced_sale_plan(_player, _state).is_empty())
	assert_true(MarginRules.apply_forced_sale(_player, _state).is_empty())
	assert_false(_player.margin_call, "the flag ends with the window")


# ---------------------------------------------------------------- wiped out

func test_equity_at_zero_wipes_out_sells_everything_and_writes_off_the_rest() -> void:
	# 1,000 held, 100 cash, owed 1,019: interest 81 takes it to 1,100 = cash +
	# holdings, so equity is exactly 0.
	_mafia.price = 100
	_player.set_shares(_mafia.id, 10)
	_player.cash = 100
	_player.margin_owed = 1019
	var change: MarginYearChange = MarginRules.year_end(_player, _state)
	assert_eq(change.interest_added, 81)
	assert_true(change.wiped_out, "equity exactly 0")
	assert_eq(change.written_off, 0)
	assert_eq(change.wipe_out_sales.size(), 1)
	assert_eq(change.wipe_out_sales[0].shares, 10)
	assert_true(_player.is_bankrupt)
	assert_eq(_player.cash, 0)
	assert_eq(_player.margin_owed, 0)
	assert_true(_player.holdings.is_empty())
	assert_eq(TradeRules.net_worth(_player, _state), 0)


func test_equity_below_zero_writes_off_what_the_sale_cannot_repay() -> void:
	_mafia.price = 100
	_player.set_shares(_mafia.id, 10)
	_player.cash = 0
	_player.margin_owed = 1500
	var change: MarginYearChange = MarginRules.year_end(_player, _state)
	assert_true(change.wiped_out)
	assert_eq(change.written_off, 1620 - 1000, "owed after interest, less the sale")
	assert_eq(change.owed_after, 0)


func test_one_cent_of_equity_is_a_call_not_a_wipe_out() -> void:
	_mafia.price = 100
	_player.set_shares(_mafia.id, 10)
	_player.cash = 100
	_player.margin_owed = 1018
	var change: MarginYearChange = MarginRules.year_end(_player, _state)
	assert_false(change.wiped_out)
	assert_true(change.in_call)


# ------------------------------------------------------------ other rules

func test_a_split_changes_no_ratio() -> void:
	_at_the_limit()
	var before: int = MarginRules.equity_percent(_player, _state)
	# A split doubles the shares and halves the price (game-rules.md §5).
	_player.set_shares(_mafia.id, 240)
	_mafia.price = 38
	assert_eq(MarginRules.equity_percent(_player, _state), before)
	assert_eq(MarginRules.equity(_player, _state), 10000)


func test_a_held_company_going_bankrupt_with_the_rest_flat_is_not_a_call() -> void:
	# Study §5 (b): three equal holdings at the limit, one goes to 0.
	_mafia.price = 100
	_pillows.price = 100
	_monorail.price = 100
	for row: StalkState in [_mafia, _pillows, _monorail]:
		_player.set_shares(row.id, 50)
	_player.cash = 0
	_player.margin_owed = 5000
	_mafia.price = 0
	_mafia.is_bankrupt = true
	# Holdings 10,000, owed 5,000 plus 400 interest, equity 4,600: 46%.
	var change: MarginYearChange = MarginRules.year_end(_player, _state)
	assert_false(change.in_call)
	assert_eq(change.equity_percent, 46)


func test_the_rate_stays_above_the_bonds_yield() -> void:
	# Study §5 (b) rule 11, or borrowing to hold the bond is free money.
	var bond: StalkDefinition = ContentLibrary.load_from().stalk_by_id(EarningsMarket.BOND_ID)
	assert_not_null(bond)
	assert_gt(float(MarginRules.INTEREST_PERCENT), EarningsMarket.risk_free_yield_percent(bond))


func test_the_numbers_are_the_accepted_ones() -> void:
	# decisions.md D266. Changing one is a balance decision, not a refactor.
	assert_eq(MarginRules.MAX_OWED_PERCENT_OF_EQUITY, 50)
	assert_eq(MarginRules.INTEREST_PERCENT, 8)
	assert_eq(MarginRules.CALL_BELOW_PERCENT, 30)
	assert_eq(MarginRules.CLEAR_AT_PERCENT, 40)


func test_the_base_game_never_sees_margin() -> void:
	var settings: GameSettings = GameSettings.new()
	assert_false(settings.margin_enabled)
	var player: PlayerState = PlayerState.new(&"x", "x", 100)
	assert_eq(player.margin_owed, 0)
	assert_false(player.margin_call)
	assert_eq(player.owes(), 0)


# ------------------------------------------------------------ the wipe-out line

## One share, no cash, 5,000 owed: 5,400 once 8% is added at the year end.
func _one_share_owing_5000(price: int) -> void:
	_player.cash = 0
	_player.set_shares(_mafia.id, 1)
	_player.set_shares(_pillows.id, 0)
	_player.set_shares(_monorail.id, 0)
	_mafia.price = price
	_player.margin_owed = 5000


## D274, after a wipe-out arrived with no warning: the figure the dialog and
## READY name is exactly the line year_end draws.
func test_the_wipe_out_line_is_where_year_end_wipes_out() -> void:
	_one_share_owing_5000(5401)
	assert_eq(MarginRules.holdings_at_wipe_out(_player), 5401, "5,000 plus 8%, plus one")
	MarginRules.year_end(_player, _state)
	assert_false(_player.is_bankrupt, "at the line: survives")

	before_each()
	_one_share_owing_5000(5400)
	MarginRules.year_end(_player, _state)
	assert_true(_player.is_bankrupt, "a coin below it: equity 0, wiped out")


## The call line counts this year's interest too, as year_end checks after it.
func test_the_call_line_counts_this_years_interest() -> void:
	_one_share_owing_5000(1)
	# (5,400 - 0) * 100 / 70, rounded up.
	assert_eq(MarginRules.holdings_at_call(_player), 7715)

	_one_share_owing_5000(7715)
	MarginRules.year_end(_player, _state)
	assert_false(_player.margin_call, "at the line: no call")

	before_each()
	_one_share_owing_5000(7714)
	MarginRules.year_end(_player, _state)
	assert_true(_player.margin_call, "a coin below it: a call")


func test_the_fall_that_wipes_out_is_rounded_down() -> void:
	# Worth 10,000, wiped out below 5,401: a fall of more than 45.99%, so 45.
	_one_share_owing_5000(10000)
	assert_eq(MarginRules.wipe_out_fall_percent(_player, _state), 45)
	# Worth 10,801: a fall of exactly 5,400 is exactly 50% (to 5,401, which
	# survives), so more than 50%.
	_one_share_owing_5000(10802)
	assert_eq(MarginRules.wipe_out_fall_percent(_player, _state), 50)


func test_the_fall_to_a_call_is_rounded_down() -> void:
	# Worth 10,000, a call below 7,715 (5,400 × 100 / 70, rounded up): 22.85%, so 22.
	_one_share_owing_5000(10000)
	assert_eq(MarginRules.holdings_at_call(_player), 7715)
	assert_eq(MarginRules.call_fall_percent(_player, _state), 22)
	# Already past the line: no fall is needed, as for the wipe-out.
	_one_share_owing_5000(7000)
	assert_eq(MarginRules.call_fall_percent(_player, _state), 0)


func test_ready_warns_only_below_the_clearing_level_with_no_call() -> void:
	_one_share_owing_5000(9000)
	# Equity 4,000 of 9,000: 44%.
	assert_false(MarginRules.is_wipe_out_close(_player, _state), "44% is above 40%")
	_one_share_owing_5000(8000)
	# Equity 3,000 of 8,000: 37%.
	assert_true(MarginRules.is_wipe_out_close(_player, _state), "37%: one bad year from a wipe-out")
	_player.margin_call = true
	_one_share_owing_5000(6000)
	_player.margin_call = true
	assert_false(MarginRules.is_wipe_out_close(_player, _state), "a call has its own question")
	_player.margin_call = false
	_player.cash = 6000
	assert_false(MarginRules.is_wipe_out_close(_player, _state), "cash covers it: nothing to wipe out")
