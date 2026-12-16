extends RefCounted
## One seeded StalkleHeads match played by the strategy players of
## docs/stalkleheads-design.md §2.1, for the balance tool and its GUT smoke
## test. **The market is the game's own**: a `GameState` built by
## `EarningsMarket.new_game_state`, advanced by `EarningsYearResolver` (through
## `lever_year.gd`, which only adds the sweep's levers). Each strategy is a real
## `PlayerState`, so dividends, splits, bankruptcies and net worth are the
## pipeline's, not this file's.
##
## Each strategy starts with the default starting cash. At the start of every
## year it sells everything and splits its cash equally across its targets, at
## last year's closing prices (HOLD trades in year 1 only). That is the probe's
## trading loop (Appendix A): it rebalances completely at no cost, which no real
## player does and which exaggerates every edge. It moves shares and cash
## directly rather than through `TradeRules`, because year 0 is closed to
## trading and the probe trades before year 1.
##
## Two random streams (decisions.md D145): the market draws from one seeded with
## the match seed, and only RANDOM draws from the other, so choosing which
## strategies to run never changes the market they are measured on - unless the
## players' own trades feed the flow term (`FLOW_ALL`), when the players are part
## of the market, as they are in the game.
##
## **The NPC desk is the game's own** (since S4): `EarningsMarket.desk`, acting at
## the end of every year advance. FOLLOW reads it.
##
## **Borrowing on margin is the tool's own** (phase M0 of
## docs/margin-trading-study.md), switched on by `Levers.margin` above 1. The
## game has no margin account yet, so what is owed is kept here, not on
## `PlayerState`, and subtracted from net worth at the end. A borrowing strategy
## re-borrows to its leverage every time it rebalances, which always clears a
## call; HOLD, which never trades after year 1, is the one a call can catch, and
## is sold for at the next year's start. The rules are study §5 (b): interest at
## year end, then a call below `margin_call` of holdings, a forced sale back to
## `margin_clear`, and a player at 0 equity or below wiped out.


const LeverCrowd := preload("res://tools/balance/lever_crowd.gd")
const LeverDesk := preload("res://tools/balance/lever_desk.gd")
const LeverImpact := preload("res://tools/balance/lever_impact.gd")
const LeverYear := preload("res://tools/balance/lever_year.gd")
const Levers := preload("res://tools/balance/levers.gd")

## Every strategy, in the order the report prints them, which is the probe's.
const ALL_STRATEGIES: Array[StringName] = [
	&"HOLD", &"LOWPE", &"HIGHPE", &"TREND", &"MOMENTUM",
	&"CONTRARIAN", &"INCOME", &"FOLLOW", &"RANDOM", &"BOND",
]

## What feeds the flow term (§3.10):
## - FLOW_ALL: the desk's trades and the players', as in the game. The default.
## - FLOW_DESK: the desk's only, so the players do not move the market.
## - FLOW_NONE: nothing. The desk still trades and FOLLOW still reads it, but no
##   price moves because of its trading. S2 and S3 measured with no desk at all.
const FLOW_ALL: StringName = &"all"
const FLOW_DESK: StringName = &"desk"
const FLOW_NONE: StringName = &"none"
const FLOW_MODES: Array[StringName] = [FLOW_ALL, FLOW_DESK, FLOW_NONE]

## Strategies that play only when named with `--strategies` (D234). Not in
## the default set, so the P4 baseline keeps its ten players: in `FLOW_ALL` the
## players are part of the market, and an eleventh would change it.
## - WHISPER reads the latest whispers (§8.4) and nothing else: the shared
##   ones and its own personal one (§8.5, D245).
## - WHISPER2 plays exactly as WHISPER, as a second player with its own
##   personal whispers, so two readers in one match can be measured (D248).
## - DIPPER and RIDER time the whole market and pick nothing: DIPPER holds the
##   index after a year the market fell and the bond after one it rose; RIDER
##   the other way round. Both hold the index in year 1. They measure whether
##   next year's market can be read from this year's.
## - SAVER and TSAVER read the bond's rate, which only moves under
##   `Levers.bond_rate_swing`: SAVER holds the bond when it pays more than 3 a
##   share and the index otherwise; TSAVER holds the bond when it pays 4 or
##   more and TREND's picks otherwise. They ask whether a rate a player can
##   see is a way to time the market.
## - REBOUND buys the companies with the most bad news still in their price,
##   as a share of it. News dollars fade by half a year, so half of a bad line
##   comes back next year whatever else happens; this measures whether that
##   is worth chasing (docs/stalkleheads-market-audit.md).
## - INDEX holds the index and nothing else, all match: the player who
##   never picks a company.
## - PENNY buys every company priced 1 to 5, equally, and holds the bond when
##   there is none; PENNY10 the same up to 10. They measure whether the very
##   cheap companies are a way to win or only a thing that happens.
const OPTIONAL_STRATEGIES: Array[StringName] = [
	&"WHISPER", &"WHISPER2", &"PUMP", &"DIPPER", &"RIDER", &"REBOUND", &"INDEX", &"PENNY", &"PENNY10",
	&"SAVER", &"TSAVER",
]

## SAVER holds the bond when it pays more than this many tenths a share, and
## TSAVER when it pays at least this many (the bond's rate study).
const SAVER_ABOVE: int = 30
const TSAVER_FROM: int = 40

