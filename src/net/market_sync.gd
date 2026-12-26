class_name MarketSync
extends RefCounted
## The StalkleHeads half of the wire: a match's market in the snapshot, and a
## year as its inputs. `StateSync` calls this; nothing else does. A base-game
## match has no market, so nothing here is ever reached and the base game's
## wire is exactly what it was (docs/stalkleheads-design.md §9, decisions.md
## D176-D178).
##
## All static, all pure, built-in types only, for the reasons at the top of
## `state_sync.gd`.
##
## **Inputs travel, readouts are derived (design §9.1).** The two halves apply
## that rule differently, because they are answering different questions.
##
## - **The snapshot** carries the market's *state*: every number the next year
##   or the desk reads that cannot be worked out from the others - revenue,
##   margin, shares, regime, event carry, flow, every NPC trader's book, the
##   flow input, each company's squeeze, and next year's kept earnings draws
##   (`KeptDraws`, D205). It does not carry profit, the multiple, fair
##   value or anything else `CompanyState.derive_readouts` rebuilds. It must be
##   enough on its own for a client to take the match over (D105).
## - **The year record** carries only the year's *draws* - the industry rolls,
##   each company's regime and growth roll, the net shares its price read, the
##   squeeze and the market news - plus what the desk did. A client replays the year
##   from the market before it (`EarningsYearResolver.replay_year`), and every
##   price change, ledger, index move, mood and dividend comes out of that.
##
## **Packed rows, not dictionaries (design §9.2).** A dictionary pays for its
## key strings every time it is sent. Here each block is a packed array in a
## fixed field order, and position says what a number is: the third company is
## the third in `EarningsMarket.companies`, the fifth board row is the fifth in
## the snapshot's `stalks`. That only works if both ends hold the same content
## in the same order, so every snapshot carries `content_key` and a client
## whose own key differs refuses it, as `apply_state` refuses an unknown stalk.
##
## Integers go as `PackedInt32Array`, 4 bytes each, unless one of them does not
## fit, in which case that one block goes as `PackedInt64Array` (`pack`).
## Ratios go as `PackedFloat64Array`: they are `float` in `sim` (decisions.md
## D130), and 64 bits is the only width that arrives as the same number.


## What the market block holds, per company, as reals and as integers. **The
## order is the wire format**: change it and old and new builds disagree about
## what every number means. `test_wire.gd` pins both widths.
const COMPANY_REALS: int = 6   # revenue, margin_percent, profit_before_season, revenue_growth_percent, event_carry, flow
const COMPANY_INTS: int = 9    # shares_outstanding, regime, years_in_regime, growth_roll, event_delta, price, did_split, squeeze_premium, squeeze_remaining_percent
const MARKET_REALS: int = 4    # sentiment, sentiment_used, fund_level, tide

## Next year's kept draws (`KeptDraws`, decisions.md D205), when there are
## any: each industry's swing in `EarningsMarket.industries` order, then per
## company its regime and growth roll, -1 and 0 for a company with none (one
## already bankrupt). An empty block means none: before the match is opened,
## or after its last year.
const NEXT_COMPANY_INTS: int = 2

## And after the companies, for the whole market: the tide's roll (D387).
const NEXT_MARKET_INTS: int = 1

## A year record's integers per company: regime, growth roll, net shares priced.
const YEAR_COMPANY_INTS: int = 3

## A year record's integers per NPC trader: appetite, target row, action.
const YEAR_TRADER_INTS: int = 3

## A refused snapshot says this, in the same words whatever was wrong with it.
const MISMATCH: String = "The host's StalkleHeads content is not this build's — host is running different content."
const MALFORMED: String = "Malformed StalkleHeads market."


# ------------------------------------------------------------- the snapshot

