class_name MarginAnnouncementText
extends RefCounted
## Every player's margin events for the year, in words, as the year in review's
## MARGIN CALLS section shows them to **every** player (decisions.md D338,
## which reverses the privacy half of D270).
##
## Three events are announced, one line each:
##
## - **Margin call**: put in a call at this year end (equity below 30%).
## - **Forced sale**: stalks sold at this year's start for a call not covered
##   in the window.
## - **Wiped out**: equity reached 0 at this year end; everything sold and the
##   player bankrupt.
##
## Interest alone is not announced: it happens to everyone who owes, every
## year, and says nothing a player would act on.
##
## Presentation only. Everything is read from `MarginYearChange`, which the
## host builds and sends to every peer inside the year result, so a client
## needs nothing new on the wire.

## The section's heading and the three events' names. Placeholder wording
## until the owner settles it (decisions.md D338).
const HEADING: String = "MARGIN CALLS"
const CALL: String = "Margin call"
const SALE: String = "Forced sale"
const WIPED: String = "Wiped out"


## One line per event as [player name, event, detail], players in seat order
## and each player's forced sale (the year's start) before a call or a
## wipe-out (its end). Empty in a year with nothing to announce.
static func lines(changes: Array[MarginYearChange], state: GameState) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	for player: PlayerState in state.players:
		for change: MarginYearChange in changes:
			if change.player_id == player.id:
				out.append_array(_lines_for(change, player.display_name, state))
	# A record for somebody no longer seated is still news; named by id.
	for change: MarginYearChange in changes:
		if state.player_by_id(change.player_id) == null:
			out.append_array(_lines_for(change, String(change.player_id), state))
	return out


static func _lines_for(change: MarginYearChange, name: String, state: GameState) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	if not change.forced_sales.is_empty():
		var sold: PackedStringArray = []
		for sale: MarginYearChange.Sale in change.forced_sales:
			sold.append("%s %d at %d" % [_symbol(sale.stalk_id, state), sale.shares, sale.price])
		out.append(PackedStringArray([
			name, SALE,
			"%s = %s" % [", ".join(sold), Palette.format_money(change.forced_sale_proceeds())],
		]))
	if change.wiped_out:
		out.append(PackedStringArray([name, WIPED, "bankrupt"]))
	elif change.in_call:
		out.append(PackedStringArray([
			name, CALL,
			"equity %d%%, must sell %s" % [change.equity_percent, Palette.format_money(change.call_amount)],
		]))
	return out


static func _symbol(stalk_id: StringName, state: GameState) -> String:
	var stalk: StalkState = state.stalk_by_id(stalk_id)
	if stalk == null or stalk.definition == null:
		return String(stalk_id)
	return stalk.definition.board_symbol()
