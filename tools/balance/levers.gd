extends RefCounted
## Balance levers the tool can override for a sweep, **without changing the
## defaults in `src/sim/`** (decisions.md D150). A sweep asks "what if this number
## were different?"; the owner decides afterwards whether to change the real one.
##
## The levers below, each defaulting to "use the published value":
##
## - `premium`: the regime premium, turns of multiple per regime, in
##   `EarningsRegime.ALL` order. Empty = `RegimeRules.PREMIUM`.
## - `growth_stay`: GROWTH's chance of staying GROWTH, in percent. The removed
##   (or added) weight goes to the other four columns in proportion to the
##   published row, rounded by largest remainder so the row still sums to 100.
##   -1 = the published value (42 since decisions.md D151).
## - `ageing`: points a year added to the roll in GROWTH and SLOWING, as §3.3's
##   ageing does. -1 = the published 10.
##
## **How each reaches the real code.** The premium enters through
## `CompanyState.reprice`'s industry-performance argument, shifted so the
## multiple comes out exactly as if the premium table had the override (see
## `valuation_performance`). The regime levers replace only the regime roll; the
## accounts still move by the real `CompanyState.move_accounts`, and the draw
## count is the real one: one roll, one growth draw. With every lever at its
## default the stand-in calls `advance_earnings` itself, and
## `test_balance_smoke.gd` checks the override path reproduces it exactly.


var premium: Array[float] = []
var growth_stay: int = -1
var ageing: float = -1.0

## False turns the short squeeze off (§5.3), to measure what it does. Not a
## number in src/sim/: the tool builds the resolver without the template.
var squeeze: bool = true

## A flat squeeze chance in a flagged year, in percent. -1 = the published rule
## (`ShortInterestRules.squeeze_chance_percent`, 20 rising to 50; D272).
var squeeze_chance: int = -1

## The squeeze's chance by how shorted the most shorted flagged company is
## (D271): two points, [short percent, chance percent], joined by a straight
## line and flat beyond each end. Empty = `squeeze_chance` or the published
## rule.
var squeeze_chance_curve: Array[Vector2] = []

## The squeeze's lift, in percent of the price per point of short interest.
## -1 = the rule's (`ShortInterestRules.SPIKE_PERCENT_PER_POINT`, 4; D213, D233).
var squeeze_size: int = -1

## What the desk's SHORT traders bet against: `highpe` (the published rule,
## D169) or `slowest` (S4's first rule, D164; tools/balance/lever_desk.gd, D168).
var short_target: StringName = &"highpe"

## The slope of the income trade-off (§3.10a): retention becomes
## `1 + slope * (35 - policy) / 100`. -1 = the published slope, 1. Applied by
## rescaling the positive growth roll in `lever_year.gd`, rounded to a whole
## roll, so a setting other than 1 is accurate to about half a point of growth
## (decisions.md D232).
var retention_slope: float = -1.0

## The flow clamp as a fraction of fair value (§3.10). -1 = the published 0.05.
var flow_limit: float = -1.0

## The flow clamp for matches longer than ten years, as a fraction of fair value:
## the published clamp at ten years or fewer, scaled linearly from there to this
## figure at 99 years (§13.2's first long-match lever). -1 = no scaling.
var flow_limit_at_99: float = -1.0

## The short-interest flag threshold, percent of shares outstanding (§5.3).
## -1 = the published 10 (`ShortInterestRules.FLAG_AT_PERCENT`).
var flag_at: float = -1.0

## Whisper levers (decisions.md D236). They change only what the WHISPER
## player hears: whispers move no price, so every other player's market is
## the same unless WHISPER's own trades feed flow.
##
## How many shared ordinary whispers a round. -1 =
## `NewsSelector.SHARED_WHISPERS_PER_YEAR` (1; 2 before D245).
var whisper_count: int = -1

## How many personal whispers each player hears a round (D248). -1 =
## `NewsSelector.PERSONAL_WHISPERS_PER_YEAR` (1). 0 measures the shared
## whispers alone.
var personal_whisper_count: int = -1

