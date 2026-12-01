class_name LoFiCrusher
extends RefCounted
## The bitcrusher itself (decisions.md D297): takes stereo frames and returns
## them crushed. No nodes and no sound device - it is handed numbers - so it is
## tested exactly. `Audio` feeds it the decoded track a frame-batch at a time.
##
## **Rate** by sample-and-hold: each output frame repeats the last "kept"
## frame until the lower rate's next tick comes round. A running `_phase`
## carries the tick across batches, so the joins between batches are
## inaudible.
##
## **Bits** by rounding every sample to one of `2 ^ (bits - 1)` steps either
## side of silence - the same rounding as Godot's `AudioEffectDistortion` LoFi
## mode, which the first LO-FI used (D296).
##
## The music is crushed **before** it is turned down to the effects' level
## (D294): the player's own volume does that afterwards. Crushing the quiet
## signal would use only the bottom few steps, and 8 bits would be near
## silence.


var _steps: float = 0.0
var _hold_step: float = 1.0
var _phase: float = 1.0
var _held: Vector2 = Vector2.ZERO


## Sets the crushing. `mix_rate` is the rate the frames arrive at, in Hz.
func configure(bits: int, rate_khz: int, mix_rate: float) -> void:
	_steps = 0.0
	if LoFiRules.crushes_bits(bits):
		_steps = pow(2.0, bits - 1)
	_hold_step = 1.0
	if LoFiRules.crushes_rate(rate_khz) and mix_rate > 0.0:
		_hold_step = minf(rate_khz * 1000.0 / mix_rate, 1.0)


## Forgets the held frame, for a new track or a jump: the next frame is kept.
func reset() -> void:
	_phase = 1.0
	_held = Vector2.ZERO


## `frames` crushed. The array passed in is not changed.
func process(frames: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = frames.duplicate()
	if _hold_step < 1.0:
		for index: int in out.size():
			if _phase >= 1.0:
				_phase -= 1.0
				_held = out[index]
			out[index] = _held
			_phase += _hold_step
	if _steps > 0.0:
		for index: int in out.size():
			var frame: Vector2 = out[index]
			out[index] = Vector2(
				floorf(frame.x * _steps + 0.5) / _steps, floorf(frame.y * _steps + 0.5) / _steps
			)
	return out
