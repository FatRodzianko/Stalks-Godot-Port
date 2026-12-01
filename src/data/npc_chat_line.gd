class_name NpcChatLine
extends Resource
## One reply a StalkleHeads desk trader can give when a player messages it
## (docs/npc-chat-feasibility.md, decisions.md D240). Lives in an
## `NpcChatBook` in src/data/chat/.
##
## **Read by `NpcChatResponder`**, which picks a line and fills its slots when
## a player messages a trader on the Messages tab (D240, D260). Every slot and
## where its value comes from: docs/text-slots.md.
##
## **What a line answers is its `topic`** - what the player asked, such as
## "what did you do last year?" - and its `case`, the fact about the trader or
## the market that the reply is written for (it bought, it sold; the market is
## bull or bear). A reply is always one of these authored lines with its slots
## filled from the game; nothing is composed, and nothing the player typed is
## ever repeated back.
##
## **Personality is the strategy.** A line is written for every trader of one
## `strategy`, or for one trader by `npc_id`, which is preferred when present,
## as with chatter (`NpcChatter`).
##
## **The words are the owner's.** Until written, `text` is a placeholder that
## names its slot - `LAST MOVE (VALUE, bought): placeholder`.


## What the player asked. Each is one kind of message the owner writes.
enum Topic {
	## Said hello.
	GREETING,
	## Asked who or what the trader is. The reply should admit it is a bot.
	WHO_ARE_YOU,
	## Asked how it trades. Its rule is published, so it may say it.
	STRATEGY,
	## Asked what it did in the last year. `case` is what it did.
	LAST_MOVE,
	## Asked what it owns. `case` is whether it holds anything.
	HOLDINGS,
	## Named a company. `case` is the trader's stance on it.
	COMPANY,
	## Asked about the market. `case` is the year's mood.
	MARKET,
	## Asked what to buy. `{company}` is what its own rule would pick.
	TIP,
	## Asked what it thinks of the player's trades. `case` is whether it agrees.
	MY_TRADES,
	## Said goodbye or thanks.
	SIGN_OFF,
	## Nothing in the message was recognised.
	NOT_UNDERSTOOD,
	## Asked about something outside the game.
	OFF_TOPIC,
}

## The fact a reply is written for. Which cases a topic uses is
## `cases_for`; the rest are refused by the validator.
enum Case {
	## Topics with no cases.
	ANY,
	## LAST_MOVE: the trader's action in the last year (`NpcDeskYear.actions`).
	BOUGHT,
	SOLD,
	SHORTED,
	COVERED,
	HELD,
	## HOLDINGS: holds at least one position, long or short.
	HOLDS_SOME,
	## HOLDINGS: holds nothing but cash.
	HOLDS_NONE,
	## COMPANY: holds it long.
	LIKES,
	## COMPANY: neither holds it nor is against it.
	NEUTRAL,
	## COMPANY: is short it, or sold all of it last year.
	DISLIKES,
	## MARKET: the year's mood.
	BULL,
	BEAR,
	## MY_TRADES: the player's last trade went the trader's way.
	AGREES,
	## MY_TRADES: it went against the trader.
	DISAGREES,
	## MY_TRADES: the player has not traded this year.
	NO_TRADES,
}

## Slots every topic may use: the trader's display name and the name of the
## player who is talking to it.
const COMMON_SLOTS: Array[String] = ["{trader}", "{player}"]

## MARKET's slots: the latest year played, as the year's results show it
## (decisions.md D298). `{mood}` is `bull` or `bear`; `{move}` is the index's
## move, signed, as the game writes a percent (`+7%`); `{gainer}` and `{loser}`
## are the companies whose price rose most and fell most, by name, with
## `{gainer_move}` and `{loser_move}` their moves. Before year 1 has been played
## there is no year to fill them from, so a line using any of them is skipped
## until then (`uses_year_slots`).
const YEAR_SLOTS: Array[String] = [
	"{mood}", "{move}", "{gainer}", "{gainer_move}", "{loser}", "{loser_move}",
]


