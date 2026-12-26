class_name MarginRules
extends RefCounted
## Trading on margin, StalkleHeads only: the borrowing limit, buying power, the
## margin call and the sale that settles one, interest, and being wiped out. All
## static, all pure. See docs/margin-trading-study.md §5 (b) for the rules and
## decisions.md D265-D268 and D273 for why they are these.
##
## **What a margin account is.** One number per player, `PlayerState.margin_owed`:
## money borrowed against everything they hold, with no term and no minimum
## payment. Interest is added to it at every year end. The danger is not a
## calendar but the price of what you hold: when equity (net worth) falls below
## `CALL_BELOW_PERCENT` of your holdings' value at a year end, you are in a
## **margin call**, and if you do not sell and repay during the next trading
## window, stalks are sold for you when the next year advances.
##
## **Integers throughout.** Every figure is a whole number and every percentage
## is applied with integer division, which truncates. Where the direction of
## rounding matters it is said at the place it happens.
##
## As with TradeRules and LoanRules, the validation functions are the single
## implementation shared by the host's enforcement and a client's instant
## pre-check. They return an empty string for "allowed", or a player-facing
## reason why not.
##
## Nothing here runs unless `GameSettings.margin_enabled` is on, which only
## StalkleHeads sets. The base game's loans (LoanRules) are untouched by it.


## What may be owed, at most, as a share of equity: 50 means holdings can reach
## 1.5 times equity (decisions.md D266).
const MAX_OWED_PERCENT_OF_EQUITY: int = 50

## Yearly interest on what is owed, added at year end. Kept above the bond's 3%
## yield, or borrowing to hold the bond would be free money (study §5 (b) rule 11).
const INTEREST_PERCENT: int = 8

## A margin call when equity is below this share of holdings at a year end.
const CALL_BELOW_PERCENT: int = 30

## A call is settled when equity is back to this share of holdings. Above the call
## line on purpose: settling only to 30% left the prototype's player in a call the
## next year from interest alone (study §5 (b) rule 8).
const CLEAR_AT_PERCENT: int = 40

const CALL_REASON: String = "You have a margin call. Sell and repay first."
const BACK_INTO_CALL_REASON: String = "That would put you back in a margin call."
## Why a quantity box offers fewer shares than the money buys, after a call.
const CALL_LIMIT_HINT: String = "More would put you back in a margin call."


# ------------------------------------------------------------------- readouts

## Equity: cash plus holdings minus everything owed. The same figure as net
## worth, computed now rather than read from the last year end.
static func equity(player: PlayerState, state: GameState) -> int:
	return TradeRules.net_worth(player, state)


## The most that may be owed with this equity. Borrowing cash, or borrowing to
## buy, leaves equity where it is, so this does not move as you borrow.
## Truncated, so a borrower never goes over the limit by rounding. 0 when equity
## is 0 or below.
static func owed_limit(player: PlayerState, state: GameState) -> int:
	var current: int = equity(player, state)
	if current <= 0:
		return 0
	@warning_ignore("integer_division")
	var limit: int = current * MAX_OWED_PERCENT_OF_EQUITY / 100
	return limit


## How much more may be borrowed now. Nothing in a margin call, nothing for a
## bankrupt player, never below 0.
static func borrowing_room(player: PlayerState, state: GameState) -> int:
	if player.is_bankrupt or is_in_call(player, state):
		return 0
	return maxi(0, owed_limit(player, state) - player.margin_owed)


## Cash plus what could still be borrowed: the most a BUY may cost, when the
## player allows BUY to borrow (D268).
static func buying_power(player: PlayerState, state: GameState) -> int:
	return player.cash + borrowing_room(player, state)


## Equity as a whole percentage of holdings' value, truncated: the number a call
## is about. 100 when nothing is held, since there is then nothing to call.
static func equity_percent(player: PlayerState, state: GameState) -> int:
	var held: int = TradeRules.holdings_value(player, state)
	if held <= 0:
		return 100
	@warning_ignore("integer_division")
	var percent: int = equity(player, state) * 100 / held
	return percent


