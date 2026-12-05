class_name CompanyNews
extends Resource
## One line of company news: at most one per company a year, under IN THE NEWS
## on the Company tab, chosen by how far the company's price moved this year
## (docs/stalkleheads-design.md §8.1, decisions.md D211). Flavor only: it moves
## nothing. Lives in a `NewsBook` in src/data/news/.
##
## A line naming a company is preferred to one that leaves it empty, which can
## be about any company and says which with `{company}`. The base game's
## special events for the companies both games share were carried over as
## company news, spread across the moves.


## Unique across every news line. Never shown.
@export var id: StringName = &""

## The `CompanyProfile.id` this is about, or empty for any company.
@export var company_id: StringName = &""
## With `company_id` empty: the `IndustryDefinition.id` whose companies this
## may be about, any one of them, or empty for any company at all (D243). A
## line for the company itself is preferred to one for its industry, and that
## to one for any company. At most one of the two is set.
@export var industry_id: StringName = &""

## The company's own price move this year: the moves this line fits, one bit
## each, none ticked for any (`NewsBands.fits`, D242).
@export_flags("Crash", "Down", "Flat", "Up", "Surge") var moves: int = 0

## May contain `{company}` and `{industry}`.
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
