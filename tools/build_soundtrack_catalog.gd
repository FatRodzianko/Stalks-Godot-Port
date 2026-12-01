extends SceneTree
## Writes `assets/audio/soundtrack_catalog.tres`: every MP3 in the soundtrack
## folder, by file name, with its length. See `SoundtrackCatalog` for why the
## folder is not simply listed at run time, and docs/music-player-plan.md §3.2.
##
## Run it again whenever a track is added, removed or renamed, then commit the
## catalog. The MP3s themselves are gitignored and stay where they are.
##
## From the project root, in PowerShell:
##
##     & $godot --headless --script res://tools/build_soundtrack_catalog.gd
##
## where `$godot` is the console executable (docs/development.md). To read the
## MP3s from another checkout, say the main folder while working in a
## worktree, name that folder after `--`:
##
##     & $godot --headless --script res://tools/build_soundtrack_catalog.gd -- "C:\path\to\assets\audio\soundtracks"
##
## The catalog always records `res://assets/audio/soundtracks/` as the folder,
## wherever the files were read from, because that is where the game loads them.


func _init() -> void:
	var source: String = ProjectSettings.globalize_path(SoundtrackCatalog.FOLDER)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not args.is_empty():
		source = args[0]
	if not DirAccess.dir_exists_absolute(source):
		printerr("No soundtrack folder at %s" % source)
		quit(1)
		return

	var names: Array[String] = []
	for file_name: String in DirAccess.get_files_at(source):
		if file_name.get_extension().to_lower() == "mp3":
			names.append(file_name)
	names.sort()

	var catalog: SoundtrackCatalog = SoundtrackCatalog.new()
	for file_name: String in names:
		var stream: AudioStreamMP3 = AudioStreamMP3.load_from_file(source.path_join(file_name))
		if stream == null:
			printerr("Could not read %s; left out" % file_name)
			continue
		catalog.track_ids.append(file_name)
		catalog.lengths_msec.append(int(round(stream.get_length() * 1000.0)))
		print("%s  %s" % [SoundtrackCatalog.format_time(catalog.lengths_msec[-1]), file_name])

	var error: Error = ResourceSaver.save(catalog, SoundtrackCatalog.PATH)
	if error != OK:
		printerr("Could not save %s: %s" % [SoundtrackCatalog.PATH, error_string(error)])
		quit(1)
		return
	print("%d tracks written to %s" % [catalog.size(), SoundtrackCatalog.PATH])
	quit()
