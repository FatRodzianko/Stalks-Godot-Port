extends RefCounted
## "The Street": an investor crowd for the balance tool only. **Not game
## code.** It exists to measure whether a crowd of investors, beyond the NPC
## desk, can drive prices without breaking balance. See the investor-market
## study (shared notes) and docs/stalkleheads-tuning.md.
##
## One cohort per desk strategy (`NpcStrategy.ALL`). Each cohort is a pool of
## money with positions, not a list of agents: the price reads only net shares
## traded, so a thousand agents on the same rule would add up to the same
## number.
##
## What makes it different from the desk:
##
## - **Breadth.** A cohort ranks every company by its strategy's score and
##   holds the top `picks`, weighted by rank (K, K-1, ..., 1), instead of
##   putting everything into one target.
## - **Hedges.** `hedge` of its money is off-strategy: half in My Mutuals and
##   Me Inc., half in its neighbor strategy's top picks (`NEIGHBOR`).
## - **Gradual moves.** Each year it moves `speed` of the way from what it holds
##   to what it wants, instead of selling everything and switching.
## - **Fashion.** Each year `switch` of the crowd's money is handed out again
##   by how the cohorts ranked on last year's return, so money drifts toward
##   whatever has been winning.
##
## **No random draws.** Everything is a function of the published, settled
## state, so the crowd changes no other draw in the match. It acts after the
## year settles, after the desk, and its trades are next year's flow, exactly
## as the desk's are (design §4 step 13).
##
## What it leaves out, as a probe: it does not count in short interest (so it
## never flags or fuels a squeeze), it is never shown to a strategy, and FOLLOW
## does not read it.


## A cohort's off-strategy neighbor, whose top picks take half its hedge.
## A strategy that maps to itself puts its whole hedge in the index.
const NEIGHBOR: Dictionary[NpcStrategy.Value, NpcStrategy.Value] = {
	NpcStrategy.Value.VALUE: NpcStrategy.Value.INCOME,
	NpcStrategy.Value.INCOME: NpcStrategy.Value.VALUE,
	NpcStrategy.Value.MOMENTUM: NpcStrategy.Value.GROWTH,
	NpcStrategy.Value.GROWTH: NpcStrategy.Value.MOMENTUM,
	NpcStrategy.Value.CONTRARIAN: NpcStrategy.Value.VALUE,
	NpcStrategy.Value.INDEXER: NpcStrategy.Value.INDEXER,
	NpcStrategy.Value.PANIC: NpcStrategy.Value.PANIC,
	NpcStrategy.Value.SHORT: NpcStrategy.Value.SHORT,
}


class Cohort:
	extends RefCounted
	var strategy: NpcStrategy.Value
	var cash: int = 0
	## Shares by asset id. Negative is a short (SHORT only).
	var held: Dictionary[StringName, int] = {}
	var worth_last: int = 0
	## Its yearly returns, newest last, as fractions, measured before fashion
	## moves money in or out, so a transfer is never counted as a gain.
	var returns: Array[float] = []


var cohorts: Array[Cohort] = []
var picks: int = 4
var hedge: float = 0.2
var speed: float = 0.5
var switch: float = 0.1

## How many years of return fashion ranks by: 1 = last year's alone. A cohort's
## return over the window is its yearly returns compounded.
var memory: int = 1

## How the fashion handout is weighted by place: `rank`, `rank2`, `rank3` or
## `return` (`_handout_weights`).
var handout: StringName = &"rank"

## The year's net shares, for the report: the crowd's total |net| this year.
var last_gross: int = 0


## A crowd holding `capital` in all, split equally, all in cash.
static func create(capital: int, crowd_picks: int, crowd_hedge: float, crowd_speed: float, crowd_switch: float) -> RefCounted:
	var crowd: RefCounted = load("res://tools/balance/lever_crowd.gd").new()
	crowd.picks = crowd_picks
	crowd.hedge = crowd_hedge
	crowd.speed = crowd_speed
	crowd.switch = crowd_switch
	@warning_ignore("integer_division")
	var each: int = capital / NpcStrategy.ALL.size()
	for strategy: NpcStrategy.Value in NpcStrategy.ALL:
		var cohort: Cohort = Cohort.new()
		cohort.strategy = strategy
		cohort.cash = each
		cohort.worth_last = each
		crowd.cohorts.append(cohort)
	return crowd


## The year has settled (prices, bankruptcies, splits, dividends). Brings the
## crowd's books up to date, hands money round by fashion, then trades.
## Returns the net shares traded per asset; the caller records them as flow.
func act(state: GameState, dividend_tenths: Dictionary[StringName, int]) -> Dictionary[StringName, int]:
	_settle_books(state, dividend_tenths)
	_apply_fashion(state)
	var net: Dictionary[StringName, int] = {}
	for cohort: Cohort in cohorts:
		_trade(cohort, state, net)
	last_gross = 0
	for asset_id: StringName in net:
		if state.market.company_by_id(asset_id) != null:
			last_gross += absi(net[asset_id])
	return net


