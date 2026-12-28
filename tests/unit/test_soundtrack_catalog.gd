extends GutTest
## The committed soundtrack catalog (docs/music-player-plan.md §3.2, D287).
##
## The MP3s are gitignored, so most checkouts - every worktree, every fresh
## clone - have the catalog and not the files. The tests that compare the two
## skip themselves when the folder is absent and say so, rather than failing a
## checkout that is correct.


const MeasureLoudness := preload("res://tools/measure_loudness.gd")

var _catalog: SoundtrackCatalog


func before_each() -> void:
	_catalog = SoundtrackCatalog.load_default()


func test_the_catalog_is_committed_and_lists_tracks() -> void:
	assert_true(ResourceLoader.exists(SoundtrackCatalog.PATH), "the catalog file exists")
	assert_gt(_catalog.size(), 0)
	assert_eq(_catalog.lengths_msec.size(), _catalog.track_ids.size(), "a length per track")


func test_every_track_has_a_length() -> void:
	for id: StringName in _catalog.ids():
		assert_gt(_catalog.length_msec(id), 0, String(id))


func test_ids_are_mp3_file_names_without_the_album_prefix() -> void:
	for id: String in _catalog.track_ids:
		assert_eq(id.get_extension(), "mp3", id)
		assert_false(id.contains(" OST) - "), "renamed: " + id)
		assert_lte(id.length(), SoundtrackCatalog.MAX_ID_LENGTH, id)


func test_ids_are_unique_and_in_file_name_order() -> void:
	var sorted: Array[String] = _catalog.track_ids.duplicate()
	sorted.sort()
	assert_eq(_catalog.track_ids, sorted)
	var seen: Dictionary[String, bool] = {}
	for id: String in _catalog.track_ids:
		assert_false(seen.has(id), "twice: " + id)
		seen[id] = true


func test_the_default_order_is_last_track_first() -> void:
	var order: Array[StringName] = _catalog.default_order()
	assert_eq(order[0], StringName(_catalog.track_ids[-1]))
	assert_eq(order[-1], StringName(_catalog.track_ids[0]))
	assert_eq(order.size(), _catalog.size())


func test_a_path_is_the_folder_and_the_file_name() -> void:
	assert_eq(
		_catalog.path_of(&"01 Frail Noise.mp3"),
		"res://assets/audio/soundtracks/01 Frail Noise.mp3"
	)


func test_an_unknown_track_has_no_length() -> void:
	assert_false(_catalog.has(&"99 Nothing.mp3"))
	assert_eq(_catalog.length_msec(&"99 Nothing.mp3"), 0)


func test_times_read_as_minutes_and_seconds() -> void:
	assert_eq(SoundtrackCatalog.format_time(0), "0:00")
	assert_eq(SoundtrackCatalog.format_time(72_999), "1:12")
	assert_eq(SoundtrackCatalog.format_time(329_000), "5:29")
	assert_eq(SoundtrackCatalog.format_time(-5), "0:00")


func test_the_catalog_matches_the_folder_when_the_folder_is_here() -> void:
	var folder: String = ProjectSettings.globalize_path(SoundtrackCatalog.FOLDER)
	if not DirAccess.dir_exists_absolute(folder):
		pending("No soundtrack folder in this checkout (it is gitignored); nothing to compare")
		return
	var on_disk: Array[String] = []
	for file_name: String in DirAccess.get_files_at(folder):
		if file_name.get_extension().to_lower() == "mp3":
			on_disk.append(file_name)
	on_disk.sort()
	assert_eq(_catalog.track_ids, on_disk,
		"rebuild with tools/build_soundtrack_catalog.gd after adding or renaming a track")


# -------------------------------------------------------------- loudness (D294)

func test_every_track_has_its_loudness() -> void:
	var catalog: SoundtrackCatalog = SoundtrackCatalog.load_default()
	assert_eq(catalog.loudness_db.size(), catalog.size())
	for loudness: int in catalog.loudness_db:
		assert_between(loudness, -40, 0, "a real measurement, in dBFS")


func test_every_track_is_turned_down_to_the_effects_level() -> void:
	var catalog: SoundtrackCatalog = SoundtrackCatalog.load_default()
	for track_id: StringName in catalog.ids():
		var gain: float = catalog.gain_db(track_id)
		var index: int = catalog.track_ids.find(String(track_id))
		# A track already quieter than the effects is left as it is.
		var expected: float = minf(catalog.loudness_db[index], SoundtrackCatalog.MATCH_DB)
		assert_almost_eq(catalog.loudness_db[index] + gain, expected, 0.001, String(track_id))


func test_the_match_level_is_the_preview_sounds() -> void:
	var preview: AudioStream = load("res://assets/audio/bull2.wav")
	assert_almost_eq(
		SoundtrackCatalog.MATCH_DB, MeasureLoudness.loudest_window_db(preview), 1.0,
		"bull2's loudest moment (D221)",
	)


func test_a_quiet_track_is_never_boosted() -> void:
	var catalog: SoundtrackCatalog = SoundtrackCatalog.new()
	catalog.track_ids.append("01 Quiet.mp3")
	catalog.lengths_msec.append(1000)
	catalog.loudness_db.append(-50)
	assert_eq(catalog.gain_db(&"01 Quiet.mp3"), 0.0)


func test_an_unmeasured_or_unknown_track_is_left_as_it_is() -> void:
	var catalog: SoundtrackCatalog = SoundtrackCatalog.new()
	catalog.track_ids.append("01 A.mp3")
	catalog.lengths_msec.append(1000)
	assert_eq(catalog.gain_db(&"01 A.mp3"), 0.0)
	assert_eq(catalog.gain_db(&"99 Nothing.mp3"), 0.0)
