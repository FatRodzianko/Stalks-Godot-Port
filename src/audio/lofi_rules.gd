class_name LoFiRules
extends RefCounted
## The rules of the MUSIC tab's LO-FI control, a bitcrusher (decisions.md
## D296). No sound and no nodes: which settings exist, how to step between
## them, and what each one asks of Godot's audio effects. `Audio` applies them.
##
## **Bits** are how finely each sample is measured. Sixteen is a CD and
## sounds clean; four is a coarse, buzzing staircase. Godot's
## `AudioEffectDistortion` in its LoFi mode does exactly this, rounding every
## sample to one of `2 ^ (bits - 1)` steps either side of silence; its `drive`
## (0 to 1) picks the number of steps, so `drive_for_bits` turns bits into drive.
##
## **Rate** is how many samples a second, in kHz. Godot has no effect that
## lowers the sample rate itself. What a lower rate takes away is every pitch
## above half of it, so a low-pass filter at that frequency
## (`AudioEffectLowPassFilter`, `cutoff_hz`) stands in for it. It sounds
## muffled rather than gritty: the gritty part of real sample-rate reduction
## needs code that runs on the audio thread, which GDScript cannot.
##
## At 16 bits and 44 kHz nothing is crushed, and `Audio` switches both effects off.


## The bit depths, cleanest first.
const BITS: Array[int] = [16, 12, 8, 6, 4]

## The sample rates in kHz, cleanest first.
const RATES_KHZ: Array[int] = [44, 22, 11, 8]

const CLEAN_BITS: int = 16
const CLEAN_RATE_KHZ: int = 44

## How far the music is turned up before it is crushed and back down after,
## in dB. The player turns every track down by about this much to level it
## with the effects (D294); without this, the quiet result would use only the
## bottom few steps and 8 bits would be near silence.
const MAKEUP_DB: float = 24.0


## The next setting in `values` from `current`, one step `direction` (+1
## or -1) along the list, stopping at either end. `values` runs cleanest first,
## so +1 crushes more. A value not in the list starts from the clean end.
static func step(values: Array[int], current: int, direction: int) -> int:
	var index: int = maxi(values.find(current), 0)
	return values[clampi(index + direction, 0, values.size() - 1)]


## The `AudioEffectDistortion` drive that rounds to `bits` bits. Godot's LoFi
## mode rounds to `2 ^ (2 + (1 - drive) * 14)` steps per unit of amplitude,
## and a signed `bits`-bit sample has `2 ^ (bits - 1)`.
static func drive_for_bits(bits: int) -> float:
	return clampf(1.0 - float(bits - 3) / 14.0, 0.0, 1.0)


## The low-pass cutoff standing in for `rate_khz`: half the rate, in Hz.
static func cutoff_hz(rate_khz: int) -> float:
	return rate_khz * 500.0


## A value read from the settings file, made one of `values`: the clean end
## if it is anything else.
static func clean(values: Array[int], value: Variant) -> int:
	if (value is int or value is float) and values.has(int(value)):
		return int(value)
	return values[0]


static func crushes_bits(bits: int) -> bool:
	return bits < CLEAN_BITS


static func crushes_rate(rate_khz: int) -> bool:
	return rate_khz < CLEAN_RATE_KHZ
