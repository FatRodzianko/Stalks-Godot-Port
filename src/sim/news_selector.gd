class_name NewsSelector
extends RefCounted
## Chooses a StalkleHeads year's news: a headline and an industry report per
## industry, earnings commentary and company news per company and each NPC
## trader's chatter (docs/stalkleheads-design.md §8.2); and, heard at each
## year's end about the next, the whispers (§8.4, `whispers_for`). Pure: no
## nodes, no autoloads, and no draw from the match's own generator. The one
## kind of news that moves prices, market news, is the economy's to choose
## (`MarketNewsRules`).
##
## **How a line is chosen (§8.2).** For each slot, gather every line whose
## conditions match this year and whose chain allows it (D210, D347: what it
## requires shown since it last was, its story not left unfinished, not spent
## if it plays once, `ChainRules`); if any of those is a follow-up - a line that
## requires another - draw from the follow-ups; otherwise prefer the lines
## written for this exact industry, company or trader, then (company news and
## company whispers, D243) those written for any company of its industry, then
## the general ones; then draw one. **If nothing matches, the slot stays empty**: no generic line
## stands in.
##
## **Same-year followers come before all of that (D244).** A line whose
## `requires_same_year` were all drawn this year - the year's market news
## first, then each line as it is drawn - comes first for its slot, if its own
## conditions fit; every year they are, at most once a year. Otherwise it is
## not drawn at all. An "(any)" follower is drawn for its leader's target
## (`SameYearRules`).
##
## **The bag, kept in the history (decisions.md D200).** Lines are drawn
## without replacement the way `EventPool` draws events: among the matching
## lines, only those drawn the fewest times so far in this match are eligible,
## so no line comes round again until every other line that could fill that
## slot has had its turn. The counts are read from the earlier years' news,
## which every peer already holds - so, unlike the event bags (D177), nothing
## has to be kept in the market or sent in the snapshot.
##
## **Its own generator, seeded from the year (D200).** Each year's draws come
## from a `RandomNumberGenerator` seeded with a hash of the year's own draws
## (its number, the squeeze roll, the industry rolls and the companies' growth
## rolls) - the inputs every peer receives for the year anyway (D178). So the
## news is the same on the host, on every client, on a player who rejoins and
## on a host that takes over, and **choosing it never moves the match**: the
## match's generator is not touched, so prices are what they were before news
## existed. That is the property the NPC-thoughts note in design §14 asks of
## anything presentational.
##
## **Lazily, and once.** `news_for` works a year out the first time a screen
## asks, keeps it on the year's `EarningsYearResult.news`, and works out any
## earlier year still missing first, because a year's bag reads theirs.


## Ordinary whispers every player hears at the end of each year, the same for
## all (design §8.5, decisions.md D245).
const SHARED_WHISPERS_PER_YEAR: int = 1

## Ordinary whispers each player alone hears at the end of each year, on top
## of the shared one and about a different subject (D245). So a player hears
## two ordinary whispers a round, as before.
const PERSONAL_WHISPERS_PER_YEAR: int = 1

## Every squeeze and crash whisper is from this source (D214, D220): neither a
## squeeze nor its end is ever certain.
const SQUEEZE_WHISPER_SOURCE: WhisperRules.Source = WhisperRules.Source.QUESTIONABLE

## The first year at whose end whispers are heard. Not 0: trading opens in
## year 1, so a whisper about year 1 could not be acted on (D207).
const FIRST_WHISPER_YEAR: int = 1

## Move band edges, in percent (§8.1): CRASH at or below -15, DOWN below -3,
## FLAT from -3 to +3, UP below +15, SURGE at or above +15. For an industry,
## and every movement condition on an industry.
const CRASH_AT: float = -15.0
const FLAT_FROM: float = -3.0
const FLAT_TO: float = 3.0
const SURGE_AT: float = 15.0

## The market index's own CRASH and SURGE edges (decisions.md D401): the index
## crashes at -25 or below and surges at +25 or above. Its DOWN, FLAT and UP
## edges are the ones above. The market tide (D387) moves every company the
## same way, so the index moves about twice as far as before it; at 15 a crash
## or surge market headline came up in 44 years in 100 where it had been 17.
## At 25 it is 19. Used by market news and the index's mark in the holdings.
const MARKET_CRASH_AT: float = -25.0
const MARKET_SURGE_AT: float = 25.0

## A company's own CRASH and SURGE edges (decisions.md D429): -35 or below,
## +35 or above; its DOWN, FLAT and UP edges are the ones above. One company
## moves far more than an industry or the market: at 15, 68 company-years in
## 100 were a crash or a surge, the most common outcome, so they meant little.
## At 35 it is 36, and DOWN and UP are each more common than either. Used by
## company news, every movement condition on a company, and a company's mark
## in the holdings.
const COMPANY_CRASH_AT: float = -35.0
const COMPANY_SURGE_AT: float = 35.0

## Surprise band edges: revenue growth this many points from what the regime
## leads one to expect (`expected_growth`) is BETTER or WORSE; this many is
## MUCH so (D202).
const SURPRISE_POINTS: float = 3.0
const MUCH_SURPRISE_POINTS: float = 8.0

## The tokens a line may contain, filled in when it is chosen.
const COMPANY_TOKEN: String = "{company}"
const INDUSTRY_TOKEN: String = "{industry}"
const TRADER_TOKEN: String = "{trader}"
## In chatter: the stalks a trader bought, sold, shorted or covered that year,
## by ticker, comma-separated (decisions.md D255). Empty when it did none.
const BOUGHT_TOKEN: String = "{bought}"
const SOLD_TOKEN: String = "{sold}"
const SHORTED_TOKEN: String = "{shorted}"
const COVERED_TOKEN: String = "{covered}"
## Every token a chatter line may use.
const CHATTER_TOKENS: Array[String] = [
	TRADER_TOKEN, COMPANY_TOKEN, BOUGHT_TOKEN, SOLD_TOKEN, SHORTED_TOKEN, COVERED_TOKEN,
]


## The latest year's news, or null before year 1 or outside StalkleHeads.
static func latest(state: GameState) -> YearNews:
	if state == null or state.market == null:
		return null
	var latest_result: YearResult = state.latest_result()
	if latest_result == null:
		return null
	return news_for(state, latest_result.year)


## `year`'s news, worked out now if no screen has asked for it before. Null for
## a year not played.
static func news_for(state: GameState, year: int) -> YearNews:
	if state.market == null:
		return null
	var target: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if target == null:
		return null
	if target.news != null:
		return target.news
	var counts: Dictionary[StringName, int] = {}
	var shown: Dictionary[StringName, int] = {}
	for each: int in range(1, year + 1):
		var result: EarningsYearResult = MarketReadouts.result_for_year(state, each)
		if result == null:
			continue
		if result.news == null:
			result.news = select(state, result, counts, shown)
		for id: StringName in result.news.drawn:
			counts[id] = counts.get(id, 0) + 1
			shown[id] = each
		_add_shown_in(state, each, shown)
	return target.news


