class_name MarketNews
extends Resource
## One piece of StalkleHeads market news: the mode's own special event
## (docs/stalkleheads-design.md §8.5, decisions.md D209). A headline, the event
## text under it and, if it has one, an effect: an amount of dollars added to one
## company's price or to every living company of one industry. At most one a
## year, shown under THIS YEAR'S NEWS on the Market tab. Lives in a `NewsBook`
## in src/data/news/.
##
## **It moves prices**, so unlike every other news line it is chosen by the
## economy (`EarningsYearResolver`), with the match's own generator - from
## **this year's** mood and index move as they stand without it, then its
## amount is added (`MovesBeforeNews`, D301). So its mood and move are the
## year it is shown in. Like a base-game special event, its amount fades by
## half each year after.
##
## **The words are the owner's.**


## Unique across every news line. Never shown.
@export var id: StringName = &""

## The year's mood, as it stands without this news (D301): drawn in a bull or
## a bear year, or either.
@export var mood: NewsBands.Mood = NewsBands.Mood.ANY

## The year's index move, as it stands without this news (D301): the moves
## this line fits, one bit each, none ticked for any (`NewsBands.fits`, D242).
@export_flags("Crash", "Down", "Flat", "Up", "Surge") var moves: int = 0

## The headline, in large type. No `{...}` tokens.
@export_multiline var headline: String = ""

## The event text under the headline. May contain `{company}` and
## `{industry}`, the target's names. May be empty.
@export_multiline var text: String = ""

## The `CompanyProfile.id` the effect hits, or empty.
@export var target_company: StringName = &""

## The `IndustryDefinition.id` whose every living company the effect hits, or
## empty. At most one of the two targets is set.
@export var target_industry: StringName = &""

## Dollars added to each target's price this year: negative for a fall, 0 for
## news with no effect.
@export var amount: int = 0

## Ids of news lines, of any kind, that must each have been shown in an
## earlier year, and since this one last was, before this one can be: a
## follower plays once per showing of what it requires (decisions.md D210,
## D347).
@export var requires: Array[StringName] = []

## When ticked, this line is shown at most once a match. On the start of a chain
## it makes the whole story play once (decisions.md D347).
@export var plays_once: bool = false

## Movement conditions (D302): industries or companies that must have moved a
## certain way for this line to be drawn. Any one that holds is enough; none
## asks for nothing. See `MoveCondition` and `NewsMoves` for whose moves, and
## which year's, each reads.
@export var move_conditions: Array[MoveCondition] = []


## True when it names something for its amount to hit.
func has_target() -> bool:
	return not target_company.is_empty() or not target_industry.is_empty()
