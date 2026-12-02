class_name SourceReputation
extends RefCounted
## Each whisper source's reputation: the rating word it has now, which is also
## how far it really bends the truth and how often it is heard (decisions.md
## D304). Pure rules and data; `NewsSelector.reputation_for_round` says which
## table a round uses, and the host works the next one out each year.
##
## **Five people, one word each.** A source is a person (`WhisperRound.Line.
## person`), named for the rating it starts the match with: A. Whisper starts
## Rock Solid. Its **word** starts the same and moves with its record. A
## whisper from it is bent by the odds of its word now, not of where it
## started, and it is heard as often as its word is (`weights_by_person`).
##
## **Falls fast, climbs slowly** (the owner's idea, 2026-12-02). Every settled
## ordinary whisper moves a meter:
##
## - told the exact band: `EXACT_CREDIT`;
## - told the right direction (rise, hold or fall) but not the band:
##   `DIRECTION_CREDIT`;
## - pointed the wrong way: minus `MISS_COST` for the word it has now.
##
## A miss costs what makes a source that behaves exactly like its word break
## even on average, measured from 1,350 players' whispers at D253's odds, so a
## Hit-or-miss source that is wrong half the time stays Hit-or-miss and only a
## source doing worse than its word falls. At `CLIMB_AT` it goes up a word and
## at minus `DROP_AT` down one, the meter starting again at 0. `DROP_AT` is
## half `CLIMB_AT`: falling is twice as quick. One miss drops Rock Solid.
##
## **One record for the match**, not one per player: a source's real odds
## cannot differ between players. It counts every ordinary whisper of a round -
## the shared ones and every player's personal ones - in a fixed order, so the
## host alone works it out and sends the words with the year (`MarketSync`):
## a client never works out another player's personal whisper (D247).
##
## **The off switch is `ENABLED`.** False, every round uses `fresh()`: each
## person keeps its starting word, which is exactly the game before D304, to
## the draw.


## False turns reputation off: every source keeps its starting word all match.
const ENABLED: bool = true

## Meter credit for a whisper that told the exact band.
const EXACT_CREDIT: int = 20

## Meter credit for a whisper that told the right direction but another band.
const DIRECTION_CREDIT: int = 10

## What a whisper that pointed the wrong way costs, by the word the source
## has now, in `WhisperRules.ALL_SOURCES` order: (2 x exact + direction) /
## wrong-way, from the measured rates, in tenths.
const MISS_COST: Array[int] = [127, 30, 17, 12, 6]

## True: each person is heard as often as the word it has now. False: as
## often as the word it started with, whatever its word now (the balance
## tool's `--rep-heard=person`).
const HEARD_BY_WORD: bool = true

## The meter at which a source climbs a word.
const CLIMB_AT: int = 40

## How far below 0 the meter goes before a source drops a word.
const DROP_AT: int = 20

## By person (`WhisperRules.ALL_SOURCES` order: who starts Rock Solid first):
## the word each has now, and its meter.
var words: Array[WhisperRules.Source] = []
var meters: Array[int] = []


## Every person at its starting word, meters at 0: the table of the first
## round, and of every round while `ENABLED` is false.
static func fresh() -> SourceReputation:
	var table: SourceReputation = SourceReputation.new()
	for source: WhisperRules.Source in WhisperRules.ALL_SOURCES:
		table.words.append(source)
		table.meters.append(0)
	return table


func copy() -> SourceReputation:
	var table: SourceReputation = SourceReputation.new()
	table.words = words.duplicate()
	table.meters = meters.duplicate()
	return table


## The word `person` has now.
func word_of(person: WhisperRules.Source) -> WhisperRules.Source:
	return words[WhisperRules.ALL_SOURCES.find(person)]


## How often each person is heard, as weights by person: the weight of the
## word each has now, from `base` (by word, as `WhisperRules.SOURCE_WEIGHTS`).
## With every word where it started, `base` itself, so the roll is the same
## draw as before D304. Two people with one word are each heard that often.
func weights_by_person(base: Array[int], by_word: bool = HEARD_BY_WORD) -> Array[int]:
	if base.is_empty() or not by_word:
		return base
	var weights: Array[int] = []
	for word: WhisperRules.Source in words:
		weights.append(base[WhisperRules.ALL_SOURCES.find(word)])
	return weights


## The table after `lines` settle, in order. Squeeze and crash whispers count
## for nothing. A new table; this one is unchanged. `climb` and `drop` are
## `CLIMB_AT` and `DROP_AT` unless the balance tool sweeps them.
func after(lines: Array[WhisperRound.Line], climb: int = CLIMB_AT, drop: int = DROP_AT) -> SourceReputation:
	var table: SourceReputation = copy()
	for line: WhisperRound.Line in lines:
		if line.is_about_squeeze():
			continue
		table._settle(WhisperRules.ALL_SOURCES.find(line.person), credit_for(line), climb, drop)
	return table


## What `line` does to its source's meter, before the cost of a miss is known:
## `EXACT_CREDIT`, `DIRECTION_CREDIT`, or -1 for a whisper that pointed the
## wrong way.
static func credit_for(line: WhisperRound.Line) -> int:
	if line.said == line.truth:
		return EXACT_CREDIT
	var said: int = _direction(line.said)
	if said != 0 and said == _direction(line.truth):
		return DIRECTION_CREDIT
	return -1


## The people whose word differs from `before`, in person order.
func moved_from(before: SourceReputation) -> Array[WhisperRules.Source]:
	var moved: Array[WhisperRules.Source] = []
	if before == null:
		return moved
	for index: int in words.size():
		if before.words[index] != words[index]:
			moved.append(WhisperRules.ALL_SOURCES[index])
	return moved


func equals(other: SourceReputation) -> bool:
	return other != null and words == other.words and meters == other.meters


func _settle(index: int, credit: int, climb: int, drop: int) -> void:
	var at: int = WhisperRules.ALL_SOURCES.find(words[index])
	if credit < 0:
		meters[index] -= MISS_COST[at]
	else:
		meters[index] += credit
	if meters[index] >= climb and at > 0:
		words[index] = WhisperRules.ALL_SOURCES[at - 1]
		meters[index] = 0
	elif meters[index] <= -drop and at < WhisperRules.ALL_SOURCES.size() - 1:
		words[index] = WhisperRules.ALL_SOURCES[at + 1]
		meters[index] = 0
	elif at == 0:
		meters[index] = mini(meters[index], 0)
	elif at == WhisperRules.ALL_SOURCES.size() - 1:
		meters[index] = maxi(meters[index], 0)


## -1 for a fall, 0 for holding, 1 for a rise.
static func _direction(outcome: NewsBands.Outlook) -> int:
	return signi(WhisperRules.OUTCOMES.find(outcome) - WhisperRules.OUTCOMES.find(NewsBands.Outlook.HOLDS))
