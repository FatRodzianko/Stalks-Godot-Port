class_name AudioService
extends Node
## The game's sound effects. Registered as the `Audio` autoload.
##
## One of the few services CLAUDE.md sanctions as an autoload, and it earns it:
## sound is triggered from several screens and belongs to none of them.
## Deliberately thin — it owns players and two volumes, and holds no game rules.
##
## **It also plays the music** (docs/music-player-plan.md, D288): one more
## player on its own `Music` bus, with its own volume and a mute. What to play
## and from where is decided elsewhere - the session's `MusicDeck` - and
## handed in through `follow_music`. Volume and mute are this machine's only.
##
## **The clips and what they play over came from the original**, read out of
## `GameplayManager.RpcPlayBearOrBullSounds`. Two details there are easy to
## lose and are the whole character of the thing:
##
## - A mood plays **two clips at once**, not one. `bear1` and `bear2` together,
##   `bull1` and `bull2` together. Layered, not alternated.
## - A bankruptcy plays breaking glass **and** a scream, together, and **once
##   per year** however many stalks went under.
##
## There is no sound for a split, and none for buying or selling. That is the
## original's choice, not an omission here.
##
## **Every clip is levelled to `bull2`**, the one the volume slider previews,
## so the volume a player picks is the volume they get. A new clip should go
## through `tools/level_sounds.gd` first. See docs/decisions.md D221.


## The music was muted or unmuted, from anywhere: the MUSIC tab's MUTE, its
## icon on the tab, or a new match. Everything showing mute listens.
signal music_mute_changed(muted: bool)

## The music volume was set, from any of its three sliders.
signal music_volume_changed(percent: int)

## The equalizer was turned on or off, or a band or preset was changed.
signal music_equalizer_changed

## LO-FI was turned on or off, or its bits or rate stepped (D296).
signal music_lofi_changed


## Where the clips live. Named for what they are rather than what they sound
## like, except where the file name is already the joke.
const BULL: Array[AudioStream] = [
	preload("res://assets/audio/bull1.wav"),
	preload("res://assets/audio/bull2.wav"),
]
const BEAR: Array[AudioStream] = [
	preload("res://assets/audio/bear1.wav"),
	preload("res://assets/audio/bear2.wav"),
]
const GLASS: AudioStream = preload("res://assets/audio/glass-shattering.wav")

## The screams a bankruptcy takes turns through, one per bankrupt year, in this
## order and round again. The original had one Wilhelm scream; this has several
## so a long match does not play the same one every time.
##
## In turn rather than at random: the order is fixed, two in a row are never
## the same, and nothing here needs a random number generator.
##
## Five are cut from one Craig Smith archival reel of Wilhelm screams and two
## come from Sonniss GDC bundles. Where
## each came from, and its terms, is in NOTICE.md. See docs/decisions.md D217.
const SCREAMS: Array[AudioStream] = [
	preload("res://assets/audio/wilhelm-scream-1.wav"),
	preload("res://assets/audio/scream-sonniss-warrior.wav"),
	preload("res://assets/audio/wilhelm-scream-2.wav"),
	preload("res://assets/audio/wilhelm-scream-3.wav"),
	preload("res://assets/audio/scream-sonniss-female.wav"),
	preload("res://assets/audio/wilhelm-scream-4.wav"),
	preload("res://assets/audio/wilhelm-scream-5.wav"),
]

## The yeehaws, one picked at random each time somebody gives one (D333). The
## session picks, not this service: on a networked match the host picks once
## and sends the pick with the yeehaw, so every player hears the same clip.
## Here it is only looked up, wrapped to the pool by `yeehaw_clip`.
##
## Recorded for this port; the original had one yeehaw. Each is levelled to
## `bull2` like every other clip (D221). The original's single yeehaw,
## `assets/audio/yeehaw.wav`, is no longer played.
const YEEHAWS: Array[AudioStream] = [
	preload("res://assets/audio/yeehaws/12_08_yeehaw.wav"),
	preload("res://assets/audio/yeehaws/12_09_yeehaw.wav"),
	preload("res://assets/audio/yeehaws/13_08_yeehaw.wav"),
	preload("res://assets/audio/yeehaws/14_08_yeehaw.wav"),
]

