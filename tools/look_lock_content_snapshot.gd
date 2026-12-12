extends SceneTree
## Copies the content the look lock must not see change into its own fixed
## copy (decisions.md D402, D404). The look lock (tests/unit/test_look_lock.gd)
## plays its matches on that copy, so writing news, a company's description or
## a trader's chatter does not change what the lock sees.
##
##     <godot> --headless --script res://tools/look_lock_content_snapshot.gd
##
## What is copied, each into a folder of the same name under `TARGET_DIR`:
##
## - `news`: the news books. One more line in a pool changes which headline a
##   match draws.
## - `companies`: the company profiles. The Company tab shows a company's
##   description, and its height follows the description's length.
## - `traders`: the desk traders. Their chatter lines fill the Company tab's
##   activity list.
##
## The traders' chat replies (src/data/chat/) are not copied: changing them
## was tried and the lock did not see it.
##
## Run it only when the look lock says its copy no longer loads (an industry
## renamed, a field added to a company or a news line). Then rewrite the look
## lock's record as its header says, and commit the copy and the record
## together. Never run it to make a failing look lock pass.
##
## Each copy gets a new resource uid: two files with one uid would make Godot
## load the wrong one. Everything else in a file is copied as it is.

const TARGET_DIR: String = "res://tests/fixtures/look_lock_content"

## Where each copied folder comes from, by the name of its copy.
const SOURCES: Dictionary[String, String] = {
	"news": ContentLibrary.NEWS_DIR,
	"companies": ContentLibrary.COMPANIES_DIR,
	"traders": ContentLibrary.TRADERS_DIR,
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
