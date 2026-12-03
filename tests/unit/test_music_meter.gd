extends GutTest
## The MUSIC tab's level meter (docs/music-player-plan.md §3.9, decisions.md
## D292): the bands, the heights, the rise, the fall and the peaks, which are
## pure (`MeterLevels`), and the analyzer and the widget around them.
##
## Headless runs have no audio device, so no test hears a bar move with the
## music; that is the manual step. These check everything either side of it.


const MusicTabScene: PackedScene = preload("res://src/ui/screens/stalkleheads/music_tab.tscn")


func _flat() -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(MeterLevels.BANDS)
	return out


func _all(height: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = _flat()
	out.fill(height)
	return out


# ------------------------------------------------------------------ the bands

func test_the_bands_cover_the_range_low_to_high() -> void:
	var edges: PackedFloat32Array = MeterLevels.band_edges()
	assert_eq(edges.size(), MeterLevels.BANDS + 1)
	assert_almost_eq(edges[0], MeterLevels.LOW_HZ, 0.01)
	assert_almost_eq(edges[edges.size() - 1], MeterLevels.HIGH_HZ, 0.5)
	for index: int in MeterLevels.BANDS:
		assert_lt(edges[index], edges[index + 1], "rising")


func test_the_bands_are_even_steps_in_pitch() -> void:
	var edges: PackedFloat32Array = MeterLevels.band_edges()
	var first: float = edges[1] / edges[0]
	assert_almost_eq(edges[9] / edges[8], first, 0.001, "the same ratio, not the same width")


# ---------------------------------------------------------------- the heights

func test_the_top_is_a_full_bar() -> void:
	assert_almost_eq(MeterLevels.height_of(db_to_linear(MeterLevels.TOP_DB)), 1.0, 0.0001)


func test_the_floor_and_below_are_empty() -> void:
	assert_eq(MeterLevels.height_of(0.0), 0.0)
	assert_almost_eq(MeterLevels.height_of(db_to_linear(MeterLevels.FLOOR_DB)), 0.0, 0.0001)
	assert_eq(MeterLevels.height_of(db_to_linear(MeterLevels.FLOOR_DB - 20.0)), 0.0)


func test_half_way_in_decibels_is_half_a_bar() -> void:
	var middle: float = (MeterLevels.FLOOR_DB + MeterLevels.TOP_DB) / 2.0
	assert_almost_eq(MeterLevels.height_of(db_to_linear(middle)), 0.5, 0.001)


func test_louder_than_the_top_is_still_full() -> void:
	assert_eq(MeterLevels.height_of(1.0), 1.0)
	assert_eq(MeterLevels.height_of(4.0), 1.0)


## D295: the scale is the soundtrack's own. The loudest band anywhere in it,
## as the game plays it, reaches 90% of a bar, so the colors are all used and
## red is rare.
func test_the_soundtracks_loudest_moment_reaches_ninety_percent() -> void:
	assert_almost_eq(MeterLevels.height_of(db_to_linear(MeterLevels.LOUDEST_DB)), 0.9, 0.001)


func test_the_colors_climb_green_yellow_orange_red() -> void:
	assert_eq(MusicMeter.color_at(0.1), Palette.ACCENT)
	assert_eq(MusicMeter.color_at(0.55), Palette.ACCENT)
	assert_eq(MusicMeter.color_at(0.6), Palette.CAUTION)
	assert_eq(MusicMeter.color_at(0.8), Palette.METER_HOT)
	assert_eq(MusicMeter.color_at(0.95), Palette.DANGER)


# ----------------------------------------------------------------- the motion

func test_a_bar_jumps_up_at_once() -> void:
	var levels: MeterLevels = MeterLevels.new()
	levels.step(_all(0.8), 0.016)
	assert_almost_eq(levels.levels[3], 0.8, 0.0001)


func test_a_bar_falls_back_at_its_rate() -> void:
	var levels: MeterLevels = MeterLevels.new()
	levels.step(_all(0.8), 0.016)
	levels.step(_flat(), 0.1)
	assert_almost_eq(levels.levels[3], 0.8 - MeterLevels.FALL_PER_SEC * 0.1, 0.0001)


func test_the_peak_holds_then_falls() -> void:
	var levels: MeterLevels = MeterLevels.new()
	levels.step(_all(0.9), 0.016)
	levels.step(_flat(), MeterLevels.PEAK_HOLD_SEC / 2.0)
	assert_almost_eq(levels.peaks[0], 0.9, 0.0001, "held")
	assert_lt(levels.levels[0], 0.9, "while the bar falls")
	for frame: int in 10:
		levels.step(_flat(), 0.1)
	assert_lt(levels.peaks[0], 0.9, "then falling")


func test_a_louder_moment_lifts_the_peak() -> void:
	var levels: MeterLevels = MeterLevels.new()
	levels.step(_all(0.5), 0.016)
	levels.step(_all(0.7), 0.016)
	assert_almost_eq(levels.peaks[0], 0.7, 0.0001)


func test_silence_comes_to_rest() -> void:
	var levels: MeterLevels = MeterLevels.new()
	levels.step(_all(1.0), 0.016)
	assert_false(levels.is_flat())
	for frame: int in 60:
		levels.step(_flat(), 0.1)
	assert_true(levels.is_flat())


func test_missing_and_out_of_range_targets_are_safe() -> void:
	var levels: MeterLevels = MeterLevels.new()
	levels.step(PackedFloat32Array([2.0, -1.0]), 0.016)
	assert_eq(levels.levels[0], 1.0, "clamped")
	assert_eq(levels.levels[1], 0.0)
	assert_eq(levels.levels[5], 0.0, "a missing band is silence")


# ---------------------------------------------------------- around the levels

func test_the_music_bus_carries_the_analyzer() -> void:
	assert_true(Audio.has_music_analyzer())


## A headless smoke test. With no audio device the analyzer reports nothing,
## so the levels are zero whether or not `music_levels` guards against a stopped
## track. That guard is a manual check.
func test_nothing_playing_reads_silence() -> void:
	Audio.stop_music()
	var heights: PackedFloat32Array = Audio.music_levels(MeterLevels.band_edges())
	assert_eq(heights.size(), MeterLevels.BANDS)
	for height: float in heights:
		assert_eq(height, 0.0)


func test_the_meter_sits_in_the_music_tab() -> void:
	var tab: MusicTab = MusicTabScene.instantiate()
	add_child_autofree(tab)
	var meter: MusicMeter = tab.meter()
	assert_not_null(meter)
	assert_eq(meter.get_parent(), tab.meter_slot())


## A headless smoke test: drawing must not error. The bars are flat with no
## audio device whatever the meter does with silence.
func test_the_meter_draws_at_rest_without_error() -> void:
	var tab: MusicTab = MusicTabScene.instantiate()
	tab.size = Vector2(400, 300)
	add_child_autofree(tab)
	await wait_process_frames(3)
	assert_true(tab.meter().levels().is_flat(), "no music, no bars")