## The bus every effect goes to, so one volume governs all of them.
const BUS: StringName = &"SFX"

## The music's bus, beside `BUS`, so the two volumes are separate.
const MUSIC_BUS: StringName = &"Music"

## How far the music may be from where it should be before `follow_music`
## moves it. Every push from the host carries a position; without this slack a
## push about something else (shuffle, the order) would jump the track by the
## network delay, which is heard as a skip.
const RESYNC_SLACK_MSEC: int = 750

## How much crushed music is kept queued ahead of the speakers, in seconds
## (D297). Enough to ride out a slow frame; small enough that turning LO-FI
## on or off is heard almost at once.
const CRUSH_BUFFER_SEC: float = 0.25

## Enough players for the loudest moment the game has: a bankruptcy is two
## clips, and a yeehaw can land in the same frame as a year resolving.
const VOICES: int = 6

## Silence, in decibels. Godot's volume is logarithmic, so a volume of zero
## percent is not 0 dB — it is as far down as the mixer goes.
const SILENCE_DB: float = -80.0


var _players: Array[AudioStreamPlayer] = []

## The volume preview's own player, kept out of the round-robin above.
##
## It has to be a dedicated one so that a second preview can **stop** the
## first. Taking the next voice in the rotation would leave the old clip
## sounding underneath the new one, and the two together are heard as an echo
## — which makes it impossible to tell what volume you have just chosen,
## because only the tail of it is at the new level. Reported from play.
var _preview: AudioStreamPlayer = null

## The next player to use. Round-robin rather than searching for a free one:
## with six voices and clips this short, the oldest is always the best
## candidate and looking for an idle one just risks finding none.
var _next: int = 0

## Which of `SCREAMS` the next bankruptcy plays.
var _next_scream: int = 0

## The music's player, on `MUSIC_BUS`.
var _music: AudioStreamPlayer = null

## The file `_music` holds, so following the same track again does not load it
## again.
var _music_path: String = ""

## The track `_music` is playing, as loaded. `_music.stream` is this, or the
## generator while LO-FI is crushing (D297).
var _source: AudioStream = null

## LO-FI as it was last set (D296, D297).
var _lofi_on: bool = false
var _lofi_bits: int = LoFiRules.CLEAN_BITS
var _lofi_rate_khz: int = LoFiRules.CLEAN_RATE_KHZ

## **While LO-FI crushes, the game decodes the track itself** (D297): `_feed`
## is the track's own playback, read a batch at a time with `mix_audio`,
## crushed by `_crusher` and pushed into `_generator`, which `_music` plays.
## Godot effects cannot be written in GDScript, so this is how a true
## sample-rate drop is done. Null while the music plays as normal.
var _feed: AudioStreamPlayback = null
var _generator: AudioStreamGenerator = null
var _crusher: LoFiCrusher = LoFiCrusher.new()

## Where in the track `_feed` started, in seconds, and how many frames have
## been pushed since; with what is still queued, they give the position.
var _feed_from_sec: float = 0.0
var _fed_frames: int = 0

## How many frames the generator holds when empty, read when it starts.
var _queue_capacity: int = 0


func _ready() -> void:
	_ensure_buses()
	_apply(UserSettings.load_from().volume_percent)
	for index: int in VOICES:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = BUS
		add_child(player)
		_players.append(player)

	_preview = AudioStreamPlayer.new()
	_preview.bus = BUS
	add_child(_preview)

	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC_BUS
	add_child(_music)
	var stored: UserSettings = UserSettings.load_from()
	_apply_to_bus(MUSIC_BUS, stored.music_volume_percent)
	_apply_equalizer(stored.music_eq_on, stored.music_eq_gains)
	_generator = AudioStreamGenerator.new()
	_generator.buffer_length = CRUSH_BUFFER_SEC
	_apply_lofi(stored.music_lofi_on, stored.music_lofi_bits, stored.music_lofi_rate_khz)


