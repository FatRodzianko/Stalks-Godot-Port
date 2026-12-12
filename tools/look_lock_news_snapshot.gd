extends SceneTree
## Copies the shipped news books into the look lock's own fixed copy
## (decisions.md D402). The look lock (tests/unit/test_look_lock.gd) plays its
## matches on that copy, not on src/data/news/, so writing news does not
## change what the lock sees.
##
##     <godot> --headless --script res://tools/look_lock_news_snapshot.gd
##
## Run it only when the look lock says its copy no longer loads (a company it
## names was renamed or removed, or a news field changed). Then rewrite the
## look lock's record as its header says, and commit the copy and the record
## together. Never run it to make a failing look lock pass.
##
## Each copy gets a new resource uid: two files with one uid would make Godot
## load the wrong one. Everything else in a file is copied as it is.

const TARGET_DIR: String = "res://tests/fixtures/look_lock_news"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TARGET_DIR))
	for old: String in DirAccess.get_files_at(TARGET_DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [TARGET_DIR, old]))
	var names: Array[String] = []
	names.assign(DirAccess.get_files_at(ContentLibrary.NEWS_DIR))
	names.sort()
	var copied: int = 0
	for file_name: String in names:
		if not file_name.ends_with(".tres"):
			continue
		var text: String = FileAccess.get_file_as_string("%s/%s" % [ContentLibrary.NEWS_DIR, file_name])
		var lines: PackedStringArray = text.split("\n")
		lines[0] = _with_new_uid(lines[0])
		var file: FileAccess = FileAccess.open("%s/%s" % [TARGET_DIR, file_name], FileAccess.WRITE)
		file.store_string("\n".join(lines))
		file.close()
		copied += 1
	print("copied %d news books into %s" % [copied, TARGET_DIR])
	quit(0)


## The file's first line with its `uid="..."` replaced by a new one.
func _with_new_uid(header: String) -> String:
	var found: RegEx = RegEx.create_from_string("uid=\"uid://[a-z0-9]+\"")
	var fresh: String = ResourceUID.id_to_text(ResourceUID.create_id())
	return found.sub(header, "uid=\"%s\"" % fresh)
