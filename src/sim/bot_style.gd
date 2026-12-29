class_name BotStyle
extends RefCounted
## How one bot invests in StalkleHeads, for a whole match. The base game's is
## `BotPersonality`.
##
## **A blend of two of the desk traders' strategies**, the owner's idea: a trader
## follows one strategy and holds one stalk, while a bot weighs two and holds a
## few. Worked out from the match's seed and the bot's player id, so it is never
## saved or sent, and never shown to players. See docs/decisions.md D463.


## The strategies a bot can blend. The other three are not lost: INDEXER and
## PANIC are the habits below, and SHORT is left out because players cannot
## short.
const BLENDED: Array[NpcStrategy.Value] = [
	NpcStrategy.Value.VALUE,
	NpcStrategy.Value.MOMENTUM,
	NpcStrategy.Value.CONTRARIAN,
	NpcStrategy.Value.INCOME,
	NpcStrategy.Value.GROWTH,
]

## How much of a bot's opinion the stronger strategy is, in percent.
const MIN_FIRST_PERCENT: int = 50
const MAX_FIRST_PERCENT: int = 75

## How many companies a bot likes to hold.
const MIN_COMPANIES: int = 3
const MAX_COMPANIES: int = 5

## How much of what it has a bot keeps in cash, in percent.
const MIN_RESERVE_PERCENT: int = 3
const MAX_RESERVE_PERCENT: int = 20

## The INDEXER habit: how many bots in a hundred keep part of their money in the
## fund, and how much, in percent.
const FUND_HOLDERS_PERCENT: int = 35
const MIN_FUND_PERCENT: int = 10
const MAX_FUND_PERCENT: int = 40

## The PANIC habit: how many bots in a hundred move part of their money to the
## bond after a bear year, and how much, in percent.
const NERVOUS_PERCENT: int = 30
const MIN_BOND_PERCENT: int = 30
const MAX_BOND_PERCENT: int = 70


var first: NpcStrategy.Value = NpcStrategy.Value.VALUE
var second: NpcStrategy.Value = NpcStrategy.Value.INCOME
var first_percent: int = 60
var companies_held: int = 4
var reserve_percent: int = 10
var fund_percent: int = 0
var bond_percent_after_a_bear_year: int = 0


static func for_player(match_seed: int, player_id: StringName) -> BotStyle:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = ("bot-style,%d,%s" % [match_seed, player_id]).hash()

	var made: BotStyle = BotStyle.new()
	made.first = BLENDED[rng.randi_range(0, BLENDED.size() - 1)]
	var others: Array[NpcStrategy.Value] = []
	for strategy: NpcStrategy.Value in BLENDED:
		if strategy != made.first and not are_opposites(strategy, made.first):
			others.append(strategy)
	made.second = others[rng.randi_range(0, others.size() - 1)]
	made.first_percent = rng.randi_range(MIN_FIRST_PERCENT, MAX_FIRST_PERCENT)
	made.companies_held = rng.randi_range(MIN_COMPANIES, MAX_COMPANIES)
	made.reserve_percent = rng.randi_range(MIN_RESERVE_PERCENT, MAX_RESERVE_PERCENT)
	if rng.randi_range(1, 100) <= FUND_HOLDERS_PERCENT:
		made.fund_percent = rng.randi_range(MIN_FUND_PERCENT, MAX_FUND_PERCENT)
	if rng.randi_range(1, 100) <= NERVOUS_PERCENT:
		made.bond_percent_after_a_bear_year = rng.randi_range(MIN_BOND_PERCENT, MAX_BOND_PERCENT)
	return made


## MOMENTUM buys what rose and CONTRARIAN what fell, so together they cancel out.
static func are_opposites(a: NpcStrategy.Value, b: NpcStrategy.Value) -> bool:
	var momentum: NpcStrategy.Value = NpcStrategy.Value.MOMENTUM
	var contrarian: NpcStrategy.Value = NpcStrategy.Value.CONTRARIAN
	return (a == momentum and b == contrarian) or (a == contrarian and b == momentum)