func _process(_delta: float) -> void:
	if _feed != null and _music.playing and not _music.stream_paused:
		_feed_crushed_music()


## The year's mood, as two clips at once.
func play_mood(mood: MarketMood.Value) -> void:
	if mood == MarketMood.Value.BEAR:
		_play_together(BEAR)
	else:
		_play_together(BULL)


## Breaking glass and a scream, the next one in `SCREAMS`. Call once for a
## year, not once per stalk.
func play_bankruptcy() -> void:
	_play(GLASS)
	_play(SCREAMS[_next_scream])
	_next_scream = (_next_scream + 1) % SCREAMS.size()


## One yeehaw: `YEEHAWS[clip]`, wrapped to the pool. `clip` is the number
## the session picked for this yeehaw (`GameSession.yeehaw_given`), so every
## player handed the same number hears the same clip.
func play_yeehaw(clip: int) -> void:
	_play(yeehaw_clip(clip))


## The clip a pick plays. Any number is accepted, negative included, and
## wrapped round the pool, so a pick can never miss it.
static func yeehaw_clip(clip: int) -> AudioStream:
	return YEEHAWS[posmod(clip, YEEHAWS.size())]


## A single clip, so somebody moving the volume slider can hear the result.
##
## `bull2` because that is what the original's settings screen played. One
## clip rather than the layered pair: this is feedback, not a bull market.
##
## **Cuts off whatever the last preview was still playing.** Without that,
## previews overlap into an echo and the old clip is still sounding at the old
## volume, so you cannot hear what you just set. The menu also waits for the
## slider to be let go before asking for one — see `main_menu.gd`.
func play_volume_preview() -> void:
	if _preview == null:
		return
	_preview.stop()
	_preview.stream = BULL[1]
	_preview.play()


## Silences the last preview without starting another.
##
## A drag is supposed to be quiet, and moving the bus does not silence a clip
## that is already sounding — it rides the volume up and down with the slider,
## which is correct for a mixer and wrong for feedback. Reported from play.
##
## **Clears the stream as well as stopping.** Under the headless dummy audio
## driver `playing` is always false, so "is a preview sounding" is only
## answerable by looking at the clip the player holds. See
## `tests/unit/test_audio_service.gd`.
func stop_volume_preview() -> void:
	if _preview == null:
		return
	_preview.stop()
	_preview.stream = null


# ------------------------------------------------------------------- volume

## 0 to 100. Anything outside that is clamped rather than refused, because a
## volume is not somewhere to be strict with a caller.
##
## **Saves as well as applies.** A slider should call this when it is let go
## rather than on every frame of a drag, or the file is rewritten a hundred
## times for one adjustment.
func set_volume_percent(percent: int) -> void:
	var safe: int = clampi(percent, 0, 100)
	_apply(safe)

	# Read the file back before writing it. Building a fresh `UserSettings`
	# here would save this volume alongside the *defaults* for everything else
	# in the file, silently resetting the player's resolution and fullscreen
	# every time they touched the slider.
	var stored: UserSettings = UserSettings.load_from()
	stored.volume_percent = safe
	stored.save_to()


## Moves the mixer without touching the file. The stored value is applied
## through here at startup, where writing it straight back would be pointless.
func _apply(percent: int) -> void:
	_apply_to_bus(BUS, percent)


func _apply_to_bus(bus: StringName, percent: int) -> void:
	var bus_index: int = AudioServer.get_bus_index(String(bus))
	if bus_index < 0:
		return
	if percent <= 0:
		AudioServer.set_bus_volume_db(bus_index, SILENCE_DB)
		return
	AudioServer.set_bus_volume_db(bus_index, linear_to_db(percent / 100.0))