## Every strategy the tool knows.
const KNOWN_STRATEGIES: Array[StringName] = [
	&"HOLD", &"LOWPE", &"HIGHPE", &"TREND", &"MOMENTUM",
	&"CONTRARIAN", &"INCOME", &"FOLLOW", &"RANDOM", &"BOND", &"WHISPER", &"WHISPER2",
	&"PUMP", &"DIPPER", &"RIDER", &"REBOUND", &"INDEX", &"PENNY", &"PENNY10",
	&"SAVER", &"TSAVER",
]

## How much a whisper's told outcome is worth to WHISPER, worst to best.
const WHISPER_VALUE: Dictionary[NewsBands.Outlook, float] = {
	NewsBands.Outlook.FALLS_SHARPLY: -2.0,
	NewsBands.Outlook.FALLS: -1.0,
	NewsBands.Outlook.HOLDS: 0.0,
	NewsBands.Outlook.RISES: 1.0,
	NewsBands.Outlook.RISES_SHARPLY: 2.0,
}

## An industry whisper counts this much for each of its members, against a
## whisper about the company itself.
const WHISPER_INDUSTRY_SHARE: float = 0.5

## How many companies a picking strategy holds.
const PICKS: int = 3

const BOND_ID: StringName = EarningsMarket.BOND_ID

## `Levers.market_news` = `even`: the five lines every company gets, as
## [name, mood, the index-move bits it fits, dollars].
const EVEN_NEWS: Array[Array] = [
	["bear_crash", NewsBands.Mood.BEAR, 1, -10],
	["bear_down", NewsBands.Mood.BEAR, 2, -5],
	["any_flat", NewsBands.Mood.ANY, 4, 5],
	["bull_up", NewsBands.Mood.BULL, 8, 10],
	["bull_surge", NewsBands.Mood.BULL, 16, 15],
]


## What one match produced.
class Result:
	extends RefCounted
	var net_worth: Dictionary[StringName, int] = {}
	var splits: int = 0
	var bankruptcies: int = 0
	var bull_years: int = 0
	var years: int = 0
	var moves: Array[int] = []
	var final_prices: Array[int] = []
	## Years whose event was a short squeeze, and years with a company flagged.
	var squeezes: int = 0
	var flagged_years: int = 0
	## The strategy of the desk's best trader at the end of the match.
	var best_npc_strategy: String = ""
	## Borrowing on margin, per borrowing strategy: year ends that left it in a
	## call, forced sales made for it, whether it was wiped out, and what it
	## still owed at the end (already taken off `net_worth`).
	var margin_calls: Dictionary[StringName, int] = {}
	var forced_sales: Dictionary[StringName, int] = {}
	var wiped_out: Dictionary[StringName, bool] = {}
	var margin_owed: Dictionary[StringName, int] = {}
	## The flow cap, per living company-year: how many were priced, how many
	## sat on the cap, how many had any net trading, and the sum of
	## |flow| / cap. Also how many would have passed the cap from this year's
	## trading alone, before last year's flow is added.
	var flow_years: int = 0
	var flow_capped: int = 0
	var flow_traded: int = 0
	var flow_fill: float = 0.0
	var flow_over_alone: int = 0
	## The crowd's share of all |net| company shares priced, and each cohort's
	## share of the crowd's money at the end, in NpcStrategy.ALL order.
	var crowd_gross: int = 0
	var all_gross: int = 0
	var crowd_capital: Array[float] = []
	var crowd_bytes: int = 0
	## Fashion, per match: the largest and smallest cohort's share of the
	## crowd's money, averaged over the years from year 3 on, and which
	## strategy held the most money for the most years.
	var crowd_top: float = 0.0
	var crowd_bottom: float = 0.0
	var crowd_leader: String = ""
	## Price impact (lever_impact.gd), for the players and for the desk: the
	## value traded at posted prices, the extra paid for size, how many
	## orders, and how many paid more than 1% extra. Per player too.
	var impact_player_value: int = 0
	var impact_player_extra: int = 0
	var impact_player_orders: int = 0
	var impact_player_over: int = 0
	var impact_desk_value: int = 0
	var impact_desk_extra: int = 0
	var impact_desk_orders: int = 0
	var impact_desk_over: int = 0
	var impact_extra_by: Dictionary[StringName, int] = {}
	## Market news: the years a line was drawn that moved a price, and how
	## many years each company was hit (an industry line hits its members).
	var news_years: int = 0
	var news_hits: Dictionary[StringName, int] = {}
	## How much the companies move together: per year, the larger side's
	## share of the companies whose price moved (risers or fallers), summed;
	## the years counted; the years three-quarters or more moved one way; and
	## the sum of |index move| in percent.
	var together: float = 0.0
	var together_years: int = 0
	var broad_years: int = 0
	var index_abs: float = 0.0


## What the strategies read: the published state, plus the two figures a report
## would carry that the state itself does not keep.
class View:
	extends RefCounted
	var state: GameState
	## Each company's profit before the latest earnings season. Absent until the
	## first season has run, so "growth" has no value in year 1.
	var previous_profit: Dictionary[StringName, float] = {}
	## The dividend per share each row paid in the latest year. 0 before year 1.
	var dividend: Dictionary[StringName, int] = {}
	## The sweep's levers; WHISPER reads the whisper ones.
	var levers: Levers
	## What the bond pays a share this coming year, in tenths of a dollar. The
	## game's 30 unless `Levers.bond_rate_swing` moves it. SAVER and TSAVER
	## read it.
	var bond_rate_tenths: int = 30
	## With a whisper lever set: the shared rounds the tool has worked out, by
	## the year heard, and how often each line was drawn in them.
	var whisper_rounds: Dictionary[int, WhisperRound] = {}
	var whisper_counts: Dictionary[StringName, int] = {}
	## And each player's personal rounds, by `NewsSelector.personal_key`.
	var personal_rounds: Dictionary[String, WhisperRound] = {}
	## And the source reputation each of those rounds used, by the year heard
	## (D304), worked out from the tool's own rounds.
	var reputations: Dictionary[int, SourceReputation] = {}

	## Companies not bankrupt, in id order.
	func living() -> Array[CompanyState]:
		var alive: Array[CompanyState] = []
		for company: CompanyState in state.market.companies:
			if not state.stalk_by_id(company.id).is_bankrupt:
				alive.append(company)
		return alive


