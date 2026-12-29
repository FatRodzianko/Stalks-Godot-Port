class_name BotPersonality
extends RefCounted
## What one bot likes, for a whole match of the base game.
##
## Two tastes, one stronger than the other, and a few habits. Worked out from the
## match's seed and the bot's player id, so it is never saved or sent: a loaded
## match works out the same bots again. It is never shown to players. See
## docs/decisions.md D462.


## What a bot can look for in a stalk.
##
## - DIVIDEND: pays well for its price.
## - RISER: went up last year.
## - DIP: went down last year.
## - SPLIT: is priced close to splitting.
## - CHEAP: has a low price.
## - SAFE: does not move much, the bond most of all.
enum Taste { DIVIDEND, RISER, DIP, SPLIT, CHEAP, SAFE }

const ALL_TASTES: Array[Taste] = [
	Taste.DIVIDEND, Taste.RISER, Taste.DIP, Taste.SPLIT, Taste.CHEAP, Taste.SAFE,
]

## How much of a bot's opinion the stronger taste is, in percent. The other
## taste is the rest.
const MIN_FIRST_PERCENT: int = 50
const MAX_FIRST_PERCENT: int = 75

## How many different stalks a bot likes to hold.
const MIN_STALKS: int = 2
const MAX_STALKS: int = 5

## How much of what it has a bot keeps in cash, in percent.
const MIN_RESERVE_PERCENT: int = 3
const MAX_RESERVE_PERCENT: int = 20

## How many bots in a hundred take a loan when loans are on.
const BORROWER_PERCENT: int = 30

## A borrower takes its loan in one of the first years loans are offered.
const LAST_BORROW_YEAR: int = 4


var first: Taste = Taste.DIVIDEND
var second: Taste = Taste.CHEAP
var first_percent: int = 60
var stalks_held: int = 3
var reserve_percent: int = 10
var borrows: bool = false
var borrow_year: int = LoanRules.FIRST_YEAR_AVAILABLE


static func for_player(match_seed: int, player_id: StringName) -> BotPersonality:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = ("bot-personality,%d,%s" % [match_seed, player_id]).hash()

	var made: BotPersonality = BotPersonality.new()
	made.first = ALL_TASTES[rng.randi_range(0, ALL_TASTES.size() - 1)]
	var others: Array[Taste] = []
	for taste: Taste in ALL_TASTES:
		if taste != made.first and not _are_opposites(taste, made.first):
			others.append(taste)
	made.second = others[rng.randi_range(0, others.size() - 1)]
	made.first_percent = rng.randi_range(MIN_FIRST_PERCENT, MAX_FIRST_PERCENT)
	made.stalks_held = rng.randi_range(MIN_STALKS, MAX_STALKS)
	made.reserve_percent = rng.randi_range(MIN_RESERVE_PERCENT, MAX_RESERVE_PERCENT)
	made.borrows = rng.randi_range(1, 100) <= BORROWER_PERCENT
	made.borrow_year = rng.randi_range(LoanRules.FIRST_YEAR_AVAILABLE, LAST_BORROW_YEAR)
	return made


## A bot that liked both would like every stalk that moved the same amount.
static func _are_opposites(a: Taste, b: Taste) -> bool:
	return (a == Taste.RISER and b == Taste.DIP) or (a == Taste.DIP and b == Taste.RISER)
