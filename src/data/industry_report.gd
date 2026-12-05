class_name IndustryReport
extends Resource
## One industry report: at most one per industry a year, on the Industries
## tab, chosen by how far that industry moved (docs/stalkleheads-design.md
## §8.1). Lives in a `NewsBook` in src/data/news/.
##
## A report naming an industry is preferred to one that leaves it empty, which
## can be about any industry and says which with `{industry}`.
##
## **The words are the owner's.** Until written, `text` is a placeholder that
## names its slot - `INDUSTRY REPORT: energy, down` (§8.3).


## Unique across every news line. Never shown.
@export var id: StringName = &""

## The `IndustryDefinition.id` this is about, or empty for any industry.
@export var industry_id: StringName = &""

@export var mood: NewsBands.Mood = NewsBands.Mood.ANY

## The industry's own performance this year: the moves this line fits, one
## bit each, none ticked for any (`NewsBands.fits`, D242).
@export_flags("Crash", "Down", "Flat", "Up", "Surge") var moves: int = 0

## May contain `{industry}`, the industry's display name.
@export_multiline var text: String = ""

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

## Ids of news lines that must be drawn **in the same year** for this one to
## be: it then comes first for its slot, every year they are (D244). Only an
## earlier kind in the year may be one (`SameYearRules`).
@export var requires_same_year: Array[StringName] = []