## The market block of a snapshot. `state.market` must be set.
static func encode_market(state: GameState) -> Dictionary:
	var market: EarningsMarket = state.market
	var reals: PackedFloat64Array = [market.sentiment, market.sentiment_used, market.fund_level, market.tide]
	var company_ints: Array[int] = []
	for company: CompanyState in market.companies:
		reals.append_array([
			company.revenue, company.margin_percent, company.profit_before_season,
			company.revenue_growth_percent, company.event_carry, company.flow,
		])
		company_ints.append_array([
			company.shares_outstanding, int(company.regime), company.years_in_regime,
			company.growth_roll, company.event_delta, company.price, int(company.did_split),
			company.squeeze_premium, company.squeeze_remaining_percent,
		])
	var industry_rolls: Array[int] = []
	for industry: IndustryState in market.industries:
		reals.append(industry.performance)
		industry_rolls.append(industry.roll)

	var flow: Array[int] = []
	for row: StalkState in state.stalks:
		flow.append(market.net_shares_traded.get(row.id, 0))

	return {
		"content": market.content_key,
		"mood": int(market.last_mood),
		"reals": reals,
		"companies": pack(company_ints),
		"industries": pack(industry_rolls),
		"flow": pack(flow),
		"desk": pack(_encode_desk(market.desk, state)),
		"next": pack(_encode_next(market)),
	}


## Applies a market block onto `state`, whose board (`state.stalks`) the same
## snapshot has already set. Builds the market from `library` if the replica
## has none. Returns a reason if it could not be applied, or an empty string.
static func apply_market(state: GameState, data: Dictionary, library: ContentLibrary) -> String:
	if state.market == null:
		state.market = EarningsMarket.from_library(library)
	var market: EarningsMarket = state.market
	if int(data.get("content", 0)) != market.content_key:
		return MISMATCH

	var reals: PackedFloat64Array = _reals(data.get("reals"))
	var company_ints: PackedInt64Array = ints_of(data.get("companies"))
	var industry_rolls: PackedInt64Array = ints_of(data.get("industries"))
	var flow: PackedInt64Array = ints_of(data.get("flow"))
	var companies: int = market.companies.size()
	var industries: int = market.industries.size()
	var sizes_match: bool = reals.size() == MARKET_REALS + companies * COMPANY_REALS + industries
	sizes_match = sizes_match and company_ints.size() == companies * COMPANY_INTS
	sizes_match = sizes_match and industry_rolls.size() == industries
	sizes_match = sizes_match and flow.size() == state.stalks.size()
	if not sizes_match:
		return MALFORMED

	market.sentiment = reals[0]
	market.sentiment_used = reals[1]
	market.fund_level = reals[2]
	market.tide = reals[3]
	market.last_mood = MarketMood.Value.BEAR
	if int(data.get("mood", 0)) == int(MarketMood.Value.BULL):
		market.last_mood = MarketMood.Value.BULL

	for index: int in industries:
		var industry: IndustryState = market.industries[index]
		industry.performance = reals[MARKET_REALS + companies * COMPANY_REALS + index]
		industry.roll = int(industry_rolls[index])

	for index: int in companies:
		if state.year == 0:
			# A company that has had no earnings season is its profile's, as
			# the host built it; nothing about it is derived (see below).
			market.companies[index] = CompanyState.new(market.companies[index].profile)
		var company: CompanyState = market.companies[index]
		var at: int = MARKET_REALS + index * COMPANY_REALS
		company.revenue = reals[at]
		company.margin_percent = reals[at + 1]
		company.profit_before_season = reals[at + 2]
		company.revenue_growth_percent = reals[at + 3]
		company.event_carry = reals[at + 4]
		company.flow = reals[at + 5]
		at = index * COMPANY_INTS
		company.shares_outstanding = int(company_ints[at])
		company.regime = EarningsRegime.Value.STEADY
		var regime: int = int(company_ints[at + 1])
		if regime >= 0 and regime < EarningsRegime.ALL.size():
			company.regime = EarningsRegime.ALL[regime]
		company.years_in_regime = int(company_ints[at + 2])
		company.growth_roll = int(company_ints[at + 3])
		company.event_delta = int(company_ints[at + 4])
		company.price = int(company_ints[at + 5])
		company.did_split = company_ints[at + 6] != 0
		company.squeeze_premium = int(company_ints[at + 7])
		company.squeeze_remaining_percent = int(company_ints[at + 8])
		if state.year > 0:
			var row: StalkState = state.stalk_by_id(company.id)
			company.derive_readouts(
				market.sentiment_used,
				market.performance_of(company),
				row == null or row.is_bankrupt,
				market.tide,
			)

	market.net_shares_traded = {}
	for index: int in state.stalks.size():
		if flow[index] != 0:
			market.net_shares_traded[state.stalks[index].id] = int(flow[index])

	if not _apply_desk(market.desk, ints_of(data.get("desk")), state):
		return MALFORMED
	if not _apply_next(market, ints_of(data.get("next"))):
		return MALFORMED
	return ""


