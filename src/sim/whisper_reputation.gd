class_name WhisperReputation
extends RefCounted
## Each named source's record with one player (docs/stalkleheads-design.md
## §8.7, decisions.md D250): how its whispers to that player came out, and a
## score. Pure; the SOURCES list in VIEW HISTORY shows it.
##
## **Each player's own.** It counts only the whispers that player heard - the
## shared ones and their own personal ones (`NewsSelector.whisper_history`) -
## and only once settled. What a source told only another player changes
## nothing here.
##
## **The score** is a plain sum, so a player can check it by hand from the
## history: `SCORES` by how many bands off a whisper was. Lopsided on purpose:
## one polar-opposite whisper outweighs two exact ones. The last three scores
## are kept beside it, so a source that has drifted shows.
##
## Squeeze and crash whispers have no named source and are not counted.


## The score for a whisper 0, 1, 2, 3 or 4 bands off.
const SCORES: Array[int] = [2, 1, -1, -2, -4]

## How many of the latest scores `Entry.recent` keeps.
const RECENT: int = 3


## One source's record with one player.
class Entry:
	extends RefCounted
	var slot: int = 0
	var name: String = ""
	## Whispers heard and settled.
	var heard: int = 0
	var exact: int = 0
	## One band off.
	var near: int = 0
	## Two or more bands off.
	var far: int = 0
	var score: int = 0
	## The latest `RECENT` scores, newest first.
	var recent: Array[int] = []


## The score for a whisper `bands` off.
static func score_for(bands: int) -> int:
	return SCORES[clampi(bands, 0, SCORES.size() - 1)]


## Every source's record with `player_id`, in slot order: one entry for each
## of the match's sources, heard or not. Empty before any source is dealt.
static func for_player(state: GameState, player_id: StringName) -> Array[Entry]:
	var entries: Array[Entry] = []
	if state == null:
		return entries
	var sources: WhisperSources = NewsSelector.sources_at(state, state.year)
	if sources == null:
		return entries
	for slot: int in sources.names.size():
		var entry: Entry = Entry.new()
		entry.slot = slot
		entry.name = sources.names[slot]
		entries.append(entry)
	for round: WhisperRound in NewsSelector.whisper_history(state, player_id):
		if not round.is_settled(state):
			continue
		for line: WhisperRound.Line in round.lines:
			if line.is_about_squeeze() or line.source_slot < 0 or line.source_slot >= entries.size():
				continue
			add(entries[line.source_slot], WhisperRules.distance(line.said, line.truth))
	return entries


## Counts one settled whisper `bands` off into `entry`. Whispers must come
## oldest first, so `recent` ends newest first.
static func add(entry: Entry, bands: int) -> void:
	var score: int = score_for(bands)
	entry.heard += 1
	if bands == 0:
		entry.exact += 1
	elif bands == 1:
		entry.near += 1
	else:
		entry.far += 1
	entry.score += score
	entry.recent.push_front(score)
	if entry.recent.size() > RECENT:
		entry.recent.resize(RECENT)
