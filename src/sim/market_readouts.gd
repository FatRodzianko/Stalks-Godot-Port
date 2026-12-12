class_name MarketReadouts
extends RefCounted
## Every figure the StalkleHeads screens show that is not stored anywhere:
## P/E, industry averages, market share, the desk by strategy, short interest,
## a company's year-by-year record. See docs/stalkleheads-design.md §7 and
## decisions.md D179.
##
## **Why these live in `sim` and not in the screens.** CLAUDE.md forbids a node
## computing a game rule inline, and design §9.1 says derived figures are
## recomputed by whoever shows them from the inputs that travelled. Both point
## here: one pure function per readout, called by the host's screen and a
## client's screen alike, and testable with no screen at all.
##
## **Nothing here changes anything.** Every function reads a `GameState` (and
## its `market` and `history`) and returns a number or a list. None draws from
## an RNG, none writes. A ratio is a float, as every ratio in this mode is
## (decisions.md D130); a money figure is an `int`.
##
## Pure: static functions only, no state, no nodes.


## Where a company stands with the squeeze: SQUEEZED while a squeeze is in its
## price, FLAGGED when it could be squeezed this year, else NONE (D213).
enum ShortStatus { NONE, FLAGGED, SQUEEZED }


## How a figure that does not exist is reported: a P/E with no earnings, an
## average of nothing. The screens print it as "--".
const NONE: float = NAN


# ------------------------------------------------------------ one company

## Price over earnings per share. `NONE` when earnings are zero or negative,
## because a P/E of a loss-maker is not a smaller or larger number, it is not
## a number at all - and a negative one would sort as the cheapest company on
## the board.
static func price_earnings(price: int, earnings_per_share: float) -> float:
	if earnings_per_share <= 0.0 or price <= 0:
		return NONE
	return float(price) / earnings_per_share


## A company's P/E on its posted board price.
static func company_pe(state: GameState, company: CompanyState) -> float:
	var row: StalkState = state.stalk_by_id(company.id)
	if row == null or row.is_bankrupt:
		return NONE
	return price_earnings(row.price, company.earnings_per_share())


## The dividend per share a board row shows, in tenths of a dollar: what it
## paid in the latest year, or what it would pay on its year-0 figures before
## any year has run. The bond is the exception: it shows what it **will** pay
## for the year now open, which is known (D389). 0 for a bankrupt row.
## `dividend_text` writes it.
static func dividend_shown(state: GameState, stalk_id: StringName) -> int:
	var row: StalkState = state.stalk_by_id(stalk_id)
	if row == null or row.is_bankrupt:
		return 0
	if row.is_price_static() and state.market != null:
		return EarningsMarket.bond_coupon_tenths_at(row.definition, state.market.tide)
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	if latest != null and latest.dividend_tenths.has(stalk_id):
		return latest.dividend_tenths[stalk_id]
	var market: EarningsMarket = state.market
	var company: CompanyState = market.company_by_id(stalk_id)
	if company != null:
		return company.dividend_tenths()
	if row.is_price_static():
		return EarningsMarket.bond_coupon_tenths(row.definition)
	return _average_company_dividend(state)


## Its earnings yield on the posted price, in percent: EPS over price. `NONE`
## for a company with no price.
static func earnings_yield_percent(state: GameState, company: CompanyState) -> float:
	var row: StalkState = state.stalk_by_id(company.id)
	if row == null or row.price <= 0:
		return NONE
	return company.earnings_per_share() * 100.0 / float(row.price)


## A company's revenue as a percent of its industry's living members' total
## (design §7.4). A derived figure, not a simulated one. `NONE` for a failed
## company or an industry with no revenue.
static func market_share_percent(state: GameState, company: CompanyState) -> float:
	if _is_failed(state, company):
		return NONE
	var total: float = industry_revenue(state, company.profile.industry)
	if total <= 0.0:
		return NONE
	return company.revenue * 100.0 / total