## Plays one match. `strategies` is a subset of ALL_STRATEGIES. `flow` is one
## of FLOW_MODES. `levers` overrides balance numbers for a sweep (levers.gd);
## null means the published values.
static func play(
	library: ContentLibrary,
	match_seed: int,
	years: int,
	strategies: Array[StringName],
	flow: StringName = FLOW_ALL,
	levers: Levers = null,
) -> Result:
	var market_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	market_rng.seed = match_seed
	var player_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	player_rng.seed = hash("balance players %d" % match_seed)

	var settings: GameSettings = GameSettings.new()
	settings.max_years = years
	settings.rng_seed = match_seed
	var view: View = View.new()
	view.state = EarningsMarket.new_game_state(library, settings)
	if levers == null:
		levers = Levers.new()
	view.levers = levers
	if levers.market_news != &"shipped":
		view.state.market.news = _news_with(library, levers.market_news)
	var impact: LeverImpact = null
	if levers.trades_net():
		impact = LeverImpact.new(levers.impact, levers.impact_limit)
	if (
		levers.short_target != LeverDesk.SHORT_HIGHPE or levers.flag_at >= 0.0 or levers.crowd_shorts
		or levers.impact > 0.0
	):
		# The same traders at year 0, through the lever desk's two seams.
		var desk: LeverDesk = LeverDesk.new()
		desk.traders = view.state.market.desk.traders
		desk.short_target = levers.short_target
		desk.flag_at = levers.flag_at
		if levers.impact > 0.0:
			desk.impact = impact
		view.state.market.desk = desk
	var squeeze: SpecialEventDefinition = library.short_squeeze
	if not levers.squeeze:
		squeeze = null
	var resolver: LeverYear = LeverYear.new(levers, squeeze)
	var crowd: LeverCrowd = null
	if levers.crowd > 0.0:
		var desk_money: int = 0
		for trader: NpcTraderState in view.state.market.desk.traders:
			desk_money += trader.cash
		crowd = LeverCrowd.create(
			int(float(desk_money) * levers.crowd), levers.crowd_picks, levers.crowd_hedge,
			levers.crowd_speed, levers.crowd_switch,
		)
		crowd.memory = maxi(1, levers.crowd_memory)
		crowd.handout = levers.crowd_handout
	var crowd_net: Dictionary[StringName, int] = {}
	var fashion_years: int = 0
	var leader_years: Dictionary[int, int] = {}
	for strategy: StringName in strategies:
		view.state.players.append(PlayerState.new(strategy, String(strategy), settings.starting_cash))

	var result: Result = Result.new()
	result.years = years
	var called: Dictionary[StringName, bool] = {}
	for player: PlayerState in view.state.players:
		if levers.borrows(player.id):
			result.margin_owed[player.id] = 0
			result.margin_calls[player.id] = 0
			result.forced_sales[player.id] = 0
			result.wiped_out[player.id] = false
	for year: int in range(1, years + 1):
		view.bond_rate_tenths = resolver.bond_rate_tenths(view.state)
		var net_shares: Dictionary[StringName, int] = {}
		var pump_shares: Dictionary[StringName, int] = {}
		if impact != null:
			# One window: the players now, the desk at the end of this year's advance.
			impact.new_window()
		for player: PlayerState in view.state.players:
			if result.wiped_out.get(player.id, false):
				continue
			if player.id == &"HOLD" and year > 1:
				continue
			var targets: Array[StringName] = _targets(player.id, view, player_rng)
			if player.id == &"PUMP" and year == years and not targets.is_empty():
				# The last window: everything into one company, so its own buying
				# lifts the price the match ends on.
				targets = [targets[0]]
			if targets.is_empty():
				continue
			if player.id == &"PUMP":
				if impact != null:
					_rebalance_net(player, targets, view.state, pump_shares, impact)
				else:
					_rebalance(player, targets, view.state, pump_shares)
				continue
			if impact != null and not levers.borrows(player.id):
				_rebalance_net(player, targets, view.state, net_shares, impact)
			elif levers.borrows(player.id):
				_sell_everything(player, view.state, net_shares)
				_borrow_to(player, levers.margin, result.margin_owed)
				_buy_equally(player, targets, view.state, net_shares)
			else:
				_rebalance(player, targets, view.state, net_shares)

		# Step 0: a call left open through the window is sold for, at the
		# prices the player saw, and enters this year's flow like any trade.
		for player: PlayerState in view.state.players:
			if called.get(player.id, false):
				if _forced_sale(player, view.state, levers.margin_clear, result.margin_owed, net_shares):
					result.forced_sales[player.id] += 1
		called = {}

		# The desk recorded its own trades at the end of last year's advance.
		if flow == FLOW_NONE:
			view.state.market.net_shares_traded = {}
		elif flow == FLOW_ALL:
			for asset_id: StringName in net_shares:
				view.state.market.record_trade(asset_id, net_shares[asset_id])
			if levers.pump_self_flow:
				for asset_id: StringName in pump_shares:
					view.state.market.record_trade(asset_id, pump_shares[asset_id])
		if flow != FLOW_NONE and levers.flow_gain != 1.0:
			var traded: Dictionary[StringName, int] = view.state.market.net_shares_traded
			for asset_id: StringName in traded:
				traded[asset_id] = roundi(float(traded[asset_id]) * levers.flow_gain)
		var alive: Array[CompanyState] = view.living()
		var flow_before: Dictionary[StringName, float] = {}
		var shares_before: Dictionary[StringName, int] = {}
		for company: CompanyState in alive:
			view.previous_profit[company.id] = company.profit
			flow_before[company.id] = company.flow
			shares_before[company.id] = company.shares_outstanding
		var outcome: EarningsYearResult = resolver.advance_year(view.state, market_rng)
		view.dividend = outcome.dividend_tenths
		_count_flow(result, alive, outcome, flow_before, shares_before, crowd_net, levers, years)
		crowd_net = {}
		if crowd != null:
			crowd_net = crowd.act(view.state, outcome.dividend_tenths)
			if flow != FLOW_NONE:
				for asset_id: StringName in crowd_net:
					view.state.market.record_trade(asset_id, crowd_net[asset_id])
			if year >= 3:
				var shares_now: Array[float] = crowd.capital_shares(view.state)
				result.crowd_top += shares_now.max()
				result.crowd_bottom += shares_now.min()
				var top: int = shares_now.find(shares_now.max())
				leader_years[top] = leader_years.get(top, 0) + 1
				fashion_years += 1
			if levers.crowd_shorts:
				var lever_desk: LeverDesk = view.state.market.desk as LeverDesk
				lever_desk.crowd_short = crowd.shorts()

		for company: CompanyState in alive:
			var change: StalkYearChange = outcome.change_for(company.id)
			result.moves.append(absi(change.price_after - change.price_before))
			if change.did_split:
				result.splits += 1
			if change.went_bankrupt:
				result.bankruptcies += 1
		if outcome.mood == MarketMood.Value.BULL:
			result.bull_years += 1
		if outcome.squeezed:
			result.squeezes += 1
		var risers: int = 0
		var fallers: int = 0
		for company_id: StringName in outcome.ledgers:
			# The ledger is the move before any split.
			var ledger: PriceLedger = outcome.ledgers[company_id]
			if ledger.price_after > ledger.price_before:
				risers += 1
			elif ledger.price_after < ledger.price_before:
				fallers += 1
		if risers + fallers > 0:
			var larger: float = float(maxi(risers, fallers)) / float(risers + fallers)
			result.together += larger
			result.together_years += 1
			if larger >= 0.75:
				result.broad_years += 1
		result.index_abs += absf(outcome.index_move_percent)
		if outcome.market_news != null:
			var hit: Dictionary[StringName, int] = MarketNewsRules.hits(view.state, outcome.market_news)
			var moved: bool = false
			for company_id: StringName in hit:
				if hit[company_id] != 0:
					result.news_hits[company_id] = result.news_hits.get(company_id, 0) + 1
					moved = true
			if moved:
				result.news_years += 1
		if not outcome.short_interest_flagged.is_empty():
			result.flagged_years += 1

		# Year end, after dividends: interest, then wipe-out or the call.
		for player: PlayerState in view.state.players:
			if result.margin_owed.get(player.id, 0) <= 0:
				continue
			var owed: int = result.margin_owed[player.id]
			owed += int(floor(float(owed) * levers.margin_rate))
			result.margin_owed[player.id] = owed
			var held: int = TradeRules.holdings_value(player, view.state)
			var equity: int = player.cash + held - owed
			if equity <= 0:
				# Everything sold at the closing prices; the rest written off.
				var sold: Dictionary[StringName, int] = {}
				_sell_everything(player, view.state, sold)
				if flow == FLOW_ALL:
					for asset_id: StringName in sold:
						view.state.market.record_trade(asset_id, sold[asset_id])
				player.cash = 0
				result.margin_owed[player.id] = 0
				result.wiped_out[player.id] = true
			elif held > 0 and float(equity) < levers.margin_call * float(held):
				called[player.id] = true
				result.margin_calls[player.id] += 1

	for player: PlayerState in view.state.players:
		result.net_worth[player.id] = (
			TradeRules.net_worth(player, view.state) - result.margin_owed.get(player.id, 0)
		)
	for company: CompanyState in view.state.market.companies:
		result.final_prices.append(company.price)
	if impact != null:
		_count_impact(result, impact, view.state)
	var best: NpcTraderState = view.state.market.desk.best_trader(view.state)
	if best != null:
		result.best_npc_strategy = NpcStrategy.name_of(best.strategy)
	if crowd != null:
		result.crowd_capital = crowd.capital_shares(view.state)
		result.crowd_bytes = crowd.wire_bytes(view.state)
		if fashion_years > 0:
			result.crowd_top /= float(fashion_years)
			result.crowd_bottom /= float(fashion_years)
			var most: int = -1
			for index: int in leader_years:
				if most < 0 or leader_years[index] > leader_years[most]:
					most = index
			result.crowd_leader = NpcStrategy.name_of(NpcStrategy.ALL[most])
	return result


