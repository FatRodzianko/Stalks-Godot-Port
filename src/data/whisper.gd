class_name Whisper
extends Resource
## One whisper line: a rumor about a company or an industry, heard at the end
## of a year and **about the next one** (docs/stalkleheads-design.md §8.4,
## decisions.md D205). Lives in a `NewsBook` in src/data/news/.
##
## **What a line means is its `outcomes`**: how next year will move - for a
## company its value (fair value, before news, trading and squeezes), for an
## industry its year - falls sharply, falls, holds, rises or rises sharply
## (design §8.6, D249; before it, against expectations). The words need not
## mention it at all ("the CEO has been at the golf course more than the board
## room" is a FALLS line). The
## selector picks a company or industry, works out its real outcome from next
## year's kept draws, lets a **source** (Rock Solid to Gossip) bend it, and then
## draws a line written for the outcome the source tells. So a line is always
## said with conviction; how far to trust it is the source's.
##
## **The words are the owner's.** Until written, `text` is a placeholder that
## names its slot - `{industry}, rises sharply` (§8.3).


## Unique across every news line. Never shown.
@export var id: StringName = &""

## Whether this line is about a company or an industry.
@export var about: NewsBands.Subject = NewsBands.Subject.COMPANY

## A company id (an industry id, when `about` is INDUSTRY) this line may only
## be said of. Empty: whichever one the selector picks. A line for one subject
## is preferred over a general one when that subject comes up.
@export var subject: StringName = &""
## A company whisper (and a squeeze or crash one) with `subject` empty may name
## an industry here: it is then said only of that industry's companies, any one
## of them (D243). Preferred to a line for any company, after one for the
## company itself. Empty for an industry whisper.
@export var subject_industry: StringName = &""

## The outcomes this line may be heard for, one bit each (`NewsBands.fits`,
## D242): a line ticked for Falls sharply and Falls can say either. A company or
## industry whisper ticks at least one: a rumor that means nothing is not a
## rumor. A squeeze or crash whisper has no outcome and leaves them all empty.
## Holds can be ticked but is never heard: a whisper never says holds
## (decisions.md D364), so a line ticked for Holds alone is never shown.
@export_flags("Falls sharply", "Falls", "Holds", "Rises", "Rises sharply") var outcomes: int = 0

## A company line may contain `{company}` and `{industry}` (its industry); an
## industry line only `{industry}`.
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
