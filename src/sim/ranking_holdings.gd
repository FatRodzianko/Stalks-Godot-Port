class_name RankingHoldings
extends RefCounted
## What a player owns, as the rankings' hover text says it: which stalks, never
## how many shares. See docs/decisions.md D336.
##
## **Ownership only.** The one question asked is `PlayerState.invests_in`, the
## same one the base game's Investors list and the Company tab's INVESTORS ask
## (D103), so the three can never disagree about who is in what. Every client
## holds every player's holdings (D105), so this answers the same on the host,
## on a client and offline.
##
## **BERRY BONDS is left out**, not shown as "(anonymous)": the Investors lists
## never name who sits in the safe haven (D103), and a line saying so in a
## player's tooltip would name them. A player holding only BERRY BONDS reads as
## owning nothing. Driven by `investors_are_anonymous`, not by the id.
##
## **Base game: full names, one per line, in the board's order.** The ten
## stalks are always on the board in that order, so the tooltip reads like it.
##
## **StalkleHeads: tickers, alphabetical, comma-separated.** Its Exchange
## re-sorts by whatever column a viewer picks, so board order would differ from
## one player's screen to the next; alphabetical is the same for everybody.
## There can be dozens of companies, so names one per line would not fit.
##
## **The heading follows each mode's own word** (the owner's choice, D336):
## "Owned:" in the base game, whose holdings column says OWNED, and "Holdings:"
## in StalkleHeads, whose side panel tab says HOLDINGS. A player with nothing
## to list gets the heading and "None", as the Company tab's INVESTORS does.


const HEADING: String = "Owned:"
const STALKLEHEADS_HEADING: String = "Holdings:"
const NOTHING: String = "None"


## What `player` owns that may be named, as the tooltip lists it: full names in
## board order in the base game, tickers alphabetically in StalkleHeads.
static func owned_labels(state: GameState, player: PlayerState) -> PackedStringArray:
	var labels: PackedStringArray = []
	var uses_tickers: bool = state.market != null
	for stalk: StalkState in state.stalks:
		if stalk.definition.investors_are_anonymous:
			continue
		if not player.invests_in(stalk.id):
			continue
		if uses_tickers:
			labels.append(stalk.definition.board_symbol())
		else:
			labels.append(stalk.definition.display_name)
	if uses_tickers:
		labels.sort()
	return labels


## The block the ranking row adds under the player's name: the heading, then
## the list or "None". Not yet wrapped; the row passes the whole tooltip
## through `TermTips.fit`.
static func tooltip_section(state: GameState, player: PlayerState) -> String:
	var labels: PackedStringArray = owned_labels(state, player)
	if labels.is_empty():
		labels.append(NOTHING)
	if state.market != null:
		return STALKLEHEADS_HEADING + "\n" + ", ".join(labels)
	return HEADING + "\n" + "\n".join(labels)
