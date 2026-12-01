class_name MusicDeck
extends RefCounted
## The shared music player's state and every rule about changing it
## (docs/music-player-plan.md §3 and §4, decisions.md D289).
##
## **What it holds:** the order of the list, the current track, whether it is
## playing, paused or stopped, how far in it is, and whether shuffle is on.
## **What it does not hold:** volume and mute, which are each machine's own
## and live in `AudioService`.
##
## **The host's copy decides; every other copy mirrors it.** The host calls
## the request methods (`play`, `skip`, `move`, ...) and sends the result; a
## client only ever calls `take_state` and `take_order` with what the host
## sent. The single exception is a client's own drag, shown at once with
## `move` and replaced by the host's order when it arrives.
##
## **Time is passed in, never read.** Every method that needs "now" takes it
## in milliseconds, so the position is a sum - where it was at the last change
## plus the time since - and a test can say what time it is. Nothing here
## listens to the speakers: under the headless test driver they do not run, and
## the host must end a track on time even while muted.
##
## **Music is not part of the game.** Shuffle draws from its own
## `RandomNumberGenerator`, handed in, never the match's seeded one, so the
## soundtrack can never change a market (`test_golden_history.gd`).
##
## Holds no node and knows no screen or network.


enum Status { STOPPED, PLAYING, PAUSED }

## BACK restarts the current track when it is further in than this, and goes
## to the previous track otherwise. The usual rule for a music player.
const RESTART_AFTER_MSEC: int = 3000

## How many earlier tracks BACK can walk back through with shuffle on.
const HISTORY_LIMIT: int = 100


var _catalog: SoundtrackCatalog
var _rng: RandomNumberGenerator

var _order: Array[StringName] = []
var _current: StringName = &""
var _status: Status = Status.STOPPED
var _shuffle: bool = false

## The position at `_anchor_time_msec`. While playing, the position now is
## this plus the time since; otherwise it is this.
var _anchor_position_msec: int = 0
var _anchor_time_msec: int = 0

## Tracks played since shuffle was turned on, so none comes round again until
## all have. The host's alone: never sent.
var _played: Array[StringName] = []

## The tracks before the current one, newest last, for BACK with shuffle on.
var _history: Array[StringName] = []


func _init(catalog: SoundtrackCatalog, rng: RandomNumberGenerator) -> void:
	_catalog = catalog
	_rng = rng
	_order = catalog.default_order()
	if not _order.is_empty():
		_current = _order[0]


# ------------------------------------------------------------------- reading

func order() -> Array[StringName]:
	return _order.duplicate()


func current() -> StringName:
	return _current


func status() -> Status:
	return _status


func is_shuffling() -> bool:
	return _shuffle


func catalog() -> SoundtrackCatalog:
	return _catalog


func is_empty() -> bool:
	return _order.is_empty()


## How far into the current track, never past its end.
func position_msec(now_msec: int) -> int:
	var at: int = _anchor_position_msec
	if _status == Status.PLAYING:
		at += maxi(now_msec - _anchor_time_msec, 0)
	var length: int = _catalog.length_msec(_current)
	if length > 0:
		at = mini(at, length)
	return maxi(at, 0)


## Whether the current track has played to its end. The host asks this every
## frame and advances when it is true (`advance_if_ended`).
func has_ended(now_msec: int) -> bool:
	if _status != Status.PLAYING:
		return false
	var length: int = _catalog.length_msec(_current)
	return length > 0 and position_msec(now_msec) >= length


# ------------------------------------------------------------------ requests
#
# Each returns why it was refused, or an empty string. An accepted request may
# change nothing (PLAY while playing); the host sends the state either way,
# which is harmless and keeps the rule simple.

func play(now_msec: int) -> String:
	if is_empty():
		return "There is no music in this build."
	match _status:
		Status.STOPPED:
			_start(_current, 0, Status.PLAYING, now_msec)
		Status.PAUSED:
			_start(_current, _anchor_position_msec, Status.PLAYING, now_msec)
	return ""


func pause(now_msec: int) -> String:
	if _status == Status.PLAYING:
		_start(_current, position_msec(now_msec), Status.PAUSED, now_msec)
	return ""


func stop(now_msec: int) -> String:
	if _status != Status.STOPPED:
		_start(_current, 0, Status.STOPPED, now_msec)
	return ""


## Plays `track_id` from its start: what a double-click asks for.
func select(track_id: StringName, now_msec: int) -> String:
	if not _order.has(track_id):
		return "That track is not in the list."
	_go_to(track_id)
	_start(_current, 0, Status.PLAYING, now_msec)
	return ""


