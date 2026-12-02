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

@export_group("Whisper Source Names", "source_")
## The name of the person who starts every match as **Rock Solid**
## (decisions.md D252, D304, D305). A name is not a rating: the game shows the
## person's current rating under the name, and it can move during a match.
## Blank: A. Whisper. Name the sources in one book only.
@export var source_rock_solid: String = ""
## The name of the person who starts every match as **Credible**. Blank:
## B. Whisper.
@export var source_credible: String = ""
## The name of the person who starts every match as **Hit-or-miss**. Blank:
## C. Whisper.
@export var source_hit_or_miss: String = ""
## The name of the person who starts every match as **Questionable**. Blank:
## D. Whisper.
@export var source_questionable: String = ""
## The name of the person who starts every match as **Gossip**. Blank:
## E. Whisper.
@export var source_gossip: String = ""

## The fields above, in `WhisperRules.ALL_SOURCES` order (D305).
const SOURCE_FIELDS: Array[StringName] = [
	&"source_rock_solid",
	&"source_credible",
	&"source_hit_or_miss",
	&"source_questionable",
	&"source_gossip",
]
