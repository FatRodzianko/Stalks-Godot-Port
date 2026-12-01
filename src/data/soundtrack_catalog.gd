class_name SoundtrackCatalog
extends Resource
## The soundtrack's tracks: each one's id, where it is, and how long it lasts.
## Built by `tools/build_soundtrack_catalog.gd`, saved as
## `assets/audio/soundtrack_catalog.tres` and committed. The MP3s themselves
## are **not** committed (docs/music-player-plan.md §2, option A).
##
## **Why a catalog rather than listing the folder.** Showing a track's length
## means loading it, and an `AudioStreamMP3` holds its whole file in memory, so
## listing 49 lengths would cost about 300 MB. And an exported game has no MP3s
## in that folder to list, only Godot's import remaps. So the folder is read
## once, by a developer, and the answer is written down here. The player loads
## one track at a time, when it plays (D287).
##
## **A track's id is its file name**, `50 It's Hell Downtown.mp3`: it is what
## the list shows, so there is no second name to drift from it. Ids are kept in
## file-name order, which is the track numbers' order.


## The folder the ids are file names in.
const FOLDER: String = "res://assets/audio/soundtracks/"

## Where the committed catalog lives.
const PATH: String = "res://assets/audio/soundtrack_catalog.tres"

## The longest id the wire will carry. The longest real one is 56 characters.
const MAX_ID_LENGTH: int = 96

## How loud every track is played, in dBFS: `bull2.wav`'s loudest moment, the
## sound the volume slider previews and every effect is levelled to (D221).
## A track at a given Music setting is then as loud as the preview at the same
## setting (D294). The soundtrack is mastered about 26 dB louder than this.
const MATCH_DB: float = -38.0


## The folder the ids are file names in. `FOLDER` for the real soundtrack; a
## test points a catalog of its own somewhere else.
@export var folder: String = FOLDER

## Every track's file name, in file-name order.
@export var track_ids: Array[String] = []

## Each track's length in milliseconds, in the same order as `track_ids`.
@export var lengths_msec: Array[int] = []

## Each track's loudness: the average of the whole track (RMS), in whole
## dBFS, as Godot decodes it. Measured by `tools/build_soundtrack_catalog.gd`.
## In the same order as `track_ids`. Whole decibels are finer than an ear can
## tell apart, and keep the file readable.
@export var loudness_db: Array[int] = []


## The committed catalog, or an empty one if it is missing.
static func load_default() -> SoundtrackCatalog:
	if ResourceLoader.exists(PATH):
		var loaded: SoundtrackCatalog = load(PATH) as SoundtrackCatalog
		if loaded != null:
			return loaded
	return SoundtrackCatalog.new()


func size() -> int:
	return track_ids.size()


func is_empty() -> bool:
	return track_ids.is_empty()


func has(track_id: StringName) -> bool:
	return track_ids.has(String(track_id))


## Every id, in file-name order.
func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: String in track_ids:
		out.append(StringName(id))
	return out


## The order a match starts with: **last track first**, `50 It's Hell
## Downtown.mp3` at the top and `01 Frail Noise.mp3` at the bottom. The
## owner's choice (docs/music-player-plan.md §3.4).
func default_order() -> Array[StringName]:
	var out: Array[StringName] = ids()
	out.reverse()
	return out


## The track's length, or 0 for an id this catalog does not have.
func length_msec(track_id: StringName) -> int:
	var index: int = track_ids.find(String(track_id))
	if index < 0 or index >= lengths_msec.size():
		return 0
	return lengths_msec[index]


## How far to turn the track down so it plays at `MATCH_DB`, in decibels.
## Never above 0: a quiet track is not boosted, which could clip. 0 for a track
## that was never measured (a test catalog).
func gain_db(track_id: StringName) -> float:
	var index: int = track_ids.find(String(track_id))
	if index < 0 or index >= loudness_db.size():
		return 0.0
	return minf(MATCH_DB - float(loudness_db[index]), 0.0)


## Where the track's file is, for `load`.
func path_of(track_id: StringName) -> String:
	return folder.path_join(String(track_id))


## `m:ss`, as the list shows a length or a position.
static func format_time(msec: int) -> String:
	var seconds: int = maxi(msec, 0) / 1000
	return "%d:%02d" % [seconds / 60, seconds % 60]
