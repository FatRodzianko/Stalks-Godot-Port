class_name PriceLedger
extends RefCounted
## Why a company's price moved this year, in whole dollars, summing exactly to the
## move. See docs/stalkleheads-design.md §3.5 ("the ledger") and property P1.
##
## Because the price is an identity, `fair_value + event_carry + flow`, its
## change splits into named parts:
##
## | Line | Float term |
## |---|---|
## | `earnings` | change in EPS, at last year's multiple: `(eps1 - eps0) * m0` |
## | `sentiment` | `eps1 * (s1 - s0) * 0.02` |
## | `industry_standing` | `eps1 * (standing1 - standing0)` |
## | `market_standing` | `eps1 * (market1 - market0)`: the market tide (D387) |
## | `regime_premium` | `eps1 * (premium1 - premium0)` |
## | `valuation_limits` | what the 4-30 multiple clamp or the fair-value clamp took off; 0 unless one was hit |
## | `this_years_event` | this year's event delta |
## | `last_years_event_faded` | the half of last year's carry that decayed away |
## | `flow` | change in flow |
## | `squeeze` | change in the squeeze's lift (D213): up the year it fires, down the year it comes off |
##
## **How the lines become whole dollars (D133).** Each line is the change in
## `int(running total)` as the float terms are added one at a time, starting from
## last year's posted price and ending at this year's. That telescopes: the lines
## sum to `price_after - price_before` exactly, by construction, with no rounding
## step of its own and no remainder parked anywhere. A split between the two
## years is already in `price_before`, so it needs no line.
##
## This is a readout. It derives from two `CompanyState` snapshots and changes
## nothing.


var price_before: int = 0
var price_after: int = 0

var earnings: int = 0
var sentiment: int = 0
var industry_standing: int = 0
var market_standing: int = 0
var regime_premium: int = 0
var valuation_limits: int = 0
var this_years_event: int = 0
var last_years_event_faded: int = 0
var flow: int = 0
var squeeze: int = 0


## The ledger between `before` (a `copy()` taken before the year's earnings
## season) and `after` (the same company once `reprice` has run).
static func between(before: CompanyState, after: CompanyState) -> PriceLedger:
	var ledger: PriceLedger = PriceLedger.new()
	ledger.price_before = before.price
	ledger.price_after = after.price

	var eps_before: float = before.earnings_per_share()
	var eps_after: float = after.earnings_per_share()

	var earnings_term: float = (eps_after - eps_before) * before.multiple
	var sentiment_term: float = (
		eps_after * (after.sentiment - before.sentiment) * ValuationRules.SENTIMENT_GAIN
	)
	var standing_term: float = eps_after * (after.industry_standing - before.industry_standing)
	var market_term: float = eps_after * (after.market_standing - before.market_standing)
	var premium_term: float = eps_after * (after.regime_premium - before.regime_premium)

	# Only a clamp makes the four terms above disagree with the change in fair
	# value by more than float noise; reporting the noise would print a stray 1.
	var limits_term: float = 0.0
	if before.valuation_clamped or after.valuation_clamped:
		limits_term = (after.fair_value - before.fair_value) - (
			earnings_term + sentiment_term + standing_term + market_term + premium_term
		)

	var event_term: float = float(after.event_delta)
	var faded_term: float = after.event_carry - before.event_carry - event_term
	var flow_term: float = after.flow - before.flow
	var squeeze_term: float = float(after.squeeze_premium - before.squeeze_premium)

	var terms: Array[float] = [
		earnings_term, sentiment_term, standing_term, market_term, premium_term,
		limits_term, event_term, faded_term, flow_term, squeeze_term,
	]
	var lines: Array[int] = []
	var running: float = before.fair_value + before.event_carry + before.flow + float(before.squeeze_premium)
	var posted: int = before.price
	for index: int in terms.size():
		var reached: int = after.price
		if index < terms.size() - 1:
			running += terms[index]
			reached = int(running)
		lines.append(reached - posted)
		posted = reached

	ledger.earnings = lines[0]
	ledger.sentiment = lines[1]
	ledger.industry_standing = lines[2]
	ledger.market_standing = lines[3]
	ledger.regime_premium = lines[4]
	ledger.valuation_limits = lines[5]
	ledger.this_years_event = lines[6]
	ledger.last_years_event_faded = lines[7]
	ledger.flow = lines[8]
	ledger.squeeze = lines[9]
	return ledger


## The company failed this year: the ledger ends at 0, the price the board
## shows, and no line takes the price below 0 on the way (D405).
##
## A share price cannot be negative. The lines are walked in order, and each
## takes off only what was left of the price: a company at 3 that lost 3 to
## earnings and 10 to an event reads -3 and nothing, not -3 and -10. A later
## line that adds is counted from 0.
##
## A company with no revenue left fails whatever its price (`is_worthless`), so
## the walk can end above 0. What is left then comes off `earnings`: the
## business is gone.
func close_at_zero() -> void:
	var lines: Array[int] = [
		earnings, sentiment, industry_standing, market_standing, regime_premium,
		valuation_limits, this_years_event, last_years_event_faded, flow, squeeze,
	]
	var unclamped: int = price_before
	var posted: int = price_before
	for index: int in lines.size():
		unclamped += lines[index]
		var reached: int = maxi(0, unclamped)
		lines[index] = reached - posted
		posted = reached
	lines[0] -= posted
	earnings = lines[0]
	sentiment = lines[1]
	industry_standing = lines[2]
	market_standing = lines[3]
	regime_premium = lines[4]
	valuation_limits = lines[5]
	this_years_event = lines[6]
	last_years_event_faded = lines[7]
	flow = lines[8]
	squeeze = lines[9]
	price_after = 0


func total() -> int:
	return (
		earnings + sentiment + industry_standing + market_standing + regime_premium
		+ valuation_limits + this_years_event + last_years_event_faded + flow + squeeze
	)


## What the change in the multiple itself was worth, apart from the industry:
## the sentiment, market-tide, regime-premium and valuation-limit lines
## together. The tide is here and not with the industry because it is the
## whole market's, and the Industries tab shows no trace of it (D387). The
## Company tab prints the ledger in the design's six lines (§7.5), and this is
## its "multiple" line; the industry's standing is a line of its own. The six
## are `earnings`, this, `industry_standing`, `event_total()`,
## `last_years_event_faded` and `flow`, and they add up to `total()`.
func multiple_total() -> int:
	return sentiment + market_standing + regime_premium + valuation_limits


## This year's event and the change in a short squeeze's lift, together. The
## Company tab prints the ledger in six lines, and this is its "This event"
## line (D412): a squeeze is reported with the year's news, as an event is, and
## with no line of its own on screen its part of the move has to be in one of
## the six, or they would not add up to the total.
func event_total() -> int:
	return this_years_event + squeeze


## P1: the lines account for the whole move.
func is_balanced() -> bool:
	return total() == price_after - price_before


func _to_string() -> String:
	return "PriceLedger(%d -> %d: earnings %+d, sentiment %+d, standing %+d, market %+d, regime %+d, limits %+d, event %+d, faded %+d, flow %+d, squeeze %+d)" % [
		price_before, price_after, earnings, sentiment, industry_standing, market_standing, regime_premium,
		valuation_limits, this_years_event, last_years_event_faded, flow, squeeze,
	]
