class_name ChatHelp
extends RefCounted
## What the remote news editor's Chat tab says about each kind of desk-trader
## reply (decisions.md D441): what the player asked, when the reply is said, an
## example exchange, and the slots it can use with what each one becomes.
##
## **What comes from the game and what is written here.** Which kinds there are,
## which slots they may use, the keywords and the order topics are tried in are
## read from `NpcChatLine`, `NpcChatKeywords` and the shipped content, so they
## cannot go out of date. The explanations are prose, and follow
## `NpcChatResponder` (how a message becomes a topic and a case) and
## `NpcDesk.target_for` (what each strategy does). Change those, and read this
## file again. `tests/unit/test_news_inbox_chat.gd` checks what can be checked:
## every kind has help, every example question really asks its topic, and every
## example reply uses only slots its kind can fill.
##
## **The example replies are not proposed wording.** They show what sort of
## answer fits and how the slots read, and the page says so. The words of the
## game's replies are the owner's.


## What each trader type buys, as the end of "Each year it picks ...".
const PICKS: Dictionary[NpcStrategy.Value, String] = {
	NpcStrategy.Value.VALUE: "the company with the lowest P/E (price divided by earnings per share), counting only companies with positive earnings",
	NpcStrategy.Value.MOMENTUM: "the company whose price rose most last year",
	NpcStrategy.Value.CONTRARIAN: "the company whose price fell most last year",
	NpcStrategy.Value.INCOME: "the company with the highest dividend yield (this year's dividend per share divided by price)",
	NpcStrategy.Value.GROWTH: "the company whose profit grew fastest over the latest season",
	NpcStrategy.Value.SHORT: "the company with the highest P/E (price divided by earnings per share), counting only companies with positive earnings and never one in a short squeeze",
}

## What the player said, per topic.
const ASKED: Dictionary[NpcChatLine.Topic, String] = {
	NpcChatLine.Topic.GREETING: "The player said hello, and nothing else the keywords recognize.",
	NpcChatLine.Topic.WHO_ARE_YOU: "The player asked who or what the trader is.",
	NpcChatLine.Topic.STRATEGY: "The player asked how it trades.",
	NpcChatLine.Topic.LAST_MOVE: "The player asked what it did last year.",
	NpcChatLine.Topic.HOLDINGS: "The player asked what it owns.",
	NpcChatLine.Topic.COMPANY: "The player named a company: its full name, its ticker, or a distinctive word of its name.",
	NpcChatLine.Topic.MARKET: "The player asked about the market.",
	NpcChatLine.Topic.TIP: "The player asked what to buy.",
	NpcChatLine.Topic.MY_TRADES: "The player asked what it thinks of their trades.",
	NpcChatLine.Topic.SIGN_OFF: "The player said goodbye or thanks.",
	NpcChatLine.Topic.NOT_UNDERSTOOD: "The player's message had no company name and no keyword in it.",
	NpcChatLine.Topic.OFF_TOPIC: "The player asked about something outside the game.",
}

## A message that asks each topic.
const QUESTIONS: Dictionary[NpcChatLine.Topic, String] = {
	NpcChatLine.Topic.GREETING: "Hey there",
	NpcChatLine.Topic.WHO_ARE_YOU: "Are you a real person?",
	NpcChatLine.Topic.STRATEGY: "What's your strategy?",
	NpcChatLine.Topic.LAST_MOVE: "What did you trade last year?",
	NpcChatLine.Topic.HOLDINGS: "What do you hold right now?",
	NpcChatLine.Topic.COMPANY: "What do you think of Easy Breezy Airways?",
	NpcChatLine.Topic.MARKET: "How's the market looking?",
	NpcChatLine.Topic.TIP: "Got any tips?",
	NpcChatLine.Topic.MY_TRADES: "What do you think of my trades?",
	NpcChatLine.Topic.SIGN_OFF: "Thanks, bye!",
	NpcChatLine.Topic.NOT_UNDERSTOOD: "Hmm, okay.",
	NpcChatLine.Topic.OFF_TOPIC: "How's the weather?",
}

## An INDEXER trader holds one thing, so only a question about that thing gets
## its "likes" reply.
const INDEXER_COMPANY_QUESTION: String = "What do you think of My Mutuals?"