## Whether equity is below the call line now: something is owed, something is
## held, and equity × 100 < holdings × 30. Compared in whole numbers, so exactly
## 30% is not a call.
static func is_below_call_line(player: PlayerState, state: GameState) -> bool:
	if player.margin_owed <= 0:
		return false
	var held: int = TradeRules.holdings_value(player, state)
	if held <= 0:
		return false
	return equity(player, state) * 100 < held * CALL_BELOW_PERCENT


## Whether a margin call is settled now: nothing is owed, or equity is back to
## `CLEAR_AT_PERCENT` of holdings.
static func is_call_settled(player: PlayerState, state: GameState) -> bool:
	if player.margin_owed <= 0:
		return true
	var held: int = TradeRules.holdings_value(player, state)
	if held <= 0:
		return true
	return equity(player, state) * 100 >= held * CLEAR_AT_PERCENT


## Whether a margin call is open now: the player was called at the last year end
## (`PlayerState.margin_call`) and the call is not yet settled. Selling settles
## it as surely as repaying does, because cash counts in equity and not in
## holdings; repaying then only turns the cash into less owed. D273.
static func is_in_call(player: PlayerState, state: GameState) -> bool:
	return player.margin_call and not is_call_settled(player, state)


## How much must be sold and repaid to settle a call: the smallest S with
## (holdings − S) × 40 ≤ equity × 100. Selling S and repaying S leaves equity as
## it is, so S is the whole answer. Never more than what is owed, since repaying
## everything settles any call. 0 when there is nothing to settle.
##
## Prices do not move between year ends, so during a trading window this figure
## changes only by the player's own trades.
static func call_amount(player: PlayerState, state: GameState) -> int:
	if is_call_settled(player, state):
		return 0
	var held: int = TradeRules.holdings_value(player, state)
	var current: int = equity(player, state)
	if current <= 0:
		return player.margin_owed
	@warning_ignore("integer_division")
	var may_hold: int = current * 100 / CLEAR_AT_PERCENT
	return clampi(held - may_hold, 0, player.margin_owed)


## What the stalks held could fall to, in total, before the year end makes a
## margin call: the holdings value H at which equity is 30% of H. Equity is
## cash + H - owed, and the call is checked after this year's interest is added,
## so owed here includes it: H = (owed + interest - cash) * 100 / 70, rounded up
## so that a value at this figure is still clear of the line. 0 when cash covers
## what will be owed, because then no fall can make a call. For the dialog's
## cushion line (§12 B) and READY's warning.
static func holdings_at_call(player: PlayerState) -> int:
	var uncovered: int = _owed_at_year_end(player) - player.cash
	if uncovered <= 0:
		return 0
	var keep: int = 100 - CALL_BELOW_PERCENT
	@warning_ignore("integer_division")
	return (uncovered * 100 + keep - 1) / keep


## What the stalks held could fall to, in total, before the year end wipes the
## player out: at this value they survive, and below it equity after this
## year's interest is 0 or less (`year_end`). So it is what will be owed less
## cash, plus one. The same sense as `holdings_at_call`, so both read "below
## this" (READY's question says so). 0 when cash covers what will be owed,
## because then no fall can do it. Asked for after a wipe-out arrived with no
## warning (D274).
static func holdings_at_wipe_out(player: PlayerState) -> int:
	var uncovered: int = _owed_at_year_end(player) - player.cash
	if uncovered <= 0:
		return 0
	return uncovered + 1


## How far, in percent of today's value, the stalks held would have to fall this
## year to wipe the player out: a fall of more than this does it. Rounded down,
## so the figure never says a fall is safe when it is not. 0 when nothing could (nothing held, or cash covers what will be owed);
## 0 too when it would happen even if prices held, which `holdings_at_wipe_out`
## at or above today's value shows.
static func wipe_out_fall_percent(player: PlayerState, state: GameState) -> int:
	return _fall_percent(TradeRules.holdings_value(player, state), holdings_at_wipe_out(player))


## The same for the call line (`holdings_at_call`): how far, in percent of
## today's value, the stalks would have to fall this year for the year end to
## make a margin call: more than this does it, rounded down. 0 in the same cases. For the dialog's
## figures, which colour the line by how close it is (D274).
static func call_fall_percent(player: PlayerState, state: GameState) -> int:
	return _fall_percent(TradeRules.holdings_value(player, state), holdings_at_call(player))


