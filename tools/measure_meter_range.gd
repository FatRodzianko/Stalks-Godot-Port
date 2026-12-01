extends SceneTree
## Measures how loud the level meter's bands get across the whole soundtrack,
## so the meter can be scaled to the music it actually shows (decisions.md
## D295). Prints the figures; it writes nothing.
##
## **What it measures.** For every track, at the level the game plays it (its
## `SoundtrackCatalog.gain_db`), the loudest each of the meter's sixteen bands
## gets, and how loud the loudest band usually is. It runs the same kind of
## spectrum analysis as Godot's `AudioEffectSpectrumAnalyzer` (1024-point FFT,
## Hann window, the loudest bin in each band, the louder channel), on the
## decoded track, offline.
##
## **Matching Godot's numbers.** Godot's analyzer reports a 1 kHz sine at half
## scale as about 0.30, measured by playing one through the real analyzer.
## `CALIBRATION` is the factor that makes this tool's analysis give the same
## figure, so its results read in the analyzer's own units.
##
## From the project root, in PowerShell, naming the folder that holds the MP3s
## if it is not this checkout's:
##
##     & $godot --headless --script res://tools/measure_meter_range.gd -- "C:\path\to\assets\audio\soundtracks"
##
## It decodes and analyzes every track, so it takes several minutes. Two
## more arguments, a file-name prefix and a number of seconds, measure only
## the start of the matching tracks: that is how it was checked against the
## real analyzer.


const FFT_SIZE: int = 1024
const RATE: float = 44100.0

## Frames between one analysis and the next: about 46 ms, close to how often
## the meter reads the analyzer.
const HOP: int = 512

## What Godot's analyzer reports for a 1 kHz sine at half scale, measured.
const GODOT_SINE_HALF_SCALE: float = 0.2976


var _calibration: float = 1.0


func _init() -> void:
	_calibration = GODOT_SINE_HALF_SCALE / _sine_figure()
	print("calibration %.4f" % _calibration)

	var source: String = ProjectSettings.globalize_path(SoundtrackCatalog.FOLDER)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		source = args[0]
	var catalog: SoundtrackCatalog = SoundtrackCatalog.load_default()
	var edges: PackedFloat32Array = MeterLevels.band_edges()

	var overall_peak: float = -200.0
	var band_peaks: PackedFloat32Array = PackedFloat32Array()
	band_peaks.resize(MeterLevels.BANDS)
	band_peaks.fill(-200.0)
	# The loudest band of every analysis, over the whole soundtrack, for its spread.
	var loudest_each_time: PackedFloat32Array = PackedFloat32Array()

	var only: String = ""
	var seconds: float = 0.0
	if args.size() >= 3:
		only = args[1]
		seconds = float(args[2])
	for track_id: StringName in catalog.ids():
		if only != "" and not String(track_id).begins_with(only):
			continue
		var path: String = source.path_join(String(track_id))
		var stream: AudioStreamMP3 = AudioStreamMP3.load_from_file(path)
		if stream == null:
			printerr("could not read %s" % path)
			continue
		var gain: float = catalog.gain_db(track_id)
		var frames: PackedVector2Array = _decode(stream)
		if seconds > 0.0:
			frames.resize(mini(frames.size(), int(seconds * RATE)))
		var track_peak: float = -200.0
		var at: int = 0
		while at + FFT_SIZE <= frames.size():
			var bands: PackedFloat32Array = _bands_db(frames, at, edges)
			var loudest: float = -200.0
			for band: int in bands.size():
				var db: float = bands[band] + gain
				loudest = maxf(loudest, db)
				band_peaks[band] = maxf(band_peaks[band], db)
			loudest_each_time.append(loudest)
			track_peak = maxf(track_peak, loudest)
			at += HOP
		overall_peak = maxf(overall_peak, track_peak)
		print("%6.1f dB  %s" % [track_peak, track_id])

	loudest_each_time.sort()
	var count: int = loudest_each_time.size()
	print("")
	print("loudest band anywhere: %.1f dB" % overall_peak)
	for share: float in [0.10, 0.25, 0.50, 0.75, 0.90, 0.99]:
		print("loudest band, %2d%% of the time below: %.1f dB" % [int(share * 100), loudest_each_time[int(share * (count - 1))]])
	var line: String = "each band's peak:"
	for band: int in band_peaks.size():
		line += " %.0f" % band_peaks[band]
	print(line)
	quit()