## Each source's chance of telling the true band, in percent, Rock Solid to
## Gossip. Empty = `WhisperRules.ODDS`. The one-band-away chance of each source
## is kept, cut down if the two would pass 100.
var whisper_odds: Array[int] = []

## Each source's chance of telling a band one away, in percent, Rock Solid to
## Gossip, with `whisper_odds`. Empty = keep each source's published one, cut
## down if the two would pass 100.
var whisper_near: Array[int] = []

## False: no squeeze or crash whisper is heard.
var squeeze_whispers: bool = true

## How often each source is picked, as weights, Rock Solid to Gossip (D237).
## Empty = `WhisperRules.SOURCE_WEIGHTS`, the game's rule (D238).
var whisper_sources: Array[int] = []

## Whisper-source reputation (D304): -1 the game's (`SourceReputation.
## ENABLED`), 0 off (every source keeps its starting word), 1 on.
var reputation: int = -1

## The meter at which a source climbs a word, and how far below 0 it drops
## one (D304). -1 = `SourceReputation.CLIMB_AT` and `DROP_AT`.
var reputation_climb: int = -1
var reputation_drop: int = -1

## How often a source is heard (D304): -1 the game's
## (`SourceReputation.HEARD_BY_WORD`), 0 by the word it started with, 1 by
## its word now.
var reputation_heard: int = -1

## Trading on margin (docs/margin-trading-study.md, phase M0). **Not a game
## number yet**: the game has no margin account until phase M1, so these are the
## tool's own, and the borrowing loop is in balance_match.gd. Leverage is how far
## a borrowing strategy's holdings may go above its equity each year: 1.5 means
## it borrows half its equity, the accepted limit (decisions.md D266). 1.0 is no
## borrowing at all, and then nothing below has any effect.
var margin: float = 1.0
## Yearly interest on what is owed, added at year end and truncated (D266: 8%).
var margin_rate: float = 0.08
## A call when equity is below this share of holdings at year end (D266: 30%).
var margin_call: float = 0.30
## A forced sale brings equity back to this share of holdings (D266: 40%).
var margin_clear: float = 0.40
## Which strategies borrow. Empty = every strategy playing.
var margin_who: Array[StringName] = []

## The investor crowd, "the Street" (tools/balance/lever_crowd.gd). Not a game
## number: the game has no crowd. `crowd` is its money as a multiple of the
## desk's starting money; 0 = no crowd.
var crowd: float = 0.0
var crowd_picks: int = 4
var crowd_hedge: float = 0.2
var crowd_speed: float = 0.5
var crowd_switch: float = 0.1
## Years of return the crowd's fashion ranks by (1 = last year only).
var crowd_memory: int = 1
## How fashion's handout is weighted: rank, rank2, rank3 or return.
var crowd_handout: StringName = &"rank"

## Every net share recorded for flow is multiplied by this before the year
## reads it: the same as multiplying `PriceIdentity.FLOW_GAIN`, which has no
## seam. 1 = the published gain. Rounded to whole shares.
var flow_gain: float = 1.0

## The crowd's SHORT cohort counts in short interest, so it can flag a company
## and fuel a squeeze, as the desk's SHORT traders do (tools/balance/lever_desk.gd).
var crowd_shorts: bool = false

## False: the optional PUMP player's own trades never reach the flow input, as
## a control for how much its trading flatters its own net worth.
var pump_self_flow: bool = true

## Which market news the match draws from (D209): `shipped`, the content as it
## is; `none`, no market news at all; or `even`, every company with the same
## five lines and nothing else - bear crash -10, bear down -5, flat +5, bull up
## +10, bull surge +15 (`EVEN_NEWS`). While the content is part-written only
## some companies have market news, and `even` stands in for the finished set
## (docs/stalkleheads-tuning.md, "Market news coverage"). Squeezes are not
## market news lines and are untouched.
var market_news: StringName = &"shipped"

