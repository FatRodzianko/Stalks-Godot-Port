class_name ResultLines
extends RefCounted
## The line under the result screen's verdict: one for a player who won, one
## for a player who did not. The original game had one of each; the first of
## each pool here is that line, word for word (original-game-audit.md §12).
## The rest are the owner's words. Text with a voice: never reword these.
##
## A line is picked from the match's seed and the player's id rather than
## drawn at random, so it stays the same when the player goes to View board
## and comes back, which rebuilds the screen. It draws nothing from the
## match's random numbers, so playing on is unchanged. See decisions.md D451.

const WON: Array[String] = [
	"You're the best at picking stalks! What a useful skill for society!!!",
	"Today, your fathers can be proud",
	"Now, on to the next round of interviews",
	"Remember, you could have always made more",
	"Another year like that and we'll consider paying you",
	"Your term is up. Now, enter the carousel",
]

const LOST: Array[String] = [
	"You're terrible at picking stalks! You're fired and your father will never be proud of you!!!",
	"Badge and gun on my desk. I don't ever want to see you around here again",
	"Jokes on you, that was your real money",
	"Were you drunk? Or high? If not, you should have been",
	"Did you make any friends?",
	"Clean yourself up, for Christ's sake. You look disgusting",
	"You might not want to let Daddy know about this one",
]


## The line for one player at the end of one match.
static func pick(won: bool, rng_seed: int, player_id: StringName) -> String:
	var pool: Array[String] = WON if won else LOST
	var key: int = hash("%d:%s" % [rng_seed, player_id])
	return pool[posmod(key, pool.size())]
