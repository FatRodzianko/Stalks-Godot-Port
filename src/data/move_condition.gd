class_name MoveCondition
extends Resource
## One movement condition on a news line (decisions.md D302): "Energy must be
## Up or Surge this year", "this company must have crashed", "its own industry
## must be Down". A line keeps a list of them in `move_conditions`; **any one
## that holds is enough**, the same way a line's own `moves` fits when any
## ticked move matches. An empty list asks for nothing.
##
## It sits inside a news line in a `NewsBook` file, never in a file of its
## own. Which year's moves it reads is the line's kind's, set out in
## `NewsMoves`: this year's for everything shown this year (market news reads
## them without its own dollars, D301), and the year just played for a whisper
## heard at its end.
##
## **The edges of each move** are the ones the news uses for what it reads.
## On an industry (`NewsSelector.move_band`): Crash at -15% or below, Down
## below -3%, Flat from -3% to +3%, Up below +15%, Surge at +15% or above. On
## a company (`NewsSelector.company_move_band`, D429): Crash at -35% or below
## and Surge at +35% or above, the rest the same. Never the market index's
## edges (D401): a condition reads a company or an industry.


## Whose move the condition reads.
## - INDUSTRY: the industry named in `target_id`.
## - COMPANY: the company named in `target_id`. One that is not trading that
##   year never satisfies it.
## - ITS_SUBJECT: whatever the line itself is about when it is drawn - the
##   industry an industry headline is for, the company a company news line or
##   whisper is for, market news's target, the company a trader picked. Lets
##   one "(any)" line say "and it must be Up".
## - ITS_INDUSTRY: the industry of that subject; for an industry, the industry
##   itself.
enum Target { INDUSTRY, COMPANY, ITS_SUBJECT, ITS_INDUSTRY }


@export var target: Target = Target.INDUSTRY

## The `IndustryDefinition.id` or `CompanyProfile.id` read, for INDUSTRY and
## COMPANY. Empty for ITS_SUBJECT and ITS_INDUSTRY.
@export var target_id: StringName = &""

## The moves that satisfy it, one bit each, as a line's own `moves`
## (`NewsBands.fits`, D242). At least one must be ticked; the validator
## refuses a condition that asks for nothing.
@export_flags("Crash", "Down", "Flat", "Up", "Surge") var moves: int = 0