static func _encode_next(market: EarningsMarket) -> Array[int]:
	var out: Array[int] = []
	var draws: KeptDraws = market.next_draws
	if draws == null:
		return out
	for industry: IndustryState in market.industries:
		out.append(draws.industry_rolls.get(industry.id, 0))
	for company: CompanyState in market.companies:
		if draws.regimes.has(company.id):
			out.append_array([int(draws.regimes[company.id]), draws.growth_rolls.get(company.id, 0)])
		else:
			out.append_array([-1, 0])
	out.append(draws.tide_roll)
	return out


## Next year's draws back from `_encode_next`. False if the block is the wrong
## size or names a regime that does not exist.
static func _apply_next(market: EarningsMarket, data: PackedInt64Array) -> bool:
	market.next_draws = null
	if data.is_empty():
		return true
	var industries: int = market.industries.size()
	if data.size() != industries + market.companies.size() * NEXT_COMPANY_INTS + NEXT_MARKET_INTS:
		return false
	var draws: KeptDraws = KeptDraws.new()
	draws.tide_roll = int(data[data.size() - 1])
	for index: int in industries:
		draws.industry_rolls[market.industries[index].id] = int(data[index])
	for index: int in market.companies.size():
		var at: int = industries + index * NEXT_COMPANY_INTS
		var regime: int = int(data[at])
		if regime == -1:
			continue
		if regime < 0 or regime >= EarningsRegime.ALL.size():
			return false
		var company_id: StringName = market.companies[index].id
		draws.regimes[company_id] = EarningsRegime.ALL[regime]
		draws.growth_rolls[company_id] = int(data[at + 1])
	market.next_draws = draws
	return true


## Every trader's book: `[cash, holdings, (row, shares) x holdings, shorts,
## (company, shares) x shorts]`, traders in the desk's sorted order. Sparse,
## because a trader holds one thing at a time and almost nothing is short: a
## dense row per board stalk would be twenty numbers to say one.
static func _encode_desk(desk: NpcDesk, state: GameState) -> Array[int]:
	var out: Array[int] = []
	var row_of: Dictionary[StringName, int] = _row_positions(state)
	var company_of: Dictionary[StringName, int] = _company_positions(state.market)
	for trader: NpcTraderState in desk.traders:
		out.append(trader.cash)
		var held: Array[StringName] = trader.held_ids()
		out.append(held.size())
		for stalk_id: StringName in held:
			out.append_array([row_of.get(stalk_id, -1), trader.shares_of(stalk_id)])
		var shorted: Array[StringName] = trader.shorted_ids()
		out.append(shorted.size())
		for company_id: StringName in shorted:
			out.append_array([company_of.get(company_id, -1), trader.short_of(company_id)])
	return out


static func _apply_desk(desk: NpcDesk, data: PackedInt64Array, state: GameState) -> bool:
	var reader: IntReader = IntReader.new(data)
	var companies: Array[CompanyState] = state.market.companies
	for trader: NpcTraderState in desk.traders:
		trader.cash = reader.next()
		trader.holdings.clear()
		for _held: int in reader.count(state.stalks.size()):
			var row: int = reader.position(state.stalks.size())
			var shares: int = reader.next()
			if reader.ok:
				trader.set_shares(state.stalks[row].id, shares)
		trader.shorts.clear()
		for _shorted: int in reader.count(companies.size()):
			var company: int = reader.position(companies.size())
			var shares: int = reader.next()
			if reader.ok:
				trader.set_short(companies[company].id, shares)
	return reader.ok and reader.is_done()