## What `set_volume_percent` was last given, read back from the mixer rather
## than remembered separately so the two cannot disagree.
func volume_percent() -> int:
	return _bus_percent(BUS)


func _bus_percent(bus: StringName) -> int:
	var bus_index: int = AudioServer.get_bus_index(String(bus))
	if bus_index < 0:
		return 100
	var db: float = AudioServer.get_bus_volume_db(bus_index)
	if db <= SILENCE_DB:
		return 0
	return clampi(int(round(db_to_linear(db) * 100.0)), 0, 100)


# --------------------------------------------------------------------- music

## Makes the music player do what the deck says: play `path` from
## `position_msec`, hold it paused there, or stop. Called whenever the deck
## changes, with the deck's own answer for the position.
##
## **Already doing it is left alone.** A push that changes nothing for this
## player (another player's shuffle, a reorder) arrives here too; restarting
## the track each time would be heard. Only a different track, a different
## state, or a position more than `RESYNC_SLACK_MSEC` away moves it.
##
## A path that will not load - a checkout without the music (D287) - stops
## the player and plays nothing.
##
## `gain_db` turns this track down to the level of the effects
## (`SoundtrackCatalog.gain_db`, D294). It is the player's own volume, so the
## Music bus and its slider still work on top of it.
func follow_music(path: String, status: MusicDeck.Status, position_msec: int, gain_db: float = 0.0) -> void:
	if _music == null:
		return
	_music.volume_db = gain_db
	if status == MusicDeck.Status.STOPPED or path.is_empty():
		stop_music()
		return
	var seconds: float = maxi(position_msec, 0) / 1000.0
	var paused: bool = status == MusicDeck.Status.PAUSED
	if path != _music_path:
		var stream: AudioStream = null
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
		if stream == null:
			stop_music()
			return
		_source = stream
		_music_path = path
		_start_music(seconds, paused)
		return
	var off_by_msec: float = absf(music_position_sec() - seconds) * 1000.0
	var idle: bool = not _music.playing and not _music.stream_paused
	if off_by_msec > RESYNC_SLACK_MSEC or idle:
		_start_music(seconds, paused)
	_music.stream_paused = paused


## Silence, and let go of the track so its file is not held in memory.
func stop_music() -> void:
	if _music == null:
		return
	_music.stop()
	_music.stream = null
	_music_path = ""
	_source = null
	_feed = null


## The file the music player holds, or empty. For tests and the screen.
func music_path() -> String:
	return _music_path


## Whether the music player is holding its track paused.
func is_music_paused() -> bool:
	return _music != null and _music.stream_paused


## The music's player. Public so a test can see what it holds.
func music_voice() -> AudioStreamPlayer:
	return _music


## Whether the music is being crushed by LO-FI right now (D297). For tests.
func is_music_crushed() -> bool:
	return _feed != null


## Where in the track the speakers are, in seconds. While LO-FI crushes, the
## player only knows how long the generator has run, so this counts it: where
## the feed started, plus what has been pushed, less what is still queued.
func music_position_sec() -> float:
	if _music == null:
		return 0.0
	if _feed == null:
		return _music.get_playback_position()
	var queued: int = 0
	var queue: AudioStreamGeneratorPlayback = _music.get_stream_playback() as AudioStreamGeneratorPlayback
	if queue != null:
		queued = maxi(_queue_capacity - queue.get_frames_available(), 0)
	return _feed_from_sec + float(_fed_frames - queued) / _generator.mix_rate