## The fall from `held` to `floor_value`, in percent of `held`, rounded down:
## a fall of more than this goes below the floor.
static func _fall_percent(held: int, floor_value: int) -> int:
	if held <= 0 or floor_value <= 0 or floor_value >= held:
		return 0
	var fall: int = held - floor_value
	@warning_ignore("integer_division")
	return fall * 100 / held


## Whether READY should warn about being wiped out: something is owed, no call
## is open (that has its own question), and equity is below the level a call
## clears at, where one bad year can go straight past the call to a wipe-out.
static func is_wipe_out_close(player: PlayerState, state: GameState) -> bool:
	if player.margin_owed <= 0 or is_in_call(player, state):
		return false
	if holdings_at_wipe_out(player) <= 0:
		return false
	return equity_percent(player, state) < CLEAR_AT_PERCENT


## What is owed once this year end's interest is added, as `year_end` adds it.
static func _owed_at_year_end(player: PlayerState) -> int:
	return player.margin_owed + interest_due(player)


## This year end's interest on what is owed now, as `year_end` will charge it
## if nothing is borrowed or repaid first. For the bottom bar.
static func interest_due(player: PlayerState) -> int:
	@warning_ignore("integer_division")
	return player.margin_owed * INTEREST_PERCENT / 100


## What the forced sale would raise if the year ended now: the proceeds of
## `forced_sale_plan`, which rounds shares up, so a little more than
## `call_amount`. 0 with no open call. For READY's confirmation (§12 D).
static func forced_sale_value(player: PlayerState, state: GameState) -> int:
	var total: int = 0
	for sale: MarginYearChange.Sale in forced_sale_plan(player, state):
		total += sale.proceeds()
	return total


## What a BUY of `shares` would borrow: the part of its cost above cash. 0 when
## cash covers it.
static func borrowed_by_buy(player: PlayerState, stalk: StalkState, shares: int) -> int:
	return maxi(0, TradeRules.purchase_cost(stalk, shares) - player.cash)


# ------------------------------------------------------------------ borrowing

static func validate_borrow(player: PlayerState, amount: int, state: GameState) -> String:
	if state.settings == null or not state.settings.margin_enabled:
		return "Margin is not available in this game."
	if not state.is_trading_open():
		return "Trading is closed."
	if player.is_bankrupt:
		return "You are bankrupt."
	if is_in_call(player, state):
		return CALL_REASON
	if amount <= 0:
		return "Enter an amount to borrow."
	var room: int = borrowing_room(player, state)
	if amount > room:
		return "You can borrow up to %d more." % room
	return ""


## Borrows cash. Caller must have validated.
static func borrow(player: PlayerState, amount: int) -> void:
	player.margin_owed += amount
	player.cash += amount


static func validate_repay(player: PlayerState, amount: int) -> String:
	if player.margin_owed <= 0:
		return "You owe nothing on margin."
	if amount <= 0:
		return "Enter an amount to repay."
	if amount > player.cash:
		return "A repayment of %d is more than your cash of %d." % [amount, player.cash]
	return ""


## The most that can be repaid right now: cash, or what is owed if that is
## less. What the repay boxes offer when empty (D274).
static func most_repayable(player: PlayerState) -> int:
	return maxi(mini(player.cash, player.margin_owed), 0)


## Repays from cash. Caller must have validated. Repaying more than is owed is
## clamped, so nothing is ever owed below 0. Returns what was actually repaid.
static func repay(player: PlayerState, amount: int) -> int:
	var repaid: int = mini(amount, player.margin_owed)
	player.margin_owed -= repaid
	player.cash -= repaid
	return repaid


# -------------------------------------------------------------------- buying

