class_name WhisperReputation
extends RefCounted
## The reputation each named source has earned with one player
## (docs/stalkleheads-design.md §8.7, decisions.md D251). Pure; the whisper
## rows show it as one word beside the source's name.
##
## **One word, earned.** Every source starts at Hit-or-miss with every player.
## A whisper that **came true** moves it up a step, one that did not moves it
## down a step (`points_for`); two steps make one word (`word_for`), so one
## lucky call does not make a source Rock Solid. The words are the five
## source ratings, so a player reads them as they always have - but this is
## what a source has earned, not what it really is: its true rating is hidden
## and can drift (`WhisperSources`).
##
## **Came true** means it got the direction right (`came_true`): said rise and
## it rose, said fall and it fell, said hold steady and it held. "Rises" and
## "rises sharply" are the same direction.
##
## **Each player's own.** Only the whispers that player heard count - the
## shared ones and their own personal ones (`NewsSelector.whisper_history`) -
## and only once their year has been played. Squeeze and crash whispers have
## no named source and are not counted.


## Points a source can hold, either way. One past the last word's edge, so a
## long run of good calls is lost in a few bad ones.
const MOST_POINTS: int = 5


## True when a settled whisper got the direction right.
static func came_true(line: WhisperRound.Line) -> bool:
	return direction(line.said) == direction(line.truth)


## -1 for a fall, 0 for holding, 1 for a rise.
static func direction(outlook: NewsBands.Outlook) -> int:
	match outlook:
		NewsBands.Outlook.FALLS_SHARPLY, NewsBands.Outlook.FALLS:
			return -1
		NewsBands.Outlook.RISES, NewsBands.Outlook.RISES_SHARPLY:
			return 1
	return 0


## The word for `points`: Hit-or-miss from -1 to +1, Credible at +2 and +3,
## Rock Solid from +4, Questionable at -2 and -3, Gossip from -4.
static func word_for(points: int) -> WhisperRules.Source:
	if points >= 4:
		return WhisperRules.Source.ROCK_SOLID
	if points >= 2:
		return WhisperRules.Source.CREDIBLE
	if points > -2:
		return WhisperRules.Source.HIT_OR_MISS
	if points > -4:
		return WhisperRules.Source.QUESTIONABLE
	return WhisperRules.Source.GOSSIP


## Each named source's points with `player_id`, by slot: 0 to start, up one
## for each settled whisper of theirs that came true, down one for each that
## did not, kept within `MOST_POINTS`. Empty before any source is dealt.
static func points_for(state: GameState, player_id: StringName) -> Array[int]:
	var points: Array[int] = []
	if state == null:
		return points
	var sources: WhisperSources = NewsSelector.sources_at(state, state.year)
	if sources == null:
		return points
	points.resize(sources.names.size())
	points.fill(0)
	for round: WhisperRound in NewsSelector.whisper_history(state, player_id):
		if not round.is_settled(state):
			continue
		for line: WhisperRound.Line in round.lines:
			if line.is_about_squeeze() or line.source_slot < 0 or line.source_slot >= points.size():
				continue
			var step: int = 1 if came_true(line) else -1
			points[line.source_slot] = clampi(points[line.source_slot] + step, -MOST_POINTS, MOST_POINTS)
	return points


## Each named source's reputation word with `player_id`, by slot.
static func words_for(state: GameState, player_id: StringName) -> Array[WhisperRules.Source]:
	var words: Array[WhisperRules.Source] = []
	for points: int in points_for(state, player_id):
		words.append(word_for(points))
	return words
