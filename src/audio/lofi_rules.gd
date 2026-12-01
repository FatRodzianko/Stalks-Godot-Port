class_name LoFiRules
extends RefCounted
## The steps of the MUSIC tab's LO-FI control, a bitcrusher (decisions.md
## D296, D297). No sound and no nodes: which settings exist and how to step
## between them. `LoFiCrusher` does the crushing; `Audio` runs it.
##
## **Bits** are how finely each sample is measured. Sixteen is a CD and
## sounds clean; four is a coarse, buzzing staircase.
##
## **Rate** is how many samples a second, in kHz. Lowering it for real -
## holding each sample for several output samples - adds the metallic grit
## that "bitcrusher" usually means. The steps are the ones the owner chose
## from listening samples: 44, 11, 8 and 6 kHz, and 16, 8, 6 and 4 bits.
##
## At 16 bits and 44 kHz nothing is crushed, and the music plays as normal.


## The bit depths, cleanest first.
const BITS: Array[int] = [16, 8, 6, 4]

## The sample rates in kHz, cleanest first.
const RATES_KHZ: Array[int] = [44, 11, 8, 6]

const CLEAN_BITS: int = 16
const CLEAN_RATE_KHZ: int = 44


## The next setting in `values` from `current`, one step `direction` (+1
## or -1) along the list, stopping at either end. `values` runs cleanest first,
## so +1 crushes more. A value not in the list starts from the clean end.
static func step(values: Array[int], current: int, direction: int) -> int:
	var index: int = maxi(values.find(current), 0)
	return values[clampi(index + direction, 0, values.size() - 1)]


## A value read from the settings file, made one of `values`: the clean end
## if it is anything else (including a step that has since been removed).
static func clean(values: Array[int], value: Variant) -> int:
	if (value is int or value is float) and values.has(int(value)):
		return int(value)
	return values[0]


static func crushes_bits(bits: int) -> bool:
	return bits < CLEAN_BITS


static func crushes_rate(rate_khz: int) -> bool:
	return rate_khz < CLEAN_RATE_KHZ


## Whether LO-FI changes the sound at all with these settings.
static func crushes(on: bool, bits: int, rate_khz: int) -> bool:
	return on and (crushes_bits(bits) or crushes_rate(rate_khz))
