class_name WhisperSources
extends RefCounted
## The five named sources of a match and their hidden ratings
## (docs/stalkleheads-design.md §8.7, decisions.md D250). Pure rules and data;
## `NewsSelector.sources_at` builds the table for a year.
##
## **The deal.** At match start five sources are dealt, one of each rating, each
## with a name. The rating a source is dealt fixes how often it is heard all
## match (`WhisperRules.SOURCE_WEIGHTS`, D238), so a drift never shows in how
## often a name turns up.
##
## **Drift.** At the end of each year after the first, each source has
## `DRIFT_PERCENT` chance to move one rating, up or down at even odds; at Rock
## Solid it can only move down, at Gossip only up. Its record plays no part, so
## a lucky source does not get luckier. Never shown: a player notices it in the
## source's recent record.
##
## **The claim.** Each whisper carries the rating its source claims for it
## (`claim`): usually the true one, otherwise a better one, never worse.
##
## **Hidden.** The ratings are never for the screen: what a player sees is the
## name, the claim and the record (`WhisperReputation`). Worked out on every peer
## from the kept draws, with its own generators, never the match's, so nothing
## travels and a rejoiner or a promoted host sees the same table.


## How many sources a match has: one of each rating.
const COUNT: int = 5

## Each source's chance a year, in percent, of moving one rating.
const DRIFT_PERCENT: int = 10

## A source's chance, in percent, of claiming its true rating for a whisper.
const CLAIM_HONEST_PERCENT: int = 60

## The names used while the content has fewer than `COUNT`. Placeholders, for
## the owner to replace with a pool of names in the news books.
const PLACEHOLDER_NAMES: PackedStringArray = [
	"SOURCE NAME 1", "SOURCE NAME 2", "SOURCE NAME 3", "SOURCE NAME 4", "SOURCE NAME 5",
]


## By slot: the rating each source was dealt, which also fixes how often it is
## heard.
var dealt: Array[WhisperRules.Source] = []

## By slot: each source's rating now. Hidden.
var current: Array[WhisperRules.Source] = []

## By slot: each source's name.
var names: PackedStringArray = []


## The match's five sources, dealt from year 1's draws: a rating each, in an
## order shuffled by its own generator, and a name each from `pool` (five
## distinct names drawn from it when it has five or more, the placeholders
## otherwise).
static func deal(draws: KeptDraws, pool: PackedStringArray = []) -> WhisperSources:
	var rng: RandomNumberGenerator = _rng("sources dealt", 1, draws)
	var table: WhisperSources = WhisperSources.new()
	var ratings: Array[WhisperRules.Source] = WhisperRules.ALL_SOURCES.duplicate()
	_shuffle(ratings, rng)
	table.dealt = ratings
	table.current = ratings.duplicate()
	if pool.size() >= COUNT:
		var left: PackedStringArray = pool.duplicate()
		left.sort()
		for _slot: int in COUNT:
			var index: int = rng.randi_range(0, left.size() - 1)
			table.names.append(left[index])
			left.remove_at(index)
	else:
		table.names = PLACEHOLDER_NAMES.duplicate()
	return table


## A copy after the drift at the end of `year`, drawn from that year's draws
## with its own generator. `percent` is `DRIFT_PERCENT` in the game; only the
## balance tool passes another.
func drifted(draws: KeptDraws, year: int, percent: int = DRIFT_PERCENT) -> WhisperSources:
	var twin: WhisperSources = copy()
	var rng: RandomNumberGenerator = _rng("sources drift", year, draws)
	var last: int = WhisperRules.ALL_SOURCES.size() - 1
	for slot: int in twin.current.size():
		var moves: bool = rng.randi_range(1, 100) <= percent
		var down: bool = rng.randi_range(0, 1) == 0
		if not moves:
			continue
		var at: int = WhisperRules.ALL_SOURCES.find(twin.current[slot])
		if at == 0:
			down = true
		elif at == last:
			down = false
		# ALL_SOURCES runs best first, so a worse rating is a higher index.
		var to: int = at + 1 if down else at - 1
		twin.current[slot] = WhisperRules.ALL_SOURCES[to]
	return twin


func copy() -> WhisperSources:
	var twin: WhisperSources = WhisperSources.new()
	twin.dealt = dealt.duplicate()
	twin.current = current.duplicate()
	twin.names = names.duplicate()
	return twin


## The slot of the source dealt `rating`, or -1.
func slot_dealt(rating: WhisperRules.Source) -> int:
	return dealt.find(rating)


## The rating a source of true rating `truth` claims for one whisper. Two
## draws: the truth with `honest_percent` chance, otherwise a better rating
## picked evenly. Never worse; Rock Solid always claims Rock Solid.
static func claim(
	truth: WhisperRules.Source,
	rng: RandomNumberGenerator,
	honest_percent: int = CLAIM_HONEST_PERCENT,
) -> WhisperRules.Source:
	var honest: bool = rng.randi_range(1, 100) <= honest_percent
	var at: int = WhisperRules.ALL_SOURCES.find(truth)
	var better: int = rng.randi_range(0, maxi(0, at - 1))
	if honest or at <= 0:
		return truth
	return WhisperRules.ALL_SOURCES[better]


static func _rng(kind: String, year: int, draws: KeptDraws) -> RandomNumberGenerator:
	var parts: PackedStringArray = [kind, str(year)]
	if draws != null:
		for key: StringName in _sorted(draws.industry_rolls.keys()):
			parts.append("%s=%d" % [key, draws.industry_rolls[key]])
		for key: StringName in _sorted(draws.regimes.keys()):
			parts.append("%s=%d,%d" % [key, draws.regimes[key], draws.growth_rolls.get(key, 0)])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = ",".join(parts).hash()
	return rng


static func _sorted(keys: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for key: Variant in keys:
		out.append(key as StringName)
	out.sort_custom(_by_text)
	return out


static func _by_text(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)


## Fisher-Yates with `rng`, so every peer shuffles alike.
static func _shuffle(items: Array[WhisperRules.Source], rng: RandomNumberGenerator) -> void:
	for index: int in range(items.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var held: WhisperRules.Source = items[index]
		items[index] = items[other]
		items[other] = held
