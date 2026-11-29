class_name NpcDeskYear
extends RefCounted
## What the NPC desk did in one year (§4 step 13): every trader's appetite,
## target and action, what each one traded, and the net shares traded that
## become next year's flow.
## Carried on `EarningsYearResult.desk`. Pure data.
##
## Keyed by trader id; `trader_ids` is the order they acted in.


## The traders, in the sorted order they acted.
var trader_ids: Array[StringName] = []

## Each trader's appetite draw this year, 70-130 (percent of its conviction).
var appetites: Dictionary[StringName, int] = {}

## What each trader's strategy picked, or `&""` when it found nothing to pick.
var targets: Dictionary[StringName, StringName] = {}

## What each trader did, for the chatter (`NpcTraderDefinition.Situation`).
var actions: Dictionary[StringName, NpcTraderDefinition.Situation] = {}

## Net shares the desk bought (positive) or sold (negative), by stalk id,
## short sales included. Only companies' entries reach the price, as flow; the
## bond and the index have no flow term.
var net_shares: Dictionary[StringName, int] = {}


## What each trader traded, by trader id, then by stalk id: shares bought
## (positive) or sold (negative). A short sale is a sale and buying back a
## short is a buy, as in `net_shares`. A trader that traded nothing has no
## entry. Travels in the year record, so every machine has it
## (`MarketSync`, decisions.md D255): the chatter names what was traded.
var trades: Dictionary[StringName, Dictionary] = {}


## Records one trade by `trader_id`, and adds it to the net.
func add_trade(trader_id: StringName, stalk_id: StringName, shares: int) -> void:
	if shares == 0:
		return
	if not trades.has(trader_id):
		trades[trader_id] = {}
	var by_stalk: Dictionary = trades[trader_id]
	by_stalk[stalk_id] = int(by_stalk.get(stalk_id, 0)) + shares
	add_net(stalk_id, shares)


## The stalks `trader_id` bought (`buys`) or sold (not `buys`) this year,
## in id order. Empty when it traded nothing that way.
func traded_by(trader_id: StringName, buys: bool) -> Array[StringName]:
	var found: Array[StringName] = []
	var by_stalk: Dictionary = trades.get(trader_id, {})
	for stalk_id: StringName in by_stalk:
		var shares: int = by_stalk[stalk_id]
		if (shares > 0) == buys and shares != 0:
			found.append(stalk_id)
	found.sort_custom(_by_name)
	return found


func add_net(stalk_id: StringName, shares: int) -> void:
	if shares == 0:
		return
	net_shares[stalk_id] = net_shares.get(stalk_id, 0) + shares


static func _by_name(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)