## Every news line shown in years 1 to `last_year`, with the last year it was:
## each year's news, its market news and the whispers heard at its end. What a
## line's chain is checked against (D210, D347): a line may follow one shown in
## an earlier year, never one shown in its own.
static func shown_through(state: GameState, last_year: int) -> Dictionary[StringName, int]:
	var shown: Dictionary[StringName, int] = {}
	for year: int in range(1, last_year + 1):
		var news: YearNews = news_for(state, year)
		if news != null:
			for id: StringName in news.drawn:
				shown[id] = year
		_add_shown_in(state, year, shown)
	return shown


## Records year `year`'s market news and the whispers heard at its end in
## `shown` as last shown that year.
static func _add_shown_in(state: GameState, year: int, shown: Dictionary[StringName, int]) -> void:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if result != null and result.market_news != null:
		shown[result.market_news.id] = year
	var round: WhisperRound = whispers_for(state, year)
	if round != null:
		for id: StringName in round.drawn:
			shown[id] = year


## One year's news, given how many times each line was drawn before it and
## which lines were shown in earlier years. Public for tests; screens use
## `news_for`.
static func select(
	state: GameState,
	result: EarningsYearResult,
	counts: Dictionary[StringName, int],
	shown: Dictionary[StringName, int] = {},
) -> YearNews:
	var news: YearNews = YearNews.new()
	news.year = result.year
	var content: NewsContent = state.market.news
	if content == null:
		return news
	var pick: Pick = Pick.new(counts, ChainRules.new(content, shown), rng_for(result))
	pick.know_lines(content)
	pick.moves = NewsMoves.of_played_year(result)
	if result.market_news != null:
		pick.this_year[result.market_news.id] = true
	_select_reports(state, content, result, pick, news)
	_write_industry_reports(state, result, news)
	_write_earnings(state, result, news)
	_select_company_news(state, content, result, pick, news)
	_select_chatter(state, content, result, pick, news)
	return news


## What every draw in a year needs: the bag's counts, the chains as the
## earlier years left them, the year's own generator, and what has been drawn
## so far this year.
class Pick:
	extends RefCounted
	var counts: Dictionary[StringName, int] = {}
	var chains: ChainRules
	var rng: RandomNumberGenerator
	## The ids drawn so far this year, its market news included: what a
	## same-year follower's leaders are checked against (D244).
	var this_year: Dictionary[StringName, bool] = {}
	## Every line by id, for a follower's leaders' targets. Filled only when
	## some line has `requires_same_year`.
	var line_by_id: Dictionary[StringName, Resource] = {}
	## The moves the lines' movement conditions read (D302).
	var moves: NewsMoves = NewsMoves.new()

	func _init(
		bag_counts: Dictionary[StringName, int],
		chains_before: ChainRules,
		generator: RandomNumberGenerator,
	) -> void:
		counts = bag_counts
		chains = chains_before
		rng = generator

	## Notes every line by id, if any line follows another in the same year.
	func know_lines(content: NewsContent) -> void:
		for line: Resource in content.all_lines():
			if not SameYearRules.leaders_of(line).is_empty():
				for each: Resource in content.all_lines():
					line_by_id[each.get("id")] = each
				return

	## Whether `line` follows others in the same year (D244). Such a line is
	## only ever drawn as one, from `choose`'s `leading`.
	func is_same_year(line: Resource) -> bool:
		return not SameYearRules.leaders_of(line).is_empty()

	## Whether the same-year follower `line` is drawn for `subject` now: every
	## line it requires in the same year has been drawn this year, it has not,
	## and `subject` is its target. Chatter has no target and fits any trader
	## its own conditions fit.
	func follows_here(line: Resource, subject: StringName) -> bool:
		if this_year.has(line.get("id")):
			return false
		for leader: StringName in SameYearRules.leaders_of(line):
			if not this_year.has(leader):
				return false
		if line is NpcChatter:
			return true
		return SameYearRules.target_of(line, line_by_id) == subject

	## One line from the candidates written for this subject (`own`), for any
	## company of its industry (`in_industry`, D243) and for any (`general`):
	## same-year followers whose leaders were drawn this year (`leading`,
	## D244) first, then waiting follow-ups (D210, D347), then own, then
	## in_industry, then general. Each list is in id order, and they
	## are met in that order, so the draw is the same on every machine. What
	## is chosen counts as drawn this year.
	func choose(
		own: Array[Resource],
		general: Array[Resource],
		in_industry: Array[Resource] = [],
		leading: Array[Resource] = [],
	) -> Resource:
		var chosen: Resource = _choose(own, general, in_industry, leading)
		if chosen != null:
			this_year[chosen.get("id")] = true
		return chosen

	func _choose(
		own: Array[Resource],
		general: Array[Resource],
		in_industry: Array[Resource],
		leading: Array[Resource],
	) -> Resource:
		var leading_ready: Array[Resource] = _ready_of(leading)
		if not leading_ready.is_empty():
			return NewsSelector._draw(leading_ready, counts, rng, chains)
		var own_ready: Array[Resource] = _ready_of(own)
		var industry_ready: Array[Resource] = _ready_of(in_industry)
		var general_ready: Array[Resource] = _ready_of(general)
		var follow_ups: Array[Resource] = []
		for line: Resource in own_ready + industry_ready + general_ready:
			if chains.is_waiting_follow_up(line):
				follow_ups.append(line)
		if not follow_ups.is_empty():
			return NewsSelector._draw(follow_ups, counts, rng, chains)
		var preferred: Array[Resource] = own_ready
		if preferred.is_empty():
			preferred = industry_ready
		if preferred.is_empty():
			preferred = general_ready
		return NewsSelector._draw(preferred, counts, rng, chains)

	func _ready_of(lines: Array[Resource]) -> Array[Resource]:
		var ready: Array[Resource] = []
		for line: Resource in lines:
			if _ready(line):
				ready.append(line)
		return ready

	## A line in a chain, or one that plays once, is drawn at most once a
	## year, so it is not told twice the year it is told, for two companies
	## say (D347). Other lines may fill several slots of a year, as before.
	func _ready(line: Resource) -> bool:
		if chains.is_once_a_year(line) and this_year.has(line.get("id")):
			return false
		return chains.ready(line)


## The year's own generator: seeded from what the year drew, which every peer
## holds, so every peer makes the same draws (D200).
static func rng_for(result: EarningsYearResult) -> RandomNumberGenerator:
	var parts: PackedStringArray = [str(result.year), str(result.squeeze_roll)]
	for key: StringName in _sorted_keys(result.industry_rolls.keys()):
		parts.append("%s=%d" % [key, result.industry_rolls[key]])
	for key: StringName in _sorted_keys(result.growth_rolls.keys()):
		parts.append("%s=%d" % [key, result.growth_rolls[key]])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = ",".join(parts).hash()
	return rng


# ------------------------------------------------------------------ bands

