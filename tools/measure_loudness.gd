extends SceneTree
## Prints how loud each sound effect is, decoded by Godot itself.
##
## Run headless:
##   <godot> --headless --script res://tools/measure_loudness.gd
##
## For each clip in `assets/audio/` it reports the peak and the loudness of the
## loudest 300 ms (RMS), both in dBFS. Measuring through Godot means MP3 and
## WAV are compared on equal terms, after import, as the game hears them.
## Written because the screams were levelled against each other and not against
## the other effects, and came out far louder. See docs/decisions.md D217.

const DIR: String = "res://assets/audio/"
const RATE: float = 44100.0
const WINDOW_SECONDS: float = 0.3


func _init() -> void:
	for file: String in DirAccess.get_files_at(DIR):
		if file.ends_with(".import"):
			continue
		var stream: AudioStream = load(DIR + file) as AudioStream
		if stream == null:
			continue
		_report(file, stream)
	quit()


func _report(file: String, stream: AudioStream) -> void:
	print("%-30s length %5.2f s  peak %6.1f dBFS  loudest-300ms %6.1f dBFS" % [
		file, stream.get_length(), peak_db(stream), loudest_window_db(stream),
	])


## How loud the loudest 300 ms of `stream` is (RMS), in dBFS, decoded by Godot.
## `tests/unit/test_audio_service.gd` levels every clip with this same function,
## so the test and this tool cannot measure differently (docs/test-audit.md
## FC15, decisions.md D329).
static func loudest_window_db(stream: AudioStream) -> float:
	var mixed: PackedVector2Array = _decode(stream)
	var window: int = int(WINDOW_SECONDS * RATE)
	var running: float = 0.0
	var loudest: float = 0.0
	for index: int in mixed.size():
		running += mixed[index].length_squared() / 2.0
		if index >= window:
			running -= mixed[index - window].length_squared() / 2.0
		loudest = maxf(loudest, running / float(window))
	return linear_to_db(sqrt(loudest))


## The loudest single sample of `stream`, either channel, in dBFS.
static func peak_db(stream: AudioStream) -> float:
	var peak: float = 0.0
	for frame: Vector2 in _decode(stream):
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	return linear_to_db(peak)


static func _decode(stream: AudioStream) -> PackedVector2Array:
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	playback.start(0.0)
	var mixed: PackedVector2Array = playback.mix_audio(1.0, int(stream.get_length() * RATE) + 1)
	playback.stop()
	return mixed