## Market-wide swings, a study (docs/stalkleheads-tuning.md, "Market-wide
## swings"). Not game numbers: the game has neither.
##
## The tide: one figure for the whole market, added to the industry
## performance every company is valued on, so it reaches every multiple alike
## (15 points = 0.9 turns, about 7% of a price at 12.5x). Each year it is
## `clamp(last * tide_keep + a roll of +/-tide_swing, +/-tide_limit)`, drawn
## from its own generator so no other draw moves. `tide_keep` 1 is a walk: a
## year's move stays, and nothing about next year's can be read from this
## one. Below 1 it fades toward 0, which is a cycle and can be timed.
## `tide_swing` 0 = no tide.
##
## **The game has a tide since decisions.md D387**: a walk of
## `ValuationRules.TIDE_SWING` held within `ValuationRules.TIDE_LIMIT`. These
## are overrides for measuring others: `tide_swing` and `tide_limit` below 0
## (the default) are the game's, and `tide_keep` 1 is the game's walk.
var tide_swing: int = -1
var tide_keep: float = 1.0
var tide_limit: float = -1.0

## The tide's swing and limit in force: the override, or the game's.
func tide_swing_used() -> int:
	if tide_swing < 0:
		return ValuationRules.TIDE_SWING
	return tide_swing


func tide_limit_used() -> float:
	if tide_limit < 0.0:
		return ValuationRules.TIDE_LIMIT
	return tide_limit


## The bond's rate as the tide's face, a study (docs/stalkleheads-tuning.md,
## "The bond's rate as the walk's face"). How many dollars a share the bond's
## coupon moves from its 3 when the tide is at its limit: at 2, a tide at the
## top (every valuation lifted) pays 1 a share and a tide at the bottom pays
## 5, in a straight line between, kept in tenths of a dollar. The coupon a year
## pays is the one the tide stood at when the year's trading was open, so a
## player knows it before buying. **The game does this since decisions.md
## D389**, at 2 (`EarningsMarket.BOND_RATE_SWING_TENTHS`); this is an override
## for measuring other sizes. Below 0 (the default) is the game's; 0 is a
## fixed coupon.
var bond_rate_swing: float = -1.0

## Sentiment's gain (`ValuationRules.SENTIMENT_GAIN`), as a multiple of the
## published 0.02 turns per point of last year's index move. 1 = published.
var sentiment_gain: float = 1.0

## The cheap-stock rules, a study (docs/stalkleheads-market-audit.md, "The
## fixes, measured"). Not game numbers: the game has none of them.
##
## - `news_percent`: a market news line's amount is a percent of its
##   company's price before the year, not dollars. Lines aimed at one company
##   only, which is every line of `market_news` "even".
## - `distress_margin`: the margin DISTRESS pulls a company toward, in
##   percent (`RegimeRules.MARGIN_TARGET`, published 1). Below 0, a company
##   that stays in DISTRESS comes to lose money, and a loss is a price at or
##   below 0: bankruptcy.
## - `fail_below`: a company whose price ends a year above 0 but below this
##   fails. 0 = the published rule, fail at 0.
var news_percent: bool = false

## Two other ways out of the cheap-stock zone, a study
## (docs/stalkleheads-market-audit.md, "Other ways out").
##
## - `distress_years_fail`: a company fails in its Nth year in a row in
##   DISTRESS. 0 = never, the published rule.
## - `reverse_split_below`: a company whose price ends a year above 0 and
##   below this swaps ten shares for one at ten times the price: the mirror
##   of the split above 300. Shares left over are paid for at the old price.
##   0 = never.
var distress_years_fail: int = 0
var reverse_split_below: int = 0