## The band of an industry's move, or of a condition's on an industry.
static func move_band(percent: float) -> NewsBands.Move:
	return _band_between(percent, CRASH_AT, SURGE_AT)


## The band of a company's price move, which its company news, every movement
## condition on it and its holdings mark read: its own CRASH and SURGE edges
## (`COMPANY_CRASH_AT`, D429).
static func company_move_band(percent: float) -> NewsBands.Move:
	return _band_between(percent, COMPANY_CRASH_AT, COMPANY_SURGE_AT)


## The band of the market index's move, which market news is chosen by: its
## own CRASH and SURGE edges (`MARKET_CRASH_AT`, D401).
static func market_move_band(percent: float) -> NewsBands.Move:
	return _band_between(percent, MARKET_CRASH_AT, MARKET_SURGE_AT)


static func _band_between(percent: float, crash_at: float, surge_at: float) -> NewsBands.Move:
	if percent <= crash_at:
		return NewsBands.Move.CRASH
	if percent < FLAT_FROM:
		return NewsBands.Move.DOWN
	if percent <= FLAT_TO:
		return NewsBands.Move.FLAT
	if percent < surge_at:
		return NewsBands.Move.UP
	return NewsBands.Move.SURGE


## Revenue growth against what the regime leads one to expect (§8.1).
static func surprise_band(growth_percent: float, expected_percent: float) -> NewsBands.Surprise:
	var gap: float = growth_percent - expected_percent
	if gap <= -MUCH_SURPRISE_POINTS:
		return NewsBands.Surprise.MUCH_WORSE
	if gap <= -SURPRISE_POINTS:
		return NewsBands.Surprise.WORSE
	if gap < SURPRISE_POINTS:
		return NewsBands.Surprise.AS_EXPECTED
	if gap < MUCH_SURPRISE_POINTS:
		return NewsBands.Surprise.BETTER
	return NewsBands.Surprise.MUCH_BETTER


## The growth a company's regime leads one to expect: the middle of the
## regime's growth band, put through the same long-match damping and payout
## retention its real growth goes through (`CompanyState.move_accounts`), with
## no help or harm from its industry. So the surprise is the growth roll's luck
## plus the industry's year, and a 99-year match, whose growth is halved, is
## not "much worse than expected" every year (decisions.md D202).
##
## **A company in DISTRESS is expected to pay the year's loss too**
## (decisions.md D391). Its real growth has the loss of D384 taken out of it
## (`CompanyState.replay_earnings`), so the expected figure takes the same
## share out, worked out on `price_before`, the price the company ended last
## year at. Without it a cheap company in DISTRESS read "far worse than
## expected" in an ordinary year. `price_before` of 0 leaves the loss out.
static func expected_growth(
	regime: EarningsRegime.Value,
	payout_policy_percent: int,
	match_years: int,
	price_before: int = 0,
) -> float:
	var band: Vector2i = RegimeRules.GROWTH_BAND[regime]
	var middle: float = float(band.x + band.y) / 2.0 * RegimeRules.growth_damping(match_years)
	var expected: float = DividendRules.retained_growth(middle, payout_policy_percent)
	if regime != EarningsRegime.Value.DISTRESS:
		return expected
	var kept: float = CompanyState.kept_in_distress(price_before, RegimeRules.DISTRESS_LOSS)
	return (100.0 + expected) * kept - 100.0


static func mood_band(mood: MarketMood.Value) -> NewsBands.Mood:
	if mood == MarketMood.Value.BULL:
		return NewsBands.Mood.BULL
	return NewsBands.Mood.BEAR


# ------------------------------------------------------------------ slots

static func _select_reports(
	state: GameState,
	content: NewsContent,
	result: EarningsYearResult,
	pick: Pick,
	news: YearNews,
) -> void:
	var mood: NewsBands.Mood = mood_band(result.mood)
	for industry: IndustryState in state.market.industries:
		if not result.industry_performance.has(industry.id):
			continue
		var move: NewsBands.Move = move_band(result.industry_performance[industry.id])
		var own: Array[Resource] = []
		var general: Array[Resource] = []
		var leading: Array[Resource] = []
		for line: IndustryReport in content.industry_reports:
			if not (_mood_fits(line.mood, mood) and NewsBands.fits(line.moves, move)):
				continue
			if not pick.moves.allows(line, &"", industry.id):
				continue
			if pick.is_same_year(line):
				if pick.follows_here(line, industry.id):
					leading.append(line)
				continue
			if line.industry_id == industry.id:
				own.append(line)
			elif line.industry_id.is_empty():
				general.append(line)
		var chosen: IndustryReport = pick.choose(own, general, [], leading) as IndustryReport
		if chosen != null:
			news.industry_reports[industry.id] = _fill(chosen.text, {INDUSTRY_TOKEN: industry.definition.display_name})
			news.drawn.append(chosen.id)


## The EARNINGS report (D215): for each company that had an earnings season,
## its revenue growth against what its regime led one to expect.
static func _write_earnings(state: GameState, result: EarningsYearResult, news: YearNews) -> void:
	var failed: Array[StringName] = result.bankrupt_ids()
	for company: CompanyState in state.market.companies:
		var after: CompanyState = result.companies_after.get(company.id, null)
		if not result.regimes.has(company.id) or after == null:
			continue
		var regime: EarningsRegime.Value = result.regimes[company.id]
		var price_before: int = 0
		var ledger: PriceLedger = result.ledger_for(company.id)
		if ledger != null:
			price_before = ledger.price_before
		var expected: float = expected_growth(
			regime, company.profile.payout_policy_percent, state.settings.max_years, price_before
		)
		var surprise: NewsBands.Surprise = surprise_band(after.revenue_growth_percent, expected)
		news.earnings_surprise[company.id] = surprise
		var company_name: String = _company_tokens(state, company.id)[COMPANY_TOKEN]
		if failed.has(company.id):
			# A company that failed this year has no growth worth reporting.
			news.earnings[company.id] = ReportWriter.bankrupt_sentence(company_name)
		else:
			news.earnings[company.id] = ReportWriter.earnings_sentence(
				company_name, after.revenue_growth_percent, surprise, regime, expected)


## The INDUSTRY REPORT (D212, D215): for each industry, how its year went
## against what was expected, and what is expected of it next year, written by
## `ReportWriter` from the numbers.
static func _write_industry_reports(state: GameState, result: EarningsYearResult, news: YearNews) -> void:
	for industry: IndustryState in state.market.industries:
		if not result.industry_performance.has(industry.id):
			continue
		var move: NewsBands.Move = move_band(result.industry_performance[industry.id])
		var surprise: NewsBands.Surprise = surprise_band(float(result.industry_rolls.get(industry.id, 0)), 0.0)
		var last_move: NewsBands.Move = NewsBands.Move.ANY
		if result.year > 1:
			last_move = move_band(industry_move_in(state, industry.id, result.year - 1))
		var outlook: NewsBands.Move = move_band(expected_industry_move(state, industry.id, result.year))
		news.industry_years[industry.id] = ReportWriter.year_sentence(
			industry.definition.display_name, move, surprise, last_move)
		news.industry_outlooks[industry.id] = ReportWriter.outlook_sentence(outlook)