## The flow cap's measurements for one year (see `Result`). Reads what the year
## priced; changes nothing.
static func _count_flow(
	result: Result,
	alive: Array[CompanyState],
	outcome: EarningsYearResult,
	flow_before: Dictionary[StringName, float],
	shares_before: Dictionary[StringName, int],
	crowd_net: Dictionary[StringName, int],
	levers: Levers,
	years: int,
) -> void:
	var fraction: float = levers.flow_limit_for(years)
	for company: CompanyState in alive:
		if company.fair_value == 0.0 and company.price <= 0:
			continue
		# After a split the cap and flow are both halved, so compare before it.
		var halved: float = 1.0
		if company.did_split:
			halved = 2.0
		var cap: float = PriceIdentity.flow_limit(company.fair_value * halved, fraction)
		if cap <= 0.0:
			continue
		var priced: int = outcome.net_shares_priced.get(company.id, 0)
		result.flow_years += 1
		if priced != 0:
			result.flow_traded += 1
		var flow_now: float = absf(company.flow * halved)
		result.flow_fill += minf(1.0, flow_now / cap)
		if flow_now >= cap - 0.0001:
			result.flow_capped += 1
		var shares: int = shares_before[company.id]
		if shares > 0:
			var alone: float = absf(float(priced) / float(shares) * 100.0 * PriceIdentity.FLOW_GAIN)
			if alone > cap:
				result.flow_over_alone += 1
		result.all_gross += absi(priced)
		result.crowd_gross += absi(roundi(float(crowd_net.get(company.id, 0)) * levers.flow_gain))