# ------------------------------------------------------------ the year record

## Adds a StalkleHeads year's inputs to `data`, the year as `StateSync` encoded
## it, and removes what the inputs determine: every row's change and the mood.
## What stays is what the market cannot rebuild - the market news id (as
## `news_id`, beside the block) and the
## players' part (dividends, loans, net worths, standings), as the base game
## sends them.
##
## The inputs, one packed block in this order (D178):
##
## | Block | Integers |
## |---|---|
## | industries | count, then each industry's roll |
## | companies | count, then per company: regime, growth roll, net shares priced (`YEAR_COMPANY_INTS`); zeros for a company already bankrupt |
## | tide | the market tide's roll (D387) |
## | squeeze | the roll, the hold roll, 1 if it fired, the lift, the flagged count, each flagged company's position |
## | desk | trader count, then per trader: appetite, target row (-1 for none), action (`YEAR_TRADER_INTS`) |
## | desk flow | count, then (row, net shares) for each row the desk traded |
## | desk trades | count, then (trader position, row, shares) for each trade (D255) |
static func encode_year_into(data: Dictionary, result: EarningsYearResult, state: GameState) -> void:
	data.erase("stalk_changes")
	data.erase("mood")
	var market: EarningsMarket = state.market
	var row_of: Dictionary[StringName, int] = _row_positions(state)
	var company_of: Dictionary[StringName, int] = _company_positions(market)
	var out: Array[int] = []

	out.append(market.industries.size())
	for industry: IndustryState in market.industries:
		out.append(result.industry_rolls.get(industry.id, 0))

	out.append(market.companies.size())
	for company: CompanyState in market.companies:
		out.append_array([
			int(result.regimes.get(company.id, 0)),
			result.growth_rolls.get(company.id, 0),
			result.net_shares_priced.get(company.id, 0),
		])

	out.append(result.tide_roll)
	out.append_array([
		result.squeeze_roll, result.squeeze_end_roll, result.squeeze_drift_roll, result.squeeze_cover_roll,
		int(result.squeezed), result.squeeze_spike,
		result.short_interest_flagged.size(),
	])
	for company_id: StringName in result.short_interest_flagged:
		out.append(company_of.get(company_id, -1))

	var desk: NpcDeskYear = result.desk
	if desk == null:
		desk = NpcDeskYear.new()
	out.append(desk.trader_ids.size())
	for trader_id: StringName in desk.trader_ids:
		var target: StringName = desk.targets.get(trader_id, &"")
		out.append_array([
			desk.appetites.get(trader_id, 0),
			row_of.get(target, -1),
			int(desk.actions.get(trader_id, NpcTraderDefinition.Situation.HELD)),
		])
	var traded: Array[StringName] = []
	for stalk_id: StringName in desk.net_shares:
		traded.append(stalk_id)
	traded.sort_custom(_by_row.bind(row_of))
	out.append(traded.size())
	for stalk_id: StringName in traded:
		out.append_array([row_of.get(stalk_id, -1), desk.net_shares[stalk_id]])

	# What each trader traded, for the chatter (D255): traders in the order
	# they acted, each one's stalks in board order.
	var entries: Array[int] = []
	for position: int in desk.trader_ids.size():
		var by_stalk: Dictionary = desk.trades.get(desk.trader_ids[position], {})
		var stalk_ids: Array[StringName] = []
		for stalk_id: StringName in by_stalk:
			stalk_ids.append(stalk_id)
		stalk_ids.sort_custom(_by_row.bind(row_of))
		for stalk_id: StringName in stalk_ids:
			entries.append_array([position, row_of.get(stalk_id, -1), by_stalk[stalk_id]])
	@warning_ignore("integer_division")
	out.append(entries.size() / 3)
	out.append_array(entries)

	data["inputs"] = pack(out)
	if result.market_news != null:
		data["news_id"] = String(result.market_news.id)
	# The whisper sources' reputation (D304): the host's, because it reads
	# every player's personal whispers. Each person's word, then each meter.
	var reputation: SourceReputation = result.source_reputation
	if reputation != null:
		var packed: Array[int] = []
		for word: WhisperRules.Source in reputation.words:
			packed.append(int(word))
		packed.append_array(reputation.meters)
		data["reputation"] = pack(packed)


