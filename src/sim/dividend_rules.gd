class_name DividendRules
extends RefCounted
## Dividends in StalkleHeads mode: paid out of earnings, by each company's own
## policy, scaled by its regime - and the cost of paying, which is slower growth.
## See docs/stalkleheads-design.md §3.10a.
##
## Pure rules, no state, no randomness.


## The neutral policy. A company paying this has a retention factor of exactly 1.
const NEUTRAL_POLICY_PERCENT: int = 35


## The share of earnings paid out this year: policy, scaled by regime.
static func payout_ratio(payout_policy_percent: int, regime: EarningsRegime.Value) -> float:
	return float(payout_policy_percent) / 100.0 * RegimeRules.PAYOUT_SCALE[regime]


## How many tenths of a dollar make a dollar: the unit a dividend per share is
## kept in.
const TENTHS: int = 10


## The dividend per share, **in tenths of a dollar** (decisions.md D385).
##
## Tenths and not whole dollars, because most companies in this mode earn only a
## few dollars a share: in whole dollars a company owing 0.7 a share paid nothing
## at all, on any holding. Tenths and not a fraction, so the figure is still a
## whole number and every machine in a match computes the same one. Tenths and
## not hundredths, so that the one decimal the screens have room for is exactly
## what is paid.
##
## **This is one of the mode's two truncations** (§3.7), where a ratio becomes
## money: `int()` toward zero, so a fraction of a tenth is never owed.
## Negative earnings pay nothing rather than charging the holder.
static func dividend_tenths(
	earnings_per_share: float,
	payout_policy_percent: int,
	regime: EarningsRegime.Value,
) -> int:
	var amount: int = int(
		earnings_per_share * payout_ratio(payout_policy_percent, regime) * float(TENTHS)
	)
	return maxi(0, amount)


## What a holding of `shares` is paid, in whole dollars, when each share is owed
## `tenths`: `shares x tenths / 10`, the fraction of a dollar dropped once, on
## the whole holding. So 10 shares at 7 tenths are paid 7 dollars, 3 shares are
## paid 2, and 1 share is paid nothing.
static func paid_on(shares: int, tenths: int) -> int:
	@warning_ignore("integer_division")
	return MoneyRules.times(shares, tenths) / TENTHS


## How much of its regime's revenue growth a company keeps, given what it pays
## out: `1 + (35 - policy) / 100`. Policy 0 keeps x1.35, 35 keeps x1.00, 80
## keeps x0.55.
static func retention_factor(payout_policy_percent: int) -> float:
	return 1.0 + float(NEUTRAL_POLICY_PERCENT - payout_policy_percent) / 100.0


## Applies the retention factor to a growth figure, **positive growth only**: a
## high payer in DECLINE does not shrink more slowly for having paid out.
static func retained_growth(growth_percent: float, payout_policy_percent: int) -> float:
	if growth_percent <= 0.0:
		return growth_percent
	return growth_percent * retention_factor(payout_policy_percent)