## The library's news with its market news replaced (`Levers.market_news`):
## none of it, or `EVEN_NEWS` for every company. Every other category is the
## library's own lists. Sorted by id, as `NewsContent.build` leaves them.
static func _news_with(library: ContentLibrary, mode: StringName) -> NewsContent:
	var content: NewsContent = NewsContent.new()
	content.industry_reports = library.playable_news().industry_reports
	content.company_news = library.playable_news().company_news
	content.whispers = library.playable_news().whispers
	content.chatter = library.playable_news().chatter
	content.source_names = library.playable_news().source_names
	content.source_full_names = library.playable_news().source_full_names
	if mode != &"even":
		return content
	var ids: Array[String] = []
	for profile: CompanyProfile in library.companies:
		ids.append(String(profile.id))
	ids.sort()
	for company_id: String in ids:
		var lines: Array[MarketNews] = []
		for entry: Array in EVEN_NEWS:
			var line: MarketNews = MarketNews.new()
			line.id = StringName("even_%s_%s" % [company_id, entry[0]])
			line.mood = entry[1]
			line.moves = entry[2]
			line.target_company = StringName(company_id)
			line.amount = entry[3]
			lines.append(line)
		lines.sort_custom(_news_by_id)
		content.market_news.append_array(lines)
	content.market_news.sort_custom(_news_by_id)
	return content


static func _news_by_id(a: MarketNews, b: MarketNews) -> bool:
	return String(a.id) < String(b.id)


## The price impact paid, players apart from the desk (see `Result`).
static func _count_impact(result: Result, impact: LeverImpact, state: GameState) -> void:
	var players: Dictionary[StringName, bool] = {}
	for player: PlayerState in state.players:
		players[player.id] = true
	for trader_id: StringName in impact.value_by:
		var value: int = impact.value_by[trader_id]
		var extra: int = impact.extra_by.get(trader_id, 0)
		var orders: int = impact.orders_by.get(trader_id, 0)
		var over: int = impact.orders_over_by.get(trader_id, 0)
		if players.has(trader_id):
			result.impact_player_value += value
			result.impact_player_extra += extra
			result.impact_player_orders += orders
			result.impact_player_over += over
			result.impact_extra_by[trader_id] = extra
		else:
			result.impact_desk_value += value
			result.impact_desk_extra += extra
			result.impact_desk_orders += orders
			result.impact_desk_over += over


## Hold `targets` equally, trading only the difference, every trade paying
## `impact`: sell what is no longer a target, sell down what is over its
## share, then buy up what is under it, each buy limited to its share of the
## money and to the cash left. Worth is counted at posted prices.
static func _rebalance_net(
	player: PlayerState,
	targets: Array[StringName],
	state: GameState,
	net_shares: Dictionary[StringName, int],
	impact: LeverImpact,
) -> void:
	for asset_id: StringName in player.held_stalk_ids():
		if asset_id in targets:
			continue
		var amount: int = player.shares_of(asset_id)
		var price: int = state.stalk_by_id(asset_id).price
		if price > 0:
			player.cash += amount * price - impact.trade(player.id, asset_id, price, amount, state)
			net_shares[asset_id] = net_shares.get(asset_id, 0) - amount
		player.set_shares(asset_id, 0)
	var worth: int = player.cash
	for asset_id: StringName in targets:
		worth += player.shares_of(asset_id) * maxi(0, state.stalk_by_id(asset_id).price)
	@warning_ignore("integer_division")
	var each: int = worth / targets.size()
	for asset_id: StringName in targets:
		var price: int = state.stalk_by_id(asset_id).price
		if price <= 0:
			continue
		@warning_ignore("integer_division")
		var over: int = player.shares_of(asset_id) - each / price
		if over > 0:
			player.cash += over * price - impact.trade(player.id, asset_id, price, over, state)
			player.add_shares(asset_id, -over)
			net_shares[asset_id] = net_shares.get(asset_id, 0) - over
	for asset_id: StringName in targets:
		var price: int = state.stalk_by_id(asset_id).price
		if price <= 0:
			continue
		var held: int = player.shares_of(asset_id)
		@warning_ignore("integer_division")
		var short_by: int = each / price - held
		var budget: int = mini(player.cash, each - held * price)
		if short_by <= 0 or budget <= 0:
			continue
		var shares: int = mini(short_by, impact.affordable(player.id, asset_id, price, budget, state))
		if shares <= 0:
			continue
		player.cash -= shares * price + impact.trade(player.id, asset_id, price, shares, state)
		player.add_shares(asset_id, shares)
		net_shares[asset_id] = net_shares.get(asset_id, 0) + shares


