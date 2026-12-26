class_name HoldingRecord
extends RefCounted
## What one stalk has cost and paid one player so far (decisions.md D458): the
## figures behind the PERFORMANCE tab and a holding's hover.
##
## **Average cost.** `cost` is what was paid for the stalks still held, and a
## partial sale takes away the same share of it as of the holding. Which stalks
## were sold is never asked, because nothing in the game tells one from another.
##
## A record outlives the holding: a stalk sold out, or lost in a bankruptcy,
## keeps what it made or lost. `PerformanceRules` decides when each of these is
## called. Whole dollars throughout. Pure data and arithmetic.


## Paid for the stalks still held. Above zero while any are.
var cost: int = 0

## Made or lost by selling, against what the sold stalks cost.
var sold_gain: int = 0

## Received in dividends.
var dividends: int = 0

## Everything this stalk had made or lost by the end of the last year played,
## and how much of that came in that year. Trading moves neither: a stalk is
## bought and sold at its price, so a trade gains nothing by itself.
var total: int = 0
var last_year: int = 0


func book_buy(paid: int) -> void:
	cost = MoneyRules.plus(cost, paid)


## `count` of `held` stalks went for `proceeds`.
func book_sale(count: int, held: int, proceeds: int) -> void:
	var part: int = share_of_cost(cost, count, held)
	cost -= part
	sold_gain = MoneyRules.plus(sold_gain, proceeds - part)


## Every stalk held is gone for nothing.
func book_loss() -> void:
	sold_gain = MoneyRules.plus(sold_gain, -cost)
	cost = 0


func book_dividend(paid: int) -> void:
	dividends = MoneyRules.plus(dividends, paid)


## Everything made or lost with the holding worth `worth` now.
func total_at(worth: int) -> int:
	return MoneyRules.plus(MoneyRules.plus(worth, -cost), MoneyRules.plus(sold_gain, dividends))


func close_year(worth: int) -> void:
	var now: int = total_at(worth)
	last_year = MoneyRules.plus(now, -total)
	total = now


## `amount * count / held`, rounded down, without the product leaving the `int`
## range at the wealth `MoneyRules` exists for: `amount` is split into whole
## dollars per stalk and a remainder, and only the remainder is multiplied out.
static func share_of_cost(amount: int, count: int, held: int) -> int:
	if held <= 0 or count >= held:
		return amount
	@warning_ignore("integer_division")
	var each: int = amount / held
	var left: int = amount % held
	var part: int = MoneyRules.times(left, count)
	if MoneyRules.is_at_ceiling(part):
		# More than two billion stalks and as many dollars over: a dollar
		# either way is nothing here, and a float cannot overflow.
		return each * count + mini(left, int(float(left) / float(held) * float(count)))
	@warning_ignore("integer_division")
	return each * count + part / held