## IN THE NEWS (D211): for each company that traded through the year, a line
## chosen by how far its own price moved.
static func _select_company_news(
	state: GameState,
	content: NewsContent,
	result: EarningsYearResult,
	pick: Pick,
	news: YearNews,
) -> void:
	for company: CompanyState in state.market.companies:
		if not result.regimes.has(company.id):
			continue
		var move: NewsBands.Move = company_move_band(company_move_percent(result, company.id))
		var own: Array[Resource] = []
		var in_industry: Array[Resource] = []
		var general: Array[Resource] = []
		var leading: Array[Resource] = []
		for line: CompanyNews in content.company_news:
			if not NewsBands.fits(line.moves, move):
				continue
			if not pick.moves.allows(line, company.id, company.profile.industry):
				continue
			if pick.is_same_year(line):
				if pick.follows_here(line, company.id):
					leading.append(line)
				continue
			if line.company_id.is_empty() and not line.industry_id.is_empty():
				if line.industry_id == company.profile.industry:
					in_industry.append(line)
				continue
			_sort_into(line, line.company_id, company.id, own, general)
		var chosen: CompanyNews = pick.choose(own, general, in_industry, leading) as CompanyNews
		if chosen != null:
			news.company_news[company.id] = _fill(chosen.text, _company_tokens(state, company.id))
			news.drawn.append(chosen.id)


## A company's price move in `result`'s year, in percent: from its posted price
## before the year to its price before any split, so a split is not a crash.
## -100 for a company that failed.
static func company_move_percent(result: EarningsYearResult, company_id: StringName) -> float:
	var ledger: PriceLedger = result.ledger_for(company_id)
	if ledger == null or ledger.price_before <= 0:
		return 0.0
	if ledger.price_after <= TradeRules.BANKRUPT_AT_OR_BELOW:
		return -100.0
	return float(ledger.price_after - ledger.price_before) * 100.0 / float(ledger.price_before)


## An industry's move in `year`, in percent; 0 before year 1.
static func industry_move_in(state: GameState, industry_id: StringName, year: int) -> float:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if result == null:
		return 0.0
	return result.industry_performance.get(industry_id, 0.0)


## What is expected of an industry the year after `year`, in percent: the part
## of its move that carries over from `year` plus the market's lean, before the
## next swing is drawn (`IndustryState.performance_after` with no swing). Only
## public figures: never the kept draw (D212).
static func expected_industry_move(state: GameState, industry_id: StringName, year: int) -> float:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if result == null:
		return 0.0
	var sentiment: float = ValuationRules.clamp_sentiment(result.index_move_percent)
	return IndustryState.performance_after(0, result.industry_performance.get(industry_id, 0.0), sentiment)


static func _sort_into(
	line: Resource,
	line_subject: StringName,
	subject: StringName,
	own: Array[Resource],
	general: Array[Resource],
) -> void:
	if line_subject == subject:
		own.append(line)
	elif line_subject.is_empty():
		general.append(line)


## Sorts a whisper into the lines for this very subject, for any company of
## its industry (D243), or for any subject; or none of them.
static func _sort_whisper(
	line: Whisper,
	subject: StringName,
	industry_of: StringName,
	own: Array[Resource],
	in_industry: Array[Resource],
	general: Array[Resource],
) -> void:
	if line.subject.is_empty() and not line.subject_industry.is_empty():
		if line.subject_industry == industry_of:
			in_industry.append(line)
		return
	_sort_into(line, line.subject, subject, own, general)


## The industry of a company subject; empty for an industry subject.
static func _industry_of(state: GameState, subject: StringName, kind: NewsBands.Subject) -> StringName:
	if kind == NewsBands.Subject.INDUSTRY:
		return &""
	var company: CompanyState = state.market.company_by_id(subject)
	if company == null:
		return &""
	return company.profile.industry


static func _select_chatter(
	state: GameState,
	content: NewsContent,
	result: EarningsYearResult,
	pick: Pick,
	news: YearNews,
) -> void:
	if result.desk == null:
		return
	for trader_id: StringName in result.desk.trader_ids:
		var trader: NpcTraderState = state.market.desk.trader_by_id(trader_id)
		if trader == null:
			continue
		var situation: NpcTraderDefinition.Situation = result.desk.actions.get(trader_id, NpcTraderDefinition.Situation.HELD)
		var picked: StringName = result.desk.targets.get(trader_id, &"")
		var picked_industry: StringName = _industry_of(state, picked, NewsBands.Subject.COMPANY)
		var own: Array[Resource] = []
		var general: Array[Resource] = []
		var leading: Array[Resource] = []
		for line: NpcChatter in content.chatter:
			if line.situation != situation:
				continue
			var for_this_trader: bool = line.npc_id == trader_id
			if not for_this_trader and not (line.npc_id.is_empty() and line.strategy == trader.definition.strategy):
				continue
			if not pick.moves.allows(line, picked, picked_industry):
				continue
			if pick.is_same_year(line):
				if pick.follows_here(line, trader_id):
					leading.append(line)
			elif for_this_trader:
				own.append(line)
			else:
				general.append(line)
		var chosen: NpcChatter = pick.choose(own, general, [], leading) as NpcChatter
		if chosen == null:
			continue
		var company_name: String = ""
		var row: StalkState = state.stalk_by_id(picked)
		if row != null:
			company_name = row.definition.display_name
		var buys: String = _tickers(state, result.desk.traded_by(trader_id, true))
		var sells: String = _tickers(state, result.desk.traded_by(trader_id, false))
		var shorts: bool = NpcStrategy.is_short(trader.definition.strategy)
		var bought: String = buys
		var sold: String = sells
		var shorted: String = ""
		var covered: String = ""
		if shorts:
			bought = ""
			sold = ""
			shorted = sells
			covered = buys
		news.chatter[trader_id] = _fill(chosen.text, {
			TRADER_TOKEN: trader.definition.display_name,
			COMPANY_TOKEN: company_name,
			BOUGHT_TOKEN: bought,
			SOLD_TOKEN: sold,
			SHORTED_TOKEN: shorted,
			COVERED_TOKEN: covered,
		})
		news.drawn.append(chosen.id)


## `stalk_ids` as the board shows them, tickers in board order, joined with
## ", ". A stalk no longer on the board is left out.
static func _tickers(state: GameState, stalk_ids: Array[StringName]) -> String:
	var symbols: PackedStringArray = []
	for row: StalkState in state.stalks:
		if stalk_ids.has(row.id):
			symbols.append(row.definition.board_symbol())
	return ", ".join(symbols)


# --------------------------------------------------------------- whispers

