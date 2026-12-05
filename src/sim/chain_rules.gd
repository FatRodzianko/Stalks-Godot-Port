class_name ChainRules
extends RefCounted
## Chained news: each link of a story plays once per run of the story
## (decisions.md D347, which replaces D210's "once shown, an ordinary line").
##
## A **chain** is built from the `requires` field every kind of news line has:
## a line that requires another follows it. A **run** of a chain is one telling
## of its story, from its start to every line downstream of it. What decides
## everything is the year each line was **last shown**, read from the match's
## history (`NewsSelector.shown_through`), never stored and never sent.
##
## **A follower plays once per showing of what it requires.** A line with a
## `requires` may be drawn only while every line it requires was last shown in
## a later year than the line itself was. So it cannot run ahead of its start.
##
## **A line is held while its story is unfinished.** A line that other lines
## require - directly or through other links, on every branch - may not be
## drawn while any of them was last shown before it was. So a start does not
## restart until every link after it has played. There is no time limit: a
## story that never ends in a match keeps its start held to the end (the
## owner's call, D347).
##
## **A held line does not jump the bag once freed** (`fewest_drawn`). While a
## start is held, the lines it competes with keep being drawn and its count
## falls behind. The bag (D200) would then pick it alone. Instead a line that
## others require never counts as fewer than the fewest of the other lines in
## its pool: freed, it joins that group at equal odds.
##
## **A line can play once a match** (`plays_once`). Shown once, it is never
## drawn again. On a chain's start it makes the whole story play once, since
## each link plays once per showing of the start. A line that can no longer be
## shown - spent, or waiting on something that is - does not hold the lines
## before it, or a start whose story went a different way would be held to
## the end of the match for nothing (`can_still_play`).
##
## Same-year followers (`requires_same_year`, D244) are a different field and
## are not chains here.
##
## Pure rules: no nodes, no autoloads, no generator.


## The year each line was last shown before the year being drawn; a line
## never shown is missing.
var _last_shown: Dictionary[StringName, int] = {}

## For each line some line requires: every line downstream of it, at any depth.
var _downstream: Dictionary[StringName, Array] = {}

## Every line by id, for what a line requires and whether it plays once.
var _line_by_id: Dictionary[StringName, Resource] = {}

## Whether each line asked about can still be shown in this match; filled as asked.
var _can_play: Dictionary[StringName, bool] = {}


## `content` is the match's news, every kind; null means no chains at all.
## `last_shown` is `NewsSelector.shown_through` for the years before this one.
func _init(content: NewsContent, last_shown: Dictionary[StringName, int]) -> void:
	_last_shown = last_shown
	if content == null:
		return
	var followers: Dictionary[StringName, Array] = {}
	for line: Resource in content.all_lines():
		_line_by_id[line.get("id")] = line
		var required: Array[StringName] = line.get("requires")
		for id: StringName in required:
			if not followers.has(id):
				followers[id] = []
			followers[id].append(line.get("id"))
	for id: StringName in followers:
		_downstream[id] = _collect_downstream(id, followers)


## Whether `line` may be drawn this year: it is not a spent `plays_once` line,
## what it requires has been shown since it last was, and nothing downstream of
## it is still waiting.
func ready(line: Resource) -> bool:
	if is_spent(line):
		return false
	return requirements_met(line) and not is_held(line.get("id"))


## Whether `line` plays once a match and has been shown.
func is_spent(line: Resource) -> bool:
	return line.get("plays_once") == true and _last_shown.has(line.get("id"))


## Whether the line `id` could ever be shown again in this match: it is not
## spent, and nothing it requires is out of reach - a line it requires that has
## not been shown since it last was, and can never be shown again, is.
func can_still_play(id: StringName) -> bool:
	if _can_play.has(id):
		return _can_play[id]
	var line: Resource = _line_by_id.get(id, null)
	var result: bool = true
	if line != null:
		if is_spent(line):
			result = false
		else:
			var own: int = last_shown(id)
			var required: Array[StringName] = line.get("requires")
			for needed: StringName in required:
				if last_shown(needed) <= own and not can_still_play(needed):
					result = false
					break
	_can_play[id] = result
	return result


## Whether every line `line` requires was last shown after `line` itself was:
## once per showing of what it follows. A line never shown needs each shown once.
func requirements_met(line: Resource) -> bool:
	var own: int = last_shown(line.get("id"))
	var required: Array[StringName] = line.get("requires")
	for id: StringName in required:
		if not _last_shown.has(id) or _last_shown[id] <= own:
			return false
	return true


## Whether the line `id` is held: some line downstream of it has not been shown
## since `id` last was, so its story is not finished.
func is_held(id: StringName) -> bool:
	if not _last_shown.has(id) or not _downstream.has(id):
		return false
	var own: int = _last_shown[id]
	for follower: StringName in _downstream[id]:
		if last_shown(follower) < own and can_still_play(follower):
			return true
	return false


## Whether some line requires `id`: a start or a middle link.
func is_required(id: StringName) -> bool:
	return _downstream.has(id)


## Whether `line` is in a chain or plays once: such a line is drawn at most
## once a year, whatever slot asks (`NewsSelector.Pick`).
func is_once_a_year(line: Resource) -> bool:
	var required: Array[StringName] = line.get("requires")
	return line.get("plays_once") == true or not required.is_empty() or is_required(line.get("id"))


## The year `id` was last shown; 0 if never.
func last_shown(id: StringName) -> int:
	return _last_shown.get(id, 0)


## Whether `line` is a follow-up waiting for its turn, drawn ahead of every
## other line (D210): it requires something and may be drawn now. Under D347
## a ready follower is always one, since it can play only once per run.
func is_waiting_follow_up(line: Resource) -> bool:
	var required: Array[StringName] = line.get("requires")
	return not required.is_empty() and ready(line)


## The lines of `pool` the bag may draw (D200): those drawn the fewest times,
## where a line others require never counts as fewer than the fewest of the
## other lines (D347). With nothing in the pool but such lines, the plain bag.
## Keeps `pool`'s order.
func fewest_drawn(pool: Array[Resource], counts: Dictionary[StringName, int]) -> Array[Resource]:
	var fewest: int = _fewest(pool, counts, true)
	if fewest < 0:
		fewest = _fewest(pool, counts, false)
	var eligible: Array[Resource] = []
	for line: Resource in pool:
		var id: StringName = line.get("id")
		var drawn: int = counts.get(id, 0)
		if drawn == fewest or (drawn < fewest and is_required(id)):
			eligible.append(line)
	return eligible


## The lowest count in `pool`, leaving out lines others require when
## `skip_required`; -1 when nothing is left.
func _fewest(pool: Array[Resource], counts: Dictionary[StringName, int], skip_required: bool) -> int:
	var fewest: int = -1
	for line: Resource in pool:
		var id: StringName = line.get("id")
		if skip_required and is_required(id):
			continue
		var drawn: int = counts.get(id, 0)
		if fewest < 0 or drawn < fewest:
			fewest = drawn
	return fewest


static func _collect_downstream(start: StringName, followers: Dictionary[StringName, Array]) -> Array[StringName]:
	var found: Array[StringName] = []
	var seen: Dictionary[StringName, bool] = {start: true}
	var queue: Array[StringName] = [start]
	while not queue.is_empty():
		var id: StringName = queue.pop_front()
		for follower: StringName in followers.get(id, []):
			if not seen.has(follower):
				seen[follower] = true
				found.append(follower)
				queue.append(follower)
	return found