## A company's share of its industry's revenue at the end of `year`, among
## the members alive then. `NONE` when it had failed or there was no revenue.
static func market_share_in_year(state: GameState, company_id: StringName, year: int) -> float:
	var company: CompanyState = company_in_year(state, company_id, year)
	if company == null or company.price <= 0:
		return NONE
	var total: float = 0.0
	for member: CompanyState in industry_members(state, company.profile.industry):
		var then: CompanyState = company_in_year(state, member.id, year)
		if then != null and then.price > 0:
			total += maxf(then.revenue, 0.0)
	if total <= 0.0:
		return NONE
	return maxf(company.revenue, 0.0) * 100.0 / total


## How many points of its industry's revenue a company gained or lost this
## year. `NONE` before year 1 or when either year has no share.
static func market_share_change(state: GameState, company: CompanyState) -> float:
	if state.year <= 0:
		return NONE
	var now: float = market_share_percent(state, company)
	var before: float = market_share_in_year(state, company.id, state.year - 1)
	if is_nan(now) or is_nan(before):
		return NONE
	return now - before


## Revenue less profit: what the Company tab's "expenses" line shows.
static func expenses(company: CompanyState) -> float:
	return company.revenue - company.profit


## The company as it stood at the end of `year`: year 0 is its profile's
## opening figures, every later year is that year's record
## (`EarningsYearResult.companies_after`). Null for a year that has not
## happened.
static func company_in_year(state: GameState, company_id: StringName, year: int) -> CompanyState:
	var company: CompanyState = state.market.company_by_id(company_id)
	if company == null:
		return null
	if year == 0:
		return CompanyState.new(company.profile)
	var result: EarningsYearResult = result_for_year(state, year)
	if result == null:
		return null
	return result.companies_after.get(company_id, null)


## The latest `count` years of a company's record, oldest first, as many as
## exist. Includes year 0, so a match in year 2 has three.
##
## `until_year` ends the record at an earlier year than the one now open: a
## failed company's stops at the year it failed (`failed_in_year`).
static func company_history(
	state: GameState, company_id: StringName, count: int, until_year: int = -1,
) -> Array[CompanyState]:
	var series: Array[CompanyState] = []
	var last: int = state.year if until_year < 0 else until_year
	var first: int = maxi(0, last - count + 1)
	for year: int in range(first, last + 1):
		var record: CompanyState = company_in_year(state, company_id, year)
		if record != null:
			series.append(record)
	return series


## A per-share figure from a year when the company had `shares_then` shares,
## restated on today's `shares_now`: what it would read had every split since
## already happened. A split doubles the shares and halves the price, so an
## unadjusted chart would show a split as a crash. Charts adjust, as real price
## charts do; the earnings table does not, and marks the split instead
## (decisions.md D188).
static func per_share_adjusted(value: float, shares_then: int, shares_now: int) -> float:
	if shares_now <= 0 or is_nan(value):
		return value
	return value * float(shares_then) / float(shares_now)


## The dividend per share a company paid in `year`, in tenths of a dollar.
## Year 0 paid none.
static func dividend_in(state: GameState, company_id: StringName, year: int) -> int:
	var result: EarningsYearResult = result_for_year(state, year)
	if result == null:
		return 0
	return result.dividend_tenths.get(company_id, 0)


## The mean P/E of an industry's companies at the end of `year`, on that
## year's prices and earnings; companies with no earnings or no price are left
## out. `NONE` if none count. `industry_average_pe` is this for the latest year,
## on the board's posted prices.
static func industry_average_pe_in(state: GameState, industry_id: StringName, year: int) -> float:
	var total: float = 0.0
	var counted: int = 0
	for company: CompanyState in state.market.companies:
		if company.profile.industry != industry_id:
			continue
		var record: CompanyState = company_in_year(state, company.id, year)
		if record == null:
			continue
		var pe: float = price_earnings(record.price, record.earnings_per_share())
		if is_nan(pe):
			continue
		total += pe
		counted += 1
	if counted == 0:
		return NONE
	return total / float(counted)


## The year numbers `company_history` covers, in the same order.
static func history_years(state: GameState, count: int, until_year: int = -1) -> Array[int]:
	var years: Array[int] = []
	var last: int = state.year if until_year < 0 else until_year
	for year: int in range(maxi(0, last - count + 1), last + 1):
		years.append(year)
	return years


