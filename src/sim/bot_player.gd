class_name BotPlayer
extends RefCounted
## What a bot does with its year. All static, all pure. See docs/decisions.md
## D462 and docs/game-rules.md §18.
##
## A bot is an ordinary `PlayerState` with `is_bot` set. This is the part a
## person would have done: look at the board, sell, buy, pay the loan, press
## ready. Everything goes through `MatchAuthority`, exactly as a person's
## clicks do, so the same rules can refuse it.
##
## **Never touches the match's random stream.** Each bot has a generator of its
## own, seeded from the match, the year and the bot. That is why the base
## game's prices are the same with bots as without, and why nothing about a
## bot needs saving.


## How far chance can move a stalk's score, up or down. The tastes score a stalk
## from 0 to 1, so this is a large part of the decision: the base game is mostly
## luck, and a bot that always picked the "best" stalk would look mechanical.
const WHIM: float = 0.2

## Added to a stalk already held, so a bot does not swap everything every year.
const LOYALTY: float = 0.15

## A holding is left alone unless it is this far from what the bot wants, in
## percent of everything the bot has. Stops it from selling two stalks here and
## buying three there every year.
const TIDY_PERCENT: int = 4

## A borrower takes this much of the most it could borrow.
const LOAN_PERCENT: int = 50

## No bot borrows with fewer years than this left: too late to earn it back.
const MIN_YEARS_TO_BORROW: int = 3

## A price change this big scores a riser, or a dip, full marks.
const BIG_CHANGE: float = 20.0

## A dividend this many percent of the price scores full marks.
const BIG_DIVIDEND_PERCENT: float = 6.0

## Prices the SPLIT and CHEAP tastes measure from. Stalks start at 100 and split
## above 150.
const SPLIT_INTEREST_FROM: float = 60.0
const CHEAP_BELOW: float = 120.0

## The most a stalk that can move scores for safety. The bond scores 1.
const SAFEST_MOVING: float = 0.6


## Every bot trades, then readies. Called once as each year opens.
static func play_year(authority: MatchAuthority) -> void:
	for player: PlayerState in authority.state.players:
		if not player.is_bot:
			continue
		if authority.state.is_trading_open() and not player.is_bankrupt:
			_trade(authority, player)
		authority.set_ready(player.id, true)


## Every bot readies without trading: a loaded match, where the bots had already
## traded before it was saved.
static func ready_up(authority: MatchAuthority) -> void:
	for player: PlayerState in authority.state.players:
		if player.is_bot:
			authority.set_ready(player.id, true)


static func _trade(authority: MatchAuthority, player: PlayerState) -> void:
	var match_seed: int = authority.seed_value()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = ("bot-year,%d,%d,%s" % [match_seed, authority.state.year, player.id]).hash()

	var view: BotView = null
	var trades: Dictionary[StringName, int] = {}
	if authority.state.market != null:
		# StalkleHeads bots do not borrow (D463).
		var style: BotStyle = BotStyle.for_player(match_seed, player.id)
		view = BotView.of(player, authority.state)
		trades = trades_towards(BotInvestor.holdings_wanted(style, view, rng), view)
	else:
		var who: BotPersonality = BotPersonality.for_player(match_seed, player.id)
		var loan: int = loan_wanted(who, BotView.of(player, authority.state))
		if loan > 0:
			authority.take_loan(player.id, loan)
		view = BotView.of(player, authority.state)
		trades = trades_wanted(who, view, rng)

	# Sales first: they pay for the loan payment and the purchases.
	for stalk_id: StringName in trades:
		if trades[stalk_id] < 0:
			authority.sell(player.id, stalk_id, -trades[stalk_id])
	if view.payment_due > 0:
		authority.pay_loan(player.id, view.payment_due)
	for stalk_id: StringName in trades:
		if trades[stalk_id] > 0:
			authority.buy(player.id, stalk_id, trades[stalk_id])


# ---------------------------------------------------------------- the decisions

## How much this bot borrows now, or 0.
static func loan_wanted(who: BotPersonality, view: BotView) -> int:
	if not who.borrows or view.year != who.borrow_year:
		return 0
	if view.max_years - view.year < MIN_YEARS_TO_BORROW:
		return 0
	@warning_ignore("integer_division")
	var amount: int = view.loan_limit * LOAN_PERCENT / 100
	if amount < LoanRules.MIN_PRINCIPAL:
		return 0
	return amount


