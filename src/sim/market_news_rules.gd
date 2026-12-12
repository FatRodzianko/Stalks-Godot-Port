class_name MarketNewsRules
extends RefCounted
## How a StalkleHeads year's market news is chosen and whom it hits
## (docs/stalkleheads-design.md §8.5, decisions.md D209, D210).
##
## **Chosen by the economy.** Market news moves prices, so it is drawn by the
## year's resolver with the match's own generator, before its dollars are added:
## one line whose mood and move match **this year's** mood and index move as
## they stand without it (`MovesBeforeNews`, D301), whose movement conditions
## hold on the same moves (`NewsMoves`, D302), whose chain allows it
## (`ChainRules`, D347: what it requires shown since it last was, its story not
## left unfinished, not spent if it plays once), and whose target is still
## trading. Among those, a follow-up line is drawn first (D210); otherwise the
## lines drawn least so far in this match, the way every other news line is
## bagged (D200). One draw from the generator when anything can be drawn, none
## when nothing can.
##
## **The amount goes to each target.** A company target gets it; an industry
## target gives every company of that industry still trading the same amount.
## Like a base-game special event it then fades by half a year.
##
## Pure rules: no nodes, no autoloads. The host draws; a client is sent the
## line's id and rebuilds the hits with `hits`.


## True when the market news draw needs to know what has been shown before:
## some market news line requires another, is required by any line, or plays
## once (D210, D347). Content without any of those costs nothing.
static func needs_history(content: NewsContent) -> bool:
	if content == null:
		return false
	var market_ids: Dictionary[StringName, bool] = {}
	for line: MarketNews in content.market_news:
		if not line.requires.is_empty() or line.plays_once:
			return true
		market_ids[line.id] = true
	for line: Resource in content.all_lines():
		var required: Array[StringName] = line.get("requires")
		for id: StringName in required:
			if market_ids.has(id):
				return true
	return false


## The year's market news, drawn for the year `state` has just opened. `shown`
## holds, for every news line shown in an earlier year, the last year it was
## (`NewsSelector.shown_through`). Null when no line can be drawn.
## `this_year` is the year's moves without the news (D301).
static func draw(
	state: GameState,
	shown: Dictionary[StringName, int],
	rng: RandomNumberGenerator,
	this_year: MovesBeforeNews,
) -> MarketNews:
	var content: NewsContent = state.market.news
	if content == null:
		return null
	var chains: ChainRules = ChainRules.new(content, shown)
	var mood: NewsBands.Mood = NewsSelector.mood_band(this_year.mood)
	var move: NewsBands.Move = NewsSelector.market_move_band(this_year.index_move_percent)
	var moves: NewsMoves = NewsMoves.before_market_news(this_year)
	var follow_ups: Array[MarketNews] = []
	var ordinary: Array[MarketNews] = []
	for line: MarketNews in content.market_news:
		if line.mood != NewsBands.Mood.ANY and line.mood != mood:
			continue
		if not NewsBands.fits(line.moves, move):
			continue
		if not chains.ready(line):
			continue
		if line.has_target() and hits(state, line).is_empty():
			continue
		if not moves.allows(line, line.target_company, _industry_of_target(state, line)):
			continue
		if chains.is_waiting_follow_up(line):
			follow_ups.append(line)
		else:
			ordinary.append(line)
	var pool: Array[MarketNews] = follow_ups
	if pool.is_empty():
		pool = ordinary
	if pool.is_empty():
		return null

	var lines: Array[Resource] = []
	lines.assign(pool)
	var eligible: Array[Resource] = chains.fewest_drawn(lines, drawn_before(state))
	return eligible[rng.randi_range(0, eligible.size() - 1)] as MarketNews


## Every company `news` hits, with the dollars it adds to each: its company, or
## every living company of its industry. Empty for no news, news with no
## target, or a target with nobody left trading.
static func hits(state: GameState, news: MarketNews) -> Dictionary[StringName, int]:
	var found: Dictionary[StringName, int] = {}
	if news == null or not news.has_target():
		return found
	for company: CompanyState in state.market.companies:
		var row: StalkState = state.stalk_by_id(company.id)
		if row == null or row.is_bankrupt:
			continue
		if company.id == news.target_company or company.profile.industry == news.target_industry:
			found[company.id] = news.amount
	return found


## The industry market news is about, for its movement conditions (D302): its
## target industry, or its target company's industry; empty for none.
static func _industry_of_target(state: GameState, news: MarketNews) -> StringName:
	if not news.target_industry.is_empty():
		return news.target_industry
	var company: CompanyState = state.market.company_by_id(news.target_company)
	if company == null:
		return &""
	return company.profile.industry


## How many times each market news line was drawn in the years before the one
## `state` has just opened.
static func drawn_before(state: GameState) -> Dictionary[StringName, int]:
	var counts: Dictionary[StringName, int] = {}
	for year: int in range(1, state.year):
		var result: EarningsYearResult = MarketReadouts.result_for_year(state, year)
		if result != null and result.market_news != null:
			counts[result.market_news.id] = counts.get(result.market_news.id, 0) + 1
	return counts