## Two ways to make a failing company's price really reach 0, a study (same
## section). Both act only on a company in DISTRESS, and both grow with the
## number of years in a row it has been there (1 in its first year).
##
## - `distress_drain`: dollars taken off the price for each of those years, on
##   top of what the earnings did. The price is worked out afresh every year,
##   so the drain ends the year the company leaves DISTRESS. 0 = none.
## - `collapse_chance`: the percent chance of failing outright, for each of
##   those years (10 = 10% in the first, 20% in the second). 0 = none.
##
## `distress_loss` is the game's own rule since decisions.md D384
## (`RegimeRules.DISTRESS_LOSS`, `CompanyState.replay_earnings`): what a year
## in DISTRESS costs a company, in dollars of its price, taken as a cut to its
## revenue. Here it is another size to measure, 0 for none; -1 leaves the
## game's. Whispers are worked out on the game's size whatever this says.
## `distress_drain` gave the dollars back the year the company left DISTRESS,
## which made its price jump; kept so that result can be reproduced.
var distress_drain: int = 0
var collapse_chance: int = 0
var distress_loss: int = -1

## Market growth, a study (docs/stalkleheads-market-audit.md, "Market
## growth"). Points added to a company's growth roll: `growth_shift` to every
## roll, whatever the regime; `distress_shift` only to a roll drawn in
## DISTRESS, on top. A roll is a percent of revenue growth before the
## long-match damping and the dividend retention. 0 = the published bands.
var growth_shift: int = 0
var distress_shift: int = 0
var distress_margin: float = 1.0
var fail_below: int = 0

## The index by value was a lever here until the game adopted it
## (decisions.md D383, `EarningsYearResolver.index_move_percent`).

## Price impact (tools/balance/lever_impact.gd), a study, not a game rule: a
## trader's q-th share of one company in one window moves its price against it
## by `2 * impact * q / shares outstanding`, at most `impact_limit`. 0 = none.
var impact: float = 0.0
var impact_limit: float = 0.5

## The players trade only the difference between what they hold and what they
## want, instead of selling everything and buying it back. Always on with
## `impact`, since a full sell-and-rebuy would pay for size it never needed;
## on its own it is the baseline impact is measured against.
var net_trades: bool = false

var _transition: Dictionary[EarningsRegime.Value, Array] = {}


## True when the regime roll is overridden, so the stand-in must roll it here.
func changes_regimes() -> bool:
	return growth_stay >= 0 or ageing >= 0.0


## True when any whisper lever is set, so the WHISPER player hears rounds the
## tool works out itself rather than the game's.
func changes_whispers() -> bool:
	if not whisper_sources.is_empty():
		return true
	if reputation >= 0 or reputation_climb >= 0 or reputation_drop >= 0 or reputation_heard >= 0:
		return true
	if personal_whisper_count >= 0:
		return true
	if not whisper_near.is_empty():
		return true
	return whisper_count >= 0 or not whisper_odds.is_empty() or not squeeze_whispers


## The squeeze chance on `squeeze_chance_curve` for a company `short_percent`
## shorted, rounded down, 0 to 100.
func squeeze_chance_for(short_percent: float) -> int:
	var low: Vector2 = squeeze_chance_curve[0]
	var high: Vector2 = squeeze_chance_curve[1]
	if short_percent <= low.x:
		return clampi(int(low.y), 0, 100)
	if short_percent >= high.x:
		return clampi(int(high.y), 0, 100)
	var along: float = (short_percent - low.x) / (high.x - low.x)
	return clampi(int(low.y + along * (high.y - low.y)), 0, 100)


## The odds table in use: `WhisperRules.ODDS`, or the override.
func whisper_odds_table() -> Dictionary[WhisperRules.Source, Vector2i]:
	if whisper_odds.is_empty() and whisper_near.is_empty():
		return WhisperRules.ODDS
	var table: Dictionary[WhisperRules.Source, Vector2i] = {}
	for index: int in WhisperRules.ALL_SOURCES.size():
		var source: WhisperRules.Source = WhisperRules.ALL_SOURCES[index]
		var true_chance: int = WhisperRules.ODDS[source].x
		if not whisper_odds.is_empty():
			true_chance = clampi(whisper_odds[index], 0, 100)
		var near: int = WhisperRules.ODDS[source].y
		if not whisper_near.is_empty():
			near = whisper_near[index]
		near = clampi(near, 0, 100 - true_chance)
		table[source] = Vector2i(true_chance, near)
	return table


## Whether source reputation moves words (D304).
func reputation_on() -> bool:
	if reputation < 0:
		return SourceReputation.ENABLED
	return reputation == 1


