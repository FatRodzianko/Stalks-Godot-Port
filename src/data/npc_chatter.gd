class_name NpcChatter
extends Resource
## One line of NPC chatter: what a desk trader says about what it did in a
## year, shown under its name on the Company tab and on the side panel's DESK
## page (docs/stalkleheads-design.md §8.1). At most one per trader a year.
##
## **Two places hold chatter.** Each trader's own `.tres` in src/data/traders/
## has one line per situation (`chatter_bought` and so on); `NewsContent`
## turns those into `NpcChatter` lines with `npc_id` set. A line in a
## `NewsBook` can also be written for every trader of a strategy, with
## `npc_id` empty. A trader's own line is preferred to its strategy's.
##
## **The words are the owner's.** The trader files hold placeholders that say
## only what was traded - `Bought {bought}` (decisions.md D255).


## Unique across every news line. Never shown.
@export var id: StringName = &""

## The `NpcTraderDefinition.id` this is for, or empty for every trader of
## `strategy`.
@export var npc_id: StringName = &""

## Read only when `npc_id` is empty.
@export var strategy: NpcStrategy.Value = NpcStrategy.Value.VALUE

@export var situation: NpcTraderDefinition.Situation = NpcTraderDefinition.Situation.BOUGHT

## May contain `{trader}`, the trader's display name; `{company}`, the
## company it picked (empty when it picked nothing); and `{bought}`, `{sold}`,
## `{shorted}`, `{covered}`, the tickers it traded that way that year
## (`NewsSelector.CHATTER_TOKENS`, D255).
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