## How loud the music is in each band between `edges` (hertz, low to high),
## as `MeterLevels` heights, for the MUSIC tab's meter (D292). Read from the
## `AudioEffectSpectrumAnalyzer` on the Music bus.
##
## **What this machine can hear**, so all zeros when nothing is playing, when
## paused, when muted or at 0%: the analyzer sits before the bus's volume and
## mute, and would otherwise show music nobody hears. Also all zeros without
## an audio device (the headless test driver), where the analyzer has nothing.
func music_levels(edges: PackedFloat32Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(maxi(edges.size() - 1, 0))
	var heard: bool = _music != null and _music.playing and not _music.stream_paused
	if not heard or is_music_muted() or music_volume_percent() == 0:
		return out
	var analyzer: AudioEffectSpectrumAnalyzerInstance = _music_analyzer()
	if analyzer == null:
		return out
	for band: int in out.size():
		var magnitude: Vector2 = analyzer.get_magnitude_for_frequency_range(edges[band], edges[band + 1])
		out[band] = MeterLevels.height_of(maxf(magnitude.x, magnitude.y))
	return out


## Turns the MUSIC tab's equalizer on or off (D293). Saved.
func set_music_equalizer_on(on: bool) -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.music_eq_on = on
	stored.save_to()
	_apply_equalizer(on, stored.music_eq_gains)
	music_equalizer_changed.emit()


## Sets all ten bands, in whole decibels (`EqualizerCurve.clean` is applied).
## A preset is this with the preset's gains. Saved unless `save` is false,
## which a drag uses while it moves, saving once when let go.
func set_music_equalizer_gains(gains: Array, save: bool = true) -> void:
	var clean: Array[int] = EqualizerCurve.clean(gains)
	if save:
		var stored: UserSettings = UserSettings.load_from()
		stored.music_eq_gains = clean
		stored.save_to()
	_apply_equalizer(is_music_equalizer_on(), clean)
	music_equalizer_changed.emit()


## Whether the equalizer is on, read back from the bus.
func is_music_equalizer_on() -> bool:
	var index: int = _music_effect_index(&"AudioEffectEQ10")
	if index < 0:
		return false
	return AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index(String(MUSIC_BUS)), index)


## The ten gains, read back from the bus's effect.
func music_equalizer_gains() -> Array[int]:
	var eq: AudioEffectEQ = _music_equalizer()
	if eq == null:
		return EqualizerCurve.flat()
	var gains: Array[int] = []
	for band: int in eq.get_band_count():
		gains.append(roundi(eq.get_band_gain_db(band)))
	return EqualizerCurve.clean(gains)


## Turns LO-FI on or off (D296). Saved, like the equalizer.
func set_music_lofi_on(on: bool) -> void:
	_save_and_apply_lofi(on, _lofi_bits, _lofi_rate_khz)


## Sets LO-FI's bits, one of `LoFiRules.BITS`. Saved.
func set_music_lofi_bits(bits: int) -> void:
	_save_and_apply_lofi(_lofi_on, LoFiRules.clean(LoFiRules.BITS, bits), _lofi_rate_khz)


## Sets LO-FI's rate in kHz, one of `LoFiRules.RATES_KHZ`. Saved.
func set_music_lofi_rate_khz(rate_khz: int) -> void:
	_save_and_apply_lofi(_lofi_on, _lofi_bits, LoFiRules.clean(LoFiRules.RATES_KHZ, rate_khz))


func is_music_lofi_on() -> bool:
	return _lofi_on


func music_lofi_bits() -> int:
	return _lofi_bits


func music_lofi_rate_khz() -> int:
	return _lofi_rate_khz


## Whether the Music bus carries the meter's analyzer. For tests.
func has_music_analyzer() -> bool:
	return _music_effect_index(&"AudioEffectSpectrumAnalyzer") >= 0


## Mute is the bus's flag, so the track **keeps playing** silently and is in
## the right place when it comes back. Not saved: every match starts muted
## (docs/music-player-plan.md §3.5).
func set_music_muted(muted: bool) -> void:
	var bus_index: int = AudioServer.get_bus_index(String(MUSIC_BUS))
	if bus_index < 0:
		return
	AudioServer.set_bus_mute(bus_index, muted)
	music_mute_changed.emit(muted)