## The year a company failed in, or -1 if it has not (D405). A failed
## company's page stops at this year.
static func failed_in_year(state: GameState, company_id: StringName) -> int:
	for result: YearResult in state.history:
		if result.bankrupt_ids().has(company_id):
			return result.year
	return -1


## "SLOWING, 2nd year": the regime and how long it has held, counting the year
## it was entered as the first (`years_in_regime` is 0 then, D131). Design §7.5
## and §14 q8: the regime is named on screen. Empty for a failed company.
static func regime_caption(state: GameState, company: CompanyState) -> String:
	if _is_failed(state, company):
		return ""
	return "%s, %s year" % [
		EarningsRegime.name_of(company.regime), ordinal(company.years_in_regime + 1),
	]


## 1st, 2nd, 3rd, 4th ... 11th, 12th, 13th, 21st.
static func ordinal(value: int) -> String:
	var suffix: String = "th"
	var tens: int = value % 100
	if tens < 11 or tens > 13:
		match value % 10:
			1:
				suffix = "st"
			2:
				suffix = "nd"
			3:
				suffix = "rd"
	return "%d%s" % [value, suffix]


# ------------------------------------------------------------- industries

## Every company in an industry, failed ones too, in board (id) order - what
## the board lists under the industry's header.
static func industry_members(state: GameState, industry_id: StringName) -> Array[CompanyState]:
	var members: Array[CompanyState] = []
	for company: CompanyState in state.market.companies:
		if company.profile.industry == industry_id:
			members.append(company)
	return members


## The living companies in an industry, in board (id) order.
static func living_members(state: GameState, industry_id: StringName) -> Array[CompanyState]:
	var members: Array[CompanyState] = []
	for company: CompanyState in industry_members(state, industry_id):
		if not _is_failed(state, company):
			members.append(company)
	return members


## The mean P/E of an industry's living members that have earnings. The number
## a member's P/E is compared with, printed on the industry's header row (design
## §7.2: "the industry header row is how the P/E comparison becomes free").
## `NONE` when no member has a P/E.
static func industry_average_pe(state: GameState, industry_id: StringName) -> float:
	return _mean_pe(state, living_members(state, industry_id))


## A move from `before` to `after` as a percentage of `before`: a price's
## year-on-year change. `NONE` from nothing.
static func percent_change(before: int, after: int) -> float:
	if before <= 0:
		return NONE
	return (after - before) * 100.0 / float(before)


## How far a holding of `stalk_id` moved in the last year, as a percentage:
## the latest year's price before against its price after. A split year
## compares two shares after against one before, since the split doubled every
## holding (`YearResolver`, `EarningsYearResolver`), so it is the holding's
## value that moved, not the halved price. `NONE` before the first year ends
## or for a stalk the year did not price. Both games: the HOLDINGS tooltip
## (decisions.md D310).
static func year_move_percent(state: GameState, stalk_id: StringName) -> float:
	var latest: YearResult = state.latest_result()
	if latest == null:
		return NONE
	var change: StalkYearChange = latest.change_for(stalk_id)
	if change == null:
		return NONE
	var after: int = change.price_after
	if change.did_split:
		after *= 2
	return percent_change(change.price_before, after)


## The mean P/E of every living company with earnings: the market P/E.
static func market_pe(state: GameState) -> float:
	var alive: Array[CompanyState] = []
	for company: CompanyState in state.market.companies:
		if not _is_failed(state, company):
			alive.append(company)
	return _mean_pe(state, alive)


static func industry_revenue(state: GameState, industry_id: StringName) -> float:
	var total: float = 0.0
	for company: CompanyState in living_members(state, industry_id):
		total += maxf(company.revenue, 0.0)
	return total


## An industry's revenue as a percent of every living company's.
static func industry_revenue_share_percent(state: GameState, industry_id: StringName) -> float:
	var all: float = 0.0
	for industry: IndustryState in state.market.industries:
		all += industry_revenue(state, industry.id)
	if all <= 0.0:
		return NONE
	return industry_revenue(state, industry_id) * 100.0 / all