## Sell everything, then spend the cash equally across `targets`.
static func _rebalance(
	player: PlayerState,
	targets: Array[StringName],
	state: GameState,
	net_shares: Dictionary[StringName, int],
) -> void:
	_sell_everything(player, state, net_shares)
	_buy_equally(player, targets, state, net_shares)


## Sell every holding at the current price, into cash.
static func _sell_everything(
	player: PlayerState,
	state: GameState,
	net_shares: Dictionary[StringName, int],
) -> void:
	for asset_id: StringName in player.held_stalk_ids():
		var amount: int = player.shares_of(asset_id)
		var price: int = state.stalk_by_id(asset_id).price
		if price > 0:
			player.cash += amount * price
			net_shares[asset_id] = net_shares.get(asset_id, 0) - amount
		player.set_shares(asset_id, 0)


## Spend the cash equally across `targets`, in whole shares.
static func _buy_equally(
	player: PlayerState,
	targets: Array[StringName],
	state: GameState,
	net_shares: Dictionary[StringName, int],
) -> void:
	var each: int = player.cash / targets.size()
	for asset_id: StringName in targets:
		var price: int = state.stalk_by_id(asset_id).price
		if price <= 0:
			continue
		var shares: int = each / price
		if shares <= 0:
			continue
		player.cash -= shares * price
		player.add_shares(asset_id, shares)
		net_shares[asset_id] = net_shares.get(asset_id, 0) + shares


## What a strategy wants to hold this year, read from last year's published
## state. Ties break by company id, so every run is reproducible.
static func _targets(
	strategy: StringName,
	market: View,
	player_rng: RandomNumberGenerator,
) -> Array[StringName]:
	var alive: Array[CompanyState] = market.living()
	var ids: Array[StringName] = []
	if alive.is_empty():
		return ids
	for company: CompanyState in alive:
		ids.append(company.id)
	var first: Array[StringName] = ids.slice(0, PICKS)

	match strategy:
		&"BOND":
			return [BOND_ID]
		&"HOLD":
			return ids
		&"RANDOM":
			# Partial Fisher-Yates: PICKS distinct companies.
			var pool: Array[StringName] = ids.duplicate()
			for index: int in mini(PICKS, pool.size()):
				var swap: int = player_rng.randi_range(index, pool.size() - 1)
				var held: StringName = pool[index]
				pool[index] = pool[swap]
				pool[swap] = held
			return pool.slice(0, PICKS)
		&"LOWPE", &"HIGHPE":
			var scored: Array[Array] = []
			for company: CompanyState in alive:
				var eps: float = company.earnings_per_share()
				if eps <= 0.0 or company.price <= 0:
					continue
				var pe: float = float(company.price) / eps
				if strategy == &"HIGHPE":
					pe = -pe
				scored.append([pe, company.id])
			if scored.is_empty() and strategy == &"LOWPE":
				return first
			return _lowest(scored)
		&"TREND", &"PUMP":
			# PUMP reads as TREND; `play` narrows it to one company in the last
			# window. Last year's earnings growth, split-adjusted: profit does not change
			# when shares double, so its growth is the growth of EPS a report
			# would publish once restated for the split (decisions.md D146).
			var scored: Array[Array] = []
			for company: CompanyState in alive:
				if not market.previous_profit.has(company.id):
					continue
				var was: float = market.previous_profit[company.id]
				if was <= 0.0:
					continue
				scored.append([-(company.profit - was) / was, company.id])
			if scored.is_empty():
				return first
			return _lowest(scored)
		&"MOMENTUM", &"CONTRARIAN":
			var scored: Array[Array] = []
			for company: CompanyState in alive:
				var delta: float = float(market.state.stalk_by_id(company.id).last_yearly_change)
				if strategy == &"MOMENTUM":
					delta = -delta
				scored.append([delta, company.id])
			return _lowest(scored)
		&"FOLLOW":
			# §5.2: copy whichever NPC trader is worth most, by holding what it
			# holds, equally. If it holds nothing (a SHORT trader only ever sells
			# short, which players cannot), the first PICKS, as the probe did.
			var best: NpcTraderState = market.state.market.desk.best_trader(market.state)
			if best == null:
				return first
			var held: Array[StringName] = []
			for asset_id: StringName in best.held_ids():
				if market.state.stalk_by_id(asset_id).price > 0:
					held.append(asset_id)
			if held.is_empty():
				return first
			return held
		&"WHISPER", &"WHISPER2":
			return _whisper_targets(market, alive, strategy)
		&"INDEX":
			return [EarningsMarket.INDEX_ID]
		&"PENNY", &"PENNY10":
			var limit: int = 5
			if strategy == &"PENNY10":
				limit = 10
			var cheap: Array[StringName] = []
			for company: CompanyState in alive:
				if company.price > 0 and company.price <= limit:
					cheap.append(company.id)
			if cheap.is_empty():
				return [BOND_ID]
			return cheap
		&"REBOUND":
			var struck: Array[Array] = []
			for company: CompanyState in alive:
				if company.price > 0 and company.event_carry < 0.0:
					struck.append([company.event_carry / float(company.price), company.id])
			if struck.is_empty():
				return [BOND_ID]
			return _lowest(struck)
		&"DIPPER", &"RIDER":
			# `sentiment` is last year's index move; 0 before year 1.
			var fell: bool = market.state.market.sentiment < 0.0
			var rose: bool = market.state.market.sentiment > 0.0
			if (strategy == &"DIPPER" and rose) or (strategy == &"RIDER" and fell):
				return [BOND_ID]
			return [EarningsMarket.INDEX_ID]
		&"SAVER":
			if market.bond_rate_tenths > SAVER_ABOVE:
				return [BOND_ID]
			return [EarningsMarket.INDEX_ID]
		&"TSAVER":
			if market.bond_rate_tenths >= TSAVER_FROM:
				return [BOND_ID]
			return _targets(&"TREND", market, player_rng)
		&"INCOME":
			var scored: Array[Array] = []
			for company: CompanyState in alive:
				if company.price <= 0:
					continue
				var paid: float = float(market.dividend.get(company.id, 0))
				scored.append([-paid / float(company.price), company.id])
			return _lowest(scored)
	push_error("Unknown strategy %s" % strategy)
	return ids