func is_music_muted() -> bool:
	var bus_index: int = AudioServer.get_bus_index(String(MUSIC_BUS))
	return bus_index >= 0 and AudioServer.is_bus_mute(bus_index)


## 0 to 100, applied and saved, exactly as `set_volume_percent` does for the
## effects. The MUSIC tab's slider and the Settings row both call this.
func set_music_volume_percent(percent: int) -> void:
	var safe: int = clampi(percent, 0, 100)
	_apply_to_bus(MUSIC_BUS, safe)
	var stored: UserSettings = UserSettings.load_from()
	stored.music_volume_percent = safe
	stored.save_to()
	music_volume_changed.emit(safe)


## Read back from the mixer, like `volume_percent`.
func music_volume_percent() -> int:
	return _bus_percent(MUSIC_BUS)


## The players this service owns, in order. Public so a test can see what is
## sounding without reaching into the node tree by path.
func voices() -> Array[AudioStreamPlayer]:
	return _players


## The volume preview's player, which is **not** one of `voices()`. Public for
## the same reason: so a test can see whether a preview is sounding, and
## whether a second one replaced the first rather than joining it.
func preview_voice() -> AudioStreamPlayer:
	return _preview


# ----------------------------------------------------------------- internals

## Makes sure the SFX and Music buses exist, with the Music bus's equalizer and
## meter, whatever `assets/audio/bus_layout.tres` did (D294).
##
## **Why in code as well as in the layout.** A build exported from an editor
## that had re-saved the layout started with only the Master bus. With no SFX
## or Music bus every volume slider did nothing and read back 100%, and the
## music played at full volume. Adding what is missing here means a layout
## that fails to load costs nothing. When the layout did load, this changes
## nothing.
func _ensure_buses() -> void:
	_ensure_bus(BUS)
	var music: int = _ensure_bus(MUSIC_BUS)
	if _music_effect_index(&"AudioEffectEQ10") < 0:
		AudioServer.add_bus_effect(music, AudioEffectEQ10.new(), 0)
		AudioServer.set_bus_effect_enabled(music, 0, false)
	if _music_effect_index(&"AudioEffectSpectrumAnalyzer") < 0:
		AudioServer.add_bus_effect(music, AudioEffectSpectrumAnalyzer.new())


## The bus's index, adding it (sent to Master) if there is none by that name.
func _ensure_bus(bus: StringName) -> int:
	var index: int = AudioServer.get_bus_index(String(bus))
	if index >= 0:
		return index
	AudioServer.add_bus()
	index = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, String(bus))
	AudioServer.set_bus_send(index, &"Master")
	return index


func _play_together(streams: Array[AudioStream]) -> void:
	for stream: AudioStream in streams:
		_play(stream)


func _play(stream: AudioStream) -> void:
	if stream == null or _players.is_empty():
		return
	var player: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.play()


## Where on the Music bus the first effect of a class sits, or -1. Found by
## class rather than by number so effects can be added without renumbering.
func _music_effect_index(effect_class: StringName) -> int:
	var bus_index: int = AudioServer.get_bus_index(String(MUSIC_BUS))
	if bus_index < 0:
		return -1
	for index: int in AudioServer.get_bus_effect_count(bus_index):
		if AudioServer.get_bus_effect(bus_index, index).is_class(String(effect_class)):
			return index
	return -1


func _music_analyzer() -> AudioEffectSpectrumAnalyzerInstance:
	var index: int = _music_effect_index(&"AudioEffectSpectrumAnalyzer")
	if index < 0:
		return null
	var bus_index: int = AudioServer.get_bus_index(String(MUSIC_BUS))
	return AudioServer.get_bus_effect_instance(bus_index, index) as AudioEffectSpectrumAnalyzerInstance


