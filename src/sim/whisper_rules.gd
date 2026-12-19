class_name WhisperRules
extends RefCounted
## How a whisper knows next year, and how far its source bends it
## (docs/stalkleheads-design.md §8.4 and §8.6, decisions.md D205, D249). Pure
## rules; the choosing is `NewsSelector.whispers_for`.
##
## **The truth** (D249). A whisper is about how next year will **move**, in five
## bands from falls sharply to rises sharply (`NewsBands.Outlook`), not about
## expectations: before D249 a company "much better than expected" could still
## fall, because the expectation itself was a fall.
##
## - **A company:** the change in its value next year - fair value times shares,
##   so a split is no change - before market news, trading and any squeeze
##   (`company_change_percent`). Everything it needs is settled when the
##   whisper is heard: next year's regime and growth roll and its industry's
##   swing are the kept draws (D205); the industry's carried-over year and next
##   year's sentiment (this year's index move) are on the record. It is worked
##   out by the game's own code - `IndustryState.performance_after`,
##   `CompanyState.replay_earnings`, `reprice` with no event and no flow - on a
##   copy, so it is exactly what the year will compute and the real state is
##   never touched.
## - **An industry:** its whole performance next year, the figure on the
##   Industries tab (`industry_performance_next`).
##
## The price is still not promised: market news, trading and a squeeze move it
## too, and none of them can be known a year ahead.
##
## **The source.** Each whisper comes from one of five sources, picked by
## `SOURCE_WEIGHTS`, so the good sources are heard less often than the poor
## ones (decisions.md D238). The source decides how far the outcome the whisper
## tells is from the truth: the true band, a band next to it, or one two or
## more away.


enum Source { ROCK_SOLID, CREDIBLE, HIT_OR_MISS, QUESTIONABLE, GOSSIP }

const ALL_SOURCES: Array[Source] = [
	Source.ROCK_SOLID,
	Source.CREDIBLE,
	Source.HIT_OR_MISS,
	Source.QUESTIONABLE,
	Source.GOSSIP,
]

## As shown beside a whisper. The owner's names (design §8.4).
const SOURCE_NAMES: Dictionary[Source, String] = {
	Source.ROCK_SOLID: "Rock Solid",
	Source.CREDIBLE: "Credible",
	Source.HIT_OR_MISS: "Hit-or-miss",
	Source.QUESTIONABLE: "Questionable",
	Source.GOSSIP: "Gossip",
}

## Each source's name while the content gives none (D252): placeholders for
## the owner to replace, in a news book's Whisper Source Names (D305).
const PLACEHOLDER_NAMES: Dictionary[Source, String] = {
	Source.ROCK_SOLID: "A. Whisper",
	Source.CREDIBLE: "B. Whisper",
	Source.HIT_OR_MISS: "C. Whisper",
	Source.QUESTIONABLE: "D. Whisper",
	Source.GOSSIP: "E. Whisper",
}

## Percent chance of telling the true band (x) and a band one away (y). The
## rest is a band two or more away. Lowered from design §8.4's first proposal
## (85/60/40/30/20 true) by decisions.md D253, after whispers about value (D249)
## made them right too often. Rock Solid is still never two or more away.
const ODDS: Dictionary[Source, Vector2i] = {
	Source.ROCK_SOLID: Vector2i(65, 35),
	Source.CREDIBLE: Vector2i(40, 35),
	Source.HIT_OR_MISS: Vector2i(30, 35),
	Source.QUESTIONABLE: Vector2i(20, 35),
	Source.GOSSIP: Vector2i(10, 30),
}

## How often what a whisper is about ends the year flat (HOLDS), in percent.
## Measured, not chosen: 13.3% of 26,000 whispers over 650 ten-year matches
## (decisions.md D443). No whisper ever says HOLDS, so each of these is wrong.
const FLAT_PERCENT: int = 13

## How often each source is heard, as weights in `ALL_SOURCES` order: Rock
## Solid 5%, Credible 10%, Hit-or-miss 25%, Questionable 30%, Gossip 30%
## (decisions.md D253). Before it 15/15/25/25/20 (D238); before that, evenly.
const SOURCE_WEIGHTS: Array[int] = [5, 10, 25, 30, 30]

## The five bands, worst first: the true outcome is any of them, a whisper
## tells any but HOLDS (D364). Their order is what "one band away" means.
const OUTCOMES: Array[NewsBands.Outlook] = [
	NewsBands.Outlook.FALLS_SHARPLY,
	NewsBands.Outlook.FALLS,
	NewsBands.Outlook.HOLDS,
	NewsBands.Outlook.RISES,
	NewsBands.Outlook.RISES_SHARPLY,
]

## A company's band edges, in percent change of value (D249): HOLDS within
## `x` either way, inclusive; RISES or FALLS beyond it; SHARPLY at `y` or more.
## Fair value moves widely, so these are wider than the news's move bands: a
## probe of 9,656 company-years put each band at 13% to 26%.
const COMPANY_EDGES: Vector2 = Vector2(5.0, 20.0)

## An industry's band edges, in its performance next year (D249). A probe put
## each band at 17% to 22%.
const INDUSTRY_EDGES: Vector2 = Vector2(3.0, 10.0)


## The band for a change of `percent`, with `edges` as `COMPANY_EDGES`.
static func band_for(percent: float, edges: Vector2) -> NewsBands.Outlook:
	if percent <= -edges.y:
		return NewsBands.Outlook.FALLS_SHARPLY
	if percent < -edges.x:
		return NewsBands.Outlook.FALLS
	if percent <= edges.x:
		return NewsBands.Outlook.HOLDS
	if percent < edges.y:
		return NewsBands.Outlook.RISES
	return NewsBands.Outlook.RISES_SHARPLY