## The climb and drop thresholds in use (D304).
func reputation_climb_at() -> int:
	if reputation_climb < 0:
		return SourceReputation.CLIMB_AT
	return reputation_climb


func reputation_drop_at() -> int:
	if reputation_drop < 0:
		return SourceReputation.DROP_AT
	return reputation_drop


## Whether a source is heard as often as its word now (D304).
func reputation_heard_by_word() -> bool:
	if reputation_heard < 0:
		return SourceReputation.HEARD_BY_WORD
	return reputation_heard == 1


## The source weights in use: `WhisperRules.SOURCE_WEIGHTS`, or the override.
func whisper_source_weights() -> Array[int]:
	if whisper_sources.is_empty():
		return WhisperRules.SOURCE_WEIGHTS
	return whisper_sources


## True when the growth roll is rescaled for the income trade-off.
func changes_retention() -> bool:
	return retention_slope >= 0.0 and retention_slope != 1.0


## The flow clamp for a match of `years`, as a fraction of fair value.
func flow_limit_for(years: int) -> float:
	var base: float = PriceIdentity.FLOW_LIMIT_FRACTION
	if flow_limit >= 0.0:
		base = flow_limit
	if flow_limit_at_99 < 0.0 or years <= 10:
		return base
	var along: float = float(mini(years, 99) - 10) / 89.0
	return base + (flow_limit_at_99 - base) * along


## The growth roll that gives, under the published retention, the growth this
## slope would: `roll * retention(slope) / retention(1)`, rounded, positive
## rolls only (retention applies to positive growth only).
func retained_roll(roll: int, payout_policy_percent: int) -> int:
	if not changes_retention() or roll <= 0:
		return roll
	var gap: float = float(DividendRules.NEUTRAL_POLICY_PERCENT - payout_policy_percent) / 100.0
	var wanted: float = 1.0 + retention_slope * gap
	return roundi(float(roll) * wanted / DividendRules.retention_factor(payout_policy_percent))


## Whether `strategy` borrows in this run.
func borrows(strategy: StringName) -> bool:
	return margin > 1.0 and (margin_who.is_empty() or strategy in margin_who)


## Whether the players trade only the difference (see `net_trades`).
func trades_net() -> bool:
	return net_trades or impact > 0.0


## Kept apart from the market's levers: borrowing changes the players, not the
## year, so `changes_anything` (which the year's stand-in reads) leaves it out.
func changes_margin() -> bool:
	return margin > 1.0


func changes_anything() -> bool:
	if crowd > 0.0 or flow_gain != 1.0 or not pump_self_flow:
		return true
	if impact > 0.0 or net_trades or market_news != &"shipped":
		return true
	if tide_swing >= 0 or tide_keep != 1.0 or tide_limit >= 0.0:
		return true
	if sentiment_gain != 1.0 or bond_rate_swing >= 0.0:
		return true
	if news_percent or distress_margin != 1.0 or fail_below > 0:
		return true
	if distress_drain > 0 or collapse_chance > 0 or distress_loss >= 0:
		return true
	if distress_years_fail > 0 or reverse_split_below > 0:
		return true
	if growth_shift != 0 or distress_shift != 0:
		return true
	if changes_regimes() or not premium.is_empty() or not squeeze:
		return true
	if changes_retention() or flow_limit >= 0.0 or flow_limit_at_99 >= 0.0 or flag_at >= 0.0:
		return true
	if changes_whispers():
		return true
	if not squeeze_chance_curve.is_empty():
		return true
	return squeeze_chance >= 0 or squeeze_size >= 0 or short_target != &"highpe"


## The published premium spread scaled by `factor` (1.0 = today's, 2.5 = the
## first draft's).
static func scaled_premium(factor: float) -> Array[float]:
	var scaled: Array[float] = []
	for regime: EarningsRegime.Value in EarningsRegime.ALL:
		scaled.append(RegimeRules.PREMIUM[regime] * factor)
	return scaled


