class_name GameSettings
extends Resource
## Everything chosen before a match starts.
##
## The original called these "lobby settings", since every game ran through a Steam
## lobby. The port calls them game settings because it must support true
## single-player with no Steam involved at all.
##
## See docs/game-rules.md §2.


## What the host calls this match. Shown as the lobby's heading on every
## machine in it, and as the row in the online games list.
##
## A setting rather than lobby metadata because it has to reach the clients,
## and the settings already do: they travel with the opening snapshot. Steam
## lobby data would only reach somebody browsing, not somebody already in.
##
## Blank means "name it after the host", which `Main` fills in when the match
## is created, so by the time anybody sees this it always says something.
@export var game_name: String = ""

## Which game this match is: the base game or StalkleHeads. **The base game by
## default**, so anything that builds settings without choosing — a test, a
## launch flag, a snapshot from an older build — plays exactly as it always has.
##
## Read once, by `MatchSetup`, when the match is built. Nothing during the match
## asks it again (docs/stalkleheads-design.md §9.4 and §10.2, decisions.md D171).
@export var mode: GameMode.Value = GameMode.Value.BASE

## Whether an online game is reachable only by invitation. Steam-only and
## meaningless offline — see docs/game-rules.md §2. An invite-only lobby is
## created `k_ELobbyTypePrivate`, which the in-game browser never lists.
@export var invite_only: bool = false

## The least and the most a match can start anybody with, from the original:
## its create-game form tested `wealth > 149 && wealth < 69421`. 69,420 is a
## joke and it is the ceiling on purpose.
##
## Here rather than on the title screen's spin box alone, so that a match
## built any other way — a launch flag, a test, a future lobby setting — is
## held to the same bounds as one a player typed.
const MIN_STARTING_CASH: int = 150
const MAX_STARTING_CASH: int = 69420

@export_range(150, 69420) var starting_cash: int = 10000

@export_range(2, 99) var max_years: int = 10

## How many players the match will hold, host included.
##
## **Ten by default, which is "no limit".** The title screen's field defaults
## to 4, as the original's did, but that is a default of the *form*: anything
## that builds settings without going through the form — a test, a launch
## flag, a single-player match — means "do not get in my way", and a default
## of 1 would silently make every such match refuse its second player.
@export_range(1, 10) var player_count: int = 10

## How many bots join a match played alone (docs/decisions.md D462). None by
## default. An online game does not read this: its host adds bots in the lobby.
@export_range(0, 9) var bot_count: int = 0

@export var loans_enabled: bool = false

## Whether a player may borrow again once their loan is settled.
##
## **Off by default, which is the base game**: one loan per player for the whole
## match, even after it is paid off (decisions.md D27). StalkleHeads turns it on
## (docs/stalkleheads-design.md §14 q2). Still one loan *at a time* either way:
## this frees the slot once the loan is paid off, it does not add a second slot.
## See decisions.md D159.
@export var multiple_loans_enabled: bool = false

## Whether players have a margin account (StalkleHeads; see MarginRules and
## docs/margin-trading-study.md). **Off by default, which is the base game.**
## A setting rather than a mode check, so the shared year settlement may read it
## (decisions.md D152, as D159 does). `MatchSetup.apply_mode_rules` sets it for
## a StalkleHeads match whose Loans setting is on (D265).
@export var margin_enabled: bool = false

## Seed for the match RNG. Recorded as part of match state so any game can be
## replayed exactly — the basis of every determinism test. 0 means "choose one at
## match start and write it back here".
@export var rng_seed: int = 0

@export_group("Market Odds")

## Relative weights for the yearly mood. The original is 7 bull to 5 bear,
## i.e. 58.3% bull — see docs/game-rules.md §4.2.
@export var bull_weight: int = 7
@export var bear_weight: int = 5

## Chance in 100 that a stalk moves *against* the year's mood. The original rolls
## a 10-sided value and takes the top face, so 10%.
@export_range(0, 100) var contrarian_chance_percent: int = 10

@export_group("Long Game Softening")
## Price swings are damped in longer games so prices do not run away. Applied only
## to the normal move, never to a contrarian one. Undocumented in the original's
## write-up but present in its code — see docs/game-rules.md §4.4.

@export var soften_major_above_years: int = 49
@export var soften_major_bear: float = 0.45
@export var soften_major_bull: float = 0.50

@export var soften_minor_above_years: int = 19
@export var soften_minor_bear: float = 0.70
@export var soften_minor_bull: float = 0.80


## Returns the multiplier to apply to a normal yearly change, given this match's
## length and the year's mood. 1.0 means no softening.
func softening_multiplier(mood: MarketMood.Value) -> float:
	var is_bear: bool = mood == MarketMood.Value.BEAR
	if max_years > soften_major_above_years:
		return soften_major_bear if is_bear else soften_major_bull
	if max_years > soften_minor_above_years:
		return soften_minor_bear if is_bear else soften_minor_bull
	return 1.0