## WHISPER (D234): the whispers `player_id` heard at the end of last year,
## about this one (`NewsSelector.latest_whispers`): the shared ones and its own
## personal one (D245), and nothing else. Each whisper scores what
## it tells (`WHISPER_VALUE`) times its source's chance of telling the truth
## (`WhisperRules.ODDS`): a company whisper for that company, an industry
## whisper at `WHISPER_INDUSTRY_SHARE` for each member, a squeeze coming as +2
## and a squeeze ending as -2 for its company. It holds the best PICKS scoring
## above 0, and the bond when none does - every year 1, since the first round
## is heard at its end (D207). It reads only what a player sees: the told
## outcome and the source, never the truth.
static func _whisper_targets(
	market: View,
	alive: Array[CompanyState],
	player_id: StringName,
) -> Array[StringName]:
	var round: WhisperRound = _latest_whispers(market, player_id)
	var score: Dictionary[StringName, float] = {}
	if round != null:
		for line: WhisperRound.Line in round.lines:
			var trust: float = float(WhisperRules.ODDS[line.source].x) / 100.0
			match line.about:
				NewsBands.Subject.COMPANY:
					score[line.subject] = score.get(line.subject, 0.0) + WHISPER_VALUE[line.said] * trust
				NewsBands.Subject.INDUSTRY:
					for company: CompanyState in alive:
						if company.profile.industry == line.subject:
							score[company.id] = score.get(company.id, 0.0) 								+ WHISPER_VALUE[line.said] * trust * WHISPER_INDUSTRY_SHARE
				NewsBands.Subject.SQUEEZE:
					score[line.subject] = score.get(line.subject, 0.0) + 2.0 * trust
				NewsBands.Subject.CRASH:
					score[line.subject] = score.get(line.subject, 0.0) - 2.0 * trust
	var scored: Array[Array] = []
	for company: CompanyState in alive:
		var value: float = score.get(company.id, 0.0)
		if value > 0.0 and company.price > 0:
			scored.append([-value, company.id])
	if scored.is_empty():
		return [BOND_ID]
	return _lowest(scored)


## The round `player_id` hears now: the game's (`NewsSelector.latest_whispers`),
## or, with a whisper lever set, one worked out here by the game's own
## `select_whispers` and `select_personal_whispers` with the overrides, in
## order, counting earlier rounds' lines as `NewsSelector.whispers_for` does
## (D236, D248). Lines already shown are the year's news, its market news and
## the shared rounds, as the game counts them.
static func _latest_whispers(market: View, player_id: StringName) -> WhisperRound:
	var state: GameState = market.state
	if market.levers == null or not market.levers.changes_whispers():
		return NewsSelector.latest_whispers(state, player_id)
	var year: int = state.year
	if year < NewsSelector.FIRST_WHISPER_YEAR:
		return null
	var shared: WhisperRound = _shared_round(market, year)
	if shared == null:
		return null
	return NewsSelector.heard_by(shared, _personal_round(market, year, player_id))


## The shared round heard at the end of `year`, with the levers (D236).
static func _shared_round(market: View, year: int) -> WhisperRound:
	if market.whisper_rounds.has(year):
		return market.whisper_rounds[year]
	var state: GameState = market.state
	var draws: KeptDraws = NewsSelector.draws_about(state, year + 1)
	if draws == null:
		return null
	var count: int = NewsSelector.SHARED_WHISPERS_PER_YEAR
	if market.levers.whisper_count >= 0:
		count = market.levers.whisper_count
	var reputation: SourceReputation = _reputation(market, year)
	var round: WhisperRound = NewsSelector.select_whispers(
		state, year, draws, market.whisper_counts, _shown_before(market, year),
		count, market.levers.whisper_odds_table(), market.levers.squeeze_whispers,
		market.levers.whisper_source_weights(), reputation, market.levers.reputation_heard_by_word(),
	)
	market.whisper_rounds[year] = round
	for id: StringName in round.drawn:
		market.whisper_counts[id] = market.whisper_counts.get(id, 0) + 1
	return round


