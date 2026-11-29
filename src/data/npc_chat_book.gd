class_name NpcChatBook
extends Resource
## A file of replies desk traders can give when messaged (`NpcChatLine`).
## Saved as a .tres in src/data/chat/; `NpcChatContent` loads every `.tres`
## there, so how lines are split between files is a matter of convenience.
## The game ships one file per strategy (docs/npc-chat-feasibility.md §5).
##
## Read by `NpcChatResponder` (phase C1); not yet by a match (decisions.md
## D240, D256). `keywords.tres` is a book with keywords and no lines.


@export var lines: Array[NpcChatLine] = []

## Which words make a message which topic (`NpcChatKeywords`).
@export var keywords: Array[NpcChatKeywords] = []