## Each cohort's capital as a share of the crowd's, in NpcStrategy.ALL order.
func capital_shares(state: GameState) -> Array[float]:
	var total: float = 0.0
	var worths: Array[float] = []
	for cohort: Cohort in cohorts:
		var worth: float = float(maxi(0, _worth(cohort, state)))
		worths.append(worth)
		total += worth
	var shares: Array[float] = []
	for worth: float in worths:
		shares.append(worth / maxf(1.0, total))
	return shares


## Shares the crowd is short, by company: what it adds to short interest.
func shorts() -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for cohort: Cohort in cohorts:
		for asset_id: StringName in cohort.held:
			if cohort.held[asset_id] < 0:
				out[asset_id] = out.get(asset_id, 0) - cohort.held[asset_id]
	return out


## Bytes the crowd's books would add to a snapshot, in Godot's Variant
## encoding (what an RPC sends): per cohort its cash, last worth and a share
## count per board row, as `market_sync.gd` encodes per-row figures.
func wire_bytes(state: GameState) -> int:
	var books: Array[PackedInt64Array] = []
	for cohort: Cohort in cohorts:
		var row: PackedInt64Array = [cohort.cash, cohort.worth_last]
		for stalk: StalkState in state.stalks:
			row.append(cohort.held.get(stalk.id, 0))
		books.append(row)
	return var_to_bytes(books).size()


# ------------------------------------------------------------------ the books

## Bankrupt rows wipe the position out; a split this year doubles it;
## dividends are paid on longs and charged on shorts.
func _settle_books(state: GameState, dividend_tenths: Dictionary[StringName, int]) -> void:
	for cohort: Cohort in cohorts:
		for asset_id: StringName in cohort.held.keys():
			var row: StalkState = state.stalk_by_id(asset_id)
			if row == null or row.is_bankrupt:
				cohort.held.erase(asset_id)
				continue
			if row.did_split:
				cohort.held[asset_id] *= 2
			cohort.cash += DividendRules.paid_on(cohort.held[asset_id], dividend_tenths.get(asset_id, 0))


func _worth(cohort: Cohort, state: GameState) -> int:
	var worth: int = cohort.cash
	for asset_id: StringName in cohort.held:
		worth += cohort.held[asset_id] * state.stalk_by_id(asset_id).price
	return worth


## `switch` of every cohort's worth is pooled and handed back by rank of last
## year's return, best first, weights 8, 7, ..., 1. Ties in NpcStrategy order.
## Moves cash only; the trade that follows moves the positions.
func _apply_fashion(state: GameState) -> void:
	var worths: Array[int] = []
	var ranked: Array[Array] = []
	for index: int in cohorts.size():
		var cohort: Cohort = cohorts[index]
		var worth: int = _worth(cohort, state)
		worths.append(worth)
		var returned: float = float(worth - cohort.worth_last) / float(maxi(1, absi(cohort.worth_last)))
		cohort.returns.append(returned)
		if cohort.returns.size() > memory:
			cohort.returns.pop_front()
		var growth: float = 1.0
		for each: float in cohort.returns:
			growth *= 1.0 + each
		ranked.append([-growth, index])
	ranked.sort_custom(_score_then_index)
	if switch > 0.0:
		var pool: int = 0
		for index: int in cohorts.size():
			var taken: int = int(float(maxi(0, worths[index])) * switch)
			cohorts[index].cash -= taken
			worths[index] -= taken
			pool += taken
		var weights: Array[float] = _handout_weights(ranked)
		var total: float = 0.0
		for weight: float in weights:
			total += weight
		for place: int in ranked.size():
			var index: int = ranked[place][1]
			var given: int = int(float(pool) * weights[place] / maxf(0.000001, total))
			cohorts[index].cash += given
			worths[index] += given
	for index: int in cohorts.size():
		cohorts[index].worth_last = worths[index]


## The handout's weight for each place in `ranked` (best first; each entry is
## [-growth, cohort index]):
## - `rank`: n, n-1, ..., 1 (the best gets 22% of a handout among 8)
## - `rank2`: the squares of those (31%)
## - `rank3`: the cubes (40%)
## - `return`: each cohort's growth over the memory minus the worst one's, so
##   money goes in proportion to how far ahead it is; all equal if all tied.
func _handout_weights(ranked: Array[Array]) -> Array[float]:
	var n: int = ranked.size()
	var weights: Array[float] = []
	var worst: float = -float(ranked[n - 1][0])
	for place: int in n:
		match handout:
			&"rank2":
				weights.append(pow(float(n - place), 2.0))
			&"rank3":
				weights.append(pow(float(n - place), 3.0))
			&"return":
				weights.append(-float(ranked[place][0]) - worst)
			_:
				weights.append(float(n - place))
	var total: float = 0.0
	for weight: float in weights:
		total += weight
	if total <= 0.0:
		for place: int in n:
			weights[place] = 1.0
	return weights