## The transition matrix in use: the published one, with GROWTH's row rebuilt
## if `growth_stay` is set.
func transition() -> Dictionary[EarningsRegime.Value, Array]:
	if not _transition.is_empty():
		return _transition
	_transition = RegimeRules.TRANSITION.duplicate(true)
	if growth_stay >= 0:
		_transition[EarningsRegime.Value.GROWTH] = growth_row(growth_stay)
	return _transition


## GROWTH's row with its stay chance set to `stay`. The other four columns share
## `100 - stay` in proportion to the published row (19 : 28 : 8 : 3 since D151;
## the sweep that chose it used the earlier 14 : 20 : 6 : 2), by largest
## remainder (ties to the better regime, the left-hand column).
static func growth_row(stay: int) -> Array[int]:
	var published: Array = RegimeRules.TRANSITION[EarningsRegime.Value.GROWTH]
	var others_total: int = 0
	for index: int in range(1, 5):
		others_total += int(published[index])
	var share: int = 100 - stay
	var row: Array[int] = [stay, 0, 0, 0, 0]
	var remainders: Array[Array] = []
	var given: int = 0
	for index: int in range(1, 5):
		# Integer arithmetic, so a tie is a real tie and not float noise.
		var scaled: int = share * int(published[index])
		row[index] = scaled / others_total
		given += row[index]
		remainders.append([scaled % others_total, index])
	remainders.sort_custom(_bigger_remainder_first)
	for spare: int in share - given:
		row[int(remainders[spare][1])] += 1
	return row


## The regime a roll lands on, as `RegimeRules.regime_for_roll` but with this
## matrix and ageing. Recovery from DISTRESS and the quality bias are the real ones.
func regime_for_roll(
	current: EarningsRegime.Value,
	roll: int,
	quality: int,
	years_in_regime: int,
) -> EarningsRegime.Value:
	var shift: float = RegimeRules.age_shift(current, years_in_regime)
	if ageing >= 0.0 and (current == EarningsRegime.Value.GROWTH or current == EarningsRegime.Value.SLOWING):
		shift = float(years_in_regime) * ageing
	var adjusted: float = float(roll) - RegimeRules.quality_bias(quality) + shift
	adjusted = clampf(adjusted, 1.0, 100.0)
	var row: Array = transition()[current]
	var running: float = 0.0
	for index: int in row.size():
		running += float(row[index])
		if adjusted <= running:
			return EarningsRegime.ALL[index]
	return EarningsRegime.Value.DISTRESS


## The industry performance to hand `reprice` so its multiple uses this premium:
## standing is `performance * STANDING_GAIN`, so shifting performance by
## `(override - published) / STANDING_GAIN` adds exactly the premium difference.
## The multiple's clamp sees the same sum, so it clamps identically. The
## company's `industry_standing` readout is off by the difference, which the
## tool never reads.
func valuation_performance(regime: EarningsRegime.Value, performance: float) -> float:
	if premium.is_empty():
		return performance
	var extra: float = premium[EarningsRegime.ALL.find(regime)] - RegimeRules.PREMIUM[regime]
	return performance + extra / IndustryState.STANDING_GAIN


