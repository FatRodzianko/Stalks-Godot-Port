class_name NewsBook
extends Resource
## A file of StalkleHeads news lines: any mix of the categories of
## docs/stalkleheads-design.md §8.1. Saved as a .tres in src/data/news/.
## `ContentLibrary` loads **every** `.tres` there, so how lines are split
## between files is a matter of convenience; the game ships one file for the
## market and one per industry (decisions.md D199).
##
## The base game's special events are not used in StalkleHeads: market news
## takes their place (D209), and those for the companies both games share were
## carried over as company news (D211).


@export var market_news: Array[MarketNews] = []
@export var industry_reports: Array[IndustryReport] = []
@export var company_news: Array[CompanyNews] = []
@export var whispers: Array[Whisper] = []
@export var chatter: Array[NpcChatter] = []
## The names of the five whisper sources, five people (decisions.md D252,
## D304). A name is not a rating: the game shows each person's current rating
## under the name. The order says where each person starts every match:
## 0 starts Rock Solid, 1 Credible, 2 Hit-or-miss, 3 Questionable, 4 Gossip.
## From there a person's rating moves with how its whispers come out. Set it
## in one book only; a blank or missing entry shows its placeholder, A. Whisper
## for 0 to E. Whisper for 4 (`WhisperRules.PLACEHOLDER_NAMES`).
@export var source_names: PackedStringArray = PackedStringArray()