## An industry's performance in `year`, in percent. 0 for year 0 or a year not
## played.
static func industry_performance_in(state: GameState, industry_id: StringName, year: int) -> float:
	var result: EarningsYearResult = result_for_year(state, year)
	if result == null:
		return 0.0
	return result.industry_performance.get(industry_id, 0.0)


## The industry's performance compounded over the latest `years` years, in
## percent: `prod(1 + p/100) - 1`. Over fewer years when fewer have run.
static func industry_compound_percent(state: GameState, industry_id: StringName, years: int) -> float:
	var factor: float = 1.0
	for year: int in range(maxi(1, state.year - years + 1), state.year + 1):
		factor *= (100.0 + industry_performance_in(state, industry_id, year)) / 100.0
	return (factor - 1.0) * 100.0


# ---------------------------------------------------------------- the market

## My Mutuals and Me Inc.'s level at the end of each year from 0 to now,
## unrounded and after any split of the fund that year. Year 0 is the fund
## row's starting price. **Not the market index**: this halves when the fund
## splits. For the index use `market_index_levels` (D410).
static func fund_levels(state: GameState) -> Array[float]:
	var levels: Array[float] = []
	var row: StalkState = state.stalk_by_id(EarningsMarket.INDEX_ID)
	if row == null:
		return levels
	levels.append(float(row.definition.starting_price))
	for year: int in range(1, state.year + 1):
		var result: EarningsYearResult = result_for_year(state, year)
		if result != null:
			levels.append(result.fund_level_after)
	return levels


## (D409) The fund's price at the end of each year from 0 to now, restated
## for every split of its own since: a year before a split reads half, as a
## company's chart does (`per_share_adjusted`, D188), so a split is not drawn
## as a fall. The latest year is the board's price.
static func fund_prices_adjusted(state: GameState) -> Array[float]:
	var board: Array[int] = fund_prices(state)
	var prices: Array[float] = []
	prices.resize(board.size())
	var divide_by: float = 1.0
	for year: int in range(board.size() - 1, -1, -1):
		prices[year] = float(board[year]) / divide_by
		if fund_split_in(state, year):
			divide_by *= 2.0
	return prices


## (D410) **The market index** at the end of each year from 0 to now,
## unrounded. The index never splits: it is the fund's level with every split
## of the fund up to that year put back (times 2 for each), which is exactly
## the number a level that was never halved would hold. The last entry is the
## index now. Anything that means "the market as one number" reads this, not
## `fund_levels` and not `EarningsMarket.fund_level`.
static func market_index_levels(state: GameState) -> Array[float]:
	var levels: Array[float] = fund_levels(state)
	var times: float = 1.0
	for year: int in levels.size():
		if fund_split_in(state, year):
			times *= 2.0
		levels[year] *= times
	return levels


## (D409) The fund's price on the board at the end of each year from 0 to now:
## what it could be bought for. Not `int()` of `fund_levels`: a split halves
## the price rounding up while the level is halved exactly, so the two can
## differ by a dollar in a split year (337 becomes 169 on the board, 168.5 as
## a level).
static func fund_prices(state: GameState) -> Array[int]:
	var prices: Array[int] = []
	var row: StalkState = state.stalk_by_id(EarningsMarket.INDEX_ID)
	if row == null:
		return prices
	prices.append(row.definition.starting_price)
	for year: int in range(1, state.year + 1):
		var result: EarningsYearResult = result_for_year(state, year)
		if result == null:
			continue
		var change: StalkYearChange = result.change_for(EarningsMarket.INDEX_ID)
		prices.append(prices[prices.size() - 1] if change == null else change.price_after)
	return prices


## (D409) Whether the fund's price split in `year`.
static func fund_split_in(state: GameState, year: int) -> bool:
	var result: EarningsYearResult = result_for_year(state, year)
	if result == null:
		return false
	var change: StalkYearChange = result.change_for(EarningsMarket.INDEX_ID)
	return change != null and change.did_split


