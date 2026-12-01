class_name MeterLevels
extends RefCounted
## How tall each bar of the MUSIC tab's level meter is (docs/music-player-plan.md
## §3.9, decisions.md D292). No sound and no nodes: it is handed loudness
## figures and the time since the last frame, and keeps the bars and their peaks.
##
## **The bands** are `BANDS` slices of the audible range, spaced evenly on a
## log scale from `LOW_HZ` to `HIGH_HZ`, the way a person hears pitch: an even
## split in hertz would spend most bars on treble.
##
## **The height** of a bar is the loudest the band has been this frame, in
## decibels, mapped so `FLOOR_DB` is empty and `TOP_DB` is full. The scale is
## the soundtrack's own (D295): its loudest moment, `LOUDEST_DB`, reaches 90%
## of a bar.
##
## **The motion** is what makes it read as a meter: a bar jumps up at once
## and falls back at `FALL_PER_SEC`; above each bar a peak mark stays for
## `PEAK_HOLD_SEC` and then falls at `PEAK_FALL_PER_SEC`.


const BANDS: int = 16
const LOW_HZ: float = 40.0
const HIGH_HZ: float = 16000.0

## The loudest any band gets anywhere in the soundtrack, as the game plays it
## (each track turned down to the effects' level, D294), in the analyzer's
## dB. Measured by `tools/measure_meter_range.gd`, plus the 2 dB that the
## tool reads low against the real analyzer. Measure again if the soundtrack
## changes.
const LOUDEST_DB: float = -27.0

## How many decibels a bar spans, from empty to full.
const RANGE_DB: float = 40.0

## The top of a bar: `LOUDEST_DB` sits at 90% of it.
const TOP_DB: float = LOUDEST_DB + RANGE_DB * 0.1

## Quieter than this is an empty bar.
const FLOOR_DB: float = TOP_DB - RANGE_DB

## How much of the bar's height it loses in a second, falling.
const FALL_PER_SEC: float = 1.8

const PEAK_HOLD_SEC: float = 0.6
const PEAK_FALL_PER_SEC: float = 0.9


## Each bar's height, 0 to 1.
var levels: PackedFloat32Array = PackedFloat32Array()

## Each bar's peak mark, 0 to 1.
var peaks: PackedFloat32Array = PackedFloat32Array()

## How long each peak mark has left to stay where it is.
var _hold_left: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	levels.resize(BANDS)
	peaks.resize(BANDS)
	_hold_left.resize(BANDS)


## The `BANDS + 1` edges of the bands, in hertz, low to high.
static func band_edges() -> PackedFloat32Array:
	var edges: PackedFloat32Array = PackedFloat32Array()
	var ratio: float = HIGH_HZ / LOW_HZ
	for index: int in BANDS + 1:
		edges.append(LOW_HZ * pow(ratio, float(index) / BANDS))
	return edges


## A loudness (a linear amplitude, 1.0 being full scale) as a bar's height.
static func height_of(magnitude: float) -> float:
	if magnitude <= 0.0:
		return 0.0
	var db: float = linear_to_db(magnitude)
	return clampf((db - FLOOR_DB) / RANGE_DB, 0.0, 1.0)


## Moves the bars on by `delta` seconds towards `targets` (heights, 0 to 1,
## one per band; missing ones count as silence).
func step(targets: PackedFloat32Array, delta: float) -> void:
	for index: int in BANDS:
		var target: float = 0.0
		if index < targets.size():
			target = clampf(targets[index], 0.0, 1.0)
		levels[index] = maxf(target, levels[index] - FALL_PER_SEC * delta)
		if levels[index] >= peaks[index]:
			peaks[index] = levels[index]
			_hold_left[index] = PEAK_HOLD_SEC
		elif _hold_left[index] > 0.0:
			_hold_left[index] -= delta
		else:
			peaks[index] = maxf(levels[index], peaks[index] - PEAK_FALL_PER_SEC * delta)


## Whether every bar and every peak has come to rest at the bottom.
func is_flat() -> bool:
	for index: int in BANDS:
		if levels[index] > 0.0 or peaks[index] > 0.0:
			return false
	return true