## Unique across every chat line. Never shown.
@export var id: StringName = &""

@export var topic: Topic = Topic.GREETING

@export var case: Case = Case.ANY

## The `NpcTraderDefinition.id` this is for, or empty for every trader of
## `strategy`.
@export var npc_id: StringName = &""

## Read only when `npc_id` is empty.
@export var strategy: NpcStrategy.Value = NpcStrategy.Value.VALUE

## May contain the slots `slots_for(topic)` lists.
@export_multiline var text: String = ""


## The cases a topic's lines must cover for one strategy, in the order the
## placeholders are written. A topic with no cases returns `[ANY]`.
##
## Two cases are left out because a strategy cannot reach them: a SHORT trader
## never holds a company long (no COMPANY / LIKES), and its LAST_MOVE is
## shorted, covered or held where every other trader's is bought, sold or held
## (`NpcDesk._trade_long` and `_trade_short`).
static func cases_for(topic: Topic, strategy: NpcStrategy.Value) -> Array[Case]:
	var shorts: bool = NpcStrategy.is_short(strategy)
	match topic:
		Topic.LAST_MOVE:
			if shorts:
				return [Case.SHORTED, Case.COVERED, Case.HELD]
			return [Case.BOUGHT, Case.SOLD, Case.HELD]
		Topic.HOLDINGS:
			return [Case.HOLDS_SOME, Case.HOLDS_NONE]
		Topic.COMPANY:
			if shorts:
				return [Case.NEUTRAL, Case.DISLIKES]
			return [Case.LIKES, Case.NEUTRAL, Case.DISLIKES]
		Topic.MARKET:
			return [Case.BULL, Case.BEAR]
		Topic.MY_TRADES:
			return [Case.AGREES, Case.DISAGREES, Case.NO_TRADES]
	return [Case.ANY]


## The slots a topic's lines may contain, the common two included. A slot not
## listed would reach the screen as written, so the validator refuses it.
static func slots_for(topic: Topic) -> Array[String]:
	var slots: Array[String] = COMMON_SLOTS.duplicate()
	match topic:
		Topic.LAST_MOVE, Topic.HOLDINGS:
			slots.append_array(["{company}", "{shares}"])
		Topic.COMPANY:
			slots.append_array(["{company}", "{industry}", "{price}"])
		Topic.TIP:
			slots.append_array(["{company}", "{industry}"])
		Topic.MY_TRADES:
			slots.append("{company}")
		Topic.MARKET:
			slots.append_array(YEAR_SLOTS)
	return slots


## True when `text` uses any of `YEAR_SLOTS`, so it cannot be said before
## year 1 has been played.
static func uses_year_slots(text: String) -> bool:
	for slot: String in YEAR_SLOTS:
		if text.contains(slot):
			return true
	return false


## The topic's name as a placeholder writes it: `LAST_MOVE` is `LAST MOVE`.
static func topic_label(topic: Topic) -> String:
	return String(Topic.find_key(topic)).replace("_", " ")


## The case's name as a placeholder writes it: `HOLDS_NONE` is `holds none`.
static func case_label(value: Case) -> String:
	return String(Case.find_key(value)).replace("_", " ").to_lower()


## The placeholder for one slot, in the style of the news placeholders
## (docs/stalkleheads-design.md §8.3): the topic in capitals, then the
## strategy and the case it is chosen for - `LAST MOVE (VALUE, bought):
## placeholder`. A topic with no cases leaves the case out.
static func placeholder_for(topic: Topic, strategy: NpcStrategy.Value, value: Case) -> String:
	var chosen_for: String = NpcStrategy.name_of(strategy)
	if value != Case.ANY:
		chosen_for = "%s, %s" % [chosen_for, case_label(value)]
	return "%s (%s): placeholder" % [topic_label(topic), chosen_for]


func _to_string() -> String:
	return "NpcChatLine(%s)" % id