## (D409) The fund's price as `year` ended, before any split that year: what
## its move is measured to. A company's ledger shows the same (280 -> 325 in
## a year the board then halves to 163).
static func fund_price_before_split(state: GameState, year: int) -> int:
	var result: EarningsYearResult = result_for_year(state, year)
	if result == null:
		return 0
	var change: StalkYearChange = result.change_for(EarningsMarket.INDEX_ID)
	if change == null:
		return 0
	if change.did_split:
		return change.price_before + change.base_delta
	return change.price_after


## What the index fund is made of now (D406): every living company and its
## share of the fund in percent, the largest first, `[[company_id, percent],
## ...]`. A company's share is its value, price times shares, out of every
## living company's: the weights `EarningsYearResolver.index_move_percent`
## moves the index by. Companies of equal share keep the match's order.
static func fund_holdings(state: GameState) -> Array[Array]:
	var rows: Array[Array] = []
	if state.market == null:
		return rows
	var total: float = 0.0
	for company: CompanyState in state.market.companies:
		if not _is_failed(state, company):
			total += float(company.price) * float(company.shares_outstanding)
	if total <= 0.0:
		return rows
	for company: CompanyState in state.market.companies:
		if not _is_failed(state, company):
			rows.append([company.id, float(company.price) * float(company.shares_outstanding) * 100.0 / total])
	rows.sort_custom(_larger_share_first)
	return rows


static func _larger_share_first(a: Array, b: Array) -> bool:
	return a[1] > b[1]


## How many living companies rose and how many there were, this year: the
## market's breadth. `Vector2i(rose, of)`. Both 0 before year 1.
static func breadth(state: GameState) -> Vector2i:
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	if latest == null:
		return Vector2i.ZERO
	var rose: int = 0
	var counted: int = 0
	for company_id: StringName in latest.ledgers:
		var ledger: PriceLedger = latest.ledgers[company_id]
		counted += 1
		if ledger.price_after > ledger.price_before:
			rose += 1
	return Vector2i(rose, counted)


## How many of the latest `count` years were bull years, and how many years
## that was. `Vector2i(bull, of)`.
static func bull_years(state: GameState, count: int) -> Vector2i:
	var bull: int = 0
	var counted: int = 0
	for year: int in range(maxi(1, state.year - count + 1), state.year + 1):
		var result: YearResult = result_for_year(state, year)
		if result == null:
			continue
		counted += 1
		if result.mood == MarketMood.Value.BULL:
			bull += 1
	return Vector2i(bull, counted)


## The market P/E as it stood at the end of `year`, from that year's record of
## every company: what `market_pe` gave then. `NONE` for a year with no
## record. For the Market tab's change on the year.
static func market_pe_in_year(state: GameState, year: int) -> float:
	var total: float = 0.0
	var counted: int = 0
	for company: CompanyState in state.market.companies:
		var then: CompanyState = company_in_year(state, company.id, year)
		if then == null or then.price <= 0:
			continue
		var pe: float = price_earnings(then.price, then.earnings_per_share())
		if is_nan(pe):
			continue
		total += pe
		counted += 1
	if counted == 0:
		return NONE
	return total / float(counted)


## How far the market P/E moved in the latest year. 0 before year 1, or when
## either year has none.
static func market_pe_change(state: GameState) -> float:
	if state.year < 1:
		return 0.0
	var now: float = market_pe(state)
	var before: float = market_pe_in_year(state, state.year - 1)
	if is_nan(now) or is_nan(before):
		return 0.0
	return now - before


## What the bond paid a share in the latest year, in tenths of a dollar: the
## rate that was shown before that year. Its authored coupon before year 1.
static func bond_rate_before_tenths(state: GameState) -> int:
	var bond: StalkState = state.stalk_by_id(EarningsMarket.BOND_ID)
	if bond == null:
		return 0
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	if latest == null or not latest.dividend_tenths.has(EarningsMarket.BOND_ID):
		return EarningsMarket.bond_coupon_tenths(bond.definition)
	return latest.dividend_tenths[EarningsMarket.BOND_ID]


