class_name MarginYearChange
extends RefCounted
## What a year did to one player's margin account: the interest, a call, a
## forced sale, or being wiped out. Produced by MarginRules and carried in the
## year result, for the same reasons as LoanYearChange: the screen reports from
## it and tests assert on it. See docs/margin-trading-study.md §5 (b).


## One sale the bank made for a player: which stalk, how many shares, at what price.
class Sale:
	extends RefCounted
	var stalk_id: StringName = &""
	var shares: int = 0
	var price: int = 0

	static func make(sold_id: StringName, count: int, at_price: int) -> Sale:
		var sale: Sale = Sale.new()
		sale.stalk_id = sold_id
		sale.shares = count
		sale.price = at_price
		return sale

	func proceeds() -> int:
		return shares * price


var player_id: StringName = &""

## What was owed when the year began: before the forced sale, if there was one,
## and before interest.
var owed_before: int = 0

## What was sold at the year's start for a call not settled in the window
## (step 0), at the prices the player saw. Empty in most years.
var forced_sales: Array[Sale] = []

## Interest added this year end (8%, truncated).
var interest_added: int = 0

## What is owed after the year end: 0 after a wipe-out.
var owed_after: int = 0

## Whether the player is in a margin call after this year end.
var in_call: bool = false

## Equity as a percentage of holdings after the year end (100 with nothing held).
var equity_percent: int = 100

## What must be sold and repaid to settle the call; 0 when there is none.
var call_amount: int = 0

## True when equity reached 0 or below: everything sold, the player bankrupt.
var wiped_out: bool = false

## What a wipe-out could not repay and was written off. 0 otherwise.
var written_off: int = 0

## What a wipe-out sold: everything, at the year's closing prices.
var wipe_out_sales: Array[Sale] = []

## What was held when the year began, after any forced sale, at the prices then
## (`price` is the year's opening price). Recorded for everyone who owed, so a
## wipe-out can show what each holding was worth before and after (D274).
var holdings_before: Array[Sale] = []

## Cash when the year began, after any forced sale.
var cash_before: int = 0

## What was owed when the year began, after any forced sale, before interest.
var owed_at_start: int = 0

## A wipe-out's cash: what the player had at the year end before it was taken.
var cash_at_wipe_out: int = 0

## A wipe-out's debt: what was owed at the year end, this year's interest
## included. Everything held and all the cash were worth no more than this.
var owed_at_wipe_out: int = 0


## One holding through a wiped-out year: shares and price at the start, and at
## the end, where the wipe-out sold it. A stalk that went bankrupt in the year
## ends with nothing, as it was not there to sell.
class WipeOutLine:
	extends RefCounted
	var stalk_id: StringName = &""
	var shares_before: int = 0
	var price_before: int = 0
	var shares_after: int = 0
	var price_after: int = 0

	func value_before() -> int:
		return shares_before * price_before

	func value_after() -> int:
		return shares_after * price_after

	func change() -> int:
		return value_after() - value_before()


## Each holding through a wiped-out year, largest at the start first: the
## start from `holdings_before`, the end from `wipe_out_sales`. Bought during a
## year cannot happen (trading is between years), so every sale has a start,
## except a holding split into more shares, which keeps its line.
func wipe_out_lines() -> Array[WipeOutLine]:
	var lines: Array[WipeOutLine] = []
	for held: Sale in holdings_before:
		var line: WipeOutLine = WipeOutLine.new()
		line.stalk_id = held.stalk_id
		line.shares_before = held.shares
		line.price_before = held.price
		lines.append(line)
	for sold: Sale in wipe_out_sales:
		var line: WipeOutLine = null
		for existing: WipeOutLine in lines:
			if existing.stalk_id == sold.stalk_id:
				line = existing
		if line == null:
			line = WipeOutLine.new()
			line.stalk_id = sold.stalk_id
			lines.append(line)
		line.shares_after = sold.shares
		line.price_after = sold.price
	lines.sort_custom(_bigger_start_first)
	return lines


## Stalks and cash at the year's start.
func worth_before() -> int:
	var total: int = cash_before
	for held: Sale in holdings_before:
		total += held.proceeds()
	return total


## Stalks and cash at the year end, before the wipe-out sold them.
func worth_at_wipe_out() -> int:
	var total: int = cash_at_wipe_out
	for sold: Sale in wipe_out_sales:
		total += sold.proceeds()
	return total


static func _bigger_start_first(a: WipeOutLine, b: WipeOutLine) -> bool:
	return a.value_before() > b.value_before()


## What the forced sale raised, all of it applied to what was owed first.
func forced_sale_proceeds() -> int:
	var total: int = 0
	for sale: Sale in forced_sales:
		total += sale.proceeds()
	return total


func _to_string() -> String:
	var tag: String = ""
	if wiped_out:
		tag = " WIPED OUT"
	elif in_call:
		tag = " CALL %d" % call_amount
	return "MarginYearChange(%s %d -> %d interest=%d%s)" % [
		player_id, owed_before, owed_after, interest_added, tag,
	]
