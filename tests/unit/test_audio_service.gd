extends GutTest
## The sound effects, checked without listening to them.
##
## Headless runs use Godot's dummy audio driver, so "did it make a noise" is
## not a question a test can ask. What it can ask is which clip each player
## was handed, and that is where the two details inherited from the original
## actually live: a mood is **two** clips at once, and a bankruptcy is
## breaking glass **and** a scream. Both are easy to quietly reduce to one.
##
## `Audio` is an autoload, so these share one instance with the rest of the
## suite. Nothing here asserts a player is idle to begin with for that reason
## — only what changed.


## The developer tool that measures clip loudness; the level test uses its
## measure rather than a copy of it (docs/test-audit.md FC15).
const MeasureLoudness := preload("res://tools/measure_loudness.gd")

var _volume_before: int = 0


func _silence() -> void:
	for player: AudioStreamPlayer in Audio.voices():
		player.stop()
		player.stream = null


func before_each() -> void:
	_silence()
	_volume_before = Audio.volume_percent()


## Puts the volume back even when a test fails halfway, so the next test does
## not inherit it (docs/test-audit.md FM5). The tests still restore it inline
## as well, which is harmless.
func after_each() -> void:
	Audio.set_volume_percent(_volume_before)


## Which clips are loaded into players right now, in no particular order.
func _sounding() -> Array[AudioStream]:
	var streams: Array[AudioStream] = []
	for player: AudioStreamPlayer in Audio.voices():
		if player.stream != null:
			streams.append(player.stream)
	return streams


func test_a_bull_year_plays_both_bull_clips() -> void:
	Audio.play_mood(MarketMood.Value.BULL)

	var playing: Array[AudioStream] = _sounding()
	assert_eq(playing.size(), 2, "layered, not one clip")
	for clip: AudioStream in AudioService.BULL:
		assert_true(playing.has(clip), "missing a bull clip")


func test_a_bear_year_plays_both_bear_clips() -> void:
	Audio.play_mood(MarketMood.Value.BEAR)

	var playing: Array[AudioStream] = _sounding()
	assert_eq(playing.size(), 2)
	for clip: AudioStream in AudioService.BEAR:
		assert_true(playing.has(clip), "missing a bear clip")


func test_a_bull_year_does_not_sound_like_a_bear_one() -> void:
	Audio.play_mood(MarketMood.Value.BULL)
	for clip: AudioStream in AudioService.BEAR:
		assert_false(_sounding().has(clip))


func test_a_bankruptcy_breaks_glass_and_screams() -> void:
	# Two clips again, and the scream is the half somebody would drop as
	# redundant.
	Audio.play_bankruptcy()

	var playing: Array[AudioStream] = _sounding()
	assert_eq(playing.size(), 2)
	assert_true(playing.has(AudioService.GLASS))
	assert_eq(_screams_in(playing).size(), 1, "exactly one scream")


## The screams among `streams`.
func _screams_in(streams: Array[AudioStream]) -> Array[AudioStream]:
	var found: Array[AudioStream] = []
	for clip: AudioStream in streams:
		if AudioService.SCREAMS.has(clip):
			found.append(clip)
	return found


func test_bankruptcies_take_turns_through_every_scream() -> void:
	# One per bankrupt year, each different, until all have been heard; then
	# round again in the same order. Starts wherever the shared autoload
	# happens to be, so it checks the cycle rather than which comes first.
	var heard: Array[AudioStream] = []
	for year: int in AudioService.SCREAMS.size() + 1:
		_silence()
		Audio.play_bankruptcy()
		var screams: Array[AudioStream] = _screams_in(_sounding())
		assert_eq(screams.size(), 1)
		heard.append(screams[0])

	var cycle: Array[AudioStream] = heard.slice(0, AudioService.SCREAMS.size())
	for clip: AudioStream in AudioService.SCREAMS:
		assert_eq(cycle.count(clip), 1, "every scream once per cycle")
	assert_eq(heard[-1], heard[0], "then round again from the start")


## Every clip the service can play.
func _every_clip() -> Array[AudioStream]:
	var clips: Array[AudioStream] = []
	clips.append_array(AudioService.BULL)
	clips.append_array(AudioService.BEAR)
	clips.append(AudioService.GLASS)
	clips.append_array(AudioService.SCREAMS)
	clips.append_array(AudioService.YEEHAWS)
	return clips


func test_every_clip_is_as_loud_as_the_volume_preview() -> void:
	# Reported from play: the screams came out nearly 30 dB above everything
	# else, which hurt, and the yeehaw sat 19 dB above the rest. The preview
	# is what a player sets the volume by, so every clip is levelled to it.
	# D221.
	var preview: float = MeasureLoudness.loudest_window_db(AudioService.BULL[1])
	for clip: AudioStream in _every_clip():
		assert_almost_eq(MeasureLoudness.loudest_window_db(clip), preview, 1.0, clip.resource_path)


func test_no_scream_follows_itself() -> void:
	var previous: AudioStream = null
	for year: int in AudioService.SCREAMS.size() * 2:
		_silence()
		Audio.play_bankruptcy()
		var scream: AudioStream = _screams_in(_sounding())[0]
		assert_ne(scream, previous)
		previous = scream


