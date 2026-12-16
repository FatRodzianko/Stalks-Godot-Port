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
##
## **Conditions make a line more specific** (decisions.md D368). A line may
## list `conditions` such as `mood=bear` or `asked_before=yes`; it is said only
## when every one holds, and among the lines that could be said, the ones with
## the most conditions win. A line with none is the fallback, so the lines
## without conditions are the complete set every slot needs, and a line with
## conditions is always an optional extra. The facts and their values are
## `FACTS`; the full rule is in docs/npc-chat-feasibility.md §5.6.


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
## until then, and a trader with no other MARKET line answers with a STRATEGY
## line (D438).
const YEAR_SLOTS: Array[String] = [
	"{mood}", "{move}", "{gainer}", "{gainer_move}", "{loser}", "{loser_move}",
]

## The slots that need a company, and the cases that never have one: a line
## using one there can never be said. LAST_MOVE / held is not among them, since
## it names the trader's largest position when it has one (D439).
const COMPANY_SLOTS: Array[String] = ["{company}", "{shares}"]
const CASES_WITHOUT_COMPANY: Array[Case] = [Case.HOLDS_NONE, Case.NO_TRADES]

## The facts a condition can test, and the values each can have
## (`NpcChatResponder.facts` works them out):
##
## - `stage`: where the match is. `opening` before year 1 has been played;
##   `final` while the last year is being traded; `over` once the match has
##   ended (a match played on past its end included); `middle` otherwise.
## - `mood`: the latest year's mood, as MARKET's case reads it (`bull` before
##   year 1).
## - `asker_leads`: `yes` when the player asking is first in the standings, or
##   tied first, as they stood at the end of the latest year. Not known before
##   year 1, so a line testing it is not said then.
## - `asked_before`: `yes` when this player has asked this trader this topic
##   before, since this game was opened. Not kept past a restart or a rejoin.
## - `company_move`: how the company a reply is about moved in the latest
##   year: `up`, `down` or `flat`. Only for topics with a `{company}`
##   (`COMPANY_FACT_TOPICS`); not known when the reply has no company, such as
##   HOLDINGS / holds none, or before year 1.
##
## A fact that is not known makes any condition on it fail, so the reply falls
## back to a less specific line.
const FACTS: Dictionary[String, Array] = {
	"stage": ["opening", "middle", "final", "over"],
	"mood": ["bull", "bear"],
	"asker_leads": ["yes", "no"],
	"asked_before": ["yes", "no"],
	"company_move": ["up", "down", "flat"],
}

## The topics whose replies are about one company, the only ones that may test
## `company_move`.
const COMPANY_FACT_TOPICS: Array[Topic] = [
	Topic.LAST_MOVE, Topic.HOLDINGS, Topic.COMPANY, Topic.TIP, Topic.MY_TRADES,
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

## Optional; leave empty for an ordinary line. Each entry is one condition,
## typed as fact=value with no spaces, such as mood=bear. The line is said only
## when every condition holds; the line with the most conditions wins.[br][br]
## stage=opening / middle / final / over - before year 1 / an ordinary year /
## the last year / after the match ended[br]
## mood=bull / bear - the latest year's mood[br]
## asker_leads=yes / no - the player asking is first, or tied first[br]
## asked_before=yes / no - this player asked this trader this topic before[br]
## company_move=up / down / flat - the reply's company last year (LAST MOVE,
## HOLDINGS, COMPANY, TIP, MY TRADES only)[br][br]
## Keep this list the same as FACTS. Rule: docs/npc-chat-feasibility.md §5.6.
@export var conditions: PackedStringArray = PackedStringArray()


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
## listed is never filled, so the validator reports it and the line is never
## said (D439).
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


## Every `{word}` in `text`, braces included.
static func slots_in(text: String) -> Array[String]:
	var found: Array[String] = []
	var pattern := RegEx.create_from_string("\\{[^{}]*\\}")
	for result: RegExMatch in pattern.search_all(text):
		found.append(result.get_string())
	return found


## True when `text` has a `{` or `}` that is not part of a slot, such as a
## `{company` never closed.
static func has_stray_brace(text: String) -> bool:
	var rest: String = text
	for slot: String in slots_in(text):
		rest = rest.replace(slot, "")
	return rest.contains("{") or rest.contains("}")


## True when every one of `conditions` holds in `facts` (fact name to value).
## A fact missing from `facts` is not known, and fails any condition on it.
func conditions_hold(facts: Dictionary[String, String]) -> bool:
	for condition: String in conditions:
		var parts: PackedStringArray = condition.split("=")
		if parts.size() != 2 or facts.get(parts[0], "") != parts[1]:
			return false
	return true


## What is wrong with one entry of a `topic` line's `conditions`, or an empty
## string when nothing is: it must be `fact=value` with no spaces, the fact one
## of `FACTS`, the value one of that fact's, and `company_move` only on a topic
## in `COMPANY_FACT_TOPICS`.
static func condition_problem(condition: String, topic: Topic) -> String:
	var parts: PackedStringArray = condition.split("=")
	if parts.size() != 2:
		return "\"%s\" is not fact=value" % condition
	if not FACTS.has(parts[0]):
		return "\"%s\" is not a fact (%s)" % [parts[0], ", ".join(PackedStringArray(FACTS.keys()))]
	var values: Array = FACTS[parts[0]]
	if not values.has(parts[1]):
		return "\"%s\" is not a value of %s (%s)" % [parts[1], parts[0], ", ".join(PackedStringArray(values))]
	if parts[0] == "company_move" and not COMPANY_FACT_TOPICS.has(topic):
		return "company_move cannot be tested on %s, which is about no company" % topic_label(topic)
	return ""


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