## How far the bond's rate for the year now open stands from the rate the
## latest year paid, in tenths of a dollar (D389). 0 before year 1.
static func bond_rate_change_tenths(state: GameState) -> int:
	return dividend_shown(state, EarningsMarket.BOND_ID) - bond_rate_before_tenths(state)


## The rate the bond paid in `year`, in percent of its price. 0 for year 0,
## which paid nothing, and without a bond.
static func bond_rate_percent_in(state: GameState, year: int) -> float:
	var bond: StalkState = state.stalk_by_id(EarningsMarket.BOND_ID)
	if bond == null or bond.definition.starting_price <= 0:
		return 0.0
	var paid: float = float(dividend_in(state, EarningsMarket.BOND_ID, year)) / float(DividendRules.TENTHS)
	return paid * 100.0 / float(bond.definition.starting_price)


## The bond's yield for the year now open, the risk-free rate (design §3.8,
## D389). `NONE` without a bond.
static func risk_free_percent(state: GameState) -> float:
	var bond: StalkState = state.stalk_by_id(EarningsMarket.BOND_ID)
	if bond == null:
		return NONE
	return EarningsMarket.risk_free_yield_percent_at(bond.definition, state.market.tide)


# ------------------------------------------------------------------ the desk

## Each strategy's return on the match so far, in percent: what its traders are
## worth at the posted prices over what they started with, less one. The
## Exchange tab's "value +61%" (design §7.2). Keyed by strategy, every strategy
## that has a trader.
static func desk_returns(state: GameState) -> Dictionary[NpcStrategy.Value, float]:
	var worth: Dictionary[NpcStrategy.Value, int] = {}
	var started: Dictionary[NpcStrategy.Value, int] = {}
	for trader: NpcTraderState in state.market.desk.traders:
		worth[trader.strategy] = worth.get(trader.strategy, 0) + trader.worth(state)
		started[trader.strategy] = started.get(trader.strategy, 0) + trader.definition.starting_cash
	var returns: Dictionary[NpcStrategy.Value, float] = {}
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		if not started.has(strategy):
			continue
		if started[strategy] <= 0:
			returns[strategy] = 0.0
		else:
			returns[strategy] = float(worth[strategy] - started[strategy]) * 100.0 / float(started[strategy])
	return returns


## The strategies, best return first, ties in the design's order.
static func strategies_by_return(state: GameState) -> Array[NpcStrategy.Value]:
	var returns: Dictionary[NpcStrategy.Value, float] = desk_returns(state)
	var ordered: Array[NpcStrategy.Value] = []
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		if returns.has(strategy):
			ordered.append(strategy)
	ordered.sort_custom(_by_return.bind(returns))
	return ordered


## Every living company somebody is short, most shorted first, with the shares
## short: `[[company_id, shares], ...]`. Short interest is the one piece of the
## desk the squeeze needs a player to have seen (design §5.3, §7.2).
static func short_interest(state: GameState) -> Array[Array]:
	var rows: Array[Array] = []
	for company: CompanyState in state.market.companies:
		if _is_failed(state, company):
			continue
		var shares: int = state.market.desk.short_interest(company.id)
		if shares > 0:
			rows.append([company.id, shares])
	rows.sort_custom(_by_shares_then_id)
	return rows


## A company's short interest as a percent of its shares outstanding (D213).
static func short_interest_percent(state: GameState, company_id: StringName) -> float:
	var company: CompanyState = state.market.company_by_id(company_id)
	if company == null:
		return 0.0
	return ShortInterestRules.percent_of(state.market.desk.short_interest(company_id), company.shares_outstanding)


static func short_status(state: GameState, company_id: StringName) -> ShortStatus:
	var company: CompanyState = state.market.company_by_id(company_id)
	if company == null:
		return ShortStatus.NONE
	if company.in_squeeze():
		return ShortStatus.SQUEEZED
	if state.market.desk.flagged_companies(state).has(company_id):
		return ShortStatus.FLAGGED
	return ShortStatus.NONE