## The whispers heard at the end of `year`, about the next year, worked out
## now if no screen has asked before. Null outside StalkleHeads, for a year not
## yet reached, for the last year, which has no next year to whisper about, and
## for year 0: nobody can trade in year 0, so a whisper about year 1 could
## never be acted on (decisions.md D207). The first round is heard at the end
## of year 1.
##
## **What one player hears** (design §8.5, D245): the shared round, with
## `player_id`'s personal whisper placed among its ordinary whispers where that
## player's own generator put it (D246), so neither a mark nor the order tells
## which is which. With an empty id, the shared round alone. A screen passes
## its own player and nobody else's: another player's personal whisper is never
## worked out on a client, and never shown (D247).
static func whispers_for(state: GameState, year: int, player_id: StringName = &"") -> WhisperRound:
	var shared: WhisperRound = shared_whispers_for(state, year)
	if shared == null or player_id.is_empty():
		return shared
	return heard_by(shared, personal_whispers_for(state, year, player_id))


## The shared round heard at the end of `year`: the squeeze or crash whisper
## and `SHARED_WHISPERS_PER_YEAR` ordinary whispers, the same for every player.
##
## Rounds are worked out in order and cached on `EarningsMarket.whisper_rounds`,
## because a round's bag counts the lines drawn in the rounds before it. A
## round is the same whether the year it is about has been played or not: its
## draws are the same numbers, read from the kept draws before and from that
## year's record after (`draws_about`).
static func shared_whispers_for(state: GameState, year: int) -> WhisperRound:
	if state == null or state.market == null or year < FIRST_WHISPER_YEAR or year > state.year:
		return null
	var market: EarningsMarket = state.market
	if market.whisper_rounds.has(year):
		return market.whisper_rounds[year]
	if draws_about(state, year + 1) == null:
		return null
	var counts: Dictionary[StringName, int] = {}
	for each: int in range(FIRST_WHISPER_YEAR, year + 1):
		var round: WhisperRound = market.whisper_rounds.get(each, null)
		if round == null:
			var draws: KeptDraws = draws_about(state, each + 1)
			if draws == null:
				continue
			round = select_whispers(
				state, each, draws, counts, shown_through(state, each - 1),
				SHARED_WHISPERS_PER_YEAR, WhisperRules.ODDS, true, WhisperRules.SOURCE_WEIGHTS,
				reputation_for_round(state, each),
			)
			market.whisper_rounds[each] = round
		for id: StringName in round.drawn:
			counts[id] = counts.get(id, 0) + 1
	return market.whisper_rounds.get(year, null)


## `player_id`'s personal round heard at the end of `year`: whispers only that
## player hears (D245). Null when there is no shared round that year.
##
## **It depends on the year, the draws and the player's id, and on nothing
## else**: not on who else is in the match, nor on what they heard. Its bag
## counts the shared rounds and this player's own personal rounds, never
## another player's; the shared round of the same year is counted first, so
## the two lines of a round repeat each other as little as the bag allows.
## So a player who leaves changes nobody's whispers, and a rejoiner (same id)
## or a promoted host hears what it heard before. Cached on
## `EarningsMarket.personal_whisper_rounds`, never sent.
static func personal_whispers_for(state: GameState, year: int, player_id: StringName) -> WhisperRound:
	if shared_whispers_for(state, year) == null or player_id.is_empty():
		return null
	var market: EarningsMarket = state.market
	var key: String = personal_key(player_id, year)
	if market.personal_whisper_rounds.has(key):
		return market.personal_whisper_rounds[key]
	var counts: Dictionary[StringName, int] = {}
	for each: int in range(FIRST_WHISPER_YEAR, year + 1):
		var shared: WhisperRound = shared_whispers_for(state, each)
		if shared == null:
			continue
		for id: StringName in shared.drawn:
			counts[id] = counts.get(id, 0) + 1
		var each_key: String = personal_key(player_id, each)
		var personal: WhisperRound = market.personal_whisper_rounds.get(each_key, null)
		if personal == null:
			personal = select_personal_whispers(
				state, each, draws_about(state, each + 1), player_id, shared,
				counts, shown_through(state, each - 1),
				PERSONAL_WHISPERS_PER_YEAR, WhisperRules.ODDS, WhisperRules.SOURCE_WEIGHTS,
				reputation_for_round(state, each),
			)
			market.personal_whisper_rounds[each_key] = personal
		for id: StringName in personal.drawn:
			counts[id] = counts.get(id, 0) + 1
	return market.personal_whisper_rounds.get(key, null)


## The whisper sources' reputation the round heard at the end of `year` uses
## (decisions.md D304): the one the host sent with that year's record. The
## first round, and every round while `SourceReputation.ENABLED` is false, use
## `SourceReputation.fresh()`: every source at the word it starts with.
static func reputation_for_round(state: GameState, year: int) -> SourceReputation:
	if not SourceReputation.ENABLED or year <= FIRST_WHISPER_YEAR or state == null:
		return SourceReputation.fresh()
	var record: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if record == null or record.source_reputation == null:
		return SourceReputation.fresh()
	return record.source_reputation


## The reputation for the round after `year`'s: `year`'s own, after every
## ordinary whisper of that round settles - the shared ones, then each
## player's personal ones in id order (D304). **The host's to work out**,
## once a year, before the year is played (`EarningsYearResolver.advance_year`),
## because it reads every player's personal whispers, which a client never
## works out (D247). `year` below the first round: `SourceReputation.fresh()`.
static func reputation_after(state: GameState, year: int) -> SourceReputation:
	if not SourceReputation.ENABLED or year < FIRST_WHISPER_YEAR:
		return SourceReputation.fresh()
	var table: SourceReputation = reputation_for_round(state, year)
	var shared: WhisperRound = shared_whispers_for(state, year)
	if shared == null:
		return table
	return table.after(round_lines_for_everyone(state, year, shared))


## Every whisper of `year`'s round, in the order the reputation counts them:
## `shared`'s lines, then each player's personal ones, players by id. For the
## host and tests only (D247). **Bots are left out** (D463): nobody hears their
## whispers, so a source's reputation must not move because of one.
static func round_lines_for_everyone(state: GameState, year: int, shared: WhisperRound) -> Array[WhisperRound.Line]:
	var lines: Array[WhisperRound.Line] = shared.lines.duplicate()
	var ids: Array[StringName] = []
	for player: PlayerState in state.people():
		ids.append(player.id)
	ids.sort_custom(_by_text)
	for id: StringName in ids:
		var personal: WhisperRound = personal_whispers_for(state, year, id)
		if personal != null:
			lines.append_array(personal.lines)
	return lines


## The key a personal round is cached under.
static func personal_key(player_id: StringName, year: int) -> String:
	return "%s@%d" % [player_id, year]


