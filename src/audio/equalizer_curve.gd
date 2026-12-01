class_name EqualizerCurve
extends RefCounted
## The rules of the MUSIC tab's equalizer (docs/music-player-plan.md §3.9,
## decisions.md D293), with no sound and no nodes: the ten bands, how far each
## goes, the presets, and where a point on the widget puts a band.
##
## **The ten bands are Godot's** `AudioEffectEQ10`, whose centers are fixed:
## 31 Hz to 16 kHz, an octave apart. The curve here is only the gains.
##
## **Gains are whole decibels**, -12 to +12. Godot's effect allows -60 to +24,
## but past twelve either way the music clips or vanishes, and whole numbers
## keep the settings file readable by hand.


const BANDS: int = 10
const MIN_DB: int = -12
const MAX_DB: int = 12

## The centers of `AudioEffectEQ10`'s bands, for the labels and tooltips.
const CENTERS_HZ: Array[int] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]

## The presets, by the name shown in the list. "Flat" is also how to reset.
## The shapes are the usual ones on any equalizer: what they boost is what the
## name says. Kept to eleven letters, which is what the list shows in the
## middle column without cutting a name off.
const PRESET_NAMES: Array[String] = ["Flat", "Bass", "Treble", "Bass+treble", "Vocal"]
const PRESET_GAINS: Array[Array] = [
	[0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
	[6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
	[0, 0, 0, 0, 0, 0, 2, 4, 5, 6],
	[5, 4, 2, 0, -1, -1, 0, 2, 4, 5],
	[-2, -2, -1, 1, 3, 4, 3, 1, 0, -1],
]


## Ten whole, in-range gains from anything: missing bands are 0, extra ones
## dropped, everything clamped. What a settings file or a request is put
## through before it is used.
static func clean(gains: Array) -> Array[int]:
	var out: Array[int] = []
	for band: int in BANDS:
		var gain: int = 0
		if band < gains.size() and (gains[band] is int or gains[band] is float):
			gain = clampi(roundi(float(gains[band])), MIN_DB, MAX_DB)
		out.append(gain)
	return out


static func flat() -> Array[int]:
	return clean([])


## A preset's gains by its index in `PRESET_NAMES`; flat for an unknown one.
static func preset(index: int) -> Array[int]:
	if index < 0 or index >= PRESET_GAINS.size():
		return flat()
	return clean(PRESET_GAINS[index])


## The preset these gains are exactly, or -1 when they are the player's own.
static func preset_matching(gains: Array[int]) -> int:
	for index: int in PRESET_GAINS.size():
		if preset(index) == gains:
			return index
	return -1


## The gain a point `y` pixels down a band `height` tall stands for: the top
## is `MAX_DB`, the bottom `MIN_DB`, rounded to the nearest whole decibel.
static func gain_at(y: float, height: float) -> int:
	if height <= 0.0:
		return 0
	var share: float = clampf(y / height, 0.0, 1.0)
	return roundi(lerpf(MAX_DB, MIN_DB, share))


## Where a gain sits on a band `height` tall, from the top. The inverse of
## `gain_at`.
static func y_of(gain: int, height: float) -> float:
	return inverse_lerp(MAX_DB, MIN_DB, clampi(gain, MIN_DB, MAX_DB)) * height


## "1 kHz" or "250 Hz": a band's center as a person writes it.
static func center_text(band: int) -> String:
	var hz: int = CENTERS_HZ[clampi(band, 0, BANDS - 1)]
	if hz >= 1000:
		return "%d kHz" % (hz / 1000)
	return "%d Hz" % hz
