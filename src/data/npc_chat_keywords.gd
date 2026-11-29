class_name NpcChatKeywords
extends Resource
## The words that make a message to a desk trader one topic: "hi" a GREETING,
## "own" a HOLDINGS question (docs/npc-chat-feasibility.md §5.4, §8.2). Lives
## in an `NpcChatBook`, in src/data/chat/keywords.tres.
##
## **Matching data, not the game's voice.** A message is split into lower-case
## words with apostrophes dropped ("what's" is `whats`), and the first topic in
## `ORDER` with one of its words wins. A company named in the
## message wins over every keyword, so COMPANY has no keywords; nor has
## NOT_UNDERSTOOD, which is what nothing matched gets.


## The topics that have keywords, in the order they are tried: the first with
## a word in the message wins. Questions come before greetings and goodbyes,
## so "hi, what do you own?" is a HOLDINGS question; MY_TRADES ("my") comes
## before LAST_MOVE ("did"), so "what did you think of my trade" is about the
## player's trade.
const ORDER: Array[NpcChatLine.Topic] = [
	NpcChatLine.Topic.TIP,
	NpcChatLine.Topic.MY_TRADES,
	NpcChatLine.Topic.LAST_MOVE,
	NpcChatLine.Topic.HOLDINGS,
	NpcChatLine.Topic.MARKET,
	NpcChatLine.Topic.STRATEGY,
	NpcChatLine.Topic.WHO_ARE_YOU,
	NpcChatLine.Topic.OFF_TOPIC,
	NpcChatLine.Topic.SIGN_OFF,
	NpcChatLine.Topic.GREETING,
]


@export var topic: NpcChatLine.Topic = NpcChatLine.Topic.GREETING

## Lower-case letters and digits only, one word each.
@export var words: PackedStringArray = PackedStringArray()