## What the desk did about one company last year, trader by trader, in the
## order they acted: `[[trader_id, situation, shares held, shares short], ...]`.
## Only traders whose pick was this company. The Company tab names them (§14
## q11). Empty before the desk has acted.
static func desk_activity(state: GameState, company_id: StringName) -> Array[Array]:
	var rows: Array[Array] = []
	var latest: EarningsYearResult = state.latest_result() as EarningsYearResult
	if latest == null or latest.desk == null:
		return rows
	for trader_id: StringName in latest.desk.trader_ids:
		if latest.desk.targets.get(trader_id, &"") != company_id:
			continue
		var trader: NpcTraderState = state.market.desk.trader_by_id(trader_id)
		if trader == null:
			continue
		rows.append([
			trader_id,
			latest.desk.actions.get(trader_id, NpcTraderDefinition.Situation.HELD),
			trader.shares_of(company_id),
			trader.short_of(company_id),
		])
	return rows


## What an NPC trader holds of a company, for the Company tab's NOW column:
## "short 239" when it is short, the share count when it holds shares, "-" for
## neither.
static func position_caption(shares: int, short_shares: int) -> String:
	if short_shares > 0:
		return "short %d" % short_shares
	if shares > 0:
		return str(shares)
	return "-"


## How many of the desk's traders hold `company_id` or are short it now: the
## company list's NPC column.
static func npc_holder_count(state: GameState, company_id: StringName) -> int:
	if state.market == null or state.market.desk == null:
		return 0
	var count: int = 0
	for trader: NpcTraderState in state.market.desk.traders:
		if trader.shares_of(company_id) > 0 or trader.short_of(company_id) > 0:
			count += 1
	return count


## A situation as one lower-case word, for a line about what a trader did to
## its target. A switch bought the target and a covered-and-shorted shorted it,
## so they read as "bought" and "shorted" here (D258).
static func situation_word(situation: NpcTraderDefinition.Situation) -> String:
	match situation:
		NpcTraderDefinition.Situation.BOUGHT, NpcTraderDefinition.Situation.SWITCHED:
			return "bought"
		NpcTraderDefinition.Situation.SOLD:
			return "sold"
		NpcTraderDefinition.Situation.SHORTED, NpcTraderDefinition.Situation.COVERED_AND_SHORTED:
			return "shorted"
		NpcTraderDefinition.Situation.COVERED:
			return "covered"
	return "held"


# ------------------------------------------------------------------ helpers

## The result of `year`, or null for year 0 and years not yet played. The
## history is in year order from year 1, so this is a direct index, checked.
static func result_for_year(state: GameState, year: int) -> EarningsYearResult:
	var index: int = year - 1
	if index < 0 or index >= state.history.size():
		return null
	var result: EarningsYearResult = state.history[index] as EarningsYearResult
	if result != null and result.year == year:
		return result
	for candidate: YearResult in state.history:
		if candidate.year == year:
			return candidate as EarningsYearResult
	return null


static func _is_failed(state: GameState, company: CompanyState) -> bool:
	var row: StalkState = state.stalk_by_id(company.id)
	return row == null or row.is_bankrupt


static func _mean_pe(state: GameState, companies: Array[CompanyState]) -> float:
	var total: float = 0.0
	var counted: int = 0
	for company: CompanyState in companies:
		var pe: float = company_pe(state, company)
		if is_nan(pe):
			continue
		total += pe
		counted += 1
	if counted == 0:
		return NONE
	return total / float(counted)


static func _average_company_dividend(state: GameState) -> int:
	var total: int = 0
	var counted: int = 0
	for company: CompanyState in state.market.companies:
		if _is_failed(state, company):
			continue
		total += company.dividend_tenths()
		counted += 1
	if counted == 0:
		return 0
	@warning_ignore("integer_division")
	return total / counted


static func _by_return(
	a: NpcStrategy.Value,
	b: NpcStrategy.Value,
	returns: Dictionary[NpcStrategy.Value, float],
) -> bool:
	if returns[a] != returns[b]:
		return returns[a] > returns[b]
	return NpcStrategy.ALL.find(a) < NpcStrategy.ALL.find(b)


static func _by_shares_then_id(a: Array, b: Array) -> bool:
	if a[1] != b[1]:
		return a[1] > b[1]
	return String(a[0]) < String(b[0])