## NEXT (`forward`) or BACK. Keeps playing, paused or stopped as it was, at
## the start of the track it lands on - except BACK more than
## `RESTART_AFTER_MSEC` in, which goes back to the start of this one.
func skip(forward: bool, now_msec: int) -> String:
	if is_empty():
		return "There is no music in this build."
	if forward:
		_go_to(_next_track())
	elif _status != Status.STOPPED and position_msec(now_msec) > RESTART_AFTER_MSEC:
		pass  # the same track, from its start
	else:
		_go_back()
	_start(_current, 0, _status, now_msec)
	return ""


## Shuffle on or off. Does not change the track that is playing. Turning it on
## starts a fresh round, so every track plays before any plays twice.
func set_shuffle(on: bool) -> String:
	_shuffle = on
	_played.clear()
	if on and not _current.is_empty():
		_played.append(_current)
	return ""


## Puts `track_id` at `to_index` in the list, everything between moving up or
## down by one. The index is where it ends up, counted in the list as it will
## be. A drag's whole request: a move rather than a whole list, so two players
## dragging at once both land (docs/music-player-plan.md §4.3).
func move(track_id: StringName, to_index: int) -> String:
	var from: int = _order.find(track_id)
	if from < 0:
		return "That track is not in the list."
	if to_index < 0 or to_index >= _order.size():
		return "That is not a place in the list."
	_order.remove_at(from)
	_order.insert(to_index, track_id)
	return ""


## The host's call each frame: when the current track has ended, the next one
## starts. True when it did, so the host knows to tell everybody.
func advance_if_ended(now_msec: int) -> bool:
	if not has_ended(now_msec):
		return false
	_go_to(_next_track())
	_start(_current, 0, Status.PLAYING, now_msec)
	return true


# -------------------------------------------------------------- mirroring

## What the host sent, applied on a client. `now_msec` is when it arrived,
## so the position keeps counting from there. An id this build does not know
## (a different soundtrack) leaves the track as it was and stops.
func take_state(track_id: StringName, status_value: int, at_msec: int, shuffle: bool, now_msec: int) -> void:
	_shuffle = shuffle
	if not _catalog.has(track_id):
		_start(_current, 0, Status.STOPPED, now_msec)
		return
	var safe_status: Status = Status.STOPPED
	if status_value == Status.PLAYING or status_value == Status.PAUSED:
		safe_status = status_value as Status
	_current = track_id
	_start(track_id, maxi(at_msec, 0), safe_status, now_msec)


## The host's order, applied on a client. Ids this build does not know are
## dropped; any it knows that the host did not send keep their place at the
## end, so a client's list always holds every track it can play.
func take_order(track_ids: Array[StringName]) -> void:
	var taken: Array[StringName] = []
	for id: StringName in track_ids:
		if _catalog.has(id) and not taken.has(id):
			taken.append(id)
	for id: StringName in _order:
		if not taken.has(id):
			taken.append(id)
	_order = taken


## Makes this deck the same as `other`, shuffle round and history excepted:
## the new host after a migration carries on from its own mirror
## (docs/music-player-plan.md §4.6).
func adopt(other: MusicDeck, now_msec: int) -> void:
	take_order(other.order())
	take_state(other.current(), other.status(), other.position_msec(now_msec), other.is_shuffling(), now_msec)
	set_shuffle(other.is_shuffling())


# ----------------------------------------------------------------- internals

func _start(track_id: StringName, at_msec: int, new_status: Status, now_msec: int) -> void:
	_current = track_id
	_status = new_status
	_anchor_position_msec = at_msec
	_anchor_time_msec = now_msec


## Moves to `track_id`, remembering where it came from for BACK.
func _go_to(track_id: StringName) -> void:
	if track_id == _current:
		return
	if not _current.is_empty():
		_history.append(_current)
		if _history.size() > HISTORY_LIMIT:
			_history.pop_front()
	_current = track_id
	if _shuffle and not _played.has(track_id):
		_played.append(track_id)


## The track after the current one: the next in the list, the first after the
## last (the list loops, Q5), or with shuffle on a random one not played yet
## this round.
func _next_track() -> StringName:
	if _shuffle and _order.size() > 1:
		var unplayed: Array[StringName] = []
		for id: StringName in _order:
			if id != _current and not _played.has(id):
				unplayed.append(id)
		if unplayed.is_empty():
			_played.clear()
			_played.append(_current)
			for id: StringName in _order:
				if id != _current:
					unplayed.append(id)
		return unplayed[_rng.randi_range(0, unplayed.size() - 1)]
	var index: int = _order.find(_current)
	return _order[(index + 1) % _order.size()]


## BACK at the start of a track: with shuffle on, the track that played before
## it; otherwise the one above it in the list. At the top of the list, or with
## no history, it stays where it is (and restarts).
func _go_back() -> void:
	if _shuffle:
		if _history.is_empty():
			return
		_current = _history.pop_back()
		return
	var index: int = _order.find(_current)
	if index > 0:
		_current = _order[index - 1]