static func _score_then_index(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	return a[1] < b[1]


# -------------------------------------------------------------------- trading

func _trade(cohort: Cohort, state: GameState, net: Dictionary[StringName, int]) -> void:
	var worth: int = _worth(cohort, state)
	var wanted: Dictionary[StringName, float] = {}
	if worth > 0:
		wanted = _weights(cohort.strategy, state)
	var ids: Array[StringName] = []
	for asset_id: StringName in cohort.held:
		ids.append(asset_id)
	for asset_id: StringName in wanted:
		if asset_id not in ids:
			ids.append(asset_id)
	ids.sort_custom(_by_text)
	for asset_id: StringName in ids:
		var row: StalkState = state.stalk_by_id(asset_id)
		if row == null or row.is_bankrupt or row.price <= 0:
			continue
		var target: int = int(wanted.get(asset_id, 0.0) * float(worth) / float(row.price))
		var have: int = cohort.held.get(asset_id, 0)
		var move: int = int(float(target - have) * speed)
		if move == 0 and target != have and speed >= 1.0:
			move = target - have
		if move == 0:
			continue
		cohort.held[asset_id] = have + move
		if cohort.held[asset_id] == 0:
			cohort.held.erase(asset_id)
		cohort.cash -= move * row.price
		net[asset_id] = net.get(asset_id, 0) + move


## The fraction of worth a strategy wants in each asset. Negative is short.
func _weights(strategy: NpcStrategy.Value, state: GameState) -> Dictionary[StringName, float]:
	var weights: Dictionary[StringName, float] = {}
	var on: float = 1.0 - hedge
	match strategy:
		NpcStrategy.Value.INDEXER:
			_add(weights, EarningsMarket.INDEX_ID, 1.0)
			return weights
		NpcStrategy.Value.PANIC:
			if state.market.last_mood == MarketMood.Value.BEAR:
				_add(weights, EarningsMarket.BOND_ID, 1.0)
				return weights
			var alive: Array[StringName] = ranked(NpcStrategy.Value.INDEXER, state)
			for asset_id: StringName in alive:
				_add(weights, asset_id, on / float(alive.size()))
			_add(weights, EarningsMarket.INDEX_ID, hedge)
			return weights
		NpcStrategy.Value.SHORT:
			_spread(weights, ranked(strategy, state), -on)
			_add(weights, EarningsMarket.INDEX_ID, hedge)
			return weights
	_spread(weights, ranked(strategy, state), on)
	var neighbor: NpcStrategy.Value = NEIGHBOR[strategy]
	_add(weights, EarningsMarket.INDEX_ID, hedge * 0.5)
	_spread(weights, ranked(neighbor, state), hedge * 0.5)
	return weights


## `amount` spread over the top `picks` of `order`, weights K, K-1, ..., 1.
func _spread(weights: Dictionary[StringName, float], order: Array[StringName], amount: float) -> void:
	var top: Array[StringName] = order.slice(0, picks)
	if top.is_empty():
		_add(weights, EarningsMarket.INDEX_ID, absf(amount))
		return
	var n: int = top.size()
	var total: float = float(n * (n + 1)) / 2.0
	for place: int in n:
		_add(weights, top[place], amount * float(n - place) / total)


static func _add(weights: Dictionary[StringName, float], asset_id: StringName, amount: float) -> void:
	weights[asset_id] = weights.get(asset_id, 0.0) + amount


## Living companies, best first by the strategy's score, as the desk scores
## them (`NpcDesk.target_for`), ties by id. INDEXER here means "every living
## company, in id order".
static func ranked(strategy: NpcStrategy.Value, state: GameState) -> Array[StringName]:
	var scored: Array[Array] = []
	for company: CompanyState in state.market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		if row == null or row.is_bankrupt or row.price <= 0:
			continue
		var eps: float = company.earnings_per_share()
		match strategy:
			NpcStrategy.Value.VALUE:
				if eps > 0.0:
					scored.append([float(company.price) / eps, company.id])
			NpcStrategy.Value.SHORT:
				if eps > 0.0 and not company.in_squeeze():
					scored.append([-float(company.price) / eps, company.id])
			NpcStrategy.Value.MOMENTUM:
				scored.append([-float(row.last_yearly_change), company.id])
			NpcStrategy.Value.CONTRARIAN:
				scored.append([float(row.last_yearly_change), company.id])
			NpcStrategy.Value.INCOME:
				scored.append([-float(company.dividend_tenths()) / float(company.price), company.id])
			NpcStrategy.Value.GROWTH:
				var growth: float = company.profit_growth_percent()
				if not is_nan(growth):
					scored.append([-growth, company.id])
			_:
				scored.append([0.0, company.id])
	scored.sort_custom(_score_then_text)
	var order: Array[StringName] = []
	for entry: Array in scored:
		order.append(entry[1])
	return order


static func _score_then_text(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	return String(a[1]) < String(b[1])


static func _by_text(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)