## A StalkleHeads year back from its record, replayed on `replay`: a match
## standing where the host's stood before the year (`EarningsMarket.
## replay_state`, or a fresh year-0 match for the first year of a welcome).
## `replay` is moved on to the end of the year, so a caller rebuilding a whole
## history passes the same one for every year in turn.
##
## `result` already holds the players' part, decoded by `StateSync`. Returns a
## reason if the record could not be used, or an empty string.
static func decode_year_into(
	result: EarningsYearResult,
	data: Dictionary,
	library: ContentLibrary,
	replay: GameState,
) -> String:
	var market: EarningsMarket = replay.market
	var reader: IntReader = IntReader.new(ints_of(data.get("inputs")))

	if reader.next() != market.industries.size():
		return MISMATCH
	for industry: IndustryState in market.industries:
		result.industry_rolls[industry.id] = reader.next()

	if reader.next() != market.companies.size():
		return MISMATCH
	for company: CompanyState in market.companies:
		var regime: int = reader.next()
		var roll: int = reader.next()
		var priced: int = reader.next()
		var row: StalkState = replay.stalk_by_id(company.id)
		if row == null or row.is_bankrupt:
			continue
		if regime < 0 or regime >= EarningsRegime.ALL.size():
			return MALFORMED
		result.regimes[company.id] = EarningsRegime.ALL[regime]
		result.growth_rolls[company.id] = roll
		result.net_shares_priced[company.id] = priced

	result.tide_roll = reader.next()
	result.squeeze_roll = reader.next()
	result.squeeze_end_roll = reader.next()
	result.squeeze_drift_roll = reader.next()
	result.squeeze_cover_roll = reader.next()
	result.squeezed = reader.next() != 0
	result.squeeze_spike = reader.next()
	for _flagged: int in reader.count(market.companies.size()):
		var position: int = reader.position(market.companies.size())
		if reader.ok:
			result.short_interest_flagged.append(market.companies[position].id)

	var desk: NpcDeskYear = NpcDeskYear.new()
	var trader_ids: Array[StringName] = []
	for trader: NpcTraderState in market.desk.traders:
		trader_ids.append(trader.id)
	if reader.next() != trader_ids.size():
		return MISMATCH
	for trader_id: StringName in trader_ids:
		desk.trader_ids.append(trader_id)
		desk.appetites[trader_id] = reader.next()
		var target: int = reader.next()
		desk.targets[trader_id] = &""
		if target >= 0 and target < replay.stalks.size():
			desk.targets[trader_id] = replay.stalks[target].id
		desk.actions[trader_id] = _situation(reader.next())
	for _traded: int in reader.count(replay.stalks.size()):
		var row: int = reader.position(replay.stalks.size())
		var shares: int = reader.next()
		if reader.ok:
			desk.net_shares[replay.stalks[row].id] = shares
	for _trade: int in reader.count(trader_ids.size() * replay.stalks.size()):
		var position: int = reader.position(trader_ids.size())
		var row: int = reader.position(replay.stalks.size())
		var shares: int = reader.next()
		if reader.ok:
			var trader_id: StringName = trader_ids[position]
			if not desk.trades.has(trader_id):
				desk.trades[trader_id] = {}
			desk.trades[trader_id][replay.stalks[row].id] = shares
	result.desk = desk

	if not reader.ok or not reader.is_done():
		return MALFORMED

	# The market news, by id. The squeeze needs nothing looked up: its fields
	# above are all a replay reads.
	var news_id: StringName = StringName(data.get("news_id", ""))
	if not news_id.is_empty():
		result.market_news = library.playable_news().market_news_by_id(news_id)
		if result.market_news == null:
			return MISMATCH

	if data.has("reputation"):
		var reason: String = _decode_reputation(result, ints_of(data.get("reputation")))
		if not reason.is_empty():
			return reason

	EarningsYearResolver.new(null).replay_year(replay, result)
	return ""


