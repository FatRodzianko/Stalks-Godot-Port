class_name NpcChatBook
extends Resource
## A file of replies desk traders can give when messaged (`NpcChatLine`).
## Saved as a .tres in src/data/chat/; `NpcChatContent` loads every `.tres`
## there, so how lines are split between files is a matter of convenience.
## The game ships one file per strategy (docs/npc-chat-feasibility.md §5).
##
## **Not read by the game yet** (decisions.md D240).


@export var lines: Array[NpcChatLine] = []