## A BUY with margin on. `allow_borrow` is the player's own switch (D268): off,
## BUY never borrows and is refused for want of cash exactly as TradeRules
## refuses it; on, it may borrow up to buying power.
##
## In an open margin call every BUY is refused, even one cash covers (study
## §5 (b) rule 7). After a call is settled in the window, a BUY that would take
## equity back below the clearing level is refused too, or a player could settle
## a call by selling and undo it by buying. With margin off this is
## TradeRules.validate_buy and nothing else.
static func validate_buy(
	player: PlayerState,
	stalk: StalkState,
	shares: int,
	state: GameState,
	allow_borrow: bool,
) -> String:
	var reason: String = TradeRules.validate_buy(player, stalk, shares, state)
	if state.settings == null or not state.settings.margin_enabled:
		return reason
	var cost: int = TradeRules.purchase_cost(stalk, shares)
	if state.is_trading_open() and not player.is_ready:
		if is_in_call(player, state):
			return CALL_REASON
		if player.margin_call and not _settled_after_buying(player, state, cost):
			return BACK_INTO_CALL_REASON
	# Only the last check, cash, can be met by borrowing; any other refusal stands.
	if reason != TradeRules.unaffordable_reason(cost, player.cash) or not allow_borrow:
		return reason
	var power: int = buying_power(player, state)
	if cost > power:
		return "That costs %d, and your buying power is %d." % [cost, power]
	return ""


## The most whole shares of `stalk` buying power pays for: what a BUY with the
## Buy on margin switch on can reach. Borrowing does not change equity, so the
## limit does not move as the shares are bought. 0 for a worthless stalk.
static func max_affordable_on_margin(player: PlayerState, stalk: StalkState, state: GameState) -> int:
	if not stalk.has_value():
		return 0
	@warning_ignore("integer_division")
	var most: int = buying_power(player, state) / stalk.price
	return most


## `shares` cut to what `validate_buy` would let a player called at the last
## year end buy of `stalk`: none while the call is open, and after it is settled
## no more than keeps equity at `CLEAR_AT_PERCENT` of holdings. Buying leaves
## equity as it is and raises holdings by the cost, so the room is
## equity × 100 / 40 − holdings, in whole shares. `shares` unchanged for anyone
## not called, with margin off, or outside the trading window, as the check is.
##
## The quantity boxes' "most you can afford" goes through this (owner, after AU:
## the box offered what cash buys while BUY refused it).
static func shares_within_call_limit(
	player: PlayerState, stalk: StalkState, state: GameState, shares: int
) -> int:
	if state.settings == null or not state.settings.margin_enabled:
		return shares
	if not player.margin_call or not state.is_trading_open() or player.is_ready:
		return shares
	if is_in_call(player, state) or not stalk.has_value():
		return 0
	var held: int = TradeRules.holdings_value(player, state)
	var room: int = equity(player, state) * 100 - held * CLEAR_AT_PERCENT
	if room <= 0:
		return 0
	@warning_ignore("integer_division")
	var most: int = room / (CLEAR_AT_PERCENT * stalk.price)
	return mini(shares, most)


## Applies a BUY, borrowing whatever cash does not cover. Caller must have
## validated. Returns what was borrowed.
static func buy(player: PlayerState, stalk: StalkState, shares: int) -> int:
	var borrowed: int = borrowed_by_buy(player, stalk, shares)
	if borrowed > 0:
		borrow(player, borrowed)
	TradeRules.apply_buy(player, stalk, shares)
	return borrowed


# ------------------------------------------------------------- the year end

## What a player owing on margin starts the year with, written into `change`
## so a wipe-out can be explained against it (D274): every holding at the
## year's opening price, the cash, and what is owed. After any forced sale.
static func record_year_start(player: PlayerState, state: GameState, change: MarginYearChange) -> void:
	change.holdings_before.clear()
	for row: StalkState in state.stalks:
		var held: int = player.shares_of(row.id)
		if held > 0:
			change.holdings_before.append(MarginYearChange.Sale.make(row.id, held, row.price))
	change.cash_before = player.cash
	change.owed_at_start = player.margin_owed