## The base game: equal money in each stalk the bot likes best. As
## `trades_towards`.
static func trades_wanted(
	who: BotPersonality, view: BotView, rng: RandomNumberGenerator
) -> Dictionary[StringName, int]:
	var chosen: Array[StringName] = _choose(who, view, rng)
	var wanted: Dictionary[StringName, int] = {}
	if chosen.is_empty():
		return wanted
	var keep_back: int = view.payment_due
	var to_invest: int = maxi(0, percent_of(view.assets(), 100 - who.reserve_percent) - keep_back)
	for stalk_id: StringName in chosen:
		@warning_ignore("integer_division")
		wanted[stalk_id] = to_invest / chosen.size()
	return trades_towards(wanted, view)


## What to buy (above zero) and sell (below zero), by stalk, to end up with
## `wanted` dollars in each. Affordable as a whole once the sales are made, with
## this year's loan payment kept back.
static func trades_towards(
	wanted: Dictionary[StringName, int], view: BotView
) -> Dictionary[StringName, int]:
	var trades: Dictionary[StringName, int] = {}
	if wanted.is_empty():
		return trades

	var assets: int = view.assets()
	var tidy: int = percent_of(assets, TIDY_PERCENT)

	var cash: int = view.cash - view.payment_due
	for row: BotView.Row in view.rows:
		if row.held <= 0:
			continue
		var keep: int = 0
		if wanted.has(row.id):
			@warning_ignore("integer_division")
			keep = wanted[row.id] / row.price
		var extra: int = row.held - keep
		if extra > 0 and (keep == 0 or extra * row.price > tidy):
			trades[row.id] = -extra
			cash += extra * row.price

	cash = _sell_more_for_the_payment(view, trades, cash)

	for row: BotView.Row in view.rows:
		if not wanted.has(row.id) or trades.has(row.id):
			continue
		@warning_ignore("integer_division")
		var short_by: int = wanted[row.id] / row.price - row.held
		if row.held > 0 and short_by * row.price <= tidy:
			continue
		@warning_ignore("integer_division")
		var count: int = mini(short_by, cash / row.price)
		if count > 0:
			trades[row.id] = count
			cash -= count * row.price
	return trades


## Sells what it takes to make the loan payment, if the sales so far do not.
## Returns the cash left, below zero only when the bot has nothing more to sell.
static func _sell_more_for_the_payment(
	view: BotView, trades: Dictionary[StringName, int], cash: int
) -> int:
	for row: BotView.Row in view.rows:
		if cash >= 0:
			break
		var left: int = row.held + trades.get(row.id, 0)
		var count: int = mini(left, ceili(float(-cash) / row.price))
		if count > 0:
			trades[row.id] = trades.get(row.id, 0) - count
			cash += count * row.price
	return cash


## The stalks this bot wants to hold this year, best first.
static func _choose(
	who: BotPersonality, view: BotView, rng: RandomNumberGenerator
) -> Array[StringName]:
	var scored: Array[Array] = []
	for row: BotView.Row in view.rows:
		var first: float = taste_score(who.first, row) * who.first_percent
		var second: float = taste_score(who.second, row) * (100 - who.first_percent)
		var score: float = (first + second) / 100.0 + rng.randf_range(-WHIM, WHIM)
		if row.held > 0:
			score += LOYALTY
		scored.append([score, row.id])
	scored.sort_custom(best_then_id)

	var chosen: Array[StringName] = []
	for entry: Array in scored.slice(0, who.stalks_held):
		chosen.append(entry[1])
	return chosen


## How well a stalk suits one taste, 0 to 1.
static func taste_score(taste: BotPersonality.Taste, row: BotView.Row) -> float:
	var change: float = clampf(row.last_change / BIG_CHANGE, -1.0, 1.0)
	match taste:
		BotPersonality.Taste.DIVIDEND:
			var average: float = (row.bull_dividend + row.bear_dividend) / 2.0
			return clampf(average * 100.0 / row.price / BIG_DIVIDEND_PERCENT, 0.0, 1.0)
		BotPersonality.Taste.RISER:
			return (1.0 + change) / 2.0
		BotPersonality.Taste.DIP:
			return (1.0 - change) / 2.0
		BotPersonality.Taste.SPLIT:
			var room: float = TradeRules.SPLIT_ABOVE - SPLIT_INTEREST_FROM
			return clampf((row.price - SPLIT_INTEREST_FROM) / room, 0.0, 1.0)
		BotPersonality.Taste.CHEAP:
			return clampf(1.0 - row.price / CHEAP_BELOW, 0.0, 1.0)
		BotPersonality.Taste.SAFE:
			if row.is_static:
				return 1.0
			return SAFEST_MOVING * (1.0 - absf(change))
	return 0.0


## `percent` hundredths of `amount`, in whole dollars.
static func percent_of(amount: int, percent: int) -> int:
	@warning_ignore("integer_division")
	return amount * percent / 100


## Sorts `[score, id]` pairs best first, ties by id so the order never varies.
static func best_then_id(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] > b[0]
	return String(a[1]) < String(b[1])