## A shared round as one player hears it: its squeeze or crash whisper first,
## then its ordinary whispers with `personal`'s lines placed at
## `personal.place` among them (D246). `shared` itself when `personal` is
## null. A new round; the lines are the same objects.
static func heard_by(shared: WhisperRound, personal: WhisperRound) -> WhisperRound:
	if personal == null:
		return shared
	var round: WhisperRound = WhisperRound.new()
	round.year = shared.year
	var ordinary: Array[WhisperRound.Line] = []
	for line: WhisperRound.Line in shared.lines:
		if line.is_about_squeeze():
			round.lines.append(line)
		else:
			ordinary.append(line)
	var place: int = clampi(personal.place, 0, ordinary.size())
	for index: int in ordinary.size() + 1:
		if index == place:
			round.lines.append_array(personal.lines)
		if index < ordinary.size():
			round.lines.append(ordinary[index])
	round.drawn = shared.drawn.duplicate()
	round.drawn.append_array(personal.drawn)
	return round


## What `player_id` heard most recently: at the end of the year just played.
## Null in year 0. With an empty id, the shared round alone.
static func latest_whispers(state: GameState, player_id: StringName = &"") -> WhisperRound:
	if state == null:
		return null
	return whispers_for(state, state.year, player_id)


## Every round `player_id` has heard so far, oldest first, the latest included.
## With an empty id, the shared rounds alone.
static func whisper_history(state: GameState, player_id: StringName = &"") -> Array[WhisperRound]:
	var rounds: Array[WhisperRound] = []
	if state == null or state.market == null:
		return rounds
	for year: int in range(FIRST_WHISPER_YEAR, state.year + 1):
		var round: WhisperRound = whispers_for(state, year, player_id)
		if round != null:
			rounds.append(round)
	return rounds


## The industry and earnings draws of `about_year`: from its record once it has
## been played, from the market's kept draws when it is next, or null.
static func draws_about(state: GameState, about_year: int) -> KeptDraws:
	if about_year <= state.year:
		var result: EarningsYearResult = MarketReadouts.result_for_year(state, about_year)
		if result == null:
			return null
		return KeptDraws.of_year(result)
	if about_year == state.year + 1:
		return state.market.next_draws
	return null


## The shared round, given how many times each line was drawn before it and
## which lines were shown in earlier years. Public for tests and the balance
## tool; screens use `whispers_for`.
##
## **A squeeze whisper first, if there is one to hear (D214).** While a
## company is squeezed, a whisper that its squeeze is ending (CRASH) is heard
## as often as the squeeze would end next year on what is known now: its fuel
## left and this year's mood (`ShortInterestRules.end_chance_percent`, D220).
## So it is heard more as the end nears, and can still be wrong. If none is
## heard, while a company is flagged, one says a squeeze is coming (SQUEEZE).
## Both are from a Questionable source.
##
## Then `SHARED_WHISPERS_PER_YEAR` more, on top of it (D218), so a squeeze
## never takes the place of an ordinary whisper (`_select_ordinary`). Before
## D245 there were two; the first slot draws exactly what the first of the two
## did, so a seed's shared whisper is its old first whisper.
##
## The last four arguments are the game's own constants unless the balance
## tool is sweeping them (decisions.md D236, D237): how many ordinary whispers
## a round, each source's odds, whether a squeeze or crash whisper is heard,
## and how often each source is picked (`WhisperRules.SOURCE_WEIGHTS`).
static func select_whispers(
	state: GameState,
	year: int,
	draws: KeptDraws,
	counts: Dictionary[StringName, int],
	shown: Dictionary[StringName, int] = {},
	per_year: int = SHARED_WHISPERS_PER_YEAR,
	odds: Dictionary[WhisperRules.Source, Vector2i] = WhisperRules.ODDS,
	squeeze_whispers: bool = true,
	source_weights: Array[int] = WhisperRules.SOURCE_WEIGHTS,
	reputation: SourceReputation = null,
	heard_by_word: bool = SourceReputation.HEARD_BY_WORD,
) -> WhisperRound:
	var round: WhisperRound = WhisperRound.new()
	round.year = year
	var content: NewsContent = state.market.news
	if content == null:
		return round
	var rng: RandomNumberGenerator = whisper_rng(year, draws)
	var pick: Pick = Pick.new(counts, ChainRules.new(content, shown), rng)
	pick.moves = NewsMoves.of_played_year(MarketReadouts.result_for_year(state, year))
	var taken: Dictionary[StringName, bool] = {}
	if squeeze_whispers:
		var special: StringName = _select_squeeze_whisper(state, year, content, pick, round, reputation)
		if not special.is_empty():
			taken[special] = true
	_select_ordinary(
		state, year, draws, content, pick, round, taken, per_year, odds, source_weights, reputation, heard_by_word,
	)
	return round


## `player_id`'s personal round (D245), given the shared round of the same
## year and how often each line was drawn before it for this player. Public
## for tests and the balance tool; screens use `whispers_for`.
##
## Its own generator (`personal_whisper_rng`), seeded from the same draws and
## the player's id. Subjects are picked as the shared round's are, from every
## industry and every company still trading, **except** the shared round's
## subjects, its squeeze or crash whisper's included, so a personal whisper
## always tells its player something the shared ones did not. Then one more
## draw from the same generator: where among the shared round's ordinary
## whispers it is placed (`WhisperRound.place`, D246), so the order does not
## say which is which.
##
## The trailing arguments are the game's constants unless the balance tool
## sweeps them (D236, D237, D248).
static func select_personal_whispers(
	state: GameState,
	year: int,
	draws: KeptDraws,
	player_id: StringName,
	shared: WhisperRound,
	counts: Dictionary[StringName, int],
	shown: Dictionary[StringName, int] = {},
	per_year: int = PERSONAL_WHISPERS_PER_YEAR,
	odds: Dictionary[WhisperRules.Source, Vector2i] = WhisperRules.ODDS,
	source_weights: Array[int] = WhisperRules.SOURCE_WEIGHTS,
	reputation: SourceReputation = null,
	heard_by_word: bool = SourceReputation.HEARD_BY_WORD,
) -> WhisperRound:
	var round: WhisperRound = WhisperRound.new()
	round.year = year
	round.heard_by = player_id
	var content: NewsContent = state.market.news
	if content == null or draws == null:
		return round
	var rng: RandomNumberGenerator = personal_whisper_rng(year, draws, player_id)
	var pick: Pick = Pick.new(counts, ChainRules.new(content, shown), rng)
	pick.moves = NewsMoves.of_played_year(MarketReadouts.result_for_year(state, year))
	var taken: Dictionary[StringName, bool] = {}
	var ordinary: int = 0
	if shared != null:
		for line: WhisperRound.Line in shared.lines:
			taken[line.subject] = true
			if not line.is_about_squeeze():
				ordinary += 1
	_select_ordinary(
		state, year, draws, content, pick, round, taken, per_year, odds, source_weights, reputation, heard_by_word,
	)
	for line: WhisperRound.Line in round.lines:
		line.heard_by = player_id
	round.place = rng.randi_range(0, ordinary)
	return round