func test_a_yeehaw_is_one_clip() -> void:
	Audio.play_yeehaw(0)
	assert_eq(_sounding(), [AudioService.YEEHAWS[0]] as Array[AudioStream])


func test_no_two_yeehaws_are_alike() -> void:
	assert_false(AudioService.YEEHAWS.is_empty(), "there are yeehaws")
	for index: int in AudioService.YEEHAWS.size():
		assert_not_null(AudioService.YEEHAWS[index], "clip %d should load" % index)
		assert_eq(AudioService.YEEHAWS.find(AudioService.YEEHAWS[index]), index, "clip %d is listed twice" % index)


## The pick is the clip: the same number plays the same clip on every machine
## (D333), which is what makes the host's pick worth sending.
func test_each_pick_plays_its_own_clip() -> void:
	for index: int in AudioService.YEEHAWS.size():
		Audio.play_yeehaw(index)
		var heard: Array[AudioStream] = _sounding()
		assert_eq(heard[-1] if not heard.is_empty() else null, AudioService.YEEHAWS[index])
		_silence()


## Every yeehaw picks one of the four at random (D333). Two hundred picks
## missing a clip at a quarter each is about 1 in 10^24, so this cannot flake.
func test_the_session_picks_every_yeehaw_clip_in_range() -> void:
	var session: LocalSession = LocalSession.new()
	var seen: Dictionary[int, bool] = {}
	for pick: int in 200:
		var clip: int = session._pick_yeehaw_clip()
		assert_between(clip, 0, AudioService.YEEHAWS.size() - 1)
		seen[clip] = true
	session.free()
	assert_eq(seen.size(), AudioService.YEEHAWS.size(), "every clip comes up")


func test_a_pick_outside_the_pool_wraps_round_it() -> void:
	var size: int = AudioService.YEEHAWS.size()
	assert_eq(AudioService.yeehaw_clip(size), AudioService.YEEHAWS[0])
	assert_eq(AudioService.yeehaw_clip(size + 2), AudioService.YEEHAWS[2])
	assert_eq(AudioService.yeehaw_clip(-1), AudioService.YEEHAWS[size - 1])


func test_there_are_enough_players_for_a_year_and_a_yeehaw_at_once() -> void:
	# A yeehaw can land in the same frame a year resolves. With too few
	# players the newer sound would cut off the older one.
	Audio.play_mood(MarketMood.Value.BEAR)
	Audio.play_bankruptcy()
	Audio.play_yeehaw(0)

	assert_eq(_sounding().size(), 5, "nothing should have been cut off")


# ------------------------------------------------------------------- volume

func test_volume_survives_being_set_and_read_back() -> void:
	var before: int = Audio.volume_percent()
	Audio.set_volume_percent(40)
	assert_almost_eq(Audio.volume_percent(), 40, 1)
	Audio.set_volume_percent(before)


func test_zero_is_silence_rather_than_quiet() -> void:
	# Decibels are logarithmic, so a naive conversion makes 0% merely faint.
	var before: int = Audio.volume_percent()
	Audio.set_volume_percent(0)
	assert_eq(Audio.volume_percent(), 0)
	Audio.set_volume_percent(before)


func test_a_volume_outside_the_range_is_clamped() -> void:
	var before: int = Audio.volume_percent()
	Audio.set_volume_percent(500)
	assert_eq(Audio.volume_percent(), 100)
	Audio.set_volume_percent(-20)
	assert_eq(Audio.volume_percent(), 0)
	Audio.set_volume_percent(before)


func test_the_effects_bus_exists() -> void:
	# Everything above is silently meaningless if the bus layout did not load:
	# the volume calls would no-op and still agree with each other.
	assert_gt(
		AudioServer.get_bus_index(String(AudioService.BUS)), 0,
		"an SFX bus should exist under Master",
	)


# ---------------------------------------------- the volume preview, reported
#
# Dragging the slider used to stack previews on top of each other: the clip
# is longer than the gap between steps, so the old one was still sounding, at
# the old volume, underneath the new. Heard as an echo, and it made the
# control useless — only the tail of it was at the volume you had chosen.


func test_the_preview_has_a_voice_of_its_own() -> void:
	# Which is what lets a new preview stop the last one. Taking the next
	# voice in the round-robin could not: there would be two players holding
	# the clip and no way to know which to silence.
	assert_false(
		Audio.voices().has(Audio.preview_voice()),
		"the preview should not be one of the round-robin voices",
	)


func test_previewing_twice_leaves_one_clip_sounding_not_two() -> void:
	Audio.preview_voice().stop()

	Audio.play_volume_preview()
	Audio.play_volume_preview()

	assert_eq(Audio.preview_voice().stream, AudioService.BULL[1])
	assert_eq(_sounding().size(), 0, "a preview should not use up a game voice")
	# The guard that actually keeps it to one clip: a single voice that cannot
	# layer, so a second play replaces the first. The asserts above hold
	# whatever the polyphony is. docs/test-audit.md FM12.
	assert_eq(Audio.preview_voice().max_polyphony, 1, "the preview cannot layer two clips")
