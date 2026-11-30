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