## Up to `per_year` ordinary whispers into `round`: subjects picked evenly from
## every industry and every company still trading, other than those in
## `taken`, without repeats. For each: its true outcome (`WhisperRules`), a
## source, the outcome that source tells, and a line written for that outcome
## - one written for this very subject if there is any. With no line for it,
## that whisper is not heard, and the rest go on.
##
## **The source is a person** (D304): rolled by the weight of the word each
## has in `reputation` (`SourceReputation.weights_by_person`), and bent by
## that word's odds. A null `reputation` is every person at its starting word,
## which is the same draw as before D304.
static func _select_ordinary(
	state: GameState,
	year: int,
	draws: KeptDraws,
	content: NewsContent,
	pick: Pick,
	round: WhisperRound,
	taken: Dictionary[StringName, bool],
	per_year: int,
	odds: Dictionary[WhisperRules.Source, Vector2i],
	source_weights: Array[int],
	reputation: SourceReputation,
	heard_by_word: bool,
) -> void:
	var rng: RandomNumberGenerator = pick.rng
	if reputation == null:
		reputation = SourceReputation.fresh()
	var weights: Array[int] = reputation.weights_by_person(source_weights, heard_by_word)
	var subjects: Array[StringName] = []
	var kinds: Array[NewsBands.Subject] = []
	for industry: IndustryState in state.market.industries:
		if draws.industry_rolls.has(industry.id) and not taken.has(industry.id):
			subjects.append(industry.id)
			kinds.append(NewsBands.Subject.INDUSTRY)
	for company: CompanyState in state.market.companies:
		if draws.regimes.has(company.id) and not taken.has(company.id):
			subjects.append(company.id)
			kinds.append(NewsBands.Subject.COMPANY)

	for _slot: int in per_year:
		if subjects.is_empty():
			break
		var which: int = rng.randi_range(0, subjects.size() - 1)
		var subject: StringName = subjects[which]
		var kind: NewsBands.Subject = kinds[which]
		subjects.remove_at(which)
		kinds.remove_at(which)
		var change: float = whisper_change(state, year, draws, subject, kind)
		var truth: NewsBands.Outlook = whisper_truth(state, year, draws, subject, kind)
		var person: WhisperRules.Source = WhisperRules.roll_source(rng, weights)
		var source: WhisperRules.Source = reputation.word_of(person)
		var said: NewsBands.Outlook = WhisperRules.distort(truth, source, rng, odds)
		var own: Array[Resource] = []
		var in_industry: Array[Resource] = []
		var general: Array[Resource] = []
		var industry_of: StringName = _industry_of(state, subject, kind)
		var own_company: StringName = subject
		var own_industry: StringName = industry_of
		if kind == NewsBands.Subject.INDUSTRY:
			own_company = &""
			own_industry = subject
		for line: Whisper in content.whispers:
			if line.about != kind or not NewsBands.fits(line.outcomes, said):
				continue
			if not pick.moves.allows(line, own_company, own_industry):
				continue
			_sort_whisper(line, subject, industry_of, own, in_industry, general)
		var chosen: Whisper = pick.choose(own, general, in_industry) as Whisper
		if chosen == null:
			continue
		var heard: WhisperRound.Line = WhisperRound.Line.new()
		heard.id = chosen.id
		heard.subject = subject
		heard.about = kind
		heard.source = source
		heard.person = person
		heard.source_name = WhisperRules.source_name(person, content.source_names)
		heard.source_full_name = WhisperRules.source_full_name(person, content.source_full_names)
		heard.said = said
		heard.truth = truth
		heard.change_percent = change
		if kind == NewsBands.Subject.INDUSTRY:
			heard.text = _fill(chosen.text, {INDUSTRY_TOKEN: _industry_name(state, subject)})
		else:
			heard.text = _fill(chosen.text, _company_tokens(state, subject))
		round.lines.append(heard)
		round.drawn.append(chosen.id)


## The squeeze or crash whisper of a round, if one is heard; returns the
## company it is about, or empty. It comes from the person who starts
## Questionable, shown with the word that person has now (D304); it is not
## bent, and does not count toward anyone's reputation.
static func _select_squeeze_whisper(
	state: GameState,
	year: int,
	content: NewsContent,
	pick: Pick,
	round: WhisperRound,
	reputation: SourceReputation,
) -> StringName:
	var subject: StringName = crash_whisper_subject(state, year, pick.rng)
	var kind: NewsBands.Subject = NewsBands.Subject.CRASH
	if subject.is_empty():
		var flagged: Array[StringName] = flagged_at_end_of(state, year)
		if flagged.is_empty():
			return &""
		subject = flagged[0]
		kind = NewsBands.Subject.SQUEEZE
	var own: Array[Resource] = []
	var in_industry: Array[Resource] = []
	var general: Array[Resource] = []
	var industry_of: StringName = _industry_of(state, subject, kind)
	for line: Whisper in content.whispers:
		if line.about == kind and pick.moves.allows(line, subject, industry_of):
			_sort_whisper(line, subject, industry_of, own, in_industry, general)
	var chosen: Whisper = pick.choose(own, general, in_industry) as Whisper
	if chosen == null:
		return &""
	var heard: WhisperRound.Line = WhisperRound.Line.new()
	heard.id = chosen.id
	heard.subject = subject
	heard.about = kind
	heard.person = SQUEEZE_WHISPER_SOURCE
	heard.source = SQUEEZE_WHISPER_SOURCE
	if reputation != null:
		heard.source = reputation.word_of(SQUEEZE_WHISPER_SOURCE)
	heard.source_name = WhisperRules.source_name(SQUEEZE_WHISPER_SOURCE, content.source_names)
	heard.source_full_name = WhisperRules.source_full_name(SQUEEZE_WHISPER_SOURCE, content.source_full_names)
	heard.text = _fill(chosen.text, _company_tokens(state, subject))
	round.lines.append(heard)
	round.drawn.append(chosen.id)
	return subject


## The company whose squeeze was still in its price at the end of `year`,
## lowest id first if there are several, or empty.
static func squeezed_at_end_of(state: GameState, year: int) -> StringName:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if result == null:
		return &""
	var ids: Array[StringName] = _sorted_keys(result.companies_after.keys())
	for id: StringName in ids:
		var company: CompanyState = result.companies_after[id]
		var row: StalkState = state.stalk_by_id(id)
		if company.in_squeeze() and row != null and not _failed_by(state, id, year):
			return id
	return &""


## The squeezed company a crash whisper is heard about at the end of `year`,
## or empty (D220). The first company still squeezed then, if `rng`'s roll
## (1-100, drawn only while one is) is at most the chance its squeeze ends next
## year, read from its fuel left and this year's mood: the same chance the
## resolver will roll against.
static func crash_whisper_subject(state: GameState, year: int, rng: RandomNumberGenerator) -> StringName:
	var subject: StringName = squeezed_at_end_of(state, year)
	if subject.is_empty():
		return &""
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	var company: CompanyState = result.companies_after[subject]
	var chance: int = ShortInterestRules.end_chance_percent(company.squeeze_remaining_percent, result.mood)
	if rng.randi_range(1, 100) <= chance:
		return subject
	return &""


