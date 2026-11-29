class_name NpcChatSuggestions
extends RefCounted
## The messages a player is offered in a desk trader's chat, by typing `/?` or
## pressing its ? button (decisions.md D263): one for each topic a trader can be
## asked about, worded so the keywords in `src/data/chat/keywords.tres` read it
## as that topic. `test_npc_chat_suggestions.gd` checks every one against the
## shipped keywords, so a keyword change cannot quietly break a suggestion.
##
## Left out: OFF_TOPIC and NOT_UNDERSTOOD, which nobody needs prompting for.
##
## Pure: reads the board for a ticker, and nothing else.


## The suggestions, in the order shown. `%s` in the COMPANY one is the ticker
## of the company at the top of the board.
const TEXTS: Array[String] = [
	"hi",
	"who are you",
	"what is your strategy",
	"what trades did you make",
	"what do you own",
	"what do you think of %s",
	"how is the market",
	"any tips",
	"what do you think of my trades",
	"bye",
]

## The topic each of `TEXTS` asks, in the same order.
const TOPICS: Array[NpcChatLine.Topic] = [
	NpcChatLine.Topic.GREETING,
	NpcChatLine.Topic.WHO_ARE_YOU,
	NpcChatLine.Topic.STRATEGY,
	NpcChatLine.Topic.LAST_MOVE,
	NpcChatLine.Topic.HOLDINGS,
	NpcChatLine.Topic.COMPANY,
	NpcChatLine.Topic.MARKET,
	NpcChatLine.Topic.TIP,
	NpcChatLine.Topic.MY_TRADES,
	NpcChatLine.Topic.SIGN_OFF,
]

const _COMPANY_INDEX: int = 5


## The suggestions for a match on `state`'s board. With no company on the
## board, the COMPANY one is left out.
static func for_board(state: GameState) -> PackedStringArray:
	var texts: PackedStringArray = []
	for index: int in TEXTS.size():
		if index != _COMPANY_INDEX:
			texts.append(TEXTS[index])
			continue
		if state != null and not state.stalks.is_empty():
			texts.append(TEXTS[index] % String(state.stalks[0].definition.ticker))
	return texts