## The year's whisper-source reputation (D304), as `encode_year_into` packs
## it: five words, then five meters.
static func _decode_reputation(result: EarningsYearResult, packed: PackedInt64Array) -> String:
	var count: int = WhisperRules.ALL_SOURCES.size()
	if packed.size() != count * 2:
		return MALFORMED
	var table: SourceReputation = SourceReputation.new()
	for index: int in count:
		var word: int = packed[index]
		if word < 0 or word >= count:
			return MALFORMED
		table.words.append(WhisperRules.ALL_SOURCES[word])
	for index: int in count:
		table.meters.append(packed[count + index])
	result.source_reputation = table
	return ""


# ----------------------------------------------------------------- helpers

## Integers as the narrowest packed array that holds them all exactly.
static func pack(values: Array[int]) -> Variant:
	var fits: bool = true
	for value: int in values:
		if value < -2147483648 or value > 2147483647:
			fits = false
			break
	if fits:
		return PackedInt32Array(values)
	return PackedInt64Array(values)


## A packed integer block as received, or empty for anything else. Accepts
## either width, since `pack` may have sent either.
static func ints_of(source: Variant) -> PackedInt64Array:
	if source is PackedInt32Array:
		var narrow: PackedInt32Array = source
		var wide: PackedInt64Array = []
		wide.resize(narrow.size())
		for index: int in narrow.size():
			wide[index] = narrow[index]
		return wide
	if source is PackedInt64Array:
		return source
	return PackedInt64Array()


## A packed real block as received, or empty. Only 64-bit: a 32-bit array would
## arrive as different numbers, which is worse than refusing it.
static func _reals(source: Variant) -> PackedFloat64Array:
	if source is PackedFloat64Array:
		return source
	return PackedFloat64Array()


static func _row_positions(state: GameState) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for index: int in state.stalks.size():
		out[state.stalks[index].id] = index
	return out


static func _company_positions(market: EarningsMarket) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for index: int in market.companies.size():
		out[market.companies[index].id] = index
	return out


static func _by_row(a: StringName, b: StringName, row_of: Dictionary[StringName, int]) -> bool:
	return row_of.get(a, -1) < row_of.get(b, -1)


static func _situation(value: int) -> NpcTraderDefinition.Situation:
	for situation: NpcTraderDefinition.Situation in NpcTraderDefinition.Situation.values():
		if int(situation) == value:
			return situation
	return NpcTraderDefinition.Situation.HELD


## Reads a packed block front to back, remembering whether it ever ran short or
## met a number out of range, so a decoder can read the whole layout and check
## once at the end instead of after every field.
class IntReader:
	extends RefCounted

	var ok: bool = true
	var _data: PackedInt64Array
	var _at: int = 0

	func _init(data: PackedInt64Array) -> void:
		_data = data

	## The next integer, or 0 once the block has run out.
	func next() -> int:
		if _at >= _data.size():
			ok = false
			return 0
		var value: int = _data[_at]
		_at += 1
		return value

	## A count of entries to follow, which must be between 0 and `limit`. An
	## impossible count reads as none, and marks the block bad.
	func count(limit: int) -> int:
		var value: int = next()
		if value < 0 or value > limit:
			ok = false
			return 0
		return value

	## A position in a list of `size` things. Out of range marks the block bad.
	func position(size: int) -> int:
		var value: int = next()
		if value < 0 or value >= size:
			ok = false
			return 0
		return value

	func is_done() -> bool:
		return _at == _data.size()