## The companies flagged for a squeeze at the end of `year`, most shorted
## first: as the next year's record has them once it has been played, or the
## desk as it stands now.
static func flagged_at_end_of(state: GameState, year: int) -> Array[StringName]:
	var next: EarningsYearResult = MarketReadouts.result_for_year(state, year + 1)
	if next != null:
		return next.short_interest_flagged
	if year == state.year:
		return state.market.desk.flagged_companies(state)
	var none: Array[StringName] = []
	return none


## Whether a squeeze or crash whisper came true: whether the year it was about
## squeezed that company, or took its squeeze off. Null-safe; false until that
## year has been played.
static func squeeze_whisper_came_true(state: GameState, round: WhisperRound, line: WhisperRound.Line) -> bool:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, round.about_year())
	if result == null:
		return false
	if line.about == NewsBands.Subject.SQUEEZE:
		return result.squeeze_target() == line.subject
	return result.squeeze_moves.get(line.subject, 0) < 0


static func _failed_by(state: GameState, company_id: StringName, year: int) -> bool:
	var company: CompanyState = MarketReadouts.company_in_year(state, company_id, year)
	return company == null or company.price <= TradeRules.BANKRUPT_AT_OR_BELOW


## What really comes of `subject` in the year after `year`, as a band
## (`WhisperRules.band_for`, D249).
static func whisper_truth(
	state: GameState,
	year: int,
	draws: KeptDraws,
	subject: StringName,
	kind: NewsBands.Subject,
) -> NewsBands.Outlook:
	var change: float = whisper_change(state, year, draws, subject, kind)
	if kind == NewsBands.Subject.INDUSTRY:
		return WhisperRules.band_for(change, WhisperRules.INDUSTRY_EDGES)
	return WhisperRules.band_for(change, WhisperRules.COMPANY_EDGES)


## What really comes of `subject` in the year after `year`, in percent (D249):
## an industry's performance next year, or a company's change in value, before
## market news, trading and squeezes. From the kept `draws` and the record of
## `year`, which every peer holds; nothing is drawn and nothing is changed.
static func whisper_change(
	state: GameState,
	year: int,
	draws: KeptDraws,
	subject: StringName,
	kind: NewsBands.Subject,
) -> float:
	var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
	if result == null:
		return 0.0
	var sentiment: float = ValuationRules.clamp_sentiment(result.index_move_percent)
	var industry_id: StringName = subject
	var now: CompanyState = null
	if kind != NewsBands.Subject.INDUSTRY:
		now = MarketReadouts.company_in_year(state, subject, year)
		if now == null:
			return 0.0
		industry_id = now.profile.industry
	var performance: float = WhisperRules.industry_performance_next(
		draws.industry_rolls.get(industry_id, 0),
		result.industry_performance.get(industry_id, 0.0),
		sentiment,
	)
	if now == null:
		return performance
	return WhisperRules.company_change_percent(
		now,
		draws.regimes.get(subject, now.regime),
		draws.growth_rolls.get(subject, 0),
		performance,
		sentiment,
		state.settings.max_years,
		ValuationRules.tide_after(_tide_in_year(state, year), draws.tide_roll),
	)


## The market tide as it stood after `year`: every year's roll up to it,
## applied in order from 0 (`ValuationRules.tide_after`). Worked out from the
## record and not read from the market, which may already be a year on.
static func _tide_in_year(state: GameState, year: int) -> float:
	var tide: float = 0.0
	for played: int in range(1, year + 1):
		var result: EarningsYearResult = MarketReadouts.result_for_year(state, played)
		if result != null:
			tide = ValuationRules.tide_after(tide, result.tide_roll)
	return tide


## A round's own generator, seeded from the draws it is about, which every peer
## holds, so every peer hears the same whispers; never the match's (D200).
static func whisper_rng(year: int, draws: KeptDraws) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = ",".join(_whisper_seed_parts("whispers", year, draws)).hash()
	return rng


## A personal round's own generator (D245): seeded like `whisper_rng` with the
## player's id added, so it is the same on every peer, differs from player to
## player, and draws nothing from the shared round's generator or the match's.
static func personal_whisper_rng(year: int, draws: KeptDraws, player_id: StringName) -> RandomNumberGenerator:
	var parts: PackedStringArray = _whisper_seed_parts("personal whispers", year, draws)
	parts.append("player=%s" % player_id)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = ",".join(parts).hash()
	return rng


static func _whisper_seed_parts(kind: String, year: int, draws: KeptDraws) -> PackedStringArray:
	var parts: PackedStringArray = [kind, str(year)]
	for key: StringName in _sorted_keys(draws.industry_rolls.keys()):
		parts.append("%s=%d" % [key, draws.industry_rolls[key]])
	for key: StringName in _sorted_keys(draws.regimes.keys()):
		parts.append("%s=%d,%d" % [key, draws.regimes[key], draws.growth_rolls.get(key, 0)])
	return parts


# ---------------------------------------------------------------- helpers

## One line from `pool`, from among those drawn least so far: a bag that
## refills when every line in it has been drawn equally (D200), where a line
## other lines require never counts as fewer than the rest (D347,
## `ChainRules.fewest_drawn`). Null when the pool is empty. `pool` is in id
## order, so the draw is the same everywhere.
static func _draw(
	pool: Array[Resource],
	counts: Dictionary[StringName, int],
	rng: RandomNumberGenerator,
	chains: ChainRules,
) -> Resource:
	if pool.is_empty():
		return null
	var eligible: Array[Resource] = chains.fewest_drawn(pool, counts)
	return eligible[rng.randi_range(0, eligible.size() - 1)]


static func _mood_fits(wanted: NewsBands.Mood, actual: NewsBands.Mood) -> bool:
	return wanted == NewsBands.Mood.ANY or wanted == actual


static func _company_tokens(state: GameState, company_id: StringName) -> Dictionary[String, String]:
	var tokens: Dictionary[String, String] = {COMPANY_TOKEN: "", INDUSTRY_TOKEN: ""}
	var row: StalkState = state.stalk_by_id(company_id)
	if row != null:
		tokens[COMPANY_TOKEN] = row.definition.display_name
	var company: CompanyState = state.market.company_by_id(company_id)
	if company != null:
		tokens[INDUSTRY_TOKEN] = _industry_name(state, company.profile.industry)
	return tokens


static func _industry_name(state: GameState, industry_id: StringName) -> String:
	var industry: IndustryState = state.market.industry_by_id(industry_id)
	if industry == null:
		return ""
	return industry.definition.display_name


static func _fill(text: String, tokens: Dictionary[String, String]) -> String:
	var filled: String = text
	for token: String in tokens:
		filled = filled.replace(token, tokens[token])
	return filled


static func _sorted_keys(keys: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for key: Variant in keys:
		out.append(key as StringName)
	out.sort_custom(_by_text)
	return out


static func _by_text(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)