## Example replies for the topics with no cases, for every trader type.
const TOPIC_REPLIES: Dictionary[NpcChatLine.Topic, String] = {
	NpcChatLine.Topic.GREETING: "Hello, {player}.",
	NpcChatLine.Topic.WHO_ARE_YOU: "I'm {trader}, a trading bot.",
	NpcChatLine.Topic.SIGN_OFF: "Bye, {player}.",
	NpcChatLine.Topic.NOT_UNDERSTOOD: "I don't follow.",
	NpcChatLine.Topic.OFF_TOPIC: "I only talk stalks.",
}

## Example replies for the topics with cases.
const CASE_REPLIES: Dictionary[NpcChatLine.Case, String] = {
	NpcChatLine.Case.BOUGHT: "Bought {shares} shares of {company}.",
	NpcChatLine.Case.SOLD: "Sold {shares} shares of {company}.",
	NpcChatLine.Case.SHORTED: "Shorted {shares} shares of {company}.",
	NpcChatLine.Case.COVERED: "Covered {shares} shares of {company}.",
	NpcChatLine.Case.HELD: "I didn't trade last year.",
	NpcChatLine.Case.HOLDS_SOME: "Mostly {company}, {shares} shares.",
	NpcChatLine.Case.HOLDS_NONE: "Nothing right now. All cash.",
	NpcChatLine.Case.LIKES: "I own {company}. {price} is fine by me.",
	NpcChatLine.Case.NEUTRAL: "{company}? No position.",
	NpcChatLine.Case.DISLIKES: "I sold my {company} last year.",
	NpcChatLine.Case.BULL: "A {mood} year, index {move}. {gainer} led at {gainer_move}.",
	NpcChatLine.Case.BEAR: "Index {move}. {loser} fell hardest, {loser_move}.",
	NpcChatLine.Case.AGREES: "{company}? Same as me.",
	NpcChatLine.Case.DISAGREES: "{company}? Not what I'd do.",
	NpcChatLine.Case.NO_TRADES: "You haven't traded yet this year.",
}

## The ones a SHORT trader would answer differently.
const SHORT_CASE_REPLIES: Dictionary[NpcChatLine.Case, String] = {
	NpcChatLine.Case.HOLDS_SOME: "I'm short {shares} shares of {company}.",
	NpcChatLine.Case.HOLDS_NONE: "No bets open. All cash.",
	NpcChatLine.Case.NEUTRAL: "{company}? No bet on it.",
	NpcChatLine.Case.DISLIKES: "I'm short {company}. {price} is too high.",
	NpcChatLine.Case.AGREES: "Selling {company}? Good call.",
}

## And the ones for an INDEXER trader, whose `{company}` is nearly always a name
## that ends in a period of its own.
const INDEXER_CASE_REPLIES: Dictionary[NpcChatLine.Case, String] = {
	NpcChatLine.Case.BOUGHT: "I bought {company}, {shares} shares.",
	NpcChatLine.Case.SOLD: "I sold {company}, {shares} shares.",
	NpcChatLine.Case.LIKES: "I own {company} and {price} is fine by me.",
}

const STRATEGY_REPLIES: Dictionary[NpcStrategy.Value, String] = {
	NpcStrategy.Value.VALUE: "I buy the company with the lowest P/E.",
	NpcStrategy.Value.MOMENTUM: "I buy whatever rose most last year.",
	NpcStrategy.Value.CONTRARIAN: "I buy whatever fell most last year.",
	NpcStrategy.Value.INCOME: "I buy whatever pays the highest dividend for its price.",
	NpcStrategy.Value.INDEXER: "I buy My Mutuals and Me Inc. and nothing else.",
	NpcStrategy.Value.PANIC: "I sell everything for the bond in a bear year and buy back in a bull year.",
	NpcStrategy.Value.GROWTH: "I buy whatever grew its earnings fastest.",
	NpcStrategy.Value.SHORT: "I bet against the most overpriced company on the board.",
}

const TIP_REPLIES: Dictionary[NpcStrategy.Value, String] = {
	NpcStrategy.Value.VALUE: "{company} has the lowest P/E.",
	NpcStrategy.Value.MOMENTUM: "{company} rose most last year.",
	NpcStrategy.Value.CONTRARIAN: "{company} fell most last year.",
	NpcStrategy.Value.INCOME: "{company} pays best for its price.",
	NpcStrategy.Value.INDEXER: "{company} is all I buy.",
	NpcStrategy.Value.PANIC: "{company}. It was a bear year.",
	NpcStrategy.Value.GROWTH: "{company} grew its earnings fastest.",
	NpcStrategy.Value.SHORT: "Stay away from {company}. It's priced too high.",
}