func _music_equalizer() -> AudioEffectEQ:
	var index: int = _music_effect_index(&"AudioEffectEQ10")
	if index < 0:
		return null
	var bus_index: int = AudioServer.get_bus_index(String(MUSIC_BUS))
	return AudioServer.get_bus_effect(bus_index, index) as AudioEffectEQ


func _save_and_apply_lofi(on: bool, bits: int, rate_khz: int) -> void:
	var stored: UserSettings = UserSettings.load_from()
	stored.music_lofi_on = on
	stored.music_lofi_bits = bits
	stored.music_lofi_rate_khz = rate_khz
	stored.save_to()
	_apply_lofi(on, bits, rate_khz)
	music_lofi_changed.emit()


## Sets LO-FI. Crushing is done by the game, not a bus effect (D297): if it
## starts or stops changing the sound while a track plays, the track is
## restarted where it is, through the generator or straight from its file.
## Otherwise only the crusher's settings change, mid-stream.
func _apply_lofi(on: bool, bits: int, rate_khz: int) -> void:
	var was_crushing: bool = LoFiRules.crushes(_lofi_on, _lofi_bits, _lofi_rate_khz)
	_lofi_on = on
	_lofi_bits = bits
	_lofi_rate_khz = rate_khz
	_crusher.configure(bits, rate_khz, _mix_rate())
	var crushing: bool = LoFiRules.crushes(on, bits, rate_khz)
	if crushing != was_crushing and _source != null and _music != null:
		_start_music(music_position_sec(), _music.stream_paused)


## Starts `_source` at `seconds`, crushed or not as LO-FI says, and paused or
## not. The one place the music player is started.
func _start_music(seconds: float, paused: bool) -> void:
	_feed = null
	_music.stream_paused = false
	if not LoFiRules.crushes(_lofi_on, _lofi_bits, _lofi_rate_khz):
		_music.stream = _source
		_music.play(seconds)
		_music.stream_paused = paused
		return
	_generator.mix_rate = _mix_rate()
	_crusher.configure(_lofi_bits, _lofi_rate_khz, _generator.mix_rate)
	_crusher.reset()
	_music.stream = _generator
	_music.play()
	_feed = _source.instantiate_playback()
	_feed.start(seconds)
	_feed_from_sec = seconds
	_fed_frames = 0
	_queue_capacity = 0
	var queue: AudioStreamGeneratorPlayback = _music.get_stream_playback() as AudioStreamGeneratorPlayback
	if queue != null:
		_queue_capacity = queue.get_frames_available()
	_feed_crushed_music()
	_music.stream_paused = paused


## Tops the generator up with crushed frames. Called every frame while
## crushing; paused, the generator is not drained, so nothing is added.
func _feed_crushed_music() -> void:
	if _feed == null or _music == null:
		return
	var queue: AudioStreamGeneratorPlayback = _music.get_stream_playback() as AudioStreamGeneratorPlayback
	if queue == null:
		return
	var wanted: int = queue.get_frames_available()
	if wanted <= 0:
		return
	var frames: PackedVector2Array = _feed.mix_audio(1.0, wanted)
	queue.push_buffer(_crusher.process(frames))
	_fed_frames += frames.size()


## The rate the speakers run at, and so the rate decoded frames arrive at.
func _mix_rate() -> float:
	return AudioServer.get_mix_rate()


## Sets the equalizer effect's gains and switches it on or off. Off is the
## effect disabled, not flattened, so the gains are kept for turning it back on.
func _apply_equalizer(on: bool, gains: Array[int]) -> void:
	var eq: AudioEffectEQ = _music_equalizer()
	if eq == null:
		return
	for band: int in mini(eq.get_band_count(), gains.size()):
		eq.set_band_gain_db(band, gains[band])
	var bus_index: int = AudioServer.get_bus_index(String(MUSIC_BUS))
	AudioServer.set_bus_effect_enabled(bus_index, _music_effect_index(&"AudioEffectEQ10"), on)
