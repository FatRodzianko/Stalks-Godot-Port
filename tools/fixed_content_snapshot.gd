extends SceneTree
## Copies the shipped content into the tests' own fixed copy
## (`tests/fixtures/fixed_content.gd`, decisions.md D402, D404, D461). Every
## test that plays a match plays it on that copy, so writing news, chat, a
## company or a trader cannot change what a test sees.
##
##     <godot> --headless --path "<project folder>" --script res://tools/fixed_content_snapshot.gd
##
## Run it only when a test says the copy no longer loads (a script in
## `src/data/` gained or lost a field). The matches in the tests then play out
## differently, so expect to rewrite the look lock's record and the recorded
## StalkleHeads match, as the headers of `test_look_lock.gd` and
## `test_stalkleheads_golden.gd` say. Never run it to make a failing test pass.
##
## Each copy gets a new resource uid: two files with one uid would make Godot
## load the wrong one. Everything else in a file is copied as it is.

const TARGET_DIR: String = "res://tests/fixtures/fixed_content"

## Where each copied folder comes from, by the name of its copy.
const SOURCES: Dictionary[String, String] = {
	"stalks": ContentLibrary.STALKS_DIR,
	"companies": ContentLibrary.COMPANIES_DIR,
	"industries": ContentLibrary.INDUSTRIES_DIR,
	"traders": ContentLibrary.TRADERS_DIR,
	"news": ContentLibrary.NEWS_DIR,
	"chat": ContentLibrary.CHAT_DIR,
	"squeeze": "res://src/data/squeeze",
}


func _init() -> void:
	for copy_name: String in SOURCES:
		var target: String = "%s/%s" % [TARGET_DIR, copy_name]
		var copied: int = _copy_folder(SOURCES[copy_name], target)
		print("copied %d files from %s into %s" % [copied, SOURCES[copy_name], target])
	quit(0)


## Empties `target`, then copies every `.tres` in `source` into it.
func _copy_folder(source: String, target: String) -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target))
	for old: String in DirAccess.get_files_at(target):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [target, old]))
	var names: Array[String] = []
	names.assign(DirAccess.get_files_at(source))
	names.sort()
	var copied: int = 0
	for file_name: String in names:
		if not file_name.ends_with(".tres"):
			continue
		var text: String = FileAccess.get_file_as_string("%s/%s" % [source, file_name])
		var lines: PackedStringArray = text.split("\n")
		lines[0] = _with_new_uid(lines[0])
		var file: FileAccess = FileAccess.open("%s/%s" % [target, file_name], FileAccess.WRITE)
		file.store_string("\n".join(lines))
		file.close()
		copied += 1
	return copied


## The file's first line with its `uid="..."` replaced by a new one.
func _with_new_uid(header: String) -> String:
	var found: RegEx = RegEx.create_from_string("uid=\"uid://[a-z0-9]+\"")
	var fresh: String = ResourceUID.id_to_text(ResourceUID.create_id())
	return found.sub(header, "uid=\"%s\"" % fresh)