## An industry's performance next year, from its kept `swing`, its
## performance this year and next year's sentiment: what `IndustryState.replay`
## will compute.
static func industry_performance_next(swing: int, performance_now: float, sentiment: float) -> float:
	return IndustryState.performance_after(swing, performance_now, sentiment)


## A company's change in value next year, in percent: fair value times shares
## after next year's earnings and valuation, against now. `now` is the company
## at the end of this year and is not changed: a copy is run through the
## game's own earnings and valuation, with no event and no flow. `market_tide`
## is the tide next year's prices will be valued on (D387). 0 when it has no
## value now.
static func company_change_percent(
	now: CompanyState,
	next_regime: EarningsRegime.Value,
	growth_roll: int,
	industry_performance: float,
	sentiment: float,
	match_years: int,
	market_tide: float = 0.0,
) -> float:
	var value_now: float = now.fair_value * float(now.shares_outstanding)
	if value_now <= 0.0:
		return 0.0
	var next: CompanyState = now.copy()
	next.replay_earnings(next_regime, growth_roll, industry_performance, match_years)
	next.reprice(sentiment, industry_performance, 0, 0, PriceIdentity.FLOW_LIMIT_FRACTION, market_tide)
	var value_next: float = next.fair_value * float(next.shares_outstanding)
	return value_next / value_now * 100.0 - 100.0


## The name of the source with rating `source` (D252): from `names`, Rock
## Solid first, where it has one; otherwise the placeholder. Each rating is one
## person, the same every match; a name says nothing the rating does not.
static func source_name(source: Source, names: PackedStringArray = []) -> String:
	var index: int = ALL_SOURCES.find(source)
	if index >= 0 and index < names.size() and not names[index].strip_edges().is_empty():
		return names[index]
	return PLACEHOLDER_NAMES.get(source, "")


## The full name of `person` (D306), from `full_names`, Rock Solid first, or
## empty: then nothing is shown when the mouse rests on its display name.
static func source_full_name(person: Source, full_names: PackedStringArray = []) -> String:
	var index: int = ALL_SOURCES.find(person)
	if index >= 0 and index < full_names.size():
		return full_names[index].strip_edges()
	return ""


## One of the five sources, by `weights`, one per source in `ALL_SOURCES`
## order. One draw. The game passes none, so `SOURCE_WEIGHTS`; only the balance
## tool passes others (decisions.md D237). Empty picks evenly.
static func roll_source(rng: RandomNumberGenerator, weights: Array[int] = SOURCE_WEIGHTS) -> Source:
	if weights.is_empty():
		return ALL_SOURCES[rng.randi_range(0, ALL_SOURCES.size() - 1)]
	var total: int = 0
	for weight: int in weights:
		total += maxi(0, weight)
	var roll: int = rng.randi_range(1, maxi(1, total))
	for index: int in ALL_SOURCES.size():
		roll -= maxi(0, weights[index])
		if roll <= 0:
			return ALL_SOURCES[index]
	return ALL_SOURCES[-1]


## The outcome a whisper from `source` tells, when the truth is `truth`. One
## draw when it tells the truth, two otherwise. One band off goes either way
## evenly, or the only way there is at an end; two or more off picks evenly
## among the bands that far away. `odds` is `ODDS` in the game; only the
## balance tool passes another table (decisions.md D236).
##
## **A whisper never says HOLDS** (decisions.md D364). HOLDS is still a real
## result (`band_for`), but it is never told: it is left out of the bands one
## or more away, and when the truth is HOLDS there is no exact band to tell,
## so the source tells one band off instead. A whisper about a subject that
## then holds is wrong.
static func distort(
	truth: NewsBands.Outlook,
	source: Source,
	rng: RandomNumberGenerator,
	odds_table: Dictionary[Source, Vector2i] = ODDS,
) -> NewsBands.Outlook:
	var odds: Vector2i = odds_table[source]
	var roll: int = rng.randi_range(1, 100)
	if roll <= odds.x and truth != NewsBands.Outlook.HOLDS:
		return truth
	var near: bool = roll <= odds.x + odds.y
	var at: int = OUTCOMES.find(truth)
	var options: Array[NewsBands.Outlook] = []
	for index: int in OUTCOMES.size():
		if OUTCOMES[index] == NewsBands.Outlook.HOLDS:
			continue
		var distance: int = absi(index - at)
		if (near and distance == 1) or (not near and distance >= 2):
			options.append(OUTCOMES[index])
	if options.is_empty():
		return truth
	return options[rng.randi_range(0, options.size() - 1)]


## How often a whisper from `source` is correct, in percent, as its tooltip
## says (decisions.md D443). Correct is the right direction, up or down, as
## reputation counts it. From a rise or a fall, the true band and the band next
## to it that can be told both point the right way (`distort`), so it is those
## two chances, less the years that end flat. Not for a squeeze or crash
## whisper, which this table does not bend.
static func correct_percent(source: Source) -> int:
	var odds: Vector2i = ODDS[source]
	return roundi(float((odds.x + odds.y) * (100 - FLAT_PERCENT)) / 100.0)


## How many bands apart two outcomes are: 0 when a whisper came true.
static func distance(a: NewsBands.Outlook, b: NewsBands.Outlook) -> int:
	return absi(OUTCOMES.find(a) - OUTCOMES.find(b))