## `player_id`'s personal round heard at the end of `year`, with the levers
## (D248). Its bag counts the shared rounds up to this one and the player's
## own earlier personal rounds, as `NewsSelector.personal_whispers_for` does.
## The tool asks every year in order, so the earlier rounds are already here.
static func _personal_round(market: View, year: int, player_id: StringName) -> WhisperRound:
	var key: String = NewsSelector.personal_key(player_id, year)
	if market.personal_rounds.has(key):
		return market.personal_rounds[key]
	var counts: Dictionary[StringName, int] = {}
	for each: int in range(NewsSelector.FIRST_WHISPER_YEAR, year + 1):
		var rounds: Array[WhisperRound] = [
			market.whisper_rounds.get(each, null),
			market.personal_rounds.get(NewsSelector.personal_key(player_id, each), null),
		]
		for round: WhisperRound in rounds:
			if round != null:
				for id: StringName in round.drawn:
					counts[id] = counts.get(id, 0) + 1
	var count: int = NewsSelector.PERSONAL_WHISPERS_PER_YEAR
	if market.levers.personal_whisper_count >= 0:
		count = market.levers.personal_whisper_count
	var personal: WhisperRound = NewsSelector.select_personal_whispers(
		market.state, year, NewsSelector.draws_about(market.state, year + 1), player_id,
		market.whisper_rounds[year], counts, _shown_before(market, year),
		count, market.levers.whisper_odds_table(), market.levers.whisper_source_weights(),
		_reputation(market, year), market.levers.reputation_heard_by_word(),
	)
	market.personal_rounds[key] = personal
	return personal


## The source reputation the tool's round heard at the end of `year` uses
## (D304), as the host's is worked out: the round before's, after every
## whisper of that round - the shared ones, then each player's personal ones,
## players by id - with the lever thresholds. Worked out in order, so every
## player's personal rounds are too, whether or not that player reads them.
static func _reputation(market: View, year: int) -> SourceReputation:
	if not market.levers.reputation_on() or year <= NewsSelector.FIRST_WHISPER_YEAR:
		return SourceReputation.fresh()
	if market.reputations.has(year):
		return market.reputations[year]
	var before: SourceReputation = _reputation(market, year - 1)
	var shared: WhisperRound = _shared_round(market, year - 1)
	var table: SourceReputation = before
	if shared != null:
		var lines: Array[WhisperRound.Line] = shared.lines.duplicate()
		var ids: Array[StringName] = []
		for player: PlayerState in market.state.players:
			ids.append(player.id)
		ids.sort_custom(_by_text)
		for id: StringName in ids:
			lines.append_array(_personal_round(market, year - 1, id).lines)
		table = before.after(lines, market.levers.reputation_climb_at(), market.levers.reputation_drop_at())
	market.reputations[year] = table
	return table


static func _by_text(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)


## The lines shown before `year`, each with the last year it was, as
## `NewsSelector.shown_through` counts them: the news, the market news and the
## shared whisper rounds.
static func _shown_before(market: View, year: int) -> Dictionary[StringName, int]:
	var state: GameState = market.state
	var shown: Dictionary[StringName, int] = {}
	for each: int in range(1, year):
		var news: YearNews = NewsSelector.news_for(state, each)
		if news != null:
			for id: StringName in news.drawn:
				shown[id] = each
		var result: EarningsYearResult = MarketReadouts.result_for_year(state, each)
		if result != null and result.market_news != null:
			shown[result.market_news.id] = each
		if market.whisper_rounds.has(each):
			for id: StringName in market.whisper_rounds[each].drawn:
				shown[id] = each
	return shown


## The PICKS ids with the lowest score, ties by id. Each entry is [score, id].
static func _lowest(scored: Array[Array]) -> Array[StringName]:
	scored.sort_custom(_score_then_id)
	var picked: Array[StringName] = []
	for entry: Array in scored.slice(0, PICKS):
		picked.append(entry[1])
	return picked


static func _score_then_id(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	return String(a[1]) < String(b[1])


## With everything sold, borrow or repay so that what is owed is `leverage - 1`
## times equity: 1.5 borrows half of it. Truncated, so never above the limit.
static func _borrow_to(
	player: PlayerState,
	leverage: float,
	owed: Dictionary[StringName, int],
) -> void:
	var equity: int = player.cash - owed[player.id]
	var wanted: int = 0
	if equity > 0:
		wanted = int(floor(float(equity) * (leverage - 1.0)))
	player.cash += wanted - owed[player.id]
	owed[player.id] = wanted


## The forced sale of study §5 (b) rule 9: if equity is below `clear` of
## holdings, sell the largest holding by value first (ties by board order),
## whole shares rounded up, until it is not; the money repays what is owed and
## anything over goes to cash. Returns whether anything was sold.
static func _forced_sale(
	player: PlayerState,
	state: GameState,
	clear: float,
	owed: Dictionary[StringName, int],
	net_shares: Dictionary[StringName, int],
) -> bool:
	var held: int = TradeRules.holdings_value(player, state)
	var equity: int = player.cash + held - owed[player.id]
	if equity <= 0:
		return false
	# Selling S and repaying S leaves equity as it is, so the sale needs
	# (held - S) * clear <= equity.
	var to_sell: int = held - int(floor(float(equity) / clear))
	if to_sell <= 0:
		return false
	var order: Array[Array] = []
	for index: int in state.stalks.size():
		var row: StalkState = state.stalks[index]
		var shares: int = player.shares_of(row.id)
		if shares > 0 and row.price > 0:
			order.append([shares * row.price, index, row.id])
	order.sort_custom(_bigger_value_first)
	for entry: Array in order:
		if to_sell <= 0:
			break
		var asset_id: StringName = entry[2]
		var price: int = state.stalk_by_id(asset_id).price
		var shares: int = mini(player.shares_of(asset_id), ceili(float(to_sell) / float(price)))
		var proceeds: int = shares * price
		player.add_shares(asset_id, -shares)
		net_shares[asset_id] = net_shares.get(asset_id, 0) - shares
		var repaid: int = mini(proceeds, owed[player.id])
		owed[player.id] -= repaid
		player.cash += proceeds - repaid
		to_sell -= proceeds
	return true


## Largest value first; equal values in board order.
static func _bigger_value_first(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] > b[0]
	return a[1] < b[1]
