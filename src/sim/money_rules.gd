class_name MoneyRules
extends RefCounted
## Arithmetic on money that stops at a ceiling instead of wrapping round.
##
## **Why this exists.** Money is a 64-bit `int`. Past 9,223,372,036,854,775,807
## Godot wraps it, silently, to a hugely negative number. A capped match never
## gets near that. A match played on past its end (docs/one-more-turn-plan.md)
## does: a player who reinvests everything for 770 to 940 years was measured
## going from +8.4e18 to -9.2e18 in one year, inside `price * shares` in
## `TradeRules.net_worth`. See docs/decisions.md D308.
##
## **Below the ceiling these are exactly `a * b` and `a + b`.** Nothing a match
## of up to 99 years can produce comes within many orders of magnitude of it,
## which is why the golden history cannot move.
##
## Only the products and sums that grow with a player's wealth go through here:
## holdings value and net worth, a buy's cost, a sale's proceeds and the
## year's dividends. Prices cannot run away (they split), so they do not.
##
## No state. Every function is static.


## The largest amount of money the game will hold: 4e18 (four quintillion).
## Under half the `int` range, so a sum of two values at the ceiling, 8e18,
## still cannot wrap.
const CEILING: int = 4_000_000_000_000_000_000


## `a * b`, held within plus or minus `CEILING`.
static func times(a: int, b: int) -> int:
	if a == 0 or b == 0:
		return 0
	@warning_ignore("integer_division")
	var room: int = CEILING / absi(b)
	if absi(a) > room:
		return _signed_ceiling(a, b)
	return clampi(a * b, -CEILING, CEILING)


## `a + b`, held within plus or minus `CEILING`. Both arguments must already be
## within it, which everything that comes out of this class is.
static func plus(a: int, b: int) -> int:
	return clampi(a + b, -CEILING, CEILING)


## True when `amount` has reached the ceiling either way: the hook a future
## "hit the ceiling" event would hang from (docs/one-more-turn-plan.md §3.1).
static func is_at_ceiling(amount: int) -> bool:
	return absi(amount) >= CEILING


static func _signed_ceiling(a: int, b: int) -> int:
	if (a > 0) == (b > 0):
		return CEILING
	return -CEILING