## Step 11 of the StalkleHeads year, after dividends: interest, then wiped out or
## the call line. `change` is this year's record if step 0 already began one (a
## forced sale); it is filled in and returned. Returns null only when nothing is
## owed and nothing was sold (a player who owes nothing is never in a call).
##
## **Wiped out** (equity 0 or below): everything is sold at the year's closing
## prices, the money repays what it can, the rest is written off, and the player
## is bankrupt, as a third missed loan payment makes them (game-rules.md §9.3).
static func year_end(
	player: PlayerState,
	state: GameState,
	change: MarginYearChange = null,
) -> MarginYearChange:
	if player.margin_owed <= 0:
		player.margin_call = false
		if change != null:
			change.owed_after = 0
			change.in_call = false
			change.equity_percent = equity_percent(player, state)
		return change
	if change == null:
		change = MarginYearChange.new()
		change.player_id = player.id
		change.owed_before = player.margin_owed
	# Truncated: 8% of 1,249 is 99.
	@warning_ignore("integer_division")
	var interest: int = player.margin_owed * INTEREST_PERCENT / 100
	player.margin_owed += interest
	change.interest_added = interest

	if equity(player, state) <= 0:
		change.wiped_out = true
		change.cash_at_wipe_out = player.cash
		change.owed_at_wipe_out = player.margin_owed
		var raised: int = player.cash
		for row: StalkState in state.stalks:
			var held: int = player.shares_of(row.id)
			if held > 0 and row.has_value():
				change.wipe_out_sales.append(MarginYearChange.Sale.make(row.id, held, row.price))
				raised += held * row.price
				PerformanceRules.book_sale(player, row.id, held, held * row.price)
		change.written_off = player.margin_owed - raised
		player.clear_holdings()
		player.cash = 0
		player.margin_owed = 0
		player.margin_call = false
		player.is_bankrupt = true
	else:
		player.margin_call = is_below_call_line(player, state)
	change.owed_after = player.margin_owed
	change.in_call = player.margin_call
	change.equity_percent = equity_percent(player, state)
	change.call_amount = call_amount(player, state)
	return change


# --------------------------------------------------------- the forced sale

## What a call not settled in the window sells, at the current prices (study
## §5 (b) rule 9): the largest holding by value first, then the next; equal
## values in board order; whole shares, rounded up, until `call_amount` is
## raised. Changes nothing. Empty when there is no open call.
static func forced_sale_plan(player: PlayerState, state: GameState) -> Array[MarginYearChange.Sale]:
	var plan: Array[MarginYearChange.Sale] = []
	if not is_in_call(player, state):
		return plan
	var to_raise: int = call_amount(player, state)
	if to_raise <= 0:
		return plan
	var order: Array[Array] = []
	for index: int in state.stalks.size():
		var row: StalkState = state.stalks[index]
		var held: int = player.shares_of(row.id)
		if held > 0 and row.has_value():
			order.append([held * row.price, index, row])
	order.sort_custom(_bigger_value_first)
	for entry: Array in order:
		if to_raise <= 0:
			break
		var row: StalkState = entry[2]
		var shares: int = mini(player.shares_of(row.id), ceili(float(to_raise) / float(row.price)))
		plan.append(MarginYearChange.Sale.make(row.id, shares, row.price))
		to_raise -= shares * row.price
	return plan


## Carries out `forced_sale_plan`: sells, repays from the proceeds, puts any
## surplus in cash, and ends the call, whether it needed a sale or had already
## been settled in the window. Returns what was sold, for the year result
## and for the order flow.
##
## Step 0 of the StalkleHeads year, before anything is drawn
## (`EarningsYearResolver.advance_year`). An away player is sold for like any
## other: they cannot settle a call, and only as much is sold as the call needs.
static func apply_forced_sale(player: PlayerState, state: GameState) -> Array[MarginYearChange.Sale]:
	var plan: Array[MarginYearChange.Sale] = forced_sale_plan(player, state)
	for sale: MarginYearChange.Sale in plan:
		var proceeds: int = MoneyRules.times(sale.shares, sale.price)
		PerformanceRules.book_sale(player, sale.stalk_id, sale.shares, proceeds)
		player.add_shares(sale.stalk_id, -sale.shares)
		var repaid: int = mini(proceeds, player.margin_owed)
		player.margin_owed -= repaid
		player.cash += proceeds - repaid
	player.margin_call = false
	return plan


## Whether a called player stays at the clearing level after buying `cost` of
## stalks: buying, with cash or borrowed money, leaves equity as it is and raises
## holdings by the cost.
static func _settled_after_buying(player: PlayerState, state: GameState, cost: int) -> bool:
	var held: int = TradeRules.holdings_value(player, state) + cost
	return equity(player, state) * 100 >= held * CLEAR_AT_PERCENT


## Largest value first; equal values in board order.
static func _bigger_value_first(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] > b[0]
	return a[1] < b[1]