## What each slot becomes, where that does not depend on the kind of reply.
const SLOT_MEANINGS: Dictionary[String, String] = {
	"{trader}": "this trader's name",
	"{player}": "the name of the player asking",
	"{industry}": "the company's industry",
	"{price}": "its price now, with the $ already in it",
	"{mood}": "bull or bear, for the latest year",
	"{move}": "the index's move in the latest year, with its sign and %",
	"{gainer}": "the company that rose most in the latest year",
	"{gainer_move}": "that company's move, with its sign and %",
	"{loser}": "the company that fell most in the latest year",
	"{loser_move}": "that company's move, with its sign and %",
}


# ------------------------------------------------------------- what it is for

## What a trader of `strategy` does each year, for the top of its page.
static func rule(strategy: NpcStrategy.Value) -> String:
	match strategy:
		NpcStrategy.Value.INDEXER:
			return "Each year it buys My Mutuals and Me Inc. with part of its cash. It buys nothing else, and never sells."
		NpcStrategy.Value.PANIC:
			return "In a bear year it sells everything and buys the bond. In a bull year it buys one living company, picked at random, and sells everything else."
		NpcStrategy.Value.SHORT:
			return "Each year it picks %s. It shorts the pick (borrows shares and sells them, betting the price falls) and covers (buys back) its other shorts. It never owns a company. Players cannot short." % PICKS[strategy]
	return "Each year it picks %s. It sells everything else it holds, then buys the pick with part of its cash. It never shorts." % PICKS[strategy]