## The figure this analysis gives a 1 kHz sine at half scale.
func _sine_figure() -> float:
	var frames: PackedVector2Array = PackedVector2Array()
	for index: int in FFT_SIZE * 4:
		var sample: float = 0.5 * sin(TAU * 1000.0 * index / RATE)
		frames.append(Vector2(sample, sample))
	var best: float = 0.0
	for start: int in [0, 100, 300, 700, 1500]:
		var magnitude: float = _band_magnitude(_spectrum(frames, start), 900.0, 1100.0)
		best = maxf(best, magnitude)
	return best


func _decode(stream: AudioStream) -> PackedVector2Array:
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	playback.start(0.0)
	var frames: PackedVector2Array = playback.mix_audio(1.0, int(stream.get_length() * RATE) + 1)
	playback.stop()
	return frames


## Each band's level in dB, in the analyzer's units.
func _bands_db(frames: PackedVector2Array, at: int, edges: PackedFloat32Array) -> PackedFloat32Array:
	var spectrum: PackedFloat32Array = _spectrum(frames, at)
	var out: PackedFloat32Array = PackedFloat32Array()
	for band: int in edges.size() - 1:
		var magnitude: float = _band_magnitude(spectrum, edges[band], edges[band + 1]) * _calibration
		out.append(linear_to_db(maxf(magnitude, 1e-9)))
	return out


func _band_magnitude(spectrum: PackedFloat32Array, low_hz: float, high_hz: float) -> float:
	var bin_hz: float = RATE / FFT_SIZE
	var first: int = clampi(int(low_hz / bin_hz), 0, FFT_SIZE / 2 - 1)
	var last: int = clampi(int(high_hz / bin_hz), first, FFT_SIZE / 2 - 1)
	var best: float = 0.0
	for bin: int in range(first, last + 1):
		best = maxf(best, spectrum[bin])
	return best


## The louder channel's magnitude in each bin, for the FFT_SIZE frames from
## `at`, Hann-windowed and divided by FFT_SIZE. Both channels in one complex
## FFT: left as the real part, right as the imaginary.
func _spectrum(frames: PackedVector2Array, at: int) -> PackedFloat32Array:
	var re: PackedFloat32Array = PackedFloat32Array()
	var im: PackedFloat32Array = PackedFloat32Array()
	re.resize(FFT_SIZE)
	im.resize(FFT_SIZE)
	for index: int in FFT_SIZE:
		var window: float = 0.5 - 0.5 * cos(TAU * index / FFT_SIZE)
		var frame: Vector2 = frames[at + index]
		re[index] = frame.x * window
		im[index] = frame.y * window
	_fft(re, im)
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(FFT_SIZE / 2)
	for bin: int in FFT_SIZE / 2:
		var mirror: int = (FFT_SIZE - bin) % FFT_SIZE
		var left: Vector2 = Vector2(re[bin] + re[mirror], im[bin] - im[mirror]) * 0.5
		var right: Vector2 = Vector2(im[bin] + im[mirror], re[mirror] - re[bin]) * 0.5
		out[bin] = maxf(left.length(), right.length()) / FFT_SIZE
	return out


## In-place iterative radix-2 FFT.
func _fft(re: PackedFloat32Array, im: PackedFloat32Array) -> void:
	var n: int = re.size()
	var j: int = 0
	for i: int in range(1, n):
		var bit: int = n >> 1
		while j & bit:
			j ^= bit
			bit >>= 1
		j ^= bit
		if i < j:
			var t: float = re[i]
			re[i] = re[j]
			re[j] = t
			t = im[i]
			im[i] = im[j]
			im[j] = t
	var length: int = 2
	while length <= n:
		var angle: float = -TAU / length
		var w_re: float = cos(angle)
		var w_im: float = sin(angle)
		var half: int = length >> 1
		var start: int = 0
		while start < n:
			var c_re: float = 1.0
			var c_im: float = 0.0
			for k: int in half:
				var a: int = start + k
				var b: int = a + half
				var t_re: float = re[b] * c_re - im[b] * c_im
				var t_im: float = re[b] * c_im + im[b] * c_re
				re[b] = re[a] - t_re
				im[b] = im[a] - t_im
				re[a] += t_re
				im[a] += t_im
				var next_re: float = c_re * w_re - c_im * w_im
				c_im = c_re * w_im + c_im * w_re
				c_re = next_re
			start += length
		length <<= 1