## One line naming the overrides, for the report.
func describe() -> String:
	var parts: PackedStringArray = []
	if changes_margin():
		var who: String = "everyone"
		if not margin_who.is_empty():
			who = ",".join(PackedStringArray(margin_who))
		parts.append("margin %.2fx at %.1f%% for %s, call below %.0f%%, cleared at %.0f%%" % [
			margin, margin_rate * 100.0, who, margin_call * 100.0, margin_clear * 100.0,
		])
	if not changes_anything():
		if parts.is_empty():
			return "published values"
		return ", ".join(parts)
	if not premium.is_empty():
		var numbers: PackedStringArray = []
		for value: float in premium:
			numbers.append("%.2f" % value)
		parts.append("premium %s" % "/".join(numbers))
	if growth_stay >= 0:
		parts.append("GROWTH row %s" % [growth_row(growth_stay)])
	if ageing >= 0.0:
		parts.append("ageing %.0f" % ageing)
	if not squeeze:
		parts.append("no short squeeze")
	if squeeze_chance >= 0:
		parts.append("squeeze chance %d%%" % squeeze_chance)
	if not squeeze_chance_curve.is_empty():
		parts.append("squeeze chance %s" % [squeeze_chance_curve])
	if squeeze_size >= 0:
		parts.append("squeeze %d%% a point" % squeeze_size)
	if short_target != &"highpe":
		parts.append("SHORT target %s" % short_target)
	if retention_slope >= 0.0:
		parts.append("retention slope %.2f" % retention_slope)
	if flow_limit >= 0.0:
		parts.append("flow clamp %.3f" % flow_limit)
	if flow_gain != 1.0:
		parts.append("flow gain x%.2f" % flow_gain)
	if not pump_self_flow:
		parts.append("PUMP's own trades never priced")
	if market_news != &"shipped":
		parts.append("market news %s" % market_news)
	if tide_swing >= 0 or tide_keep != 1.0 or tide_limit >= 0.0:
		parts.append("tide +/-%d a year, keeps %.2f, limit %.0f" % [tide_swing_used(), tide_keep, tide_limit_used()])
	if bond_rate_swing >= 0.0:
		parts.append("bond coupon 3 +/-%.1f with the tide" % bond_rate_swing)
	if sentiment_gain != 1.0:
		parts.append("sentiment gain x%.1f" % sentiment_gain)
	if news_percent:
		parts.append("market news in percent")
	if distress_margin != 1.0:
		parts.append("DISTRESS margin target %.0f%%" % distress_margin)
	if fail_below > 0:
		parts.append("fails below %d" % fail_below)
	if distress_years_fail > 0:
		parts.append("fails in DISTRESS year %d" % distress_years_fail)
	if distress_drain > 0:
		parts.append("DISTRESS drains %d a year" % distress_drain)
	if distress_loss >= 0:
		parts.append("a DISTRESS year costs %d" % distress_loss)
	if collapse_chance > 0:
		parts.append("DISTRESS collapse chance %d%% a year" % collapse_chance)
	if reverse_split_below > 0:
		parts.append("reverse split below %d" % reverse_split_below)
	if growth_shift != 0:
		parts.append("growth rolls %+d" % growth_shift)
	if distress_shift != 0:
		parts.append("DISTRESS growth rolls %+d" % distress_shift)
	if impact > 0.0:
		parts.append("price impact %.3f, at most %.2f a share" % [impact, impact_limit])
	if trades_net():
		parts.append("players trade only the difference")
	if crowd > 0.0 and crowd_shorts:
		parts.append("crowd shorts count in short interest")
	if crowd > 0.0:
		parts.append("crowd %.1fx desk, picks %d, hedge %.2f, speed %.2f, switch %.2f, memory %d, handout %s" % [
			crowd, crowd_picks, crowd_hedge, crowd_speed, crowd_switch, crowd_memory, crowd_handout,
		])
	if flow_limit_at_99 >= 0.0:
		parts.append("flow clamp %.3f at 99 years" % flow_limit_at_99)
	if flag_at >= 0.0:
		parts.append("flag at %.1f%%" % flag_at)
	if whisper_count >= 0:
		parts.append("%d whispers a round" % whisper_count)
	if not whisper_odds.is_empty():
		parts.append("whisper odds %s" % [whisper_odds])
	if not squeeze_whispers:
		parts.append("no squeeze whispers")
	if not whisper_sources.is_empty():
		parts.append("whisper sources %s" % [whisper_sources])
	if reputation >= 0:
		parts.append("reputation %s" % ("on" if reputation == 1 else "off"))
	if reputation_climb >= 0 or reputation_drop >= 0:
		parts.append("reputation climb %d, drop %d" % [reputation_climb_at(), reputation_drop_at()])
	if reputation_heard >= 0:
		parts.append("heard by %s" % ("word" if reputation_heard == 1 else "person"))
	return ", ".join(parts)


static func _bigger_remainder_first(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] > b[0]
	return a[1] < b[1]