## The fact about the trader, the market or the player that chooses this kind
## of reply. Empty for a topic with no cases, except TIP.
static func when(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> String:
	if topic == NpcChatLine.Topic.TIP:
		return _tip_when(strategy)
	if NpcStrategy.is_short(strategy):
		return _short_when(value)
	if strategy == NpcStrategy.Value.INDEXER:
		match value:
			NpcChatLine.Case.BOUGHT:
				return "Last year it bought My Mutuals and Me Inc."
			NpcChatLine.Case.SOLD:
				return "Last year it sold and bought nothing. An INDEXER trader never sells, so this reply should not come up in a match."
			NpcChatLine.Case.LIKES:
				return "It holds what the player named. For an INDEXER trader that can only be My Mutuals and Me Inc."
			NpcChatLine.Case.DISLIKES:
				return "It sold the company last year. An INDEXER trader never sells, so this reply should not come up in a match."
			NpcChatLine.Case.AGREES:
				return "The player's latest trade this year was buying My Mutuals and Me Inc., and this trader holds it."
	match value:
		NpcChatLine.Case.BOUGHT:
			return "Last year it bought. This includes a year it sold other holdings first and then bought."
		NpcChatLine.Case.SOLD:
			return "Last year it sold its holdings but bought nothing, because what it had to spend would not buy one share of its pick."
		NpcChatLine.Case.HELD:
			return "It made no trade last year, or year 1 has not been played yet."
		NpcChatLine.Case.HOLDS_SOME:
			return "It owns shares of something."
		NpcChatLine.Case.HOLDS_NONE:
			return "It owns nothing, only cash. What the player owns plays no part."
		NpcChatLine.Case.LIKES:
			return "It holds the company the player named."
		NpcChatLine.Case.NEUTRAL:
			return "It does not hold the company the player named, and did not sell it last year."
		NpcChatLine.Case.DISLIKES:
			return "It sold its shares of that company last year."
		NpcChatLine.Case.AGREES:
			return "The player's latest trade this year matches the trader: they bought something it holds, or sold something it sold last year."
		NpcChatLine.Case.DISAGREES:
			return "Any other trade, buying or selling, including one in a company the trader has no view on."
	return _shared_when(value)


static func _short_when(value: NpcChatLine.Case) -> String:
	match value:
		NpcChatLine.Case.SHORTED:
			return "Last year it opened a short or added to one. This includes a year it covered other shorts first."
		NpcChatLine.Case.COVERED:
			return "Last year it bought back shares it had shorted and opened no new short: its pick changed, its short was too big for its net worth, or a squeeze made it buy some back."
		NpcChatLine.Case.HELD:
			return "It made no trade last year, or year 1 has not been played yet."
		NpcChatLine.Case.HOLDS_SOME:
			return "It has at least one short open."
		NpcChatLine.Case.HOLDS_NONE:
			return "It has no short open, only cash."
		NpcChatLine.Case.NEUTRAL:
			return "It is not shorting the company the player named."
		NpcChatLine.Case.DISLIKES:
			return "It is shorting the company the player named right now."
		NpcChatLine.Case.AGREES:
			return "The player's latest trade this year was selling a company this trader is shorting."
		NpcChatLine.Case.DISAGREES:
			return "Any other trade: every purchase, and selling a company it is not shorting."
	return _shared_when(value)


## The cases that mean the same for every trader type.
static func _shared_when(value: NpcChatLine.Case) -> String:
	match value:
		NpcChatLine.Case.BULL:
			return "The latest year played was a bull year. Before year 1 it is always this one."
		NpcChatLine.Case.BEAR:
			return "The latest year played was a bear year."
		NpcChatLine.Case.NO_TRADES:
			return "The player has not traded this year."
	return ""


static func _tip_when(strategy: NpcStrategy.Value) -> String:
	match strategy:
		NpcStrategy.Value.INDEXER:
			return "It names My Mutuals and Me Inc., the only thing it buys."
		NpcStrategy.Value.PANIC:
			return "Only after a bear year, when it names the bond. After a bull year, and before year 1, its pick is random, so it says a STRATEGY line instead."
	return "It names its own pick on today's board: %s." % PICKS[strategy]


## Things worth knowing before writing one.
static func notes(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> Array[String]:
	var found: Array[String] = []
	var shorts: bool = NpcStrategy.is_short(strategy)
	match topic:
		NpcChatLine.Topic.WHO_ARE_YOU:
			found.append("The reply should admit it is a bot.")
		NpcChatLine.Topic.STRATEGY:
			found.append("Its rule is public, so the reply may say it.")
			found.append("It is also said when another question has no reply that fits, such as a TIP when nothing qualifies.")
		NpcChatLine.Topic.TIP:
			if shorts:
				found.append("The company named is one it expects to fall, so the reply should read as a warning, not as something to buy.")
			if strategy != NpcStrategy.Value.PANIC:
				found.append("If nothing qualifies, a STRATEGY line is said instead.")
		NpcChatLine.Topic.MARKET:
			if value == NpcChatLine.Case.BULL:
				found.append("A line using {mood}, {move}, {gainer} or the rest is skipped until year 1 has been played. With no other line, a STRATEGY line is said then.")
			found.append("{gainer} may have fallen, in a year when everything fell; {loser} may have risen, in a year when everything rose.")
		NpcChatLine.Topic.COMPANY:
			if _may_lack_an_industry(strategy, value):
				found.append("{industry} comes out empty for the bond and for My Mutuals and Me Inc.")
	match value:
		NpcChatLine.Case.BOUGHT:
			if strategy == NpcStrategy.Value.PANIC:
				found.append("After a bear year, {company} is the bond: selling everything to buy the bond counts as bought.")
		NpcChatLine.Case.SOLD:
			if strategy == NpcStrategy.Value.PANIC:
				found.append("Selling everything and buying the bond gets the \"bought\" reply, not this one.")
		NpcChatLine.Case.HELD:
			found.append("Before year 1 it holds nothing, and a line using {company} or {shares} is skipped. Keep one line here without them.")
		NpcChatLine.Case.AGREES:
			if not shorts and strategy != NpcStrategy.Value.INDEXER:
				found.append("The player may have sold, so \"you bought\" can be wrong here.")
		NpcChatLine.Case.DISAGREES:
			found.append("The player may have bought or sold, so saying which can be wrong here.")
	if always_the_index(topic, strategy, value) and slots(topic, strategy, value).has("{company}"):
		found.append("{company} is always \"My Mutuals and Me Inc.\", which ends in a period: a sentence ending in {company}. shows two.")
	return found


# ------------------------------------------------------------------ examples

## A message that gets this kind of reply (`player`), and a reply that fits it
## (`reply`).
static func example(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> Dictionary[String, String]:
	var question: String = QUESTIONS[topic]
	if strategy == NpcStrategy.Value.INDEXER and value == NpcChatLine.Case.LIKES:
		question = INDEXER_COMPANY_QUESTION
	return {"player": question, "reply": _example_reply(topic, strategy, value)}


static func _example_reply(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> String:
	if topic == NpcChatLine.Topic.STRATEGY:
		return STRATEGY_REPLIES[strategy]
	if topic == NpcChatLine.Topic.TIP:
		return TIP_REPLIES[strategy]
	if NpcStrategy.is_short(strategy) and SHORT_CASE_REPLIES.has(value):
		return SHORT_CASE_REPLIES[value]
	if strategy == NpcStrategy.Value.INDEXER and INDEXER_CASE_REPLIES.has(value):
		return INDEXER_CASE_REPLIES[value]
	if value != NpcChatLine.Case.ANY:
		return CASE_REPLIES[value]
	return TOPIC_REPLIES[topic]


# --------------------------------------------------------------------- slots

## The slots a line of this kind can use: what the game's check allows
## (`NpcChatLine.slots_for`, less the company where there never is one), less
## `{industry}` where it would always come out empty. The two every line may use
## come last, since they say the least about this kind.
static func slots(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> Array[String]:
	var found: Array[String] = []
	for slot: String in NpcChatLine.slots_for(topic):
		if NpcChatLine.CASES_WITHOUT_COMPANY.has(value) and NpcChatLine.COMPANY_SLOTS.has(slot):
			continue
		if slot == "{industry}" and _never_has_an_industry(topic, strategy, value):
			continue
		if not NpcChatLine.COMMON_SLOTS.has(slot):
			found.append(slot)
	found.append_array(NpcChatLine.COMMON_SLOTS)
	return found


## True when the company named is always the bond or My Mutuals and Me Inc.,
## which have no industry.
static func _never_has_an_industry(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> bool:
	if topic == NpcChatLine.Topic.TIP and strategy == NpcStrategy.Value.PANIC:
		return true
	return always_the_index(topic, strategy, value)


## True for a COMPANY reply that may be about the bond or My Mutuals and Me
## Inc.: any trader can be asked about one it does not hold, but only PANIC
## holds the bond and sells it.
static func _may_lack_an_industry(strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> bool:
	return value == NpcChatLine.Case.NEUTRAL or strategy == NpcStrategy.Value.PANIC


## True when `{company}` can only be My Mutuals and Me Inc.: what an INDEXER
## trader does, holds or likes. It can still be asked about other companies.
static func always_the_index(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> bool:
	if strategy != NpcStrategy.Value.INDEXER:
		return false
	match topic:
		NpcChatLine.Topic.COMPANY:
			return value == NpcChatLine.Case.LIKES
		NpcChatLine.Topic.MY_TRADES:
			return value == NpcChatLine.Case.AGREES
	return true


## What `slot` becomes in a line of this kind.
static func slot_meaning(slot: String, topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> String:
	if slot == "{company}":
		return _company_meaning(topic, strategy, value)
	if slot == "{shares}":
		return _shares_meaning(strategy, value)
	return SLOT_MEANINGS.get(slot, "")


static func _company_meaning(topic: NpcChatLine.Topic, strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> String:
	match topic:
		NpcChatLine.Topic.COMPANY:
			return "the company the player named"
		NpcChatLine.Topic.MY_TRADES:
			return "what the player traded"
		NpcChatLine.Topic.TIP:
			if strategy == NpcStrategy.Value.INDEXER:
				return "always My Mutuals and Me Inc."
			if strategy == NpcStrategy.Value.PANIC:
				return "always the bond"
			if NpcStrategy.is_short(strategy):
				return "the company it would short now"
			return "the company it would buy now"
	match value:
		NpcChatLine.Case.BOUGHT:
			return "what it bought"
		NpcChatLine.Case.SOLD:
			return "a company it sold"
		NpcChatLine.Case.SHORTED:
			return "the company it shorted"
		NpcChatLine.Case.COVERED:
			return "a company it bought back"
	if NpcStrategy.is_short(strategy):
		return "its largest short, by value"
	return "its largest holding, by value"


static func _shares_meaning(strategy: NpcStrategy.Value, value: NpcChatLine.Case) -> String:
	match value:
		NpcChatLine.Case.BOUGHT:
			return "how many shares it bought"
		NpcChatLine.Case.SOLD:
			return "how many shares it sold"
		NpcChatLine.Case.SHORTED:
			return "how many more shares it shorted that year"
		NpcChatLine.Case.COVERED:
			return "how many shares it bought back"
	if NpcStrategy.is_short(strategy):
		return "how many shares it is short"
	return "how many shares of that it holds"
